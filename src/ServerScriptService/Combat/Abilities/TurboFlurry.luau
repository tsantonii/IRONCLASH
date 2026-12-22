--!strict
-- Turbo Flurry: a short blur of light, very fast punches.
local def = {}
def.Id = "TurboFlurry"
function def.Check(_battle: any, self: any): boolean
	return not self:HasBuff("TurboFlurry") and self.Pending == nil
end
function def.Activate(battle: any, self: any, _enemy: any, cfg: any)
	battle:AddBuff(self, "TurboFlurry", cfg.Duration, { IntervalMult = cfg.IntervalMult, DamageMult = cfg.DamageMult })
	self.NextAttack = math.min(self.NextAttack, battle.Now + 0.1) -- starts right away
end
return def
