// Kişisel WhatsApp numarasını "bağlı cihaz" olarak bağlar (yalnızca demo; README'deki uyarıyı okuyun).
//   npm start        QR kodu WhatsApp > Bağlı cihazlar > Cihaz bağla ile okutun.
import { mkdirSync, readFileSync } from 'node:fs'
import makeWASocket, {
  DisconnectReason,
  downloadMediaMessage,
  fetchLatestBaileysVersion,
  fetchLatestWaWebVersion,
  useMultiFileAuthState,
} from 'baileys'
import pino from 'pino'
import qrcode from 'qrcode-terminal'

import { errorCode } from './backend.js'
import { createBot } from './bot.js'
import { AUTH_DIR, ENGINE_URL, INVITES, log, openRegistry, QR_PAGE } from './config.js'
import { engineClient } from './engine.js'
import { createInboundHandler } from './incoming.js'
import { createInviteSender } from './invites.js'
import { createPolls, createVoteHandler } from './polls.js'
import { showConnected, showQr } from './qr-page.js'
import { compose, questionFor } from './replies.js'

const { registry, members, source } = await openRegistry()
// Oturum anahtarları WhatsApp hesabına erişim verir: yalnızca bu kullanıcı okuyabilsin.
mkdirSync(AUTH_DIR, { recursive: true, mode: 0o700 })

const logger = pino({ level: 'silent' }) // kütüphane mesaj içeriği loglamasın
const chats = new Map() // telefon -> sohbet kimliği
const sent = new Map() // kendi gönderdiklerimiz; karşı taraf yeniden isterse
let socket

async function sendContent(jid, content) {
  const message = await socket.sendMessage(jid, content)
  if (message) sent.set(message.key.id, message.message) // karşı taraf yeniden isterse (anket dahil)
  if (sent.size > 200) sent.delete(sent.keys().next().value)
  return message
}
const sendText = (jid, text) => sendContent(jid, { text })

// Sonuç kartları (tool/make-cards.py): seviye görselde yazar, açıklama görselin altında gelir.
const CARD_FILES = { high_risk: 'yuksek-risk', suspicious: 'supheli', no_known_threat: 'tehdit-bulunamadi' }
const cards = Object.fromEntries(
  Object.entries(CARD_FILES).map(([level, name]) => [
    level,
    readFileSync(new URL(`../assets/${name}.png`, import.meta.url)),
  ]),
)

const polls = createPolls({
  send: sendContent,
  meJids: () => [socket.user?.id, socket.user?.lid].filter(Boolean),
  voterJids: async ({ phone }) => {
    const number = `${phone.slice(1)}@s.whatsapp.net`
    const lid = await socket.signalRepository.lidMapping.getLIDForPN(number).catch(() => null)
    return [number, lid]
  },
  log,
})

const bot = createBot({
  analyze: engineClient(ENGINE_URL),
  members,
  log,
  send: (phone, text) => sendText(chats.get(phone), text),
  sendCard: (phone, level, text) =>
    sendContent(chats.get(phone), { image: cards[level], caption: text || undefined, mimetype: 'image/png' }),
  poll: (phone, question) => polls.open(phone, chats.get(phone), question),
  retirePolls: (phone) => polls.retire(phone),
})

const onVote = createVoteHandler({ polls, registry, bot, log })

const invite =
  members && INVITES
    ? createInviteSender({
        members,
        allows: INVITES.allows,
        log,
        deliver: async (phone, text) => {
          const [found] = (await socket.onWhatsApp(phone.slice(1))) ?? []
          if (!found?.exists) return false
          await sendText(found.jid, compose(text))
          try {
            await polls.open(phone, found.jid, questionFor('consent'))
          } catch (error) {
            log(`davet anketi gönderilemedi, yazılı soruya dönüldü: ${errorCode(error)}`)
            await sendText(found.jid, compose('Evet ya da Hayır yazın.'))
          }
          return true
        },
      })
    : null
let connected = false
if (invite) setInterval(() => connected && invite(), 5000)

const handle = createInboundHandler({
  registry,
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
  // önce WhatsApp Web'den okunur. Kütüphanenin GitHub dosyası 2026-12-06'da 404 veriyordu; o da olmazsa
  // paketteki numara kullanılır.
  const { version } = await fetchLatestWaWebVersion().then((web) =>
    web.isLatest ? web : fetchLatestBaileysVersion(),
  )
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
      if (QR_PAGE) showQr(QR_PAGE, qr).catch((error) => log(`QR sayfası yazılamadı: ${error.code ?? error.name}`))
    }
    if (connection === 'open') {
      connected = true
      if (QR_PAGE) showConnected(QR_PAGE).catch(() => {})
      log(`bağlandı. Motor: ${ENGINE_URL}. Kayıt: ${source}. Yalnızca kayıtlı numaralara cevap verilir.`)
      log(invite ? `davet gönderimi açık: ${INVITES.label}` : 'davet gönderimi kapalı')
    }
    if (connection === 'close') {
      connected = false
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
    for (const msg of messages) {
      // Önce anket oyu mu diye bakılır; değilse sıradan mesajdır.
      polls
        .read(msg)
        .then((vote) => (vote ? onVote(vote) : handle(msg)))
        .catch((error) => log(`mesaj işlenemedi: ${error.name}`))
    }
  })
}

await connect()
