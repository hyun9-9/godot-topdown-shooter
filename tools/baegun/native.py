"""Install optional Godot runtime modules from pinned upstream releases (Linux/Windows x64)."""
import hashlib
import io
from pathlib import Path
import urllib.request
from zipfile import ZipFile

DEST = Path(__file__).resolve().parents[2] / "game" / "addons"
MODULES = {
    'effekseer': (
        'https://github.com/effekseer/EffekseerForGodot4/releases/download/1.80.5.1/EffekseerForGodot4-180_5_1.zip',
        '1a4987f748156b4707659e9b96b9e28dad42614e2862dc63ec0da8408e089cb6',
        ['bin/linux/libeffekseer.x86_64.so', 'bin/windows/libeffekseer.x86_64.dll']),
    'terrain_3d': (
        'https://github.com/TokisanGames/Terrain3D/releases/download/v1.1.0-stable/Terrain3D_v1.1.0-stable.zip',
        '51b78bc758f5759cbc8eaaab14e5cf4e8661717e265fdd760f5abf945f15b243',
        [f'bin/libterrain.{os}.{mode}.x86_64.{ext}' for mode in ('debug', 'release')
         for os, ext in [('windows', 'dll'), ('linux', 'so')]]),
}


def install(module):
    url, digest, binaries = MODULES[module]
    with urllib.request.urlopen(url, timeout=80) as response:
        archive = response.read()
    if hashlib.sha256(archive).hexdigest() != digest:
        raise ValueError(f'Unexpected SHA-256 for {module}')
    with ZipFile(io.BytesIO(archive)) as source:
        for name in binaries:
            entry, = [n for n in source.namelist() if n.endswith(f'addons/{module}/{name}')]
            path = DEST / module / name
            path.parent.mkdir(parents=True, exist_ok=True)
            data = source.read(entry)
            if not path.exists() or path.read_bytes() != data:
                path.write_bytes(data)
    print(module, digest)


if __name__ == '__main__':
    for key in MODULES:
        install(key)
