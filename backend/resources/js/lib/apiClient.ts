import { API_BASE_URL } from './const_glob'

/** Error de la API con la forma que devuelve Laravel. */
export class ApiError extends Error {
  readonly statusCode: number
  /** Errores de validación (422) por campo: "dueno.email" -> mensajes. */
  readonly campos: Record<string, string[]>
  /** Motivo de un 403 de acceso: "empresa_suspendida", "suscripcion_vencida"... */
  readonly codigo?: string

  constructor(message: string, statusCode: number, campos: Record<string, string[]> = {}, codigo?: string) {
    super(message)
    this.name = 'ApiError'
    this.statusCode = statusCode
    this.campos = campos
    this.codigo = codigo
  }
}

interface ApiErrorBody {
  message?: string
  errors?: Record<string, string[]>
  codigo?: string
}

/*
 * El panel usa la sesión del navegador (cookie de Sanctum): no se guardan tokens. Laravel exige devolver en una
 * cabecera el token CSRF que él mismo deja en la cookie XSRF-TOKEN.
 */
function cabeceras(): Headers {
  const headers = new Headers({ Accept: 'application/json', 'X-Requested-With': 'XMLHttpRequest' })
  const csrf = /(?:^|; )XSRF-TOKEN=([^;]*)/.exec(document.cookie)?.[1]
  if (csrf) headers.set('X-XSRF-TOKEN', decodeURIComponent(csrf))
  return headers
}

async function comoError(response: Response): Promise<ApiError> {
  const cuerpo = (await response.json().catch(() => ({}))) as ApiErrorBody

  // Sesión vencida: se resuelve aquí porque puede ocurrir en cualquier llamada.
  if ((response.status === 401 || response.status === 419) && window.location.pathname !== '/login') {
    window.location.assign('/login')
  }

  const mensaje =
    response.status === 419
      ? 'La página caducó. Recárgala e inténtalo de nuevo.'
      : response.status === 429
        ? 'Demasiados intentos. Espera un minuto y vuelve a probar.'
        : response.status >= 500
          ? 'El servidor tuvo un problema. Inténtalo de nuevo.'
          : (cuerpo.message ?? `Error ${response.status}`)

  return new ApiError(mensaje, response.status, cuerpo.errors ?? {}, cuerpo.codigo)
}

async function pedir(path: string, init: RequestInit): Promise<Response> {
  let response: Response
  try {
    response = await fetch(`${API_BASE_URL}${path}`, { ...init, credentials: 'same-origin' })
  } catch (e) {
    // Una petición cancelada a propósito no es un fallo de conexión.
    if (e instanceof DOMException && e.name === 'AbortError') throw e
    throw new ApiError('No pudimos conectar con el servidor. Revisa tu conexión.', 0)
  }

  if (!response.ok) throw await comoError(response)

  return response
}

export interface RequestOptions extends Omit<RequestInit, 'body' | 'headers'> {
  body?: unknown
}

export async function apiFetch<T>(path: string, options: RequestOptions = {}): Promise<T> {
  const { body, ...rest } = options

  const headers = cabeceras()
  if (body !== undefined) headers.set('Content-Type', 'application/json')

  const response = await pedir(path, {
    ...rest,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  })

  // 204 (por ejemplo al cerrar sesión) llega sin cuerpo.
  const raw = await response.text()
  return (raw ? JSON.parse(raw) : null) as T
}

/** Baja un archivo protegido de la API y lo entrega desde memoria. */
export async function obtenerArchivo(
  path: string,
  nombrePorDefecto: string,
): Promise<{ blob: Blob; nombre: string }> {
  const response = await pedir(path, { headers: cabeceras() })

  const disposicion = response.headers.get('Content-Disposition') ?? ''
  const nombre = /filename="?([^";]+)"?/i.exec(disposicion)?.[1] ?? nombrePorDefecto

  return { blob: await response.blob(), nombre }
}

/** Guarda en el disco un archivo ya traído con {@link obtenerArchivo}. */
export function guardarArchivo(blob: Blob, nombre: string): void {
  const url = URL.createObjectURL(blob)
  try {
    const enlace = document.createElement('a')
    enlace.href = url
    enlace.download = nombre
    enlace.click()
  } finally {
    URL.revokeObjectURL(url)
  }
}

export const api = {
  get: <T>(path: string, options?: RequestOptions) => apiFetch<T>(path, { ...options, method: 'GET' }),
  post: <T>(path: string, body?: unknown, options?: RequestOptions) =>
    apiFetch<T>(path, { ...options, method: 'POST', body }),
  put: <T>(path: string, body?: unknown, options?: RequestOptions) =>
    apiFetch<T>(path, { ...options, method: 'PUT', body }),
  patch: <T>(path: string, body?: unknown, options?: RequestOptions) =>
    apiFetch<T>(path, { ...options, method: 'PATCH', body }),
  del: <T>(path: string, options?: RequestOptions) =>
    apiFetch<T>(path, { ...options, method: 'DELETE' }),
}
