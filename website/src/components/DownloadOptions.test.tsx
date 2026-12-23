import { renderToStaticMarkup } from 'react-dom/server'
import { describe, expect, it } from 'vitest'
import DownloadOptions from './DownloadOptions'
import { resolveReleaseLinks } from '../lib/releases'

const defaultLinks = resolveReleaseLinks()
const render = (overrides: Parameters<typeof resolveReleaseLinks>[0] = {}) => renderToStaticMarkup(<DownloadOptions links={resolveReleaseLinks(overrides)} />)

describe('download channel contracts', () => {
  it('keeps the iPhone and iPad and native Mac Store actions ahead of direct Mac and CLI', () => {
    const html = render()
    const hrefs = [...html.matchAll(/<a\b[^>]*href="([^"]+)"/g)].map(match => match[1])
    expect(hrefs.slice(0, 4)).toEqual([
      'https://apps.apple.com/us/app/hash-fleet/id6812623943',
      'https://apps.apple.com/us/app/hash-fleet/id6812623943?platform=mac',
      'https://github.com/SMWARREN/HashFleet/releases/latest/download/HashFleet-macos-arm64.zip',
      'https://github.com/SMWARREN/HashFleet/releases/latest/download/hashfleet-cli-macos-arm64.tar.gz',
    ])
    expect(html).toContain('<h2 id="dialog-title">Download Hash Fleet</h2>')
    expect(html).toContain('iPhone &amp; iPad')
    expect(html).toContain('download-options__action--primary')
  })

  it('offers the dedicated native Mac App Store listing and states its own requirements', () => {
    const html = render()
    const macRow = html.split('data-download="mac-store"')[1].split('</section>')[0]
    expect(macRow).toContain('Download on the Mac App Store')
    expect(macRow).toContain('Native Mac app · macOS 14+')
    expect(macRow).toContain('href="https://apps.apple.com/us/app/hash-fleet/id6812623943?platform=mac"')
    expect(macRow).not.toMatch(/iPad|Awaiting approval|not yet released/i)
    expect(html.indexOf('data-download="mac-store"')).toBeLessThan(html.indexOf('data-download="mac-direct"'))
  })

  it('keeps the included Watch note and exact OS requirement with the iOS channel', () => {
    const html = render()
    expect(html).toContain('Apple Watch included with the iOS app · watchOS 26.5+')
    expect(html.indexOf('watchOS 26.5+')).toBeLessThan(html.indexOf('data-download="mac-store"'))
  })

  it('describes signed native direct Mac and separately installed terminal packages accurately', () => {
    const html = render()
    expect(html).toContain('<h3 id="download-mac-title">Native Mac</h3><span>Direct download</span>')
    expect(html).toContain('macOS 14+ · native Mac app')
    expect(html).toContain('<h3 id="download-cli-title">Terminal CLI</h3><span>Separate installation</span>')
    expect(html).toContain('Apple Silicon · macOS 14+ · terminal only')
    expect(html.match(/Developer ID signed and Apple-notarized/g)).toHaveLength(2)
    expect(html).toContain('Installs independently of the Mac app.')
    expect(html).not.toMatch(/unsigned|nightly|Windows|Linux|Intel|menu.bar|Coming soon/i)
  })

  it('provides real Homebrew setup, release notes, checksum and source destinations', () => {
    const html = render()
    for (const href of [
      'https://github.com/SMWARREN/HashFleet/blob/main/docs/HOMEBREW.md',
      'https://github.com/SMWARREN/HashFleet/releases/latest',
      'https://github.com/SMWARREN/HashFleet/releases/latest/download/SHA256SUMS.txt',
      'https://github.com/SMWARREN/HashFleet',
    ]) expect(html).toContain(`href="${href}"`)
    expect(html).toContain('brew install hashfleet-cli')
    const anchors = html.match(/<a\b[^>]*>/g) ?? []
    expect(anchors).toHaveLength(8)
    for (const anchor of anchors) expect(anchor).toContain('target="_blank" rel="noopener noreferrer"')
  })

  it.each(['http://example.invalid/file', 'javascript:alert(1)', 'not a URL', 'https://user:password@example.invalid/file'])('disables each unsafe override instead of substituting downloads: %s', value => {
    const links = resolveReleaseLinks({ mac: value, macAppStore: value, ios: value, cli: value, source: value })
    expect(links).toEqual({ mac: undefined, macAppStore: undefined, ios: undefined, cli: undefined, source: undefined })
    const html = renderToStaticMarkup(<DownloadOptions links={links} />)
    for (const message of ['App Store link unavailable', 'Mac App Store link unavailable', 'Mac download unavailable', 'CLI download unavailable', 'Source link unavailable']) {
      expect(html).toContain(message)
    }
    for (const href of Object.values(defaultLinks)) expect(html).not.toContain(`href="${href}"`)
    expect(html).not.toContain(value)
    expect(html).not.toContain('Awaiting approval')
  })

  const channels = ['mac', 'macAppStore', 'ios', 'cli', 'source'] as const

  it.each(channels)('an invalid %s override leaves the other channels intact', channel => {
    const links = resolveReleaseLinks({ [channel]: 'http://example.invalid/unsafe' })
    expect(links[channel]).toBeUndefined()
    for (const other of channels) {
      if (other !== channel) expect(links[other]).toBe(defaultLinks[other])
    }
  })

  it.each([undefined, null, '', '   '])('retains published defaults for empty overrides (%s)', value => {
    expect(resolveReleaseLinks({ mac: value, macAppStore: value, ios: value, cli: value, source: value })).toEqual(defaultLinks)
  })

  it('preserves valid explicit HTTPS overrides through the reusable component', () => {
    const html = render({ mac: 'https://example.invalid/mac.zip', macAppStore: 'https://example.invalid/mac-store', ios: 'https://example.invalid/ios', cli: 'https://example.invalid/cli.tar.gz', source: 'https://example.invalid/source' })
    for (const path of ['mac.zip', 'mac-store', 'ios', 'cli.tar.gz', 'source']) {
      expect(html).toContain(`href="https://example.invalid/${path}"`)
    }
  })
})
