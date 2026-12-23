"""슬라이딩 마찰음 30개(재질 6종 x 변형 5개)를 만든다. 이 폴더의 <재질>/slide/01~05.wav를 덮어쓴다.

    python generate_slide.py              콘크리트, 금속, 잔디, 모래를 다시 만든다
    python generate_slide.py wood gravel  적은 재질만 다시 만든다

나무와 자갈의 slide는 2026-12-14부터 사용자가 만든 음원을 쓴다 (prepare_user_sounds.py). 그래서 재질을 적지 않으면
이 둘은 건드리지 않는다. 재질 이름을 적어서 돌리면 사용자 음원을 덮어쓰게 되니 주의한다.

같은 폴더의 generate.py가 만들던 슬라이드 소리(1.2초)는 초당 13번 떨리는 잡음에 충격음 18개를 얹은 구조라
여러 번 부딪히는 것처럼 들렸다. 여기서는 감속하면서 줄어드는 지속 마찰음으로 만든다.

- 시작: 0.07초에 걸쳐 부드럽게 올라온다. 몸이 닿는 낮은 울림이 작게 한 번 들어간다. 높은 음의 긁힘은 넣지 않는다
- 몸통: 재질별 대역의 마찰 잡음. 크기는 슬라이드 속도(3.9 → 1.5 m/s)를 따라 줄어든다. 주기적인 떨림은 없다
- 끝: 슬라이드가 끝나는 0.96초부터 0.19초 동안 사라진다

고친 내력 (모두 2026-12-06, 사용자가 들어 보고 준 평에 따라)
- 1차: 대역이 넓고 시작이 커서 "시작이 너무 높고 쨍하다" → 2차: 시작을 낮추고 밝기를 generate.py의 재질별 cut 값에 맞췄다
- 2차: "나무와 자갈이 재질과 맞지 않게 느껴진다" → 3차: 잡음의 대역만 다르던 두 재질에 그 재질다운 소리를 넣었다.
  나무는 통 울림(hollow)과 처음 닿을 때의 둔탁한 소리(knock), 자갈은 돌이 구르는 낱알 소리(crunch)
- 3차: "나무는 더 둔탁해야 하고, 자갈은 쇳소리가 더 빠져야 한다" → 4차: 두 재질의 주파수 구성을 같은 재질의 발소리(walk) 쪽으로 내렸다.
  나무는 대역을 100~700Hz로 낮추고 울림을 무디게(710Hz 울림과 중간 대역은 뺌), 치는 소리는 더 낮고 크게.
  자갈은 낱알을 음높이 있는 딱 소리에서 잡음 덩어리로 바꾸고, 대역을 낮추고, 돌더미가 밀리는 낮은 소리(rumble)를 넣었다

BODY는 게임의 기본 슬라이드 시간이다. 바꾸면 scripts/footsteps.gd의 SLIDE_SOUND_BODY도 같이 바꾼다.
generate.py를 다시 돌리면 slide 30개가 예전 방식으로 덮어써지므로, 그 뒤에는 이 스크립트도 다시 돌린다.
"""
import sys
from pathlib import Path

import numpy as np
from scipy.io.wavfile import write
from scipy.signal import butter, sosfilt

R = 44100
BODY = 0.96
TAIL = 0.19
DUR = BODY + TAIL
RISE = 0.07          # 시작할 때 소리가 올라오는 시간 (초)
LEVEL_DB = -18.5     # 가장 큰 구간(0.10~0.25초)의 크기 (dBFS). 예전 슬라이드 소리의 크기(-18)에 맞춘 값
PEAK_LIMIT = 0.8
VARIATIONS = 5
SEED = 20261207
USER_MADE = ("wood", "gravel")      # 사용자가 만든 음원을 쓰는 재질 (prepare_user_sounds.py)
root = Path(__file__).parent

# 재질 → 마찰음 설정
#   band     마찰 잡음의 대역 (Hz). 위쪽 끝은 generate.py의 cut과 같거나 낮다
#   modes    재질이 울리는 주파수(generate.py의 값에서 낮은 것만)와 그 크기. 넓은 대역의 잡음으로 약하게 넣는다
#   rough    거칠기: 크기가 불규칙하게 흔들리는 정도(0~1)와 빠르기(Hz). 주기적이지 않다
#   grains   알갱이: 초당 개수와 크기. 하나하나가 들리지 않는 고운 낱알 (모래)
#   thump    시작할 때 몸이 닿는 낮은 울림의 주파수(Hz)와 크기 (몸통 마찰음 기준)
#   hollow   (나무) 통 울림: 마찰 잡음이 울리는 주파수들, 울림의 날카로움(Q), 섞는 양. Q가 낮을수록 울리지 않고 둔탁하다
#   rub      (지금은 쓰지 않음) 판을 문지르는 중간 대역의 소리 (대역, 크기)
#   knock    (나무) 처음 닿을 때 나무를 치는 둔탁한 소리의 크기
#   rumble   (자갈) 돌더미가 밀리는 낮은 소리 (대역, 크기)
#   crunch   (자갈) 돌이 구르며 부딪히는 낱알 소리: 처음 속도에서의 초당 개수와 크기. 느려질수록 드물어진다
#   top      마지막에 위쪽을 누르는 자리: band 위쪽 끝의 몇 배인가 (기본 3배)
MATERIALS = {
    "concrete": dict(band=(180, 1800), modes=([420], 0.04), rough=(0.35, 38), grains=(0, 0.0), thump=(100, 0.9)),
    "metal": dict(band=(220, 3300), modes=([620, 1170], 0.10), rough=(0.22, 30), grains=(0, 0.0), thump=(130, 0.8)),
    "wood": dict(band=(100, 700), modes=([], 0.0), rough=(0.15, 20), grains=(0, 0.0), thump=(85, 0.5),
                 hollow=([150, 300], 3.5, 1.0), knock=1.3),
    "grass": dict(band=(250, 4300), modes=([], 0.0), rough=(0.45, 9), grains=(0, 0.0), thump=(65, 0.6)),
    "sand": dict(band=(200, 2400), modes=([], 0.0), rough=(0.20, 18), grains=(900, 0.06), thump=(75, 0.7)),
    "gravel": dict(band=(150, 1400), modes=([], 0.0), rough=(0.30, 30), grains=(0, 0.0), thump=(100, 0.6),
                   rumble=((80, 300), 0.75), crunch=(230, 0.8), top=4.0),
}


def bandpass(y, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], fs=R, btype="bandpass", output="sos"), y)


def unit(y):
    return y / (np.std(y) + 1e-9)


def band(rng, n, lo, hi, order=2):
    """lo~hi 대역만 남긴 잡음 (표준편차 1)"""
    return unit(bandpass(rng.normal(size=n), lo, hi, order))


def wander(rng, n, rate, depth):
    """1-depth ~ 1 사이를 불규칙하게 오가는 느린 변화 (rate Hz 아래의 성분만)"""
    y = sosfilt(butter(2, rate, fs=R, btype="lowpass", output="sos"), rng.normal(size=n + R // 4))[R // 4:]
    y = np.clip(y / (2.5 * np.std(y) + 1e-9), -1, 1)
    return 1.0 - depth * (0.5 + 0.5 * y)


def grains(rng, n, per_second, lo, hi):
    """아주 짧은 낱알 소리를 촘촘히 뿌린다. 하나하나가 들리지 않을 만큼 많고 작다"""
    y = np.zeros(n)
    count = rng.poisson(per_second * n / R)
    starts = rng.integers(0, n - 200, size=count)
    for at in starts:
        length = int(rng.uniform(0.0012, 0.0035) * R)
        y[at:at + length] += rng.normal(size=length) * np.exp(-np.arange(length) / (length * 0.3)) * rng.uniform(0.3, 1.0)
    return np.clip(unit(bandpass(y, lo, hi)), -3.5, 3.5)      # 낱알 하나가 튀어 들리지 않게


def crunch(rng, n, per_second, density):
    """돌이 구르며 서로 부딪히는 소리. 짧은 잡음 덩어리를 불규칙하게 뿌린다. 음높이가 있는 소리(사인파)는 쓰지 않는다:
    3차에서 돌마다 음높이를 줬더니 쇳소리처럼 들렸다. 덩어리는 낮은 대역일수록 많다.
    density(0~1)가 낮은 곳에서는 드물고 작다 (느려질수록 덜 구른다)"""
    tracks = [unit(bandpass(rng.normal(size=n), lo, hi)) for lo, hi in ((250, 700), (500, 1300), (1100, 3000))]
    y = np.zeros(n)
    count = rng.poisson(per_second * n / R)
    for at in rng.integers(0, n - 800, size=count):
        if rng.uniform() > density[at]:
            continue
        length = int(rng.uniform(0.005, 0.014) * R)
        k = np.arange(length) / R
        track = tracks[rng.choice(3, p=[0.42, 0.40, 0.18])]
        lump = track[at:at + length] * np.exp(-k / (length / R * 0.30)) * np.minimum(k / 0.0008, 1.0)
        y[at:at + length] += lump * np.exp(rng.normal(0.0, 0.30)) * np.sqrt(density[at])
    return y / (np.sqrt(np.mean(y ** 2)) + 1e-9)


def knock(rng, n, t, low, modes):
    """나무 바닥을 치는 둔탁한 소리 (generate.py의 발소리와 같은 구성: 낮은 울림 + 재질의 울림 + 짧은 잡음).
    발소리보다 낮고 짧게 잡았다"""
    decay = np.exp(-t / 0.07)
    soft = np.minimum(t / 0.008, 1.0)
    y = 0.6 * band(rng, n, 80, 500) * decay
    y += 0.8 * np.sin(2 * np.pi * low * rng.uniform(0.9, 1.1) * t) * np.exp(-t / 0.05)
    for mode in modes:
        y += 0.2 * np.sin(2 * np.pi * mode * rng.uniform(0.96, 1.04) * t) * decay
    return y * soft


def synth(rng, material):
    spec = MATERIALS[material]
    n = int(R * DUR)
    t = np.arange(n) / R
    lo, hi = spec["band"]
    # 변형마다 대역과 줄어드는 모양을 조금씩 다르게
    lo *= rng.uniform(0.95, 1.05)
    hi *= rng.uniform(0.95, 1.05)
    power = rng.uniform(0.70, 0.85)

    # 크기: 부드럽게 올라와서, 속도가 줄어드는 만큼 줄고(끝에서 속도는 처음의 38%), 슬라이드가 끝나면 사라진다
    rise = 0.5 * (1.0 - np.cos(np.pi * np.clip(t / RISE, 0.0, 1.0)))
    speed = 1.0 - 0.62 * np.clip(t / BODY, 0.0, 1.0)
    release = np.where(t > BODY, 0.5 * (1.0 + np.cos(np.pi * np.clip((t - BODY) / TAIL, 0.0, 1.0))), 1.0)
    envelope = rise * speed ** power * release

    # 몸통: 마찰 잡음 + 재질의 울림 + 알갱이
    white = rng.normal(size=n)
    friction = unit(bandpass(white, lo, hi))
    modes, mode_level = spec["modes"]
    for mode in modes:
        center = mode * rng.uniform(0.97, 1.03)
        friction += mode_level * band(rng, n, center * 0.92, center * 1.08) * wander(rng, n, 6, 0.6)
    if "hollow" in spec:
        # 같은 마찰 잡음을 나무통의 울림 주파수로 걸러 섞는다: 긁는 소리 자체가 통통 울린다
        freqs, q, mix = spec["hollow"]
        ring = np.zeros(n)
        for freq in freqs:
            center = freq * rng.uniform(0.96, 1.04)
            ring += unit(bandpass(white, center * (1 - 0.5 / q), center * (1 + 0.5 / q), 1)) * wander(rng, n, 5, 0.5)
        friction += mix * unit(ring)
    if "rub" in spec:
        (rub_lo, rub_hi), rub_level = spec["rub"]
        friction += rub_level * unit(bandpass(white, rub_lo, rub_hi))
    per_second, grain_level = spec["grains"]
    if per_second > 0:
        friction += grain_level * 3.0 * grains(rng, n, per_second, lo * 1.5, hi)
    depth, rate = spec["rough"]
    friction *= wander(rng, n, rate * rng.uniform(0.85, 1.15), depth)
    friction = unit(friction)
    if "rumble" in spec:
        (rumble_lo, rumble_hi), rumble_level = spec["rumble"]
        friction = unit(friction + rumble_level * band(rng, n, rumble_lo, rumble_hi) * wander(rng, n, 14, 0.5))
    if "crunch" in spec:
        per_second, crunch_level = spec["crunch"]
        friction = 0.85 * friction + crunch_level * crunch(rng, n, per_second, np.clip(speed, 0.0, 1.0))
    y = friction * envelope

    # 시작: 몸이 바닥에 닿는 낮은 울림이 작게 한 번
    thump_hz, thump_level = spec["thump"]
    y += rng.uniform(0.85, 1.15) * thump_level * np.sin(2 * np.pi * thump_hz * rng.uniform(0.93, 1.07) * t) * np.exp(-t / 0.05) * np.minimum(t / 0.015, 1.0)
    if "knock" in spec:
        y += spec["knock"] * rng.uniform(0.85, 1.15) * knock(rng, n, t, thump_hz, spec["hollow"][0])

    # 위쪽 끝을 한 번 더 눌러 쨍한 소리가 남지 않게 하고, 가장 큰 구간의 크기를 맞춘다
    y = sosfilt(butter(2, min(hi * spec.get("top", 3.0), 9000), fs=R, btype="lowpass", output="sos"), y)
    y *= np.minimum((DUR - t) / 0.02, 1.0)
    loud = y[int(0.10 * R):int(0.25 * R)]
    y *= 10 ** (LEVEL_DB / 20) / np.sqrt(np.mean(loud ** 2))
    return y * min(1.0, PEAK_LIMIT / np.max(np.abs(y)))


def main():
    wanted = sys.argv[1:] or [material for material in MATERIALS if material not in USER_MADE]
    for index, material in enumerate(MATERIALS):
        if material not in wanted:
            continue
        for i in range(VARIATIONS):
            rng = np.random.default_rng([SEED, index, i])      # 파일마다 따로: 한 재질을 고쳐도 다른 파일이 바뀌지 않는다
            path = root / material / "slide" / f"{i + 1:02}.wav"
            path.parent.mkdir(parents=True, exist_ok=True)
            write(path, R, (np.clip(synth(rng, material), -1, 1) * 32767).astype(np.int16))


if __name__ == "__main__":
    main()
