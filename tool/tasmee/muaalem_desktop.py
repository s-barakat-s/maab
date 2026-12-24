"""Local Muaalem raw-phoneme PoC. QML-1.0; see the pinned model LICENSE/NOTICE.

Official model/decoder: quran-muaalem 0.4.6. No reference ayah, search,
phonetic correction, quantization, conversion, server, or cloud inference.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import importlib.metadata
import json
import os
from pathlib import Path
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
LOCAL = ROOT / '.codex-attachments/tasmee/muaalem'
MODEL = LOCAL / 'model'
REVISION = '5e1a7220bb4ff2f2db9072f4053cf2894c4255d3'
WEIGHT_BYTES = 2423124012
WEIGHT_SHA256 = '6b6a2e85303d17ff0f3af5e1fc79ac83daecee409c756ddf27f0ced59393bb41'
RATE = 16000
MAX_SECONDS = 30

# All model access is local; do not let library defaults fetch other models.
os.environ['HF_HUB_OFFLINE'] = '1'
os.environ['TRANSFORMERS_OFFLINE'] = '1'
os.environ['HF_HUB_DISABLE_TELEMETRY'] = '1'
os.environ['WANDB_MODE'] = 'disabled'
os.environ['HF_HOME'] = str(LOCAL / 'hf-cache')


def advisory():
    notice = (MODEL / 'NOTICE').read_text(encoding='utf-8')
    # Show the licensor's English and Arabic advisory verbatim, before use.
    print(notice.split('English:', 1)[1].split('বাংলা:', 1)[0].strip())
    print(f'QML-1.0 license: {MODEL / "LICENSE"}')
    print('Free local research only; no ads, tracking, or authoritative correction.')


class Session:
    def __init__(self):
        import torch
        from quran_muaalem import Muaalem
        from quran_muaalem.decode import phonemes_level_greedy_decode

        if importlib.metadata.version('quran-muaalem') != '0.4.6':
            raise RuntimeError('Expected official quran-muaalem 0.4.6')
        weights = MODEL / 'model.safetensors'
        with weights.open('rb') as source:
            if weights.stat().st_size != WEIGHT_BYTES or hashlib.file_digest(source, 'sha256').hexdigest() != WEIGHT_SHA256:
                raise RuntimeError('Pinned model weights failed size/SHA-256 verification')
        self.torch = torch
        self.decode = phonemes_level_greedy_decode
        torch.set_num_threads(6)
        print('Loading official Muaalem weights locally on CPU float32...', flush=True)
        started = time.perf_counter()
        self.engine = Muaalem(model_name_or_path=str(MODEL), device='cpu', dtype=torch.float32)
        self.engine.model.eval()
        if {parameter.dtype for parameter in self.engine.model.parameters()} != {torch.float32}:
            raise RuntimeError('Expected unchanged float32 model parameters')
        self.load_seconds = time.perf_counter() - started
        print(f'CPU float32: {torch.get_num_threads()} threads; GPU unused')
        print(f'Model loading: {self.load_seconds:.3f} s (loaded once)')

    def infer(self, samples):
        import numpy as np
        samples = np.asarray(samples, dtype=np.float32)
        if samples.ndim != 1 or not RATE <= samples.size <= MAX_SECONDS * RATE:
            raise ValueError(f'Use 1–{MAX_SECONDS} seconds of 16 kHz mono audio')
        print('Running local CPU inference...', flush=True)
        started = time.perf_counter()
        # These are the official inference.py forward/phoneme-decoding steps.
        # The reference-dependent high-level comparison API is never called.
        with self.torch.inference_mode():
            features = self.engine.processor([samples], sampling_rate=RATE, return_tensors='pt')
            features = {k: v.to('cpu', dtype=self.torch.float32) for k, v in features.items()}
            heads = self.engine.model(**features, return_dict=False)[0]
            logits = heads['phonemes']
            frame_ids = logits.argmax(dim=-1)[0].cpu().tolist()
            probabilities = self.torch.nn.functional.softmax(logits, dim=-1).cpu().to(self.torch.float32)
            unit = self.decode(probabilities, self.engine.multi_level_tokenizer.id_to_vocab['phonemes'])[0]
        elapsed = time.perf_counter() - started
        result = {
            'model': 'obadx/muaalem-model-v3_2', 'revision': REVISION,
            'implementation': 'quran-muaalem==0.4.6', 'device': 'cpu', 'dtype': 'float32',
            'audio_seconds': samples.size / RATE, 'load_seconds': self.load_seconds,
            'inference_seconds': elapsed, 'raw_frame_argmax_ids': frame_ids,
            'official_ctc_ids': unit.ids.tolist(), 'official_ctc_probabilities': unit.probs.tolist(),
            'raw_predicted_phonemes': unit.text,
        }
        output = LOCAL / 'predictions'
        output.mkdir(parents=True, exist_ok=True)
        path = output / (datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ') + '.json')
        path.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
        print('\nRaw predicted phonemes (official greedy CTC):')
        print(unit.text)
        print('Decoded Quran text: unavailable in this raw path; no Quran retrieval is used.')
        print(f'Inference: {elapsed:.3f} s; audio: {samples.size / RATE:.3f} s')
        print(f'Unmodified phonemes, token IDs and probabilities saved locally: {path}')
        return result


def record(input_device):
    import numpy as np
    import sounddevice as sd
    blocks, warnings = [], []
    count = 0

    def callback(indata, frames, timing, status):
        nonlocal count
        if status:
            warnings.append(str(status))
        remaining = MAX_SECONDS * RATE - count
        block = indata[:remaining, 0].copy()
        blocks.append(block)
        count += block.size
        if count >= MAX_SECONDS * RATE:
            raise sd.CallbackStop

    # Recording exists in RAM only; it is never written to disk or uploaded.
    try:
        with sd.InputStream(samplerate=RATE, channels=1, dtype='float32',
                            device=input_device, callback=callback):
            input(f'Recording. Press ENTER to STOP (maximum {MAX_SECONDS} seconds): ')
        if warnings:
            raise RuntimeError('Audio capture reported problems; repeat the take: ' + '; '.join(warnings))
        return np.concatenate(blocks) if blocks else np.empty(0, dtype=np.float32)
    finally:
        blocks.clear()


def main():
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--smoke-test', type=Path, help='Infer one existing 16 kHz mono WAV; never starts the microphone')
    parser.add_argument('--input-device', type=int, help='Optional sounddevice input index')
    parser.add_argument('--list-devices', action='store_true')
    args = parser.parse_args()
    advisory()
    if args.list_devices:
        import sounddevice as sd
        print(sd.query_devices())
        return
    session = Session()
    if args.smoke_test:
        import soundfile as sf
        samples, rate = sf.read(args.smoke_test, dtype='float32')
        if rate != RATE:
            raise ValueError('Smoke input must already be 16 kHz mono; no resampling is performed')
        session.infer(samples)
        return
    print('START: type start. STOP: press ENTER during recording. h: license/advisory. q: quit.')
    while True:
        command = input('\n[start / h / q] > ').strip().lower()
        if command in ('q', 'quit'):
            return
        if command in ('h', 'help'):
            advisory()
            print((MODEL / 'LICENSE').read_text(encoding='utf-8'))
        elif command in ('s', 'start'):
            samples = None
            try:
                samples = record(args.input_device)
                session.infer(samples)
            except Exception as error:
                print(f'Test failed: {type(error).__name__}: {error}')
            finally:
                del samples


if __name__ == '__main__':
    try:
        main()
    except (KeyboardInterrupt, EOFError):
        print('\nStopped. Temporary microphone samples discarded.')
    except Exception as error:
        raise SystemExit(f'BLOCKED: {type(error).__name__}: {error}')
