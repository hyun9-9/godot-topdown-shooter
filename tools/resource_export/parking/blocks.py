"""Apartment street front and shops. Buildings stop at the facade in 2-1."""
from mesh import (local, box, strip, face, tube, hit, shadow, text_at, tint, rng,
                  FRONT, NIGHT, LIGHT, GOLD, STEEL, UP)
from street import crown, tree, planter

TEAL, AQUA, JADE = '214853', '477779', '326b63'
WARM, SAND, PLASTER = 'ddd1b9','c6bba4','ede3ce'
GLASS = ['374e5b','3b5564','455e6a','56707a','58747b','345158','7b9999']


def panes(x,y,z,w,h,n,frame,curtains=False):
    box(x,y,z,w,h,.09,frame,'metal')
    step=(w-.044)/n
    for i in range(n):
        a=x-w/2+.022+(i+.5)*step
        c=rng.choice(GLASS)
        box(a,y,z+.046,step-.055,h-.115,.016,c,'glass')
        if curtains and rng.random()<.55:
            drop=rng.uniform(.21,.89)*(h-.115)
            box(a,y+(h-.115-drop)*.5,z+.056,step-.056,drop,.009,
                rng.choice(['b1aaa0','8f9ca3','798689','d0b698']))
        else:
            # A dark lintel reflected in the upper pane
            box(a,y+h/2-.17,z+.057,step-.055,.19,.007,tint(c,.85),'glass')


def ac(x,y,z,w=.83):
    box(x,y,z,w,.52,.38,'c6bda9',bottom=True)
    for s in [-1,1]:
        box(x+.36*w*s,y-.274,z,.056,.049,.48,'616869')
    tube((x-.072,y,z+.19),(x-.072,y,z+.206),.214,'454f51',14)
    for j in range(-4,5):
        box(x-.072,y+j*.041,z+.21,.436-j*j*.008,.013,.009,'b7b29f')
    box(x+w*.35,y+.12,z+.20,.09,.054,.02,'31676a')


def terrace(x,y,z):
    box(x,y,z,3.87,.15,.73,SAND,bottom=True)
    for i in range(21):
        box(x+(i-10)*.18,y+.47,z+.31,.021,.93,.027,'636c69')
    for k in [.15,.93]:
        box(x,y+k,z+.31,3.71,.049,.053,'596260')
        for s in [-1,1]:
            box(x+s*1.82,y+k,z-.02,.05,.049,.64,'596260')


def lobby():
    # Recessed vestibule, shallow steps and an intercom.
    hit('Steps','apartment',0,.49,4.47,.98,.42)
    shadow(0,1.02,7.54,1.8,.78,.024)
    for j in range(3):
        box(0,.08+j*.135,.48-.12*j,4.36,.167,.99-.23*j,'a9a291')
        box(0,.16+j*.135,.96-.235*j,4.39,.036,.093,'d2c7b1')
    for s in [-1,1]:
        x=s*2.10
        box(x,1.71,.29,.57,3.42,.61,WARM)
        box(x,.42,.32,.59,.84,.63,'757775')
        tube((x,1.38,.64),(x,.97,1.23),.038,STEEL,9,mat='metal')
        tube((x,.1,1.23),(x,.97,1.23),.038,STEEL,9,mat='metal')
        box(s*.877,1.56,.11,1.736,2.24,.14,NIGHT)
        for j in [-1,1]:
            a=s*(.877+j*.389)
            box(a,1.57,.185,.735,1.91,.028,'203442' if j<0 else '364f5a','glass')
        box(s*.88,1.29,.203,1.74,.099,.032,STEEL)
        box(s*.88,1.49,.218,1.74,.042,.011,GOLD)
        box(.084*s,1.53,.228,.036,.59,.058,'d7c9ab','metal')
        box(s*1.43,1.82,.208,.39,.508,.018,'b9b5ac')
        for k in range(4):
            box(s*1.43,1.92-k*.054,.22,.291,.027,.008,'606463')
    panes(0,2.92,.06,3.64,.49,4,NIGHT)
    box(2.11,1.52,.622,.235,.409,.069,NIGHT)
    box(2.11,1.59,.66,.164,.095,.011,'70bec7')
    for j in range(3):
        for k in range(3):
            box(2.11+.048*(j-1),1.49-k*.045,.66,.029,.024,.019,'c8bda4')
    text_at("103",2.10,2.09,.606,.241,TEAL)
    box(0,3.34,.77,5.51,.34,1.58,TEAL,bottom=True)
    box(0,3.51,.77,5.54,.069,1.61,'769995')
    box(0,3.232,1.56,5.54,.055,.03,GOLD)
    box(0,3.49,1.592,2.44,.77,.135,TEAL,bottom=True)
    text_at('103동',0,3.52,1.67,.597,'fff4d7')
    for s in [-1,1]:
        box(s*1.9,3.22,.8,.04,.186,1.40,GOLD,bottom=True)
    # The raised lettering faces the approaching camera even in the steep quarter view.
    text_at('103',0,3.56,.81,1.13,'ffe8ad',floor=True)


def apartment():
    with local(0,0,-14.50,0,'Building103'):
        hit('Building103','apartment',0,-4,26,8,12.8)
        box(0,6.25,-4,26,12.50,8,WARM)
        box(0,1.80,-.014,26.07,3.6,.12,'837e70')
        box(0,.32,.012,26.1,.64,.143,'535e60')
        box(0,7.99,.016,4.49,8.79,.32,AQUA)
        box(0,3.39,.017,26.32,.28,.63,'c3b59f',bottom=True)
        for j in range(4):
            y=3*j
            if j:
                box(0,3.48+y,0,26.16,.096,.36,SAND)
                panes(0,y+1.89,.203,2.12,1.99,3,'e7e0c9',True)
                box(0,y+.74,.233,2.38,.12,.35,'ccd3c6')
            for s in [-1,1]:
                panes(4.95*s,y+1.94,.086,3.65,2.14,5,PLASTER,True)
                panes(10.41*s,y+1.94,.086,3.65,2.14,5,PLASTER,True)
                for x in [4.95,10.41]:
                    box(x*s,y+1.46,.16,3.66,.072,.085,PLASTER)
                    terrace(x*s,y+.76,.29)
                if (j+int(s))%3!=0:
                    ac(s*7.68,y+1.33,.31)
                if j==1:
                    box(2.67*s,y+1.94,.27,.31,2.13,.25,'ae6943')
        for s in [-1,1]:
            for x in [2.38,8.3,12.73]:
                box(x*s,6.39,.15,.31,12.27,.26,PLASTER)
            tube((s*7.01,.13,.201),(s*7.01,12.43,.201),.067,'9c9e93')
            for y in [.61,3.59,6.59,9.59,11.89]:
                tube((s*7.01,y,.201),(s*7.01,y+.12,.201),.093,'666b66')
            box(s*13.01,2,-4,.076,4,8,AQUA)
            with local(13.08*s,0,-4,90*s):
                text_at('103',0,8.68,.014,2.53,TEAL)
                box(0,7.04,.04,3.97,.12,.09,'d38e4c')
        box(0,12.52,-4,26.32,.25,8.49,SAND)
        box(0,12.64,-4,26.16,.047,8.19,'758d88')
        for s in [-1,1]:
            box(0,12.83,-4+4.11*s,26.3,.43,.174,WARM)
            box(s*13.07,12.83,-4,.15,.43,8.19,WARM)
            box(s*8.87,13.01,-4.33,2.02,.72,1.55,'ada691')
            for x in [-.5,.5]:
                tube((8.87*s+x,13.37,-4.33),(8.87*s+x,13.43,-4.33),.438,'54595a',12)
        box(0,13.49,-4,4.66,1.71,3.69,'9f9c8e')
        box(0,14.39,-4,4.9,.148,3.96,WARM)
        lobby()


def buildings():
    apartment()
    for i, (where,name,color,accent) in enumerate([
        (7.4,'한결청과','a2452f','bf5433'),(0,'보람약국','227665','529278'),(-7.4,'동네세탁','265374','477da1')]):
        shop(i,where,name,color,accent)
    surroundings()


def crate(x,y,z,c,fruit=False):
    box(x,y+.15,z,.72,.29,.53,c)
    box(x,y+.303,z,.76,.073,.573,tint(c,1.1))
    strip(x,z,.674,.494,tint(c,.47),y+.341,'stone')
    for i in range(6):
        box(x+(i-2.5)*.11,y+.153,z+.268,.064,.164,.007,tint(c,.58))
    if fruit:
        for a in range(5):
            for b in range(3):
                crown(x+(a-2)*.132,y+.377,z+(b-1)*.14,.077,.069,.076,
                      rng.choice(['eda331','ed7e1e','ce6925','d9a131']),5)


def fruit_shop():
    # A price board faces the pedestrian approach. Keep clear of the west route.
    with local(-.46,0,1.9,-68):
        hit('Specials','shop',0,0,1.86,.69,1.43)
        shadow(0,0,3,1.56,.7,.023)
        for s in [-1,1]:
            for j in [-1,1]:
                tube((s*.89,0,j*.36),(s*.89,1.49,.04),.046,'8e623e',6)
        for y,z in [(.31,.041),(1.45,.041)]:
            box(0,y,z,1.93,.065,.079,'805634')
        box(0,.898,.041,1.79,1.11,.067,'23554b',bottom=True)
        text_at('오늘의 특가',0,1.213,.085,.28,'ffe9a2')
        text_at('감귤  한 봉',0,.924,.085,.275,'fff7e6')
        text_at('3,000원',0,.588,.085,.342,'ffbe48')
    # Matching wall print on the end of the row.
    with local(-3.71,0,-2.59,-90):
        box(0,2.42,0,4.42,2.98,.057,WARM)
        face([(-2.1,1.02,.039),(-2.1,3.82,.039),(2.1,3.82,.039),(2.1,1.02,.039)],
             'ffffff',FRONT,'poster',[(0,1),(0,0),(1,0),(1,1)])
    for i,c in enumerate(['b04927','34674f','cb812e']):
        x=-3.06+.813*i
        shadow(x,.84,1.59,1.56,.7,.021)
        crate(x,0,.84,c)
        crate(x,.335,.84,'b58149',True)
    hit('Fruit','shop',-2.24,.79,2.45,.67,.81)
    # Paper sack, torn rim and fallen tangerines.
    with local(-2.69,0,2.35,-23):
        shadow(0,0,1.39,.86,.71,.021)
        tube((-.2,.159,0),(.24,.159,0),.13,'c3ad85',7,.184)
        tube((.229,.159,0),(.25,.159,0),.162,'634933',7)
        for j in range(9):
            x,z=rng.uniform(.27,1.26),rng.uniform(-.32,.69)
            shadow(x,z,.25,.25,.83,.023)
            crown(x,.07,z,.08,.066,.078,'f1901b',5)
            tube((x,.1,z),(x+.022,.153,z),.01,'6c7433',4)


def shop(i,z,name,color,accent):
    key='Shop%d'%i
    with local(-15.35,0,z,90,key):
        hit(key,'shop',0,-3.45,7.4,7.2,4.74)
        box(0,2.23,-3.5,7.391,4.46,7,'a99f90')
        box(0,.36,0,7.39,.72,.26,'685e54')
        panes(-1.05,1.63,.066,4.88,2.22,5,TEAL)
        panes(2.43,1.41,.066,1.89,2.67,2,NIGHT)
        box(2.43,1.25,.151,1.89,.094,.032,'808d8a')
        for s in [-1,1]:
            box(2.43+.089*s,1.38,.165,.04,.48,.079,GOLD,'metal')
            box(3.57*s,1.53,.06,.236,3.06,.371,WARM)
        box(0,3.827,.115,7.02,1.21,.39,color,bottom=True)
        box(0,4.427,.194,7.06,.089,.27,'c3b6a2')
        text_at(name,.015,3.89,.332,.894,'fff1d5')
        for s in [-1,1]:
            box(s*2.563,3.83,.318,1.18,.038,.027,'e9d3ab')
            box(s*2.563,3.74,.318,1.18,.038,.027,'e9d3ab')
        # Alternating canvas panels
        for j in range(19):
            a=-3.45+j*6.9/19
            b=a+6.9/19
            c=accent if j%2==0 else 'e7d8b8'
            depth=1.04 if i==0 else 1.31
            face([(a,3.22,.12),(b,3.22,.12),(b,2.84,depth),(a,2.84,depth)],c,UP)
            box(.5*(a+b),2.741,depth,b-a,.199,.033,tint(c,.87))
        for s in [-1,1]:
            tube((3.34*s,2.28,.19),(3.34*s,2.82,depth),.023,STEEL)
        box(0,4.49,-3.47,7.39,.137,7.16,'7c8a82')
        for s in [-1,1]:
            box(0,4.66,-3.47+s*3.49,7.39,.32,.17,SAND)
            box(3.61*s,4.66,-3.47,.16,.32,7.01,SAND)
        ac(2.67,4.834,-2.77)
        ac(1.74,4.834,-2.77)
        tube((-2,4.48,-3),(-2,5.5,-3),.129,STEEL)
        tube((-2,5.5,-3),(-2,5.71,-3),.33,NIGHT,12,.195)
        if i==0:
            fruit_shop()
        if i==1:
            for w,h in [(.96,.32),(.32,.96)]:
                box(-2.75,1.72,.16,w,h,.052,'ee5344')
            box(-3.18,3.32,1.02,.161,1.33,1.31,'fff0d1',bottom=True)
            text_at('약',-3.06,3.37,1.02,.92,'c54430',yaw=90)
            text_at('약',-3.3,3.37,1.02,.92,'c54430',yaw=-90)
            for j in range(3):
                box(-1.5+j*.97,1.48,.146,.86,.67,.026,'d4dad3')
                text_at(['건강','상담','조제'][j],-1.5+j*.97,1.53,.169,.353,color)
        if i==2:
            for j in range(4):
                x=-2.81+j*1.02
                box(x,1.04,.19,.94,1.17,.18,WARM)
                tube((x,.95,.28),(x,.95,.314),.32,STEEL,12)
                tube((x,.95,.312),(x,.95,.326),.24,'273e53',12)
                box(x,1.458,.28,.72,.13,.037,'60717b')
            ac(-2.29,.31,.68)
            hit('OutdoorUnit','shop',-2.29,.68,.88,.47,.64)


def surroundings():
    # Recycling point and roadside hedges at the outer edges.
    planter('EastBed',15.82,-10.57,5.82,1.36)
    planter('SouthEast',17.76,12.27,4.36,1.03,90)
    for j,c in enumerate(['3c6c61','52768a','7f785f']):
        with local(13.9+j*1.41,0,-9.01,0,'Recycling'):
            hit('Bin%d'%j,'bin',0,0,1.27,.88,1.26)
            shadow(0,0,1.95,1.55)
            for s in [-1,1]:
                tube((s*.51,.117,-.337),(s*.51,.117,.337),.11,NIGHT)
            box(0,.669,0,1.22,.998,.841,c)
            box(0,1.169,0,1.27,.148,.883,tint(c,1.25))
            box(0,1.25,0,.71,.032,.278,NIGHT)
            box(0,.746,.421,.86,.387,.028,WARM)
            text_at(['종이','플라스틱','캔·병'][j],0,.769,.443,.201,NIGHT)
    for s in [-1,1]:
        with local(s*1.76,0,17.37,0,'Barricade'):
            for i in [-1,1]:
                box(1.3*i,.414,0,.083,.828,.078,NIGHT)
                box(1.3*i,.062,0,.46,.124,.64,'424741')
            for i in range(8):
                box((i-3.5)*.413,.68,0,.412,.279,.109,'ba4834' if i%2 else WARM)
    # Continue beyond the fence so that a camera at the perimeter has a streetscape.
    for s in [-1,1]:
        strip(s*21.11,0,3.91,35,'b3a78e',.01,'tile')
        for j in range(13):
            crown(s*(21+rng.random()),.61,j*3-18,1.58,.85,1.94,rng.choice(['4c633b','677045','798e45']))
            crown(j*3-18,.61,s*(20+rng.random()),1.85,.95,1.85,rng.choice(['4c633b','677045','798e45']))
    with local(name='WestGrove'):
        for j in range(7):
            tree(-22,j*5-15,1.35,j%3==1)
    with local(name='NorthGrove'):
        for j in range(6):
            tree(14+j*1.78,-20,1.33,j%3!=1)
        for x,z in [(-23,-22),(-18,-23),(-14.6,-19.6),(-23,19.62),(22,19.73),(-4,-24),(7,-24)]:
            tree(x,z,1.08,x==-18)
