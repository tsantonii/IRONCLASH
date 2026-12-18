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
	  PaidRandom     true if Cost.Currency can be bought with Robux (directly or indirectly).
	                 These pools enforce PolicyService.ArePaidRandomItemsRestricted on the server.
	  Pity           optional list of { Rarity, Threshold }: after Threshold - 1 opens in a row without
	                 at least that rarity, the next open is guaranteed at least that rarity.
]]

local MK1 = {
	{ DefinitionId = "Skeleton_Mk1", Weight = 1 },
	{ DefinitionId = "Systems_Mk1", Weight = 1 },
	{ DefinitionId = "Neuroptics_Mk1", Weight = 1 },
	{ DefinitionId = "Wiring_Mk1", Weight = 1 },
	{ DefinitionId = "Shell_Mk1", Weight = 1 },
}

local MK1_AND_APEX = table.clone(MK1)
for _, id in { "Skeleton_Apex", "Systems_Apex", "Neuroptics_Apex", "Wiring_Apex", "Shell_Apex" } do
	table.insert(MK1_AND_APEX, { DefinitionId = id, Weight = 1 })
end

local LootPools = {
	ScrapHeap = {
		DisplayName = "Scrap Heap",
		Enabled = true,
		Cost = { Currency = "Scrap", Amount = 250 },
		RarityWeights = { Common = 700000, Uncommon = 220000, Rare = 65000, Epic = 13000, Legendary = 2000 },
		Entries = MK1,
		LuckAllowed = true,
		PaidRandom = false,
	},
	Foundry = {
		DisplayName = "Foundry",
		Enabled = true,
		Cost = { Currency = "Credits", Amount = 50 },
		RarityWeights = {
			Common = 500000,
			Uncommon = 280000,
			Rare = 140000,
			Epic = 55000,
			Legendary = 18000,
			Mythic = 5500,
			Divine = 1200,
			Celestial = 300,
		},
		Entries = MK1_AND_APEX,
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
			Mythic = 25000,
			Divine = 7500,
			Celestial = 2200,
			Secret = 300,
		},
		Entries = MK1_AND_APEX,
		LuckAllowed = true,
		PaidRandom = true,
		Pity = { { Rarity = "Legendary", Threshold = 50 } },
	},
	EventCrate = {
		DisplayName = "Event Crate",
		Enabled = false, -- turned on for events (Person 4 / Person 3)
		Cost = { Currency = "EventTokens", Amount = 100 },
		RarityWeights = { Rare = 600000, Epic = 300000, Legendary = 90000, Exclusive = 10000 },
		Entries = {
			{ DefinitionId = "Skeleton_Mk1", Weight = 1 },
			{ DefinitionId = "Systems_Mk1", Weight = 1 },
			{ DefinitionId = "Shell_Apex", Weight = 1 },
			{ DefinitionId = "Shell_Founders", Weight = 1 },
		},
		LuckAllowed = true,
		PaidRandom = false,
	},
}

return LootPools
