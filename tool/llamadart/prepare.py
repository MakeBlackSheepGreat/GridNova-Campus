"""Prepare an isolated experimental Android ARM64 build from tracked sources."""
import shutil
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[2]
out = Path(tempfile.mkdtemp(prefix='gridnova-gguf-'))
files = subprocess.check_output(
    ['git', 'ls-files', '-z', '--', 'lib', 'android', 'pubspec.yaml',
     'pubspec.lock', 'analysis_options.yaml'], cwd=root,
).decode().split('\0')
for name in filter(None, files):
    target = out / name
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(root / name, target)

shutil.copyfile(Path(__file__).with_name('inference_backend.dart.in'),
                out / 'lib/ai/inference_backend.dart')
spec = out / 'pubspec.yaml'
text = spec.read_text(encoding='utf-8').replace(
    '\ndependencies:\n', '\ndependencies:\n  llamadart: 0.26.2\n', 1)
text += '''
hooks:
  user_defines:
    llamadart:
      llamadart_native_runtimes: [llama_cpp]
      llamadart_native_tag: v1.1.1-3
      llamadart_native_backends:
        platforms:
          android-arm64:
            backends: [cpu]
            cpu_profile: compact
'''
native = root / 'third_party/llamadart_native/android-arm64'
if native.is_dir():
    text += f'      llamadart_native_path: "{native.as_posix()}"\n'
spec.write_text(text, encoding='utf-8')
print(out)
