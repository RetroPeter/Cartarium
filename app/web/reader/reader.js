// Brücke zwischen Cartarium und dem Leser (foliate-js). Läuft im Browser als eingebettete Seite
// und in der App in einer WebView. Befehle kommen als Nachricht, Ereignisse gehen als Nachricht zurück.
import './foliate/view.js'
import { Overlayer } from './foliate/overlayer.js'

const status = document.getElementById('status')
let view
let relocateTimer

/** Ereignis an die App bzw. die Weboberfläche */
const send = (type, data = {}) => {
  const message = { cartarium: true, type, ...data }
  // App: Kanal der WebView; Weboberfläche: die einbettende Seite
  if (window.CartariumApp) window.CartariumApp.postMessage(JSON.stringify(message))
  else if (window.parent !== window) window.parent.postMessage(message, location.origin)
}

// ---- Darstellung ----

let style = {
  background: '#1A130E', foreground: '#F4EEE4', link: '#E2B567',
  fontSize: 100, fontFamily: '', lineHeight: 1.5, justify: true, hyphenate: true,
  flow: 'paginated', maxInlineSize: 720, maxColumnCount: 2, margin: 48,
  // Umblättern: 'both' | 'tap' | 'swipe'
  pageTurn: 'both',
}

const isDark = hex => {
  const n = parseInt(hex.replace('#', ''), 16)
  return ((n >> 16) * 299 + ((n >> 8) & 255) * 587 + (n & 255) * 114) / 1000 < 128
}

const css = s => `
  @namespace epub "http://www.idpf.org/2007/ops";
  html { color-scheme: ${isDark(s.background) ? 'dark' : 'light'}; }
  html, body { background: ${s.background} !important; color: ${s.foreground} !important; }
  body { font-size: ${s.fontSize}% !important; ${s.fontFamily ? `font-family: ${s.fontFamily} !important;` : ''} }
  p, li, blockquote, dd {
    line-height: ${s.lineHeight} !important;
    ${s.justify ? 'text-align: justify;' : ''}
    hyphens: ${s.hyphenate ? 'auto' : 'manual'}; -webkit-hyphens: ${s.hyphenate ? 'auto' : 'manual'};
    widows: 2; orphans: 2;
  }
  a:link, a:visited { color: ${s.link} !important; }
  img, svg { max-width: 100%; }
  /* Seiten, die nur aus einem Bild bestehen (Cover): über die ganze Doppelseite, mittig */
  html.cartarium-image-page body { column-span: all; text-align: center; }
  html.cartarium-image-page img, html.cartarium-image-page svg {
    display: block; margin: 0 auto; max-height: calc(var(--available-height, 90vh) - 2em); object-fit: contain;
  }
  aside[epub|type~="footnote"], aside[epub|type~="endnote"] { display: none; }
`

const applyStyle = () => {
  document.documentElement.style.setProperty('--bg', style.background)
  const r = view?.renderer
  if (!r) return
  r.setAttribute('flow', style.flow)
  r.setAttribute('gap', '6%')
  r.setAttribute('margin', `${style.margin}px`)
  r.setAttribute('max-inline-size', `${style.maxInlineSize}px`)
  r.setAttribute('max-column-count', String(style.maxColumnCount))
  r.setStyles?.(css(style))
}

/** Bild-Seiten (Cover, Abbildungen) erkennen: kaum Text, ein Bild */
const markImagePage = doc => {
  const images = doc.querySelectorAll('img, svg image, svg').length
  const text = (doc.body?.textContent ?? '').trim().length
  doc.documentElement.classList.toggle('cartarium-image-page', images > 0 && images <= 2 && text < 40)
}

// ---- Bedienung ----

/** Tippen links/rechts blättert, in der Mitte blendet die App ihre Leisten ein und aus. */
const onTap = event => {
  if (!view) return
  const doc = event.target.ownerDocument ?? document
  if (doc.getSelection?.().toString()) return
  if (event.target.closest?.('a[href]')) return
  // Klicks im Buch kommen aus dessen Rahmen, Klicks neben der Seite (PDF, Comic) von hier
  const frame = doc === document ? null : doc.defaultView.frameElement
  const x = (frame ? frame.getBoundingClientRect().left : 0) + event.clientX
  const width = window.innerWidth
  const zones = style.pageTurn !== 'swipe'
  if (zones && x < width * 0.3) view.goLeft()
  else if (zones && x > width * 0.7) view.goRight()
  else send('tap')
}

/** Nur Tippen: Wischgesten des Paginators abfangen, bevor er sie sieht */
const onTouchMove = event => {
  if (style.pageTurn === 'tap' && style.flow === 'paginated' && event.touches.length === 1)
    event.stopImmediatePropagation()
}

const onKey = event => {
  if (event.key === 'ArrowLeft' || event.key === 'PageUp') view?.goLeft()
  else if (event.key === 'ArrowRight' || event.key === 'PageDown' || event.key === ' ') view?.goRight()
}

/** Markierter Text: die App bietet „Markieren“ und „Notiz“ an */
const onSelectionEnd = (doc, index) => () => setTimeout(() => {
  const selection = doc.getSelection()
  const text = selection?.toString().trim()
  if (!selection || !text || selection.rangeCount === 0) return send('selection', { cfi: null })
  send('selection', { cfi: view.getCFI(index, selection.getRangeAt(0)), text: text.slice(0, 2000) })
}, 0)

const tocOf = items => (items ?? []).map(i => ({ label: (i.label ?? '').trim(), href: i.href, subitems: tocOf(i.subitems) }))

// ---- Markierungen (vom Server, Farbe je Markierung) ----

const annotations = new Map() // cfi -> { id, color }

const drawAnnotation = ({ detail: { draw, annotation } }) => {
  const color = annotations.get(annotation.value)?.color ?? '#FACC15'
  draw(Overlayer.highlight, { color })
}

// ---- Öffnen ----

// Safari auf iPad und iPhone lädt Kapitel als XHTML-Blob herunter, statt sie anzuzeigen.
// Dort werden sie deshalb als HTML übergeben; Inhalt und Aussehen bleiben gleich.
const appleWebKit = /AppleWebKit/.test(navigator.userAgent) && !/Chrome|Chromium|Android/.test(navigator.userAgent)

function xhtmlAsHtml({ detail }) {
  if (detail.type !== 'application/xhtml+xml') return
  detail.data = Promise.resolve(detail.data).then(toHtml)
  detail.type = 'text/html'
}

function toHtml(xhtml) {
  const source = new DOMParser().parseFromString(xhtml, 'application/xhtml+xml')
  const doc = document.implementation.createHTMLDocument('')
  doc.replaceChild(doc.importNode(source.documentElement, true), doc.documentElement)
  // Ohne Angabe würde ein Blob nicht als UTF-8 gelesen
  doc.head.querySelectorAll('meta[charset], meta[http-equiv]').forEach(m => m.remove())
  const charset = doc.createElement('meta')
  charset.setAttribute('charset', 'utf-8')
  doc.head.prepend(charset)
  return '<!DOCTYPE html>\n' + doc.documentElement.outerHTML
}

async function open({ url, token, name, locator, style: s, annotations: list = [] }) {
  style = { ...style, ...s }
  applyStyle()
  status.textContent = '…'
  try {
    const response = await fetch(url, { headers: token ? { Authorization: `Bearer ${token}` } : {} })
    if (!response.ok) throw new Error(`HTTP ${response.status}`)
    const file = new File([await response.blob()], name)
    view = document.createElement('foliate-view')
    document.body.append(view)
    view.addEventListener('load', ({ detail: { doc, index } }) => {
      markImagePage(doc)
      doc.addEventListener('click', onTap)
      doc.addEventListener('keydown', onKey)
      doc.addEventListener('touchmove', onTouchMove, { capture: true, passive: false })
      doc.addEventListener('mouseup', onSelectionEnd(doc, index))
      doc.addEventListener('touchend', onSelectionEnd(doc, index))
    })
    view.addEventListener('relocate', ({ detail }) => {
      // Beim Öffnen und Blättern kommen Ereignisse in Folge: nur das letzte zählt
      clearTimeout(relocateTimer)
      relocateTimer = setTimeout(() => send('relocate', {
        fraction: detail.fraction ?? 0, locator: detail.cfi ?? null, chapter: detail.tocItem?.label?.trim() ?? null,
      }), 150)
    })
    view.addEventListener('draw-annotation', drawAnnotation)
    view.addEventListener('show-annotation', ({ detail }) => {
      const a = annotations.get(detail.value)
      if (a) send('annotation', { id: a.id })
    })
    await view.open(file)
    if (appleWebKit) view.book.transformTarget?.addEventListener('data', xhtmlAsHtml)
    applyStyle()
    status.textContent = ''
    send('loaded', { toc: tocOf(view.book.toc), fixedLayout: view.isFixedLayout ?? false })
    // Ein ungültiger Stand (z. B. nach neuer Buchversion) führt einfach zum Anfang
    await view.init({ lastLocation: locator ?? undefined })
    await setAnnotations({ list })
  } catch (e) {
    status.textContent = ''
    send('error', { message: String(e?.message ?? e) })
  }
}

async function setAnnotations({ list }) {
  for (const value of annotations.keys()) await view?.deleteAnnotation({ value })
  annotations.clear()
  for (const a of list) {
    annotations.set(a.cfi, { id: a.id, color: a.color })
    await view?.addAnnotation({ value: a.cfi }).catch(() => {})
  }
}

// ---- Suche ----

let searchRun = 0
async function search({ query }) {
  const run = ++searchRun
  view?.clearSearch()
  if (!view || !query?.trim()) return send('search-done', { count: 0 })
  let count = 0
  for await (const result of view.search({ query, matchCase: false, matchDiacritics: false })) {
    if (run !== searchRun) return // neuere Suche läuft
    if (result === 'done') break
    if (result.subitems) {
      const items = result.subitems.slice(0, 200 - count).map(({ cfi, excerpt }) => ({ cfi, ...excerpt }))
      count += items.length
      send('search-results', { label: result.label, items })
      if (count >= 200) break // genug Treffer für eine Liste
    } else if (result.progress != null) {
      send('search-progress', { progress: result.progress })
    }
  }
  if (run === searchRun) send('search-done', { count })
}

const commands = {
  open,
  next: () => view?.goRight(),
  prev: () => view?.goLeft(),
  goTo: ({ target }) => view?.goTo(target),
  goToFraction: ({ fraction }) => view?.goToFraction(fraction),
  style: s => { style = { ...style, ...s }; applyStyle() },
  annotations: setAnnotations,
  search,
  clearSearch: () => { searchRun++; view?.clearSearch() },
  deselect: () => view?.renderer?.getContents?.().forEach(({ doc }) => doc.getSelection()?.removeAllRanges()),
}

const handle = message => {
  if (!message || typeof message !== 'object' || !message.cmd) return
  commands[message.cmd]?.(message.args ?? {})
}

// Weboberfläche: Nachrichten nur vom eigenen Ursprung annehmen
window.addEventListener('message', e => { if (e.origin === location.origin) handle(e.data) })
// App: ruft window.cartarium(...) direkt auf
window.cartarium = handle
document.addEventListener('keydown', onKey)
document.addEventListener('click', onTap)
send('ready')
