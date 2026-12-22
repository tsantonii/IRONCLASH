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
