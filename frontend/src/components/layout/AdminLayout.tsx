import type { ReactNode } from 'react'
import { LogOut } from 'lucide-react'
import { Link } from 'react-router-dom'
import { Button, Logo } from '../ui'

export interface AdminLayoutProps {
  usuario: { name: string; email: string }
  onSalir: () => void
  children: ReactNode
}

export function AdminLayout({ usuario, onSalir, children }: AdminLayoutProps) {
  return (
    <div data-sys="brand" className="min-h-dvh bg-surface-alt">
      <header className="sticky top-0 z-30 border-b border-line bg-surface">
        <div className="mx-auto flex max-w-6xl items-center justify-between gap-3 px-4 py-3">
          <Link to="/" aria-label="Ir al inicio">
            <Logo size={32} />
          </Link>
          <div className="flex min-w-0 items-center gap-3">
            <div className="hidden min-w-0 text-right leading-tight sm:block">
              <p className="truncate text-sm font-semibold text-ink">{usuario.name}</p>
              <p className="truncate text-xs text-ink-muted">{usuario.email}</p>
            </div>
            <Button variant="secondary" size="sm" onClick={onSalir}>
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
