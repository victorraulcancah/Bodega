<?php

namespace App\Providers;

use App\Support\CookieToken;
use Illuminate\Support\ServiceProvider;
use PHPOpenSourceSaver\JWTAuth\Http\Parser\AuthHeaders;
use PHPOpenSourceSaver\JWTAuth\Http\Parser\Cookies;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        // El token solo se acepta en la cabecera Authorization o en la cookie del
        // panel. Nunca en la dirección (?token=), que queda en historiales y registros.
        $this->app['tymon.jwt.parser']->setChain([
            new AuthHeaders,
            (new Cookies(false))->setKey(CookieToken::NOMBRE),
        ]);
    }
}
