// Brücke zwischen Cartarium und dem Leser (foliate-js). Läuft im Browser als eingebettete Seite
// und in der App in einer WebView. Befehle kommen als Nachricht, Ereignisse gehen als Nachricht zurück.
import './foliate/view.js'
import { Overlayer } from './foliate/overlayer.js'
import { makeComicBook } from './foliate/comic-book.js'
import { fixedGestures, stripZoom } from './fixed-gestures.js'

const status = document.getElementById('status')
let view
let relocateTimer
/** Gesten bei festen Seiten (PDF, Comics) */
let gestures = null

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
  flow: 'paginated', maxInlineSize: 720, maxColumnCount: 2, gap: '6%', margin: 48,
  // Umblättern: 'both' | 'tap' | 'swipe'
  pageTurn: 'both',
  // PDF und Comics: 'fit-page' | 'fit-width' | 'fit-height' | Faktor; Doppelseiten (Titelseite
  // einzeln oder mit Seite 2); Comics untereinander und von rechts nach links (Manga)
  zoom: 'fit-page', spread: true, spreadCover: true, strip: false, pdfStrip: false, rtl: false,
}

const isDark = hex => {
  const n = parseInt(hex.replace('#', ''), 16)
  return ((n >> 16) * 299 + ((n >> 8) & 255) * 587 + (n & 255) * 114) / 1000 < 128
}

/** Eigene Schriften: id → Blob-Adresse, als @font-face in jedes Kapitel */
const fonts = new Map()
const fontFaces = () => [...fonts].map(([id, url]) =>
  `@font-face { font-family: 'cartarium-font-${id}'; src: url('${url}'); }`).join('\n')

function addFont({ id, data }) {
  if (fonts.has(id)) return
  const bytes = Uint8Array.from(atob(data), c => c.charCodeAt(0))
  fonts.set(id, URL.createObjectURL(new Blob([bytes])))
  applyStyle()
}

const css = s => `
  @namespace epub "http://www.idpf.org/2007/ops";
  ${fontFaces()}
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
  if (view.isFixedLayout) return applyFixed(r)
  r.setAttribute('flow', style.flow)
  r.toggleAttribute('animated', !matchMedia('(prefers-reduced-motion: reduce)').matches)
  r.setAttribute('gap', style.gap)
  r.setAttribute('margin', `${style.margin}px`)
  r.setAttribute('max-inline-size', `${style.maxInlineSize}px`)
  r.setAttribute('max-column-count', String(style.maxColumnCount))
  r.setStyles?.(css(style))
}

/** PDF und Comics: Zoom, Einzel- oder Doppelseiten, Long-Strip */
let fixedBusy = Promise.resolve()
const applyFixed = r => {
  fixedBusy = fixedBusy.then(async () => {
    gestures?.reset()
    r.setAttribute('zoom', String(style.zoom))
    const index = r.index
    if (applyLayout(r) && index >= 0) await r.goTo({ index })
    const wantStrip = isComic ? style.strip : isPdf && style.pdfStrip
    if (wantStrip && !strip) showStrip()
    else if (!wantStrip && strip) hideStrip()
  }).catch(() => {})
}

/** Doppelseiten, Titelseite und Leserichtung setzen; liefert, ob neu aufgeteilt wurde.
 *  Läuft synchron, damit es vor dem ersten Anzeigen nicht mit dem Laden der Seiten kollidiert. */
const applyLayout = r => {
  const book = view.book
  const rendition = (book.rendition ??= {})
  const spread = style.spread ? undefined : 'none'
  const dir = isComic ? (style.rtl ? 'rtl' : 'ltr') : book.dir
  // Titelseite einzeln (wie gedruckt) oder gleich mit Seite 2 zusammen
  const first = book.sections[0]
  if (first && !('cartariumSpread' in first)) first.cartariumSpread = first.pageSpread
  const pageSpread = style.spreadCover ? first?.cartariumSpread : dir === 'rtl' ? 'right' : 'left'
  if (rendition.spread === spread && book.dir === dir && first?.pageSpread === pageSpread) return false
  rendition.spread = spread
  book.dir = dir
  if (first) first.pageSpread = pageSpread
  r.open(book)
  return true
}

// ---- Comics und PDFs als Long-Strip: alle Seiten untereinander, Bilder erst kurz vor dem Sichtbarwerden ----

let isComic = false
let isPdf = false
let strip = null

function showStrip() {
  const sections = view.book.sections
  const start = Math.max(0, view.renderer.index)
  strip = document.createElement('div')
  strip.id = 'strip'
  const loader = new IntersectionObserver(entries => {
    for (const { isIntersecting, target } of entries) {
      if (!isIntersecting || target.src) continue
      loader.unobserve(target)
      sections[Number(target.dataset.index)].loadImage?.().then(url => { target.src = url })
    }
  }, { root: strip, rootMargin: '200% 0px' })
  for (let i = 0; i < sections.length; i++) {
    const img = document.createElement('img')
    img.dataset.index = String(i)
    img.alt = ''
    img.addEventListener('load', () => img.classList.add('loaded'), { once: true })
    strip.append(img)
    loader.observe(img)
  }
  strip.addEventListener('scroll', () => {
    clearTimeout(relocateTimer)
    relocateTimer = setTimeout(() => {
      const i = stripIndex()
      send('relocate', { fraction: sections.length > 1 ? i / (sections.length - 1) : 1, locator: stripLocator(i), chapter: null })
    }, 150)
  })
  strip.addEventListener('click', onTap)
  stripZoom(strip)
  strip.loader = loader
  document.body.append(strip)
  view.style.visibility = 'hidden'
  strip.children[start]?.scrollIntoView()
}

function hideStrip() {
  const index = stripIndex()
  strip.loader.disconnect()
  strip.remove()
  strip = null
  view.style.visibility = ''
  view.renderer.goTo({ index })
}

const stripIndex = () => {
  const imgs = [...strip.children]
  const top = strip.scrollTop
  return Math.max(0, imgs.findIndex(img => img.offsetTop + img.offsetHeight > top + 1))
}
// Gleiche Positionsangabe wie in der Seitenansicht, damit der Stand beim Umschalten bleibt
const stripLocator = i => `epubcfi(/6/${(i + 1) * 2})`

const stripScroll = dir => strip.scrollBy({ top: dir * strip.clientHeight * 0.9, behavior: 'smooth' })
const stripGoTo = fraction => {
  const imgs = strip.children
  imgs[Math.round(fraction * (imgs.length - 1))]?.scrollIntoView()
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
  // Gemessen an der Leseansicht selbst: window.innerWidth stimmt in eingebetteten Rahmen
  // auf Mobilgeräten oft nicht (z. B. 980 statt 400), dann landet jeder Tipp links oder rechts.
  const page = (strip ?? view).getBoundingClientRect()
  // Comic-Seiten sind skalierte Rahmen: deren Koordinaten erst auf die Anzeige umrechnen
  const rect = frame?.getBoundingClientRect()
  const ratio = frame ? rect.width / (frame.offsetWidth || rect.width || 1) : 1
  const x = (frame ? rect.left : 0) + event.clientX * ratio - page.left
  const zones = style.pageTurn !== 'swipe'
  if (zones && x < page.width * 0.25) go(-1)
  else if (zones && x > page.width * 0.75) go(1)
  else send('tap')
}

/** Blättern nach links (-1) oder rechts (1); feste Seiten gleiten dabei */
const go = side => strip ? stripScroll(side)
  : gestures ? gestures.slide(side)
  : side < 0 ? view?.goLeft() : view?.goRight()

/** Bei „Nur Tippen“ sieht der Paginator keine Wischgesten */
const onTouchMove = event => {
  if (style.flow === 'paginated' && style.pageTurn === 'tap') event.stopImmediatePropagation()
}

const onKey = event => {
  if (event.key === 'ArrowLeft' || event.key === 'PageUp') commands.prev()
  else if (event.key === 'ArrowRight' || event.key === 'PageDown' || event.key === ' ') commands.next()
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

// Lädt die ganze Datei und meldet dabei den Fortschritt (Ladebalken in der App)
async function download(url, headers) {
  const response = await fetch(url, { headers })
  if (!response.ok) throw new Error(`HTTP ${response.status}`)
  const total = Number(response.headers.get('content-length')) || 0
  if (!response.body) return response.blob()
  const reader = response.body.getReader()
  const chunks = []
  let received = 0, last = 0
  for (;;) {
    const { done, value } = await reader.read()
    if (done) break
    chunks.push(value)
    received += value.length
    if (Date.now() - last > 150) {
      last = Date.now()
      send('download', { received, total })
    }
  }
  return new Blob(chunks)
}

// Comic Seite für Seite vom Server: die erste ist sofort da, die nächsten kommen vorab
function pagedComic({ count, url }, headers, name) {
  const AHEAD = 4
  const fetched = new Map()
  const fetchPage = n => {
    if (n >= count) return null
    if (!fetched.has(n)) {
      const p = fetch(`${url}/${n}`, { headers }).then(r => {
        if (!r.ok) throw new Error(`HTTP ${r.status}`)
        return r.blob()
      })
      p.catch(() => fetched.delete(n))
      fetched.set(n, p)
    }
    return fetched.get(n)
  }
  // Namen mit führenden Nullen, damit die Sortierung in makeComicBook stimmt
  const pageName = n => `${String(n).padStart(6, '0')}.jpg`
  const loadBlob = n => {
    const index = Number(n.slice(0, 6))
    const page = fetchPage(index)
    for (let i = 1; i <= AHEAD; i++) fetchPage(index + i)
    return page
  }
  const entries = Array.from({ length: count }, (_, n) => ({ filename: pageName(n) }))
  return makeComicBook({ entries, loadBlob, getSize: () => 1 }, { name })
}

async function open({ url, token, name, pages, locator, style: s, annotations: list = [] }) {
  style = { ...style, ...s }
  applyStyle()
  status.textContent = '…'
  try {
    const headers = token ? { Authorization: `Bearer ${token}` } : {}
    isComic = /\.(cbz|cbr|cb7|cbt)$/i.test(name)
    isPdf = /\.pdf$/i.test(name)
    const file = pages?.count > 0
      ? pagedComic(pages, headers, name)
      : new File([await download(url, headers)], name)
    view = document.createElement('foliate-view')
    document.body.append(view)
    view.addEventListener('load', ({ detail: { doc, index } }) => {
      markImagePage(doc)
      doc.addEventListener('click', onTap)
      doc.addEventListener('keydown', onKey)
      if (gestures) gestures.attach(doc)
      else doc.addEventListener('touchmove', onTouchMove, { capture: true, passive: false })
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
    if (view.isFixedLayout) applyLayout(view.renderer)
    if (view.isFixedLayout) gestures = fixedGestures({
      host: view.renderer,
      fitZoom: () => String(style.zoom),
      canSwipe: () => style.pageTurn !== 'tap',
      turn: async side => {
        const before = view.renderer.index
        await (side < 0 ? view.goLeft() : view.goRight())
        return view.renderer.index !== before
      },
    })
    if (appleWebKit) view.book.transformTarget?.addEventListener('data', xhtmlAsHtml)
    applyStyle()
    status.textContent = ''
    send('loaded', { toc: tocOf(view.book.toc), fixedLayout: view.isFixedLayout ?? false })
    // Ein ungültiger Stand (z. B. nach neuer Buchversion) führt einfach zum Anfang
    await view.init({ lastLocation: locator ?? undefined })
    // Long-Strip und Doppelseiten brauchen die Startseite
    if (view.isFixedLayout) applyStyle()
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
  next: () => go(1),
  prev: () => go(-1),
  // Diashow: in Leserichtung weiter; am Ende meldet der Leser „end“
  forward: async () => {
    if (strip) {
      if (strip.scrollTop + strip.clientHeight >= strip.scrollHeight - 2) return send('end')
      return stripScroll(1)
    }
    const before = view?.renderer?.index
    await go(view?.book?.dir === 'rtl' ? -1 : 1)
    if (view?.renderer?.index === before) send('end')
  },
  goTo: ({ target }) => { gestures?.reset(); return view?.goTo(target) },
  goToFraction: ({ fraction }) => { gestures?.reset(); return strip ? stripGoTo(fraction) : view?.goToFraction(fraction) },
  style: s => { style = { ...style, ...s }; applyStyle() },
  annotations: setAnnotations,
  font: addFont,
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
