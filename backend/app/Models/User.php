<?php

namespace App\Models;

// use Illuminate\Contracts\Auth\MustVerifyEmail;
use App\Enums\Rol;
use App\Support\Permisos;
use App\Support\Planes;
use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use PHPOpenSourceSaver\JWTAuth\Contracts\JWTSubject;

#[Fillable(['empresa_id', 'name', 'email', 'password', 'rol', 'rol_id', 'activo'])]
#[Hidden(['password', 'remember_token'])]
class User extends Authenticatable implements JWTSubject
{
    /** @use HasFactory<UserFactory> */
    use HasFactory, Notifiable;

    protected $attributes = [
        'rol' => 'vendedor',
        'activo' => true,
    ];

    public function empresa(): BelongsTo
    {
        return $this->belongsTo(Empresa::class);
    }

    /** El rol que le puso su bodega; el dueño no lo necesita. */
    public function rolBodega(): BelongsTo
    {
        return $this->belongsTo(RolBodega::class, 'rol_id');
    }

    public function esSuperAdmin(): bool
    {
        return $this->rol === Rol::SuperAdmin;
    }

    public function esDueno(): bool
    {
        return $this->rol === Rol::Dueno;
    }

    /**
     * Lo que puede ver y hacer en su bodega.
     *
     * @return array<int, string>
     */
    public function permisos(): array
    {
        $permisos = match (true) {
            $this->esSuperAdmin() => [],
            $this->esDueno() => Permisos::todos(),
            $this->rol_id === null => config('permisos.sin_rol'),
            default => Permisos::completar($this->rolBodega?->permisos ?? []),
        };

        // Lo que el plan de la bodega no incluye no se ve ni se puede usar.
        return $this->empresa_id === null || $this->empresa === null
            ? $permisos
            : Planes::filtrar($this->empresa, $permisos);
    }

    /** Si tiene al menos uno de esos permisos. */
    public function puede(string ...$permisos): bool
    {
        return array_intersect($permisos, $this->permisos()) !== [];
    }

    public function nombreDelRol(): string
    {
        return match (true) {
            $this->esSuperAdmin() => 'Superadministrador',
            $this->esDueno() => 'Dueño',
            default => $this->rolBodega?->nombre ?? 'Vendedor',
        };
    }

    public function getJWTIdentifier(): mixed
    {
        return $this->getKey();
    }

    /**
     * El token solo identifica al usuario: rol, empresa y vigencia se leen de la
     * base de datos en cada petición.
     *
     * @return array<string, mixed>
     */
    public function getJWTCustomClaims(): array
    {
        return [];
    }

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'rol' => Rol::class,
            'activo' => 'boolean',
            'rol_id' => 'integer',
        ];
    }
}
