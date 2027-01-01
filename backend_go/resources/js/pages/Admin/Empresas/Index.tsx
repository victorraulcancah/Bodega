import { useCallback, useEffect, useState } from 'react'
import {
  Building2,
  CalendarPlus,
  CircleCheck,
  Eye,
  Hourglass,
  Pause,
  Pencil,
  Play,
  Plus,
  TriangleAlert,
} from 'lucide-react'
import { Head, router } from '@inertiajs/react'
import { Alert, Badge, Button, ListPage, RowAction, StatCard } from '@/components/ui'
import type { ConsultaTabla, DataTableColumn } from '@/components/ui'
import { ApiError } from '@/lib/apiClient'
import { fechaCorta } from '@/lib/fechas'
import { EmpresaModal } from '@/components/admin/empresas/EmpresaModal'
import { AdminLayout } from '@/components/layout/AdminLayout'
import { empresasApi } from '@/lib/empresasApi'
import { RenovarModal } from '@/components/admin/empresas/RenovarModal'
import { SITUACIONES, textoVencimiento } from '@/lib/situacion'
import type { Empresa, ResumenEmpresas, Situacion } from '@/types/empresa'
import { useCambiarEstado } from '@/hooks/useCambiarEstado'

const COLUMNAS: DataTableColumn<Empresa>[] = (
  [
    {
      key: 'nombre',
      label: 'Empresa',
      // Solo <span>: en el celular esta columna se pinta dentro de un párrafo.
      render: (e) => (
        <span className="block min-w-0">
          <span className="block truncate font-semibold text-ink">{e.nombre}</span>
          {e.ruc && <span className="block truncate text-xs font-normal text-ink-muted">RUC {e.ruc}</span>}
        </span>
      ),
    },
    {
      key: 'dueno',
      label: 'Dueño',
      render: (e) => (
        <div className="min-w-0">
          <p className="truncate">{e.dueno?.name ?? '—'}</p>
          {e.dueno && <p className="truncate text-xs text-ink-muted">{e.dueno.email}</p>}
        </div>
      ),
    },
    {
      key: 'vence_el',
      label: 'Vence',
      render: (e) => (
        <div>
          <p>{e.vence_el ? fechaCorta(e.vence_el) : '—'}</p>
          <p className="text-xs text-ink-muted">{textoVencimiento(e)}</p>
        </div>
      ),
    },
    {
      key: 'situacion',
      label: 'Situación',
      filterable: true,
      filterType: 'select',
      filterOptions: Object.entries(SITUACIONES).map(([value, s]) => ({ value, label: s.label })),
      render: (e) => <Badge tone={SITUACIONES[e.situacion].tono}>{SITUACIONES[e.situacion].label}</Badge>,
    },
  ] satisfies DataTableColumn<Empresa>[]
).map((columna) => ({
  // La API busca y filtra; ordenar o buscar por columna no está disponible.
  sortable: false,
  searchable: false,
  filterable: false,
  ...columna,
}))

const verDetalle = (empresa: Empresa) => router.visit(`/admin/empresas/${empresa.id}`)

export default function EmpresasIndex() {
  return (
    <AdminLayout>
      <Head title="Empresas" />
      <ListadoEmpresas />
    </AdminLayout>
  )
}

/** Va dentro del layout para que sus avisos y modales hereden sus estilos. */
function ListadoEmpresas() {
  const [consulta, setConsulta] = useState<ConsultaTabla | null>(null)
  const [version, setVersion] = useState(0)
  const [empresas, setEmpresas] = useState<Empresa[]>([])
  const [total, setTotal] = useState(0)
  const [resumen, setResumen] = useState<ResumenEmpresas | null>(null)
  const [cargando, setCargando] = useState(true)
  const [error, setError] = useState('')
  const [formulario, setFormulario] = useState<{ empresa?: Empresa } | null>(null)
  const [porRenovar, setPorRenovar] = useState<Empresa | null>(null)
  const [filtroPedido, setFiltroPedido] = useState<{ column: string; value: string; vez: number }>()

  const recargar = useCallback(() => setVersion((v) => v + 1), [])
  const { cambiarEstado, dialogo } = useCambiarEstado(recargar)

  useEffect(() => {
    if (!consulta) return
    const control = new AbortController()
    setCargando(true)

    empresasApi
      .listar(
        {
          pagina: consulta.pagina,
          porPagina: consulta.porPagina,
          buscar: consulta.buscar,
          situacion: consulta.filtros.find((f) => f.columna === 'situacion')?.valor as Situacion | undefined,
        },
        control.signal,
      )
      .then((pagina) => {
        setEmpresas(pagina.data)
        setTotal(pagina.meta.total)
        setError('')
        setCargando(false)
      })
      .catch((e) => {
        // Cancelada porque ya se pidió otra consulta.
        if (control.signal.aborted) return
        setError(e instanceof ApiError ? e.message : 'No pudimos cargar las empresas.')
        setCargando(false)
      })

    return () => control.abort()
  }, [consulta, version])

  useEffect(() => {
    // Las tarjetas son informativas: si fallan, la tabla ya muestra el error.
    empresasApi.resumen().then(setResumen).catch(() => {})
  }, [version])

  const filtrar = (situacion: Situacion) =>
    setFiltroPedido((previo) => ({ column: 'situacion', value: situacion, vez: (previo?.vez ?? 0) + 1 }))

  const tarjeta = (situacion: Situacion) => ({
    value: String(resumen?.[situacion] ?? '—'),
    accion: { label: 'Ver', onClick: () => filtrar(situacion) },
  })

  const guardado = () => {
    setFormulario(null)
    setPorRenovar(null)
    recargar()
  }

  return (
    <ListPage<Empresa>
      icon={<Building2 size={20} />}
      title="Empresas"
      description="Bodegas que alquilan la aplicación"
      actions={
        <Button onClick={() => setFormulario({})}>
          <Plus size={18} />
          Nueva empresa
        </Button>
      }
      alert={error && <Alert>{error}</Alert>}
      stats={
        <>
          <StatCard label="Vigentes" tono="success" icon={<CircleCheck size={18} />} {...tarjeta('vigente')} />
          <StatCard label="Por vencer" tono="warning" icon={<Hourglass size={18} />} {...tarjeta('por_vencer')} />
          <StatCard label="Vencidas" tono="danger" icon={<TriangleAlert size={18} />} {...tarjeta('vencida')} />
          <StatCard label="Suspendidas" tono="neutral" icon={<Pause size={18} />} {...tarjeta('suspendida')} />
        </>
      }
      columns={COLUMNAS}
      rows={empresas}
      rowKey="id"
      servidor={{ total, cargando, onConsulta: setConsulta }}
      filtroPedido={filtroPedido}
      searchPlaceholder="Buscar por nombre o RUC"
      empty="No hay empresas para mostrar."
      cardIcon={Building2}
      onRowClick={verDetalle}
      actionsWidth={170}
      rowActions={(e) => (
        <>
          <RowAction label="Ver detalle" tone="view" onClick={() => verDetalle(e)}>
            <Eye />
          </RowAction>
          <RowAction label="Renovar alquiler" tone="success" onClick={() => setPorRenovar(e)}>
            <CalendarPlus />
          </RowAction>
          <RowAction label="Editar" tone="edit" onClick={() => setFormulario({ empresa: e })}>
            <Pencil />
          </RowAction>
          <RowAction
            label={e.estado === 'activa' ? 'Suspender' : 'Activar'}
            tone={e.estado === 'activa' ? 'warning' : 'success'}
            onClick={() => cambiarEstado(e)}
          >
            {e.estado === 'activa' ? <Pause /> : <Play />}
          </RowAction>
        </>
      )}
    >
      {formulario && (
        <EmpresaModal empresa={formulario.empresa} onCerrar={() => setFormulario(null)} onGuardado={guardado} />
      )}
      {porRenovar && (
        <RenovarModal empresa={porRenovar} onCerrar={() => setPorRenovar(null)} onGuardado={guardado} />
      )}
      {dialogo}
    </ListPage>
  )
}
