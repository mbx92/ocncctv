<script setup>
import { CheckIcon } from '@heroicons/vue/24/outline'
import { accessIcon } from '~/utils/accessIcon.js'
import { accessPlace, cleanSignature } from '~/utils/deviceAccess.js'

// Daftar akses, pernyataan, dan tanda tangan. Dipakai halaman pelanggan dan tanda tangan di tempat.
const props = defineProps({
  items: { type: Array, required: true },
  statements: { type: Array, required: true },
  name: { type: String, default: '' },
  saving: { type: Boolean, default: false },
  error: { type: String, default: '' }
})
const emit = defineEmits(['sign'])
const checked = ref(props.statements.map(() => false))
const signerName = ref(props.name)
const signature = ref('')
const tried = ref(false)
const allChecked = computed(() => checked.value.every(Boolean))
const signed = computed(() => !!cleanSignature(signature.value))

function submit() {
  tried.value = true
  if (!allChecked.value || !signed.value || !signerName.value.trim()) return
  emit('sign', { signerName: signerName.value.trim(), signature: signature.value, agreed: true })
}
</script>

<template>
  <form class="space-y-3 sm:space-y-4" novalidate @submit.prevent="submit">
    <ul class="panel divide-y divide-ink-200 px-4 py-1 sm:px-5">
      <li v-for="i in items" :key="i.accessId" class="flex gap-3 py-3">
        <component :is="accessIcon(i.kind)" class="mt-0.5 h-5 w-5 shrink-0 text-ink-600" />
        <div class="min-w-0"><p class="text-sm font-semibold break-words">{{ i.name }}</p><p class="text-xs text-ink-500 break-words">{{ accessPlace(i) || 'Tanpa alamat' }}</p></div>
      </li>
    </ul>

    <fieldset class="panel p-4 sm:p-5">
      <legend class="contents"><span class="panel-title">Pernyataan</span></legend>
      <label v-for="(line, n) in statements" :key="line" class="mt-3 flex cursor-pointer items-start gap-3 text-sm">
        <input v-model="checked[n]" type="checkbox" class="check mt-0.5" /><span>{{ line }}</span>
      </label>
      <p v-if="tried && !allChecked" class="field-error mt-3" role="alert">Centang semua pernyataan dulu.</p>
    </fieldset>

    <div class="panel space-y-3 p-4 sm:p-5">
      <div>
        <label class="label" for="signer">Nama lengkap</label>
        <input id="signer" v-model="signerName" class="input" :class="tried && !signerName.trim() ? 'field-invalid' : ''" maxlength="120" autocomplete="name" />
        <p v-if="tried && !signerName.trim()" class="field-error">Isi nama lengkap.</p>
      </div>
      <SignaturePad v-model="signature" :invalid="tried && !signed" />
    </div>
    <p v-if="error" class="note-box bg-red-100 text-red-600" role="alert">{{ error }}</p>
    <button type="submit" class="btn-primary w-full" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Saya terima' }}</button>
  </form>
</template>
