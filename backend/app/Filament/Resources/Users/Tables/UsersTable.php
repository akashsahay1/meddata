<?php

namespace App\Filament\Resources\Users\Tables;

use App\Models\ReferralCode;
use App\Models\User;
use Filament\Actions\Action;
use Filament\Actions\BulkActionGroup;
use Filament\Actions\DeleteBulkAction;
use Filament\Actions\EditAction;
use Filament\Forms\Components\Select;
use Filament\Notifications\Notification;
use Filament\Tables\Columns\IconColumn;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Filters\SelectFilter;
use Filament\Tables\Filters\TernaryFilter;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Number;

class UsersTable
{
    /** Entitlement::planState() => badge text and colour. */
    private const PLANS = [
        'monthly' => ['Monthly premium', 'info'],
        'yearly' => ['Yearly premium', 'success'],
        'lifetime' => ['Lifetime premium', 'success'],
        'premium' => ['Premium', 'success'],
        'trial' => ['Free trial', 'warning'],
        'plan_ended' => ['Plan ended', 'danger'],
        'trial_ended' => ['Trial ended', 'gray'],
        'none' => ['No plan', 'gray'],
    ];

    public static function configure(Table $table): Table
    {
        return $table
            ->modifyQueryUsing(fn (Builder $query) => self::withPlans($query))
            ->columns([
                TextColumn::make('name')
                    ->searchable(),
                TextColumn::make('email')
                    ->label('Email address')
                    ->searchable(),
                TextColumn::make('referralCode.code')
                    ->label('Referral code')
                    ->placeholder('—')
                    ->searchable(),
                ...self::planColumns(),
                IconColumn::make('is_admin')
                    ->boolean(),
                TextColumn::make('email_verified_at')
                    ->dateTime()
                    ->sortable(),
                TextColumn::make('created_at')
                    ->dateTime()
                    ->sortable()
                    ->toggleable(isToggledHiddenByDefault: true),
                TextColumn::make('updated_at')
                    ->dateTime()
                    ->sortable()
                    ->toggleable(isToggledHiddenByDefault: true),
            ])
            ->filters([
                SelectFilter::make('referralCode')
                    ->label('Referral code')
                    ->relationship('referralCode', 'code')
                    ->searchable()
                    ->preload(),
                self::planFilter(),
                TernaryFilter::make('is_admin')
                    ->label('Admin'),
                TernaryFilter::make('email_verified_at')
                    ->label('Email verified')
                    ->nullable(),
            ])
            ->recordActions([
                // For a user who forgot to type the code at sign-up.
                Action::make('setReferralCode')
                    ->label('Set referral code')
                    ->icon('fas-tag')
                    ->iconButton()
                    ->tooltip('Set referral code')
                    ->color('gray')
                    ->modalHeading(fn (User $record): string => 'Referral code of '.$record->name)
                    ->modalWidth('md')
                    ->fillForm(fn (User $record): array => ['referral_code_id' => $record->referral_code_id])
                    ->schema([
                        Select::make('referral_code_id')
                            ->label('Referral code')
                            ->options(fn (): array => ReferralCode::orderBy('code')->pluck('code', 'id')->all())
                            ->searchable()
                            ->placeholder('No code'),
                    ])
                    ->action(function (array $data, User $record): void {
                        $record->update(['referral_code_id' => $data['referral_code_id']]);
                        Notification::make()->success()->title('Referral code saved')->send();
                    }),
                EditAction::make(),
            ])
            ->toolbarActions([
                BulkActionGroup::make([
                    DeleteBulkAction::make(),
                ]),
            ])
            ->defaultSort('created_at', 'desc')
            ->paginated([10, 25, 50, 100]);
    }

    /** Loads what planColumns() shows. */
    public static function withPlans(Builder $query): Builder
    {
        return $query
            // A plan no longer sold (soft-deleted) still names what the user bought.
            ->with(['entitlement.plan' => fn ($q) => $q->withTrashed()])
            ->withSum(['payments as razorpay_total' => fn (Builder $q) => $q->where('status', 'paid')], 'amount');
    }

    /**
     * The plan badge and what the user paid.
     *
     * @return array<int, TextColumn>
     */
    public static function planColumns(): array
    {
        return [
            TextColumn::make('plan')
                ->label('Plan')
                ->badge()
                ->state(fn (User $record): string => self::planState($record))
                ->formatStateUsing(fn (string $state): string => self::PLANS[$state][0])
                ->color(fn (string $state): string => self::PLANS[$state][1])
                ->description(fn (User $record): ?string => self::planDates($record)),
            TextColumn::make('paid')
                ->label('Paid')
                ->state(fn (User $record): string => self::paid($record)[0])
                ->description(fn (User $record): ?string => self::paid($record)[1]),
        ];
    }

    public static function planFilter(): SelectFilter
    {
        return SelectFilter::make('plan')
            ->label('Plan')
            ->options([
                'monthly' => 'Monthly premium',
                'yearly' => 'Yearly premium',
                'lifetime' => 'Lifetime premium',
                'trial' => 'Free trial',
                'ended' => 'Trial or plan ended',
            ])
            ->query(fn (Builder $query, array $data): Builder => self::filterByPlan($query, $data['value'] ?? null));
    }

    public static function planLabel(User $user): string
    {
        return self::PLANS[self::planState($user)][0];
    }

    public static function planDates(User $user): ?string
    {
        $ent = $user->entitlement;

        return match (self::planState($user)) {
            'monthly', 'yearly', 'premium' => $ent->expiry_time ? 'till '.$ent->expiry_time->format('d M Y') : null,
            'trial' => 'till '.$ent->trial_ends_at->format('d M Y'),
            'plan_ended' => trim(($ent->plan?->name ?? '').($ent->expiry_time ? ' · '.$ent->expiry_time->format('d M Y') : ''), ' ·') ?: null,
            'trial_ended' => $ent->trial_ends_at->format('d M Y'),
            default => null,
        };
    }

    /**
     * What the user paid, and where that figure comes from. Razorpay
     * payments are recorded, so they are added up. The amount Google charged
     * is not stored, so a Play plan shows the plan's price, named as such.
     *
     * @return array{0: string, 1: ?string}
     */
    public static function paid(User $user): array
    {
        $ent = $user->entitlement;
        $razorpay = (float) $user->razorpay_total;

        if ($ent?->source === 'google_play' && $ent->plan) {
            $per = match ($ent->plan->billing_period) {
                'monthly' => ' / month',
                'yearly' => ' / year',
                default => '',
            };

            return [
                self::rupees((float) $ent->plan->price).$per,
                'Google Play plan price'.($razorpay > 0 ? ' + '.self::rupees($razorpay).' by Razorpay' : ''),
            ];
        }
        if ($razorpay > 0) {
            return [self::rupees($razorpay), 'Total by Razorpay'];
        }

        return in_array(self::planState($user), ['monthly', 'yearly', 'lifetime', 'premium'], true)
            ? ['₹0.00', 'No payment recorded']
            : ['—', null];
    }

    private static function planState(User $user): string
    {
        return $user->entitlement?->planState() ?? 'none';
    }

    private static function rupees(float $amount): string
    {
        return Number::currency($amount, 'INR', 'en_IN');
    }

    /** The same rules as Entitlement::planState(), as a query. */
    private static function filterByPlan(Builder $query, ?string $plan): Builder
    {
        if (blank($plan)) {
            return $query;
        }

        return match ($plan) {
            'trial' => $query->onTrial(),
            'ended' => $query->whereHas('entitlement', fn (Builder $e) => $e->withoutPaidAccess()
                ->where(fn (Builder $q) => $q->whereNull('trial_ends_at')->orWhere('trial_ends_at', '<=', now()))),
            default => $query->whereHas('entitlement', fn (Builder $e) => $e->withPaidAccess()->onPeriod($plan)),
        };
    }
}
