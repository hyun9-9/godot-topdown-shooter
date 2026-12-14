"""사용자가 만들어 준 나무·자갈 음원(wood_gravel_sounds.zip, 2026-12-14)에서 고른 파일을 팩에 넣을 형태로 다듬는다.

    python prepare_user_sounds.py <wood_gravel_sounds.zip 또는 그것을 푼 폴더>

이 폴더의 <재질>/<행동>/NN.wav로 쓴다. 파이썬 기본 모듈만 쓴다.

소리 자체(음색, 크기)는 건드리지 않는다. 하는 일은 둘뿐이다.
- 앞의 빈 구간 자르기: 그 파일에서 가장 큰 순간보다 24dB 넘게 작은 앞부분을 잘라 낸다 (5ms는 남기고 3ms에 걸쳐 올린다).
  나무 발소리와 착지 소리가 0.04~0.09초 늦게 시작해서, 다른 재질과 같은 때에 나도록 맞춘 것이다. 슬라이드는 자르지 않는다
- 끝 다듬기: 마지막 10ms를 줄여 소리가 뚝 끊기지 않게 한다

고른 파일(CHOSEN)과 뺀 이유는 개발일지 "사용자가 만든 나무·자갈 음원 넣기" 절에 있다.
번호는 01부터 이어지게 다시 매긴다 (오디오 관리자는 01부터 번호가 이어서 있는 파일까지를 그 소리의 변형으로 센다).
"""
import array
import io
import math
import sys
import wave
import zipfile
from pathlib import Path

root = Path(__file__).parent
# (재질, 행동) → 받은 파일 중 쓸 번호
CHOSEN = {
    ("wood", "walk"): [1, 2, 3, 4, 5],
    ("wood", "run"): [1, 2, 3, 4, 5],
    ("wood", "land"): [1, 2, 3, 4, 5],
    ("wood", "slide"): [1, 2],
    ("gravel", "walk"): [1, 2, 3, 4],
    ("gravel", "run"): [1, 2, 3, 4, 5],
    ("gravel", "slide"): [1, 2, 3, 4],
}
LEAD_DB = -24.0      # 가장 큰 순간보다 이만큼 작은 앞부분은 빈 구간으로 본다
KEEP = 0.005         # 자른 자리 앞에 남기는 시간 (초)
FADE_IN = 0.003
FADE_OUT = 0.010


def load(source, name):
    """(샘플 속도, 16비트 샘플 목록)"""
    data = zipfile.ZipFile(source).read(name) if source.is_file() else (source / name).read_bytes()
    with wave.open(io.BytesIO(data)) as clip:
        if clip.getsampwidth() != 2 or clip.getnchannels() != 1:
            raise ValueError(name + ": 16비트 모노가 아니다")
        samples = array.array("h")
        samples.frombytes(clip.readframes(clip.getnframes()))
        if sys.byteorder == "big":
            samples.byteswap()
        return clip.getframerate(), [float(value) for value in samples]


def prepare(samples, rate, trim):
    cut = 0
    if trim:
        step = int(rate * 0.005)
        levels = [math.sqrt(sum(value * value for value in samples[i:i + step]) / step) for i in range(0, len(samples) - step + 1, step)]
        limit = max(levels) * 10 ** (LEAD_DB / 20)
        first = next(index for index, level in enumerate(levels) if level > limit)
        cut = max(0, first * step - int(rate * KEEP))
        if cut > 0:
            samples = samples[cut:]
            count = int(rate * FADE_IN)
            for i in range(count):
                samples[i] *= i / (count - 1)
    count = int(rate * FADE_OUT)
    for i in range(count):
        samples[len(samples) - count + i] *= (count - 1 - i) / (count - 1)
    return [int(round(value)) for value in samples], cut / rate


def save(path, rate, samples):
    data = array.array("h", samples)
    if sys.byteorder == "big":
        data.byteswap()
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as clip:
        clip.setnchannels(1)
        clip.setsampwidth(2)
        clip.setframerate(rate)
        clip.writeframes(data.tobytes())


def main():
    source = Path(sys.argv[1])
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else root
    for (material, action), numbers in CHOSEN.items():
        for new_number, number in enumerate(numbers, 1):
            name = f"{material}_{action}_{number:02}.wav"
            rate, samples = load(source, name)
            samples, cut = prepare(samples, rate, trim=action != "slide")      # 슬라이드는 길이가 동작 시간과 맞아야 한다
            save(out / material / action / f"{new_number:02}.wav", rate, samples)
            print(f"{material}/{action}/{new_number:02}.wav  <- {name}  cut {cut * 1000:.0f} ms  length {len(samples) / rate:.3f} s")


if __name__ == "__main__":
    main()
