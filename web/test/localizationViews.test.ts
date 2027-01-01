import { mount } from '@vue/test-utils'
import { nextTick } from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { FakeSocket, lastSocket, welcome } from './fakeSocket'

let connection: typeof import('../src/lib/connection')
beforeEach(async () => {
  vi.useFakeTimers()
  vi.resetModules()
  vi.stubGlobal('WebSocket', FakeSocket)
  vi.stubGlobal('fetch', () => Promise.reject(new Error('offline')))
  FakeSocket.all = []
  localStorage.clear()
  localStorage.setItem('cmdpalm-language', 'zh-Hant-TW')
  connection = await import('../src/lib/connection')
})
afterEach(() => {
  connection.disconnect(false)
  vi.useRealTimers()
  vi.unstubAllGlobals()
  document.body.innerHTML = ''
})

describe('localized main views', () => {
  it('renders the pairing form in Traditional Chinese and preserves its token', async () => {
    localStorage.setItem('cmdpalm.token', 'synthetic-test-token')
    const { default: ConnectView } = await import('../src/views/ConnectView.vue')
    const view = mount(ConnectView)
    await nextTick()
    expect(view.text()).toContain('記住此裝置')
    expect(view.find('[aria-label="六位數 PIN 碼"]').exists()).toBe(true)
    expect(localStorage.getItem('cmdpalm.token')).toBe('synthetic-test-token')
    await view.get('select').setValue('en')
    expect(view.text()).toContain('Remember this device')
    expect(view.find('[aria-label="Six-digit PIN"]').exists()).toBe(true)
    expect(localStorage.getItem('cmdpalm.token')).toBe('synthetic-test-token')
    view.unmount()
  })

  it('localizes offline guidance before a connection has been established', async () => {
    const { default: OfflineView } = await import('../src/views/OfflineView.vue')
    const view = mount(OfflineView, { props: { patience: 0 } })
    expect(view.text()).toContain('再試一次')
    expect(view.text()).toContain('與另一部 Mac 配對')
    view.unmount()
  })

  it('localizes media controls and keeps their native media key identifiers', async () => {
    localStorage.setItem('cmdpalm.token', 'synthetic-test-token')
    connection.connect()
    const socket = lastSocket()
    socket.open()
    socket.receive(welcome)
    const { default: MediaView } = await import('../src/views/MediaView.vue')
    const view = mount(MediaView)
    const play = view.find('[aria-label="播放或暫停"]')
    expect(play.exists()).toBe(true)
    await play.trigger('click')
    expect(socket.sent.filter(m => m.t === 'media')).toEqual([{ t: 'media', key: 'playPause', op: 'click' }])
    view.unmount()
  })
  it('changes all connected navigation labels and controls in place without reconnecting', async () => {
    localStorage.setItem('cmdpalm.token', 'synthetic-test-token')
    connection.connect()
    const socket = lastSocket()
    socket.open()
    socket.receive(welcome)
    const { languagePreference } = await import('../src/lib/i18n')
    const { default: TabBar } = await import('../src/components/TabBar.vue')
    const { default: SideRail } = await import('../src/components/SideRail.vue')
    const { default: StatusBar } = await import('../src/components/StatusBar.vue')
    const tabs = mount(TabBar), rail = mount(SideRail), status = mount(StatusBar)
    expect(tabs.text()).toContain('觸控板')
    expect(rail.find('[aria-label="鍵盤"]').exists()).toBe(true)
    expect(status.find('[aria-label="設定"]').exists()).toBe(true)
    const sent = socket.sent.length
    languagePreference.value = 'en'
    await nextTick()
    expect(tabs.text()).toContain('Trackpad')
    expect(rail.find('[aria-label="Keyboard"]').exists()).toBe(true)
    expect(status.find('[aria-label="Settings"]').exists()).toBe(true)
    expect(FakeSocket.all).toHaveLength(1)
    expect(socket.sent).toHaveLength(sent)
    tabs.unmount(); rail.unmount(); status.unmount()
  })

  it('localizes the remaining main-view controls without changing persisted labels', async () => {
    localStorage.setItem('cmdpalm.token', 'synthetic-test-token')
    connection.connect()
    const socket = lastSocket()
    socket.open()
    const deck = { version: 1, pages: [{ id: 'essentials', name: 'Essentials', columns: 4, tiles: [
      { id: 'mute', label: 'Mute', action: { kind: 'media', key: 'mute' } },
      { id: 'custom', label: 'Mute', action: { kind: 'media', key: 'mute' } },
    ] }] }
    socket.receive({ ...welcome, deck })
    const { default: AppsView } = await import('../src/views/AppsView.vue')
    const { default: DeckView } = await import('../src/views/DeckView.vue')
    const { default: KeyboardView } = await import('../src/views/KeyboardView.vue')
    const { default: TrackpadView } = await import('../src/views/TrackpadView.vue')
    const { default: DisplayView } = await import('../src/views/DisplayView.vue')
    const { languagePreference } = await import('../src/lib/i18n')
    const apps = mount(AppsView), buttons = mount(DeckView), keys = mount(KeyboardView), pad = mount(TrackpadView), display = mount(DisplayView)
    socket.receive({ t: 'apps', apps: [{ id: 'demo', name: 'Custom English name', running: true, active: true, hidden: false }] })
    await nextTick()
    expect(apps.find('[placeholder="搜尋 Mac 應用程式"]').exists()).toBe(true)
    expect(apps.text()).toContain('Custom English name')
    expect(buttons.find('[aria-label="靜音"]').exists()).toBe(true)
    expect(buttons.find('[aria-label="Mute"]').exists()).toBe(true)
    expect(keys.find('[aria-label="鍵盤配置"]').exists()).toBe(true)
    expect(pad.find('[aria-label="在 Mac 上輸入"]').exists()).toBe(true)
    expect(display.find('[aria-label="螢幕選項"]').exists()).toBe(true)
    expect(connection.state.deck?.pages[0]?.tiles.map(tile => tile.label)).toEqual(['Mute','Mute'])
    languagePreference.value = 'en'
    await nextTick()
    expect(apps.find('[placeholder="Search apps on the Mac"]').exists()).toBe(true)
    expect(keys.find('[aria-label="Keyboard layout"]').exists()).toBe(true)
    expect(pad.find('[aria-label="Type on the Mac"]').exists()).toBe(true)
    expect(display.find('[aria-label="Display options"]').exists()).toBe(true)
    expect(connection.state.deck?.pages[0]?.tiles.map(tile => tile.label)).toEqual(['Mute','Mute'])
    for (const view of [apps, buttons, keys, pad, display]) view.unmount()
  })

})
