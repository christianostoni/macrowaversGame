import RealityKit

/// The lake world's water: the lake model's water and waterfall come out of Blender as flat colours (Blender's water
/// nodes do not reach USD), so they get the shader graph materials of `LakeWater.usdz` (written by
/// `Assets/Blender/lake-island/make_water_material.py`). The lake: rippling water, see-through looking down into it,
/// a mirror of the painted night sky towards the horizon, the moon glinting on its ripples. The waterfall: streaks
/// and foam pouring down. Both move by themselves (the shader's clock) and need nothing every frame.
enum LakeWater {
    static let assetName = "LakeWater"
    static let lakePath = "/LakeWater/Looks/Lake"
    static let fallPath = "/LakeWater/Looks/Fall"

    /// Puts the water on the world's lake and waterfall (they keep their flat colours without the asset). Returns
    /// the lake's material and the pieces wearing it, for the ripples (`LakePlay`); nil without the asset.
    @MainActor
    static func dress(_ world: LakeWorld) async -> (lake: ShaderGraphMaterial, water: [Entity])? {
        guard let lake = try? await ShaderGraphMaterial(named: lakePath, from: assetName, in: .main),
              let fall = try? await ShaderGraphMaterial(named: fallPath, from: assetName, in: .main) else {
            print("⚠️ \(assetName).usdz not found: the lake keeps its flat water")
            return nil
        }
        var curtain = fall
        curtain.faceCulling = .none
        var water: [Entity] = []
        for (name, material) in [("Lake_Water", lake), ("Waterfall", curtain)] {
            guard let entity = world.island.findEntity(named: name) else { continue }
            LakeWorld.visit(entity) { piece in
                guard var model = piece.components[ModelComponent.self] else { return }
                model.materials = model.materials.map { _ in material }
                piece.components.set(model)
                if name == "Lake_Water" { water.append(piece) }
            }
        }
        return (lake, water)
    }
}
