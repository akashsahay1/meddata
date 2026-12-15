<?php

namespace App\Filament\Resources\Users\Pages;

use App\Filament\Resources\Users\UserResource;
use App\Models\User;
use App\Support\UsersExcel;
use Filament\Actions\CreateAction;
use Filament\Resources\Pages\ListRecords;

class ListUsers extends ListRecords
{
    protected static string $resource = UserResource::class;

    protected function getHeaderActions(): array
    {
        return [
            // Only the users the list shows now: its filters and search apply.
            UsersExcel::action(
                fn (self $livewire) => User::query()->whereKey($livewire->getFilteredTableQuery()->pluck('id')),
                fn () => 'users',
            ),
            CreateAction::make(),
        ];
    }
}
