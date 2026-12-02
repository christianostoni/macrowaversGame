"""Gives the lake island in the OPEN Blender file real-looking water, keeping everything else as it is (including
any changes made by hand): run it from Blender's Scripting tab (Open → this file → Run Script), then save.

It works from what is in the file, so a lake that was moved, scaled or reshaped keeps its place and outline:
- `Lake_Water`: rebuilt as a smooth, finely divided surface over the same outline and height, with a glossy,
  see-through water material (deep blue looking down, turquoise at the edges, small ripples and sparkles).
- `Lake_Bed`: a bowl under the water, darker in the middle, so the water has depth.
- `Lake_ShoreFoam` and `Lake_Ripple_*`: a soft foam line along the shore, and rings where the waterfall lands.
- `Waterfall`: a finer, slightly wavy curtain with white and blue streaks, and `Waterfall_Mist_*` at its foot.
Running it again replaces what it made before, so it is safe to run twice.
"""
import math
import random

import bmesh
import bpy
from mathutils import Vector

rng = random.Random(23)
scene = bpy.context.scene


def srgb(hex_colour):
    values = [int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values) + (1.0,)


def fresh_material(name, blended=True):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    nodes.clear()
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    output = nodes.new("ShaderNodeOutputMaterial")
    mat.node_tree.links.new(shader.outputs[0], output.inputs[0])
    if blended:
        try:
            mat.surface_render_method = "BLENDED"
        except AttributeError:
            mat.blend_method = "BLEND"
    return mat, nodes, mat.node_tree.links, shader


def flat_material(name, hex_colour, emission=0.0, alpha=1.0):
    mat, _, _, shader = fresh_material(name, blended=alpha < 1)
    shader.inputs["Base Color"].default_value = srgb(hex_colour)
    shader.inputs["Emission Color"].default_value = srgb(hex_colour)
    shader.inputs["Emission Strength"].default_value = emission
    shader.inputs["Alpha"].default_value = alpha
    mat.diffuse_color = srgb(hex_colour)
    return mat


def water_material():
    mat, nodes, links, shader = fresh_material("Lake_Water")
    facing = nodes.new("ShaderNodeLayerWeight")
    facing.inputs["Blend"].default_value = 0.2
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = srgb("#1663C7")
    ramp.color_ramp.elements[1].position = 0.55
    ramp.color_ramp.elements[1].color = srgb("#2A9BE3")
    ramp.color_ramp.elements.new(0.95).color = srgb("#8EE6EE")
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
    glints = nodes.new("ShaderNodeTexNoise")
    glints.inputs["Scale"].default_value = 40.0
    glints.inputs["Detail"].default_value = 1.0
    links.new(coordinates.outputs["Object"], glints.inputs["Vector"])
    sparkle = nodes.new("ShaderNodeValToRGB")
    sparkle.color_ramp.elements[0].position = 0.7
    sparkle.color_ramp.elements[0].color = (0, 0, 0, 1)
    sparkle.color_ramp.elements[1].position = 0.78
    sparkle.color_ramp.elements[1].color = (1, 1, 1, 1)
    links.new(glints.outputs["Fac"], sparkle.inputs["Fac"])
    links.new(sparkle.outputs["Color"], shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = 0.8
    shader.inputs["Roughness"].default_value = 0.06
    shader.inputs["IOR"].default_value = 1.33
    shader.inputs["Specular IOR Level"].default_value = 0.35
    mat.diffuse_color = srgb("#2A9BE3")
    return mat


def bed_material(radii):
    mat, nodes, links, shader = fresh_material("Lake_Bed", blended=False)
    coordinates = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (1 / radii[0], 1 / radii[1], 1)
    links.new(coordinates.outputs["Object"], mapping.inputs["Vector"])
    gradient = nodes.new("ShaderNodeTexGradient")
    gradient.gradient_type = "SPHERICAL"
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
    mat, nodes, links, shader = fresh_material("Waterfall")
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
    mat.diffuse_color = srgb("#BFE6F8")
    return mat


def remove(prefix):
    for obj in [o for o in bpy.data.objects if o.name == prefix or o.name.startswith(prefix + "_")]:
        bpy.data.objects.remove(obj)


def new_object(name, bm, mat, collection, smooth):
    mesh = bpy.data.meshes.new(name)
    mesh.materials.append(mat)
    bm.to_mesh(mesh)
    bm.free()
    for polygon in mesh.polygons:
        polygon.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    return obj


def replace_mesh(obj, bm, mat, smooth):
    """New geometry (given in world space) for an existing object, keeping the object itself where it is."""
    to_local = obj.matrix_world.inverted()
    for vert in bm.verts:
        vert.co = to_local @ vert.co
    mesh = bpy.data.meshes.new(obj.data.name)
    mesh.materials.append(mat)
    bm.to_mesh(mesh)
    bm.free()
    for polygon in mesh.polygons:
        polygon.use_smooth = smooth
    old = obj.data
    obj.data = mesh
    if old.users == 0:
        bpy.data.meshes.remove(old)


# --- Read the lake as it is in the file -----------------------------------------------------------------------
water = bpy.data.objects.get("Lake_Water")
if water is None:
    raise SystemExit("No object named Lake_Water in this file: open the lake island first.")
points = [water.matrix_world @ v.co for v in water.data.vertices]
centre = sum(points, Vector()) / len(points)
level = sum(p.z for p in points) / len(points)
BINS = 24
shore = []
for b in range(BINS):
    angle = math.tau * b / BINS
    direction = Vector((math.cos(angle), math.sin(angle), 0))
    # How far the water reaches in this direction marks the shore.
    reach = max(((p - centre).to_2d().dot(direction.to_2d()) for p in points), default=0.1)
    shore.append(Vector((centre.x + direction.x * reach, centre.y + direction.y * reach, level)))
radii = (max(abs(p.x - centre.x) for p in shore), max(abs(p.y - centre.y) for p in shore))
lake_collection = water.users_collection[0]


def shore_point(angle):
    """The shore at any angle: a smooth curve (Catmull-Rom) through the shore points."""
    position = angle / math.tau * len(shore)
    i = int(position) % len(shore)
    t = position - int(position)
    p0, p1, p2, p3 = (shore[(i + k) % len(shore)] for k in (-1, 0, 1, 2))
    return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                  + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t)


# --- The water surface ----------------------------------------------------------------------------------------
SEGMENTS, RINGS = 64, 10
bm = bmesh.new()
middle = bm.verts.new((centre.x, centre.y, level))
rings = []
for k in range(1, RINGS + 1):
    f = k / RINGS
    row = []
    for i in range(SEGMENTS):
        edge = shore_point(math.tau * i / SEGMENTS)
        x, y = centre.x + (edge.x - centre.x) * f, centre.y + (edge.y - centre.y) * f
        swell = 0.0025 * math.sin(14 * x + 3 * y) * math.sin(11 * y - 2 * x) * (1 - f)
        row.append(bm.verts.new((x, y, level + swell)))
    rings.append(row)
for i in range(SEGMENTS):
    bm.faces.new((middle, rings[0][i], rings[0][(i + 1) % SEGMENTS]))
for inner, outer in zip(rings, rings[1:]):
    for i in range(SEGMENTS):
        j = (i + 1) % SEGMENTS
        bm.faces.new((inner[i], outer[i], outer[j], inner[j]))
replace_mesh(water, bm, water_material(), smooth=True)

# --- The bed: a bowl under the water --------------------------------------------------------------------------
bm = bmesh.new()
bowl_middle = bm.verts.new((centre.x, centre.y, level - 0.11))
bowl = []
for k, depth in ((0.6, 0.085), (1.0, 0.03)):
    bowl.append([bm.verts.new((centre.x + (shore_point(math.tau * i / 32).x - centre.x) * k,
                               centre.y + (shore_point(math.tau * i / 32).y - centre.y) * k, level - depth))
                 for i in range(32)])
for i in range(32):
    bm.faces.new((bowl_middle, bowl[0][i], bowl[0][(i + 1) % 32]))
    bm.faces.new((bowl[0][i], bowl[1][i], bowl[1][(i + 1) % 32], bowl[0][(i + 1) % 32]))
bed = bpy.data.objects.get("Lake_Bed")
if bed is None:
    bed = new_object("Lake_Bed", bm, bed_material(radii), lake_collection, smooth=True)
else:
    replace_mesh(bed, bm, bed_material(radii), smooth=True)

# --- The waterfall --------------------------------------------------------------------------------------------
fall = bpy.data.objects.get("Waterfall")
foot = Vector((centre.x, centre.y + radii[1] * 0.7, level))
remove("Waterfall_Mist")
if fall is not None:
    corners = [fall.matrix_world @ v.co for v in fall.data.vertices]
    top_z, bottom_z = max(p.z for p in corners), min(p.z for p in corners)
    top_row = [p for p in corners if p.z > top_z - 0.02]
    bottom_row = [p for p in corners if p.z < bottom_z + 0.02]
    top_centre = sum(top_row, Vector()) / len(top_row)
    bottom_centre = sum(bottom_row, Vector()) / len(bottom_row)
    top_width = max(p.x for p in top_row) - min(p.x for p in top_row)
    bottom_width = max(p.x for p in bottom_row) - min(p.x for p in bottom_row)
    bm = bmesh.new()
    ROWS, COLUMNS = 16, 8
    grid = []
    for row in range(ROWS + 1):
        t = row / ROWS
        along = top_centre.lerp(bottom_centre, t)
        along.y = top_centre.y + (bottom_centre.y - top_centre.y) * t * t
        width = (top_width + (bottom_width - top_width) * t) / 2
        grid.append([bm.verts.new((along.x + (2 * c / COLUMNS - 1) * width,
                                   along.y + 0.008 * math.sin(9 * c / COLUMNS + 6 * t), along.z))
                     for c in range(COLUMNS + 1)])
    for row in range(ROWS):
        for c in range(COLUMNS):
            bm.faces.new((grid[row][c], grid[row + 1][c], grid[row + 1][c + 1], grid[row][c + 1]))
    replace_mesh(fall, bm, waterfall_material(), smooth=True)
    foot = Vector((bottom_centre.x, bottom_centre.y, level))
    mist = flat_material("Waterfall_Mist", "#FFFFFF", emission=0.3, alpha=0.35)
    for i in range(7):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1)
        s = rng.uniform(0.05, 0.09)
        bmesh.ops.scale(bm, vec=(s * 1.3, s, s * 0.7), verts=bm.verts)
        puff = new_object(f"Waterfall_Mist_{i + 1}", bm, mist, fall.users_collection[0], smooth=True)
        puff.location = (foot.x + rng.uniform(-0.2, 0.2), foot.y + rng.uniform(-0.05, 0.03),
                         level + rng.uniform(0.02, 0.07))

# --- Ripples where the waterfall lands, foam along the shore ----------------------------------------------------
remove("Lake_Ripple")
ripple = flat_material("Water_Ripple", "#F2FBFF", emission=0.6, alpha=0.5)
for i, radius in enumerate((0.09, 0.16, 0.24)):
    bm = bmesh.new()
    arc = []
    for k in range(25):
        angle = math.pi + 0.15 + (math.pi - 0.3) * k / 24
        for r in (radius, radius + 0.008):
            arc.append(bm.verts.new((foot.x + r * 1.3 * math.cos(angle), foot.y + r * math.sin(angle), level + 0.003)))
    for k in range(24):
        bm.faces.new((arc[2 * k], arc[2 * k + 2], arc[2 * k + 3], arc[2 * k + 1]))
    new_object(f"Lake_Ripple_{i + 1}", bm, ripple, lake_collection, smooth=False)

remove("Lake_ShoreFoam")
foam = flat_material("Shore_Foam", "#EAF8FF", emission=0.3, alpha=0.45)
bm = bmesh.new()
for i in range(SEGMENTS):
    if rng.random() < 0.08:
        continue
    a = shore_point(math.tau * i / SEGMENTS)
    b = shore_point(math.tau * (i + 1) / SEGMENTS)
    flat_centre = Vector((centre.x, centre.y, level))
    a_in = flat_centre.lerp(a, 1 - 0.035 * (0.4 + 0.6 * abs(math.sin(i * 0.7))))
    b_in = flat_centre.lerp(b, 1 - 0.035 * (0.4 + 0.6 * abs(math.sin((i + 1) * 0.7))))
    bm.faces.new([bm.verts.new((v.x, v.y, level + 0.002)) for v in (a_in, b_in, b, a)])
new_object("Lake_ShoreFoam", bm, foam, lake_collection, smooth=False)

# --- Render settings that make water look like water -----------------------------------------------------------
for setting, value in (("taa_render_samples", 64), ("use_raytracing", True)):
    try:
        setattr(scene.eevee, setting, value)
    except AttributeError:
        pass
for light in [o for o in scene.objects if o.type == "LIGHT" and o.data.type == "SUN"]:
    light.data.angle = math.radians(4)
print("Lake water applied: save the file to keep it.")
