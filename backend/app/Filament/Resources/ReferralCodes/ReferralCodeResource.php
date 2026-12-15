<?php

namespace App\Filament\Resources\ReferralCodes;

use App\Filament\Resources\ReferralCodes\Pages\ListReferralCodes;
use App\Filament\Resources\ReferralCodes\Pages\ViewReferralCode;
use App\Filament\Resources\ReferralCodes\RelationManagers\UsersRelationManager;
use App\Models\ReferralCode;
use App\Models\User;
use App\Support\UsersExcel;
use BackedEnum;
use Filament\Actions\BulkAction;
use Filament\Actions\BulkActionGroup;
use Filament\Actions\DeleteAction;
use Filament\Actions\DeleteBulkAction;
use Filament\Infolists\Components\IconEntry;
use Filament\Infolists\Components\TextEntry;
use Filament\Resources\Resource;
use Filament\Schemas\Components\Section;
use Filament\Schemas\Schema;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Columns\ToggleColumn;
use Filament\Tables\Filters\TernaryFilter;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Database\Eloquent\Model;
use UnitEnum;

/**
 * Codes MRs give to shops, with how many users each one brought. Codes are
 * generated or typed by the admin; one that is no longer wanted is turned
 * off. Only a code nobody has used can be deleted, so users stay counted.
 */
class ReferralCodeResource extends Resource
{
    /** Count column => heading. */
    public const COUNTS = [
        'users_count' => 'Sign-ups',
        'trial_count' => 'Free trial',
        'monthly_count' => 'Bought monthly',
        'yearly_count' => 'Bought yearly',
    ];

    protected static ?string $model = ReferralCode::class;

    protected static string|BackedEnum|null $navigationIcon = 'fas-tag';

    protected static string|UnitEnum|null $navigationGroup = 'Subscriptions';

    protected static ?int $navigationSort = 4;

    protected static ?string $recordTitleAttribute = 'code';

    public static function canCreate(): bool
    {
        return false;
    }

    public static function canEdit(Model $record): bool
    {
        return false;
    }

    /** Only a code nobody signed up with (ReferralCode refuses the rest too). */
    public static function canDelete(Model $record): bool
    {
        return (int) ($record->users_count ?? $record->users()->count()) === 0;
    }

    public static function canDeleteAny(): bool
    {
        return true;
    }

    public static function getEloquentQuery(): Builder
    {
        return parent::getEloquentQuery()->withCount([
            'users',
            'users as trial_count' => fn (Builder $q) => $q->onTrial(),
            'users as monthly_count' => fn (Builder $q) => $q->bought('monthly'),
            'users as yearly_count' => fn (Builder $q) => $q->bought('yearly'),
        ]);
    }

    public static function infolist(Schema $schema): Schema
    {
        return $schema->components([
            Section::make()->columns(6)->columnSpanFull()->schema([
                TextEntry::make('code')->copyable()->weight('bold'),
                ...array_map(fn (string $name) => TextEntry::make($name)->label(self::COUNTS[$name]), array_keys(self::COUNTS)),
                IconEntry::make('is_active')->label('Works at sign-up')->boolean(),
            ]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->columns([
                TextColumn::make('code')
                    ->searchable()
                    ->copyable()
                    ->weight('bold'),
                ...array_map(fn (string $name) => TextColumn::make($name)->label(self::COUNTS[$name])->sortable(), array_keys(self::COUNTS)),
                ToggleColumn::make('is_active')
                    ->label('Works at sign-up'),
                TextColumn::make('created_at')
                    ->label('Made on')
                    ->date('d M Y')
                    ->sortable(),
            ])
            ->filters([
                TernaryFilter::make('is_active')->label('Works at sign-up'),
            ])
            ->recordActions([
                DeleteAction::make()
                    ->visible(fn (ReferralCode $record): bool => self::canDelete($record)),
            ])
            ->toolbarActions([
                // The users of the ticked codes, in one file.
                UsersExcel::action(
                    fn (Collection $records) => User::query()->whereIn('referral_code_id', $records->modelKeys()),
                    fn (Collection $records) => $records->count() === 1 ? $records->first()->code : $records->count().'-codes',
                    BulkAction::make('exportSelected'),
                )->label('Export selected to Excel'),
                BulkActionGroup::make([
                    // ReferralCode refuses to delete a code that has users.
                    DeleteBulkAction::make()
                        ->modalDescription('Codes that have users are kept. Only unused ones are deleted.'),
                ]),
            ])
            ->defaultSort('id', 'desc')
            ->emptyStateHeading('No referral codes yet')
            ->emptyStateDescription('Press "Generate codes", or "Add code" to type your own.')
            ->paginated([10, 25, 50, 100]);
    }

    public static function getRelations(): array
    {
        return [
            UsersRelationManager::class,
        ];
    }

    public static function getPages(): array
    {
        return [
            'index' => ListReferralCodes::route('/'),
            'view' => ViewReferralCode::route('/{record}'),
        ];
    }
}
