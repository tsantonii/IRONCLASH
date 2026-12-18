--!strict
--[[
	Collection index
	Owner: Person 3 (World, UI and Events)

	Every component definition grouped by slot, discovered ones shown in full
	(coloured by the best rarity found so far, from Core's Collection data)
	and undiscovered ones as "???", with overall progress.
	(Collection rewards are Person 4's; this screen only displays progress.)
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Collection" }

local scroll: ScrollingFrame
local progressFill: Frame
local progressText: TextLabel

-- Highest rarity the player has found of this definition ("Common" styling if none).
local function bestRarity(entry: any): string
	local best, bestOrder = "Common", 0
	if entry and entry.Rarities then
		for rarity in entry.Rarities do
			local order = Theme.GetRarity(rarity).Order
			if order > bestOrder then
				best, bestOrder = rarity, order
			end
		end
	end
	return best
end

local function render()
	for _, c in scroll:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local defs = GameData.GetDefinitions()
	local discovered = GameData.GetDiscovered()
	local total, found = 0, 0

	for si, slot in GameData.GetSlots() do
		local list = {}
		for _, def in defs do
			if def.Slot == slot then
				table.insert(list, def)
			end
		end
		table.sort(list, function(a, b)
			return a.Id < b.Id
		end)
		local slotFound = 0
		for _, def in list do
			if discovered[def.Id] then
				slotFound += 1
			end
		end
		total += #list
		found += slotFound

		Ui.label({
			Text = string.format("%s  ·  %d / %d", string.upper(slot), slotFound, #list),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Heading,
			LayoutOrder = si * 2 - 1,
			Parent = scroll,
		})
		local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = si * 2, Parent = scroll })
		Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(132, 150), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
		for i, def in list do
			local card = ItemCard.new({
				DisplayName = def.DisplayName,
				Rarity = bestRarity(discovered[def.Id]),
				Slot = def.Slot,
				Locked = not discovered[def.Id],
				LayoutOrder = i,
			})
			card.Parent = row
		end
	end

	local pct = if total > 0 then found / total else 0
	progressFill.Size = UDim2.fromScale(pct, 1)
	progressText.Text = string.format("%d / %d discovered (%d%%)", found, total, math.floor(pct * 100))
end

function Screen.Build(container: Frame)
	local bar = Ui.make("Frame", { BackgroundColor3 = P.Steel900, Size = UDim2.new(1, 0, 0, 26), Parent = container })
	Ui.corner(bar, 13)
	progressFill = Ui.make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bar })
	Ui.corner(progressFill, 13)
	Ui.gradient(progressFill, { P.ElectricBlue, P.EnergyPurple })
	progressText = Ui.label({
		Text = "",
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 4),
		ZIndex = 2,
		Parent = bar,
	})

	scroll = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 1, -36),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = container,
	})
	Ui.list(scroll, Enum.FillDirection.Vertical, 8)
	render()
end

function Screen.Refresh()
	render()
end

return Screen
