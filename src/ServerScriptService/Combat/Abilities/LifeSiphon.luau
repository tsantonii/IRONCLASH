--!strict
-- Life Siphon: a strike that gives part of its damage back as health.
local def = {}
def.Id = "LifeSiphon"
function def.Check(_battle: any, self: any, _enemy: any, cfg: any): boolean
	return self.Health / self.Stats.MaxHealth < cfg.HealthBelow
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	local hit = battle:Strike(self, enemy, { Kind = "Inferno", DamageMult = cfg.DamageMult, Unblockable = true, AbilityDamage = true, Theme = "Bio", Ability = "LifeSiphon" })
	if hit.Damage > 0 and self.Health > 0 then
		battle:Heal(self, hit.Damage * cfg.HealShare)
	end
end
return def
