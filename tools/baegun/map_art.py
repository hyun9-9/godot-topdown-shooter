"""Draw the planning sheet and in-game map from the same metric roads and elevation."""
from common import *
import cairo, pickle, math, sys
from scipy.ndimage import map_coordinates, gaussian_filter
from scipy.spatial import cKDTree

def ink(c,h,a=1):
    v=bytes.fromhex(h)
    c.set_source_rgba(*(b/255 for b in v),a)

def path(c,pts,close=False):
    c.move_to(*pts[0])
    line=c.line_to
    for p in pts[1:]:line(*p)
    if close:c.close_path()

def text(c,label,x,y,sz,color='213b39',edge=None,outline=2,weight=True,face='Noto Sans CJK KR',align='center',angle=0):
    c.save()
    c.translate(x,y);c.rotate(math.radians(angle))
    c.select_font_face(face,0,cairo.FONT_WEIGHT_BOLD if weight else cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(sz)
    left,top,w,h,_,_=c.text_extents(label)
    x=-left-({'center':.5,'left':0,'right':1}[align])*w
    c.move_to(x,-top-.5*h);c.text_path(label)
    if edge:
        ink(c,edge,.95);c.set_line_width(2*outline);c.set_line_join(1);c.stroke_preserve()
    ink(c,color);c.fill()
    c.restore()

def hillshade(N):
    # Shaded terrain, 50 m contours, regional land cover and urban fill.
    src=land()
    i=np.floor((np.arange(N)+.5)*10000/N).astype(int)
    cover=src[i[:,None],i[None,:]]
    del src
    dem=np.load(CACHE/'dem.npy')
    v=((np.arange(N,dtype='f')+.5)*SIZE/N+512)/16
    z=map_coordinates(gaussian_filter(dem,.85),np.meshgrid(v,v,indexing='ij'),order=1)
    dy,dx=np.gradient(z,20000/N)
    relief=(dx*.68+dy*.72)/np.sqrt(1+dx*dx+dy*dy)
    wash=np.clip((z-48)*.009,0,1)
    forest=gaussian_filter((cover==2).astype('f'),.75)
    blend=np.maximum(forest*.92,wash*.94)
    blend[cover==4]*=.3
    blend[cover==3]=0
    water=(cover==0)|(cover==8)
    palette=np.array([list(bytes.fromhex(h)) for h in ['80bac8','e6e3cd','b6ccaa','d8dbab','ebe3cf','dedccf','c5d3a0','ead8b0','86bdc8']],dtype='f')
    img=palette[cover]
    for i,a in enumerate([116,157,130]):
        img[:,:,i]=img[:,:,i]*(1-blend)+blend*a
    shade=np.clip(relief*134,-65,62)
    shade[water]=0
    shade-=(z>60)*(np.minimum(z%50,50-z%50)<np.clip(np.hypot(dx,dy)*10000/N,0,2.8))*15
    shore=gaussian_filter((~water).astype('f'),N/800)
    shade[water]+=shore[water]*68-5
    img+=shade[:,:,None]+np.random.default_rng(103).normal(0,2.1,(N,N,1)).astype('f')
    buf=np.empty((N,N,4),np.uint8)
    buf[:,:,3]=255
    buf[:,:,:3]=np.clip(img[:,:,::-1],0,255)
    return cairo.ImageSurface.create_for_data(buf,cairo.FORMAT_RGB24,N,N)

def base(N):
    bg=hillshade(N)
    c=cairo.Context(bg)
    c.scale(N/SIZE,N/SIZE)
    streets,buildings=pickle.load(open(CACHE/'base.bin','rb'))
    for k,pts,ends in buildings:
        start=0
        for j in ends:
            path(c,pts[start:j],True)
            start=j
        ink(c,['9d9584','ac866d','98998f','9d9e9c','ae8764'][k-16],.8)
        c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
        c.fill()
    c.set_line_cap(1);c.set_line_join(1)
    # Road casing and structure order including elevated links and covered sections.
    paint={1:('aa613b','f6a454',26),2:('bf7b49','fac477',21),
        3:('bf955f','fadc9d',16),4:('c4a476','ffe7ad',13),5:('bbb499','fff6d5',10),
        6:('c9c2a9','fffdf2',7.4),7:('cdc7b6','fcfaeb',4.6),8:('92896a','a19779',4.5),
        9:('b1ad97','fff9e5',3.0),10:('b1ad97','fff9e5',2.8)}
    from collections import defaultdict
    order=defaultdict(list)
    for k,f,w,pts in streets:
        order[(-1 if f&32 else (1 if f&16 else 0),-k)].append((w,pts))
    for (layer,neg),ways in sorted(order.items()):
        k=-neg
        outer,inner,minw=paint[k]
        if layer==-1:c.set_dash([29,23])
        for border in [True,False]:
            if border and k>6:continue
            ink(c,outer if border else inner,.6 if layer<0 else (.68 if k>=7 else .99))
            for w,p in ways:
                c.set_line_width(max(minw,w*1.2)+(6 if k<=3 else 4) * border)
                path(c,p);c.stroke()
        c.set_dash([])
    bg.write_to_png(str(CACHE/'base.png'))

def scaled(s,w,h=None):
    h=h or w
    out=cairo.ImageSurface(cairo.FORMAT_RGB24,w,h)
    c=cairo.Context(out)
    c.scale(w/s.get_width(),h/s.get_height())
    c.set_source_surface(s)
    c.get_source().set_filter(cairo.FILTER_BEST)
    c.paint()
    return out

if __name__=='__main__' and sys.argv[1]=='base':
    base(2880)
    src=cairo.ImageSurface.create_from_png(str(CACHE/'base.png'))
    scaled(src,1100).write_to_png(str(CACHE/'survey.png'))

paper='f7f3e6'
dark='183739'
red='c74429'
pine='245853'
water='18596d'
points=json.loads((Path(__file__).parent/'sites.json').read_text())
def rule(c,x,y,w,h,color,alpha=1):
    ink(c,color,alpha);c.rectangle(x,y,w,h);c.fill()
def circ(c,x,y,r,col,edge=None,lw=2):
    c.arc(x,y,r,0,math.tau)
    ink(c,col);c.fill_preserve()
    if edge:
        ink(c,edge);c.set_line_width(lw);c.stroke()
    else:c.new_path()

def label_places(c):
    # Layout reference is 1100 units square. Anchor points use projected metres.
    c.save();c.scale(2880/1100,2880/1100)
    for label,x,y,sz in [('월계구',115,69,23),('북원읍',509,90,20),('하진 방면  ↗',991,50,16),
            ('정비산단',854,138,14),('서문구',120,352,23),('서림동',304,334,18),('청솔동',536,462,14),
            ('중앙구',593,391,27),('수림면',924,309,20),('나루리',929,512,17),
            ('성하공단',150,677,18),('강변동',279,744,16),('솔강구',597,735,24),
            ('동천구',841,700,23),('들녘리',943,901,17),('남문구',313,935,24),
            ('새봄동',537,946,16),('북부신도시',123,216,15),('동천신도시',738,632,15)]:
        text(c,label,x,y,sz,dark,paper,2.2)
    for label,x,y in [('운 림 산',315,83),('백 운 산',392,557),('수 림 령',1031,286),('청 학 산',811,1010)]:
        text(c,label,x,y,15,'fffbe6','315946',2)
        ink(c,'fffbe6');path(c,[(x,y-27),(x+6,y-17),(x-6,y-17)],True);c.fill()
    for x,y,a in [(213,855,2),(604,547,-27),(924,567,52)]:
        text(c,'솔  내  강',x,y,16,water,'a8d4d8',1.15,angle=a)
    for name,x,y,a in [('강변대교',361,805,51),('중앙대교',658,553,55),('동천대교',818,477,-42)]:
        text(c,name,x,y,11,'5b4830',paper,1.5,angle=a)
    c.restore()
def marker(c,x,y,i,r=29):
    if i==1:
        circ(c,x,y,r+11,paper,red,4)
    circ(c,x,y,r,red if i==1 else dark,paper,4)
    text(c,'%02d'%i,x,y,r*.95,'fffaeb',face='DejaVu Sans')
def compass(c,x,y):
    circ(c,x,y,59,paper,dark,3)
    text(c,'N',x,y-39,22,dark,face='DejaVu Sans')
    for pts,h in [([(x,y-23),(x-19,y+31),(x,y+15)],red), ([(x,y-23),(x+19,y+31),(x,y+15)],dark)]:
        ink(c,h);path(c,pts,True);c.fill()
def panel(c):
    c.save();c.translate(2880,0)
    rule(c,0,0,804,2880,paper)
    rule(c,0,0,804,429,dark)
    rule(c,58,54,100,8,'ef8054')
    text(c,'103   /   WORLD ATLAS',58,107,29,'f0ce95',face='DejaVu Sans',align='left')
    text(c,'01',740,107,29,'f0ce95',face='DejaVu Sans',align='right')
    text(c,'백운시',54,235,142,'fff9e9',align='left')
    text(c,'B A E G U N    C I T Y',62,365,36,'b5d6c5',face='DejaVu Sans',align='left')
    text(c,'20 × 20 km',741,232,41,'fff9e9',align='right')
    text(c,'400 km²',741,297,35,'b5d6c5',align='right')
    text(c,'주요 거점',58,503,44,dark,align='left')
    text(c,'16   /   POI',740,506,26,pine,align='right',face='DejaVu Sans')
    rule(c,58,551,684,3,dark)
    for i,(name,x,y,note,kind) in enumerate(points,1):
        cy=611+(i-1)*108
        marker(c,95,cy,i,30)
        text(c,name,153,cy-1,35,red if i==1 else dark,align='left')
        text(c,note,740,cy,28,'526963',weight=False,align='right')
        rule(c,60,cy+53,682,1.8,'bec6b6')
    text(c,'범례',60,2354,40,dark,align='left')
    for i,(a,h) in enumerate([('광역 도로','f09a4d'),('간선 도로','f2ce83'),('하천·호수','83bac6'),('시가지','c6bca8'),('산림','89ac8d'),('농경지','d4d8a3')]):
        x,y=60+i%3*234,2434+(i//3)*70
        rule(c,x,y-14,48,28,h);text(c,a,x+68,y,29,dark,align='left',weight=False)
    rule(c,60,2582,684,2,dark)
    for i in range(4):
        rule(c,62+i*144,2670,144,15,dark if i%2==0 else 'a7b6a3')
        text(c,str(i),62+i*144,2641,26,dark,face='DejaVu Sans')
    text(c,'4 km',638,2641,26,dark,face='DejaVu Sans')
    for j,t in enumerate(['한국 지형 기반 가상 도시   ·   북쪽 기준','© OpenStreetMap contributors   /   ODbL 1.0','Geofabrik   ·   Mapzen Terrain Tiles']):
        text(c,t,60,2749+j*41,25,'51635c',align='left',weight=False)
    c.restore()

def make():
    raw=cairo.ImageSurface.create_from_png(str(CACHE/'base.png'))
    c=cairo.Context(raw)
    label_places(c)
    scaled(raw,2048).write_to_png(str(OUT/'city.png'))
    for i,(_,x,y,*_) in enumerate(points,1):marker(c,x*.144,y*.144,i)
    compass(c,115,112)
    out=cairo.ImageSurface(cairo.FORMAT_RGB24,3684,2880)
    c=cairo.Context(out);c.set_source_surface(raw);c.paint()
    panel(c)
    out.write_to_png(str(ROOT/'docs/art/baegun-20km.png'))
    scaled(out,1622,1268).write_to_png(str(ROOT/'docs/art/baegun-overview.png'))
    scaled(out,1280,1001).write_to_png(str(CACHE/'review.png'))
    info=json.loads((CACHE/'summary.json').read_text())
    info.update(origin=[X,Y],size=SIZE,sites=points)
    (OUT/'city.json').write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n')

if __name__=='__main__' and sys.argv[1]=='sheet':make()
