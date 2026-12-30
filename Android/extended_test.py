"""Read-only integration fixtures. Run against a disposable Fleet AVD with an empty roster."""
import http.server
import json
import re
import subprocess
import sys
import threading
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
            shell('input tap %d %d' % ((l+r)//2,(t+b)//2))
            time.sleep(.35)
            return
        if scroll:
            shell('input swipe 540 1780 540 880 380')
    raise AssertionError((label,list(tree)))

def expect(text):
    labels = screen()
    assert any(text.lower() in label for label in labels), (text,list(labels))
    return labels

class Fixture(http.server.BaseHTTPRequestHandler):
    calls = []
    def do_GET(self):
        self.calls.append(self.path)
        if self.path == '/2/summary':
            data = dict(hashrate=dict(total=[2450,0,0]), results=dict(shares_good=5, shares_total=6), version='6.22.0')
        else:
            assert self.path == '/api/system/info'
            data = dict(hashRate=1320, power=21, temp=48, macAddr='02:00:00:00:00:11',boardVersion='test01',version='fixture')
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

with http.server.HTTPServer(('127.0.0.1',0),Fixture) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    host = '10.0.2.2:' + str(server.server_port)
    start = 'am start -W -n '+package+'/.MainActivity'
    shell('am force-stop '+package)
    shell(start)
    expect('Demo fleet')
    tap('+ Add')
    shell('input text '+host)
    tap('XMRig CPU · read-only /2/summary')
    tap('Add')
    assert 'no readings' in expect('2,450.0 H/s')
    shell('am force-stop '+package)
    shell(start)
    tap(host)
    assert 'miner settings & diagnostics' not in expect('XMRig CPU')
    tap('History')
    tap('Explore history', True)
    tap('Hashrate')
    tap('365 days')
    assert '2,450.0 h/s' in expect('Daily means')
    tap('Close')
    shell('input keyevent BACK')
    tap('Remove from fleet',True)
    tap('Remove')
    assert set(Fixture.calls) == {'/2/summary'}
    print('PASS CPU units, cold restart, read-only isolation and daily archive',flush=True)
    tap('+ Add')
    shell('input text '+host)
    tap('Add')
    expect('1.32 TH/s')
    tap('Menu')
    tap('App settings')
    tap('Set up background checks', True)
    tap(host)
    tap('Enable')
    expect('Stop background checks')
    shell('input keyevent HOME')
    time.sleep(1)
    before = len(Fixture.calls)
    print(shell('cmd jobscheduler run -f '+package+' 3412'),flush=True)
    for _ in range(30):
        time.sleep(.2)
        if len(Fixture.calls) > before:
            break
    assert Fixture.calls[before:] == ['/api/system/info'], Fixture.calls
    time.sleep(.5)
    shell(start)
    if 'stop background checks' in screen():
        tap('Stop background checks')
        shell('input keyevent BACK')
    tap(host)
    tap('History',True)
    labels = expect('saved readings')
    assert any(re.match(r'[3-9]\d* saved readings',s) for s in labels),labels
    shell('input keyevent BACK')
    tap('Remove from fleet',True)
    tap('Remove')
    tap('Explore demo')
    jobs = shell('dumpsys jobscheduler')
    assert 'Registered' in jobs
    assert not any('JOB #' in row and '3412' in row and package in row for row in jobs.splitlines())
    print('PASS host reuse, explicit scheduled GET, saved readings and job removal')
