<?php

namespace Tests\Feature;

use App\Models\Concerns\PerteneceAEmpresa;
use App\Models\Empresa;
use App\Models\User;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Foundation\Testing\DatabaseTruncation;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class ArticuloDePrueba extends Model
{
    use PerteneceAEmpresa;

    protected $table = 'articulos_de_prueba';

    protected $guarded = [];

    public $timestamps = false;
}

class AislamientoEmpresaTest extends TestCase
{
    // Crear tablas rompe las transacciones de MySQL, por eso se trunca.
    use DatabaseTruncation;

    private Empresa $propia;

    private Empresa $ajena;

    protected function setUp(): void
    {
        parent::setUp();

        Schema::dropIfExists('articulos_de_prueba');
        Schema::create('articulos_de_prueba', function (Blueprint $table) {
            $table->id();
            $table->unsignedBigInteger('empresa_id')->nullable();
            $table->string('nombre');
        });

        [$this->propia, $this->ajena] = Empresa::factory()->count(2)->create()->all();

        ArticuloDePrueba::create(['empresa_id' => $this->propia->id, 'nombre' => 'Arroz']);
        ArticuloDePrueba::create(['empresa_id' => $this->ajena->id, 'nombre' => 'Azúcar']);
    }

    protected function tearDown(): void
    {
        Schema::dropIfExists('articulos_de_prueba');

        parent::tearDown();
    }

    public function test_cada_empresa_ve_solo_lo_suyo(): void
    {
        $idAjeno = ArticuloDePrueba::where('empresa_id', $this->ajena->id)->value('id');

        $this->actingAs(User::factory()->create(['empresa_id' => $this->propia->id]));

        $this->assertSame(['Arroz'], ArticuloDePrueba::pluck('nombre')->all());
        $this->assertNull(ArticuloDePrueba::find($idAjeno));
    }

    public function test_no_puede_escribir_en_otra_empresa(): void
    {
        $this->actingAs(User::factory()->create(['empresa_id' => $this->propia->id]));

        $nuevo = ArticuloDePrueba::create(['empresa_id' => $this->ajena->id, 'nombre' => 'Aceite']);
        $this->assertSame($this->propia->id, $nuevo->empresa_id);

        $nuevo->update(['empresa_id' => $this->ajena->id]);
        $this->assertSame($this->propia->id, $nuevo->fresh()->empresa_id);
    }

    public function test_un_usuario_sin_empresa_no_ve_nada(): void
    {
        $this->actingAs(User::factory()->create(['empresa_id' => null]));

        $this->assertSame(0, ArticuloDePrueba::count());
    }

    public function test_el_superadministrador_ve_todo(): void
    {
        $this->actingAs(User::factory()->superAdmin()->create());

        $this->assertSame(2, ArticuloDePrueba::count());
    }
}
