import numpy as np
from scipy.signal import butter,sosfilt
from scipy.io.wavfile import read, write
from pathlib import Path
R=44100; root=Path(__file__).parent; rng=np.random.default_rng(42)
materials={'concrete':(100,1800,0.045,[420,780]),'metal':(130,3300,.19,[620,1170,2310]),'wood':(85,1100,.10,[180,350,710]),'grass':(65,4300,.045,[]),'sand':(75,2400,.035,[]),'gravel':(100,3100,.065,[850,1450])}
actions={'walk':(.32,.65),'run':(.36,.85),'land':(.55,.95),'slide':(1.2,.65),'impact':(.48,.8)}
def synth(m,a):
 f,cut,dec,modes=materials[m]; dur,amp=actions[a]; t=np.arange(int(R*dur))/R; y=np.zeros_like(t)
 def noise(lo,hi): return sosfilt(butter(2,[lo,hi],fs=R,btype='bandpass',output='sos'),rng.normal(size=len(t)))
 def hit(at,strength,impact=False):
  u=np.maximum(t-at,0); gate=t>=at; attack=np.minimum(u/.003,1); env=gate*attack*np.exp(-u/(dec*(.65 if impact else 1)))
  z=noise(120,cut)*env*.7+np.sin(2*np.pi*f*rng.uniform(.9,1.1)*u)*np.exp(-u/.035)*gate*attack*(.12 if impact else .55)
  for k in modes: z+=.14*np.sin(2*np.pi*k*rng.uniform(.96,1.04)*u)*env
  return strength*z
 if a=='slide':
  env=np.minimum(t/.08,1)*np.minimum((dur-t)/.18,1); y=noise(180,cut)*env*(.6+.25*np.sin(2*np.pi*13*t))
  for at in rng.uniform(.03,dur-.1,18): y+=hit(at,.12)
 else:
  y+=hit(.008,1,a=='impact')
  if a!='impact': y+=hit(.065 if a=='run' else .105,.45 if a=='walk' else .7)
  if a=='land': y+=hit(.035,.8)
  if a=='impact': y+=noise(1800, min(11000,cut*3))*np.exp(-t/.018)*.65
  if m in ('grass','sand','gravel'):
   for at in rng.uniform(.015,min(.22,dur-.03),12 if m=='gravel' else 7): y+=hit(at,.13 if m!='gravel' else .25,a=='impact')
 y*=np.minimum((dur-t)/.025,1); y*=amp/max(np.max(np.abs(y)),1e-8); return y

def save(p,y): p.parent.mkdir(parents=True,exist_ok=True); write(p,R,(np.clip(y,-1,1)*32767).astype(np.int16))
for m in materials:
 preview=np.zeros(R*13)
 for j,a in enumerate(actions):
  for i in range(5):
   y=synth(m,a)
   # 편집된 발소리와 슬라이드 원본은 그대로 두고 미리보기에만 읽어 쓴다.
   if (a=='slide' or (m in ('concrete','metal','wood','gravel') and a in ('walk','run')) or (m=='wood' and a=='land')):
    original=root/m/a/f'{i+1:02}.wav'
    if not original.exists(): continue
    rate,data=read(original)
    assert rate==R and data.ndim==1
    y=data.astype(float)/32768.0
   else:
    save(root/m/a/f'{i+1:02}.wav',y)
   if i<3 and a in ('walk','run'): at=j*R*2+int(i*R*(.62 if a=='walk' else .38)); preview[at:at+len(y)]+=y
   elif i==0 and a not in ('walk','run'): at=j*R*2; preview[at:at+len(y)]+=y
 save(root/'previews'/f'{m}.wav',preview[:R*10])
