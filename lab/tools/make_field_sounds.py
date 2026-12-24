"""103동의 비·천둥·작업 소리. 재녹음용 고정 시드 합성기. numpy, scipy만 필요."""
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io.wavfile import write

ROOT = Path(__file__).resolve().parents[1] / "assets/audio/pack"
SR = 32000
rng = np.random.default_rng(103225)


def band(n, low, high):
    sos = signal.butter(2, [low, high], fs=SR, btype='bandpass', output='sos')
    wave = signal.sosfilt(sos, rng.normal(size=n))
    return wave / max(wave.std(), 1e-7)


def layer(out, at, volume, shape):
    i = round(at * SR)
    end = min(i + len(shape), len(out))
    if i < end:
        out[i:end] += shape[:end-i] * volume


def hit(out, at, gain, length, low, high, resonances=(), rise=0.0009):
    n = round(length * 5 * SR)
    t = np.arange(n)/SR
    y = band(n, low, high) * np.exp(-t / length)
    for f, level, sustain in resonances:
        y += level * np.sin(2*np.pi*f*t) * np.exp(-t/sustain)
    layer(out, at, gain, y * (1-np.exp(-t/rise)))


def save(name, index, sound, peak=.76, loop=False):
    path = ROOT / name / f"{index:02d}.wav"
    path.parent.mkdir(parents=True, exist_ok=True)
    if loop:
        # 1초를 겹친 뒤 첫 음표 바로 전의 샘플로 끝낸다.
        u = np.linspace(0, np.pi/2, SR)[:,None]
        sound[SR:2*SR] = sound[SR:2*SR]*np.sin(u) + sound[-SR:]*np.cos(u)
        sound = sound[SR:-SR]
    else:
        k = min(len(sound)//4, int(SR*.065))
        sound[-k:] *= np.cos(np.linspace(0,np.pi/2,k))**2
        sound[:25] *= np.sin(np.linspace(0,np.pi/2,25))**2
    sound -= sound.mean(axis=0)
    # 개별 빗방울을 자르지 않고 전체 파형에 부드러운 포화를 준다.
    sound = np.tanh(sound / (sound.std() * 5))
    sound *= peak / np.abs(sound).max()
    write(path, SR, np.round(sound*32767).astype('<i2'))


def storm(roof):
    n = SR*13
    t = np.arange(n)/SR
    gust = 1 + .12*np.sin(2.42*t) + .09*np.sin(3.53*t+.12)
    base = .25*band(n,85,620) + .08*band(n,800,1800)
    stereo = []
    for _ in range(2):
        y = base + .16*band(n,200,940) + .25*band(n,640,2800)
        if not roof:
            y += .19*band(n,3000,11200) + .18*band(n,1700,5400)
        stereo.append(y * gust)
    for _ in range(1100 if roof else 3500):
        k = rng.uniform(0,13)
        size = rng.uniform(.5,1.6)
        v = .23 + rng.random()**4 * (1.4 if roof else 1.1)
        pan = rng.uniform(.05,.95)
        m = np.zeros(4000)
        if roof:
            hit(m,0,v,.009*size,185,1500,[(rng.uniform(310,520),1.1,.015),(730,.5,.008)])
        else:
            hit(m,0,v,.005*size,900,7800,[(rng.uniform(780,2950),.4,.003)])
        layer(stereo[0],k,np.sqrt(pan),m)
        layer(stereo[1],k,np.sqrt(1-pan),m)
    save("weather/eaves" if roof else "weather/rain",1,np.array(stereo).T,.8,True)


def thunder(index):
    n = int(SR*5.8)
    y = np.zeros(n)
    hit(y,.022,.43,.105,95,1100,rise=.018)
    for k in range(16):
        d = rng.uniform(.09,.6)
        at = .058+k**1.35*.077
        hit(y,at,np.exp(-at/1.9),d,27,rng.uniform(80,225),rise=d*.24)
    y = signal.sosfilt(signal.butter(2,30,fs=SR,btype='highpass',output='sos'),y)
    save("weather/thunder",index,y,.9)


def foley(index):
    r = rng.uniform(.91,1.08)
    y = np.zeros(int(SR*.65))
    hit(y,.005,.46,.016,460,5900,[(460*r,.32,.025)])
    for i in range(32):
        hit(y,.054+i*.008*r,rng.uniform(.15,.42),.005,570,5000)
    hit(y,.339,.53,.034,80,550,[(140*r,.8,.048)])
    hit(y,.357,.28,.015,850,4100)
    save("field/kit",index,y)
    y *= 0
    hit(y,.018,.4,.024,190,900,[(415*r,.75,.044),(880*r,.12,.04)])
    hit(y,.064,.53,.025,700,5800,[(1770*r,.16,.045)])
    hit(y,.097,.32,.026,760,3850)
    hit(y,.171,.18,.034,290,1350,[(294*r,.53,.041)])
    save("field/latch",index,y)
    y *= 0
    hit(y,.006,.41,.08,175,2200,rise=.036)
    for i in range(10):
        hit(y,.018+i*.024*r,rng.uniform(.14,.35),.013,820,5500)
    hit(y,.28,.32,.048,90,510,[(125*r,.42,.042)])
    save("field/cloth",index,y)
    y *= 0
    for i in range(3):
        hit(y,.012+i*.16*r, .82-i*.18,.031,345,4200,[(610*r,.9,.032),(1380*r,.45,.038),(95,.6,.04)])
    save("field/tools",index,y)


def contact(index):
    # 팔에 전달되는 저역과 짧은 접촉음을 분리하고 속이 빈 금속은 뒤쪽에만 남긴다.
    r = rng.uniform(.93, 1.08)
    t = np.arange(round(.49*SR))/SR
    phase = 2*np.pi*r*(66*t+4.8*(1-np.exp(-t/.023)))
    core = (1-np.exp(-t/.001)) * np.exp(-t/.047)*np.sin(phase)
    pipe = core*.93
    hit(pipe, .001, .51, .013, 720, 6900, rise=.0003)
    hit(pipe, .004, .72, .026, 92, 410, [(190*r,.6,.023)])
    hit(pipe, .011, .37, .019, 340, 830, [(435*r,.61,.059),(1023*r,.33,.092),(2312*r,.18,.081)])
    # 짧은 접촉 뒤 관 내부의 배음이 살짝 남는다.
    for freq, amp, tail in ((628,.145,.096), (1650,.096,.081), (2990,.065,.069)):
        pipe += amp*np.sin(2*np.pi*r*freq*t)*np.exp(-t/tail)*(1-np.exp(-t/.004))
    hit(pipe, .051, .18, .055, 140, 1350)
    hit(pipe, .082, .08, .04, 620, 2650)
    save("melee/pipe", index, pipe, .86)
    # 칼날이 스치는 옷감과 가죽. 길게 울리는 쇳소리는 쓰지 않는다.
    blade = core*.20
    hit(blade, .002, .15, .023, 190, 1000, rise=.0025)
    hit(blade, .014, .16, .026, 84, 340)
    for i in range(26):
        v = np.sin(np.pi * (i+1) / 28)**1.3
        hit(blade, .005+i*.005*r, .104*v, .009, 810+i*74, 5200+i*110, rise=.002)
    hit(blade, .074, .19, .026, 390, 1340, [(1370*r,.32,.042)])
    hit(blade, .123, .08, .031, 95, 540)
    save("melee/knife", index, blade, .79)


if __name__ == '__main__':
    for covered in (False, True):
        storm(covered)
    for i in (1,2):
        thunder(i)
        foley(i)
    rng = np.random.default_rng(103911)
    for i in (1,2,3):
        contact(i)
