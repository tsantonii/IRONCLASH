--!strict
-- CombatServices
-- Owner: Person 2 (Combat). The running combat services, filled in by CombatBootstrap at server start.
-- Other areas use them like this (server-only):
--   local CombatServices = require(game.ServerScriptService.Combat.CombatServices)
--   CombatServices.Battles:SetOnFinished(function(player, outcome) ... end)   -- Person 4: rewards
--   CombatServices.Robots:SetAbilityUnlockCheck(function(player, abilityId) return true end) -- Person 4
--   CombatServices.Robots:GetFighter(player) / :GetProfile(player)
-- Both are nil if Core isn't present (combat idle).
return {
	Robots = nil :: any,
	Battles = nil :: any,
}
