--!strict
-- Counterstrike: reactive. Right after a dodge or block, hits back with a strike that can't be avoided.
local def = {}
def.Id = "Counterstrike"
def.Reactive = true
function def.OnDefended(battle: any, self: any, enemy: any, cfg: any)
	battle:Strike(self, enemy, { Kind = "Counter", DamageMult = cfg.DamageMult, Unavoidable = true, Ability = "Counterstrike" })
end
return def
