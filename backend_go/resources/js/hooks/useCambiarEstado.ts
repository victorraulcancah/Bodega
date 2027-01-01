import { useConfirmacion, useToast } from '@/components/ui'
import { ApiError } from '@/lib/apiClient'
import { empresasApi } from '@/lib/empresasApi'
import type { Empresa } from '@/types/empresa'

/** Suspender o activar una empresa, con confirmación. Hay que pintar el `dialogo` que devuelve. */
export function useCambiarEstado(alCambiar: () => void) {
  const { confirmar, dialogo } = useConfirmacion()
  const toast = useToast()

  const cambiarEstado = (empresa: Empresa) => {
    const suspender = empresa.estado === 'activa'

    confirmar({
      titulo: suspender ? 'Suspender empresa' : 'Activar empresa',
      mensaje: suspender
        ? `Los usuarios de ${empresa.nombre} dejarán de tener acceso de inmediato.`
        : `Los usuarios de ${empresa.nombre} podrán ingresar si su alquiler está vigente.`,
      confirmar: suspender ? 'Suspender' : 'Activar',
      tono: suspender ? 'warning' : 'pregunta',
      accion: async () => {
        try {
          await empresasApi.cambiarEstado(empresa.id, suspender ? 'suspendida' : 'activa')
          toast.exito(suspender ? 'Empresa suspendida.' : 'Empresa activada.')
          alCambiar()
        } catch (e) {
          toast.error(e instanceof ApiError ? e.message : 'No pudimos cambiar el estado.')
        }
      },
    })
  }

  return { cambiarEstado, dialogo }
}
