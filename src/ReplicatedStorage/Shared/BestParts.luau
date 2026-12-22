--!strict
--[[
	BestParts
	Owner: Person 1 (Core). Pure; safe on client and server.

	Which of a player's parts make the strongest robot, for the "Equip best" button. The five slots work together
	(a heavy skeleton slows punches), so it judges whole robots: it swaps one slot at a time for whatever makes the
	robot strongest until nothing helps any more. Strength is Combat's own power number (Shared.Combat.RobotMath);
	stats that number doesn't see (energy, efficiency, resistance...) count for a little.

	  BestParts.pick(items, slots, current?) -> { [Slot] = item }    slots without any part are left out
	      items = { { Uid, Slot, Stats, ... } }; current = { [Slot] = item }: kept when nothing is better
	  BestParts.raw(parts) -> { [Stat] = number }                    a robot's summed stats
	  BestParts.power(parts) -> number                               the power number shown in Fights
	  BestParts.gains(before, after, order) -> { { Stat, Amount } }  what went up, in `order` (slots)
]]

local RobotMath = require(script.Parent.Combat.RobotMath)
local CombatConfig = require(script.Parent.Parent.Config.CombatConfig)

local BestParts = {}

function BestParts.raw(parts: { [string]: any }): { [string]: number }
	local raw = {}
	for _, item in parts do
		for stat, value in item.Stats do
			if type(value) == "number" then
				raw[stat] = (raw[stat] or 0) + value
			end
		end
	end
	return raw
end

function BestParts.power(parts: { [string]: any }): number
	return RobotMath.PowerRating(RobotMath.FromRaw(BestParts.raw(parts)))
end

local function score(parts: { [string]: any }): number
	local stats = RobotMath.FromRaw(BestParts.raw(parts))
	local raw = stats.Raw
	return RobotMath.Strength(stats)
		* (1 + raw.Energy / 1000)
		* (1 + raw.Efficiency / 400)
		* (1 + raw.AbilityRate / 400)
		* (1 + 0.3 * stats.Resistance)
		* (1 + 0.1 * stats.StaggerResist)
end

function BestParts.pick(items: { any }, slots: { string }, current: { [string]: any }?): { [string]: any }
	local bySlot: { [string]: { any } } = {}
	for _, item in items do
		bySlot[item.Slot] = bySlot[item.Slot] or {}
		table.insert(bySlot[item.Slot], item)
	end
	local best: { [string]: any } = table.clone(current or {})
	for _, slot in slots do
		if best[slot] == nil and bySlot[slot] then
			best[slot] = bySlot[slot][1]
		end
	end
	local now = score(best)
	for _ = 1, 6 do -- (settles in two or three rounds)
		local changed = false
		for _, slot in slots do
			local keep = best[slot]
			for _, item in bySlot[slot] or {} do
				if item ~= keep then
					best[slot] = item
					local s = score(best)
					if s > now * (1 + 1e-9) then
						now, keep, changed = s, item, true
					end
				end
			end
			best[slot] = keep
		end
		if not changed then
			break
		end
	end
	return best
end

function BestParts.gains(before: { [string]: any }, after: { [string]: any }, order: { string }): { { Stat: string, Amount: number } }
	local a, b = BestParts.raw(before), BestParts.raw(after)
	local list = {}
	for _, slot in order do
		for _, stat in (CombatConfig.CategoryStats :: any)[slot] or {} do
			local up = (b[stat] or 0) - (a[stat] or 0)
			if up >= 0.05 then
				table.insert(list, { Stat = stat, Amount = up })
			end
		end
	end
	return list
end

return BestParts