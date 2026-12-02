"""Builds a first draft of the lake island, the island the dragon lands on after the ride, in the game's low-poly
style (the Shah's tree island: mint grass, a dark green fringe, a faceted pink underside, crystals).

Usage:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P Assets/Blender/lake-island/make_lake_island.py -- Assets/Blender/lake-island

Writes `lake_island.blend` (to open and reshape in Blender), `lake_island.usdz` and preview renders in
`previews/`. Everything is generated from code with a fixed random seed, so running it again gives the same island.

What is on it (Z-up, metres, ~2.5 m wide like the tree island):
- `Island_Grass`, `Island_Fringe`, `Island_Underside`: the island itself.
- `Lake_Water`: the lake, a little see-through so the `HiddenGem_*` crystals on its bed show faintly.
- `Rock_*`, `Cave_Dark`, `Waterfall`, `Foam_*`: a rock hill at the back with a cave hidden behind the waterfall,
  and the `Pearl` glowing inside it.
- `LilyPad_*`, `Lotus_*`, `Reed_*`, `Bush_*`: plants.
- `Crystal_*`: crystals on the grass; `Floater_*`: small floating pieces around the island.
- `LandingRock`: a flat rock by the shore where the dragon lands.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if len(arguments) != 1:
    raise SystemExit("Usage: ... -- <output folder>")
OUTPUT = os.path.abspath(arguments[0])
PREVIEWS = os.path.join(OUTPUT, "previews")
os.makedirs(PREVIEWS, exist_ok=True)

random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# --- Materials ------------------------------------------------------------------------------------------------
_materials = {}


def srgb(hex_colour):
    """sRGB hex → linear RGBA, as Blender's colour inputs expect."""
    values = [int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values) + (1.0,)


def material(name, hex_colour, emission=0.0, alpha=1.0, roughness=0.85):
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


GRASS = [material("Grass_Mint", "#7FD9C4"), material("Grass_Light", "#9FE6D2"), material("Grass_Deep", "#62C7AE")]
FRINGE = [material("Fringe_Green", "#2E8B57"), material("Fringe_Light", "#3BA866")]
UNDERSIDE = [material(f"Underside_{i}", c) for i, c in
             enumerate(["#D65DB1", "#E88BD0", "#B8449A", "#C9509F", "#F0A6DA"])]
WATER = [material("Water_Deep", "#2F7FD6", alpha=0.78, roughness=0.2),
         material("Water_Mid", "#4FA6E6", alpha=0.78, roughness=0.2),
         material("Water_Shine", "#B5E0F7", alpha=0.85, roughness=0.2)]
ROCK = [material("Rock_Lilac", "#A8A2D0"), material("Rock_Purple", "#8C86B8"), material("Rock_Dusk", "#6F6A9E")]
CRYSTAL = [material("Crystal_Teal", "#1D9E75", emission=0.3), material("Crystal_Blue", "#185FA5", emission=0.3),
           material("Crystal_Violet", "#7F77DD", emission=0.3), material("Crystal_Mint", "#5DCAA5", emission=0.3)]
HIDDEN = material("HiddenGem_Glow", "#9B7FFF", emission=1.2)
PEARL = material("Pearl_Glow", "#FFF6E8", emission=4.0)
CAVE = material("Cave_Dark", "#1E1A3A")
FALL = material("Waterfall_Light", "#9FD8F5", emission=0.6, alpha=0.8, roughness=0.1)
FOAM = material("Foam_White", "#F4FAFF", emission=0.4)
PAD = [material("LilyPad_Green", "#5BB536"), material("LilyPad_Dark", "#3B8B3B")]
LOTUS = material("Lotus_Pink", "#F4A6C8", emission=0.2)
REED = [material("Reed_Green", "#2E8B57"), material("Reed_Light", "#4DB870")]
BUSH = [material("Bush_Lime", "#7ED957"), material("Bush_Leaf", "#5BB536")]


def make_object(name, bm, materials, face_material=None, collection=None):
    """Turns a bmesh into a flat-shaded object. `face_material(face)` picks each face's slot (default: slot 0)."""
    mesh = bpy.data.meshes.new(name)
    for item in materials:
        mesh.materials.append(item)
    if face_material:
        for face in bm.faces:
            face.material_index = face_material(face)
    bm.to_mesh(mesh)
    bm.free()
    for polygon in mesh.polygons:
        polygon.use_smooth = False
    obj = bpy.data.objects.new(name, mesh)
    (collection or scene.collection).objects.link(obj)
    return obj


def collection(name):
    item = bpy.data.collections.new(name)
    scene.collection.children.link(item)
    return item


ISLAND, LAKE, CAVE_HILL, PLANTS, CRYSTALS, FLOATERS = (collection(n) for n in
                                                       ("Island", "Lake", "CaveHill", "Plants", "Crystals", "Floaters"))

# --- The island ------------------------------------------------------------------------------------------------
SEGMENTS = 18
RADIUS = 1.25
rim = []
for i in range(SEGMENTS):
    angle = 2 * math.pi * i / SEGMENTS
    r = RADIUS * random.uniform(0.9, 1.08) * (1.0 if math.sin(angle) < 0.5 else 0.94)
    rim.append(Vector((r * math.cos(angle), r * math.sin(angle) * 0.92, random.uniform(-0.01, 0.03))))

# Grass top: centre, an inner ring and the rim, in flat triangles.
bm = bmesh.new()
centre = bm.verts.new((0.05, 0.1, 0.04))
inner = [bm.verts.new((p.x * 0.55 + random.uniform(-0.05, 0.05), p.y * 0.55 + random.uniform(-0.05, 0.05),
                       0.035 + random.uniform(0, 0.02))) for p in rim]
outer = [bm.verts.new(p) for p in rim]
for i in range(SEGMENTS):
    j = (i + 1) % SEGMENTS
    bm.faces.new((centre, inner[i], inner[j]))
    bm.faces.new((inner[i], outer[i], outer[j]))
    bm.faces.new((inner[i], outer[j], inner[j]))
make_object("Island_Grass", bm, GRASS, lambda f: random.randrange(3), ISLAND)

# Fringe: a rounded lip rolling over the rim, then curved grass blades curling out and down from it.
# It draws from its own random generator, then moves the shared one on as the old straight fringe did, so the rest of
# the island (underside, lake, rocks, crystals) stays exactly where it was.
fringe_random = random.Random(41)
for _ in range(SEGMENTS * 2):
    random.uniform(0.12, 0.26)
for _ in range(SEGMENTS * 3):
    random.randrange(2)

LIP = [(1.0, 0.0), (1.022, -0.025), (1.034, -0.055), (1.036, -0.08)]  # (rim scale, height) down the rounded lip
BLADE_STEPS = 5
bm = bmesh.new()
for i in range(SEGMENTS):
    a, b = rim[i], rim[(i + 1) % SEGMENTS]
    lip = [(Vector((a.x * s, a.y * s, a.z + z)), Vector((b.x * s, b.y * s, b.z + z))) for s, z in LIP]
    for (top_a, top_b), (bottom_a, bottom_b) in zip(lip, lip[1:]):
        bm.faces.new([bm.verts.new(v) for v in (top_a, bottom_a, bottom_b, top_b)])
    low_a, low_b = lip[-1]
    blades = 3
    for k in range(blades):
        p0 = low_a.lerp(low_b, k / blades)
        p1 = low_a.lerp(low_b, (k + 1) / blades)
        mid = p0.lerp(p1, 0.5)
        outward = Vector((mid.x, mid.y, 0)).normalized()
        along = (p1 - p0).normalized()
        length = fringe_random.uniform(0.16, 0.3)
        curl = math.radians(fringe_random.uniform(95, 125))  # how far the blade turns: past 90° it curls back in
        sway = fringe_random.uniform(-0.25, 0.25)  # a little sideways lean, so the blades don't line up
        half_width = (p1 - p0).length / 2
        rows = []
        for step in range(BLADE_STEPS + 1):
            t = step / BLADE_STEPS
            angle = curl * t
            radius = length / curl
            centre = mid + outward * (radius * math.sin(angle)) + along * (sway * length * t * t) \
                + Vector((0, 0, -radius * (1 - math.cos(angle))))
            width = half_width * (1 - t) ** 0.8
            rows.append((bm.verts.new(centre - along * width), bm.verts.new(centre + along * width)))
        shade = fringe_random.randrange(2)  # one green per blade
        for (left, right), (next_left, next_right) in zip(rows, rows[1:]):
            if (next_left.co - next_right.co).length < 1e-6:  # the blade's point
                face = bm.faces.new((left, next_left, right))
            else:
                face = bm.faces.new((left, next_left, next_right, right))
            face.material_index = shade
make_object("Island_Fringe", bm, FRINGE, collection=ISLAND)

# Underside: rings narrowing to a crooked tip, triangulated, each facet its own pink.
bm = bmesh.new()
rings = [[bm.verts.new((p.x * 1.0, p.y * 1.0, -0.07)) for p in rim]]
for scale, z in ((0.74, -0.45), (0.42, -0.85)):
    rings.append([bm.verts.new((p.x * scale * random.uniform(0.9, 1.1), p.y * scale * random.uniform(0.9, 1.1),
                                z + random.uniform(-0.08, 0.08))) for p in rim])
tip = bm.verts.new((0.12, -0.05, -1.35))
for upper, lower in zip(rings, rings[1:]):
    for i in range(SEGMENTS):
        j = (i + 1) % SEGMENTS
        bm.faces.new((upper[j], upper[i], lower[i]))
        bm.faces.new((upper[j], lower[i], lower[j]))
for i in range(SEGMENTS):
    bm.faces.new((rings[-1][(i + 1) % SEGMENTS], rings[-1][i], tip))
make_object("Island_Underside", bm, UNDERSIDE, lambda f: random.randrange(5), ISLAND)

# --- The lake ----------------------------------------------------------------------------------------------------
LAKE_CENTRE = Vector((0.0, 0.12, 0.05))
LAKE_SEGMENTS = 14
shore = []
for i in range(LAKE_SEGMENTS):
    angle = 2 * math.pi * i / LAKE_SEGMENTS
    shore.append(LAKE_CENTRE + Vector((0.72 * math.cos(angle) * random.uniform(0.85, 1.1),
                                       0.5 * math.sin(angle) * random.uniform(0.85, 1.1), 0)))
bm = bmesh.new()
middle = bm.verts.new(LAKE_CENTRE)
ring = [bm.verts.new(LAKE_CENTRE.lerp(p, 0.55) + Vector((random.uniform(-0.04, 0.04), 0, 0))) for p in shore]
edge = [bm.verts.new(p) for p in shore]
for i in range(LAKE_SEGMENTS):
    j = (i + 1) % LAKE_SEGMENTS
    bm.faces.new((middle, ring[i], ring[j]))
    bm.faces.new((ring[i], edge[i], edge[j]))
    bm.faces.new((ring[i], edge[j], ring[j]))
make_object("Lake_Water", bm, WATER, lambda f: 2 if random.random() < 0.12 else random.randrange(2), LAKE)

# Lake bed, a little lower, so the water has depth to look into.
bm = bmesh.new()
bed = [bm.verts.new(p + Vector((0, 0, -0.03))) for p in shore]
bm.faces.new(bed)
make_object("Lake_Bed", bm, [material("Lake_Bed", "#1F5E9E")], collection=LAKE)


def rock(name, location, size, materials=ROCK, subdivisions=1, target=CAVE_HILL):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    for vert in bm.verts:
        vert.co *= random.uniform(0.85, 1.12)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0),
                     matrix=__import__("mathutils").Matrix.Rotation(random.uniform(0, math.tau), 3, "Z"))
    obj = make_object(name, bm, materials, lambda f: random.randrange(len(materials)), target)
    obj.location = location
    return obj


# Stones around the shore.
for i, point in enumerate(shore):
    if random.random() < 0.6 and point.y < LAKE_CENTRE.y + 0.3:
        s = random.uniform(0.05, 0.09)
        out = LAKE_CENTRE + (point - LAKE_CENTRE) * 1.08
        rock(f"ShoreStone_{i:02d}", (out.x, out.y, 0.05), (s * 1.3, s, s * 0.7), target=LAKE)

# Hidden gems on the lake bed, glowing faintly through the water.
for i, (x, y) in enumerate(((-0.3, 0.05), (0.25, 0.2), (0.05, -0.15))):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.06, radius2=0, depth=0.09)
    obj = make_object(f"HiddenGem_{i + 1}", bm, [HIDDEN], collection=LAKE)
    obj.location = (x, y, 0.04)
    obj.rotation_euler = (math.radians(random.uniform(-30, 30)), 0, random.uniform(0, 3))

# --- The rock hill, the cave and the waterfall ---------------------------------------------------------------
rock("Rock_LeftPillar", (-0.32, 0.72, 0.3), (0.26, 0.24, 0.42))
rock("Rock_RightPillar", (0.4, 0.74, 0.32), (0.28, 0.26, 0.46))
rock("Rock_Top", (0.05, 0.74, 0.74), (0.5, 0.3, 0.2))
rock("Rock_Back", (0.05, 0.98, 0.45), (0.62, 0.26, 0.6))
rock("Rock_Small", (-0.62, 0.62, 0.12), (0.18, 0.16, 0.16))
rock("Rock_Peak", (0.25, 0.9, 1.0), (0.22, 0.2, 0.3))

bm = bmesh.new()
for co in ((-0.17, 0.7, 0.04), (0.25, 0.7, 0.04), (0.2, 0.7, 0.6), (-0.12, 0.7, 0.6)):
    bm.verts.new(co)
bm.faces.new(bm.verts)
make_object("Cave_Dark", bm, [CAVE], collection=CAVE_HILL)

bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.045)
pearl = make_object("Pearl", bm, [PEARL], collection=CAVE_HILL)
pearl.location = (0.04, 0.74, 0.12)

# Waterfall: a curtain from the top rock's lip down into the lake, in front of the cave.
bm = bmesh.new()
ROWS = 7
columns = []
for row in range(ROWS + 1):
    t = row / ROWS
    z = 0.68 * (1 - t) + 0.05 * t
    y = 0.6 - 0.12 * t * t
    width = 0.17 + 0.05 * t
    columns.append([bm.verts.new((0.04 + x * width + random.uniform(-0.01, 0.01), y, z)) for x in (-1, 0, 1)])
for row in range(ROWS):
    for k in range(2):
        bm.faces.new((columns[row][k], columns[row + 1][k], columns[row + 1][k + 1], columns[row][k + 1]))
make_object("Waterfall", bm, [FALL], collection=CAVE_HILL)

for i in range(6):
    s = random.uniform(0.03, 0.05)
    rock(f"Foam_{i + 1}", (0.04 + random.uniform(-0.22, 0.22), 0.47 + random.uniform(-0.05, 0.04), 0.06),
         (s * 1.4, s, s * 0.5), materials=[FOAM], target=CAVE_HILL)

# --- Plants -------------------------------------------------------------------------------------------------------
for i, (x, y, r) in enumerate(((-0.38, 0.0, 0.09), (-0.15, -0.2, 0.07), (0.32, -0.05, 0.1),
                               (0.45, 0.28, 0.07), (-0.45, 0.3, 0.08))):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=True, segments=9, radius1=r, radius2=r, depth=0.008)
    pad = make_object(f"LilyPad_{i + 1}", bm, PAD, lambda f: i % 2, PLANTS)
    pad.location = (LAKE_CENTRE.x + x, LAKE_CENTRE.y + y, 0.058)
    pad.rotation_euler = (0, 0, random.uniform(0, math.tau))
    if i in (0, 2):
        for k in range(6):
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=False, segments=4, radius1=0.022, radius2=0, depth=0.06)
            petal = make_object(f"Lotus_{i + 1}_{k + 1}", bm, [LOTUS], collection=PLANTS)
            angle = k * math.tau / 6
            petal.location = (pad.location.x + 0.018 * math.cos(angle), pad.location.y + 0.018 * math.sin(angle),
                              0.085)
            petal.rotation_euler = (math.radians(35) * math.sin(angle) * -1, math.radians(35) * math.cos(angle),
                                    0)

for group, (cx, cy) in enumerate(((-0.78, 0.25), (0.72, 0.42), (-0.55, -0.32))):
    for k in range(7):
        height = random.uniform(0.22, 0.42)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.014, radius2=0, depth=height)
        reed = make_object(f"Reed_{group + 1}_{k + 1}", bm, REED, lambda f: k % 2, PLANTS)
        reed.location = (cx + random.uniform(-0.09, 0.09), cy + random.uniform(-0.07, 0.07), 0.03 + height / 2)
        reed.rotation_euler = (random.uniform(-0.2, 0.2), random.uniform(-0.2, 0.2), 0)

for i, (x, y, s) in enumerate(((0.85, 0.1, 0.2), (-0.85, 0.62, 0.17), (0.7, 0.75, 0.16))):
    rock(f"Bush_{i + 1}", (x, y, s * 0.7), (s, s * 0.9, s * 0.8), materials=BUSH, target=PLANTS)

# --- Crystals and the landing rock --------------------------------------------------------------------------------


def crystal(name, location, size, mat, target):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=4, radius1=size, radius2=0, depth=size * 1.4)
    bmesh.ops.translate(bm, vec=(0, 0, size * 0.7), verts=bm.verts)
    bottom = bmesh.new()
    bmesh.ops.create_cone(bottom, cap_ends=False, segments=4, radius1=0, radius2=size, depth=size * 1.4)
    bmesh.ops.translate(bottom, vec=(0, 0, -size * 0.7), verts=bottom.verts)
    mesh = bpy.data.meshes.new("tmp")
    bottom.to_mesh(mesh)
    bottom.free()
    bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    obj = make_object(name, bm, [mat], collection=target)
    obj.location = location
    obj.rotation_euler = (random.uniform(-0.3, 0.3), random.uniform(-0.3, 0.3), random.uniform(0, math.tau))
    return obj


for i, (x, y) in enumerate(((-0.95, -0.1), (-0.7, -0.6), (0.2, -0.75), (0.95, -0.35), (0.6, -0.65),
                            (-0.25, -0.85), (1.0, 0.45))):
    s = random.uniform(0.05, 0.1)
    crystal(f"Crystal_{i + 1}", (x, y, 0.03 + s * 0.5), s, CRYSTAL[i % 4], CRYSTALS)

landing = rock("LandingRock", (0.68, -0.32, 0.06), (0.24, 0.18, 0.07), target=LAKE)

# --- Floating pieces around the island ---------------------------------------------------------------------------
for i, (x, y, z, s) in enumerate(((-1.75, 0.2, 0.35, 0.18), (1.7, -0.3, -0.1, 0.14), (1.4, 0.9, 0.6, 0.1))):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=s, radius2=0, depth=s * 1.6)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=__import__("mathutils").Matrix.Rotation(math.pi, 3, "X"))
    chunk = make_object(f"Floater_{i + 1}", bm, UNDERSIDE, lambda f: random.randrange(5), FLOATERS)
    chunk.location = (x, y, z)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=s * 1.05, radius2=s * 1.05, depth=0.03)
    top = make_object(f"Floater_{i + 1}_Grass", bm, [GRASS[0]], collection=FLOATERS)
    top.location = (x, y, z + s * 0.8)
for i, (x, y, z) in enumerate(((-1.5, -0.7, 0.9), (1.85, 0.4, 0.5), (-1.2, 1.1, 1.1), (1.1, -1.0, 0.8))):
    crystal(f"Floater_Crystal_{i + 1}", (x, y, z), random.uniform(0.07, 0.11), CRYSTAL[2 + i % 2], FLOATERS)

# --- Light, camera, renders -------------------------------------------------------------------------------------
world = bpy.data.worlds.new("Room")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = srgb("#CDBBA6")
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
scene.world = world

sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.0
sun.data.angle = math.radians(8)
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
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
scene.render.film_transparent = False
try:
    scene.eevee.taa_render_samples = 32
except AttributeError:
    pass

VIEWS = {
    "front": ((0.0, -4.4, 2.4), (0.05, 0.2, 0.05)),
    "lake_closeup": ((0.85, -2.0, 1.15), (0.05, 0.5, 0.3)),
    "side_low": ((3.9, -2.0, 0.5), (0.0, 0.0, -0.2)),
}
for view, (location, target) in VIEWS.items():
    camera.location = location
    camera.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(PREVIEWS, f"{view}.png")
    bpy.ops.render.render(write_still=True)

# Leave the front view on the camera for whoever opens the file.
camera.location = VIEWS["front"][0]
camera.rotation_euler = (Vector(VIEWS["front"][1]) - Vector(VIEWS["front"][0])).to_track_quat("-Z", "Y").to_euler()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUTPUT, "lake_island.blend"))
try:
    bpy.ops.wm.usd_export(filepath=os.path.join(OUTPUT, "lake_island.usdz"), export_materials=True,
                          export_cameras=False, export_lights=False)
except Exception as error:  # noqa: BLE001 - the .blend and the renders are the draft; the USDZ is a bonus
    print(f"USDZ export skipped: {error}")
print("Lake island written to", OUTPUT)
