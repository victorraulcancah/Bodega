<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Clientes y proveedores de cada bodega.
        Schema::create('contactos', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            $table->string('tipo', 10);
            $table->string('nombre', 150);
            $table->string('documento', 15)->nullable();
            $table->string('telefono', 20)->nullable();
            $table->string('direccion')->nullable();
            // Con historial no se borra: se oculta.
            $table->boolean('activo')->default(true);
            $table->timestamps();

            $table->unique(['empresa_id', 'tipo', 'documento']);
            $table->index(['empresa_id', 'tipo', 'nombre']);
        });

        Schema::table('productos', function (Blueprint $table) {
            $table->boolean('activo')->default(true)->after('costo_promedio');
        });

        Schema::table('ventas', function (Blueprint $table) {
            $table->foreignId('cliente_id')->nullable()->after('cliente')->constrained('contactos')->nullOnDelete();
            $this->anulacion($table);
        });

        Schema::table('compras', function (Blueprint $table) {
            $table->foreignId('proveedor_id')->nullable()->after('usuario_id')->constrained('contactos')->nullOnDelete();
            $this->anulacion($table);
        });

        // Lo que la bodega debe: compras al crédito o deudas anotadas a mano.
        Schema::create('deudas', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->restrictOnDelete();
            $table->foreignId('proveedor_id')->constrained('contactos')->restrictOnDelete();
            $table->foreignId('compra_id')->nullable()->constrained('compras')->cascadeOnDelete();
            $table->foreignId('usuario_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('concepto', 150);
            $table->decimal('monto', 12, 2);
            $table->dateTime('fecha');
            $table->date('vence')->nullable();
            $table->dateTime('anulada_el')->nullable();
            $table->timestamps();

            $table->index(['empresa_id', 'proveedor_id']);
        });

        Schema::table('caja_movimientos', function (Blueprint $table) {
            // Los que anota el sistema (cobros, devoluciones) no se anulan a mano.
            $table->boolean('automatico')->default(false);
            $table->dateTime('anulado_el')->nullable();
            $table->foreignId('anulado_por')->nullable()->constrained('users')->nullOnDelete();
        });

        // Pagos a cuenta: cobros de lo fiado y pagos a proveedores.
        Schema::create('abonos', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->restrictOnDelete();
            $table->string('tipo', 6);
            $table->foreignId('venta_id')->nullable()->constrained('ventas')->cascadeOnDelete();
            $table->foreignId('deuda_id')->nullable()->constrained('deudas')->cascadeOnDelete();
            $table->decimal('monto', 12, 2);
            $table->foreignId('medio_pago_id')->nullable()->constrained('medios_pago')->nullOnDelete();
            $table->string('medio_pago_nombre', 60);
            $table->string('medio_pago_tipo', 10);
            $table->foreignId('caja_movimiento_id')->nullable()->constrained('caja_movimientos')->nullOnDelete();
            $table->foreignId('usuario_id')->nullable()->constrained('users')->nullOnDelete();
            $table->dateTime('fecha');
            // Un cobro repartido entre varias ventas comparte la referencia.
            $table->string('referencia_externa', 64)->nullable();
            $table->dateTime('anulado_el')->nullable();
            $table->foreignId('anulado_por')->nullable()->constrained('users')->nullOnDelete();

            $table->index(['empresa_id', 'referencia_externa']);
        });

        Schema::table('movimientos', function (Blueprint $table) {
            $table->string('tipo', 20)->change();
            // Por qué se ajustó o anuló.
            $table->string('motivo', 150)->nullable()->after('suelto');
        });

        $this->anotarClientesDeLoFiado();
    }

    public function down(): void
    {
        Schema::table('movimientos', fn (Blueprint $table) => $table->dropColumn('motivo'));
        Schema::dropIfExists('abonos');
        Schema::table('caja_movimientos', function (Blueprint $table) {
            $table->dropConstrainedForeignId('anulado_por');
            $table->dropColumn(['automatico', 'anulado_el']);
        });
        Schema::dropIfExists('deudas');

        foreach (['compras' => 'proveedor_id', 'ventas' => 'cliente_id'] as $tabla => $contacto) {
            Schema::table($tabla, function (Blueprint $table) use ($contacto) {
                $table->dropConstrainedForeignId($contacto);
                $table->dropConstrainedForeignId('anulada_por');
                $table->dropColumn(['anulada_el', 'motivo_anulacion']);
            });
        }

        Schema::table('productos', fn (Blueprint $table) => $table->dropColumn('activo'));
        Schema::dropIfExists('contactos');
    }

    private function anulacion(Blueprint $table): void
    {
        $table->dateTime('anulada_el')->nullable();
        $table->foreignId('anulada_por')->nullable()->constrained('users')->nullOnDelete();
        $table->string('motivo_anulacion', 150)->nullable();
    }

    /** Lo ya fiado pasa a tener su cliente, para poder cobrarlo. */
    private function anotarClientesDeLoFiado(): void
    {
        $fiados = DB::table('ventas')
            ->where('medio_pago_tipo', 'credito')
            ->whereNotNull('cliente')
            ->select('empresa_id', 'cliente')
            ->distinct()
            ->get();

        foreach ($fiados as $fiado) {
            $clave = ['empresa_id' => $fiado->empresa_id, 'tipo' => 'cliente', 'nombre' => trim($fiado->cliente)];
            $id = DB::table('contactos')->where($clave)->value('id')
                ?? DB::table('contactos')->insertGetId([...$clave, 'created_at' => now(), 'updated_at' => now()]);

            DB::table('ventas')
                ->where('empresa_id', $fiado->empresa_id)
                ->where('medio_pago_tipo', 'credito')
                ->where('cliente', $fiado->cliente)
                ->update(['cliente_id' => $id]);
        }
    }
};
