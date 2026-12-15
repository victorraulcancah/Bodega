<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Las bodegas que ya existen conservan todo: el plan más completo.
        Schema::table('empresas', function (Blueprint $table) {
            $table->string('plan', 20)->default('minimarket')->after('direccion')->index();
        });

        // Lo que se gasta por mes y no se puede contar de otra tabla (consultas de DNI/RUC).
        Schema::create('usos_plan', function (Blueprint $table) {
            $table->id();
            $table->foreignId('empresa_id')->constrained('empresas')->cascadeOnDelete();
            $table->string('clave', 30);
            $table->char('periodo', 7);
            $table->unsignedInteger('cantidad')->default(0);
            $table->timestamps();

            $table->unique(['empresa_id', 'clave', 'periodo']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('usos_plan');
        Schema::table('empresas', fn (Blueprint $table) => $table->dropColumn('plan'));
    }
};
