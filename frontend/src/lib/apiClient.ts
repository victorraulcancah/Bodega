import { API_BASE_URL } from './const_glob'
import { clearSession, getToken } from './authStorage'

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
 * Sesión que dejó de valer: token borrado (401) o acceso retirado (403 con código). Se resuelve aquí, una vez, porque
 * puede ocurrir en cualquier llamada. Se recarga a la raíz y, sin sesión, la app muestra el login.
 */
let sesionTerminada = false

function terminarSesion() {
  // Una sola vez: una pantalla dispara varias llamadas y todas fallan.
  if (sesionTerminada) return
  sesionTerminada = true

  clearSession()
  window.location.assign('/')
}

async function comoError(response: Response, conToken: boolean): Promise<ApiError> {
  const cuerpo = (await response.json().catch(() => ({}))) as ApiErrorBody

  // Solo si la llamada llevaba token: un login fallido no es una sesión vencida.
  if (conToken && (response.status === 401 || (response.status === 403 && cuerpo.codigo))) {
    terminarSesion()
  }

  const mensaje =
    response.status === 429
      ? 'Demasiados intentos. Espera un minuto y vuelve a probar.'
      : response.status >= 500
        ? 'El servidor tuvo un problema. Inténtalo de nuevo.'
        : (cuerpo.message ?? `Error ${response.status}`)

  return new ApiError(mensaje, response.status, cuerpo.errors ?? {}, cuerpo.codigo)
}

async function pedir(path: string, init: RequestInit): Promise<Response> {
  try {
    return await fetch(`${API_BASE_URL}${path}`, init)
  } catch (e) {
    // Una petición cancelada a propósito no es un fallo de conexión.
    if (e instanceof DOMException && e.name === 'AbortError') throw e
    throw new ApiError('No pudimos conectar con el servidor. Revisa tu conexión.', 0)
  }
}

export interface RequestOptions extends Omit<RequestInit, 'body'> {
  body?: unknown
  /** Adjunta el token guardado en la cabecera Authorization. Por defecto true. */
  auth?: boolean
}

export async function apiFetch<T>(path: string, options: RequestOptions = {}): Promise<T> {
  const { body, auth = true, headers, ...rest } = options

  const finalHeaders = new Headers(headers)
  finalHeaders.set('Accept', 'application/json')
  if (body !== undefined) finalHeaders.set('Content-Type', 'application/json')

  const token = auth ? getToken() : null
  if (token) finalHeaders.set('Authorization', `Bearer ${token}`)

  const response = await pedir(path, {
    ...rest,
    headers: finalHeaders,
    body: body === undefined ? undefined : JSON.stringify(body),
  })

  if (!response.ok) throw await comoError(response, Boolean(token))

  // 204 (por ejemplo al cerrar sesión) llega sin cuerpo.
  const raw = await response.text()
  return (raw ? JSON.parse(raw) : null) as T
}

/**
 * Baja un archivo protegido de la API. Un `<a href>` no manda el token, así que se trae y se entrega desde memoria.
 */
export async function obtenerArchivo(
  path: string,
  nombrePorDefecto: string,
): Promise<{ blob: Blob; nombre: string }> {
  const headers = new Headers({ Accept: 'application/json' })
  const token = getToken()
  if (token) headers.set('Authorization', `Bearer ${token}`)

  const response = await pedir(path, { headers })
  if (!response.ok) throw await comoError(response, Boolean(token))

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
