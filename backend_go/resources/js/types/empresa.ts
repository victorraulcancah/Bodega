import type { ClaveLimite, CodigoPlan } from '@/lib/planes'

export type Situacion = 'vigente' | 'por_vencer' | 'vencida' | 'suspendida'

export interface Empresa {
  id: number
  nombre: string
  ruc: string | null
  telefono: string | null
  direccion: string | null
  estado: 'activa' | 'suspendida'
  plan: CodigoPlan
  plan_nombre: string
  /** Solo en el detalle: los topes del plan y lo que la bodega lleva usado. */
  uso_plan?: UsoPlan
  situacion: Situacion
  vence_el: string | null
  /** Negativo si ya venció; 0 si vence hoy. */
  dias_restantes: number | null
  dueno?: { id: number; name: string; email: string } | null
  creada_el: string
}

export interface UsoPlan {
  limites: Record<ClaveLimite, number>
  uso: Record<ClaveLimite, number>
}

export interface Suscripcion {
  id: number
  fecha_inicio: string
  fecha_fin: string
  monto: number
  observacion: string | null
  registrada_el: string
}

export type ResumenEmpresas = Record<'total' | Situacion, number>

export interface Pagina<T> {
  data: T[]
  meta: { total: number; current_page: number; last_page: number; per_page: number }
}

export interface DatosEmpresa {
  nombre: string
  ruc: string
  telefono: string
  direccion: string
  plan: CodigoPlan
}

export interface DatosDueno {
  name: string
  email: string
  password: string
}

/** Al editar, el dueño es opcional y la contraseña vacía deja la que tiene. */
export interface DatosEdicion extends DatosEmpresa {
  dueno?: DatosDueno
}

export interface DatosSuscripcion {
  meses: number
  monto: string
  observacion: string
}

export interface DatosAlta extends DatosEmpresa {
  dueno: DatosDueno
  suscripcion: DatosSuscripcion
}
