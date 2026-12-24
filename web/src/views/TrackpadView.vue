<script setup lang="ts">
import { t } from '@/lib/i18n'
import { Keyboard, KeyboardOff, Locate, Mic, Square, Maximize2, Minimize2, SlidersHorizontal } from '@lucide/vue'
import { computed, nextTick, onBeforeUnmount, onDeactivated, onMounted, ref } from 'vue'
import ClickBar from '@/components/ClickBar.vue'
import Composer from '@/components/Composer.vue'
import ModifierStrip from '@/components/ModifierStrip.vue'
import QuickActions from '@/components/QuickActions.vue'
import ScrollRail from '@/components/ScrollRail.vue'
import TrackpadSurface from '@/components/TrackpadSurface.vue'
import { layout, sidewaysTrackpad } from '@/lib/layout'
import { settings } from '@/lib/settings'
import { clearTouchpadDebug, downloadTouchpadDebug, touchpadDebug } from '@/lib/touchpadDebug'
import { send, state } from '@/lib/connection'
import { haptic } from '@/lib/haptics'
import { onPageHidden } from '@/lib/heldPointers'
import { modifiers, typeText } from '@/lib/input'
import { startVoice, stopVoice, voice, voiceSupported } from '@/lib/voice'

const typing = ref(false)
const composer = ref<InstanceType<typeof Composer>>()
const touched = ref(false)
// Shortcut keys live in an optional rail so the trackpad is larger by default.
const controlsVisible = ref(false)
const root = ref<HTMLElement>()
const size = ref({ width: 0, height: 0 })
let observer: ResizeObserver | undefined
onMounted(() => {
  if (typeof ResizeObserver === 'undefined') return
  observer = new ResizeObserver(([entry]) => {
    if (entry) size.value = { width: entry.contentRect.width, height: entry.contentRect.height }
  })
  if (root.value) observer.observe(root.value)
})
onBeforeUnmount(() => { observer?.disconnect(); layout.trackpadExpanded = false })
onDeactivated(() => { layout.trackpadExpanded = false; controlsVisible.value = false })

const compact = computed(() => layout.compact || sidewaysTrackpad.value)
const sidewaysStyle = computed(() => sidewaysTrackpad.value ? {
  width: `${size.value.height}px`,
  height: `${size.value.width}px`,
  transform: `translate(-50%, -50%) rotate(${settings.sidewaysTrackpadTurn === 'left' ? 90 : -90}deg)`,
} : undefined)


function toggleExpanded() {
  layout.trackpadExpanded = !layout.trackpadExpanded
  if (layout.trackpadExpanded) controlsVisible.value = false
}

const micUsed = ref(false)
const micAvailable = computed(() => location.protocol === 'https:' && state.features.voice && voiceSupported())
const micOn = computed(() => micUsed.value && (voice.starting || voice.active))
const showClickRow = computed(() => !typing.value && (settings.clickButtons || micAvailable.value || state.features.findPointer))

// In landscape the click and dictation controls sit right of the trackpad.
const atEdge = computed(() => !compact.value || settings.scrollStripSide !== 'right' || !showClickRow.value)

function findPointer() {
  if (!state.features.findPointer || state.paused) return
  if (send({ t: 'action', action: { kind: 'system', name: 'findPointer' } })) haptic('light')
}

function toggleDictation() {
  if (micOn.value) {
    void stopVoice()
    return
  }
  micUsed.value = true
  haptic('medium')
  let addSpace = false
  void startVoice((phrase) => {
    modifiers.clearLatched()
    if (typeText(addSpace && !/^\s/.test(phrase) ? ` ${phrase}` : phrase)) addSpace = !/\s$/.test(phrase)
  })
}

function cancelDictation() {
  if (!micUsed.value) return
  micUsed.value = false
  void stopVoice(true)
}
onDeactivated(cancelDictation)
onBeforeUnmount(cancelDictation)
onPageHidden(cancelDictation)

async function toggleTyping() {
  if (!typing.value) layout.trackpadExpanded = false
  typing.value = !typing.value
  if (typing.value) {
    cancelDictation()
    await nextTick()
    composer.value?.focus()
  }
}
</script>

<template>
  <div ref="root" class="relative h-full w-full overflow-hidden">
    <div class="flex h-full flex-col [container:typing_/_size] gap-1.5 px-2 pt-1 pb-2" :class="[compact && 'pt-2', sidewaysTrackpad && 'absolute top-1/2 left-1/2']" :style="sidewaysStyle">
    <!-- Landscape phones put the keys and buttons beside the trackpad. -->
    <div class="flex min-h-0 flex-1 gap-2" :class="!compact && 'flex-col'">
      <ModifierStrip v-if="!typing && controlsVisible" :vertical="compact" />

      <div class="flex min-h-0 min-w-0 flex-1 flex-col gap-1.5 [container:pad_/_size]">
        <QuickActions v-if="settings.showQuickActions && !typing" />
        <div class="relative min-h-0 min-w-0 flex-1">
          <TrackpadSurface class="min-h-0 min-w-0" :edge="atEdge" :sideways="sidewaysTrackpad" @pointerdown.capture="touched = true">
            <ScrollRail v-if="settings.scrollStrip !== 'off'" :sideways="sidewaysTrackpad" />
            <div
              v-if="!touched && !typing"
              class="pointer-events-none absolute inset-0 grid place-items-center px-10 text-center text-[13px] leading-relaxed text-muted transition-opacity"
            >
              <p>
                {{ t("One finger moves the pointer · Two fingers scroll") }}<br />
                <template v-if="settings.tapToClick">{{ t("Tap to click") }}<span v-if="settings.twoFingerTapRightClick"> · </span></template>
                <template v-if="settings.twoFingerTapRightClick">{{ t("Two-finger tap to right-click") }}</template>
                <template v-if="!settings.tapToClick && !settings.twoFingerTapRightClick && settings.clickButtons">{{ t("Use the Click and Right-click buttons") }}</template>
              </p>
            </div>
          </TrackpadSurface>

          <!-- Floating controls do not consume trackpad height or send pointer gestures. -->
          <div
            class="pointer-events-none absolute top-2 z-10 flex gap-1.5"
            :class="settings.scrollStrip !== 'off' && settings.scrollStripSide === 'left' ? 'right-2' : 'left-2'"
          >
            <button
              type="button"
              class="pointer-events-auto grid size-11 place-items-center rounded-xl border border-line bg-surface/90 text-muted shadow-sm backdrop-blur-sm active:bg-key-down"
              :aria-label="layout.trackpadExpanded ? t('Restore trackpad layout') : t('Expand trackpad')"
              :title="layout.trackpadExpanded ? t('Restore trackpad layout') : t('Expand trackpad')"
              @click="toggleExpanded"
            >
              <Minimize2 v-if="layout.trackpadExpanded" :size="18" />
              <Maximize2 v-else :size="18" />
            </button>
            <button
              v-if="!typing"
              type="button"
              class="pointer-events-auto grid size-11 place-items-center rounded-xl border border-line bg-surface/90 text-muted shadow-sm backdrop-blur-sm active:bg-key-down"
              :class="controlsVisible && 'text-accent'"
              :aria-label="controlsVisible ? t('Hide shortcut keys') : t('Show shortcut keys')"
              :aria-pressed="controlsVisible"
              @click="controlsVisible = !controlsVisible"
            >
              <SlidersHorizontal :size="18" />
            </button>
            <button
              v-if="!typing"
              type="button"
              class="pointer-events-auto grid size-11 place-items-center rounded-xl border border-line bg-surface/90 text-muted shadow-sm backdrop-blur-sm active:bg-key-down"
              :aria-label="t('Type on the Mac')"
              @click="toggleTyping"
            >
              <Keyboard :size="18" />
            </button>
          </div>
        </div>
      </div>

      <div v-if="showClickRow" class="flex min-w-0 shrink-0 gap-1.5" :class="compact && 'flex-col'">
        <ClickBar v-if="settings.clickButtons" class="min-h-0 flex-1" :vertical="compact" dense />
        <button
          v-if="state.features.findPointer"
          type="button"
          class="flex h-14 min-w-14 shrink-0 items-center justify-center gap-2 rounded-2xl border border-line bg-pad text-muted active:bg-key-down active:text-accent disabled:opacity-40"
          :class="!settings.clickButtons && !compact && 'flex-1'"
          :aria-label="t('Find My Pointer')"
          :title="t('Highlight the pointer on the Mac without moving it')"
          :disabled="state.status !== 'connected' || state.paused"
          @click="findPointer"
        >
          <Locate :size="20" />
          <span v-if="!settings.clickButtons && !compact" class="text-[13px] font-medium">{{ t("Find My Pointer") }}</span>
        </button>
        <button
          v-if="micAvailable"
          type="button"
          class="grid h-14 min-w-14 shrink-0 place-items-center rounded-2xl border border-line transition-colors"
          :class="micOn ? 'bg-bad text-white' : 'bg-pad text-muted'"
          :aria-label="micOn ? t('Stop dictation') : t('Dictate')"
          @click="toggleDictation"
        >
          <Square v-if="micOn" :size="16" fill="currentColor" />
          <Mic v-else :size="20" />
        </button>
      </div>
    </div>

    <div v-if="settings.touchpadDebug" class="rounded-xl border border-sky-400/40 bg-surface-2 p-2 text-[11px]" role="status" :aria-label="t('Touchpad diagnostics')">
      <div class="flex flex-wrap items-center justify-between gap-2">
        <strong class="text-sky-400">Touchpad debug · {{ touchpadDebug.count }} events</strong>
        <div class="flex gap-2">
          <button type="button" class="rounded-lg border border-line px-2 py-1" @click="clearTouchpadDebug">{{ t("Clear") }}</button>
          <button type="button" class="rounded-lg border border-line px-2 py-1" @click="downloadTouchpadDebug">{{ t("Export JSON") }}</button>
        </div>
      </div>
      <p class="mt-1 text-muted">Raw {{ touchpadDebug.rawDistance.toFixed(1) }}px · Queued {{ touchpadDebug.queuedDistance.toFixed(1) }}px · Socket {{ touchpadDebug.sentDistance.toFixed(1) }}px</p>
      <p class="text-muted">Last Δ ({{ touchpadDebug.lastDeltaX.toFixed(1) }}, {{ touchpadDebug.lastDeltaY.toFixed(1) }}) · Pointer {{ touchpadDebug.lastPointerId ?? '—' }} · Mac receipt/cursor distance unavailable</p>
      <p v-if="touchpadDebug.overwritten" class="text-amber-400">{{ touchpadDebug.overwritten }} older events overwritten</p>
    </div>

    <p v-if="micUsed && (micOn || voice.error)" class="px-2 text-center text-[13px]" :class="voice.error ? 'max-h-24 overflow-y-auto text-bad' : 'truncate text-muted'" role="status">
      {{ voice.error || (voice.starting ? t('Opening microphone…') : voice.partial || t('Listening…')) }}
    </p>

    <div v-if="typing">
      <Composer ref="composer" :compact="settings.simpleTyping" />
      <button
        type="button"
        class="mt-2 flex h-9 w-full items-center justify-center gap-2 rounded-xl text-[13px] font-medium text-muted"
        @click="toggleTyping"
      >
        <KeyboardOff :size="16" /> {{ t("Hide typing") }}
      </button>
    </div>
    </div>
  </div>
</template>

