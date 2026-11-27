import { api } from '@/lib/apiClient'

export interface Usuario {
  id: number
  name: string
  email: string
  rol: 'superadmin' | 'dueno' | 'vendedor'
}

export const authApi = {
  /** Desde el navegador la API abre una sesión por cookie. */
  iniciarSesion: (email: string, password: string, recordar: boolean) =>
    api.post<{ usuario: Usuario }>('/auth/login', { email, password, recordar }),

  usuarioActual: () => api.get<{ data: Usuario }>('/auth/me').then((r) => r.data),

  cerrarSesion: () => api.post<null>('/auth/logout'),
}
