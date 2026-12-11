@extends('legal.layout')
@section('title', 'About us')
@section('description', 'Medikabiz is pharmacy stock and GST billing software for Indian medical shops, a venture of Yatharthvadi Foundation. See who we are and how to reach us.')
@php
    $org = config('legal.foundation');
    $cin = $org['cin'];
    $duns = $org['duns'];
    // The five figures of the foundation's logo, one colour each: name, background, icon.
    $causes = [
        ['Rural development', '#0B57A6', 'M3 11.5 12 4l9 7.5M5.5 10v9.5h13V10M10 19.5v-6h4v6'],
        ['Technical education', '#C2500C', 'M4 5.5h16v11H4zM9 20h6M12 16.5V20M10 9l-2 2 2 2M14 9l2 2-2 2'],
        ['Skill development', '#6A3FA0', 'M14.5 6.5a4 4 0 0 0-5.3 5.2L4 17l3 3 5.3-5.2a4 4 0 0 0 5.2-5.3L15 12l-3-3z'],
        ['Child development', '#8A6100', 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM4.5 20.5a7.5 7.5 0 0 1 15 0'],
        ["Women's empowerment", '#00785C', 'M12 14a5 5 0 1 0 0-10 5 5 0 0 0 0 10zM12 14v7M8.5 18h7'],
    ];
@endphp
@section('page')
<style>
.ab-hero .hero-grid { grid-template-columns: 1.1fr .9fr; }
.ab-hero h1 { font-size: clamp(2.1rem, 4.6vw, 3.2rem); }
.ab-card { position: relative; justify-self: end; width: min(380px, 100%); background: #fff; color: var(--ink); border-radius: 28px; padding: 30px 30px 26px; display: grid; justify-items: center; gap: 18px; text-align: center; box-shadow: 0 30px 70px rgba(0, 0, 0, .4); }
.ab-card .mark { width: min(230px, 80%); height: auto; }
.ab-card p { border-top: 1px solid var(--line); padding-top: 18px; width: 100%; color: var(--slate); }
.ab-card b { display: block; color: var(--ink); font: 700 1.15rem/1.3 var(--display); }

.ab-causes { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: repeat(5, 1fr); gap: 14px; }
.ab-causes li { border-radius: 20px; padding: 22px 20px; color: #fff; display: grid; gap: 34px; align-content: space-between; font: 700 1.08rem/1.25 var(--display); min-width: 0; }
.ab-causes svg { width: 34px; height: 34px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }

.ab-doc { background: var(--card); border: 1px solid var(--line); border-radius: 26px; overflow: hidden; box-shadow: 0 24px 60px rgba(7, 29, 59, .1); }
.ab-doc-top { display: flex; align-items: center; gap: 22px; padding: 26px 32px; background: linear-gradient(115deg, #E7F6F1, #EAF1FB); border-bottom: 1px solid var(--line); }
.ab-doc-top img { width: 92px; height: 92px; border-radius: 18px; background: #fff; flex: none; }
.ab-doc-top h3 { font-size: clamp(1.35rem, 2.6vw, 1.8rem); font-weight: 800; }
.ab-doc-top p { color: var(--slate); font-weight: 600; margin-top: 4px; }
.facts { margin: 0; padding: 10px 32px; display: grid; grid-template-columns: 1fr 1fr; column-gap: 48px; }
.facts > div { padding: 18px 0; display: grid; gap: 2px; align-content: start; min-width: 0; border-bottom: 1px solid var(--line); }
.facts > .full { grid-column: 1 / -1; }
.facts dt { color: var(--slate); font-size: .92rem; font-weight: 600; }
.facts dd { margin: 0; font: 700 1.08rem/1.45 var(--display); overflow-wrap: anywhere; }
.facts .num { font-variant-numeric: tabular-nums; letter-spacing: .03em; }
.ab-doc-foot { padding: 18px 32px 24px; color: var(--slate); }
.facts a, .ab-doc-foot a, .problem a { color: var(--teal-ink); font-weight: 700; }

.ab-person { display: flex; align-items: center; gap: 18px; background: var(--navy-2); border: 1px solid var(--navy-line); border-radius: var(--radius); padding: 22px; min-width: 0; }
.ab-person span { flex: none; width: 64px; height: 64px; border-radius: 50%; display: grid; place-items: center; font: 800 1.3rem/1 var(--display); color: #fff; }
.ab-person p { color: var(--mist); margin-top: 2px; }

.ab-icon { width: 52px; height: 52px; border-radius: 15px; background: #DFF5EE; display: grid; place-items: center; margin-bottom: 4px; }
.ab-icon svg { width: 27px; height: 27px; fill: none; stroke: var(--teal-ink); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }

@media (max-width: 900px) {
  .ab-hero .hero-grid { grid-template-columns: 1fr; }
  .ab-card { justify-self: start; }
  .ab-causes { grid-template-columns: 1fr 1fr; }
  .ab-causes li { grid-template-columns: auto 1fr; gap: 14px; align-items: center; align-content: center; padding: 18px; }
}
@media (max-width: 600px) {
  .ab-causes, .facts { grid-template-columns: 1fr; }
  .facts, .ab-doc-top, .ab-doc-foot { padding-left: 20px; padding-right: 20px; }
  .ab-doc-top { gap: 16px; }
  .ab-doc-top img { width: 72px; height: 72px; }
}
</style>

<section class="band dark hero ab-hero">
  <div class="wrap">
    <div class="hero-grid">
      <div class="hero-copy">
        <span class="eyebrow">About Medikabiz</span>
        <h1>Made for medical shops.<br>Backed by a foundation.</h1>
        <p class="lede">We make stock and billing software for India's medical shops. Here is who we are, and how to reach us.</p>
        <div class="ctas">
          <a class="btn btn-teal" href="#foundation">See our details</a>
          <a class="btn btn-ghost" href="https://wa.me/{{ config('legal.whatsapp') }}">Talk to us on WhatsApp</a>
        </div>
      </div>
      <div class="ab-card">
        <img class="mark" src="/images/yatharthvadi-foundation.png" alt="{{ $org['name'] }} logo" width="300" height="300">
        <p>Medikabiz is a venture of <b>{{ $org['name'] }}</b></p>
      </div>
    </div>
  </div>
</section>

<main>
<section class="band" aria-labelledby="what">
  <div class="wrap">
    <div class="frow wide-media">
      <div class="ftext">
        <span class="eyebrow">What we make</span>
        <h3 id="what" role="heading" aria-level="2">One app for the counter and the back office</h3>
        <p>A medical shop should not have to run on memory, registers and scattered slips. Medikabiz keeps stock, expiry dates, GST bills and customer balances in one place.</p>
        <p>It works on an Android phone, a Windows computer and a Mac, all showing the same shop.</p>
      </div>
      <div class="fmedia">
        @include('partials.window', ['src' => '/images/screens/desktop-home.webp', 'alt' => 'Medikabiz on a computer: stock value, medicines that need attention and quick actions'])
      </div>
    </div>
  </div>
</section>

<section class="band dark" aria-labelledby="work">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">The foundation</span>
      <h2 id="work">{{ $org['name'] }} works for rural India</h2>
      <p class="lede">A not-for-profit from Unnao, Uttar Pradesh. These are the areas it works in.</p>
    </div>
    <ul class="ab-causes">
      @foreach ($causes as [$cause, $colour, $path])
        <li style="background: {{ $colour }}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="{{ $path }}"/></svg>{{ $cause }}</li>
      @endforeach
    </ul>
  </div>
</section>

<section class="band" id="foundation" aria-labelledby="org">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">Our details</span>
      <h2 id="org">You should know who you are dealing with</h2>
    </div>
    <div class="ab-doc">
      <div class="ab-doc-top">
        <img src="/images/yatharthvadi-foundation.png" alt="" width="92" height="92">
        <div><h3>{{ $org['name'] }}</h3><p>{{ $org['type'] }}</p></div>
      </div>
      <dl class="facts">
        @if ($cin)<div><dt>CIN</dt><dd class="num">{{ $cin }}</dd></div>@endif
        @if ($duns)<div><dt>D-U-N-S number</dt><dd class="num">{{ $duns }}</dd></div>@endif
        <div><dt>Email</dt><dd><a href="mailto:{{ $org['email'] }}">{{ $org['email'] }}</a></dd></div>
        <div><dt>Website</dt><dd><a href="{{ $org['website'] }}" target="_blank" rel="noopener">www.yatharthvadi.org</a></dd></div>
        <div class="full" style="border: 0"><dt>Address</dt><dd>{{ $org['address'] }}</dd></div>
      </dl>
      @if ($cin)<p class="ab-doc-foot">Check it yourself: search this CIN in the company records of the <a href="https://www.mca.gov.in" target="_blank" rel="noopener">Ministry of Corporate Affairs</a>.</p>@endif
    </div>
  </div>
</section>

<section class="band dark" aria-labelledby="people">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">People</span>
      <h2 id="people">Who leads the foundation</h2>
    </div>
    <div class="trio">
      @foreach ($org['people'] as $name => $role)
        <div class="ab-person">
          <span aria-hidden="true" style="background: {{ ['#C2500C', '#6A3FA0', '#00785C'][$loop->index % 3] }}">{{ collect(explode(' ', $name))->map(fn ($w) => $w[0])->join('') }}</span>
          <div><h3>{{ $name }}</h3><p>{{ $role }}</p></div>
        </div>
      @endforeach
    </div>
  </div>
</section>

<section class="band" aria-labelledby="promise">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">Using Medikabiz</span>
      <h2 id="promise">What you can count on</h2>
    </div>
    <div class="trio">
      <div class="problem"><div class="ab-icon"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 6.5h16v13H4zM4 10.5h16M8 4v4M16 4v4M9 15l2 2 4-4"/></svg></div><h3>Try it before you pay</h3><p>Every feature is open for 7 days. After that it is ₹99 a month or ₹999 a year.</p></div>
      <div class="problem"><div class="ab-icon"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3l7.5 3v5.5c0 4.5-3 8-7.5 9.5-4.5-1.5-7.5-5-7.5-9.5V6zM9 12l2 2 4-4"/></svg></div><h3>Your data is yours</h3><p>Export your stock any time, and <a href="/delete-account">delete your account</a> whenever you want. See our <a href="/privacy-policy">privacy policy</a>.</p></div>
      <div class="problem"><div class="ab-icon"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 5h16v11H10l-5 4v-4H4zM8.5 9h7M8.5 12h4.5"/></svg></div><h3>A person to talk to</h3><p>WhatsApp or call <a href="https://wa.me/{{ config('legal.whatsapp') }}">{{ config('legal.phone') }}</a>. We acknowledge a complaint within 24 hours. <a href="/contact">All contact details</a></p></div>
    </div>
  </div>
</section>

<section class="band dark" aria-labelledby="start">
  <div class="wrap">
    <div class="closing">
      <div class="head" style="margin: 0">
        <span class="eyebrow">Get started</span>
        <h2 id="start">See it working in your own shop.</h2>
        <p class="lede">Start the free trial, or message us and we'll help you set up.</p>
      </div>
      <div class="contact"><a class="btn btn-teal" href="/get">Start free for 7 days</a></div>
    </div>
  </div>
</section>
</main>
@endsection
