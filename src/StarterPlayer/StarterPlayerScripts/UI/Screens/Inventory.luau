--!strict
--[[
	Inventory screen + component inspection
	Owner: Person 3 (World, UI and Events)

	Grid of owned components with slot filters, sorted rarest first.
	Selecting one opens the inspection panel (rarity, variant, slot, stats,
	equip on the active robot).
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)

local Theme = Ui.Theme
local P = Ui.P

local grid: ScrollingFrame
local inspect: Frame
local filterRow: Frame
local filter = "All"
local selectedUid: string? = nil

local Screen = { Title = "Inventory" }

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function showInspect()
	clear(inspect)
	local item = if selectedUid then GameData.GetInventory()[selectedUid] else nil
	local def = item and GameData.GetDefinition(item.DefinitionId)
	if not item or not def then
		Ui.label({ Text = "Select a component to inspect it.", TextColor3 = P.Steel400, LayoutOrder = 1, Parent = inspect })
		return
	end
	local rarity = Theme.GetRarity(def.Rarity)
	local variant = Theme.GetVariant(item.Variant)

	local card = ItemCard.new({
		DisplayName = def.DisplayName,
		Rarity = def.Rarity,
		Slot = def.Slot,
		Variant = item.Variant,
		Size = UDim2.fromOffset(150, 170),
		LayoutOrder = 1,
	})
	card.Parent = inspect

	local name = Ui.label({ Text = def.DisplayName, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, LayoutOrder = 2, Parent = inspect })
	name.TextXAlignment = Enum.TextXAlignment.Center
	local r = Ui.label({ Text = def.Rarity .. " · " .. def.Slot, Font = Theme.Fonts.Heading, TextColor3 = rarity.Color, LayoutOrder = 3, Parent = inspect })
	r.TextXAlignment = Enum.TextXAlignment.Center
	if variant then
		local v = Ui.label({ Text = "Variant: " .. variant.DisplayName, Font = Theme.Fonts.Heading, TextColor3 = variant.Color, LayoutOrder = 4, Parent = inspect })
		v.TextXAlignment = Enum.TextXAlignment.Center
	end
	local order = 10
	for stat, value in def.Stats do
		order += 1
		Ui.label({ Text = string.format("%s  +%s", stat, tostring(value)), LayoutOrder = order, Parent = inspect })
	end
	local note = Ui.label({
		Text = "Base stats. Rarity multiplier is applied by the server.",
		TextSize = Theme.TextSize.Small - 1,
		TextColor3 = P.Steel400,
		LayoutOrder = 50,
		Parent = inspect,
	})
	note.TextXAlignment = Enum.TextXAlignment.Center

	local robots = GameData.GetRobots()
	if #robots > 0 then
		local equipped = GameData.IsEquipped(item.Uid)
		local btn = Ui.button({
			Text = if equipped then "Equipped" else "Equip on " .. robots[1].Name,
			Size = UDim2.new(1, 0, 0, 44),
			LayoutOrder = 60,
			Parent = inspect,
		}, if equipped then "Ghost" else "Primary")
		btn.Activated:Connect(function()
			if not equipped then
				GameData.RequestEquip(robots[1].Id, item.Uid)
			end
		end)
	end
end

local function refreshGrid()
	clear(grid)
	local defs = GameData.GetDefinitions()
	local list = {}
	for _, item in GameData.GetInventory() do
		local def = defs[item.DefinitionId]
		if def and (filter == "All" or def.Slot == filter) then
			table.insert(list, { item = item, def = def })
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = Theme.GetRarity(a.def.Rarity).Order, Theme.GetRarity(b.def.Rarity).Order
		if ra ~= rb then
			return ra > rb
		end
		return a.def.DisplayName < b.def.DisplayName
	end)
	for i, entry in list do
		local card = ItemCard.new({
			DisplayName = entry.def.DisplayName,
			Rarity = entry.def.Rarity,
			Slot = entry.def.Slot,
			Variant = entry.item.Variant,
			Equipped = GameData.IsEquipped(entry.item.Uid),
			LayoutOrder = i,
		})
		card.Activated:Connect(function()
			selectedUid = entry.item.Uid
			showInspect()
		end)
		card.Parent = grid
	end
	if #list == 0 then
		Ui.label({ Text = "No components yet. Open a machine to find some!", TextColor3 = P.Steel400, Parent = grid })
	end
end

local function refreshFilters()
	clear(filterRow)
	local options = { "All" }
	for _, s in GameData.GetSlots() do
		table.insert(options, s)
	end
	for i, opt in options do
		local b = Ui.button({ Text = opt, Size = UDim2.fromOffset(96, 34), LayoutOrder = i, Parent = filterRow }, if opt == filter then "Primary" else "Ghost")
		b.Activated:Connect(function()
			filter = opt
			refreshFilters()
			refreshGrid()
		end)
	end
end

function Screen.Build(container: Frame)
	filterRow = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), Parent = container })
	Ui.list(filterRow, Enum.FillDirection.Horizontal, 6)

	grid = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, -250, 1, -46),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = P.Steel600,
		Parent = container,
	})
	Ui.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(132, 150),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), Parent = grid })

	inspect = Ui.panel({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 46),
		Size = UDim2.new(0, 236, 1, -46),
		BackgroundColor3 = P.Steel900,
		Parent = container,
	})
	Ui.padding(inspect, 12)
	Ui.list(inspect, Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center)

	refreshFilters()
	Screen.Refresh()
end

function Screen.Refresh()
	refreshGrid()
	showInspect()
end

return Screen
