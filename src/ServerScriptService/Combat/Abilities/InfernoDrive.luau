--!strict
-- Inferno Drive: spends all stored energy on a fiery strike (stronger with more energy) that burns.
-- Ability damage: reduced by Resistance, boosted by the world's Fire theme.
local def = {}
def.Id = "InfernoDrive"
function def.Check(_battle: any, self: any, _enemy: any): boolean
	return self.Energy >= self.Stats.MaxEnergy * 0.8
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	local stored = self.Energy
	self.Energy = 0
	local mult = cfg.BaseMult + stored * cfg.MultPerEnergy
	local hit = battle:Strike(self, enemy, { Kind = "Inferno", DamageMult = mult, Unblockable = true, AbilityDamage = true, Theme = "Fire", Ability = "InfernoDrive" })
	if hit.Result == "Hit" and enemy.Health > 0 then
		battle:AddBurn(enemy, self, hit.Damage * cfg.BurnFraction, cfg.BurnSeconds, "InfernoDrive")
	end
end
return def
