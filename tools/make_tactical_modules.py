"""Build editable modular character meshes in Godot design-pose coordinates."""
import json
import math
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/character"
bones = {b["name"]: Vector(b["design"]) for b in json.loads(
    (ROOT / "tools/soldier_mesh/skeleton.json").read_text())["bones"]}
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
parts = {}
materials = {}
for name, color, roughness in [
    ("Porcelain shell", (.77,.77,.72), .48), ("Ivory canvas", (.65,.64,.59), .91),
    ("Panel highlight", (.85,.84,.78), .55), ("Graphite weave", (.042,.046,.050), .92),
    ("Charcoal trim", (.075,.080,.082), .74), ("Smoked visor", (.014,.022,.029), .22),
    ("Rubber", (.027,.029,.032), .82), ("Gunmetal", (.047,.053,.060), .45)]:
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color,1)
    m.use_nodes = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color,1)
    shader.inputs["Roughness"].default_value = roughness
    materials[name] = m
shell, cloth, light, vest, trim, glass, rubber, gun = materials

def xyz(p):
    return Vector((p[0], -p[2], p[1]))

def finish(obj, group, mat):
    obj.data.materials.append(materials[mat])
    parts.setdefault(group, []).append(obj)

def box(group, center, size, mat, bevel=.014):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(center))
    o = bpy.context.object
    o.dimensions = (size[0],size[2],size[1])
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=o.modifiers.new("Rounded molded edges","BEVEL")
    mod.width=bevel
    mod.segments=3
    bpy.ops.object.modifier_apply(modifier=mod.name)
    mod=o.modifiers.new("Face normals","WEIGHTED_NORMAL")
    bpy.ops.object.modifier_apply(modifier=mod.name)
    finish(o,group,mat)

def rings(group, center, profile, mat, axis=(0,1,0), arc=math.tau):
    axis=Vector(axis).normalized()
    front=Vector((0,0,1))
    front=(front-axis*front.dot(axis)).normalized()
    right=axis.cross(front)
    n=24
    count=n if arc==math.tau else n+1
    verts=[]
    for h,w,d in profile:
        for i in range(count):
            a=arc*(i/n-.5)
            verts.append(xyz(Vector(center)+axis*h+right*(w*math.sin(a))+front*(d*math.cos(a))))
    faces=[]
    for j in range(len(profile)-1):
        for i in range(n):
            k=(i+1)%count
            a=j*count
            faces.append((a+i,a+k,a+count+k,a+count+i))
    faces.extend([tuple(reversed(range(count))),tuple(range(len(verts)-count,len(verts)))])
    if count>n:
        faces.append(tuple(j*count for j in reversed(range(len(profile))))+tuple(j*count+n for j in range(len(profile))))
    mesh=bpy.data.meshes.new(group)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    for p in list(mesh.polygons)[:n*(len(profile)-1)]: p.use_smooth=True
    obj=bpy.data.objects.new(group,mesh)
    bpy.context.collection.objects.link(obj)
    finish(obj,group,mat)

rings("Torso",(0,.74,0),[(0,.15,.105),(.09,.18,.12),(.26,.192,.134),(.37,.21,.12),(.45,.11,.09)],cloth)
rings("Head",(0,1.26,.006),[(0,.087,.084),(.06,.13,.117),(.19,.143,.136),(.25,.102,.10)],rubber)
rings("Helmet",(0,1.30,.006),[(0,.098,.106),(.042,.151,.151),(.117,.177,.168),(.175,.175,.167),(.23,.153,.15),(.274,.101,.103),(.285,.045,.05)],shell)
rings("Helmet",(0,1.30,.006),[(.053,.155,.159),(.075,.174,.174),(.128,.182,.176),(.137,.18,.172)],glass,arc=2.75)
rings("Helmet",(0,1.30,.006),[(.133,.177,.168),(.141,.187,.18),(.15,.184,.177)],light)
box("Helmet",(0,1.582,.011),(.034,.014,.147),light,.006)
for sign in [-1,1]:
    box("Helmet",(sign*.169,1.398,-.012),(.042,.085,.09),shell,.016)
rings("Vest",(0,.835,0),[(0,.177,.126),(.024,.198,.146),(.16,.207,.15),(.26,.201,.145),(.31,.176,.115)],vest)
for sign in [-1,1]:
    box("Vest",(sign*.125,1.134,.056),(.063,.10,.146),trim)
for x in [-.112,0,.112]:
    box("Vest",(x,.921,.141),(.096,.138,.064),vest)
    box("Vest",(x,.963,.177),(.098,.05,.015),trim,.006)
box("Backpack",(0,1.001,-.171),(.295,.336,.152),vest,.043)
box("Backpack",(0,.989,-.247),(.255,.244,.057),trim,.024)
for h in [.945,1.053]:
    box("Backpack",(0,h,-.279),(.242,.022,.012),rubber,.004)
rings("Pelvis",(0,.697,.005),[(-.029,.146,.09),(.036,.175,.112),(.11,.159,.109)],cloth)
rings("Pelvis",(0,.697,.005),[(.066,.166,.116),(.105,.166,.116)],rubber)
for side in ["Left","Right"]:
    for label,start,end,radius in [
        ("Sleeve","Arm","ForeArm",.089),("Sleeve","ForeArm","Hand",.073),
        ("Trousers","UpLeg","Leg",.112),("Trousers","Leg","Foot",.088)]:
        a,b=bones[side+start],bones[side+end]
        length=(b-a).length
        rings(side+label,a,[(-.024,.67*radius,.68*radius),(0,radius,radius),
            (.22*length,1.08*radius,radius),(.58*length,.89*radius,.91*radius),
            (.73*length,.97*radius,.93*radius),(.87*length,.80*radius,.83*radius),
            (length+.009,.72*radius,.74*radius)],cloth,b-a)
    hand=bones[side+"Hand"]
    rings(side+"Glove",hand,[(-.012,.057,.059),(.028,.064,.055),(.089,.052,.048),(.112,.026,.035)],rubber,hand-bones[side+"ForeArm"])
    foot=bones[side+"Foot"]
    box(side+"Boot",(foot.x,.09,foot.z+.046),(.154,.156,.233),rubber,.038)
    box(side+"Boot",(foot.x,.029,foot.z+.05),(.16,.043,.24),trim,.013)
# The weapon uses the existing visual's local -Z forward axis.
for name,center,size in [
    ("frame",(0,0,.056),(.058,.087,.32)),("guard",(0,.003,-.189),(.058,.066,.235)),
    ("cap",(0,.002,-.401),(.035,.037,.21)),("stock",(0,-.012,.298),(.053,.077,.19)),
    ("mag",(0,-.084,.016),(.041,.115,.076)),("handle",(0,-.063,.149),(.041,.09,.046)),
    ("sight",(0,.059,.063),(.039,.042,.065))]:
    box("RifleVisual",center,size,gun if name in ("frame","cap","sight") else rubber,.008)
for group,objects in parts.items():
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects: obj.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    bpy.ops.object.join() if len(objects)>1 else None
    obj=bpy.context.object
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    obj.name=group
    obj.data.name=group
bpy.ops.export_scene.gltf(filepath=str(OUT/"tactical_modules.glb"),export_format="GLB",export_yup=True)
