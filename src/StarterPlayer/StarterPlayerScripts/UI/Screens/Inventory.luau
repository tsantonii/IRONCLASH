--!strict
--[[
	Inventory screen + component inspection
	Owner: Person 3 (World, UI and Events)

	Grid of owned components with slot filters, sorted rarest first.
	Selecting one opens the inspection panel (rarity, mutation, finish, the
	server-rolled stats, equip on the active robot).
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
local capacityLabel: TextLabel? = nil

local Screen = { Title = "Inventory" }

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function statText(value: number): string
	return string.format("%g", math.floor(value * 100 + 0.5) / 100)
end

local function showInspect()
	clear(inspect)
	local item = if selectedUid then GameData.GetInventory()[selectedUid] else nil
	if not item then
		Ui.label({ Text = "Select a component to inspect it.", TextColor3 = P.Steel400, LayoutOrder = 1, Parent = inspect })
		return
	end
	local rarity = Theme.GetRarity(item.Rarity)

	local card = ItemCard.new({
		DisplayName = item.DisplayName,
		Rarity = item.Rarity,
		Slot = item.Slot,
		Variant = item.Look,
		Size = UDim2.fromOffset(150, 170),
		LayoutOrder = 1,
	})
	card.Parent = inspect

	local name = Ui.label({ Text = item.DisplayName, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, LayoutOrder = 2, Parent = inspect })
	name.TextXAlignment = Enum.TextXAlignment.Center
	local serial = if item.Serial then string.format("  #%d%s", item.Serial, if item.EditionCap then "/" .. item.EditionCap else "") else ""
	local r = Ui.label({ Text = item.Rarity .. " · " .. item.Slot .. serial, Font = Theme.Fonts.Heading, TextColor3 = rarity.Color, LayoutOrder = 3, Parent = inspect })
	r.TextXAlignment = Enum.TextXAlignment.Center
	if item.Mutation ~= "None" then
		local style = Theme.GetVariant(item.Mutation)
		local m = Ui.label({ Text = "Mutation: " .. item.Mutation, Font = Theme.Fonts.Heading, TextColor3 = if style then style.Color else P.White, LayoutOrder = 4, Parent = inspect })
		m.TextXAlignment = Enum.TextXAlignment.Center
	end
	if item.Variant ~= "Standard" then
		local style = Theme.GetVariant(item.Variant)
		local v = Ui.label({ Text = "Finish: " .. item.Variant, TextColor3 = if style then style.Color else P.Steel400, LayoutOrder = 5, Parent = inspect })
		v.TextXAlignment = Enum.TextXAlignment.Center
	end
	-- Stats exactly as the server rolled them (rarity and mutation already applied).
	local stats = {}
	for stat in item.Stats do
		table.insert(stats, stat)
	end
	table.sort(stats)
	for i, stat in stats do
		local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 10 + i, Parent = inspect })
		Ui.label({ Text = stat, TextColor3 = P.Steel400, Size = UDim2.new(0.6, 0, 0, 0), Parent = row })
		local v = Ui.label({ Text = statText(item.Stats[stat]), Font = Theme.Fonts.Heading, Position = UDim2.fromScale(0.6, 0), Size = UDim2.new(0.4, 0, 0, 0), Parent = row })
		v.TextXAlignment = Enum.TextXAlignment.Right
	end

	local active: GameData.Robot? = nil
	for _, robot in GameData.GetRobots() do
		if robot.Active then
			active = robot
		end
	end
	if active then
		local robot = active
		local onActive = robot.Parts[item.Slot] == item.Uid
		local btn = Ui.button({
			Text = if onActive then "Equipped on " .. robot.Name else "Equip on " .. robot.Name,
			Size = UDim2.new(1, 0, 0, 44),
			LayoutOrder = 60,
			Parent = inspect,
		}, if onActive then "Ghost" else "Primary")
		btn.Activated:Connect(function()
			if onActive then
				return
			end
			btn.Text = "..."
			local ok, err = GameData.RequestEquip(robot.Id, item.Uid)
			if not ok then
				btn.Text = GameData.ErrorText(err)
			end
		end)
	end
end

local function refreshGrid()
	clear(grid)
	local list = {}
	for _, item in GameData.GetInventory() do
		if filter == "All" or item.Slot == filter then
			table.insert(list, item)
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = Theme.GetRarity(a.Rarity).Order, Theme.GetRarity(b.Rarity).Order
		if ra ~= rb then
			return ra > rb
		end
		if a.DisplayName ~= b.DisplayName then
			return a.DisplayName < b.DisplayName
		end
		return a.Uid < b.Uid
	end)
	for i, item in list do
		local card = ItemCard.new({
			DisplayName = item.DisplayName,
			Rarity = item.Rarity,
			Slot = item.Slot,
			Variant = item.Look,
			Equipped = GameData.IsEquipped(item.Uid),
			LayoutOrder = i,
		})
		card.Activated:Connect(function()
			selectedUid = item.Uid
			showInspect()
		end)
		card.Parent = grid
	end
	if #list == 0 then
		local text = if GameData.IsReady() then "No components yet. Open a machine to find some!" else "Loading your parts..."
		Ui.label({ Text = text, TextColor3 = P.Steel400, Parent = grid })
	end
	if capacityLabel then
		local count, cap = GameData.GetCapacity()
		capacityLabel.Text = string.format("%d / %d", count, cap)
	end
end

local function refreshFilters()
	clear(filterRow)
	local options = { "All" }
	for _, s in GameData.GetSlots() do
		table.insert(options, s)
	end
	for i, opt in options do
		local b = Ui.button({ Text = opt, Size = UDim2.fromOffset(104, 34), LayoutOrder = i, Parent = filterRow }, if opt == filter then "Primary" else "Ghost")
		b.Activated:Connect(function()
			filter = opt
			refreshFilters()
			refreshGrid()
		end)
	end
	capacityLabel = Ui.label({ Text = "", TextColor3 = P.Steel400, Size = UDim2.fromOffset(110, 34), LayoutOrder = 100, Parent = filterRow })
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
