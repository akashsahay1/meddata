<?php

namespace App\Http\Controllers;

use App\Models\User;
use App\Services\AccountDeletionService;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\View\View;

/**
 * The public "Delete your account" page (/delete-account). Google Play asks
 * for a web link where people can delete their account without the app.
 */
class DeleteAccountController extends Controller
{
    public function show(): View
    {
        return view('legal.delete-account');
    }

    public function destroy(Request $request, AccountDeletionService $deletion): RedirectResponse
    {
        $data = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required', 'string'],
            'confirm' => ['accepted'],
        ], [
            'confirm.accepted' => 'Tick the box to confirm.',
        ]);

        $user = User::where('email', strtolower(trim($data['email'])))->first();

        // One message for a wrong email or password, so the form can't be
        // used to find out who has an account.
        if (! $user || ! Hash::check($data['password'], $user->password) || $user->is_admin) {
            return back()->withInput($request->only('email'))
                ->withErrors(['email' => 'That email and password don\'t match an account.']);
        }

        $deletion->delete($user);

        return redirect()->route('account.delete')->with('deleted', true);
    }
}
