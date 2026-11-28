<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // La venta que respalda la boleta o factura; las notas no llevan.
        Schema::table('comprobantes', function (Blueprint $table) {
            $table->foreignId('venta_id')->nullable()->after('usuario_id')
                ->constrained('ventas')->restrictOnDelete();
        });

        // La unidad con la que se declara cada línea ante SUNAT.
        Schema::table('movimientos', function (Blueprint $table) {
            $table->string('codigo_sunat', 5)->nullable()->after('presentacion_nombre');
        });
    }

    public function down(): void
    {
        Schema::table('movimientos', fn (Blueprint $table) => $table->dropColumn('codigo_sunat'));
        Schema::table('comprobantes', fn (Blueprint $table) => $table->dropConstrainedForeignId('venta_id'));
    }
};
