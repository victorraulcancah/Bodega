<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('suscripciones', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            $table->date('fecha_inicio');
            $table->date('fecha_fin');
            $table->decimal('monto', 10, 2)->default(0);
            $table->string('observacion')->nullable();
            $table->timestamps();

            $table->index(['empresa_id', 'fecha_fin']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('suscripciones');
    }
};
