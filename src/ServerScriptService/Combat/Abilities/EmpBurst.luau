--!strict
-- EMP Burst: when the opponent is about to use an ability (or is charged up), disables their abilities
-- and drains energy. The opponent's Resistance shortens the disable and the drain.
local def = {}
def.Id = "EmpBurst"
function def.Check(battle: any, _self: any, enemy: any): boolean
	if battle.Now < enemy.DisabledUntil or #enemy.Abilities == 0 then
		return false
	end
	return enemy.Energy >= enemy.Stats.MaxEnergy * 0.5 or battle:AbilityReadySoon(enemy, 1.5)
end
function def.Activate(battle: any, _self: any, enemy: any, cfg: any)
	local scale = 1 - enemy.Stats.Resistance
	enemy.DisabledUntil = battle.Now + cfg.DisableSeconds * scale
	enemy.Energy = math.max(0, enemy.Energy - cfg.EnergyDrain * scale)
	enemy.Pending = nil -- a charged Titan Punch is cancelled
end
return def
