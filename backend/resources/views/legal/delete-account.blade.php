@extends('legal.layout')
@section('title', 'Delete Your Account')
@section('meta_title', 'Delete Account: MedikaBiz – Account & Data Deletion')
@section('description', 'Learn how to request deletion of your MedikaBiz account and associated personal data. Find information about the account deletion process and data handling.')
@section('content')
<style>
.del-form { display: grid; gap: 16px; max-width: 460px; margin: 8px 0 24px; }
.del-form label { display: grid; gap: 6px; font-weight: 600; color: var(--ink); }
.del-form input[type=email], .del-form input[type=password] { min-height: 48px; padding: 0 14px; border: 1.5px solid var(--line); border-radius: 12px; font: inherit; }
.del-form .check { display: flex; gap: 10px; align-items: flex-start; font-weight: 500; }
.del-form .check input { width: 22px; height: 22px; margin-top: 2px; flex: none; }
.del-form button { border: 0; cursor: pointer; background: #B42318; color: #fff; }
.del-error { color: #B42318; font-weight: 600; }
</style>

@if (session('deleted'))
<div class="summary" role="status">
  <p><b>Your account is deleted.</b> Your shop, its stock, bills and everything else stored for it on our server are gone. If you had a subscription on Google Play, cancel it in the Play Store app (Profile → Payments &amp; subscriptions → Subscriptions) so you aren't charged again.</p>
</div>
@else
<div class="summary">
  <p><b>In the app:</b> open Medikabiz, go to <b>Profile → Delete account</b>, and type your password. Or delete it here with your email and password.</p>
</div>

<h2>What is deleted</h2>
<ul>
  <li>Your login: name, email, phone and profile photo.</li>
  <li>Your shop and everything in it: medicines, batches, stock, bills, customers and suppliers, purchases, returns, payments, scanned supplier bills and backups.</li>
  <li>Your plan and the list of your devices.</li>
</ul>
<p>It happens straight away and can't be undone. Download any bills or GST reports you need to keep first: your shop must keep its own GST records. Medicines on your phone or computer stay there until you uninstall the app.</p>
<p>A Google Play subscription is not cancelled by this. Cancel it in the Play Store app: Profile → Payments &amp; subscriptions → Subscriptions.</p>

<h2>Delete with your email and password</h2>
<form class="del-form" method="post" action="/delete-account">
  @csrf
  @if ($errors->any())
    <p class="del-error" role="alert">{{ $errors->first() }}</p>
  @endif
  <label>Email
    <input type="email" name="email" value="{{ old('email') }}" autocomplete="email" required>
  </label>
  <label>Password
    <input type="password" name="password" autocomplete="current-password" required>
  </label>
  <label class="check">
    <input type="checkbox" name="confirm" value="1" required>
    <span>I understand my account and my shop's data will be deleted for good.</span>
  </label>
  <button class="btn" type="submit">Delete my account</button>
</form>

<h2>Can't sign in?</h2>
<p>Message us on WhatsApp at {{ config('legal.phone') }} or email <a href="mailto:{{ config('legal.email') }}">{{ config('legal.email') }}</a> from your account's email. We check it is you and delete the account within 30 days.</p>
@endif
@endsection
