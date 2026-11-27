import { useState } from 'react'
import { Navigate, Route, Routes, useNavigate } from 'react-router-dom'
import { AdminLayout } from './components/layout/AdminLayout'
import { authApi } from './features/auth/authApi'
import type { Usuario } from './features/auth/authApi'
import { LoginPage } from './features/auth/LoginPage'
import { EmpresaDetallePage } from './features/empresas/EmpresaDetallePage'
import { EmpresasPage } from './features/empresas/EmpresasPage'
import { clearSession, getUsuario } from './lib/authStorage'

function App() {
  const [usuario, setUsuario] = useState<Usuario | null>(() => getUsuario<Usuario>())
  const navigate = useNavigate()

  if (!usuario) return <LoginPage onIngresar={setUsuario} />

  const salir = async () => {
    // Si el servidor no responde, igual se cierra la sesión en este navegador.
    await authApi.cerrarSesion().catch(() => {})
    clearSession()
    setUsuario(null)
    navigate('/', { replace: true })
  }

  return (
    <AdminLayout usuario={usuario} onSalir={() => void salir()}>
      <Routes>
        <Route path="/" element={<EmpresasPage />} />
        <Route path="/empresas/:id" element={<EmpresaDetallePage />} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
    </AdminLayout>
  )
}

export default App
