<script setup>
// Inisial orang dalam lingkaran gelap.
const props = defineProps({ name: { type: String, default: '' } })
const initials = computed(() => {
  const words = props.name.trim().split(/\s+/).filter(Boolean)
  if (!words.length) return '?'
  return (words.length > 1 ? words[0][0] + words[1][0] : words[0].slice(0, 2)).toUpperCase()
})
</script>

<template>
  <span class="inline-grid place-items-center w-7 h-7 shrink-0 rounded-full bg-ink-800 text-white text-[10px] font-semibold" :title="name">{{ initials }}</span>
</template>
