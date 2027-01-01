import { beforeEach, describe, expect, it, vi } from 'vitest'
import { nextTick } from 'vue'
import { mount } from '@vue/test-utils'
import { readFileSync } from 'node:fs'

beforeEach(() => {
  vi.resetModules()
  localStorage.clear()
})

describe('language preference', () => {
  it('recognizes traditional locales, preserves manual override and defaults unsupported locales to English', async () => {
    const { resolveLanguage } = await import('../src/lib/i18n')
    for (const locale of ['zh-Hant', 'zh-Hant-TW', 'zh-TW', 'zh-HK', 'zh-MO']) {
      expect(resolveLanguage('system', [locale])).toBe('zh-Hant-TW')
      expect(resolveLanguage('en', [locale])).toBe('en')
    }
    for (const locale of ['zh-Hans-CN', 'zh-CN', 'en-US', 'ja-JP', 'fr-FR', '']) {
      expect(resolveLanguage('system', [locale])).toBe('en')
      expect(resolveLanguage('zh-Hant-TW', [locale])).toBe('zh-Hant-TW')
    }
    expect(resolveLanguage('system', [])).toBe('en')
  })

  it('renders both languages in the actual picker without changing other local state', async () => {
    localStorage.setItem('cmdpalm-language', 'en')
    localStorage.setItem('cmdpalm.token', 'synthetic-token')
    localStorage.setItem('cmdpalm.settings', '{"deviceName":"自訂名稱"}')
    const { languagePreference, language, t } = await import('../src/lib/i18n')
    const { default: LanguagePicker } = await import('../src/components/LanguagePicker.vue')
    const picker = mount(LanguagePicker)
    expect(picker.get('select').attributes('aria-label')).toBe('Language')
    await picker.get('select').setValue('zh-Hant-TW')
    expect(languagePreference.value).toBe('zh-Hant-TW')
    expect(language.value).toBe('zh-Hant-TW')
    expect(document.documentElement.lang).toBe('zh-Hant-TW')
    expect(picker.get('select').attributes('aria-label')).toBe('語言')
    expect(localStorage.getItem('cmdpalm-language')).toBe('zh-Hant-TW')
    expect(localStorage.getItem('cmdpalm.token')).toBe('synthetic-token')
    expect(localStorage.getItem('cmdpalm.settings')).toBe('{"deviceName":"自訂名稱"}')
    expect(t('main.Connect to {mac}', { mac: 'User’s Mac {mac}' })).toBe('連線至 User’s Mac {mac}')
    vi.resetModules()
    const reopened = await import('../src/lib/i18n')
    expect(reopened.languagePreference.value).toBe('zh-Hant-TW')
    picker.unmount()
  })

  it('falls back to system for an invalid stored setting and updates after system language changes', async () => {
    localStorage.setItem('cmdpalm-language', 'invalid')
    const languages = vi.spyOn(navigator, 'languages', 'get')
    languages.mockReturnValue(['en-US'])
    try {
      const { languagePreference, language } = await import('../src/lib/i18n')
      expect(languagePreference.value).toBe('system')
      expect(language.value).toBe('en')
      languages.mockReturnValue(['zh-Hant-TW'])
      window.dispatchEvent(new Event('languagechange'))
      await nextTick()
      expect(language.value).toBe('zh-Hant-TW')
      expect(document.documentElement.lang).toBe('zh-Hant-TW')
    } finally { languages.mockRestore() }
  })

  it('selects localized install metadata without changing application identity', async () => {
    const old = document.head.innerHTML
    document.head.innerHTML = '<meta name="description"><link rel="manifest" href="/manifest.webmanifest">'
    try {
      const { languagePreference } = await import('../src/lib/i18n')
      languagePreference.value = 'zh-Hant-TW'
      await nextTick()
      expect(document.querySelector('link[rel="manifest"]')?.getAttribute('href')).toBe('/manifest.zh-Hant-TW.webmanifest')
      expect(document.querySelector('meta[name="description"]')?.getAttribute('content')).toContain('將手機作為 Mac')
      const original = JSON.parse(readFileSync('public/manifest.webmanifest', 'utf8'))
      const localized = JSON.parse(readFileSync('public/manifest.zh-Hant-TW.webmanifest', 'utf8'))
      const { lang: en, description: english, ...originalIdentity } = original
      const { lang: zh, description: chinese, ...localizedIdentity } = localized
      expect(localizedIdentity).toEqual(originalIdentity)
      expect(en).toBe('en')
      expect(zh).toBe('zh-Hant-TW')
      expect(chinese).not.toBe(english)
      languagePreference.value = 'en'
      await nextTick()
      expect(document.querySelector('link[rel="manifest"]')?.getAttribute('href')).toBe('/manifest.webmanifest')
    } finally { document.head.innerHTML = old }
  })

  it('cached standalone offline page resolves its own saved preference and retains paired host names', () => {
    const html = readFileSync('public/offline.html', 'utf8')
    const script = html.match(/<script>([\s\S]+)<\/script>/)?.[1]
    expect(script).toBeTruthy()
    const previous = document.body.innerHTML
    const previousHead = document.head.innerHTML
    document.head.innerHTML = '<meta name="theme-color" content="#0a0b0d">'
    const body = html.match(/<body>([\s\S]*?)<script>/)?.[1]
    document.body.innerHTML = body ?? ''
    localStorage.setItem('cmdpalm-language', 'zh-Hant-TW')
    localStorage.setItem('cmdpalm.hostName', '自訂 Mac')
    vi.useFakeTimers()
    vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new Error('offline fixture')))
    try {
      new Function(script!)()
      expect(document.documentElement.lang).toBe('zh-Hant-TW')
      expect(document.getElementById('title')?.textContent).toContain('無法連線至 自訂 Mac')
      const picker = document.getElementById('language-picker')
      expect(picker).toBeInstanceOf(HTMLSelectElement)
      if (!(picker instanceof HTMLSelectElement)) return
      picker.value = 'en'
      picker.dispatchEvent(new Event('change'))
      expect(document.documentElement.lang).toBe('en')
      expect(document.getElementById('title')?.textContent).toBe('Can’t reach 自訂 Mac')
      expect(localStorage.getItem('cmdpalm.hostName')).toBe('自訂 Mac')
      expect(localStorage.getItem('cmdpalm-language')).toBe('en')
    } finally {
      vi.clearAllTimers()
      vi.useRealTimers()
      vi.unstubAllGlobals()
      document.body.innerHTML = previous
      document.head.innerHTML = previousHead
    }
  })
})
