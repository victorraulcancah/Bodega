import { api } from '@/lib/apiClient'
import type {
  DatosAlta,
  DatosEmpresa,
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

export const empresasApi = {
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

  actualizar: (id: number, datos: DatosEmpresa) =>
    api.put<{ data: Empresa }>(`${BASE}/${id}`, datos).then((r) => r.data),

  cambiarEstado: (id: number, estado: Empresa['estado']) =>
    api.patch<{ data: Empresa }>(`${BASE}/${id}/estado`, { estado }).then((r) => r.data),

  historial: (id: number) =>
    api.get<{ data: Suscripcion[] }>(`${BASE}/${id}/suscripciones`).then((r) => r.data),

  renovar: (id: number, datos: DatosSuscripcion) =>
    api.post<{ data: Suscripcion }>(`${BASE}/${id}/suscripciones`, datos).then((r) => r.data),
}
