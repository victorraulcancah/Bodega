<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Las formas de pago que cada bodega acepta.
        Schema::create('medios_pago', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            $table->string('nombre', 60);
            // efectivo, digital o credito: define cómo se cobra.
            $table->string('tipo', 10);
            // Lo que el cliente necesita saber: número de Yape, cuenta…
            $table->string('detalle', 150)->nullable();
            $table->boolean('activo')->default(true);
            $table->timestamps();

            $table->unique(['empresa_id', 'nombre']);
        });

        Schema::table('ventas', function (Blueprint $table) {
            $table->foreignId('medio_pago_id')->nullable()->after('fecha')->constrained('medios_pago')->restrictOnDelete();
            // Se copian: si el medio cambia de nombre, lo cobrado no cambia.
            $table->string('medio_pago_nombre', 60)->default('')->after('medio_pago_id');
            $table->string('medio_pago_tipo', 10)->default('')->after('medio_pago_nombre');
        });

        $this->convertirVentas();

        Schema::table('ventas', function (Blueprint $table) {
            $table->dropColumn('medio_pago');
        });
    }

    public function down(): void
    {
        Schema::table('ventas', function (Blueprint $table) {
            $table->string('medio_pago', 10)->default('efectivo')->after('fecha');
        });

        DB::table('ventas')->where('medio_pago_tipo', 'credito')->update(['medio_pago' => 'fiado']);
        DB::table('ventas')->where('medio_pago_tipo', 'digital')->update(['medio_pago' => 'yape']);
        DB::table('ventas')->where('medio_pago_nombre', 'Plin')->update(['medio_pago' => 'plin']);

        Schema::table('ventas', function (Blueprint $table) {
            $table->dropConstrainedForeignId('medio_pago_id');
            $table->dropColumn(['medio_pago_nombre', 'medio_pago_tipo']);
        });
        Schema::dropIfExists('medios_pago');
    }

    /** Las ventas ya hechas pasan a apuntar a los medios iniciales de su bodega. */
    private function convertirVentas(): void
    {
        $iniciales = [
            'efectivo' => ['Efectivo', 'efectivo'],
            'yape' => ['Yape', 'digital'],
            'plin' => ['Plin', 'digital'],
            'fiado' => ['Fiado', 'credito'],
        ];

        foreach (DB::table('ventas')->distinct()->pluck('empresa_id') as $empresa) {
            foreach ($iniciales as $anterior => [$nombre, $tipo]) {
                $id = DB::table('medios_pago')->insertGetId([
                    'empresa_id' => $empresa, 'nombre' => $nombre, 'tipo' => $tipo,
                    'created_at' => now(), 'updated_at' => now(),
                ]);

                DB::table('ventas')
                    ->where('empresa_id', $empresa)
                    ->where('medio_pago', $anterior)
                    ->update(['medio_pago_id' => $id, 'medio_pago_nombre' => $nombre, 'medio_pago_tipo' => $tipo]);
            }
        }
    }
};
