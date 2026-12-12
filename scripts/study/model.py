"""Pin both the inference program and weights. No credentials or repository code as model plugins."""
import hashlib, platform, subprocess, sys, zipfile
from pathlib import Path
root=Path(sys.argv[1]).resolve()
def download(url, name, expected):
    path=root/name
    subprocess.run(['curl','--proto','=https','--proto-redir','=https','--max-time','240','--retry','2',
                    '-fsSL',url,'-o',str(path)],check=True)
    with path.open('rb') as f:
        assert hashlib.file_digest(f,'sha256').hexdigest()==expected, name
    return path
mac=platform.system()=='Darwin'
arch, digest = ('macos-arm64','b6c39b7133aa5f9e8f428a45e073ab824be6ee6187ce505d5a2a31ca0c5487e5') if mac else (
    'win-cpu-x64','7854c368e751b59997d5f41bcd5c68d8fd2de228799528d0428f68a471c70184')
archive=download(f'https://github.com/ggml-org/llama.cpp/releases/download/b7370/llama-b7370-bin-{arch}.zip','runner.zip',digest)
if mac:
    subprocess.run(['unzip','-qo',str(archive),'-d',str(root/'bin')],check=True)
else:
    zipfile.ZipFile(archive).extractall(root/'bin')
runner=next((root/'bin').rglob('llama-completion'+('' if mac else '.exe')))
print(runner,flush=True)
download('https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf',
         'model.gguf','6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e')
(root/'runner.path').write_text(str(runner),encoding='utf-8')
