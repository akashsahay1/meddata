<?php

namespace App\Services;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use RuntimeException;

/**
 * An OAuth access token for a Google Cloud service account (the JSON key
 * file set in GOOGLE_PLAY_CREDENTIALS), for the Google Play Developer API.
 * Signs a JWT with the account's private key and swaps it for a token at
 * Google's token endpoint (the "JWT bearer" grant); the token is cached
 * until shortly before it expires.
 */
class GoogleServiceAccount
{
    public const SCOPE = 'https://www.googleapis.com/auth/androidpublisher';

    /** @param  ?string  $keyPath  defaults to services.google_play.credentials */
    public function __construct(private readonly ?string $keyPath = null) {}

    /** Whether a readable key file is configured. */
    public function configured(): bool
    {
        $path = $this->path();

        return $path !== '' && is_readable($path);
    }

    private function path(): string
    {
        return (string) ($this->keyPath ?? config('services.google_play.credentials'));
    }

    public function accessToken(): string
    {
        $key = $this->key();
        $cacheKey = 'google-play-token:'.sha1($key['client_email']);

        $cached = Cache::get($cacheKey);
        if (is_string($cached) && $cached !== '') {
            return $cached;
        }

        $tokenUri = $key['token_uri'] ?? 'https://oauth2.googleapis.com/token';
        $now = time();
        $jwt = $this->jwt([
            'iss' => $key['client_email'],
            'scope' => self::SCOPE,
            'aud' => $tokenUri,
            'iat' => $now,
            'exp' => $now + 3600,
        ], $key['private_key']);

        $res = Http::asForm()->timeout(20)->post($tokenUri, [
            'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
            'assertion' => $jwt,
        ]);
        $token = $res->json('access_token');
        if (! $res->successful() || ! is_string($token) || $token === '') {
            throw new RuntimeException('Google refused the service account: HTTP '.$res->status());
        }

        $ttl = max(60, (int) $res->json('expires_in', 3600) - 300);
        Cache::put($cacheKey, $token, $ttl);

        return $token;
    }

    /** @return array{client_email: string, private_key: string, token_uri?: string} */
    private function key(): array
    {
        if (! $this->configured()) {
            throw new RuntimeException('GOOGLE_PLAY_CREDENTIALS is not set or the file cannot be read.');
        }
        $key = json_decode((string) file_get_contents($this->path()), true);
        if (! is_array($key) || empty($key['client_email']) || empty($key['private_key'])) {
            throw new RuntimeException('GOOGLE_PLAY_CREDENTIALS is not a service-account key file.');
        }

        return $key;
    }

    private function jwt(array $claims, string $privateKey): string
    {
        $segments = [
            self::base64url(json_encode(['alg' => 'RS256', 'typ' => 'JWT'])),
            self::base64url(json_encode($claims)),
        ];
        $signature = '';
        if (! openssl_sign(implode('.', $segments), $signature, $privateKey, OPENSSL_ALGO_SHA256)) {
            throw new RuntimeException('Could not sign with the service account key.');
        }
        $segments[] = self::base64url($signature);

        return implode('.', $segments);
    }

    private static function base64url(string $data): string
    {
        return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
    }
}
