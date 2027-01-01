/** Los planes de alquiler. Deben coincidir con backend/config/planes.php. */
export const PLANES = [
  { codigo: 'basico', nombre: 'Básico', precio: 30 },
  { codigo: 'bodega', nombre: 'Bodega', precio: 50 },
  { codigo: 'minimarket', nombre: 'Minimarket', precio: 80 },
] as const

export type CodigoPlan = (typeof PLANES)[number]['codigo']

/** Cómo se llama cada tope al mostrar lo usado. */
export const NOMBRES_LIMITE = {
  usuarios: 'Usuarios',
  productos: 'Productos',
  comprobantes_mes: 'Comprobantes SUNAT este mes',
  consultas_mes: 'Consultas DNI/RUC este mes',
} as const

export type ClaveLimite = keyof typeof NOMBRES_LIMITE
