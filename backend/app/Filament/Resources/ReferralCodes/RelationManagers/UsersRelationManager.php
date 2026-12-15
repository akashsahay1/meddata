<?php

namespace App\Filament\Resources\ReferralCodes\RelationManagers;

use App\Filament\Resources\Users\Tables\UsersTable;
use Filament\Resources\RelationManagers\RelationManager;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

/** Who signed up with this code, on which plan, and what they paid. */
class UsersRelationManager extends RelationManager
{
    protected static string $relationship = 'users';

    protected static ?string $title = 'Users who used this code';

    public function isReadOnly(): bool
    {
        return true;
    }

    public function table(Table $table): Table
    {
        return $table
            ->modifyQueryUsing(fn (Builder $query) => UsersTable::withPlans($query))
            ->columns([
                TextColumn::make('name')
                    ->searchable(),
                TextColumn::make('phone')
                    ->label('Mobile')
                    ->placeholder('—')
                    ->searchable(),
                TextColumn::make('email')
                    ->label('Email address')
                    ->searchable(),
                ...UsersTable::planColumns(),
                TextColumn::make('created_at')
                    ->label('Signed up on')
                    ->date('d M Y')
                    ->sortable(),
            ])
            ->filters([
                UsersTable::planFilter(),
            ])
            ->defaultSort('created_at', 'desc');
    }
}
