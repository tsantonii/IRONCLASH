--!strict
--[[
	RobotInspect
	Owner: Person 3 (World, UI and Events)

	The panel that opens when somebody's robot is clicked (World/Companions): the robot itself, its name,
	power and fighting style, and every part it wears with its rarity, finish, level and condition. "Player stats"
	opens the owner's card on the Players screen.

	  RobotInspect.Open(player, showcase)      showcase: Services/RobotShowcase
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Lib.Ui)
local ScreenKit = require(script.Parent.Lib.ScreenKit)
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
	local panel = Ui.panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.92, 0, 0.88, 0), BackgroundColor3 = P.Steel900, BackgroundTransparency = 0, Active = true, Parent = screen })
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(860, 560), Parent = panel })
	Ui.padding(panel, 14)
	ScreenKit.text({ Text = show.Name or "Robot", Font = Theme.Fonts.Display, TextSize = 26, Size = UDim2.new(1, -56, 0, 32), Parent = panel })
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
	ScreenKit.text({ Text = table.concat(facts, "   ·   "), Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = P.ElectricBlue, Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, -56, 0, 20), Parent = panel })
	Ui.button({ Name = "Close", Text = "X", Font = Theme.Fonts.Display, TextSize = 18, Sound = "Cancel", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(46, 46), Parent = panel }, "Ghost").Activated:Connect(RobotInspect.Close)

	Ui.button({ Name = "Stats", Text = "Player stats", TextSize = 18, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(0.4, -8, 0, 52), Parent = panel }, "Primary").Activated:Connect(function()
		RobotInspect.Close()
		statsWanted:Fire(player)
	end)
	local picture = PartIcon.robot({ Position = UDim2.fromOffset(0, 62), Size = UDim2.new(0.4, -8, 1, -124), Parent = panel }, show.Parts, {})
	Ui.stroke(picture, P.Steel600, 1.5)
	local list = ScreenKit.scroll({ Position = UDim2.new(0.4, 2, 0, 59), Size = UDim2.new(0.6, 6, 1, -59), Parent = panel }, 8)
	for i, category in Components.Categories do
		local part = show.Parts[category]
		local row = Ui.make("Frame", { Name = category, BackgroundColor3 = P.Steel800, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 74), LayoutOrder = i, Parent = list })
		Ui.corner(row, 8)
		local definition = part and Components.Definitions[part.DefinitionId]
		if not definition then
			ScreenKit.text({ Text = category .. ": empty", TextColor3 = P.Steel400, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 1, 0), Parent = row })
			continue
		end
		local rarity = Theme.GetRarity(part.Rarity)
		Ui.styleWith(Ui.stroke(row, rarity.Color, 1.5), rarity)
		PartIcon.part({ Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(62, 62), Parent = row }, part)
		ScreenKit.text({ Text = definition.DisplayName, Font = Theme.Fonts.Display, TextSize = 17, Position = UDim2.fromOffset(78, 7), Size = UDim2.new(1, -86, 0, 22), Parent = row })
		local words = { part.Rarity }
		for _, look in { part.Mutation or "None", part.Variant or "Standard" } do
			if look ~= "None" and look ~= "Standard" then
				table.insert(words, look)
			end
		end
		if part.Tag then
			table.insert(words, part.Tag)
		end
		Ui.styleWith(ScreenKit.text({ Text = table.concat(words, "  ·  "), Font = Theme.Fonts.Heading, TextSize = 15, Position = UDim2.fromOffset(78, 28), Size = UDim2.new(1, -86, 0, 19), Parent = row }), rarity)
		local ability = PartAbility.of(part.DefinitionId)
		ScreenKit.text({ Text = string.format("Level %d  ·  Condition %d%%%s", part.Level or 0, part.Condition or 100, if ability then "  ·  " .. ability.Name else ""), TextSize = 14, TextColor3 = P.Steel400, Position = UDim2.fromOffset(78, 48), Size = UDim2.new(1, -86, 0, 18), Parent = row })
	end
end

return RobotInspect