<script setup lang="ts">
import { t } from '@/lib/i18n'
import { Check, Hand, Pause, Settings, ShieldAlert } from '@lucide/vue'
import { state } from '@/lib/connection'
import { modifiers } from '@/lib/input'
import { explainPermission, online, panic, released, stuck } from '@/lib/status'

const emit = defineEmits<{ settings: [] }>()
</script>

<template>
  <header class="safe-top safe-x shrink-0 bg-bg">
    <div class="flex h-12 items-center gap-2 px-3">
      <div class="flex min-w-0 flex-1 items-center gap-2">
        <span
          role="img"
          class="size-2 shrink-0 rounded-full transition-colors"
          :class="online ? 'bg-good' : 'animate-pulse bg-warn'"
          :aria-label="online ? t('main.Connected') : t('main.Reconnecting')"
        />
        <span class="truncate text-[15px] font-semibold">{{ state.hostName || t('main.Mac') }}</span>
        <span v-if="online && state.latency !== null" class="shrink-0 text-[12px] text-muted tabular-nums">{{ state.latency || '<1' }} {{ t('main.ms') }}</span>
        <span v-else-if="!online" class="shrink-0 text-[12px] text-warn">{{ t('main.Reconnecting…') }}</span>
      </div>

      <span v-if="state.paused" class="flex items-center gap-1 rounded-full bg-warn/15 px-2.5 py-1 text-[12px] font-medium text-warn">
        <Pause :size="12" fill="currentColor" /> {{ t('main.Paused') }}
      </span>
      <button
        v-else-if="!state.features.permission"
        type="button"
        class="flex items-center gap-1 rounded-full bg-bad/15 px-2.5 py-1 text-[12px] font-medium text-bad"
        :aria-label="t('main.CmdPalm needs Accessibility permission on the Mac')"
        @click="explainPermission"
      >
        <ShieldAlert :size="13" /> {{ t('main.Permission') }}
      </button>

      <button
        v-if="stuck"
        type="button"
        class="h-8 rounded-full bg-accent-soft px-3 text-[13px] font-semibold text-accent"
        :aria-label="t('main.Modifiers on: {mods}. Tap to turn off.', { mods: stuck })"
        @click="modifiers.reset(true)"
      >
        {{ stuck }}
      </button>

      <button
        type="button"
        class="grid size-11 shrink-0 place-items-center rounded-full transition-[color,background-color,scale] duration-150 active:scale-90 active:bg-surface-3"
        :class="released ? 'bg-good/15 text-good' : 'text-muted'"
        :aria-label="t('main.Release all keys and buttons')"
        :title="t('main.Release all keys and buttons')"
        @click="panic"
      >
        <Check v-if="released" :size="19" :stroke-width="2.4" />
        <Hand v-else :size="19" />
      </button>
      <button type="button" class="grid size-11 shrink-0 place-items-center rounded-full text-muted transition-[scale] duration-150 active:scale-90 active:bg-surface-3" :aria-label="t('main.Settings')" @click="emit('settings')">
        <Settings :size="19" />
      </button>
    </div>
  </header>
</template>
