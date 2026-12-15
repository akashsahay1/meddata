<?php

namespace App\Models;

// use Illuminate\Contracts\Auth\MustVerifyEmail;
use Database\Factories\UserFactory;
use Filament\Models\Contracts\FilamentUser;
use Filament\Panel;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Illuminate\Support\Str;

#[Fillable(['name', 'email', 'phone', 'password', 'is_admin', 'referral_code_id'])]
#[Hidden(['password', 'remember_token'])]
class User extends Authenticatable implements FilamentUser
{
    /** @use HasFactory<UserFactory> */
    use HasFactory, Notifiable;

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'is_admin' => 'boolean',
        ];
    }

    /** Only admins may enter the Filament panel. */
    public function canAccessPanel(Panel $panel): bool
    {
        return $this->is_admin === true;
    }

    /** All bearer tokens issued to this user. */
    public function tokens(): HasMany
    {
        return $this->hasMany(ApiToken::class);
    }

    /** The user's current entitlement (latest by id). */
    public function entitlement(): HasOne
    {
        return $this->hasOne(Entitlement::class)->latestOfMany();
    }

    /** The MR's code the user signed up with, if any. */
    public function referralCode(): BelongsTo
    {
        return $this->belongsTo(ReferralCode::class);
    }

    /**
     * Users who bought a [$period] (monthly, yearly) plan themselves, on
     * Google Play or Razorpay, even if it has ended since. A plan given
     * free by an admin is not a purchase.
     */
    public function scopeBought(Builder $query, string $period): void
    {
        $query
            ->where(fn (Builder $q) => $q
                ->whereHas('payments', fn (Builder $p) => $p->where('status', 'paid')->where('amount', '>', 0))
                ->orWhereHas('entitlement', fn (Builder $e) => $e->where('source', 'google_play')))
            ->whereHas('entitlement', fn (Builder $e) => $e->onPeriod($period));
    }

    /** Users on the free trial now, with no paid plan running. */
    public function scopeOnTrial(Builder $query): void
    {
        $query->whereHas('entitlement', fn (Builder $e) => $e->withoutPaidAccess()->where('trial_ends_at', '>', now()));
    }

    /** Razorpay orders. Google Play purchases are not recorded here. */
    public function payments(): HasMany
    {
        return $this->hasMany(Payment::class);
    }

    /**
     * Issue a new bearer token for this user.
     * Stores only the SHA-256 hash; returns the PLAINTEXT token once.
     */
    public function issueToken(string $name = 'app', ?string $deviceId = null, ?string $platform = null): string
    {
        $plain = Str::random(64);

        $this->tokens()->create([
            'token' => ApiToken::hashToken($plain),
            'name' => $name,
            'device_id' => $deviceId,
            'platform' => $platform,
        ]);

        return $plain;
    }
}
