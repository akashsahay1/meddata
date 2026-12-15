<?php

namespace Tests\Feature;

use App\Filament\Resources\ReferralCodes\Pages\ListReferralCodes;
use App\Filament\Resources\ReferralCodes\Pages\ViewReferralCode;
use App\Filament\Resources\ReferralCodes\RelationManagers\UsersRelationManager;
use App\Filament\Resources\Users\Pages\ListUsers;
use App\Models\Entitlement;
use App\Models\Payment;
use App\Models\Plan;
use App\Models\PurchaseLog;
use App\Models\ReferralCode;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Livewire\Features\SupportTesting\Testable;
use Livewire\Livewire;
use OpenSpout\Reader\XLSX\Reader;
use Tests\TestCase;

/** Admin → Referral codes: make codes for MRs, and see who each one brought. */
class ReferralCodeAdminTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
        $this->actingAs(User::where('is_admin', true)->firstOrFail());
    }

    private function user(string $name, ?ReferralCode $code, array $ent): User
    {
        $user = User::create(['name' => $name, 'email' => Str::slug($name).'@example.com', 'phone' => '9876543210',
            'password' => 'secret-password', 'referral_code_id' => $code?->id]);
        Entitlement::create(['device_id' => $name, 'user_id' => $user->id] + $ent);

        return $user;
    }

    /** @return array<string, User> */
    private function usersOf(ReferralCode $code): array
    {
        $plan = fn (string $period, string $source, $expiry): array => [
            'plan_id' => Plan::where('product_id', "premium_{$period}")->value('id'), 'product_id' => "premium_{$period}",
            'source' => $source, 'status' => 'active', 'expiry_time' => $expiry,
        ];
        $users = [
            'trial' => $this->user('=On Trial', $code, ['source' => 'trial', 'trial_ends_at' => now()->addDays(5)]),
            'trialOver' => $this->user('Trial Over', $code, ['source' => 'trial', 'trial_ends_at' => now()->subDay()]),
            'playYearly' => $this->user('Play Yearly', $code, $plan('yearly', 'google_play', now()->addYear())),
            'playMonthlyOver' => $this->user('Play Monthly Over', $code, $plan('monthly', 'google_play', now()->subDay())),
            'razorpayMonthly' => $this->user('Razorpay Monthly', $code, $plan('monthly', 'razorpay', now()->addMonth())),
            'givenFree' => $this->user('Given Free', $code, $plan('yearly', 'manual', now()->addYear())),
        ];
        Payment::create(['device_id' => 'pc', 'user_id' => $users['razorpayMonthly']->id, 'amount' => 99, 'status' => 'paid']);

        return $users;
    }

    public function test_the_menu_has_referral_codes_and_generates_different_codes(): void
    {
        $this->get('/admin')->assertOk()->assertSee('/admin/referral-codes');
        $this->get('/admin/referral-codes')->assertOk()->assertSee('No referral codes yet');
        Livewire::test(ListReferralCodes::class)->callAction('generate', ['count' => 30])->assertHasNoActionErrors();

        $codes = ReferralCode::pluck('code');
        $this->assertCount(30, $codes->unique());
        $codes->each(fn (string $code) => $this->assertMatchesRegularExpression('/^MB[2-9A-HJKMNP-Z]{4}$/', $code));
        Livewire::test(ListReferralCodes::class)->callAction('generate', ['count' => 0])->assertHasActionErrors(['count']);
    }

    public function test_the_admin_can_type_a_code_of_their_own(): void
    {
        Livewire::test(ListReferralCodes::class)->callAction('add', ['code' => ' ravi-47 '])->assertHasNoActionErrors();
        $this->assertSame(['RAVI47'], ReferralCode::pluck('code')->all());

        // Already there (however it is typed), too short, too long, or odd signs.
        foreach (['Ravi 47', 'AB1', str_repeat('A', 21), 'RAVI@47', '----', ''] as $bad) {
            Livewire::test(ListReferralCodes::class)->callAction('add', ['code' => $bad])->assertHasActionErrors(['code']);
        }
        $this->assertSame(1, ReferralCode::count());
    }

    public function test_each_code_counts_its_signups_trials_and_bought_plans(): void
    {
        $code = ReferralCode::create(['code' => 'MB7K4P']);
        $unused = ReferralCode::create(['code' => 'MB2222']);
        $users = $this->usersOf($code);
        $other = $this->user('No Code', null, ['source' => 'trial', 'trial_ends_at' => now()->addDays(5)]);

        $list = Livewire::test(ListReferralCodes::class);
        // A plan that ended still counts as bought; one given free does not.
        foreach (['users_count' => 6, 'trial_count' => 1, 'monthly_count' => 2, 'yearly_count' => 1] as $column => $count) {
            $list->assertTableColumnStateSet($column, $count, $code)->assertTableColumnStateSet($column, 0, $unused);
        }

        $this->get("/admin/referral-codes/{$code->id}")->assertOk()->assertSee('MB7K4P');
        Livewire::test(UsersRelationManager::class, ['ownerRecord' => $code, 'pageClass' => ViewReferralCode::class])
            ->assertCanSeeTableRecords($users)->assertCanNotSeeTableRecords([$other])
            ->assertTableColumnStateSet('plan', 'yearly', $users['playYearly'])
            ->assertTableColumnStateSet('plan', 'trial', $users['trial'])
            ->filterTable('plan', 'trial')
            ->assertCanSeeTableRecords([$users['trial']])->assertCanNotSeeTableRecords([$users['playYearly']]);

        Livewire::test(ListUsers::class)->filterTable('referralCode', $code->id)->filterTable('plan', 'monthly')
            ->assertCanSeeTableRecords([$users['razorpayMonthly']])
            ->assertCanNotSeeTableRecords([$other, $users['playYearly']]);
    }

    public function test_a_code_can_be_switched_off_or_given_to_a_user_later(): void
    {
        $code = ReferralCode::create(['code' => 'MB7K4P']);
        $user = $this->user('Forgot Code', null, ['source' => 'trial']);
        Livewire::test(ListUsers::class)->callTableAction('setReferralCode', $user, ['referral_code_id' => $code->id])
            ->assertHasNoTableActionErrors();
        $this->assertSame($code->id, $user->fresh()->referral_code_id);

        Livewire::test(ListReferralCodes::class)->call('updateTableColumnState', 'is_active', (string) $code->id, false);
        $this->assertFalse($code->fresh()->is_active);
        $this->assertSame($code->id, $user->fresh()->referral_code_id, 'its users stay counted');
    }

    public function test_only_codes_nobody_used_can_be_deleted(): void
    {
        [$one, $two, $three, $used] = ReferralCode::generate(4)->all();
        $user = $this->user('Has Code', $used, ['source' => 'trial']);

        Livewire::test(ListReferralCodes::class)
            ->assertTableActionHidden('delete', $used)
            ->callTableAction('delete', $one);
        $this->assertModelMissing($one);

        // Even if a used code is in the selection (someone signed up meanwhile).
        Livewire::test(ListReferralCodes::class)->callTableBulkAction('delete', [$two, $three, $used]);
        $this->assertModelMissing($two);
        $this->assertModelMissing($three);
        $this->assertModelExists($used);
        $this->assertFalse($used->delete());
        $this->assertSame($used->id, $user->fresh()->referral_code_id);
    }

    /** @return array<string, array<int, array>> sheet name => rows; deletes the file */
    private function sheets(string $path): array
    {
        $reader = new Reader;
        $reader->open($path);
        $sheets = [];
        foreach ($reader->getSheetIterator() as $sheet) {
            foreach ($sheet->getRowIterator() as $row) {
                $sheets[$sheet->getName()][] = $row->toArray();
            }
        }
        $reader->close();
        unlink($path);

        return $sheets;
    }

    /** The names in the file the page's export button downloads. */
    private function exported(Testable $page, array $data = []): array
    {
        return $this->downloaded($page->callAction('export', $data + ['by' => 'signup', 'from' => null, 'to' => null])
            ->assertHasNoActionErrors());
    }

    /** The names in the file [$page] has just sent. */
    private function downloaded(Testable $page): array
    {
        $page->assertFileDownloaded();
        $path = tempnam(sys_get_temp_dir(), 'ref');
        file_put_contents($path, base64_decode(data_get($page->effects, 'download.content')));

        return array_column(array_slice($this->sheets($path)['Users'], 1), 1);
    }

    public function test_one_codes_users_are_exported_for_chosen_dates(): void
    {
        $code = ReferralCode::create(['code' => 'MB7K4P']);
        $users = $this->usersOf($code);
        $this->user('No Code', null, ['source' => 'trial']);
        $page = fn () => Livewire::test(ViewReferralCode::class, ['record' => $code->id]);
        $this->assertCount(6, $this->exported($page()));

        // Signed up on the first and the last day of the range: both count.
        User::query()->update(['created_at' => '2026-01-01 10:00:00']);
        $users['trial']->forceFill(['created_at' => '2026-11-01 00:00:00'])->save();
        $users['givenFree']->forceFill(['created_at' => '2026-11-30 23:30:00'])->save();
        $this->assertSame(['=On Trial', 'Given Free'], $this->exported($page(), ['from' => '2026-11-01', 'to' => '2026-11-30']));

        // Bought in November, whenever they signed up. Play renews under the
        // same token, so the date stays that of the purchase.
        $users['playYearly']->entitlement->update(['purchase_token' => 'tok']);
        foreach (['2026-11-10' => 'active', '2026-12-10' => 'active', '2026-10-01' => 'invalid'] as $day => $result) {
            PurchaseLog::create(['device_id' => 'rtdn', 'purchase_token' => 'tok', 'event' => 'rtdn', 'result' => $result])
                ->forceFill(['created_at' => $day])->save();
        }
        Payment::where('user_id', $users['razorpayMonthly']->id)->update(['created_at' => '2026-11-20']);
        $november = ['by' => 'bought', 'from' => '2026-11-01', 'to' => '2026-11-30'];
        $this->assertSame(['Play Yearly', 'Razorpay Monthly'], $this->exported($page(), $november));
        $this->assertSame([], $this->exported($page(), ['from' => '2026-12-01', 'to' => null] + $november));

        $page()->callAction('export', ['by' => 'signup', 'from' => '2026-11-30', 'to' => '2026-11-01'])->assertHasActionErrors(['to']);
    }

    public function test_only_the_ticked_codes_are_exported(): void
    {
        [$a, $b, $c] = ReferralCode::generate(3)->all();
        $this->user('User A', $a, ['source' => 'trial']);
        $this->user('User B', $b, ['source' => 'trial'])->forceFill(['created_at' => '2026-01-05'])->save();
        $this->user('User C', $c, ['source' => 'trial']);
        $this->user('No Code', null, ['source' => 'trial']);
        $export = fn (array $codes, ?string $to = null) => $this->downloaded(Livewire::test(ListReferralCodes::class)
            ->callTableBulkAction('exportSelected', $codes, ['by' => 'signup', 'from' => null, 'to' => $to])
            ->assertHasNoTableBulkActionErrors());

        $this->assertSame(['User A', 'User B'], $export([$a, $b]));
        $this->assertSame(['User C'], $export([$c]));
        $this->assertSame(['User B'], $export([$a, $b, $c], '2026-01-31'));
    }

    public function test_the_users_page_exports_only_what_its_filters_show(): void
    {
        $code = ReferralCode::create(['code' => 'MB7K4P']);
        $this->usersOf($code);
        $this->user('No Code', null, ['source' => 'trial', 'trial_ends_at' => now()->addDays(5)]);

        $this->assertContains('No Code', $this->exported(Livewire::test(ListUsers::class)));
        $this->assertSame(['=On Trial', 'No Code'], $this->exported(Livewire::test(ListUsers::class)->filterTable('plan', 'trial')));
        $this->assertSame(['=On Trial'], $this->exported(
            Livewire::test(ListUsers::class)->filterTable('plan', 'trial')->filterTable('referralCode', $code->id)));
        $this->assertSame(['No Code'], $this->exported(Livewire::test(ListUsers::class)->searchTable('no-code@example.com')));
    }

    public function test_excel_export_has_the_codes_and_their_users(): void
    {
        $code = ReferralCode::create(['code' => 'MB7K4P']);
        $this->usersOf($code);
        Livewire::test(ListReferralCodes::class)->callAction('export')->assertFileDownloaded();

        $path = tempnam(sys_get_temp_dir(), 'ref');
        ListReferralCodes::writeExcel($path);
        $sheets = $this->sheets($path);

        $this->assertSame(['MB7K4P', 6, 1, 2, 1, 'Yes'], array_slice($sheets['Codes'][1], 0, 6));
        $this->assertCount(7, $sheets['Users']);
        // Stays text, so Excel does not run a name as a formula.
        $this->assertSame(['MB7K4P', '=On Trial', '9876543210', 'on-trial@example.com', 'Free trial'],
            array_slice($sheets['Users'][1], 0, 5));
    }
}
