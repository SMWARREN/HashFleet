import captures from './native-captures.json'

export type NativePlatform = 'mac' | 'iphone'
export type CaptureTarget = { target: string, label: string, x: number, y: number, width: number, height: number }
export type NativeScreen = {
  id: string
  platform: NativePlatform
  label: string
  description: string
  transcript: string
  targets: CaptureTarget[]
}

const target = (id: string, label: string, x: number, y: number, width: number, height: number): CaptureTarget => ({ target: id, label, x, y, width, height })
const macRow = (id: string, label: string, textTop: number, width = 20.8, height = 4.9) =>
  target(id, label, 1.2, textTop - 1.6, width, height)
const macOverview = macRow('mac-overview', 'Overview', 12.5)
const macEssentials = [
  macOverview,
  macRow('mac-miner', 'Little Supra', 40.4, 20.8, 6.3),
  macRow('mac-settings', 'App settings', 49.7),
]
const macEssentialsOverview = [
  macRow('mac-miner', 'Little Supra', 42.3, 23.2, 6.3),
  macRow('mac-settings', 'App settings', 52.1, 23.2),
]
const macExpanded = [
  ...macEssentials,
  macRow('mac-network', 'Network insights', 65.4),
  macRow('mac-energy', 'Energy & Efficiency', 71.3),
  macRow('mac-achievements', 'Achievements', 77.3),
  macRow('mac-reports', 'Reports & Export', 83.4),
]
const macFull = [
  macRow('mac-overview-full', 'Overview', 12.5),
  macRow('mac-miner-full', 'Little Supra', 40.4, 20.8, 6.3),
  macRow('mac-network', 'Network insights', 51.8),
  macRow('mac-energy', 'Energy & Efficiency', 57.7),
  macRow('mac-achievements', 'Achievements', 63.9),
  macRow('mac-reports', 'Reports & Export', 70),
  macRow('mac-backup', 'Backup & Restore', 79.7),
  macRow('mac-settings', 'App settings', 85.7),
  macRow('mac-about', 'About Hash Fleet', 91.6),
]
const macFullOverview = [
  macRow('mac-miner-full', 'Little Supra', 42.3, 23.2, 6.3),
  macRow('mac-network', 'Network insights', 54.5, 23.2),
  macRow('mac-energy', 'Energy & Efficiency', 60.6, 23.2),
  macRow('mac-achievements', 'Achievements', 67.0, 23.2),
  macRow('mac-reports', 'Reports & Export', 73.4, 23.2),
  macRow('mac-backup', 'Backup & Restore', 83.6, 23.2),
  macRow('mac-settings', 'App settings', 90.0, 23.2),
]
const macEmpty = [
  macOverview,
  macRow('mac-settings', 'App settings', 31.7),
  macRow('mac-network', 'Network insights', 47.5),
  macRow('mac-energy', 'Energy & Efficiency', 53.5),
  macRow('mac-achievements', 'Achievements', 59.6),
  macRow('mac-reports', 'Reports & Export', 65.6),
  macRow('mac-backup', 'Backup & Restore', 75.4),
  macRow('mac-about', 'About Hash Fleet', 81.4),
]
const phoneMenu = target('ios-menu', 'Open the Fleet Menu', 3.5, 6.5, 13.5, 6.5)
const phoneDone = target('ios-fleet', 'Done, return to the captured fleet', 78, 9.4, 18, 4.8)

export const nativeScreens: NativeScreen[] = [
  {
    id: 'mac-overview', platform: 'mac', label: 'Overview',
    description: 'Essentials puts fleet hashrate, the trend, and the miner list in one Mac workspace.',
    transcript: 'Hash Fleet. Demo fleet. Simulated readings. Sample fleet hashrate: 3.02 TH/s, SHA-256, three sample miners, power 51 W. The hashrate trend sits above the sample miners. The sidebar includes Overview, Workshop Gamma, Office Gamma, Little Supra, and App settings.',
    targets: macEssentialsOverview,
  },
  {
    id: 'mac-overview-full', platform: 'mac', label: 'Overview in Full View',
    description: 'Full View adds shortcuts to recent time ranges and expands the Mac sidebar with analytics and management.',
    transcript: 'Hash Fleet. Demo fleet. Simulated readings. The hashrate trend offers 1m, 1h, 5h, and History. The sidebar shows the demo miners, Network insights, Energy & Efficiency, Achievements, Reports & Export, Backup & Restore, and App settings.',
    targets: macFullOverview,
  },
  {
    id: 'mac-miner', platform: 'mac', label: 'Little Supra',
    description: 'The Essentials miner detail combines a headline reading, sensor cards, and a hashrate trend.',
    transcript: 'Little Supra. Demo, read only. Sample hashrate: 638 GH/s. Temperature: 59°C. Power: 12.4 W. The hashrate trend and uptime are shown below the current readings.',
    targets: macEssentials,
  },
  {
    id: 'mac-miner-full', platform: 'mac', label: 'Little Supra in Full View',
    description: 'Full View expands a single miner’s readings and retains the Mac sidebar.',
    transcript: 'Little Supra. Demo, read only. Sample hashrate: 638 GH/s. Temperature: 59°C. Power: 12.4 W. The capture shows additional readings below the chart and analytics destinations in the sidebar.',
    targets: macFull,
  },
  {
    id: 'mac-network', platform: 'mac', label: 'Network insights',
    description: 'Network insights brings network metrics, pool lookups, and mempool information together.',
    transcript: 'Network insights. Beyond your fleet. Demo readings. Bitcoin price, latest block, network difficulty and hashrate. Tools and pool lookups include connected pool stats, CKPool statistics, and pool network data. Mempool information follows those cards.',
    targets: macExpanded,
  },
  {
    id: 'mac-energy', platform: 'mac', label: 'Energy & Efficiency',
    description: 'Electricity estimates use reported fleet power and the electricity rate you enter.',
    transcript: 'Electricity estimates. Estimated daily cost. Your electricity rate, currency, and time period. Current-load estimates, measured data, and per-miner readings. Estimates are based on miner-reported power.',
    targets: macExpanded,
  },
  {
    id: 'mac-achievements', platform: 'mac', label: 'Achievements',
    description: 'Mining achievements lists block records and best shares in one timeline.',
    transcript: 'Mining achievements. Every milestone counts. Blocks found and best shares have separate totals. The milestone history lists a sample block found and two sample best-share records.',
    targets: macExpanded,
  },
  {
    id: 'mac-reports', platform: 'mac', label: 'Reports & Export',
    description: 'Fleet reports previews a snapshot of miner readings before saving or sharing.',
    transcript: 'Fleet reports. Fleet snapshot. At a glance shows fleet hash rate and power. Preview and export offers a PDF preview, PDF save and share, and CSV save and share. Miner readings appear below.',
    targets: macExpanded,
  },
  {
    id: 'mac-backup', platform: 'mac', label: 'Backup & Restore',
    description: 'Back up the miner list to a file or restore it from a local backup.',
    transcript: 'Backup & Restore. Back up your fleet. Export Fleet Backup and Import fleet backup are separate actions. The page explains which fleet information belongs in a backup.',
    targets: macEmpty,
  },
  {
    id: 'mac-settings', platform: 'mac', label: 'App settings',
    description: 'Choose Essentials or Full View and find fleet preferences, alerts, and tools.',
    transcript: 'App settings. Dashboard view: Essentials or Full View. Preferences: Fleet and Notifications and banners. Alerts and achievements: Temperature alerts, Power alerts, and Mining achievements. Fleet tools and Explore follow.',
    targets: macEssentials,
  },
  {
    id: 'mac-about', platform: 'mac', label: 'About Hash Fleet',
    description: 'About Hash Fleet includes app information, the sample fleet, and developer support.',
    transcript: 'About Hash Fleet. Your hash. Your hardware. Private by design: direct connection to your miners, and miner addresses stay on this device. Explore a sample fleet, Support Hash Fleet, and open source information.',
    targets: macEmpty,
  },
  {
    id: 'ios-fleet', platform: 'iphone', label: 'Fleet overview',
    description: 'See hashrate, trend, solo odds, and individual miners in the iPhone Essentials dashboard.',
    transcript: 'Hash Fleet. Demo, simulated readings. Fleet hashrate: 3.02 TH/s, SHA-256. Power: 51 W. The hashrate trend has Last minute and History menus. Solo odds and three sample miners follow. Open the Fleet Menu from the app icon or tap the Little Supra card to inspect its readings.',
    targets: [phoneMenu, target('ios-miner', 'Inspect Little Supra', 4, 83, 92, 11.4)],
  },
  {
    id: 'ios-fleet-full', platform: 'iphone', label: 'Fleet overview in Full View',
    description: 'Full View gives one-tap access to recent time ranges and saved hashrate history.',
    transcript: 'Hash Fleet. Demo fleet. Simulated readings. Sample fleet hashrate: 3.02 TH/s, SHA-256. Three sample miners report 51 W. The hashrate trend offers 1m, 1h, 5h, and History. Sample miners appear below the chart, starting with Little Supra.',
    targets: [phoneMenu, target('ios-miner', 'Inspect Little Supra', 4, 76, 92, 11.4)],
  },
  {
    id: 'ios-menu', platform: 'iphone', label: 'Fleet Menu',
    description: 'Open app settings, or expand More tools to find reports, backups, and About Hash Fleet.',
    transcript: 'Fleet Menu. Done. Tools: App settings and More tools. Analytics and Insights: Network insights, Energy & Efficiency, Achievements, Reports & Export. Management: Backup & Restore, About Hash Fleet, Support Hash Fleet.',
    targets: [
      target('ios-settings', 'App settings', 4.2, 21.5, 91.6, 5.8),
      target('ios-about', 'About Hash Fleet', 4.2, 77.4, 91.6, 5.8),
      target('ios-fleet', 'Done, return to the captured fleet', 4.2, 9.1, 19, 5),
    ],
  },
  {
    id: 'ios-settings', platform: 'iphone', label: 'App settings',
    description: 'Switch dashboard views or open fleet preferences, notifications, and alerts.',
    transcript: 'App settings. Done. Dashboard view: Essentials or Full View. Preferences: Fleet, Notifications and banners. Alerts and achievements includes Temperature alerts. The Fleet row opens appearance, miner order, and live readings.',
    targets: [phoneDone, target('ios-fleet-settings', 'Fleet preferences', 4, 58.9, 92, 11.9)],
  },
  {
    id: 'ios-fleet-settings', platform: 'iphone', label: 'Fleet preferences',
    description: 'Set color mode, card density, sort order, and live readings inside fleet preferences.',
    transcript: 'Preferences. Fleet preferences. Appearance: Color mode Dark and Compact miner cards off. Miner order: Sort by Name, Direction Ascending. Live readings includes the Realtime miner readings setting.',
    targets: [target('ios-settings', 'Back to App settings', 4, 8.8, 13, 6.2)],
  },
  {
    id: 'ios-miners', platform: 'iphone', label: 'Miner cards',
    description: 'Scroll through the demo fleet to compare each miner’s hashrate, temperature, and reported power.',
    transcript: 'Sample miners: Little Supra, Office Gamma, and Workshop Gamma. Each card shows sample hashrate, temperature, power, More readings, and Controls. The Share by miner chart follows the cards.',
    targets: [phoneMenu, target('ios-miner', 'Inspect Little Supra', 4, 33.7, 92, 11.7)],
  },
  {
    id: 'ios-miner', platform: 'iphone', label: 'Little Supra detail',
    description: 'Open a miner to get its headline hashrate, sensor readings, and history.',
    transcript: 'Little Supra. Demo, read only. Sample hashrate: 638 GH/s. Temperature: 59°C. Power: 12.4 W. The hashrate trend includes the Last minute range and the View history control.',
    targets: [target('ios-miners', 'Back to miner cards', 4, 6.7, 13, 6.2)],
  },
  {
    id: 'ios-about', platform: 'iphone', label: 'About Hash Fleet',
    description: 'About Hash Fleet explains the app’s privacy model and links to the sample fleet.',
    transcript: 'About Hash Fleet. Done. Your hash. Your hardware. Explore and support includes Explore a sample fleet and Support Hash Fleet. Private by design includes direct connection to your miners and on-device storage of miner addresses.',
    targets: [phoneDone],
  },
]

export function captureFor(id: string) {
  const capture = captures.captures.find(item => item.id === id)
  if (!capture) throw new Error(`Missing native capture: ${id}`)
  return capture
}

export function screensFor(platform: NativePlatform) {
  return nativeScreens.filter(screen => screen.platform === platform)
}
