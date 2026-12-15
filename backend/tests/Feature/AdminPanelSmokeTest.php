<?php

namespace Tests\Feature;

use App\Filament\Resources\Shops\Pages\ViewShop;
use App\Filament\Resources\Shops\RelationManagers\DevicesRelationManager;
use App\Filament\Resources\Shops\RelationManagers\ProductsRelationManager;
use App\Filament\Resources\Users\Pages\ListUsers;
use App\Filament\Widgets\ProductCategoryChart;
use App\Filament\Widgets\RecentShops;
use App\Filament\Widgets\ShopGrowthChart;
use App\Filament\Widgets\StatsOverview;
use App\Models\Batch;
use App\Models\Entitlement;
use App\Models\MedicineMaster;
use App\Models\Payment;
use App\Models\Plan;
use App\Models\Product;
use App\Models\Shop;
use App\Models\ShopDevice;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Livewire\Livewire;
use Tests\TestCase;

class AdminPanelSmokeTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    private function admin(): User
    {
        return User::where('is_admin', true)->firstOrFail();
    }

    /** A shop with a device, two products (one soft-deleted) and batches, plus a master row. */
    private function seedShop(): Shop
    {
        $owner = User::create([
            'name' => 'Shop Owner',
            'email' => 'owner@example.com',
            'password' => 'secret-password',
        ]);

        $shop = Shop::create(['owner_user_id' => $owner->id, 'name' => 'Sahay Medicals', 'phone' => '9999999999']);

        ShopDevice::create([
            'shop_id' => $shop->id,
            'user_id' => $owner->id,
            'device_uuid' => 'device-1',
            'name' => 'Counter phone',
            'platform' => 'android',
            'app_version' => '1.0.0',
            'last_sync_at' => now(),
        ]);

        $product = Product::create([
            'id' => (string) Str::uuid(),
            'shop_id' => $shop->id,
            'version' => 1,
            'name' => 'Paracetamol 500',
            'name_norm' => 'paracetamol 500',
            'category' => 'Analgesic',
        ]);
        Batch::create([
            'id' => (string) Str::uuid(),
            'shop_id' => $shop->id,
            'version' => 2,
            'product_id' => $product->id,
            'expiry_date' => now()->subDay()->toDateString(),
            'qty_units' => 20,
        ]);
        Batch::create([
            'id' => (string) Str::uuid(),
            'shop_id' => $shop->id,
            'version' => 4,
            'product_id' => $product->id,
            'expiry_date' => now()->subDay()->toDateString(),
            'qty_units' => 100,
        ])->delete();

        $deleted = Product::create([
            'id' => (string) Str::uuid(),
            'shop_id' => $shop->id,
            'version' => 3,
            'name' => 'Old product',
            'name_norm' => 'old product',
        ]);
        $deleted->delete();

        MedicineMaster::create([
            'name' => 'Paracetamol 500',
            'name_norm' => 'paracetamol 500',
            'source' => 'shop',
            'created_by_shop_id' => $shop->id,
        ]);

        return $shop;
    }

    // The site root was the admin login; it is now the public website and
    // the admin panel lives at /admin.
    public function test_the_website_is_the_site_root_and_admin_is_at_admin(): void
    {
        $this->get('/')
            ->assertOk()
            ->assertSee('The smarter way')
            ->assertSee('₹99')
            ->assertSee('medikabiz_logo_web.png')
            // A shared link shows the logo card (WhatsApp, Facebook, LinkedIn).
            ->assertSee('<meta property="og:image" content="http', false)
            ->assertSee('/images/og-medikabiz.png">', false)
            ->assertDontSee('Sign in')
            ->assertSee('googletagmanager.com/gtag/js?id=G-FL7K967QCK', false)
            ->assertSee('<meta name="google-site-verification" content="GJ0CwLJLGr9n9TeT35OKtUsKX2NIjEP6tMyoDI3a21c">', false)
            // Every "start" and plan button downloads the app (sign-up is in the app), not WhatsApp.
            ->assertDontSee('href="#contact">Start', false)
            ->assertSee('href="/get">Start free for 7 days', false)
            ->assertSee('href="/get">Choose yearly', false)
            // One QR code for every device, pointing at /get.
            ->assertSee('src="/images/qr-get-app.svg"', false)
            // iPhone: not out yet, so the badge is not a link.
            ->assertSee('<span class="store soon" aria-disabled="true">', false)
            ->assertSee('App Store')
            // The Android app is live on Google Play: both buttons link to it.
            ->assertDontSee('Coming soon on Google Play')
            ->assertSee('href="https://play.google.com/store/apps/details?id=com.medikabiz.app"', false);
        $this->assertSame(2, substr_count($this->get('/')->getContent(), 'play.google.com/store/apps/details?id=com.medikabiz.app'));
        $this->assertFileExists(public_path('images/og-medikabiz.png'));

        $this->get('/admin')->assertRedirect('/admin/login');
        $this->get('/admin/login')
            ->assertOk()
            ->assertSee('Sign in');
    }

    public function test_the_installation_guide_page_downloads_the_pdf(): void
    {
        $this->get('/')->assertSee('href="/installation-guide"', false);
        $this->get('/installation-guide')->assertOk()
            ->assertSee('<h1>Installation Guide</h1>', false)
            ->assertSee('Download Installation Guide')
            ->assertSee('href="/guide/Medikabiz-Installation-Guide.pdf?v=', false);
        $this->assertFileExists(public_path('guide/Medikabiz-Installation-Guide.pdf'));
        $this->assertFileExists(public_path('guide/cover.webp'));
    }

    public function test_the_about_page_says_who_is_behind_medikabiz(): void
    {
        $this->get('/')->assertSee('href="/about"', false);
        $this->get('/about')->assertSee('U85490UP2024NPL211720')->assertSee('767610555')
            ->assertSee('https://www.mca.gov.in', false);

        config(['legal.foundation.cin' => null, 'legal.foundation.duns' => null]);
        $this->get('/about')->assertOk()
            ->assertSee('About Medikabiz')
            ->assertSee('Yatharthvadi Foundation')->assertSee('src="/images/yatharthvadi-foundation.png"', false)
            ->assertSee('Section 8 company')->assertSee('Suryabhan Singh')
            ->assertSee('href="https://www.yatharthvadi.org/"', false)
            ->assertSee('googletagmanager.com/gtag/js?id=G-FL7K967QCK', false)
            // A number we don't have yet is left out, never a placeholder.
            ->assertDontSee('CIN')->assertDontSee('D-U-N-S');
    }

    // Razorpay and Indian data-protection rules expect these pages; each is
    // linked from the footer of every page.
    public function test_the_legal_pages_open_from_the_footer(): void
    {
        $pages = [
            '/privacy-policy' => 'Privacy Policy',
            '/terms' => 'Terms of Service',
            '/refund-policy' => 'Refund &amp; Cancellation Policy',
            '/delivery-policy' => 'Delivery Policy',
            '/cookie-policy' => 'Cookie Policy',
            '/disclaimer' => 'Disclaimer',
            '/contact' => 'Contact Us',
        ];
        // Footer (every page): Alok's line, the support inbox, social pages.
        $home = $this->get('/')->assertOk()->assertDontSee('Section 8')
            ->assertDontSee('src="/images/yatharthvadi-foundation.png"', false)
            ->assertSee('mailto:medikabiz@gmail.com', false)
            ->assertSee('href="https://www.instagram.com/medikabiz"', false)
            ->assertSee('href="https://www.youtube.com/@MedikaBiz"', false)
            // Social pages are icons under the logo, named for screen readers; the address is in
            // the Contact column, and the bottom line links to the foundation's website.
            ->assertSeeInOrder(['class="foot-social"',
                'class="social-facebook"', 'aria-label="Medikabiz on Facebook"', 'aria-label="Medikabiz on Instagram"',
                'aria-label="Medikabiz on LinkedIn"', 'aria-label="Medikabiz on YouTube"', 'foot-product',
                'mailto:medikabiz@gmail.com', 'class="foot-address">Yatharthvadi Foundation<br>Village Ganeshi Kheda', 'class="foot-legal"',
                'A venture of <a href="https://www.yatharthvadi.org/"'], false);
        $this->assertFileExists(public_path('images/yatharthvadi-foundation.png'));
        foreach ($pages as $path => $title) {
            $home->assertSee('href="'.$path.'"', false);
            $this->get($path)
                ->assertOk()
                ->assertSee("<h1>{$title}</h1>", false)
                ->assertSee('Medikabiz')
                // Google Analytics on every page; the provider is still Medikabiz.
                ->assertSee('googletagmanager.com/gtag/js?id=G-FL7K967QCK', false)
                ->assertDontSee('Section 8')
                ->assertSee('href="/privacy-policy"', false);
        }
        $this->get('/cookie-policy')->assertSee(config('session.cookie'))->assertSee('_ga');
        // The Android app sends usage to Google Analytics: the policy says so, and what it never sends.
        $this->get('/privacy-policy')->assertSee('Google Analytics for Firebase')
            ->assertSee('Never your stock, bills, customers or prices')->assertDontSee('no tracking');
        // The company's real details, no placeholders left.
        $this->get('/contact')->assertSee('Village Ganeshi Kheda')->assertDontSee('C/o ')->assertSee('Alok Singh');
        foreach (array_keys($pages) as $path) {
            // Outside scripts (the analytics tag has a []).
            $this->assertStringNotContainsString('[', preg_replace('#<script.*?</script>#s', '', $this->get($path)->getContent()), $path);
        }
    }

    // Alok (12 Dec 2026): a floating WhatsApp button for customer support on every page.
    public function test_every_website_page_has_the_floating_whatsapp_button(): void
    {
        $paths = ['/', '/about', '/installation-guide', '/privacy-policy', '/terms', '/refund-policy',
            '/delivery-policy', '/cookie-policy', '/disclaimer', '/contact', '/delete-account'];
        foreach ($paths as $path) {
            $html = $this->get($path)->assertOk()->getContent();
            $this->assertSame(1, substr_count($html, 'class="wa-float"'), $path);
            $this->assertStringContainsString(
                'class="wa-float" href="https://wa.me/917053792466?text=Hello%2C%20I%20need%20help%20with%20Medikabiz"', $html, $path);
            $this->assertStringContainsString('aria-label="Chat with us on WhatsApp"', $html, $path);
        }
    }

    // A wrong website link shows our own page (header, footer, way back home);
    // the app's API still answers a wrong path in JSON.
    public function test_unknown_website_page_shows_the_custom_404_page(): void
    {
        $html = $this->get('/no-such-page')->assertNotFound()->getContent();
        $this->assertStringContainsString("This page isn't here", html_entity_decode($html, ENT_QUOTES));
        $this->assertStringContainsString('<meta name="robots" content="noindex">', $html);
        $this->assertStringContainsString('href="/installation-guide"', $html);
        $this->assertSame(1, substr_count($html, 'class="wa-float"'));
        $this->assertStringNotContainsString('noindex', $this->get('/about')->getContent());

        $this->get('/api/v1/no-such-endpoint')->assertNotFound()->assertJsonStructure(['message']);
    }

    // The Users list says who is on a monthly or yearly plan, who is only on
    // the free trial, and what each has paid.
    public function test_users_list_shows_each_users_plan_and_what_they_paid(): void
    {
        $this->actingAs($this->admin());
        $monthly = Plan::where('product_id', 'premium_monthly')->firstOrFail();
        $yearly = Plan::where('product_id', 'premium_yearly')->firstOrFail();
        $monthly->update(['price' => 99]);
        $yearly->update(['price' => 999]);
        $make = function (string $name, array $ent): User {
            $user = User::create(['name' => $name, 'email' => Str::slug($name).'@example.com', 'password' => 'secret-password']);
            Entitlement::create(['device_id' => $name, 'user_id' => $user->id] + $ent);

            return $user;
        };
        $past = ['trial_started_at' => now()->subDays(40), 'trial_ends_at' => now()->subDays(33)];
        $play = $make('Play Yearly', $past + ['plan_id' => $yearly->id, 'product_id' => 'premium_yearly', 'source' => 'google_play',
            'status' => 'active', 'expiry_time' => now()->addYear()]);
        $razorpay = $make('Razorpay Monthly', $past + ['plan_id' => $monthly->id, 'product_id' => 'premium_monthly', 'source' => 'razorpay',
            'status' => 'active', 'expiry_time' => now()->addMonth()]);
        foreach (['paid' => 99, 'created' => 999, 'failed' => 999] as $status => $amount) {
            Payment::create(['device_id' => 'pc', 'user_id' => $razorpay->id, 'plan_id' => $monthly->id, 'amount' => $amount, 'status' => $status]);
        }
        Payment::create(['device_id' => 'pc', 'user_id' => $razorpay->id, 'plan_id' => $monthly->id, 'amount' => 49.5, 'status' => 'paid']);
        $trial = $make('On Trial', ['source' => 'trial', 'trial_started_at' => now(), 'trial_ends_at' => now()->addDays(7)]);
        $trialEnded = $make('Trial Over', $past + ['source' => 'trial']);
        // The stored status is stale until the app next asks: the date decides.
        $planEnded = $make('Plan Over', $past + ['plan_id' => $monthly->id, 'product_id' => 'premium_monthly', 'source' => 'google_play',
            'status' => 'active', 'expiry_time' => now()->subDay()]);
        $gift = $make('Given Free', $past + ['plan_id' => $yearly->id, 'product_id' => 'premium_yearly', 'source' => 'manual',
            'status' => 'active', 'expiry_time' => now()->addYear()]);

        $list = Livewire::test(ListUsers::class)->assertSuccessful();
        foreach ([
            [$play, 'yearly', '₹999.00 / year'], [$razorpay, 'monthly', '₹148.50'], [$trial, 'trial', '—'],
            [$trialEnded, 'trial_ended', '—'], [$planEnded, 'plan_ended', '₹99.00 / month'], [$gift, 'yearly', '₹0.00'],
            [$this->admin(), 'none', '—'],
        ] as [$user, $plan, $paid]) {
            $list->assertTableColumnStateSet('plan', $plan, $user)->assertTableColumnStateSet('paid', $paid, $user);
        }
        $list->assertSee('Yearly premium')->assertSee('Monthly premium')->assertSee('Free trial')
            ->assertSee('Google Play plan price')->assertSee('Total by Razorpay');

        $all = collect([$play, $razorpay, $trial, $trialEnded, $planEnded, $gift]);
        foreach ([
            'yearly' => [$play, $gift], 'monthly' => [$razorpay], 'trial' => [$trial], 'ended' => [$trialEnded, $planEnded],
        ] as $plan => $expected) {
            Livewire::test(ListUsers::class)->filterTable('plan', $plan)
                ->assertCanSeeTableRecords($expected)
                ->assertCanNotSeeTableRecords($all->reject(fn (User $u) => collect($expected)->contains($u)));
        }
    }

    public function test_dashboard_renders_with_shop_data(): void
    {
        $this->seedShop();
        $this->actingAs($this->admin());

        $this->get('/admin')->assertStatus(200);

        // Dashboard widgets are lazy-loaded, so render each one directly.
        Livewire::test(StatsOverview::class)
            ->assertSee('1 expired in stock')
            ->assertSee('Shops');
        Livewire::test(ShopGrowthChart::class)->assertSuccessful();
        Livewire::test(ProductCategoryChart::class)->assertSuccessful();
        Livewire::test(RecentShops::class)
            ->assertSee('Sahay Medicals')
            ->assertSee('owner@example.com')
            ->assertDontSee('Old product');
    }

    public function test_dashboard_renders_empty(): void
    {
        $this->actingAs($this->admin());

        $this->get('/admin')->assertStatus(200);
        Livewire::test(StatsOverview::class)->assertSee('0 expired in stock');
        Livewire::test(ShopGrowthChart::class)->assertSuccessful();
        Livewire::test(ProductCategoryChart::class)->assertSuccessful();
        Livewire::test(RecentShops::class)->assertSuccessful();
    }

    public function test_all_resource_index_pages_render(): void
    {
        $this->seedShop();
        $this->actingAs($this->admin());

        $indexes = [
            '/shops',
            '/medicine-master',
            '/plans',
            '/entitlements',
            '/devices',
            '/app-settings',
            '/backups',
            '/purchase-logs',
            '/coupons',
            '/payments',
            '/users',
        ];

        foreach ($indexes as $url) {
            $this->get("/admin{$url}")->assertStatus(200);
        }
    }

    public function test_shop_pages_show_real_data(): void
    {
        $shop = $this->seedShop();
        $this->actingAs($this->admin());

        $this->get('/admin/shops')
            ->assertStatus(200)
            ->assertSee('Sahay Medicals')
            ->assertSee('owner@example.com');

        $this->get("/admin/shops/{$shop->id}")
            ->assertStatus(200)
            ->assertSee('Sahay Medicals')
            ->assertSee('owner@example.com');

        // Relation managers are lazy-loaded, so render them directly.
        Livewire::test(DevicesRelationManager::class, ['ownerRecord' => $shop, 'pageClass' => ViewShop::class])
            ->assertSee('Counter phone')
            ->assertSee('1.0.0');
        Livewire::test(ProductsRelationManager::class, ['ownerRecord' => $shop, 'pageClass' => ViewShop::class])
            ->assertSee('Paracetamol 500')
            ->assertDontSee('Old product')
            ->assertCanSeeTableRecords(Product::where('name', 'Paracetamol 500')->get())
            ->assertTableColumnStateSet('batches_sum_qty_units', 20, Product::where('name', 'Paracetamol 500')->first())
            ->assertTableColumnStateSet('batches_count', 1, Product::where('name', 'Paracetamol 500')->first());

        // Read-only: no create/edit routes.
        $this->get('/admin/shops/create')->assertStatus(404);
        $this->get("/admin/shops/{$shop->id}/edit")->assertStatus(404);
    }

    public function test_medicine_master_list_searches(): void
    {
        $this->seedShop();
        $this->actingAs($this->admin());

        $this->get('/admin/medicine-master?search=parac')
            ->assertStatus(200)
            ->assertSee('Paracetamol 500');

        $this->get('/admin/medicine-master/create')->assertStatus(404);
    }

    public function test_all_resource_create_pages_render(): void
    {
        $this->actingAs($this->admin());

        $creates = [
            '/plans/create',
            '/devices/create',
            '/app-settings/create',
            '/backups/create',
            '/purchase-logs/create',
            '/coupons/create',
            '/users/create',
        ];

        foreach ($creates as $url) {
            $this->get("/admin{$url}")->assertStatus(200);
        }
    }
}
