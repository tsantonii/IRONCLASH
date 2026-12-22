--!strict
-- Royal Decree: the opponent holds back: their punches do less damage for a while.
local def = {}
def.Id = "RoyalDecree"
function def.Check(battle: any, self: any, enemy: any): boolean
	return not enemy:HasBuff("RoyalDecree") and (self.Health < self.Stats.MaxHealth * 0.9 or battle.Now > 6)
end
function def.Activate(battle: any, _self: any, enemy: any, cfg: any)
	battle:AddBuff(enemy, "RoyalDecree", cfg.DebuffSeconds, { DamageMult = cfg.EnemyDamageMult })
end
return def
