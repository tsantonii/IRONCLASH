--!strict
-- CombatTypes
-- Owner: Person 2 (Combat). Shared Luau types for combat modules. Types only; requiring it returns {}.

export type Side = "A" | "B"

-- The "Robots" area of player data (written only by RobotService through PlayerDataService.Update).
export type RobotEntry = {
	Name: string,
	Style: string,
	Abilities: { string },
}
export type RobotsArea = {
	Version: number,
	Robots: { [string]: RobotEntry }, -- keyed by loadout index as a string ("1", "2", ...)
	Pve: { Cleared: number }, -- highest PvE level beaten
	Pvp: { Rating: number, Peak: number, Games: number, Wins: number, Losses: number, Draws: number },
}

-- One entry of a battle's event log. Health and Energy are both fighters' values after the event.
export type BattleEvent = {
	T: number,
	Type: "Attack" | "Ability" | "Burn" | "Mechanic" | "KO",
	Actor: Side,
	Target: Side?,
	Kind: string?, -- Attack: Normal, Combo, Counter, Titan, Inferno
	Result: string?, -- Attack: Hit, Miss, Dodge, Block
	Damage: number?,
	Crit: boolean?,
	Stagger: boolean?,
	Heavy: boolean?,
	Ability: string?,
	Mechanic: string?,
	Phase: string?,
	Health: { A: number, B: number },
	Energy: { A: number, B: number },
}

export type BattleResult = {
	Winner: Side | "Draw",
	EndReason: "KO" | "Decision" | "Draw",
	Duration: number,
	Seed: number,
	Events: { BattleEvent },
	StartHealth: { A: number, B: number },
	FinalHealth: { A: number, B: number },
	MaxEnergy: { A: number, B: number },
	Totals: { A: { [string]: number }, B: { [string]: number } },
}

return {}
