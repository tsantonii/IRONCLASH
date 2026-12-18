--!strict
-- Critical Protocol: higher critical chance and damage for a few seconds.
local def = {}
def.Id = "CriticalProtocol"
function def.Check(_battle: any, self: any, _enemy: any): boolean
	return not self:HasBuff("CriticalProtocol")
end
function def.Activate(battle: any, self: any, _enemy: any, cfg: any)
	battle:AddBuff(self, "CriticalProtocol", cfg.Duration, { CritAdd = cfg.CritAdd, CritMultAdd = cfg.CritMultAdd })
end
return def
