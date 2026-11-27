import { createInertiaApp } from '@inertiajs/react'
import type { ResolvedComponent } from '@inertiajs/react'
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { ToastProvider } from '@/components/ui'

createInertiaApp({
  title: (titulo) => (titulo ? `${titulo} · Bodega` : 'Bodega'),
  // Carga diferida: cada página es un archivo aparte.
  resolve: (nombre) => {
    const paginas = import.meta.glob<ResolvedComponent>('./pages/**/*.tsx', { import: 'default' })
    const pagina = paginas[`./pages/${nombre}.tsx`]
    if (!pagina) throw new Error(`Página "${nombre}" no encontrada en ./pages/${nombre}.tsx`)
    return pagina()
  },
  setup({ el, App, props }) {
    createRoot(el!).render(
      <StrictMode>
        <ToastProvider>
          <App {...props} />
        </ToastProvider>
      </StrictMode>,
    )
  },
})
