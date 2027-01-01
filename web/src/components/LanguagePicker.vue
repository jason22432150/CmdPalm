<script setup lang="ts">
import { languagePreference, t } from '@/lib/i18n'
</script>

<template>
  <label class="flex flex-col gap-2 py-2">
    <span class="text-[15px] font-medium">{{ t('main.Language') }}</span>
    <select v-model="languagePreference" :aria-label="t('main.Language')" class="min-h-11 rounded-xl border border-line bg-surface px-3 text-[15px] text-text outline-none focus:border-accent">
      <option value="system">{{ t('main.Follow system') }}</option>
      <option value="zh-Hant-TW">{{ t('main.Traditional Chinese (Taiwan)') }}</option>
      <option value="en">{{ t('main.English') }}</option>
    </select>
  </label>
</template>
