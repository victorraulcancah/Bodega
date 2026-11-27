import { Store } from 'lucide-react'
import { cn } from './cn'

export interface LogoProps {
  /** Alto en px del icono; el texto acompaña. */
  size?: number
  /** Solo el icono, para espacios estrechos. */
  soloIcono?: boolean
  className?: string
}

/** Marca provisional de la plataforma: cámbiala aquí y cambia en todas partes. */
export function Logo({ size = 36, soloIcono = false, className }: LogoProps) {
  return (
    <span className={cn('inline-flex items-center gap-2.5', className)}>
      <span
        className="ui-brand inline-flex shrink-0 items-center justify-center rounded-field"
        style={{ width: size, height: size }}
      >
        <Store size={size * 0.55} aria-hidden />
      </span>
      {!soloIcono && (
        <span className="font-bold tracking-tight text-ink" style={{ fontSize: size * 0.5 }}>
          Bodega
        </span>
      )}
    </span>
  )
}
