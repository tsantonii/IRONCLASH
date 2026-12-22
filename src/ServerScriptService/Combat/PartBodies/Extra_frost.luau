--!strict
-- Extra_frost: player robot part (triangles/meshes: Full 94/2). Made by tools/blender/robots/player; don't edit by hand.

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
			Triangles = 94,
			Chunks = {
				{ At = 0, Triangles = 20, Centre = Vector3.new(0.0000, 0.2900, 0.0000), Size = Vector3.new(0.1200, 0.5800, 0.0600) },
				{ At = 485, Triangles = 74, Centre = Vector3.new(0.0000, 0.1892, 0.0100), Size = Vector3.new(0.4802, 0.4178, 0.0800) },
			},
			Meshes = {
				{ Joint = "Torso", Group = "glow", Use = { 1 }, Centre = Vector3.new(0.0000, 0.2900, 0.0000), Size = Vector3.new(0.1200, 0.5800, 0.0600) },
				{ Joint = "Torso", Group = "ice", Use = { 2 }, Centre = Vector3.new(0.0000, 0.1892, 0.0100), Size = Vector3.new(0.4802, 0.4178, 0.0800) },
			},
			Data = "KLUv/WAfCDUZAJamezgglVoDVEC/XEAh9Z8RcNm4Mn44dMNcDwxZPK8QZgqBW4DCAJNXTH3C2RqqAK8J/7galsi9t5QyBVcAcQB6AD8c8f3e3uD/gYPX68vpAeCpT4N/01HL6++h/sH594l6z71vOf3/e+82fFnwBWjhPLSP1s7t/cPH8NsuRMLqvS5Rjh710g5R1vtNlGDM6CHKXOzV8oEDArUPcnK3K17kxFF670ZySXQTUXo3CTWJ0EcpykvyjbruC3U9q26pu97dCF2ot0noS5GbmFySO9JytzuCiHKU3hNhh0GfidL7VZMMfZTix40HbPlGXfWCr5zUXe+rjwO84seznKx3IkgZeHWPDvdijVsBNzc3Li4uMDAwNDQ0NjY2Ojo6MpkMBwdnY2ODhYUFBoNlZGTM0POQBM3C4FWZPtoJpy68006dvXMGiYd6aEcUr4raQimcNLw7O6m9uytw11phA4Stupdo4bzhlXZee+W42kW2K1rXcOHSy1Z6w084ZYiruGjCTmnvvRVzdWuDucAAqpmSL6RYv2KtQPAHpz5QPVfNAigYNQHrgYLnBXKBf9V0b2AUPT0/fY+S13pK/kzwwFMFeFT9+isrK0hISEFBQbFYbGZm5uTkpKSkREVFBQUFBQgIiIiIyMjIyMfHp6amxmazzWazgMKowSVyyIJQkoKCVIY1YBDRUE0HYjqLUDAjIqKMovIqSUGpA+mPzBlacx1AfNerGYe9bmi3RwUXfCkzLeByXokxj+u9TkiFnUbDtl0rURTnlg2bjs/sqdeukOB9AIhCS7zpa/cwJdDdK9Fi/QxhvyTIf3tSQfKxjN6XiqE5cIUkYaTq9TRpvlbIAUBrvI3130HRvhj72LAXdt6I+rXkcdqyPdIwvO1KGbwCYY14b2i3nc8U1l7Y2EO5o4ptNa6qjn/6Y6px+mPQLtuPhNN3O/ePf36ei044cjmsaNwK8UxPWP4CHRuEdj+Ru58EmSM+2ucQX0IcgXcy5ZmUSyMPxNbjlxNf7YuANeJ63ruY8m3GL5chls55tHTPwWX5XcmxekKMERexBfVLDiUl/F9YKH8748l+",
		},
	},
}
