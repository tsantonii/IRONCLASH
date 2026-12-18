--!strict
-- Overdrive: punches much faster for a few seconds. Fires as soon as it's ready.
local def = {}
def.Id = "Overdrive"
function def.Check(_battle: any, self: any, _enemy: any): boolean
	return not self:HasBuff("Overdrive")
end
function def.Activate(battle: any, self: any, _enemy: any, cfg: any)
	battle:AddBuff(self, "Overdrive", cfg.Duration, { IntervalMult = cfg.IntervalMult })
end
return def
