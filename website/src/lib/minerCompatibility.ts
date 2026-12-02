// Match the shipping adapters and capabilities in HashFleetCore. XMRig is disabled in the native app.
export const minerCompatibility = [
  {
    name: 'Bitaxe and Naja',
    firmware: 'ESP-Miner / AxeOS',
    details: 'Includes compatible Bitaxe Gamma and Supra models and Naja Duo. The app reads reported telemetry and offers controls supported by the miner’s firmware.',
  },
  {
    name: 'Hammer Thor X1 and Thor P2',
    firmware: 'ThorOS',
    details: 'Both models support monitoring and selected cooling, frequency, pool, and restart controls. Core voltage is displayed when reported.',
  },
  {
    name: 'Canaan Avalon',
    firmware: 'Avalon cgminer API',
    details: 'Includes Avalon Nano 3, Nano 3S, and compatible A10-series models. Available controls depend on the model. The original Nano 3 has work mode and restart controls.',
  },
  {
    name: 'NerdQAxe and NerdOctaxe',
    firmware: 'NerdOS / compatible ESP-Miner forks',
    details: 'Includes supported NerdQAxe+ and NerdQAxe++ builds, and NerdOctaxe variants. Cooling and other controls depend on the firmware.',
  },
  {
    name: 'Bitfortun BS-1',
    firmware: 'Bitfortun BS-1 firmware',
    details: 'Hash Fleet reads telemetry and offers supported cooling, pool, and device controls.',
  },
  {
    name: 'BitForge',
    firmware: 'BitForge firmware',
    details: 'Includes compatible BitForge Nano builds. Hash Fleet reads telemetry and exposes controls such as cooling and pools when supported.',
  },
  {
    name: 'NMAxe',
    firmware: 'NMAxe firmware',
    details: 'Supports monitoring, fan preferences, and restart on compatible NMAxe miners.',
  },
  {
    name: 'AxeForge',
    firmware: 'AxeForge',
    details: 'Works with supported boards running AxeForge. Use the miner’s reported capabilities to see which cooling, tuning, and pool controls are available.',
  },
  {
    name: 'Harlo OS',
    firmware: 'Harlo OS',
    details: 'Supports monitoring and Harlo OS tools on compatible builds, including Bitaxe Gamma running Harlo OS.',
  },
  {
    name: 'WarpAxe',
    firmware: 'WarpAxe',
    details: 'Supports compatible Bitaxe, BitForge, and NerdQAxe boards running WarpAxe. Hash Fleet identifies WarpAxe separately from stock ESP-Miner.',
  },
  {
    name: 'Braiins',
    firmware: 'Braiins firmware / supported cgminer API',
    details: 'Monitoring only for Braiins Mini Miner BMM 101 and miners exposing a supported Braiins API.',
  },
  {
    name: 'LuxOS',
    firmware: 'LuxOS / supported cgminer API',
    details: 'Monitoring only for Antminer models such as the S21 when running compatible LuxOS firmware and exposing its supported API.',
  },
] as const
