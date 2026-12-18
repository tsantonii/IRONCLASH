--!strict
-- Abilities (registry)
-- Owner: Person 2 (Combat)
-- Every child ModuleScript is one ability. To add an ability:
--   1. add its balance numbers and presentation to CombatConfig.Abilities[Id]
--   2. add a module here returning { Id, Check?, Activate?, OnDefended?, Reactive?, OncePerBattle? }
-- The engine never needs to change.
--
-- Hooks (all receive the battle, the user's fighter state, the opponent's, and the config entry):
--   Check(battle, self, enemy, cfg) -> boolean   fire now? (ready, energy and disable are checked first)
--   Activate(battle, self, enemy, cfg)           do the effect
--   OnDefended(battle, self, enemy, cfg)         reactive: runs right after self dodges or blocks
-- Battle API for abilities: battle.Now, battle:AddBuff, battle:Strike, battle:Heal, battle:AddBurn,
-- battle:AbilityReadySoon, fighter:HasBuff, fighter.Health/.Energy/.Stats/.Pending/.DisabledUntil.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)

local Abilities = {}

local registry: { [string]: any } = {}

for _, child in script:GetChildren() do
	if child:IsA("ModuleScript") then
		local def = require(child) :: any
		assert(type(def) == "table" and def.Id == child.Name, "Ability module " .. child.Name .. " must return { Id = \"" .. child.Name .. "\" }")
		assert(CombatConfig.Abilities[def.Id], "Ability " .. def.Id .. " has no CombatConfig.Abilities entry")
		assert(def.Reactive and def.OnDefended or (def.Check and def.Activate), "Ability " .. def.Id .. " needs Check+Activate or Reactive+OnDefended")
		registry[def.Id] = def
	end
end

for id in CombatConfig.Abilities do
	assert(registry[id], "CombatConfig.Abilities." .. id .. " has no module in Combat.Abilities")
end

function Abilities.Get(id: string): any
	return registry[id]
end

function Abilities.Exists(id: any): boolean
	return type(id) == "string" and registry[id] ~= nil
end

function Abilities.Ids(): { string }
	local ids = {}
	for id in registry do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

return Abilities
