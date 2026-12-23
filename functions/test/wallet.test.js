import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { randomUUID } from 'node:crypto'
import { Environment, SignedDataVerifier } from '@apple/app-store-server-library'
import { wallet, bundle } from '../wallet.js'

const env = Environment.SANDBOX
const buy = {action:'purchase', jws:'fixture'}
const read = {action:'balance'}

async function fixture() {
  const docs = new Map()
  const db = {
    doc:path => ({path}),
    runTransaction:fn => fn({
      get:({path}) => ({exists:docs.has(path), data:() => docs.get(path)}),
      create:({path}, data) => {assert(!docs.has(path)); docs.set(path,data)},
      set:({path}, data) => docs.set(path,data)
    })
  }
  const tx = {transactionId:'10001', bundleId:bundle, environment:env,
              type:'Consumable', productId:bundle+'.coins.500', quantity:1}
  const call = (data, uid='player', verifier={verifyAndDecodeTransaction:()=>tx}) =>
    wallet({data, auth:{uid}},db,verifier,env)
  const {token} = await call(read)
  tx.appAccountToken = token
  return {call, tx, token}
}

test('reject unsigned data using Apple verifier and public G3 root', async () => {
  const {call} = await fixture()
  const root = readFileSync(new URL('../AppleRootCA-G3.cer', import.meta.url))
  const verifier = new SignedDataVerifier([root],true,env,bundle)
  await assert.rejects(call(buy,'player',verifier), {code:'failed-precondition'})
  assert.equal((await call(read)).balance,0)
})

test('require identity and bind Apple token to the authenticated wallet',async () => {
  const {call,tx} = await fixture()
  await assert.rejects(call(read,null),{code:'unauthenticated'})
  await assert.rejects(call({action:'credit',coins:1000}))
  const other = await call(read,'other')
  await assert.rejects(call(buy,'other'),{code:'permission-denied'})
  await call(buy)
  tx.appAccountToken = other.token
  await assert.rejects(call(buy,'other'),{code:'permission-denied'})
  assert.equal((await call(read,'other')).balance,0)
})

test('reject mismatched, revoked and malformed purchases',async () => {
  const {call,tx} = await fixture()
  for (const change of [{environment:'Production'},{bundleId:'other'},{quantity:0},
      {quantity:11},{quantity:0.5},{productId:'other'},{type:'Non-Consumable'},
      {transactionId:'../other'},{revocationDate:1},{appAccountToken:null}]) {
    await assert.rejects(call(buy,'player',{verifyAndDecodeTransaction:()=>({...tx,...change})}))
  }
  assert.equal((await call(read)).balance,0)
})

test('server pricing and replay protection for each pack',async () => {
  for (const n of [500,1600,3600]) {
    const {call,tx} = await fixture()
    tx.productId = bundle+'.coins.'+n
    tx.quantity = 2
    assert.equal((await call({...buy,coins:999999})).balance,n*2)
    assert.equal((await call(buy)).replay,true)
    assert.equal((await call(read)).balance,n*2)
  }
})

test('rescue retries, stale debit, partial balance and insufficient funds',async () => {
  const {call,token} = await fixture()
  const debit = (cost=75) => ({action:'rescue', id:randomUUID(), token, cost})
  const stale = debit()
  assert.equal((await call(stale)).balance,0)
  await call(buy)
  assert.equal((await call(stale)).balance,500)
  assert.equal((await call(debit(1))).balance,500)
  for (let i=1;i<=6;i++) {
    const request = debit()
    assert.equal((await call(request)).balance,500-75*i)
    assert.equal((await call(request)).balance,500-75*i)
    await assert.rejects(call({...request,cost:1}))
  }
  assert.equal((await call(debit())).balance,50)
  assert.equal((await call(debit(50))).balance,0)
  assert.equal((await call(debit())).balance,0)
})
