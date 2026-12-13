"""Build Scout's field kit in Blender: -- draft.glb output.glb (Godot +Z bind pose)."""
import json
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

draft_path, output_path = sys.argv[sys.argv.index("--") + 1:]
root = Path(__file__).resolve().parents[1]
joints = {b["name"]: Vector(b["design"]) for b in json.loads(
    (root / "tools/soldier_mesh/skeleton.json").read_text())["bones"]}

def xyz(p):
    x, y, z = p
    return Vector((x, -z, y))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=draft_path)
draft = next(o for o in bpy.context.scene.objects if o.type == "MESH")
points = np.array([draft.matrix_world @ v.co for v in draft.data.vertices])
# Use the user's T-pose shoulder/sleeve envelope to size the rebuilt cloth.
upper_slice = points[(abs(abs(points[:,0]+.02)-.40)<.026) & (points[:,2]>.05)]
sleeve_radius = float(np.clip(np.ptp(np.percentile(upper_slice[:,2],[3,97]))*.36,.084,.108))
for obj in list(bpy.context.scene.objects):
    bpy.data.objects.remove(obj, do_unlink=True)

palette = {
    "shell": ("F0F1EB", .47, .06), "edge": ("B9C4C1", .48, .12),
    "cloth": ("BDCAC8", .90, 0), "seam": ("83928F", .86, 0),
    "carrier": ("303A3D", .86, 0), "pouch": ("435052", .87, 0),
    "tape": ("566262", .81, 0), "rubber": ("222A2E", .79, 0),
    "lens": ("19333D", .16, .48), "glass_edge": ("426574", .26, .36),
    "signal": ("D7A056", .61, .05),
}
materials = {}
for label,(hex_color, rough, metal) in palette.items():
    m = bpy.data.materials.new(label)
    m.use_nodes = True
    rgb = [int(hex_color[i:i+2],16)/255 for i in (0,2,4)]
    linear = [((v+.055)/1.055)**2.4 if v>.04045 else v/12.92 for v in rgb]
    shader = m.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*linear,1)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    m.diffuse_color = (*linear,1)
    materials[label] = m

pieces = {}
def register(obj, part, bone, material):
    obj.data.materials.append(materials[material])
    group = obj.vertex_groups.new(name="mixamorig_"+bone)
    group.add(list(range(len(obj.data.vertices))),1,"REPLACE")
    pieces.setdefault(part,[]).append(obj)
    return obj

def mesh(part,bone,material,vertices,faces,smooth=False):
    data=bpy.data.meshes.new(part)
    data.from_pydata([xyz(v) for v in vertices],[],faces)
    data.update()
    if smooth:
        for f in data.polygons: f.use_smooth=True
    obj=bpy.data.objects.new(part,data)
    bpy.context.collection.objects.link(obj)
    return register(obj,part,bone,material)

def block(part,bone,mat,center,size,radius=.012,angle=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(center))
    o=bpy.context.object
    o.dimensions=(size[0],size[2],size[1])
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    bevel=o.modifiers.new("Rolled edge","BEVEL")
    bevel.width=radius
    bevel.segments=2 if radius >= .019 else 1
    bpy.ops.object.modifier_apply(modifier=bevel.name)
    normals=o.modifiers.new("Flat panels","WEIGHTED_NORMAL")
    bpy.ops.object.modifier_apply(modifier=normals.name)
    o.rotation_euler.y=-math.radians(angle)
    return register(o,part,bone,mat)

def loft(part,bone,mat,center,rows,axis=(0,1,0),n=20,power=1,fold=0):
    # Rows: distance along the axis, lateral radius, front/back radius, optional front offset.
    axis=Vector(axis).normalized()
    fwd=Vector((0,0,1))
    fwd=(fwd-axis*fwd.dot(axis)).normalized()
    right=axis.cross(fwd)
    vertices=[]
    for j,(h,w,d,*shift) in enumerate(rows):
        for i in range(n):
            a=math.tau*i/n
            sx,sz=math.sin(a),math.cos(a)
            ripple=fold*math.sin(3*a+j*1.7) if j not in (0,len(rows)-1) else 0
            vertices.append(Vector(center)+axis*(h+ripple)+right*(w*math.copysign(abs(sx)**power,sx))+
                            fwd*((shift[0] if shift else 0)+d*math.copysign(abs(sz)**power,sz)))
    faces=[(j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i)
           for j in range(len(rows)-1) for i in range(n)]
    faces.extend([tuple(reversed(range(n))),tuple(range(len(vertices)-n,len(vertices)))])
    return mesh(part,bone,mat,vertices,faces,True)

def visor(part,bone,mat,rows,extent,n=24):
    verts=[]
    for height,w,d,droop in rows:
        for i in range(n+1):
            a=(2*i/n-1)*extent
            verts.append((w*math.sin(a),height+droop*abs(math.sin(a))**2,
                          .006+d*math.cos(a)))
    faces=[(j*(n+1)+i,j*(n+1)+i+1,(j+1)*(n+1)+i+1,(j+1)*(n+1)+i)
           for j in range(len(rows)-1) for i in range(n)]
    return mesh(part,bone,mat,verts,faces,True)

# Face assembly: an inset wraparound lens, floating brow and molded crown.
head="Head"
loft("Hood",head,"rubber",(0,1.235,-.007),[(0,.095,.092),(.05,.132,.121),(.11,.152,.148),(.20,.17,.157)])
visor("Helmet",head,"shell",[(1.294,.108,.144,.041),(1.315,.142,.169,.044),
     (1.354,.167,.177,.027),(1.375,.168,.176,.023)],1.28)
# Rear shell overlaps the fabric hood with a continuous lower edge.
verts=[]
for h,w,d in [(1.345,.166,.167),(1.356,.181,.175),(1.442,.205,.198)]:
    for i in range(21):
        a=1.40+i*(math.tau-2.80)/20
        verts.append((w*math.sin(a),h+.034*abs(math.sin(a))**2,.002+d*math.cos(a)))
mesh("Helmet",head,"shell",verts,[(j*21+i,j*21+i+1,(j+1)*21+i+1,(j+1)*21+i)
                                  for j in range(2) for i in range(20)],True)
visor("Helmet",head,"rubber",[(1.349,.163,.173,.026),(1.366,.187,.187,.022),
      (1.448,.202,.196,-.012),(1.464,.201,.195,-.010)],1.52)
visor("Helmet",head,"lens",[(1.360,.169,.181,.025),(1.378,.192,.194,.020),
      (1.442,.204,.201,-.012),(1.451,.204,.200,-.012)],1.46)
visor("Helmet",head,"glass_edge",[(1.436,.205,.202,-.012),(1.442,.205,.202,-.012)],1.41)
loft("Helmet",head,"rubber",(0,1.435,.006),[(0,.202,.199),(.014,.215,.209),(.025,.211,.203)],n=32)
loft("Helmet",head,"shell",(0,1.441,.006),[(0,.208,.200),(.017,.220,.213),
     (.041,.212,.204),(.094,.192,.19),(.136,.158,.161),(.168,.102,.115),(.184,.041,.045)],n=32)
for s in (-1,1):
    # Long facets framing the crown read even from the overhead camera.
    verts=[]
    for i in range(17):
        a=-1.39+i*2.78/16
        for x,lift in [(0.054,0),(.062,.005),(.078,.006),(.088,0)]:
            r=math.sqrt(1-(x/.218)**2)
            verts.append((s*x,1.451+(.181+lift)*r*math.cos(a),.006+(.215+lift)*r*math.sin(a)))
    faces=[(i*4+j,i*4+j+1,i*4+j+5,i*4+j+4) for i in range(16) for j in range(3)]
    mesh("Helmet",head,"edge",verts,[f[::-1] if s>0 else f for f in faces],True)
    axis=(s,0,0)
    loft("Helmet",head,"rubber",(s*.166,1.396,-.036),[(0,.061,.061),(.028,.066,.062),(.047,.06,.056)],axis,n=16)
    loft("Helmet",head,"shell",(s*.207,1.396,-.036),[(0,.058,.053),(.014,.056,.050),(.022,.044,.041)],axis,n=16)
    block("Helmet",head,"tape",(s*.165,1.517,-.097),(.032,.024,.073),.007)
    block("Helmet",head,"signal",(s*.177,1.519,-.093),(.018,.014,.036),.004)
block("Helmet",head,"rubber",(0,1.462,-.193),(.095,.052,.025),.009)
block("Helmet",head,"signal",(0,1.463,-.208),(.065,.015,.008),.002)

# Flak vest with a high collar, tapered chest plate and individual flap pouches.
loft("Jacket","Spine2","cloth",(0,.757,-.009),[(0,.164,.108),(.086,.193,.126),(.212,.217,.146),
     (.326,.236,.141),(.408,.200,.124),(.453,.116,.090)],power=.75)
loft("Collar","Spine2","carrier",(0,1.17,-.018),[(0,.115,.10),(.019,.124,.11),(.065,.117,.104)],n=16)
loft("Carrier","Spine2","carrier",(0,.828,-.005),[(0,.184,.136),(.024,.21,.153),(.116,.225,.169),
     (.229,.229,.162),(.287,.202,.149),(.325,.153,.122)],power=.67)
block("Carrier","Spine2","pouch",(0,1.041,.143),(.295,.167,.053),.033)
block("Carrier","Spine2","carrier",(0,1.069,.169),(.219,.066,.015),.012)
block("Carrier","Spine2","signal",(-.049,1.075,.18),(.078,.016,.006),.002)
for s in (-1,1):
    block("Carrier","Spine2","tape",(s*.14,1.146,.008),(.067,.088,.224),.023,s*8)
    block("Carrier","Spine2","rubber",(s*.145,1.127,.119),(.067,.036,.028),.007,s*8)
for x in (-.119,0,.119):
    block("Carrier","Spine1","pouch",(x,.912,.155),(.103,.147,.073),.017)
    block("Carrier","Spine1","tape",(x,.953,.189),(.107,.051,.021),.007)
    block("Carrier","Spine1","rubber",(x,.929,.202),(.024,.044,.010),.004)
loft("Trousers","Hips","cloth",(0,.684,0),[(-.025,.146,.095),(.018,.17,.116),(.086,.174,.12),(.137,.155,.108)],power=.77)
loft("Belt","Hips","rubber",(0,.758,0),[(0,.173,.123),(.011,.181,.129),(.047,.174,.124)],power=.74)
block("Belt","Hips","edge",(0,.782,.126),(.075,.036,.014),.006)

# The lid and the side pockets give the pack a stepped outline from above.
block("Pack","Spine2","carrier",(0,1.012,-.18),(.334,.36,.145),.041)
block("Pack","Spine2","rubber",(0,1.115,-.236),(.298,.045,.095),.012)
block("Pack","Spine2","pouch",(0,1.09,-.238),(.301,.176,.092),.032)
block("Pack","Spine2","pouch",(0,.944,-.24),(.277,.116,.104),.023)
for s in (-1,1):
    block("Pack","Spine2","tape",(s*.108,1.015,-.285),(.032,.27,.014),.005,s*4)
    block("Pack","Spine2","rubber",(s*.107,.989,-.296),(.046,.033,.016),.005)
    block("Pack","Spine2","carrier",(s*.168,.976,-.19),(.063,.154,.103),.018)
block("Pack","Spine2","rubber",(0,1.115,-.288),(.125,.052,.009),.003)
for x in (-.029,.004):
    block("Pack","Spine2","signal",(x,1.115,-.295),(.017,.025,.006),.002,-14)

for side,s in (("Left",1),("Right",-1)):
    arm,elbow,hand=[joints[side+n] for n in ("Arm","ForeArm","Hand")]
    thigh,knee,ankle=[joints[side+n] for n in ("UpLeg","Leg","Foot")]
    # Use one continuous sleeve/trouser tube over each hinge, blending the joint rings.
    for name,upper,lower,start,hinge,end,r1,r2 in [
        ("Sleeve","Arm","ForeArm",arm,elbow,hand,sleeve_radius,.079),
        ("Pant","UpLeg","Leg",thigh,knee,ankle,.11,.088)]:
        axis=(end-start).normalized()
        mid=(hinge-start).length
        length=(end-start).length
        profile=[(-.021,.78*r1),(.03,1.04*r1),(mid*.32,1.08*r1),
                 (mid*.60,r1),(mid*.73,1.02*r1),(mid*.83,.86*r1),
                 (mid*.91,.94*r1),(mid,.85*r1),(mid+.025,.97*r2),
                 (mid+.07,1.04*r2),(length-.09,.90*r2),(length-.067,.98*r2),
                 (length-.056,.85*r2),(length-.026,.89*r2),(length+.006,.78*r2)]
        tube=loft(side+name,side+upper,"cloth",start,[(h,w,w*.95) for h,w in profile],
                  axis,n=14,power=.88,fold=.010)
        parent_group=tube.vertex_groups["mixamorig_"+side+upper]
        child_group=tube.vertex_groups.new(name="mixamorig_"+side+lower)
        for vertex in tube.data.vertices:
            along=(vertex.co-xyz(start)).dot(xyz(axis))
            fraction=max(0,min(1,(along-mid+.058)/.116))
            weight=fraction*fraction*(3-2*fraction)
            parent_group.add([vertex.index],1-weight,"REPLACE")
            child_group.add([vertex.index],weight,"REPLACE")
    def band(part,bone,start,end,along,width,radius,material):
        length=(end-start).length
        loft(part,side+bone,material,start,[(along*length,radius,radius*.97),
             (along*length+width,radius*.97,radius*.95)],end-start,n=16)
    band(side+"Sleeve","ForeArm",elbow,hand,.72,.032,.081,"seam")
    band(side+"Pant","UpLeg",thigh,knee,.65,.041,.120,"tape")
    band(side+"Pant","Leg",knee,ankle,.21,.031,.106,"carrier")
    # Scalloped shoulder cap, a rolled glove cuff, and separate knuckle pad.
    loft(side+"Pauldron",side+"Arm","shell",arm,[(.007,.091,.09),(.032,.112,.108),
         (.078,.115,.107),(.116,.099,.093)],elbow-arm,n=20)
    band(side+"Pauldron","Arm",arm,elbow,.49,.016,.101,"edge")
    loft(side+"Glove",side+"Hand","rubber",hand,[(-.026,.063,.059),(-.007,.064,.060),
         (.014,.055,.053),(.044,.06,.060),(.084,.052,.056),(.106,.033,.037)],hand-elbow,n=16)
    thumb_axis=Vector((s*.46,-.47,.63)).normalized()
    loft(side+"Glove",side+"Hand","rubber",hand+Vector((s*.024,-.007,.037)),
         [(0,.025,.024),(.026,.024,.023),(.054,.019,.018),(.067,.011,.012)],thumb_axis,n=12)
    block(side+"Glove",side+"Hand","pouch",hand+Vector((s*.05,.041,-.007)),(.079,.035,.074),.014)
    block(side+"Knee",side+"Leg","rubber",knee+Vector((0,-.009,.063)),(.15,.132,.042),.025,s*8)
    block(side+"Knee",side+"Leg","edge",knee+Vector((0,-.007,.086)),(.129,.115,.031),.024,s*8)
    block(side+"Knee",side+"Leg","shell",knee+Vector((0,-.002,.102)),(.100,.076,.014),.015,s*8)
    # One cargo pocket on the outer thigh.
    pocket=thigh.lerp(knee,.42)+Vector((s*.092,0,0))
    block(side+"Pant",side+"UpLeg","seam",pocket,(.050,.131,.128),.015)
    block(side+"Pant",side+"UpLeg","cloth",pocket+Vector((s*.022,.035,0)),(.022,.044,.132),.008)
    boot=side+"Boot"
    foot=side+"Foot"
    loft(boot,foot,"rubber",(ankle.x,.017,ankle.z),[(0,.08,.124,.039),(.022,.086,.134,.044),
         (.05,.086,.13,.043),(.078,.081,.114,.031),(.103,.073,.087,.006),
         (.149,.072,.076,-.008),(.161,.070,.071,-.01)],power=.68)
    loft(boot,foot,"pouch",(ankle.x,.02,ankle.z),[(0,.082,.129,.042),(.019,.087,.135,.044)],power=.68)
    loft(boot,foot,"pouch",(ankle.x,.14,ankle.z),[(0,.079,.082,-.009),(.033,.078,.082,-.009)],power=.75,n=12)
    block(boot,foot,"rubber",(ankle.x,.156,ankle.z+.066),(.081,.095,.025),.011)
    for h,d in [(.09,.098),(.108,.078)]:
        block(boot,foot,"pouch",(ankle.x,h,ankle.z+d),(.092,.013,.014),.004,s*5)
    block(boot,foot,"tape",(ankle.x,.132,ankle.z+.058),(.098,.023,.015),.004)

armature=bpy.data.armatures.new("Scout bind pose")
rig=bpy.data.objects.new("ScoutRig",armature)
bpy.context.collection.objects.link(rig)
bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True)
bpy.context.view_layer.objects.active=rig
bpy.ops.object.mode_set(mode="EDIT")
chains=[["Hips","Spine","Spine1","Spine2","Neck","Head","HeadTop_End"]]
for side in ("Left","Right"):
    joints[side+"GripEnd"]=joints[side+"Hand"]+Vector((.13 if side=="Left" else -.13,0,0))
    chains.extend([[side+b for b in ("Shoulder","Arm","ForeArm","Hand","GripEnd")],
                   [side+b for b in ("UpLeg","Leg","Foot","ToeBase","Toe_End")]])
for chain in chains:
    previous=armature.edit_bones.get("mixamorig_Spine2" if "Shoulder" in chain[0] else "mixamorig_Hips")
    for a,b in zip(chain,chain[1:]):
        bone=armature.edit_bones.new("mixamorig_"+a)
        bone.head=xyz(joints[a])
        bone.tail=xyz(joints[b])
        if previous: bone.parent=previous
        previous=bone
bpy.ops.object.mode_set(mode="OBJECT")
for part,objects in pieces.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects: o.select_set(True)
    obj=objects[0]
    bpy.context.view_layer.objects.active=obj
    if len(objects)>1: bpy.ops.object.join()
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    obj.name="Scout_"+part
    obj.data.name=obj.name
    skin=obj.modifiers.new("Scout skin","ARMATURE")
    skin.object=rig
    obj.parent=rig

bpy.ops.export_scene.gltf(filepath=output_path,export_format="GLB",export_animations=False,export_yup=True)
