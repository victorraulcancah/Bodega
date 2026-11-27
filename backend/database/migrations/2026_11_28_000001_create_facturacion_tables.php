<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('configuraciones_sunat', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->unique()->constrained('empresas')->cascadeOnDelete();
            $table->string('razon_social', 150);
            $table->string('nombre_comercial', 150)->nullable();
            $table->string('direccion');
            $table->string('ubigeo', 6);
            $table->string('departamento', 60);
            $table->string('provincia', 60);
            $table->string('distrito', 60);
            // Cifrados con APP_KEY: si esa clave se pierde, hay que volver a cargarlos.
            $table->text('usuario_sol');
            $table->text('clave_sol');
            $table->longText('certificado');
            $table->string('certificado_titular')->nullable();
            $table->date('certificado_vence');
            $table->string('certificado_huella', 64);
            $table->string('entorno', 12)->default('beta');
            $table->timestamps();
        });

        Schema::create('series', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            // Pruebas y producción numeran por separado.
            $table->string('entorno', 12);
            $table->char('tipo_doc', 2);
            $table->char('serie', 4);
            $table->unsignedInteger('ultimo_numero')->default(0);
            $table->timestamps();

            $table->unique(['empresa_id', 'entorno', 'serie']);
        });

        Schema::create('comprobantes', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->restrictOnDelete();
            $table->foreignId('usuario_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('entorno', 12);
            $table->char('tipo_doc', 2);
            $table->char('serie', 4);
            $table->unsignedInteger('numero');
            $table->dateTime('fecha_emision');
            $table->char('moneda', 3)->default('PEN');

            $table->char('cliente_tipo_doc', 1);
            $table->string('cliente_num_doc', 15);
            $table->string('cliente_nombre', 150);
            $table->string('cliente_direccion')->nullable();

            $table->decimal('op_gravadas', 12, 2)->default(0);
            $table->decimal('op_exoneradas', 12, 2)->default(0);
            $table->decimal('op_inafectas', 12, 2)->default(0);
            $table->decimal('op_gratuitas', 12, 2)->default(0);
            $table->decimal('igv_gratuitas', 12, 2)->default(0);
            $table->decimal('igv', 12, 2)->default(0);
            $table->decimal('total', 12, 2);

            $table->string('forma_pago', 10)->default('contado');
            $table->json('cuotas')->nullable();

            // Solo en notas de crédito y débito.
            $table->foreignId('afectado_id')->nullable()->constrained('comprobantes')->restrictOnDelete();
            $table->char('motivo_codigo', 2)->nullable();
            $table->string('motivo_descripcion')->nullable();

            // Identificador que envía la app para no emitir dos veces si reintenta.
            $table->string('referencia_externa', 64)->nullable();

            $table->string('nombre_archivo', 60)->nullable();
            $table->string('hash', 100)->nullable();
            $table->longText('xml')->nullable();
            $table->string('estado', 12)->default('pendiente');
            $table->string('sunat_codigo', 20)->nullable();
            $table->text('sunat_mensaje')->nullable();
            $table->json('sunat_notas')->nullable();
            $table->longText('cdr')->nullable();
            $table->timestamp('enviado_at')->nullable();
            $table->timestamps();

            $table->unique(['empresa_id', 'entorno', 'serie', 'numero']);
            $table->unique(['empresa_id', 'referencia_externa']);
            $table->index(['empresa_id', 'fecha_emision']);
            $table->index(['empresa_id', 'estado']);
        });

        Schema::create('comprobante_detalles', function (Blueprint $table) {
            $table->id();
            $table->foreignId('comprobante_id')->constrained('comprobantes')->cascadeOnDelete();
            $table->string('codigo', 30)->nullable();
            $table->string('descripcion', 250);
            $table->string('unidad', 5)->default('NIU');
            $table->decimal('cantidad', 12, 3);
            $table->decimal('precio_unitario', 14, 6)->default(0);
            $table->decimal('valor_unitario', 18, 10)->default(0);
            $table->decimal('valor_gratuito', 14, 6)->nullable();
            $table->char('afectacion', 2);
            $table->decimal('base', 12, 2);
            $table->decimal('igv', 12, 2);
            $table->decimal('total', 12, 2);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('comprobante_detalles');
        Schema::dropIfExists('comprobantes');
        Schema::dropIfExists('series');
        Schema::dropIfExists('configuraciones_sunat');
    }
};
