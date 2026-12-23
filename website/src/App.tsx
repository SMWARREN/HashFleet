import { useEffect, useRef, useState } from 'react'
import type { KeyboardEvent } from 'react'
import { IPhoneDemo, MacDemo, StatusDot } from './components/AppDemos'
import WatchDemo, { WatchPreview } from './components/WatchDemo'
import HashChart from './components/HashChart'
import Icon from './components/Icon'
import type { IconName } from './components/Icon'
import TerminalDemo from './components/TerminalDemo'
import SupportSection from './components/SupportSection'
import DownloadOptions from './components/DownloadOptions'
import { downloadFragment, privacyFragment, resolveSiteDialog } from './lib/routes'
import { demoMiners, summarizeFleet } from './lib/demo'
import { resolveReleaseLinks } from './lib/releases'
import { minerCompatibility } from './lib/minerCompatibility'
import { captureFor } from './lib/nativeScreens'

type Platform = 'mac' | 'iphone' | 'watch' | 'terminal'
type DialogName = 'download' | 'privacy' | null
const platforms: { id: Platform, label: string, icon: IconName, caption: string }[] = [
  { id: 'mac', label: 'Mac app', icon: 'mac', caption: 'A proper workspace for your entire fleet.' },
  { id: 'iphone', label: 'iPhone app', icon: 'phone', caption: 'Your miners, just a glance away.' },
  { id: 'watch', label: 'Apple Watch', icon: 'watch', caption: 'A native, timestamped look at your fleet, right on your wrist.' },
  { id: 'terminal', label: 'Terminal', icon: 'terminal', caption: 'Straight to the signal. No clicks required.' },
]

const demoHints = {
  mac: 'Click an outlined sidebar item or choose a captured screen.',
  iphone: 'Open the outlined Fleet Menu or choose a captured screen.',
  watch: 'Choose a Watch screen or follow an outlined navigation button.',
  terminal: 'Type a command and press Enter.',
}

const releaseLinks = resolveReleaseLinks({
  mac: import.meta.env.VITE_MAC_DOWNLOAD_URL,
  macAppStore: import.meta.env.VITE_MAC_APP_STORE_URL,
  ios: import.meta.env.VITE_IOS_DOWNLOAD_URL,
  cli: import.meta.env.VITE_CLI_DOWNLOAD_URL,
  source: import.meta.env.VITE_SOURCE_URL,
})
const sourceUrl = releaseLinks.source
const previewTotals = summarizeFleet(demoMiners)
function Brand() {
  return <a className="brand" href="#top" aria-label="Hash Fleet home"><img src="/images/brand.png" alt="" width="42" height="42" /><span>Hash<span className="brand-light">Fleet</span><i className="brand-period">.</i></span></a>
}

function Dialog({ name, onClose }: Readonly<{ name: Exclude<DialogName, null>, onClose: () => void }>) {
  const ref = useRef<HTMLDialogElement>(null)
  useEffect(() => {
    const dialog = ref.current
    if (!dialog) return
    if (!dialog.open) dialog.showModal()
    const handleBackdrop = (event: MouseEvent) => {
      if (event.target === dialog) close()
    }
    dialog.addEventListener('click', handleBackdrop)
    return () => dialog.removeEventListener('click', handleBackdrop)
  }, [])
  function close() {
    if (ref.current?.open) ref.current.close()
    else onClose()
  }
  function containTabFocus(event: KeyboardEvent<HTMLDialogElement>) {
    if (event.key !== 'Tab') return
    const controls = [...event.currentTarget.querySelectorAll<HTMLElement>('button, a[href], input, select, textarea, [tabindex]')]
      .filter(control => control.tabIndex >= 0 && !control.matches(':disabled') && control.getClientRects().length > 0)
    const first = controls[0]
    const last = controls.at(-1)
    if (!first || (event.shiftKey ? document.activeElement === first : document.activeElement === last)) {
      event.preventDefault()
      const next = event.shiftKey ? last : first
      next?.focus()
    }
  }
  return <dialog ref={ref} className={`site-dialog${name === 'download' ? ' site-dialog--download' : ''}`} onClose={onClose} onKeyDown={containTabFocus} aria-labelledby="dialog-title">
    <div className="dialog-content"><button className="dialog-close icon-button" onClick={close} aria-label="Close dialog" autoFocus><Icon name="close" /></button>
      {name === 'download' ? <DownloadOptions links={releaseLinks} /> : <>
        <img className="dialog-brand" src="/images/brand.png" alt="" width="64" height="64" />
        <span className="eyebrow">PRIVACY, NOT PROMISES</span><h2 id="dialog-title">Your fleet stays yours.</h2>
        <div className="privacy-copy"><h3>This website</h3><p>The native-screen walkthroughs and terminal demo use fictional readings and run in your browser. Native images are captured screens with tour navigation, not a native app stream. They do not discover, connect to, or change miners. There are no analytics scripts, advertising, cookies, account forms, or telemetry uploads in this website. Your demo choices are not persisted.</p><p>The hosting provider may process standard request logs such as IP addresses to deliver the website. Visiting external release or repository links follows the destination's privacy policy.</p><h3>The native apps</h3><p>Hash Fleet stores fleet configuration locally and connects directly to the miners you add. Optional public chain and pool services can be disabled. Logs and raw miner responses may contain sensitive information, so review them before sharing.</p><p>Optional scheduled push checks are off by default and controlled inside the iPhone and Mac apps, not this website. When configured and enabled, the scheduling service receives a push token, opaque miner IDs, switches and intervals. Miner names, LAN addresses and readings stay on your device. A bundled notification extension attempts a short local check after an Apple push. Delivery and local-network access are best effort, not continuous monitoring or guaranteed hourly updates. No separate companion app is required.</p><h3>Your connection</h3><p>Miner HTTP APIs are generally plaintext local-network endpoints. Use a trusted VPN for remote access. Never port-forward a miner to the public internet.</p><h3>Contact and privacy requests</h3><p>For app support, privacy questions or data-removal requests, contact Sean Warren at <a href="mailto:support@hashfleet.app">support@hashfleet.app</a>. Email contains the information you choose to send. Do not include passwords, private keys or unredacted miner logs.</p><p><a href="/support/">Technical support and contact details</a></p></div>
      </>}
    </div>
  </dialog>
}

const iphoneHeroCapture = 'ios-fleet-full'

function HeroScene({ explore }: Readonly<{ explore: (platform: Platform) => void }>) {
  const mac = captureFor('mac-overview')
  const phone = captureFor(iphoneHeroCapture)

  return <div className="hero-scene" aria-label="Hash Fleet on Mac, iPhone, Apple Watch, and Terminal">
    <div className="hero-devices">
      <div className="hero-mac"><img src={mac.src} alt="Hash Fleet dashboard on Mac" width={mac.width} height={mac.height} /></div>
      <button className="hero-phone" onClick={() => explore('iphone')} aria-label="Explore the captured iPhone screens">
        <span className="hero-phone-screen"><img src={phone.src} alt="Hash Fleet Full View dashboard on iPhone" width={phone.width} height={phone.height} /></span>
      </button>
      <button className="hero-watch" onClick={() => explore('watch')} aria-label="Explore the captured Apple Watch screens"><WatchPreview /></button>
    </div>
    <button className="hero-terminal" onClick={() => explore('terminal')} aria-label="Open the browser CLI demo">
      <span className="mini-terminal-chrome"><span className="traffic-lights" aria-hidden="true"><i /><i /><i /></span><span>hashfleet · zsh</span><span>SAMPLE</span></span>
      <span className="mini-command"><span>❯</span> hashfleet status</span>
    </button>
    <span className="hero-bitsy"><img src="/images/bitsy-wave.webp" alt="Bitsy waving" width="384" height="384" decoding="async" /></span>
  </div>
}

const faqs: ReadonlyArray<{ question: string, answer: string, link?: { href: string, label: string } }> = [
  {
    question: 'Which miners can I use with Hash Fleet?',
    answer: 'Hash Fleet supports compatible Bitaxe, Naja, NerdQAxe, Canaan Avalon, and Hammer ThorOS miners, along with other firmware listed in the User Guide. Braiins and LuxOS support monitoring only. Readings and controls depend on the miner, firmware, and installed app version.',
    link: { href: '/guide/#compatibility', label: 'See supported miners and firmware' },
  },
  { question: 'Is this a real app, or just a website?', answer: 'The product is a native SwiftUI app for iPhone, iPad, and Mac, plus a Mac command-line tool with a live dashboard and reviewed miner settings. The Mac, iPhone and Apple Watch walkthroughs use lossless captures from the actual apps, with clickable navigation between captured screens. They are not native apps running in your browser. The terminal uses output captured from the real CLI against synthetic local fixtures. All displayed miner readings are fictional sample data.' },
  { question: 'Does it need a cloud account or subscription?', answer: 'Hash Fleet is 100% free and open source under the GPL-3.0 license. Optional tips support development and unlock no features. No Hash Fleet account, subscriptions, analytics, or hosted telemetry backend are required by the native app. Your configured fleet lives locally. Optional public chain and pool statistics can be disabled for local-only operation.' },
  { question: 'Can I check my miners away from home?', answer: 'Yes, through a private VPN such as Tailscale. Never port-forward a miner API to the internet. Hash Fleet has no cloud relay. We validated a setup where a small ESP32-S3 board at home joins Tailscale and forwards only your miners’ addresses, so the app keeps using their normal home addresses over cellular. The open-source firmware and step-by-step setup are on GitHub.', link: { href: 'https://github.com/SMWARREN/HashFleet/blob/main/docs/REMOTE-ACCESS-TAILSCALE.md', label: 'Remote access setup guide' } },
  { question: 'Does the iPhone app monitor continuously in the background?', answer: 'No. iOS may delay or skip best-effort background checks. Widgets and Live Activities show timestamped snapshots, not uninterrupted live monitoring while the app is suspended.' },
  { question: 'What can I do on Apple Watch?', answer: 'The native Watch app shows a timestamped fleet summary and individual miner details. It supports local-network discovery and manual setup on the Watch. You can optionally import miner names and local addresses from the iPhone app, with confirmation on the Watch. Readings come directly from miners while the Watch app is active, not from the iPhone or continuous background monitoring. The Watch walkthrough uses current native captures with fictional readings. It cannot scan your network or connect to your Watch. Requires watchOS 26.5 or later.' },
  { question: 'Which native features are not in this browser preview?', answer: 'The native apps include device connections, confirmed hardware operations, local notifications, best-effort background refresh, and platform integrations such as widgets, Live Activities, and Shortcuts. The website only navigates captured native screens and simulates allowlisted CLI commands. Native switches, add-miner, refresh, export, and hardware controls visible in images are not running here. No miner discovery, notifications, file exports, or hardware requests occur.' },
  { question: 'Will trying this demo change my miners?', answer: 'Never. This website has no connection to your mining hardware. The real app and CLI require review and confirmation before changing device settings. The CLI walkthrough here uses its read-only demo mode. Firmware upgrades, pool changes, and manual tuning still require hardware-specific care and can interrupt mining or damage a device.' },
]

export default function App({ initialPlatform = 'mac', startAtDemo = false }: Readonly<{ initialPlatform?: Platform, startAtDemo?: boolean }>) {
  const [platform, setPlatform] = useState<Platform>(initialPlatform)
  const [iPhoneHeroVisits, setIPhoneHeroVisits] = useState(0)
  const [showTargets, setShowTargets] = useState(true)
  const walkthroughOutlines = { showTargets, onToggleTargets: () => setShowTargets(value => !value) }
  const [menuOpen, setMenuOpen] = useState(false)
  const [dialog, setDialog] = useState<DialogName>(() => typeof window === 'undefined' ? null : resolveSiteDialog(window.location.hash))
  const [theme, setTheme] = useState<'dark' | 'light'>('dark')
  const menuButton = useRef<HTMLButtonElement>(null)
  const mainNavigation = useRef<HTMLElement>(null)
  const focusMobileNavigation = useRef(false)
  const demoRef = useRef<HTMLElement>(null)
  const tabRefs = useRef<(HTMLButtonElement | null)[]>([])
  const dialogInvoker = useRef<HTMLElement | null>(null)

  useEffect(() => {
    if (!menuOpen) return
    if (focusMobileNavigation.current) {
      mainNavigation.current?.querySelector('a')?.focus()
      focusMobileNavigation.current = false
    }
    const closeOnEscape = (event: globalThis.KeyboardEvent) => {
      if (event.key !== 'Escape' || event.defaultPrevented) return
      setMenuOpen(false)
      menuButton.current?.focus()
    }
    document.addEventListener('keydown', closeOnEscape)
    return () => document.removeEventListener('keydown', closeOnEscape)
  }, [menuOpen])
  useEffect(() => { document.documentElement.dataset.theme = theme }, [theme])
  useEffect(() => {
    function syncDialogFragment() {
      const linkedDialog = resolveSiteDialog(window.location.hash)
      if (linkedDialog) {
        if (document.activeElement instanceof HTMLElement && !document.activeElement.closest('.site-dialog')) {
          dialogInvoker.current = document.activeElement
        }
        setDialog(linkedDialog)
      } else {
        setDialog(null)
      }
    }
    window.addEventListener('hashchange', syncDialogFragment)
    return () => window.removeEventListener('hashchange', syncDialogFragment)
  }, [])
  useEffect(() => {
    if (!startAtDemo) return
    const frame = requestAnimationFrame(() => demoRef.current?.scrollIntoView({ behavior: 'instant', block: 'start' }))
    return () => cancelAnimationFrame(frame)
  }, [startAtDemo])
  function openDialog(name: Exclude<DialogName, null>) {
    dialogInvoker.current = document.activeElement instanceof HTMLElement ? document.activeElement : null
    const fragment = name === 'privacy' ? privacyFragment : downloadFragment
    if (window.location.hash !== fragment) {
      window.history.pushState(null, '', fragment)
    }
    setDialog(name)
  }
  function closeDialog() {
    const invoker = dialogInvoker.current
    if (resolveSiteDialog(window.location.hash)) {
      window.history.replaceState(null, '', window.location.pathname + window.location.search)
    }
    setDialog(null)
    requestAnimationFrame(() => {
      if (invoker?.isConnected && document.activeElement === document.body) invoker.focus()
    })
  }
  function explore(next: Platform = 'mac') {
    if (next === 'iphone') setIPhoneHeroVisits(visits => visits + 1)
    setPlatform(next)
    tabRefs.current[platforms.findIndex(item => item.id === next)]?.focus({ preventScroll: true })
    demoRef.current?.scrollIntoView({ behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth', block: 'start' })
  }
  function tabKeyboard(event: KeyboardEvent<HTMLButtonElement>, index: number) {
    let next: number
    if (event.key === 'ArrowRight') next = (index + 1) % platforms.length
    else if (event.key === 'ArrowLeft') next = (index + platforms.length - 1) % platforms.length
    else if (event.key === 'Home') next = 0
    else if (event.key === 'End') next = platforms.length - 1
    else return
    event.preventDefault()
    setPlatform(platforms[next].id)
    tabRefs.current[next]?.focus()
  }

  return <>
    <a className="skip-link" href="#main">Skip to content</a>
    <header className="site-header" id="top">
      <div className="container header-inner">
        <Brand />
        <nav id="site-navigation" ref={mainNavigation} className={menuOpen ? 'main-nav is-open' : 'main-nav'} aria-label="Main navigation">
          <a href="#features" onClick={() => setMenuOpen(false)}>Features</a>
          <a href="#demo" onClick={() => setMenuOpen(false)}>Try the demo</a>
          <a href="/guide/" onClick={() => setMenuOpen(false)}>User Guide</a>
          <a href="#faq" onClick={() => setMenuOpen(false)}>FAQ</a>
          <a href="#support" onClick={() => setMenuOpen(false)}>Support</a>
        </nav>
        <div className="header-actions">
          <button className="icon-button theme-toggle" aria-label={`Switch to ${theme === 'dark' ? 'light' : 'dark'} theme`} aria-pressed={theme === 'light'} onClick={() => setTheme(theme === 'dark' ? 'light' : 'dark')}><Icon name={theme === 'dark' ? 'sun' : 'moon'} size={18} /></button>
          <button className="button button-nav" onClick={() => openDialog('download')}>Get Hash Fleet</button>
          <button ref={menuButton} className="icon-button mobile-menu" onClick={event => {
            focusMobileNavigation.current = !menuOpen && event.detail === 0
            setMenuOpen(!menuOpen)
          }} aria-label={menuOpen ? 'Close navigation' : 'Open navigation'} aria-controls="site-navigation" aria-expanded={menuOpen}><Icon name={menuOpen ? 'close' : 'menu'} /></button>
        </div>
      </div>
    </header>
    <main id="main">
      <section className="hero-section">
        <div className="hero container">
          <div className="hero-copy">
            <p className="hero-kicker">Hash Fleet <span aria-hidden="true">/</span> Miner monitor</p>
            <h1>Your miners.<br /><span>One view.</span></h1>
            <p className="hero-description">See hashrate, temperatures, and fan speeds across your fleet.</p>
            <p className="hero-description-secondary">Free, open-source monitoring for Bitaxe, Avalon, Hammer ThorOS, and other compatible miners.</p>
            <div className="hero-actions">
              <button className="button button-primary" onClick={() => openDialog('download')}>Get the app</button>
              <button className="button button-text" onClick={() => explore('mac')}>Take it for a spin</button>
            </div>
            {releaseLinks.macAppStore && <a className="text-link hero-mac-release" href={releaseLinks.macAppStore} target="_blank" rel="noopener noreferrer">Now on the Mac App Store <Icon name="external" size={14} /></a>}
          </div>
          <HeroScene explore={explore} />
        </div>
      </section>
      <section className="compatibility-strip container" id="miners" aria-labelledby="supported-miners-title">
        <div className="compatibility-heading">
          <h2 id="supported-miners-title">Supported miners</h2>
          <a className="text-link" href="/guide/#compatibility">Check miner compatibility <Icon name="arrow" size={16} /></a>
        </div>
        <ul className="compatibility-list">
          {minerCompatibility.map(miner => <li key={miner.name}>{miner.name}</li>)}
        </ul>
        <p className="compatibility-note">Controls vary by firmware and model. Braiins and LuxOS support monitoring only.</p>
      </section>
      <section className="features-section container" id="features"><div className="section-heading"><div><span className="eyebrow">LESS FRICTION. MORE SIGNAL.</span><h2>Mining metrics.<br />{' '}<span>Whole-fleet clarity.</span></h2></div><p>From a single miner on your desk to a mixed fleet.<br />{' '}Keep the important things in view, not in twenty browser tabs.</p></div><div className="feature-grid"><article className="feature-card feature-card-large"><div className="feature-copy"><span className="feature-icon"><Icon name="chart" size={24} /></span><h3>Every miner.<br />{' '}One clear picture.</h3><p>Hashrate, temperatures, reported power, shares, and uptime. See the fleet, then go deep on any device.</p><button className="text-link" onClick={() => explore('mac')}>Explore the workspace <Icon name="arrow" size={17} /></button></div><div className="feature-visual"><div className="visual-label"><StatusDot />SAMPLE FLEET</div><strong>{previewTotals.sha256.toFixed(2)} <span>TH/s</span></strong><HashChart range="1h" mini /><div className="visual-footer"><span>{demoMiners.length} ASICs</span><span>{previewTotals.reportedPower.toFixed(0)} W reported</span></div></div></article><article className="feature-card"><span className="feature-icon"><Icon name="shield" size={24} /></span><h3>Your data stays<br />{' '}on your side.</h3><p>No Hash Fleet account. No telemetry backend. Direct connections to the miners you choose.</p><span className="feature-footnote"><Icon name="wifi" size={15} /> Local network. Your rules.</span></article><article className="feature-card"><span className="feature-icon"><Icon name="terminal" size={24} /></span><h3>For the command-line<br />{' '}kind of person.</h3><p>One read-only command for fleet status. A clean table with best shares, detailed diagnostics, or structured JSON for your scripts.</p><button className="feature-code" onClick={() => explore('terminal')}><span>❯</span> hashfleet status <Icon name="arrow" size={15} /></button></article></div></section>
      <section className="demo-section" id="demo" ref={demoRef}>
        <div className="container">
          <div className="demo-section-heading"><span className="eyebrow">NATIVE APP WALKTHROUGHS</span><h2>Your mining fleet.<br className="mobile-break" /> Four ways in.</h2><p>Real native screens. Actual CLI output. Fictional miners.</p></div>
          <div className="platform-tabs" role="tablist" aria-label="Choose a product demo">
            {platforms.map((item, index) => <button ref={node => { tabRefs.current[index] = node }} id={`tab-${item.id}`} key={item.id} role="tab" aria-selected={platform === item.id} aria-controls={`panel-${item.id}`} tabIndex={platform === item.id ? 0 : -1} onKeyDown={event => tabKeyboard(event, index)} onClick={() => setPlatform(item.id)} className={platform === item.id ? 'is-active' : ''}><Icon name={item.icon} size={18} />{item.label}</button>)}
          </div>
          {platforms.map(item => <div key={item.id} id={`panel-${item.id}`} role="tabpanel" aria-labelledby={`tab-${item.id}`} hidden={platform !== item.id} className={`demo-panel demo-panel--${item.id}`}>
            {{ mac: <MacDemo outlineControls={walkthroughOutlines} />, iphone: <div className="iphone-stage"><div className="iphone-stage-copy"><span className="platform-number">02 / IPHONE</span><h3>A pocket-sized<br />{' '}<span>peace of mind.</span></h3><p>Follow the native Fleet Menu.<br />{' '}Inspect the real cards and detail screens.</p><ul><li><Icon name="check" size={17} /> Native, glanceable fleet overview</li><li><Icon name="check" size={17} /> Clear readings, honest missing data</li><li><Icon name="check" size={17} /> Built for iPhone and iPad</li></ul><span className="stage-note"><Icon name="shield" size={16} /> Captured native screens with clickable tour navigation.</span></div><IPhoneDemo key={iPhoneHeroVisits} initialScreen={iPhoneHeroVisits ? iphoneHeroCapture : undefined} outlineControls={walkthroughOutlines} /></div>, watch: <WatchDemo outlineControls={walkthroughOutlines} />, terminal: <div className="terminal-stage"><div className="terminal-stage-header"><div><span className="platform-number">04 / TERMINAL</span><h3>No mouse. No mystery.</h3></div><p>Type <code>hashfleet watch --demo</code><br />{' '}to explore with keys or buttons.</p></div><TerminalDemo /></div> }[item.id]}
          </div>)}
          <div className="demo-caption"><span><Icon name="shield" size={15} /> SAFE TO EXPLORE</span><p>{platforms.find(item => item.id === platform)?.caption} All readings are simulated. No real miners are connected.</p><span className="demo-caption-hint">{platform === 'terminal' || showTargets ? demoHints[platform] : 'Choose a capture or turn on Clickable areas.'}</span></div>
        </div>
      </section>
      <section className="principles-section container" id="principles"><div className="principles-art"><div className="art-halo" /><img src="/images/miner.png" alt="Hash Fleet's gold and graphite miner artwork" width="640" height="640" loading="lazy" /><span className="art-caption"><span className="caption-line" />MADE FOR THE HARDWARE YOU OWN</span></div><div className="principles-copy"><span className="eyebrow">NOT ANOTHER CLOUD DASHBOARD.</span><h2>Built for miners.<br />{' '}<span>Not for mining<br />{' '}your data.</span></h2><p>Your hardware is personal. The software you use to watch it should respect that.</p><div className="principle-row"><span>01</span><div><h3>Native where it matters.</h3><p>SwiftUI on Apple platforms. A focused CLI on your Mac. Each feels right where you use it.</p></div></div><div className="principle-row"><span>02</span><div><h3>Clear about what it knows.</h3><p>Missing sensors and stale snapshots stay visibly labeled in the real app. Captured timestamps and sample assumptions are not live fleet readings.</p></div></div><div className="principle-row"><span>03</span><div><h3>You stay in control.</h3><p>Read-only monitoring first. Explicit confirmation for changes. No surprise tuning or firmware updates.</p></div></div></div></section>
      <section className="faq-section container" id="faq"><div><span className="eyebrow">A FEW THINGS WORTH KNOWING</span><h2>Hash Fleet FAQ.<br />{' '}<span>Straight answers.</span></h2></div><div className="faq-list">{faqs.map((faq, index) => <details key={faq.question}><summary><span className="faq-number">0{index + 1}</span><span>{faq.question}</span><Icon name="plus" size={18} /></summary><p>{faq.answer}{faq.link ? <>{' '}<a href={faq.link.href} target="_blank" rel="noopener noreferrer">{faq.link.label} <Icon name="external" size={13} /></a></> : null}</p></details>)}</div></section>
      <SupportSection />
      <section className="final-cta container" aria-labelledby="download-heading">
        <span className="download-bitsy"><img src="/images/bitsy-celebrate.webp" alt="Bitsy celebrating" width="328" height="328" loading="lazy" decoding="async" /></span>
        <div className="final-cta-copy">
          <span className="eyebrow">THE FLEET IS YOURS.</span>
          <h2 id="download-heading">Download Hash Fleet.</h2>
          <p>Less tab juggling. More time for everything else.</p>
          <button className="button button-primary" onClick={() => openDialog('download')}>Get Hash Fleet <Icon name="arrow-up" size={18} /></button>
          <span className="cta-availability">iPhone & iPad · Native Mac · Terminal <span>Choose your platform and download channel.</span></span>
        </div>
      </section>
    </main>
    <footer className="site-footer container"><div className="footer-main"><Brand /><span>Your hash. Your hardware.</span><nav aria-label="Footer navigation"><button onClick={() => openDialog('privacy')}>Privacy</button><a href="/guide/">User Guide</a><a href="/support/">Help & contact</a><a href="#faq">Compatibility & safety</a><a href="#support">Support</a>{sourceUrl ? <a href={sourceUrl} target="_blank" rel="noopener noreferrer">Source <Icon name="external" size={13} /></a> : <button onClick={() => openDialog('download')}>Open source <Icon name="external" size={13} /></button>}</nav></div><div className="footer-bottom"><span>© 2026 Hash Fleet. Made for the independent miner.</span><span>Independent project. Not affiliated with Apple, Bitaxe, or the miners' manufacturers.</span><span className="footer-domain">HASHFLEET.APP <span className="kicker-dot" /></span></div></footer>
    {dialog && <Dialog name={dialog} onClose={closeDialog} />}
  </>
}
