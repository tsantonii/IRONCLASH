--!strict
-- Phase Shift: much harder to hit for a few seconds.
local def = {}
def.Id = "PhaseShift"
function def.Check(_battle: any, self: any, _enemy: any): boolean
	return not self:HasBuff("PhaseShift")
end
function def.Activate(battle: any, self: any, _enemy: any, cfg: any)
	battle:AddBuff(self, "PhaseShift", cfg.Duration, { EvasionAdd = cfg.EvasionAdd })
end
return def
