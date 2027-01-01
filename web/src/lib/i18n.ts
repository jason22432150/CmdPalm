import { computed, ref, watchEffect } from 'vue'
import { mainMessages } from './i18nMain'
import { editorMessages } from './i18nEditors'
import { runtimeMessages } from './i18nRuntime'

export type Language = 'en' | 'zh-Hant-TW'
export type LanguagePreference = 'system' | Language
export const languageStorageKey = 'cmdpalm-language'

export function resolveLanguage(preference: LanguagePreference, languages: readonly string[]): Language {
  if (preference === 'en' || preference === 'zh-Hant-TW') return preference
  const first = languages[0]?.toLowerCase() ?? ''
  return /^zh-(?:hant(?:-|$)|tw(?:-|$)|hk(?:-|$)|mo(?:-|$))/.test(first) ? 'zh-Hant-TW' : 'en'
}

function savedLanguage(): LanguagePreference {
  try {
    const value = localStorage.getItem(languageStorageKey)
    if (value === 'en' || value === 'zh-Hant-TW') return value
  } catch { /* Storage may be unavailable. */ }
  return 'system'
}

function systemLanguages(): readonly string[] {
  return typeof navigator === 'undefined' ? [] : navigator.languages?.length ? navigator.languages : [navigator.language]
}
const preferredLanguages = ref(systemLanguages())
export const languagePreference = ref<LanguagePreference>(savedLanguage())
export const language = computed(() => resolveLanguage(languagePreference.value, preferredLanguages.value))
if (typeof window !== 'undefined') {
  window.addEventListener('languagechange', () => { preferredLanguages.value = systemLanguages() })
}
watchEffect(() => {
  if (typeof document !== 'undefined') document.documentElement.lang = language.value
  try { localStorage.setItem(languageStorageKey, languagePreference.value) } catch { /* Keep the preference in memory. */ }
}, { flush: 'sync' })

const messages = { ...mainMessages, ...editorMessages, ...runtimeMessages }
export const traditionalMessages: Readonly<Record<string, string>> = Object.fromEntries(
  Object.entries(messages).map(([key, value]) => [key, value['zh-Hant-TW']]),
)
export const hasTranslation = (key: string): boolean => Object.hasOwn(messages, key)

export function t(key: string, params: Record<string, string | number> = {}): string {
  const message = hasTranslation(key) ? messages[key]![language.value] : key
  return message.replace(/\{(\w+)\}/g, (match, name: string) => Object.hasOwn(params, name) ? String(params[name]) : match)
}
watchEffect(() => {
  if (typeof document === 'undefined') return
  document.querySelector('meta[name="description"]')?.setAttribute('content', t('main.Use your phone as a trackpad, keyboard, button deck and screen mirror for your Mac.'))
  // The browser owns already installed shortcut metadata. Both manifests share
  // the same stable application ID, start URL and brand, and only description/lang differ.
  document.querySelector('link[rel="manifest"]')?.setAttribute('href', language.value === 'zh-Hant-TW' ? '/manifest.zh-Hant-TW.webmanifest' : '/manifest.webmanifest')
})
