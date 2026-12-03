<?php

namespace App\Filament\Resources\Entitlements\Pages;

use App\Filament\Resources\Entitlements\EntitlementResource;
use App\Models\Entitlement;
use App\Services\GooglePlayVerifier;
use Filament\Actions\Action;
use Filament\Actions\DeleteAction;
use Filament\Notifications\Notification;
use Filament\Resources\Pages\EditRecord;
use RuntimeException;

class EditEntitlement extends EditRecord
{
    protected static string $resource = EntitlementResource::class;

    protected function getHeaderActions(): array
    {
        return [
            // A shop owner who lost the phone they paid on (or can't reach
            // Google Play) asks us to stop the plan renewing.
            Action::make('cancelPlayRenewal')
                ->label('Stop Google Play renewal')
                ->icon('fas-ban')
                ->color('danger')
                ->requiresConfirmation()
                ->modalDescription('Google Play stops charging for this plan. The days already paid for stay.')
                ->visible(fn (Entitlement $record): bool => $record->source === 'google_play'
                    && $record->purchase_token !== null && $record->product_id !== null
                    && ! str_contains($record->product_id, 'lifetime'))
                ->action(function (Entitlement $record, GooglePlayVerifier $play): void {
                    try {
                        $play->cancel($record->product_id, $record->purchase_token);
                        Notification::make()->success()->title('Renewal stopped in Google Play')->send();
                    } catch (RuntimeException $e) {
                        Notification::make()->danger()->title('Google Play refused')->body($e->getMessage())->send();
                    }
                }),
            DeleteAction::make(),
        ];
    }
}
