-- Comfort settings: Core's ReducedMotion and SoundEffects settings reach the fight presentation.
return function(t)
	local expect = t.expect
	local Shared = game:GetService("ReplicatedStorage").Shared.Combat
	local CombatPresenter = require(Shared.CombatPresenter)
	local CombatEffects = require(Shared.CombatEffects)

	t.test("settings are read with Core's defaults when missing", function()
		local none = CombatPresenter.ComfortFrom(nil)
		expect.equal(none.ReducedMotion, false); expect.equal(none.SoundEffects, true)
		local empty = CombatPresenter.ComfortFrom({})
		expect.equal(empty.ReducedMotion, false); expect.equal(empty.SoundEffects, true)
		local set = CombatPresenter.ComfortFrom({ ReducedMotion = true, SoundEffects = false })
		expect.equal(set.ReducedMotion, true); expect.equal(set.SoundEffects, false)
	end)

	t.test("with reduced motion the camera never shakes", function()
		local folder = Instance.new("Folder")
		local fx = CombatEffects.new(folder)
		fx.NoShake = true
		fx:Shake(1)
		expect.equal(fx:ShakeOffset(1 / 60, 1.2), Vector3.zero)
		fx.NoShake = false
		fx:Shake(1)
		expect.truthy(fx:ShakeOffset(1 / 60, 1.2).Magnitude > 0)
		fx:Destroy(); folder:Destroy()
	end)

	t.test("with sound effects off, combat plays no sounds", function()
		local folder = Instance.new("Folder")
		local fx = CombatEffects.new(folder)
		local function sounds()
			local n = 0
			for _, d in folder:GetDescendants() do
				if d:IsA("Sound") then n += 1 end
			end
			return n
		end
		fx.Muted = true
		fx:Sound("rbxassetid://1", nil, 0.5)
		expect.equal(sounds(), 0)
		fx.Muted = false
		fx:Sound("rbxassetid://1", nil, 0.5)
		expect.equal(sounds(), 1)
		fx:Destroy(); folder:Destroy()
	end)
end
