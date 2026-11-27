import { api } from '../../lib/apiClient'

export interface Usuario {
  id: number
  name: string
  email: string
  rol: 'superadmin' | 'dueno' | 'vendedor'
}

export const authApi = {
  iniciarSesion: (email: string, password: string) =>
    api.post<{ token: string; usuario: Usuario }>(
      '/auth/login',
      { email, password, dispositivo: 'panel-web' },
      { auth: false },
    ),

  cerrarSesion: () => api.post<null>('/auth/logout'),

  /** Anula un token que no se va a guardar en el navegador. */
  descartarToken: (token: string) =>
    api.post<null>('/auth/logout', undefined, { auth: false, headers: { Authorization: `Bearer ${token}` } }),
}
