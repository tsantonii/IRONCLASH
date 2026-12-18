--!strict
-- Mechanics
-- Owner: Person 2 (Combat)
-- Special rules for opponents, mostly bosses, so boss fights feel different. Balance numbers are in
-- CombatConfig.Mechanics. Each entry may have:
--   Init(battle, self, cfg)  once at the start
--   Tick(battle, self, cfg)  every simulation step
-- A mechanic that triggers records a "Mechanic" event so the presentation can announce it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)

local Mechanics = {}

local registry: { [string]: any } = {
	ArmoredPhase = {
		Init = function(battle: any, self: any, cfg: any)
			battle:AddBuff(self, "ArmoredPhase", math.huge, { IncomingMult = cfg.IncomingMult })
		end,
		Tick = function(battle: any, self: any, cfg: any)
			if self:HasBuff("ArmoredPhase") and self.Health / self.Stats.MaxHealth < cfg.HealthAbove then
				battle:RemoveBuff(self, "ArmoredPhase")
				battle:RecordMechanic(self, "ArmoredPhase", "Ended")
			end
		end,
	},
	Enrage = {
		Tick = function(battle: any, self: any, cfg: any)
			if not self.Used.Enrage and battle.Now >= cfg.After then
				self.Used.Enrage = true
				battle:AddBuff(self, "Enrage", math.huge, { DamageMult = cfg.DamageMult, IntervalMult = cfg.IntervalMult })
				battle:RecordMechanic(self, "Enrage", "Started")
			end
		end,
	},
	SecondWind = {
		Tick = function(battle: any, self: any, cfg: any)
			if not self.Used.SecondWind and self.Health > 0 and self.Health / self.Stats.MaxHealth < cfg.HealthBelow then
				self.Used.SecondWind = true
				battle:Heal(self, self.Stats.MaxHealth * cfg.HealFraction)
				battle:RecordMechanic(self, "SecondWind", "Started")
			end
		end,
	},
	Overcharged = {
		Init = function(battle: any, self: any, cfg: any)
			self.Energy = self.Stats.MaxEnergy
			battle:AddBuff(self, "Overcharged", math.huge, { RegenMult = cfg.RegenMult })
		end,
	},
}

for id in CombatConfig.Mechanics do
	assert(registry[id], "CombatConfig.Mechanics." .. id .. " has no logic in Combat.Mechanics")
end

function Mechanics.Get(id: string): any
	return registry[id]
end

function Mechanics.Exists(id: any): boolean
	return type(id) == "string" and registry[id] ~= nil
end

return Mechanics
