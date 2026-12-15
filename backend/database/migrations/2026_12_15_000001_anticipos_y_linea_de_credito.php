<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Cuánto se le puede fiar. Nulo: sin tope.
        Schema::table('contactos', function (Blueprint $table) {
            $table->decimal('limite_credito', 12, 2)->nullable()->after('direccion');
        });

        // Plata que el cliente deja por adelantado. En negativo: se le devolvió.
        Schema::create('anticipos', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->restrictOnDelete();
            $table->foreignId('cliente_id')->constrained('contactos')->restrictOnDelete();
            $table->decimal('monto', 12, 2);
            $table->foreignId('medio_pago_id')->nullable()->constrained('medios_pago')->nullOnDelete();
            $table->string('medio_pago_nombre', 60);
            $table->string('medio_pago_tipo', 10);
            $table->foreignId('caja_movimiento_id')->nullable()->constrained('caja_movimientos')->nullOnDelete();
            $table->foreignId('usuario_id')->nullable()->constrained('users')->nullOnDelete();
            $table->dateTime('fecha');
            $table->string('referencia_externa', 64)->nullable();

            $table->index(['empresa_id', 'cliente_id']);
            $table->index(['empresa_id', 'referencia_externa']);
        });

        // El cobro que no trajo dinero: salió de un anticipo.
        Schema::table('abonos', function (Blueprint $table) {
            $table->boolean('de_anticipo')->default(false)->after('medio_pago_tipo');
        });
    }

    public function down(): void
    {
        Schema::table('abonos', fn (Blueprint $table) => $table->dropColumn('de_anticipo'));
        Schema::dropIfExists('anticipos');
        Schema::table('contactos', fn (Blueprint $table) => $table->dropColumn('limite_credito'));
    }
};
