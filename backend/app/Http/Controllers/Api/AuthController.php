<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\LoginRequest;
use App\Http\Resources\UserResource;
use App\Models\User;
use App\Repositories\Interfaces\EmpresaRepositoryInterface;
use App\Services\Interfaces\AuthServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;

class AuthController extends Controller
{
    public function __construct(
        private readonly AuthServiceInterface $auth,
        private readonly EmpresaRepositoryInterface $empresas,
    ) {}

    public function login(LoginRequest $request): JsonResponse
    {
        $sesion = $this->auth->iniciarSesion(
            $request->validated('email'),
            $request->validated('password'),
            $request->validated('dispositivo') ?? 'api',
        );

        return response()->json([
            'token' => $sesion['token'],
            'usuario' => $this->presentar($sesion['usuario']),
        ]);
    }

    public function me(Request $request): UserResource
    {
        return $this->presentar($request->user());
    }

    public function logout(Request $request): Response
    {
        $this->auth->cerrarSesion($request->user());

        return response()->noContent();
    }

    private function presentar(User $usuario): UserResource
    {
        $usuario->load('empresa');

        if ($usuario->empresa) {
            $this->empresas->cargarDetalle($usuario->empresa);
        }

        return new UserResource($usuario);
    }
}
