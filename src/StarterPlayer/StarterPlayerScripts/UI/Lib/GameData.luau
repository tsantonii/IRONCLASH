--!strict
--[[
	GameData (client adapter)
	Owner: Person 3 (World, UI and Events)

	The ONLY place UI reads inventory, robots, currencies, component
	definitions and machine odds from, and the only place it sends requests.

	!!! TEMPORARY MOCK !!!
	The backends this needs don't exist yet:
	  - inventory, currencies, click      -> Person 1 / Person 4 (SHARED_CONTRACTS.md 3, 4, 5)
	  - robots, equip, stats              -> Person 2 (Combat_RobotsUpdated, Combat_EquipPart, ...)
	  - machines, odds, purchases         -> Person 4 / Person 1 RngService.GetOdds
	Until they do, this module serves fake data **in Studio only** so the UI can
	be built and tested. In a live server it returns empty data and every
	request is refused. Replace each MOCK block with the real remote once it is
	agreed in SHARED_CONTRACTS.md; screens won't need to change.

	The mock never decides real rewards: nothing here is saved or sent to the server.
]]

local RunService = game:GetService("RunService")

local GameData = {}

GameData.IsMock = true
local MOCK_ENABLED = RunService:IsStudio()

local changed = Instance.new("BindableEvent")
GameData.Changed = changed.Event -- (what: "Inventory" | "Robots" | "Currencies")

export type Definition = {
	Id: string,
	DisplayName: string,
	Slot: string,
	Rarity: string,
	Stats: { [string]: number },
	ModelRef: string?,
}
export type Item = { Uid: string, DefinitionId: string, Variant: string?, AcquiredAt: number }
export type Robot = { Id: string, Name: string, Parts: { [string]: string? } }
export type RevealResult = { DefinitionId: string, Variant: string? }

----------------------------------------------------------------------
-- MOCK data (Studio only). Slots/rarities/stats follow Person 2's proposal.
----------------------------------------------------------------------

local SLOTS = { "Head", "Torso", "Arms", "Legs" }

local DEFINITIONS: { [string]: Definition } = {}
local function def(id: string, name: string, slot: string, rarity: string, stats: { [string]: number })
	DEFINITIONS[id] = { Id = id, DisplayName = name, Slot = slot, Rarity = rarity, Stats = stats, ModelRef = id }
end
def("HeadScoutMk1", "Scout Optic Mk1", "Head", "Common", { Defense = 2 })
def("HeadSentinel", "Sentinel Neuroptic", "Head", "Rare", { Defense = 5, Health = 5 })
def("HeadOracle", "Oracle Array", "Head", "Legendary", { Defense = 11, Speed = 1 })
def("HeadNullCrown", "Null Crown", "Head", "Mythic", { Defense = 14, Power = 3 })
def("TorsoScrapFrame", "Scrap Frame", "Torso", "Common", { Health = 20 })
def("TorsoBulwark", "Bulwark Chassis", "Torso", "Uncommon", { Health = 30, Defense = 2 })
def("TorsoTitan", "Titan Core", "Torso", "Epic", { Health = 55, Defense = 4 })
def("TorsoReactor", "Reactor Heart", "Torso", "Legendary", { Health = 70, Power = 4 })
def("ArmsPiston", "Piston Fists", "Arms", "Common", { Power = 3 })
def("ArmsHydraulic", "Hydraulic Hammers", "Arms", "Rare", { Power = 7 })
def("ArmsVoltKnuckle", "Volt Knuckles", "Arms", "Epic", { Power = 10, Speed = 1 })
def("ArmsStarbreaker", "Starbreaker Gauntlets", "Arms", "Mythic", { Power = 18 })
def("LegsTread", "Tread Base", "Legs", "Common", { Speed = 1 })
def("LegsStrider", "Strider Legs", "Legs", "Uncommon", { Speed = 2, Health = 5 })
def("LegsJetStep", "Jet-Step Thrusters", "Legs", "Epic", { Speed = 4 })
def("LegsPhaseWalker", "Phase Walkers", "Legs", "Legendary", { Speed = 5, Defense = 3 })

local mockInventory: { [string]: Item } = {}
local mockRobots: { Robot } = {}
local mockCurrencies = { Scrap = 0, Credits = 0, Cores = 0 }
local mockUid = 0

local function mockGrant(id: string, variant: string?): Item
	mockUid += 1
	local item = { Uid = "mock-" .. mockUid, DefinitionId = id, Variant = variant, AcquiredAt = os.time() }
	mockInventory[item.Uid] = item
	return item
end

if MOCK_ENABLED then
	mockCurrencies = { Scrap = 12450, Credits = 380, Cores = 15 }
	for _, id in { "HeadScoutMk1", "TorsoScrapFrame", "ArmsPiston", "LegsTread", "HeadSentinel", "ArmsHydraulic", "TorsoTitan" } do
		mockGrant(id)
	end
	mockGrant("ArmsVoltKnuckle", "Overcharged")
	mockGrant("LegsPhaseWalker", "Golden")
	mockGrant("HeadOracle", "Frozen")
	local starter = { Id = "robot-1", Name = "Rustbucket", Parts = {} }
	for uid, item in mockInventory do
		local d = DEFINITIONS[item.DefinitionId]
		if d.Rarity == "Common" then
			starter.Parts[d.Slot] = uid
		end
	end
	table.insert(mockRobots, starter)
	table.insert(mockRobots, { Id = "robot-2", Name = "Volt Viper", Parts = {} })
end

local MOCK_MACHINE = {
	Id = "ScrapCapsule",
	DisplayName = "Scrap Capsule",
	Price = { Currency = "Scrap", Amount = 500 },
	PaidRandom = false, -- true if bought with Robux or Robux-bought currency (needs PolicyService check + odds)
	Odds = { -- % by definition id, must sum to 100 (real data: RngService.GetOdds)
		{ DefinitionId = "TorsoScrapFrame", Percent = 22 },
		{ DefinitionId = "ArmsPiston", Percent = 22 },
		{ DefinitionId = "LegsTread", Percent = 21 },
		{ DefinitionId = "TorsoBulwark", Percent = 12 },
		{ DefinitionId = "LegsStrider", Percent = 10 },
		{ DefinitionId = "HeadSentinel", Percent = 6 },
		{ DefinitionId = "ArmsHydraulic", Percent = 4.5 },
		{ DefinitionId = "TorsoTitan", Percent = 2 },
		{ DefinitionId = "HeadOracle", Percent = 0.4 },
		{ DefinitionId = "ArmsStarbreaker", Percent = 0.1 },
	},
}

----------------------------------------------------------------------
-- Reads
----------------------------------------------------------------------

function GameData.GetSlots(): { string }
	return if MOCK_ENABLED then SLOTS else {}
end

function GameData.GetDefinition(id: string): Definition?
	return DEFINITIONS[id]
end

function GameData.GetDefinitions(): { [string]: Definition }
	return if MOCK_ENABLED then DEFINITIONS else {}
end

function GameData.GetInventory(): { [string]: Item }
	return mockInventory
end

function GameData.GetRobots(): { Robot }
	return mockRobots
end

function GameData.GetCurrencies(): { Scrap: number, Credits: number, Cores: number }
	return mockCurrencies
end

-- Ids the player has ever owned, for the collection index. (Real data: Person 4's collection log.)
function GameData.GetDiscovered(): { [string]: boolean }
	local seen = {}
	for _, item in mockInventory do
		seen[item.DefinitionId] = true
	end
	return seen
end

-- Server-calculated stats. MOCK: summed here for display only; the real values
-- come from Combat_RobotsUpdated (Person 2) and must never be calculated on the client.
function GameData.GetRobotStats(robot: Robot): { [string]: number }
	local stats = { Health = 100, Power = 10, Defense = 0, Speed = 5 }
	for _, uid in robot.Parts do
		local item = mockInventory[uid :: string]
		local d = item and DEFINITIONS[item.DefinitionId]
		if d then
			for k, v in d.Stats do
				stats[k] = (stats[k] or 0) + v
			end
		end
	end
	return stats
end

function GameData.IsEquipped(uid: string): boolean
	for _, robot in mockRobots do
		for _, partUid in robot.Parts do
			if partUid == uid then
				return true
			end
		end
	end
	return false
end

function GameData.GetMachines(): { any }
	return if MOCK_ENABLED then { MOCK_MACHINE } else {}
end

----------------------------------------------------------------------
-- Requests (intent only; the server decides the outcome)
----------------------------------------------------------------------

-- Core_Click (Person 1). MOCK: adds 1 scrap locally so the HUD can be tested.
function GameData.RequestClick(): boolean
	if not MOCK_ENABLED then
		return false
	end
	mockCurrencies.Scrap += 1
	changed:Fire("Currencies")
	return true
end

-- Combat_EquipPart (Person 2).
function GameData.RequestEquip(robotId: string, uid: string): boolean
	if not MOCK_ENABLED then
		return false
	end
	local item = mockInventory[uid]
	local d = item and DEFINITIONS[item.DefinitionId]
	if not d then
		return false
	end
	for _, robot in mockRobots do
		for slot, partUid in robot.Parts do
			if partUid == uid then
				robot.Parts[slot] = nil
			end
		end
	end
	for _, robot in mockRobots do
		if robot.Id == robotId then
			robot.Parts[d.Slot] = uid
		end
	end
	changed:Fire("Robots")
	return true
end

-- Combat_UnequipPart (Person 2).
function GameData.RequestUnequip(robotId: string, slot: string): boolean
	if not MOCK_ENABLED then
		return false
	end
	for _, robot in mockRobots do
		if robot.Id == robotId then
			robot.Parts[slot] = nil
		end
	end
	changed:Fire("Robots")
	return true
end

-- Machine purchase (Person 4). Yields until the server answers with what was ACTUALLY awarded.
-- MOCK: rolls locally in Studio so the reveal can be tested. A real build must use the
-- server's result, because the reveal shows exactly what it is given.
function GameData.RequestOpenMachine(machineId: string): (boolean, RevealResult?)
	if not MOCK_ENABLED or machineId ~= MOCK_MACHINE.Id then
		return false, nil
	end
	if mockCurrencies.Scrap < MOCK_MACHINE.Price.Amount then
		return false, nil
	end
	mockCurrencies.Scrap -= MOCK_MACHINE.Price.Amount
	task.wait(0.3) -- pretend network latency
	local roll = math.random() * 100
	local pickedId = MOCK_MACHINE.Odds[1].DefinitionId
	for _, entry in MOCK_MACHINE.Odds do
		roll -= entry.Percent
		if roll <= 0 then
			pickedId = entry.DefinitionId
			break
		end
	end
	local variants = { "Golden", "Frozen", "Void", "Overcharged" }
	local variant: string? = if math.random() < 0.4 then variants[math.random(1, #variants)] else nil
	mockGrant(pickedId, variant)
	changed:Fire("Inventory")
	changed:Fire("Currencies")
	return true, { DefinitionId = pickedId, Variant = variant }
end

return GameData
