--!strict
-- Extra_ice: player robot part (triangles/meshes: Full 256/2). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 256,
			Chunks = {
				{ At = 0, Triangles = 112, Centre = Vector3.new(-0.0274, 0.0180, 0.0152), Size = Vector3.new(0.9962, 0.0040, 1.0850) },
				{ At = 2891, Triangles = 144, Centre = Vector3.new(0.0163, 0.0346, 0.0332), Size = Vector3.new(1.0037, 0.3510, 0.9975) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "fixed", Use = { 1 }, Centre = Vector3.new(-0.0274, 0.0180, 0.0152), Size = Vector3.new(0.9962, 0.0040, 1.0850) },
				{ Joint = "Torso", Group = "ice", Use = { 2 }, Centre = Vector3.new(0.0163, 0.0346, 0.0332), Size = Vector3.new(1.0037, 0.3510, 0.9975) },
			},
			Data = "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",
		},
	},
}
