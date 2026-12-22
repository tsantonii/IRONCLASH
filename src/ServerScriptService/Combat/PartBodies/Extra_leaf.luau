--!strict
-- Extra_leaf: player robot part (triangles/meshes: Full 169/3). Made by tools/blender/robots/player; don't edit by hand.

return {
	Look = {
		Finish = "Painted",
		Paint = Color3.fromRGB(79, 154, 55),
		Base = Color3.fromRGB(125, 192, 74),
		Glow = Color3.fromRGB(255, 50, 44),
	},
	Anchors = {},
	Sections = {
		Full = {
			Triangles = 169,
			Chunks = {
				{ At = 0, Triangles = 86, Centre = Vector3.new(0.0000, 0.1046, 0.0000), Size = Vector3.new(0.3424, 0.3152, 0.3424) },
				{ At = 2198, Triangles = 48, Centre = Vector3.new(-0.0474, 0.1700, -0.0139), Size = Vector3.new(0.3602, 0.2000, 0.2724) },
				{ At = 3493, Triangles = 35, Centre = Vector3.new(0.0400, 0.2700, -0.0800), Size = Vector3.new(0.0866, 0.1000, 0.1000) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "paint", Use = { 1 }, Centre = Vector3.new(0.0000, 0.1046, 0.0000), Size = Vector3.new(0.3424, 0.3152, 0.3424) },
				{ Joint = "Torso", Group = "base", Use = { 2 }, Centre = Vector3.new(-0.0474, 0.1700, -0.0139), Size = Vector3.new(0.3602, 0.2000, 0.2724) },
				{ Joint = "Torso", Group = "lit", Use = { 3 }, Centre = Vector3.new(0.0400, 0.2700, -0.0800), Size = Vector3.new(0.0866, 0.1000, 0.1000) },
			},
			Data = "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",
		},
	},
}
