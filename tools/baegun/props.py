"""백운시 주방과 소화기. blender -b --factory-startup -t 2 --python tools/baegun/props.py"""
from pathlib import Path
import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / "game/art"
OUT.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
ink, ivory, steel, red = "292c31", "eee6d4", "8f9aa2", "b72b1e"


def xyz(p):
    x, y, z = p
    return Vector((x, -z, y))


def paint(color, bevel=0):
    obj = bpy.context.object
    if bevel:
        mod = obj.modifiers.new("rim", "BEVEL")
        mod.width, mod.segments = bevel, 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
    layer = obj.data.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for c in layer.data:
        c.color_srgb = tuple(v / 255.0 for v in bytes.fromhex(color)) + (1.,)


def case(pos, size, color, bevel=.004):
    bpy.ops.mesh.primitive_cube_add(location=xyz(pos), size=1)
    bpy.context.object.dimensions = tuple(abs(v) for v in xyz(size))
    bpy.ops.object.transform_apply(scale=True)
    paint(color, bevel)


def tube(a, b, radius, color, end=None, bevel=0, sides=12):
    bottom, top = xyz(a), xyz(b)
    axis = top - bottom
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=radius, radius2=end or radius,
        depth=axis.length, location=(top+bottom)*.5, rotation=axis.to_track_quat('Z','Y').to_euler())
    paint(color, bevel)


def export(name):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.join()
    obj = bpy.context.object
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    obj.name = obj.data.name = name
    bpy.ops.export_scene.gltf(filepath=str(OUT / (name + ".glb")), export_format="GLB",
        export_vertex_color="ACTIVE", export_materials="NONE", export_yup=True)
    bpy.ops.object.delete()


# 전기 압력밥솥. 앞면의 패널, 배기구와 접힌 손잡이
case((0,.025,0),(.31,.05,.27),ink,.02)
case((0,.153,0),(.359,.254,.32),ivory,.054)
case((0,.266,0),(.362,.042,.323),ink,.019)
case((0,.292,0),(.349,.04,.315),"c04634",.019)
case((0,.17,.154),(.202,.098,.03),ink,.012)
case((0,.18,.171),(.089,.038,.008),"789390")
for x in (-.072,.072):
    tube((x,.167,.168),(x,.167,.178),.014,"f18c4c" if x>0 else steel)
tube((0,.302,-.089),(0,.352,-.089),.035,ink)
case((0,.324,.038),(.06,.046,.124),ink,.018)
for x in (-.18,.18):
    case((x,.216,0),(.043,.042,.105),ink,.016)
export("cooker")

tube((0,.006,0),(0,.044,0),.118,ink,bevel=.005)
tube((0,.043,0),(0,.201,0),.116,"347877",.082,.012)
tube((0,.19,0),(0,.21,0),.084,ivory,bevel=.004)
tube((0,.204,0),(0,.231,0),.027,ink)
tube((.06,.117,0),(.165,.202,0),.052,steel,.029)
tube((.15,.19,0),(.171,.207,0),.033,ink)
for a,b in [((-.054,.179,0),(-.151,.187,0)),((-.151,.187,0),(-.16,.085,0)),((-.16,.085,0),(-.091,.055,0))]:
    tube(a,b,.018,ink,sides=6)
export("kettle")

tube((0,0,0),(0,.055,0),.098,ink)
tube((0,.046,0),(0,.425,0),.093,red,bevel=.028)
tube((0,.181,0),(0,.286,0),.094,ivory)
tube((0,.403,0),(0,.492,0),.033,steel)
case((0,.497,0),(.234,.035,.034),ink)
case((.044,.538,0),(.18,.022,.048),red)
tube((0,.464,.008),(0,.464,.064),.034,ink)
tube((0,.464,.064),(0,.464,.067),.028,ivory)
for a,b in [((-.048,.459,0),(-.123,.427,0)),((-.123,.427,0),(-.139,.271,0))]:
    tube(a,b,.015,ink,sides=7)
tube((-.139,.278,0),(-.139,.16,0),.017,ink,.038)
export("extinguisher")
