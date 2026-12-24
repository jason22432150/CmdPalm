<script setup lang="ts">
import { computed, onActivated, onBeforeUnmount, onDeactivated, onMounted, ref, shallowReactive, watch } from 'vue'
import { pointer, runAction } from '@/lib/connection'
import { GestureRecognizer, type Direction, type GestureHandler } from '@/lib/gestures'
import { haptic, holdPointer } from '@/lib/haptics'
import { onPageHidden } from '@/lib/heldPointers'
import { beginPointerGesture, buttonDown, buttonUp, click, tap } from '@/lib/input'
import { Key } from '@/lib/keys'
import { activeTrackpad, layout } from '@/lib/layout'
import { PointerGain } from '@/lib/pointerGain'
import { recordGestureMove, recordPointer, recordTouchpadReset } from '@/lib/touchpadDebug'
import { GestureKind, Mod, ScrollPhase } from '@/lib/protocol'
import { settings, type GestureMap } from '@/lib/settings'
import HapticSwitch from './HapticSwitch.vue'

/** `edge`: the scroll strip's side of the trackpad is at the screen edge. */
// Rotation is opt-in: only the dedicated Trackpad page passes sideways=true.
const props = withDefaults(defineProps<{ edge?: boolean; sideways?: boolean }>(), { edge: true, sideways: false })

const surface = ref<HTMLElement>()

// Reaching the edge, the trackpad covers the views' side padding there.
// Landscape phones keep the tab rail on the left.
const reach = computed(() => {
  const side = settings.scrollStripSide
  if (!props.edge || settings.scrollStrip === 'off' || !settings.scrollStripEdge || (layout.compact && side === 'left')) return {}
  const name = side === 'left' ? 'Left' : 'Right'
  return { [`margin${name}`]: '-0.5rem', [`borderTop${name}Radius`]: '0px', [`borderBottom${name}Radius`]: '0px' }
})
type Point = { x: number; y: number }
const touches = new Map<number, Point>()
const dots = shallowReactive(new Map<number, Point>())
let dotFrame: number | undefined
const dragging = ref(false)
const debugTrail = ref<{ x: number; y: number }[]>([])
let debugPrimary: number | null = null
let activeMovePointer: number | null = null
let lastTrailFrame = 0
const MAX_TRAIL_POINTS = 96

const acceleration = new PointerGain()
const gain = (dx: number, dy: number, dt: number) =>
  acceleration.gain(dx, dy, dt, { speed: settings.pointerSpeed, acceleration: settings.pointerAcceleration })

const feedback = (kind: Parameters<typeof haptic>[0]) => {
  if (settings.trackpadHaptics) haptic(kind)
}

const scrollScale = () => settings.scrollSpeed * 1.6
// Natural scrolling: content follows the fingers.
const scrollSign = () => (settings.naturalScroll ? 1 : -1)

function runGesture(map: GestureMap, slot: keyof GestureMap) {
  const action = map[slot]
  if (!action) return
  void runAction(action).then((result) => {
    if (!result.ok && result.message) feedback('error')
  })
}

const handler: GestureHandler = {
  touch: () => {
    acceleration.reset()
    pointer.touch()
  },
  begin: () => beginPointerGesture(),
  move: (dx, dy, dt) => {
    const g = gain(dx, dy, dt)
    recordGestureMove(activeMovePointer, dx, dy, dt, g)
    pointer.move(dx * g, dy * g)
  },
  scroll: (phase, dx, dy) => {
    if (phase === ScrollPhase.Began) feedback('select')
    const k = scrollScale() * scrollSign()
    pointer.scroll(phase, dx * k, dy * k)
  },
  fling: (vx, vy) => {
    const k = scrollScale() * scrollSign()
    pointer.fling(vx * k, vy * k)
  },
  click: (button) => click(button),
  buttonDown: (button) => {
    buttonDown(button)
    dragging.value = true
    feedback('medium')
  },
  buttonUp: (button) => {
    buttonUp(button)
    dragging.value = false
  },
  swipe: (fingers: number, direction: Direction) => runGesture(fingers >= 4 ? settings.fourFinger : settings.threeFinger, direction),
  multiTap: (fingers) => runGesture(fingers >= 4 ? settings.fourFinger : settings.threeFinger, 'tap'),
  multiPinch: (fingers, inward) => runGesture(fingers >= 4 ? settings.fourFinger : settings.threeFinger, inward ? 'pinchIn' : 'pinchOut'),
  pinch: (direction) => tap(direction > 0 ? Key.Equal : Key.Minus, Mod.Command),
  zoom: (phase, delta) => pointer.gesture(GestureKind.Zoom, phase, delta),
  rotate: (phase, degrees) => pointer.gesture(GestureKind.Rotate, phase, degrees),
  smartZoom: () => pointer.gesture(GestureKind.SmartZoom, ScrollPhase.None, 0),
  feedback: (kind) => feedback(kind),
}

const options = computed(() => ({
  tapToClick: settings.tapToClick,
  twoFingerTap: settings.twoFingerTapRightClick,
  longPress: settings.longPress,
  tapAndDrag: settings.tapAndDrag,
  dragLock: settings.dragLock,
  pinch: settings.pinchToZoom,
  zoomKeys: settings.pinchStyle === 'keys',
  rotate: settings.rotateGesture,
  smartZoom: settings.smartZoom,
  threeFingerDrag: settings.threeFingerDrag,
  momentum: settings.momentum,
}))

const recognizer = new GestureRecognizer(handler, options.value)
watch(options, (value) => (recognizer.options = value))
watch(() => props.sideways ? settings.sidewaysTrackpadTurn : null, resetSurface)
function resetSurface() {
  recordTouchpadReset('deactivated or page hidden')
  debugTrail.value = []
  debugPrimary = null
  recognizer.reset()
  dragging.value = false
  touches.clear()
  dots.clear()
  if (dotFrame !== undefined) cancelAnimationFrame(dotFrame)
  dotFrame = undefined
}
function activate() {
  if (surface.value?.isConnected) activeTrackpad.value = surface.value
}
// A finger down when the tab changes, control pauses, or the page hides never
// reports lifting; without this it would count as a second finger on return,
// turning pointing into scrolling, or leave drag lock visually stuck.
function deactivate() {
  if (activeTrackpad.value === surface.value) activeTrackpad.value = undefined
  resetSurface()
}
onMounted(activate)
onActivated(activate)
onBeforeUnmount(deactivate)
onDeactivated(deactivate)
onPageHidden(resetSurface)

// Keep samples in screen coordinates; transform only when drawing or tracing.
function surfacePoint(x: number, y: number, rect: DOMRect) {
  if (props.sideways) {
    return settings.sidewaysTrackpadTurn === 'left'
      ? { x: y - rect.top, y: rect.right - x }
      : { x: rect.bottom - y, y: x - rect.left }
  }
  return { x: x - rect.left, y: y - rect.top }
}

// Gesture recognition needs every sample. Touch feedback only needs the last
// position of each finger and one set of bounds for the entire paint.
function scheduleDots() {
  if (!settings.showTouches || dotFrame !== undefined) return
  dotFrame = requestAnimationFrame(() => {
    dotFrame = undefined
    if (!surface.value || !touches.size || !settings.showTouches) return
    const rect = surface.value.getBoundingClientRect()
    for (const [id, point] of touches) dots.set(id, surfacePoint(point.x, point.y, rect))
  })
}

function debugPosition(event: PointerEvent) {
  const p = surfacePoint(event.clientX, event.clientY, surface.value!.getBoundingClientRect())
  const transform = surface.value ? getComputedStyle(surface.value).transform : 'none'
  return { ...p, transform }
}

function gesturePoint(event: PointerEvent) {
  if (!props.sideways) return { x: event.clientX, y: event.clientY }
  return settings.sidewaysTrackpadTurn === 'left'
    ? { x: event.clientY, y: -event.clientX }
    : { x: -event.clientY, y: event.clientX }
}

function onDown(event: PointerEvent) {
  if (event.pointerType === 'mouse' && event.button !== 0) return
  holdPointer(event)
  surface.value?.setPointerCapture(event.pointerId)
  touches.set(event.pointerId, { x: event.clientX, y: event.clientY })
  scheduleDots()
  if (settings.touchpadDebug) {
    const pos = debugPosition(event)
    recordPointer('pointerdown', event, pos.x, pos.y, touches.size, false, pos.transform)
    if (debugPrimary === null) {
      debugPrimary = event.pointerId
      debugTrail.value = [{ x: pos.x, y: pos.y }]
    }
  }
  const pGesture = gesturePoint(event)
  recognizer.down(event.pointerId, pGesture.x, pGesture.y, event.timeStamp)
}

function onMove(event: PointerEvent) {
  const point = touches.get(event.pointerId)
  if (!point) return
  point.x = event.clientX
  point.y = event.clientY
  scheduleDots()
  const events = typeof event.getCoalescedEvents === 'function' ? event.getCoalescedEvents() : []
  for (const e of events.length ? events : [event]) {
    if (settings.touchpadDebug) {
      const pos = debugPosition(e)
      recordPointer('pointermove', e, pos.x, pos.y, touches.size, events.length > 0, pos.transform)
      if (debugPrimary === event.pointerId && e.timeStamp - lastTrailFrame >= 16) {
        lastTrailFrame = e.timeStamp
        debugTrail.value = [...debugTrail.value.slice(-(MAX_TRAIL_POINTS - 1)), { x: pos.x, y: pos.y }]
      }
    }
    activeMovePointer = event.pointerId
    const pGesture = gesturePoint(e)
    recognizer.move(event.pointerId, pGesture.x, pGesture.y, e.timeStamp)
    activeMovePointer = null
  }
}

function onUp(event: PointerEvent) {
  if (!touches.delete(event.pointerId)) return
  if (settings.touchpadDebug) {
    const pos = debugPosition(event)
    recordPointer('pointerup', event, pos.x, pos.y, touches.size, false, pos.transform)
    if (debugPrimary === event.pointerId) debugPrimary = null
  }
  dots.delete(event.pointerId)
  recognizer.up(event.pointerId, event.timeStamp)
}

function onCancel(event: PointerEvent) {
  if (!touches.delete(event.pointerId)) return
  if (settings.touchpadDebug) {
    const pos = debugPosition(event)
    recordPointer(event.type === 'lostpointercapture' ? 'lostpointercapture' : 'pointercancel', event, pos.x, pos.y, touches.size, false, pos.transform)
    if (debugPrimary === event.pointerId) debugPrimary = null
  }
  dots.delete(event.pointerId)
  recognizer.cancel(event.pointerId)
}
</script>

<template>
  <!-- A label, so a tap on it can play a haptic on iPhone (see HapticSwitch). -->
  <label
    ref="surface"
    class="trackpad relative block h-full w-full touch-none overflow-hidden rounded-[22px] bg-pad"
    :class="dragging && 'ring-2 ring-accent/60'"
    :style="reach"
    role="application"
    :aria-label="`Trackpad. Move one finger to move the pointer, two fingers to scroll.${settings.tapToClick ? ' Tap to click.' : ''}${settings.twoFingerTapRightClick ? ' Two-finger tap to right-click.' : ''}`"
    @pointerdown="onDown"
    @pointermove="onMove"
    @pointerup="onUp"
    @pointercancel="onCancel"
    @lostpointercapture="onCancel"
    @contextmenu.prevent
  >
    <div class="grain pointer-events-none absolute inset-0" />
    <template v-if="settings.showTouches">
      <span
        v-for="[id, t] in dots"
        :key="id"
        class="touch-dot pointer-events-none absolute top-0 left-0 size-14 -translate-x-1/2 -translate-y-1/2 rounded-full"
        :style="{ transform: `translate3d(${t.x}px, ${t.y}px, 0)` }"
      />
    </template>
    <svg
      v-if="settings.touchpadDebug && debugTrail.length"
      class="pointer-events-none absolute inset-0 h-full w-full"
      :viewBox="`0 0 ${surface?.clientWidth || 1} ${surface?.clientHeight || 1}`"
      preserveAspectRatio="none"
      aria-hidden="true"
    >
      <polyline
        :points="debugTrail.map((p) => `${p.x},${p.y}`).join(' ')"
        fill="none"
        stroke="#45d8ff"
        stroke-width="2.5"
        stroke-linecap="round"
        stroke-linejoin="round"
        vector-effect="non-scaling-stroke"
      />
    </svg>
    <slot />
    <HapticSwitch />
  </label>
</template>

<style scoped>
.trackpad {
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.04),
    inset 0 0 0 1px var(--line);
}
.grain {
  background-image: radial-gradient(rgb(255 255 255 / 0.035) 1px, transparent 1px);
  background-size: 18px 18px;
  mask-image: radial-gradient(ellipse at center, black 40%, transparent 85%);
}
:root[data-theme='light'] .grain {
  background-image: radial-gradient(rgb(0 0 0 / 0.05) 1px, transparent 1px);
}
.touch-dot {
  /* Moved on every finger movement: a transform skips layout and repaint. */
  will-change: transform;
  background: radial-gradient(circle, rgb(255 255 255 / 0.18), rgb(255 255 255 / 0.04) 60%, transparent 70%);
}
:root[data-theme='light'] .touch-dot {
  background: radial-gradient(circle, rgb(0 0 0 / 0.12), rgb(0 0 0 / 0.03) 60%, transparent 70%);
}
</style>
