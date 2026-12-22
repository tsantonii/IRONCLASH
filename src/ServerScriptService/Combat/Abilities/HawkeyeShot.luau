--!strict
-- Hawkeye Shot: a perfectly aimed strike. It can't miss and is always critical.
local def = {}
def.Id = "HawkeyeShot"
function def.Check(_battle: any, _self: any, _enemy: any): boolean
	return true
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	battle:Strike(self, enemy, { Kind = "Normal", DamageMult = cfg.DamageMult, Unavoidable = true, Unblockable = true, AlwaysCrit = true, Heavy = true, Ability = "HawkeyeShot" })
end
return def
