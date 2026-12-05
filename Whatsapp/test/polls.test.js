// Anketler: gönderme, oyu çözme, silme ve botun anketle soru sorması. Gerçek WhatsApp ve ağ yok.
// Oy şifrelemesi testte kütüphanenin çözme kodunun tersiyle üretilir; bu, bizim kimlik ve seçenek
// eşlememizi sınar, WhatsApp ile uyumu kanıtlamaz.
import assert from 'node:assert/strict'
import { createHash, randomBytes } from 'node:crypto'
import { test } from 'node:test'

import { aesEncryptGCM, hmacSign, proto } from 'baileys'

import { createBot } from '../src/bot.js'
import { createPolls, createVoteHandler } from '../src/polls.js'
import {
  AI_IMAGE_NOTE, compose, IMAGE_QUESTION, questionFor, senderQuestion, shareQuestion, consentQuestion, WELCOME, WORKING,
} from '../src/replies.js'

const PHONE = '+905000000001'
const PN = '905000000001@s.whatsapp.net'
const LID = '77777@lid'
const ME_PN = '905000000090@s.whatsapp.net'
const ME_LID = '88888@lid'
const sha = (text) => createHash('sha256').update(text).digest()

/** Oyu, kütüphanenin çözme türetmesinin tersiyle şifreler. */
function encryptVote({ secret, creator, id, voter, options }) {
  const sign = Buffer.concat([id, creator, voter, 'Poll Vote'].map((x) => Buffer.from(x)).concat(Buffer.from([1])))
  const key = hmacSign(sign, hmacSign(secret, new Uint8Array(32), 'sha256'), 'sha256')
  const iv = randomBytes(12)
  const plain = proto.Message.PollVoteMessage.encode({ selectedOptions: options.map(sha) }).finish()
  return { encPayload: aesEncryptGCM(plain, key, iv, Buffer.from(`${id}\u0000${voter}`)), encIv: iv }
}

function world({ secret = randomBytes(32), voters = [PN, LID] } = {}) {
  const sentContents = []
  let counter = 0
  const polls = createPolls({
    send: async (jid, content) => {
      sentContents.push([jid, content])
      if (content.delete || !content.poll) return { key: { id: 'del', remoteJid: jid }, message: {} }
      const id = `POLL${++counter}`
      return { key: { id, remoteJid: jid, fromMe: true }, message: { messageContextInfo: { messageSecret: secret } } }
    },
    meJids: () => [`${ME_PN.split('@')[0]}:4@s.whatsapp.net`, ME_LID],
    voterJids: async () => voters,
    log: () => {},
  })
  const upsert = (id, { options, creator = ME_PN, voter = PN, key = {}, secretOverride = secret }) => ({
    key: { remoteJid: PN, fromMe: false, id: `vote-${id}`, ...key },
    message: {
      pollUpdateMessage: {
        pollCreationMessageKey: { id, remoteJid: PN, fromMe: true },
        vote: encryptVote({ secret: secretOverride, creator, id, voter, options }),
      },
    },
  })
  return { polls, sentContents, upsert }
}

const SENDER = { kind: 'sender', title: 'Bu mesajı kim gönderdi?', options: ['Tanıdığım biri', 'Tanımadığım numara', 'Emin değilim'] }

test('anket tek seçimli gönderilir; oy çözülür ve seçenek adı döner', async () => {
  const { polls, sentContents, upsert } = world()
  await polls.open(PHONE, PN, SENDER)
  assert.deepEqual(sentContents[0][1].poll, { name: SENDER.title, values: SENDER.options, selectableCount: 1 })
  assert.deepEqual(await polls.read(upsert('POLL1', { options: ['Tanımadığım numara'] })), {
    id: 'POLL1', phone: PHONE, kind: 'sender', option: 'Tanımadığım numara',
  })
})

test('oy gizli kimlikle (LID) gelse de, bizim hesabımız gizli kimlikle anılsa da çözülür', async () => {
  const { polls, upsert } = world()
  await polls.open(PHONE, PN, SENDER)
  for (const [creator, voter, key] of [
    [ME_PN, LID, { remoteJid: LID, remoteJidAlt: PN }],
    [ME_LID, PN, {}],
    [ME_LID, LID, { remoteJid: LID }],
  ]) {
    const vote = await polls.read(upsert('POLL1', { options: ['Emin değilim'], creator, voter, key }))
    assert.equal(vote?.option, 'Emin değilim', `${creator} ${voter}`)
  }
})

test('başkasının kimliğiyle şifrelenen oy, kendi telefonumuzdan verilen oy ve bilinmeyen anket yok sayılır', async () => {
  const { polls, upsert } = world()
  await polls.open(PHONE, PN, SENDER)
  assert.equal(await polls.read(upsert('POLL1', { options: ['Tanıdığım biri'], voter: '905321112233@s.whatsapp.net' })), null)
  assert.equal(await polls.read(upsert('POLL1', { options: ['Tanıdığım biri'], secretOverride: randomBytes(32) })), null)
  assert.equal(await polls.read(upsert('POLL1', { options: ['Tanıdığım biri'], voter: ME_PN, key: { fromMe: true } })), null)
  assert.equal(await polls.read(upsert('YOK', { options: ['Tanıdığım biri'] })), null)
  assert.equal(await polls.read({ key: { fromMe: false, id: 'x' }, message: { conversation: 'merhaba' } }), null)
})

test('geri çekilen ya da birden fazla seçili oy cevap sayılmaz', async () => {
  const { polls, upsert } = world()
  await polls.open(PHONE, PN, SENDER)
  assert.equal((await polls.read(upsert('POLL1', { options: [] }))).option, null)
  assert.equal((await polls.read(upsert('POLL1', { options: ['Tanıdığım biri', 'Emin değilim'] }))).option, null)
  assert.equal((await polls.read(upsert('POLL1', { options: ['Seçeneklerde olmayan'] }))).option, null)
})

test('oy yalnızca bir kez alınır; kişinin eski anketleri etkisiz kılınır ama hiçbir anket silinmez', async () => {
  const { polls, sentContents, upsert } = world()
  await polls.open(PHONE, PN, SENDER)
  assert.equal(polls.claim('POLL1'), true)
  assert.equal(polls.claim('POLL1'), false)
  // Değiştirilen oy da artık sayılmaz.
  assert.equal(await polls.read(upsert('POLL1', { options: ['Emin değilim'] })), null)

  await polls.open(PHONE, PN, SENDER)
  await polls.open('+905000000002', PN, SENDER)
  polls.retire(PHONE)
  assert.equal(polls.claim('POLL2'), false)
  assert.equal(await polls.read(upsert('POLL2', { options: ['Emin değilim'] })), null)
  assert.equal(polls.claim('POLL3'), true) // başka kişinin anketine dokunulmaz
  assert.ok(sentContents.every(([, content]) => !content.delete))
})

test('gizli anahtarı dönmeyen anket silinir ve hata verir', async () => {
  const sentContents = []
  const polls = createPolls({
    send: async (jid, content) => (sentContents.push(content), { key: { id: 'P', remoteJid: jid }, message: {} }),
    meJids: () => [], voterJids: async () => [],
  })
  await assert.rejects(polls.open(PHONE, PN, SENDER), /anket anahtarı yok/)
  assert.ok(sentContents.at(-1).delete)
})

// ---- bot: soru anket olarak sorulur

function pollBot(answers, { failPoll = false, members = {} } = {}) {
  const calls = { analyze: [], sent: [], polls: [], retired: [], consent: [], events: [] }
  const bot = createBot({
    analyze: async (request) => (calls.analyze.push(request), answers.shift()),
    send: async (_, message) => calls.sent.push(message),
    poll: async (phone, question) => {
      if (failPoll) throw new Error('anket anahtarı yok')
      calls.polls.push([phone, question])
    },
    retirePolls: (phone) => calls.retired.push(phone),
    log: () => {},
    members: {
      consent: async (...args) => calls.consent.push(args),
      notify: async () => ({}),
      event: async (event) => (calls.events.push(event), { shared: true }),
      ...members,
    },
  })
  return { bot, calls }
}
const member = (extra = {}) =>
  ({ memberId: 'm1', name: 'Ayşe', account: 'Mehmet', role: 'protected', consent: 'approved', notify: true, ...extra })
const text = (content) => ({ type: 'text', content, forwarded: 'no' })
const done = (level, extra = {}) => ({ status: 'done', level, explanation: 'Açıklama.', rule_ids: [], ...extra })
const ASK = { status: 'needs_sender', extraction: { text: 'x', fields: {} } }

test('kim gönderdi? anketle sorulur, yazılı numaralı metin gitmez; oy cevap sayılır', async () => {
  const { bot, calls } = pollBot([ASK, done('high_risk', { rule_ids: ['R03'] })])
  await bot.handle(PHONE, text('Acil para gönder'), member())
  assert.deepEqual(calls.polls, [[PHONE, { kind: 'sender', title: 'Bu mesajı kim gönderdi?', options: SENDER.options }]])
  assert.ok(!calls.sent.some((message) => message.includes('1 - Tanıdığım biri')))

  assert.equal(await bot.vote(PHONE, 'sender', 'Tanıdığım biri', member()), true)
  assert.equal(calls.analyze[1].senderClaim, 'known')
  assert.deepEqual(calls.analyze[1].extraction, ASK.extraction)
  assert.ok(calls.retired.length > 0) // cevaplanan sorunun anketi etkisiz kılındı
})

test('sesli anlatımda başlık değişir; yapay zeka satırı ankete sığmadığı için önce yazılır', async () => {
  const { bot, calls } = pollBot([{ ...ASK, ai_image_guess: true }])
  await bot.handle(PHONE, { type: 'voice', forwarded: 'no', content: 'QUJD', mimeType: 'audio/ogg' }, member())
  assert.equal(calls.polls[0][1].title, 'Sizi arayan ya da yazan kişiyi tanıyor musunuz?')
  assert.deepEqual(calls.sent, [compose(WORKING), compose(AI_IMAGE_NOTE)]) // satır, anketten önce
})

test('fotoğraf sorusu, paylaşım sorusu ve davet onayı anketle sorulur; oylar işlenir', async () => {
  const photo = pollBot([done('no_known_threat')])
  await photo.bot.handle(PHONE, { type: 'image', forwarded: 'no', content: 'QUJD', mimeType: 'image/png' }, member())
  assert.deepEqual(photo.calls.polls[0][1], { kind: 'image', ...{ title: 'Bu fotoğrafı nasıl kontrol edeyim?', options: ['Dolandırıcılık kontrolü', 'Yapay zekayla üretilmiş mi?'] } })
  await photo.bot.vote(PHONE, 'image', 'Yapay zekayla üretilmiş mi?', member())
  assert.equal(photo.calls.analyze[0].imageCheck, true)

  const share = pollBot([done('suspicious')])
  await share.bot.handle(PHONE, text('Adresinizi doğrulayın'), member())
  assert.deepEqual([share.calls.polls[0][1].kind, share.calls.polls[0][1].options], ['share', ['Evet', 'Hayır']])
  await share.bot.vote(PHONE, 'share', 'Hayır', member())
  assert.deepEqual(share.calls.events.map((e) => e.share_with_admin), [false])

  const invite = pollBot([])
  const pending = member({ consent: 'pending' })
  await invite.bot.handle(PHONE, text('merhaba'), pending)
  assert.equal(invite.calls.sent[0], compose(questionFor('consent', { account: 'Mehmet' }).intro[0]))
  assert.equal(invite.calls.polls[0][1].title, 'Onaylıyor musunuz?')
  assert.equal(await invite.bot.vote(PHONE, 'consent', 'Evet', pending), true)
  assert.deepEqual(invite.calls.consent, [['m1', 'yes']])
  assert.equal(invite.calls.sent.at(-1), compose(WELCOME))
})

test('eski ankete verilen oy yok sayılır: soru başka yoldan cevaplanmışsa hiçbir şey işlenmez', async () => {
  const { bot, calls } = pollBot([ASK, done('no_known_threat')])
  await bot.handle(PHONE, text('Acil para gönder'), member())
  await bot.handle(PHONE, text('3'), member()) // yazılı cevap
  const analyzed = calls.analyze.length
  assert.equal(await bot.vote(PHONE, 'sender', 'Tanıdığım biri', member()), false)
  assert.equal(await bot.vote(PHONE, 'consent', 'Evet', member()), false) // onay zaten verilmiş
  assert.equal(await bot.vote(PHONE, 'image', 'Dolandırıcılık kontrolü', member()), false)
  assert.equal(calls.analyze.length, analyzed)
  assert.deepEqual(calls.consent, [])
})

test('anket gönderilemezse numaralı yazılı soruya dönülür', async () => {
  const { bot, calls } = pollBot([{ ...ASK, ai_image_guess: true }], { failPoll: true })
  await bot.handle(PHONE, text('Acil para gönder'), member())
  assert.equal(calls.sent.at(-1), compose(`${senderQuestion(false)}\n\n${AI_IMAGE_NOTE}`))
  const pending = member({ consent: 'pending' })
  await bot.handle(PHONE, text('merhaba'), pending)
  assert.equal(calls.sent.at(-1), compose(consentQuestion('Mehmet')))
  const share = pollBot([done('suspicious')], { failPoll: true })
  await share.bot.handle(PHONE, text('Adresinizi doğrulayın'), member())
  assert.equal(share.calls.sent.at(-1), compose(shareQuestion('Mehmet')))
  const photo = pollBot([], { failPoll: true })
  await photo.bot.handle(PHONE, { type: 'image', forwarded: 'no', content: 'QUJD' }, member())
  assert.equal(photo.calls.sent.at(-1), compose(IMAGE_QUESTION))
})

test('oy işleyicisi: kayıt yoksa ya da sorgu başarısızsa oy alınmaz; oy bir kez işlenir', async () => {
  const log = []
  const calls = { votes: [] }
  const polls = {
    claim: (() => { const used = new Set(); return (id) => !used.has(id) && used.add(id) })(),
  }
  const bot = { vote: async (...args) => (calls.votes.push(args), true) }
  const vote = { id: 'P1', phone: PHONE, kind: 'sender', option: 'Emin değilim' }

  await createVoteHandler({ polls, registry: { find: async () => null }, bot, log: (l) => log.push(l) })(vote)
  await createVoteHandler({ polls, registry: { find: async () => { throw new Error('HTTP 500') } }, bot, log: (l) => log.push(l) })(vote)
  await createVoteHandler({ polls, registry: { find: async () => member() }, bot, log: (l) => log.push(l) })({ ...vote, option: null })
  assert.equal(calls.votes.length, 0)

  const handler = createVoteHandler({ polls, registry: { find: async () => member() }, bot, log: (l) => log.push(l) })
  await handler(vote)
  await handler(vote)
  assert.deepEqual(calls.votes.map((v) => v.slice(0, 3)), [[PHONE, 'sender', 'Emin değilim']])
  assert.ok(log.every((line) => !line.includes(PHONE) && !line.includes('Emin değilim')))
})
