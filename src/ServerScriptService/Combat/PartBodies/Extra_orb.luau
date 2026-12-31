--!strict
-- Extra_orb: player robot part (triangles/meshes: Full 380/3). Made by tools/blender/robots/player; don't edit by hand.

return {
	Look = {
		Finish = "Painted",
		Paint = Color3.fromRGB(19, 10, 36),
		Base = Color3.fromRGB(62, 65, 74),
		Glow = Color3.fromRGB(255, 50, 44),
	},
	Anchors = {},
	Sections = {
		Full = {
			Triangles = 380,
			Chunks = {
				{ At = 0, Triangles = 168, Centre = Vector3.new(-0.0000, 0.2200, 0.0000), Size = Vector3.new(0.3400, 0.3400, 0.3400) },
				{ At = 4400, Triangles = 16, Centre = Vector3.new(0.0000, 0.0300, 0.0000), Size = Vector3.new(0.1039, 0.0800, 0.1200) },
				{ At = 4801, Triangles = 196, Centre = Vector3.new(0.0000, 0.2200, 0.0000), Size = Vector3.new(0.5123, 0.2556, 0.4824) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "paint", Use = { 1 }, Centre = Vector3.new(-0.0000, 0.2200, 0.0000), Size = Vector3.new(0.3400, 0.3400, 0.3400) },
				{ Joint = "Torso", Group = "fixed", Use = { 2 }, Centre = Vector3.new(0.0000, 0.0300, 0.0000), Size = Vector3.new(0.1039, 0.0800, 0.1200) },
				{ Joint = "Torso", Group = "glow", Use = { 3 }, Centre = Vector3.new(0.0000, 0.2200, 0.0000), Size = Vector3.new(0.5123, 0.2556, 0.4824) },
			},
			Data = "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",
		},
	},
}
