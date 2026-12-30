"""End-to-end test for a clean, dedicated Fleet AVD. No physical devices or real miners."""
import http.server
import re
import subprocess
import sys
import threading
import time
import xml.etree.ElementTree as ET

adb, serial = sys.argv[1:]
package = 'app.hashfleet.preview'
assert re.fullmatch('emulator-[0-9]+', serial)


def shell(*args):
    return subprocess.check_output([adb, '-s', serial, 'shell', *map(str, args)], timeout=20).decode().strip()


assert shell('getprop ro.kernel.qemu') == '1' and shell('getprop ro.boot.qemu.avd_name') == 'Fleet'


def screen(*expected):
    for attempt in range(3):
        xml = shell('uiautomator dump /data/local/tmp/fleet-ui.xml >/dev/null && cat /data/local/tmp/fleet-ui.xml')
        nodes = list(ET.fromstring(xml).iter('node'))
        labels = {n.get('text'): n.get('bounds') for n in nodes if n.get('package') == package and n.get('text')}
        if all(any(t in label for label in labels) for t in expected):
            print('PASS:', *expected, flush=True)
            return labels
    raise AssertionError((expected, list(labels)))


def tap(label):
    labels = screen(label)
    bounds = next(value for key, value in labels.items() if key.lower() == label.lower())
    x, y, right, bottom = map(int, re.findall(r'\d+', bounds))
    shell('input tap', (x + right) // 2, (y + bottom) // 2)
    time.sleep(.35)


class Fixture(http.server.BaseHTTPRequestHandler):
    redirect = False
    calls = []

    def do_GET(self):
        self.calls.append((self.command, self.path))
        if self.redirect:
            self.send_response(302)
            self.send_header('Location', '/not-allowed')
            self.end_headers()
            return
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(b'{"hashRate":1520,"power":22,"temp":52,"sharesAccepted":71,"wifiSSID":"not-for-ui"}')


with http.server.HTTPServer(('127.0.0.1', 0), Fixture) as server:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    address = '10.0.2.2:' + str(server.server_port)
    start = 'am start -W -n ' + package + '/.MainActivity'
    shell(start)
    screen('3.02 TH/s', '50.8 W', '16.8 J/TH', 'Little Supra')
    tap('Workshop Gamma')
    screen('Sample trend', '4,200 RPM', '12,486')
    shell('input keyevent BACK')
    tap('+ Add')
    screen('Add miner')
    shell('input text', address)
    tap('ADD')
    screen('My fleet', address, '1.52 TH/s', '22.0 W', '52 °C')
    assert Fixture.calls == [('GET', '/api/system/info')]
    Fixture.redirect = True
    tap('Refresh now')
    screen('Unavailable', 'No readings')
    assert Fixture.calls == [('GET', '/api/system/info')] * 2
    Fixture.redirect = False
    shell('am force-stop', package)
    shell(start)
    screen(address, '1.52 TH/s')
    tap(address)
    labels = screen('71', 'Not reported', '22.0 W')
    assert 'not-for-ui' not in str(labels)
    shell('input swipe 540 1850 540 430 350')
    tap('Remove from fleet')
    tap('REMOVE')
    screen('Add a miner on your Wi-Fi')
    tap('Explore demo')
    screen('3.02 TH/s')
    assert Fixture.calls == [('GET', '/api/system/info')] * 3
    print('PASS: three GETs only, no redirect, local persistence, removal and demo isolation')
