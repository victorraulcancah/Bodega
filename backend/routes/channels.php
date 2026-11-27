<?php

use App\Models\User;
use Illuminate\Support\Facades\Broadcast;

/*
| Canales de tiempo real. Una bodega solo puede escuchar el suyo.
*/
Broadcast::channel(
    'empresa.{empresaId}',
    fn (User $usuario, int $empresaId) => $usuario->empresa_id === $empresaId,
    ['guards' => ['api']],
);
