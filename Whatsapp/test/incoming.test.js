// Kayıtlı olmayanlara hiçbir şey yapılmadığını ve süzgeçleri sınar. Numaralar sentetiktir.
import assert from 'node:assert/strict'
import { mkdtempSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test } from 'node:test'

import { createInboundHandler, readContent } from '../src/incoming.js'
import { fileRegistry, normalizePhone } from '../src/registry.js'

const file = join(mkdtempSync(join(tmpdir(), 'kalkan-')), 'kayitlar.json')
writeFileSync(file, JSON.stringify({
  accounts: [{ owner: { name: 'Mehmet', phone: '0500 000 00 00' }, people: [{ name: 'Ayşe', phone: '5000000001' }] }],
}))
const registry = fileRegistry(file)

function setup() {
  const calls = { handle: [], unsupported: [], download: 0, lines: [] }
  const handler = createInboundHandler({
    registry,
    bot: {
      handle: async (...args) => calls.handle.push(args),
      unsupported: async (phone) => calls.unsupported.push(phone),
    },
    getPNForLID: async (lid) => (lid === '111@lid' ? '905000000001:3@s.whatsapp.net' : null),
    download: async () => (calls.download++, Buffer.from('x')),
    since: 1000,
    onChat: () => {},
    log: (line) => calls.lines.push(line),
  })
  return { handler, calls }
}

let id = 0
const msg = (key = {}, message = { conversation: 'merhaba' }, messageTimestamp = 2000) => ({
  key: { remoteJid: '905000000001@s.whatsapp.net', fromMe: false, id: String(++id), ...key },
  message,
  messageTimestamp,
})

test('numara biçimleri aynı kayda düşer', () => {
  assert.equal(normalizePhone('0500 000 00 01'), '+905000000001')
  assert.deepEqual(registry.find('+905000000001'), { account: 'Mehmet', name: 'Ayşe', role: 'protected' })
  assert.equal(registry.find('+905000000000').role, 'owner')
  assert.equal(registry.find('+905000000009'), null)
})

test('kayıtlı olmayana cevap yok, medya inmez, numarası loglanmaz', async () => {
  const { handler, calls } = setup()
  await handler(msg({ remoteJid: '905000000009@s.whatsapp.net' }, { imageMessage: { mimetype: 'image/png' } }))
  assert.equal(calls.handle.length + calls.unsupported.length + calls.download, 0)
  assert.deepEqual(calls.lines, ['kayıtlı olmayan gönderen: yok sayıldı'])
})

test('kendi mesajımız, grup, durum, kanal, eski ve yinelenen mesaj elenir', async () => {
  const { handler, calls } = setup()
  await handler(msg({ fromMe: true }))
  await handler(msg({ remoteJid: '120000@g.us', participant: '905000000001@s.whatsapp.net' }))
  await handler(msg({ remoteJid: 'status@broadcast' }))
  await handler(msg({ remoteJid: '123@newsletter' }))
  await handler(msg({}, { conversation: 'eski' }, 10))
  assert.equal(calls.handle.length, 0)

  const once = msg()
  await handler(once)
  await handler(once)
  assert.equal(calls.handle.length, 1)
})

test('gizli kimlikle (LID) gelen mesajda numara bulunur', async () => {
  for (const key of [
    { remoteJid: '999@lid', remoteJidAlt: '905000000001@s.whatsapp.net' },
    { remoteJid: '111@lid' },
  ]) {
    const { handler, calls } = setup()
    await handler(msg(key))
    assert.equal(calls.handle[0][0], '+905000000001')
  }
  const { handler, calls } = setup()
  await handler(msg({ remoteJid: '222@lid' }))
  assert.equal(calls.handle.length, 0)
})

test('içerik türleri ve iletilme bilgisi', () => {
  assert.deepEqual(readContent({ extendedTextMessage: { text: 'a', contextInfo: { isForwarded: true, forwardingScore: 7 } } }),
    { type: 'text', content: 'a', forwarded: 'frequently' })
  assert.equal(readContent({ audioMessage: { mimetype: 'audio/ogg' } }).type, 'voice')
  assert.equal(readContent({ ephemeralMessage: { message: { conversation: 'a' } } }).content, 'a')
  assert.equal(readContent({ videoMessage: {} }).type, 'unsupported')
  assert.equal(readContent({ reactionMessage: { text: '👍' } }), null)
})
