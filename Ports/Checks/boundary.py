"""Compare committed trees, never the runner's possibly dirty checkout (macOS)."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile


WORKFLOW = '.github/workflows/ports.yml'
PORTS = ('Android/', 'Ports/Windows/', 'Ports/Checks/')
PROJECT = 'HashFleet.xcodeproj/project.pbxproj'


def git(*args):
    return subprocess.check_output(['git', *args])


def revision(ref):
    return git('rev-parse', '--verify', '--end-of-options', ref + '^{commit}').decode().strip()


def tree(commit):
    result = {}
    for line in git('ls-tree', '-rz', commit).split(b'\0'):
        if line:
            meta, path = line.split(b'\t', 1)
            result[path.decode()] = meta
    return result


def allowed(path):
    return path == WORKFLOW or path.startswith(PORTS)


def check_paths(base, head):
    # Compare the union, not a rename-aware path list. Includes both sides and modes.
    for path in sorted(base.keys() | head.keys()):
        if base.get(path) != head.get(path):
            if not allowed(path):
                raise ValueError(f'Protected change: {path!r}')
            if path in head and not head[path].startswith((b'100644 blob ', b'100755 blob ')):
                raise ValueError(f'Links and submodules are not port inputs: {path!r}')


def membership(root):
    project = json.loads(subprocess.check_output(['plutil', '-convert', 'json', '-o', '-', PROJECT], cwd=root))
    objects = project['objects']
    targets = {}
    for key in objects[project['rootObject']]['targets']:
        target = objects[key]
        phases = []
        for phase in target['buildPhases']:
            entry = objects[phase]
            members = []
            for ref in entry.get('files', []):
                build = objects[ref]
                item = objects[build.get('fileRef') or build['productRef']]
                members.append((build, item))
            phases.append((entry['isa'], members))
        targets[target['name']] = (phases, target.get('dependencies'), target.get('packageProductDependencies'))
    if not {'HashFleet', 'HashFleetMac', 'HashFleetMenuBar', 'HashFleetWidgets', 'HashFleetWatch',
            'HashFleetWatchWidgets', 'HashFleetNotificationService'} <= targets.keys():
        raise ValueError('Incomplete Apple target inventory')
    return targets


def inventory(commit):
    with tempfile.TemporaryDirectory() as directory:
        # XcodeGen derives group identifiers from the checkout basename.
        root = Path(directory) / 'HashFleet'
        root.mkdir()
        # check_paths has already ruled out manifest edits and new symlinks.
        with subprocess.Popen(['git', 'archive', commit], stdout=subprocess.PIPE) as archive:
            subprocess.run(['tar', '-xf', '-', '-C', root], stdin=archive.stdout, check=True)
            if archive.wait():
                raise ValueError('Cannot export commit')
        digest = {}
        for file in root.rglob('*'):
            path = file.relative_to(root).as_posix()
            if file.is_file() and not allowed(path):
                digest[path] = hashlib.sha256(file.read_bytes()).hexdigest()
        for path in (PROJECT, 'project.yml', 'Signing.xcconfig', 'Package.swift', 'Package.resolved',
                     'HashFleet.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'):
            if path not in digest:
                raise ValueError(f'Missing protected input: {path}')
        checked_in = membership(root)
        package = json.loads(subprocess.check_output(['swift', 'package', 'describe', '--type', 'json'], cwd=root))
        for target in package['targets']:
            if not target['path'].startswith(('Sources/', 'Tests/')):
                raise ValueError('Unexpected package source root: ' + target['path'])
            for name in target.get('sources', []):
                source = (root / target['path'] / name).resolve().relative_to(root.resolve()).as_posix()
                if source not in digest:
                    raise ValueError('Unexpected package member: ' + source)
        subprocess.run(['xcodegen', 'generate', '--spec', 'project.yml'], cwd=root, check=True)
        generated = membership(root)
        # Include groups, settings, phases, resources, dependency edges and generated schemes.
        regenerated = {str(f.relative_to(root)): f.read_bytes() for f in (root / 'HashFleet.xcodeproj').rglob('*')
                       if f.is_file()}
        print(commit, len(digest), 'protected inputs,', len(checked_in), 'Xcode targets,',
              len(package['targets']), 'SwiftPM targets')
        return digest, checked_in, package['targets'], generated, regenerated


def verify(base_ref, tested_ref):
    head = revision(tested_ref)
    base = git('merge-base', revision(base_ref), head).decode().strip()
    check_paths(tree(base), tree(head))
    if inventory(base) != inventory(head):
        raise ValueError('Apple build inputs or generated target membership changed')
    print('Apple inventory unchanged:', base, head)


if __name__ == '__main__':
    verify(*sys.argv[1:])
