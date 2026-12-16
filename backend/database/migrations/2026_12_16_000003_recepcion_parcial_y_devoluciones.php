<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('compras', function (Blueprint $table) {
            // Cada vez que llegó una parte.
            $table->json('recepciones')->nullable();
            // Lo que el proveedor nunca trajo.
            $table->json('no_llego')->nullable();
            // Lo que no llegó o se devolvió, y qué pasó con ese dinero.
            $table->json('devoluciones')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('compras', fn (Blueprint $table) => $table->dropColumn(['recepciones', 'no_llego', 'devoluciones']));
    }
};
