--!strict
-- Nightmare: the opponent sees ghosts: they miss more and recharge slowly.
local def = {}
def.Id = "Nightmare"
function def.Check(_battle: any, _self: any, enemy: any): boolean
	return not enemy:HasBuff("Nightmare")
end
function def.Activate(battle: any, _self: any, enemy: any, cfg: any)
	battle:AddBuff(enemy, "Nightmare", cfg.DebuffSeconds, { HitAdd = cfg.EnemyHitAdd, RegenMult = cfg.EnemyRegenMult })
end
return def
