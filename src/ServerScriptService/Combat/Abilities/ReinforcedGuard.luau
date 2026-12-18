--!strict
-- Reinforced Guard: when hurt, takes much less damage for a few seconds.
local def = {}
def.Id = "ReinforcedGuard"
function def.Check(_battle: any, self: any, _enemy: any, cfg: any): boolean
	return self.Health / self.Stats.MaxHealth < cfg.HealthBelow and not self:HasBuff("ReinforcedGuard")
end
function def.Activate(battle: any, self: any, _enemy: any, cfg: any)
	battle:AddBuff(self, "ReinforcedGuard", cfg.Duration, { IncomingMult = cfg.IncomingMult })
end
return def
