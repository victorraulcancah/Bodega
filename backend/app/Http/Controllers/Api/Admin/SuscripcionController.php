<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Http\Requests\Suscripcion\StoreSuscripcionRequest;
use App\Http\Resources\SuscripcionResource;
use App\Models\Empresa;
use App\Services\Interfaces\SuscripcionServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class SuscripcionController extends Controller
{
    public function __construct(
        private readonly SuscripcionServiceInterface $suscripciones,
    ) {}

    public function index(Empresa $empresa): AnonymousResourceCollection
    {
        return SuscripcionResource::collection($this->suscripciones->historial($empresa));
    }

    public function store(StoreSuscripcionRequest $request, Empresa $empresa): JsonResponse
    {
        $suscripcion = $this->suscripciones->renovar($empresa, $request->validated());

        return (new SuscripcionResource($suscripcion))->response()->setStatusCode(201);
    }
}
