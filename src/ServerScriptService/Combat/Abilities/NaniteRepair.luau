--!strict
-- Nanite Repair: when hurt, repairs part of the damage.
local def = {}
def.Id = "NaniteRepair"
function def.Check(_battle: any, self: any, _enemy: any, cfg: any): boolean
	return self.Health / self.Stats.MaxHealth < cfg.HealthBelow
end
function def.Activate(battle: any, self: any, _enemy: any, cfg: any)
	battle:Heal(self, self.Stats.MaxHealth * cfg.HealFraction)
end
return def
