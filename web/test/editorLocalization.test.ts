import { enableAutoUnmount, mount } from '@vue/test-utils'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { nextTick } from 'vue'
import { FakeSocket, lastSocket, welcome } from './fakeSocket'

enableAutoUnmount(afterEach)
let connection: typeof import('../src/lib/connection')
beforeEach(async () => {
  vi.useFakeTimers()
  vi.stubGlobal('WebSocket', FakeSocket)
  vi.spyOn(navigator, 'languages', 'get').mockReturnValue(['zh-TW'])
  FakeSocket.all = []
  localStorage.clear()
  localStorage.setItem('cmdpalm.token', 'saved')
  vi.resetModules()
  connection = await import('../src/lib/connection')
  connection.connect()
  lastSocket().open()
  lastSocket().receive(welcome)
})
afterEach(() => {
  connection.disconnect(false)
  vi.useRealTimers()
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
  document.body.innerHTML = ''
})

describe('Traditional Chinese settings and editors', () => {
  it('follows system language for the real settings sheet, including aria and accessible language choice', async () => {
    const { default: SettingsSheet } = await import('../src/components/SettingsSheet.vue')
    mount(SettingsSheet, { attachTo: document.body })
    await nextTick()
    expect(document.body.textContent).toContain('設定')
    expect(document.body.textContent).toContain('觸控板')
    expect(document.body.textContent).toContain('鍵盤')
    expect(document.body.textContent).toContain('繁體中文')
    expect(document.body.textContent).not.toContain('Reset settings on this device')
    const originalSettings = JSON.stringify((await import('../src/lib/settings')).settings)
    const deck = JSON.stringify(connection.state.deck)
    const languageSelect = document.querySelector<HTMLSelectElement>('select[aria-label="語言"]')!
    expect(languageSelect).not.toBeNull()
    languageSelect.value = 'en'
    languageSelect.dispatchEvent(new Event('change'))
    await nextTick()
    expect(document.body.textContent).toContain('Reset settings on this device')
    expect(document.body.textContent).not.toContain('重設此裝置的設定')
    expect(localStorage.getItem('cmdpalm-language')).toBe('en')
    expect(localStorage.getItem('cmdpalm.token')).toBe('saved')
    expect(JSON.stringify((await import('../src/lib/settings')).settings)).toBe(originalSettings)
    expect(JSON.stringify(connection.state.deck)).toBe(deck)
  })
  it('translates named symbol and color accessibility labels without altering wire IDs', async () => {
    const { SYMBOLS } = await import('../src/lib/symbols')
    const { COLORS } = await import('../src/lib/deck')
    const { t, hasTranslation } = await import('../src/lib/i18n')
    for (const symbol of Object.keys(SYMBOLS)) {
      expect(hasTranslation(`editor.symbol.${symbol}`), symbol).toBe(true)
      expect(t(`editor.symbol.${symbol}`), symbol).toMatch(/[\u3400-\u9fff]/)
    }
    for (const color of COLORS) expect(t(`editor.color.${color}`), color).toMatch(/[\u3400-\u9fff]/)
  })

  it('preserves user-entered names and shell commands in localized editors', async () => {
    const { default: BoardEditor } = await import('../src/components/BoardEditor.vue')
    const { blankBoard } = await import('../src/lib/customKeyboards')
    const board = blankBoard()
    board.name = 'Keyboard'
    mount(BoardEditor, { props: { board }, attachTo: document.body })
    expect(document.querySelector<HTMLInputElement>('[role="dialog"] input')?.value).toBe('Keyboard')
    expect(document.body.textContent).toContain('欄數')
    const { default: ActionEditor } = await import('../src/components/ActionEditor.vue')
    const raw = 'echo "hello"'
    const editor = mount(ActionEditor, { props: { modelValue: { kind: 'shell', command: raw } } })
    expect(editor.find('textarea').element.value).toBe(raw)
    expect(editor.text()).toContain('您的使用者權限執行')
    expect(editor.text()).toContain('請只新增您了解的指令')
  })


  it('displays a generated keyboard name in the chosen language and preserves its canonical name when saved or cleared', async () => {
    const { default: BoardEditor } = await import('../src/components/BoardEditor.vue')
    const { blankBoard, displayBoardName } = await import('../src/lib/customKeyboards')
    const { languagePreference } = await import('../src/lib/i18n')
    const board = blankBoard()
    const rawName = board.name
    const view = mount(BoardEditor, { props: { board }, attachTo: document.body })
    const input = () => document.querySelector<HTMLInputElement>('[role="dialog"] input')!
    const done = () => Array.from(document.querySelectorAll<HTMLButtonElement>('[role="dialog"] button')).find(b => b.textContent?.trim() === '完成')!
    expect(displayBoardName(board)).toBe('新鍵盤')
    expect(input().value).toBe('新鍵盤')
    languagePreference.value = 'en'
    await nextTick()
    expect(input().value).toBe(rawName)
    languagePreference.value = 'zh-Hant-TW'
    await nextTick()
    done().click()
    expect(board.name).toBe(rawName)
    input().value = ''
    input().dispatchEvent(new Event('input'))
    await nextTick()
    done().click()
    expect(board.name).toBe(rawName)
    input().value = 'My Keyboard'
    input().dispatchEvent(new Event('input'))
    await nextTick()
    done().click()
    expect(board.name).toBe('My Keyboard')
    view.unmount()
  })

  it('displays a generated page name without persisting its translation or replacing it with an English blank fallback', async () => {
    const { default: PageEditor } = await import('../src/components/PageEditor.vue')
    const { newDefaultPage, displayPageName } = await import('../src/lib/deck')
    const page = newDefaultPage(3)
    const rawName = page.name
    const view = mount(PageEditor, { props: { page, index: 0, count: 1 }, attachTo: document.body })
    const input = document.querySelector<HTMLInputElement>('[role="dialog"] input')!
    const done = Array.from(document.querySelectorAll<HTMLButtonElement>('[role="dialog"] button')).find(b => b.textContent?.trim() === '完成')!
    expect(displayPageName(page)).toMatch(/[\u3400-\u9fff]/)
    expect(input.value).toBe(displayPageName(page))
    done.click()
    expect(view.emitted('save')?.at(-1)?.[0]).toMatchObject({ name: rawName })
    input.value = ''
    input.dispatchEvent(new Event('input'))
    await nextTick()
    done.click()
    expect(view.emitted('save')?.at(-1)?.[0]).toMatchObject({ name: rawName })
    input.value = 'My Page'
    input.dispatchEvent(new Event('input'))
    await nextTick()
    done.click()
    expect(view.emitted('save')?.at(-1)?.[0]).toMatchObject({ name: 'My Page' })
  })

  it('localizes the preset key editor preview while preserving its raw label unless explicitly edited', async () => {
    const { default: CustomKeyEditor } = await import('../src/components/CustomKeyEditor.vue')
    const { presets, displayBoardKeyLabel } = await import('../src/lib/customKeyboards')
    const board = presets()[0]!
    const keyDef = board.keys.find(key => key.label === 'Blank')!
    const view = mount(CustomKeyEditor, { props: { board, keyDef, isNew: false }, attachTo: document.body })
    const input = document.querySelector<HTMLInputElement>('[role="dialog"] input')!
    const save = Array.from(document.querySelectorAll<HTMLButtonElement>('[role="dialog"] button')).find(b => b.textContent?.trim() === '儲存')!
    expect(displayBoardKeyLabel(board, keyDef)).toBe('黑畫面')
    expect(document.body.textContent).toContain('黑畫面')
    expect(input.value).toBe('黑畫面')
    save.click()
    expect(view.emitted('save')?.at(-1)?.[0]).toMatchObject({ label: 'Blank' })
    input.value = 'My Blank'
    input.dispatchEvent(new Event('input'))
    await nextTick()
    save.click()
    expect(view.emitted('save')?.at(-1)?.[0]).toMatchObject({ label: 'My Blank' })
  })

  it('localizes an Essentials tile editor input and preview without altering canonical or custom tile labels', async () => {
    const { default: TileEditor } = await import('../src/components/TileEditor.vue')
    const { languagePreference } = await import('../src/lib/i18n')
    const tile = { id: 'mission-control', label: 'Mission Control', action: { kind: 'system' as const, name: 'missionControl' as const } }
    const page = { id: 'essentials', name: 'Essentials', columns: 4, tiles: [tile] }
    const view = mount(TileEditor, { props: { page, tile, isNew: false }, attachTo: document.body })
    const input = () => document.querySelector<HTMLInputElement>('[role="dialog"] input')!
    const preview = () => document.querySelector<HTMLElement>('[role="dialog"] .tile')!
    const save = () => Array.from(document.querySelectorAll<HTMLButtonElement>('[role="dialog"] button')).find(b => b.textContent?.trim() === '儲存')!
    expect(input().value).toBe('指揮中心')
    expect(preview().textContent).toContain('指揮中心')
    languagePreference.value = 'en'
    await nextTick()
    expect(input().value).toBe('Mission Control')
    expect(preview().textContent).toContain('Mission Control')
    languagePreference.value = 'zh-Hant-TW'
    await nextTick()
    save().click()
    expect(view.emitted('save')?.at(-1)?.[0]).toMatchObject({ label: 'Mission Control' })
    input().value = 'My Mission Control'
    input().dispatchEvent(new Event('input'))
    await nextTick()
    expect(preview().textContent).toContain('My Mission Control')
    save().click()
    expect(view.emitted('save')?.at(-1)?.[0]).toMatchObject({ label: 'My Mission Control' })
    expect(tile.label).toBe('Mission Control')
    view.unmount()
    const customPage = { ...page, id: 'p-custom', name: 'Custom' }
    mount(TileEditor, { props: { tile, page: customPage, isNew: false }, attachTo: document.body })
    expect(input().value).toBe('Mission Control')
    expect(preview().textContent).toContain('Mission Control')
  })

})
