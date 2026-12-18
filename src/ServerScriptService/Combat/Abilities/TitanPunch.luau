--!strict
-- Titan Punch: the next punch becomes a huge strike that always staggers.
local def = {}
def.Id = "TitanPunch"
function def.Check(_battle: any, self: any, _enemy: any): boolean
	return self.Pending == nil
end
function def.Activate(_battle: any, self: any, _enemy: any, cfg: any)
	self.Pending = { Kind = "Titan", DamageMult = cfg.DamageMult, HitBonus = cfg.HitBonus, AlwaysStagger = true, Heavy = true, Ability = "TitanPunch" }
end
return def
