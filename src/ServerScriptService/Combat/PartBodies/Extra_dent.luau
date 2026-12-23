--!strict
-- Extra_dent: player robot part (triangles/meshes: Full 270/2). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 270,
			Chunks = {
				{ At = 0, Triangles = 180, Centre = Vector3.new(0.0052, -0.0145, -0.0243), Size = Vector3.new(1.1062, 0.1709, 0.9896) },
				{ At = 4286, Triangles = 90, Centre = Vector3.new(-0.0043, 0.0400, -0.0567), Size = Vector3.new(1.0247, 0.0560, 0.9270) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "paint", Use = { 1 }, Centre = Vector3.new(0.0052, -0.0145, -0.0243), Size = Vector3.new(1.1062, 0.1709, 0.9896) },
				{ Joint = "Torso", Group = "fixed", Use = { 2 }, Centre = Vector3.new(-0.0043, 0.0400, -0.0567), Size = Vector3.new(1.0247, 0.0560, 0.9270) },
			},
			Data = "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",
		},
	},
}
