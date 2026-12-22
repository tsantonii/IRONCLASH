--!strict
-- Rocket Barrage: a volley that can't be dodged, then more rockets landing for a moment.
local def = {}
def.Id = "RocketBarrage"
function def.Check(_battle: any, _self: any, _enemy: any): boolean
	return true
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	local hit = battle:Strike(self, enemy, { Kind = "Inferno", DamageMult = cfg.DamageMult, Unavoidable = true, AbilityDamage = true, Theme = "Fire", Ability = "RocketBarrage" })
	if hit.Result == "Hit" and enemy.Health > 0 then
		battle:AddBurn(enemy, self, hit.Damage * cfg.BurnFraction, cfg.BurnSeconds, "RocketBarrage")
	end
end
return def
