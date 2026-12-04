import { minerCompatibility } from '../lib/minerCompatibility'

export default function MinerCompatibility() {
  return <details className="guide-compatibility guide-section" id="compatibility">
    <summary><h2>Supported miners and firmware</h2></summary>
    <div className="guide-compatibility-body">
      <p>Use this list to check miner compatibility with current Hash Fleet builds for iPhone, iPad, and Mac. Readings and controls vary by model, firmware, and app version.</p>
      <ul className="guide-compatibility-miners" aria-label="Supported miner families">
        {minerCompatibility.map(miner => <li key={miner.name}>
          <h3>{miner.name}</h3>
          {miner.name !== miner.firmware && <p className="guide-compatibility-firmware">{miner.firmware}</p>}
          <p>{miner.details}</p>
        </li>)}
      </ul>
      <h3>Connect a miner</h3>
      <ol className="guide-steps">
        <li>Connect your device and miner to the same local network.</li>
        <li>Open Add a miner, then <a href="#scan-for-miners">scan for nearby miners</a> or <a href="#add-a-miner-by-address">enter the miner’s address</a>.</li>
        <li>Open the miner to see its readings and available controls. On supported firmware, <a href="#compatibility-check">Check compatibility</a> in Full View checks system information and ASIC configuration.</li>
      </ol>
    </div>
  </details>
}
