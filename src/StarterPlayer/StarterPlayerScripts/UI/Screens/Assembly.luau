--!strict
--[[
	Robot assembly screen
	Owner: Person 3 (World, UI and Events)

	Pick a robot (a saved Core loadout), see its slots, and fill each slot
	from matching parts. Slots come from GameData.GetSlots() (Core's five
	categories). Fight stats are Person 2's and are not calculated here; the
	panel lists the equipped parts' own server-rolled stats.
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Robots" }

local robotList: Frame
local slotsArea: Frame
local statsPanel: Frame
local picker: ScrollingFrame
local selectedRobotId: number? = nil
local status: TextLabel = Instance.new("TextLabel")
local pickingSlot: string? = nil

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function selectedRobot(): GameData.Robot?
	local robots = GameData.GetRobots()
	for _, r in robots do
		if r.Id == selectedRobotId then
			return r
		end
	end
	for _, r in robots do
		if r.Active then
			return r
		end
	end
	return robots[1]
end

local function statText(value: number): string
	return string.format("%g", math.floor(value * 100 + 0.5) / 100)
end

local function renderPicker()
	clear(picker)
	local robot = selectedRobot()
	if not robot or not pickingSlot then
		picker.Visible = false
		return
	end
	picker.Visible = true
	local i = 0
	for uid, item in GameData.GetInventory() do
		if item.Slot == pickingSlot then
			i += 1
			local card = ItemCard.new({
				DisplayName = item.DisplayName,
				Rarity = item.Rarity,
				Slot = item.Slot,
				Variant = item.Look,
				Equipped = robot.Parts[item.Slot] == uid,
				LayoutOrder = -Theme.GetRarity(item.Rarity).Order,
			})
			card.Activated:Connect(function()
				pickingSlot = nil
				local ok, err = GameData.RequestEquip(robot.Id, uid)
				if not ok then
					status.Text = GameData.ErrorText(err)
				end
			end)
			card.Parent = picker
		end
	end
	if i == 0 then
		Ui.label({ Text = "You don't own any " .. pickingSlot .. " parts yet.", TextColor3 = P.Steel400, Parent = picker })
	end
end

local function render()
	clear(robotList)
	clear(slotsArea)
	clear(statsPanel)
	local robots = GameData.GetRobots()
	local robot = selectedRobot()
	if not robot then
		Ui.label({ Text = if GameData.IsReady() then "No robots yet." else "Loading your robots...", TextColor3 = P.Steel400, Parent = slotsArea })
		return
	end
	selectedRobotId = robot.Id

	for i, r in robots do
		local b = Ui.button({ Text = r.Name .. (if r.Active then "  ★" else ""), Size = UDim2.new(1, 0, 0, 40), LayoutOrder = i, Parent = robotList }, if r.Id == robot.Id then "Primary" else "Ghost")
		b.Activated:Connect(function()
			selectedRobotId = r.Id
			pickingSlot = nil
			render()
		end)
	end
	if #robots < GameData.GetMaxRobots() then
		local add = Ui.button({ Text = "+ New robot", Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 100, Parent = robotList }, "Ghost")
		add.Activated:Connect(function()
			add.Text = "..."
			local ok, err = GameData.RequestNewRobot()
			if not ok then
				add.Text = GameData.ErrorText(err)
			end
		end)
	end

	local inventory = GameData.GetInventory()
	for i, slot in GameData.GetSlots() do
		local uid = robot.Parts[slot]
		local item = uid and inventory[uid]
		local holder = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(136, 196), LayoutOrder = i, Parent = slotsArea })
		Ui.label({
			Text = string.upper(slot),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = P.Steel400,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = holder,
		})
		local card: TextButton
		if item then
			card = ItemCard.new({ DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = slot, Variant = item.Look })
		else
			card = Ui.make("TextButton", {
				Text = "+\nEmpty",
				Font = Theme.Fonts.Heading,
				TextSize = Theme.TextSize.Body,
				TextColor3 = P.Steel400,
				BackgroundColor3 = P.Steel900,
				AutoButtonColor = false,
				Size = UDim2.fromOffset(132, 150),
			})
			Ui.corner(card, 10)
			local s = Ui.stroke(card, if pickingSlot == slot then P.ElectricBlue else P.Steel600, 2)
			s.LineJoinMode = Enum.LineJoinMode.Round
		end
		card.Position = UDim2.fromOffset(2, 24)
		card.Parent = holder
		card.Activated:Connect(function()
			pickingSlot = if pickingSlot == slot then nil else slot
			renderPicker()
		end)
		if item then
			local un = Ui.button({ Text = "Remove", Size = UDim2.fromOffset(132, 22), Position = UDim2.fromOffset(2, 176), TextSize = 12, Parent = holder }, "Ghost")
			un.Activated:Connect(function()
				local ok, err = GameData.RequestUnequip(robot.Id, slot)
				if not ok then
					status.Text = GameData.ErrorText(err)
				end
			end)
		end
	end

	-- Summary. Fight stats are computed by combat (Person 2); this lists the parts' own stats.
	Ui.label({ Text = robot.Name, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, LayoutOrder = 1, Parent = statsPanel })
	if robot.Active then
		Ui.label({ Text = "★ Fights with this robot", TextColor3 = P.ElectricBlue, TextSize = Theme.TextSize.Small, LayoutOrder = 2, Parent = statsPanel })
	else
		local use = Ui.button({ Text = "Fight with this robot", Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 2, Parent = statsPanel }, "Primary")
		use.Activated:Connect(function()
			use.Text = "..."
			local ok, err = GameData.RequestSetActiveRobot(robot.Id)
			if not ok then
				use.Text = GameData.ErrorText(err)
			end
		end)
	end
	local filled = 0
	for _, slot in GameData.GetSlots() do
		if robot.Parts[slot] and inventory[robot.Parts[slot]] then
			filled += 1
		end
	end
	local total = #GameData.GetSlots()
	Ui.label({
		Text = if filled == total then "✔ Ready to fight" else string.format("%d / %d slots filled: fill every slot to fight", filled, total),
		TextColor3 = if filled == total then P.SuccessGreen else P.NeonOrange,
		TextSize = Theme.TextSize.Small,
		LayoutOrder = 3,
		Parent = statsPanel,
	})
	status = Ui.label({ Text = "", TextColor3 = P.NeonOrange, TextSize = Theme.TextSize.Small, LayoutOrder = 4, Parent = statsPanel })
	Ui.label({ Text = "PART STATS", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 9, Parent = statsPanel })
	local order = 10
	for _, slot in GameData.GetSlots() do
		local item = robot.Parts[slot] and inventory[robot.Parts[slot]]
		if item then
			local names = {}
			for stat in item.Stats do
				table.insert(names, stat)
			end
			table.sort(names)
			for _, stat in names do
				order += 1
				local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = order, Parent = statsPanel })
				Ui.label({ Text = stat, Size = UDim2.new(0.6, 0, 0, 0), TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, Parent = row })
				local v = Ui.label({ Text = statText(item.Stats[stat]), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, Position = UDim2.fromScale(0.6, 0), Size = UDim2.new(0.4, 0, 0, 0), Parent = row })
				v.TextXAlignment = Enum.TextXAlignment.Right
			end
		end
	end
	if order == 10 then
		Ui.label({ Text = "Equip parts to see their stats.", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, LayoutOrder = 11, Parent = statsPanel })
	end

	renderPicker()
end

function Screen.Build(container: Frame)
	robotList = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 170, 1, 0), Parent = container })
	Ui.list(robotList, Enum.FillDirection.Vertical, 6)

	-- The slot row has a fixed design width and scales down to fit narrow windows.
	local slotCount = #GameData.GetSlots()
	local rowWidth = slotCount * 136 + (slotCount - 1) * 6
	local slotsHolder = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(186, 0), Size = UDim2.new(1, -440, 0, 200), Parent = container })
	slotsArea = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(rowWidth, 200), Parent = slotsHolder })
	Ui.list(slotsArea, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center)
	local scale = Ui.make("UIScale", { Parent = slotsArea })
	local function fit()
		-- Compare on-screen sizes: the whole UI may already be scaled by an ancestor UIScale.
		if slotsArea.AbsoluteSize.X <= 0 then
			return
		end
		local unscaled = slotsArea.AbsoluteSize.X / scale.Scale
		scale.Scale = math.clamp(slotsHolder.AbsoluteSize.X / unscaled, 0.5, 1)
	end
	slotsHolder:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)

	statsPanel = Ui.panel({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 236, 1, 0), BackgroundColor3 = P.Steel900, Parent = container })
	Ui.padding(statsPanel, 12)
	Ui.list(statsPanel, Enum.FillDirection.Vertical, 6)

	picker = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(186, 214),
		Size = UDim2.new(1, -440, 1, -214),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Visible = false,
		Parent = container,
	})
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(132, 150), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = picker })

	render()
end

function Screen.Refresh()
	render()
end

return Screen
