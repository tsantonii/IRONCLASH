--!strict
-- Omega Crush: a heavy strike that cracks the armour: the opponent takes more damage for a while.
local def = {}
def.Id = "OmegaCrush"
function def.Check(_battle: any, _self: any, enemy: any): boolean
	return not enemy:HasBuff("OmegaCrush")
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	local hit = battle:Strike(self, enemy, { Kind = "Titan", DamageMult = cfg.DamageMult, Heavy = true, Ability = "OmegaCrush" })
	if hit.Damage > 0 and enemy.Health > 0 then
		battle:AddBuff(enemy, "OmegaCrush", cfg.DebuffSeconds, { IncomingMult = cfg.EnemyIncomingMult })
	end
end
return def
