--!strict
-- Extra_lava: player robot part (triangles/meshes: Full 77/2). Made by tools/blender/robots/player; don't edit by hand.

return {
	Look = {
		Finish = "Painted",
		Paint = Color3.fromRGB(58, 41, 38),
		Base = Color3.fromRGB(62, 65, 74),
		Glow = Color3.fromRGB(255, 50, 44),
	},
	Anchors = {},
	Sections = {
		Full = {
			Triangles = 77,
			Chunks = {
				{ At = 0, Triangles = 35, Centre = Vector3.new(0.0000, 0.0300, 0.0000), Size = Vector3.new(0.3239, 0.2380, 0.3400) },
				{ At = 899, Triangles = 42, Centre = Vector3.new(-0.0195, 0.1602, -0.0250), Size = Vector3.new(0.2161, 0.1994, 0.1901) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "paint", Use = { 1 }, Centre = Vector3.new(0.0000, 0.0300, 0.0000), Size = Vector3.new(0.3239, 0.2380, 0.3400) },
				{ Joint = "Torso", Group = "glow", Use = { 2 }, Centre = Vector3.new(-0.0195, 0.1602, -0.0250), Size = Vector3.new(0.2161, 0.1994, 0.1901) },
			},
			Data = "KLUv/WCTBqUYAMZkfTswkxoDg+wVwK1qHpppEeRcBJgzg3uPLc/qmYV9WGJONg5Dnp6bobu37PGOhT3QgD4z/mbkm0gppZQyBW4AZQB0AKVTQqkTMQd6txjdJXGTBDd6F0dCoxckYiHQ86ngVLCSKkHWMz5I1CqY7KaU0Ei7CPSKnrtS3Egjje9EzYG0zkKTwJ9gslOCzJ6u6Or2UM7/9nB7KP/Tld7QG3/df23S1T3RG/fknvx5f+HeFW4Q937m13P5onvR7e1NCPT5/s7fO/2AwXzBB14/Or13/GpfAV4fMH9t/T2up3Oeo8e3F9XXW0p/P1//lpaWcRxlZGRSqZSLi4vL5aqpqXl5eVGpVLFYLCcn5+bmxsbGhsVidRb4BAsQc0fr4IW5Q9LQkQfHLkpZmisbkxz2owLllMxiY9kk7wuSZ3LGpTXDalgN7DFDZgjt0BR7VgJpitosgWwlHbqoTf1VjNokFW4qpK02hy72TH92RdpsHnmTtj1RMfaMVNgjk2RPXJE92xNv+Lzp37nR6N6tAfki0Gp/ap+5/B/TT2t/8Et/gs8BO58PcExvv/dGnYGHrBA5ynOQQpFwUB/CQYEc1u6LCAA9GubW51CCBGSIWy8HmO8/oMgWHub11sf6AWtkqFsvVveK6b6YEvShoQ316QSAtBzeSOAvii7JAYCdqKExlbMkZdTIdFAGISyqAyKZBoYTKJKRkWiCBGkKUo8MuwF2qrvx4ikQ/se+TRQ5Eqpdq7D1FbrQMn62xyXKgYEi8Xo4kfBg6Pv1IOXOh2Fkclczfy3Yti8edmV/bc5wKbvEXpwhiBNcNl/MwePAmUGr1a5xm2H3OyKX41Rm5VGmWDqEb+xb958xKkWNkjJl/Ng8/dn5ntpSS+rRJ7KLw5CVQZ6rjXi7jWeWnUfq0HXHu/AGltzH1IPo7WnLn+poJQRltfOE5ZXpnUFJX9mx2e5oJX5luD5BhvhdzId7yUxa6+u28nFfWS4Rare/US4xMo014L8PFzDhDEHP1IkhVCborVesWRcufSfgsNWZIl9h0TBw6Un5P7hT",
		},
	},
}
