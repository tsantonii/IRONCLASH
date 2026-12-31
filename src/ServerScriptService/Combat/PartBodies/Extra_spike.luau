--!strict
-- Extra_spike: player robot part (triangles/meshes: Full 46/2). Made by tools/blender/robots/player; don't edit by hand.

return {
	Look = {
		Finish = "Painted",
		Paint = Color3.fromRGB(228, 41, 38),
		Base = Color3.fromRGB(62, 65, 74),
		Glow = Color3.fromRGB(255, 50, 44),
	},
	Anchors = {},
	Sections = {
		Full = {
			Triangles = 46,
			Chunks = {
				{ At = 0, Triangles = 26, Centre = Vector3.new(-0.0312, 0.2637, 0.0270), Size = Vector3.new(0.2526, 0.5331, 0.1805) },
				{ At = 689, Triangles = 20, Centre = Vector3.new(0.0000, 0.0200, 0.0000), Size = Vector3.new(0.2252, 0.0700, 0.2600) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "paint", Use = { 1 }, Centre = Vector3.new(-0.0312, 0.2637, 0.0270), Size = Vector3.new(0.2526, 0.5331, 0.1805) },
				{ Joint = "Torso", Group = "fixed", Use = { 2 }, Centre = Vector3.new(0.0000, 0.0200, 0.0000), Size = Vector3.new(0.2252, 0.0700, 0.2600) },
			},
			Data = "KLUv/WCQA80OALbVTSxAWWPjNpG5NF8hMOqA9Fw+w+lmBs7LS7vE8GmzgBc1eNQkih7CtLFsy7ZlCkQASQA9AMTXA9uuii0vRv29OZrKqJjyZpUQf15ZoPXeprgdq7fVpp7e/AqnnahlN/MrH59u1AmXdjR3pJAdZ+iOn5gMPeOIt08EsVitVoPBYKFQKJfLgUAgkUgUDAZHo9FwOAQCgZWFYympXJPcDeAls1eJEivtRMluYM5165Usr9IW1d/TpApKzwZMfEbeI71ION/xm2Df7oCb16ts3nnV18/5GSDIv+DsAy+8Rdz94YN8gd6q+ucDvlqtXq/X5XJhsVgul4tGo81ms0wmEwvruh6g/6zX7/WCrNnrwfo2nxC4VhgMCtdduO5jsWgoFNcdc8g59x3iu/HXYW7UGv5hWP/Nb9Y73vEDW6gxbYRhQWE5pUpjYIod1XRSArNAISKgAgkzp9z1e3GzzGcRAUqpNF0cnNJNM7TyWutBX3t+Hb1Mefd3FTXP5tU0ZXcgYIELOmCQqETEH0Ou7pw1xNclvI368sXjDiS+7DpqXKqF/78dCChKvQZXz8c0SFEOxfbPUQy/LM+CN7A/aIDnuWZmQ15Qrwu36f1sv0pkXKHp0Pd/IonHX1Y1",
		},
	},
}
