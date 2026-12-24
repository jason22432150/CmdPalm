<script setup lang="ts">
import { t } from '@/lib/i18n'
import LanguagePicker from '@/components/LanguagePicker.vue'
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
import { actionProblem, describeLocalized } from '@/lib/actions'
import { disconnect, labels, notify, state } from '@/lib/connection'
import { deviceModel } from '@/lib/device'
import { canFullscreen, display, install, installHint, toggleFullscreen } from '@/lib/display'
import { hapticsSupported, switchOnly } from '@/lib/haptics'
import type { Action } from '@/lib/protocol'
import { lazy } from '@/lib/reload'
import { applyMacGesturePreset, DECK_SIZE, resetSettings, settings, type GestureMap, type GestureSlot } from '@/lib/settings'
import { clearTouchpadDebug } from '@/lib/touchpadDebug'
import { clone } from '@/lib/value'
import { wakeLockSupported } from '@/lib/wakeLock'
import { voiceSupported } from '@/lib/voice'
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
  if (state.status !== 'connected') return t('Reconnecting…')
  return state.latency === null ? t('Connected') : `${t('Connected')} · ${state.latency || '<1'} ms`
})
const dictationHelp = computed(() => {
  if (state.features.voice && voiceSupported()) {
    return 'Dictation is ready. Tap the microphone on the Trackpad or in the typing panel to dictate onto your Mac.'
  }
  if (!secure.value) {
    return state.features.voice
      ? 'Dictation needs an encrypted connection so this browser can use the microphone. On your Mac, open CmdPalm Settings → Phone Setup → Encrypted Connection.'
      : 'To dictate, open CmdPalm over an encrypted connection (Mac CmdPalm Settings → Phone Setup → Encrypted Connection) and turn on “Allow dictation from devices” in General.'
  }
  if (!state.features.voice) {
    return 'Dictation is turned off on this Mac. Turn on “Allow dictation from devices” and Speech Recognition in CmdPalm Settings → General.'
  }
  return 'This browser cannot access the microphone here. Trust CmdPalm’s certificate on this device or use a browser that supports microphone capture over HTTPS.'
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
function useMacGestures() {
  applyMacGesturePreset()
  gestureFingers.value = '4'
  notify('Mac gestures applied: three-finger drag, four-finger spaces and window overview.')
}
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
  <Sheet ref="sheet" :title="t('Settings')" full @close="emit('close')">
    <LanguagePicker />
    <section class="card">
      <div class="flex items-center gap-2 pt-2.5">
        <div class="min-w-0 flex-1 truncate text-[16px] font-semibold" :title="state.hostName">{{ state.hostName || 'Mac' }}</div>
        <span
          class="flex shrink-0 items-center gap-1 rounded-full px-2.5 py-1 text-[12px] font-medium text-text"
          :class="secure ? 'bg-good/15' : 'bg-warn/15'"
        >
          <Lock v-if="secure" :size="12" class="text-good" /><LockOpen v-else :size="12" class="text-warn" />
          {{ secure ? t('Encrypted') : t('Not encrypted') }}
        </span>
      </div>
      <div class="pb-2.5 text-[13px] text-muted tabular-nums">
        CmdPalm {{ state.hostVersion }} · <span class="whitespace-nowrap">{{ connectionLabel }}</span>
      </div>
      <p v-if="!secure" class="pb-3 text-[13px] leading-snug text-muted">
        {{ t('Others on this Wi-Fi could see what you type. To set up the encrypted connection, open CmdPalm’s settings on the Mac and choose') }} <b>{{ t('Phone Setup → Encrypted Connection') }}</b>{{ t('. Dictation and some phone features need it too.') }}
      </p>
    </section>

    <div ref="featureArea">
      <div class="sticky top-0 z-10 -mx-1 mt-3 bg-surface px-1 py-2">
        <div class="grid grid-cols-5 rounded-2xl bg-surface-2 p-1" role="tablist" :aria-label="t('Feature settings')">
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
            {{ t(item.label) }}
          </button>
        </div>
      </div>
      <p class="mb-3 mt-1 text-center text-[12px] text-muted">{{ t("Changes save automatically on this device.") }}</p>
      <section id="settings-feature-panel" role="tabpanel" :aria-labelledby="`settings-tab-${feature}`">
        <template v-if="feature === 'trackpad'">
          <h3 class="section mt-0!">{{ t("Layout") }}</h3>
          <section class="card">
            <Toggle
              v-model="settings.sidewaysTrackpad"
              :label="t('Sideways trackpad')"
              :hint="t('Rotate the trackpad 90° while the phone stays upright, even with screen rotation locked.')"
            />
            <Segmented
              v-if="settings.sidewaysTrackpad"
              v-model="settings.sidewaysTrackpadTurn"
              :label="t('Turn the phone')"
              :options="[
                { value: 'left', label: t('To the left') },
                { value: 'right', label: t('To the right') },
              ]"
            />
          </section>
          <h3 class="section">{{ t("Point & click") }}</h3>
          <section class="card">
            <RangeRow v-model="settings.pointerSpeed" :label="t('Pointer speed')" :min="0.2" :max="4" :step="0.05" :format="times" />
            <Toggle v-model="settings.tapToClick" :label="t('Tap to click')" />
            <Toggle v-model="settings.twoFingerTapRightClick" :label="t('Two-finger tap to right-click')" />
            <Toggle
              v-model="settings.clickButtons"
              :label="t('Show click buttons')"
              :hint="t('Click and Right-click buttons under the trackpad. Hold one and move another finger to drag.')"
            />
            <Toggle
              v-model="settings.showQuickActions"
              :label="t('Quick Actions')"
              :hint="settings.showQuickActions
                ? t('Tap a shortcut to edit it. The row hides while typing or when space is tight.')
                : t('Show up to five shortcuts above the trackpad.')"
            />
            <QuickActionSettings v-if="settings.showQuickActions" />
          </section>
          <h3 class="section">{{ t("Pointer & dragging") }}</h3>
          <section class="card">
            <RangeRow v-model="settings.pointerAcceleration" :label="t('Acceleration')" :min="0" :max="1" :format="pct" />
            <Segmented
              v-model="settings.longPress"
              :label="t('Touch and hold')"
              :options="[
                { value: 'drag', label: t('Drag') },
                { value: 'rightClick', label: t('Right-click') },
                { value: 'off', label: t('Nothing') },
              ]"
            />
            <Toggle v-model="settings.tapAndDrag" :label="t('Tap, then drag')" :hint="t('Tap and quickly touch again to start a drag.')" />
            <Toggle v-model="settings.dragLock" :label="t('Drag lock')" :hint="t('Drags continue after lifting your finger until you tap.')" />
            <Toggle v-model="settings.showTouches" :label="t('Show touches')" />
            <Toggle
              v-model="settings.touchpadDebug"
              :label="t('Touchpad debug mode')"
              :hint="t('Show finger trails and local event counters on the trackpad. Opt-in; raw coordinates stay on this phone until you export JSON.')"
            />
            <button
              v-if="settings.touchpadDebug"
              type="button"
              class="my-2 rounded-lg border border-line px-3 py-2 text-[13px]"
              @click="clearTouchpadDebug"
            >{{ t("Clear touchpad debug log") }}</button>
          </section>
          <h3 class="section">{{ t("Touch feedback") }}</h3>
          <section class="card">
            <Toggle
              v-model="settings.trackpadHaptics"
              :label="t('Trackpad haptic feedback')"
              :hint="t('Feel clicks, drag starts and gestures when your phone supports it. On iPhone, browser restrictions may limit feedback to actual taps.')"
              :disabled="!hapticsSupported || !settings.haptics"
            />
            <p v-if="!hapticsSupported" class="pb-3 text-[13px] text-muted">{{ t("This browser does not offer supported haptic feedback.") }}</p>
            <p v-else-if="!settings.haptics" class="pb-3 text-[13px] text-muted">{{ t("Enable Haptic feedback under This device first.") }}</p>
          </section>
          <h3 class="section">{{ t("Scrolling") }}</h3>
          <section class="card">
            <RangeRow v-model="settings.scrollSpeed" :label="t('Scroll speed')" :min="0.2" :max="4" :step="0.05" :format="times" />
            <Toggle v-model="settings.naturalScroll" :label="t('Natural scrolling')" :hint="t('Content moves with your fingers.')" />
            <Toggle v-model="settings.momentum" :label="t('Momentum')" :hint="t('Keep scrolling after a flick.')" />
            <Segmented
              v-model="settings.scrollStrip"
              :label="t('Scroll strip')"
              :options="[
                { value: 'short', label: t('Short') },
                { value: 'long', label: t('Long') },
                { value: 'off', label: t('Hide') },
              ]"
            />
          </section>
          <template v-if="settings.scrollStrip !== 'off'">
            <h3 class="section">{{ t("Scroll strip options") }}</h3>
            <section class="card">
              <Segmented
                v-model="settings.scrollStripWidth"
                :label="t('Width')"
                :options="[
                  { value: 'normal', label: t('Normal') },
                  { value: 'wide', label: t('Wide') },
                  { value: 'wider', label: t('Extra wide') },
                ]"
              />
              <Segmented
                v-model="settings.scrollStripSide"
                :label="t('Side')"
                :options="[
                  { value: 'right', label: t('Right') },
                  { value: 'left', label: t('Left') },
                ]"
              />
              <Toggle
                v-model="settings.scrollStripEdge"
                :label="t('At the screen edge')"
                :hint="t('Slide a finger along the side of the phone, or its case, to scroll without looking.')"
              />
              <Toggle
                v-if="settings.scrollStrip === 'short'"
                v-model="settings.scrollHold"
                :label="t('Hold to keep scrolling')"
                :hint="t('Drag the scroll strip’s handle to the top or bottom and hold it there.')"
              />
            </section>
          </template>
        </template>

        <template v-else-if="feature === 'gestures'">
          <h3 class="section">{{ t("Two fingers") }}</h3>
          <section class="card">
            <Toggle
              v-model="settings.pinchToZoom"
              :label="t('Pinch to zoom')"
              :hint="settings.pinchStyle === 'keys' ? t('Sends ⌘+ and ⌘−.') : t('Zooms photos, maps, PDFs and web pages smoothly.')"
            />
            <Toggle v-model="settings.rotateGesture" :label="t('Rotate')" :hint="t('Turn two fingers to rotate photos, maps and PDFs.')" />
            <Toggle
              v-model="settings.smartZoom"
              :label="t('Smart zoom')"
              :hint="t('Double-tap with two fingers to zoom in on a web page or PDF, and again to zoom back out. Right-clicks wait a moment longer.')"
            />
          </section>
          <template v-if="settings.pinchToZoom">
            <h3 class="section">{{ t("Zoom method") }}</h3>
            <section class="card">
              <Segmented
                v-model="settings.pinchStyle"
                :label="t('Pinching')"
                :options="[
                  { value: 'smooth', label: t('Smooth zoom') },
                  { value: 'keys', label: t('⌘+ and ⌘− keys') },
                ]"
              />
            </section>
          </template>
          <h3 class="section">{{ t("Three & four fingers") }}</h3>
          <section class="card">
            <Toggle
              v-model="settings.threeFingerDrag"
              :label="t('Three-finger drag')"
              :hint="t('Move three fingers to drag windows and select text. This replaces three-finger swipes; four-finger gestures still work.')"
            />
            <button
              type="button"
              class="mt-3 w-full rounded-xl border border-line px-3 py-3 text-left text-[14px] font-medium text-main active:bg-key-down"
              @click="useMacGestures"
            >
              {{ t("Use Mac gestures: three-finger drag + four-finger swipes") }}
            </button>
            <p class="mt-2 text-[12px] leading-snug text-muted">
              {{ t("Sets four-finger left/right to switch desktops, up to Mission Control and down to App Exposé. Other preferences stay unchanged.") }}
            </p>
          </section>
          <Segmented
            v-model="gestureFingers"
            :aria-label="t('Customize gestures for')"
            :options="[
              { value: '3', label: t('Three fingers') },
              { value: '4', label: t('Four fingers') },
            ]"
            class="mt-3"
          />
          <p class="mb-3 text-[13px] text-muted">{{ t("Tap an action to change it or turn it off.") }}</p>
          <p v-if="fingers === 3 && settings.threeFingerDrag" class="mb-3 text-[13px] leading-snug text-warn">
            {{ t("Three-finger drag is on. Turn it off above to use three-finger swipe actions.") }}
          </p>
          <section class="card">
            <button
              v-for="s in SLOTS"
              :key="s.slot"
              type="button"
              class="flex min-h-13 w-full items-center gap-2 border-t border-line py-2 text-left first:border-t-0"
              @click="editGesture(fingers, s.slot, `${fingers === 3 ? 'Three' : 'Four'}-finger ${s.label.toLowerCase()}`)"
            >
              <span class="flex-1 text-[15px]">{{ t(s.label) }}</span>
              <span class="max-w-[55%] text-right text-[13px] leading-snug text-muted">
                {{ describeLocalized(mapFor(fingers)[s.slot], labels, appNames) }}
              </span>
              <ChevronRight :size="16" class="shrink-0 text-muted" aria-hidden="true" />
            </button>
          </section>
        </template>

        <template v-else-if="feature === 'keyboard'">
          <h3 class="section">{{ t("Keyboard layout") }}</h3>
          <section class="card">
            <Segmented
              v-model="settings.keyboard"
              :label="t('Keyboard')"
              :options="[
                { value: 'auto', label: t('Auto') },
                { value: 'mac', label: 'Mac' },
                { value: 'custom', label: t('Custom') },
                { value: 'phone', label: t('Type') },
              ]"
            />
            <p class="pb-2 text-[13px] leading-snug text-muted">
              {{ t('Auto uses the phone keyboard on small screens and the Mac layout where it fits. Create your own layouts in Keyboard → Custom.') }}
            </p>
            <Segmented
              v-model="settings.functionRow"
              :label="t('Top row keys')"
              :options="[
                { value: 'media', label: t('Media & brightness') },
                { value: 'function', label: 'F1 – F12' },
              ]"
            />
            <Toggle
              v-model="settings.sidewaysKeyboard"
              :label="t('Sideways keyboard')"
              :hint="t('Fill an upright phone’s screen with the Mac keyboard turned on its side, even with rotation locked.')"
            />
            <Segmented
              v-if="settings.sidewaysKeyboard"
              v-model="settings.sidewaysTurn"
              :label="t('Turn the phone')"
              :options="[
                { value: 'left', label: t('To the left') },
                { value: 'right', label: t('To the right') },
              ]"
            />
            <Toggle v-model="settings.keyRepeat" :label="t('Key repeat')" :hint="t('Holding a key repeats it, using the Mac’s repeat speed.')" />
          </section>
          <h3 class="section">{{ t("Typing") }}</h3>
          <section class="card">
            <Toggle
              v-model="settings.simpleTyping"
              :label="t('Simple typing layout')"
              :hint="t('Hide modifier and arrow keys while typing with the phone keyboard to give the trackpad more room.')"
            />
            <Toggle
              v-model="settings.liveTyping"
              :label="t('Live typing')"
              :hint="t('Text appears on the Mac as you type, including autocorrect. Turn off to compose text before sending.')"
            />
          </section>
          <h3 class="section">{{ t("Dictation setup") }}</h3>
          <section class="card py-3">
            <p class="text-[13px] leading-relaxed text-muted">
              {{ t(dictationHelp) }}
            </p>
          </section>
          <h3 class="section">{{ t("Text compatibility") }}</h3>
          <section class="card">
            <Segmented
              v-model="settings.textMode"
              :label="t('Send text as')"
              :options="[
                { value: 'unicode', label: t('Characters') },
                { value: 'keystrokes', label: t('Key presses') },
                { value: 'paste', label: t('Paste') },
              ]"
            />
            <p class="pb-3 text-[13px] leading-snug text-muted">
              {{ t('Characters works almost everywhere. Use Key presses for games and remote desktops, or Paste for very long text.') }}
            </p>
          </section>
        </template>

        <template v-else-if="feature === 'display'">
          <p class="intro">{{ t('Choose how to view your Mac screen. Start viewing and choose a monitor in the Display tab.') }}</p>
          <DisplayPreferences />
        </template>

        <template v-else-if="feature === 'deck'">
          <p class="intro">{{ t("Make shortcut buttons comfortable to tap on this device.") }}</p>
          <section class="card">
            <RangeRow v-model="settings.deckButtonSize" :label="t('Button size')" :min="DECK_SIZE.min" :max="DECK_SIZE.max" :step="0.1" :format="pct" />
            <p class="pb-3 text-[13px] leading-snug text-muted">
              {{ t("Smaller buttons fit more on a page. Wider screens, like a phone turned sideways, show more columns.") }}
            </p>
            <Toggle
              v-if="state.features.activeApp"
              v-model="settings.deckFollowApp"
              :label="t('Follow active app')"
              :hint="t('Switch Deck to the page linked to the Mac app in front.')"
            />
          </section>
          <p class="mt-4 text-[13px] leading-relaxed text-muted">
            {{ t('To add or arrange shortcuts and link pages to apps, open Deck and tap Edit. These preferences apply to this device.') }}
          </p>
        </template>
      </section>
    </div>
    <h3 class="section">{{ t('This {device}', { device: deviceModel() }) }}</h3>
    <section class="card">
      <div v-if="!display.standalone" class="border-b border-line py-3">
        <p class="text-[13px] leading-snug text-muted">{{ installHint() }}</p>
        <div v-if="display.installable || canFullscreen()" class="mt-2 flex flex-wrap gap-2">
          <button v-if="display.installable" type="button" class="pill" @click="install">
            <Download :size="15" />
            {{ t("Install app") }}
          </button>
          <button v-if="canFullscreen()" type="button" class="pill" @click="toggleFullscreen">
            <Minimize v-if="display.fullscreen" :size="15" />
            <Maximize v-else :size="15" />
            {{ display.fullscreen ? t('Exit full screen') : t('Full screen') }}
          </button>
        </div>
      </div>
      <label class="block py-2">
        <span class="text-[15px]">{{ t("Name") }}</span>
        <input
          v-model="settings.deviceName"
          :placeholder="deviceModel()"
          maxlength="40"
          autocomplete="off"
          :aria-label="t('Name shown on the Mac')"
          class="mt-2 h-11 w-full rounded-xl border border-line bg-surface-2 px-3 text-[16px] outline-none focus:border-accent"
        />
        <span class="mt-1 block text-[13px] text-muted">{{ t("Shown on the Mac. Takes effect next time you connect.") }}</span>
      </label>
      <Segmented
        v-model="settings.theme"
        :label="t('Appearance')"
        :options="[
          { value: 'system', label: t('Automatic') },
          { value: 'dark', label: t('Dark') },
          { value: 'light', label: t('Light') },
        ]"
      />
      <template v-if="hapticsSupported">
        <Toggle
          v-model="settings.haptics"
          :label="t('Haptic feedback')"
          :hint="switchOnly ? t('iPhone plays haptics when you tap, not while you swipe or hold.') : undefined"
        />
        <Toggle
          v-if="settings.haptics"
          v-model="settings.keyHaptics"
          :label="t('Key press haptics')"
          :hint="t('Feel each key on the keyboards and the modifier keys.')"
        />
      </template>
      <Toggle
        v-model="settings.keepAwake"
        :label="t('Keep screen on')"
        :hint="wakeLockSupported ? t('While connected to the Mac.') : secure ? t('Not available in this browser.') : t('Needs the encrypted connection.')"
        :disabled="!wakeLockSupported"
      />
      <Toggle v-model="settings.rememberDevice" :label="t('Remember this device')" :hint="t('Turn off on shared devices. Applies on the next connection.')" />
    </section>

    <h3 class="section">{{ t("Saved setup") }}</h3>
    <section class="flex flex-col gap-2">
      <button type="button" class="action" @click="showCopy = true">
        <Copy :size="18" />
        <span class="flex-1">{{ t("Copy settings from another device") }}</span>
        <ChevronRight :size="16" />
      </button>
      <button type="button" class="action" @click="showBackup = true">
        <Download :size="18" />
        <span class="flex-1">{{ t("Back up or restore this device") }}</span>
        <ChevronRight :size="16" />
      </button>
    </section>
    <h3 class="section">{{ t("Reset & disconnect") }}</h3>
    <section class="flex flex-col gap-2">
      <button type="button" class="action" :aria-expanded="confirmReset" @click="((confirmReset = !confirmReset), (confirmForget = false))">
        <RotateCcw :size="18" />
        {{ t("Reset settings on this device") }}
      </button>
      <div v-if="confirmReset" class="rounded-2xl border border-bad/30 bg-bad/5 p-4">
        <p class="text-[15px] font-semibold">{{ t("Reset settings to defaults?") }}</p>
        <p class="mt-1 text-[13px] leading-relaxed text-muted">{{ t("Your device name, custom keyboards, Deck and pairing are kept.") }}</p>
        <div class="mt-3 flex flex-wrap gap-2">
          <button type="button" class="pill bg-bad! text-white!" @click="reset">{{ t("Reset to defaults") }}</button>
          <button type="button" class="pill" @click="confirmReset = false">{{ t("Cancel") }}</button>
        </div>
      </div>
      <button type="button" class="action" @click="(disconnect(false), emit('close'))">
        <Unplug :size="18" />
        {{ t("Disconnect") }}
      </button>
      <button
        type="button"
        class="action text-bad!"
        :aria-expanded="confirmForget"
        @click="((confirmForget = !confirmForget), (confirmReset = false))"
      >
        <LogOut :size="18" />
        {{ t("Forget this Mac") }}
      </button>
      <div v-if="confirmForget" class="rounded-2xl border border-bad/30 bg-bad/5 p-4">
        <p class="text-[15px] font-semibold">{{ t("Forget this Mac?") }}</p>
        <p class="mt-1 text-[13px] leading-relaxed text-muted">
          {{ t("Disconnect and remove this device’s saved pairing. You’ll need to pair again to reconnect.") }}
        </p>
        <div class="mt-3 flex flex-wrap gap-2">
          <button type="button" class="pill bg-bad! text-white!" @click="forget">{{ t("Forget and disconnect") }}</button>
          <button type="button" class="pill" @click="confirmForget = false">{{ t("Cancel") }}</button>
        </div>
      </div>
    </section>
    <p class="py-6 text-center text-[12px] leading-relaxed text-muted">
      <a href="https://cmdpalm.app" target="_blank" rel="noopener" class="underline underline-offset-2">CmdPalm</a>
      {{ t('is free and open source under the') }}
      <a href="https://github.com/rahatsagor/CmdPalm/blob/main/LICENSE" target="_blank" rel="noopener" class="underline underline-offset-2">
        GNU AGPL v3.
      </a>
    </p>

    <CopySettingsSheet v-if="showCopy" @close="showCopy = false" />
    <BackupSheet v-if="showBackup" @close="showBackup = false" />
    <Sheet v-if="gesture" :title="t(gesture.label)" @close="gesture = null">
      <template #actions>
        <button
          type="button"
          class="h-11 rounded-full bg-accent px-4 text-[14px] font-semibold text-accent-text disabled:opacity-40"
          :disabled="!!gestureProblem"
          @click="saveGesture"
        >
          {{ t("Save") }}
        </button>
      </template>
      <Toggle
        :model-value="gesture.draft !== null"
        :label="t('Enabled')"
        @update:model-value="(on) => gesture && (gesture.draft = on ? { kind: 'system', name: 'missionControl' } : null)"
      />
      <ActionEditor v-if="gesture.draft" v-model="gesture.draft" class="mt-2" />
      <p v-if="gestureProblem" class="mt-2 text-[13px] text-bad">{{ t(gestureProblem) }}</p>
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
