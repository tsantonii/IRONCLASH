--!strict
--[[
	StarterKit
	Owner: Person 4 (Economy and Progression)

	A new player's first machine gives one part. This adds a plain part for every other slot, so they have a whole
	robot to fight with. Given once; with a full inventory it waits until there is room.

	  StarterKit.check(core, player)     call when data changed

	Saved as Progression.StarterKit = true. Players from before it had its own field got it as the old
	"FirstBuild" milestone (Progression.Milestones), so they don't get it again.
]]

local Rewards = require(script.Parent.Rewards)

local KIT = { { Kind = "RobotKit", Rarity = "Common" } }

local StarterKit = {}

function StarterKit.check(core: any, player: any)
	if not core.isLoaded(player) then
		return
	end
	local p = core.area(player, "Progression")
	if p.StarterKit or (p.Milestones and p.Milestones.FirstBuild) or (core.area(player, "Stats").MachinesOpened or 0) < 1 then
		return
	end
	if Rewards.check(core, player, KIT) ~= nil then
		return
	end
	core.update(player, "Progression", function(progression)
		progression.StarterKit = true
		return progression
	end)
	Rewards.grant(core, player, KIT, "StarterKit")
end

return StarterKit
