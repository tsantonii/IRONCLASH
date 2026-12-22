--!strict
-- Passives
-- Owner: Person 2 (Combat)
-- The always-on ability of a Wiring part. Balance numbers and names: CombatConfig.Passives; which part has
-- which: CombatConfig.PartAbilities. They cost no energy and nothing switches them off. Each may have:
--   Init(battle, self, enemy, cfg)               once, when both fighters are ready
--   Tick(battle, self, enemy, cfg)               every simulation step
--   OnLanded(battle, self, enemy, cfg, damage)   after self's strike did damage
--   OnHurt(battle, self, enemy, cfg, damage)     after a strike did damage to self
--   OnAbility(battle, self, enemy, cfg)          after self used an ability

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)

local Passives = {}

local registry: { [string]: any } = {
	SteadyCurrent = {
		Init = function(battle: any, self: any, _enemy: any, cfg: any)
			battle:AddBuff(self, "SteadyCurrent", math.huge, { RegenMult = cfg.RegenMult })
		end,
	},
	HotSwap = {
		OnAbility = function(battle: any, self: any, _enemy: any, cfg: any)
			battle:AddBuff(self, "HotSwap", cfg.Seconds, { IntervalMult = cfg.IntervalMult })
		end,
	},
	QuickStep = {
		Init = function(battle: any, self: any, _enemy: any, cfg: any)
			battle:AddBuff(self, "QuickStep", math.huge, { EvasionAdd = cfg.EvasionAdd })
		end,
	},
	StaticArmor = {
		OnHurt = function(battle: any, self: any, enemy: any, cfg: any, damage: number)
			battle:Jolt(self, enemy, damage * cfg.ReturnShare, "StaticArmor")
		end,
	},
	Bloodcurrent = {
		OnLanded = function(battle: any, self: any, _enemy: any, cfg: any, damage: number)
			battle:Heal(self, damage * cfg.HealShare)
		end,
	},
	SolarCharge = {
		Tick = function(battle: any, self: any, _enemy: any, cfg: any)
			local low = self.Health / self.Stats.MaxHealth < cfg.HealthBelow
			if low and not self:HasBuff("SolarCharge") then
				battle:AddBuff(self, "SolarCharge", math.huge, { DamageMult = cfg.DamageMult })
			end
		end,
	},
	ChainLightning = {
		OnLanded = function(battle: any, self: any, enemy: any, cfg: any)
			self.Charge = (self.Charge or 0) + 1
			if self.Charge >= cfg.EveryHits then
				self.Charge = 0
				battle:Jolt(self, enemy, self.Stats.Damage * cfg.DamageMult * (1 - enemy.Stats.Resistance), "ChainLightning")
			end
		end,
	},
	Permafrost = {
		Init = function(battle: any, _self: any, enemy: any, cfg: any)
			battle:AddBuff(enemy, "Permafrost", math.huge, { IntervalMult = cfg.EnemyIntervalMult })
		end,
	},
	Regrowth = {
		Tick = function(battle: any, self: any, _enemy: any, cfg: any)
			battle:Heal(self, self.Stats.MaxHealth * cfg.HealPerSecond * battle.Dt)
		end,
	},
}

for id in CombatConfig.Passives do
	assert(registry[id], "CombatConfig.Passives." .. id .. " has no logic in Combat.Passives")
end

function Passives.Get(id: string?): any
	return if id then registry[id] else nil
end

function Passives.Exists(id: any): boolean
	return type(id) == "string" and registry[id] ~= nil
end

return Passives
