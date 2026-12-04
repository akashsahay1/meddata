<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Entitlement;
use App\Models\Plan;
use App\Models\PurchaseLog;
use App\Services\EntitlementService;
use App\Services\GooglePlayVerifier;
use App\Services\PlayPurchase;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;
use RuntimeException;

/** Google Play Billing: the app's purchases and Google's notifications. */
class PurchaseController extends Controller
{
    public function __construct(
        private readonly GooglePlayVerifier $verifier,
        private readonly EntitlementService $entitlements,
    ) {}

    /**
     * POST /purchase/verify (auth.token)
     * The app bought (or restored) a plan in Google Play: check the token with
     * Google and give the signed-in user the plan.
     */
    public function verify(Request $request): JsonResponse
    {
        $data = $request->validate([
            'device_id' => ['nullable', 'string', 'max:255'],
            'product_id' => ['required', 'string', 'max:255'],
            'purchase_token' => ['required', 'string', 'max:4096'],
        ]);
        $user = $request->user();

        $plan = Plan::where('product_id', $data['product_id'])->first();
        if (! $plan) {
            return response()->json(['premium' => false, 'status' => 'unknown_product'], 422);
        }

        try {
            $purchase = $plan->billing_period === 'lifetime'
                ? $this->verifier->product($data['product_id'], $data['purchase_token'])
                : $this->verifier->subscription($data['purchase_token']);
        } catch (RuntimeException $e) {
            Log::error('Google Play verify failed', ['error' => $e->getMessage()]);

            return response()->json(['premium' => false, 'status' => 'store_unreachable',
                'message' => 'Could not reach Google Play. Try again in a minute.'], 502);
        }

        $this->log($data['device_id'] ?? ('user-'.$user->id), $data['product_id'], $data['purchase_token'], 'verify', $purchase);

        if ($purchase->status === 'pending') {
            return response()->json(['premium' => false, 'status' => 'pending'], 202);
        }
        if (! $purchase->valid || $purchase->productId !== $data['product_id']) {
            return response()->json(['premium' => false, 'status' => 'invalid'], 422);
        }
        // Bought by another account (or a token copied from someone else).
        if ($purchase->accountId !== GooglePlayVerifier::accountId($user->id)) {
            return response()->json(['premium' => false, 'status' => 'other_account',
                'message' => 'This purchase belongs to another Medikabiz account.'], 403);
        }

        $ent = $this->entitlements->forUser($user, $data['device_id'] ?? null);
        $this->stopReplacedSubscription($ent, $purchase);
        $this->entitlements->applyPlayPurchase($ent, $purchase);

        return response()->json($this->entitlements->payload($ent));
    }

    /**
     * POST /rtdn?token=... — Google Play Real-Time Developer Notifications
     * (a Cloud Pub/Sub push). The message only says which purchase changed;
     * its state is read again from Google, never taken from the message.
     */
    public function rtdn(Request $request): JsonResponse
    {
        $secret = (string) config('services.google_play.rtdn_token');
        if ($secret === '' || ! hash_equals($secret, (string) $request->query('token'))) {
            return response()->json(['message' => 'Forbidden.'], 403);
        }

        $note = json_decode((string) base64_decode((string) $request->input('message.data'), true), true);
        if (! is_array($note)) {
            return response()->json(['ok' => true, 'ignored' => 'no data']);
        }

        try {
            if (isset($note['subscriptionNotification']['purchaseToken'])) {
                $token = (string) $note['subscriptionNotification']['purchaseToken'];
                $purchase = $this->verifier->subscription($token);
                $this->log('rtdn', $purchase->productId, $token, 'rtdn', $purchase);
                $this->update($token, $purchase);
            } elseif (isset($note['oneTimeProductNotification']['purchaseToken'])) {
                $token = (string) $note['oneTimeProductNotification']['purchaseToken'];
                $purchase = $this->verifier->product((string) ($note['oneTimeProductNotification']['sku'] ?? ''), $token);
                $this->log('rtdn', $purchase->productId, $token, 'rtdn', $purchase);
                $this->update($token, $purchase);
            } elseif (isset($note['voidedPurchaseNotification']['purchaseToken'])) {
                // Refunded or charged back: the plan ends now.
                $token = (string) $note['voidedPurchaseNotification']['purchaseToken'];
                PurchaseLog::create(['device_id' => 'rtdn', 'purchase_token' => $token, 'event' => 'voided', 'result' => 'revoked', 'payload' => $note]);
                Entitlement::where('purchase_token', $token)->where('source', 'google_play')->get()->each(function (Entitlement $ent): void {
                    $ent->fill(['product_id' => null, 'expiry_time' => now()]);
                    $ent->refreshStatus();
                    $ent->save();
                });
            }
        } catch (RuntimeException $e) {
            // Google unreachable: a non-2xx makes Pub/Sub send it again later.
            Log::error('Google Play RTDN failed', ['error' => $e->getMessage()]);

            return response()->json(['ok' => false], 503);
        }

        return response()->json(['ok' => true]);
    }

    /**
     * Applies [$purchase] to the entitlement holding its token, or the one
     * holding the token it replaced (an upgrade or a resubscribe gets a new
     * token). Purchases the server has never seen are left for the app to
     * send: only the app knows which account made them.
     */
    private function update(string $token, PlayPurchase $purchase): void
    {
        if (! $purchase->valid) {
            return;
        }
        // Only a plan still on Google Play: one since paid by Razorpay (or
        // given by us) is not Google's to change.
        $play = fn (string $t) => Entitlement::where('purchase_token', $t)->where('source', 'google_play')->first();
        $ent = $play($token);
        if (! $ent && $purchase->linkedPurchaseToken) {
            $ent = $play($purchase->linkedPurchaseToken);
        }
        if ($ent) {
            $this->entitlements->applyPlayPurchase($ent, $purchase);
        }
    }

    /**
     * A new Play purchase (lifetime, or another plan bought without Play's
     * plan change) while a subscription still renews: stop that renewal, so
     * nobody pays for two plans. A plan change Google made (it links the
     * old token) needs nothing.
     */
    private function stopReplacedSubscription(Entitlement $ent, PlayPurchase $purchase): void
    {
        $old = $ent->purchase_token;
        $oldProduct = $ent->product_id;
        if ($ent->source !== 'google_play' || ! $old || ! $oldProduct || $old === $purchase->purchaseToken
            || $purchase->linkedPurchaseToken === $old || str_contains($oldProduct, 'lifetime') || ! $ent->isActivePaid()) {
            return;
        }
        try {
            $this->verifier->cancel($oldProduct, $old);
        } catch (RuntimeException $e) {
            // ponytail: logged for us to stop by hand (admin → Entitlements → Stop Google Play renewal).
            Log::error('Could not stop the replaced Play subscription', ['user' => $ent->user_id, 'error' => $e->getMessage()]);
        }
    }

    private function log(string $device, ?string $productId, string $token, string $event, PlayPurchase $purchase): void
    {
        PurchaseLog::create([
            'device_id' => $device,
            'product_id' => $productId,
            'purchase_token' => $token,
            'event' => $event,
            'result' => $purchase->valid ? $purchase->status : 'invalid',
            'payload' => [
                'status' => $purchase->status,
                'has_access' => $purchase->hasAccess,
                'expiry' => $purchase->expiry?->toIso8601String(),
                'linked' => $purchase->linkedPurchaseToken !== null,
            ],
        ]);
    }
}
