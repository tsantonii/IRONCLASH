--!strict
-- Extra_dentround: player robot part (triangles/meshes: Full 274/2). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 274,
			Chunks = {
				{ At = 0, Triangles = 180, Centre = Vector3.new(0.0052, -0.1237, -0.0243), Size = Vector3.new(1.1062, 0.3199, 0.9896) },
				{ At = 4289, Triangles = 94, Centre = Vector3.new(-0.0043, -0.0526, -0.0567), Size = Vector3.new(1.0247, 0.1869, 0.9270) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "paint", Use = { 1 }, Centre = Vector3.new(0.0052, -0.1237, -0.0243), Size = Vector3.new(1.1062, 0.3199, 0.9896) },
				{ Joint = "Torso", Group = "fixed", Use = { 2 }, Centre = Vector3.new(-0.0043, -0.0526, -0.0567), Size = Vector3.new(1.0247, 0.1869, 0.9270) },
			},
			Data = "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",
		},
	},
}
