import { useState } from 'react'
import { ApiError } from '@/lib/apiClient'

/**
 * Estado de un formulario que se envía a la API: cargando, error general y errores por campo.
 *
 *   const { enviar, enviando, error, errorDe } = useEnvio()
 *   enviar(() => api.post(...), () => cerrar())
 *   <Input error={errorDe('dueno.email')} />
 */
export function useEnvio() {
  const [enviando, setEnviando] = useState(false)
  const [fallo, setFallo] = useState<ApiError | null>(null)

  const enviar = async <T>(accion: () => Promise<T>, alTerminar: (resultado: T) => void) => {
    setEnviando(true)
    setFallo(null)
    try {
      alTerminar(await accion())
    } catch (e) {
      setFallo(e instanceof ApiError ? e : new ApiError('No pudimos guardar los cambios.', 0))
    } finally {
      setEnviando(false)
    }
  }

  const errorDe = (campo: string): string | undefined => fallo?.campos[campo]?.[0]
  // Con errores por campo, el mensaje general solo repetiría el primero.
  const error = fallo && Object.keys(fallo.campos).length === 0 ? fallo.message : ''

  return { enviar, enviando, error, errorDe, limpiar: () => setFallo(null) }
}
