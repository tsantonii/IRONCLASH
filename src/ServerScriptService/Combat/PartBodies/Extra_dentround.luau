--!strict
-- Extra_dentround: player robot part (triangles/meshes: Full 288/2). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 288,
			Chunks = {
				{ At = 0, Triangles = 180, Centre = Vector3.new(0.0031, -0.1371, -0.0205), Size = Vector3.new(1.1003, 0.2823, 0.9914) },
				{ At = 4295, Triangles = 108, Centre = Vector3.new(-0.0054, -0.0860, -0.0469), Size = Vector3.new(1.0446, 0.1394, 0.9675) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "paint", Use = { 1 }, Centre = Vector3.new(0.0031, -0.1371, -0.0205), Size = Vector3.new(1.1003, 0.2823, 0.9914) },
				{ Joint = "Torso", Group = "fixed", Use = { 2 }, Centre = Vector3.new(-0.0054, -0.0860, -0.0469), Size = Vector3.new(1.0446, 0.1394, 0.9675) },
			},
			Data = "KLUv/WCWG5VcAEqV4CFNMJrtHDJJKa0Iq8Wftr/2P1Fm0RuWWp0ijr3NYvxTaOLULjBuQNSQY+AjxW7MFw5mBYUjjqpUeV9T+fX2cHoWJmM89e+o3b1lSimllFIDAhUC+gFbDKifyHtdkwJ8IHWEvvSH/Cf6AuqNX0Cvsfp+Sy+uyX/sRpvFz+rFi4S6Y4L1gY6EnSjiLe4EnYiX4GHHgQ/Ac13pZmUQ+tFmkX10BdZkTqEfrTuc9qJaxMZ+/FKWqR+l683Rj36PisI+nl2/hwNRNS3rTd+I9INOgxqGOsCl1uS5w75xg0A12DKyURqErqKfVAp0FHsT2TJuGefSP7mHn2UT9BCOAG5i48DzhWHr4DWsyc3CjahRem4fSadkLHYFaA+WaTedN2CgHcP59tewk1mU2tBI51u64y38H/QFjkR1Ol220Zo0c/INfjlxMBeao0ewD/uIL4aBPG6M78BIW4N9lJVsKrRwI3UNWQaOaprbxr/025rkFuygOoP75ChSIC2WdWcHlikfmUQYCU4zm36UusQ38H14H/4GzbJHzhkoDycQ5wuaQuZKl6A1/pC06hzTOrXpdPpmag2T51pxQ6lYkz642sAX+Gs+gDkwj6uMHuLjvJOe4nxTY3CsU8xfDvad1B89iU+Cz321TPaoR2CZzp++An4B59hSsFNKAIfRCWAjdJrmkfbYLfwIK6ZxuA/oDP3rVGwOuKivJxE4gC7ERaKhU2uy92D95foLKBDfSb82iEp1IfMNdWFvsO4wkdgsmDlMHizTquNjMl4N8EEyz8ThTbBMZpG/dsvaWBasjtrmjPHuZa13Zcc3gGDw8tzIOzlbHx2enC0AP9hnJwgoC1kLA+cY+V4aa2/MzXnva/m1/dryWt21u2t51/auZbm25VrftS7Xvlz7AyB4gRbGCiATMwOkCdbI2Mzc0ODUvLDJudHB2XnBk9Oj47Pzw4N7MAA+OcgCAV1sfyyMrLHV+9pspaSkoqKiggQJ8uPHj6enJyBAgAgRIgQKCkpLS4uKigoNDQ0JEiRVVVVdXV1eXl5lZWVIJDIsLIyMjOzs7Kytrc3NzY2NjU1NTe3r6wsMDGxsbMwuWfU4px79upSqS/dc0v64/ZGfR1163P2jzi7xvKT5Uu5LmS/dvfT58dxHb49y+TiHKlE5jVXgjrQ4j3NJY3LuaKsY/xSlbMW4nxDXOGNfO2KxosSTU/KZSi/f6LIe6WglGHxk4RVtyqOOxdhriC4txv2CeFuMl8V49oxXZohTdkpVrBIcV6LSNtwiOUyLI2pyJsRmRVAckxhuWBh1LIz8FUJW0ITlFUTlmjDmjIjmTYgThahHC3vkhDxXhoZ0QkQ/Gj1AoaAboxqYIY7MEFDNMKhT9IJnqOoMdzGIekBGaZFQymPExc5wjkhIDmcIB2PoDShkuxlyYoVOeMK0liGyO2QFyp0Y62RKuEeWVqbQpX1xKE/sKV7ljBQ6HTMdjSi6oq48BnsSTx/i7CJNRhranaWNHkt/3M0ddSYNbgYjMHQPftDJ+9PfQm10ETqWL9tFupaHsnnoXB5uB+FQf4Dtw6/+zp7hZqkTvWopXEz/+M1lokPYPjc+dFd9gyOAa+i9L+BmeQjXMo9cB09iEvEMOJgpwyngPFAeOwqfYQq3OpnYchyGP6fjeI8Uhe2D//BV0CsnkvrsHxwNTWHHwNXSIJsm15hK/mYWk8lr/E0VfJl7pFJMl6wjhTN1+ShN+jTbwKtAZeQJrpkplyXgZWhNLsIwponDsNN5sRkvO6XgAE4afA+WcR7xRTjolPNGDMWp5XHgrVOKhwDvgCbgdeAr0ip8WX5KafxZ3igRH4WTafdYGYRUiI9Lo+g+NP28HXSqqQVbDQVLazoC6RdqZM9IZaBaeQfahA6zWtqCxthNqRapEe6CBpH+rMUJlRq1GMoDbeMapED0T2cArdo/tg7d0gPwH5SI2boV+tN7/GfNoa+5hqWiq6DbVgu4DNyImrOVNpA2on32battJDfRTLbbNiE3QYfoHPweqA47KVUApcGN/wT0Rt9SrdYnnchuUk/YMxttRbkLW8nd0dedtJ/4U9oCh8tpSmUjNwQpjb6Az6FVVgSj9dF7zppjXJZ7lz33slvONc4uLj0YGB7v17tOx3v57X4uML3sy79er+TxeLyO7e6Wu/Rt7uNluWvh7XgvLD7+4ru4LAPWhYd9LjwfzMUu9vp+Lzq8WXq8Hq/cJdeVu9wXl2XX8Za98bV8X52xxjlbjXHOu2+Mb7+8amoK6PNNRUFJQUFRRUUVmZKSghKihXVlVYTqqgiVFRXVr+fTurLKsrKyopqqopqikorKsqr6+XxYVlVYVUXGvr7GwL7IwsDCvr60sLCyrq62srDAvJBfSKRXV5IkXEi+kEm6uLi8urqQSbi2srKyrqzWiB5taD45knsylEMT+rTh3BoxuUa8skaUi1KcYyvKsRXnrhBx5IY7c8OdLoY5yeHOFeFOcqhjhXjTBfEmSbwJEoE1w6CNUKZmCLQRBm2GwBiiTAwxCCQGY4oxwCIQWIzZEdd0w7RyiNY7UtsN03ZCNN7wCSdC6cS1Xlwri2xlcU1XZItLojIFKS4OCY4liYsZJPUF6Tcl6cpPCv6QqnhtDqnYb/OotvhuSqC+MIf+7ysxfz7NPzNlPo/qQ0fgY1+IE+dK+WpoEzf7ZCcQHlLLEwkzoWZgpgp5nr9/5zvQX4+/jy9y6vgzvJDT6CP5D0ywz4DJwY/yyzwUFPljMAf4Pn6brwKd+j34LBSCz+XTdAk1qzZMJfqqOmAy6aiKgfn7lb/k97jcR/sxXFV3P6fvfpImv4vbBYf5cdxMw6k4WMhb1BJwEXyrObjZfpE24VfoyPTL7+hTpGSeqZMl0Y8+zclEj+A/oVAdx885A4JIqKLLBRUUFBUUlZG0GGLilkcZhMU68muYAAsYKTIBSSASSBBFJSUlBQUpdJnnZEEcu3hfgUouPvuNu/sL5eWrr5fDgks3eTGn1XePwLGR2IurTIutwRz5fFmLkVSiyReX/xW8hgQh40GR2JNPLsXVvsvjqQMmYtqB0n/JfUqd/vFsX/6D1fy7CpRcGNasMXdHt72GMsS9Gy4OaMsJ+LI+O+2leSb6t/FkgW1zhsPh6nMpVohgoELAQoalrYbJuQf2eJxf8ifiEnd1e7qILcTWBgtaBF+iRcU3bHH0ye0ERv2u7T2mJTX45mdJVz89d3AydqkO3v/1Oq/HdYHWqrXL7iCQE/ksfpqN8SxqSkzzUW13dSe0Vwf2OOniCD4I1LbQFppqjHiIwEBP4fzQiuHHstrCzIMJP4kJ2NOr4EJ9q437g/yVFMgzjOghZ7x1qSr7Ic87ZranTXCXNBdau3tx3yOkQ4bjjMZj7NVGU2mKHupv8G2/xwyCw3scPHe3x2ezxclGMW6tJjDQaT04XeWvEEfZYQAvihrzHOl9FLDFh+RihzDnqmqRFnwW2imjSl7i5B1zSMT1xgCXhQ5GcyBlrJ8YD+fqbJoAOLgtF4yZ3qgqQIlidMJfxOEp901Jf2FIjn9hRrgeeM8lqJtMu0JSBflB0+tMFJNJuLbxG0KCyMKTXtTfECgDteaJr81i4kxLtZ6UpRDYXwILxxesTuC5FXiiF3YfzZCEi4a/YjwVuRnZziaww14Xmh5cZ86GVyoQIOCsAXnGi/uofrxbZ++7Y65p42UWvOUzDSOFG5KH2rNCeGej/vYXU5fwqXcuDr31dnxSBivLrn6MtYx75mezLmIewH9kInVQ4XvguWksWh0+hkor3Qw3VpPQibRGZXGc6bBLBpqZErSNCo4auEeHx8dGgyPDo6HxxnEa7dkKvPY/mJ7Dmv+i6zQWD4Wqp5Agv10AJk/fI0lMLdEinagsIKSuI6WmuRLDkpO0/+QEMulaUukBDLSnm+eGlTaZi4H2jVHmhy8CLdHs06rNeVp9WhImXBs=",
		},
	},
}
