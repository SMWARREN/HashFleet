import React from 'react'
import ReactDOM from 'react-dom/client'
import SiteEntry from './SiteEntry'
import { resolveSiteRoute } from './lib/routes'
import './styles.css'
import './home-refresh.css'

function dismissLaunchScreen() {
  const splash = document.getElementById('site-launch')
  if (!splash || splash.classList.contains('site-launch--ready')) return
  splash.setAttribute('aria-hidden', 'true')
  splash.classList.add('site-launch--ready')
  document.getElementById('root')?.removeAttribute('inert')
  window.setTimeout(() => splash.remove(), 180)
}

function Website() {
  React.useLayoutEffect(() => {
    if (resolveSiteRoute(window.location.pathname).kind === 'unavailable') {
      dismissLaunchScreen()
      return
    }

    let dismissTimer: number | undefined
    const onLoad = () => {
      const splashMinimumDuration = 2_500
      const firstPaint = performance.getEntriesByName('first-contentful-paint')[0]?.startTime ?? 0
      const timeRemaining = Math.max(0, firstPaint + splashMinimumDuration - performance.now())
      dismissTimer = window.setTimeout(dismissLaunchScreen, timeRemaining)
    }

    if (document.readyState === 'complete') onLoad()
    else window.addEventListener('load', onLoad, { once: true })
    return () => {
      window.removeEventListener('load', onLoad)
      window.clearTimeout(dismissTimer)
    }
  }, [])

  return <SiteEntry />
}

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode><Website /></React.StrictMode>,
)
