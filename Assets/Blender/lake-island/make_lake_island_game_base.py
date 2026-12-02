"""Builds the lake island on a copy of the game's own island base: the Shah's tree island's grass top (its rounded
lip and fringe), rock body, roots, stones and floating pieces, with the tree taken off and the lake island's top
(lake, purple rock hill, waterfall and cave, plants) put on instead.

Usage:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P Assets/Blender/lake-island/make_lake_island_game_base.py -- \
        Assets/Blender/floating-island/ilha_rcp.usdz Assets/Blender/lake-island

The game's island file is only read: nothing is written next to it. Writes `lake_island_game_base.blend`,
`lake_island_game_base.usdz` and `previews/base_*.png` in the output folder.

The game's materials are Reality Composer Pro shader graphs ("Airbrush" colour ramps) that Blender cannot read, so
the imported island shows grey in Blender. The script gives each `Airbrush_*` material a flat preview colour
close to how it looks in the game (`AIRBRUSH_PREVIEW`). For the game itself, the island's real materials would be
kept by editing its USD directly, as `floating-island/make_island_asset.py` does.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if len(arguments) != 2:
    raise SystemExit("Usage: ... -- <ilha_rcp.usdz> <output folder>")
SOURCE, OUTPUT = (os.path.abspath(argument) for argument in arguments)
PREVIEWS = os.path.join(OUTPUT, "previews")
os.makedirs(PREVIEWS, exist_ok=True)
random.seed(7)

# Width of the island's grass top in metres (the tree island's ~2.6 m).
ISLAND_WIDTH = 2.6

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.ops.wm.usd_import(filepath=SOURCE, import_cameras=False, import_lights=False)


def srgb(hex_colour):
    values = [int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values) + (1.0,)


def shade(mat, hex_colour, emission=0.0, alpha=1.0, roughness=0.85):
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    shader = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    if shader is None:
        nodes.clear()
        shader = nodes.new("ShaderNodeBsdfPrincipled")
        output = nodes.new("ShaderNodeOutputMaterial")
        mat.node_tree.links.new(shader.outputs[0], output.inputs[0])
    for link in list(shader.inputs["Base Color"].links):
        mat.node_tree.links.remove(link)
    shader.inputs["Base Color"].default_value = srgb(hex_colour)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Emission Color"].default_value = srgb(hex_colour)
    shader.inputs["Emission Strength"].default_value = emission
    if alpha < 1:
        shader.inputs["Alpha"].default_value = alpha
        try:
            mat.surface_render_method = "BLENDED"
        except AttributeError:
            mat.blend_method = "BLEND"
    mat.diffuse_color = srgb(hex_colour)
    return mat


def material(name, hex_colour, **options):
    return shade(bpy.data.materials.get(name) or bpy.data.materials.new(name), hex_colour, **options)


# --- The game's island, without its tree ------------------------------------------------------------------------
AIRBRUSH_PREVIEW = {
    "Airbrush_Grass": "#8EE3CF", "Airbrush_GrassTeal": "#5FCBB6", "Airbrush_GrassFringe": "#2E8B57",
    "Airbrush_RockPurple": "#D65DB1", "Airbrush_RockDark": "#A2408C", "Airbrush_PinkStone": "#E58FC9",
    "Airbrush_LilacStone": "#A99DDA", "Airbrush_SlateStone": "#5E62A6", "Airbrush_Bush": "#3E9E72",
    "Airbrush_FlowerPetal": "#C8A2EC", "Airbrush_FlowerCenter": "#F5D76E", "Airbrush_Trunk": "#C9A267",
    "Airbrush_Canopy": "#7ED957",
}
for mat in bpy.data.materials:
    base = mat.name.split(".")[0]
    if base in AIRBRUSH_PREVIEW:
        shade(mat, AIRBRUSH_PREVIEW[base])

meshes = [obj for obj in scene.objects if obj.type == "MESH"]
tree = [obj for obj in meshes if obj.name.startswith("Vert_")
        or any(m and m.name.startswith("Airbrush_Canopy") for m in obj.data.materials) or not obj.data.vertices]
for obj in tree:
    bpy.data.objects.remove(obj)
island_parts = [obj for obj in scene.objects if obj.type == "MESH"]
grass_top = next(obj for obj in island_parts if obj.name.startswith("Island_GrassTop"))

# Scale and centre: the grass top ISLAND_WIDTH wide, its middle at the origin, its surface at z = 0.
bpy.context.view_layer.update()
corners = [grass_top.matrix_world @ Vector(c) for c in grass_top.bound_box]
low = Vector([min(c[i] for c in corners) for i in range(3)])
high = Vector([max(c[i] for c in corners) for i in range(3)])
scale = ISLAND_WIDTH / max(high.x - low.x, high.y - low.y)
centre = (low + high) / 2
fit = Matrix.Scale(scale, 4) @ Matrix.Translation(Vector((-centre.x, -centre.y, -high.z)))
for obj in [o for o in scene.objects if o.parent is None]:
    obj.matrix_world = fit @ obj.matrix_world
bpy.context.view_layer.update()

grass_mesh = grass_top.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
grass_bvh = BVHTree.FromPolygons([grass_top.matrix_world @ v.co for v in grass_mesh.vertices],
                                 [tuple(p.vertices) for p in grass_mesh.polygons])


def ground(x, y):
    """Height of the game island's grass at (x, y) (0 when off the island)."""
    hit = grass_bvh.ray_cast(Vector((x, y, 5)), Vector((0, 0, -1)))
    return hit[0].z if hit[0] else 0.0


surface = [ground(x / 10, y / 10) for x in range(-8, 9) for y in range(-8, 9)]
print(f"grass height across the middle: {min(surface):.3f} .. {max(surface):.3f} m")

# Clear the stones and flowers where the lake and the rock hill go.
LAKE_CENTRE = Vector((0.0, 0.05, 0))
LAKE_RADII = (0.7, 0.48)
HILL = (Vector((0.05, 0.62, 0)), 0.65)


def in_lake(x, y, margin=1.15):
    return math.hypot((x - LAKE_CENTRE.x) / LAKE_RADII[0], (y - LAKE_CENTRE.y) / LAKE_RADII[1]) < margin


for obj in list(island_parts):
    name = obj.name
    if not (name.startswith("Island_Stone") or name.startswith("Island_Flower") or name.startswith("Icosphere")
            or name.startswith("Island_Bush")):
        continue
    position = obj.matrix_world.translation if obj.data.vertices else None
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    middle = sum(corners, Vector()) / 8
    if middle.z < -0.3:
        continue  # floating below: keep
    if in_lake(middle.x, middle.y, 1.3) or (middle.to_2d() - HILL[0].to_2d()).length < HILL[1]:
        bpy.data.objects.remove(obj)

# Collections for the new top.
def collection(name):
    item = bpy.data.collections.new(name)
    scene.collection.children.link(item)
    return item


LAKE, CAVE_HILL, PLANTS, GAME = (collection(n) for n in ("Lake", "CaveHill", "Plants", "GamePieces"))

BANK = material("Lake_Bank", "#5FCBB6")
ROCK = [material("Hill_Lilac", "#A99DDA"), material("Hill_Purple", "#8C86B8"), material("Hill_Dusk", "#6F6A9E")]
CAVE = material("Cave_Dark", "#1E1A3A")
PEARL = material("Pearl_Glow", "#FFF6E8", emission=4.0)
HIDDEN = material("HiddenGem_Glow", "#9B7FFF", emission=1.2)
FOAM = material("Foam_White", "#F4FAFF", emission=0.4)
PAD = [material("LilyPad_Green", "#5BB536"), material("LilyPad_Dark", "#3B8B3B")]
LOTUS = material("Lotus_Pink", "#F4A6C8", emission=0.2)
REED = [material("Reed_Green", "#2E8B57"), material("Reed_Light", "#4DB870")]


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


# --- Water materials --------------------------------------------------------------------------------------------


def node_material(name):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    nodes.clear()
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    output = nodes.new("ShaderNodeOutputMaterial")
    mat.node_tree.links.new(shader.outputs[0], output.inputs[0])
    try:
        mat.surface_render_method = "BLENDED"
    except AttributeError:
        mat.blend_method = "BLEND"
    for setting in ("use_raytrace_refraction", "use_screen_refraction"):
        if hasattr(mat, setting):
            setattr(mat, setting, True)
    return mat, nodes, mat.node_tree.links, shader


def lake_water_material():
    """Clear and glossy: deep blue where you look straight down, pale turquoise at grazing angles and towards the
    shore, small noise ripples in the normal so the sun glints on it."""
    mat, nodes, links, shader = node_material("Lake_Water")
    facing = nodes.new("ShaderNodeLayerWeight")
    facing.inputs["Blend"].default_value = 0.2
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = srgb("#1663C7")
    ramp.color_ramp.elements[1].position = 0.55
    ramp.color_ramp.elements[1].color = srgb("#2A9BE3")
    edge = ramp.color_ramp.elements.new(0.95)
    edge.color = srgb("#8EE6EE")
    links.new(facing.outputs["Facing"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    alpha = nodes.new("ShaderNodeMapRange")
    alpha.inputs["To Min"].default_value = 0.78
    alpha.inputs["To Max"].default_value = 0.95
    links.new(facing.outputs["Facing"], alpha.inputs["Value"])
    links.new(alpha.outputs["Result"], shader.inputs["Alpha"])
    coordinates = nodes.new("ShaderNodeTexCoord")
    ripples = nodes.new("ShaderNodeTexNoise")
    ripples.inputs["Scale"].default_value = 18.0
    ripples.inputs["Detail"].default_value = 3.0
    links.new(coordinates.outputs["Object"], ripples.inputs["Vector"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.02
    links.new(ripples.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    shader.inputs["Roughness"].default_value = 0.06
    shader.inputs["IOR"].default_value = 1.33
    shader.inputs["Specular IOR Level"].default_value = 0.35
    # Sparkles: where the ripple noise peaks, a little white light, like sun on small waves.
    sparkle = nodes.new("ShaderNodeValToRGB")
    sparkle.color_ramp.elements[0].position = 0.7
    sparkle.color_ramp.elements[0].color = (0, 0, 0, 1)
    sparkle.color_ramp.elements[1].position = 0.78
    sparkle.color_ramp.elements[1].color = (1, 1, 1, 1)
    glints = nodes.new("ShaderNodeTexNoise")
    glints.inputs["Scale"].default_value = 40.0
    glints.inputs["Detail"].default_value = 1.0
    links.new(coordinates.outputs["Object"], glints.inputs["Vector"])
    links.new(glints.outputs["Fac"], sparkle.inputs["Fac"])
    links.new(sparkle.outputs["Color"], shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = 0.8
    return mat


def lake_bed_material():
    """Darker in the middle, sandy-teal at the edges, mottled: the depth you see through the water."""
    mat = bpy.data.materials.get("Lake_Bed") or bpy.data.materials.new("Lake_Bed")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(shader.outputs[0], output.inputs[0])
    coordinates = nodes.new("ShaderNodeTexCoord")
    gradient = nodes.new("ShaderNodeTexGradient")
    gradient.gradient_type = "SPHERICAL"
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (1 / LAKE_RADII[0], 1 / LAKE_RADII[1], 1)
    links.new(coordinates.outputs["Object"], mapping.inputs["Vector"])
    links.new(mapping.outputs["Vector"], gradient.inputs["Vector"])
    mottle = nodes.new("ShaderNodeTexNoise")
    mottle.inputs["Scale"].default_value = 9.0
    links.new(coordinates.outputs["Object"], mottle.inputs["Vector"])
    mix = nodes.new("ShaderNodeMath")
    mix.operation = "MULTIPLY_ADD"
    mix.inputs[1].default_value = 0.85
    links.new(gradient.outputs["Fac"], mix.inputs[0])
    links.new(mottle.outputs["Fac"], mix.inputs[2])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = srgb("#5FBFAF")
    ramp.color_ramp.elements[1].color = srgb("#0E3A66")
    ramp.color_ramp.elements[1].position = 0.9
    links.new(mix.outputs["Value"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = 0.9
    mat.diffuse_color = srgb("#1F5E9E")
    return mat


def waterfall_material():
    """White and pale blue streaks running down, a little see-through and glowing."""
    mat, nodes, links, shader = node_material("Waterfall")
    coordinates = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (14.0, 1.0, 2.0)
    links.new(coordinates.outputs["Object"], mapping.inputs["Vector"])
    streaks = nodes.new("ShaderNodeTexNoise")
    streaks.inputs["Scale"].default_value = 4.0
    streaks.inputs["Detail"].default_value = 4.0
    links.new(mapping.outputs["Vector"], streaks.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[0].color = srgb("#7CCBF0")
    ramp.color_ramp.elements[1].position = 0.65
    ramp.color_ramp.elements[1].color = srgb("#FFFFFF")
    links.new(streaks.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    links.new(ramp.outputs["Color"], shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = 0.35
    alpha = nodes.new("ShaderNodeMapRange")
    alpha.inputs["To Min"].default_value = 0.55
    alpha.inputs["To Max"].default_value = 0.95
    links.new(streaks.outputs["Fac"], alpha.inputs["Value"])
    links.new(alpha.outputs["Result"], shader.inputs["Alpha"])
    shader.inputs["Roughness"].default_value = 0.1
    return mat


WATER_SURFACE = lake_water_material()
BED = lake_bed_material()
FALL = waterfall_material()
SHORE_FOAM = material("Shore_Foam", "#EAF8FF", emission=0.3, alpha=0.45)
MIST = material("Waterfall_Mist", "#FFFFFF", emission=0.3, alpha=0.35)
water_random = random.Random(23)  # the new water's own randomness, so nothing else on the island moves

# --- The lake: water level just above the highest grass under it, with a bank down to the grass ------------------
shore = []
for i in range(16):
    angle = math.tau * i / 16
    shore.append(Vector((LAKE_CENTRE.x + LAKE_RADII[0] * math.cos(angle) * random.uniform(0.88, 1.08),
                         LAKE_CENTRE.y + LAKE_RADII[1] * math.sin(angle) * random.uniform(0.88, 1.08), 0)))
heights = [ground(p.x, p.y) for p in shore] + [ground(LAKE_CENTRE.x, LAKE_CENTRE.y)]
WATER_Z = max(heights) + 0.012

for _ in range(len(shore) * 3):  # what the old faceted water drew from the shared random stream
    if random.random() >= 0.12:
        random.randrange(2)


def shore_point(angle):
    """The shore at any angle, smoothly between the 16 shore points."""
    position = angle / math.tau * len(shore)
    i = int(position) % len(shore)
    t = position - int(position)
    p0, p1, p2, p3 = (shore[(i + k) % len(shore)] for k in (-1, 0, 1, 2))
    return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                  + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t)


WATER_SEGMENTS, WATER_RINGS = 64, 10
bm = bmesh.new()
middle = bm.verts.new((LAKE_CENTRE.x, LAKE_CENTRE.y, WATER_Z))
water_rings = []
for k in range(1, WATER_RINGS + 1):
    f = k / WATER_RINGS
    row = []
    for i in range(WATER_SEGMENTS):
        edge_point = shore_point(math.tau * i / WATER_SEGMENTS)
        x = LAKE_CENTRE.x + (edge_point.x - LAKE_CENTRE.x) * f
        y = LAKE_CENTRE.y + (edge_point.y - LAKE_CENTRE.y) * f
        swell = 0.0025 * math.sin(14 * x + 3 * y) * math.sin(11 * y - 2 * x) * (1 - f)
        row.append(bm.verts.new((x, y, WATER_Z + swell)))
    water_rings.append(row)
for i in range(WATER_SEGMENTS):
    bm.faces.new((middle, water_rings[0][i], water_rings[0][(i + 1) % WATER_SEGMENTS]))
for inner_ring, outer_ring in zip(water_rings, water_rings[1:]):
    for i in range(WATER_SEGMENTS):
        j = (i + 1) % WATER_SEGMENTS
        bm.faces.new((inner_ring[i], outer_ring[i], outer_ring[j], inner_ring[j]))
water = make_object("Lake_Water", bm, [WATER_SURFACE], target=LAKE, smooth=True)

# Ripples: faint rings spreading out where the waterfall lands.
RIPPLE = material("Water_Ripple", "#F2FBFF", emission=0.6, alpha=0.5)
for i, radius in enumerate((0.09, 0.16, 0.24)):
    bm = bmesh.new()
    arc = []
    for k in range(25):
        angle = math.pi + 0.15 + (math.pi - 0.3) * k / 24
        for r in (radius, radius + 0.008):
            arc.append(bm.verts.new((0.04 + r * 1.3 * math.cos(angle), 0.42 + r * math.sin(angle), WATER_Z + 0.003)))
    for k in range(24):
        bm.faces.new((arc[2 * k], arc[2 * k + 2], arc[2 * k + 3], arc[2 * k + 1]))
    make_object(f"Lake_Ripple_{i + 1}", bm, [RIPPLE], target=LAKE)

# Foam: a thin, soft white line where the water meets the shore.
bm = bmesh.new()
for i in range(WATER_SEGMENTS):
    if water_random.random() < 0.08:
        continue
    a = shore_point(math.tau * i / WATER_SEGMENTS)
    b = shore_point(math.tau * (i + 1) / WATER_SEGMENTS)
    a_in = LAKE_CENTRE.lerp(a, 1 - 0.035 * (0.4 + 0.6 * abs(math.sin(i * 0.7))))
    b_in = LAKE_CENTRE.lerp(b, 1 - 0.035 * (0.4 + 0.6 * abs(math.sin((i + 1) * 0.7))))
    bm.faces.new([bm.verts.new((v.x, v.y, WATER_Z + 0.002)) for v in (a_in, b_in, b, a)])
make_object("Lake_ShoreFoam", bm, [SHORE_FOAM], target=LAKE)

# The bank: a grassy rim from the water's edge down into the island's grass, so the lake never floats.
bm = bmesh.new()
top = [bm.verts.new((p.x * 1.06 - LAKE_CENTRE.x * 0.06, p.y * 1.06 - LAKE_CENTRE.y * 0.06, WATER_Z + 0.012))
       for p in shore]
inner = [bm.verts.new((p.x, p.y, WATER_Z + 0.004)) for p in shore]
outer = [bm.verts.new((p.x * 1.16 - LAKE_CENTRE.x * 0.16, p.y * 1.16 - LAKE_CENTRE.y * 0.16,
                       ground(p.x * 1.16, p.y * 1.16) - 0.02)) for p in shore]
for i in range(len(shore)):
    j = (i + 1) % len(shore)
    bm.faces.new((inner[i], inner[j], top[j], top[i]))
    bm.faces.new((top[i], top[j], outer[j], outer[i]))
make_object("Lake_Bank", bm, [BANK], target=LAKE)

bm = bmesh.new()
bowl_middle = bm.verts.new((LAKE_CENTRE.x, LAKE_CENTRE.y, WATER_Z - 0.11))
bowl = []
for k, depth in ((0.6, 0.085), (1.0, 0.03)):
    bowl.append([bm.verts.new((LAKE_CENTRE.x + (shore_point(math.tau * i / 32).x - LAKE_CENTRE.x) * k,
                               LAKE_CENTRE.y + (shore_point(math.tau * i / 32).y - LAKE_CENTRE.y) * k,
                               WATER_Z - depth)) for i in range(32)])
for i in range(32):
    bm.faces.new((bowl_middle, bowl[0][i], bowl[0][(i + 1) % 32]))
    bm.faces.new((bowl[0][i], bowl[1][i], bowl[1][(i + 1) % 32], bowl[0][(i + 1) % 32]))
bed = make_object("Lake_Bed", bm, [BED], target=LAKE, smooth=True)


def rock(name, location, size, materials=ROCK, subdivisions=1, target=CAVE_HILL):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    for vert in bm.verts:
        vert.co *= random.uniform(0.85, 1.12)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(random.uniform(0, math.tau), 3, "Z"))
    obj = make_object(name, bm, materials, lambda f: random.randrange(len(materials)), target)
    obj.location = location
    return obj


for i, point in enumerate(shore):
    if random.random() < 0.55 and point.y < LAKE_CENTRE.y + 0.3:
        s = random.uniform(0.045, 0.08)
        out = LAKE_CENTRE + (point - LAKE_CENTRE) * 1.1
        rock(f"ShoreStone_{i:02d}", (out.x, out.y, WATER_Z + 0.01), (s * 1.3, s, s * 0.7), target=LAKE)

for i, (x, y) in enumerate(((-0.28, 0.0), (0.22, 0.12), (0.05, -0.18))):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.055, radius2=0, depth=0.085)
    gem = make_object(f"HiddenGem_{i + 1}", bm, [HIDDEN], target=GAME)
    gem.location = (LAKE_CENTRE.x + x, LAKE_CENTRE.y + y, WATER_Z - 0.03)
    gem.rotation_euler = (math.radians(random.uniform(-30, 30)), 0, random.uniform(0, 3))

# --- The rock hill, the cave behind the waterfall -----------------------------------------------------------------
HILL_BASE = ground(0.05, 0.62)
for name, (x, y, z), size in (("Hill_LeftPillar", (-0.3, 0.64, 0.28), (0.24, 0.22, 0.4)),
                              ("Hill_RightPillar", (0.38, 0.66, 0.3), (0.26, 0.24, 0.44)),
                              ("Hill_Top", (0.05, 0.66, 0.7), (0.48, 0.28, 0.19)),
                              ("Hill_Back", (0.05, 0.88, 0.42), (0.58, 0.24, 0.56)),
                              ("Hill_Peak", (0.22, 0.82, 0.95), (0.2, 0.18, 0.28)),
                              ("Hill_Small", (-0.58, 0.55, 0.11), (0.16, 0.14, 0.14))):
    rock(name, (x, y, HILL_BASE + z), size)

bm = bmesh.new()
for co in ((-0.16, 0.62, 0.02), (0.24, 0.62, 0.02), (0.2, 0.62, 0.56), (-0.12, 0.62, 0.56)):
    bm.verts.new((co[0], co[1], HILL_BASE + co[2]))
bm.faces.new(bm.verts)
make_object("Cave_Dark", bm, [CAVE], target=GAME)
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.045)
pearl = make_object("Pearl", bm, [PEARL], target=GAME, smooth=True)
pearl.location = (0.04, 0.68, HILL_BASE + 0.1)

bm = bmesh.new()
ROWS, COLUMNS = 16, 8
columns = []
for row in range(ROWS + 1):
    t = row / ROWS
    z = (HILL_BASE + 0.64) * (1 - t) + WATER_Z * t
    width = 0.16 + 0.06 * t
    columns.append([bm.verts.new((0.04 + (2 * c / COLUMNS - 1) * width,
                                  0.53 - 0.1 * t * t + 0.008 * math.sin(9 * c / COLUMNS + 6 * t), z))
                    for c in range(COLUMNS + 1)])
for row in range(ROWS):
    for c in range(COLUMNS):
        bm.faces.new((columns[row][c], columns[row + 1][c], columns[row + 1][c + 1], columns[row][c + 1]))
make_object("Waterfall", bm, [FALL], target=CAVE_HILL, smooth=True)
for i in range(7):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1)
    s = water_random.uniform(0.05, 0.09)
    bmesh.ops.scale(bm, vec=(s * 1.3, s, s * 0.7), verts=bm.verts)
    puff = make_object(f"Waterfall_Mist_{i + 1}", bm, [MIST], target=CAVE_HILL, smooth=True)
    puff.location = (0.04 + water_random.uniform(-0.2, 0.2), 0.43 + water_random.uniform(-0.05, 0.03),
                     WATER_Z + water_random.uniform(0.02, 0.07))
for i in range(6):
    s = random.uniform(0.03, 0.05)
    rock(f"Foam_{i + 1}", (0.04 + random.uniform(-0.2, 0.2), 0.42 + random.uniform(-0.04, 0.03), WATER_Z + 0.01),
         (s * 1.4, s, s * 0.5), materials=[FOAM])

# --- Plants on the water and by the shore -------------------------------------------------------------------------
for i, (x, y, r) in enumerate(((-0.36, -0.08, 0.085), (-0.12, -0.25, 0.065), (0.3, -0.12, 0.09),
                               (0.42, 0.18, 0.065), (-0.42, 0.2, 0.07))):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=True, segments=9, radius1=r, radius2=r, depth=0.008)
    pad = make_object(f"LilyPad_{i + 1}", bm, PAD, lambda f: i % 2, LAKE)
    pad.location = (LAKE_CENTRE.x + x, LAKE_CENTRE.y + y, WATER_Z + 0.006)
    pad.rotation_euler = (0, 0, random.uniform(0, math.tau))
    if i in (0, 2):
        for k in range(6):
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=False, segments=4, radius1=0.02, radius2=0, depth=0.055)
            petal = make_object(f"Lotus_{i + 1}_{k + 1}", bm, [LOTUS], target=PLANTS)
            angle = k * math.tau / 6
            petal.location = (pad.location.x + 0.017 * math.cos(angle), pad.location.y + 0.017 * math.sin(angle),
                              WATER_Z + 0.03)
            petal.rotation_euler = (-math.radians(35) * math.sin(angle), math.radians(35) * math.cos(angle), 0)

for group, (cx, cy) in enumerate(((-0.78, 0.3), (0.74, 0.38), (-0.6, -0.36))):
    for k in range(7):
        height = random.uniform(0.2, 0.38)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.013, radius2=0, depth=height)
        reed = make_object(f"Reed_{group + 1}_{k + 1}", bm, REED, lambda f: k % 2, PLANTS)
        x, y = cx + random.uniform(-0.08, 0.08), cy + random.uniform(-0.06, 0.06)
        reed.location = (x, y, ground(x, y) + height / 2 - 0.01)
        reed.rotation_euler = (random.uniform(-0.2, 0.2), random.uniform(-0.2, 0.2), 0)

x, y = 0.72, -0.32
rock("LandingRock", (x, y, ground(x, y) + 0.03), (0.22, 0.17, 0.07), target=GAME)

# --- Light, camera, renders -------------------------------------------------------------------------------------
world = bpy.data.worlds.new("Room")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = srgb("#CDBBA6")
scene.world = world
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.0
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
for setting, value in (("taa_render_samples", 64), ("use_raytracing", True)):
    try:
        setattr(scene.eevee, setting, value)
    except AttributeError:
        pass
sun.data.angle = math.radians(4)  # a crisper sun, for sharp glints on the ripples

VIEWS = {
    "base_front": ((0.0, -4.4, 2.3), (0.05, 0.15, -0.05)),
    "base_closeup": ((0.85, -2.0, 1.1), (0.05, 0.45, 0.25)),
    "base_side": ((3.9, -2.0, 0.4), (0.0, 0.0, -0.25)),
}
for view, (location, target) in VIEWS.items():
    camera.location = location
    camera.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(PREVIEWS, f"{view}.png")
    bpy.ops.render.render(write_still=True)

camera.location = VIEWS["base_front"][0]
camera.rotation_euler = (Vector(VIEWS["base_front"][1]) - Vector(VIEWS["base_front"][0])).to_track_quat("-Z", "Y") \
    .to_euler()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUTPUT, "lake_island_game_base.blend"))
try:
    bpy.ops.wm.usd_export(filepath=os.path.join(OUTPUT, "lake_island_game_base.usdz"), export_materials=True,
                          export_cameras=False, export_lights=False)
except Exception as error:  # noqa: BLE001
    print(f"USDZ export skipped: {error}")
print("Lake island on the game's base written to", OUTPUT)
