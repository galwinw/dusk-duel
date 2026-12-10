# blender -b --python tools/gen/prop_from_image.py -- <generated.glb> <concept cut-out.png> <out prefix> <height m> <hi tris> <lo tris>
#
# A generated building / tree / prop -> a game asset: coloured from its concept picture, shaded, sized, in two
# levels of detail (<prefix>_hi.glb, <prefix>_lo.glb). Colour is per vertex (the generator gives no UVs):
#   1. find the angle the picture looks down from (the outline that matches best)
#   2. every point the picture can see takes its colour from the picture
#   3. every point it cannot see takes the colour of its mirror image through the object, or of its nearest seen point
#   4. bake how open each point is to the sky into alpha
import bpy, bmesh, sys, math
import numpy as np
from mathutils import Vector, kdtree
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
GEN, CUT, OUT = argv[0], argv[1], argv[2]
HEIGHT = float(argv[3])
HI = int(argv[4])
LO = int(argv[5])
WORK = 160000

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=GEN)
ob = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
bpy.context.view_layer.objects.active = ob
bpy.ops.object.select_all(action='DESELECT')
ob.select_set(True)
ob.parent = None
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in list(bpy.context.scene.objects):
    if o != ob:
        bpy.data.objects.remove(o, do_unlink=True)
bm = bmesh.new()
bm.from_mesh(ob.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
bm.to_mesh(ob.data)
bm.free()


def decimate(o, tris):
    r = tris / max(len(o.data.polygons), 1)
    if r < 1.0:
        m = o.modifiers.new("dec", 'DECIMATE')
        m.ratio = r
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=m.name)


decimate(ob, WORK)
me = ob.data
n = len(me.vertices)
co = np.zeros(n * 3)
me.vertices.foreach_get("co", co)
co = co.reshape(-1, 3)
nrm = np.zeros(n * 3)
me.vertices.foreach_get("normal", nrm)
nrm = nrm.reshape(-1, 3)

img = bpy.data.images.load(CUT)
W, H = img.size
px = np.array(img.pixels[:]).reshape(H, W, 4)
alpha = px[..., 3] > 0.5
cols = np.where(alpha.any(0))[0]
rows = np.where(alpha.any(1))[0]
ax0, ax1, ay0, ay1 = cols[0], cols[-1], rows[0], rows[-1]
G = 96
ys = np.linspace(ay0, ay1, G).astype(int)
xs = np.linspace(ax0, ax1, G).astype(int)
target = alpha[np.ix_(ys, xs)]


def screen(e, yaw=0.0):
    cy, sy = math.cos(yaw), math.sin(yaw)
    x = co[:, 0] * cy + co[:, 1] * sy
    y = -co[:, 0] * sy + co[:, 1] * cy
    u = x
    v = y * math.sin(e) + co[:, 2] * math.cos(e)
    d = y * math.cos(e) - co[:, 2] * math.sin(e)
    return u, v, d


best = (-1.0, 0.0, 0.0)
for yaw in range(-180, 180, 15):
    for deg in range(0, 45, 10):
        u, v, d = screen(math.radians(deg), math.radians(yaw))
        gi = np.clip(((u - u.min()) / np.ptp(u) * (G - 1)).round().astype(int), 0, G - 1)
        gj = np.clip(((v - v.min()) / np.ptp(v) * (G - 1)).round().astype(int), 0, G - 1)
        mask = np.zeros((G, G), bool)
        mask[gj, gi] = True
        iou = (mask & target).sum() / max((mask | target).sum(), 1)
        if iou > best[0]:
            best = (iou, deg, yaw)
ELEV = math.radians(best[1])
YAW = math.radians(best[2])
print("VIEW elevation", best[1], "deg, turned", best[2], "deg, outline match", round(float(best[0]), 3))
# turn the object so the picture looks at it square on; turned back before export
cy_, sy_ = math.cos(YAW), math.sin(YAW)
turn = np.array([[cy_, sy_, 0.0], [-sy_, cy_, 0.0], [0.0, 0.0, 1.0]])
co = co @ turn.T
nrm = nrm @ turn.T
u, v, d = screen(ELEV)
view = np.array([0.0, math.cos(ELEV), -math.sin(ELEV)])
# what the picture can see: nearest thing along each line of sight, facing the eye
Z = 420
zi = np.clip(((u - u.min()) / np.ptp(u) * (Z - 1)).round().astype(int), 0, Z - 1)
zj = np.clip(((v - v.min()) / np.ptp(v) * (Z - 1)).round().astype(int), 0, Z - 1)
zbuf = np.full((Z, Z), 1e9)
for dj in (-1, 0, 1):
    for di in (-1, 0, 1):
        np.minimum.at(zbuf, (np.clip(zj + dj, 0, Z - 1), np.clip(zi + di, 0, Z - 1)), d)
seen = (d <= zbuf[zj, zi] + 0.02) & ((nrm @ -view) > 0.05)
pu = np.clip(((u - u.min()) / np.ptp(u) * (ax1 - ax0) + ax0).round().astype(int), 0, W - 1)
pv = np.clip(((v - v.min()) / np.ptp(v) * (ay1 - ay0) + ay0).round().astype(int), 0, H - 1)
seen &= alpha[pv, pu]
rgb = px[pv, pu, :3].copy()
tree = kdtree.KDTree(int(seen.sum()))
ids = np.where(seen)[0]
for k, i in enumerate(ids):
    tree.insert(Vector(co[i]), k)
tree.balance()
mid_y = (co[:, 1].min() + co[:, 1].max()) * 0.5
for i in np.where(~seen)[0]:
    p = co[i]
    a = tree.find(Vector((p[0], 2 * mid_y - p[1], p[2])))      # the same place on the side the picture shows
    b = tree.find(Vector(p))
    pick = a if a[2] < 0.10 and nrm[i, 1] > 0.0 else b
    rgb[i] = rgb[ids[pick[1]]]
rgb = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
print("SEEN", round(float(seen.mean()), 2))

# shade
bvh = BVHTree.FromPolygons([Vector(c) for c in co], [tuple(p.vertices) for p in me.polygons])
rng = np.random.default_rng(5)
dirs = rng.normal(size=(18, 3))
dirs /= np.linalg.norm(dirs, axis=1, keepdims=True)
occ = np.ones(n)
for i in range(n):
    nv = Vector(nrm[i])
    p0 = Vector(co[i]) + nv * 0.004
    hit = cnt = 0
    for dv_ in dirs:
        dv = Vector(dv_)
        dn = dv.dot(nv)
        if dn < 0:
            dv = -dv
            dn = -dn
        if dn < 0.12:
            continue
        cnt += 1
        if bvh.ray_cast(p0, dv, 0.35)[0] is not None:
            hit += 1
    occ[i] = 1.0 - hit / max(cnt, 1)

# size and seat: standing on the ground, centred
co = co @ turn                 # back to the way the generator stood it
k = HEIGHT / np.ptp(co[:, 2])
base = co[co[:, 2] < co[:, 2].min() + 0.05 * np.ptp(co[:, 2])]
off = np.array([(co[:, 0].min() + co[:, 0].max()) * 0.5, (co[:, 1].min() + co[:, 1].max()) * 0.5, co[:, 2].min()])
co = (co - off) * k
me.vertices.foreach_set("co", co.reshape(-1))
col = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
flat = np.concatenate([rgb, occ[:, None]], 1).reshape(-1)
col.data.foreach_set("color", flat)
me.color_attributes.active_color = col
me.color_attributes.render_color_index = 0
me.materials.clear()
me.materials.append(bpy.data.materials.new("prop"))
for p in me.polygons:
    p.use_smooth = True
me.update()
print("SIZE", (co.max(0) - co.min(0)).round(2))

for tag, tris in (("hi", HI), ("lo", LO)):
    c = ob.copy()
    c.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(c)
    decimate(c, tris)
    bpy.ops.object.select_all(action='DESELECT')
    c.select_set(True)
    bpy.ops.export_scene.gltf(filepath="%s_%s.glb" % (OUT, tag), export_format='GLB', use_selection=True, export_yup=True,
        export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_tangents=False, export_animations=False)
    print("EXPORTED", tag, len(c.data.polygons), "faces")
    bpy.data.objects.remove(c, do_unlink=True)
