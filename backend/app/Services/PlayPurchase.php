<?php

namespace App\Services;

use Carbon\Carbon;

/** What Google Play says about one purchase token (GooglePlayVerifier). */
final class PlayPurchase
{
    public function __construct(
        /** Google knows the purchase and it is not still pending. */
        public readonly bool $valid,
        public readonly ?string $productId,
        public readonly string $purchaseToken,
        /** The plan gives access right now. */
        public readonly bool $hasAccess,
        /** When access ends; null for a one-time (lifetime) product. */
        public readonly ?Carbon $expiry,
        public readonly string $status,
        /** obfuscatedExternalAccountId the app set when buying. */
        public readonly ?string $accountId,
        /** The subscription this one replaced (upgrade, downgrade, resubscribe). */
        public readonly ?string $linkedPurchaseToken,
        public readonly bool $subscription,
    ) {}

    public static function invalid(string $status): self
    {
        return new self(false, null, '', false, null, $status, null, null, true);
    }
}
