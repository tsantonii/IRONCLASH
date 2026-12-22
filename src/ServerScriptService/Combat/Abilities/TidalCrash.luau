--!strict
-- Tidal Crash: a wave that can't be blocked and washes away the opponent's next punch for a moment.
local def = {}
def.Id = "TidalCrash"
function def.Check(battle: any, _self: any, enemy: any): boolean
	return enemy.NextAttack - battle.Now < 0.6 -- just before they swing
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	local hit = battle:Strike(self, enemy, { Kind = "Inferno", DamageMult = cfg.DamageMult, Unblockable = true, AbilityDamage = true, Theme = cfg.Theme, Ability = "TidalCrash" })
	if hit.Damage > 0 and enemy.Health > 0 then
		enemy.NextAttack = math.max(enemy.NextAttack, battle.Now) + cfg.DelaySeconds
		enemy.Pending = nil -- a charged Titan Punch is washed away
	end
end
return def
