--!strict
--[[
	LootPools
	Owner: Person 1 (Core) for structure and odds. Costs, unlocks and balance: Person 4.

	One pool per machine. Every random component comes from a pool through RngService,
	so these weights ARE the displayed odds (Probability module, same math on client and server).

	Pool fields:
	  DisplayName
	  Enabled        false = can't be opened (e.g. event machines between events)
	  Cost           { Currency, Amount }: charged by MachineService on the server
	  RarityWeights  { [RarityId] = weight }: missing rarities = 0. Omit to use Rarities.DefaultWeights.
	  Entries        { { DefinitionId, Weight } }: which definitions can drop. After the rarity is rolled,
	                 a definition is picked among entries whose Min/MaxRarity include that rarity.
	                 ConfigValidator checks every rarity with weight > 0 has at least one eligible entry.
	  LuckAllowed    false = luck is ignored for this pool
	  SalvageOnly    true = its parts can be salvaged but not sold for Credits, also after a trade (Shared.PartMath).
	                 Every pool paid with Scrap needs it: a good station makes Scrap without end, so selling those
	                 parts would pay hundreds of times what fights do.
	  PaidRandom     true if Cost.Currency can be bought with Robux (directly or indirectly).
	                 These pools enforce PolicyService.ArePaidRandomItemsRestricted on the server.
	  Rotation       optional: only some Entries can drop right now. "Limited" = the featured limited parts,
	                 "Season" = parts of the running season (closed when there is none). RngService decides.
	  Pity           optional list of { Rarity, Threshold }: after Threshold - 1 opens in a row without
	                 at least that rarity, the next open is guaranteed at least that rarity.
]]

local Components = require(script.Parent.Components) :: any

local function with(list: { any }, line: string, weight: number): { any }
	local result = table.clone(list)
	for _, category in Components.Categories do
		table.insert(result, { DefinitionId = category .. "_" .. line, Weight = weight })
	end
	return result
end

-- The Scrap Heap is mostly Mk1 parts with a few of the Vector and Bastion lines.
local SCRAP = with(with(with({}, "Mk1", 1), "Vector", 0.35), "Bastion", 0.35)
local STANDARD = with(with(with(with({}, "Mk1", 1), "Vector", 1), "Bastion", 1), "Apex", 1)

-- Every part marked with `field` in Config.Components, in a fixed order.
local function marked(field: string): { any }
	local ids: { string } = {}
	for id, definition in Components.Definitions do
		if definition[field] ~= nil then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	local entries = {}
	for _, id in ids do
		table.insert(entries, { DefinitionId = id, Weight = 1 })
	end
	return entries
end

local LootPools = {
	ScrapHeap = {
		DisplayName = "Scrap Heap",
		Enabled = true,
		Cost = { Currency = "Scrap", Amount = 250 },
		RarityWeights = { Common = 700000, Uncommon = 220000, Rare = 65000, Epic = 13000, Legendary = 2000 },
		Entries = SCRAP,
		LuckAllowed = true,
		SalvageOnly = true,
		PaidRandom = false,
	},
	Foundry = {
		DisplayName = "Foundry",
		Enabled = true,
		Cost = { Currency = "Credits", Amount = 50 },
		RarityWeights = {
			Common = 495470,
			Uncommon = 280000,
			Rare = 140000,
			Epic = 55000,
			Legendary = 18000,
			Exotic = 4500,
			Mythic = 5500,
			Divine = 1200,
			Celestial = 300,
			Ascendant = 30,
		},
		Entries = STANDARD,
		LuckAllowed = true,
		PaidRandom = false,
	},
	-- Cores are expected to be buyable with Robux (Person 4 to confirm), so this pool is a paid random item.
	CoreVault = {
		DisplayName = "Core Vault",
		Enabled = true,
		Cost = { Currency = "Cores", Amount = 10 },
		RarityWeights = {
			Rare = 600000,
			Epic = 280000,
			Legendary = 85000,
			Exotic = 45000,
			Mythic = 25000,
			Divine = 7500,
			Celestial = 2200,
			Ascendant = 800,
			Secret = 300,
			Primordial = 60,
		},
		Entries = STANDARD,
		LuckAllowed = true,
		PaidRandom = true,
		Pity = { { Rarity = "Legendary", Threshold = 50 } },
	},
	-- Limited parts: which ones can drop changes on a timer (Config.LimitedParts), for everyone at once.
	LimitedPress = {
		DisplayName = "Limited Press",
		Enabled = true,
		Cost = { Currency = "Credits", Amount = 300 },
		RarityWeights = { Epic = 700000, Legendary = 230000, Exotic = 95000, Mythic = 55000, Divine = 12000, Celestial = 3000, Ascendant = 900 },
		Entries = marked("Limited"),
		Rotation = "Limited",
		LuckAllowed = true,
		PaidRandom = false,
		Pity = { { Rarity = "Legendary", Threshold = 20 } },
	},
	-- The season's machine: open while a season runs, and drops only that season's parts.
	EventCrate = {
		DisplayName = "Season Forge",
		Enabled = true,
		Cost = { Currency = "EventTokens", Amount = 100 },
		RarityWeights = { Rare = 560000, Epic = 300000, Legendary = 100000, Exotic = 50000, Mythic = 30000, Seasonal = 10000 },
		Entries = marked("Season"),
		Rotation = "Season",
		LuckAllowed = true,
		PaidRandom = false,
		Pity = { { Rarity = "Legendary", Threshold = 30 } },
	},
}

return LootPools
