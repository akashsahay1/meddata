<?php

namespace App\Services;

use Carbon\Carbon;
use Illuminate\Http\Client\PendingRequest;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use RuntimeException;

/**
 * Checks Google Play purchases with the Google Play Developer API, signed in
 * as the service account in GOOGLE_PLAY_CREDENTIALS. Nothing the app sends is
 * trusted: the product, its state, its expiry and the account that bought it
 * all come from Google. Without credentials every purchase is refused.
 *
 * Subscriptions use purchases.subscriptionsv2; a one-time product (the
 * lifetime plan) uses purchases.products. A purchase not yet acknowledged
 * is acknowledged here, or Google refunds it after 3 days.
 */
class GooglePlayVerifier
{
    private const API = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/';

    /** Subscription states that still give access until the expiry time. */
    private const ACCESS_STATES = [
        'SUBSCRIPTION_STATE_ACTIVE',
        'SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
        'SUBSCRIPTION_STATE_CANCELED', // cancelled, but paid up to the expiry
    ];

    public function __construct(private readonly GoogleServiceAccount $account) {}

    /**
     * The id the app passes to Play as obfuscatedAccountId when buying, so a
     * purchase can only ever unlock the account that made it.
     */
    public static function accountId(int|string $userId): string
    {
        return hash('sha256', 'medikabiz:'.$userId);
    }

    public function configured(): bool
    {
        return $this->account->configured();
    }

    /** A subscription by its purchase token. */
    public function subscription(string $purchaseToken): PlayPurchase
    {
        if (! $this->configured()) {
            return PlayPurchase::invalid('unverified');
        }

        $res = $this->api()->get($this->base().'purchases/subscriptionsv2/tokens/'.rawurlencode($purchaseToken));
        if ($res->status() === 404 || $res->status() === 400 || $res->status() === 410) {
            return PlayPurchase::invalid('unknown');
        }
        if (! $res->successful()) {
            throw new RuntimeException('Google Play API: HTTP '.$res->status());
        }

        $sub = $res->json();
        $state = (string) ($sub['subscriptionState'] ?? '');
        $productId = null;
        $expiry = null;
        foreach ($sub['lineItems'] ?? [] as $item) {
            // Google sends UTC; dates are stored in the app's timezone.
            $time = isset($item['expiryTime'])
                ? Carbon::parse($item['expiryTime'])->setTimezone(config('app.timezone'))
                : null;
            if ($expiry === null || ($time && $time->greaterThan($expiry))) {
                $expiry = $time;
                $productId = $item['productId'] ?? $productId;
            }
        }
        $access = in_array($state, self::ACCESS_STATES, true) && $expiry?->isFuture();

        $purchase = new PlayPurchase(
            valid: $productId !== null && $state !== 'SUBSCRIPTION_STATE_PENDING',
            productId: $productId,
            purchaseToken: $purchaseToken,
            hasAccess: (bool) $access,
            // Without access the plan ends now, whatever date Play reports.
            expiry: $access ? $expiry : ($expiry && $expiry->isPast() ? $expiry : now()),
            status: self::statusOf($state),
            accountId: $sub['externalAccountIdentifiers']['obfuscatedExternalAccountId'] ?? null,
            linkedPurchaseToken: $sub['linkedPurchaseToken'] ?? null,
            subscription: true,
        );

        if ($purchase->valid && ($sub['acknowledgementState'] ?? '') === 'ACKNOWLEDGEMENT_STATE_PENDING') {
            $this->acknowledge($purchase);
        }

        return $purchase;
    }

    /** A one-time product (the lifetime plan) by its id and purchase token. */
    public function product(string $productId, string $purchaseToken): PlayPurchase
    {
        if (! $this->configured()) {
            return PlayPurchase::invalid('unverified');
        }

        $res = $this->api()->get($this->base().'purchases/products/'.rawurlencode($productId).'/tokens/'.rawurlencode($purchaseToken));
        if ($res->status() === 404 || $res->status() === 400 || $res->status() === 410) {
            return PlayPurchase::invalid('unknown');
        }
        if (! $res->successful()) {
            throw new RuntimeException('Google Play API: HTTP '.$res->status());
        }

        $p = $res->json();
        // purchaseState: 0 purchased, 1 cancelled (refunded), 2 pending.
        $state = (int) ($p['purchaseState'] ?? 2);
        $purchase = new PlayPurchase(
            valid: $state !== 2,
            productId: $productId,
            purchaseToken: $purchaseToken,
            hasAccess: $state === 0,
            expiry: null,
            status: match ($state) { 0 => 'active', 1 => 'refunded', default => 'pending' },
            accountId: $p['obfuscatedExternalAccountId'] ?? null,
            linkedPurchaseToken: null,
            subscription: false,
        );

        if ($state === 0 && (int) ($p['acknowledgementState'] ?? 1) === 0) {
            $this->acknowledge($purchase);
        }

        return $purchase;
    }

    /**
     * Stops a subscription renewing (the paid days stay). Google treats a
     * second cancel of the same purchase as done, so this is safe to repeat.
     */
    public function cancel(string $productId, string $purchaseToken): void
    {
        $res = $this->api()->post($this->base().'purchases/subscriptions/'.rawurlencode($productId)
            .'/tokens/'.rawurlencode($purchaseToken).':cancel', (object) []);
        if (! $res->successful()) {
            throw new RuntimeException('Google Play cancel failed: HTTP '.$res->status());
        }
    }

    private function acknowledge(PlayPurchase $purchase): void
    {
        $kind = $purchase->subscription ? 'subscriptions' : 'products';
        $res = $this->api()->post($this->base()."purchases/{$kind}/".rawurlencode((string) $purchase->productId)
            .'/tokens/'.rawurlencode($purchase->purchaseToken).':acknowledge', (object) []);
        // The app acknowledges too (completePurchase), so a failure here is
        // logged, not fatal: the purchase itself is real.
        if (! $res->successful()) {
            Log::warning('Google Play acknowledge failed', ['status' => $res->status(), 'product' => $purchase->productId]);
        }
    }

    private function api(): PendingRequest
    {
        return Http::withToken($this->account->accessToken())->acceptJson()->timeout(20);
    }

    private function base(): string
    {
        return self::API.rawurlencode((string) config('services.google_play.package_name')).'/';
    }

    private static function statusOf(string $state): string
    {
        return match ($state) {
            'SUBSCRIPTION_STATE_ACTIVE' => 'active',
            'SUBSCRIPTION_STATE_IN_GRACE_PERIOD' => 'grace',
            'SUBSCRIPTION_STATE_CANCELED' => 'canceled',
            'SUBSCRIPTION_STATE_ON_HOLD' => 'on_hold',
            'SUBSCRIPTION_STATE_PAUSED' => 'paused',
            'SUBSCRIPTION_STATE_PENDING' => 'pending',
            default => 'expired',
        };
    }
}
