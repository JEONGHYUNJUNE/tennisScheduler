// Browser/PWA lifecycle events overlap. Coalesce duplicates but always track a hidden -> visible return.
export function trackAppOpens({ documentTarget, windowTarget, record, now = Date.now }) {
  let lastAttempt = -Infinity
  let wasHidden = documentTarget.visibilityState === 'hidden'
  const send = (force = false) => {
    if (documentTarget.visibilityState === 'hidden') return
    if (!force && now() - lastAttempt < 1500) return
    lastAttempt = now()
    Promise.resolve().then(record).catch(() => { lastAttempt = -Infinity })
  }
  const onVisibility = () => {
    if (documentTarget.visibilityState === 'hidden') { wasHidden = true; return }
    const force = wasHidden
    wasHidden = false
    send(force)
  }
  const onOpen = () => send()
  send()
  documentTarget.addEventListener('visibilitychange', onVisibility)
  windowTarget.addEventListener('pageshow', onOpen)
  windowTarget.addEventListener('focus', onOpen)
  windowTarget.addEventListener('online', onOpen)
  return () => {
    documentTarget.removeEventListener('visibilitychange', onVisibility)
    windowTarget.removeEventListener('pageshow', onOpen)
    windowTarget.removeEventListener('focus', onOpen)
    windowTarget.removeEventListener('online', onOpen)
  }
}
