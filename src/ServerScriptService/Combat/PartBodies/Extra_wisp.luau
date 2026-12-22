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
