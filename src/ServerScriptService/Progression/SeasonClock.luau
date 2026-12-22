--!strict
--[[
	SeasonClock
	Owner: Person 4 (Economy and Progression)

	Which of Person 3's seasons is running (Config.World.Seasons, worked out with their Scheduler), plus a Key
	for this run of it: the season's Id and the year it STARTED ("Winter2026" lasts into January 2027).
	Everything seasonal a player owns is saved under that key.

	  SeasonClock.new(Scheduler?, Seasons?) -> (now: number) -> { Id, Key, Tag, EndsAt, Def }?
	Without Person 3's modules there is simply never a season.
]]

local SeasonClock = {}

function SeasonClock.new(Scheduler: any?, Seasons: any?): (number) -> any?
	if Scheduler == nil or Seasons == nil then
		return function()
			return nil
		end
	end
	return function(now: number): any?
		local d = os.date("!*t", math.floor(now)) :: any
		local ok, def, endsAt = pcall(Scheduler.PickSeason, Seasons.List, { year = d.year, month = d.month, day = d.day })
		if not ok or def == nil then
			return nil
		end
		local wraps = def.End.Month * 100 + def.End.Day < def.Start.Month * 100 + def.Start.Day
		local lastDay = os.date("!*t", endsAt - 1) :: any
		local startYear = if wraps then lastDay.year - 1 else lastDay.year
		-- Tag: what seasonal items say they are from, "Winter 2026".
		return { Id = def.Id, Key = def.Id .. startYear, Tag = (def.TagName or def.Id) .. " " .. startYear, EndsAt = endsAt, Def = def }
	end
end

return SeasonClock
