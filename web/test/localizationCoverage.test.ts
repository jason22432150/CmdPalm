import { readdirSync, readFileSync } from 'node:fs'
import { join, relative } from 'node:path'
import { parse as parseSfc } from '@vue/compiler-sfc'
import { baseParse, NodeTypes, type TemplateChildNode } from '@vue/compiler-dom'
import ts from 'typescript'
import { describe, expect, it } from 'vitest'
import { hasTranslation } from '../src/lib/i18n'
import { mainMessages } from '../src/lib/i18nMain'
import { editorMessages } from '../src/lib/i18nEditors'
import { runtimeMessages } from '../src/lib/i18nRuntime'

const source = join(process.cwd(), 'src')
const files = (folder: string): string[] => readdirSync(folder, { withFileTypes: true }).flatMap((entry) => {
  const path = join(folder, entry.name)
  return entry.isDirectory() ? files(path) : /\.(vue|ts)$/.test(entry.name) ? [path] : []
})
// Exact non-translatable brand, keyboard legends, units, platform names and
// protocol/technical abbreviations. These are not natural-language sentences.
const technical = new Set([
  'CmdPalm', 'Mac', 'macOS', 'iOS', 'iPadOS', 'Android', 'iPhone', 'iPad', 'English',
  'QR', 'PIN', 'IP', 'URL', 'HTTP', 'HTTPS', 'WebRTC', 'Wi-Fi', 'Bluetooth',
  'HD', 'SD', '4K', '5K', '8K', 'FPS', 'fps', 'ms', 's', 'px', 'dB', 'KB', 'MB', 'GB',
  'Ctrl', 'Control', 'Alt', 'Cmd', 'Fn', 'fn', 'Esc', 'ESC', 'Tab', 'Shift', 'Caps Lock',
  '⌘', '⌥', '⌃', '⇧', '↵', '⌫', '⌦', '⎋', '⏎', 'WASD', 'A', 'B', 'C', 'X', 'Y',
  'JSON', 'SVG', 'PNG', 'JPG', 'JPEG', 'GIF', 'PDF', 'ASCII', 'UTF-8', 'PWA', 'USB',
])
function looksNatural(text: string): boolean {
  const clean = text.trim().replace(/\s+/g, ' ')
  return /[A-Za-z]{2,}/.test(clean) && !technical.has(clean) && !/^\d+(?:[.,]\d+)?\s*(?:ms|s|KB|MB|GB|fps|FPS|px)$/.test(clean)
}
const visibleProps = new Set(['title', 'aria-label', 'aria-description', 'placeholder', 'alt', 'label', 'ariaLabel', 'detail', 'description', 'help', 'empty-title', 'empty-description', 'empty-message', 'hint', 'caption', 'text'])
function expressionStrings(expression: string): string[] {
  const src = ts.createSourceFile('expression.ts', `(${expression})`, ts.ScriptTarget.Latest, true, ts.ScriptKind.TS)
  const found: string[] = []
  const visit = (node: ts.Node) => {
    // A call to the translator already identifies this copy as localized.
    if (ts.isCallExpression(node) && ts.isIdentifier(node.expression) && ['t', 'translateServerMessage', 'translateMessage'].includes(node.expression.text)) return
    // Comparisons inspect fixed identifiers, not UI display text.
    if (ts.isBinaryExpression(node) && [ts.SyntaxKind.EqualsEqualsToken, ts.SyntaxKind.EqualsEqualsEqualsToken, ts.SyntaxKind.ExclamationEqualsToken, ts.SyntaxKind.ExclamationEqualsEqualsToken, ts.SyntaxKind.LessThanToken, ts.SyntaxKind.GreaterThanToken, ts.SyntaxKind.LessThanEqualsToken, ts.SyntaxKind.GreaterThanEqualsToken].includes(node.operatorToken.kind)) return
    if (ts.isConditionalExpression(node)) { visit(node.whenTrue); visit(node.whenFalse); return }
    if (ts.isStringLiteral(node) || ts.isNoSubstitutionTemplateLiteral(node)) { if (looksNatural(node.text)) found.push(node.text); return }
    if (ts.isTemplateExpression(node)) {
      const text = [node.head.text, ...node.templateSpans.map((span) => span.literal.text)].join(' ').trim()
      if (looksNatural(text)) found.push(text)
      return
    }
    ts.forEachChild(node, visit)
  }
  visit(src)
  return found
}
function untranslatedTemplate(path: string): string[] {
  const content = readFileSync(path, 'utf8')
  const sfc = parseSfc(content, { filename: path }).descriptor
  const template = sfc.template?.content
  if (!template) return []
  const ast = baseParse(template)
  const failures: string[] = []
  const record = (node: { loc: { start: { line: number } } }, value: string) => { if (looksNatural(value)) failures.push(`${relative(source, path)}:${node.loc.start.line + (sfc.template?.loc.start.line ?? 1) - 1} ${value.trim().replace(/\s+/g, ' ')}`) }
  function walk(node: TemplateChildNode): void {
    if (node.type === NodeTypes.TEXT) record(node, node.content)
    if (node.type === NodeTypes.INTERPOLATION && node.content.type === NodeTypes.SIMPLE_EXPRESSION) expressionStrings(node.content.content).forEach((value) => record(node, value))
    if (node.type === NodeTypes.ELEMENT) {
      if (['style', 'script'].includes(node.tag)) return
      for (const prop of node.props) {
        if (prop.type === NodeTypes.ATTRIBUTE && visibleProps.has(prop.name) && prop.value) record(prop, prop.value.content)
        if (prop.type === NodeTypes.DIRECTIVE && prop.name === 'bind' && prop.arg?.type === NodeTypes.SIMPLE_EXPRESSION && prop.arg.isStatic && visibleProps.has(prop.arg.content) && prop.exp?.type === NodeTypes.SIMPLE_EXPRESSION) expressionStrings(prop.exp.content).forEach((value) => record(prop, value))
      }
      node.children.forEach(walk)
    }
  }
  ast.children.forEach(walk)
  return failures
}

function literalTranslationKeys(text: string, label: string): { key: string; label: string }[] {
  const tree = ts.createSourceFile('source.ts', text, ts.ScriptTarget.Latest, true, ts.ScriptKind.TS)
  const found: { key: string; label: string }[] = []
  function visit(node: ts.Node): void {
    if (ts.isCallExpression(node) && ts.isIdentifier(node.expression) && node.expression.text === 't') {
      const arg = node.arguments[0]
      if (arg && (ts.isStringLiteral(arg) || ts.isNoSubstitutionTemplateLiteral(arg))) found.push({ key: arg.text, label })
    }
    ts.forEachChild(node, visit)
  }
  visit(tree)
  return found
}
function usedKeys(path: string): { key: string; label: string }[] {
  const content = readFileSync(path, 'utf8')
  if (!path.endsWith('.vue')) return literalTranslationKeys(content, relative(source, path))
  const sfc = parseSfc(content, { filename: path }).descriptor
  const result = [sfc.script?.content, sfc.scriptSetup?.content].flatMap((value) => value ? literalTranslationKeys(value, relative(source, path)) : [])
  if (sfc.template) {
    const ast = baseParse(sfc.template.content)
    function walk(node: TemplateChildNode): void {
      if (node.type === NodeTypes.INTERPOLATION && node.content.type === NodeTypes.SIMPLE_EXPRESSION) result.push(...literalTranslationKeys(`(${node.content.content})`, relative(source, path)))
      if (node.type === NodeTypes.ELEMENT) {
        for (const prop of node.props) {
          if (prop.type === NodeTypes.DIRECTIVE && prop.exp?.type === NodeTypes.SIMPLE_EXPRESSION) result.push(...literalTranslationKeys(`(${prop.exp.content})`, relative(source, path)))
        }
        node.children.forEach(walk)
      }
    }
    ast.children.forEach(walk)
  }
  return result
}
const placeholders = (value: string) => [...new Set(Array.from(value.matchAll(/\{(\w+)\}/g), (match) => match[1]))].sort()

describe('complete localized interface inventory', () => {
  it('provides every static translation reference in both languages without ambiguous keys or lost placeholders', () => {
    const entries = [...Object.entries(mainMessages), ...Object.entries(editorMessages), ...Object.entries(runtimeMessages)]
    const known = new Set<string>()
    for (const [key, message] of entries) {
      expect(known.has(key), `duplicate catalog key: ${key}`).toBe(false)
      known.add(key)
      expect(message.en.trim(), `${key}: empty English`).not.toBe('')
      expect(message['zh-Hant-TW'].trim(), `${key}: empty Traditional Chinese`).not.toBe('')
      expect(placeholders(message['zh-Hant-TW']), `${key}: missing or added placeholder`).toEqual(placeholders(message.en))
    }
    const used = files(source).flatMap(usedKeys)
    const missing = used.filter(({ key }) => !hasTranslation(key))
    expect(missing, missing.map(({key,label})=>`${label}: ${key}`).join('\n')).toEqual([])
    expect(used.length).toBeGreaterThan(100)
    console.log(`Localization inventory: ${entries.length} catalog entries, ${used.length} direct references checked`)
  })
  it('does not leave natural-language literals in visible Vue template text or labels', () => {
    const failures = files(source).filter((path) => path.endsWith('.vue')).flatMap(untranslatedTemplate)
    expect(failures, failures.join('\n')).toEqual([])
  })
})
