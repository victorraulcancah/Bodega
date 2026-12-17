<?php

namespace App\Providers;

use App\Repositories\Implementations\CajaRepository;
use App\Repositories\Implementations\ClasificacionRepository;
use App\Repositories\Implementations\CompraRepository;
use App\Repositories\Implementations\ComprobanteRepository;
use App\Repositories\Implementations\ConfiguracionSunatRepository;
use App\Repositories\Implementations\ContactoRepository;
use App\Repositories\Implementations\CuentaRepository;
use App\Repositories\Implementations\EmpresaRepository;
use App\Repositories\Implementations\MedioPagoRepository;
use App\Repositories\Implementations\ProductoRepository;
use App\Repositories\Implementations\ReporteRepository;
use App\Repositories\Implementations\RolRepository;
use App\Repositories\Implementations\SerieRepository;
use App\Repositories\Implementations\SuscripcionRepository;
use App\Repositories\Implementations\UserRepository;
use App\Repositories\Implementations\VentaRepository;
use App\Repositories\Interfaces\CajaRepositoryInterface;
use App\Repositories\Interfaces\ClasificacionRepositoryInterface;
use App\Repositories\Interfaces\CompraRepositoryInterface;
use App\Repositories\Interfaces\ComprobanteRepositoryInterface;
use App\Repositories\Interfaces\ConfiguracionSunatRepositoryInterface;
use App\Repositories\Interfaces\ContactoRepositoryInterface;
use App\Repositories\Interfaces\CuentaRepositoryInterface;
use App\Repositories\Interfaces\EmpresaRepositoryInterface;
use App\Repositories\Interfaces\MedioPagoRepositoryInterface;
use App\Repositories\Interfaces\ProductoRepositoryInterface;
use App\Repositories\Interfaces\ReporteRepositoryInterface;
use App\Repositories\Interfaces\RolRepositoryInterface;
use App\Repositories\Interfaces\SerieRepositoryInterface;
use App\Repositories\Interfaces\SuscripcionRepositoryInterface;
use App\Repositories\Interfaces\UserRepositoryInterface;
use App\Repositories\Interfaces\VentaRepositoryInterface;
use App\Services\Facturacion\GeneradorPdfDompdf;
use App\Services\Facturacion\GreenterSunatGateway;
use App\Services\Implementations\Acceso\EmpresaActiva;
use App\Services\Implementations\Acceso\SuscripcionVigente;
use App\Services\Implementations\Acceso\UsuarioActivo;
use App\Services\Implementations\AuthService;
use App\Services\Implementations\CajaService;
use App\Services\Implementations\CatalogoService;
use App\Services\Implementations\CompraService;
use App\Services\Implementations\ComprobanteService;
use App\Services\Implementations\ConfiguracionSunatService;
use App\Services\Implementations\ConsultaDocumentoService;
use App\Services\Implementations\ContactoService;
use App\Services\Implementations\CreditoService;
use App\Services\Implementations\CuentaService;
use App\Services\Implementations\EmpleadoService;
use App\Services\Implementations\EmpresaService;
use App\Services\Implementations\MedioPagoService;
use App\Services\Implementations\NotificadorEnVivo;
use App\Services\Implementations\PlanService;
use App\Services\Implementations\ReporteService;
use App\Services\Implementations\RolService;
use App\Services\Implementations\SuscripcionService;
use App\Services\Implementations\UserService;
use App\Services\Implementations\VentaService;
use App\Services\Implementations\VerificadorAcceso;
use App\Services\Interfaces\AuthServiceInterface;
use App\Services\Interfaces\CajaServiceInterface;
use App\Services\Interfaces\CatalogoServiceInterface;
use App\Services\Interfaces\CompraServiceInterface;
use App\Services\Interfaces\ComprobanteServiceInterface;
use App\Services\Interfaces\ConfiguracionSunatServiceInterface;
use App\Services\Interfaces\ConsultaDocumentoServiceInterface;
use App\Services\Interfaces\ContactoServiceInterface;
use App\Services\Interfaces\CreditoServiceInterface;
use App\Services\Interfaces\CuentaServiceInterface;
use App\Services\Interfaces\EmpleadoServiceInterface;
use App\Services\Interfaces\EmpresaServiceInterface;
use App\Services\Interfaces\GeneradorPdfInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Interfaces\PlanServiceInterface;
use App\Services\Interfaces\ReglaAccesoInterface;
use App\Services\Interfaces\ReporteServiceInterface;
use App\Services\Interfaces\RolServiceInterface;
use App\Services\Interfaces\SunatGatewayInterface;
use App\Services\Interfaces\SuscripcionServiceInterface;
use App\Services\Interfaces\UserServiceInterface;
use App\Services\Interfaces\VentaServiceInterface;
use App\Services\Interfaces\VerificadorAccesoInterface;
use Illuminate\Support\ServiceProvider;

class RepositoryServiceProvider extends ServiceProvider
{
    /**
     * Interfaz => implementación. Agrega aquí cada par nuevo.
     *
     * @var array<class-string, class-string>
     */
    public array $bindings = [
        // Repositorios
        ConsultaDocumentoServiceInterface::class => ConsultaDocumentoService::class,
        UserRepositoryInterface::class => UserRepository::class,
        EmpresaRepositoryInterface::class => EmpresaRepository::class,
        SuscripcionRepositoryInterface::class => SuscripcionRepository::class,
        ConfiguracionSunatRepositoryInterface::class => ConfiguracionSunatRepository::class,
        SerieRepositoryInterface::class => SerieRepository::class,
        ComprobanteRepositoryInterface::class => ComprobanteRepository::class,
        ClasificacionRepositoryInterface::class => ClasificacionRepository::class,
        ProductoRepositoryInterface::class => ProductoRepository::class,
        CompraRepositoryInterface::class => CompraRepository::class,
        VentaRepositoryInterface::class => VentaRepository::class,

        // Servicios
        UserServiceInterface::class => UserService::class,
        AuthServiceInterface::class => AuthService::class,
        EmpresaServiceInterface::class => EmpresaService::class,
        SuscripcionServiceInterface::class => SuscripcionService::class,
        VerificadorAccesoInterface::class => VerificadorAcceso::class,
        PlanServiceInterface::class => PlanService::class,
        NotificadorInterface::class => NotificadorEnVivo::class,

        // Roles y usuarios de cada bodega
        RolRepositoryInterface::class => RolRepository::class,
        RolServiceInterface::class => RolService::class,
        EmpleadoServiceInterface::class => EmpleadoService::class,

        // Pagos y caja
        MedioPagoRepositoryInterface::class => MedioPagoRepository::class,
        MedioPagoServiceInterface::class => MedioPagoService::class,
        CajaRepositoryInterface::class => CajaRepository::class,
        CajaServiceInterface::class => CajaService::class,

        // Inventario y ventas
        CatalogoServiceInterface::class => CatalogoService::class,
        CompraServiceInterface::class => CompraService::class,
        VentaServiceInterface::class => VentaService::class,

        // Clientes, proveedores, cuentas y reportes
        ContactoRepositoryInterface::class => ContactoRepository::class,
        ContactoServiceInterface::class => ContactoService::class,
        CuentaRepositoryInterface::class => CuentaRepository::class,
        CuentaServiceInterface::class => CuentaService::class,
        CreditoServiceInterface::class => CreditoService::class,
        ReporteRepositoryInterface::class => ReporteRepository::class,
        ReporteServiceInterface::class => ReporteService::class,
        \App\Services\Interfaces\AsistenteServiceInterface::class => \App\Services\Implementations\AsistenteService::class,

        // Facturación
        ConfiguracionSunatServiceInterface::class => ConfiguracionSunatService::class,
        ComprobanteServiceInterface::class => ComprobanteService::class,
        SunatGatewayInterface::class => GreenterSunatGateway::class,
        GeneradorPdfInterface::class => GeneradorPdfDompdf::class,
    ];

    /** Se evalúan en este orden. */
    private const REGLAS_ACCESO = [
        UsuarioActivo::class,
        EmpresaActiva::class,
        SuscripcionVigente::class,
    ];

    public function register(): void
    {
        $this->app->tag(self::REGLAS_ACCESO, 'reglas.acceso');

        $this->app->when(VerificadorAcceso::class)
            ->needs(ReglaAccesoInterface::class)
            ->giveTagged('reglas.acceso');
    }
}
