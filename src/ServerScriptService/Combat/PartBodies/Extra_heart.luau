--!strict
-- Extra_heart: player robot part (triangles/meshes: Full 224/1). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 224,
			Chunks = {
				{ At = 0, Triangles = 224, Centre = Vector3.new(-0.0664, 0.2781, 0.0050), Size = Vector3.new(0.4261, 0.4240, 0.1100) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "lit", Use = { 1 }, Centre = Vector3.new(-0.0664, 0.2781, 0.0050), Size = Vector3.new(0.4261, 0.4240, 0.1100) },
			},
			Data = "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",
		},
	},
}
