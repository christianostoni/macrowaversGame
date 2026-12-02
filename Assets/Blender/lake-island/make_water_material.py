"""Writes `LakeWater.usda`: two RealityKit Shader Graph materials for the lake world's water (`LakeWater` in the app).

Unlit, like the game's airbrush: each one works out its own light, so it looks the same on the device and in the
simulator, needs no texture coordinates on the mesh, and moves by itself (the shader's clock).

`Lake`: water. Three layers of ripples (big swells, ripples, fine chop: `*Scale` cells per model unit, drifting at
`*Drift` per second, `*Strength`) bend the surface's normal. Looking down into it, the water is its deep colour
(`DeepColor`) and see-through (`DeepOpacity`); towards the horizon it turns into a mirror (Fresnel, water's `Fresnel0`)
of the ride's painted night sky (`RideSky.jpg`, looked up along the reflected ray, times `SkyStrength`), opaque.
The moon glints on the ripples that face it (`MoonDirection`, `GlintSharpness`, `GlintStrength`).
Rings spread where the water is touched or a leaf moves on it: up to `RIPPLE_SLOTS` at once, each `RippleN` set by the
app every frame as (x, z: its middle in world space, m; its age, s; its strength). A ring runs out at `RippleSpeed`
(m/s), `RippleWidth` wide (m), its waves `RippleWaves` per metre (radians), and catches a little light (`RippleShine`).

`Fall`: a waterfall. Streaks of noise stretched down the fall (`StreakAcross`, `StreakDown` cells per model unit),
with finer foam over them, pour down at `PourSpeed`; pale blue (`FallColor`) where thin and see-through, white
(`FoamColor`) and opaque where foaming.

Usage (no USD library needed):
    python3 Assets/Blender/lake-island/make_water_material.py /tmp/LakeWater/LakeWater.usda
    sips -Z 2048 -s format jpeg -s formatOptions 80 Sources/Macrowavers/Resources/RideSky.jpg \
        --out /tmp/LakeWater/LakeSky.jpg
    cd /tmp/LakeWater && usdcat LakeWater.usda -o LakeWater.usdc && usdzip LakeWater.usdz LakeWater.usdc LakeSky.jpg
    cp /tmp/LakeWater/LakeWater.usdz Sources/Macrowavers/Resources/
"""
import sys

OUTPUT = sys.argv[1] if len(sys.argv) > 1 else "LakeWater.usda"
ROOT = "LakeWater"

LAKE_INPUTS = """
            float inputs:SwellScale = 5.5
            float inputs:SwellStrength = 0.22
            float3 inputs:SwellDrift = (0.05, 0.03, 0.12)
            float inputs:RippleScale = 17
            float inputs:RippleStrength = 0.14
            float3 inputs:RippleDrift = (-0.04, 0.06, 0.35)
            float inputs:ChopScale = 48
            float inputs:ChopStrength = 0.07
            float3 inputs:ChopDrift = (0.03, -0.05, 0.9)
            float3 inputs:Flat = (1, 0, 1)
            color3f inputs:DeepColor = (0.006, 0.03, 0.045)
            float inputs:DeepOpacity = 0.78
            float inputs:Fresnel0 = 0.02
            float inputs:FresnelRange = 0.98
            float inputs:SkyStrength = 1.6
            float3 inputs:MoonDirection = (0.35, 0.55, -0.76)
            float inputs:GlintSharpness = 350
            float inputs:GlintStrength = 3
            float inputs:RippleSpeed = 0.75
            float inputs:RippleWidth = 0.45
            float inputs:RippleWaves = 16
            float inputs:RippleShine = 0.1
            color3f inputs:MoonColor = (0.95, 0.92, 1)
            asset inputs:SkyImage = @LakeSky.jpg@ (
                colorSpace = "srgb_texture"
            )"""

RIPPLE_SLOTS = 4
LAKE_INPUTS += "".join(f"\n            float4 inputs:Ripple{slot} = (0, 0, 0, 0)" for slot in range(RIPPLE_SLOTS))

# (name, id, inputs, output type): an input value '<Node' connects a node, '.Input' the material's input.
LAKE_NODES = [
    ("Position", "ND_position_vector3", [("string", "space", '"object"')], "float3"),
    ("Time", "ND_time_float", [], "float"),
]
for layer in ("Swell", "Ripple", "Chop"):
    LAKE_NODES += [
        (f"{layer}Place", "ND_multiply_vector3FA", [("float3", "in1", "<Position"), ("float", "in2", f".{layer}Scale")],
         "float3"),
        (f"{layer}Shift", "ND_multiply_vector3FA", [("float3", "in1", f".{layer}Drift"), ("float", "in2", "<Time")],
         "float3"),
        (f"{layer}At", "ND_add_vector3", [("float3", "in1", f"<{layer}Place"), ("float3", "in2", f"<{layer}Shift")],
         "float3"),
        (f"{layer}Noise", "ND_noise3d_vector3", [("float3", "position", f"<{layer}At"),
                                                 ("float3", "amplitude", "(1, 1, 1)"), ("float", "pivot", "0")],
         "float3"),
        (f"{layer}Tilt", "ND_multiply_vector3FA", [("float3", "in1", f"<{layer}Noise"),
                                                   ("float", "in2", f".{layer}Strength")], "float3"),
    ]
# The rings (world space, m): around each middle, a band of waves running out; each tilts the water away from or
# towards its middle by the waves' slope.
LAKE_NODES += [
    ("WorldPosition", "ND_position_vector3", [("string", "space", '"world"')], "float3"),
    ("WorldX", "ND_extract_vector3", [("float3", "in", "<WorldPosition"), ("int", "index", "0")], "float"),
    ("WorldZ", "ND_extract_vector3", [("float3", "in", "<WorldPosition"), ("int", "index", "2")], "float"),
]
for slot in range(RIPPLE_SLOTS):
    r = f"Ring{slot}"
    LAKE_NODES += [
        (f"{r}X", "ND_extract_vector4", [("float4", "in", f".Ripple{slot}"), ("int", "index", "0")], "float"),
        (f"{r}Z", "ND_extract_vector4", [("float4", "in", f".Ripple{slot}"), ("int", "index", "1")], "float"),
        (f"{r}Age", "ND_extract_vector4", [("float4", "in", f".Ripple{slot}"), ("int", "index", "2")], "float"),
        (f"{r}Strength", "ND_extract_vector4", [("float4", "in", f".Ripple{slot}"), ("int", "index", "3")], "float"),
        (f"{r}DX", "ND_subtract_float", [("float", "in1", "<WorldX"), ("float", "in2", f"<{r}X")], "float"),
        (f"{r}DZ", "ND_subtract_float", [("float", "in1", "<WorldZ"), ("float", "in2", f"<{r}Z")], "float"),
        (f"{r}DX2", "ND_multiply_float", [("float", "in1", f"<{r}DX"), ("float", "in2", f"<{r}DX")], "float"),
        (f"{r}DZ2", "ND_multiply_float", [("float", "in1", f"<{r}DZ"), ("float", "in2", f"<{r}DZ")], "float"),
        (f"{r}D2", "ND_add_float", [("float", "in1", f"<{r}DX2"), ("float", "in2", f"<{r}DZ2")], "float"),
        (f"{r}SafeD2", "ND_max_float", [("float", "in1", f"<{r}D2"), ("float", "in2", "0.0004")], "float"),
        (f"{r}Distance", "ND_sqrt_float", [("float", "in", f"<{r}SafeD2")], "float"),
        (f"{r}Front", "ND_multiply_float", [("float", "in1", f"<{r}Age"), ("float", "in2", ".RippleSpeed")], "float"),
        (f"{r}Behind", "ND_subtract_float", [("float", "in1", f"<{r}Distance"), ("float", "in2", f"<{r}Front")],
         "float"),
        (f"{r}Band", "ND_divide_float", [("float", "in1", f"<{r}Behind"), ("float", "in2", ".RippleWidth")], "float"),
        (f"{r}Band2", "ND_multiply_float", [("float", "in1", f"<{r}Band"), ("float", "in2", f"<{r}Band")], "float"),
        (f"{r}NegBand2", "ND_multiply_float", [("float", "in1", f"<{r}Band2"), ("float", "in2", "-1")], "float"),
        (f"{r}Envelope", "ND_exp_float", [("float", "in", f"<{r}NegBand2")], "float"),
        (f"{r}Height", "ND_multiply_float", [("float", "in1", f"<{r}Envelope"), ("float", "in2", f"<{r}Strength")],
         "float"),
        (f"{r}Phase", "ND_multiply_float", [("float", "in1", f"<{r}Behind"), ("float", "in2", ".RippleWaves")],
         "float"),
        (f"{r}Wave", "ND_cos_float", [("float", "in", f"<{r}Phase")], "float"),
        (f"{r}Slope", "ND_multiply_float", [("float", "in1", f"<{r}Wave"), ("float", "in2", f"<{r}Height")], "float"),
        (f"{r}PerMetre", "ND_divide_float", [("float", "in1", f"<{r}Slope"), ("float", "in2", f"<{r}Distance")],
         "float"),
        (f"{r}TiltX", "ND_multiply_float", [("float", "in1", f"<{r}DX"), ("float", "in2", f"<{r}PerMetre")], "float"),
        (f"{r}TiltZ", "ND_multiply_float", [("float", "in1", f"<{r}DZ"), ("float", "in2", f"<{r}PerMetre")], "float"),
        (f"{r}Light", "ND_absval_float", [("float", "in", f"<{r}Slope")], "float"),
    ]
for part in ("TiltX", "TiltZ", "Light"):
    previous = f"<Ring0{part}"
    for slot in range(1, RIPPLE_SLOTS):
        LAKE_NODES.append((f"Rings{part}{slot}", "ND_add_float",
                           [("float", "in1", previous), ("float", "in2", f"<Ring{slot}{part}")], "float"))
        previous = f"<Rings{part}{slot}"
    LAKE_NODES.append((f"Rings{part}", "ND_add_float", [("float", "in1", previous), ("float", "in2", "0")], "float"))
LAKE_NODES += [
    ("RingTilt", "ND_combine3_vector3", [("float", "in1", "<RingsTiltX"), ("float", "in2", "0"),
                                         ("float", "in3", "<RingsTiltZ")], "float3"),
    ("RingShine", "ND_multiply_float", [("float", "in1", "<RingsLight"), ("float", "in2", ".RippleShine")], "float"),
    ("RingGlow", "ND_multiply_color3FA", [("color3f", "in1", ".MoonColor"), ("float", "in2", "<RingShine")],
     "color3f"),
]
LAKE_NODES += [
    ("Tilts", "ND_add_vector3", [("float3", "in1", "<SwellTilt"), ("float3", "in2", "<RippleTilt")], "float3"),
    ("NoiseTilts", "ND_add_vector3", [("float3", "in1", "<Tilts"), ("float3", "in2", "<ChopTilt")], "float3"),
    ("AllTilts", "ND_add_vector3", [("float3", "in1", "<NoiseTilts"), ("float3", "in2", "<RingTilt")], "float3"),
    # Only sideways: the water stays level, its ripples tilt it.
    ("LevelTilt", "ND_multiply_vector3", [("float3", "in1", "<AllTilts"), ("float3", "in2", ".Flat")], "float3"),
    ("SurfaceNormal", "ND_normal_vector3", [("string", "space", '"world"')], "float3"),
    ("Bent", "ND_add_vector3", [("float3", "in1", "<SurfaceNormal"), ("float3", "in2", "<LevelTilt")], "float3"),
    ("Normal", "ND_normalize_vector3", [("float3", "in", "<Bent")], "float3"),
    # Whichever way the view direction points, the ray from the eye onto the water, and its reflection.
    ("View", "ND_realitykit_viewdirection_vector3", [("string", "space", '"world"')], "float3"),
    ("Facing", "ND_dotproduct_vector3", [("float3", "in1", "<View"), ("float3", "in2", "<Normal")], "float"),
    ("FacingSign", "ND_sign_float", [("float", "in", "<Facing")], "float"),
    ("IntoWater", "ND_multiply_float", [("float", "in1", "<FacingSign"), ("float", "in2", "-1")], "float"),
    ("Ray", "ND_multiply_vector3FA", [("float3", "in1", "<View"), ("float", "in2", "<IntoWater")], "float3"),
    ("Cosine", "ND_absval_float", [("float", "in", "<Facing")], "float"),
    ("TwiceCosine", "ND_multiply_float", [("float", "in1", "<Cosine"), ("float", "in2", "2")], "float"),
    ("Push", "ND_multiply_vector3FA", [("float3", "in1", "<Normal"), ("float", "in2", "<TwiceCosine")], "float3"),
    ("Reflected", "ND_add_vector3", [("float3", "in1", "<Ray"), ("float3", "in2", "<Push")], "float3"),
    # Fresnel (Schlick): the mirror grows towards the horizon.
    ("Grazing", "ND_subtract_float", [("float", "in1", "1"), ("float", "in2", "<Cosine")], "float"),
    ("GrazingPower", "ND_power_float", [("float", "in1", "<Grazing"), ("float", "in2", "5")], "float"),
    ("FresnelPart", "ND_multiply_float", [("float", "in1", "<GrazingPower"), ("float", "in2", ".FresnelRange")],
     "float"),
    ("Fresnel", "ND_add_float", [("float", "in1", "<FresnelPart"), ("float", "in2", ".Fresnel0")], "float"),
    # The painted sky along the reflected ray (an equirectangular picture).
    ("RayX", "ND_extract_vector3", [("float3", "in", "<Reflected"), ("int", "index", "0")], "float"),
    ("RayY", "ND_extract_vector3", [("float3", "in", "<Reflected"), ("int", "index", "1")], "float"),
    ("RayZ", "ND_extract_vector3", [("float3", "in", "<Reflected"), ("int", "index", "2")], "float"),
    ("RayBack", "ND_multiply_float", [("float", "in1", "<RayZ"), ("float", "in2", "-1")], "float"),
    ("Heading", "ND_atan2_float", [("float", "iny", "<RayX"), ("float", "inx", "<RayBack")], "float"),
    ("HeadingTurns", "ND_multiply_float", [("float", "in1", "<Heading"), ("float", "in2", "0.15915494")], "float"),
    ("SkyU", "ND_add_float", [("float", "in1", "<HeadingTurns"), ("float", "in2", "0.5")], "float"),
    ("RayUp", "ND_clamp_float", [("float", "in", "<RayY"), ("float", "low", "-1"), ("float", "high", "1")], "float"),
    ("Elevation", "ND_asin_float", [("float", "in", "<RayUp")], "float"),
    ("ElevationHalfTurns", "ND_multiply_float", [("float", "in1", "<Elevation"), ("float", "in2", "0.31830989")],
     "float"),
    ("SkyV", "ND_add_float", [("float", "in1", "<ElevationHalfTurns"), ("float", "in2", "0.5")], "float"),
    ("SkyUV", "ND_combine2_vector2", [("float", "in1", "<SkyU"), ("float", "in2", "<SkyV")], "float2"),
    ("SkyPicture", "ND_image_color3", [("asset", "file", ".SkyImage"), ("float2", "texcoord", "<SkyUV"),
                                       ("string", "uaddressmode", '"periodic"'), ("string", "vaddressmode", '"clamp"'),
                                       ("string", "filtertype", '"linear"')], "color3f"),
    ("Sky", "ND_multiply_color3FA", [("color3f", "in1", "<SkyPicture"), ("float", "in2", ".SkyStrength")], "color3f"),
    ("Water", "ND_mix_color3", [("color3f", "fg", "<Sky"), ("color3f", "bg", ".DeepColor"),
                                ("float", "mix", "<Fresnel")], "color3f"),
    # The moon's glints on the ripples facing it.
    ("Moon", "ND_normalize_vector3", [("float3", "in", ".MoonDirection")], "float3"),
    ("TowardsMoon", "ND_dotproduct_vector3", [("float3", "in1", "<Reflected"), ("float3", "in2", "<Moon")], "float"),
    ("MoonSide", "ND_max_float", [("float", "in1", "<TowardsMoon"), ("float", "in2", "0")], "float"),
    ("Glint", "ND_power_float", [("float", "in1", "<MoonSide"), ("float", "in2", ".GlintSharpness")], "float"),
    ("GlintLight", "ND_multiply_float", [("float", "in1", "<Glint"), ("float", "in2", ".GlintStrength")], "float"),
    ("Glints", "ND_multiply_color3FA", [("color3f", "in1", ".MoonColor"), ("float", "in2", "<GlintLight")],
     "color3f"),
    ("Lit", "ND_add_color3", [("color3f", "in1", "<Water"), ("color3f", "in2", "<Glints")], "color3f"),
    ("Colour", "ND_add_color3", [("color3f", "in1", "<Lit"), ("color3f", "in2", "<RingGlow")], "color3f"),
    ("Opacity", "ND_mix_float", [("float", "fg", "1"), ("float", "bg", ".DeepOpacity"), ("float", "mix", "<Fresnel")],
     "float"),
    ("UnlitSurface", "ND_realitykit_unlit_surfaceshader",
     [("color3f", "color", "<Colour"), ("float", "opacity", "<Opacity"),
      ("bool", "applyPostProcessToneMap", "0"), ("bool", "hasPremultipliedAlpha", "0")], "token"),
]

FALL_INPUTS = """
            float3 inputs:StreakScale = (60, 60, 4)
            float3 inputs:FoamScale = (150, 150, 14)
            float inputs:PourSpeed = 0.9
            float inputs:FoamSpeed = 1.8
            color3f inputs:FallColor = (0.32, 0.55, 0.7)
            color3f inputs:FoamColor = (0.92, 0.97, 1)
            float inputs:ThinOpacity = 0.35
            float inputs:FoamOpacity = 0.95"""

FALL_NODES = [
    ("Position", "ND_position_vector3", [("string", "space", '"object"')], "float3"),
    ("Time", "ND_time_float", [], "float"),
    ("Up", "ND_constant_vector3", [("float3", "value", "(0, 0, 1)")], "float3"),
    ("Pour", "ND_multiply_float", [("float", "in1", "<Time"), ("float", "in2", ".PourSpeed")], "float"),
    ("PourShift", "ND_multiply_vector3FA", [("float3", "in1", "<Up"), ("float", "in2", "<Pour")], "float3"),
    ("StreakPlace", "ND_multiply_vector3", [("float3", "in1", "<Position"), ("float3", "in2", ".StreakScale")],
     "float3"),
    ("StreakAt", "ND_add_vector3", [("float3", "in1", "<StreakPlace"), ("float3", "in2", "<PourShift")], "float3"),
    ("StreakNoise", "ND_noise3d_float", [("float3", "position", "<StreakAt"), ("float", "amplitude", "0.5"),
                                         ("float", "pivot", "0.5")], "float"),
    ("FoamRush", "ND_multiply_float", [("float", "in1", "<Time"), ("float", "in2", ".FoamSpeed")], "float"),
    ("FoamShift", "ND_multiply_vector3FA", [("float3", "in1", "<Up"), ("float", "in2", "<FoamRush")], "float3"),
    ("FoamPlace", "ND_multiply_vector3", [("float3", "in1", "<Position"), ("float3", "in2", ".FoamScale")], "float3"),
    ("FoamAt", "ND_add_vector3", [("float3", "in1", "<FoamPlace"), ("float3", "in2", "<FoamShift")], "float3"),
    ("FoamNoise", "ND_noise3d_float", [("float3", "position", "<FoamAt"), ("float", "amplitude", "0.5"),
                                       ("float", "pivot", "0.5")], "float"),
    ("Streaks", "ND_mix_float", [("float", "fg", "<FoamNoise"), ("float", "bg", "<StreakNoise"),
                                 ("float", "mix", "0.35")], "float"),
    ("Foam", "ND_smoothstep_float", [("float", "in", "<Streaks"), ("float", "low", "0.3"), ("float", "high", "0.8")],
     "float"),
    ("Colour", "ND_mix_color3", [("color3f", "fg", ".FoamColor"), ("color3f", "bg", ".FallColor"),
                                 ("float", "mix", "<Foam")], "color3f"),
    ("Opacity", "ND_mix_float", [("float", "fg", ".FoamOpacity"), ("float", "bg", ".ThinOpacity"),
                                 ("float", "mix", "<Foam")], "float"),
    ("UnlitSurface", "ND_realitykit_unlit_surfaceshader",
     [("color3f", "color", "<Colour"), ("float", "opacity", "<Opacity"),
      ("bool", "applyPostProcessToneMap", "0"), ("bool", "hasPremultipliedAlpha", "0")], "token"),
]


def material(name, inputs, nodes):
    path = f"/{ROOT}/Looks/{name}"

    def node(node_name, node_id, node_inputs, output):
        lines = [f'            def Shader "{node_name}"', "            {",
                 f'                uniform token info:id = "{node_id}"']
        for kind, key, value in node_inputs:
            if value.startswith("<"):
                lines.append(f"                {kind} inputs:{key}.connect = <{path}/{value[1:]}.outputs:out>")
            elif value.startswith("."):
                lines.append(f"                {kind} inputs:{key}.connect = <{path}.inputs:{value[1:]}>")
            else:
                lines.append(f"                {kind} inputs:{key} = {value}")
        lines += [f"                {output} outputs:out", "            }"]
        return "\n".join(lines)

    body = "\n\n".join(node(*n) for n in nodes)
    return f'''        def Material "{name}"
        {{{inputs}
            token outputs:mtlx:surface.connect = <{path}/UnlitSurface.outputs:out>
            token outputs:realitykit:vertex

{body}
        }}'''


usda = f'''#usda 1.0
(
    defaultPrim = "{ROOT}"
    metersPerUnit = 1
    upAxis = "Y"
)

def Xform "{ROOT}"
{{
    def Scope "Looks"
    {{
{material("Lake", LAKE_INPUTS, LAKE_NODES)}

{material("Fall", FALL_INPUTS, FALL_NODES)}
    }}
}}
'''
with open(OUTPUT, "w") as file:
    file.write(usda)
print(f"wrote {OUTPUT}")
