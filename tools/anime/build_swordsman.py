# Blender 4.5 build script for the playable Fire character and the training dummy.
#
#   blender.exe -b --python tools/character/build_character.py -- <Base_Male.glb> <out.glb> [fire|dummy]
#
# Input: the CC0 VRoid "Base_Male" body, already turned to face +Z (see README.md in this folder).
# Everything that makes the design ours is generated here: the VRoid uniform is deleted and a new
# outfit (wrap tunic, sash with tails, baggy trousers, arm and shin wraps), hair, headband and the
# extra spring-bone chains are built procedurally. Colours are stored per face corner ("Col").
import bpy, bmesh, sys, math, json, struct
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, DST = argv[0], argv[1]
VARIANT = argv[2] if len(argv) > 2 else "fire"
SCALE = 1.035  # the base is 1.72 m; the game's capsule is 1.8 m


def srgb(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)


PAL = {
    "fire": {
        "skin": srgb(1.0, 0.86, 0.74), "hair": srgb(0.17, 0.12, 0.15), "hair_tip": srgb(0.36, 0.14, 0.12),
        "tunic": srgb(0.72, 0.13, 0.11), "tunic_dark": srgb(0.55, 0.08, 0.10), "trim": srgb(0.17, 0.11, 0.15),
        "gold": srgb(0.97, 0.72, 0.22), "gold_dark": srgb(0.84, 0.52, 0.14),
        "trousers": srgb(0.20, 0.19, 0.30), "wrap_a": srgb(0.95, 0.89, 0.76), "wrap_b": srgb(0.86, 0.77, 0.62),
        "shoe": srgb(0.24, 0.15, 0.15), "sole": srgb(0.86, 0.77, 0.62),
    },
    # the duel's two swordsmen: a wanderer under a wide straw hat in a rust cloak, and a bare-headed rival in bone white
    "drifter": {
        "skin": srgb(0.96, 0.84, 0.74), "hair": srgb(0.07, 0.07, 0.10), "hair_tip": srgb(0.13, 0.13, 0.19),
        "tunic": srgb(0.14, 0.15, 0.22), "tunic_dark": srgb(0.10, 0.11, 0.17), "trim": srgb(0.86, 0.83, 0.75),
        "gold": srgb(0.52, 0.17, 0.13), "gold_dark": srgb(0.40, 0.12, 0.10),
        "trousers": srgb(0.08, 0.08, 0.11), "wrap_a": srgb(0.10, 0.10, 0.14), "wrap_b": srgb(0.10, 0.10, 0.14),
        "shoe": srgb(0.07, 0.07, 0.09), "sole": srgb(0.62, 0.58, 0.50),
        "cloak": srgb(0.14, 0.15, 0.22), "cloak_dark": srgb(0.10, 0.11, 0.17), "cloak_trim": srgb(0.86, 0.83, 0.75),
        "hat": srgb(0.33, 0.29, 0.23), "hat_dark": srgb(0.33, 0.29, 0.23), "hat_in": srgb(0.12, 0.11, 0.10),
    },
    "rival": {
        "skin": srgb(0.94, 0.83, 0.75), "hair": srgb(0.84, 0.84, 0.88), "hair_tip": srgb(0.66, 0.68, 0.78),
        "tunic": srgb(0.84, 0.82, 0.77), "tunic_dark": srgb(0.70, 0.68, 0.66), "trim": srgb(0.14, 0.15, 0.20),
        "gold": srgb(0.17, 0.31, 0.36), "gold_dark": srgb(0.12, 0.23, 0.28),
        "trousers": srgb(0.14, 0.14, 0.18), "wrap_a": srgb(0.16, 0.16, 0.20), "wrap_b": srgb(0.16, 0.16, 0.20),
        "shoe": srgb(0.09, 0.09, 0.11), "sole": srgb(0.55, 0.53, 0.50),
        "cloak": srgb(0.84, 0.82, 0.77), "cloak_dark": srgb(0.70, 0.68, 0.66), "cloak_trim": srgb(0.14, 0.15, 0.20),
        "hat": srgb(0.2, 0.2, 0.2), "hat_dark": srgb(0.2, 0.2, 0.2), "hat_in": srgb(0.1, 0.1, 0.1),
    },
    "dummy": {
        "skin": srgb(0.80, 0.70, 0.52), "hair": srgb(0.6, 0.5, 0.36), "hair_tip": srgb(0.6, 0.5, 0.36),
        "tunic": srgb(0.33, 0.52, 0.58), "tunic_dark": srgb(0.26, 0.42, 0.48), "trim": srgb(0.93, 0.88, 0.76),
        "gold": srgb(0.93, 0.88, 0.76), "gold_dark": srgb(0.80, 0.74, 0.60),
        "trousers": srgb(0.62, 0.52, 0.38), "wrap_a": srgb(0.80, 0.70, 0.52), "wrap_b": srgb(0.70, 0.60, 0.44),
        "shoe": srgb(0.48, 0.38, 0.28), "sole": srgb(0.48, 0.38, 0.28),
    },
}[VARIANT]
FIRE = VARIANT != "dummy"          # a full character: face, hair
HAT = VARIANT == "drifter"
HEADBAND = VARIANT == "fire"
SLEEK = VARIANT in ("drifter", "rival")     # the duel's figures: adult proportions, long coat, straight hair
CLOAK = VARIANT in ("drifter", "rival")

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC, bone_heuristic='BLENDER')
for name in ("Icosphere", "Hairs", "secondary"):
    o = bpy.data.objects.get(name)
    if o:
        bpy.data.objects.remove(o)
arm = bpy.data.objects["Armature"]
body = bpy.data.objects["Body"]
face = bpy.data.objects["Face"]
scene = bpy.context.scene


def activate(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def bone_head(name):
    return arm.matrix_world @ arm.data.bones[name].head_local


def mat_index(o, key):
    for i, s in enumerate(o.material_slots):
        if key in s.material.name:
            return i
    return -1


def new_material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m


MAT_CLOTH = new_material("CLOTH")
MAT_HAIR = new_material("HAIR")


def color_layer(bm):
    return bm.loops.layers.float_color.get("Col") or bm.loops.layers.float_color.new("Col")


def paint(bm, fn):
    col = color_layer(bm)
    for f in bm.faces:
        c = fn(f.calc_center_median(), f)
        for l in f.loops:
            l[col] = c


def finish(o, bm):
    bm.normal_update()
    bm.to_mesh(o.data)
    bm.free()
    o.data.color_attributes.active_color = o.data.color_attributes["Col"]
    o.data.color_attributes.render_color_index = o.data.color_attributes.find("Col")
    for p in o.data.polygons:
        p.use_smooth = True


# ---------------------------------------------------------------- split the VRoid body by material
def split_body():
    out = {}
    for key in ("Body_00_SKIN", "Shoes", "HairBack"):
        o = body.copy()
        o.data = body.data.copy()
        scene.collection.objects.link(o)
        idx = mat_index(o, key)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != idx], context='FACES')
        bm.to_mesh(o.data)
        bm.free()
        mat = o.material_slots[idx].material
        o.data.materials.clear()
        o.data.materials.append(mat)
        o.name = key
        out[key] = o
    bpy.data.objects.remove(body)
    return out["Body_00_SKIN"], out["Shoes"], out["HairBack"]


skin, shoes, cap = split_body()
skin.name = "Skin"


def shell(name, keep, offset, color, cuts=()):
    """A piece of clothing: the skin surface pushed outward, cut along planes, trimmed and painted."""
    o = skin.copy()
    o.data = skin.data.copy()
    o.name = name
    scene.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.normal_update()
    for v in bm.verts:
        v.co = offset(v.co.copy(), v.normal.copy())
    for co, no in cuts:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=Vector(co),
            plane_no=Vector(no).normalized(), dist=0.0001)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context='FACES')
    paint(bm, color)
    finish(o, bm)
    o.data.materials.clear()
    o.data.materials.append(MAT_CLOTH)
    return o


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- outfit
# Lapel lines of the wrap tunic (front only: the planes rise toward the back so they miss it).
V_TOP = 1.468
V_X = 0.062
LAPEL_SLOPE = 3.6 if VARIANT in ("drifter", "rival") else 2.05      # metres of drop per metre across (the duel's coats close higher)
BACK_RISE = 1.6
CHEST_Y = -0.075


def lapel_z(x, y, side):
    """Height of the lapel edge that starts at the `side` (+1 left, -1 right) of the neck."""
    if y > 0.015:
        return 9.0  # the back has no lapels
    return V_TOP - (V_X * side - x) * side * LAPEL_SLOPE + (y - CHEST_Y) * BACK_RISE


def lapel_plane(side, drop=0.0):
    # z - lapel_z = 0  ->  normal (d/dx, d/dy, d/dz)
    no = (-LAPEL_SLOPE * side, -BACK_RISE, 1.0)
    co = (V_X * side, CHEST_Y, V_TOP - drop)
    return co, no


TRIM_W = 0.03
TUNIC_BOTTOM = 0.915
SASH_LO, SASH_HI = 1.005, 1.085
NECK_BACK = 1.452


def tunic_offset(co, n):
    p = co + n * 0.016
    if co.z < 1.0:  # short flared hem below the sash
        flare = (1.0 - co.z) * 0.42
        p += Vector((co.x, co.y * 1.3 + 0.01, 0)).normalized() * flare
    return p


def tunic_keep(c):
    if abs(c.x) > 0.152 or c.z < TUNIC_BOTTOM:
        return False
    if c.z > lapel_z(c.x, c.y, 1) and c.z > lapel_z(c.x, c.y, -1):
        return False
    if c.z > NECK_BACK + abs(c.x) * 0.25:
        return False
    return True


def tunic_color(c, _f):
    left = lapel_z(c.x, c.y, 1)
    right = lapel_z(c.x, c.y, -1)
    over = c.z < left  # under the left panel, which lies on top
    if c.z > left - TRIM_W and (c.z <= left):
        return PAL["trim"]
    if not over and c.z > right - TRIM_W:
        return PAL["trim"]
    if c.z < TUNIC_BOTTOM + 0.022:
        return PAL["trim"]
    if abs(c.x) > 0.137 and c.z > 1.25:
        return PAL["trim"]
    return PAL["tunic"] if (over or c.z > right) else PAL["tunic_dark"]


tunic = shell("Tunic", tunic_keep, tunic_offset, tunic_color, cuts=[
    lapel_plane(1), lapel_plane(-1), lapel_plane(1, TRIM_W), lapel_plane(-1, TRIM_W),
    ((0, 0, TUNIC_BOTTOM), (0, 0, 1)), ((0, 0, TUNIC_BOTTOM + 0.022), (0, 0, 1)),
    ((0.137, 0, 0), (1, 0, 0)), ((-0.137, 0, 0), (1, 0, 0)),
    ((0.152, 0, 0), (1, 0, 0)), ((-0.152, 0, 0), (1, 0, 0)),
])

sash = shell("Sash", lambda c: SASH_LO < c.z < SASH_HI and abs(c.x) < 0.2,
    lambda co, n: co + n * 0.024,
    lambda c, _f: PAL["gold"] if (c.z - SASH_LO) % 0.04 > 0.012 else PAL["gold_dark"],
    cuts=[((0, 0, SASH_LO), (0, 0, 1)), ((0, 0, SASH_HI), (0, 0, 1)),
        ((0, 0, SASH_LO + 0.012), (0, 0, 1)), ((0, 0, SASH_LO + 0.04), (0, 0, 1)), ((0, 0, SASH_LO + 0.052), (0, 0, 1))])

KNEE_Z, ANKLE_Z = 0.577, 0.121
TROUSER_LO = 0.40
HIP = {1: bone_head("J_Bip_L_UpperLeg"), -1: bone_head("J_Bip_R_UpperLeg")}
KNEE = {1: bone_head("J_Bip_L_LowerLeg"), -1: bone_head("J_Bip_R_LowerLeg")}
ANKLE = {1: bone_head("J_Bip_L_Foot"), -1: bone_head("J_Bip_R_Foot")}


def leg_axis(z, side):
    if z > KNEE_Z:
        t = (z - KNEE_Z) / (HIP[side].z - KNEE_Z)
        return KNEE[side].lerp(HIP[side], min(t, 1.0))
    t = (z - ANKLE_Z) / (KNEE_Z - ANKLE_Z)
    return ANKLE[side].lerp(KNEE[side], max(t, 0.0))


def trouser_offset(co, n):
    p = co + n * 0.012
    if co.z < 0.93:
        side = 1 if co.x >= 0 else -1
        a = leg_axis(co.z, side)
        # Baggy through the thigh and knee, gathered into the shin wraps.
        k = 1.0 + 0.30 * smooth(0.93, 0.74, co.z) + 0.16 * smooth(0.74, 0.54, co.z) - 0.42 * smooth(0.50, TROUSER_LO, co.z)
        fold = 1.0 + 0.035 * math.sin(co.z * 55.0 + math.atan2(co.y - a.y, co.x - a.x) * 3.0) * smooth(0.9, 0.7, co.z)
        p.x = a.x + (p.x - a.x) * k * fold
        p.y = a.y + (p.y - a.y) * k * fold
        if side * p.x < 0.004:
            p.x = 0.004 * side
    return p


trousers = shell("Trousers", lambda c: TROUSER_LO < c.z < SASH_LO + 0.02 and abs(c.x) < 0.3, trouser_offset,
    lambda c, _f: PAL["trousers"], cuts=[((0, 0, TROUSER_LO), (0, 0, 1))])


def band_color(along, period=0.036):
    return PAL["wrap_a"] if (along % period) > period * 0.42 else PAL["wrap_b"]


SHIN_TOP = 0.455
shin_cuts = [((0, 0, SHIN_TOP), (0, 0, 1)), ((0, 0, 0.075), (0, 0, 1))]
for i in range(-6, 30):
    for side in (1, -1):
        shin_cuts.append(((0, 0, i * 0.019), (0.2 * side, 0.08, 1)))
shins = shell("ShinWraps", lambda c: 0.075 < c.z < SHIN_TOP and abs(c.x) < 0.3,
    lambda co, n: co + n * 0.0065,
    lambda c, _f: band_color(c.z + 0.2 * abs(c.x) + 0.08 * c.y + 0.2, 0.038), cuts=shin_cuts)

ARM_IN, ARM_OUT = 0.395, 0.672
arm_cuts = []
for side in (1, -1):
    arm_cuts += [((ARM_IN * side, 0, 0), (1, 0, 0)), ((ARM_OUT * side, 0, 0), (1, 0, 0))]
    for i in range(0, 20):
        arm_cuts.append((((0.36 + i * 0.018) * side, 0, 1.4), (1, 0.1, 0.3 * side)))


def arm_keep(c):
    if not (ARM_IN < abs(c.x) < ARM_OUT):
        return False
    if abs(c.x) > 0.612:  # the hand: palm and back only, thumb left bare
        return c.y > -0.052
    return True


SLEEVE_IN, SLEEVE_OUT = 0.150, 0.585


def sleeve_offset(co, n):
    # a wide sleeve: close at the shoulder, opening toward the cuff, its underside hanging
    t = min(max((abs(co.x) - SLEEVE_IN) / (SLEEVE_OUT - SLEEVE_IN), 0.0), 1.0)
    p = co + n * (0.020 + 0.050 * t)
    p.z -= 0.085 * t * max(0.0, -n.z)
    return p


sleeves = shell("Sleeves", lambda c: SLEEVE_IN - 0.01 < abs(c.x) < SLEEVE_OUT, sleeve_offset,
    lambda c, _f: PAL["trim"] if abs(c.x) > SLEEVE_OUT - 0.022 else (PAL["tunic"] if abs(c.y + 0.02) < 0.08 else PAL["tunic_dark"]),
    cuts=[((SLEEVE_OUT * sd, 0, 0), (1, 0, 0)) for sd in (1, -1)] + [(((SLEEVE_OUT - 0.022) * sd, 0, 0), (1, 0, 0)) for sd in (1, -1)])

arms = shell("ArmWraps", arm_keep, lambda co, n: co + n * 0.0055,
    lambda c, _f: band_color(abs(c.x) + 0.1 * c.y * (1 if c.x > 0 else -1) + 0.3 * (c.z - 1.4) * (1 if c.x > 0 else -1) + 0.004),
    cuts=arm_cuts)

# A cord band high on the right arm: small asymmetry that reads from behind.
cord = shell("Cord", lambda c: -0.262 < c.x < -0.228, lambda co, n: co + n * 0.007,
    lambda c, _f: PAL["gold"] if FIRE else PAL["trim"], cuts=[((-0.262, 0, 0), (1, 0, 0)), ((-0.228, 0, 0), (1, 0, 0))])


# Skin hidden under cloth is deleted so nothing can poke through.
def cull_skin():
    bm = bmesh.new()
    bm.from_mesh(skin.data)
    dead = []
    for f in bm.faces:
        c = f.calc_center_median()
        torso = abs(c.x) < 0.2 and 0.47 < c.z < 1.27
        if abs(c.x) < 0.135 and c.z < 1.41 and c.z < min(lapel_z(c.x, c.y, 1), lapel_z(c.x, c.y, -1)) - 0.035 and c.z > 1.2:
            torso = True
        if abs(c.x) < 0.135 and c.y > 0.0 and 1.2 < c.z < NECK_BACK - 0.03:
            torso = True
        shin = 0.1 < c.z < SHIN_TOP - 0.03 and abs(c.x) < 0.3
        fore = ARM_IN + 0.02 < abs(c.x) < 0.6
        if torso or shin or fore:
            dead.append(f)
    bmesh.ops.delete(bm, geom=dead, context='FACES')
    paint(bm, lambda c, f: PAL["skin"])
    finish(skin, bm)


cull_skin()


def recolor(o, fn, material=None):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    paint(bm, fn)
    finish(o, bm)
    if material:
        o.data.materials.clear()
        o.data.materials.append(material)


recolor(shoes, lambda c, f: PAL["sole"] if c.z < 0.022 else PAL["shoe"], MAT_CLOTH)
for v in shoes.data.vertices:
    v.co += v.normal * 0.004
recolor(cap, lambda c, f: PAL["hair"], MAT_HAIR)

# ---------------------------------------------------------------- extra bones (spring chains)
HEAD = "J_Bip_C_Head"
HIPS = "J_Bip_C_Hips"
chains = {}  # name -> list of points


def add_chain(name, parent, points):
    chains[name] = [Vector(p) for p in points]
    activate(arm)
    bpy.ops.object.mode_set(mode='EDIT')
    prev = arm.data.edit_bones[parent]
    for i in range(len(points) - 1):
        b = arm.data.edit_bones.new("%s%d" % (name, i + 1))
        b.head = Vector(points[i])
        b.tail = Vector(points[i + 1])
        b.parent = prev
        b.use_connect = False
        prev = b
    bpy.ops.object.mode_set(mode='OBJECT')


def chain_weights(name, t):
    """Weights at parameter t (0..1) along a chain: blends between neighbouring bones."""
    n = len(chains[name]) - 1
    x = t * n
    i = min(int(x), n - 1)
    f = x - i
    w = {"%s%d" % (name, i + 1): 1.0}
    if f < 0.35 and i > 0:
        k = 0.5 * (1.0 - f / 0.35)
        w = {"%s%d" % (name, i + 1): 1.0 - k, "%s%d" % (name, i): k}
    return w


# ---------------------------------------------------------------- generated strips (hair tufts, ribbons)
class Builder:
    def __init__(self, name, material):
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Col")
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.weights = []  # per vertex, in creation order: {bone: w}
        self.name = name
        self.material = material

    def strip(self, pts, sides, normals, widths, thick, weights, color, tip_color=None, flat=False):
        """Sweeps a lens-shaped section along pts. widths/thick per point; weights per point (dict)."""
        rings = []
        n = len(pts)
        for i in range(n):
            w, th = widths[i], thick[i]
            S, N = sides[i], normals[i]
            if flat:
                prof = [(-1, 0.5), (1, 0.5), (1, -0.5), (-1, -0.5)]
            else:
                prof = [(-1, 0), (-0.55, 0.8), (0, 1.0), (0.55, 0.8), (1, 0), (0, -0.35)]
            ring = []
            for a, b in prof:
                v = self.bm.verts.new(pts[i] + S * (a * w) + N * (b * th))
                self.weights.append(weights[i])
                ring.append(v)
            rings.append(ring)
        m = len(rings[0])
        for i in range(n - 1):
            for k in range(m):
                a, b = rings[i][k], rings[i][(k + 1) % m]
                c, d = rings[i + 1][(k + 1) % m], rings[i + 1][k]
                f = self.bm.faces.new((a, b, c, d))
                t0, t1 = i / (n - 1), (i + 1) / (n - 1)
                uvs = [(k / m, t0), ((k + 1) / m, t0), ((k + 1) / m, t1), (k / m, t1)]
                ts = [t0, t0, t1, t1]
                for l, uv, t in zip(f.loops, uvs, ts):
                    l[self.uv].uv = uv
                    if tip_color is None:
                        l[self.col] = color
                    else:
                        g = smooth(0.55, 1.0, t)
                        l[self.col] = tuple(color[j] * (1 - g) + tip_color[j] * g for j in range(4))
        for ring, t in ((rings[0], 0.0), (rings[-1], 1.0)):
            f = self.bm.faces.new(ring if t == 1.0 else ring[::-1])
            for l in f.loops:
                l[self.uv].uv = (0.5, t)
                l[self.col] = color if (tip_color is None or t == 0.0) else tip_color

    def blob(self, center, radius, weights, color, squash=(1, 1, 1)):
        made = bmesh.ops.create_icosphere(self.bm, subdivisions=2, radius=1.0)
        for v in made["verts"]:
            v.co = Vector(center) + Vector((v.co.x * radius * squash[0], v.co.y * radius * squash[1], v.co.z * radius * squash[2]))
            self.weights.append(weights)
            for l in v.link_loops:
                l[self.col] = color
                l[self.uv].uv = (0.5, 0.5)

    def build(self):
        self.bm.normal_update()
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.verts.index_update()
        me = bpy.data.meshes.new(self.name)
        o = bpy.data.objects.new(self.name, me)
        scene.collection.objects.link(o)
        wts = dict(enumerate(self.weights))
        self.bm.to_mesh(me)
        self.bm.free()
        for idx, w in wts.items():
            for bone, x in w.items():
                g = o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
                g.add([idx], x, 'REPLACE')
        me.materials.append(self.material)
        for p in me.polygons:
            p.use_smooth = True
        me.color_attributes.active_color = me.color_attributes["Col"]
        me.color_attributes.render_color_index = me.color_attributes.find("Col")
        o.parent = arm
        mod = o.modifiers.new("Armature", 'ARMATURE')
        mod.object = arm
        return o


def ribbon(b, chain, width, thickness, color, side_hint, taper=0.0, sub=3):
    pts_c = chains[chain]
    pts, sides, normals, widths, thick, weights = [], [], [], [], [], []
    n = (len(pts_c) - 1) * sub
    for i in range(n + 1):
        t = i / n
        x = t * (len(pts_c) - 1)
        j = min(int(x), len(pts_c) - 2)
        p = pts_c[j].lerp(pts_c[j + 1], x - j)
        tan = (pts_c[j + 1] - pts_c[j]).normalized()
        S = (Vector(side_hint) - tan * tan.dot(Vector(side_hint))).normalized()
        pts.append(p)
        sides.append(S)
        normals.append(tan.cross(S).normalized())
        widths.append(width * (1.0 - taper * t) * (0.6 + 0.4 * smooth(0.0, 0.15, t)))
        thick.append(thickness)
        weights.append(chain_weights(chain, t))
    b.strip(pts, sides, normals, widths, thick, weights, color, flat=True)


# ---------------------------------------------------------------- sash knot and tails
cloth = Builder("ClothBits", MAT_CLOTH)
sash_z = (SASH_LO + SASH_HI) * 0.5
# find the sash surface at the left-front of the waist
knot_dir = Vector((0.62, -0.78, 0)).normalized()
best = max((v.co for v in sash.data.vertices), key=lambda c: Vector((c.x, c.y, 0)).dot(knot_dir) - abs(c.z - sash_z) * 3)
knot = Vector((best.x, best.y, sash_z)) + knot_dir * 0.012
cloth.blob(knot, 0.036, {HIPS: 1.0}, PAL["gold_dark"], squash=(1.0, 0.75, 1.1))
add_chain("SashA", HIPS, [knot + Vector((0.0, -0.012, -0.02)), knot + Vector((0.015, -0.02, -0.13)),
    knot + Vector((0.025, -0.022, -0.25)), knot + Vector((0.035, -0.022, -0.37)), knot + Vector((0.04, -0.02, -0.48))])
add_chain("SashB", HIPS, [knot + Vector((0.02, 0.0, -0.02)), knot + Vector((0.05, -0.002, -0.12)),
    knot + Vector((0.075, 0.0, -0.22)), knot + Vector((0.095, 0.004, -0.33))])
ribbon(cloth, "SashA", 0.036, 0.008, PAL["gold"], (0.78, 0.62, 0), taper=-0.25)
ribbon(cloth, "SashB", 0.032, 0.008, PAL["gold_dark"], (0.6, 0.8, 0), taper=-0.2)

# ---------------------------------------------------------------- head: hair, headband
head_pos = bone_head(HEAD)
dg = bpy.context.evaluated_depsgraph_get()


def head_bvh():
    bm = bmesh.new()
    for o in (cap, face):
        tmp = bmesh.new()
        tmp.from_mesh(o.data)
        if o == face:
            idx = mat_index(face, "Face_00_SKIN")
            bmesh.ops.delete(tmp, geom=[f for f in tmp.faces if f.material_index != idx], context='FACES')
        me = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    return BVHTree.FromBMesh(bm), bm


bvh, _head_bm = head_bvh()
cap_co = [v.co for v in cap.data.vertices]
top_z = max(c.z for c in cap_co)
HC = Vector((0.0, sum(c.y for c in cap_co) / len(cap_co), top_z - 0.105))  # centre of the skull
print("HEAD centre", HC, "top", top_z, "cap y", min(c.y for c in cap_co), max(c.y for c in cap_co),
    "x", max(c.x for c in cap_co), "z", min(c.z for c in cap_co))


def hdir(az, el):
    a, e = math.radians(az), math.radians(el)
    return Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))


def on_scalp(d, lift=0.0):
    hit, n, _i, _d = bvh.ray_cast(HC + d * 0.6, -d)
    if hit is None:
        return HC + d * 0.11, d
    return hit + n * lift, n


def tuft(b, az, el, heading, length, width, thick=0.016, droop=0.6, flick=0.0, lift=0.012, sway=0.0, segs=7,
        chain=None, color=None, tip=None):
    """One clump of hair. Starts on the scalp at (az, el), heads along `heading` (a world direction,
    projected onto the scalp), droops under gravity, hugs the head, and flicks away near the tip."""
    p, n = on_scalp(hdir(az, el), lift * 0.4)
    t = (Vector(heading) - n * n.dot(Vector(heading))).normalized()
    pts, sides, normals, widths, thicks, weights = [], [], [], [], [], []
    ds = length / segs
    for i in range(segs + 1):
        u = i / segs
        near, nn, _i, dist = bvh.find_nearest(p)
        out = (p - near)
        inside = out.dot(nn) < 0
        want = lift * (0.5 + 0.5 * math.sin(u * math.pi)) + flick * smooth(0.45, 1.0, u) * length
        if inside or out.length < want:
            p = near + nn * want
        N = nn if (inside or out.length < 0.05) else (normals[-1] if normals else nn)
        S = t.cross(N).normalized()
        pts.append(p.copy())
        sides.append(S)
        normals.append(N)
        prof = math.sin(min(1.0, u * 2.2 + 0.25) * math.pi * 0.5) * (1.0 - u ** 2.2)
        widths.append(max(width * prof, 0.0015))
        thicks.append(max(thick * prof ** 0.7, 0.001))
        weights.append(chain_weights(chain, u) if chain else {HEAD: 1.0})
        t = (t + Vector((0, 0, -1)) * droop * ds * 9.0 + S * sway * ds * 9.0 + N * flick * ds * 14.0 * smooth(0.4, 1.0, u)).normalized()
        p = p + t * ds
    b.strip(pts, sides, normals, widths, thicks, weights, color or PAL["hair"], tip_color=tip or PAL["hair_tip"])


if FIRE:
    hair = Builder("Hair", MAT_HAIR)
    import random
    rnd = random.Random(7)
    BACK = (0, 1, 0)
    # Crown: swept back from the hairline over the top of the skull, tips kicking up like flames.
    for az, el, ln, fl in ((-52, 50, 0.21, 0.30), (-30, 58, 0.24, 0.36), (-10, 62, 0.26, 0.42), (12, 62, 0.25, 0.40),
            (32, 58, 0.23, 0.34), (54, 50, 0.20, 0.28), (-20, 76, 0.22, 0.5), (22, 76, 0.21, 0.46), (0, 86, 0.2, 0.55)):
        tuft(hair, az, el, (math.sin(math.radians(az)) * 0.25, 1, 0.15), ln * (1.25 if SLEEK else 1.0), 0.05, thick=0.022, droop=(0.95 if SLEEK else 0.25), flick=(0.0 if SLEEK else fl), lift=(0.012 if SLEEK else 0.02))
    # Sides and back: fall from the crown to the nape, ends flicking out.
    for az in range(70, 291, 20):
        a = az + rnd.uniform(-5, 5)
        d = hdir(a, 0)
        tuft(hair, a, 46 + rnd.uniform(-4, 4), (d.x, d.y, -0.9), ((0.13 if (a < 115 or a > 245) else 0.19) + rnd.uniform(-0.02, 0.03)) * (2.1 if SLEEK else 1.0), 0.046, thick=0.02,
            droop=1.0, flick=(0.0 if SLEEK else 0.24 + rnd.uniform(0, 0.12)), lift=0.016, sway=(0.0 if SLEEK else rnd.uniform(-0.3, 0.3)))
    for az in range(100, 261, 32):
        d = hdir(az, 0)
        tuft(hair, az + 8, 8, (d.x, d.y, -1.0), 0.13 * (1.8 if SLEEK else 1.0), 0.04, thick=0.018, droop=1.0, flick=(0.0 if SLEEK else 0.22), lift=0.014)
    # Fringe: a few sharp locks from under the headband, parted off-centre so the forehead shows.
    for az, ln, w, sw in ((-64, 0.13, 0.026, -0.3), (-48, 0.10, 0.03, -1.1), (-30, 0.07, 0.026, -1.3),
            (16, 0.05, 0.022, 1.2), (30, 0.085, 0.03, 1.2), (46, 0.07, 0.026, 0.9), (62, 0.14, 0.026, 0.3)):
        d = hdir(az, 0)
        tuft(hair, az, 31, (d.x, d.y, -0.7), ln * (2.0 if SLEEK else 1.0), w, thick=0.012, droop=1.1, flick=(0.02 if SLEEK else 0.2), lift=0.012, sway=(sw * 0.35 if SLEEK else sw))
    # Tail: tied high at the back, on its own spring chain.
    root, rn = on_scalp(hdir(180, 52), 0.0)
    tail_pts = [root + rn * 0.01, root + Vector((0, 0.07, 0.035)), root + Vector((0, 0.15, 0.02)),
        root + Vector((0, 0.22, -0.04)), root + Vector((0, 0.27, -0.13)), root + Vector((0, 0.30, -0.23))]
    add_chain("HairTail", HEAD, tail_pts)
    for off, w, ln in (((0, 0, 0.012), 0.05, 1.0), ((0.022, 0, -0.004), 0.036, 0.86), ((-0.022, 0, -0.004), 0.036, 0.8),
            ((0.0, 0, -0.02), 0.034, 0.7)):
        pts, sides, normals, widths, thicks, weights = [], [], [], [], [], []
        n = 12
        for i in range(n + 1):
            u = i / n * ln
            x = u * (len(tail_pts) - 1)
            j = min(int(x), len(tail_pts) - 2)
            p = tail_pts[j].lerp(tail_pts[j + 1], x - j)
            tan = (tail_pts[j + 1] - tail_pts[j]).normalized()
            S = Vector((1, 0, 0))
            N = S.cross(tan).normalized()
            spread = math.sin(min(u / ln, 1.0) * math.pi) * 1.0 + 0.3
            pts.append(p + S * off[0] * spread * 1.6 + N * off[2] * spread * 1.4)
            sides.append(S)
            normals.append(N)
            prof = math.sin(min(1.0, i / n * 3.0 + 0.3) * math.pi * 0.5) * (1.0 - (i / n) ** 2.5)
            widths.append(max(w * prof, 0.0015))
            thicks.append(max(0.022 * prof, 0.001))
            weights.append(chain_weights("HairTail", u))
        hair.strip(pts, sides, normals, widths, thicks, weights, PAL["hair"], tip_color=PAL["hair_tip"])
    hair_obj = hair.build()

    # Headband with a knot at the back and two trailing tails.
    band = Builder("Headband", MAT_CLOTH)
    ring_pts, ring_s, ring_n, ring_w, ring_t, ring_wt = [], [], [], [], [], []
    BAND_EL = 37.0
    N_RING = 40
    for i in range(N_RING + 1):
        az = 360.0 * i / N_RING
        el = BAND_EL + 9.0 * (1 - math.cos(math.radians(az))) * 0.5  # sits a little higher at the back
        p, n = on_scalp(hdir(az, el), 0.0)
        ring_pts.append(p + n * (0.007 + 0.024 * smooth(100.0, 60.0, min(az, 360.0 - az))))
        ring_n.append(n)
    for _pass in range(3):  # even out bumps from ears and brow so the band is one clean hoop
        rad = [(p - HC).length for p in ring_pts]
        for i in range(N_RING + 1):
            k = i % N_RING
            r = (rad[(k - 2) % N_RING] + rad[(k - 1) % N_RING] + rad[k] + rad[(k + 1) % N_RING] + rad[(k + 2) % N_RING]) / 5.0
            ring_pts[i] = HC + (ring_pts[i] - HC).normalized() * r
    for i in range(N_RING + 1):
        tan = (ring_pts[(i + 1) % N_RING] - ring_pts[(i - 1) % N_RING]).normalized()
        ring_s.append(tan.cross(ring_n[i]).normalized())
        ring_w.append(0.019)
        ring_t.append(0.006)
        ring_wt.append({HEAD: 1.0})
    band.strip(ring_pts, ring_s, ring_n, ring_w, ring_t, ring_wt, PAL["gold"], flat=True)
    kp = ring_pts[N_RING // 2] + ring_n[N_RING // 2] * 0.012
    band.blob(kp, 0.02, {HEAD: 1.0}, PAL["gold_dark"], squash=(1.2, 0.8, 1.0))
    add_chain("BandL", HEAD, [kp + Vector((0.01, 0.005, 0)), kp + Vector((0.035, 0.05, -0.07)),
        kp + Vector((0.05, 0.07, -0.17)), kp + Vector((0.06, 0.08, -0.28))])
    add_chain("BandR", HEAD, [kp + Vector((-0.01, 0.005, 0)), kp + Vector((-0.03, 0.045, -0.06)),
        kp + Vector((-0.04, 0.06, -0.14)), kp + Vector((-0.045, 0.065, -0.22))])
    ribbon(band, "BandL", 0.02, 0.005, PAL["gold"], (1, -0.3, 0), taper=-0.4)
    ribbon(band, "BandR", 0.019, 0.005, PAL["gold_dark"], (1, 0.3, 0), taper=-0.4)
    band_obj = band.build()

# ---------------------------------------------------------------- the duel's cloak and hat
EXTRA = []
if CLOAK:
    from mathutils.bvhtree import BVHTree as _BVH
    _sb = bmesh.new()
    _sb.from_mesh(skin.data)
    _sb.transform(skin.matrix_world)
    _body = _BVH.FromBMesh(_sb)
    hips_c = bone_head(HIPS)

    def surf(angle, z):
        # how far out the body reaches in this direction at this height (0 = straight back)
        d = Vector((math.sin(angle), math.cos(angle), 0))
        o = Vector((0, hips_c.y, z)) + d * 0.8
        hit = _body.ray_cast(o, -d, 0.8)
        return (0.8 - hit[3]) if hit[0] is not None else 0.11

    # The long coat's skirt: from the sash to the shin, open down the front, on strands that swing from the hips.
    K, NP = 13, 6
    OPEN = math.radians(30.0)                     # half the gap at the front
    z_top, z_bot = SASH_LO + 0.01, 0.235
    cols = []
    for k in range(K):
        u = k / (K - 1)
        ang = (-math.pi + OPEN) + (2 * math.pi - 2 * OPEN) * u          # from front-left round the back to front-right
        d = Vector((math.sin(ang), math.cos(ang), 0))
        r0 = max(surf(ang, z_top), surf(ang, z_top - 0.10)) + 0.030
        pts = []
        for i in range(NP):
            t = i / (NP - 1)
            z = z_top + (z_bot - z_top) * t
            # falls straight from the hips: only enough ease to clear the legs, a little more sweep behind
            r = r0 + 0.008 + 0.022 * t + 0.030 * max(0.0, d.y) * t ** 1.5
            z -= 0.035 * max(0.0, d.y) * t          # the back hangs a touch longer
            pts.append(Vector((0, hips_c.y, z)) + d * r)
        name = "Cloak" + "ABCDEFGHIJKLM"[k]
        add_chain(name, HIPS, pts)
        cols.append(name)
    cb = Builder("Coat", MAT_CLOTH)
    NU, NV = 97, 61
    vgrid = []
    for jr in range(NV):
        t = jr / (NV - 1)
        row = []
        for ic in range(NU):
            u = ic / (NU - 1)
            f = u * (K - 1)
            k0 = min(int(f), K - 2)
            a = f - k0

            def at(name):
                pts = chains[name]
                g = t * (NP - 1)
                m = min(int(g), NP - 2)
                return pts[m].lerp(pts[m + 1], g - m)
            pnt = at(cols[k0]).lerp(at(cols[k0 + 1]), a)
            out = Vector((pnt.x, pnt.y - hips_c.y, 0)).normalized()
            pnt = pnt + out * (0.011 * math.sin(u * math.pi * 9.0) * smooth(0.10, 0.8, t))      # long soft pleats
            w = {}
            for name, share in ((cols[k0], 1 - a), (cols[k0 + 1], a)):
                if share < 0.02:
                    continue
                for bone, x in chain_weights(name, t).items():
                    w[bone] = w.get(bone, 0.0) + x * share
            if t < 0.05:
                w = {HIPS: 1.0}
            v = cb.bm.verts.new(pnt)
            cb.weights.append(w)
            row.append(v)
        vgrid.append(row)
    for jr in range(NV - 1):
        for ic in range(NU - 1):
            fce = cb.bm.faces.new((vgrid[jr][ic], vgrid[jr][ic + 1], vgrid[jr + 1][ic + 1], vgrid[jr + 1][ic]))
            u = (ic + 0.5) / (NU - 1)
            t = (jr + 0.5) / (NV - 1)
            col = PAL["cloak"] if math.sin(u * math.pi * 9.0) > -0.45 else PAL["cloak_dark"]
            if t > 0.982 or u < 0.014 or u > 0.986:
                col = PAL["cloak_trim"]                 # one thin edge all the way round
            for l in fce.loops:
                l[cb.col] = col
                l[cb.uv].uv = (u, t)
    EXTRA.append(cb.build())

    # A high standing collar, open at the throat.
    NECK = "J_Bip_C_Neck"
    nk = bone_head(NECK)
    col_b = Builder("Collar", MAT_CLOTH)
    NA, NR = 36, 5
    gap = math.radians(38.0)
    rings = []
    for jr in range(NR + 1):
        t = jr / NR
        rowv = []
        for ic in range(NA + 1):
            ang = (-math.pi + gap) + (2 * math.pi - 2 * gap) * ic / NA          # 0 is the back; the gap is at the throat
            d = Vector((math.sin(ang), math.cos(ang), 0))
            r = 0.078 + 0.030 * t + 0.012 * max(0.0, d.y)
            z = nk.z - 0.035 + 0.115 * t - 0.030 * max(0.0, -d.y) * t
            v = col_b.bm.verts.new(Vector((0, nk.y + 0.012, z)) + d * r)
            col_b.weights.append({NECK: 0.5, "J_Bip_C_UpperChest": 0.5} if t > 0.5 else {"J_Bip_C_UpperChest": 1.0})
            rowv.append(v)
        rings.append(rowv)
    for jr in range(NR):
        for ic in range(NA):
            fce = col_b.bm.faces.new((rings[jr][ic], rings[jr][ic + 1], rings[jr + 1][ic + 1], rings[jr + 1][ic]))
            cc = PAL["cloak_trim"] if jr == NR - 1 else PAL["cloak"]
            for l in fce.loops:
                l[col_b.col] = cc
                l[col_b.uv].uv = (ic / NA, jr / NR)
    EXTRA.append(col_b.build())

if HAT:
    hb = Builder("Hat", MAT_CLOTH)
    R, Hh = 0.300, 0.118
    brim_z = top_z - 0.060
    tilt = math.radians(7.0)
    NA, NR = 40, 7

    def hat_pt(r, az, drop=0.0):
        h = Hh * (1 - r / R) - drop
        x, y, z = math.sin(az) * r, -math.cos(az) * r, h
        y2 = y * math.cos(tilt) - z * math.sin(tilt)
        z2 = y * math.sin(tilt) + z * math.cos(tilt)
        return Vector((HC.x + x, HC.y + 0.012 + y2, brim_z + z2))

    for drop, flip, inner in ((0.0, False, False), (0.010, True, True)):
        ring = []
        for j in range(NR + 1):
            r = 0.004 + (R - 0.004) * j / NR
            rowv = []
            for i in range(NA):
                v = hb.bm.verts.new(hat_pt(r, 2 * math.pi * i / NA, drop))
                hb.weights.append({HEAD: 1.0})
                rowv.append(v)
            ring.append(rowv)
        for j in range(NR):
            for i in range(NA):
                quad = (ring[j][i], ring[j][(i + 1) % NA], ring[j + 1][(i + 1) % NA], ring[j + 1][i])
                fce = hb.bm.faces.new(quad[::-1] if flip else quad)
                band = (j % 2 == 0)
                col = PAL["hat_in"] if inner else (PAL["hat"] if band else PAL["hat_dark"])
                if not inner and j == NR - 1:
                    col = PAL["hat_in"]            # bound rim
                for l in fce.loops:
                    l[hb.col] = col
                    l[hb.uv].uv = (i / NA, j / NR)
    hb.blob(hat_pt(0.0, 0.0) + Vector((0, 0, 0.012)), 0.020, {HEAD: 1.0}, PAL["hat_in"], squash=(1, 1, 0.8))
    EXTRA.append(hb.build())

cloth_obj = cloth.build()

# ---------------------------------------------------------------- face
names = None
with open(SRC.replace("flipped_glb/", "").replace("flipped_glb\\", "").replace(".glb", ".vrm"), "rb") as fh:
    fh.read(12)
    n, _t = struct.unpack("<I4s", fh.read(8))
    j = json.loads(fh.read(n))
    for mesh in j["meshes"]:
        tn = mesh.get("primitives", [{}])[0].get("extras", {}).get("targetNames")
        if tn:
            names = tn
if names and face.data.shape_keys:
    for i, kb in enumerate(face.data.shape_keys.key_blocks[1:]):
        if i < len(names):
            kb.name = names[i].split("Fcl_")[-1]

# Rounder normals on the face skin so the cel terminator falls as one clean shape.
fidx = mat_index(face, "Face_00_SKIN")
me = face.data
fc = Vector((0, HC.y + 0.01, HC.z - 0.02))
custom = [None] * len(me.loops)
skin_verts = set()
for p in me.polygons:
    if p.material_index == fidx:
        skin_verts.update(p.vertices)
for p in me.polygons:
    for li in p.loop_indices:
        v = me.vertices[me.loops[li].vertex_index]
        nrm = v.normal.copy()
        if v.index in skin_verts:
            sph = (v.co - fc).normalized()
            nrm = nrm.lerp(sph, 0.75).normalized()
        custom[li] = nrm
me.normals_split_custom_set(custom)

# Amber eyes.
for im in bpy.data.images:
    if "EyeIris" in im.name and VARIANT == "fire":
        import numpy as np
        px = np.array(im.pixels[:], dtype=np.float32).reshape(-1, 4)
        lum = px[:, :3].max(axis=1)
        lo = np.array([0.22, 0.07, 0.04], dtype=np.float32)
        mid = np.array([0.85, 0.38, 0.08], dtype=np.float32)
        hi = np.array([1.0, 0.80, 0.35], dtype=np.float32)
        t = np.clip(lum * 1.15, 0, 1)[:, None]
        px[:, :3] = np.where(t < 0.5, lo + (mid - lo) * (t * 2), mid + (hi - mid) * (t * 2 - 2 + 1))
        im.pixels[:] = px.reshape(-1)
        im.pack()

bm = bmesh.new()
bm.from_mesh(face.data)
if not FIRE:
    # The dummy is a faceless stuffed figure: keep only the head skin.
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != fidx], context='FACES')
paint(bm, lambda c, f: PAL["skin"] if f.material_index == fidx else (1, 1, 1, 1))
bm.to_mesh(face.data)
bm.free()
face.data.color_attributes.active_color = face.data.color_attributes["Col"]
face.data.color_attributes.render_color_index = face.data.color_attributes.find("Col")

if not FIRE:
    bpy.data.objects.remove(cap)

# ---------------------------------------------------------------- join, scale, export
def join(objs, name):
    activate(objs[0])
    for o in objs:
        o.select_set(True)
    bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


outfit = [tunic, sash, trousers, shins, shoes, cloth_obj]
if SLEEK:
    outfit.append(sleeves)
    bpy.data.objects.remove(arms)
    bpy.data.objects.remove(cord)
else:
    outfit += [arms, cord]
    bpy.data.objects.remove(sleeves)
if FIRE:
    if HEADBAND:
        outfit.append(band_obj)
    else:
        bpy.data.objects.remove(band_obj)
    join([hair_obj, cap], "Hair")
outfit += EXTRA
join(outfit, "Outfit")
for o in scene.objects:
    if o.type == 'MESH' and o.name in ("Outfit", "Hair"):
        tb = bmesh.new()
        tb.from_mesh(o.data)
        bmesh.ops.triangulate(tb, faces=tb.faces[:])
        tb.to_mesh(o.data)
        tb.free()

if SLEEK:
    # Longer legs and a smaller head: the base body is drawn young. Meshes (and their shape keys) and bones move
    # together.
    HIP_Z = bone_head("J_Bip_L_UpperLeg").z
    LEG = 1.105
    NECK_Z = bone_head("J_Bip_C_Neck").z + HIP_Z * (LEG - 1.0) + 0.045
    HEAD_S = 0.885

    def grown(c):
        x, y, z = c.x, c.y, c.z
        z = z * LEG if z < HIP_Z else z + HIP_Z * (LEG - 1.0)
        k = smooth(NECK_Z - 0.02, NECK_Z + 0.03, z)
        sc = 1.0 + (HEAD_S - 1.0) * k
        return Vector((x * sc, (y - 0.0) * sc, NECK_Z + (z - NECK_Z) * sc if z > NECK_Z else z))

    for o in scene.objects:
        if o.type != 'MESH':
            continue
        keys = o.data.shape_keys.key_blocks if o.data.shape_keys else None
        if keys:
            for kb in keys:
                for d in kb.data:
                    d.co = grown(d.co)
        else:
            for v in o.data.vertices:
                v.co = grown(v.co)
    activate(arm)
    bpy.ops.object.mode_set(mode='EDIT')
    for eb in arm.data.edit_bones:
        eb.head = grown(eb.head)
        eb.tail = grown(eb.tail)
    bpy.ops.object.mode_set(mode='OBJECT')

arm.scale = (SCALE, SCALE, SCALE)
bpy.ops.object.select_all(action='SELECT')
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
for o in scene.objects:
    if o.type == 'MESH':
        print("MESH", o.name, len(o.data.vertices), len(o.data.polygons), [s.material.name for s in o.material_slots])
bpy.ops.export_scene.gltf(filepath=DST, export_format='GLB', export_animations=False, export_yup=True,
    export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_tangents=True, export_morph=True,
    export_morph_normal=False, export_skins=True)
print("EXPORTED", DST)
