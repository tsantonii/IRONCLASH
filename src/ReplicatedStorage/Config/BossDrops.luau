--!strict
--[[
	BossDrops
	Owner: Person 4 (Economy), parts with Person 1 (Config.Components, definitions with Boss = level).

	Beating a boss can drop its own part, which nothing else gives. The first win against each boss always
	drops one; later wins drop one by Chance, raised by the player's luck (weather, events, friends and
	upgrades all count) up to MaxChance. The part is rolled like a machine's: mutations, special finishes and the
	season's own variant can all happen, and events that boost them help here too.

	  BossDrops.part(level) -> definitionId?
	  BossDrops.weights(level) -> { [rarity] = weight }
	  BossDrops.chance(luck) -> 0..1
]]

local Components = require(script.Parent.Components) :: any

local BossDrops = {}

BossDrops.Chance = 0.15
BossDrops.MaxChance = 0.35
BossDrops.LuckShare = 0.25 -- each +1 of luck raises the chance by this share of itself

-- By campaign level: the row with the highest FromLevel that fits is used.
BossDrops.Rarities = {
	{ FromLevel = 1, Weights = { Rare = 62, Epic = 28, Legendary = 8, Mythic = 1.8, Relic = 0.2 } },
	{ FromLevel = 15, Weights = { Rare = 40, Epic = 38, Legendary = 17, Mythic = 4.2, Relic = 0.8 } },
	{ FromLevel = 21, Weights = { Epic = 55, Legendary = 32, Mythic = 11, Relic = 2 } },
	{ FromLevel = 30, Weights = { Legendary = 60, Mythic = 32, Relic = 8 } },
}

local byLevel: { [number]: string } = {}
for id, definition in Components.Definitions do
	if definition.Boss then
		byLevel[definition.Boss] = id
	end
end

function BossDrops.part(level: number): string?
	return byLevel[level]
end

function BossDrops.weights(level: number): { [string]: number }
	local found = BossDrops.Rarities[1]
	for _, row in BossDrops.Rarities do
		if level >= row.FromLevel then
			found = row
		end
	end
	return found.Weights
end

function BossDrops.chance(luck: number): number
	return math.min(BossDrops.MaxChance, BossDrops.Chance * (1 + BossDrops.LuckShare * math.max(0, luck - 1)))
end

return BossDrops
