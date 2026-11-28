<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Un turno de caja: se abre con un fondo y se cierra contando.
        Schema::create('cajas', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            // true mientras está abierta y null al cerrar: así la base permite
            // una sola abierta por bodega.
            $table->boolean('abierta')->nullable()->default(true);
            $table->decimal('monto_apertura', 12, 2);
            $table->foreignId('abierta_por')->nullable()->constrained('users')->nullOnDelete();
            $table->dateTime('abierta_el');
            $table->foreignId('cerrada_por')->nullable()->constrained('users')->nullOnDelete();
            $table->dateTime('cerrada_el')->nullable();
            // Se guardan al cerrar.
            $table->decimal('monto_esperado', 12, 2)->nullable();
            $table->decimal('monto_contado', 12, 2)->nullable();
            $table->decimal('diferencia', 12, 2)->nullable();
            $table->string('observacion', 255)->nullable();
            $table->timestamps();

            $table->unique(['empresa_id', 'abierta']);
        });

        Schema::create('caja_movimientos', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            $table->foreignId('caja_id')->constrained('cajas')->cascadeOnDelete();
            $table->foreignId('usuario_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('tipo', 10);
            $table->decimal('monto', 12, 2);
            $table->string('motivo', 150);
            $table->dateTime('fecha');
            $table->string('referencia_externa', 64)->nullable();

            $table->unique(['empresa_id', 'referencia_externa']);
        });

        Schema::table('ventas', function (Blueprint $table) {
            // El turno en el que se cobró; null si la caja estaba cerrada.
            $table->foreignId('caja_id')->nullable()->after('usuario_id')->constrained('cajas')->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('ventas', function (Blueprint $table) {
            $table->dropConstrainedForeignId('caja_id');
        });
        Schema::dropIfExists('caja_movimientos');
        Schema::dropIfExists('cajas');
    }
};
