--!strict
-- Seismic Slam: shakes the ring. Can't be blocked, always staggers, and drains some energy.
local def = {}
def.Id = "SeismicSlam"
function def.Check(_battle: any, _self: any, _enemy: any): boolean
	return true
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	local hit = battle:Strike(self, enemy, { Kind = "Titan", DamageMult = cfg.DamageMult, Unblockable = true, AlwaysStagger = true, Heavy = true, Ability = "SeismicSlam" })
	if hit.Result == "Hit" then
		enemy.Energy = math.max(0, enemy.Energy - cfg.EnergyDrain * (1 - enemy.Stats.Resistance))
	end
end
return def
