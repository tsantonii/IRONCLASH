--!strict
-- CombatTypes
-- Owner: Person 2 (Combat)
-- Shared Luau types for combat modules, matching SHARED_CONTRACTS.md section 8.
-- This module holds types only; requiring it returns an empty table.

export type SlotName = "Head" | "Torso" | "Arms" | "Legs"
export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic"
export type StatName = "Health" | "Power" | "Defense" | "Speed"

export type RobotStats = {
	Health: number,
	Power: number,
	Defense: number,
	Speed: number,
}

-- One entry of the component definitions table in ReplicatedStorage.Config (section 8.5).
export type ComponentDefinition = {
	Id: string,
	DisplayName: string,
	Slot: SlotName,
	Rarity: Rarity,
	Stats: { [string]: number },
	ModelRef: string?,
}

export type Side = "A" | "B"

-- One punch in a simulated match, in time order. Used later for animations and spectating.
export type MatchEvent = {
	Time: number, -- simulated seconds since the match started
	Attacker: Side,
	Missed: boolean, -- true = the punch missed and Damage is 0
	Damage: number,
	TargetHealth: number, -- target's health after this punch (never below 0)
}

export type MatchResult = {
	Winner: Side | "Draw",
	EndReason: "KO" | "Decision" | "Draw",
	Duration: number,
	Events: { MatchEvent },
	StartHealth: { A: number, B: number }, -- each robot's full health, for health bars
	FinalHealth: { A: number, B: number },
}

return {}
