--!strict
-- Berserk Protocol: hits much harder for a few seconds, but takes more damage too.
local def = {}
def.Id = "BerserkProtocol"
function def.Check(_battle: any, self: any, _enemy: any): boolean
	return not self:HasBuff("BerserkProtocol")
end
function def.Activate(battle: any, self: any, _enemy: any, cfg: any)
	battle:AddBuff(self, "BerserkProtocol", cfg.Duration, { DamageMult = cfg.DamageMult, IncomingMult = cfg.IncomingMult })
end
return def
