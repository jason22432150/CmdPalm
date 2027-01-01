// Deck editing helpers. Limits mirror core/src/deck.rs so the editor can
// explain a problem before the Mac rejects the save.

import { reactive, watch } from 'vue'
import { t } from './i18n'
import { notify, onMessage, send, state } from './connection'
import { ACTION_LIMITS } from './actions'
import { Key } from './keys'
import { clone, equalJson } from './value'
import { Mod, type Action, type Deck, type DeckPage, type Tile } from './protocol'

export { actionProblem } from './actions'
export { clone }

export const LIMITS = { pages: 24, tiles: 64, label: 80, ...ACTION_LIMITS,
  // The whole deck as compact JSON; matches the Mac's MAX_DECK_BYTES.
  bytes: 1024 * 1024 - 4 * 1024 }

export function newId(prefix = 't'): string {
  const bytes = crypto.getRandomValues(new Uint8Array(6))
  return `${prefix}-${Array.from(bytes, (b) => b.toString(36).padStart(2, '0')).join('').slice(0, 10)}`
}

const encoder = new TextEncoder()

/** The last deck the Mac accepted, restored if a save is rejected. A copy,
 * because editing (dragging tiles) changes the shown deck in place. */
let confirmed: Deck | null = state.deck ? clone(state.deck) : null
export const deckHistory = reactive({ saving: false, undo: 0, redo: 0 })
interface Edit { before: Deck; after: Deck; bytes: number }
const undo: Edit[] = []
const redo: Edit[] = []
let historyEpoch = 0
let nextSaveId = 0
let pending: {
  id: number
  next: Deck
  before: Deck
  bytes: number
  record: boolean
  resolve: (saved: boolean) => void
  timer: ReturnType<typeof setTimeout>
} | null = null

function counts() {
  deckHistory.undo = undo.length
  deckHistory.redo = redo.length
}

function clearHistory() {
  undo.length = redo.length = 0
  historyEpoch++
  counts()
}

const same = (a: Deck | null, b: Deck) => equalJson(a, b)

function finishSave(ok: boolean, message?: string) {
  const saving = pending
  if (!saving) return
  pending = null
  clearTimeout(saving.timer)
  deckHistory.saving = false
  if (!ok) {
    if (confirmed && !same(confirmed, saving.before)) clearHistory()
    if (confirmed) state.deck = clone(confirmed)
    if (message) notify(message, 'warning', 'deck')
  } else if (saving.record && confirmed && same(confirmed, saving.next) && !same(saving.before, saving.next)) {
    // Confirmed snapshots are immutable. Share them across consecutive edits
    // and budget history without serializing all the old snippets again.
    undo.push({ before: saving.before, after: confirmed, bytes: sizeOf(saving.before) + saving.bytes })
    redo.length = 0
    let bytes = undo.reduce((total, edit) => total + edit.bytes, 0)
    while (undo.length > 20 || (undo.length > 1 && bytes > 1024 * 1024)) bytes -= undo.shift()!.bytes
    counts()
  }
  saving.resolve(ok)
}

onMessage((message) => {
  if (message.t === 'welcome') {
    finishSave(false)
    confirmed = clone(message.deck)
    clearHistory()
  } else if (message.t === 'deck') {
    const ours = pending && same(pending.next, message.deck)
    if (!ours) clearHistory()
    confirmed = clone(message.deck)
    // Older Macs acknowledge a save by echoing the saved deck.
    if (ours && message.revision === undefined) finishSave(true)
  } else if (message.t === 'deckSaved' && message.id === pending?.id) {
    finishSave(message.ok, message.message)
  } else if (message.t === 'notice' && message.code === 'deck') {
    if (confirmed) state.deck = clone(confirmed)
    finishSave(false)
  }
})

watch(() => state.status, (status) => {
  if (status !== 'connected') finishSave(false, 'Lost the connection. Your edit is still here; reconnect and save again.')
}, { flush: 'sync' })

const overKb = (bytes: number) => Math.max(1, Math.ceil((bytes - LIMITS.bytes) / 1000))
const sizeOf = (deck: Deck) => encoder.encode(JSON.stringify(deck)).length

/** Resolve only after the Mac accepted the change, keeping drafts on failure. */
export function saveDeck(deck: Deck, record = true): Promise<boolean> {
  if (pending) {
    notify('Wait for the current Deck change to finish.', 'info', 'deck')
    return Promise.resolve(false)
  }
  const json = JSON.stringify(deck)
  const bytes = encoder.encode(json).length
  if (bytes > LIMITS.bytes) {
    // A deck saved before the limit existed can't be saved while it is over
    // it. Let it shrink on the phone until it fits, then save it once.
    if (confirmed && sizeOf(confirmed) > LIMITS.bytes && bytes < sizeOf(state.deck ?? confirmed)) {
      if (state.deck && same(state.deck, confirmed)) clearHistory()
      state.deck = clone(deck)
      notify(`Not saved yet. Remove about ${overKb(bytes)} KB more and the deck saves.`, 'info', 'deck')
      return Promise.resolve(true)
    }
    notify(`This deck is too large to save: it’s ${overKb(bytes)} KB over the limit. Remove some buttons, or shorten long text and sequences.`, 'warning', 'deck')
    return Promise.resolve(false)
  }
  return new Promise((resolve) => {
    const id = ++nextSaveId
    const next = JSON.parse(json) as Deck
    pending = {
      id, next, before: confirmed ?? next, bytes, record, resolve,
      timer: setTimeout(() => finishSave(false, 'The Mac hasn’t confirmed this change. Your edit is still here; try saving again.'), 8000),
    }
    deckHistory.saving = true
    if (!send({ t: 'deckSave', deck: next, id, ...(state.deckRevision !== undefined ? { revision: state.deckRevision } : {}) })) {
      finishSave(false, 'Not connected to the Mac, so the deck wasn’t changed.')
    }
  })
}

export async function undoDeck(): Promise<boolean> {
  const edit = undo.at(-1)
  if (!edit || deckHistory.saving) return false
  const epoch = historyEpoch
  if (!(await saveDeck(edit.before, false))) return false
  if (epoch === historyEpoch) { undo.pop(); redo.push(edit); counts() }
  return true
}

export async function redoDeck(): Promise<boolean> {
  const edit = redo.at(-1)
  if (!edit || deckHistory.saving) return false
  const epoch = historyEpoch
  if (!(await saveDeck(edit.after, false))) return false
  if (epoch === historyEpoch) { redo.pop(); undo.push(edit); counts() }
  return true
}

export function newPage(name: string, columns = 4): DeckPage {
  return { id: newId('p'), name, columns, tiles: [] }
}

/** App-generated placeholder name; the ID binds the exact ordinal so an
 * arbitrary Page N chosen by a person is never mistaken for a default. */
export function newDefaultPage(number: number): DeckPage {
  return { ...newPage(`Page ${number}`), id: newId(`p-default-${number}`) }
}

export function newTile(action: Action, label = ''): Tile {
  return { id: newId(), label, action }
}

const KEYNOTE_APP_ID = 'com.apple.Keynote'
const LEGACY_KEYNOTE_APP_ID = 'com.apple.iWork.Keynote'

/** Keep existing page links working across the two Keynote releases. */
export function pageForApp(pages: DeckPage[], appId: string): DeckPage | undefined {
  const exact = pages.find((page) => page.appId === appId)
  if (exact) return exact
  if (appId === KEYNOTE_APP_ID) return pages.find((page) => page.appId === LEGACY_KEYNOTE_APP_ID)
  if (appId === LEGACY_KEYNOTE_APP_ID) return pages.find((page) => page.appId === KEYNOTE_APP_ID)
}

type StarterPage = { name: string; appId: string; tiles: Omit<Tile, 'id'>[] }

export const STARTER_PAGES: StarterPage[] = [
  {
    name: 'Keynote',
    appId: KEYNOTE_APP_ID,
    tiles: [
      { label: 'Previous slide', icon: { kind: 'symbol', name: 'arrow-left' }, action: { kind: 'keys', code: Key.Left, mods: 0 } },
      { label: 'Next slide', icon: { kind: 'symbol', name: 'arrow-right' }, action: { kind: 'keys', code: Key.Right, mods: 0 } },
      { label: 'Black screen', icon: { kind: 'symbol', name: 'monitor' }, action: { kind: 'keys', code: Key.B, mods: 0, char: 'b' } },
    ],
  },
  {
    name: 'VS Code',
    appId: 'com.microsoft.VSCode',
    tiles: [
      { label: 'Go to File', icon: { kind: 'symbol', name: 'file-text' }, action: { kind: 'keys', code: Key.P, mods: Mod.Command, char: 'p' } },
      { label: 'Find in Files', icon: { kind: 'symbol', name: 'search' }, action: { kind: 'keys', code: Key.F, mods: Mod.Command | Mod.Shift, char: 'f' } },
      { label: 'Terminal', icon: { kind: 'symbol', name: 'terminal' }, action: { kind: 'keys', code: Key.Grave, mods: Mod.Control } },
    ],
  },
]

const defaultTileLabels: Record<string,string> = {
  'mission-control': 'Mission Control', 'app-expose': 'App Windows', desktop: 'Desktop', spotlight: 'Spotlight',
  'space-left': 'Space Left', 'space-right': 'Space Right', screenshot: 'Screenshot', lock: 'Lock',
  previous: 'Previous', play: 'Play / Pause', next: 'Next', mute: 'Mute', copy: 'Copy', paste: 'Paste', undo: 'Undo', emoji: 'Emoji',
}
const starterLabels: Record<string, string> = {
  'previous-slide': 'Previous slide', 'next-slide': 'Next slide', 'black-screen': 'Black screen',
  'go-to-file': 'Go to File', 'find-in-files': 'Find in Files', terminal: 'Terminal',
}
const starterSlug = (label: string): string => label.toLowerCase().replaceAll(' ', '-')

export function displayPageName(page: DeckPage): string {
  const expected = page.id === 'essentials' ? 'Essentials' : page.id === 'apps' ? 'Apps' : ''
  if (expected && page.name === expected) return t(page.name)
  const ordinal = /^p-default-([1-9]\d*)-[a-z0-9]{10}$/.exec(page.id)?.[1]
  return ordinal && page.name === `Page ${ordinal}` ? t('deck.defaultPage', { number: ordinal }) : page.name
}

interface TileLabelOrigin {
  prefix: string
  key: string
}

/** A generated ID carries only a known built-in slug, never user text. */
function tileLabelOrigin(tile: Tile, page?: DeckPage): TileLabelOrigin | undefined {
  const clonedDefault = /^dup-essential-([a-z-]+)-[a-z0-9]{10}$/.exec(tile.id)?.[1]
  const defaultId = clonedDefault ?? (page?.id === 'essentials' ? tile.id : '')
  if (Object.hasOwn(defaultTileLabels, defaultId) && defaultTileLabels[defaultId] === tile.label) {
    // "Next" here means the next track, unlike slide/keyboard next.
    return { prefix: `dup-essential-${defaultId}`, key: defaultId === 'next' ? 'Next Track' : tile.label }
  }
  const slug = starterSlug(tile.label)
  const prefix = `starter-${slug}`
  if (Object.hasOwn(starterLabels, slug) && starterLabels[slug] === tile.label
    && tile.id.startsWith(`${prefix}-`) && /^[a-z0-9]{10}$/.test(tile.id.slice(prefix.length + 1))) {
    return { prefix, key: tile.label }
  }
  return undefined
}

/** Only exact default IDs+labels and generated starter/duplicate IDs may
 * translate. User-renamed text and external app names remain verbatim. */
export function displayTileLabel(tile: Tile, page?: DeckPage): string {
  const origin = tileLabelOrigin(tile, page)
  return origin ? t(origin.key) : tile.label
}

/** Preserve display provenance only for a real unchanged built-in original.
 * Fresh unique IDs remain bounded even after repeated duplication; edits and
 * newly created/user-authored labels never acquire built-in provenance. */
export function duplicateTileId(original: Tile | undefined, edited: Tile, page: DeckPage | undefined, pages: readonly DeckPage[]): string {
  const origin = original && original.id === edited.id && original.label === edited.label
    ? tileLabelOrigin(original, page) : undefined
  const used = new Set(pages.flatMap(p => p.tiles.map(tile => tile.id)))
  used.add(edited.id)
  let id = newId(origin?.prefix)
  while (used.has(id)) id = newId(origin?.prefix)
  return id
}

export function displayStarterTileLabel(tile: Omit<Tile, 'id'>): string {
  const slug = starterSlug(tile.label)
  return Object.hasOwn(starterLabels, slug) && starterLabels[slug] === tile.label ? t(tile.label) : tile.label
}

export function makeStarterPage(starter: StarterPage): DeckPage {
  return {
    ...newPage(starter.name, 3),
    appId: starter.appId,
    tiles: starter.tiles.map((tile) => ({ ...tile, id: newId(`starter-${starterSlug(tile.label)}`) })),
  }
}

/** Add a tile to the page the user last looked at. Returns the page name,
 * '' if it is full, or null if it couldn't be saved (already explained). */
export async function addTileToCurrentPage(tile: Tile, pageId: string): Promise<string | null> {
  if (!state.deck) return ''
  const deck = clone(state.deck)
  const page = deck.pages.find((p) => p.id === pageId) ?? deck.pages[0]
  if (!page || page.tiles.length >= LIMITS.tiles) return ''
  page.tiles.push(tile)
  return (await saveDeck(deck)) ? page.name : null
}

export const COLORS = ['#ff8a3d', '#ff5f57', '#f5b942', '#3ecf8e', '#2ec4d6', '#4f8cff', '#8b6cff', '#e85fb5', '#8d949e']
