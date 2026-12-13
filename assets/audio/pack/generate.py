import numpy as np
from scipy.signal import butter,sosfilt
from pathlib import Path
import wave
R=44100; root=Path(__file__).parent; rng=np.random.default_rng(42)
def noise(t,lo,hi): return sosfilt(butter(2,[lo,hi],fs=R,btype='bandpass',output='sos'),rng.normal(size=len(t)))
def hit(t,f,dec): return np.sin(2*np.pi*f*t)*np.exp(-t/dec)
def burst(t,lo,hi,dec): return noise(t,lo,hi)*np.exp(-t/dec)
def save(p,x,peak=.75):
 p=root/p; p.parent.mkdir(parents=True,exist_ok=True); x=x*min(peak/(np.max(np.abs(x))+1e-9),10); x[:100]*=np.linspace(0,1,100); x[-220:]*=np.linspace(1,0,220)
 with wave.open(str(p),'wb') as w:w.setparams((1,2,R,0,'NONE','not compressed'));w.writeframes((x*32767).astype('<i2').tobytes())
def event(kind,i):
 d={'shot':.65,'empty':.16,'casing':.65,'mag_out':.35,'mag_in':.4,'charge':.65,'swap':.65,'vault':.65,'gear':.45,'body':.35,'armor':.45,'wood':.8,'glass':.9,'metal':.85}.get(kind,.3); t=np.arange(int(R*d))/R; f=rng.uniform(.9,1.1); x=np.zeros_like(t)
 def add(at,fn):
  k=int(at*R); x[k:]+=fn(t[:len(t)-k])
 if kind=='shot': x=1.8*burst(t,100,6500,.035)+1.4*hit(t,85*f,.065)+.25*burst(t,200,2500,.17)
 elif kind in ('empty','mag_out','mag_in','charge','swap','gear','casing'):
  times={'empty':[0,.035],'mag_out':[0,.12],'mag_in':[0,.19],'charge':[0,.18,.35],'swap':[0,.15,.32],'gear':[0,.09,.19,.29],'casing':[0,.12,.23,.31]}[kind]
  for j,a in enumerate(times): add(a,lambda u,j=j:(.7**j)*(burst(u,700,6500,.018)+.25*hit(u,(2400 if kind=='casing' else 850)*f,.045)+.3*hit(u,180*f,.025)))
 elif kind in ('vault','body','armor'):
  x=hit(t,95*f,.055)+burst(t,90,1400,.07); add(.13,lambda u:.45*burst(u,400,3500,.07));
  if kind=='armor':x+=.4*hit(t,1100*f,.07)
 elif kind in ('wood','glass','metal'):
  for j in range(9):
   a=float(rng.uniform(0,.45)); freq=float(rng.uniform(250,900) if kind=='wood' else rng.uniform(1500,6500)); add(a,lambda u,freq=freq:.4*burst(u,500,8000,.025)+.25*hit(u,freq,.12 if kind=='metal' else .035))
 else:
  notes={'click':[650],'select':[520,780],'confirm':[523,784,1047],'cancel':[660,440],'warning':[330,330]}[kind]
  for j,n in enumerate(notes):add(j*.075,lambda u,n=n:hit(u,n*f,.055)+.12*hit(u,n*2*f,.035))
 return x
sets={'combat':{'shot':4,'empty':4,'casing':4},'weapon':{'mag_out':3,'mag_in':3,'charge':3,'swap':3},'movement':{'vault':4,'gear':4},'character_hit':{'body':4,'armor':4},'destruction':{'wood':3,'glass':3,'metal':3},'ui':{k:2 for k in ['click','select','confirm','cancel','warning']}}
for cat,ks in sets.items():
 for k,n in ks.items():
  for i in range(n):save(Path(cat)/k/f'{i+1:02}.wav',event(k,i),.4 if cat=='ui' else .8)
for k in ['indoor','outdoor','wind']:
 t=np.arange(R*20)/R; x=noise(t,35,350 if k=='indoor' else 1800)*(.6+.25*np.sin(2*np.pi*.2*t)); x+=.12*np.sin(2*np.pi*60*t) if k=='indoor' else 0; save(Path('ambience')/(k+'.wav'),x,.25)
for k,bpm in [('menu',90),('combat',120),('intense',144)]:
 beat=60/bpm; t=np.arange(int(R*beat*64))/R; x=np.zeros_like(t)
 def note(at,d,f,amp):
  start=int(at*R); n=min(int(d*R),len(x)-start); u=np.arange(n)/R; env=np.minimum(u/.025,1)*np.minimum((d-u)/.09,1); x[start:start+n]+=amp*env*(np.sin(2*np.pi*f*u)+.22*np.sin(4*np.pi*f*u))
 for b in range(64):
  base=[110,87.31,130.81,98][b//16]; note(b*beat,beat*.85,base,.18)
  for j in [0,1]:note((b+j*.5)*beat,beat*.45,base*[2,3,4,2.4][(b+j)%4],.07)
  if k!='menu':
   start=int(b*beat*R); u=np.arange(min(int(.16*R),len(x)-start))/R; x[start:start+len(u)]+=.23*hit(u,65,.045)+.12*burst(u,1000,7000,.035)
  if k=='intense':note((b+.5)*beat,beat*.4,base,.15)
 save(Path('bgm')/(k+'.wav'),x,.65)
