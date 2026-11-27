import { api } from '@/lib/apiClient'

export interface Usuario {
  id: number
  name: string
  email: string
  rol: 'superadmin' | 'dueno' | 'vendedor'
}

export const authApi = {
  /** Para el panel, la API deja el token en una cookie que JavaScript no puede leer. */
  iniciarSesion: (email: string, password: string, recordar: boolean) =>
    api.post<{ usuario: Usuario }>('/auth/login', { email, password, recordar, panel: true }),

  usuarioActual: () => api.get<{ data: Usuario }>('/auth/me').then((r) => r.data),

  cerrarSesion: () => api.post<null>('/auth/logout'),
}
