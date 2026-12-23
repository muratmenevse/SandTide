import { readFileSync } from 'node:fs'
import { initializeApp } from 'firebase-admin/app'
import { getFirestore } from 'firebase-admin/firestore'
import { defineString } from 'firebase-functions/params'
import { onCall, HttpsError } from 'firebase-functions/v2/https'
import { Environment, SignedDataVerifier } from '@apple/app-store-server-library'
import { bundle, wallet } from './wallet.js'

initializeApp()
const store = defineString('APPLE_ENVIRONMENT', {default:'Sandbox'})
const root = readFileSync(new URL('./AppleRootCA-G3.cer', import.meta.url))
let verifier

export const coinWallet = onCall({
  enforceAppCheck:true, maxInstances:3, timeoutSeconds:30
}, async request => {
  const env = store.value()
  if (![Environment.SANDBOX, Environment.PRODUCTION].includes(env)) {
    throw new HttpsError('failed-precondition', 'Invalid store environment')
  }
  verifier ??= new SignedDataVerifier([root], true, env, bundle, env === Environment.PRODUCTION ? 6850027673 : undefined)
  return wallet(request, getFirestore(), verifier, env)
})
