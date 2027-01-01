import { useEffect, useState } from 'react'
import type { ReactNode } from 'react'
import { Link } from '@inertiajs/react'
import { LogOut } from 'lucide-react'
import { Button, Logo, useToast } from '@/components/ui'
import { authApi } from '@/lib/authApi'
import type { Usuario } from '@/lib/authApi'

export function AdminLayout({ children }: { children: ReactNode }) {
  const [usuario, setUsuario] = useState<Usuario | null>(null)
  const toast = useToast()

  useEffect(() => {
    // Es solo el nombre de la cabecera: si falla, la pantalla muestra su propio error.
    authApi.usuarioActual().then(setUsuario).catch(() => {})
  }, [])

  const salir = async () => {
    try {
      await authApi.cerrarSesion()
      // Recarga completa: no queda en memoria nada de la sesión anterior.
      window.location.assign('/login')
    } catch {
      toast.error('No pudimos cerrar la sesión. Inténtalo de nuevo.')
    }
  }

  return (
    <div data-sys="brand" className="min-h-dvh bg-surface-alt">
      <header className="sticky top-0 z-30 border-b border-line bg-surface">
        <div className="mx-auto flex max-w-6xl items-center justify-between gap-3 px-4 py-3">
          <Link href="/admin" aria-label="Ir al inicio">
            <Logo size={32} />
          </Link>
          <div className="flex min-w-0 items-center gap-3">
            {usuario && (
              <div className="hidden min-w-0 text-right leading-tight sm:block">
                <p className="truncate text-sm font-semibold text-ink">{usuario.name}</p>
                <p className="truncate text-xs text-ink-muted">{usuario.email}</p>
              </div>
            )}
            <Button variant="secondary" size="sm" onClick={() => void salir()}>
              <LogOut size={16} />
              Salir
            </Button>
          </div>
        </div>
      </header>

      <main className="mx-auto max-w-6xl px-4 py-5">{children}</main>

      {/* Los modales se montan aquí para heredar el color de la sección. */}
      <div id="modal-root" />
    </div>
  )
}
