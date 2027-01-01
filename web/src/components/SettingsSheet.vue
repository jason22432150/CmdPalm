<script setup lang="ts">
import { language, t } from '@/lib/i18n'
import { translateServerMessage } from '@/lib/i18nServer'
import {
  ChevronRight,
  Copy,
  Download,
  Hand,
  Keyboard,
  LayoutGrid,
  Lock,
  LockOpen,
  LogOut,
  Maximize,
  Minimize,
  Monitor,
  RotateCcw,
  Touchpad,
  Unplug,
} from '@lucide/vue'
import { computed, nextTick, ref } from 'vue'
import { appNames } from '@/lib/apps'
import { actionProblem, describe } from '@/lib/actions'
import { disconnect, labels, notify, state } from '@/lib/connection'
import { deviceModel } from '@/lib/device'
import { canFullscreen, display, install, installHint, toggleFullscreen } from '@/lib/display'
import { hapticsSupported, switchOnly } from '@/lib/haptics'
import type { Action } from '@/lib/protocol'
import { lazy } from '@/lib/reload'
import { DECK_SIZE, resetSettings, settings, type GestureMap, type GestureSlot } from '@/lib/settings'
import { clone } from '@/lib/value'
import { wakeLockSupported } from '@/lib/wakeLock'
import { voiceSupported } from '@/lib/voice'
import LanguagePicker from './LanguagePicker.vue'
import RangeRow from './RangeRow.vue'
import Segmented from './Segmented.vue'
import Sheet from './Sheet.vue'
import Toggle from './Toggle.vue'

// Opening the remote should not load the display receiver or Deck editor.
const ActionEditor = lazy(() => import('./ActionEditor.vue'))
const DisplayPreferences = lazy(() => import('./DisplayPreferences.vue'))
const QuickActionSettings = lazy(() => import('./QuickActionSettings.vue'))
const CopySettingsSheet = lazy(() => import('./CopySettingsSheet.vue'))
const BackupSheet = lazy(() => import('./BackupSheet.vue'))
const emit = defineEmits<{ close: [] }>()
const secure = computed(() => state.features.secure || location.protocol === 'https:')
const connectionLabel = computed(() => {
  if (state.status !== 'connected') return t('editor.Reconnecting…')
  return state.latency === null ? t('editor.Connected') : t('editor.Connected · {latency} ms', { latency: state.latency || '<1' })
})
const dictationHelp = computed(() => {
  if (state.features.voice && voiceSupported()) {
    return t('editor.Dictation is ready. Tap the microphone on the Trackpad or in the typing panel to dictate onto your Mac.')
  }
  if (!secure.value) {
    return state.features.voice
      ? t('editor.Dictation needs an encrypted connection so this browser can use the microphone. On your Mac, open CmdPalm Settings → Phone Setup → Encrypted Connection.')
      : t('editor.To dictate, open CmdPalm over an encrypted connection (Mac CmdPalm Settings → Phone Setup → Encrypted Connection) and turn on “Allow dictation from devices” in General.')
  }
  if (!state.features.voice) {
    return t('editor.Dictation is turned off on this Mac. Turn on “Allow dictation from devices” and Speech Recognition in CmdPalm Settings → General.')
  }
  return t('editor.This browser cannot access the microphone here. Trust CmdPalm’s certificate on this device or use a browser that supports microphone capture over HTTPS.')
})
const confirmForget = ref(false)
const confirmReset = ref(false)
const showCopy = ref(false)
const showBackup = ref(false)
const sheet = ref<InstanceType<typeof Sheet>>()
const featureArea = ref<HTMLElement>()
const features = [
  { id: 'trackpad', label: 'Trackpad', icon: Touchpad },
  { id: 'gestures', label: 'Gestures', icon: Hand },
  { id: 'keyboard', label: 'Keyboard', icon: Keyboard },
  { id: 'display', label: 'Display', icon: Monitor },
  { id: 'deck', label: 'Deck', icon: LayoutGrid },
] as const
type Feature = (typeof features)[number]['id']
const feature = ref<Feature>(features.some((item) => item.id === settings.tab) ? (settings.tab as Feature) : 'trackpad')
const gestureFingers = ref<'3' | '4'>('3')
const fingers = computed(() => (gestureFingers.value === '3' ? 3 : 4))

async function selectFeature(id: Feature) {
  feature.value = id
  confirmForget.value = false
  confirmReset.value = false
  await nextTick()
  sheet.value?.resetScroll(featureArea.value)
}
function featureKey(event: KeyboardEvent, index: number) {
  if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return
  let next: number
  if (event.key === 'ArrowRight') next = (index + 1) % features.length
  else if (event.key === 'ArrowLeft') next = (index - 1 + features.length) % features.length
  else if (event.key === 'Home') next = 0
  else if (event.key === 'End') next = features.length - 1
  else return
  event.preventDefault()
  void selectFeature(features[next]!.id)
  const tabs = (event.currentTarget as HTMLElement).parentElement?.querySelectorAll<HTMLButtonElement>('[role="tab"]')
  tabs?.[next]?.focus()
}
const SLOTS: { slot: GestureSlot; label: string }[] = [
  { slot: 'up', label: 'Swipe up' },
  { slot: 'down', label: 'Swipe down' },
  { slot: 'left', label: 'Swipe left' },
  { slot: 'right', label: 'Swipe right' },
  { slot: 'tap', label: 'Tap' },
  { slot: 'pinchIn', label: 'Pinch together' },
  { slot: 'pinchOut', label: 'Spread apart' },
]
const gesture = ref<{ fingers: 3 | 4; slot: GestureSlot; label: string; draft: Action | null } | null>(null)
const gestureProblem = computed(() => (gesture.value?.draft ? actionProblem(gesture.value.draft) : ''))
function mapFor(count: 3 | 4): GestureMap {
  return count === 3 ? settings.threeFinger : settings.fourFinger
}
function editGesture(count: 3 | 4, slot: GestureSlot, label: string) {
  const current = mapFor(count)[slot]
  gesture.value = { fingers: count, slot, label, draft: current ? clone(current) : null }
}
function saveGesture() {
  const g = gesture.value
  if (!g || gestureProblem.value) return
  mapFor(g.fingers)[g.slot] = g.draft
  gesture.value = null
}
function forget() {
  disconnect(true)
  emit('close')
}
function reset() {
  resetSettings()
  confirmReset.value = false
  notify('Settings reset to defaults.')
}
const pct = (v: number) => `${Math.round(v * 100)}%`
const times = (v: number) => `${v.toFixed(1)}×`
</script>

<template>
  <Sheet ref="sheet" :title="t('editor.Settings')" full @close="emit('close')">
    <section class="card">
      <div class="flex items-center gap-2 pt-2.5">
        <div class="min-w-0 flex-1 truncate text-[16px] font-semibold" :title="state.hostName">{{ state.hostName || 'Mac' }}</div>
        <span
          class="flex shrink-0 items-center gap-1 rounded-full px-2.5 py-1 text-[12px] font-medium text-text"
          :class="secure ? 'bg-good/15' : 'bg-warn/15'"
        >
          <Lock v-if="secure" :size="12" class="text-good" /><LockOpen v-else :size="12" class="text-warn" />
          {{ secure ? t('editor.Encrypted') : t('editor.Not encrypted') }}
        </span>
      </div>
      <div class="pb-2.5 text-[13px] text-muted tabular-nums">
        CmdPalm {{ state.hostVersion }} · <span class="whitespace-nowrap">{{ connectionLabel }}</span>
      </div>
      <p v-if="!secure" class="pb-3 text-[13px] leading-snug text-muted">
        {{ t('editor.Others on this Wi-Fi could see what you type. On the Mac, open') }} <b>{{ t('editor.CmdPalm Settings → Phone Setup → Encrypted Connection') }}</b>.
      </p>
    </section>

    <div ref="featureArea">
      <div class="sticky top-0 z-10 -mx-1 mt-3 bg-surface px-1 py-2">
        <div class="grid grid-cols-5 rounded-2xl bg-surface-2 p-1" role="tablist" :aria-label="t('editor.Feature settings')">
          <button
            v-for="(item, index) in features"
            :id="`settings-tab-${item.id}`"
            :key="item.id"
            type="button"
            role="tab"
            :aria-selected="feature === item.id"
            aria-controls="settings-feature-panel"
            :tabindex="feature === item.id ? 0 : -1"
            class="flex min-h-13 min-w-0 flex-col items-center justify-center gap-1 rounded-xl px-0.5 py-2 text-[11px] font-medium transition-colors"
            :class="feature === item.id ? 'bg-surface text-text shadow-sm' : 'text-muted'"
            @click="selectFeature(item.id)"
            @keydown="featureKey($event, index)"
          >
            <component :is="item.icon" :size="18" :class="feature === item.id && 'text-accent'" aria-hidden="true" />
            {{ t('editor.' + item.label) }}
          </button>
        </div>
      </div>
      <p class="mb-3 mt-1 text-center text-[12px] text-muted">{{ t('editor.Changes save automatically on this device.') }}</p>
      <section id="settings-feature-panel" role="tabpanel" :aria-labelledby="`settings-tab-${feature}`">
        <template v-if="feature === 'trackpad'">
          <h3 class="section mt-0!">{{ t('editor.Point & click') }}</h3>
          <section class="card">
            <RangeRow v-model="settings.pointerSpeed" :label="t('editor.Pointer speed')" :min="0.2" :max="4" :step="0.05" :format="times" />
            <Toggle v-model="settings.tapToClick" :label="t('editor.Tap to click')" />
            <Toggle v-model="settings.twoFingerTapRightClick" :label="t('editor.Two-finger tap to right-click')" />
            <Toggle
              v-model="settings.clickButtons"
              :label="t('editor.Show click buttons')"
              :hint="t('editor.Click and Right-click buttons under the trackpad. Hold one and move another finger to drag.')"
            />
            <Toggle
              v-model="settings.showQuickActions"
              :label="t('editor.Quick Actions')"
              :hint="settings.showQuickActions
                ? t('editor.Tap a shortcut to edit it. The row hides while typing or when space is tight.')
                : t('editor.Show up to five shortcuts above the trackpad.')"
            />
            <QuickActionSettings v-if="settings.showQuickActions" />
          </section>
          <h3 class="section">{{ t('editor.Pointer & dragging') }}</h3>
          <section class="card">
            <RangeRow v-model="settings.pointerAcceleration" :label="t('editor.Acceleration')" :min="0" :max="1" :format="pct" />
            <Segmented
              v-model="settings.longPress"
              :label="t('editor.Touch and hold')"
              :options="[
                { value: 'drag', label: t('editor.Drag') },
                { value: 'rightClick', label: t('editor.Right-click') },
                { value: 'off', label: t('editor.Nothing') },
              ]"
            />
            <Toggle v-model="settings.tapAndDrag" :label="t('editor.Tap, then drag')" :hint="t('editor.Tap and quickly touch again to start a drag.')" />
            <Toggle v-model="settings.dragLock" :label="t('editor.Drag lock')" :hint="t('editor.Drags continue after lifting your finger until you tap.')" />
            <Toggle v-model="settings.showTouches" :label="t('editor.Show touches')" />
          </section>
          <h3 class="section">{{ t('editor.Scrolling') }}</h3>
          <section class="card">
            <RangeRow v-model="settings.scrollSpeed" :label="t('editor.Scroll speed')" :min="0.2" :max="4" :step="0.05" :format="times" />
            <Toggle v-model="settings.naturalScroll" :label="t('editor.Natural scrolling')" :hint="t('editor.Content moves with your fingers.')" />
            <Toggle v-model="settings.momentum" :label="t('editor.Momentum')" :hint="t('editor.Keep scrolling after a flick.')" />
            <Segmented
              v-model="settings.scrollStrip"
              :label="t('editor.Scroll strip')"
              :options="[
                { value: 'short', label: t('editor.Short') },
                { value: 'long', label: t('editor.Long') },
                { value: 'off', label: t('editor.Hide') },
              ]"
            />
          </section>
          <template v-if="settings.scrollStrip !== 'off'">
            <h3 class="section">{{ t('editor.Scroll strip options') }}</h3>
            <section class="card">
              <Segmented
                v-model="settings.scrollStripWidth"
                :label="t('editor.Width')"
                :options="[
                  { value: 'normal', label: t('editor.Normal') },
                  { value: 'wide', label: t('editor.Wide') },
                  { value: 'wider', label: t('editor.Extra wide') },
                ]"
              />
              <Segmented
                v-model="settings.scrollStripSide"
                :label="t('editor.Side')"
                :options="[
                  { value: 'right', label: t('editor.Right') },
                  { value: 'left', label: t('editor.Left') },
                ]"
              />
              <Toggle
                v-model="settings.scrollStripEdge"
                :label="t('editor.At the screen edge')"
                :hint="t('editor.Slide a finger along the side of the phone, or its case, to scroll without looking.')"
              />
              <Toggle
                v-if="settings.scrollStrip === 'short'"
                v-model="settings.scrollHold"
                :label="t('editor.Hold to keep scrolling')"
                :hint="t('editor.Drag the scroll strip’s handle to the top or bottom and hold it there.')"
              />
            </section>
          </template>
        </template>

        <template v-else-if="feature === 'gestures'">
          <h3 class="section">{{ t('editor.Two fingers') }}</h3>
          <section class="card">
            <Toggle
              v-model="settings.pinchToZoom"
              :label="t('editor.Pinch to zoom')"
              :hint="settings.pinchStyle === 'keys' ? t('editor.Sends ⌘+ and ⌘−.') : t('editor.Zooms photos, maps, PDFs and web pages smoothly.')"
            />
            <Toggle v-model="settings.rotateGesture" :label="t('editor.Rotate')" :hint="t('editor.Turn two fingers to rotate photos, maps and PDFs.')" />
            <Toggle
              v-model="settings.smartZoom"
              :label="t('editor.Smart zoom')"
              :hint="t('editor.Double-tap with two fingers to zoom in on a web page or PDF, and again to zoom back out. Right-clicks wait a moment longer.')"
            />
          </section>
          <template v-if="settings.pinchToZoom">
            <h3 class="section">{{ t('editor.Zoom method') }}</h3>
            <section class="card">
              <Segmented
                v-model="settings.pinchStyle"
                :label="t('editor.Pinching')"
                :options="[
                  { value: 'smooth', label: t('editor.Smooth zoom') },
                  { value: 'keys', label: t('editor.⌘+ and ⌘− keys') },
                ]"
              />
            </section>
          </template>
          <h3 class="section">{{ t('editor.Three & four fingers') }}</h3>
          <section class="card">
            <Toggle
              v-model="settings.threeFingerDrag"
              :label="t('editor.Three-finger drag')"
              :hint="t('editor.Move three fingers to drag windows and select text. This replaces three-finger swipes; four-finger gestures still work.')"
            />
          </section>
          <Segmented
            v-model="gestureFingers"
            :aria-label="t('editor.Customize gestures for')"
            :options="[
              { value: '3', label: t('editor.Three fingers') },
              { value: '4', label: t('editor.Four fingers') },
            ]"
            class="mt-3"
          />
          <p class="mb-3 text-[13px] text-muted">{{ t('editor.Tap an action to change it or turn it off.') }}</p>
          <p v-if="fingers === 3 && settings.threeFingerDrag" class="mb-3 text-[13px] leading-snug text-warn">
            {{ t('editor.Three-finger drag is on. Turn it off above to use three-finger swipe actions.') }}
          </p>
          <section class="card">
            <button
              v-for="s in SLOTS"
              :key="s.slot"
              type="button"
              class="flex min-h-13 w-full items-center gap-2 border-t border-line py-2 text-left first:border-t-0"
              @click="editGesture(fingers, s.slot, s.label)"
            >
              <span class="flex-1 text-[15px]">{{ t('editor.' + s.label) }}</span>
              <span class="max-w-[55%] text-right text-[13px] leading-snug text-muted">
                {{ describe(mapFor(fingers)[s.slot], labels, appNames) }}
              </span>
              <ChevronRight :size="16" class="shrink-0 text-muted" aria-hidden="true" />
            </button>
          </section>
        </template>

        <template v-else-if="feature === 'keyboard'">
          <h3 class="section">{{ t('editor.Keyboard layout') }}</h3>
          <section class="card">
            <Segmented
              v-model="settings.keyboard"
              :label="t('editor.Keyboard')"
              :options="[
                { value: 'auto', label: t('editor.Auto') },
                { value: 'mac', label: t('editor.Mac') },
                { value: 'custom', label: t('editor.Custom') },
                { value: 'phone', label: t('editor.Type') },
              ]"
            />
            <p class="pb-2 text-[13px] leading-snug text-muted">
              {{ t('editor.Auto uses the phone keyboard on small screens and the Mac layout where it fits. Create your own layouts in Keyboard → Custom.') }}
            </p>
            <Segmented
              v-model="settings.functionRow"
              :label="t('editor.Top row keys')"
              :options="[
                { value: 'media', label: t('editor.Media & brightness') },
                { value: 'function', label: t('editor.F1 – F12') },
              ]"
            />
            <Toggle
              v-model="settings.sidewaysKeyboard"
              :label="t('editor.Sideways keyboard')"
              :hint="t('editor.Fill an upright phone’s screen with the Mac keyboard turned on its side, even with rotation locked.')"
            />
            <Segmented
              v-if="settings.sidewaysKeyboard"
              v-model="settings.sidewaysTurn"
              :label="t('editor.Turn the phone')"
              :options="[
                { value: 'left', label: t('editor.To the left') },
                { value: 'right', label: t('editor.To the right') },
              ]"
            />
            <Toggle v-model="settings.keyRepeat" :label="t('editor.Key repeat')" :hint="t('editor.Holding a key repeats it, using the Mac’s repeat speed.')" />
          </section>
          <h3 class="section">{{ t('editor.Typing') }}</h3>
          <section class="card">
            <Toggle
              v-model="settings.simpleTyping"
              :label="t('editor.Simple typing layout')"
              :hint="t('editor.Hide modifier and arrow keys while typing with the phone keyboard to give the trackpad more room.')"
            />
            <Toggle
              v-model="settings.liveTyping"
              :label="t('editor.Live typing')"
              :hint="t('editor.Text appears on the Mac as you type, including autocorrect. Turn off to compose text before sending.')"
            />
          </section>
          <h3 class="section">{{ t('editor.Dictation setup') }}</h3>
          <section class="card py-3">
            <p class="text-[13px] leading-relaxed text-muted">
              {{ dictationHelp }}
            </p>
          </section>
          <h3 class="section">{{ t('editor.Text compatibility') }}</h3>
          <section class="card">
            <Segmented
              v-model="settings.textMode"
              :label="t('editor.Send text as')"
              :options="[
                { value: 'unicode', label: t('editor.Characters') },
                { value: 'keystrokes', label: t('editor.Key presses') },
                { value: 'paste', label: t('editor.Paste') },
              ]"
            />
            <p class="pb-3 text-[13px] leading-snug text-muted">
              {{ t('editor.Characters works almost everywhere. Use Key presses for games and remote desktops, or Paste for very long text.') }}
            </p>
          </section>
        </template>

        <template v-else-if="feature === 'display'">
          <p class="intro">{{ t('editor.Choose how to view your Mac screen. Start viewing and choose a monitor in the Display tab.') }}</p>
          <DisplayPreferences />
        </template>

        <template v-else-if="feature === 'deck'">
          <p class="intro">{{ t('editor.Make shortcut buttons comfortable to tap on this device.') }}</p>
          <section class="card">
            <RangeRow v-model="settings.deckButtonSize" :label="t('editor.Button size')" :min="DECK_SIZE.min" :max="DECK_SIZE.max" :step="0.1" :format="pct" />
            <p class="pb-3 text-[13px] leading-snug text-muted">
              {{ t('editor.Smaller buttons fit more on a page. Wider screens, like a phone turned sideways, show more columns.') }}
            </p>
            <Toggle
              v-if="state.features.activeApp"
              v-model="settings.deckFollowApp"
              :label="t('editor.Follow active app')"
              :hint="t('editor.Switch Deck to the page linked to the Mac app in front.')"
            />
          </section>
          <p class="mt-4 text-[13px] leading-relaxed text-muted">
            {{ t('editor.To add or arrange shortcuts and link pages to apps, open Deck and tap Edit. These preferences apply to this device.') }}
          </p>
        </template>
      </section>
    </div>
    <h3 class="section">{{ t('editor.This {device}', { device: t('editor.device.' + deviceModel()) }) }}</h3>
    <section class="card">
      <LanguagePicker />
      <div v-if="!display.standalone" class="border-b border-line py-3">
        <p class="text-[13px] leading-snug text-muted">{{ installHint() }}</p>
        <div v-if="display.installable || canFullscreen()" class="mt-2 flex flex-wrap gap-2">
          <button v-if="display.installable" type="button" class="pill" @click="install">
            <Download :size="15" />
            {{ t('editor.Install app') }}
          </button>
          <button v-if="canFullscreen()" type="button" class="pill" @click="toggleFullscreen">
            <Minimize v-if="display.fullscreen" :size="15" />
            <Maximize v-else :size="15" />
            {{ display.fullscreen ? t('editor.Exit full screen') : t('editor.Full screen') }}
          </button>
        </div>
      </div>
      <label class="block py-2">
        <span class="text-[15px]">{{ t('editor.Name') }}</span>
        <input
          v-model="settings.deviceName"
          :placeholder="t('editor.device.' + deviceModel())"
          maxlength="40"
          autocomplete="off"
          :aria-label="t('editor.Name shown on the Mac')"
          class="mt-2 h-11 w-full rounded-xl border border-line bg-surface-2 px-3 text-[16px] outline-none focus:border-accent"
        />
        <span class="mt-1 block text-[13px] text-muted">{{ t('editor.Shown on the Mac. Takes effect next time you connect.') }}</span>
      </label>
      <Segmented
        v-model="settings.theme"
        :label="t('editor.Appearance')"
        :options="[
          { value: 'system', label: t('editor.Automatic') },
          { value: 'dark', label: t('editor.Dark') },
          { value: 'light', label: t('editor.Light') },
        ]"
      />
      <template v-if="hapticsSupported">
        <Toggle
          v-model="settings.haptics"
          :label="t('editor.Haptic feedback')"
          :hint="switchOnly ? t('editor.iPhone plays haptics when you tap, not while you swipe or hold.') : undefined"
        />
        <Toggle
          v-if="settings.haptics"
          v-model="settings.keyHaptics"
          :label="t('editor.Key press haptics')"
          :hint="t('editor.Feel each key on the keyboards and the modifier keys.')"
        />
      </template>
      <Toggle
        v-model="settings.keepAwake"
        :label="t('editor.Keep screen on')"
        :hint="wakeLockSupported ? t('editor.While connected to the Mac.') : secure ? t('editor.Not available in this browser.') : t('editor.Needs the encrypted connection.')"
        :disabled="!wakeLockSupported"
      />
      <Toggle v-model="settings.rememberDevice" :label="t('editor.Remember this device')" :hint="t('editor.Turn off on shared devices. Applies on the next connection.')" />
    </section>

    <h3 class="section">{{ t('editor.Saved setup') }}</h3>
    <section class="flex flex-col gap-2">
      <button type="button" class="action" @click="showCopy = true">
        <Copy :size="18" />
        <span class="flex-1">{{ t('editor.Copy settings from another device') }}</span>
        <ChevronRight :size="16" />
      </button>
      <button type="button" class="action" @click="showBackup = true">
        <Download :size="18" />
        <span class="flex-1">{{ t('editor.Back up or restore this device') }}</span>
        <ChevronRight :size="16" />
      </button>
    </section>
    <h3 class="section">{{ t('editor.Reset & disconnect') }}</h3>
    <section class="flex flex-col gap-2">
      <button type="button" class="action" :aria-expanded="confirmReset" @click="((confirmReset = !confirmReset), (confirmForget = false))">
        <RotateCcw :size="18" />
        {{ t('editor.Reset settings on this device') }}
      </button>
      <div v-if="confirmReset" class="rounded-2xl border border-bad/30 bg-bad/5 p-4">
        <p class="text-[15px] font-semibold">{{ t('editor.Reset settings to defaults?') }}</p>
        <p class="mt-1 text-[13px] leading-relaxed text-muted">{{ t('editor.Your device name, custom keyboards, Deck and pairing are kept.') }}</p>
        <div class="mt-3 flex flex-wrap gap-2">
          <button type="button" class="pill bg-bad! text-white!" @click="reset">{{ t('editor.Reset to defaults') }}</button>
          <button type="button" class="pill" @click="confirmReset = false">{{ t('editor.Cancel') }}</button>
        </div>
      </div>
      <button type="button" class="action" @click="(disconnect(false), emit('close'))">
        <Unplug :size="18" />
        {{ t('editor.Disconnect') }}
      </button>
      <button
        type="button"
        class="action text-bad!"
        :aria-expanded="confirmForget"
        @click="((confirmForget = !confirmForget), (confirmReset = false))"
      >
        <LogOut :size="18" />
        {{ t('editor.Forget this Mac') }}
      </button>
      <div v-if="confirmForget" class="rounded-2xl border border-bad/30 bg-bad/5 p-4">
        <p class="text-[15px] font-semibold">{{ t('editor.Forget this Mac?') }}</p>
        <p class="mt-1 text-[13px] leading-relaxed text-muted">
          {{ t('editor.Disconnect and remove this device’s saved pairing. You’ll need to pair again to reconnect.') }}
        </p>
        <div class="mt-3 flex flex-wrap gap-2">
          <button type="button" class="pill bg-bad! text-white!" @click="forget">{{ t('editor.Forget and disconnect') }}</button>
          <button type="button" class="pill" @click="confirmForget = false">{{ t('editor.Cancel') }}</button>
        </div>
      </div>
    </section>
    <p class="py-6 text-center text-[12px] leading-relaxed text-muted">
      <a href="https://cmdpalm.app" target="_blank" rel="noopener" class="underline underline-offset-2">CmdPalm</a>
      {{ t('editor.is free and open source under the') }}
      <a href="https://github.com/rahatsagor/CmdPalm/blob/main/LICENSE" target="_blank" rel="noopener" class="underline underline-offset-2">
        {{ t('editor.GNU AGPL v3.') }}
      </a>
    </p>

    <CopySettingsSheet v-if="showCopy" @close="showCopy = false" />
    <BackupSheet v-if="showBackup" @close="showBackup = false" />
    <Sheet v-if="gesture" :title="t(gesture.fingers === 3 ? 'editor.Three-finger {gesture}' : 'editor.Four-finger {gesture}', { gesture: language === 'en' ? gesture.label.toLowerCase() : t('editor.' + gesture.label) })" @close="gesture = null">
      <template #actions>
        <button
          type="button"
          class="h-11 rounded-full bg-accent px-4 text-[14px] font-semibold text-accent-text disabled:opacity-40"
          :disabled="!!gestureProblem"
          @click="saveGesture"
        >
          {{ t('editor.Save') }}
        </button>
      </template>
      <Toggle
        :model-value="gesture.draft !== null"
        :label="t('editor.Enabled')"
        @update:model-value="(on) => gesture && (gesture.draft = on ? { kind: 'system', name: 'missionControl' } : null)"
      />
      <ActionEditor v-if="gesture.draft" v-model="gesture.draft" class="mt-2" />
      <p v-if="gestureProblem" class="mt-2 text-[13px] text-bad">{{ translateServerMessage(gestureProblem) }}</p>
    </Sheet>
  </Sheet>
</template>

<style scoped>
@reference '../style.css';
.intro {
  @apply mb-4 text-[13px] leading-relaxed text-muted;
}
.section {
  @apply mt-5 mb-2 px-1 text-[13px] font-medium text-muted;
}
.intro + .section {
  @apply mt-0;
}
.card {
  @apply rounded-2xl bg-surface-2 px-4;
}
.action {
  @apply flex min-h-13 w-full items-center gap-3 rounded-xl bg-surface-2 px-4 py-3 text-left text-[14px] font-medium;
}
.action > svg {
  @apply shrink-0;
}
.pill {
  @apply flex min-h-11 items-center justify-center gap-1.5 rounded-xl bg-surface-3 px-3.5 py-2 text-[14px] font-medium;
}
</style>
