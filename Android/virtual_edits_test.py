"""Run both settings editors against a disposable Virtual Gamma on a clean Fleet AVD."""
import json
import re
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path
from xml.etree import ElementTree as ET

from virtual_settings import PORT, POOLS, ThreadingHTTPServer, VirtualGamma

PACKAGE = 'app.hashfleet.preview'
ADDRESS = f'10.0.2.2:{PORT}'  # Android emulator alias for host loopback
RISK = 'I understand the risks and want to review'


class RecordingGamma(VirtualGamma):
    def reply(self, status, data):
        self.server.events.append((self.command, self.path, status, data))
        super().reply(status, data)


class Phone:
    def __init__(self, adb, serial):
        if not re.fullmatch(r'emulator-\d+', serial):
            raise ValueError('Use an isolated emulator')
        self.command = [adb, '-s', serial, 'shell']
        self.height = int(self.shell('wm size').split('x')[-1])
        if self.shell('getprop ro.kernel.qemu') != '1' or self.shell('getprop ro.boot.qemu.avd_name') != 'Fleet':
            raise ValueError('Only the Fleet AVD can run this test')

    def shell(self, command):
        return subprocess.check_output(self.command + [command], timeout=30).decode().strip()

    def nodes(self):
        raw = self.shell('uiautomator dump /data/local/tmp/edits.xml >/dev/null && cat /data/local/tmp/edits.xml')
        return [node for node in ET.fromstring(raw).iter('node') if node.get('package') == PACKAGE]

    def tap(self, label, *, review=None, scroll=False):
        for attempt in range(5):
            current = self.nodes()
            texts = [node.get('text', '') for node in current]
            for node in current:
                if node.get('text', '').casefold() != label.casefold():
                    continue
                if label == 'Apply to miner':
                    if f'Review changes to {ADDRESS}' not in texts or not any(t.startswith(review + '\n') for t in texts):
                        raise AssertionError('Not the exact virtual miner and route')
                left, top, right, bottom = map(int, re.findall(r'\d+', node.get('bounds')))
                if scroll and (top + bottom) // 2 > self.height - 160:
                    break  # Bring the control above the Android navigation bar first.
                self.shell(f'input tap {(left + right) // 2} {(top + bottom) // 2}')
                time.sleep(0.35)
                print('PASS', label, flush=True)
                return
            if scroll and attempt:
                self.shell('input swipe 540 1650 540 960 350')
        raise AssertionError(f'Missing control: {label}')

    def enter(self, hint, value):
        self.tap(hint, scroll=True)
        self.shell('input text ' + value)
        self.shell('input keyevent BACK')

    def enroll(self):
        self.shell(f'am force-stop {PACKAGE}')
        self.shell(f'am start -W -n {PACKAGE}/.MainActivity')
        if 'Demo fleet' not in [n.get('text') for n in self.nodes()]:
            raise AssertionError('Start with a fresh demo roster on the test AVD')
        self.tap('+ Add')
        self.shell('input text ' + ADDRESS)
        self.tap('Add')
        self.tap(ADDRESS)
        self.tap('Miner settings & diagnostics', scroll=True)

    def confirm(self, route):
        self.tap(RISK, scroll=True)
        self.tap('Review')
        self.tap('Apply to miner', review=route)

    def remove(self):
        self.shell('input keyevent BACK')
        self.tap('Remove from fleet', scroll=True)
        self.tap('Remove')
        self.tap('Explore demo')


def verify(server, expected, methods):
    for _ in range(50):
        events = server.events.copy()
        if (server.file.exists() and json.loads(server.file.read_text()) == expected
                and events and events[-1][0] == 'GET'):
            break
        time.sleep(0.1)
    else:
        raise AssertionError('Missing persisted change or verification GET')
    assert all(event[2] == 200 for event in events)
    assert [event[0] for event in events if event[0] != 'GET'] == methods
    info = events[-1][3]
    assert info['temptarget'] == expected['target'] and info['autofanspeed'] == 1
    assert info['pools'][0]['stratumURL'] == expected['host']
    print('PASS persisted and read back', expected, flush=True)


def exercise(phone, server):
    phone.enroll()
    phone.tap('Cooling & pool settings', scroll=True)
    phone.tap('Review automatic cooling')
    phone.enter('Target in °C (35–66)', '54')
    phone.confirm('PATCH /api/system')
    verify(server, dict(target=54, host=POOLS[0]), ['PATCH'])
    phone.tap('Cooling & pool settings', scroll=True)
    phone.tap('Review a pool slot')
    for hint, value in [('Slot 0–7', '0'), ('SV1 server', POOLS[1]), ('Port', '3333'), ('Worker', 'demo')]:
        phone.enter(hint, value)
    phone.confirm('PUT /api/system/pools/0')
    verify(server, dict(target=54, host=POOLS[1]), ['PATCH', 'PUT'])
    phone.remove()


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Run with assertions enabled')
    device = Phone(*sys.argv[1:])
    with tempfile.TemporaryDirectory() as temp, ThreadingHTTPServer(('127.0.0.1', PORT), RecordingGamma) as simulator:
        simulator.file = Path(temp) / 'settings.json'
        simulator.state = dict(target=55, host=POOLS[0])
        simulator.events = []
        threading.Thread(target=simulator.serve_forever, daemon=True).start()
        try:
            exercise(device, simulator)
        finally:
            simulator.shutdown()
