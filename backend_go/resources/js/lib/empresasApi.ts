import { api } from '@/lib/apiClient'
import type {
  DatosAlta,
  DatosEdicion,
  DatosSuscripcion,
  Empresa,
  Pagina,
  ResumenEmpresas,
  Situacion,
  Suscripcion,
} from '@/types/empresa'

const BASE = '/admin/empresas'

export interface FiltrosEmpresas {
  pagina: number
  porPagina: number
  buscar: string
  situacion?: Situacion
}

/** Lo que SUNAT publica de un RUC; lo pide el servidor, que es quien tiene la clave. */
export interface DatosRuc {
  nombre: string
  nombre_comercial: string | null
  direccion: string | null
  estado: string | null
  condicion: string | null
}

export const empresasApi = {
  consultarRuc: (ruc: string) =>
    api.get<{ data: DatosRuc }>(`/admin/documentos/${ruc}`).then((r) => r.data),

  listar: ({ pagina, porPagina, buscar, situacion }: FiltrosEmpresas, signal?: AbortSignal) => {
    const query = new URLSearchParams({
      page: String(pagina),
      por_pagina: String(Math.min(porPagina, 100)),
    })
    if (buscar) query.set('buscar', buscar)
    if (situacion) query.set('situacion', situacion)

    return api.get<Pagina<Empresa>>(`${BASE}?${query}`, { signal })
  },

  resumen: () => api.get<{ data: ResumenEmpresas }>(`${BASE}/resumen`).then((r) => r.data),

  obtener: (id: number) => api.get<{ data: Empresa }>(`${BASE}/${id}`).then((r) => r.data),

  registrar: (datos: DatosAlta) => api.post<{ data: Empresa }>(BASE, datos).then((r) => r.data),

  actualizar: (id: number, datos: DatosEdicion) =>
    api.put<{ data: Empresa }>(`${BASE}/${id}`, datos).then((r) => r.data),

  cambiarEstado: (id: number, estado: Empresa['estado']) =>
    api.patch<{ data: Empresa }>(`${BASE}/${id}/estado`, { estado }).then((r) => r.data),

  historial: (id: number) =>
    api.get<{ data: Suscripcion[] }>(`${BASE}/${id}/suscripciones`).then((r) => r.data),

  renovar: (id: number, datos: DatosSuscripcion) =>
    api.post<{ data: Suscripcion }>(`${BASE}/${id}/suscripciones`, datos).then((r) => r.data),
}
