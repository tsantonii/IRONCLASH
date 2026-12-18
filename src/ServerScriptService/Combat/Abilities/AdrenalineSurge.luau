--!strict
-- Adrenaline Surge: once per fight at low health, repairs a little and fights harder.
local def = {}
def.Id = "AdrenalineSurge"
def.OncePerBattle = true
function def.Check(_battle: any, self: any, _enemy: any, cfg: any): boolean
	return self.Health / self.Stats.MaxHealth < cfg.HealthBelow
end
function def.Activate(battle: any, self: any, _enemy: any, cfg: any)
	battle:Heal(self, self.Stats.MaxHealth * cfg.HealFraction)
	battle:AddBuff(self, "AdrenalineSurge", cfg.Duration, { DamageMult = cfg.DamageMult, IntervalMult = cfg.IntervalMult })
end
return def
