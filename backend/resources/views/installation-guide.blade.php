@extends('legal.layout')
@section('title', 'Installation Guide')
@section('description', 'How to install Medikabiz on Android, Windows or Mac, create your account, add your medicines, make your first bill and subscribe. Download the guide as a PDF.')
@php($pdf = '/guide/Medikabiz-Installation-Guide.pdf')
@section('page')
<style>
.ig-hero .hero-grid { grid-template-columns: 1.15fr .85fr; }
.ig-hero h1 { font-size: clamp(2.2rem, 5vw, 3.5rem); }
.ig-hero .btn svg { width: 22px; height: 22px; fill: none; stroke: currentColor; stroke-width: 2.2; stroke-linecap: round; stroke-linejoin: round; }
.ig-hero small { color: var(--mist); font-size: .95rem; }
.ig-cover { justify-self: center; width: min(300px, 80%); border-radius: 14px; overflow: hidden; box-shadow: 0 30px 70px rgba(0, 0, 0, .5); border: 1px solid var(--navy-line); transform: rotate(2deg); line-height: 0; }
.ig-cover img { width: 100%; height: auto; }
.ig-steps { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: repeat(3, 1fr); gap: 18px; counter-reset: ig; }
.ig-steps li { counter-increment: ig; background: var(--card); border: 1px solid var(--line); border-radius: var(--radius); padding: 24px 26px; display: grid; gap: 8px; align-content: start; }
.ig-steps li::before { content: counter(ig); width: 46px; height: 46px; border-radius: 14px; background: var(--teal-ink); color: #fff; display: grid; place-items: center; font: 800 1.35rem/1 var(--display); margin-bottom: 6px; }
.ig-steps p { color: var(--slate); }
@media (max-width: 900px) { .ig-hero .hero-grid { grid-template-columns: 1fr; } .ig-cover { display: none; } .ig-steps { grid-template-columns: 1fr 1fr; } }
@media (max-width: 600px) { .ig-steps { grid-template-columns: 1fr; } }
</style>

<section class="band dark hero ig-hero">
  <div class="wrap">
    <div class="hero-grid">
      <div class="hero-copy">
        <span class="eyebrow">Help</span>
        <h1>Installation Guide</h1>
        <p class="lede">From installing the app to subscribing, with pictures of every step in Medikabiz.</p>
        <div class="ctas">
          <a class="btn btn-teal" href="{{ $pdf }}?v={{ filemtime(public_path($pdf)) }}" download="Medikabiz-Installation-Guide.pdf"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4v11M7 10.5l5 5 5-5M5 20h14"/></svg>Download Installation Guide</a>
        </div>
        <small>PDF, 9 pages, 1.2 MB</small>
      </div>
      <div class="ig-cover"><img src="/guide/cover.webp" alt="First page of the guide" width="640" height="904"></div>
    </div>
  </div>
</section>

<main class="band">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">What is inside</span>
      <h2>Six steps, in order</h2>
    </div>
    <ol class="ig-steps">
      <li><h3>Install the app</h3><p>On an Android phone, a Windows computer or a Mac.</p></li>
      <li><h3>Create your account</h3><p>Your name, email and a password. The 7-day trial starts by itself.</p></li>
      <li><h3>Add your shop details</h3><p>The name, address and GSTIN printed on your bills.</p></li>
      <li><h3>Add your medicines</h3><p>One by one, from an Excel file, or from a supplier's bill.</p></li>
      <li><h3>Make your first bill</h3><p>Search the medicine, check the total and create the bill.</p></li>
      <li><h3>Subscribe</h3><p>Pay on your phone or computer, and check your plan is active.</p></li>
    </ol>
  </div>
</main>

<section class="band dark" aria-labelledby="stuck">
  <div class="wrap">
    <div class="closing">
      <div class="head" style="margin: 0">
        <span class="eyebrow">Need help?</span>
        <h2 id="stuck">Stuck on a step? Message us.</h2>
        <p class="lede">We'll help you install Medikabiz and set up your shop.</p>
      </div>
      <div class="contact">
        <a class="btn btn-teal" href="https://wa.me/{{ config('legal.whatsapp') }}">Message us on WhatsApp</a>
        <span>or call or WhatsApp</span>
        <span class="num">{{ config('legal.phone') }}</span>
      </div>
    </div>
  </div>
</section>
@endsection
