-- Tests for Person 4's DailyRewardService (daily rewards at the giant tree), on an isolated Core.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local DailyRewardService = require(ServerScriptService.Progression.DailyRewardService)
	local InventoryConfig = require(ReplicatedStorage.Config.Inventory)
	local expect = t.expect

	local DAY = DailyRewardService.DAY
	local CONFIG = {
		Default = {
			DisplayName = "Test Drop",
			Days = {
				{ Kind = "Currency", Currency = "Scrap", Amount = 100 },
				{ Kind = "Currency", Currency = "Credits", Amount = 10 },
				{ Kind = "Part", Choices = { "Shell_Mk1" }, Rarity = "Rare" },
			},
		},
		Month = {
			{ Days = 2, Reward = { Kind = "Currency", Currency = "Credits", Amount = 500 } },
			{ Days = 3, Reward = { Kind = "Part", Choices = { "Shell_Mk1" }, Rarity = "Rare" } },
		},
		Sets = {
			Xmas = {
				DisplayName = "Tree Gifts",
				Days = {
					{ Kind = "Currency", Currency = "EventTokens", Amount = 50 },
					{ Kind = "Currency", Currency = "EventTokens", Amount = 75 },
				},
			},
		},
	}

	local function setup(setId: string?)
		local kit = TestKit.new()
		kit.time = 20000 * DAY + 3600 -- 01:00 UTC on some day
		local season = { id = setId }
		local service = DailyRewardService.new({
			config = CONFIG,
			now = function()
				return kit.time
			end,
			rng = Random.new(1),
			rewardSetId = function()
				return season.id
			end,
			isLoaded = function(p)
				return kit.data:IsLoaded(p)
			end,
			getArea = function(p)
				return kit.data:GetArea(p, "Progression")
			end,
			update = function(p, fn)
				kit.data:Update(p, "Progression", fn)
			end,
			addCurrency = function(p, c, a, r)
				return kit.s.currency:Add(p, c, a, r)
			end,
			grantPart = function(p, d, r, s, o)
				return kit.s.inventory:GrantSpecific(p, d, r, s, o)
			end,
			log = function(m)
				table.insert(kit.logs, m)
			end,
		})
		return kit, kit:join(), service, season
	end

	t.test("shipped config is valid", function()
		local problems = DailyRewardService.validate(require(ReplicatedStorage.Config.DailyRewards))
		expect.equal(table.concat(problems, "; "), "")
	end)

	t.test("validate catches bad entries", function()
		local bad = {
			Default = {
				DisplayName = "x",
				Days = {
					{ Kind = "Currency", Currency = "Gold", Amount = 5 },
					{ Kind = "Currency", Currency = "Scrap", Amount = 1.5 },
					{ Kind = "Part", Choices = { "Nope" }, Rarity = "Rare" },
					{ Kind = "Part", Choices = { "Shell_Mk1" }, Rarity = "Secret" },
					{ Kind = "Part", Choices = { "Skeleton_Apex" }, Rarity = "Common" },
					{ Kind = "Hug" },
				},
			},
		}
		-- 7: the Secret Mk1 entry is wrong twice (Secret is serialized, and above Shell_Mk1's MaxRarity).
		expect.equal(#DailyRewardService.validate(bad), 7)
	end)

	t.test("first claim pays day 1 and only once per day", function()
		local kit, p, daily = setup()
		local state = daily:GetState(p)
		expect.equal(state.CanClaim, true)
		expect.equal(state.Day, 1)
		expect.equal(state.Streak, 0)
		expect.equal(state.SetId, "Default")
		expect.equal(state.NextClaimAt, 20001 * DAY)

		local result = daily:Claim(p)
		expect.truthy(result)
		expect.equal(result.Day, 1)
		expect.equal(result.Streak, 1)
		expect.equal(kit.s.currency:Get(p, "Scrap"), 100)
		expect.equal(result.State.CanClaim, false)

		local again, err2 = daily:Claim(p)
		expect.falsy(again)
		expect.equal(err2, "already_claimed")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 100)

		-- Later the same UTC day: still claimed.
		kit.time += 20 * 3600
		expect.equal(daily:GetState(p).CanClaim, false)
	end)

	t.test("the week walks its gifts, a missed day only costs one, and Monday starts it again", function()
		local kit, p, daily = setup() -- a Friday: day 20000 = 2024-10-04
		expect.equal(os.date("!%A", kit.time), "Friday")
		expect.equal(daily:Claim(p).Day, 1)
		expect.equal(daily:GetState(p).Day, 1) -- still today's
		expect.equal(daily:GetState(p).Claimed, 1)
		kit.time += 2 * DAY -- Sunday: Saturday was missed
		expect.equal(daily:GetState(p).Day, 2)
		expect.equal(daily:GetState(p).Streak, 0)
		expect.equal(daily:GetState(p).WeekEndsAt, 20003 * DAY)
		expect.equal(daily:Claim(p).Day, 2)
		kit.time += DAY -- Monday
		local state = daily:GetState(p)
		expect.equal(state.Day, 1); expect.equal(state.Claimed, 0); expect.equal(state.CanClaim, true)
		expect.equal(state.WeekEndsAt, 20010 * DAY)
		expect.equal(daily:Claim(p).Day, 1)
		kit.time += DAY
		expect.equal(daily:Claim(p).Day, 2)
		kit.time += DAY
		local third = daily:Claim(p)
		expect.equal(third.Granted.DefinitionId, "Shell_Mk1")
		expect.equal(kit.s.inventory:GetComponent(p, third.Granted.Uid).Rarity, "Rare")
		expect.equal(third.Streak, 4)
		expect.equal(kit.data:GetArea(p, "Progression").DailyRewards.Total, 5)
	end)

	t.test("the month counts claimed days, pays each gift once and starts again on the 1st", function()
		local kit, p, daily = setup()
		local state = daily:GetState(p)
		expect.equal(state.Month.Name, "October")
		expect.equal(state.Month.EndsAt, os.time({ year = 2024, month = 11, day = 1, hour = 0 }))
		expect.equal(select(2, daily:ClaimMonth(p, 1)), "not_reached")
		assert(daily:Claim(p)); kit.time += DAY; assert(daily:Claim(p))
		expect.equal(daily:GetState(p).Month.Days, 2)
		expect.truthy(daily:GetState(p).Month.Goals[1].Ready)
		expect.falsy(daily:GetState(p).Month.Goals[2].Ready)
		local before = kit.s.currency:Get(p, "Credits")
		local result = assert(daily:ClaimMonth(p, 1))
		expect.equal(kit.s.currency:Get(p, "Credits"), before + 500)
		expect.truthy(result.State.Month.Goals[1].Claimed)
		expect.equal(select(2, daily:ClaimMonth(p, 1)), "already_claimed")
		expect.equal(select(2, daily:ClaimMonth(p, 9)), "failed")
		-- The 31st still counts for October, the 1st for November.
		kit.time = os.time({ year = 2024, month = 10, day = 31, hour = 23, min = 59, sec = 59 })
		expect.equal(daily:GetState(p).Month.Days, 2)
		kit.time += 1
		state = daily:GetState(p)
		expect.equal(state.Month.Name, "November"); expect.equal(state.Month.Days, 0)
		expect.falsy(state.Month.Goals[1].Claimed)
		expect.equal(select(2, daily:ClaimMonth(p, 1)), "not_reached")
		assert(daily:Claim(p))
		expect.equal(daily:GetState(p).Month.Days, 1)
		-- December ends with the year.
		kit.time = os.time({ year = 2024, month = 12, day = 9, hour = 5 })
		expect.equal(daily:GetState(p).Month.EndsAt, os.time({ year = 2025, month = 1, day = 1, hour = 0 }))
	end)

	t.test("a month part with no room for it can be collected later; records from before still load", function()
		local kit, p, daily = setup()
		kit.data:Update(p, "Progression", function(area)
			area.DailyRewards = { LastDay = 19999, Streak = 6, Total = 40 }
			return area
		end)
		expect.equal(daily:GetState(p).Day, 1)
		expect.equal(daily:Claim(p).Streak, 7)
		kit.data:Update(p, "Progression", function(area)
			area.DailyRewards.MonthClaims = 3
			return area
		end)
		kit.data:Update(p, "Inventory", function(inv)
			for i = 1, InventoryConfig.BaseCapacity do
				inv.Components["fake" .. i] = { Uid = "fake" .. i }
			end
			return inv
		end)
		expect.equal(select(2, daily:ClaimMonth(p, 2)), "full")
		expect.truthy(daily:GetState(p).Month.Goals[2].Ready)
		kit.data:Update(p, "Inventory", function(inv)
			inv.Components.fake1 = nil
			return inv
		end)
		expect.truthy(daily:ClaimMonth(p, 2))
	end)

	t.test("a full inventory refuses the part and uses nothing up", function()
		local kit, p, daily = setup()
		kit.time += 3 * DAY -- Monday, so the three days are in one week
		expect.truthy(daily:Claim(p))
		kit.time += DAY
		expect.truthy(daily:Claim(p))
		kit.time += DAY
		kit.data:Update(p, "Inventory", function(inv)
			for i = 1, InventoryConfig.BaseCapacity do
				inv.Components["fake" .. i] = { Uid = "fake" .. i }
			end
			return inv
		end)
		local result, err = daily:Claim(p)
		expect.falsy(result)
		expect.equal(err, "full")
		local state = daily:GetState(p)
		expect.equal(state.CanClaim, true)
		expect.equal(state.Day, 3)
		expect.equal(state.Streak, 2)
		-- Make room and claim the same day.
		kit.data:Update(p, "Inventory", function(inv)
			inv.Components.fake1 = nil
			return inv
		end)
		expect.equal(daily:Claim(p).Day, 3)
	end)

	t.test("the season picks its own set", function()
		local kit, p, daily, season = setup("Xmas")
		expect.equal(daily:GetState(p).SetName, "Tree Gifts")
		expect.truthy(daily:Claim(p))
		expect.equal(kit.s.currency:Get(p, "EventTokens"), 50)
		season.id = "UnknownSet"
		expect.equal(daily:GetState(p).SetId, "Default")
	end)

	t.test("not loaded players get nothing", function()
		local kit, _, daily = setup()
		local stranger = TestKit.makePlayer()
		expect.equal(daily:GetState(stranger), nil)
		expect.equal(select(2, daily:Claim(stranger)), "not_loaded")
		expect.truthy(kit)
	end)

	t.test("progression remotes are declared and checked", function()
		local Definitions = require(ReplicatedStorage.Remotes.Definitions)
		expect.truthy(Definitions.Progression_GetDailyReward)
		expect.truthy(Definitions.Progression_ClaimDailyReward)
		local kit, p, daily = setup()
		kit.s.remoteGuard:Bind("Progression_ClaimDailyReward", function(player)
			local r, e = daily:Claim(player)
			return if r then { ok = true, Value = r } else { ok = false, err = e }
		end)
		local invoke = kit.remotes.Progression_ClaimDailyReward.OnServerInvoke
		expect.truthy(invoke(p).ok)
		expect.equal(invoke(p).err, "already_claimed")
	end)
end
