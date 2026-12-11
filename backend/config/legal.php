<?php

// Who runs Medikabiz, for the website footer and the legal pages
// (resources/views/legal). Google Play and India's IT and data-protection
// rules expect a postal address and a named grievance officer.
return [
    'company' => 'Medikabiz',
    'address' => env('LEGAL_ADDRESS', 'Village Ganeshi Kheda, Post Dhanikhera, Unnao, Uttar Pradesh 209863, India'),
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
    // The organisation behind Medikabiz (About page, /about). Facts as on
    // yatharthvadi.org; a number left empty is not shown.
    'foundation' => [
        'name' => 'Yatharthvadi Foundation',
        'type' => 'Section 8 company (not-for-profit)',
        'cin' => 'U85490UP2024NPL211720',
        'duns' => '767610555',
        'address' => 'Village Ganeshi Khera, Post Dhanikhera, Unnao, Uttar Pradesh 209863, India',
        'email' => 'info@yatharthvadi.org',
        'website' => 'https://www.yatharthvadi.org/',
        'people' => [
            'Alok Singh' => 'Founder & CEO',
            'Suryabhan Singh' => 'Co-Founder',
            'Avdhesh Singh' => 'Director',
        ],
    ],
    'jurisdiction' => env('LEGAL_JURISDICTION', 'Unnao, Uttar Pradesh'),
    'updated' => '4 December 2026',
];
