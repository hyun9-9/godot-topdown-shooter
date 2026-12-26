"""Pillow와 Noto Sans CJK가 필요하다. HTML 갱신 후 python3 tools/atlas/render.py 출력폴더 로 실행한다."""
from PIL import Image,ImageDraw,ImageFont
import json, math, random, functools, sys, zipfile
from pathlib import Path
art=Path(__file__).resolve().parents[2]/'docs'/'art'
html=(art/'atlas.html').read_text(encoding='utf-8')
obj=json.JSONDecoder().raw_decode(html.split('const data=',1)[1])[0]
if len(sys.argv)!=2: raise SystemExit("사용법  python3 tools/atlas/render.py 출력폴더")
folder=Path(sys.argv[1])
folder.mkdir(parents=True,exist_ok=True)
R=str(folder)
T=obj['cities']
S=2
ivory='#f1f2dd'; mint='#84edce'; amber='#ffc96b'; blue='#85bfdd'
@functools.lru_cache(None)
def font(sz,b):
 return ImageFont.truetype('/usr/share/fonts/opentype/noto/NotoSansCJK-'+('Bold' if b else 'Regular')+'.ttc',int(sz*S),index=1)
def init(w,h):
 global im,d
 im=Image.new("RGB",(w*S,h*S),'#0e1e23');d=ImageDraw.Draw(im)
def save(name):
 im.resize((im.width//2,im.height//2),Image.Resampling.LANCZOS).save(R+'/'+name+'.png')
def text(x,y,s,sz=16,c=ivory,b=False,a='lm'):
 d.text((int(x*S),int(y*S)),s,font=font(sz,b),fill=c,anchor=a)
def line(x,y,x2,y2,c,w=1):
 d.line((x*S,y*S,x2*S,y2*S),fill=c,width=max(1,round(S*w)))
def box(x,y,x2,y2,c,r=0,out=None):
 d.rounded_rectangle((x*S,y*S,x2*S,y2*S),radius=r*S,fill=c,outline=out,width=S)
def disc(x,y,r,c):
 d.ellipse(((x-r)*S,(y-r)*S,(x+r)*S,(y+r)*S),fill=c)
def rose(x,y):
 text(x,y-29,'N',15,ivory,True,'mm')
 for i,c in [(1,mint),(-1,ivory)]:
  d.polygon([(x*S,(y-16)*S),((x+11*i)*S,(y+13)*S),(x*S,(y+6)*S)],fill=c)
def ruler(x,y,w,val):
 line(x,y,x+w,y,ivory,2)
 for f in (0,.5,1):line(x+w*f,y-5,x+w*f,y+2,ivory,2)
 text(x+w/2,y-17,val,14,ivory,False,'mm')
init(1920,1860)
text(60,37,'103동     /     동부 광역 지도                    01    —    26',17,mint,True)
text(57,90,'솔내강과 남부 고갯길',42,ivory,True)
text(1861,46,'신규 구간   4,096 × 3,472 m      /      게임 좌표 기준',18,amber,True,'rm')
houses=sum(len(t['lots']) for t in T+obj['villages'])
upper=sum(a[4] for t in T+obj['villages'] for a in t['lots'])
text(1861,91,f'건물 {houses:,}동      /      2층 건물 {upper:,}동      /      수색 위치 {2*(houses+upper):,}곳',22,ivory,False,'rm')
box(49,145,1871,1695,'#182f30',12,'#33504c')
x=lambda a: 93+a*.4
y=lambda a: 252+a*.4
random.seed(555)
for i in range(3500):
 u=random.randint(69,1849); v=random.randint(164,1680)
 if (math.sin(u*.022+v*.01)+math.cos(v*.043-u*.01))>.1:
  disc(u,v,random.choice([2,3,4,6]),random.choice(['#1a3834','#1c3a37','#203f3a']))
for i in range(0,4400,200):line(x(i),165,x(i),1670,'#25403e',.5)
for i in range(0,3500,200):line(65,y(i),1850,y(i),'#25403e',.5)
box(x(281),y(16),x(4377),y(3488),None,0,'#38534d')
for j,path in enumerate(obj['trails']):
 pts=[(x(u)*S,y(v)*S) for u,v in path]
 for color,width in [('#0e2029',7),('#d9ab71',2)]:
  d.line(pts,color,width=width*S,joint='curve')
for j,village in enumerate(obj['villages']):
 a,b=x(village['x']),y(village['y'])
 for u,v,k,n,up in village['lots']:
  box(x(u)-3,y(v)-2.6,x(u)+3,y(v)+2.6,[blue,'#abd7c3','#f8cf8d','#f8cf8d','#9fb0a9','#9fb0a9','#f8cf8d','#abd7c3','#abd7c3','#9fb0a9'][k],1)
 box(a-93,b+27,a+93,b+62,'#11272d',5)
 text(a-78,b+44,village['name'],19,ivory,True)
 text(a+77,b+44,str(len(village['lots']))+'동',15,mint,False,'rm')
for i,t in enumerate(T):
 a,b=x(t['x']),y(t['y'])
 box(a-99,b-99,a+99,b+99,'#233e3e',4)
 for u,v,k in t['roads']:
  line(a+u*19.2,b+v*19.2,a+(u+1-k)*19.2,b+(v+k)*19.2,'#637b7e',1.3)
 for u,v,k,n,up in t['lots']:
  box(x(u)-2.7,y(v)-2.4,x(u)+2.7,y(v)+2.4,[blue,'#abd7c3','#f8cf8d','#f8cf8d','#9fb0a9','#9fb0a9','#f8cf8d','#abd7c3','#abd7c3','#9fb0a9'][k],.4)
for key,c,w in [('river','#5c979a',21),('river','#276282',17),('river','#4285a0',1),('route','#0d2529',6),('route','#ecc37e',2)]:
 path=[(x(u)*S,y(v)*S) for u,v in obj[key]]
 d.line(path,c,width=w*S,joint='curve')
for col,w in [('#112829',6),('#ffce79',2.5)]:
 for i in [42,450,1314]:line(x(281),y(i),x(4377),y(i),col,w)
 for t in T[:5]:line(x(t['x']),y(42),x(t['x']),y(3488),col,w)
for i,t in enumerate(T):
 a,b=x(t['x']),y(t['y'])
 disc(a,b,7,'#0b1e21');disc(a,b,4,amber)
 if i<5:
  disc(a,y(42),4,amber)
  zb=y(dict(obj['river'])[t['x']])
  line(a,zb-12,a,zb+12,'#102329',10)
  line(a,zb-12,a,zb+12,ivory,5)
  box(a+9,zb-1,a+103,zb+26,'#12272e',6)
  text(a+56,zb+12,obj['bridges'][i],15,'#b7e3ed',True,'mm')
 q=170 if i<5 else 894
 box(a-118,q,a+118,q+70,'#102429',7,'#365354')
 text(a-98,q+22,'%02d'%(i+1),15,amber,True)
 text(a-61,q+21,t['name'],23,ivory,True)
 text(a+98,q+23,str(len(t['lots']))+'동',16,mint,True,'rm')
 text(a-60,q+51,t['title'],16,'#b5cfc8')
box(x(-41),y(17),x(281),y(158),'#32685d',3,mint)
box(x(-23),y(-23),x(19),y(17),'#32685d',1,mint)
for zz in [42,87,134]:line(x(-40),y(zz),x(281),y(zz),mint,1.6)
line(x(0),y(-16),x(0),y(151),mint,1.4)
disc(x(0),y(2),8,'#0b2b28');disc(x(0),y(2),5,mint)
text(77,342,'103동',23,mint,True)
text(77,373,'기존 동네 · 동부',15,ivory)
text(77,401,'출발 지점',15,'#98c7c1')
text(88,588,'솔 내 강',21,'#86d8ed',True)
rose(1815,327)
ruler(78,942,140,'350 m')
text(64,1740,'●   기존 동네',17,mint,True)
text(245,1740,'━   간선·강변도로',17,amber,True)
text(454,1740,'━   솔내강',17,'#86d8ed',True)
text(625,1740,'■   주택',17,blue,True)
text(760,1740,'■   상업',17,'#abd7c3',True)
text(891,1740,'■   의료 · 치안',17,'#f8cf8d',True)
text(1088,1740,'■   정비 · 물류',17,'#9fb0a9',True)
text(1858,1740,'한 칸 200 m     /     북쪽이 위',17,'#add0c5',False,'rm')
line(60,1776,1860,1776,'#344d50')
text(60,1810,'북쪽 도심에서 다리를 건너 남쪽으로 가면 농경지와 산림길, 고갯길을 만납니다. 건물 검색 지도에서 마을별 출입구와 수색 위치를 확인하세요.',18,'#abc5bb')
save('map')
(art/'ten-cities.png').write_bytes((folder/'map.png').read_bytes())

pal=['#90a9bc','#97dc87','#f39093','#fb6c62','#a995ed','#c6b1fd','#efb94f','#74cdcb','#ffbf99','#cbb78b']
chars=['주','식','약','의','차','철','치','옷','밥','창']
finds=['옷장 · 찬장','계산대 · 상품 진열대','약장 · 조제대','응급 보관함 · 처치대','공구함 · 부품 선반','철재 보관함 · 작업대','무기함 · 장비함','옷걸이 · 재고함','식자재 선반 · 냉장고','화물 상자 · 보급 선반']
with zipfile.ZipFile(R+'/cities.zip','w',zipfile.ZIP_DEFLATED) as archive:
 archive.write(R+'/map.png','00 전체.png')
 archive.write(art/"atlas.html","건물 검색.html")
 for i,t in enumerate(T):
  init(1640,1320)
  text(40,38,'103동   /   동부 탐사 지도      %02d    —    26'%(i+2),18,mint,True)
  text(38,88,t['name']+'    '+t['title'],36,ivory,True)
  text(1599,49,'도시 중심    X %d    Z %d'%(t['x'],t['y']),18,mint,True,'rm')
  text(1599,85,'건물 %d동     /     수색 위치 %d곳     /     도심 480 × 480 m'%(len(t['lots']),sum(2+2*a[4] for a in t['lots'])),20,ivory,False,'rm')
  box(40,140,1170,1270,'#26423e',7)
  for j in range(11):
   k=65+108*j
   for col,w in [('#64966c',3)]:
    line(k,149,k,1262,col,w);line(48,k+100,1162,k+100,col,w)
  for j,l,h in t['roads']:
   a=605+j*108;b=705+l*108
   wide=(j==0 if h else l==0)
   for col,w in [('#122634',19 if wide else 14),(amber if wide else '#66838d',2)]:
    line(a,b,a+108*(1-h),b+108*h,col,w)
  for u,v,k,num,up in t['lots']:
   a=605+(u-t['x'])*2.25;b=705+(v-t['y'])*2.25
   box(a-15.75,b-13.5,a+15.75,b+13.5,pal[k],2)
   text(a,b,chars[k],15,'#13242b',True,'mm')
   if up:disc(a+11,b-9,2.45,"#0e1e23")
   dy= 1 if (num-1)%4>=2 else -1
   line(a-3,b+dy*15,a+3,b+dy*15,ivory,2)
  text(1210,174,'건물 유형',23,ivory,True)
  rose(1565,181)
  for k in range(10):
   b=257+85*k
   box(1210,b-16,1244,b+16,pal[k],3);text(1227,b,chars[k],17,'#102328',True,'mm')
   text(1261,b-7,obj['kinds'][k],20,ivory,True)
   text(1261,b+21,finds[k],15,'#adc9c2')
   text(1589,b-6,'%d동'%sum(j[2]==k for j in t['lots']),18,pal[k],True,'rm')
  line(1210,1088,1590,1088,'#49665d')
  text(1210,1124,'흰 눈금은 출입문 방향',17,ivory,True)
  text(1210,1156,'검은 점은 2층 건물   ·   층마다 수색 위치 2곳',16,'#bdd0c8')
  text(1210,1243,'보행 골목은 녹색',17,amber,True)
  ruler(1479,1249,108,'48 m')
  save('town-%02d'%i)
  archive.write(R+'/town-%02d.png'%i,'%02d %s.png'%(i+1,t['name']))
 for i,t in enumerate(obj['villages']):
  init(1640,1050)
  text(40,40,'103동   /   남부 마을 지도      %02d    —    26'%(i+12),18,mint,True)
  text(38,94,t['name']+'    '+t['title'],38,ivory,True)
  text(1598,45,'교차로    X %d    Z %d'%(t['x'],t['y']),19,mint,True,'rm')
  text(1598,90,'건물 %d동     /     수색 위치 %d곳     /     북쪽은 %s'%(len(t['lots']),sum(2+2*a[4] for a in t['lots']),T[5+i%5]['name']),20,ivory,False,'rm')
  box(40,150,1600,735,['#364737','#213f36','#283e41'][i//5],8)
  rose(1555,207)
  zmin=min(row[1] for row in t['line']+t['lots'])
  zmax=max(row[1] for row in t['line']+t['lots'])
  X=lambda n:820+(n-t['x'])*1.82
  Z=lambda n:445+(n-(zmin+zmax)/2)*1.82
  for j in range(-8,9):
   line(X(t['x']+j*48),155,X(t['x']+j*48),731,'#39544b')
  path=[(X(u),Z(v)) for u,v in t['line']]
  for color,w in [('#102938',19),(amber,2)]:
   line(820,150,820,735,color,w)
   for (a,b),(e,f) in zip(path,path[1:]):
    line(max(40,a),b,min(1600,e),f,color,w)
  for u,v,k,n,up in t['lots']:
   a=X(u); b=Z(v); dy=1 if n%2==0 else -1
   box(a-13,b-11,a+13,b+11,pal[k],2)
   text(a,b,chars[k],14,'#102328',True,'mm')
   if up:disc(a+9,b-7,2.1,"#0e1e23")
   line(a-4,b+dy*13,a+4,b+dy*13,ivory,2.2)
   text(a,b-dy*25,'%03d'%n,14,ivory,True,'mm')
  ruler(72,702,87.36,'48 m')
  for k in range(10):
   a=57+(k%5)*312
   b=794+84*(k//5)
   box(a,b-15,a+32,b+17,pal[k],3)
   text(a+16,b+1,chars[k],16,'#102328',True,'mm')
   text(a+45,b-6,obj['kinds'][k]+'   %d동'%sum(q[2]==k for q in t['lots']),18,ivory,True)
   text(a+45,b+21,finds[k],15,'#adc9c2')
  line(40,945,1600,945,'#3d5959')
  text(45,991,'숫자는 건물 번호    ·    흰 눈금은 현관    ·    검은 점은 2층 건물    ·    가구마다 E로 모두 챙기거나 F로 물건을 고릅니다.',18,mint)
  save('village-%02d'%i)
  archive.write(R+'/village-%02d.png'%i,'%02d %s.png'%(i+11,t['name']))
