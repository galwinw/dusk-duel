# blender -b --python tools/gen/view_mesh.py -- <mesh.glb> <out.png> [clay|tex] [views e.g. 0,90,180,270] [persp]
# Four-view sheet of any mesh (a generated character or building): fitted to frame, soft studio light.
import bpy, sys, math, os
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], argv[1]
MODE = argv[2] if len(argv) > 2 else "clay"
VIEWS = [float(v) for v in (argv[3] if len(argv) > 3 else "0,90,180,270").split(",")]
PERSP = len(argv) > 4 and argv[4] == "persp"

bpy.ops.wm.read_factory_settings(use_empty=True)
ext = os.path.splitext(SRC)[1].lower()
if ext in (".glb", ".gltf"):
    bpy.ops.import_scene.gltf(filepath=SRC)
elif ext == ".obj":
    bpy.ops.wm.obj_import(filepath=SRC)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
lo = Vector((1e9, 1e9, 1e9))
hi = Vector((-1e9, -1e9, -1e9))
for o in meshes:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
        hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
centre = (lo + hi) * 0.5
size = hi - lo
print("BOUNDS", [round(v, 3) for v in lo], [round(v, 3) for v in hi], "verts", sum(len(o.data.vertices) for o in meshes))
if MODE == "clay":
    clay = bpy.data.materials.new("clay")
    clay.use_nodes = True
    b = clay.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.62, 0.60, 0.58, 1)
    b.inputs["Roughness"].default_value = 0.6
    for o in meshes:
        o.data.materials.clear()
        o.data.materials.append(clay)
        for p in o.data.polygons:
            p.use_smooth = True
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 32
scene.cycles.use_denoising = True
span = max(size.z, size.x, size.y) * 1.12
scene.render.resolution_y = 1000
scene.render.resolution_x = int(1000 * max(0.5, min(1.4, max(size.x, size.y) / max(size.z, 1e-6) * 1.15)))
scene.view_settings.view_transform = 'Standard'
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.50, 0.50, 0.54, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
sun.data.energy = 3.2
sun.data.angle = 0.25
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
if PERSP:
    cam.data.lens = 60
else:
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = span
scene.collection.objects.link(cam)
scene.camera = cam
paths = []
for i, deg in enumerate(VIEWS):
    a = math.radians(deg)
    d = span * 2.6
    cam.location = centre + Vector((math.sin(a) * d, -math.cos(a) * d, span * (0.18 if PERSP else 0.0)))
    cam.rotation_euler = (centre - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sa = a + math.radians(40)
    sun.rotation_euler = Vector((math.sin(sa), -math.cos(sa), 0.7)).to_track_quat('Z', 'Y').to_euler()
    scene.render.filepath = "%s.v%d.png" % (OUT, i)
    bpy.ops.render.render(write_still=True)
    paths.append(scene.render.filepath)
print("VIEWS", " ".join(paths))
