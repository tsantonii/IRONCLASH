-- Tests for ServerScriptService.Services.WorldEventService.Scheduler (Person 3).
-- Covers modifier stacking and caps, season windows (incl. New Year wrap and one-time seasons),
-- weather rotation, and random-event rules (max concurrent, min gap, cooldown, chance).
-- Uses small fake configs and a scripted RNG so results are deterministic.
return function(t)
	local Scheduler = require(game:GetService("ServerScriptService").Services.WorldEventService.Scheduler)
	local expect = t.expect

	-- Scripted RNG: returns the given numbers in order, then repeats the last one.
	local function seq(...)
		local values = { ... }
		local i = 0
		return {
			NextNumber = function(_self)
				i = math.min(i + 1, #values)
				return values[i]
			end,
		}
	end

	local STACKING = {
		Luck = { Mode = "Multiply", Max = 4 },
		ScrapMultiplier = { Mode = "Multiply", Max = 3 },
		RarityWeight = { Mode = "Highest", Max = 5 },
		VariantWeight = { Mode = "Highest", Max = 5 },
		CombatThemeBoost = { Mode = "Highest", Max = 1.5 },
		CritChanceBonus = { Mode = "Add", Max = 0.25 },
	}

	local function makeConfig()
		local weather = {
			Clear = { Id = "Clear" },
			ClearMin = 100,
			ClearMax = 200,
			List = {
				{ Id = "Storm", Weight = 1, DurationMin = 50, DurationMax = 50 },
				{ Id = "Snow", Weight = 3, DurationMin = 60, DurationMax = 60 },
			},
		}
		function weather.Get(id)
			if id == "Clear" then
				return weather.Clear
			end
			for _, d in weather.List do
				if d.Id == id then
					return d
				end
			end
			return nil
		end
		local events = {
			MaxConcurrent = 2,
			MinGap = 100,
			StartChance = 0.5,
			HistorySize = 3,
			List = {
				{ Id = "A", Weight = 1, Duration = 30, Cooldown = 500 },
				{ Id = "B", Weight = 1, Duration = 30, Cooldown = 500 },
				{ Id = "C", Weight = 1, Duration = 30, Cooldown = 500 },
				{ Id = "Manual", Weight = 0, Duration = 30, Cooldown = 0 },
			},
		}
		function events.Get(id)
			for _, d in events.List do
				if d.Id == id then
					return d
				end
			end
			return nil
		end
		return { Weather = weather, GlobalEvents = events, Seasons = { List = {} } }
	end

	local function freshState(config, now)
		return Scheduler.NewState(now or 0, seq(0), config)
	end

	----------------------------------------------------------------
	-- Modifiers
	----------------------------------------------------------------

	-- With no sources every modifier is neutral.
	t.test("no sources gives neutral modifiers", function()
		local m = Scheduler.CombineModifiers({}, STACKING)
		expect.equal(m.Luck, 1)
		expect.equal(m.ScrapMultiplier, 1)
		expect.equal(m.CritChanceBonus, 0)
		expect.equal(next(m.VariantWeight), nil)
	end)

	-- Luck from two sources multiplies.
	t.test("luck multiplies across sources", function()
		local m = Scheduler.CombineModifiers({
			{ Id = "LuckyHour", Kind = "Event", Modifiers = { Luck = 2 } },
			{ Id = "Season", Kind = "Season", Modifiers = { Luck = 1.5 } },
		}, STACKING)
		expect.near(m.Luck, 3)
	end)

	-- Multiplied luck is capped at the configured Max.
	t.test("luck is capped", function()
		local m = Scheduler.CombineModifiers({
			{ Id = "A", Kind = "Event", Modifiers = { Luck = 3 } },
			{ Id = "B", Kind = "Event", Modifiers = { Luck = 3 } },
		}, STACKING)
		expect.equal(m.Luck, 4)
	end)

	-- Variant weights use the single highest source, per variant.
	t.test("variant weights take the highest source per variant", function()
		local m = Scheduler.CombineModifiers({
			{ Id = "GoldenAtmosphere", Kind = "Weather", Modifiers = { VariantWeight = { Golden = 3 } } },
			{ Id = "GoldenRush", Kind = "Event", Modifiers = { VariantWeight = { Golden = 4, Void = 2 } } },
		}, STACKING)
		expect.equal(m.VariantWeight.Golden, 4)
		expect.equal(m.VariantWeight.Void, 2)
	end)

	-- Crit bonuses add, then cap.
	t.test("crit bonus adds and caps", function()
		local m = Scheduler.CombineModifiers({
			{ Id = "A", Kind = "Event", Modifiers = { CritChanceBonus = 0.2 } },
			{ Id = "B", Kind = "Event", Modifiers = { CritChanceBonus = 0.2 } },
		}, STACKING)
		expect.near(m.CritChanceBonus, 0.25)
	end)

	-- The breakdown lists each contributing source so the UI can explain the total.
	t.test("breakdown lists each source", function()
		local _, breakdown = Scheduler.CombineModifiers({
			{ Id = "LuckyHour", Kind = "Event", Modifiers = { Luck = 2 } },
			{ Id = "Winter", Kind = "Season", Modifiers = { Luck = 1.5 } },
		}, STACKING)
		expect.equal(#breakdown.Luck, 2)
		expect.equal(breakdown.Luck[1].Id, "LuckyHour")
	end)

	-- Non-number values are ignored rather than crashing the stack.
	t.test("ignores non-number modifier values", function()
		local m = Scheduler.CombineModifiers({
			{ Id = "Bad", Kind = "Event", Modifiers = { Luck = "lots", ScrapMultiplier = 0 / 0 } },
		}, STACKING)
		expect.equal(m.Luck, 1)
		expect.equal(m.ScrapMultiplier, 1)
	end)

	----------------------------------------------------------------
	-- Calendar and seasons
	----------------------------------------------------------------

	-- Day 0 is the Unix epoch.
	t.test("DaysFromCivil epoch is zero", function()
		expect.equal(Scheduler.DaysFromCivil(1970, 1, 1), 0)
	end)

	-- A known date: 2000-03-01 is day 11017.
	t.test("DaysFromCivil handles leap years", function()
		expect.equal(Scheduler.DaysFromCivil(2000, 3, 1), 11017)
	end)

	local winter = { Id = "Winter", Start = { Month = 12, Day = 1 }, End = { Month = 1, Day = 6 }, Priority = 10 }

	-- A season that wraps over New Year is active in December, and ends the next January.
	t.test("wrapping season active in December ends next year", function()
		local active, endsAt = Scheduler.SeasonWindow(winter, { year = 2026, month = 12, day = 17 })
		expect.truthy(active)
		expect.equal(endsAt, (Scheduler.DaysFromCivil(2027, 1, 7)) * 86400)
	end)

	-- The same season is active in early January and ends that January.
	t.test("wrapping season active in January", function()
		local active, endsAt = Scheduler.SeasonWindow(winter, { year = 2027, month = 1, day = 6 })
		expect.truthy(active)
		expect.equal(endsAt, Scheduler.DaysFromCivil(2027, 1, 7) * 86400)
	end)

	-- Outside its window the season is inactive.
	t.test("wrapping season inactive in summer", function()
		local active = Scheduler.SeasonWindow(winter, { year = 2027, month = 7, day = 1 })
		expect.falsy(active)
	end)

	-- A one-time season only runs in its Year.
	t.test("one-time season only in its year", function()
		local anniv = { Id = "A", Start = { Month = 7, Day = 1 }, End = { Month = 7, Day = 14 }, Year = 2027, Priority = 30 }
		expect.truthy((Scheduler.SeasonWindow(anniv, { year = 2027, month = 7, day = 5 })))
		expect.falsy((Scheduler.SeasonWindow(anniv, { year = 2028, month = 7, day = 5 })))
	end)

	-- When windows overlap, the higher priority season wins.
	t.test("higher priority season wins overlap", function()
		local spring = { Id = "Spring", Start = { Month = 3, Day = 20 }, End = { Month = 4, Day = 30 }, Priority = 5 }
		local april = { Id = "April", Start = { Month = 4, Day = 1 }, End = { Month = 4, Day = 3 }, Priority = 20 }
		local pick = Scheduler.PickSeason({ spring, april }, { year = 2027, month = 4, day = 2 })
		expect.equal(pick.Id, "April")
	end)

	----------------------------------------------------------------
	-- Weather
	----------------------------------------------------------------

	-- Weather doesn't change before the current one ends.
	t.test("weather holds until it ends", function()
		local config = makeConfig()
		local state = freshState(config, 0) -- clear until 100
		local changes = Scheduler.UpdateWeather(state, 50, seq(0), config)
		expect.equal(#changes, 0)
		expect.equal(state.Weather.Id, "Clear")
	end)

	-- After clear skies, a weighted weather starts (roll 0.9 of total 4 lands on Snow).
	t.test("clear is followed by a weighted weather", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		local changes = Scheduler.UpdateWeather(state, 100, seq(0.9, 0), config)
		expect.equal(state.Weather.Id, "Snow")
		expect.equal(state.Weather.EndsAt, 160)
		expect.equal(changes[1].Action, "Start")
	end)

	-- After a weather ends, clear skies return and it goes into history.
	t.test("weather is followed by clear and recorded", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		Scheduler.UpdateWeather(state, 100, seq(0.0, 0), config) -- Storm until 150
		Scheduler.UpdateWeather(state, 150, seq(0.0), config)
		expect.equal(state.Weather.Id, "Clear")
		expect.equal(state.History[1].Id, "Storm")
		expect.equal(state.History[1].Kind, "Weather")
	end)

	-- Forcing an unknown weather fails loudly.
	t.test("SetWeather rejects unknown ids", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		expect.throws(function()
			Scheduler.SetWeather(state, "Tornado", 60, 0, config)
		end)
	end)

	----------------------------------------------------------------
	-- Global events
	----------------------------------------------------------------

	-- No random event within MinGap of the last start.
	t.test("no random event before MinGap", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		expect.equal(Scheduler.RollEvent(state, 50, seq(0), config), nil)
	end)

	-- After MinGap, a roll under StartChance starts an event.
	t.test("random event starts after MinGap when chance hits", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		local change = Scheduler.RollEvent(state, 100, seq(0.1, 0), config)
		expect.truthy(change)
		expect.equal(#state.Events, 1)
		expect.equal(state.Events[1].EndsAt, 130)
	end)

	-- A roll at or above StartChance starts nothing.
	t.test("no event when chance misses", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		expect.equal(Scheduler.RollEvent(state, 100, seq(0.5), config), nil)
	end)

	-- Never more than MaxConcurrent events at once.
	t.test("respects MaxConcurrent", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		Scheduler.StartEvent(state, "A", 0, config)
		Scheduler.StartEvent(state, "B", 0, config)
		expect.equal(Scheduler.RollEvent(state, 1000, seq(0), config), nil)
	end)

	-- Zero-weight events never start randomly.
	t.test("zero weight events are manual only", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		for _ = 1, 20 do
			Scheduler.RollEvent(state, state.LastEventStart + 100, seq(0, 0.99), config)
			for i = #state.Events, 1, -1 do
				expect.falsy(state.Events[i].Id == "Manual")
				table.remove(state.Events, i)
			end
		end
	end)

	-- Expired events end, go to history and start their cooldown.
	t.test("expiry ends event and sets cooldown", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		Scheduler.StartEvent(state, "A", 0, config)
		local changes = Scheduler.ExpireEvents(state, 30, config)
		expect.equal(#state.Events, 0)
		expect.equal(changes[1].Action, "End")
		expect.equal(state.Cooldowns.A, 530)
		expect.equal(state.History[1].Id, "A")
	end)

	-- An event on cooldown is not picked again.
	t.test("cooldown blocks re-pick", function()
		local config = makeConfig()
		config.GlobalEvents.List = { config.GlobalEvents.List[1] } -- only A
		local state = freshState(config, 0)
		state.Cooldowns.A = 1000
		expect.equal(Scheduler.RollEvent(state, 500, seq(0), config), nil)
		expect.truthy(Scheduler.RollEvent(state, 1000, seq(0), config))
	end)

	-- Starting an event that is already running does nothing.
	t.test("StartEvent ignores duplicates", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		Scheduler.StartEvent(state, "A", 0, config)
		expect.equal(Scheduler.StartEvent(state, "A", 5, config), nil)
		expect.equal(#state.Events, 1)
	end)

	-- History keeps only the newest HistorySize entries.
	t.test("history is capped", function()
		local config = makeConfig()
		local state = freshState(config, 0)
		for i, id in { "A", "B", "C", "Manual" } do
			Scheduler.StartEvent(state, id, i, config)
		end
		Scheduler.ExpireEvents(state, 1000, config)
		expect.equal(#state.History, 3)
	end)
end
