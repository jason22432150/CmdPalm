import { language, t } from './i18n'
import { runtimeMessages } from './i18nRuntime'

/** Localize only an error, notice or other known CmdPalm message at its
 * presentation boundary. Retain the canonical English wire and raw state;
 * free-form user names/commands are opaque parameters, never dictionary keys.
 */
export function translateServerMessage(message: string): string {
  return translate(message, 0)
}

function translate(message: string, depth: number): string {
  if (!message || language.value === 'en') return message
  if (depth >= 4 || message.length > 8192) return t('wire.unknown', { detail: message })
  if (Object.hasOwn(runtimeMessages, message)) return t(message)
  const m = message.match(/^Couldn['’]t run the shortcut “([\s\S]*)”\.$/)
  if (m) return t('wire.shortcutFailed', { name: m[1]! })
  const app = message.match(/^Couldn['’]t finish the action for “([\s\S]*)”\. The app may still be starting or waiting for a dialog\.$/)
  if (app) return t('wire.appFailed', { name: app[1]! })
  const start = message.match(/^Couldn['’]t run the command: ([\s\S]+)$/)
  if (start) return t('wire.commandStartFailed', { detail: start[1]! })
  const command = message.match(/^The command failed \((exit code -?\d+|stopped by a signal)\)(?:\.\s*$|: ([\s\S]+)$)/)
  if (command) {
    const how = command[1] === 'stopped by a signal' ? t('wire.signal') : t('wire.exitCode', { code: command[1]!.slice(10) })
    return command[2] === undefined ? t('wire.commandFailed', { how }) : t('wire.commandFailedDetail', { how, detail: command[2] })
  }
  const size = message.match(/^This deck is too large to save: it’s (\d+) KB over the limit\. Remove some buttons, or shorten long text and sequences\.$/)
  if (size) return t('wire.deckSize', { size: size[1]! })
  const pending = message.match(/^Not saved yet\. Remove about (\d+) KB more and the deck saves\.$/)
  if (pending) return t('wire.deckPendingSize', { size: pending[1]! })
  const capacity = message.match(/^A deck can have up to (\d+) pages, each with up to (\d+) buttons\.$/)
  if (capacity) return t('wire.deckCapacity', { pages: capacity[1]!, tiles: capacity[2]! })
  const patterns: readonly [RegExp, string][] = [
    [/^Names and labels can be up to (\d+) characters\.$/, 'wire.deckLabelLimit'],
    [/^Page and button IDs can be up to (\d+) characters\.$/, 'wire.deckIDLimit'],
    [/^Sequences (?:can have|are limited to) (?:up to )?(\d+) steps\.$/, 'wire.sequenceLimit'],
    [/^Sequences can be nested up to (\d+) levels deep\.$/, 'wire.sequenceDepth'],
    [/^You can keep up to (\d+) keyboards\. Select fewer keyboards or delete one here first\.$/, 'wire.boardLimit'],
  ]
  for (const [pattern, key] of patterns) {
    const matched = message.match(pattern)
    if (matched) return t(key, { count: matched[1]! })
  }
  // Backend deck validation appends an exact location with opaque names.
  // Only the known error prefix is translated; quoted names remain verbatim.
  const button = message.match(/^([\s\S]+\.) Check the button (without a label|“[\s\S]*”) on the page (an unnamed page|“[\s\S]*”)\.$/)
  if (button) return t('wire.checkButton', {
    message: translate(button[1]!, depth + 1),
    name: button[2] === 'without a label' ? t('wire.unnamedButton') : button[2]!,
    page: button[3] === 'an unnamed page' ? t('wire.unnamedPage') : button[3]!,
  })
  const page = message.match(/^([\s\S]+\.) Check the page (an unnamed page|“[\s\S]*”)\.$/)
  if (page) return t('wire.checkPage', { message: translate(page[1]!, depth + 1), name: page[2] === 'an unnamed page' ? t('wire.unnamedPage') : page[2]! })
  const step = message.match(/^Step (\d+): ([\s\S]+)$/)
  if (step) return t('wire.stepProblem', { step: step[1]!, problem: translate(step[2]!, depth + 1) })
  const save = message.match(/^could not save the deck: ([\s\S]+)$/)
  if (save) return t('wire.saveDeckFailed', { detail: save[1]! })
  const moved = message.match(/^Moved ([\s\S]+) to ([\s\S]+)\.$/)
  if (moved) {
    // Unquoted backend names may themselves contain " to ". If ambiguous,
    // keep the complete original names instead of guessing their boundary.
    if (moved[1]!.includes(' to ')) return t('wire.windowMovedAmbiguous', { detail: message })
    return t('wire.windowMoved', { app: moved[1]!, display: moved[2]! })
  }
  const added = message.match(/^Added ([\s\S]+) to “([\s\S]*)”\.$/)
  if (added) return t('wire.appAdded', { app: added[1]!, page: added[2]! })
  const deleted = message.match(/^This button’s page was deleted on another device\. Tap Add to put it on “([\s\S]*)”\.$/)
  if (deleted) return t('wire.deletedPageFallback', { page: deleted[1]! })
  const copied = message.match(/^Copied your selection from ([\s\S]+)\.$/)
  if (copied) return t('wire.copySelection', { name: copied[1]! })
  const stopped = message.match(/^Speech recognition stopped: ([\s\S]+)$/)
  if (stopped) return t('wire.speechStopped', { detail: stopped[1]! })
  const local = message.match(/^This Mac can’t transcribe ([\s\S]+) on the device, and CmdPalm doesn’t send speech anywhere else\. In System Settings → Keyboard, turn on Dictation and add \1 so macOS downloads it, or use the microphone on your phone’s keyboard\.$/)
  if (local) return t('wire.speechLocal', { language: local[1]! })

  // Unknown errors/OS diagnostics are not silently discarded or translated
  // into a false security reason. The original is displayed as technical detail.
  return t('wire.unknown', { detail: message })
}
