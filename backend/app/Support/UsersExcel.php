<?php

namespace App\Support;

use App\Filament\Resources\Users\Tables\UsersTable;
use App\Models\PurchaseLog;
use App\Models\User;
use Carbon\Carbon;
use Closure;
use DateTimeInterface;
use Filament\Actions\Action;
use Filament\Forms\Components\DatePicker;
use Filament\Forms\Components\Select;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;
use OpenSpout\Common\Entity\Cell\DateTimeCell;
use OpenSpout\Common\Entity\Cell\NumericCell;
use OpenSpout\Common\Entity\Cell\StringCell;
use OpenSpout\Common\Entity\Row;
use OpenSpout\Common\Entity\Style\Style;
use OpenSpout\Writer\XLSX\Writer;

/** The admin panel's Excel list of users: referral code, plan and price. */
class UsersExcel
{
    /**
     * An "Export to Excel" button that asks for a date range first.
     *
     * @param  Closure  $users  the users to export, as a User query
     * @param  Closure  $name  the file's name, without the date
     * @param  ?Action  $action  a BulkAction, to export what is ticked in a table
     */
    public static function action(Closure $users, Closure $name, ?Action $action = null): Action
    {
        return ($action ?? Action::make('export'))
            ->label('Export to Excel')
            ->icon('fas-file-excel')
            ->color('gray')
            ->modalWidth('md')
            ->modalSubmitActionLabel('Download')
            ->schema([
                Select::make('by')
                    ->label('Dates are for')
                    ->options(['signup' => 'Sign-up', 'bought' => 'Plan bought'])
                    ->default('signup')
                    ->selectablePlaceholder(false)
                    ->required(),
                DatePicker::make('from')
                    ->label('From')
                    ->helperText('Leave both dates empty for everyone.'),
                DatePicker::make('to')
                    ->label('To')
                    ->afterOrEqual('from'),
            ])
            ->action(function (array $data, Action $action) use ($users, $name) {
                $list = self::between($action->evaluate($users), $data['by'], $data['from'] ?? null, $data['to'] ?? null);

                return response()->streamDownload(function () use ($list): void {
                    $writer = new Writer;
                    $writer->openToFile('php://output');
                    $writer->getCurrentSheet()->setName('Users');
                    self::addUsers($writer, $list);
                    $writer->close();
                }, 'medikabiz-'.$action->evaluate($name).'-'.now()->format('Y-m-d').'.xlsx');
            });
    }

    /**
     * Users who signed up, or bought the plan shown, from [$from] to [$to]
     * (both days included). Without dates, "bought" still means buyers only.
     *
     * @return Collection<int, User>
     */
    public static function between(Builder $users, string $by = 'signup', ?string $from = null, ?string $to = null): Collection
    {
        $users = self::load($users);
        $start = $from ? Carbon::parse($from)->startOfDay() : null;
        $end = $to ? Carbon::parse($to)->endOfDay() : null;

        return $users->filter(function (User $user) use ($by, $start, $end): bool {
            $date = $by === 'bought' ? $user->bought_on : $user->created_at;
            if (! $date) {
                return $by !== 'bought' && ! $start && ! $end;
            }

            return (! $start || $date >= $start) && (! $end || $date <= $end);
        })->values();
    }

    /** @param  iterable<User>  $users  from between() */
    public static function addUsers(Writer $writer, iterable $users): void
    {
        $writer->addRow(self::row(['Code', 'Name', 'Mobile', 'Email', 'Plan', 'Plan date', 'Bought on', 'Paid', 'Paid by', 'Signed up on']));
        foreach ($users as $user) {
            $writer->addRow(self::row([
                $user->referralCode?->code, $user->name, $user->phone, $user->email,
                UsersTable::planLabel($user), UsersTable::planDates($user), $user->bought_on,
                ...UsersTable::paid($user), $user->created_at,
            ]));
        }
    }

    /** Text stays text: a name typed as "=..." must not run as a formula in Excel. */
    public static function row(array $values): Row
    {
        $date = (new Style)->setFormat('dd mmm yyyy');

        return new Row(array_map(fn ($value) => match (true) {
            is_int($value) => new NumericCell($value, null),
            $value instanceof DateTimeInterface => new DateTimeCell(Carbon::instance($value)->startOfDay(), $date),
            default => new StringCell((string) $value, null),
        }, $values));
    }

    /**
     * The users with their plan and `bought_on`: when they bought the plan
     * shown. Razorpay: the latest paid order. Google Play: when its purchase
     * first reached us, which a renewal doesn't change. A plan given by an
     * admin has none.
     *
     * @return Collection<int, User>
     */
    private static function load(Builder $users): Collection
    {
        $users = UsersTable::withPlans($users)
            ->with('referralCode')
            ->withMax(['payments as razorpay_bought_at' => fn (Builder $q) => $q->where('status', 'paid')->where('amount', '>', 0)], 'created_at')
            ->orderBy('users.id')
            ->get();

        $play = fn (User $user): ?string => $user->entitlement?->source === 'google_play' ? $user->entitlement->purchase_token : null;
        $firstSeen = PurchaseLog::query()
            ->whereIn('purchase_token', $users->map($play)->filter()->unique()->values())
            ->where('result', '!=', 'invalid')
            ->groupBy('purchase_token')
            ->selectRaw('purchase_token, MIN(created_at) as first_seen')
            ->pluck('first_seen', 'purchase_token');

        return $users->each(function (User $user) use ($play, $firstSeen): void {
            $token = $play($user);
            $at = $token ? $firstSeen->get($token) : $user->razorpay_bought_at;
            $user->setAttribute('bought_on', $at ? Carbon::parse($at) : null);
        });
    }
}
