<?php

namespace App\Filament\Resources\Users\Pages;

use App\Filament\Resources\Users\UserResource;
use App\Models\User;
use Filament\Actions\Action;
use Filament\Actions\DeleteAction;
use Filament\Notifications\Notification;
use Filament\Resources\Pages\EditRecord;

class EditUser extends EditRecord
{
    protected static string $resource = UserResource::class;

    protected function getHeaderActions(): array
    {
        return [
            // A lost or stolen device: every sign-in of this account ends.
            Action::make('signOutEverywhere')
                ->label('Sign out all devices')
                ->icon('fas-right-from-bracket')
                ->color('warning')
                ->requiresConfirmation()
                ->modalDescription('Every phone and computer signed in to this account must log in again.')
                ->action(function (User $record): void {
                    $count = $record->tokens()->delete();
                    Notification::make()->success()->title("Signed out {$count} device(s)")->send();
                }),
            DeleteAction::make(),
        ];
    }
}
