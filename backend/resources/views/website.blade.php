<!doctype html>
<html lang="en-IN">
<head>
<meta charset="utf-8">
<meta name="google-site-verification" content="GJ0CwLJLGr9n9TeT35OKtUsKX2NIjEP6tMyoDI3a21c">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Pharmacy Management Software for Medical Stores | MedikaBiz</title>
<meta name="claude:viewport-fit-sides" content="cover">
<meta name="description" content="Manage medicine stock, billing, expiry tracking, customer dues and pharmacy reports with MedikaBiz, an easy-to-use pharmacy management software for medical stores.">
<meta name="keywords" content="Pharmacy Management Software, Pharmacy Billing Software, Medical Store Management Software, Pharmacy Inventory Management, Medicine Stock Management, Pharmacy POS Software, Medicine Expiry Tracking, Chemist Shop Software, Pharmacy Business Management, Medical Shop Billing Software">
<link rel="icon" href="/images/favicon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="/images/apple-touch-icon.png">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Medikabiz">
<meta property="og:title" content="Medikabiz: the smarter way to manage your pharmacy">
<meta property="og:description" content="Stock, expiry alerts, GST billing and reports for medical shops. 7-day free trial, then ₹99 a month or ₹999 a year.">
<meta property="og:url" content="{{ url('/') }}">
<meta property="og:image" content="{{ asset('images/og-medikabiz.png') }}">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="Medikabiz logo: Stock, Billing, Invoicing">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:image" content="{{ asset('images/og-medikabiz.png') }}">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Hanken+Grotesk:wght@600;700;800&family=Figtree:wght@400;500;600;700&display=swap">
<link rel="stylesheet" href="/css/site.css?v={{ filemtime(public_path('css/site.css')) }}">
@include('partials.analytics')
</head>
<body>

@include('partials.site-header')

<section class="band dark hero">
  <div class="wrap">
    <div class="hero-grid">
      <div class="hero-copy">
        <span class="trial">7-day free trial</span>
        <h1>The smarter way to manage your pharmacy.</h1>
        <p class="lede">Stock visibility. Expiry alerts. GST billing. Business reports. One app for the counter and the back office.</p>
        <p class="price-line">₹99<span>/month</span> &nbsp;·&nbsp; ₹999<span>/year</span></p>
        <div class="ctas">
          <a class="btn btn-teal" href="/get">Start free for 7 days</a>
          <a class="btn btn-ghost" href="#features">See what it does</a>
        </div>
        <div class="get" aria-label="Download the app">
          <a class="store" href="{{ config('legal.play_store_url') }}" target="_blank" rel="noopener"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 9.5h10V17a1 1 0 0 1-1 1h-1v2.5a1 1 0 0 1-2 0V18h-2v2.5a1 1 0 0 1-2 0V18H8a1 1 0 0 1-1-1zM5 10a1 1 0 0 1 2 0v5a1 1 0 0 1-2 0zm12 0a1 1 0 0 1 2 0v5a1 1 0 0 1-2 0zM7.2 8.5a4.8 4.8 0 0 1 2.3-3.6L8.6 3.4a.4.4 0 0 1 .7-.4l.9 1.5a5 5 0 0 1 3.6 0l.9-1.5a.4.4 0 0 1 .7.4l-.9 1.5a4.8 4.8 0 0 1 2.3 3.6zM10 6.6a.7.7 0 1 0 0 1.4.7.7 0 0 0 0-1.4zm4 0a.7.7 0 1 0 0 1.4.7.7 0 0 0 0-1.4z"/></svg><span><small>Get it on</small>Google Play</span></a>
          <span class="store soon" aria-disabled="true"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M16.4 12.6c0-2.4 2-3.6 2.1-3.7a4.5 4.5 0 0 0-3.5-1.9c-1.5-.2-2.9.9-3.7.9-.8 0-1.9-.9-3.2-.8A4.7 4.7 0 0 0 4.2 9.5c-1.7 2.9-.4 7.3 1.2 9.7.8 1.2 1.8 2.5 3 2.4 1.2 0 1.7-.8 3.2-.8s1.9.8 3.2.8c1.3 0 2.2-1.2 3-2.4a10 10 0 0 0 1.3-2.8 4.3 4.3 0 0 1-2.7-3.8zM14 5.5a4.3 4.3 0 0 0 1-3.1 4.4 4.4 0 0 0-2.9 1.5 4.1 4.1 0 0 0-1 3 3.7 3.7 0 0 0 2.9-1.4z"/></svg><span><small>Coming soon on the</small>App Store</span></span>
          <a class="store" href="/downloads/Medikabiz-Setup.exe"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 5.3l7.4-1v7.2H3zm8.4-1.2L21 2.8v8.7h-9.6zM3 12.5h7.4v7.2L3 18.7zm8.4 0H21v8.7l-9.6-1.3z"/></svg><span><small>Download for</small>Windows</span></a>
          <a class="store" href="/downloads/Medikabiz.dmg"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M16.4 12.6c0-2.4 2-3.6 2.1-3.7a4.5 4.5 0 0 0-3.5-1.9c-1.5-.2-2.9.9-3.7.9-.8 0-1.9-.9-3.2-.8A4.7 4.7 0 0 0 4.2 9.5c-1.7 2.9-.4 7.3 1.2 9.7.8 1.2 1.8 2.5 3 2.4 1.2 0 1.7-.8 3.2-.8s1.9.8 3.2.8c1.3 0 2.2-1.2 3-2.4a10 10 0 0 0 1.3-2.8 4.3 4.3 0 0 1-2.7-3.8zM14 5.5a4.3 4.3 0 0 0 1-3.1 4.4 4.4 0 0 0-2.9 1.5 4.1 4.1 0 0 0-1 3 3.7 3.7 0 0 0 2.9-1.4z"/></svg><span><small>Download for</small>Mac</span></a>
        </div>
      </div>
      <figure class="shots">
        @include('partials.window', ['src' => '/images/screens/desktop-home.webp', 'alt' => 'Medikabiz on a computer: stock value, medicines that need attention and quick actions', 'class' => 'desk', 'eager' => true])
        @include('partials.phone', ['src' => '/images/screens/phone-home.webp', 'alt' => 'Medikabiz on an Android phone: home screen with stock value and alerts', 'tone' => 'light', 'class' => 'hand', 'eager' => true])
      </figure>
    </div>
    <div class="promise">
      <span class="eyebrow">The promise</span>
      <p>Know your stock. Act on alerts. Keep bills and business reports within reach.</p>
    </div>
  </div>
</section>

<section class="band" aria-labelledby="why">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">Why it matters</span>
      <h2 id="why">Everyday pharmacy work deserves better visibility.</h2>
      <p class="lede">Medikabiz helps owners run routine work the same way every day, instead of relying on memory, registers and scattered slips.</p>
    </div>
    <div class="trio">
      <div class="problem"><span class="dot" style="background: var(--amber)"></span><h3>When stock is hard to track</h3><p>Manual checks make it hard to know what is on the shelf and what needs to be ordered again.</p></div>
      <div class="problem"><span class="dot" style="background: var(--coral)"></span><h3>When expiry is easy to miss</h3><p>A warning window you set brings medicines that are expiring soon, or already expired, to your attention.</p></div>
      <div class="problem"><span class="dot" style="background: var(--blue)"></span><h3>When balances are unclear</h3><p>Bill history and unpaid balances show who owes what, so payment follow-up doesn't depend on a notebook.</p></div>
    </div>
    <p class="answer"><span class="eyebrow">Medikabiz answer</span><strong>A dashboard, filters, alerts, billing and reports in one place.</strong></p>
  </div>
</section>

<section class="band" id="features" aria-labelledby="feat">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">Features</span>
      <h2 id="feat">Everything a medical shop does in a day</h2>
      <p class="lede">These are real screens from the app, shown with a sample shop.</p>
    </div>
    <div class="frows">
    <div class="frow wide-media">
      <div class="ftext">
        <span class="eyebrow">Inventory</span>
        <h3>Every medicine, every batch</h3>
        <p>Know exactly what is on your shelves. Stock is counted in strips and loose tablets, batch by batch, with the MRP and the nearest expiry beside it.</p>
        <ul class="includes">
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Filter to low stock, expiring soon or expired in one tap</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Search by name or scan the barcode</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Import your stock from Excel or CSV, export it any time</li>
        </ul>
      </div>
      <div class="fmedia">
        @include('partials.window', ['src' => '/images/screens/desktop-inventory.webp', 'alt' => 'Inventory table on a computer with stock, batches, MRP, nearest expiry and status for each medicine'])
      </div>
    </div>
    <div class="frow flip">
      <div class="ftext">
        <span class="eyebrow">Alerts</span>
        <h3>Alerts before it is too late</h3>
        <p>Expired, expiring soon and low-stock medicines come to you, so nothing sits on the shelf past its date and nothing runs out unnoticed.</p>
        <ul class="includes">
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Choose your own low-stock level for each medicine</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Expiry warning of up to 90 days</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>A daily reminder at the time you pick</li>
        </ul>
      </div>
      <div class="fmedia">
        @include('partials.phone', ['src' => '/images/screens/phone-alerts.webp', 'alt' => 'Alerts on a phone listing expired, expiring and low-stock medicines', 'tone' => 'dark'])
      </div>
    </div>
    <div class="frow">
      <div class="ftext">
        <span class="eyebrow">Billing</span>
        <h3>GST bills in seconds</h3>
        <p>Search or scan a medicine, and the right batch is picked first-expiry-first. Add strips or loose tablets and the GST is worked out for you.</p>
        <ul class="includes">
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>CGST, SGST or IGST from the customer’s state</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Discounts per line, part payment at the counter</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Works offline and syncs when the internet is back</li>
        </ul>
      </div>
      <div class="fmedia">
        @include('partials.phone', ['src' => '/images/screens/phone-new-bill.webp', 'alt' => 'New bill on a phone with Dolo 650, Allegra 120 and Pan 40, total 437 rupees', 'tone' => 'dark'])
      </div>
    </div>
    <div class="frow flip">
      <div class="ftext">
        <span class="eyebrow">Print, share and collect</span>
        <h3>From the counter to WhatsApp</h3>
        <p>Print the bill on A4 or an 80 mm receipt printer, send the PDF on WhatsApp, and keep track of what each customer still owes.</p>
        <ul class="includes">
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Part-paid bills show the balance due</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Mark as paid when the money comes in</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Edit a bill and keep its number, cancel it, or take back returns</li>
        </ul>
      </div>
      <div class="fmedia">
        @include('partials.phone', ['src' => '/images/screens/phone-bill.webp', 'alt' => 'A part-paid bill on a phone with Print, Share PDF, WhatsApp customer and Mark as paid', 'tone' => 'dark'])
      </div>
    </div>
    <div class="frow wide-media">
      <div class="ftext">
        <span class="eyebrow">Reports</span>
        <h3>Your business in numbers</h3>
        <p>See what your stock is worth, which medicines make money, and what is about to expire, on any day you choose.</p>
        <ul class="includes">
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Stock value at cost and at MRP, by category</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Profit by day, medicine and category</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>GST-ready summaries for your returns</li>
        </ul>
      </div>
      <div class="fmedia">
        @include('partials.window', ['src' => '/images/screens/desktop-reports.webp', 'alt' => 'Stock value report on a computer with stock at cost and MRP and value by category'])
      </div>
    </div>
    <div class="frow flip duo-row">
      <div class="ftext">
        <span class="new">New</span>
        <h3>Supplier bills, read for you</h3>
        <p>Photograph your supplier’s bills or pick their PDFs, as many as you have. Medikabiz reads the medicines, batches, expiry dates and rates while you keep working.</p>
        <ul class="includes">
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>PDFs from billing software are read exactly</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Each line is matched to your medicines</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Nothing is added until you check it</li>
        </ul>
      </div>
      <div class="fmedia duo">
        @include('partials.phone', ['src' => '/images/screens/phone-supplier-bills.webp', 'alt' => 'Supplier bills on a phone: two being read, three ready to check', 'tone' => 'dark'])
        @include('partials.phone', ['src' => '/images/screens/phone-invoice-check.webp', 'alt' => 'A read supplier bill on a phone with its lines matched to the shop’s medicines', 'tone' => 'dark'])
      </div>
    </div>
    </div>
    <div class="also">
      <div><h3>Bring your stock in</h3><p>Import from Excel or CSV, or add supplier bills. Keep a backup you can restore.</p></div>
      <div><h3>Phone and computer together</h3><p>Bill at the counter computer, check stock on your phone. Every device stays in sync.</p></div>
      <div><h3>Your shop’s details on every bill</h3><p>GSTIN, drug licences, pharmacist and FSSAI details, printed when you fill them in.</p></div>
    </div>
  </div>
</section>

<section class="band dark" aria-labelledby="dayh">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">A day with Medikabiz</span>
      <h2 id="dayh">From opening to closing</h2>
    </div>
    <div class="day">
      <div class="step"><span class="when">Open</span><h3>Check Home</h3><p>See stock value, low stock and expiring medicines.</p></div>
      <div class="step"><span class="when">Restock</span><h3>Plan purchases</h3><p>Filter low-stock items and add supplier bills.</p></div>
      <div class="step"><span class="when">Sell</span><h3>Make bills</h3><p>Bill the customer, then print or share the invoice.</p></div>
      <div class="step"><span class="when">Follow up</span><h3>Collect dues</h3><p>Check unpaid bills and record payments received.</p></div>
      <div class="step"><span class="when">Review</span><h3>Read reports</h3><p>Look at stock, purchases and profit for the day or month.</p></div>
    </div>
  </div>
</section>

<section class="band dark" id="pricing" aria-labelledby="price">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">Pricing</span>
      <h2 id="price">Try Medikabiz free for 7 days</h2>
      <p class="lede">Install the app and sign up: the trial starts at once, no card needed. Then choose monthly or yearly inside the app (Google Play on Android, UPI or card on Windows and Mac).</p>
    </div>
    <div class="plans">
      <div class="plan trialcard">
        <div class="plan-top">
          <span class="name">Free trial</span>
          <p class="amount">₹0</p>
          <p class="per">for 7 days</p>
          <p class="note">Try the whole app in your own shop before you pay.</p>
        </div>
        <a class="btn btn-teal" href="/get">Start free trial</a>
        <ul class="includes">
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Every feature, nothing locked</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Set up your shop and bring in your stock</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Nothing to pay to start</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Your data stays when you choose a plan</li>
        </ul>
      </div>
      <div class="plan paid">
        <div class="plan-top">
          <span class="name">Monthly</span>
          <p class="amount">₹99</p>
          <p class="per">per month</p>
          <p class="note">Pay month by month.</p>
        </div>
        <a class="btn btn-navy" href="/get">Choose monthly</a>
        <ul class="includes">
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Unlimited medicines, batches and bills</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>GST bills on A4 or 80 mm printers, shared on WhatsApp</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Low-stock and expiry alerts, daily reminder</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Customer balances and payment follow-up</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Purchases, suppliers and returns</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Reports, profit and GST-ready data</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Supplier bills read from photos and PDFs</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Phone and computer, always in sync</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>WhatsApp support</li>
        </ul>
      </div>
      <div class="plan paid best">
        <span class="badge">Best value</span>
        <div class="plan-top">
          <span class="name">Yearly</span>
          <p class="amount">₹999</p>
          <p class="per">per year</p>
          <p class="note"><b>Just ₹83 a month</b>, billed yearly. Save ₹189 compared with paying monthly.</p>
        </div>
        <a class="btn btn-teal" href="/get">Choose yearly</a>
        <ul class="includes">
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Unlimited medicines, batches and bills</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>GST bills on A4 or 80 mm printers, shared on WhatsApp</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Low-stock and expiry alerts, daily reminder</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Customer balances and payment follow-up</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Purchases, suppliers and returns</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Reports, profit and GST-ready data</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Supplier bills read from photos and PDFs</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Phone and computer, always in sync</li>
          <li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>WhatsApp support</li>
        </ul>
      </div>
    </div>
    <div class="devices"><span><b>Android</b> phone</span><span><b>Windows</b> computer</span><span><b>Mac</b></span><span>One account for all your shop's devices</span></div>
  </div>
</section>

<section class="band" id="download" aria-labelledby="dlh">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">Download</span>
      <h2 id="dlh">Get Medikabiz on every device in your shop</h2>
      <p class="lede">One account works on all of them: bill at the counter computer, check stock on your phone. Install, sign up, and your 7-day trial starts.</p>
    </div>
    <div class="downloads">
      <article class="dl">
        <div class="dl-icon"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 9.5h10V17a1 1 0 0 1-1 1h-1v2.5a1 1 0 0 1-2 0V18h-2v2.5a1 1 0 0 1-2 0V18H8a1 1 0 0 1-1-1zM5 10a1 1 0 0 1 2 0v5a1 1 0 0 1-2 0zm12 0a1 1 0 0 1 2 0v5a1 1 0 0 1-2 0zM7.2 8.5a4.8 4.8 0 0 1 2.3-3.6L8.6 3.4a.4.4 0 0 1 .7-.4l.9 1.5a5 5 0 0 1 3.6 0l.9-1.5a.4.4 0 0 1 .7.4l-.9 1.5a4.8 4.8 0 0 1 2.3 3.6zM10 6.6a.7.7 0 1 0 0 1.4.7.7 0 0 0 0-1.4zm4 0a.7.7 0 1 0 0 1.4.7.7 0 0 0 0-1.4z"/></svg></div>
        <h3>Android phone or tablet</h3>
        <p class="req">Android 7.0 or newer</p>
        <a class="btn btn-navy" href="{{ config('legal.play_store_url') }}" target="_blank" rel="noopener">Get it on Google Play</a>
        <p class="tip">Opens Medikabiz in the Play Store. Tap <b>Install</b>, then sign up or log in with your shop's account.</p>
      </article>
      <article class="dl">
        <div class="dl-icon"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 5.3l7.4-1v7.2H3zm8.4-1.2L21 2.8v8.7h-9.6zM3 12.5h7.4v7.2L3 18.7zm8.4 0H21v8.7l-9.6-1.3z"/></svg></div>
        <h3>Windows computer</h3>
        <p class="req">Windows 10 or 11, 64-bit · 20 MB</p>
        <a class="btn btn-navy" href="/downloads/Medikabiz-Setup.exe">Download for Windows</a>
        <p class="tip">Run the installer. If Windows shows "Windows protected your PC", click <b>More info</b>, then <b>Run anyway</b>.</p>
      </article>
      <article class="dl">
        <div class="dl-icon"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M16.4 12.6c0-2.4 2-3.6 2.1-3.7a4.5 4.5 0 0 0-3.5-1.9c-1.5-.2-2.9.9-3.7.9-.8 0-1.9-.9-3.2-.8A4.7 4.7 0 0 0 4.2 9.5c-1.7 2.9-.4 7.3 1.2 9.7.8 1.2 1.8 2.5 3 2.4 1.2 0 1.7-.8 3.2-.8s1.9.8 3.2.8c1.3 0 2.2-1.2 3-2.4a10 10 0 0 0 1.3-2.8 4.3 4.3 0 0 1-2.7-3.8zM14 5.5a4.3 4.3 0 0 0 1-3.1 4.4 4.4 0 0 0-2.9 1.5 4.1 4.1 0 0 0-1 3 3.7 3.7 0 0 0 2.9-1.4z"/></svg></div>
        <h3>Mac</h3>
        <p class="req">macOS 12 or newer · 37 MB</p>
        <a class="btn btn-navy" href="/downloads/Medikabiz.dmg">Download for Mac</a>
        <p class="tip">Open the file and drag <b>Medikabiz</b> into your Applications folder.</p>
      </article>
    </div>
    <div class="dl-qr">
      <img src="/images/qr-get-app.svg" width="140" height="140" alt="QR code to download Medikabiz">
      <div>
        <h3>Scan to download</h3>
        <p>Point your phone's camera at the code. An Android phone opens Medikabiz in Google Play. On a computer, go to <b>medikabiz.com/get</b> and it picks the right download.</p>
      </div>
    </div>
    <p class="dl-help">Need help installing? Message us on WhatsApp at <b>+91 70537 92466</b> and we'll set it up with you.</p>
  </div>
</section>

<section class="band" id="faq" aria-labelledby="faqh" style="padding-top: 0">
  <div class="wrap">
    <div class="head">
      <span class="eyebrow">Questions</span>
      <h2 id="faqh">What pharmacy owners ask</h2>
    </div>
    <div class="faq">
      <details><summary>How can I try it?</summary><p>Start the 7-day free trial. Every feature is open during the trial.</p></details>
      <details><summary>What does it cost?</summary><p>₹99 a month, or ₹999 a year, which saves ₹189.</p></details>
      <details><summary>Which devices does it run on?</summary><p>Android phones, Windows computers and Macs. All devices of your shop share the same stock and bills.</p></details>
      <details><summary>Can I bring in my existing stock?</summary><p>Yes. Import it from an Excel or CSV file, or add supplier bills from a photo or PDF.</p></details>
      <details><summary>Can I track customer balances?</summary><p>Yes. Bills can be part paid; unpaid balances are listed, and you record each payment as it comes in.</p></details>
      <details><summary>Does it file my GST returns?</summary><p>It prepares GST-ready summaries of your sales and purchases. Check the figures with your accountant before filing.</p></details>
    </div>
  </div>
</section>

<section class="band dark" id="contact" aria-labelledby="ctah">
  <div class="wrap">
    <div class="closing">
      <div class="head" style="margin: 0">
        <span class="eyebrow">Get started</span>
        <h2 id="ctah">Bring more clarity to your pharmacy.</h2>
        <p class="lede">Message us on WhatsApp. We'll send the app for your phone or computer and help you set up your shop.</p>
      </div>
      <div class="contact">
        <a class="btn btn-teal" href="https://wa.me/917053792466?text=Hello%2C%20I%20want%20to%20try%20Medikabiz">Message us on WhatsApp</a>
        <span>or call or WhatsApp</span>
        <span class="num">+91 70537 92466</span>
      </div>
    </div>
  </div>
</section>

@include('partials.site-footer')

</body>
</html>
