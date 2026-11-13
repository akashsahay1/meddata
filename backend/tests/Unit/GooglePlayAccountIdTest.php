<?php

namespace Tests\Unit;

use App\Services\GooglePlayVerifier;
use PHPUnit\Framework\TestCase;

/**
 * The app sends this id to Google Play with a purchase and the server checks
 * it: both must work it out the same way. app/test/subscription_service_test.dart
 * checks the same value.
 */
class GooglePlayAccountIdTest extends TestCase
{
    public function test_the_account_id_matches_the_app(): void
    {
        $this->assertSame(
            'aff4e1547ce7185a1043eb3afb923a345be7ccecc6d1f04fd66d254c9b11bb8b',
            GooglePlayVerifier::accountId(42),
        );
        $this->assertSame(GooglePlayVerifier::accountId(42), GooglePlayVerifier::accountId('42'));
    }
}
