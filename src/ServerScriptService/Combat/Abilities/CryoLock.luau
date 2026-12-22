--!strict
-- Cryo Lock: a freezing strike that slows the opponent's punches. Their Resistance shortens it.
local def = {}
def.Id = "CryoLock"
function def.Check(_battle: any, _self: any, enemy: any): boolean
	return not enemy:HasBuff("CryoLock")
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	local hit = battle:Strike(self, enemy, { Kind = "Inferno", DamageMult = cfg.DamageMult, Unblockable = true, AbilityDamage = true, Theme = cfg.Theme, Ability = "CryoLock" })
	if hit.Damage > 0 and enemy.Health > 0 then
		battle:AddBuff(enemy, "CryoLock", cfg.DebuffSeconds * (1 - enemy.Stats.Resistance), { IntervalMult = cfg.EnemyIntervalMult })
	end
end
return def
