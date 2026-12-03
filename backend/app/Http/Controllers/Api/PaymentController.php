<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Coupon;
use App\Models\Payment;
use App\Models\Plan;
use App\Models\ShopDevice;
use App\Services\OrderPaymentService;
use App\Services\RazorpayService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Log;

class PaymentController extends Controller
{
    public function __construct(
        private readonly RazorpayService $razorpay,
        private readonly OrderPaymentService $orders,
    ) {}

    /**
     * POST /order/create (auth.token)
     * Create a Razorpay order for a plan (optionally with a coupon), owned by
     * the authenticated user.
     */
    public function createOrder(Request $request): JsonResponse
    {
        $data = $request->validate([
            'device_id' => ['nullable', 'string', 'max:255'],
            'plan_id' => ['required', 'integer'],
            'coupon_code' => ['nullable', 'string'],
        ]);

        $user = $request->user();

        // Razorpay is for the Windows and Mac apps only: the Android app is
        // sold through Google Play. A phone or tablet the shop has synced
        // from can't start a Razorpay order.
        if ($this->isPhoneOrTablet($user->id, $data['device_id'] ?? null)) {
            return response()->json([
                'message' => 'Payment is not available on this device.',
                'error' => 'desktop_only',
            ], 403);
        }

        // No Razorpay keys (outside local/testing): there is nothing to pay
        // with, so don't hand out an order that could never be verified.
        if (! $this->razorpay->paymentsAvailable()) {
            Log::error('Order refused for user '.$user->id.': Razorpay keys are not configured.');

            return response()->json(['message' => 'Payments are not available right now.'], 503);
        }

        $plan = Plan::find($data['plan_id']);
        if (! $plan || ! $plan->is_active) {
            return response()->json(['message' => 'Plan not found.'], 422);
        }

        $amount = (float) $plan->price;
        [$coupon, $discount, $refused] = $this->resolveCoupon($data['coupon_code'] ?? null, $plan, $amount);
        // A coupon that stopped working after "Apply" (used up, expired):
        // say so, rather than quietly charging the full price.
        if ($refused !== null) {
            return response()->json(['message' => $refused, 'error' => 'coupon_invalid'], 422);
        }
        $finalAmount = round($amount - $discount, 2);
        $amountPaise = (int) round($finalAmount * 100);

        try {
            $order = $this->razorpay->createOrder($amountPaise, 'rcpt_'.$plan->id.'_'.uniqid());
        } catch (\Throwable $e) {
            Log::error('Order create failed for user '.$user->id.': '.$e->getMessage());

            return response()->json(['message' => 'Payment gateway error. Please try again later.'], 502);
        }

        Payment::create([
            'device_id' => $data['device_id'] ?? ('user-'.$user->id),
            'user_id' => $user->id,
            'plan_id' => $plan->id,
            'coupon_id' => $coupon?->id,
            'amount' => $finalAmount,
            'currency' => $order['currency'],
            'razorpay_order_id' => $order['order_id'],
            'status' => 'created',
        ]);

        return response()->json([
            'order_id' => $order['order_id'],
            'amount' => $order['amount'],
            'currency' => $order['currency'],
            'key_id' => $order['key_id'],
            'final_amount_rupees' => $finalAmount,
        ]);
    }

    /**
     * POST /payment/verify (auth.token)
     * Verify a Razorpay payment signature and activate the entitlement.
     *
     * The plan and amount are taken from the ORDER we created (Payment row),
     * never from the client, so a caller cannot pay for a cheap plan and claim
     * an expensive one. The order must belong to the authenticated user.
     */
    public function verify(Request $request): JsonResponse
    {
        $data = $request->validate([
            'device_id' => ['nullable', 'string', 'max:255'],
            'razorpay_order_id' => ['required', 'string'],
            'razorpay_payment_id' => ['required', 'string'],
            'razorpay_signature' => ['nullable', 'string'],
        ]);

        $user = $request->user();

        $payment = Payment::where('razorpay_order_id', $data['razorpay_order_id'])
            ->where('user_id', $user->id)
            ->orderByDesc('id')
            ->first();

        // No order, or an order that isn't this user's: refuse.
        if (! $payment) {
            return response()->json(['premium' => false, 'status' => 'invalid'], 422);
        }

        $ok = $this->razorpay->verifySignature(
            $data['razorpay_order_id'],
            $data['razorpay_payment_id'],
            (string) ($data['razorpay_signature'] ?? ''),
        );

        if (! $ok) {
            Log::warning('Razorpay signature mismatch', [
                'user_id' => $user->id,
                'order_id' => $data['razorpay_order_id'],
                'payment_id' => $data['razorpay_payment_id'],
            ]);
            $this->orders->markFailed($payment, $data['razorpay_payment_id']);

            return response()->json(['premium' => false, 'status' => 'invalid'], 422);
        }

        $ent = $this->orders->markPaid($payment, $data['razorpay_payment_id'], $data['device_id'] ?? null);
        if (! $ent) {
            return response()->json(['premium' => false, 'status' => 'invalid'], 422);
        }

        // Report the plan as it stands: re-sending an order that was paid
        // long ago must not tell the app it is premium again.
        $active = $ent->isActivePaid();

        return response()->json([
            'premium' => $active,
            'status' => $active ? 'active' : 'expired',
            'expiry_time' => optional($ent->expiry_time)->toIso8601String(),
        ]);
    }

    /**
     * POST /payment/return (public)
     * Razorpay redirect-mode callback_url. Renders a page that hands the
     * checkout result to the app's `RZP` JavaScript channel. Nothing is
     * trusted here: the app still sends it to /payment/verify.
     */
    public function checkoutReturn(Request $request): Response
    {
        $error = $request->input('error');

        $payload = $request->filled('razorpay_payment_id')
            ? [
                'status' => 'success',
                'razorpay_payment_id' => (string) $request->input('razorpay_payment_id'),
                'razorpay_order_id' => (string) $request->input('razorpay_order_id', ''),
                'razorpay_signature' => (string) $request->input('razorpay_signature', ''),
            ]
            : [
                'status' => 'failed',
                'error' => is_array($error) && ! empty($error['description'])
                    ? (string) $error['description']
                    : 'payment failed',
            ];

        if ($payload['status'] === 'failed') {
            Log::info('Razorpay checkout returned failure', ['error' => $error]);
        }

        return response()->view('payment.return', ['payload' => $payload]);
    }

    /* ---------------- helpers ---------------- */

    /**
     * Look up and validate a coupon for a plan/amount.
     *
     * @return array{0: ?Coupon, 1: float, 2: ?string} [coupon, discount, why it was refused]
     */
    private function resolveCoupon(?string $code, Plan $plan, float $amount): array
    {
        if (! $code) {
            return [null, 0.0, null];
        }

        $coupon = Coupon::where('code', $code)->first();
        if (! $coupon) {
            return [null, 0.0, 'Invalid coupon code.'];
        }

        $check = $coupon->isValidFor((int) $plan->id, $amount);
        if (! $check['ok']) {
            return [null, 0.0, $check['message']];
        }

        return [$coupon, $coupon->discountFor($amount), null];
    }

    /** Whether [deviceId] is one of the user's Android or iOS devices (as it last synced). */
    private function isPhoneOrTablet(int $userId, ?string $deviceId): bool
    {
        if ($deviceId === null || $deviceId === '') {
            return false;
        }

        return ShopDevice::where('device_uuid', $deviceId)
            ->where('user_id', $userId)
            ->whereIn('platform', ['android', 'ios'])
            ->exists();
    }
}
