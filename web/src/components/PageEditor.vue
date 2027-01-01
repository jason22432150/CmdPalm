<script setup lang="ts">
import { t } from '@/lib/i18n'
import { displayPageName } from '@/lib/deck'
import { ArrowLeft, ArrowRight, Minus, Plus, Trash2 } from '@lucide/vue'
import { computed, onMounted, ref } from 'vue'
import { appNames, loadApps } from '@/lib/apps'
import { state } from '@/lib/connection'
import { LIMITS } from '@/lib/deck'
import type { DeckPage } from '@/lib/protocol'
import AppPicker from './AppPicker.vue'
import Sheet from './Sheet.vue'

const props = defineProps<{ page: DeckPage; index: number; count: number; busy?: boolean }>()
const emit = defineEmits<{
  save: [values: { name: string; columns: number; appId?: string }]
  move: [by: number]
  remove: []
  close: []
}>()

const name = ref(props.page.name)
const nameEdited = ref(false)
const displayName = computed(() => nameEdited.value ? name.value : displayPageName(props.page))
function editName(event: Event) {
  nameEdited.value = true
  name.value = (event.target as HTMLInputElement).value
}
const columns = ref(props.page.columns)
const appId = ref(props.page.appId)
const choosingApp = ref(false)
const confirming = ref(false)
const appName = computed(() => appId.value && (appNames.value.get(appId.value) || appId.value))
onMounted(() => { if (appId.value) loadApps() })

function chooseApp(id: string) {
  appId.value = id
  choosingApp.value = false
}

function save() {
  if (props.busy) return
  // Keep the canonical generated label if the field was untouched or cleared.
  const savedName = nameEdited.value ? name.value.trim().slice(0, LIMITS.label) || props.page.name : props.page.name
  emit('save', { name: savedName, columns: columns.value, appId: appId.value })
}
</script>

<template>
  <Sheet :title="t('editor.Page')" :closable="!busy" @close="save">
    <fieldset :disabled="busy" class="min-w-0">
      <label class="block py-2">
        <span class="text-[13px] text-muted">{{ t('editor.Name') }}</span>
        <input
          :value="displayName"
          :placeholder="displayPageName(page)"
          @input="editName"
          :maxlength="LIMITS.label"
          autocomplete="off"
          class="mt-1 h-11 w-full rounded-xl border border-line bg-surface-2 px-3 text-[15px] outline-none focus:border-accent"
          @keydown.enter="save"
        />
      </label>

      <div class="flex items-center justify-between pt-3">
        <span class="text-[15px]">{{ t('editor.Columns') }}</span>
        <div class="flex items-center gap-3">
          <button type="button" class="grid size-9 place-items-center rounded-full bg-surface-3 disabled:opacity-40" :disabled="columns <= 1" :aria-label="t('editor.Fewer columns')" @click="columns--">
            <Minus :size="16" />
          </button>
          <span class="w-5 text-center text-[17px] font-semibold tabular-nums">{{ columns }}</span>
          <button type="button" class="grid size-9 place-items-center rounded-full bg-surface-3 disabled:opacity-40" :disabled="columns >= 8" :aria-label="t('editor.More columns')" @click="columns++">
            <Plus :size="16" />
          </button>
        </div>
      </div>
      <p class="pt-1 pb-3 text-[13px] leading-snug text-muted">
        {{ t('editor.On a phone held upright. Smaller screens may show fewer columns to keep buttons easy to tap. Adjust button size in Settings → Deck on this device.') }}
      </p>

      <div v-if="state.features.activeApp || appId" class="space-y-2 py-2">
        <p class="text-[15px]">{{ t('editor.Linked Mac app') }}</p>
        <p class="text-[13px] leading-snug text-muted">{{ t('editor.With Follow active app on, Deck shows this page when the app comes to the front.') }}</p>
        <AppPicker v-if="choosingApp" :selected="appId" @select="chooseApp" />
        <div v-else class="flex gap-2">
          <button type="button" class="min-h-11 min-w-0 flex-1 truncate rounded-xl bg-surface-2 px-3 text-left text-[14px]" @click="choosingApp = true">
            {{ appName || t('editor.Choose app') }}
          </button>
          <button v-if="appId" type="button" class="min-h-11 shrink-0 rounded-xl bg-surface-2 px-3 text-[14px] text-muted" @click="appId = undefined">{{ t('editor.Unlink') }}</button>
        </div>
      </div>

      <div class="flex gap-2 py-3">
        <button type="button" class="flex h-11 flex-1 items-center justify-center gap-2 rounded-xl bg-surface-2 text-[14px] disabled:opacity-40" :disabled="index === 0" @click="emit('move', -1)">
          <ArrowLeft :size="16" /> {{ t('editor.Move left') }}
        </button>
        <button
          type="button"
          class="flex h-11 flex-1 items-center justify-center gap-2 rounded-xl bg-surface-2 text-[14px] disabled:opacity-40"
          :disabled="index === count - 1"
          @click="emit('move', 1)"
        >
          {{ t('editor.Move right') }} <ArrowRight :size="16" />
        </button>
      </div>

      <button
        v-if="count > 1"
        type="button"
        class="mt-2 flex h-11 w-full items-center justify-center gap-2 rounded-xl text-[14px] font-medium"
        :class="confirming ? 'bg-bad text-white' : 'bg-surface-2 text-bad'"
        @click="confirming ? emit('remove') : (confirming = true)"
      >
        <Trash2 :size="16" />
        {{ confirming ? (page.tiles.length === 1 ? t('editor.Delete “{name}” and its {count} button', { name: displayPageName(page), count: page.tiles.length }) : t('editor.Delete “{name}” and its {count} buttons', { name: displayPageName(page), count: page.tiles.length })) : t('editor.Delete page') }}
      </button>

      <button type="button" class="mt-4 h-12 w-full rounded-2xl bg-accent text-[16px] font-semibold text-accent-text" @click="save">{{ busy ? t('editor.Saving…') : t('editor.Done') }}</button>
    </fieldset>
  </Sheet>
</template>
