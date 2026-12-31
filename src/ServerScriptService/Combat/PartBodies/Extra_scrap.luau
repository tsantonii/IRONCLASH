--!strict
-- Extra_scrap: player robot part (triangles/meshes: Full 28/1). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 28,
			Chunks = {
				{ At = 0, Triangles = 28, Centre = Vector3.new(0.0000, 0.0250, 0.0000), Size = Vector3.new(0.4000, 0.1500, 0.3800) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "paint", Use = { 1 }, Centre = Vector3.new(0.0000, 0.0250, 0.0000), Size = Vector3.new(0.4000, 0.1500, 0.3800) },
			},
			Data = "KLUv/WDPAf0JAKYQOyxwrcYAto7krLZOuH0zkwmVqgAo2LYBL5aKwOv/l/7DlUDeQ/h6g1A2kUTKFC8AMwAwAIpfDamH1NqE3vtRnRlyyTUaoXdqb4SiqJo1cyep47/kT62pYRNqaD/0vuGCE74FmHswL7xSumVIW0CYZWSVolyScGVfZekdPnEZiaGJGFfKYSunRxwudVZv9bAq7uTkMDXWVcbUf3u/9/Y87/s+EARFURzHMQzD8zxRFO10OhwOZ7PZmKZJkmT1bvEPdwx9ZvBLOF/qNl8f2/+X/XYNuL8w6oDfAD52KssPHGvPsuftmnbLXr/KmMJWLKhRdIgFmda/G6DcpsUBYS0ZEKXF5W/9uwFepLTeEvl1JGP7VjZtHb9F3FhtMMcnBIJR5K5Z1pU20KYkxHCiacGf97rpXZoxtyqYBM852z8=",
		},
	},
}
