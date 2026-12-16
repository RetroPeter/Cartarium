// Brücke zwischen Cartarium und dem Leser (foliate-js). Läuft im Browser als eingebettete Seite
// und in der App in einer WebView. Befehle kommen als Nachricht, Ereignisse gehen als Nachricht zurück.
import './foliate/view.js'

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

const css = ({ background, foreground, link, fontSize, fontFamily, lineHeight }) => `
  @namespace epub "http://www.idpf.org/2007/ops";
  html { color-scheme: ${isDark(background) ? 'dark' : 'light'}; }
  html, body { background: ${background} !important; color: ${foreground} !important; }
  body { font-size: ${fontSize}% !important; ${fontFamily ? `font-family: ${fontFamily} !important;` : ''} }
  p, li, blockquote, dd { line-height: ${lineHeight}; hyphens: auto; -webkit-hyphens: auto; widows: 2; orphans: 2; }
  a:link, a:visited { color: ${link} !important; }
  img, svg { max-width: 100%; }
  aside[epub|type~="footnote"], aside[epub|type~="endnote"] { display: none; }
`

const isDark = hex => {
  const n = parseInt(hex.replace('#', ''), 16)
  return ((n >> 16) * 299 + ((n >> 8) & 255) * 587 + (n & 255) * 114) / 1000 < 128
}

let style = { background: '#1A130E', foreground: '#F4EEE4', link: '#E2B567', fontSize: 100, fontFamily: '', lineHeight: 1.5, flow: 'paginated' }

const applyStyle = () => {
  document.documentElement.style.setProperty('--bg', style.background)
  if (!view?.renderer) return
  view.renderer.setAttribute('flow', style.flow)
  view.renderer.setAttribute('gap', '6%')
  view.renderer.setAttribute('max-inline-size', '720px')
  view.renderer.setStyles?.(css(style))
}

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
  if (x < width * 0.3) view.goLeft()
  else if (x > width * 0.7) view.goRight()
  else send('tap')
}

const onKey = event => {
  if (event.key === 'ArrowLeft' || event.key === 'PageUp') view?.goLeft()
  else if (event.key === 'ArrowRight' || event.key === 'PageDown' || event.key === ' ') view?.goRight()
}

const tocOf = items => (items ?? []).map(i => ({ label: (i.label ?? '').trim(), href: i.href, subitems: tocOf(i.subitems) }))

async function open({ url, token, name, locator, style: s }) {
  style = { ...style, ...s }
  applyStyle()
  status.textContent = '…'
  try {
    const response = await fetch(url, { headers: token ? { Authorization: `Bearer ${token}` } : {} })
    if (!response.ok) throw new Error(`HTTP ${response.status}`)
    const file = new File([await response.blob()], name)
    view = document.createElement('foliate-view')
    document.body.append(view)
    view.addEventListener('load', ({ detail: { doc } }) => {
      doc.addEventListener('click', onTap)
      doc.addEventListener('keydown', onKey)
    })
    view.addEventListener('relocate', ({ detail }) => {
      // Beim Öffnen und Blättern kommen Ereignisse in Folge: nur das letzte zählt
      clearTimeout(relocateTimer)
      relocateTimer = setTimeout(() => send('relocate', {
        fraction: detail.fraction ?? 0, locator: detail.cfi ?? null, chapter: detail.tocItem?.label?.trim() ?? null,
      }), 150)
    })
    await view.open(file)
    applyStyle()
    status.textContent = ''
    send('loaded', { toc: tocOf(view.book.toc), fixedLayout: view.isFixedLayout ?? false })
    // Ein ungültiger Stand (z. B. nach neuer Buchversion) führt einfach zum Anfang
    await view.init({ lastLocation: locator ?? undefined })
  } catch (e) {
    status.textContent = ''
    send('error', { message: String(e?.message ?? e) })
  }
}

const commands = {
  open,
  next: () => view?.goRight(),
  prev: () => view?.goLeft(),
  goTo: ({ target }) => view?.goTo(target),
  goToFraction: ({ fraction }) => view?.goToFraction(fraction),
  style: s => { style = { ...style, ...s }; applyStyle() },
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
