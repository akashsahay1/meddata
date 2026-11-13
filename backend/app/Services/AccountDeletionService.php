<?php

namespace App\Services;

use App\Models\Backup;
use App\Models\Device;
use App\Models\Entitlement;
use App\Models\InvoiceScan;
use App\Models\Shop;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

/**
 * Deletes a user's account and everything stored for it (Google Play requires
 * this in the app and on the web). Deleting the user cascades in the database
 * to their shop and all its data: products, batches, stock, bills, parties,
 * purchases, returns, scans, devices and tokens. Rows that only point at the
 * user (entitlement, devices, backups) are deleted here, and so are the files
 * on disk: the profile photo, backups and scanned supplier bills.
 *
 * A Google Play subscription is not cancelled by this: only the user can
 * cancel it in Play, so the app and the web page tell them to.
 */
class AccountDeletionService
{
    public function delete(User $user): void
    {
        $shopIds = Shop::where('owner_user_id', $user->id)->pluck('id');

        $files = InvoiceScan::whereIn('shop_id', $shopIds)
            ->whereNotNull('file_path')
            ->pluck('file_path')
            ->all();
        $backupFiles = Backup::where('user_id', $user->id)->pluck('path')->filter()->all();
        $avatar = $user->avatar_path;

        DB::transaction(function () use ($user): void {
            Backup::where('user_id', $user->id)->delete();
            Entitlement::where('user_id', $user->id)->delete();
            Device::where('user_id', $user->id)->delete();
            $user->delete();
        });

        // Files go only once the rows are gone, so a failure above keeps both.
        Storage::disk(InvoiceScan::DISK)->delete($files);
        Storage::delete($backupFiles);
        if ($avatar) {
            Storage::disk('local')->delete($avatar);
        }
    }
}
