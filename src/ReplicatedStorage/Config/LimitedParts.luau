--!strict
--[[
	Config.LimitedParts
	Owner: Person 1 (Core)

	Which limited parts the Limited Press can drop right now. The clock decides, so every server and every
	client agrees without asking anyone: rotation = floor(now / RotationSeconds).

	  LimitedParts.at(now) -> { Index, EndsAt, Title, Parts = { DefinitionId } }
	  LimitedParts.next(now) -> the same, for the rotation after this one
]]

local LimitedParts = {}

LimitedParts.RotationSeconds = 8 * 60 * 60

-- Shown in this order, then from the top again. Every part must be marked Limited in Config.Components.
LimitedParts.Rotations = {
	{ Title = "Obsidian Core", Parts = { "Systems_Obsidian", "Neuroptics_Obsidian", "Wiring_Obsidian" } },
	{ Title = "Sunforged Armor", Parts = { "Shell_Solar", "Skeleton_Solar", "Systems_Solar" } },
	{ Title = "Night Watch", Parts = { "Shell_Obsidian", "Skeleton_Obsidian", "Neuroptics_Obsidian" } },
	{ Title = "Solar Flare", Parts = { "Neuroptics_Solar", "Wiring_Solar", "Systems_Solar" } },
	{ Title = "Eclipse", Parts = { "Shell_Obsidian", "Neuroptics_Solar", "Systems_Obsidian", "Skeleton_Solar" } },
}

function LimitedParts.at(now: number): any
	local index = math.floor(now / LimitedParts.RotationSeconds)
	local rotation = LimitedParts.Rotations[index % #LimitedParts.Rotations + 1]
	return { Index = index, EndsAt = (index + 1) * LimitedParts.RotationSeconds, Title = rotation.Title, Parts = rotation.Parts }
end

function LimitedParts.next(now: number): any
	return LimitedParts.at(now + LimitedParts.RotationSeconds)
end

return LimitedParts
