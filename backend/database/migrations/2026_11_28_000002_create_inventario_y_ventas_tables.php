<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Marcas y categorías, cada una con sus hijas (submarca, subcategoría).
        Schema::create('clasificaciones', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            $table->string('tipo', 10);
            $table->foreignId('padre_id')->nullable()->constrained('clasificaciones')->cascadeOnDelete();
            $table->string('nombre', 80);
            $table->timestamps();

            $table->index(['empresa_id', 'tipo', 'padre_id']);
        });

        Schema::create('productos', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            $table->string('nombre', 150);
            $table->foreignId('categoria_id')->constrained('clasificaciones')->restrictOnDelete();
            $table->foreignId('subcategoria_id')->nullable()->constrained('clasificaciones')->restrictOnDelete();
            $table->foreignId('marca_id')->nullable()->constrained('clasificaciones')->restrictOnDelete();
            $table->foreignId('submarca_id')->nullable()->constrained('clasificaciones')->restrictOnDelete();
            // La unidad más pequeña que se vende: en ella se lleva el stock.
            $table->string('unidad_base', 12);
            $table->decimal('stock', 14, 3)->default(0);
            // Costo promedio ponderado de una unidad base.
            $table->decimal('costo_promedio', 14, 6)->default(0);
            $table->timestamps();

            $table->unique(['empresa_id', 'nombre']);
        });

        Schema::create('presentaciones', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            $table->foreignId('producto_id')->constrained('productos')->cascadeOnDelete();
            $table->string('nombre', 60);
            $table->string('codigo_sunat', 5)->default('NIU');
            // Cuántas unidades base contiene: 50 para un saco de 50 kg.
            $table->decimal('factor', 12, 3);
            $table->boolean('se_compra')->default(false);
            $table->boolean('se_vende')->default(true);
            $table->decimal('precio_venta', 12, 2)->default(0);
            $table->string('codigo_barras', 64)->nullable();
            $table->timestamps();

            // Un código de barras apunta a una sola presentación de la bodega.
            $table->unique(['empresa_id', 'codigo_barras']);
        });

        Schema::create('compras', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->restrictOnDelete();
            $table->foreignId('usuario_id')->nullable()->constrained('users')->nullOnDelete();
            $table->dateTime('fecha');
            $table->decimal('total', 12, 2);
            // Identificador que envía la app para no registrar dos veces si reintenta.
            $table->string('referencia_externa', 64)->nullable();
            $table->timestamps();

            $table->unique(['empresa_id', 'referencia_externa']);
            $table->index(['empresa_id', 'fecha']);
        });

        Schema::create('ventas', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->restrictOnDelete();
            $table->foreignId('usuario_id')->nullable()->constrained('users')->nullOnDelete();
            // Correlativo de la nota de venta dentro de la bodega.
            $table->unsignedInteger('numero');
            $table->dateTime('fecha');
            $table->string('medio_pago', 10);
            $table->decimal('recibido', 12, 2)->nullable();
            $table->decimal('vuelto', 12, 2)->default(0);
            // Quién debe, en las ventas fiadas.
            $table->string('cliente', 150)->nullable();
            $table->decimal('total', 12, 2);
            $table->decimal('ganancia', 12, 2);
            $table->string('referencia_externa', 64)->nullable();
            $table->timestamps();

            $table->unique(['empresa_id', 'numero']);
            $table->unique(['empresa_id', 'referencia_externa']);
            $table->index(['empresa_id', 'fecha']);
        });

        // El kardex. Las líneas de una compra o de una venta son sus movimientos.
        Schema::create('movimientos', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->restrictOnDelete();
            $table->foreignId('producto_id')->constrained('productos')->restrictOnDelete();
            $table->foreignId('usuario_id')->nullable()->constrained('users')->nullOnDelete();
            $table->foreignId('compra_id')->nullable()->constrained('compras')->cascadeOnDelete();
            $table->foreignId('venta_id')->nullable()->constrained('ventas')->cascadeOnDelete();
            $table->string('tipo', 10);
            $table->dateTime('fecha');
            // Los nombres se copian: si luego cambian, lo ya hecho no cambia.
            $table->string('producto_nombre', 150);
            $table->string('presentacion_nombre', 60);
            $table->decimal('cantidad', 14, 3);
            $table->decimal('unidades_base', 14, 3);
            $table->decimal('importe', 12, 2);
            $table->decimal('ganancia', 12, 2)->nullable();
            $table->decimal('stock_resultante', 14, 3);
            // Pesado o medido al momento, no un número de empaques.
            $table->boolean('suelto')->default(false);

            $table->index(['empresa_id', 'producto_id', 'id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('movimientos');
        Schema::dropIfExists('ventas');
        Schema::dropIfExists('compras');
        Schema::dropIfExists('presentaciones');
        Schema::dropIfExists('productos');
        Schema::dropIfExists('clasificaciones');
    }
};
