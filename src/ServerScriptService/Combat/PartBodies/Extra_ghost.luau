--!strict
-- Extra_ghost: player robot part (triangles/meshes: Full 48/1). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 48,
			Chunks = {
				{ At = 0, Triangles = 48, Centre = Vector3.new(-0.0150, 0.1500, 0.0000), Size = Vector3.new(0.5300, 0.2950, 0.1200) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "lit", Use = { 1 }, Centre = Vector3.new(-0.0150, 0.1500, 0.0000), Size = Vector3.new(0.5300, 0.2950, 0.1200) },
			},
			Data = "KLUv/WC7A6UMACaRPi1grw4LQdWbmL4qe/WGXmRskkB3f1uCIDRJkoShAXubuOta5jg7jxFHIkK2llIuADUANgCP/w4ySfbs2bPjx5917ngye/ZX6NXCj/8ValPZ2TRH8ONn0xtmz37DDnvRtxEBDZVFPC+iqUQ+ifzR+KLxUaePs+lKj5eivpXqU9NvVUEXC2RXkKWCaEnRZINAZGfH/6rgxwGP1RKenEb6eawo5E2QP8nfaLqWBb9lsFagWXonSSEyvfLjZUTUHFtzfIyIliM7Cc3OQ6WEpE19+xq6EBB0E9o5Tuu6TmiHAgbgcObbtmka1o5l2nYd476t+dZcY4xh7d5ZtydWqOFsq7T2o7IccNjQRgdSKikqoEighvJQWFj+Z3lZaWTyXLPTkVy5yprsw5PyH+9xtKXiha0s4LOl1oXWF80B9cSmbZw37GcF/VQFeBrryNJS+Up++SUxVx+RMrzF60Xnp+tCSZOg2h6Tj0/Lbv/zm6sOMb9MuF1pOj+NC9t9+6CfT6tq+3k4IxWB/RVZaKcLU7GQ1AYV",
		},
	},
}
