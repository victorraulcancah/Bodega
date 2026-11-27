import { useState } from 'react'
import type { FormEvent } from 'react'
import { Lock, Mail } from 'lucide-react'
import { Alert, Button, Card, Checkbox, Input, Logo } from '../../components/ui'
import { ApiError } from '../../lib/apiClient'
import { saveSession } from '../../lib/authStorage'
import { authApi } from './authApi'
import type { Usuario } from './authApi'

export function LoginPage({ onIngresar }: { onIngresar: (usuario: Usuario) => void }) {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [recordar, setRecordar] = useState(false)
  const [error, setError] = useState('')
  const [enviando, setEnviando] = useState(false)

  const enviar = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    setEnviando(true)
    try {
      const { token, usuario } = await authApi.iniciarSesion(email, password)

      // El panel es solo del proveedor; las bodegas entran desde la app.
      if (usuario.rol !== 'superadmin') {
        await authApi.descartarToken(token).catch(() => {})
        setError('Este panel es solo para el administrador. Ingresa desde la aplicación.')
        return
      }

      saveSession(token, usuario, recordar)
      onIngresar(usuario)
    } catch (err) {
      setError(err instanceof ApiError ? (err.campos.email?.[0] ?? err.message) : 'No pudimos iniciar sesión.')
    } finally {
      setEnviando(false)
    }
  }

  return (
    <main className="flex min-h-dvh items-center justify-center bg-surface-alt p-4">
      <Card className="w-full max-w-sm">
        <form onSubmit={(e) => void enviar(e)} className="flex flex-col gap-4">
          <div className="flex flex-col items-center gap-2 text-center">
            <Logo size={44} />
            <p className="text-sm text-ink-muted">Panel de administración</p>
          </div>

          {error && <Alert>{error}</Alert>}

          <Input
            label="Correo"
            type="email"
            size="lg"
            icon={<Mail size={18} />}
            autoComplete="username"
            required
            autoFocus
            value={email}
            onChange={(e) => setEmail(e.target.value)}
          />
          <Input
            label="Contraseña"
            type="password"
            size="lg"
            icon={<Lock size={18} />}
            revealable
            autoComplete="current-password"
            required
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
          <Checkbox label="Recordarme" checked={recordar} onChange={(e) => setRecordar(e.target.checked)} />

          <Button type="submit" size="lg" block loading={enviando}>
            Ingresar
          </Button>
        </form>
      </Card>
    </main>
  )
}
