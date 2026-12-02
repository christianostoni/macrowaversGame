"""Builds the mixed version of the lake island: the base of the low-poly draft, which matches the Shah's tree
island (faceted mint grass, a dark green fringe of grass teeth, a faceted pink underside, crystals and floating
pieces), with the lush version's lake, rock grotto, big leaves, grass and hollow stump on top. A third take next to
`make_lake_island.py` and `make_lake_island_lush.py`, which it leaves as they are.

Usage:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \\
        -P Assets/Blender/lake-island/make_lake_island_mix.py -- Assets/Blender/lake-island

Writes `lake_island_mix.blend`, `lake_island_mix.usdz` and `previews/mix_*.png`. Generated from code with a fixed
random seed (Z-up, metres, ~2.6 m wide like the tree island). Game pieces: `Cave_Dark` and the `Pearl` behind the
`Waterfall`, the `HiddenGem_*` on the lake bed and the dragon's `LandingRock`.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if len(arguments) != 1:
    raise SystemExit("Usage: ... -- <output folder>")
OUTPUT = os.path.abspath(arguments[0])
PREVIEWS = os.path.join(OUTPUT, "previews")
os.makedirs(PREVIEWS, exist_ok=True)

random.seed(11)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# --- Materials ------------------------------------------------------------------------------------------------
_materials = {}


def srgb(hex_colour):
    values = [int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values) + (1.0,)


def material(name, hex_colour, emission=0.0, alpha=1.0, roughness=0.8):
    if name in _materials:
        return _materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = srgb(hex_colour)
    shader.inputs["Roughness"].default_value = roughness
    if emission:
        shader.inputs["Emission Color"].default_value = srgb(hex_colour)
        shader.inputs["Emission Strength"].default_value = emission
    if alpha < 1:
        shader.inputs["Alpha"].default_value = alpha
        try:
            mat.surface_render_method = "BLENDED"
        except AttributeError:
            mat.blend_method = "BLEND"
    mat.diffuse_color = srgb(hex_colour)
    _materials[name] = mat
    return mat


GRASS = [material("Grass_DeepMint", "#56BFA2"), material("Grass_Mint", "#7FD9C4"),
         material("Grass_Light", "#9FE6D2"), material("Grass_Spring", "#A8DD8A")]
FRINGE = [material("Fringe_Green", "#2E8B57"), material("Fringe_Light", "#3BA866")]
UNDERSIDE = [material(f"Underside_{i}", c) for i, c in
             enumerate(["#D65DB1", "#E88BD0", "#B8449A", "#C9509F", "#F0A6DA"])]
CRYSTAL = [material("Crystal_Teal", "#1D9E75", emission=0.3), material("Crystal_Blue", "#185FA5", emission=0.3),
           material("Crystal_Violet", "#7F77DD", emission=0.3), material("Crystal_Mint", "#5DCAA5", emission=0.3)]
BED = material("Lake_Bed", "#245A78")
WATER = [material("Water_Deep", "#1C64B8", alpha=0.86, roughness=0.05),
         material("Water_Blue", "#2E8BD6", alpha=0.84, roughness=0.05),
         material("Water_Shallow", "#5EC5EA", alpha=0.8, roughness=0.05)]
RIPPLE = material("Water_Ripple", "#F2FBFF", emission=0.8)
FALL = material("Waterfall_Light", "#A8E2F8", emission=0.5, alpha=0.8, roughness=0.05)
ROCK = [material("Rock_Lilac", "#B2ACD6"), material("Rock_Purple", "#958FC0"), material("Rock_Dusk", "#7A74A8")]
CAVE = material("Cave_Dark", "#1B1E2C")
PEARL = material("Pearl_Glow", "#FFF6E8", emission=4.0)
HIDDEN = material("HiddenGem_Glow", "#9B7FFF", emission=1.0)
LEAF = [material("Leaf_Teal", "#1E6F62"), material("Leaf_Light", "#2D9A7E")]
VEIN = material("Leaf_Vein", "#B9E27A", emission=0.2)
STEM = material("Stem_Green", "#3E8C4C")
BLADE = [material("Blade_Green", "#2E8B3A"), material("Blade_Light", "#5DB44E"), material("Blade_Dark", "#1F6A35")]
PAD = [material("LilyPad_Green", "#3F9A48"), material("LilyPad_Light", "#62B65A")]
FLOWER = material("Flower_Pale", "#DDEC9A", emission=0.15)
WOOD = [material("Wood_Bark", "#9A8E80"), material("Wood_Top", "#CBBEA8"), material("Wood_Hollow", "#4A3E34")]
ROOT = material("Root_Mauve", "#A0789A")
MOSS = material("Moss_Green", "#5E9E3A")
SHROOM = [material("Mushroom_Cap", "#E0782A"), material("Mushroom_Stem", "#F3E9D6")]


def collection(name):
    item = bpy.data.collections.new(name)
    scene.collection.children.link(item)
    return item


ISLAND, LAKE, GROTTO, PLANTS, STUMP, GAME, CRYSTALS, FLOATERS = (collection(n) for n in (
    "Island", "Lake", "Grotto", "Plants", "Stump", "GamePieces", "Crystals", "Floaters"))


def make_object(name, bm, materials, face_material=None, target=None, smooth=False):
    mesh = bpy.data.meshes.new(name)
    for item in materials:
        mesh.materials.append(item)
    if face_material:
        for face in bm.faces:
            face.material_index = face_material(face)
    bm.to_mesh(mesh)
    bm.free()
    for polygon in mesh.polygons:
        polygon.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    (target or scene.collection).objects.link(obj)
    return obj


def tube(name, points, radii, mat, bevel, target):
    """A tapered tube along a smooth curve (roots, stems)."""
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = bevel
    curve.bevel_resolution = 2
    curve.use_fill_caps = True
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for point, co, radius in zip(spline.bezier_points, points, radii):
        point.co = co
        point.handle_left_type = point.handle_right_type = "AUTO"
        point.radius = radius
    curve.materials.append(mat)
    obj = bpy.data.objects.new(name, curve)
    target.objects.link(obj)
    return obj


# --- The island's shape ---------------------------------------------------------------------------------------
LAKE_CENTRE = Vector((-0.12, -0.12))
LAKE_RADII = (0.78, 0.5)


def outline(angle):
    """The island's rim radius at an angle: a rounded, slightly kidney-shaped blob."""
    return 1.3 * (1 + 0.1 * math.sin(2 * angle + 0.5) + 0.07 * math.sin(3 * angle + 1.3)
                  + 0.035 * math.sin(5 * angle + 0.2))


def lake_distance(x, y):
    """< 1 inside the lake's ellipse."""
    return math.hypot((x - LAKE_CENTRE.x) / LAKE_RADII[0], (y - LAKE_CENTRE.y) / LAKE_RADII[1])


def ground(x, y):
    """Height of the grass: gentle hills, higher at the back, a basin for the lake."""
    z = 0.03 * math.sin(3.1 * x + 0.7) * math.sin(2.7 * y + 1.1) + 0.1 * max(0.0, min(1.0, (y - 0.1) / 0.9))
    d = lake_distance(x, y)
    if d < 1.15:
        dip = (1.15 - d) / 0.25 if d > 0.9 else 1.0
        z = z * (1 - dip) - 0.09 * dip
    return z


def patch(x, y):
    """Which grass colour: big painterly patches."""
    v = math.sin(3.2 * x + 1.0) * math.sin(3.7 * y + 2.0) + 0.6 * math.sin(6.5 * x - 4.1 * y + 0.3)
    return 0 if v < -0.6 else 1 if v < 0.15 else 2 if v < 0.7 else 3


SEGMENTS, RINGS = 48, 12
bm = bmesh.new()
centre_vert = bm.verts.new((0, 0, ground(0, 0)))
rings = []
for k in range(1, RINGS + 1):
    f = k / RINGS
    row = []
    for i in range(SEGMENTS):
        angle = math.tau * i / SEGMENTS
        r = outline(angle) * f
        x, y = r * math.cos(angle), r * math.sin(angle) * 0.82
        row.append(bm.verts.new((x, y, ground(x, y))))
    rings.append(row)
for i in range(SEGMENTS):
    bm.faces.new((centre_vert, rings[0][i], rings[0][(i + 1) % SEGMENTS]))
for inner, outer in zip(rings, rings[1:]):
    for i in range(SEGMENTS):
        j = (i + 1) % SEGMENTS
        bm.faces.new((inner[i], outer[i], outer[j], inner[j]))


def grass_slot(face):
    c = face.calc_center_median()
    return 4 if lake_distance(c.x, c.y) < 0.98 else patch(c.x, c.y)


rim = [vert.co.copy() for vert in rings[-1]]
make_object("Island_Grass", bm, GRASS + [BED], grass_slot, ISLAND, smooth=False)

# Fringe: a band under the rim, then grass teeth hanging from it (as on the Shah's tree island).
bm = bmesh.new()
for i in range(SEGMENTS):
    p, q = rim[i], rim[(i + 1) % SEGMENTS]
    low_p = Vector((p.x * 1.03, p.y * 1.03, -0.07))
    low_q = Vector((q.x * 1.03, q.y * 1.03, -0.07))
    bm.faces.new([bm.verts.new(v) for v in (p, low_p, low_q, q)])
    mid = low_p.lerp(low_q, 0.5)
    tip = Vector((mid.x * 1.06, mid.y * 1.06, -0.07 - random.uniform(0.12, 0.26)))
    bm.faces.new([bm.verts.new(v) for v in (low_p, tip, low_q)])
make_object("Island_Fringe", bm, FRINGE, lambda f: random.randrange(2), ISLAND)

# Underside: rings narrowing to a crooked tip, each facet its own pink.
bm = bmesh.new()
coarse = rim[::2]
count = len(coarse)
under = [[bm.verts.new((p.x, p.y, -0.07)) for p in coarse]]
for scale, z in ((0.74, -0.45), (0.42, -0.85)):
    under.append([bm.verts.new((p.x * scale * random.uniform(0.9, 1.1), p.y * scale * random.uniform(0.9, 1.1),
                                z + random.uniform(-0.08, 0.08))) for p in coarse])
tip = bm.verts.new((0.12, -0.05, -1.35))
for upper, lower in zip(under, under[1:]):
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((upper[j], upper[i], lower[i]))
        bm.faces.new((upper[j], lower[i], lower[j]))
for i in range(count):
    bm.faces.new((under[-1][(i + 1) % count], under[-1][i], tip))
make_object("Island_Underside", bm, UNDERSIDE, lambda f: random.randrange(5), ISLAND)

# A few roots poking out of the pink rock.
for i in range(4):
    angle = math.tau * i / 4 + 0.6
    start = Vector((0.75 * math.cos(angle), 0.6 * math.sin(angle), -0.5))
    end = start * 0.5 + Vector((random.uniform(-0.15, 0.15), random.uniform(-0.15, 0.15), -0.75))
    tube(f"Root_{i + 1}", [start, start.lerp(end, 0.5) + Vector((0.1, 0, 0)), end], [1, 0.6, 0.15], ROOT, 0.035,
         ISLAND)

# --- The lake --------------------------------------------------------------------------------------------------
WATER_Z = -0.02
bm = bmesh.new()
middle = bm.verts.new((LAKE_CENTRE.x, LAKE_CENTRE.y, WATER_Z))
water_rings = []
for k in range(1, 7):
    f = k / 6 * 1.04
    row = []
    for i in range(40):
        angle = math.tau * i / 40
        wobble = 1 + 0.05 * math.sin(4 * angle + 0.8)
        row.append(bm.verts.new((LAKE_CENTRE.x + LAKE_RADII[0] * f * wobble * math.cos(angle),
                                 LAKE_CENTRE.y + LAKE_RADII[1] * f * wobble * math.sin(angle), WATER_Z)))
    water_rings.append(row)
for i in range(40):
    face = bm.faces.new((middle, water_rings[0][i], water_rings[0][(i + 1) % 40]))
    face.material_index = 0
for k, (inner, outer) in enumerate(zip(water_rings, water_rings[1:])):
    for i in range(40):
        j = (i + 1) % 40
        face = bm.faces.new((inner[i], outer[i], outer[j], inner[j]))
        face.material_index = 0 if k < 2 else 1 if k < 4 else 2
make_object("Lake_Water", bm, WATER, target=LAKE, smooth=True)

# Ripples: white arcs on the water, most near the waterfall.
for i, (cx, cy, radius, start, sweep) in enumerate(((0.05, 0.22, 0.12, 3.4, 2.6), (0.05, 0.22, 0.22, 3.6, 2.2),
                                                    (-0.45, -0.2, 0.1, 0.2, 2.4), (0.25, -0.35, 0.14, 1.0, 2.0),
                                                    (-0.2, 0.05, 0.08, 4.0, 2.5))):
    points = [Vector((cx + radius * math.cos(start + sweep * t / 4), cy + radius * math.sin(start + sweep * t / 4) * 0.7,
                      WATER_Z + 0.004)) for t in range(5)]
    tube(f"Ripple_{i + 1}", points, [0.3, 1, 1, 1, 0.3], RIPPLE, 0.006, LAKE)

for i, (x, y) in enumerate(((-0.45, -0.05), (0.15, -0.25), (-0.1, -0.4))):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.05, radius2=0, depth=0.08)
    gem = make_object(f"HiddenGem_{i + 1}", bm, [HIDDEN], target=GAME)
    gem.location = (LAKE_CENTRE.x + x * 0.8 + 0.1, LAKE_CENTRE.y + y * 0.6 + 0.1, -0.075)
    gem.rotation_euler = (random.uniform(-0.4, 0.4), 0, random.uniform(0, 3))


def boulder(name, location, size, target, materials=ROCK, subdivisions=2, flat=True):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    seed = random.uniform(0, 10)
    for vert in bm.verts:
        n = vert.co.normalized()
        vert.co = n * (1 + 0.12 * math.sin(3 * n.x + seed) * math.cos(4 * n.y - seed) + random.uniform(-0.04, 0.04))
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(random.uniform(0, math.tau), 3, "Z"))
    obj = make_object(name, bm, materials, lambda f: random.randrange(len(materials)), target, smooth=not flat)
    obj.location = location
    return obj


# Stones along the shore.
for i in range(16):
    angle = math.tau * i / 16 + random.uniform(-0.1, 0.1)
    if 0.9 < angle < 2.2:
        continue  # the grotto sits there
    x = LAKE_CENTRE.x + LAKE_RADII[0] * 1.06 * math.cos(angle)
    y = LAKE_CENTRE.y + LAKE_RADII[1] * 1.06 * math.sin(angle)
    s = random.uniform(0.05, 0.1)
    boulder(f"ShoreStone_{i + 1:02d}", (x, y, ground(x, y) + 0.01), (s * 1.3, s, s * 0.6), LAKE)

# --- The grotto: layered rocks, a cave, a waterfall -----------------------------------------------------------
GROTTO_ROCKS = [  # flat, layered slabs stacked into a grotto
    ("Rock_LeftPillar", (-0.55, 0.5, 0.1), (0.3, 0.24, 0.14)),
    ("Rock_LeftPillar2", (-0.5, 0.52, 0.3), (0.26, 0.22, 0.12)),
    ("Rock_RightPillar", (0.38, 0.5, 0.1), (0.3, 0.25, 0.14)),
    ("Rock_RightPillar2", (0.34, 0.52, 0.32), (0.25, 0.22, 0.12)),
    ("Rock_Arch", (-0.08, 0.52, 0.5), (0.58, 0.26, 0.11)),
    ("Rock_BackLow", (-0.1, 0.8, 0.2), (0.68, 0.26, 0.2)),
    ("Rock_BackMid", (-0.2, 0.82, 0.52), (0.5, 0.24, 0.14)),
    ("Rock_BackHigh", (-0.38, 0.84, 0.74), (0.36, 0.22, 0.12)),
    ("Rock_Crown", (-0.3, 0.76, 0.9), (0.24, 0.18, 0.09)),
    ("Rock_RightHigh", (0.28, 0.76, 0.62), (0.3, 0.2, 0.12)),
    ("Rock_FarLeft", (-0.92, 0.45, 0.08), (0.22, 0.18, 0.1)),
    ("Rock_FarLeft2", (-0.86, 0.5, 0.22), (0.15, 0.13, 0.08)),
    ("Rock_Ledge", (0.62, 0.38, 0.06), (0.2, 0.16, 0.07)),
]
for name, location, size in GROTTO_ROCKS:
    boulder(name, location, size, GROTTO)

bm = bmesh.new()
for co in ((-0.36, 0.42, -0.02), (0.2, 0.42, -0.02), (0.16, 0.42, 0.4), (-0.32, 0.42, 0.4)):
    bm.verts.new(co)
bm.faces.new(bm.verts)
make_object("Cave_Dark", bm, [CAVE], target=GAME)
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.04)
pearl = make_object("Pearl", bm, [PEARL], target=GAME, smooth=True)
pearl.location = (-0.08, 0.5, 0.06)

# A small waterfall from the arch's right side, curving into the lake.
bm = bmesh.new()
ROWS = 8
columns = []
for row in range(ROWS + 1):
    t = row / ROWS
    z = 0.55 * (1 - t) + WATER_Z * t
    y = 0.36 - 0.1 * t * t
    width = 0.08 + 0.03 * t
    columns.append([bm.verts.new((0.12 + x * width, y, z)) for x in (-1, 0, 1)])
for row in range(ROWS):
    for k in range(2):
        bm.faces.new((columns[row][k], columns[row + 1][k], columns[row + 1][k + 1], columns[row][k + 1]))
make_object("Waterfall", bm, [FALL], target=GROTTO, smooth=True)

# --- Plants ---------------------------------------------------------------------------------------------------
LEAF_OUTLINE = [(0, 0), (0.2, -0.12), (0.38, -0.1), (0.48, 0.1), (0.45, 0.35), (0.32, 0.6), (0.15, 0.82),
                (0, 1.0), (-0.15, 0.82), (-0.32, 0.6), (-0.45, 0.35), (-0.48, 0.1), (-0.38, -0.1), (-0.2, -0.12)]


def big_leaf(name, base, yaw, pitch, length, stem_from):
    """A heart-shaped leaf, two-toned either side of its vein, on a curved stem."""
    def shape(x, y):
        return Vector((x * length, y * length, 0.14 * length * (x * x * 2.5) - 0.12 * length * y * y))

    bm = bmesh.new()
    centre = bm.verts.new(shape(0, 0.38))
    ring = [bm.verts.new(shape(x, y)) for x, y in LEAF_OUTLINE]
    for i in range(len(ring)):
        face = bm.faces.new((centre, ring[i], ring[(i + 1) % len(ring)]))
        face.material_index = 0 if face.calc_center_median().x < 0 else 1
    leaf = make_object(name, bm, LEAF, target=PLANTS, smooth=True)
    leaf.location = base
    leaf.rotation_euler = (pitch, 0, yaw)
    bm = bmesh.new()
    vein = [bm.verts.new(shape(dx, y) + Vector((0, 0, 0.004))) for y in (0, 0.5, 0.95) for dx in (-0.012, 0.012)]
    for k in range(2):
        bm.faces.new((vein[2 * k], vein[2 * k + 1], vein[2 * k + 3], vein[2 * k + 2]))
    rib = make_object(f"{name}_Vein", bm, [VEIN], target=PLANTS)
    rib.location, rib.rotation_euler = leaf.location, leaf.rotation_euler
    base = Vector(base)
    stem_from = Vector(stem_from)
    tube(f"{name}_Stem", [stem_from, stem_from.lerp(base, 0.5) + Vector((0, 0, 0.08)), base], [1, 0.9, 0.7],
         STEM, 0.014, PLANTS)


LEAVES = [  # base, yaw (deg), pitch (deg), length, where the stem leaves the ground
    ((-0.8, 0.62, 0.6), 40, 62, 0.55, (-0.7, 0.62, 0.12)),
    ((-1.08, 0.25, 0.42), 75, 55, 0.45, (-0.95, 0.3, 0.05)),
    ((0.6, 0.74, 0.78), -35, 60, 0.5, (0.5, 0.72, 0.3)),
    ((0.95, 0.32, 0.5), -70, 52, 0.42, (0.82, 0.36, 0.06)),
    ((-0.25, 0.98, 1.15), 10, 70, 0.5, (-0.22, 0.86, 0.85)),
    ((0.12, 1.02, 0.85), -5, 65, 0.42, (0.05, 0.92, 0.3)),
    ((-0.62, 0.9, 0.95), 25, 68, 0.46, (-0.55, 0.85, 0.5)),
    ((0.42, 0.95, 1.0), -20, 66, 0.4, (0.35, 0.88, 0.55)),
    ((-1.15, -0.25, 0.3), 100, 50, 0.32, (-1.0, -0.2, 0.03)),
    ((1.1, -0.05, 0.32), -95, 50, 0.3, (0.98, -0.05, 0.03)),
]
for i, (base, yaw, pitch, length, stem_from) in enumerate(LEAVES):
    big_leaf(f"BigLeaf_{i + 1}", base, math.radians(yaw + 180), math.radians(pitch), length, stem_from)

# Leafy clumps tucked into the rocks and along the edges.
for c, (cx, cy, cz) in enumerate(((-0.72, 0.55, 0.42), (0.55, 0.55, 0.45), (-0.05, 0.62, 0.62), (-0.98, 0.4, 0.3),
                                  (0.7, 0.62, 0.15), (-0.45, 0.9, 0.85), (0.15, 0.85, 0.75))):
    for k in range(6):
        yaw = k * math.tau / 6 + random.uniform(-0.3, 0.3)
        big_leaf(f"Clump_{c + 1}_{k + 1}", (cx, cy, cz), yaw, math.radians(random.uniform(20, 45)),
                 random.uniform(0.14, 0.22), (cx, cy, cz - 0.05))


def blade(name, base, angle, length, width, lean, target):
    direction = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-direction.y, direction.x, 0))
    bm = bmesh.new()
    pairs = []
    for k in range(5):
        t = k / 5
        centre = Vector(base) + direction * (lean * t * t * length) + Vector((0, 0, length * t * (1 - 0.25 * t)))
        w = width * (1 - t)
        pairs.append((bm.verts.new(centre - side * w), bm.verts.new(centre + side * w)))
    tip = bm.verts.new(Vector(base) + direction * (lean * length) + Vector((0, 0, length * 0.75)))
    for (a, b), (c, d) in zip(pairs, pairs[1:]):
        bm.faces.new((a, b, d, c))
    bm.faces.new((pairs[-1][0], pairs[-1][1], tip))
    return make_object(name, bm, [random.choice(BLADE)], target=target, smooth=True)


for group, (cx, cy, count) in enumerate(((-0.62, 0.32, 12), (0.62, 0.18, 14), (0.45, 0.55, 9), (-0.95, -0.05, 8),
                                         (0.2, 0.6, 8), (-0.98, -0.5, 7), (0.5, -0.75, 6), (-0.3, -0.85, 6),
                                         (1.05, 0.5, 7), (0.95, -0.7, 5))):
    for k in range(count):
        x, y = cx + random.uniform(-0.1, 0.1), cy + random.uniform(-0.08, 0.08)
        outward = math.atan2(y - 0.2, x) + random.uniform(-0.6, 0.6)
        blade(f"Fern_{group + 1}_{k + 1}", (x, y, ground(x, y)), outward, random.uniform(0.22, 0.45),
              random.uniform(0.012, 0.02), random.uniform(0.2, 0.5), PLANTS)


def lily_pad(name, location, radius, slot):
    bm = bmesh.new()
    centre = bm.verts.new((0, 0, 0))
    edge = [bm.verts.new((radius * math.cos(math.radians(a)), radius * math.sin(math.radians(a)), 0))
            for a in range(18, 343, 18)]
    for a, b in zip(edge, edge[1:]):
        bm.faces.new((centre, a, b))
    pad = make_object(name, bm, PAD, lambda f: slot, LAKE, smooth=True)
    pad.location = location
    pad.rotation_euler = (0, 0, random.uniform(0, math.tau))
    return pad


for i, (x, y, r) in enumerate(((-0.55, -0.15, 0.11), (-0.35, 0.12, 0.08), (0.25, -0.05, 0.1), (0.4, -0.3, 0.08),
                               (-0.15, -0.42, 0.09), (0.05, 0.12, 0.07))):
    lily_pad(f"LilyPad_{i + 1}", (LAKE_CENTRE.x + x, LAKE_CENTRE.y + y, WATER_Z + 0.006), r, i % 2)

for i, (x, y) in enumerate(((-0.42, -0.3), (0.05, -0.2), (0.3, 0.1), (-0.2, 0.25), (0.48, -0.1))):
    for k in range(4):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1)
        bmesh.ops.scale(bm, vec=(0.028, 0.016, 0.006), verts=bm.verts)
        petal = make_object(f"WaterFlower_{i + 1}_{k + 1}", bm, [FLOWER], target=LAKE, smooth=True)
        angle = k * math.tau / 4 + 0.4 * i
        petal.location = (LAKE_CENTRE.x + x + 0.022 * math.cos(angle), LAKE_CENTRE.y + y + 0.022 * math.sin(angle),
                          WATER_Z + 0.01)
        petal.rotation_euler = (0, 0, angle)

for i, (x, y, s) in enumerate(((0.95, -0.05, 0.03), (-0.85, -0.45, 0.025))):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=s * 0.35, radius2=s * 0.3, depth=s * 1.4)
    stem = make_object(f"Mushroom_{i + 1}_Stem", bm, [SHROOM[1]], target=PLANTS, smooth=True)
    stem.location = (x, y, ground(x, y) + s * 0.7)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=6, radius=s)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -1e-4], context="VERTS")
    bmesh.ops.scale(bm, vec=(1, 1, 0.6), verts=bm.verts)
    cap = make_object(f"Mushroom_{i + 1}_Cap", bm, [SHROOM[0]], target=PLANTS, smooth=True)
    cap.location = (x, y, ground(x, y) + s * 1.35)

# --- The hollow stump ------------------------------------------------------------------------------------------
STUMP_AT = Vector((0.82, -0.42, ground(0.82, -0.42)))
bm = bmesh.new()
SIDES = 12
outer_bottom, outer_top, inner_top, inner_bottom = [], [], [], []
for i in range(SIDES):
    angle = math.tau * i / SIDES
    r = 0.2 * random.uniform(0.9, 1.1)
    c, s = math.cos(angle), math.sin(angle)
    top = 0.42 + 0.12 * c + random.uniform(-0.02, 0.02)  # cut on a slant, higher at the back
    outer_bottom.append(bm.verts.new((c * r * 1.25, s * r * 1.25, -0.03)))
    outer_top.append(bm.verts.new((c * r, s * r, top)))
    inner_top.append(bm.verts.new((c * r * 0.72, s * r * 0.72, top - 0.02)))
    inner_bottom.append(bm.verts.new((c * r * 0.6, s * r * 0.6, top - 0.25)))
for i in range(SIDES):
    j = (i + 1) % SIDES
    bm.faces.new((outer_bottom[i], outer_bottom[j], outer_top[j], outer_top[i])).material_index = 0
    bm.faces.new((outer_top[i], outer_top[j], inner_top[j], inner_top[i])).material_index = 1
    bm.faces.new((inner_top[i], inner_top[j], inner_bottom[j], inner_bottom[i])).material_index = 2
bm.faces.new(list(reversed(inner_bottom))).material_index = 2
stump = make_object("Stump", bm, WOOD, target=STUMP, smooth=False)
stump.location = STUMP_AT
for i in range(5):
    angle = math.tau * i / 5 + random.uniform(-0.3, 0.3)
    d = Vector((math.cos(angle), math.sin(angle), 0))
    tube(f"Stump_Root_{i + 1}", [STUMP_AT + d * 0.18 + Vector((0, 0, 0.12)), STUMP_AT + d * 0.32 + Vector((0, 0, 0.02)),
                                 STUMP_AT + d * 0.48 + Vector((0, 0, -0.01))], [1, 0.7, 0.3], WOOD[0], 0.04, STUMP)
for i in range(4):
    angle = random.uniform(0, math.tau)
    moss = boulder(f"Stump_Moss_{i + 1}", STUMP_AT + Vector((math.cos(angle) * 0.2, math.sin(angle) * 0.2,
                                                             random.uniform(0.05, 0.3))),
                   (0.06, 0.05, 0.03), STUMP, materials=[MOSS], subdivisions=1, flat=False)

# The dragon's landing rock: a flat stone on the front shore.
x, y = -0.75, -0.55
boulder("LandingRock", (x, y, ground(x, y) + 0.02), (0.22, 0.17, 0.06), GAME)

# --- Crystals and floating pieces (as around the Shah's tree island) -----------------------------------------


def crystal(name, location, size, mat, target):
    bm = bmesh.new()
    top = bm.verts.new((0, 0, size * 1.4))
    bottom = bm.verts.new((0, 0, -size * 1.4))
    ring = [bm.verts.new((size * math.cos(k * math.tau / 4), size * math.sin(k * math.tau / 4), 0)) for k in range(4)]
    for k in range(4):
        bm.faces.new((ring[k], ring[(k + 1) % 4], top))
        bm.faces.new((ring[(k + 1) % 4], ring[k], bottom))
    obj = make_object(name, bm, [mat], target=target)
    obj.location = location
    obj.rotation_euler = (random.uniform(-0.3, 0.3), random.uniform(-0.3, 0.3), random.uniform(0, math.tau))
    return obj


for i, (x, y) in enumerate(((-1.0, -0.25), (-0.55, -0.85), (0.15, -0.88), (0.6, -0.75), (1.1, 0.1),
                            (-1.05, 0.55), (0.95, 0.65))):
    size = random.uniform(0.05, 0.09)
    crystal(f"Crystal_{i + 1}", (x, y, ground(x, y) + size * 1.2), size, CRYSTAL[i % 4], CRYSTALS)

for i, (x, y, z, size) in enumerate(((-1.85, 0.2, 0.35, 0.18), (2.15, -0.45, -0.05, 0.14), (1.5, 0.95, 0.6, 0.1))):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=size, radius2=0, depth=size * 1.6)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi, 3, "X"))
    chunk = make_object(f"Floater_{i + 1}", bm, UNDERSIDE, lambda f: random.randrange(5), FLOATERS)
    chunk.location = (x, y, z)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=size * 1.05, radius2=size * 1.05, depth=0.03)
    grass_top = make_object(f"Floater_{i + 1}_Grass", bm, [GRASS[1]], target=FLOATERS)
    grass_top.location = (x, y, z + size * 0.8)
for i, (x, y, z) in enumerate(((-1.6, -0.75, 0.95), (1.95, 0.4, 0.55), (-1.3, 1.15, 1.15), (1.2, -1.05, 0.85))):
    crystal(f"Floater_Crystal_{i + 1}", (x, y, z), random.uniform(0.06, 0.09), CRYSTAL[2 + i % 2], FLOATERS)

# --- Light, camera, renders -------------------------------------------------------------------------------------
world = bpy.data.worlds.new("Room")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = srgb("#CDBBA6")
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.1
scene.world = world

sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.2
sun.data.color = (1.0, 0.95, 0.88)
sun.data.angle = math.radians(10)
sun.rotation_euler = (math.radians(48), math.radians(8), math.radians(-30))
scene.collection.objects.link(sun)

camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
camera.data.lens = 40
scene.collection.objects.link(camera)
scene.camera = camera

try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = 1280, 960
for setting, value in (("taa_render_samples", 48), ("use_raytracing", True)):
    try:
        setattr(scene.eevee, setting, value)
    except AttributeError:
        pass

VIEWS = {
    "mix_front": ((0.0, -4.3, 2.3), (0.0, 0.15, 0.1)),
    "mix_like_photo": ((-1.5, -2.7, 1.05), (0.05, 0.25, 0.15)),
    "mix_side": ((3.9, -2.1, 0.4), (0.0, 0.0, -0.25)),
}
for view, (location, target) in VIEWS.items():
    camera.location = location
    camera.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(PREVIEWS, f"{view}.png")
    bpy.ops.render.render(write_still=True)

camera.location = VIEWS["mix_like_photo"][0]
camera.rotation_euler = (Vector(VIEWS["mix_like_photo"][1]) - Vector(VIEWS["mix_like_photo"][0])) \
    .to_track_quat("-Z", "Y").to_euler()

# Curves become meshes, so the USDZ (and RealityKit) get real geometry.
for obj in [item for item in scene.objects if item.type == "CURVE"]:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUTPUT, "lake_island_mix.blend"))
try:
    bpy.ops.wm.usd_export(filepath=os.path.join(OUTPUT, "lake_island_mix.usdz"), export_materials=True,
                          export_cameras=False, export_lights=False)
except Exception as error:  # noqa: BLE001 - the .blend and the renders are what to check
    print(f"USDZ export skipped: {error}")
print("Mixed lake island written to", OUTPUT)
