--!strict
--[[
	BossDrops
	Owner: Person 4 (Economy), parts with Person 1 (Config.Components).

	What campaign robots drop when they are beaten. Nothing is certain: every win is one roll.
	  - Bosses (every fifth level) drop one of their own two parts (definitions with Boss = level). Nothing else in
	    the game gives them: no machine, shop or mission.
	  - The robots before them drop ordinary machine parts, and from level 21 now and then a Contender part.
	    The further down the campaign, the more often they drop something and the better it is.
	The player's luck (weather, events, friends and upgrades) raises the chance up to MaxChance. The part is rolled
	like a machine's: mutations, special finishes and the season's own variant can all happen.

	  BossDrops.parts(level) -> { definitionId }       the boss's own parts, sorted; empty for the others
	  BossDrops.pool(level, rarity) -> { { DefinitionId, Weight } }   what can drop there at that rarity
	  BossDrops.weights(level) -> { [rarity] = weight }                adds up to 100
	  BossDrops.chance(level, luck) -> 0..1
]]

local Components = require(script.Parent.Components) :: any
local Rarities = require(script.Parent.Rarities) :: any

local BossDrops = {}

BossDrops.BossEvery = 5
BossDrops.BossChance = 0.15
-- The others: from First at level 1, rising evenly to Last at level LastLevel.
BossDrops.RobotChance = { First = 0.08, Last = 0.2, LastLevel = 59 }
BossDrops.MaxChance = 0.35
BossDrops.LuckShare = 0.25 -- each +1 of luck raises the chance by this share of itself

-- In both lists the row with the highest FromLevel that fits is used.
BossDrops.BossRarities = {
	{ FromLevel = 5, Weights = { Rare = 62, Epic = 28, Legendary = 8, Mythic = 1.8, Relic = 0.2 } },
	{ FromLevel = 10, Weights = { Rare = 50, Epic = 34, Legendary = 12.5, Mythic = 3, Relic = 0.5 } },
	{ FromLevel = 15, Weights = { Rare = 38, Epic = 39, Legendary = 17.5, Mythic = 4.5, Relic = 1 } },
	{ FromLevel = 20, Weights = { Rare = 22, Epic = 46, Legendary = 24, Mythic = 6.5, Relic = 1.5 } },
	{ FromLevel = 25, Weights = { Epic = 52, Legendary = 34, Mythic = 11.5, Relic = 2.5 } },
	{ FromLevel = 30, Weights = { Epic = 30, Legendary = 46, Mythic = 20, Relic = 4 } },
	{ FromLevel = 35, Weights = { Epic = 16, Legendary = 50, Mythic = 25, Divine = 3.5, Relic = 5.5 } },
	{ FromLevel = 40, Weights = { Legendary = 58, Mythic = 30, Divine = 5, Relic = 7 } },
	{ FromLevel = 45, Weights = { Legendary = 50, Mythic = 34, Divine = 7, Relic = 9 } },
	{ FromLevel = 50, Weights = { Legendary = 42, Mythic = 37, Divine = 9.5, Relic = 11.5 } },
	{ FromLevel = 55, Weights = { Legendary = 34, Mythic = 40, Divine = 12, Relic = 14 } },
	{ FromLevel = 60, Weights = { Legendary = 24, Mythic = 41, Divine = 16, Relic = 19 } },
}
BossDrops.RobotRarities = {
	{ FromLevel = 1, Weights = { Common = 50, Uncommon = 33, Rare = 14, Epic = 2.7, Legendary = 0.3 } },
	{ FromLevel = 6, Weights = { Common = 28, Uncommon = 41, Rare = 24, Epic = 6, Legendary = 1 } },
	{ FromLevel = 11, Weights = { Uncommon = 48, Rare = 37, Epic = 12.5, Legendary = 2.3, Exotic = 0.2 } },
	{ FromLevel = 16, Weights = { Uncommon = 26, Rare = 46, Epic = 22.5, Legendary = 4.7, Exotic = 0.6, Mythic = 0.2 } },
	{ FromLevel = 21, Weights = { Rare = 52, Epic = 36.5, Legendary = 9, Exotic = 1.7, Mythic = 0.8 } },
	{ FromLevel = 26, Weights = { Rare = 36, Epic = 45, Legendary = 14, Exotic = 3.2, Mythic = 1.6, Divine = 0.2 } },
	{ FromLevel = 31, Weights = { Rare = 20, Epic = 52, Legendary = 20, Exotic = 5, Mythic = 2.6, Divine = 0.4 } },
	{ FromLevel = 36, Weights = { Epic = 63, Legendary = 26, Exotic = 6.5, Mythic = 3.7, Divine = 0.7, Celestial = 0.1 } },
	{ FromLevel = 41, Weights = { Epic = 51, Legendary = 33, Exotic = 9.3, Mythic = 5.4, Divine = 1.1, Celestial = 0.2 } },
	{ FromLevel = 46, Weights = { Epic = 39, Legendary = 39, Exotic = 12, Mythic = 7.8, Divine = 1.8, Celestial = 0.4 } },
	{ FromLevel = 51, Weights = { Epic = 26, Legendary = 44, Exotic = 15.5, Mythic = 11, Divine = 2.8, Celestial = 0.65, Ascendant = 0.05 } },
	{ FromLevel = 56, Weights = { Epic = 12, Legendary = 46, Exotic = 21, Mythic = 15.5, Divine = 4.3, Celestial = 1.05, Ascendant = 0.15 } },
}

-- Which ordinary parts: the machines' lines. Contender parts are each a quarter as likely as one of those.
BossDrops.Lines = { "Mk1", "Vector", "Bastion", "Apex" }
BossDrops.ContenderFrom = 21
BossDrops.ContenderWeight = 0.25

local own: { [number]: { string } } = {}
local contenders: { string } = {}
for id, definition in Components.Definitions do
	if definition.Boss then
		own[definition.Boss] = own[definition.Boss] or {}
		table.insert(own[definition.Boss], id)
	elseif definition.Contender then
		table.insert(contenders, id)
	end
end
for _, ids in own do
	table.sort(ids)
end
table.sort(contenders)

function BossDrops.isBoss(level: number): boolean
	return level % BossDrops.BossEvery == 0
end

function BossDrops.parts(level: number): { string }
	return own[level] or {}
end

function BossDrops.pool(level: number, rarity: string): { { DefinitionId: string, Weight: number } }
	local list = {}
	local function add(id: string, weight: number)
		if Rarities.canHave(Components.Definitions[id], rarity) then
			table.insert(list, { DefinitionId = id, Weight = weight })
		end
	end
	if BossDrops.isBoss(level) then
		for _, id in BossDrops.parts(level) do
			add(id, 1)
		end
		return list
	end
	for _, line in BossDrops.Lines do
		for _, category in Components.Categories do
			add(category .. "_" .. line, 1)
		end
	end
	if level >= BossDrops.ContenderFrom then
		for _, id in contenders do
			add(id, BossDrops.ContenderWeight)
		end
	end
	return list
end

function BossDrops.weights(level: number): { [string]: number }
	local rows = if BossDrops.isBoss(level) then BossDrops.BossRarities else BossDrops.RobotRarities
	local found: any = rows[1]
	for _, row in rows do
		if level >= row.FromLevel then
			found = row
		end
	end
	return found.Weights
end

function BossDrops.chance(level: number, luck: number): number
	local robot = BossDrops.RobotChance
	local base = if BossDrops.isBoss(level) then BossDrops.BossChance
		else robot.First + (robot.Last - robot.First) * math.clamp((level - 1) / (robot.LastLevel - 1), 0, 1)
	return math.min(BossDrops.MaxChance, base * (1 + BossDrops.LuckShare * math.max(0, luck - 1)))
end

return BossDrops
