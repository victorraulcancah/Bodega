<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\ActualizarPerfilRequest;
use App\Http\Requests\Auth\CambiarClaveRequest;
use App\Http\Requests\Auth\LoginRequest;
use App\Http\Resources\UserResource;
use App\Models\User;
use App\Repositories\Interfaces\EmpresaRepositoryInterface;
use App\Services\Interfaces\AuthServiceInterface;
use App\Support\CookieToken;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;

/**
 * La app móvil recibe el token en la respuesta. El panel web (panel: true) lo
 * recibe en una cookie HttpOnly, fuera del alcance de JavaScript.
 */
class AuthController extends Controller
{
    public function __construct(
        private readonly AuthServiceInterface $auth,
        private readonly EmpresaRepositoryInterface $empresas,
    ) {}

    public function login(LoginRequest $request): JsonResponse
    {
        $usuario = $this->auth->autenticar($request->validated('email'), $request->validated('password'));

        if (! $request->boolean('panel')) {
            return $this->conToken($this->auth->emitirToken($usuario), $usuario);
        }

        $this->auth->exigirAccesoAlPanel($usuario);
        $recordar = $request->boolean('recordar');

        return $this->conCookie($this->auth->emitirToken($usuario, $recordar), $recordar, $usuario);
    }

    public function refresh(Request $request): JsonResponse
    {
        $sesion = $this->auth->renovarToken();

        return $request->bearerToken() !== null
            ? $this->conToken($sesion['token'], $sesion['usuario'])
            : $this->conCookie($sesion['token'], $sesion['recordar'], $sesion['usuario']);
    }

    public function me(Request $request): UserResource
    {
        return $this->presentar($request->user());
    }

    public function actualizarPerfil(ActualizarPerfilRequest $request): UserResource
    {
        return $this->presentar($this->auth->actualizarPerfil($request->user(), $request->validated()));
    }

    public function cambiarClave(CambiarClaveRequest $request): Response
    {
        $this->auth->cambiarClave($request->user(), $request->validated('password'));

        return response()->noContent();
    }

    public function logout(): Response
    {
        $this->auth->cerrarSesion();

        return response()->noContent()->withCookie(CookieToken::borrar());
    }

    private function conToken(string $token, User $usuario): JsonResponse
    {
        return response()->json([
            'token' => $token,
            'tipo' => 'Bearer',
            'expira_en' => (int) config('jwt.ttl') * 60,
            'usuario' => $this->presentar($usuario),
        ]);
    }

    private function conCookie(string $token, bool $recordar, User $usuario): JsonResponse
    {
        return response()
            ->json(['usuario' => $this->presentar($usuario)])
            ->withCookie(CookieToken::crear($token, $recordar));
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
