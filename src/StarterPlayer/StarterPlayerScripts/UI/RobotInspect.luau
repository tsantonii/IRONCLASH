--!strict
--[[
	RobotInspect
	Owner: Person 3 (World, UI and Events)

	The panel that opens when somebody's robot is clicked (World/Companions): the robot itself, its name,
	power and fighting style, and every part it wears with its rarity, finish, level and condition.

	  RobotInspect.Open(player, showcase)      showcase: Services/RobotShowcase
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Lib.Ui)
local PartIcon = require(script.Parent.Components.PartIcon)
local PartAbility = require(script.Parent.Components.PartAbility)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Components = require(ReplicatedStorage.Config.Components) :: any
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local Controllers = require(ReplicatedStorage.Config.Controllers)

local Theme = Ui.Theme
local P = Ui.P

local RobotInspect = {}

local statsWanted = Instance.new("BindableEvent")
RobotInspect.StatsWanted = statsWanted.Event -- (Player): the "Stats" button was pressed

local gui: ScreenGui? = nil

function RobotInspect.Close()
	if gui then
		gui:Destroy()
		gui = nil
	end
end

function RobotInspect.Open(player: Player, show: any)
	RobotInspect.Close()
	SoundKit.Play("Click")
	local screen = Ui.screenGui("IRONCLASH_Inspect", 8)
	gui = screen
	Ui.attachScale(screen)
	local panel = Ui.panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.9, 0, 0.8, 0), BackgroundColor3 = P.Steel900, BackgroundTransparency = 0, Active = true, Parent = screen })
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(720, 500), Parent = panel })
	Ui.label({ Text = show.Name or "Robot", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Title, Position = UDim2.fromOffset(18, 12), Size = UDim2.new(1, -90, 0, 0), Parent = panel })
	local facts = { player.DisplayName .. "'s robot" }
	if show.Power then
		table.insert(facts, "Power " .. Ui.formatNumber(show.Power))
	end
	local style = show.Style and CombatConfig.Styles[show.Style]
	if style then
		table.insert(facts, style.DisplayName)
	end
	local controller = show.Controller and Controllers.List[show.Controller]
	if controller then
		table.insert(facts, string.format("%s +%d%%", controller.Name, controller.Buff * 100 + 0.5))
	end
	Ui.label({ Text = table.concat(facts, "  ·  "), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small + 1, TextColor3 = P.ElectricBlue, Position = UDim2.fromOffset(18, 46), Size = UDim2.new(1, -90, 0, 0), Parent = panel })
	Ui.button({ Text = "X", Font = Theme.Fonts.Display, TextSize = 18, Sound = "Cancel", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(42, 42), Parent = panel }, "Danger").Activated:Connect(RobotInspect.Close)

	Ui.button({ Text = "📊 Stats", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -62, 0, 12), Size = UDim2.fromOffset(104, 42), Parent = panel }, "Primary").Activated:Connect(function()
		RobotInspect.Close()
		statsWanted:Fire(player)
	end)

	local picture = PartIcon.robot({ Position = UDim2.fromOffset(18, 78), Size = UDim2.new(0.4, -18, 1, -96), Parent = panel }, show.Parts, {})
	Ui.stroke(picture, P.Steel600, 1.5)
	local list = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.new(0.4, 12, 0, 78), Size = UDim2.new(0.6, -24, 1, -96), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, Parent = panel })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3), Parent = list })
	Ui.list(list, Enum.FillDirection.Vertical, 7)
	for i, category in Components.Categories do
		local part = show.Parts[category]
		local row = Ui.make("Frame", { BackgroundColor3 = P.Steel800, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 68), LayoutOrder = i, Parent = list })
		Ui.corner(row, 8)
		local definition = part and Components.Definitions[part.DefinitionId]
		if not definition then
			Ui.label({ Text = category .. ": empty", TextColor3 = P.Steel400, Position = UDim2.fromOffset(12, 24), Parent = row })
			continue
		end
		local rarity = Theme.GetRarity(part.Rarity)
		Ui.styleWith(Ui.stroke(row, rarity.Color, 1.5), rarity)
		PartIcon.part({ Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(56, 56), Parent = row }, part)
		Ui.label({ Text = definition.DisplayName, Font = Theme.Fonts.Display, Position = UDim2.fromOffset(72, 8), Size = UDim2.new(1, -80, 0, 20), AutomaticSize = Enum.AutomaticSize.None, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
		local words = { part.Rarity }
		for _, look in { part.Mutation or "None", part.Variant or "Standard" } do
			if look ~= "None" and look ~= "Standard" then
				table.insert(words, look)
			end
		end
		if part.Tag then
			table.insert(words, part.Tag)
		end
		Ui.label({ Text = table.concat(words, "  ·  "), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextColor3 = if part.Rarity == "Secret" then P.White else rarity.Color, Position = UDim2.fromOffset(72, 28), Size = UDim2.new(1, -80, 0, 0), Parent = row })
		local ability = PartAbility.of(part.DefinitionId)
		Ui.label({ Text = string.format("%s  ·  Level %d  ·  Condition %d%s", category, part.Level or 0, part.Condition or 100, if ability then "  ·  " .. ability.Name else ""), TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Steel400, Position = UDim2.fromOffset(72, 47), Size = UDim2.new(1, -80, 0, 0), Parent = row })
	end
end

return RobotInspect
