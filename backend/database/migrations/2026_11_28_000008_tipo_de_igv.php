<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Cómo se declara lo que se vende: gravado, exonerado o inafecto.
        Schema::table('productos', function (Blueprint $table) {
            $table->string('tipo_igv', 10)->default('gravado')->after('unidad_base');
        });

        // El del momento de vender: cambiar el producto no cambia lo vendido.
        Schema::table('movimientos', function (Blueprint $table) {
            $table->string('tipo_igv', 10)->nullable()->after('codigo_sunat');
        });
    }

    public function down(): void
    {
        Schema::table('movimientos', fn (Blueprint $table) => $table->dropColumn('tipo_igv'));
        Schema::table('productos', fn (Blueprint $table) => $table->dropColumn('tipo_igv'));
    }
};
