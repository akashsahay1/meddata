<?php

use App\Http\Controllers\DeleteAccountController;
use Illuminate\Support\Facades\Route;

// The public website. The Filament admin panel is at /admin (AdminPanelProvider).
Route::view('/', 'website')->name('website');

// One link for every device (the QR code on the website and flyers points
// here): Android → Google Play, Windows → the installer, anything else (a
// Mac, an iPhone, a browser we can't tell) → the download section.
// ponytail: Macs go to the section, not straight to the DMG: an iPad's
// Safari says "Macintosh" too, and it can't open a DMG.
Route::get('get', function (\Illuminate\Http\Request $request) {
    $agent = (string) $request->userAgent();

    return redirect()->away(match (true) {
        str_contains($agent, 'Android') => config('legal.play_store_url'),
        str_contains($agent, 'Windows') => url('/downloads/Medikabiz-Setup.exe'),
        default => url('/#download'),
    });
})->name('get-app');

// Who is behind Medikabiz.
Route::view('about', 'about')->name('about');

// How to install and start (a page with the PDF, public/guide).
Route::view('installation-guide', 'installation-guide')->name('installation-guide');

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
