<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Schedule H / H1 / X / NRx medicines: the schedule on the product, a copy
 * on each bill line (what it was when sold), and the prescription on the
 * bill (patient, doctor). Only adds what is missing, so it is safe on the
 * live database and to run twice.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasColumn('products', 'schedule')) {
            Schema::table('products', fn (Blueprint $t) => $t->string('schedule', 4)->nullable());
        }
        if (! Schema::hasColumn('bill_items', 'schedule')) {
            Schema::table('bill_items', fn (Blueprint $t) => $t->string('schedule', 4)->nullable());
        }
        foreach ([
            'rx_patient_name' => 100,
            'rx_patient_address' => 500,
            'rx_doctor_name' => 100,
            'rx_doctor_reg_no' => 50,
            'rx_number' => 50,
        ] as $column => $length) {
            if (! Schema::hasColumn('bills', $column)) {
                Schema::table('bills', fn (Blueprint $t) => $t->string($column, $length)->nullable());
            }
        }
    }

    public function down(): void
    {
        Schema::table('products', fn (Blueprint $t) => $t->dropColumn('schedule'));
        Schema::table('bill_items', fn (Blueprint $t) => $t->dropColumn('schedule'));
        Schema::table('bills', fn (Blueprint $t) => $t->dropColumn(
            ['rx_patient_name', 'rx_patient_address', 'rx_doctor_name', 'rx_doctor_reg_no', 'rx_number']));
    }
};
