<script setup>
// Diskon dalam Rp atau %. `form` memakai discountKind, discountAmount, discountPercent.
const props = defineProps({
  form: { type: Object, required: true },
  gross: { type: Number, default: 0 }
})
const emit = defineEmits(['update'])

function setKind(kind) {
  const f = props.form
  if (f.discountKind === kind) return
  if (kind === 'percent') {
    const percent = props.gross ? Math.min(100, Math.round(((Number(f.discountAmount) || 0) / props.gross) * 1000) / 10) : 0
    emit('update', { discountKind: kind, discountPercent: percent })
  } else {
    const p = Math.min(Math.max(Number(f.discountPercent) || 0, 0), 100)
    emit('update', { discountKind: kind, discountAmount: Math.round(props.gross * (p / 100)) })
  }
}
</script>

<template>
  <div>
    <span class="label">Diskon</span>
    <div class="flex gap-2">
      <IdrInput v-if="form.discountKind !== 'percent'" class="flex-1" :model-value="form.discountAmount" input-class="w-full" aria-label="Diskon" @update:model-value="emit('update', { discountAmount: $event })" />
      <label v-else class="unit-input flex-1">
        <input :value="form.discountPercent" type="number" min="0" max="100" step="0.1" aria-label="Diskon persen" @input="emit('update', { discountPercent: Number($event.target.value) || 0 })" />
        <span>%</span>
      </label>
      <div class="tab-bar shrink-0" role="group" aria-label="Satuan diskon">
        <button v-for="k in [{ id: 'amount', label: 'Rp' }, { id: 'percent', label: '%' }]" :key="k.id" type="button" class="tab" :class="form.discountKind === k.id ? 'tab--active' : ''" :aria-pressed="form.discountKind === k.id" @click="setKind(k.id)">{{ k.label }}</button>
      </div>
    </div>
  </div>
</template>
