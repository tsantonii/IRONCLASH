-- The victory card's next fight: when it is offered and what it starts. And the versus screen's timing.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Shared = ReplicatedStorage.Shared.Combat
	local CombatPresenter = require(Shared.CombatPresenter) :: any
	local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
	local CombatOpponents = require(ReplicatedStorage.Config.CombatOpponents) :: any
	local VersusIntro = require(Shared.VersusIntro) :: any

	local function offer(side: string?, mode: string, summary: any): any
		return CombatPresenter._nextFight({ YourSide = side, Packet = { Mode = mode } }, summary)
	end

	t.test("a campaign win offers the next level", function()
		local nextFight = offer("A", "Pve", { Winner = "A", Level = 7 })
		expect.equal(nextFight.Text, "NEXT: LEVEL 8")
		expect.equal(nextFight.Auto, false)
		expect.truthy(nextFight.Seconds >= 3, "time to stop it")
	end)

	t.test("a casual win offers another match", function()
		expect.equal(offer("B", "Casual", { Winner = "B" }).Text, "NEXT MATCH")
	end)

	t.test("nothing is offered after a loss, a draw, the last level, the tutorial, a challenge, or when watching", function()
		expect.equal(offer("A", "Pve", { Winner = "B", Level = 7 }), nil)
		expect.equal(offer("A", "Casual", { Winner = "Draw" }), nil)
		expect.equal(offer("A", "Pve", { Winner = "A", Level = CombatOpponents.MaxLevel }), nil)
		expect.equal(offer("A", "Tutorial", { Winner = "A", Tutorial = true }), nil)
		expect.equal(offer("A", "Challenge", { Winner = "A" }), nil)
		expect.equal(offer(nil, "Casual", { Winner = "A" }), nil)
	end)

	t.test("the auto switch is remembered for the next win", function()
		offer("A", "Pve", { Winner = "A", Level = 1 }).SetAuto(true)
		expect.equal(offer("A", "Pve", { Winner = "A", Level = 2 }).Auto, true)
		CombatPresenter.AutoNext = false
	end)

	t.test("the versus screen is gone before the first punch", function()
		expect.truthy(VersusIntro.CoverSeconds < VersusIntro.OpenAt)
		expect.truthy(VersusIntro.OpenAt + VersusIntro.OpenSeconds <= CombatConfig.Battle.IntroSeconds - 1, "time to see the ring and READY")
	end)
end