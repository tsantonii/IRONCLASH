--!strict
-- Extra_wisp: player robot part (triangles/meshes: Full 284/1). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 284,
			Chunks = {
				{ At = 0, Triangles = 284, Centre = Vector3.new(-0.0387, 0.3091, 0.0000), Size = Vector3.new(0.2813, 0.6081, 0.2145) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "glow", Use = { 1 }, Centre = Vector3.new(-0.0387, 0.3091, 0.0000), Size = Vector3.new(0.2813, 0.6081, 0.2145) },
			},
			Data = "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",
		},
	},
}
