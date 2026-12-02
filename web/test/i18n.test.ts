import { describe, expect, it } from 'vitest'
import { languagePreference, resolveLanguage, t, traditional } from '../src/lib/i18n'

describe('interface language', () => {
  it('preserves every interpolation parameter and has no empty translations', () => {
    const parameters = (value: string) => [...value.matchAll(/\{\w+\}/g)].map((match) => match[0]).sort()
    for (const [source, translation] of Object.entries(traditional)) {
      expect(translation.trim(), source).not.toBe('')
      expect(parameters(translation), source).toEqual(parameters(source))
    }
  })
  it('uses Traditional Chinese for Traditional Chinese browser locales', () => {
    expect(resolveLanguage('system', ['zh-TW'])).toBe('zh-Hant-TW')
    expect(resolveLanguage('system', ['zh-Hant'])).toBe('zh-Hant-TW')
    expect(resolveLanguage('system', ['zh-CN'])).toBe('en')
    expect(resolveLanguage('en', ['zh-TW'])).toBe('en')
    expect(resolveLanguage('zh-Hant-TW', ['en-US'])).toBe('zh-Hant-TW')
  })
  it('falls back to English when browser language data is missing', () => {
    expect(resolveLanguage('system')).toBe('en')
    expect(resolveLanguage('system', [])).toBe('en')
    expect(resolveLanguage('zh-Hant-TW')).toBe('zh-Hant-TW')
  })
  it('translates labels, preserves unknown strings and interpolates names', () => {
    const previous = languagePreference.value
    try {
      languagePreference.value = 'zh-Hant-TW'
      expect(t('Trackpad')).toBe('觸控板')
      expect(t('Connect to {mac}', { mac: 'MacBook' })).toBe('連線至 MacBook')
      expect(t('constructor')).toBe('constructor')
      expect(t('Step {number}: {problem}', { number: 2, problem: t('Choose an app.') })).toBe('步驟 2：請選擇應用程式。')
      expect(t('Copied your selection from {device}.', { device: 'My {device} Mac' })).toBe('已從 My {device} Mac 複製選取項目。')
      languagePreference.value = 'en'
      expect(t('Trackpad')).toBe('Trackpad')
    } finally {
      languagePreference.value = previous
    }
  })
})
