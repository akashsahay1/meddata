<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Entitlement extends Model
{
    protected $fillable = [
        'device_id', 'user_id', 'plan_id', 'product_id', 'status',
        'purchase_token', 'expiry_time', 'is_premium',
        'trial_started_at', 'trial_ends_at', 'source',
        'razorpay_payment_id', 'razorpay_order_id', 'coupon_id',
    ];

    protected $casts = [
        'expiry_time' => 'datetime',
        'is_premium' => 'boolean',
        'trial_started_at' => 'datetime',
        'trial_ends_at' => 'datetime',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function plan(): BelongsTo
    {
        return $this->belongsTo(Plan::class);
    }

    public function coupon(): BelongsTo
    {
        return $this->belongsTo(Coupon::class);
    }

    /** Recompute premium/status from the expiry date. */
    public function refreshStatus(): void
    {
        if ($this->product_id && str_contains($this->product_id, 'lifetime')) {
            $this->status = 'active';
            $this->is_premium = true;
            return;
        }
        if ($this->expiry_time && $this->expiry_time->isFuture()) {
            $this->status = 'active';
            $this->is_premium = true;
        } else {
            $this->status = 'expired';
            $this->is_premium = false;
        }
    }

    /** Whether this entitlement is an active PAID subscription (not trial). */
    public function isActivePaid(): bool
    {
        if ($this->status !== 'active') {
            return false;
        }
        if ($this->product_id && str_contains($this->product_id, 'lifetime')) {
            return true;
        }
        if (is_null($this->expiry_time)) {
            // Active with no expiry from a paid source counts as lifetime.
            return in_array($this->source, ['google_play', 'razorpay', 'manual', 'coupon'], true);
        }
        return $this->expiry_time->isFuture();
    }

    /** The plan (even one no longer sold) is billed by [$period]. */
    public function scopeOnPeriod(Builder $query, string $period): void
    {
        $query->where(fn (Builder $q) => $q
            ->whereHas('plan', fn (Builder $p) => $p->withTrashed()->where('billing_period', $period))
            ->orWhere(fn (Builder $q) => $q->whereDoesntHave('plan', fn (Builder $p) => $p->withTrashed())
                ->where('product_id', 'like', "%{$period}%")));
    }

    /** A paid plan is running: the same rule as refreshStatus(), as a query. */
    public function scopeWithPaidAccess(Builder $query): void
    {
        $query->where(fn (Builder $q) => $q->where('expiry_time', '>', now())->orWhere('product_id', 'like', '%lifetime%'));
    }

    public function scopeWithoutPaidAccess(Builder $query): void
    {
        $query
            ->where(fn (Builder $q) => $q->whereNull('expiry_time')->orWhere('expiry_time', '<=', now()))
            ->where(fn (Builder $q) => $q->whereNull('product_id')->orWhere('product_id', 'not like', '%lifetime%'));
    }

    /**
     * Which plan the user is on, for the admin panel: monthly, yearly,
     * lifetime, premium (paid, period not known), trial, plan_ended,
     * trial_ended or none. Works out access from the dates, as the app's
     * payload does, so a stale status column can't show a wrong plan.
     */
    public function planState(): string
    {
        $now = clone $this;
        $now->refreshStatus();

        if ($now->isActivePaid()) {
            foreach (['monthly', 'yearly', 'lifetime'] as $period) {
                if ($this->plan ? $this->plan->billing_period === $period : str_contains((string) $this->product_id, $period)) {
                    return $period;
                }
            }

            return 'premium';
        }
        if ($this->isTrialActive()) {
            return 'trial';
        }
        if ($this->plan_id || $this->product_id || in_array($this->source, ['google_play', 'razorpay', 'manual', 'coupon'], true)) {
            return 'plan_ended';
        }

        return $this->trial_ends_at ? 'trial_ended' : 'none';
    }

    /** Whether the free trial window is still open. */
    public function isTrialActive(): bool
    {
        return $this->trial_ends_at && $this->trial_ends_at->isFuture();
    }
}
