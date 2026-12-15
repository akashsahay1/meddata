@extends('legal.layout')
@section('title', 'Page not found')
@section('description', 'This page is not on the Medikabiz website. Go to the home page, download the app or ask us on WhatsApp.')
@section('head')
<meta name="robots" content="noindex">
@endsection
@section('page')
<style>
.nf-hero { padding-block: 72px 64px; }
.nf-hero .hero-copy { max-width: 640px; }
.nf-code { font: 800 clamp(4.5rem, 14vw, 8rem)/1 var(--display); color: var(--teal); letter-spacing: -.02em; margin-bottom: 8px; }
.nf-hero h1 { font-size: clamp(2rem, 4.6vw, 3rem); }
.nf-links { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: repeat(4, 1fr); gap: 18px; }
.nf-links a { display: grid; gap: 6px; align-content: start; height: 100%; background: var(--card); border: 1px solid var(--line); border-radius: var(--radius); padding: 22px 24px; color: var(--ink); text-decoration: none; }
.nf-links a:hover, .nf-links a:focus-visible { border-color: var(--teal-ink); }
.nf-links b { font: 700 1.1rem/1.3 var(--display); color: var(--teal-ink); }
.nf-links span { color: var(--slate); }
@media (max-width: 900px) { .nf-links { grid-template-columns: 1fr 1fr; } }
@media (max-width: 600px) { .nf-links { grid-template-columns: 1fr; } }
</style>

<section class="band dark hero nf-hero">
  <div class="wrap">
    <div class="hero-copy">
      <p class="nf-code" aria-hidden="true">404</p>
      <span class="eyebrow">Page not found</span>
      <h1>This page isn't here</h1>
      <p class="lede">The link may be old or typed wrong. Try one of the pages below.</p>
      <div class="ctas">
        <a class="btn btn-teal" href="/">Go to the home page</a>
        <a class="btn btn-ghost" href="https://wa.me/{{ config('legal.whatsapp') }}">Ask us on WhatsApp</a>
      </div>
    </div>
  </div>
</section>

<main class="band">
  <div class="wrap">
    <ul class="nf-links">
      <li><a href="/get"><b>Download the app</b><span>Android, Windows and Mac, with a 7-day free trial.</span></a></li>
      <li><a href="/installation-guide"><b>Installation Guide</b><span>How to install, add medicines and make your first bill.</span></a></li>
      <li><a href="/#pricing"><b>Pricing</b><span>Plans for your shop.</span></a></li>
      <li><a href="/contact"><b>Contact us</b><span>Phone, email and address.</span></a></li>
    </ul>
  </div>
</main>
@endsection
