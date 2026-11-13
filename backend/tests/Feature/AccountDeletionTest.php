<?php

namespace Tests\Feature;

use App\Models\ApiToken;
use App\Models\Backup;
use App\Models\Bill;
use App\Models\Entitlement;
use App\Models\Product;
use App\Models\Shop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Tests\Feature\Concerns\AccountingHelpers;
use Tests\TestCase;

/** Google Play requires account deletion in the app and on the web. */
class AccountDeletionTest extends TestCase
{
    use AccountingHelpers;
    use RefreshDatabase;

    /** A user with a shop, stock, a bill, a backup file and a photo. */
    private function userWithData(): array
    {
        Storage::fake('local');
        $user = User::factory()->create(['is_admin' => false, 'password' => Hash::make('secret123')]);
        $token = $this->token($user);
        $this->shop($token);
        $this->bill($token, [$this->line($this->stock($token))])->assertCreated();

        Storage::put('backups/b1.json', '{}');
        Backup::create(['device_id' => 'phone', 'user_id' => $user->id, 'path' => 'backups/b1.json', 'size' => 2, 'medicine_count' => 1]);
        Storage::disk('local')->put('avatars/me.jpg', 'x');
        $user->forceFill(['avatar_path' => 'avatars/me.jpg'])->save();

        return [$user, $token];
    }

    private function assertAllGone(User $user): void
    {
        $this->assertNull(User::find($user->id));
        $this->assertSame(0, Shop::where('owner_user_id', $user->id)->count());
        $this->assertSame(0, Product::count());
        $this->assertSame(0, Bill::count());
        $this->assertSame(0, ApiToken::where('user_id', $user->id)->count());
        $this->assertSame(0, Entitlement::count());
        $this->assertSame(0, Backup::count());
        Storage::disk('local')->assertMissing('backups/b1.json');
        Storage::disk('local')->assertMissing('avatars/me.jpg');
    }

    public function test_the_app_deletes_the_account_and_all_its_shop_data(): void
    {
        [$user, $token] = $this->userWithData();
        $this->assertSame(1, Bill::count());

        $this->withToken($token)->deleteJson('/api/v1/auth/account', ['password' => 'secret123'])
            ->assertOk()->assertJson(['ok' => true]);

        $this->assertAllGone($user);
        $this->withToken($token)->getJson('/api/v1/auth/me')->assertUnauthorized();
    }

    public function test_a_wrong_password_deletes_nothing(): void
    {
        [$user, $token] = $this->userWithData();

        $this->withToken($token)->deleteJson('/api/v1/auth/account', ['password' => 'nope12345'])
            ->assertStatus(422);

        $this->assertNotNull(User::find($user->id));
        $this->assertSame(1, Bill::count());
        Storage::disk('local')->assertExists('avatars/me.jpg');
    }

    public function test_another_users_shop_is_left_alone(): void
    {
        [, $token] = $this->userWithData();
        $other = User::factory()->create(['is_admin' => false]);
        $otherToken = $this->token($other);
        $this->stock($otherToken);

        $this->withToken($token)->deleteJson('/api/v1/auth/account', ['password' => 'secret123'])->assertOk();

        $this->assertNotNull(User::find($other->id));
        $this->assertSame(1, Product::count());
        $this->withToken($otherToken)->getJson('/api/v1/auth/me')->assertOk();
    }

    public function test_the_delete_account_page_is_public_and_linked_from_the_footer(): void
    {
        $this->get('/')->assertOk()->assertSee('href="/delete-account"', false);
        $this->get('/delete-account')->assertOk()
            ->assertSee('<h1>Delete Your Account</h1>', false)
            ->assertSee('Profile → Delete account');
    }

    public function test_the_web_page_deletes_the_account_with_email_and_password(): void
    {
        [$user] = $this->userWithData();

        $this->post('/delete-account', ['email' => $user->email, 'password' => 'secret123', 'confirm' => '1'])
            ->assertRedirect('/delete-account');

        $this->assertAllGone($user);
        $this->followingRedirects()->get('/delete-account')->assertOk();
    }

    public function test_the_web_page_refuses_a_wrong_password_or_an_admin(): void
    {
        [$user] = $this->userWithData();
        $admin = User::factory()->create(['is_admin' => true, 'password' => Hash::make('secret123')]);

        $this->from('/delete-account')
            ->post('/delete-account', ['email' => $user->email, 'password' => 'wrong-pass', 'confirm' => '1'])
            ->assertRedirect('/delete-account')
            ->assertSessionHasErrors('email');
        $this->from('/delete-account')
            ->post('/delete-account', ['email' => $admin->email, 'password' => 'secret123', 'confirm' => '1'])
            ->assertSessionHasErrors('email');
        $this->from('/delete-account')
            ->post('/delete-account', ['email' => $user->email, 'password' => 'secret123'])
            ->assertSessionHasErrors('confirm');

        $this->assertNotNull(User::find($user->id));
        $this->assertNotNull(User::find($admin->id));
    }
}
