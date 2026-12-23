--!strict
-- Extra_dent: player robot part (triangles/meshes: Full 278/2). Made by tools/blender/robots/player; don't edit by hand.

return {
	Look = {
		Finish = "Painted",
		Paint = Color3.fromRGB(180, 180, 185),
		Base = Color3.fromRGB(101, 101, 108),
		Glow = Color3.fromRGB(255, 50, 44),
	},
	Anchors = {},
	Sections = {
		Full = {
			Triangles = 278,
			Chunks = {
				{ At = 0, Triangles = 180, Centre = Vector3.new(0.0031, -0.0330, -0.0205), Size = Vector3.new(1.1003, 0.1340, 0.9914) },
				{ At = 4247, Triangles = 98, Centre = Vector3.new(-0.0054, 0.0280, -0.0469), Size = Vector3.new(1.0446, 0.0320, 0.9675) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "paint", Use = { 1 }, Centre = Vector3.new(0.0031, -0.0330, -0.0205), Size = Vector3.new(1.1003, 0.1340, 0.9914) },
				{ Joint = "Torso", Group = "fixed", Use = { 2 }, Centre = Vector3.new(-0.0054, 0.0280, -0.0469), Size = Vector3.new(1.0446, 0.0320, 0.9675) },
			},
			Data = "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",
		},
	},
}
