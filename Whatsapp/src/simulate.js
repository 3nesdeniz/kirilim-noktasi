// WhatsApp olmadan aynı akışı terminalde dener: kayıt kontrolü, davet, soru, sonuç.
//   npm run simulate -- +905000000001
import { createInterface } from 'node:readline'

import { errorCode } from './backend.js'
import { createBot } from './bot.js'
import { ENGINE_URL, log, openRegistry } from './config.js'
import { engineClient } from './engine.js'
import { normalizePhone } from './registry.js'

const phone = normalizePhone(process.argv[2])
if (!phone) {
  console.error('Kullanım: npm run simulate -- +905000000001')
  process.exit(1)
}
const { registry, members, source } = await openRegistry()
const first = await registry.find(phone)
if (!first) {
  console.error(`Bu numara kayıtlı değil (${source}): bot cevap vermez.`)
  process.exit(1)
}
log(`kayıtlı: ${first.name || 'adsız'} (${first.account || 'adsız'} hesabı), ${source}. Mesaj yazıp Enter'a basın.`)

const bot = createBot({
  analyze: engineClient(ENGINE_URL),
  members,
  log,
  send: async (_, text) => console.log(`\n${text}\n`),
  sendCard: async (_, level, text) => console.log(`\n[kart: ${level}]\n${text}\n`),
})

// Her satırda kayıt yeniden sorulur: davet cevabından sonra durum değişir.
let last = Promise.resolve()
createInterface({ input: process.stdin })
  .on('line', (line) => {
    if (!line.trim()) return
    last = last
      .then(async () => {
        const member = await registry.find(phone)
        if (!member) return log('Bu numara artık kayıtlı değil: bot cevap vermez.')
        await bot.handle(phone, { type: 'text', content: line, forwarded: 'no' }, member)
      })
      .catch((error) => log(`hata: ${errorCode(error)}`))
  })
  .on('close', () => last.then(() => process.exit(0)))
