"""Loopback-only standalone Android QA miner. No upstream, DNS or real pool connections."""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Lock

PORT = 18388
POOLS = ('primary.invalid', 'backup.invalid')
LOCK = Lock()


def pool(host):
    return dict(stratumURL=host, stratumPort=3333, stratumUser='demo', stratumProtocol='SV1')


def changed(current, method, path, body):
    if not isinstance(body, dict):
        raise ValueError
    if method == 'PATCH' and path == '/api/system':
        if (set(body) == {'temptarget', 'autofanspeed'} and type(body['temptarget']) is int
                and 35 <= body['temptarget'] <= 66 and type(body['autofanspeed']) is int
                and body['autofanspeed'] == 1):
            return dict(current, target=body['temptarget'])
    if method == 'PUT' and path == '/api/system/pools/0':
        for host in POOLS:
            if body == dict(pool(host), stratumPassword='*****') and type(body['stratumPort']) is int:
                return dict(current, host=host)
    raise ValueError


class VirtualGamma(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, status, data):
        raw = json.dumps(data).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path != '/api/system/info':
            return self.reply(404, {})
        with LOCK:
            state = self.server.state
        slot = pool(state['host'])
        self.reply(200, dict(hostname='Virtual Gamma', macAddr='02:00:00:00:00:88',
                            boardVersion='virtual-gamma', version='settings-lab-1',
                            deviceModel='Virtual Gamma', hashRate=1234, temp=48, power=19,
                            autofanspeed=1, temptarget=state['target'], pools=[slot], **slot))

    def edit(self):
        try:
            size = int(self.headers.get('Content-Length', '0'))
            if not 0 < size <= 1024 or self.headers.get_content_type() != 'application/json':
                raise ValueError
            self.connection.settimeout(3)
            body = json.loads(self.rfile.read(size))
            with LOCK:
                state = changed(self.server.state, self.command, self.path, body)
                tmp = self.server.file.with_suffix('.tmp')
                tmp.write_text(json.dumps(state))
                tmp.replace(self.server.file)
                self.server.state = state
                print('Virtual Gamma', self.command, state, flush=True)
        except ValueError:
            return self.reply(400, {})
        except OSError:
            return self.reply(500, {})
        self.reply(200, state)

    do_PATCH = edit
    do_PUT = edit


def serve(file):
    state = json.loads(file.read_text()) if file.exists() else dict(target=55, host=POOLS[0])
    if (set(state) != {'target', 'host'} or state['host'] not in POOLS or
            type(state['target']) is not int or not 35 <= state['target'] <= 66):
        raise ValueError('Invalid virtual lab state')
    with ThreadingHTTPServer(('127.0.0.1', PORT), VirtualGamma) as server:
        server.file, server.state = file, state
        print('Virtual Gamma: Android 10.0.2.2:18388', state, flush=True)
        server.serve_forever()


if __name__ == '__main__':
    os.umask(0o077)
    folder = Path.home() / '.hashfleet-virtual'
    folder.mkdir(exist_ok=True)
    serve(folder / 'gamma.json')
