<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('movimientos', function (Blueprint $table) {
            // Lo que se rebajó de la línea (o lo que vale lo regalado): con el
            // importe cobrado da el valor de lista.
            $table->decimal('descuento', 12, 2)->default(0);
            // Una línea que se entrega sin cobrar.
            $table->boolean('regalo')->default(false);
        });
    }

    public function down(): void
    {
        Schema::table('movimientos', fn (Blueprint $table) => $table->dropColumn(['descuento', 'regalo']));
    }
};
