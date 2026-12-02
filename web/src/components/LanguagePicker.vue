<script setup lang="ts">
import { languagePreference, t } from '@/lib/i18n'
</script>

<template>
  <label class="flex items-center justify-between gap-3 py-3 text-[15px]">
    <span>{{ t('Language') }}</span>
    <select v-model="languagePreference" class="rounded-lg border border-line bg-surface px-3 py-2">
      <option value="system">{{ t('Follow system') }}</option>
      <option value="en">English</option>
      <option value="zh-Hant-TW">繁體中文（台灣）</option>
    </select>
  </label>
</template>
