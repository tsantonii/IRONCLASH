--!strict
--[[
	RobotsBulk: selling or salvaging many parts at once, on the Robots screen
	Owner: Person 3 (World, UI and Events)

	Takes the place of the details panel while the player picks parts in the list: a button for every rarity that is on
	show (all of it, or none of it), and the pinned bar with the exact total for each. The totals are PartMath's, the
	server's own numbers. Parts worth 0 Credits can only be salvaged: they count for Salvage, not for Sell, and a line under
	the count says how many there are. Which parts may be picked, and the questions before anything is sold, are the screen's.

	  local bulk = RobotsBulk.new(parent, { Rarity(rarity), All(), Clear(), Sell(), Salvage() })
	  bulk.Frame
	  bulk.Render(pickable, picked)     pickable = the items on show that may be picked, picked = those that are
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ActionButton = require(script.Parent.Parent.Components.ActionButton)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local Rarities = require(ReplicatedStorage.Config.Rarities) :: any

local Theme = Ui.Theme
local P = Ui.P

local RobotsBulk = {}

export type Callbacks = { Rarity: (string) -> (), All: () -> (), Clear: () -> (), Sell: () -> (), Salvage: () -> () }

local BAR = 68

function RobotsBulk.new(parent: Instance, callbacks: Callbacks): any
	local frame = Ui.make("Frame", { Name = "PickTools", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = parent })
	local count = Ui.label({ Name = "Count", Text = "", Font = Theme.Fonts.Display, TextSize = 20, TextWrapped = false, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -200, 0, 44), Parent = frame })
	local note = Ui.label({ Name = "Note", Text = "", TextSize = 14, TextColor3 = P.Gold, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(12, 33), Size = UDim2.new(1, -200, 0, 18), Visible = false, Parent = frame })
	local tools = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(180, 44), Parent = frame })
	Ui.list(tools, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right)
	for i, tool in { { "PickAll", "Pick all", callbacks.All }, { "Clear", "Clear", callbacks.Clear } } :: { any } do
		Ui.button({ Name = tool[1], Text = tool[2], TextSize = 15, LayoutOrder = i, Size = UDim2.fromOffset(84, 44), Parent = tools }, "Ghost").Activated:Connect(tool[3])
	end
	local list = Ui.make("ScrollingFrame", { Name = "Rarities", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, 0, 1, -58 - BAR - 4), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, ScrollBarImageColor3 = P.Steel600, Parent = frame })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 2), Parent = list })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / 3, -4, 0, 44), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	local none = Ui.label({ Text = "Nothing here to sell or salvage.", TextSize = 15, TextColor3 = P.Steel400, Position = UDim2.fromOffset(12, 64), Size = UDim2.new(1, -24, 0, 0), Visible = false, Parent = frame })

	type Chip = { Button: TextButton, Stroke: UIStroke, Count: TextLabel }
	local chips: { [string]: Chip } = {}
	for i, rarity in Rarities.Order do
		local color = ItemCard.color(rarity)
		local button = Ui.make("TextButton", { Name = rarity, Text = "", AutoButtonColor = true, BackgroundColor3 = P.Steel700, BorderSizePixel = 0, LayoutOrder = i, Visible = false, Parent = list })
		Ui.corner(button, 8)
		Ui.sounds(button)
		Ui.label({ Text = rarity, Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = color, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(10, 5), Size = UDim2.new(1, -14, 0, 17), Parent = button })
		chips[rarity] = {
			Button = button,
			Stroke = Ui.stroke(button, color, 2),
			Count = Ui.label({ Text = "", TextSize = 13, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(10, 23), Size = UDim2.new(1, -14, 0, 16), Parent = button }),
		}
		button.Activated:Connect(function()
			callbacks.Rarity(rarity)
		end)
	end

	local bar = Ui.make("Frame", { Name = "Actions", BackgroundColor3 = P.Steel800, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, BAR), Parent = frame })
	Ui.corner(bar, 10)
	local sell = ActionButton.new({ Name = "SellPicked", TextSize = 18, Position = UDim2.fromOffset(8, 8), Size = UDim2.new(0.5, -11, 1, -16), Parent = bar }, "Primary", "Credits", callbacks.Sell)
	local salvage = ActionButton.new({ Name = "SalvagePicked", TextSize = 18, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.new(0.5, -11, 1, -16), Parent = bar }, "Accent", "Scrap", callbacks.Salvage)

	local bulk = { Frame = frame }
	function bulk.Render(pickable: { GameData.Item }, picked: { GameData.Item })
		local total: { [string]: number }, on: { [string]: number } = {}, {}
		local isPicked: { [string]: boolean } = {}
		local scrap, credits, unsellable = 0, 0, 0
		for _, item in picked do
			isPicked[item.Uid] = true
			scrap += PartMath.salvageValue(item.Raw)
			local worth = PartMath.sellValue(item.Raw)
			credits += worth
			unsellable += if worth > 0 then 0 else 1
		end
		for _, item in pickable do
			total[item.Rarity] = (total[item.Rarity] or 0) + 1
			if isPicked[item.Uid] then
				on[item.Rarity] = (on[item.Rarity] or 0) + 1
			end
		end
		for rarity, chip in chips do
			local all, some = total[rarity] or 0, on[rarity] or 0
			chip.Button.Visible = all > 0
			chip.Button.BackgroundColor3 = if some > 0 then P.Steel700:Lerp(ItemCard.color(rarity), if some == all then 0.4 else 0.18) else P.Steel700
			chip.Stroke.Transparency = if some > 0 then 0 else 0.65
			chip.Count.Text = if some == all then "✓ all " .. all elseif some > 0 then some .. " of " .. all else all .. (if all == 1 then " part" else " parts")
		end
		none.Visible = #pickable == 0
		count.Text = if #picked == 0 then "Pick parts" else string.format("%d picked", #picked)
		note.Visible = unsellable > 0
		note.Text = unsellable .. " can only be salvaged"
		count.Size = UDim2.new(1, -200, 0, if note.Visible then 26 else 44)
		if #picked == 0 then
			sell.Set("Sell", nil, "")
			salvage.Set("Salvage", nil, "")
			return
		end
		local sellable = #picked - unsellable
		if sellable == 0 then
			sell.Set("Sell", nil, "Salvage only")
		else
			-- The number of parts is on the button when it isn't simply all of them.
			sell.Set(if unsellable > 0 then "Sell " .. sellable else "Sell", credits)
		end
		salvage.Set(if unsellable > 0 then "Salvage " .. #picked else "Salvage", scrap)
	end
	return bulk
end

return RobotsBulk
