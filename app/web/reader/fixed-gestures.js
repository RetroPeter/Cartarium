// Gesten für feste Seiten (Comics, PDF), wie sie die frühere App hatte:
//  - zwei Finger zoomen (bis 5-fach) und verschieben dabei; am PC ebenso zwei Finger auf
//    dem Touchpad oder Strg + Mausrad, um die Stelle unter dem Mauszeiger,
//  - ein Finger verschiebt, solange vergrößert ist oder die Seite in diese Richtung übersteht,
//  - sonst blättert ein waagerechter Wisch; die Seite folgt dem Finger.
// Die Schwellen fürs Blättern sind dieselben wie bei E-Books.

const LOCK = 14 // ab dieser Strecke steht fest, was die Geste ist
const TURN = 0.15 // Anteil der Breite, ab dem ein ruhiger Wisch blättert
const FLICK = 0.3 // px/ms, ab hier blättert schon ein kurzer Schnipp
const MAX_ZOOM = 5
const SLIDE_MS = 220
const WHEEL_SETTLE_MS = 150 // so lange nach dem letzten Mausrad-Schritt erst scharf zeichnen

const reducedMotion = () => matchMedia('(prefers-reduced-motion: reduce)').matches
const nextFrame = () => new Promise(requestAnimationFrame)
const distance = (a, b) => Math.hypot(a.screenX - b.screenX, a.screenY - b.screenY)
const midpoint = (a, b) => ({ x: (a.screenX + b.screenX) / 2, y: (a.screenY + b.screenY) / 2 })

/** Versatz zwischen Bildschirm- und Seitenkoordinaten; Berührungen in einem Seitenrahmen
 *  rechnen über dessen Lage und Skalierung um. Bildschirmkoordinaten bleiben stabil,
 *  auch wenn die Seite während der Geste verschoben oder skaliert wird. */
const screenOffset = (event, t) => {
  const frame = event.currentTarget.defaultView?.frameElement
  if (!frame) return { x: t.screenX - t.clientX, y: t.screenY - t.clientY }
  const rect = frame.getBoundingClientRect()
  const ratio = rect.width / (frame.offsetWidth || rect.width || 1)
  return { x: t.screenX - (rect.left + t.clientX * ratio), y: t.screenY - (rect.top + t.clientY * ratio) }
}

/**
 * @param host       das Element mit den Seiten (foliate-fxl)
 * @param turn       blättert (-1 links, 1 rechts) und liefert, ob sich die Seite geändert hat
 * @param fitZoom    der eingestellte Zoom (fit-page, fit-width, …), auf den zurückgesetzt wird
 * @param canSwipe   ob Wischen blättern darf (Einstellung „Umblättern“)
 */
export function fixedGestures({ host, turn, fitZoom, canSwipe }) {
  let zoom = 1 // Faktor über dem eingestellten Zoom
  let base = 1 // Maßstab des eingestellten Zooms
  let touch = null
  let sliding = false

  const setOffset = (x, y = 0, scale = 1, origin = '0 0') => {
    host.style.transformOrigin = origin
    host.style.transform = x || y || scale !== 1 ? `translate(${x}px, ${y}px) scale(${scale})` : ''
  }

  const animateOffset = async (from, to) => {
    if (reducedMotion()) return setOffset(to)
    const start = performance.now()
    for (;;) {
      const t = Math.min(1, (performance.now() - start) / SLIDE_MS)
      setOffset(from + (to - from) * (1 - (1 - t) * (1 - t)))
      if (t === 1) return
      await nextFrame()
    }
  }

  const restore = () => {
    zoom = 1
    host.setAttribute('zoom', fitZoom())
    host.scrollTo(0, 0)
  }

  /** Zurück auf den eingestellten Zoom, z. B. nach dem Umblättern */
  const reset = () => { if (zoom > 1) restore() }

  /** Blättern mit Gleiten: Tippen, Tasten und Wischen landen hier */
  const slide = async (side, from = 0) => {
    if (sliding) return
    sliding = true
    try {
      const width = host.clientWidth
      reset()
      if (from) await animateOffset(from, side < 0 ? width : -width)
      const changed = await turn(side)
      if (changed) await animateOffset(side < 0 ? -width : width, 0)
      else await animateOffset(from ? (side < 0 ? width : -width) : 0, 0)
    } finally {
      setOffset(0)
      sliding = false
    }
  }

  const scrollable = (dx, dy) => {
    if (Math.abs(dx) > Math.abs(dy)) {
      return dx < 0
        ? host.scrollLeft + host.clientWidth < host.scrollWidth - 1
        : host.scrollLeft > 1
    }
    return host.scrollHeight > host.clientHeight + 1
  }

  const onStart = event => {
    if (sliding) return
    const [a, b] = event.touches
    if (b) {
      if (touch?.mode === 'page') setOffset(0)
      if (zoom === 1) base = host.renderScale || 1
      const rect = host.getBoundingClientRect()
      const mid = midpoint(a, b)
      const offset = screenOffset(event, a)
      touch = {
        mode: 'zoom', dist: distance(a, b), zoom, mid, scale: zoom,
        // Punkt zwischen den Fingern, gemessen im Element
        focus: { x: mid.x - offset.x - rect.left, y: mid.y - offset.y - rect.top },
        left: host.scrollLeft, top: host.scrollTop,
      }
      return
    }
    touch = { mode: null, x: a.screenX, y: a.screenY, last: a, samples: [{ x: a.screenX, t: event.timeStamp }] }
  }

  const onMove = event => {
    if (!touch) return
    event.preventDefault()
    const [a, b] = event.touches
    if (touch.mode === 'zoom') {
      if (!b) return
      const mid = midpoint(a, b)
      touch.scale = Math.min(MAX_ZOOM, Math.max(1, touch.zoom * distance(a, b) / touch.dist))
      const k = touch.scale / touch.zoom
      const { x, y } = touch.focus
      setOffset(mid.x - touch.mid.x, mid.y - touch.mid.y, k, `${x}px ${y}px`)
      touch.end = mid
      return
    }
    const dx = a.screenX - touch.x, dy = a.screenY - touch.y
    if (!touch.mode) {
      if (Math.hypot(dx, dy) < LOCK) return
      const horizontal = Math.abs(dx) > Math.abs(dy)
      touch.mode = zoom > 1 || scrollable(dx, dy) || !horizontal || !canSwipe() ? 'pan' : 'page'
    }
    if (touch.mode === 'pan') {
      host.scrollBy(touch.last.screenX - a.screenX, touch.last.screenY - a.screenY)
    } else {
      setOffset(dx)
      touch.samples.push({ x: a.screenX, t: event.timeStamp })
      while (touch.samples.length > 2 && event.timeStamp - touch.samples[0].t > 100) touch.samples.shift()
    }
    touch.last = a
  }

  const onEnd = event => {
    const t = touch
    if (!t || event.touches.length) return
    touch = null
    if (t.mode === 'zoom') return commitZoom(t)
    if (t.mode !== 'page') return
    const offset = t.last.screenX - t.x
    const first = t.samples[0], last = t.samples[t.samples.length - 1]
    const speed = last.t > first.t ? (last.x - first.x) / (last.t - first.t) : 0
    let dir = 0
    if (Math.abs(speed) > FLICK) dir = Math.sign(offset) === -Math.sign(speed) ? 0 : Math.sign(speed)
    else if (Math.abs(offset) > host.clientWidth * TURN) dir = Math.sign(offset)
    // Finger nach rechts zeigt die linke Seite
    if (dir) slide(-dir, offset)
    else animateOffset(offset, 0)
  }

  /** Nach dem Zoomen die Seite in der neuen Größe zeichnen, damit sie scharf ist */
  const commitZoom = t => {
    const k = t.scale / t.zoom
    const { x, y } = t.focus
    const end = t.end ?? t.mid
    setOffset(0)
    if (t.scale <= 1.01) return restore()
    zoom = t.scale
    host.setAttribute('zoom', String(base * zoom))
    host.scrollTo(
      (t.left + x) * k - x - (end.x - t.mid.x),
      (t.top + y) * k - y - (end.y - t.mid.y),
    )
  }

  // Zoomen am PC: Touchpad-Spreizen kommt als Mausrad mit Strg (Safari: eigene Gesten).
  // Während der Geste wird nur vorgeschaut (wie beim Spreizen mit den Fingern),
  // gezeichnet wird erst, wenn sie zur Ruhe kommt.
  let pinch = null
  let settle = 0

  const pinchStart = event => {
    if (zoom === 1) base = host.renderScale || 1
    const rect = host.getBoundingClientRect()
    const offset = screenOffset(event, event)
    const at = { x: event.screenX, y: event.screenY }
    pinch = {
      zoom, scale: zoom, mid: at,
      focus: { x: at.x - offset.x - rect.left, y: at.y - offset.y - rect.top },
      left: host.scrollLeft, top: host.scrollTop,
    }
  }

  const pinchTo = scale => {
    pinch.scale = Math.min(MAX_ZOOM, Math.max(1, scale))
    const { x, y } = pinch.focus
    setOffset(0, 0, pinch.scale / pinch.zoom, `${x}px ${y}px`)
  }

  const pinchEnd = () => {
    const t = pinch
    pinch = null
    if (t) commitZoom(t)
  }

  const onWheel = event => {
    if (!event.ctrlKey || sliding) return
    event.preventDefault()
    if (!pinch) pinchStart(event)
    pinchTo(pinch.scale * Math.exp(-event.deltaY * 0.01))
    clearTimeout(settle)
    settle = setTimeout(pinchEnd, WHEEL_SETTLE_MS)
  }

  const onGestureStart = event => {
    event.preventDefault()
    if (!sliding) pinchStart(event)
  }
  const onGestureChange = event => {
    event.preventDefault()
    if (pinch) pinchTo(pinch.zoom * event.scale)
  }

  /** Touch-, Mausrad- und Gesten-Ereignisse eines Dokuments (Seitenrahmen oder Rand daneben) übernehmen */
  const attach = target => {
    target.addEventListener('touchstart', onStart, { passive: true })
    target.addEventListener('touchmove', onMove, { passive: false })
    target.addEventListener('touchend', onEnd)
    target.addEventListener('touchcancel', onEnd)
    target.addEventListener('wheel', onWheel, { passive: false })
    target.addEventListener('gesturestart', onGestureStart)
    target.addEventListener('gesturechange', onGestureChange)
    target.addEventListener('gestureend', pinchEnd)
  }

  host.style.touchAction = 'none'
  attach(host)
  return {
    attach: doc => {
      doc.documentElement.style.touchAction = 'none'
      attach(doc)
    },
    slide,
    reset,
  }
}

// Long-Strip: senkrecht scrollt der Browser selbst, zwei Finger zoomen die Bildbreite.
export function stripZoom(strip) {
  let zoom = 1
  let pinch = null
  strip.style.touchAction = 'pan-x pan-y'
  const apply = () => {
    for (const img of strip.children) {
      img.style.width = `${zoom * 100}%`
      img.style.maxWidth = `${zoom * 960}px`
    }
  }
  strip.addEventListener('touchstart', event => {
    const [a, b] = event.touches
    if (!b) return
    pinch = { dist: distance(a, b), zoom, x: (a.clientX + b.clientX) / 2, y: (a.clientY + b.clientY) / 2 }
  }, { passive: true })
  strip.addEventListener('touchmove', event => {
    const [a, b] = event.touches
    if (!pinch || !b) return
    event.preventDefault()
    zoomTo(pinch.zoom * distance(a, b) / pinch.dist, pinch.x, pinch.y)
  }, { passive: false })
  strip.addEventListener('touchend', event => { if (event.touches.length < 2) pinch = null })
  // Touchpad-Spreizen und Strg + Mausrad am PC, um die Stelle unter dem Mauszeiger
  strip.addEventListener('wheel', event => {
    if (!event.ctrlKey) return
    event.preventDefault()
    const rect = strip.getBoundingClientRect()
    zoomTo(zoom * Math.exp(-event.deltaY * 0.01), event.clientX - rect.left, event.clientY - rect.top)
  }, { passive: false })
  /** Neue Bildbreite; der Punkt (x, y) im Streifen bleibt an seiner Stelle */
  function zoomTo(scale, x, y) {
    const next = Math.min(MAX_ZOOM, Math.max(1, scale))
    const k = next / zoom
    const left = (strip.scrollLeft + x) * k - x
    const top = (strip.scrollTop + y) * k - y
    zoom = next
    apply()
    strip.scrollTo(left, top)
  }
}
