<?php

namespace App\Filament\Resources\ReferralCodes\Pages;

use App\Filament\Resources\ReferralCodes\ReferralCodeResource;
use App\Models\ReferralCode;
use App\Models\User;
use App\Support\UsersExcel;
use Closure;
use Filament\Actions\Action;
use Filament\Forms\Components\TextInput;
use Filament\Notifications\Notification;
use Filament\Resources\Pages\ListRecords;
use OpenSpout\Writer\XLSX\Writer;
use Symfony\Component\HttpFoundation\StreamedResponse;

class ListReferralCodes extends ListRecords
{
    protected static string $resource = ReferralCodeResource::class;

    protected function getHeaderActions(): array
    {
        return [
            Action::make('export')
                ->label('Export to Excel')
                ->icon('fas-file-excel')
                ->color('gray')
                ->action(fn (): StreamedResponse => response()->streamDownload(
                    fn () => self::writeExcel('php://output'),
                    'medikabiz-referral-codes-'.now()->format('Y-m-d').'.xlsx',
                )),
            Action::make('add')
                ->label('Add code')
                ->icon('fas-pen')
                ->color('gray')
                ->modalHeading('Add your own code')
                ->modalWidth('md')
                ->modalSubmitActionLabel('Add')
                ->schema([
                    TextInput::make('code')
                        ->label('Code')
                        ->placeholder('RAVI47')
                        ->helperText('4 to 20 letters and numbers. Small letters become capital.')
                        ->required()
                        ->rule(fn () => function (string $attribute, mixed $value, Closure $fail): void {
                            $code = ReferralCode::normalise((string) $value);
                            if (! preg_match('/^[A-Z0-9]{4,20}$/', $code)) {
                                $fail('Use 4 to 20 letters and numbers only.');
                            } elseif (ReferralCode::where('code', $code)->exists()) {
                                $fail("{$code} is already in the list.");
                            }
                        }),
                ])
                ->action(function (array $data): void {
                    $code = ReferralCode::create(['code' => ReferralCode::normalise($data['code'])]);
                    Notification::make()->success()->title('New code: '.$code->code)->send();
                }),
            Action::make('generate')
                ->label('Generate codes')
                ->icon('fas-plus')
                ->modalWidth('md')
                ->modalSubmitActionLabel('Generate')
                ->schema([
                    TextInput::make('count')
                        ->label('How many codes?')
                        ->helperText('One for each MR.')
                        ->integer()
                        ->minValue(1)
                        ->maxValue(100)
                        ->default(1)
                        ->required(),
                ])
                ->action(function (array $data): void {
                    $codes = ReferralCode::generate((int) $data['count']);
                    Notification::make()->success()
                        ->title($codes->count() === 1 ? 'New code: '.$codes->first()->code : $codes->count().' new codes made')
                        ->send();
                }),
        ];
    }

    /** Sheet 1: every code with its counts. Sheet 2: every user who signed up with one. */
    public static function writeExcel(string $path): void
    {
        $writer = new Writer;
        $writer->openToFile($path);

        $writer->getCurrentSheet()->setName('Codes');
        $writer->addRow(UsersExcel::row(['Code', ...array_values(ReferralCodeResource::COUNTS), 'Works at sign-up', 'Made on']));
        foreach (ReferralCodeResource::getEloquentQuery()->orderBy('id')->get() as $code) {
            $writer->addRow(UsersExcel::row([
                $code->code,
                ...array_map(fn (string $name) => (int) $code->{$name}, array_keys(ReferralCodeResource::COUNTS)),
                $code->is_active ? 'Yes' : 'No',
                $code->created_at,
            ]));
        }

        $writer->addNewSheetAndMakeItCurrent()->setName('Users');
        UsersExcel::addUsers($writer, UsersExcel::between(User::query()->whereNotNull('referral_code_id')));

        $writer->close();
    }
}
