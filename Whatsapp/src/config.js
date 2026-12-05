import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

import { backendClient, errorCode } from './backend.js'
import { inviteFilter } from './invites.js'
import { fileRegistry, normalizePhone } from './registry.js'

const inFolder = (name) => fileURLToPath(new URL(`../${name}`, import.meta.url))

// Bu bilgisayara özel ayarlar (repoya girmez). Ortamda zaten verilmiş değişken dosyadakini ezer.
try {
  process.loadEnvFile(inFolder('.env'))
} catch (error) {
  if (error.code !== 'ENOENT') throw error
}

export const ENGINE_URL = process.env.KALKAN_API_URL || 'http://127.0.0.1:8000' // karar motoru
export const BACKEND_URL = process.env.KALKAN_BACKEND_URL || 'http://127.0.0.1:5080' // koruma grubu API'si
export const AUTH_DIR = process.env.KALKAN_WA_AUTH || inFolder('auth')
export const QR_PAGE = process.env.KALKAN_QR_PAGE // verilirse QR kodu bu HTML dosyasına da yazılır
const REGISTRY_FILE = process.env.KALKAN_REGISTRY // verilirse API yerine yerel dosya kullanılır
/** Botun kendiliğinden davet gönderebileceği numaralar: boş, virgüllü liste ya da "*". */
export const INVITES = inviteFilter(process.env.KALKAN_INVITE_TO, normalizePhone)

function fail(message) {
  console.error(message)
  process.exit(1)
}

/** Anahtar ortam değişkeninden ya da API'nin kendi .env dosyasından okunur; loga yazılmaz. */
function backendKey() {
  if (process.env.KALKAN_BACKEND_KEY) return process.env.KALKAN_BACKEND_KEY
  try {
    const line = readFileSync(inFolder('../api/.env'), 'utf8').match(/^KALKAN_BACKEND_KEY=(.*)$/m)
    return line?.[1].trim().replace(/^["']|["']$/g, '')
  } catch {
    return undefined
  }
}

/**
 * Kayıtlı numaraların kaynağı. Açılışta bir deneme sorgusu yapılır: yanlış anahtar ya da kapalı API,
 * herkese sessiz kalan bir bot olarak görünmesin.
 * members: davet cevabı ve KAPAT için; dosya kipinde yoktur.
 */
export async function openRegistry() {
  let registry
  let members = null
  let source
  if (REGISTRY_FILE) {
    registry = fileRegistry(REGISTRY_FILE)
    source = `dosya ${REGISTRY_FILE}`
  } else {
    const key = backendKey()
    if (!key) fail('KALKAN_BACKEND_KEY yok. api/.env dosyasını ya da ortam değişkenini ayarlayın.')
    registry = members = backendClient(BACKEND_URL, key)
    source = `API ${BACKEND_URL}`
  }
  try {
    await registry.find('+900000000000') // kayıtlı olamayacak numara
  } catch (error) {
    fail(`Kayıt kaynağı okunamadı (${source}): ${errorCode(error)}`)
  }
  return { registry, members, source, appRequest: members?.appRequest }
}

export const log = (line) => console.log(`[${new Date().toLocaleTimeString('tr-TR')}] ${line}`)
