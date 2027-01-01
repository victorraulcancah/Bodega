import { useState } from 'react'
import type { FormEvent } from 'react'
import { Alert, Button, DocumentoInput, Input, Modal } from '@/components/ui'
import { Select } from '@/components/ui/Select'
import { useToast } from '@/components/ui'
import { useEnvio } from '@/hooks/useEnvio'
import { CamposSuscripcion, SUSCRIPCION_VACIA } from './CamposSuscripcion'
import { ApiError } from '@/lib/apiClient'
import { empresasApi } from '@/lib/empresasApi'
import { PLANES } from '@/lib/planes'
import type { CodigoPlan } from '@/lib/planes'
import type { Empresa } from '@/types/empresa'

export interface EmpresaModalProps {
  /** Sin empresa se registra una nueva; con empresa se editan sus datos. */
  empresa?: Empresa
  onCerrar: () => void
  onGuardado: () => void
}

const FORMULARIO = 'form-empresa'

/** Se monta solo cuando está abierto, así cada vez arranca limpio. */
export function EmpresaModal({ empresa, onCerrar, onGuardado }: EmpresaModalProps) {
  const [datos, setDatos] = useState({
    nombre: empresa?.nombre ?? '',
    ruc: empresa?.ruc ?? '',
    telefono: empresa?.telefono ?? '',
    direccion: empresa?.direccion ?? '',
    // Una bodega nueva empieza en el plan más chico: se sube cuando lo pide.
    plan: (empresa?.plan ?? 'basico') as CodigoPlan,
  })
  const [dueno, setDueno] = useState({
    name: empresa?.dueno?.name ?? '',
    email: empresa?.dueno?.email ?? '',
    password: '',
  })
  const [suscripcion, setSuscripcion] = useState(SUSCRIPCION_VACIA)
  const { enviar, enviando, error, errorDe } = useEnvio()
  const toast = useToast()
  const [buscando, setBuscando] = useState(false)
  const [consulta, setConsulta] = useState({ texto: '', fallo: false })

  /** Llena la dirección y, si está vacío, el nombre con lo que publica SUNAT. */
  const buscarRuc = async (ruc: string) => {
    setBuscando(true)
    setConsulta({ texto: '', fallo: false })
    try {
      const hallado = await empresasApi.consultarRuc(ruc)
      setDatos((antes) => ({
        ...antes,
        nombre: antes.nombre.trim() || (hallado.nombre_comercial ?? hallado.nombre),
        direccion: hallado.direccion ?? antes.direccion,
      }))
      const situacion = [hallado.estado, hallado.condicion].filter(Boolean).join(' · ')
      setConsulta({ texto: [hallado.nombre, situacion].filter(Boolean).join(' — '), fallo: false })
    } catch (e) {
      const texto = e instanceof ApiError ? e.message : 'No pudimos consultar el RUC.'
      setConsulta({ texto, fallo: true })
    } finally {
      setBuscando(false)
    }
  }

  const guardar = (e: FormEvent) => {
    e.preventDefault()
    void enviar(
      () =>
        empresa
          ? empresasApi.actualizar(empresa.id, { ...datos, ...(empresa.dueno ? { dueno } : {}) })
          : empresasApi.registrar({ ...datos, dueno, suscripcion }),
      () => {
        toast.exito(empresa ? 'Empresa actualizada.' : 'Empresa registrada. Ya puede ingresar.')
        onGuardado()
      },
    )
  }

  const campo = (nombre: keyof typeof datos) => ({
    value: datos[nombre],
    error: errorDe(nombre),
    onChange: (e: { target: { value: string } }) => setDatos({ ...datos, [nombre]: e.target.value }),
  })

  const campoDueno = (nombre: keyof typeof dueno) => ({
    value: dueno[nombre],
    error: errorDe(`dueno.${nombre}`),
    onChange: (e: { target: { value: string } }) => setDueno({ ...dueno, [nombre]: e.target.value }),
  })

  return (
    <Modal
      open
      size="lg"
      title={empresa ? 'Editar empresa' : 'Nueva empresa'}
      onClose={onCerrar}
      footer={
        <>
          <Button variant="secondary" size="sm" onClick={onCerrar}>
            Cancelar
          </Button>
          <Button type="submit" form={FORMULARIO} size="sm" loading={enviando}>
            {empresa ? 'Guardar cambios' : 'Registrar empresa'}
          </Button>
        </>
      }
    >
      <form id={FORMULARIO} onSubmit={guardar} className="flex flex-col gap-4">
        {error && <Alert>{error}</Alert>}

        <div className="grid gap-3 sm:grid-cols-2">
          <Input className="sm:col-span-2" label="Nombre de la bodega" required autoFocus maxLength={150} {...campo('nombre')} />
          <DocumentoInput
            tipo="RUC"
            tipoFijo
            label="RUC"
            optional
            value={datos.ruc}
            error={errorDe('ruc')}
            onChange={(ruc) => setDatos((antes) => ({ ...antes, ruc }))}
            onBuscar={buscarRuc}
            buscando={buscando}
          />
          <Input
            label="Teléfono"
            optional
            inputMode="numeric"
            maxLength={12}
            {...campo('telefono')}
            onChange={(e) => {
              const telefono = e.target.value.replace(/\D/g, '')
              setDatos((antes) => ({ ...antes, telefono }))
            }}
          />
          {consulta.texto && (
            <p role="status" className={`text-xs sm:col-span-2 ${consulta.fallo ? 'text-red-600' : 'text-ink-soft'}`}>
              {consulta.texto}
            </p>
          )}
          <Input className="sm:col-span-2" label="Dirección" optional maxLength={255} {...campo('direccion')} />
          <Select
            className="sm:col-span-2"
            label="Plan"
            value={datos.plan}
            error={errorDe('plan')}
            onChange={(e) => setDatos((antes) => ({ ...antes, plan: e.target.value as CodigoPlan }))}
          >
            {PLANES.map((plan) => (
              <option key={plan.codigo} value={plan.codigo}>
                {plan.nombre} · S/ {plan.precio} al mes
              </option>
            ))}
          </Select>
        </div>

        {(!empresa || empresa.dueno) && (
          <fieldset className="grid gap-3 border-t border-line pt-3 sm:grid-cols-2">
            <p className="ui-label sm:col-span-2">Usuario dueño (con este ingresa a la app)</p>
            <Input className="sm:col-span-2" label="Nombre" required {...campoDueno('name')} />
            <Input label="Correo" type="email" required autoComplete="off" {...campoDueno('email')} />
            <Input
              label={empresa ? 'Nueva contraseña' : 'Contraseña'}
              type="password"
              revealable
              required={!empresa}
              optional={!!empresa}
              minLength={8}
              autoComplete="new-password"
              placeholder={empresa ? 'Déjala vacía para no cambiarla' : undefined}
              {...campoDueno('password')}
            />
          </fieldset>
        )}

        {!empresa && (
          <>
            <fieldset className="flex flex-col gap-3 border-t border-line pt-3">
              <p className="ui-label">Primer periodo (empieza hoy)</p>
              <CamposSuscripcion valor={suscripcion} onChange={setSuscripcion} errorDe={errorDe} prefijo="suscripcion." />
            </fieldset>
          </>
        )}
      </form>
    </Modal>
  )
}
