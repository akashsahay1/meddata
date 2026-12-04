<?php

// Who runs Medikabiz, for the website footer and the legal pages
// (resources/views/legal). Google Play and India's IT and data-protection
// rules expect a postal address and a named grievance officer.
return [
    'company' => 'Medikabiz',
    'address' => env('LEGAL_ADDRESS', 'C/o Alok Singh, Village Ganeshi Kheda, Post Dhanikhera, Unnao, Uttar Pradesh 209801, India'),
    'email' => env('LEGAL_EMAIL', 'medikabiz@gmail.com'),
    'phone' => '+91 70537 92466',
    'whatsapp' => '917053792466',
    // The Android app on Google Play (website download buttons).
    'play_store_url' => 'https://play.google.com/store/apps/details?id=com.medikabiz.app',
    // Website footer.
    'social' => [
        'Facebook' => 'https://www.facebook.com/medikabiz',
        'Instagram' => 'https://www.instagram.com/medikabiz',
        'LinkedIn' => 'https://www.linkedin.com/company/medikabiz',
        'YouTube' => 'https://www.youtube.com/@MedikaBiz',
    ],
    'grievance_officer' => env('LEGAL_GRIEVANCE_OFFICER', 'Alok Singh'),
    'jurisdiction' => env('LEGAL_JURISDICTION', 'Unnao, Uttar Pradesh'),
    'updated' => '4 December 2026',
];
