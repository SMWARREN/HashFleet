"""Preflight and inspect a local test-signed ARM64 preview. No uploads."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
from zipfile import ZipFile


def check(ok, message):
    if not ok:
        raise SystemExit(message)


def revision(directory, expected):
    properties = (directory / 'source.properties').read_text().splitlines()
    check(f'Pkg.Revision={expected}' in [s.replace(' ', '') for s in properties],
          f'Require {directory} revision {expected}')


def tools(build_tools):
    revision(Path(build_tools), '36.0.0')
    revision(Path(os.environ['ANDROID_HOME']) / 'platforms/android-36', '2')
    revision(Path(os.environ['ANDROID_NDK_HOME']), '30.0.16248370')
    java = Path(os.environ['JAVA_HOME']) / 'release'
    check('JAVA_RUNTIME_VERSION="17.0.19+10"' in java.read_text().splitlines(), 'Require JDK 17.0.19+10')
    swift = Path(os.environ['SWIFT_USR']) / 'bin/swiftc'
    version = subprocess.check_output([swift, '--version'], text=True)
    check('swift-6.4.4-RELEASE' in version, 'Require Swift 6.4.4 release')
    sdk = Path(os.environ['SWIFT_ANDROID_SDK']) / 'info.json'
    check('swift-6.4.4-RELEASE_android' in json.loads(sdk.read_text())['artifacts'],
          'Require the Swift 6.4.4 Android SDK')


def verify(apk, commit):
    abi = 'arm64-v8a'
    prefix = f'lib/{abi}/'
    with ZipFile(apk) as package:
        entries = package.namelist()
        check(len(entries) == len(set(entries)), 'Duplicate APK entry')
        check({'AndroidManifest.xml', 'classes.dex'} <= set(entries), 'Incomplete APK')
        libraries = {s for s in entries if s.endswith('.so')}
        required = {'libfleet.so', 'libswiftCore.so', 'libFoundation.so', 'libc++_shared.so'}
        check({prefix + s for s in required} <= libraries, 'Missing Swift/JNI runtime')
        for name in libraries:
            check(name == prefix + Path(name).name, 'Unexpected ABI: ' + name)
            with package.open(name) as stream:
                header = stream.read(20)
            check(header[:6] == b'\x7fELF\x02\x01' and header[18:20] == b'\xb7\x00',
                  'Not an AArch64 shared library: ' + name)
    digest = hashlib.sha256(apk.read_bytes()).hexdigest()
    record = dict(abi=abi, commit=commit, apk=apk.name, sha256=digest,
                  signing='preview', libraries=sorted(libraries))
    apk.with_suffix('.apk.sha256').write_text(f'{digest}  {apk.name}\n')
    apk.with_suffix('.apk.json').write_text(json.dumps(record, indent=2) + '\n')


if __name__ == '__main__':
    if sys.argv[1] == 'tools':
        tools(sys.argv[2])
    elif sys.argv[1] == 'verify':
        verify(Path(sys.argv[2]), sys.argv[3])
    else:
        raise SystemExit('Expected tools or verify')
