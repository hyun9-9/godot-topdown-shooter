"""Vehicles point towards local +Z. Dimensions include the bumper, not the mirrors."""
from mesh import (local, box, face, tube, shell, shadow, block_ring, hit, tint, add, mul,
                  cos, sin, pi, NIGHT, LIGHT, STEEL, text_at)


def wheel(side, z, radius):
    x=.866*side
    y=radius
    def disc(dx, depth, size, color):
        tube((x+side*dx,y,z),(x+side*(dx+depth),y,z),size,color,16,mat='metal')
    disc(-.124,.194,radius,'202327')
    disc(.07,.019,radius*.825,'292a2d')
    disc(.09,.007,radius*.615,'a3a8ac')
    disc(.097,.003,radius*.54,'41474d')
    for i in range(6):
        a=pi*i/3
        tube((x+side*.106,y,z),(x+side*.106,y+.148*cos(a),z+.148*sin(a)),.023,'b9bdbe',5,.034)
    disc(.107,.012,.065,'747d85')
    disc(.119,.006,.034,'b9bec0')


def car(key,x,z,yaw,paint,model='sedan',solid=True):
    van=model=='van'
    suv=model=='suv'
    L=4.64 if van else 4.5
    belt=1.03 if van else .98 if suv else .88
    roof=1.956 if van else 1.69 if suv else 1.47
    rear=-2.19 if van else -2.02 if suv else -1.66
    front=1.66 if van else 1.23
    end=-2.02 if van else -1.80 if suv else -1.08
    head=1.12 if van else .54 if suv else .47
    glass='354c59'
    trim='202b34'
    with local(x,0,z,yaw,key):
        if solid:
            hit(key,'car',0,0,1.88,L,roof)
        shadow(0,0,2.98,6.64,.92)
        shadow(0,0,2.45,5.36,.87,.015)
        box(0,.27,0,1.59,.19,L-.42,'262b30')
        shell([(block_ring(w,d,h,k),c) for h,w,d,k,c in [
            (.235,1.68,L-.13,.19,trim),(.34,1.84,L-.02,.18,'31373c'),
            (.45,1.875,L,.16,tint(paint,.87)),(.62,1.88,L-.04,.16,paint),
            (belt-.10,1.85,L-.10,.19,paint),(belt,1.72,L-.35,.19,paint)]],paint)
        # The greenhouse tapers on all four sides. Window gaskets, pillars and brightwork
        # are separate so the silhouette reads from the chase camera.
        def canopy(w,h,b,f,r):
            return [add(p,(0,0,(f+b)*.5)) for p in block_ring(w,f-b,h,r)]
        low=canopy(1.756,belt-.008,rear,front,.11)
        high=canopy(1.462,roof-.072,end,head,.13)
        shell([(low,None),(high,glass)],glass,'glass')
        shell([(canopy(1.50,roof-.08,end-.04,head+.04,.14),None),
               (canopy(1.43,roof-.017,end+.02,head-.02,.14),paint),
               (canopy(1.29,roof,end+.1,head-.09,.14),paint)],paint)
        for i in [0,1,3,4,5,7]:
            tube(low[i],high[i],.032,paint if i in [1,7,0] else trim,6)
        for side in [-1,1]:
            for ax in [-1.41,1.42]:
                wheel(side,ax,.344 if van or suv else .312)
                # dark inset wheel arch and rim
                for i in range(8):
                    p=i*pi/8
                    a,b=.316+.353*sin(p),.353*cos(p)
                    c,d=.316+.353*sin(p+pi/8),.353*cos(p+pi/8)
                    face([(side*.944,.29,ax),(side*.944,a,ax+b),(side*.944,c,ax+d)],trim,(side,0,0))
                    tube((side*.95,a,ax+b),(side*.95,c,ax+d),.018,tint(paint,.82),5)
                shadow(.81*side,ax,.67,1.07,.90,.016)
            for joint in ([-1.34,-.25] if suv or van else [-.45]):
                tube((.878*side,belt,joint),(.74*side,roof-.064,joint-.07),.051,trim,6)
            for seam in [-1.06,-.265,.97]:
                tube((.944*side,.424,seam),(.939*side,belt-.075,seam),.008,tint(paint,.57),4)
            for dz in [-.83,-.082]:
                box(.943*side,belt-.144,dz,.042,.041,.17,STEEL,'metal')
            box(.876*side,belt-.003,(front+rear)/2,.035,.036,front-rear-.13,trim,'metal')
            box(.902*side,.36,0,.062,.067,2.18,trim,'metal')
            box(.959*side,belt+.11,front-.32,.24,.10,.167,trim,'metal',True)
            box(.998*side,belt+.13,front-.29,.185,.097,.139,paint,'metal')
            if suv or van:
                tube((.605*side,roof+.04,end+.16),(.605*side,roof+.04,head-.26),.026,trim,6)
                for k in [end+.23,head-.34]:
                    box(.605*side,roof,k,.048,.106,.115,trim)
        for s in [-1,1]:
            zz=s*(L*.5-.023)
            box(0,.474,zz,1.38,.16,.042,trim,'metal')
            box(0,.49,zz+.027*s,.495,.128,.025,'e5e6d2','metal')
            for t in [-1,1]:
                box(t*.61,.705,zz-.035*s,.365,.141,.081,trim,'metal')
                box(t*.61,.713,zz+.012*s,.343,.099,.037,'e4f4fc' if s==1 else 'c84032','metal')
                box(t*.76,.713,zz+.034*s,.046,.102,.025,'f5a339','metal')
                box(t*.883,.69,zz-.202*s,.061,.086,.22,'f49342' if s==1 else 'ae332c','metal')
            box(0,.697,zz+.003*s,.786,.159,.073,trim,'metal')
            for j in range(3):
                box(0,.648+j*.047,zz+.043*s,.782,.011,.016,STEEL,'metal')
        for s in [-1,1]:
            tube((.581*s,belt+.013,front-.028),(.182*s,belt+.02,front-.045),.011,trim,5)
        if van:
            for z0 in [-1.52,-1.10,-.68,-.26,.16]:
                box(0,roof+.008,z0,1.03,.017,.03,tint(paint,.89))
        elif suv:
            box(0,roof+.012,-.54,1.08,.021,1.15,trim,'glass')
        else:
            tube((0,roof,-.77),(0,roof+.09,-.84),.018,trim,5,.007)


def fleet():
    for key,x,z,deg,c,kind in [
        ('Pearl',-5.8,7.5,88,'b7c6cd','sedan'),('Ocean',5.8,7.5,-90,'43637a','suv'),
        ('Delivery',-5.81,4.5,-90,'d9dbd6','van'),('Ochre',5.64,4.65,-76,'b4553c','sedan'),
        ('Silver',-5.95,-1.5,90,'969da2','suv'),('Pine',-5.8,-7.5,-90,'385957','sedan'),
        ('Slate',5.8,-4.5,90,'303e50','sedan'),('Taxi',5.76,-7.5,-88,'e2a447','sedan'),
        ('West',-6.02,-4.5,91,'bfc5bf','sedan'),('Parcel',15,6.8,-90,'e7e2cc','van'),
        ('Plum',15,3.8,89,'773d42','suv'),('East',15,-3.7,-91,'c2b7a1','sedan')]:
        car(key,x,z,deg,c,kind)
