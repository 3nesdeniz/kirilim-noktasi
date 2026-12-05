// Koruma grubu API'siyle konuşan parçalar: davet, KAPAT, olay kaydı, davet gönderimi. Ağ gerekmez.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { setTimeout as sleep } from 'node:timers/promises'
import { test } from 'node:test'

import { backendClient } from '../src/backend.js'
import { createBot } from '../src/bot.js'
import { createInboundHandler } from '../src/incoming.js'
import { createInviteSender, inviteFilter } from '../src/invites.js'
import { normalizePhone } from '../src/registry.js'
import {
  compose, consentQuestion, NOT_DONE, NOT_SHARED, sharedNotice, shareQuestion, STOPPED, WELCOME,
} from '../src/replies.js'

const PHONE = '+905000000001'
const text = (content, forwarded = 'no') => ({ type: 'text', content, forwarded })
const person = (extra = {}) =>
  ({ memberId: 'm1', name: 'Ayşe', account: 'Mehmet', role: 'protected', consent: 'approved', notify: true, ...extra })
const done = (level, extra = {}) => ({
  status: 'done', level, explanation: 'Açıklama.', rule_ids: ['R03'], model_reason: 'Model.',
  indicators: { domains: ['ornek.example'], ibans: [], phones: [] }, ...extra,
})

function setup(answers = [], { fail = false, shared = true, ...options } = {}) {
  const calls = { analyze: [], events: [], consent: [], notify: [], sent: [], lines: [] }
  const guard = () => { if (fail) throw new Error('HTTP 500') }
  const bot = createBot({
    analyze: async (request) => (calls.analyze.push(request), answers.shift()),
    send: async (_, message) => calls.sent.push(message),
    log: (line) => calls.lines.push(line),
    members: {
      consent: async (...args) => (guard(), calls.consent.push(args)),
      notify: async (...args) => (guard(), calls.notify.push(args)),
      event: async (event) => {
        guard()
        calls.events.push(event)
        return { shared: shared && (event.level === 'high_risk' || event.share_with_admin) }
      },
    },
    ...options,
  })
  return { bot, calls }
}

test('onay gelmeden içerik kontrol edilmez ve medya indirilmez', async () => {
  const { bot, calls } = setup()
  const waiting = person({ consent: 'pending', notify: false })
  await bot.handle(PHONE, text('Acil para gönder', 'yes'), waiting)
  await bot.handle(PHONE, { type: 'image', forwarded: 'no', load: () => assert.fail('medya indirildi') }, waiting)
  await bot.unsupported(PHONE, waiting)
  assert.equal(calls.analyze.length + calls.consent.length, 0)
  assert.deepEqual(calls.sent, Array(3).fill(compose(consentQuestion('Mehmet'))))
})

test('davete evet: onay yazılır ve karşılama gider; hayır: numara silinir, mesaj gitmez', async () => {
  for (const [typed, answer, sent] of [['Evet', 'yes', [compose(WELCOME)]], ['HAYIR.', 'no', []]]) {
    const { bot, calls } = setup()
    await bot.handle(PHONE, text(typed), person({ consent: 'pending' }))
    assert.deepEqual(calls.consent, [['m1', answer]])
    assert.deepEqual(calls.sent, sent)
  }
})

test('KAPAT bildirimi kapatır; iletilen "kapat" komut sayılmaz', async () => {
  const { bot, calls } = setup([done('no_known_threat')])
  await bot.handle(PHONE, text('KAPAT'), person())
  assert.deepEqual(calls.notify, [['m1', false]])
  assert.deepEqual(calls.sent, [compose(STOPPED)])
  await bot.handle(PHONE, text('kapat', 'yes'), person())
  assert.equal(calls.notify.length, 1)
  assert.equal(calls.analyze.length, 1)
})

test('API hata verirse yapılmış gibi söylenmez', async () => {
  for (const [typed, member] of [['evet', person({ consent: 'pending' })], ['kapat', person()]]) {
    const { bot, calls } = setup([], { fail: true })
    await bot.handle(PHONE, text(typed), member)
    assert.deepEqual(calls.sent, [compose(NOT_DONE)])
  }
})

test('yüksek risk özeti kendiliğinden gider; model gerekçesi ve mesaj gitmez', async () => {
  const { bot, calls } = setup([done('high_risk')])
  await bot.handle(PHONE, text('Para gönder'), person())
  assert.deepEqual(calls.events, [{
    member_id: 'm1', channel: 'whatsapp', level: 'high_risk', rule_ids: ['R03'],
    indicators: { domains: ['ornek.example'], ibans: [], phones: [] }, share_with_admin: true,
  }])
  assert.equal(calls.sent.at(-1), compose(sharedNotice('Mehmet')))
})

test('şüphelide önce kişiye sorulur; cevaba göre paylaşılır', async () => {
  for (const [typed, share, last] of [['evet', true, sharedNotice('Mehmet')], ['hayır', false, NOT_SHARED]]) {
    const { bot, calls } = setup([done('suspicious')])
    await bot.handle(PHONE, text('Adresinizi doğrulayın'), person())
    assert.equal(calls.sent.at(-1), compose(shareQuestion('Mehmet')))
    assert.equal(calls.events.length, 0)
    await bot.handle(PHONE, text(typed), person())
    assert.equal(calls.events[0].share_with_admin, share)
    assert.equal(calls.events.length, 1)
    assert.equal(calls.sent.at(-1), compose(last))
  }
})

test('paylaşım sorusu cevapsız kalırsa ya da yeni mesaj gelirse paylaşılmadan kaydedilir', async () => {
  const timed = setup([done('suspicious')], { timeoutMs: 20 })
  await timed.bot.handle(PHONE, text('Adresinizi doğrulayın'), person())
  await sleep(60)
  assert.deepEqual(timed.calls.events.map((e) => e.share_with_admin), [false])

  const next = setup([done('suspicious'), done('no_known_threat')])
  await next.bot.handle(PHONE, text('Adresinizi doğrulayın'), person())
  await next.bot.handle(PHONE, text('Kargonuz dağıtıma çıktı, bugün teslim edilecek.', 'yes'), person())
  assert.deepEqual(next.calls.events.map((e) => e.share_with_admin), [false])
  assert.equal(next.calls.analyze.length, 2)
})

test('kurucuya paylaşım sorulmaz; tehdit bulunmadıysa kayıt yoktur', async () => {
  const owner = setup([done('suspicious')])
  await owner.bot.handle(PHONE, text('Adresinizi doğrulayın'), person({ role: 'owner' }))
  assert.equal(owner.calls.events.length, 1)
  assert.ok(!owner.calls.sent.includes(compose(shareQuestion('Mehmet'))))

  const quiet = setup([done('no_known_threat')])
  await quiet.bot.handle(PHONE, text('Akşam yemeğe geliyoruz'), person())
  assert.equal(quiet.calls.events.length, 0)
})

test('istemci numaranın özetini ve anahtarı gönderir; tanınmayan cevap kayıtlı sayılmaz', async () => {
  const seen = []
  const reply = (body, status = 200) => async (url, init) =>
    (seen.push([url.pathname, init]), new Response(JSON.stringify(body), { status }))
  const client = (answer) => backendClient('http://127.0.0.1:5080', 'anahtar', { fetch: answer })

  const found = await client(reply({
    registered: true, member_id: 'm1', name: 'Ayşe', account: 'Mehmet', role: 'protected', consent: 'pending', notify: false,
  })).find(PHONE)
  assert.equal(found.memberId, 'm1')
  const [path, init] = seen[0]
  assert.equal(path, '/members/lookup')
  assert.equal(init.headers['x-kalkan-key'], 'anahtar')
  assert.deepEqual(JSON.parse(init.body), { phone_sha256: createHash('sha256').update(PHONE).digest('hex') })

  assert.equal(await client(reply({ registered: false })).find(PHONE), null)
  await assert.rejects(client(reply({ tuhaf: 1 })).find(PHONE))
  await assert.rejects(client(reply({}, 401)).find(PHONE), /HTTP 401/)
})

test('kayıt sorgusu başarısızsa cevap verilmez', async () => {
  const lines = []
  const handler = createInboundHandler({
    registry: { find: async () => { throw new Error('HTTP 500') } },
    bot: { handle: () => assert.fail('cevap verildi'), unsupported: () => assert.fail('cevap verildi') },
    since: 0,
    onChat: () => {},
    log: (line) => lines.push(line),
  })
  await handler({
    key: { remoteJid: '905000000001@s.whatsapp.net', id: 'a', fromMe: false },
    message: { conversation: 'merhaba' },
    messageTimestamp: 1,
  })
  assert.deepEqual(lines, ['kayıt kontrol edilemedi, cevap verilmedi: HTTP 500'])
})

test('davet yalnızca izin listesindeki numaraya ve bir kez gider', async () => {
  const delivered = []
  const marked = []
  const lines = []
  const item = (id, phone) => ({ id, member_id: 'm', kind: 'invite', phone, text: 'Davet.' })
  const poll = createInviteSender({
    members: {
      outbox: async () => [item('1', PHONE), item('2', '+905000000009')],
      sent: async (id) => marked.push(id),
    },
    allows: inviteFilter(PHONE, normalizePhone).allows,
    deliver: async (phone, message) => (delivered.push([phone, message]), true),
    log: (line) => lines.push(line),
  })
  await poll()
  await poll()
  assert.deepEqual(delivered, [[PHONE, 'Davet.']]) // anketi ya da yazılı soruyu gönderen ekler
  assert.deepEqual(marked, ['1'])
  assert.ok(lines.every((line) => !line.includes('+905000000009')))
})

test('davet ayarı: boşsa kapalı, "*" herkes, sentetik deneme numarası hariç', () => {
  assert.equal(inviteFilter(undefined, normalizePhone), null)
  assert.equal(inviteFilter(' ', normalizePhone), null)
  const all = inviteFilter('*', normalizePhone)
  assert.ok(all.allows('+905321112233'))
  assert.ok(!all.allows('+905000000091'))
  const one = inviteFilter('0532 111 22 33', normalizePhone)
  assert.ok(one.allows('+905321112233'))
  assert.ok(!one.allows('+905321112244'))
})
