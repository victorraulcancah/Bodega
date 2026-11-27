import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// El panel pide rutas relativas (/api) y Vite las reenvía a Laravel (php artisan serve).
// 127.0.0.1 y no localhost: en Windows, localhost prueba primero IPv6 y cada petición tarda más.
const proxy = {
  '/api': { target: 'http://127.0.0.1:8000', changeOrigin: true },
}

// https://vite.dev/config/
export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: { proxy },
  preview: { proxy },
})
