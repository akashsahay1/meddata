<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Support\Collection;

/**
 * A code an MR gives to shops, typed at sign-up. Made only in the admin
 * panel; who holds which code is kept by the owner in Excel, not here.
 */
class ReferralCode extends Model
{
    /** No 0/O or 1/I/L: codes are read out and typed by hand. */
    private const LETTERS = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

    protected $fillable = ['code', 'is_active'];

    protected $attributes = ['is_active' => true];

    protected $casts = ['is_active' => 'boolean'];

    /** A code with users is never deleted: the MR's count would be lost. */
    protected static function booted(): void
    {
        static::deleting(fn (self $code): ?bool => $code->users()->exists() ? false : null);
    }

    public function users(): HasMany
    {
        return $this->hasMany(User::class);
    }

    /** As typed ("mb 7k4p", "MB-7K4P") to as stored ("MB7K4P"). */
    public static function normalise(string $code): string
    {
        return strtoupper(preg_replace('/[\s-]+/', '', $code) ?? '');
    }

    /**
     * Makes [$count] new codes, none used before.
     *
     * @return Collection<int, self>
     */
    public static function generate(int $count): Collection
    {
        return Collection::times($count, function (): self {
            do {
                $code = 'MB';
                for ($i = 0; $i < 4; $i++) {
                    $code .= self::LETTERS[random_int(0, strlen(self::LETTERS) - 1)];
                }
            } while (self::where('code', $code)->exists());

            return self::create(['code' => $code]);
        });
    }
}
