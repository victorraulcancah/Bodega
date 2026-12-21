import { useEffect, useState } from 'react'
import type { FormEvent } from 'react'
import { Head, router } from '@inertiajs/react'
import { Lock, Mail } from 'lucide-react'
import { Alert, Button, Card, Checkbox, Input, Logo } from '@/components/ui'
import { ApiError, renovarSesion } from '@/lib/apiClient'
import { authApi } from '@/lib/authApi'

export default function Login() {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [recordar, setRecordar] = useState(false)
  const [error, setError] = useState('')
  const [enviando, setEnviando] = useState(false)

  // Con el token vencido pero aún renovable, se vuelve al panel sin pedir la contraseña.
  useEffect(() => {
    void renovarSesion().then((renovada) => renovada && router.visit('/admin'))
  }, [])

  const enviar = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    setEnviando(true)
    try {
      await authApi.iniciarSesion(email, password, recordar)
      router.visit('/admin')
    } catch (err) {
      setError(err instanceof ApiError ? (err.campos.email?.[0] ?? err.message) : 'No pudimos iniciar sesión.')
      setEnviando(false)
    }
  }

  return (
    <main className="flex min-h-dvh flex-col items-center justify-center gap-4 bg-surface-alt p-4">
      <Head title="Ingresar" />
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
      <p className="text-sm text-ink-muted">
        Desarrollado por{' '}
        <a href="https://brintech.tech/" target="_blank" rel="noreferrer" className="font-semibold underline">
          Brintech
        </a>
      </p>
    </main>
  )
}
