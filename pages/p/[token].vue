<script setup>
definePageMeta({ layout: 'print' })

const token = useRoute().params.token
const { data: pkg, error } = await useFetch(`/api/public/packages/${token}`)
useHead({ title: () => (pkg.value ? pkg.value.title || 'Paket' : 'Tautan tidak berlaku') })
const hasService = computed(() => (pkg.value?.items || []).some((i) => i.lineType === 'service'))
</script>

<template>
  <PublicDocShell
    :failed="Boolean(error)"
    :business="pkg?.business"
    subtitle="Paket siap pasang"
    :message="pkg ? `Halo, saya tertarik dengan ${pkg.title}, ${formatIDR(pkg.total)}.` : ''"
    wa-label="Pesan lewat WhatsApp"
    wa-primary
    :pdf-url="`/api/public/packages/${token}/pdf`"
    :pdf-name="`${pkg?.quoteNumber || 'paket'}.pdf`"
  >
    <div v-if="pkg" class="mx-auto max-w-[45rem] space-y-3 sm:space-y-5">
      <section class="panel-dark p-5 sm:p-8">
        <h1 class="text-2xl sm:text-3xl font-semibold tracking-[-0.02em]">{{ pkg.title }}</h1>
        <p v-if="pkg.notes" class="mt-1.5 whitespace-pre-line text-sm text-[#a3afb9]">{{ pkg.notes }}</p>
        <p class="mt-3 text-2xl sm:text-3xl font-semibold tracking-[-0.02em]">{{ formatIDR(pkg.total) }}</p>
        <p v-if="hasService" class="mt-1 text-sm text-[#a3afb9]">Sudah termasuk jasa pemasangan</p>
      </section>
      <section class="panel p-5 sm:p-6">
        <h2 class="panel-title">Yang Anda dapat</h2>
        <ul class="mt-1 divide-y divide-ink-200">
          <li v-for="(item, i) in pkg.items" :key="i" class="flex items-center justify-between gap-4 py-3.5 text-sm">
            <span class="min-w-0"><span class="block font-semibold">{{ item.name }}</span><span v-if="item.lineType === 'service'" class="block text-xs text-ink-500">Jasa</span></span>
            <span class="shrink-0 font-medium">{{ formatNumber(item.quantity) }} {{ item.unit || (item.lineType === 'service' ? 'paket' : 'pcs') }}</span>
          </li>
        </ul>
      </section>
    </div>
  </PublicDocShell>
</template>
