import { Input, Select } from '@/components/ui'
import type { DatosSuscripcion } from '@/types/empresa'

const PERIODOS = [
  { meses: 1, label: '1 mes' },
  { meses: 3, label: '3 meses' },
  { meses: 6, label: '6 meses' },
  { meses: 12, label: '1 año' },
  { meses: 24, label: '2 años' },
]

export const SUSCRIPCION_VACIA: DatosSuscripcion = { meses: 1, monto: '', observacion: '' }

export interface CamposSuscripcionProps {
  valor: DatosSuscripcion
  onChange: (valor: DatosSuscripcion) => void
  errorDe: (campo: string) => string | undefined
  /** Prefijo de los errores de la API: "suscripcion." al registrar la empresa. */
  prefijo?: string
}

/** Los datos de un periodo de alquiler. Se usan al registrar la empresa y al renovar. */
export function CamposSuscripcion({ valor, onChange, errorDe, prefijo = '' }: CamposSuscripcionProps) {
  return (
    <div className="grid gap-3 sm:grid-cols-2">
      <Select
        label="Tiempo de alquiler"
        value={valor.meses}
        error={errorDe(`${prefijo}meses`)}
        onChange={(e) => onChange({ ...valor, meses: Number(e.target.value) })}
      >
        {PERIODOS.map((p) => (
          <option key={p.meses} value={p.meses}>
            {p.label}
          </option>
        ))}
      </Select>
      <Input
        label="Monto cobrado (S/)"
        inputMode="decimal"
        required
        value={valor.monto}
        error={errorDe(`${prefijo}monto`)}
        onChange={(e) => {
          // La coma se toma como punto y lo que no es número no entra.
          const monto = e.target.value.replace(/,/g, '.')
          if (/^\d{0,7}(\.\d{0,2})?$/.test(monto)) onChange({ ...valor, monto })
        }}
      />
      <Input
        className="sm:col-span-2"
        label="Observación"
        optional
        maxLength={255}
        value={valor.observacion}
        error={errorDe(`${prefijo}observacion`)}
        onChange={(e) => onChange({ ...valor, observacion: e.target.value })}
      />
    </div>
  )
}
