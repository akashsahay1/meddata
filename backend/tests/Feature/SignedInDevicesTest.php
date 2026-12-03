<?php

namespace Tests\Feature;

use App\Filament\Resources\Users\Pages\EditUser;
use App\Models\ApiToken;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Livewire\Livewire;
use Tests\TestCase;

/**
 * A lost phone: the owner sees every device signed in to the account and
 * signs that one out from any other device (or we do, from the admin panel).
 */
class SignedInDevicesTest extends TestCase
{
    use RefreshDatabase;

    private function login(string $platform, string $device): string
    {
        return $this->postJson('/api/v1/auth/login', [
            'email' => 'owner@shop.in', 'password' => 'secret123', 'device_id' => $device, 'platform' => $platform,
        ])->assertOk()->json('token');
    }

    public function test_the_owner_sees_their_devices_and_signs_the_lost_phone_out(): void
    {
        $this->seed(DatabaseSeeder::class);
        User::factory()->create(['email' => 'owner@shop.in', 'password' => 'secret123', 'is_admin' => false]);
        $phone = $this->login('Android', 'phone-1');
        $pc = $this->login('Windows', 'pc-1');

        $devices = $this->withToken($pc)->getJson('/api/v1/auth/devices')->assertOk()->json('devices');
        $this->assertSame([['Windows', true], ['Android', false]],
            array_map(fn ($d) => [$d['platform'], $d['current']], $devices));
        $this->assertArrayHasKey('last_used_at', $devices[0]);
        $this->assertArrayNotHasKey('token', $devices[0]);

        // The PC signs the phone out: the phone's token stops working at once.
        $phoneId = $devices[1]['id'];
        $this->withToken($pc)->deleteJson("/api/v1/auth/devices/{$phoneId}")->assertOk();
        $this->app['auth']->forgetGuards();
        $this->withToken($phone)->getJson('/api/v1/auth/me')->assertUnauthorized();
        $this->withToken($pc)->getJson('/api/v1/auth/me')->assertOk();

        // Someone else's device: not found, nothing signed out.
        $other = User::factory()->create(['is_admin' => false]);
        $otherToken = $other->issueToken('app');
        $otherId = ApiToken::where('user_id', $other->id)->value('id');
        $this->withToken($pc)->deleteJson("/api/v1/auth/devices/{$otherId}")->assertNotFound();
        $this->withToken($otherToken)->getJson('/api/v1/auth/me')->assertOk();
    }

    public function test_the_admin_signs_a_user_out_everywhere(): void
    {
        $this->seed(DatabaseSeeder::class);
        $user = User::factory()->create(['is_admin' => false]);
        $user->issueToken('app');
        $user->issueToken('app');
        $this->actingAs(User::where('is_admin', true)->firstOrFail());

        Livewire::test(EditUser::class, ['record' => $user->getRouteKey()])
            ->callAction('signOutEverywhere')->assertHasNoActionErrors();
        $this->assertSame(0, ApiToken::where('user_id', $user->id)->count());
    }

    public function test_the_upgrade_adds_the_columns_to_a_live_database(): void
    {
        Schema::table('api_tokens', fn ($t) => $t->dropColumn(['device_id', 'platform']));
        $migration = require database_path('migrations/2026_12_04_000001_add_device_to_api_tokens.php');
        $migration->up();
        $migration->up();
        $this->assertTrue(Schema::hasColumns('api_tokens', ['device_id', 'platform']));
        $this->assertSame(0, DB::table('api_tokens')->count());
    }
}
