<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('compras', function (Blueprint $table) {
            // Con qué se pagó al contado; null: al crédito o sin anotar.
            $table->foreignId('medio_pago_id')->nullable()->constrained('medios_pago')->nullOnDelete();
            $table->string('medio_pago_nombre', 60)->nullable();
            $table->string('medio_pago_tipo', 10)->nullable();
            $table->foreignId('caja_movimiento_id')->nullable()->constrained('caja_movimientos')->nullOnDelete();
            // Lo comprado que todavía no llega; null: ya está en el almacén.
            $table->json('por_recibir')->nullable();
            $table->dateTime('recibida_el')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('compras', function (Blueprint $table) {
            $table->dropConstrainedForeignId('medio_pago_id');
            $table->dropConstrainedForeignId('caja_movimiento_id');
            $table->dropColumn(['medio_pago_nombre', 'medio_pago_tipo', 'por_recibir', 'recibida_el']);
        });
    }
};
