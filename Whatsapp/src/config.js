import { existsSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

const inFolder = (name) => fileURLToPath(new URL(`../${name}`, import.meta.url))

export const ENGINE_URL = process.env.KALKAN_API_URL || 'http://127.0.0.1:8000'
export const REGISTRY_FILE = process.env.KALKAN_REGISTRY || inFolder('kayitlar.json')
export const AUTH_DIR = process.env.KALKAN_WA_AUTH || inFolder('auth')

export function requireRegistry() {
  if (existsSync(REGISTRY_FILE)) return
  console.error(`Kayıt dosyası yok: ${REGISTRY_FILE}\nkayitlar.example.json dosyasını kayitlar.json adıyla kopyalayın.`)
  process.exit(1)
}

export const log = (line) => console.log(`[${new Date().toLocaleTimeString('tr-TR')}] ${line}`)
