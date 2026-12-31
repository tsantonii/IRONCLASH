--!strict
-- Extra_coil: player robot part (triangles/meshes: Full 306/2). Made by tools/blender/robots/player; don't edit by hand.

return {
	Look = {
		Finish = "Painted",
		Paint = Color3.fromRGB(240, 48, 53),
		Base = Color3.fromRGB(62, 65, 74),
		Glow = Color3.fromRGB(255, 50, 44),
	},
	Anchors = {},
	Sections = {
		Full = {
			Triangles = 306,
			Chunks = {
				{ At = 0, Triangles = 78, Centre = Vector3.new(0.0000, 0.2475, 0.0000), Size = Vector3.new(0.1427, 0.5150, 0.1427) },
				{ At = 1901, Triangles = 228, Centre = Vector3.new(0.0000, 0.1900, 0.0000), Size = Vector3.new(0.2283, 0.2700, 0.2400) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "fixed", Use = { 1 }, Centre = Vector3.new(0.0000, 0.2475, 0.0000), Size = Vector3.new(0.1427, 0.5150, 0.1427) },
				{ Joint = "Torso", Group = "glow", Use = { 2 }, Centre = Vector3.new(0.0000, 0.1900, 0.0000), Size = Vector3.new(0.2283, 0.2700, 0.2400) },
			},
			Data = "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",
		},
	},
}
