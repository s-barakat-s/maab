"""Install a verified external model in an already installed debug app."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('package', nargs='?', default='com.mahmoudelnahrawy.tasbeh')
parser.add_argument('--model', choices=['whisper', 'nvidia'], default='whisper')
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
local = root / '.codex-attachments/tasmee'
if args.model == 'whisper':
    folder, destination = local, 'files/tasmee'
    specs = [{'name': 'ggml-tiny-ar-quran-q5_0.bin', 'size': 29875721,
              'sha256': '3c739c6e19e72d61cbe3f130a4340f4f1a4d6d4732f7f25b985ecccee75b9df9'}]
else:
    manifest = json.loads((root / 'android/app/src/debug/assets/tasmee/nvidia-export.json').read_text(encoding='utf-8'))
    folder, destination, specs = local / 'nvidia', 'files/tasmee/nvidia', manifest['files']

def remote(*command, check=True):
    return subprocess.run(
        ['adb', 'shell', 'run-as', args.package, *command],
        capture_output=True, text=True, check=check)


def device_file(path):
    result = remote('stat', '-c', '%s', path, check=False)
    if result.returncode:
        if 'no such file or directory' in (result.stdout + result.stderr).lower():
            return None
        result.check_returncode()
    size = int(result.stdout.strip())
    digest = remote('sha256sum', path).stdout.split()[0].lower()
    if len(digest) != 64 or any(c not in '0123456789abcdef' for c in digest):
        raise SystemExit(f'Invalid device hash response: {path}')
    return {'size': size, 'sha256': digest}


def matches(actual, spec):
    return actual is not None and all(actual[key] == spec[key] for key in ('size', 'sha256'))


remote('mkdir', '-p', destination)
for spec in specs:
    target = f"{destination}/{spec['name']}"
    partial = target + '.partial'
    if matches(device_file(target), spec):
        print(f"Reuse verified final: {spec['name']}")
        continue
    if matches(device_file(partial), spec):
        print(f"Finalize verified existing partial: {spec['name']}")
    else:
        # Local artifacts are needed only when neither device copy is valid.
        model = folder / spec['name']
        with model.open('rb') as source:
            if model.stat().st_size != spec['size'] or hashlib.file_digest(source, 'sha256').hexdigest() != spec['sha256']:
                raise SystemExit(f"Wrong artifact: {spec['name']}; refusing installation")
        with model.open('rb') as source:
            # Direct executable arguments avoid nested ADB sh -c quoting.
            subprocess.run(
                ['adb', 'exec-in', 'run-as', args.package, 'tee', partial],
                stdin=source, stdout=subprocess.DEVNULL, check=True)
        if not matches(device_file(partial), spec):
            raise SystemExit(f"Device partial verification failed: {spec['name']}")
    # A separate command, only after device size and SHA-256 verification.
    remote('mv', partial, target)

verified = []
for spec in specs:
    actual = device_file(f"{destination}/{spec['name']}")
    if not matches(actual, spec):
        raise SystemExit(f"Final device verification failed: {spec['name']}")
    verified.append((spec['name'], actual))
print(f'Installed and verified {args.model}: all final files match pinned sizes and SHA-256 hashes.')
for name, actual in verified:
    print(f"{actual['size']:>10}  {actual['sha256']}  {name}")
