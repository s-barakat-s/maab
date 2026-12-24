"""Fetch only pinned Candidate B artifacts. Does not touch Whisper or Quran data."""
import hashlib
import json
from pathlib import Path
import urllib.request

root = Path(__file__).resolve().parents[2]
manifest = json.loads((root / 'android/app/src/debug/assets/tasmee/nvidia-export.json').read_text(encoding='utf-8'))
local = root / '.codex-attachments/tasmee'

def valid(path, spec):
    if not path.is_file() or path.stat().st_size != spec['size']:
        return False
    with path.open('rb') as source:
        return hashlib.file_digest(source, 'sha256').hexdigest() == spec['sha256']

def fetch(url, path, spec):
    if valid(path, spec):
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    partial = path.with_name(path.name + '.partial')
    try:
        with urllib.request.urlopen(url) as response, partial.open('wb') as output:
            while chunk := response.read(1024 * 1024):
                output.write(chunk)
        if not valid(partial, spec):
            raise RuntimeError(f'Pinned artifact verification failed: {path.name}')
        partial.replace(path)
    finally:
        partial.unlink(missing_ok=True)

prefix = f"https://huggingface.co/{manifest['export_repository']}/resolve/{manifest['export_revision']}/{manifest['export_subdirectory']}"
for spec in manifest['files']:
    fetch(f"{prefix}/{spec['name']}", local / 'nvidia' / spec['name'], spec)
runtime = manifest['runtime']
fetch(runtime['url'], local / runtime['filename'], runtime)
print('Verified pinned NVIDIA RNNT export and sherpa-onnx 2.0.4 Android runtime; weights remain external.')
