// Kişisel WhatsApp numarasını "bağlı cihaz" olarak bağlar (yalnızca demo; README'deki uyarıyı okuyun).
//   npm start        QR kodu WhatsApp > Bağlı cihazlar > Cihaz bağla ile okutun.
import { mkdirSync } from 'node:fs'
import makeWASocket, {
  DisconnectReason,
  downloadMediaMessage,
  fetchLatestBaileysVersion,
  useMultiFileAuthState,
} from 'baileys'
import pino from 'pino'
import qrcode from 'qrcode-terminal'

import { createBot } from './bot.js'
import { AUTH_DIR, ENGINE_URL, log, REGISTRY_FILE, requireRegistry } from './config.js'
import { engineClient } from './engine.js'
import { createInboundHandler } from './incoming.js'
import { fileRegistry } from './registry.js'

requireRegistry()
// Oturum anahtarları WhatsApp hesabına erişim verir: yalnızca bu kullanıcı okuyabilsin.
mkdirSync(AUTH_DIR, { recursive: true, mode: 0o700 })

const logger = pino({ level: 'silent' }) // kütüphane mesaj içeriği loglamasın
const chats = new Map() // telefon -> sohbet kimliği
const sent = new Map() // kendi gönderdiklerimiz; karşı taraf yeniden isterse
let socket

const bot = createBot({
  analyze: engineClient(ENGINE_URL),
  log,
  send: async (phone, text) => {
    const message = await socket.sendMessage(chats.get(phone), { text })
    if (message) sent.set(message.key.id, message.message)
    if (sent.size > 200) sent.delete(sent.keys().next().value)
  },
})

const handle = createInboundHandler({
  registry: fileRegistry(REGISTRY_FILE),
  bot,
  since: Math.floor(Date.now() / 1000) - 5,
  getPNForLID: (lid) => socket.signalRepository.lidMapping.getPNForLID(lid),
  download: (msg) => downloadMediaMessage(msg, 'buffer', {}, { logger, reuploadRequest: socket.updateMediaMessage }),
  onChat: (phone, jid) => chats.set(phone, jid),
  log,
})

async function connect() {
  const { state, saveCreds } = await useMultiFileAuthState(AUTH_DIR)
  // Paketle gelen sürüm numarası eskiyince WhatsApp bağlantıyı 405 ile reddediyor (ölçüldü). Güncel numara
  // kütüphanenin GitHub reposundan okunur; ulaşılamazsa paketteki kullanılır.
  const { version } = await fetchLatestBaileysVersion()
  socket = makeWASocket({
    version,
    auth: state,
    logger,
    markOnlineOnConnect: false, // telefona bildirim gelmeye devam etsin
    syncFullHistory: false,
    shouldSyncHistoryMessage: () => false, // eski sohbetler indirilmez
    getMessage: async (key) => sent.get(key.id),
  })
  socket.ev.on('creds.update', saveCreds)
  socket.ev.on('connection.update', ({ connection, lastDisconnect, qr }) => {
    if (qr) {
      console.log('\nWhatsApp > Bağlı cihazlar > Cihaz bağla ile okutun:\n')
      qrcode.generate(qr, { small: true })
    }
    if (connection === 'open') log(`bağlandı. Kontrol API'si: ${ENGINE_URL}. Yalnızca kayıtlı numaralara cevap verilir.`)
    if (connection === 'close') {
      const code = lastDisconnect?.error?.output?.statusCode
      if (code === DisconnectReason.loggedOut) {
        log(`oturum kapatılmış. ${AUTH_DIR} klasörünü silip yeniden bağlayın.`)
        process.exit(1)
      }
      if (code === DisconnectReason.connectionReplaced) {
        log('aynı oturum başka bir yerde açıldı; bu kopya duruyor.')
        process.exit(1)
      }
      log(`bağlantı koptu (${code ?? 'bilinmiyor'}), yeniden bağlanılıyor`)
      setTimeout(connect, code === DisconnectReason.restartRequired ? 0 : 3000)
    }
  })
  socket.ev.on('messages.upsert', ({ messages, type }) => {
    if (type !== 'notify') return
    for (const msg of messages) handle(msg).catch((error) => log(`mesaj işlenemedi: ${error.name}`))
  })
}

await connect()
