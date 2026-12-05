// Fotoğraf sorusu ("nasıl kontrol edeyim?"). Sahte motor; gerçek model ve WhatsApp mesajı yok.
import assert from 'node:assert/strict'
import { setTimeout as sleep } from 'node:timers/promises'
import { test } from 'node:test'

import { createBot } from '../src/bot.js'
import { engineClient } from '../src/engine.js'
import {
  AI_IMAGE_FAILED, AI_IMAGE_NONE, AI_IMAGE_NOTE, compose, consentQuestion, formatResult, IMAGE_QUESTION, imageOnlyReply,
  parseImageChoice, PHOTO_CALL, senderQuestion, shareQuestion, STOPPED, WORKING,
} from '../src/replies.js'

const PHONE = '+905000000001'
const member = (extra = {}) =>
  ({ memberId: 'm1', name: 'Ayşe', account: 'Mehmet', role: 'protected', consent: 'approved', notify: true, ...extra })
const text = (content, forwarded = 'no') => ({ type: 'text', content, forwarded })
const photo = (content = 'QUJD') => ({ type: 'image', forwarded: 'no', content, mimeType: 'image/png' })
const done = (level, extra = {}) => ({ status: 'done', level, explanation: 'Açıklama.', rule_ids: [], ...extra })
const ASK = { status: 'needs_sender', extraction: { text: 'x', fields: {} } }
const QUESTION = compose(IMAGE_QUESTION)

function setup(answers = [], { timeoutMs } = {}) {
  const calls = { analyze: [], events: [], notify: [], sent: [], lines: [] }
  const bot = createBot({
    analyze: async (request) => (calls.analyze.push(request), answers.shift()),
    send: async (_, message) => calls.sent.push(message),
    log: (line) => calls.lines.push(line),
    members: {
      consent: async () => ({}),
      notify: async (...args) => calls.notify.push(args),
      event: async (event) => (calls.events.push(event), { shared: true }),
    },
    ...(timeoutMs && { timeoutMs }),
  })
  return { bot, calls }
}

test('fotoğraf gelince motor çağrılmaz, soru sorulur; medya bir kez indirilir', async () => {
  const { bot, calls } = setup()
  let downloads = 0
  await bot.handle(PHONE, { ...photo(), load: async () => (downloads++, { content: 'QUJD', mimeType: 'image/png' }) }, member())
  assert.equal(downloads, 1)
  assert.equal(calls.analyze.length, 0)
  assert.deepEqual(calls.sent, [QUESTION])
  assert.equal(IMAGE_QUESTION, 'Bu fotoğrafı nasıl kontrol edeyim?\n1 · Dolandırıcılık kontrolü\n2 · Yapay zekayla üretilmiş mi?\nNumarayı yazın.')
  assert.ok(calls.lines.every((line) => !line.includes('QUJD')))
})

test('1: bugünkü davranış; fotoğraf kontrolü istenmez, satır yalnızca motor tahmin ederse eklenir', async () => {
  const quiet = setup([done('no_known_threat')])
  await quiet.bot.handle(PHONE, photo(), member())
  await quiet.bot.handle(PHONE, text('1'), member())
  assert.deepEqual(quiet.calls.sent.slice(1, 2), [compose(WORKING)])
  assert.ok(!quiet.calls.analyze[0].imageCheck)
  assert.deepEqual(quiet.calls.analyze[0].message, { type: 'image', content: 'QUJD', mime_type: 'image/png' })
  assert.ok(![AI_IMAGE_NONE, AI_IMAGE_NOTE, AI_IMAGE_FAILED].some((line) => quiet.calls.sent.at(-1).includes(line)))

  const guessed = setup([done('no_known_threat', { ai_image_guess: true })])
  await guessed.bot.handle(PHONE, photo(), member())
  await guessed.bot.handle(PHONE, text('Dolandırıcılık kontrolü'), member())
  assert.ok(guessed.calls.sent.at(-1).endsWith(AI_IMAGE_NOTE))
})

test('cevap gelmezse süre dolunca bugünkü gibi kontrol edilir', async () => {
  const { bot, calls, } = setup([done('no_known_threat')], { timeoutMs: 20 })
  await bot.handle(PHONE, photo(), member())
  await sleep(60)
  assert.equal(calls.analyze.length, 1)
  assert.ok(!calls.analyze[0].imageCheck)
  assert.equal(calls.analyze[0].senderClaim, undefined)
})

test('2: image_check yalnızca 1. çağrıda; her cevapta fotoğraf satırı bulunur', async () => {
  const cases = [
    [{ ai_image_guess: true }, AI_IMAGE_NOTE],
    [{ ai_image_guess: false }, AI_IMAGE_NONE],
    [{}, AI_IMAGE_NONE],
    [{ ai_image_guess: false, ai_image_failed: true }, AI_IMAGE_FAILED],
  ]
  for (const [flags, line] of cases) {
    const { bot, calls } = setup([done('suspicious', flags)])
    await bot.handle(PHONE, photo(), member({ role: 'owner' }))
    await bot.handle(PHONE, text('2'), member({ role: 'owner' }))
    assert.equal(calls.analyze[0].imageCheck, true)
    assert.ok(calls.sent.at(-1).endsWith(line), calls.sent.at(-1))
  }
})

test('2: fotoğrafta para, link ya da kod isteği olsa da "kim gönderdi?" sorulmaz; karar verilmez', async () => {
  for (const [flags, line] of [
    [{ ai_image_guess: false }, AI_IMAGE_NONE],
    [{ ai_image_guess: true }, AI_IMAGE_NOTE],
    [{ ai_image_failed: true }, AI_IMAGE_FAILED],
  ]) {
    const { bot, calls } = setup([{ ...ASK, ...flags }])
    await bot.handle(PHONE, photo(), member())
    await bot.handle(PHONE, text('yapay zeka'), member())
    assert.equal(calls.analyze.length, 1)
    assert.equal(calls.analyze[0].imageCheck, true)
    assert.equal(calls.sent.at(-1), compose(imageOnlyReply({ ...ASK, ...flags })))
    assert.ok(calls.sent.at(-1).startsWith(compose(line)))
    assert.ok(!calls.sent.some((message) => message.includes('kim gönderdi')))
    assert.equal(calls.events.length, 0)
    // Soru beklenmiyor: sonraki "1" yeni bir mesaj sayılır, eski fotoğrafa cevap olmaz.
    await bot.handle(PHONE, text('1'), member())
    assert.equal(calls.analyze.length, 2)
    assert.equal(calls.analyze[1].message.type, 'text')
  }
})

test('1: aynı fotoğrafta "kim gönderdi?" eskisi gibi sorulur ve 2. çağrıda image_check yoktur', async () => {
  const { bot, calls } = setup([ASK, done('high_risk', { rule_ids: ['R03'] })])
  await bot.handle(PHONE, photo(), member())
  await bot.handle(PHONE, text('1'), member())
  assert.equal(calls.sent.at(-1), compose(senderQuestion(false)))
  await bot.handle(PHONE, text('1'), member())
  assert.ok(!calls.analyze[0].imageCheck && !calls.analyze[1].imageCheck)
  assert.equal(calls.analyze[1].senderClaim, 'known')
  assert.deepEqual(calls.analyze[1].extraction, ASK.extraction)
})

test('2: yazısız fotoğrafta "okuyamadım" yerine fotoğraf satırı ve arama önerisi; olay kaydı yok', async () => {
  for (const status of ['unreadable', 'off_topic']) {
    for (const [flags, line] of [[{ ai_image_guess: true }, AI_IMAGE_NOTE], [{ ai_image_failed: true }, AI_IMAGE_FAILED], [{}, AI_IMAGE_NONE]]) {
      const { bot, calls } = setup([{ status, reply: 'Bunu okuyamadım.', ...flags }])
      await bot.handle(PHONE, photo(), member())
      await bot.handle(PHONE, text('2'), member())
      assert.equal(calls.sent.at(-1), compose(`${line}\n\n${PHOTO_CALL}`))
      assert.equal(calls.events.length, 0)
    }
  }
  // 1. seçenekte aynı durumda motorun kendi cevabı gider.
  const { bot, calls } = setup([{ status: 'unreadable', reply: 'Bunu okuyamadım.' }])
  await bot.handle(PHONE, photo(), member())
  await bot.handle(PHONE, text('1'), member())
  assert.equal(calls.sent.at(-1), compose('Bunu okuyamadım.'))
})

test('yüksek risk olayı eskisi gibi kaydedilir; yalnızca fotoğraf satırı olay üretmez', async () => {
  const risk = setup([done('high_risk', { rule_ids: ['R05'], ai_image_guess: true })])
  await risk.bot.handle(PHONE, photo(), member())
  await risk.bot.handle(PHONE, text('2'), member())
  assert.equal(risk.calls.events.length, 1)
  assert.deepEqual(Object.keys(risk.calls.events[0]).sort(), ['channel', 'indicators', 'level', 'member_id', 'rule_ids', 'share_with_admin'])

  const quiet = setup([done('no_known_threat', { ai_image_guess: true })])
  await quiet.bot.handle(PHONE, photo(), member())
  await quiet.bot.handle(PHONE, text('2'), member())
  assert.equal(quiet.calls.events.length, 0)
})

test('cevap biçimleri', () => {
  for (const [typed, choice] of [
    ['1', 'scam'], [' 2. ', 'ai'], ['Dolandırıcılık', 'scam'], ['DOLANDIRICILIK KONTROLÜ', 'scam'],
    ['dolandiricilik', 'scam'], ['yapay zeka', 'ai'], ['Yapay zekayla üretilmiş mi?', 'ai'],
    ['evet', null], ['3', null], ['bu mesaj bir dolandırıcılık mı acaba bilmiyorum ki', null],
  ]) {
    assert.equal(parseImageChoice(typed), choice, typed)
  }
})

test('anlaşılmayan kısa cevapta soru yinelenir; fotoğraf bekler', async () => {
  const { bot, calls } = setup([done('no_known_threat')])
  await bot.handle(PHONE, photo(), member())
  await bot.handle(PHONE, text('ne?'), member())
  assert.equal(calls.analyze.length, 0)
  assert.deepEqual(calls.sent, [QUESTION, QUESTION])
  await bot.handle(PHONE, text('1'), member())
  assert.equal(calls.analyze.length, 1)
})

test('yeni fotoğraf bekleyenin yerine geçer; yeni yazı gelirse eskisi bugünkü gibi kontrol edilir', async () => {
  const swap = setup([done('no_known_threat')])
  await swap.bot.handle(PHONE, photo('ILK'), member())
  await swap.bot.handle(PHONE, photo('IKINCI'), member())
  assert.equal(swap.calls.analyze.length, 0)
  await swap.bot.handle(PHONE, text('2'), member())
  assert.equal(swap.calls.analyze.length, 1)
  assert.equal(swap.calls.analyze[0].message.content, 'IKINCI')

  const next = setup([done('no_known_threat'), done('no_known_threat')])
  await next.bot.handle(PHONE, photo('ILK'), member())
  await next.bot.handle(PHONE, text('Kargonuz dağıtıma çıktı, bugün teslim edilecek.', 'yes'), member())
  assert.deepEqual(next.calls.analyze.map((c) => c.message.type), ['image', 'text'])
  assert.ok(!next.calls.analyze[0].imageCheck)
})

test('onay, paylaşım sorusu ve KAPAT fotoğraf sorusundan önce gelir', async () => {
  const pending = setup()
  await pending.bot.handle(PHONE, { ...photo(), load: () => assert.fail('indirildi') }, member({ consent: 'pending' }))
  assert.deepEqual(pending.calls.sent, [compose(consentQuestion('Mehmet'))])

  const stop = setup([done('no_known_threat')])
  await stop.bot.handle(PHONE, photo(), member())
  await stop.bot.handle(PHONE, text('KAPAT'), member())
  assert.deepEqual(stop.calls.notify, [['m1', false]])
  assert.equal(stop.calls.sent.at(-1), compose(STOPPED))
  await stop.bot.handle(PHONE, text('1'), member({ notify: false }))
  assert.equal(stop.calls.analyze.length, 1)

  const share = setup([done('suspicious'), done('no_known_threat')])
  await share.bot.handle(PHONE, text('Adresinizi doğrulayın'), member())
  assert.equal(share.calls.sent.at(-1), compose(shareQuestion('Mehmet')))
  await share.bot.handle(PHONE, photo(), member())
  assert.deepEqual(share.calls.events.map((e) => e.share_with_admin), [false])
  assert.equal(share.calls.sent.at(-1), QUESTION)
})

test('metin ve sesli mesaj bugünkü gibi hemen kontrol edilir', async () => {
  const { bot, calls } = setup([done('no_known_threat'), done('no_known_threat')])
  await bot.handle(PHONE, text('Akşam yemeğe geliyoruz'), member())
  await bot.handle(PHONE, { type: 'voice', forwarded: 'no', content: 'QUJD', mimeType: 'audio/ogg' }, member())
  assert.deepEqual(calls.analyze.map((c) => c.message.type), ['text', 'voice'])
  assert.ok(calls.sent.every((message) => message !== QUESTION))
})

test('istemci image_check alanını yalnızca extraction yokken gönderir', async () => {
  const bodies = []
  const send = async (_, init) => (bodies.push(JSON.parse(init.body)), new Response('{}'))
  const analyze = engineClient('http://127.0.0.1:8000', { fetch: send })
  const message = { type: 'image', content: 'QUJD', mime_type: 'image/png' }
  await analyze({ message, forwarded: 'no', imageCheck: true })
  await analyze({ message, forwarded: 'no', imageCheck: true, extraction: { text: 'x' }, senderClaim: 'known' })
  await analyze({ message, forwarded: 'no' })
  assert.equal(bodies[0].image_check, true)
  assert.ok(!('image_check' in bodies[1]))
  assert.ok(!('image_check' in bodies[2]))
})

test('yeni metinlerde "güvenli", "gerçek", "real" ve yüzde geçmez', () => {
  const texts = [IMAGE_QUESTION, AI_IMAGE_NONE, AI_IMAGE_FAILED, PHOTO_CALL, AI_IMAGE_NOTE, imageOnlyReply({})]
  for (const status of ['unreadable', 'off_topic']) texts.push(formatResult({ status, reply: 'x' }, { imageCheck: true }))
  for (const level of ['high_risk', 'suspicious', 'no_known_threat']) {
    texts.push(formatResult(done(level, { ai_image_guess: false }), { imageCheck: true }))
  }
  for (const value of texts) assert.doesNotMatch(value.toLocaleLowerCase('tr'), /güvenli(?![kğ])|gerçek|\breal\b|%/)
})
