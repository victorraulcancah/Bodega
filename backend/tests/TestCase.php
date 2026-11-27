<?php

namespace Tests;

use Illuminate\Foundation\Testing\TestCase as BaseTestCase;

abstract class TestCase extends BaseTestCase
{
    /**
     * Olvida al usuario y al token de la petición anterior: en producción cada
     * petición arranca desde cero.
     */
    protected function olvidarSesion(): static
    {
        $this->app['auth']->forgetGuards();
        $this->app['tymon.jwt']->unsetToken();
        $this->flushHeaders();

        return $this;
    }

    protected function conToken(string $token): static
    {
        return $this->olvidarSesion()->withToken($token);
    }
}
