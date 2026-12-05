// WhatsApp olmadan aynı akışı terminalde dener: kayıt kontrolü, soru, sonuç.
//   npm run simulate -- +905000000001
import { createInterface } from 'node:readline'

import { createBot } from './bot.js'
import { ENGINE_URL, log, REGISTRY_FILE, requireRegistry } from './config.js'
import { engineClient } from './engine.js'
import { fileRegistry, normalizePhone } from './registry.js'

requireRegistry()
const phone = normalizePhone(process.argv[2])
const member = phone && fileRegistry(REGISTRY_FILE).find(phone)
if (!member) {
  console.error(phone ? 'Bu numara kayıtlı değil: bot cevap vermez.' : 'Kullanım: npm run simulate -- +905000000001')
  process.exit(1)
}
log(`kayıtlı: ${member.name} (${member.account} hesabı). Mesaj yazıp Enter'a basın.`)

const bot = createBot({
  analyze: engineClient(ENGINE_URL),
  log,
  send: async (_, text) => console.log(`\n${text}\n`),
})

let last = Promise.resolve()
createInterface({ input: process.stdin })
  .on('line', (line) => {
    if (line.trim()) last = bot.handle(phone, { type: 'text', content: line, forwarded: 'no' })
  })
  .on('close', () => last.then(() => process.exit(0)))
