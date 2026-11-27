import { useState } from 'react'
import type { FormEvent } from 'react'
import { Alert, Button, Modal, useToast } from '@/components/ui'
import { fechaCorta } from '@/lib/fechas'
import { useEnvio } from '@/hooks/useEnvio'
import { CamposSuscripcion, SUSCRIPCION_VACIA } from './CamposSuscripcion'
import { empresasApi } from '@/lib/empresasApi'
import type { Empresa } from '@/types/empresa'

export interface RenovarModalProps {
  empresa: Empresa
  onCerrar: () => void
  onGuardado: () => void
}

const FORMULARIO = 'form-renovar'

export function RenovarModal({ empresa, onCerrar, onGuardado }: RenovarModalProps) {
  const [suscripcion, setSuscripcion] = useState(SUSCRIPCION_VACIA)
  const { enviar, enviando, error, errorDe } = useEnvio()
  const toast = useToast()

  const guardar = (e: FormEvent) => {
    e.preventDefault()
    void enviar(
      () => empresasApi.renovar(empresa.id, suscripcion),
      (periodo) => {
        toast.exito(`Alquiler renovado hasta el ${fechaCorta(periodo.fecha_fin)}.`)
        onGuardado()
      },
    )
  }

  const vigente = empresa.dias_restantes !== null && empresa.dias_restantes >= 0

  return (
    <Modal
      open
      title="Renovar alquiler"
      description={empresa.nombre}
      onClose={onCerrar}
      footer={
        <>
          <Button variant="secondary" size="sm" onClick={onCerrar}>
            Cancelar
          </Button>
          <Button type="submit" form={FORMULARIO} size="sm" loading={enviando}>
            Renovar
          </Button>
        </>
      }
    >
      <form id={FORMULARIO} onSubmit={guardar} className="flex flex-col gap-3">
        {error && <Alert>{error}</Alert>}

        <Alert tone="info">
          {vigente
            ? `El nuevo periodo empieza al día siguiente del ${fechaCorta(empresa.vence_el!)}, sin perder días.`
            : 'El nuevo periodo empieza hoy.'}
        </Alert>
        {empresa.estado === 'suspendida' && (
          <Alert tone="warning">La empresa está suspendida: además de renovar, actívala para que pueda ingresar.</Alert>
        )}

        <CamposSuscripcion valor={suscripcion} onChange={setSuscripcion} errorDe={errorDe} />
      </form>
    </Modal>
  )
}
