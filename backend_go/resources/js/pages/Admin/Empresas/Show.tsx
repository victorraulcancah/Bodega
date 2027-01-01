import { useCallback, useEffect, useState } from 'react'
import { ArrowLeft, Building2, CalendarDays, CalendarPlus, Pause, Pencil, Play, Wallet } from 'lucide-react'
import { Head, router } from '@inertiajs/react'
import { Alert, Badge, Button, Card, FilaStats, PageHeader, StatCard, SysDataTable } from '@/components/ui'
import type { DataTableColumn } from '@/components/ui'
import { ApiError } from '@/lib/apiClient'
import { fechaCorta } from '@/lib/fechas'
import { EmpresaModal } from '@/components/admin/empresas/EmpresaModal'
import { AdminLayout } from '@/components/layout/AdminLayout'
import { empresasApi } from '@/lib/empresasApi'
import { RenovarModal } from '@/components/admin/empresas/RenovarModal'
import { SITUACIONES, textoVencimiento } from '@/lib/situacion'
import { NOMBRES_LIMITE } from '@/lib/planes'
import type { ClaveLimite } from '@/lib/planes'
import type { Empresa, Suscripcion } from '@/types/empresa'
import { useCambiarEstado } from '@/hooks/useCambiarEstado'

const soles = (n: number) => `S/ ${n.toFixed(2)}`

const COLUMNAS: DataTableColumn<Suscripcion>[] = [
  { key: 'fecha_inicio', label: 'Desde', render: (s) => fechaCorta(s.fecha_inicio) },
  { key: 'fecha_fin', label: 'Hasta', render: (s) => fechaCorta(s.fecha_fin) },
  { key: 'monto', label: 'Monto', align: 'right', value: (s) => s.monto, render: (s) => soles(s.monto) },
  { key: 'observacion', label: 'Observación', render: (s) => s.observacion ?? '—' },
]

export default function EmpresaShow({ empresaId }: { empresaId: number }) {
  return (
    <AdminLayout>
      <Head title="Empresa" />
      {/* La clave reinicia el estado al pasar de una empresa a otra. */}
      <DetalleEmpresa key={empresaId} id={empresaId} />
    </AdminLayout>
  )
}

function DetalleEmpresa({ id }: { id: number }) {
  const [empresa, setEmpresa] = useState<Empresa | null>(null)
  const [historial, setHistorial] = useState<Suscripcion[]>([])
  const [error, setError] = useState('')
  const [version, setVersion] = useState(0)
  const [modal, setModal] = useState<'editar' | 'renovar' | null>(null)

  const recargar = useCallback(() => {
    setModal(null)
    setVersion((v) => v + 1)
  }, [])
  const { cambiarEstado, dialogo } = useCambiarEstado(recargar)

  useEffect(() => {
    let vigente = true

    Promise.all([empresasApi.obtener(id), empresasApi.historial(id)])
      .then(([datos, periodos]) => {
        if (!vigente) return
        setEmpresa(datos)
        setHistorial(periodos)
        setError('')
      })
      .catch((e) => {
        if (!vigente) return
        setError(
          e instanceof ApiError && e.statusCode === 404
            ? 'Esta empresa no existe.'
            : e instanceof ApiError
              ? e.message
              : 'No pudimos cargar la empresa.',
        )
      })

    return () => {
      vigente = false
    }
  }, [id, version])

  const volver = (
    <Button variant="secondary" size="sm" onClick={() => router.visit('/admin')}>
      <ArrowLeft size={16} />
      Empresas
    </Button>
  )

  if (!empresa) {
    return (
      <div className="flex flex-col items-start gap-3">
        {volver}
        {error ? <Alert>{error}</Alert> : <p className="text-sm text-ink-soft">Cargando...</p>}
      </div>
    )
  }

  const situacion = SITUACIONES[empresa.situacion]
  const cobrado = historial.reduce((suma, s) => suma + s.monto, 0)
  const activa = empresa.estado === 'activa'

  return (
    <div className="flex flex-col gap-4">
      <PageHeader
        icon={<Building2 size={20} />}
        title={empresa.nombre}
        actions={
          <>
            {volver}
            <Button variant="secondary" size="sm" onClick={() => setModal('editar')}>
              <Pencil size={16} />
              Editar
            </Button>
            <Button variant="secondary" size="sm" onClick={() => cambiarEstado(empresa)}>
              {activa ? <Pause size={16} /> : <Play size={16} />}
              {activa ? 'Suspender' : 'Activar'}
            </Button>
            <Button size="sm" onClick={() => setModal('renovar')}>
              <CalendarPlus size={16} />
              Renovar
            </Button>
          </>
        }
      />

      {error && <Alert>{error}</Alert>}

      <FilaStats>
        <StatCard
          label="Vence"
          value={empresa.vence_el ? fechaCorta(empresa.vence_el) : '—'}
          hint={textoVencimiento(empresa)}
          tono={situacion.tono === 'neutral' ? 'neutral' : situacion.tono}
          icon={<CalendarDays size={18} />}
        />
        <StatCard label="Total cobrado" value={soles(cobrado)} icon={<Wallet size={18} />} />
      </FilaStats>

      <Card>
        <div className="mb-3 flex items-center gap-2">
          <h2 className="text-sm font-bold text-ink">Datos</h2>
          <Badge tone={situacion.tono}>{situacion.label}</Badge>
        </div>
        <dl className="grid gap-3 text-sm sm:grid-cols-2 lg:grid-cols-4">
          <Dato titulo="RUC" valor={empresa.ruc} />
          <Dato titulo="Teléfono" valor={empresa.telefono} />
          <Dato titulo="Dirección" valor={empresa.direccion} />
          <Dato titulo="Dueño" valor={empresa.dueno && `${empresa.dueno.name} · ${empresa.dueno.email}`} />
        </dl>
      </Card>

      <Card>
        <div className="mb-3 flex items-center gap-2">
          <h2 className="text-sm font-bold text-ink">Plan</h2>
          <Badge tone="neutral">{empresa.plan_nombre}</Badge>
        </div>
        {empresa.uso_plan && (
          <div className="grid gap-3 text-sm sm:grid-cols-2 lg:grid-cols-4">
            {(Object.keys(NOMBRES_LIMITE) as ClaveLimite[]).map((clave) => (
              <Uso
                key={clave}
                titulo={NOMBRES_LIMITE[clave]}
                usado={empresa.uso_plan!.uso[clave]}
                limite={empresa.uso_plan!.limites[clave]}
              />
            ))}
          </div>
        )}
      </Card>

      <section className="flex flex-col gap-2">
        <h2 className="text-sm font-bold text-ink">Historial de alquiler</h2>
        <SysDataTable<Suscripcion>
          columns={COLUMNAS}
          rows={historial}
          rowKey="id"
          toolbar={false}
          empty="Todavía no hay periodos registrados."
          cardIcon={CalendarDays}
        />
      </section>

      {modal === 'editar' && <EmpresaModal empresa={empresa} onCerrar={() => setModal(null)} onGuardado={recargar} />}
      {modal === 'renovar' && <RenovarModal empresa={empresa} onCerrar={() => setModal(null)} onGuardado={recargar} />}
      {dialogo}
    </div>
  )
}

function Dato({ titulo, valor }: { titulo: string; valor?: string | null }) {
  return (
    <div className="min-w-0">
      <dt className="text-[11px] font-semibold tracking-wide text-ink-soft uppercase">{titulo}</dt>
      <dd className="break-words text-ink">{valor || '—'}</dd>
    </div>
  )
}

/** Lo usado frente al tope; en rojo cuando ya se llegó. */
function Uso({ titulo, usado, limite }: { titulo: string; usado: number; limite: number }) {
  const lleno = usado >= limite
  const ancho = Math.min(100, Math.round((usado / limite) * 100))

  return (
    <div className="min-w-0">
      <p className="text-[11px] font-semibold tracking-wide text-ink-soft uppercase">{titulo}</p>
      <p className={lleno ? 'font-semibold text-red-600' : 'text-ink'}>
        {usado} de {limite}
      </p>
      <div className="mt-1 h-1.5 overflow-hidden rounded-full bg-line">
        <div className={`h-full ${lleno ? 'bg-red-500' : 'bg-emerald-500'}`} style={{ width: `${ancho}%` }} />
      </div>
    </div>
  )
}
