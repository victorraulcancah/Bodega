<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('movimientos', function (Blueprint $table) {
            // Con qué presentación se vendió, para poder volver a armar la venta.
            $table->unsignedBigInteger('presentacion_id')->nullable()->after('producto_id');
            // La línea se corrigió: queda en el kardex pero ya no es de la venta.
            $table->timestamp('reemplazado_el')->nullable();
        });

        // Lo cobrado en el turno tal como se cerró: corregir después no lo cambia.
        Schema::table('cajas', function (Blueprint $table) {
            $table->json('cobros_cierre')->nullable();
        });

        Schema::create('venta_cambios', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained()->cascadeOnDelete();
            $table->foreignId('venta_id')->constrained()->cascadeOnDelete();
            $table->foreignId('usuario_id')->constrained('users');
            // Cómo estaba antes del cambio.
            $table->json('antes');
            $table->string('referencia_externa', 64)->nullable();
            $table->timestamp('fecha');

            $table->unique(['empresa_id', 'referencia_externa']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('venta_cambios');
        Schema::table('cajas', fn (Blueprint $table) => $table->dropColumn('cobros_cierre'));
        Schema::table('movimientos', fn (Blueprint $table) => $table->dropColumn(['presentacion_id', 'reemplazado_el']));
    }
};
