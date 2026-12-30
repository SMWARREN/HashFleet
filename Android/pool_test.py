"""Offline public data checks. Never press Fetch. Run against a disposable Fleet AVD with an empty roster."""
import hashlib
import re
import subprocess
import sys
import time
from xml.etree import ElementTree as ET

adb, serial = sys.argv[1:]
assert re.fullmatch(r'emulator-\d+', serial)
package = 'app.hashfleet.preview'

def shell(cmd):
    return subprocess.check_output([adb, '-s', serial, 'shell', cmd], timeout=30).decode().strip()

assert shell('getprop ro.kernel.qemu') == '1' and shell('getprop ro.boot.qemu.avd_name') == 'Fleet'

def screen():
    xml = shell('uiautomator dump /data/local/tmp/mobile.xml >/dev/null && cat /data/local/tmp/mobile.xml')
    return {n.get('text').lower(): n.get('bounds') for n in ET.fromstring(xml).iter('node')
            if n.get('package') == package and n.get('text')}

def tap(label, scroll=False):
    for _ in range(3):
        tree = screen()
        if label.lower() in tree:
            l,t,r,b = map(int,re.findall(r'\d+',tree[label.lower()]))
            if scroll and (t+b)//2 > 2070:
                shell('input swipe 540 1780 540 1180 380')
                continue
            shell('input tap %d %d' % ((l+r)//2,(t+b)//2))
            time.sleep(.35)
            return
        if scroll:
            shell('input swipe 540 1780 540 880 380')
    raise AssertionError(('Not visible',label))

def expect(text):
    labels = screen()
    assert any(text.lower() in label for label in labels), text
    return labels

# Encode a synthetic public-format fixture without loading user data or any private key.
payload = bytes(range(21))
checksum = hashlib.sha256(hashlib.sha256(payload).digest()).digest()[:4]
number = int.from_bytes(payload+checksum, 'big')
address = ''
while number:
    number, digit = divmod(number, 58)
    address = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz'[digit]+address
address = '1'+address
shell('am force-stop '+package)
shell('am start -W -n '+package+'/.MainActivity')
if 'explore demo' in screen():
    expect('Add a miner on your Wi-Fi')
    tap('Explore demo')
expect('Demo fleet')
tap('Menu')
tap('Network insights')
tap('Sample pool statistics',True)
expect('Workers: 19')
tap('Close')
shell('input keyevent BACK')
tap('Exit demo',True)
expect('Add a miner on your Wi-Fi')
tap('Menu')
tap('Network insights')
for option,host in [('CKPool account','raw.stats.ckpool.org'),('SoloFury account','solofury.com')]:
    tap(option,True)
    expect('Check address')
    shell('input text '+address)
    tap('Check address')
    labels=expect('Contact '+host+'?')
    assert 'fetch' in labels and address.lower() not in str(labels)
    tap('Cancel')
tap('CKPool account',True)
expect('Check address')
shell('input text '+address+'x')
tap('Check address')
assert 'fetch' not in expect('Check address')
tap('Cancel')
shell('input keyevent BACK')
tap('Explore demo')
expect('Demo fleet')
print('PASS sample statistics, local checksum validation, redacted confirmation, cancellation and invalid address')
