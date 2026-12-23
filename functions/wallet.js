import { randomUUID } from 'node:crypto'
import { HttpsError } from 'firebase-functions/v2/https'
import { Type } from '@apple/app-store-server-library'

export const bundle = 'com.muratmenevse.sandtide.native'
const packs = new Map([500, 1600, 3600].map(n => [bundle + '.coins.' + n, n]))
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

function reject(code = 'invalid-argument') {
  throw new HttpsError(code, 'Wallet request rejected')
}

async function purchase(jws, verifier, environment) {
  if (typeof jws !== 'string' || !jws.length || jws.length > 32768) reject()
  let tx
  try {
    tx = await verifier.verifyAndDecodeTransaction(jws)
  } catch {
    reject('failed-precondition')
  }
  const coins = packs.get(tx.productId)
  if (!coins || tx.bundleId !== bundle || tx.environment !== environment ||
      tx.type !== Type.CONSUMABLE || tx.revocationDate != null ||
      typeof tx.transactionId !== 'string' || !/^[0-9]{1,20}$/.test(tx.transactionId) ||
      !Number.isSafeInteger(tx.quantity) || tx.quantity < 1 || tx.quantity > 10 ||
      typeof tx.appAccountToken !== 'string' || !uuid.test(tx.appAccountToken)) reject()
  return {id:'apple_' + tx.transactionId, token:tx.appAccountToken.toLowerCase(), coins:coins * tx.quantity}
}

export async function wallet(request, db, verifier, environment) {
  const uid = request.auth?.uid
  if (!uid || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) reject('unauthenticated')
  const data = request.data
  if (!data || !['balance','purchase','rescue'].includes(data.action)) reject()
  const credit = data.action === 'purchase' ? await purchase(data.jws, verifier, environment) : null
  const rescue = data.action === 'rescue'
  if (rescue && (typeof data.id !== 'string' || !uuid.test(data.id) ||
      !Number.isSafeInteger(data.cost) || data.cost < 1 || data.cost > 75)) reject()
  const root = 'coinStores/' + environment
  const account = db.doc(root + '/players/' + uid)
  // A purchase ID is unique across players. Rescue requests are scoped to their owner.
  const event = credit ? db.doc(root + '/purchases/' + credit.id) :
    rescue ? db.doc(account.path + '/rescues/' + data.id.toLowerCase()) : null

  return db.runTransaction(async t => {
    const snapshot = await t.get(account)
    if (!snapshot.exists && event) reject('failed-precondition')
    const state = snapshot.exists ? snapshot.data() : {token:randomUUID(), balance:0, revision:0}
    if (!Number.isSafeInteger(state.balance) || state.balance < 0 ||
        !Number.isSafeInteger(state.revision) || !uuid.test(state.token)) reject('internal')
    if (!event) {
      if (!snapshot.exists) t.create(account, state)
      return {...state, delta:0}
    }
    if ((credit?.token ?? data.token) !== state.token) reject('permission-denied')
    const previous = await t.get(event)
    if (previous.exists) {
      const saved = previous.data()
      if (saved.uid !== uid || (rescue && saved.cost !== data.cost)) reject('permission-denied')
      return {...state, delta:saved.delta, replay:true}
    }
    // Record stale requests as no-ops so retries cannot charge a later balance.
    const debit = rescue && data.cost === Math.min(state.balance, 75) ? data.cost : 0
    const delta = credit ? credit.coins : -debit
    const balance = state.balance + delta
    if (balance < 0) reject('failed-precondition')
    if (!Number.isSafeInteger(balance)) reject('out-of-range')
    const updated = {...state, balance, revision:state.revision + 1}
    t.create(event, {uid, delta, cost:rescue ? data.cost : 0, createdAt:new Date()})
    t.set(account, updated)
    return {...updated, delta, replay:false}
  })
}
