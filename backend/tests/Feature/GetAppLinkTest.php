<?php

namespace Tests\Feature;

use Tests\TestCase;

/** medikabiz.com/get (the QR code) sends each device to its download. */
class GetAppLinkTest extends TestCase
{
    public function test_each_device_goes_to_its_download(): void
    {
        $go = fn (string $agent) => $this->withHeader('User-Agent', $agent)->get('/get');

        $go('Mozilla/5.0 (Linux; Android 14; SM-A155F) AppleWebKit/537.36 Chrome/131.0 Mobile Safari/537.36')
            ->assertRedirect('https://play.google.com/store/apps/details?id=com.medikabiz.app');
        $go('Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0 Safari/537.36')
            ->assertRedirect(url('/downloads/Medikabiz-Setup.exe'));
        foreach ([
            'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 Version/18.1 Mobile/15E148 Safari/604.1',
            'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/18.1 Safari/605.1.15',
            '',
        ] as $other) {
            $go($other)->assertRedirect(url('/#download'));
        }
    }
}
