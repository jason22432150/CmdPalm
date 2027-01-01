import { beforeEach, expect, it, vi } from 'vitest'

beforeEach(() => {
  vi.resetModules()
  localStorage.clear()
  localStorage.setItem('cmdpalm-language', 'zh-Hant-TW')
})

it('localizes known wire errors without losing exact security guidance or names', async () => {
  const { translateServerMessage } = await import('../src/lib/i18nServer')
  expect(translateServerMessage('Shell commands are turned off. Turn them on in CmdPalm settings on the Mac.')).toContain('Shell 指令已關閉')
  expect(translateServerMessage('Couldn\'t run the shortcut “My Shortcut”.')).toContain('My Shortcut')
  expect(translateServerMessage('This deck is too large to save: it’s 12 KB over the limit. Remove some buttons, or shorten long text and sequences.')).toContain('12 KB')
  expect(translateServerMessage('Unexpected external diagnostic')).toContain('Mac 回傳')
  expect(translateServerMessage('')).toBe('')
  expect(translateServerMessage('Couldn’t reach the Mac. Check that this phone is on the same network as the Mac, then scan the QR code again.')).toContain('重新掃描 QR Code')
  expect(translateServerMessage('Couldn’t reach the Mac. Check that this phone is on the same network as the Mac, then try again.')).toContain('同一網路後再試')
  expect(translateServerMessage('Settings reset to defaults.')).toBe('已將設定重設為預設值。')
  expect(translateServerMessage('Restored this device’s settings and custom keyboards.')).toBe('已還原此裝置的設定與自訂鍵盤。')
  expect(translateServerMessage('The shortcuts changed on reconnect. Close this editor and choose a shortcut again.')).toContain('重新選擇快速鍵')
})

it('preserves app names, typed content, action codes, and self-defined labels while localizing display text', async () => {
  const { describe } = await import('../src/lib/actions')
  const { LabelMap } = await import('../src/lib/keys')
  const { displayBoardName, displayBoardKeyLabel, presets } = await import('../src/lib/customKeyboards')
  const { displayPageName, displayTileLabel } = await import('../src/lib/deck')
  const { languagePreference } = await import('../src/lib/i18n')
  const labels = new LabelMap()
  expect(describe({ kind: 'system', name: 'copy' }, labels)).toBe('複製')
  expect(describe({ kind: 'shortcut', name: 'My Shortcut' }, labels)).toContain('My Shortcut')
  expect(describe({ kind: 'shell', command: 'echo hello' }, labels)).toBe('$ echo hello')
  const [board] = presets()
  expect(board!.name).toBe('Presentation')
  expect(displayBoardName(board!)).toBe('簡報')
  const blank = board!.keys.find(k => k.label === 'Blank')!
  expect(displayBoardKeyLabel(board!, blank)).toBe('黑畫面')
  expect(displayBoardName({ ...board!, name: 'Custom Board' })).toBe('Custom Board')
  expect(displayBoardName({ ...board!, id: 'random-custom' })).toBe('Presentation')
  expect(displayBoardKeyLabel(board!, { ...blank, label: 'My label' })).toBe('My label')
  const page = { id: 'essentials', name: 'Essentials', columns: 4, tiles: [] }
  expect(displayPageName(page)).toBe('常用')
  const tile = { id: 'copy', label: 'Copy', action: { kind: 'system' as const, name: 'copy' as const } }
  expect(displayTileLabel(tile, page)).toBe('複製')
  expect(displayTileLabel({ ...tile, label: 'Custom Copy' }, page)).toBe('Custom Copy')
  expect(displayTileLabel(tile, { ...page, id: 'custom' })).toBe('Copy')
  languagePreference.value = 'en'
  expect(displayBoardName(board!)).toBe('Presentation')
  expect(displayTileLabel(tile, page)).toBe('Copy')
})

it('localizes explicitly generated new Deck page names while preserving renamed and legacy page names', async () => {
  const { displayPageName, newDefaultPage, newPage } = await import('../src/lib/deck')
  const { displayBoardName, blankBoard } = await import('../src/lib/customKeyboards')
  const { languagePreference } = await import('../src/lib/i18n')
  const page = newDefaultPage(3)
  expect(page.name).toBe('Page 3')
  expect(displayPageName(page)).toBe('第 3 頁')
  expect(displayPageName({ ...page, name: 'Page 9' })).toBe('Page 9')
  expect(displayPageName({ ...page, name: 'Flight Deck' })).toBe('Flight Deck')
  expect(displayPageName(newPage('Page 3'))).toBe('Page 3')
  expect(displayPageName({ ...page, id: 'old-random-page-id' })).toBe('Page 3')
  const board = blankBoard()
  expect(board.name).toBe('New keyboard')
  expect(displayBoardName(board)).toBe('新鍵盤')
  expect(displayBoardName({ ...board, name: 'My keyboard' })).toBe('My keyboard')
  languagePreference.value = 'en'
  expect(displayPageName(page)).toBe('Page 3')
  expect(displayBoardName(board)).toBe('New keyboard')
})

it('localizes generated keyboard copies and unchanged preset keys without touching custom names or IDs', async () => {
  const { displayBoardName, displayBoardKeyLabel, presets, copyBoard, sanitizeBoard } = await import('../src/lib/customKeyboards')
  const original = presets()[0]!
  const originalBlank = original.keys.find(key => key.label === 'Blank')!
  const copied = copyBoard(original)
  expect(copied.name).toBe('Presentation copy')
  expect(displayBoardName(copied)).toBe('簡報 副本')
  expect(copied.id).not.toBe(original.id)
  expect(copied.id.length).toBeLessThanOrEqual(32)
  const copiedBlank = copied.keys.find(key => key.label === 'Blank')!
  expect(copiedBlank.id).not.toBe(originalBlank.id)
  expect(displayBoardKeyLabel(copied, copiedBlank)).toBe('黑畫面')
  expect(displayBoardKeyLabel(copied, { ...copiedBlank, label: 'My label' })).toBe('My label')
  expect(displayBoardName({ ...copied, name: 'Custom copy' })).toBe('Custom copy')
  const duplicateAgain = copyBoard(copied)
  expect(displayBoardName(duplicateAgain)).toBe('簡報 副本 副本')
  expect(duplicateAgain.id.length).toBeLessThanOrEqual(32)
  expect(sanitizeBoard(duplicateAgain)?.id).toBe(duplicateAgain.id)
  const custom = { ...original, id: 'custom-random', name: 'Presentation' }
  const customCopy = copyBoard(custom)
  expect(displayBoardName(customCopy)).toBe('Presentation 副本')
  expect(displayBoardKeyLabel(customCopy, customCopy.keys.find(key => key.label === 'Blank')!)).toBe('Blank')
  expect(displayBoardName({ ...customCopy, name: 'Other copy' })).toBe('Other copy')
})

it('adds a real DeckView page in Traditional Chinese while sending canonical English data', async () => {
  const { mount, flushPromises } = await import('@vue/test-utils')
  const { FakeSocket, lastSocket, welcome } = await import('./fakeSocket')
  localStorage.setItem('cmdpalm.token', 'synthetic-test')
  vi.stubGlobal('WebSocket', FakeSocket)
  vi.stubGlobal('fetch', () => Promise.reject(new Error('offline fixture')))
  FakeSocket.all = []
  vi.useFakeTimers()
  const conn = await import('../src/lib/connection')
  let view: ReturnType<typeof mount> | undefined
  try {
    conn.connect()
    const socket = lastSocket()
    socket.open()
    socket.receive({ ...welcome, deck: { version: 1, pages: [{ id: 'essentials', name: 'Essentials', columns: 4, tiles: [] }] } })
    socket.acceptDeckSaves = true
    const { default: DeckView } = await import('../src/views/DeckView.vue')
    view = mount(DeckView, { attachTo: document.body })
    const edit = view.findAll('button').find(button => button.text().trim() === '編輯')
    expect(edit).toBeDefined()
    await edit!.trigger('click')
    await view.get('button[aria-label="新增頁面"]').trigger('click')
    await flushPromises()
    const saved = conn.state.deck?.pages.at(-1)
    expect(saved?.name).toBe('Page 2')
    expect(saved?.id).toMatch(/^p-default-2-/)
    expect(view.text()).toContain('第 2 頁')
    expect(socket.sent.some(message => message.t === 'deckSave')).toBe(true)
  } finally {
    view?.unmount()
    conn.disconnect(false)
    vi.useRealTimers()
    vi.unstubAllGlobals()
  }
})

it('duplicates a real localized Deck tile with canonical data and keeps custom edited labels verbatim', async () => {
  const { mount, flushPromises } = await import('@vue/test-utils')
  const { nextTick } = await import('vue')
  const { FakeSocket, lastSocket, welcome } = await import('./fakeSocket')
  localStorage.setItem('cmdpalm.token', 'synthetic-test')
  vi.stubGlobal('WebSocket', FakeSocket)
  vi.stubGlobal('fetch', () => Promise.reject(new Error('offline fixture')))
  FakeSocket.all = []
  vi.useFakeTimers()
  const conn = await import('../src/lib/connection')
  let view: ReturnType<typeof mount> | undefined
  try {
    conn.connect()
    const socket = lastSocket()
    socket.open()
    socket.receive({ ...welcome, deck: { version: 1, pages: [{
      id: 'essentials', name: 'Essentials', columns: 4, tiles: [
        { id: 'copy', label: 'Copy', action: { kind: 'system', name: 'copy' } },
        { id: 't-custom', label: 'My copy', action: { kind: 'system', name: 'copy' } },
      ],
    }] } })
    socket.acceptDeckSaves = true
    const { default: DeckView } = await import('../src/views/DeckView.vue')
    view = mount(DeckView, { attachTo: document.body })
    await view.findAll('button').find(button => button.text().trim() === '編輯')!.trigger('click')
    const duplicate = async (label: string) => {
      const tile = Array.from(document.querySelectorAll<HTMLElement>('label[role="button"]')).find(el => el.getAttribute('aria-label') === label)
      expect(tile).toBeDefined()
      tile!.dispatchEvent(new KeyboardEvent('keydown', { key: ' ', bubbles: true }))
      await nextTick()
      const button = Array.from(document.querySelectorAll<HTMLButtonElement>('[role="dialog"] button')).filter(el => el.textContent?.trim() === '複製').at(-1)
      expect(button).toBeDefined()
      button!.click()
      await flushPromises()
    }
    await duplicate('複製')
    const saved = conn.state.deck?.pages[0]?.tiles
    expect(saved?.[0]?.label).toBe('Copy')
    expect(saved?.[1]?.label).toBe('Copy')
    expect(saved?.[1]?.id).toMatch(/^dup-essential-copy-/)
    expect(document.querySelectorAll('label[aria-label="複製"]').length).toBe(2)
    await duplicate('My copy')
    expect(conn.state.deck?.pages[0]?.tiles.at(-1)?.label).toBe('My copy')
    expect(document.querySelectorAll('label[aria-label="My copy"]').length).toBe(2)
    const { displayTileLabel } = await import('../src/lib/deck')
    expect(displayTileLabel({ ...saved![1]!, label: 'My own' })).toBe('My own')
    expect(new Set(conn.state.deck?.pages[0]?.tiles.map(tile => tile.id)).size).toBe(4)
  } finally {
    view?.unmount()
    conn.disconnect(false)
    vi.useRealTimers()
    vi.unstubAllGlobals()
  }
})
