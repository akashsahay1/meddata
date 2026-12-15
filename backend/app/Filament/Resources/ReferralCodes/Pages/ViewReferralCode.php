<?php

namespace App\Filament\Resources\ReferralCodes\Pages;

use App\Filament\Resources\ReferralCodes\ReferralCodeResource;
use App\Models\ReferralCode;
use App\Models\User;
use App\Support\UsersExcel;
use Filament\Resources\Pages\ViewRecord;

class ViewReferralCode extends ViewRecord
{
    protected static string $resource = ReferralCodeResource::class;

    protected function getHeaderActions(): array
    {
        return [
            UsersExcel::action(
                fn (ReferralCode $record) => User::query()->where('referral_code_id', $record->id),
                fn (ReferralCode $record) => $record->code,
            ),
        ];
    }
}
