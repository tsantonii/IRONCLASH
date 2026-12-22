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
