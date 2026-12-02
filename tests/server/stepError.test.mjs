import { test } from 'node:test'
import assert from 'node:assert/strict'
import { createError } from 'h3'
import { withStep } from '../../server/utils/stepError.js'

test('withStep: error tak terduga diberi nama tahap & pesan aslinya', async () => {
  await assert.rejects(
    withStep('menyimpan APK ke MinIO', async () => {
      throw new Error('connect ECONNREFUSED 10.0.0.5:9000')
    }),
    (e) => e.statusCode === 500 && e.statusMessage === 'Gagal menyimpan APK ke MinIO: connect ECONNREFUSED 10.0.0.5:9000'
  )
})

test('withStep: error 4xx dari validasi diteruskan apa adanya', async () => {
  await assert.rejects(
    withStep('membaca APK', () => {
      throw createError({ statusCode: 409, statusMessage: 'Build 8 harus lebih besar' })
    }),
    (e) => e.statusCode === 409 && e.statusMessage === 'Build 8 harus lebih besar'
  )
  assert.equal(await withStep('x', async () => 42), 42)
})
