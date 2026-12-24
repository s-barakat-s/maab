$ErrorActionPreference = 'Stop'
# Run from repository root. All downloads/builds remain ignored and outside the APK.
$taskRoot = Join-Path (Get-Location) '.codex-attachments/tasmee'
$runtime = Join-Path $taskRoot 'whisper.cpp'
$checkpoint = Join-Path $taskRoot 'checkpoint'
$revision = 'c3d7e624af5c81bef25a10a2af3a5a84cb4dd0f0'
New-Item -ItemType Directory -Force $checkpoint | Out-Null
if (!(Test-Path $runtime)) {
    git clone --depth 1 --branch v1.8.3 https://github.com/ggml-org/whisper.cpp.git $runtime
    if ($LASTEXITCODE) { throw 'whisper.cpp download failed' }
}
if ((git -C $runtime rev-parse HEAD) -ne '2eeeba56e9edd762b4b38467bab96c2517163158') { throw 'Unexpected whisper.cpp revision' }
foreach ($name in @('config.json','vocab.json','added_tokens.json','pytorch_model.bin','preprocessor_config.json','tokenizer_config.json','special_tokens_map.json','merges.txt')) {
    if (!(Test-Path (Join-Path $checkpoint $name))) {
        Invoke-WebRequest "https://huggingface.co/tarteel-ai/whisper-tiny-ar-quran/resolve/$revision/$name" -OutFile (Join-Path $checkpoint $name)
    }
}
$assets = Join-Path $taskRoot 'openai-whisper/whisper/assets'
New-Item -ItemType Directory -Force $assets | Out-Null
Invoke-WebRequest 'https://raw.githubusercontent.com/openai/whisper/7858aa9c08d98f75575035ecd6481f462d66ca27/whisper/assets/mel_filters.npz' -OutFile (Join-Path $assets 'mel_filters.npz')
if (!(Test-Path (Join-Path $taskRoot 'venv/Scripts/python.exe'))) { python -m venv (Join-Path $taskRoot 'venv') }
$converterPython = Join-Path $taskRoot 'venv/Scripts/python.exe'
& $converterPython -m pip install 'torch==2.16.0+cpu' 'numpy==2.5.5' 'transformers==4.57.3' --extra-index-url https://download.pytorch.org/whl/cpu
if ($LASTEXITCODE) { throw 'Converter dependency installation failed' }
$env:HF_HUB_OFFLINE = '1'
$env:TRANSFORMERS_OFFLINE = '1'
& $converterPython (Join-Path $runtime 'models/convert-h5-to-ggml.py') $checkpoint (Join-Path $taskRoot 'openai-whisper') $taskRoot
if ($LASTEXITCODE) { throw 'Conversion failed; do not substitute a checkpoint' }
cmake -S $runtime -B (Join-Path $taskRoot 'host') -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_EXAMPLES=ON -DGGML_NATIVE=OFF -DBUILD_SHARED_LIBS=OFF
if ($LASTEXITCODE) { throw 'Host configure failed' }
cmake --build (Join-Path $taskRoot 'host') --config Release --target whisper-quantize whisper-cli -j 4
if ($LASTEXITCODE) { throw 'Host build failed' }
& (Join-Path $taskRoot 'host/bin/Release/whisper-quantize.exe') (Join-Path $taskRoot 'ggml-model.bin') (Join-Path $taskRoot 'ggml-tiny-ar-quran-q5_0.bin') q5_0
if ($LASTEXITCODE) { throw 'Q5_0 quantization failed' }
$hash = (Get-FileHash (Join-Path $taskRoot 'ggml-tiny-ar-quran-q5_0.bin') -Algorithm SHA256).Hash.ToLowerInvariant()
if ($hash -ne '3c739c6e19e72d61cbe3f130a4340f4f1a4d6d4732f7f25b985ecccee75b9df9') { throw 'Converted artifact differs from validated model' }
Write-Output 'Pinned Quran tiny Q5_0 ready; use push_model.py after installing the debug APK.'
