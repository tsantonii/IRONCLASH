--!strict
--[[
	PartAbility
	Owner: Person 2 (Combat), in Person 3's component style

	What a part does in a fight besides its stats: Systems and Neuroptics parts each bring an ability, Wiring
	parts a passive that is always on (CombatConfig.PartAbilities). Shells and skeletons have none.

	  PartAbility.of(definitionId) -> { Name, Description, Color, Passive }?
	  PartAbility.panel(props, definitionId) -> Frame?     name and description, as tall as it needs
	  PartAbility.ofRobot(visual) -> { ability }           a robot's, in part order
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local Ui = require(script.Parent.Parent.Lib.Ui)
local Theme = Ui.Theme
local P = Ui.P

local PartAbility = {}

export type Ability = { Id: string, Name: string, Description: string, Color: Color3, Passive: boolean }

function PartAbility.of(definitionId: string?): Ability?
	local id = definitionId and CombatConfig.PartAbilities[definitionId]
	if not id then
		return nil
	end
	local passive = CombatConfig.Passives[id]
	local config: any = passive or CombatConfig.Abilities[id]
	return { Id = id, Name = config.DisplayName, Description = config.Description, Color = config.Color, Passive = passive ~= nil }
end

function PartAbility.ofRobot(visual: any): { Ability }
	local list = {}
	for _, category in CombatConfig.Categories do
		local part = visual and visual[category]
		local ability = PartAbility.of(part and part.DefinitionId)
		if ability then
			table.insert(list, ability)
		end
	end
	return list
end

function PartAbility.panel(props: { [string]: any }, definitionId: string): Frame?
	local ability = PartAbility.of(definitionId)
	if not ability then
		return nil
	end
	local frame: Frame = Ui.make("Frame", { Name = "Ability", BackgroundColor3 = P.Steel900, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	Ui.corner(frame, 8)
	Ui.stroke(frame, ability.Color, 1.5, 0.35)
	Ui.padding(frame, 8)
	Ui.list(frame, Enum.FillDirection.Vertical, 2)
	Ui.label({ Text = if ability.Passive then "PASSIVE · ALWAYS ON" else "ABILITY", Font = Theme.Fonts.Heading, TextSize = 11, TextColor3 = P.Steel400, LayoutOrder = 1, Parent = frame })
	Ui.label({ Text = ability.Name, Font = Theme.Fonts.Display, TextSize = 16, TextColor3 = ability.Color, LayoutOrder = 2, Parent = frame })
	Ui.label({ Text = ability.Description, TextSize = Theme.TextSize.Small, TextColor3 = P.White, TextWrapped = true, LayoutOrder = 3, Parent = frame })
	for key, value in props do
		(frame :: any)[key] = value
	end
	return frame
end

return PartAbility
