import captures from './watch-captures.json'

export type WatchScreenId = 'watch-fleet' | 'watch-miner' | 'watch-status' | 'watch-discovery' | 'watch-add'
export type WatchScreen = {
  id: WatchScreenId
  label: string
  description: string
  transcript: string
  target?: { id: WatchScreenId, label: string, x: number, y: number, width: number, height: number }
}

const backTarget = (id: WatchScreenId, label: string) => ({ id, label, x: 7, y: 7, width: 16.9, height: 14.2 })

export const watchScreens: WatchScreen[] = [
  {
    id: 'watch-fleet', label: 'Fleet at a glance',
    description: 'The Watch fleet summary puts hashrate, power, and current miners above the individual cards.',
    transcript: 'Hash Fleet. Fleet hashrate: 3.94 TH/s. Demo. Power: 62.9 W. Three of three current. Demo Gamma: 1.02 TH/s, read just now. The Demo Duo card begins below.',
    target: { id: 'watch-miner', label: 'Open the captured Demo Gamma details', x: 4, y: 70, width: 92, height: 19 },
  },
  {
    id: 'watch-miner', label: 'A closer look',
    description: 'Open Demo Gamma for a quick read on hashrate, reported power, and chip temperature.',
    transcript: 'Demo Gamma. Current. Read just now. Sample hashrate: 1.02 TH/s. Reported power: 14.2 W. Chip temperature: 58°C. Miner health begins below the readings.',
    target: backTarget('watch-fleet', 'Back to the captured fleet'),
  },
  {
    id: 'watch-status', label: 'Miner health',
    description: 'Scroll farther down Demo Gamma to check mining status, temperature, and uptime.',
    transcript: 'Demo Gamma. Miner health. Mining: Running. VR temperature: 49°C. Uptime: one day, two hours. The Shares card starts with Accepted.',
    target: backTarget('watch-fleet', 'Back to the captured fleet'),
  },
  {
    id: 'watch-discovery', label: 'Local setup',
    description: 'The Watch scan result offers a return to the fleet and an option to add a miner manually.',
    transcript: 'Scan. Scan complete. Added two sample miners to this Watch. The captured actions are View fleet and Add miner. The outlined Add miner action opens the next screenshot in this tour.',
    target: { id: 'watch-add', label: 'Open the captured Add miner screen', x: 3, y: 82, width: 94, height: 18 },
  },
  {
    id: 'watch-add', label: 'Add by local address',
    description: 'The manual setup screen accepts a local miner address and an optional name in the Watch app.',
    transcript: 'Add miner. Local address has an example address placeholder. Name is optional. Add miner is disabled while the pictured form is empty. The Watch tour advances through screenshots.',
    target: backTarget('watch-discovery', 'Back to the captured local setup'),
  },
]

export function watchCaptureFor(id: WatchScreenId) {
  const capture = captures.captures.find(item => item.id === id)
  if (!capture) throw new Error(`Missing Watch capture: ${id}`)
  return capture
}
