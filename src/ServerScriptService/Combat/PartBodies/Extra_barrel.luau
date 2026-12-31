--!strict
-- Extra_barrel: player robot part (triangles/meshes: Full 192/2). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 192,
			Chunks = {
				{ At = 0, Triangles = 172, Centre = Vector3.new(-0.0027, 0.1625, 0.0000), Size = Vector3.new(0.2907, 0.3450, 0.3000) },
				{ At = 3974, Triangles = 20, Centre = Vector3.new(0.0000, 0.1600, 0.0000), Size = Vector3.new(0.2283, 0.2400, 0.2400) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "fixed", Use = { 1 }, Centre = Vector3.new(-0.0027, 0.1625, 0.0000), Size = Vector3.new(0.2907, 0.3450, 0.3000) },
				{ Joint = "Torso", Group = "glow", Use = { 2 }, Centre = Vector3.new(0.0000, 0.1600, 0.0000), Size = Vector3.new(0.2283, 0.2400, 0.2400) },
			},
			Data = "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",
		},
	},
}
