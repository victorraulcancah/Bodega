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

    /**
     * Desde el panel web abre una sesión por cookie. Desde la app móvil u otro
     * cliente (sin sesión) devuelve un token.
     */
    public function login(LoginRequest $request): JsonResponse
    {
        $usuario = $this->auth->autenticar($request->validated('email'), $request->validated('password'));

        if ($request->hasSession()) {
            $this->auth->iniciarSesionWeb($usuario, $request->boolean('recordar'), $request->session());

            return response()->json(['usuario' => $this->presentar($usuario)]);
        }

        return response()->json([
            'token' => $this->auth->crearToken($usuario, $request->validated('dispositivo') ?? 'api'),
            'usuario' => $this->presentar($usuario),
        ]);
    }

    public function me(Request $request): UserResource
    {
        return $this->presentar($request->user());
    }

    public function logout(Request $request): Response
    {
        $this->auth->cerrarSesion($request->user(), $request->hasSession() ? $request->session() : null);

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
