"""Search, identity, history and diagnostic navigation in the isolated Fleet AVD demo."""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

adb, serial = sys.argv[1:]
package = 'app.hashfleet.preview'
if not re.fullmatch(r'emulator-\d+', serial):
    raise SystemExit('Requires the dedicated Fleet emulator')


def shell(*args):
    return subprocess.check_output([adb, '-s', serial, 'shell', *map(str, args)], timeout=30).decode().strip()


if shell('getprop ro.kernel.qemu') != '1' or shell('getprop ro.boot.qemu.avd_name') != 'Fleet':
    raise SystemExit('Not the dedicated Fleet AVD')


def nodes():
    data = shell('uiautomator dump /data/local/tmp/overview.xml >/dev/null && cat /data/local/tmp/overview.xml')
    return [n for n in ET.fromstring(data).iter('node') if n.get('package') == package]


def find(label, scroll=False, editor=False):
    for attempt in range(6 if scroll else 3):
        for node in nodes():
            if editor and node.get('class') == 'android.widget.EditText':
                return node
            if not editor and node.get('text', '').casefold() == label.casefold():
                return node
        if scroll:
            shell('input swipe 510 1640 510 700 400')
        time.sleep(.25)
    raise AssertionError('Missing control: ' + label)


def tap(label, scroll=False, editor=False):
    target = find(label, scroll, editor)
    x, y, right, bottom = map(int, re.findall(r'\d+', target.get('bounds')))
    shell('input tap', (x + right) // 2, (y + bottom) // 2)
    time.sleep(.3)


def back():
    shell('input keyevent BACK')
    time.sleep(.35)


shell('am force-stop', package)
shell('am start -W -n ' + package + '/.MainActivity')
find('Demo fleet')
tap('Sort & search')
tap('Saved order')
tap('Name')
tap('Search', editor=True)
shell('input text supra')
back()
tap('Apply')
find('Miners (1 of 3)')
find('3.02 TH/s')
assert not any(n.get('text') == 'Workshop Gamma' for n in nodes())
tap('Little Supra')
find('638 GH/s')
find('12.4 W')
print('PASS sorted and filtered miner identity, unfiltered totals', flush=True)
tap('History', scroll=True)
tap('Time window: Last 15 minutes')
tap('Last minute')
find('Time window: Last minute')
tap('Metric: Hashrate')
tap('Temperature')
find('No sample history for this metric. Choose Hashrate to see the sample trend.')
tap('Metric: Temperature')
tap('Hashrate')
find('Hashrate trend')
tap('View hourly readings', scroll=True)
find('Mining activity by hour')
tap('Close')
back()
print('PASS metric changes, time window and hourly activity details', flush=True)
tap('Miner settings & diagnostics', scroll=True)
current = 'Electrical & clocks'
for category in ('Thermal & cooling', 'Hashrate & performance', 'Pool & connection', 'System & firmware', 'All readings'):
    tap('Readings: ' + current)
    tap(category)
    find('Readings: ' + category)
    find(category if category != 'All readings' else 'Electrical & clocks')
    current = category
back()
back()
tap('Sort & search')
tap('Reset')
find('Miners (3)')
find('Workshop Gamma')
for previous, selected in [('Last 15 minutes', 'Last minute'), ('Last minute', 'Last 24 hours')]:
    tap('Time window: ' + previous, scroll=True)
    tap(selected)
    find('Time window: ' + selected, scroll=True)
print('PASS fleet time windows from one minute through one day', flush=True)
tap('Metric: Hashrate', scroll=True)
tap('Power')
find('Metric: Power', scroll=True)
find('The demo supplies one power snapshot, not a power history.', scroll=True)
print('PASS five reading categories, all readings, reset and fleet power', flush=True)
