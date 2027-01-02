<script setup>
import { statementNumber } from '~/utils/profitLoss.js'

// Baris laba rugi atau neraca: [{ type: 'head' | 'row' | 'total' | 'grand', label, value, level, strong, tone }]
defineProps({ lines: { type: Array, required: true }, label: { type: String, required: true } })

const indent = (l) => (l.type !== 'row' ? '' : l.level > 1 ? 'pl-6 sm:pl-10' : 'pl-3 sm:pl-5')
const tone = (l) => (l.value < 0 ? 'text-red-600' : l.tone && l.value ? 'text-green-600' : '')
</script>

<template>
  <table class="w-full border-separate border-spacing-0 text-sm" :aria-label="label">
    <tbody v-for="(l, i) in lines" :key="`${l.type}-${l.label}`">
      <tr v-if="l.type === 'head'">
        <th colspan="2" scope="colgroup" class="pb-1 text-left text-xs font-semibold text-ink-500" :class="i ? 'pt-6' : ''">{{ l.label }}</th>
      </tr>
      <tr v-else :class="l.type === 'grand' ? 'text-base sm:text-lg' : ''">
        <!-- Garis bawah antarbaris, garis tebal di atas jumlah. -->
        <th
          scope="row"
          class="text-left align-baseline"
          :class="[l.type === 'row' ? 'py-2' : 'border-t-2 border-ink-200 py-2.5', l.type === 'grand' ? '!py-3.5' : '', l.type !== 'row' || l.strong ? 'font-semibold' : 'font-normal']"
        >
          <span class="block" :class="indent(l)">{{ l.label }}</span>
        </th>
        <td
          class="whitespace-nowrap pl-3 text-right align-baseline"
          :class="[l.type === 'row' ? 'py-2' : 'border-t-2 border-ink-200 py-2.5', l.type === 'grand' ? '!py-3.5' : '', l.type !== 'row' || l.strong ? 'font-semibold' : '', tone(l)]"
        >{{ statementNumber(l.value) }}</td>
      </tr>
      <tr v-if="l.type === 'row' && lines[i + 1]?.type === 'row'" aria-hidden="true"><td colspan="2" class="h-px bg-ink-200 p-0"></td></tr>
    </tbody>
  </table>
</template>
