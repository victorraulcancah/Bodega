import type { BadgeTone } from '@/components/ui'
import type { Empresa, Situacion } from '@/types/empresa'

export const SITUACIONES: Record<Situacion, { label: string; tono: BadgeTone }> = {
  vigente: { label: 'Vigente', tono: 'success' },
  por_vencer: { label: 'Por vencer', tono: 'warning' },
  vencida: { label: 'Vencida', tono: 'danger' },
  suspendida: { label: 'Suspendida', tono: 'neutral' },
}

const dias = (n: number) => (n === 1 ? '1 día' : `${n} días`)

/** "Vence en 5 días", "Vence hoy", "Venció hace 2 días". */
export function textoVencimiento({ dias_restantes: restantes }: Empresa): string {
  if (restantes === null) return 'Sin alquiler registrado'
  if (restantes === 0) return 'Vence hoy'
  return restantes > 0 ? `Vence en ${dias(restantes)}` : `Venció hace ${dias(-restantes)}`
}
