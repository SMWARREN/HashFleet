import { useEffect, useState } from 'react'
import Icon from './Icon'
import MinerCompatibility from './MinerCompatibility'
import captureIndex from '../lib/user-guide.json'

type Device = 'iphone' | 'ipad' | 'mac' | 'watch'
type Appearance = 'light' | 'dark'
type Capture = { device: Device, appearance: Appearance | 'default', file: string, directory?: 'native' | 'watch', width: number, height: number }
type GuideScreen = { id: string, title: string, steps: Partial<Record<Device, string[]>>, captures: Capture[] }
type GuideSection = { id: string, title: string, screens: GuideScreen[] }

const sections = captureIndex as GuideSection[]
const devices = [
  { id: 'iphone', name: 'iPhone', icon: 'phone' },
  { id: 'ipad', name: 'iPad', icon: 'tablet' },
  { id: 'mac', name: 'Mac', icon: 'mac' },
  { id: 'watch', name: 'Apple Watch', icon: 'watch' },
] as const
const defaultScreen = 'welcome-and-empty-fleet'

function getScreenAnchor() {
  const anchor = window.location.hash.slice(1)
  return sections.some(section => section.screens.some(screen => screen.id === anchor)) ? anchor : null
}

function openCompatibility() {
  const details = document.getElementById('compatibility')
  if (details instanceof HTMLDetailsElement) details.open = true
}

function ScreenPicture({ screen, device, appearance }: Readonly<{
  screen: GuideScreen, device: typeof devices[number], appearance: Appearance,
}>) {
  const steps = screen.steps[device.id]
  if (!steps) return null

  const captures = screen.captures.filter(capture => capture.device === device.id)
  const capture = captures.find(item => item.appearance === appearance) ?? captures[0]
  const source = capture ? `/images/${capture.directory ?? 'guide'}/${capture.file}` : undefined
  const appearanceLabels = { default: 'Captured appearance', light: 'Light appearance', dark: 'Dark appearance' }
  const alt = `${screen.title} in Hash Fleet on ${device.name}`
  const appearanceSuffix = capture && capture.appearance !== 'default' ? ` in ${capture.appearance} appearance` : ''

  return <section className={`guide-device guide-device--${device.id}`} aria-label={`${screen.title} on ${device.name}`}>
    <h4><Icon name={device.icon} size={18} />{device.name}</h4>
    <ol className="guide-steps" aria-label={`Steps on ${device.name}`}>
      {steps.map((step, index) => <li key={`${index}-${step}`}>{step}</li>)}
    </ol>
    {capture ? <figure>
      <a className="guide-picture" href={source} target="_blank" rel="noreferrer"
        aria-label={`Open full-size ${screen.title} screenshot on ${device.name}`}>
        <img src={source} width={capture.width} height={capture.height}
          alt={alt + appearanceSuffix}
          loading="lazy" decoding="async" />
      </a>
      <figcaption>{appearanceLabels[capture.appearance]}<a href={source} target="_blank" rel="noreferrer">Open image <Icon name="external" size={13} /></a></figcaption>
    </figure> : <p className="guide-missing">Screenshot unavailable for {device.name}.</p>}
  </section>
}

export default function UserGuide() {
  const [query, setQuery] = useState('')
  const [selectedDevice, setSelectedDevice] = useState<Device | 'all'>('all')
  const [appearance, setAppearance] = useState<Appearance>(() => window.matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark')
  const [expanded, setExpanded] = useState<string | null>(() => getScreenAnchor() ?? defaultScreen)

  useEffect(() => {
    const preference = window.matchMedia('(prefers-color-scheme: light)')
    const syncTheme = () => { document.documentElement.dataset.theme = preference.matches ? 'light' : 'dark' }
    syncTheme()
    preference.addEventListener('change', syncTheme)
    return () => preference.removeEventListener('change', syncTheme)
  }, [])

  useEffect(() => {
    const followAnchor = () => {
      if (window.location.hash === '#compatibility') {
        openCompatibility()
        requestAnimationFrame(() => document.getElementById('compatibility')?.scrollIntoView({ block: 'start' }))
        return
      }
      const anchor = getScreenAnchor()
      if (!anchor) return
      if (!document.getElementById(anchor)) {
        setQuery('')
        setSelectedDevice('all')
      }
      setExpanded(anchor)
      requestAnimationFrame(() => document.getElementById(anchor)?.scrollIntoView({ block: 'start' }))
    }
    followAnchor()
    window.addEventListener('hashchange', followAnchor)
    return () => window.removeEventListener('hashchange', followAnchor)
  }, [])

  const terms = query.trim().toLocaleLowerCase().split(/\s+/).filter(Boolean)
  const visible = sections.map(section => ({
    ...section,
    screens: section.screens.filter(screen => {
      if (selectedDevice !== 'all' && !screen.steps[selectedDevice]) return false
      const text = [section.title, screen.title, ...Object.values(screen.steps).flat()].join(' ').toLocaleLowerCase()
      return terms.every(term => text.includes(term))
    }),
  })).filter(section => section.screens.length > 0)
  const count = visible.reduce((total, section) => total + section.screens.length, 0)

  return <div className="user-guide">
    <a className="skip-link" href="#main">Skip to content</a>
    <header className="site-header">
      <div className="container guide-header">
        <a className="brand" href="/" aria-label="Hash Fleet home"><img src="/images/brand.png" alt="" width="42" height="42" /><span>Hash<span className="brand-light">Fleet</span><i className="brand-period">.</i></span></a>
        <nav aria-label="Main navigation"><a href="/guide/" aria-current="page">User Guide</a><a href="/#demo">Try the demo</a><a href="/support/">Support</a></nav>
      </div>
    </header>
    <main id="main" className="container guide-main" tabIndex={-1}>
      <div className="guide-intro">
        <h1>User Guide</h1>
        <p>Find a Hash Fleet screen, follow the steps to open it, and see how it looks on your device.</p>
        <a className="guide-compatibility-link" href="#compatibility" onClick={openCompatibility}>Find your miner <Icon name="arrow" size={16} /></a>
        <div className="guide-intro-devices" aria-label="Devices covered">{devices.map(device => <span key={device.id}><Icon name={device.icon} size={16} />{device.name}</span>)}</div>
      </div>
      <div className="guide-layout">
        <div className="guide-filters">
          <div className="guide-search">
            <label htmlFor="guide-search">Search the guide</label>
            <input id="guide-search" type="search" placeholder="Try Cooling or Backup" value={query} onChange={event => setQuery(event.target.value)} />
          </div>
          <div className="guide-filter-row">
            <div className="guide-filter-set" role="group" aria-label="Filter by device">
              <button type="button" aria-pressed={selectedDevice === 'all'} onClick={() => setSelectedDevice('all')}>All devices</button>
              {devices.map(device => <button key={device.id} type="button" aria-pressed={selectedDevice === device.id} onClick={() => setSelectedDevice(device.id)}>{device.name}</button>)}
            </div>
            <div className="guide-filter-set guide-appearance" role="group" aria-label="Screenshot appearance">
              <span aria-hidden="true">Screenshots</span>
              <button type="button" aria-pressed={appearance === 'light'} onClick={() => setAppearance('light')}><Icon name="sun" size={15} />Light</button>
              <button type="button" aria-pressed={appearance === 'dark'} onClick={() => setAppearance('dark')}><Icon name="moon" size={15} />Dark</button>
            </div>
          </div>
          <p className="guide-count" role="status">{count} {count === 1 ? 'screen' : 'screens'}</p>
        </div>
        <nav className="guide-contents" aria-label="Table of contents">
          <h2>Contents</h2>
          <ul>
            <li><a href="#compatibility" onClick={openCompatibility}>Supported miners and firmware</a></li>
            {visible.map(section => <li key={section.id}><a href={`#${section.id}`}>{section.title}</a></li>)}
          </ul>
        </nav>
        <div className="guide-results">
          <MinerCompatibility />
          {count === 0 && <div className="guide-empty"><h2>No screens found</h2><p>Try a different search or select all devices.</p><button type="button" className="button button-text" onClick={() => { setQuery(''); setSelectedDevice('all') }}>Clear filters</button></div>}
          {visible.map(section => <section className="guide-section" key={section.id} id={section.id} aria-labelledby={`${section.id}-heading`}>
            <h2 id={`${section.id}-heading`}>{section.title}</h2>
            <div className="guide-list">
              {section.screens.map(screen => {
                const isExpanded = expanded === screen.id
                const screenDevices = devices.filter(device => screen.steps[device.id] && (selectedDevice === 'all' || selectedDevice === device.id))
                return <article className="guide-screen" id={screen.id} key={screen.id}>
                  <h3><button type="button" aria-expanded={isExpanded} aria-controls={`details-${screen.id}`} onClick={() => setExpanded(isExpanded ? null : screen.id)}>
                    <span>{screen.title}</span><span className="guide-screen-devices" aria-label={screenDevices.map(device => device.name).join(', ')}>{screenDevices.map(device => <Icon key={device.id} name={device.icon} size={16} />)}</span><span className="guide-expand" aria-hidden="true">{isExpanded ? '−' : '+'}</span>
                  </button></h3>
                  <div id={`details-${screen.id}`} className="guide-screen-details" hidden={!isExpanded}>
                    {isExpanded && <>
                      <div className="guide-detail-header"><p>How to open this screen</p><a href={`#${screen.id}`}>Link to this screen</a></div>
                      <div className="guide-device-grid">{screenDevices.map(device => <ScreenPicture key={device.id} screen={screen} device={device} appearance={appearance} />)}</div>
                    </>}
                  </div>
                </article>
              })}
            </div>
          </section>)}
        </div>
      </div>
    </main>
    <footer className="container guide-footer"><a href="/">Hash Fleet</a><p>Screenshots show sample fleets. Available controls can vary by device and miner firmware.</p><a href="/support/">Help & contact</a></footer>
  </div>
}
