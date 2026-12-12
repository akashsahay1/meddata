<footer class="site-foot">
  <div class="wrap">
    <div class="foot-grid">
      <div class="foot-brand">
        <img src="/images/medikabiz_logo_web.png" alt="Medikabiz" width="137" height="36">
        <p>Pharmacy management, made simpler.</p>
        <ul class="foot-social">
          @foreach (config('legal.social') as $name => $url)
            <li><a class="social-{{ strtolower($name) }}" href="{{ $url }}" rel="noopener" target="_blank" aria-label="Medikabiz on {{ $name }}" title="{{ $name }}">@include('partials.social-icon', ['name' => $name])</a></li>
          @endforeach
        </ul>
      </div>
      <nav aria-labelledby="foot-product">
        <h2 id="foot-product">Product</h2>
        <ul>
          <li><a href="/#features">Features</a></li>
          <li><a href="/#pricing">Pricing</a></li>
          <li><a href="/#download">Download</a></li>
          <li><a href="/#faq">Questions</a></li>
          <li><a href="/installation-guide">Installation Guide</a></li>
        </ul>
      </nav>
      <nav aria-labelledby="foot-legal">
        <h2 id="foot-legal">Legal</h2>
        <ul>
          <li><a href="/privacy-policy">Privacy Policy</a></li>
          <li><a href="/terms">Terms of Service</a></li>
          <li><a href="/refund-policy">Refund &amp; Cancellation</a></li>
          <li><a href="/delivery-policy">Delivery Policy</a></li>
          <li><a href="/cookie-policy">Cookie Policy</a></li>
          <li><a href="/disclaimer">Disclaimer</a></li>
          <li><a href="/delete-account">Delete your account</a></li>
        </ul>
      </nav>
      <div>
        <h2>Contact</h2>
        <ul>
          <li><a href="/about">About us</a></li>
          <li><a href="/contact">Contact us</a></li>
          <li><a href="https://wa.me/{{ config('legal.whatsapp') }}">WhatsApp {{ config('legal.phone') }}</a></li>
          <li><a href="mailto:{{ config('legal.email') }}">{{ config('legal.email') }}</a></li>
          <li class="foot-address">{{ config('legal.foundation.name') }}<br>{{ config('legal.address') }}</li>
        </ul>
      </div>
    </div>
    <div class="foot-legal">
      <span>© {{ date('Y') }} {{ config('legal.company') }}. All rights reserved.</span>
      <span>A venture of <a href="{{ config('legal.foundation.website') }}" target="_blank" rel="noopener">{{ config('legal.foundation.name') }}</a></span>
    </div>
  </div>
</footer>
@include('partials.whatsapp-button')
