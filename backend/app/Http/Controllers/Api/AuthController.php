<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Mail\AdminNewUserMail;
use App\Mail\PasswordResetMail;
use App\Mail\WelcomeMail;
use App\Models\ApiToken;
use App\Models\AppSetting;
use App\Models\ReferralCode;
use App\Models\User;
use App\Services\AccountDeletionService;
use App\Services\EntitlementService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\Validation\Rules\Password;
use Symfony\Component\HttpFoundation\Response;

class AuthController extends Controller
{
    /** Reset code lifetime and the max number of verification attempts allowed. */
    private const RESET_TTL_MINUTES = 15;

    private const RESET_MAX_ATTEMPTS = 5;

    public function __construct(
        private readonly EntitlementService $entitlements,
    ) {}

    /**
     * POST /auth/register
     * Create an app user, ensure a one-time trial entitlement, issue a token.
     */
    public function register(Request $request): JsonResponse
    {
        if (is_string($request->input('phone'))) {
            $request->merge(['phone' => self::normalisePhone($request->input('phone'))]);
        }
        if (is_string($request->input('referral_code'))) {
            $request->merge(['referral_code' => ReferralCode::normalise($request->input('referral_code')) ?: null]);
        }

        $data = $request->validate([
            'name' => ['required', 'string', 'max:255'],
            'email' => ['required', 'email', 'max:255', 'unique:users,email'],
            'password' => ['required', 'string', Password::min(8)],
            'phone' => ['required', 'string', 'regex:/^[6-9][0-9]{9}$/'],
            // The app refuses to sign up until "I agree" is ticked and then
            // sends true. Older app versions leave it out and still sign up.
            'terms_accepted' => ['sometimes', 'accepted'],
            // Optional, but a code that is typed must be one we made and still on.
            'referral_code' => ['bail', 'nullable', 'string', 'max:20', Rule::exists('referral_codes', 'code')->where('is_active', true)],
            'device_id' => ['nullable', 'string', 'max:255'],
            'platform' => ['nullable', 'string', 'max:32'],
        ], [
            'phone.required' => 'Enter your mobile number.',
            'phone.regex' => 'Enter a 10-digit mobile number.',
            'terms_accepted.accepted' => 'Please agree to the Terms of use.',
            'referral_code' => 'This referral code is not right. Check it or leave it empty.',
        ]);

        // is_admin is intentionally NOT taken from input; new API users are never admins.
        $user = new User;
        $user->name = $data['name'];
        $user->email = $data['email'];
        $user->phone = $data['phone'];
        $user->password = Hash::make($data['password']);
        $user->is_admin = false;
        // Touched only when a code was typed, so sign-up without one works
        // even if this file reaches the server before its migration has run.
        if (isset($data['referral_code'])) {
            $user->referral_code_id = ReferralCode::where('code', $data['referral_code'])->value('id');
        }
        $user->save();

        $ent = $this->entitlements->ensureTrial($user, $data['device_id'] ?? null);
        $payload = $this->entitlements->payload($ent);
        $token = $user->issueToken('app', $data['device_id'] ?? null, $data['platform'] ?? null);

        $this->sendWelcomeEmails($user, $payload);

        return response()->json([
            'token' => $token,
            'user' => $this->userPayload($user),
            'entitlement' => $payload,
        ], 201);
    }

    /**
     * POST /auth/login
     * Verify credentials, ensure the (one-time) trial, issue a token.
     */
    public function login(Request $request): JsonResponse
    {
        $data = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required', 'string'],
            'device_id' => ['nullable', 'string', 'max:255'],
            'platform' => ['nullable', 'string', 'max:32'],
        ]);

        $user = User::where('email', $data['email'])->first();

        if (! $user || ! Hash::check($data['password'], $user->password)) {
            return response()->json(['message' => 'Invalid credentials'], 422);
        }

        $ent = $this->entitlements->ensureTrial($user, $data['device_id'] ?? null);
        $token = $user->issueToken('app', $data['device_id'] ?? null, $data['platform'] ?? null);

        return response()->json([
            'token' => $token,
            'user' => $this->userPayload($user),
            'entitlement' => $this->entitlements->payload($ent),
        ]);
    }

    /**
     * POST /auth/logout (auth.token)
     * Revoke the bearer token used for this request.
     */
    public function logout(Request $request): JsonResponse
    {
        $token = $request->attributes->get('api_token');
        if ($token instanceof ApiToken) {
            $token->delete();
        }

        return response()->json(['ok' => true]);
    }

    /**
     * GET /auth/devices (auth.token)
     * Every device signed in to this account, last used first; the one
     * asking is marked `current`.
     */
    public function devices(Request $request): JsonResponse
    {
        $current = $request->attributes->get('api_token');

        return response()->json(['devices' => $request->user()->tokens()
            ->orderByRaw('id = ? DESC', [$current?->id])
            ->orderByDesc('last_used_at')->orderByDesc('id')
            ->get()
            ->map(fn (ApiToken $t) => [
                'id' => $t->id,
                'platform' => $t->platform,
                'device_id' => $t->device_id,
                'signed_in_at' => $t->created_at?->toIso8601String(),
                'last_used_at' => $t->last_used_at?->toIso8601String(),
                'current' => $t->id === $current?->id,
            ])->all()]);
    }

    /**
     * DELETE /auth/devices/{id} (auth.token)
     * Sign one of this account's devices out (a lost phone): its token stops
     * working at once.
     */
    public function signOutDevice(Request $request, int $id): JsonResponse
    {
        $request->user()->tokens()->whereKey($id)->firstOrFail()->delete();

        return response()->json(['ok' => true]);
    }

    /**
     * GET /auth/me (auth.token)
     * Return the authenticated user + current entitlement.
     */
    public function me(Request $request): JsonResponse
    {
        $user = $request->user();
        // A Razorpay payment whose browser never came back starts here.
        app(\App\Services\OrderPaymentService::class)->reconcile($user);
        $ent = $this->entitlements->forUser($user);

        return response()->json([
            'user' => $this->userPayload($user),
            'entitlement' => $this->entitlements->payload($ent),
        ]);
    }

    /**
     * PATCH /auth/profile (auth.token)
     * Update the authenticated user's name and/or email.
     */
    public function updateProfile(Request $request): JsonResponse
    {
        $user = $request->user();

        $data = $request->validate([
            'name' => ['sometimes', 'required', 'string', 'max:255'],
            'email' => ['sometimes', 'required', 'email', 'max:255', 'unique:users,email,'.$user->id],
            'phone' => ['sometimes', 'nullable', 'string', 'max:32'],
        ]);

        $user->fill($data);
        $user->save();

        return response()->json(['ok' => true, 'user' => $this->userPayload($user)]);
    }

    /**
     * POST /auth/avatar (auth.token)
     * Upload (or replace) the user's profile photo. Stored on the private
     * local disk and served by showAvatar(), so no storage:link is needed.
     */
    public function uploadAvatar(Request $request): JsonResponse
    {
        $request->validate([
            'avatar' => ['required', 'image', 'mimes:jpg,jpeg,png,webp', 'max:5120'],
        ]);

        $user = $request->user();
        $file = $request->file('avatar');
        $name = $user->id.'_'.Str::random(24).'.'.$file->extension();
        $file->storeAs('avatars', $name, 'local');

        $old = $user->avatar_path;
        $user->avatar_path = 'avatars/'.$name;
        $user->save();
        if ($old) {
            Storage::disk('local')->delete($old);
        }

        return response()->json(['ok' => true, 'user' => $this->userPayload($user)]);
    }

    /**
     * DELETE /auth/avatar (auth.token)
     * Remove the user's profile photo.
     */
    public function deleteAvatar(Request $request): JsonResponse
    {
        $user = $request->user();
        if ($user->avatar_path) {
            Storage::disk('local')->delete($user->avatar_path);
            $user->avatar_path = null;
            $user->save();
        }

        return response()->json(['ok' => true, 'user' => $this->userPayload($user)]);
    }

    /**
     * GET /avatars/{file} (public)
     * Serve a stored profile photo. Names carry a random token, so they
     * aren't guessable from the user id.
     */
    public function showAvatar(string $file): Response
    {
        if (! preg_match('/^\d+_[A-Za-z0-9]{24}\.(jpg|jpeg|png|webp)$/', $file)) {
            abort(404);
        }
        $path = 'avatars/'.$file;
        if (! Storage::disk('local')->exists($path)) {
            abort(404);
        }

        return response()->file(Storage::disk('local')->path($path), [
            'Cache-Control' => 'public, max-age=31536000, immutable',
        ]);
    }

    /**
     * POST /auth/change-password (auth.token)
     * Change the password for a logged-in user; requires the current password.
     * Revokes all other tokens so other sessions are logged out.
     */
    public function changePassword(Request $request): JsonResponse
    {
        $user = $request->user();

        $data = $request->validate([
            'current_password' => ['required', 'string'],
            'password' => ['required', 'string', Password::min(8), 'different:current_password'],
        ]);

        if (! Hash::check($data['current_password'], $user->password)) {
            return response()->json(['message' => 'Current password is incorrect.'], 422);
        }

        $user->update(['password' => Hash::make($data['password'])]);

        // Keep the current token, drop the rest.
        $current = $request->attributes->get('api_token');
        $user->tokens()->when($current instanceof ApiToken, fn ($q) => $q->where('id', '!=', $current->id))->delete();

        return response()->json(['ok' => true]);
    }

    /**
     * DELETE /auth/account (auth.token)
     * Delete the account and all its shop data, after checking the password
     * again. Google Play requires this in the app. Admin accounts can't be
     * deleted here.
     */
    public function deleteAccount(Request $request, AccountDeletionService $deletion): JsonResponse
    {
        $user = $request->user();

        $data = $request->validate([
            'password' => ['required', 'string'],
        ]);

        if (! Hash::check($data['password'], $user->password)) {
            return response()->json(['message' => 'Wrong password.'], 422);
        }
        if ($user->is_admin) {
            return response()->json(['message' => 'An admin account can only be removed from the admin panel.'], 403);
        }

        $deletion->delete($user);

        return response()->json(['ok' => true]);
    }

    /**
     * POST /auth/forgot-password
     * Always returns a generic message. When a user exists, store a 6-digit
     * code (15 min TTL, attempt-capped) and email it. The code is only ever
     * echoed back (dev_code) in the local environment for testing.
     */
    public function forgotPassword(Request $request): JsonResponse
    {
        $data = $request->validate([
            'email' => ['required', 'email'],
        ]);

        $generic = [
            'ok' => true,
            'message' => 'If the email exists, a reset code was sent.',
        ];

        $user = User::where('email', $data['email'])->first();
        if (! $user) {
            return response()->json($generic);
        }

        $code = str_pad((string) random_int(0, 999999), 6, '0', STR_PAD_LEFT);

        DB::table('password_reset_codes')->where('email', $data['email'])->delete();
        DB::table('password_reset_codes')->insert([
            'email' => $data['email'],
            'code' => $code,
            'attempts' => 0,
            'expires_at' => now()->addMinutes(self::RESET_TTL_MINUTES),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $this->safeMail(fn () => Mail::to($data['email'])->send(new PasswordResetMail($code, self::RESET_TTL_MINUTES)));

        // Only expose the code in local dev and automated tests, never in staging/production.
        if (app()->environment(['local', 'testing'])) {
            $generic['dev_code'] = $code;
        }

        return response()->json($generic);
    }

    /**
     * POST /auth/reset-password
     * Verify a non-expired, attempt-capped code, set the new password, revoke tokens.
     */
    public function resetPassword(Request $request): JsonResponse
    {
        $data = $request->validate([
            'email' => ['required', 'email'],
            'code' => ['required', 'string'],
            'password' => ['required', 'string', Password::min(8)],
        ]);

        $row = DB::table('password_reset_codes')
            ->where('email', $data['email'])
            ->where('expires_at', '>', now())
            ->first();

        // No active code, or too many wrong guesses already: fail closed.
        if (! $row || $row->attempts >= self::RESET_MAX_ATTEMPTS) {
            return response()->json(['message' => 'Invalid or expired code'], 422);
        }

        if (! hash_equals((string) $row->code, (string) $data['code'])) {
            DB::table('password_reset_codes')->where('id', $row->id)->increment('attempts');

            // Burn the code once the attempt ceiling is reached.
            if ($row->attempts + 1 >= self::RESET_MAX_ATTEMPTS) {
                DB::table('password_reset_codes')->where('id', $row->id)->delete();
            }

            return response()->json(['message' => 'Invalid or expired code'], 422);
        }

        $user = User::where('email', $data['email'])->first();
        if (! $user) {
            return response()->json(['message' => 'Invalid or expired code'], 422);
        }

        $user->update(['password' => Hash::make($data['password'])]);

        DB::table('password_reset_codes')->where('email', $data['email'])->delete();
        $user->tokens()->delete();

        return response()->json(['ok' => true]);
    }

    /* ---------------- helpers ---------------- */

    /**
     * An Indian mobile number as its 10 digits: drops spaces and dashes,
     * and a leading +91, 91 or 0.
     */
    private static function normalisePhone(string $phone): string
    {
        $digits = preg_replace('/\D/', '', $phone) ?? '';
        if (strlen($digits) === 12 && str_starts_with($digits, '91')) {
            return substr($digits, 2);
        }
        if (strlen($digits) === 11 && str_starts_with($digits, '0')) {
            return substr($digits, 1);
        }

        return $digits;
    }

    private function userPayload(User $user): array
    {
        return [
            'id' => $user->id,
            'name' => $user->name,
            'email' => $user->email,
            'phone' => $user->phone,
            'avatar_url' => $user->avatar_path
                ? url('/api/v1/avatars/'.basename($user->avatar_path))
                : null,
        ];
    }

    /**
     * Send the customer welcome email and notify the admin (best-effort),
     * after the response: a slow mail server must not time out the app's
     * sign-up (8 s) once the account already exists.
     */
    private function sendWelcomeEmails(User $user, array $entitlement): void
    {
        dispatch(fn () => $this->welcome($user, $entitlement))->afterResponse();
    }

    private function welcome(User $user, array $entitlement): void
    {
        $this->safeMail(fn () => Mail::to($user->email)->send(new WelcomeMail($user, $entitlement)));

        $admin = AppSetting::get('support_email');
        if ($admin) {
            $this->safeMail(fn () => Mail::to($admin)->send(new AdminNewUserMail($user)));
        }
    }

    /** Run a mail closure without letting a mail failure break the request. */
    private function safeMail(callable $fn): void
    {
        try {
            $fn();
        } catch (\Throwable $e) {
            Log::warning('Mail send failed: '.$e->getMessage());
        }
    }
}
