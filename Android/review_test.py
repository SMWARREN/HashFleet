"""Exercise the review boundary on an isolated Fleet AVD against an in-process simulator only."""
import http.server
import json
import threading
import subprocess
import re
import time
import sys
from xml.etree import ElementTree as ET

adb, serial = sys.argv[1:]
assert re.fullmatch(r'emulator-\d+', serial)

def shell(*args):
    return subprocess.check_output([adb, '-s', serial, 'shell', *args], timeout=30).decode().strip()

assert shell('getprop ro.kernel.qemu') == '1' and shell('getprop ro.boot.qemu.avd_name') == 'Fleet'
package = 'app.hashfleet.preview'

def nodes():
    xml = shell('uiautomator dump /data/local/tmp/review.xml >/dev/null && cat /data/local/tmp/review.xml')
    return [n for n in ET.fromstring(xml).iter('node') if n.get('package') == package]

def tap(label, edit=False):
    for attempt in range(3):
        current=nodes()
        for n in current:
            if (edit and n.get('class')=='android.widget.EditText') or (not edit and n.get('text').lower()==label.lower()):
                l,t,r,b=map(int,re.findall(r'\d+',n.get('bounds')))
                if not edit and label.lower() == 'apply to miner':
                    assert any(address in item.get('text') for item in current)
                    assert any('PATCH /api/system' in item.get('text') for item in current)
                shell('input tap %d %d'%((l+r)//2,(t+b)//2))
                time.sleep(.4)
                print('PASS',label,flush=True)
                return
    raise AssertionError((label,[n.get('text') for n in current]))

class Device(http.server.BaseHTTPRequestHandler):
    board='test01'
    writes=[]
    def do_GET(self):
        assert self.path=='/api/system/info'
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(dict(boardVersion=self.board,macAddr='02:00:00:00:00:11',version='fixture',
            hashRate=1234.0, temp=48, autofanspeed=1, temptarget=55,pools=[])).encode())
    def do_PATCH(self):
        self.writes.append((self.path,json.loads(self.rfile.read(int(self.headers['Content-Length'])))))
        self.send_response(200)
        self.end_headers()

with http.server.HTTPServer(('127.0.0.1',0),Device) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    address='10.0.2.2:'+str(server.server_port)
    shell('am force-stop',package)
    shell('am start -W -n '+package+'/.MainActivity')
    assert any(n.get('text')=='Demo fleet' for n in nodes())
    tap('+ Add')
    shell('input text '+address)
    tap('Add')
    tap(address)
    shell('input swipe 540 1850 540 430 350')
    tap('Miner settings & diagnostics')
    # The diagnostics cards precede the review controls on a phone.
    shell('input swipe 540 1750 540 950 350')
    for mode in ['cancel','stale','allow']:
        tap('Review automatic cooling')
        tap('Target',True)
        shell('input text 54')
        shell('input keyevent BACK')
        tap('I understand the risks and want to review')
        tap('Review')
        assert not Device.writes
        if mode=='stale': Device.board='test02'
        tap('Cancel' if mode=='cancel' else 'Apply to miner')
        time.sleep(1)
        if mode!='allow': assert not Device.writes
    assert Device.writes == [('/api/system',{'autofanspeed':1,'temptarget':54})],Device.writes
    print('PASS: no send on cancel or identity change, exact reviewed request once')
    shell('input keyevent BACK')
    shell('input swipe 540 1850 540 430 350')
    tap('Remove from fleet')
    tap('Remove')
    tap('Explore demo')
