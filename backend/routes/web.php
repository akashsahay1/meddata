<?php

use App\Http\Controllers\DeleteAccountController;
use Illuminate\Support\Facades\Route;

// The public website. The Filament admin panel is at /admin (AdminPanelProvider).
Route::view('/', 'website')->name('website');

// Legal pages, linked from the footer (Google Play and Indian law ask for these).
foreach ([
    'privacy-policy' => 'privacy',
    'terms' => 'terms',
    'refund-policy' => 'refund',
    'delivery-policy' => 'delivery',
    'cookie-policy' => 'cookies',
    'disclaimer' => 'disclaimer',
    'contact' => 'contact',
] as $path => $view) {
    Route::view($path, "legal.{$view}")->name("legal.{$view}");
}

// Delete an account from the web, without the app (Google Play requires a
// public page for this). Same check as the app: email + password.
Route::get('delete-account', [DeleteAccountController::class, 'show'])->name('account.delete');
Route::post('delete-account', [DeleteAccountController::class, 'destroy'])->middleware('throttle:auth-login');
