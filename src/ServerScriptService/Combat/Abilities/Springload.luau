--!strict
-- Springload: wound tighter every time, so each use hits harder than the last.
local def = {}
def.Id = "Springload"
function def.Check(_battle: any, _self: any, _enemy: any): boolean
	return true
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	local turns = self.Springs or 0
	self.Springs = math.min(turns + 1, cfg.MaxTurns)
	battle:Strike(self, enemy, { Kind = "Titan", DamageMult = cfg.DamageMult + cfg.MultPerTurn * turns, Heavy = true, Ability = "Springload" })
end
return def
