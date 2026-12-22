--!strict
-- Malfunction: nobody knows what the toaster will do. One of three things, picked at random.
local def = {}
def.Id = "Malfunction"
function def.Check(_battle: any, self: any): boolean
	return not self:HasBuff("Malfunction")
end
function def.Activate(battle: any, self: any, enemy: any, cfg: any)
	local roll = battle.Rng:NextInteger(1, 3)
	if roll == 1 then -- fresh toast
		battle:Heal(self, self.Stats.MaxHealth * cfg.HealFraction)
	elseif roll == 2 then -- burnt toast
		battle:Strike(self, enemy, { Kind = "Inferno", DamageMult = cfg.DamageMult, Unblockable = true, AbilityDamage = true, Theme = cfg.Theme, Ability = "Malfunction" })
	else -- stuck on the highest setting
		battle:AddBuff(self, "Malfunction", cfg.HasteSeconds, { IntervalMult = cfg.IntervalMult })
	end
end
return def
