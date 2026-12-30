"""Offline demo route checks for the disposable Fleet emulator, after emulator_test.py."""
import re
import sys
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

adb, serial, dest = sys.argv[1:]
base = [adb, '-s', serial]
assert re.fullmatch('emulator-[0-9]+', serial)

def shell(*args):
    return subprocess.check_output(base + ['shell', *map(str,args)],timeout=18).decode().strip()

assert shell('getprop ro.kernel.qemu') == '1' and shell('getprop ro.boot.qemu.avd_name') == 'Fleet'
package = 'app.hashfleet.preview'

def read():
    xml=shell('uiautomator dump /data/local/tmp/fleet-ui.xml >/dev/null && cat /data/local/tmp/fleet-ui.xml')
    return {n.get('text'): n.get('bounds') for n in ET.fromstring(xml).iter('node')
            if n.get('package') == package and n.get('text')}

def click(tree,label):
    assert label in tree,(label,list(tree)[:16])
    x,y,r,b=map(int,re.findall(r'\d+',tree[label]))
    shell('input tap',(x+r)//2,(y+b)//2)
    time.sleep(.3)

def check(expected,shot):
    tree=read()
    assert any(expected in t for t in tree),(expected,list(tree)[:16])
    print('PASS',shot,flush=True)
    root=Path(dest)
    root.mkdir(exist_ok=True,parents=True)
    with (root/(shot+'.png')).open('wb') as f:
        subprocess.run(base+['exec-out','screencap','-p'],stdout=f,check=True)
    return tree

routes={'Network insights':'Chance of at least one block','Energy & efficiency':'Daily cost',
    'Achievements':'Demo milestones','Activity':'Demo activity','Reports & export':'Anonymous report',
    'Backup & restore':'Fleet backup','App settings':'Dashboard:', 'Alerts':'Temperature',
    'Guided demo':'Lesson 1 of 17','About & support':'Your hash.'}
for theme in ('no','yes'):
    shell('cmd uimode night',theme)
    shell('am force-stop',package)
    shell('am start -W -n '+package+'/.MainActivity')
    tag='dark' if theme=='yes' else 'light'
    home=check('Demo fleet',tag+'-home')
    for name, expected in routes.items():
        click(home,'Menu')
        click(read(),name)
        tree=check(expected,tag+'-'+name.split()[0])
        if name=='Guided demo':
            click(tree,'Next')
            check('Lesson 2 of 17',tag+'-lesson2')
        shell('input keyevent BACK')
        time.sleep(.4)
    click(home,'Workshop Gamma')
    shell('input swipe 520 1850 520 440 320')
    detail=check('History',tag+'-detail')
    click(detail,'History')
    check('Sample trend',tag+'-history')
    shell('input keyevent BACK')
    shell('input swipe 520 1850 520 440 320')
    click(read(),'Miner settings & diagnostics')
    check('Miner diagnostics',tag+'-diagnostics')
    assert shell('pidof '+package)
shell('cmd uimode night no')
