"""Details at walking height. Fixed seeds keep both builds and playthroughs identical."""
from mesh import (rng, local, box, strip, face, tube, hit, shadow, text_at, tint, unit,
                  mul, add, sub, UP, FRONT, NIGHT, LIGHT, GOLD, STEEL, sin, cos, tau, pi)

GREEN = ['6e823f','61763f','718541','526943','819348','8e9743']
PAINT = 'e1dec9'


def crown(x,y,z,w,h,d,color,sides=7):
    # Faceted lobes with dark undersides and a warm sunlit crown.
    mid=(x,y,z)
    rings=[]
    for j,(scale,dy) in enumerate([(.68,-.68),(1,0),(.74,.68)]):
        ring=[]
        for k in range(sides):
            rad=(k+j*.36)*tau/sides
            ring.append((x+cos(rad)*scale*w*rng.uniform(.86,1.14),
                         y+(dy+rng.uniform(-.11,.11))*h,z+sin(rad)*scale*d*rng.uniform(.86,1.14)))
        rings.append(ring)
    for i in range(sides):
        for j in range(4):
            if j==0:
                tris=[[(x,y-h,z),rings[0][i-1],rings[0][i]]]
            elif j==3:
                tris=[[(x,y+h,z),rings[-1][i-1],rings[-1][i]]]
            else:
                a,b=rings[j-1],rings[j]
                tris=[[a[i-1],b[i-1],a[i]],[b[i-1],b[i],a[i]]]
            for tri in tris:
                out=sub(mul(add(add(*tri[:2]),tri[2]),1/3),mid)
                face(tri,tint(color,(.60+j*.145)*rng.uniform(.9,1.12)),out)


def tree(x,z,size=1,fall=False):
    s=size
    stem=(x+.12*s,2.15*s,z)
    tube((x,0,z),stem,.145*s,'665141',8,.093*s)
    leaves=['c98c39','d9a244','dbad44','b8752f'] if fall else GREEN
    for n in range(6):
        a=n*2.4
        end=(x+cos(a)*s, (2.69+n*.15)*s,z+sin(a)*s)
        tube((x+.1*s,(1.65+n*.13)*s,z),end,.074*s,'6d5542',6,.028*s)
        crown(*end,1*s,.85*s,.98*s,rng.choice(leaves),8)
    crown(x,3.68*s,z,1.33*s,1.14*s,1.33*s,rng.choice(leaves),9)


def planter(key,x,z,length,depth=1.08,angle=0,trees=False):
    with local(x,0,z,angle,key):
        hit(key,'planter',0,0,length,depth,.88)
        shadow(0,0,length*1.36,depth*2.48,.78)
        box(0,.175,0,length,.35,depth,'9b9586')
        box(0,.35,0,length+.06,.10,depth+.055,'c1b6a1')
        strip(0,0,length-.17,depth-.18,'594939',.405,'stone')
        for side in [-1,1]:
            box(0,.074,side*depth/2,length,.14,.011,'7a756b')
        n=int(length/.51)
        for i in range(n):
            cx=-length/2+(i+.5)*length/n
            crown(cx,.59,rng.uniform(-.09,.09),.42,rng.uniform(.30,.51),depth*.42,rng.choice(GREEN))
            if i%3==0:
                crown(cx+.13,.54,.31,.24,.29,.24,rng.choice(['9f5e3f','8e9044','ba8d43']),5)
        if trees:
            for side in [-1,1]:
                tree(side*length*.32,0,rng.uniform(.85,1.13),side==1)


def lamp(key,x,z):
    with local(x,0,z,name=key):
        hit(key,'post',0,0,.33,.33,4.7)
        shadow(0,0,.94,.89)
        tube((0,0,0),(0,.58,0),.16,'434c4b',8,.124)
        tube((0,.58,0),(0,4.78,0),.082,'5a6361',8,.054)
        for j in range(3):
            tube((0,.08+.16*j,0),(0,.157+.16*j,0),.162,GOLD)
        tube((0,4.59,0),(.69,4.98,0),.046,STEEL)
        box(.87,4.97,0,.72,.127,.343,NIGHT,'metal',True)
        box(.93,4.89,0,.54,.061,.268,'e4dbb2','metal',True)


def cone(x,z):
    # Flexible traffic cones have a narrow solid base.
    with local(x,0,z,rng.uniform(-17,17)):
        hit('Cone%02d'%int(x*10+z*100),'post',0,0,.36,.36,.63)
        shadow(0,0,.82,.76)
        box(0,.037,0,.423,.074,.423,'333438')
        for h,h2,c in [(0,.19,'db582e'),(.19,.30,LIGHT),(.30,.40,'eb6938'),(.40,.49,LIGHT),(.49,.62,'e76333')]:
            tube((0,h+.074,0),(0,h2+.074,0),.181-h*.222,c,10,.181-h2*.222)
        tube((0,.694,0),(0,.702,0),.029,'893e26')


def bollard(key,x,z):
    hit(key,'post',x,z,.23,.23,.92)
    shadow(x,z,.62,.60)
    tube((x,.012,z),(x,.92,z),.097,'343d42',10)
    for y in [.17,.69,.81]:
        tube((x,y,z),(x,y+.063,z),.101,GOLD,10)
    tube((x,0,z),(x,.074,z),.145,'4b5050',10)


def drain(x,z):
    strip(x,z,.45,.88,'303334',.009,'stone')
    for i in range(10):
        strip(x,z-.402+.089*i,.418,.044,'616463',.012,'stone')
    strip(x,z,.035,.86,'686965',.014,'stone')


def bay(x,z,first):
    if first:
        strip(x,z,5.36,.087,PAINT)
    strip(x,z-3,5.36,.087,PAINT)
    for s in [-1,1]:
        strip(x+2.636*s,z-1.5,.088,2.91,PAINT)
    side=1 if x>0 else -1
    sx=x+1.92*side
    box(sx,.062,z-1.5,.18,.124,1.55,'363c3d')
    for dz in [-.47,.47]:
        box(sx,.077,z-1.5+dz,.187,.108,.29,GOLD)
    # Walking across a wheel stop is allowed.


def crossing(z):
    for i in range(7):
        strip(0,z+(i-3)*.33,5.9,.182,PAINT)
    for sign in [-1,1]:
        strip(3.02*sign,z,.071,2.36,'e7b644')


def arrow(x,z,angle=0):
    with local(x,0,z,angle):
        strip(0,.39,.28,1.32,PAINT,.008)
        face([(-.72,.008,-.22),(0,.008,-1.11),(.72,.008,-.22)],PAINT,UP,'paint')


def fence(x,z,length,angle=0):
    with local(x,0,z,angle):
        box(0,.126,0,length,.252,.281,'908d81')
        for h in [.41,.84]:
            box(0,h,0,length,.046,.068,'586261','metal')
        for j in range(int(length/.22)):
            box(j*.22-length/2,.55,0,.023,.66,.024,'414f52')
        for j in range(int(length/2)+1):
            box(j*2-length/2,.47,0,.082,.94,.082,'56605f')


def streets():
    # A shallow terrain slice behind the railings finishes the overview.
    box(0,-.81,-.5,54,1.54,52,'38464b')
    box(0,-.225,-.5,54.03,.42,52.03,'797466')
    strip(0,-.5,54,52,'647047',-.011,'stone')
    strip(0,0,38.4,37.8,'63696b',0,'asphalt')
    for s in [-1,1]:
        hit('EndZ'+str(s),'boundary',0,s*17.25,40,.5,3)
        hit('EndX'+str(s),'boundary',s*19.25,0,.5,36,3)
        fence(s*19.03,0,34,90)
        fence(s*11.3,17.03,15.4)
        fence(s*16,-17,6)
        strip(3.01*s,4.5,.083,9.24,'e7b644')
        strip(3.01*s,-4.5,.083,9.24,'e7b644')
        for z in [9,6,3,0,-3,-6]:
            bay(s*5.85,z,z==9)
        for z in [-7,-1,5,8.25]:
            drain(-9.76 if s < 0 else 9.59,z)
        for z in [-13.1,11.7]:
            strip(s*11,z,.13,1,'e4d4a2')
    # A narrow breach between the two parking rows and the side aisles.
    for z in [8.3,5.3,2.3,-.7,-3.7,-6.7]:
        bay(15.27,z,z==8.3)
    strip(-14.9,0,4.67,27.6,'aaa595',.018,'tile')
    strip(0,-14.31,26,4.96,'aaa595',.019,'tile')
    for i in range(26):
        box(i-12.5,.028,-11.85,.99,.055,.146,'ab5b4d' if i%3 else 'ddd4bf')
        box(-12.55,.027,i-12.5,.146,.054,.99,'c3b8a3')
    for z in [-9.88,10.61]:
        crossing(z)
    arrow(0,7.7)
    arrow(0,-5.8)
    text_at('103',0,.018,-3.4,1.18,'e4dbc0',floor=True)
    for z in [-1.88,-.37,1.14,2.65,4.16,5.67]:
        strip(0,z,.083,.78,'e5bd64')
    for x in [-11,11]:
        arrow(x,-5.4)
        arrow(x,7.6)
    # Entry ramp and a raised barrier arm.
    for s in [-1,1]:
        bollard('Gate'+str(s),s*3.25,12.06)
        bollard('Entry'+str(s),s*3.23,15.64)
        strip(3.18*s,14,.09,5.88,GOLD)
        planter('South'+str(s),s*10.8,15.45,12.28,1.33)
        for j in range(3):
            strip(s*1.45,17.12+.49*j,2.69,.2,'d3af68')
    for i in range(12):
        box(0,.016,16.6+i*.018,6.32,.031,.017,'4c5255')
    for j in range(14):
        strip((j-6.5)*.425,16.70,.422,.48,GOLD if j%2 else NIGHT,.035)
    # Island at the west side of the entry.
    with local(-4.14,0,11.45,name='Entrance'):
        hit('GateIsland','wall',0,0,1.07,2.10,1.2)
        box(0,.106,0,1.07,.212,2.1,'b8ad96')
        box(.25,.7,.6,.44,1,.39,'c48b32')
        box(.25,1.08,.6,.453,.194,.43,NIGHT)
        tube((.23,1.15,.6),(.48,3.85,.6),.054,LIGHT)
        for k in range(5):
            y=1.36+.49*k
            tube((.23+.093*(y-1.15),y,.6),(.23+.093*(y-.96),y+.19,.6),.058,'ce543b')
        box(0,1.13,-.45,.1,2.1,.104,STEEL)
        box(0,2.14,-.45,1.06,1.11,.12,'215770',bottom=True)
        text_at('P',0,2.29,-.381,.79)
        text_at('입주민 전용',0,1.83,-.38,.165)
    cone(-2.64,10.12)
    cone(2.55,9.72)
    cone(2.12,8.74)
    cone(-2.45,-8.27)
    cone(2.65,-6.77)
    # A staggered line of walls makes the east walkway distinct.
    for j,(x,z,length) in enumerate([(9.12,5.63,6.15),(9.12,-5.65,6.1),(12.32,-.1,4.86)]):
        with local(x,0,z,90,'Wall%d'%j):
            hit('Wall%d'%j,'wall',0,0,length,.27,1.22)
            box(0,.58,0,length,1.16,.27,'a59e8d')
            box(0,1.19,0,length+.055,.079,.312,'c2bba7')
            box(0,.164,0,length,.325,.277,'726f63')
            for k in range(4):
                box((k/3-.5)*(length-.22),.625,0,.221,1.25,.36,'898576')
    for x in [-1.79,1.79]:
        bollard('LobbyPost'+str(int(x)),x,-11.93)
    for i,(x,z) in enumerate([(-8.48,8.72),(-8.54,-6.56),(16.8,11.49)]):
        lamp('Lamp%d'%i,x,z)
    for s in [-1,1]:
        planter('North'+str(s),s*7.62,-13.09,9.34,1.48)
        planter('WestBed'+str(s),-8.87,s*4.21,3.85,.91,90)
    # Keep the large crowns at the back of the playable area, clear of the side aisles.
    for x,z in [(-12.25,-14),(-18.58,13.41),(-14.74,-16.47),(16.65,-16.36),(13.65,-16.46)]:
        tree(x,z,.85 if x < -13 else 1.06,x>0)
        hit('Tree'+str(int(x*100)),'post',x,z,.4,.4,3)
    with local(name='SouthGrove'):
        for x in range(-21,24,4):
            tree(x,22+rng.random()*2,rng.uniform(.82,1.28),x%3==0)
    with local(name='EastGrove'):
        for z in range(-16,18,4):
            tree(23,z,rng.uniform(.84,1.38),z%3==0)
    scatter()


def scatter():
    for _ in range(145):
        x,z=rng.uniform(-17,18),rng.uniform(-14,17)
        for _ in range(rng.randint(3,11)):
            px=x+rng.gauss(0,.56)
            pz=z+rng.gauss(0,.53)
            size=rng.uniform(.026,.084)
            with local(px,.028,pz,rng.random()*360):
                face([(-size,0,0),(0,.006,size*.54),(size,0,0),(0,.011,-size*.52)],
                     rng.choice(['b58943','bf8031','76523c','c4ac63','7a793e','af884c']),UP)
    for _ in range(42):
        with local(rng.uniform(-12,13),0,rng.uniform(-11,14),rng.random()*360):
            strip(0,0,.204,.27,rng.choice(['c9bd9d','aba78e','d4cfc4']),.021,'stone')
            for j in range(4):
                strip(0,.038*j-.064,.163,.018,'797875',.023,'stone')
    for _ in range(39):
        x,z=rng.uniform(-12,17),rng.uniform(-10,16)
        for _ in range(rng.randint(4,11)):
            dx,dz=rng.uniform(-.31,.31),rng.uniform(-.23,.17)
            q=(x+dx,.004,z+dz)
            v=mul(unit((dz,0,-dx)),rng.uniform(.005,.017))
            p=(x,.004,z)
            face([add(p,v),add(q,v),sub(q,v),sub(p,v)],'40474a',UP)
            x,z=q[0],q[2]
