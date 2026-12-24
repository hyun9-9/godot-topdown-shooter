"""실험실 음원, 오디오 관리자와 버스 설정을 게임에 복사하거나 원본과 대조한다."""
import argparse
import filecmp
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LAB = ROOT / "lab"
GAME = ROOT / "game"


def sync(check):
    pack = LAB / "assets/audio"
    files = {p: GAME / p.relative_to(LAB) for p in pack.rglob("*.wav")}
    files[LAB / "scripts/audio/audio_manager.gd"] = GAME / "src/audio/audio_manager.gd"
    files[LAB / "default_bus_layout.tres"] = GAME / "default_bus_layout.tres"
    if not (pack / "pack/surface/concrete/walk/01.wav").is_file():
        raise SystemExit("실험실 음원 누락")
    errors = []
    for src, dst in sorted(files.items()):
        if dst.is_file() and filecmp.cmp(src, dst, shallow=False):
            continue
        if check:
            errors.append(str(dst.relative_to(ROOT)))
        else:
            dst.parent.mkdir(exist_ok=True, parents=True)
            shutil.copyfile(src, dst)
    if errors:
        raise SystemExit("불일치 또는 누락\n" + "\n".join(errors))
    print("검사" if check else "동기화", len(files)-2, "WAV + 오디오 관리자 + 버스")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    sync(parser.parse_args().check)
