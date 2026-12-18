--!strict
--[[
	Robot assembly screen
	Owner: Person 3 (World, UI and Events)

	Pick a robot, see its slots, and fill each slot from matching components.
	The number and names of slots come from GameData.GetSlots() (Person 2's
	contract), so this works for 4 or 5 slots without code changes.
	Stats shown are the server's (mocked in Studio until Combat_RobotsUpdated exists).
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
local selectedRobotId: string? = nil
local pickingSlot: string? = nil

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function selectedRobot(): GameData.Robot?
	for _, r in GameData.GetRobots() do
		if r.Id == selectedRobotId then
			return r
		end
	end
	return GameData.GetRobots()[1]
end

local function renderPicker()
	clear(picker)
	local robot = selectedRobot()
	if not robot or not pickingSlot then
		picker.Visible = false
		return
	end
	picker.Visible = true
	local defs = GameData.GetDefinitions()
	local i = 0
	for uid, item in GameData.GetInventory() do
		local def = defs[item.DefinitionId]
		if def and def.Slot == pickingSlot then
			i += 1
			local card = ItemCard.new({
				DisplayName = def.DisplayName,
				Rarity = def.Rarity,
				Slot = def.Slot,
				Variant = item.Variant,
				Equipped = GameData.IsEquipped(uid),
				LayoutOrder = -Theme.GetRarity(def.Rarity).Order,
			})
			card.Activated:Connect(function()
				GameData.RequestEquip(robot.Id, uid)
				pickingSlot = nil
			end)
			card.Parent = picker
		end
	end
	if i == 0 then
		Ui.label({ Text = "You don't own any " .. pickingSlot .. " components yet.", TextColor3 = P.Steel400, Parent = picker })
	end
end

local function render()
	clear(robotList)
	clear(slotsArea)
	clear(statsPanel)
	local robots = GameData.GetRobots()
	local robot = selectedRobot()
	if not robot then
		Ui.label({ Text = "No robots yet.", TextColor3 = P.Steel400, Parent = slotsArea })
		return
	end
	selectedRobotId = robot.Id

	for i, r in robots do
		local b = Ui.button({ Text = r.Name, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = i, Parent = robotList }, if r.Id == robot.Id then "Primary" else "Ghost")
		b.Activated:Connect(function()
			selectedRobotId = r.Id
			pickingSlot = nil
			render()
		end)
	end

	local inventory = GameData.GetInventory()
	local defs = GameData.GetDefinitions()
	for i, slot in GameData.GetSlots() do
		local uid = robot.Parts[slot]
		local item = uid and inventory[uid]
		local def = item and defs[item.DefinitionId]
		local holder = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(140, 196), LayoutOrder = i, Parent = slotsArea })
		Ui.label({
			Text = string.upper(slot),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = P.Steel400,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = holder,
		})
		local card: TextButton
		if def and item then
			card = ItemCard.new({ DisplayName = def.DisplayName, Rarity = def.Rarity, Slot = slot, Variant = item.Variant })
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
		card.Position = UDim2.fromOffset(4, 24)
		card.Parent = holder
		card.Activated:Connect(function()
			pickingSlot = if pickingSlot == slot then nil else slot
			renderPicker()
		end)
		if def then
			local un = Ui.button({ Text = "Remove", Size = UDim2.fromOffset(132, 22), Position = UDim2.fromOffset(4, 176), TextSize = 12, Parent = holder }, "Ghost")
			un.Activated:Connect(function()
				GameData.RequestUnequip(robot.Id, slot)
			end)
		end
	end

	-- Stats
	Ui.label({ Text = robot.Name, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, LayoutOrder = 1, Parent = statsPanel })
	local filled = 0
	for _, slot in GameData.GetSlots() do
		if robot.Parts[slot] then
			filled += 1
		end
	end
	local total = #GameData.GetSlots()
	Ui.label({
		Text = if filled == total then "✔ Ready to fight" else string.format("%d / %d slots filled: fill every slot to fight", filled, total),
		TextColor3 = if filled == total then P.SuccessGreen else P.NeonOrange,
		TextSize = Theme.TextSize.Small,
		LayoutOrder = 2,
		Parent = statsPanel,
	})
	local stats = GameData.GetRobotStats(robot)
	local order = 10
	for _, stat in { "Health", "Power", "Defense", "Speed" } do
		order += 1
		local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order, Parent = statsPanel })
		Ui.label({ Text = stat, Size = UDim2.new(0.5, 0, 0, 0), TextColor3 = P.Steel400, Parent = row })
		local v = Ui.label({ Text = tostring(stats[stat] or 0), Font = Theme.Fonts.Display, Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0.5, 0, 0, 0), Parent = row })
		v.TextXAlignment = Enum.TextXAlignment.Right
	end

	renderPicker()
end

function Screen.Build(container: Frame)
	robotList = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 170, 1, 0), Parent = container })
	Ui.list(robotList, Enum.FillDirection.Vertical, 6)

	slotsArea = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(186, 0), Size = UDim2.new(1, -440, 0, 200), Parent = container })
	Ui.list(slotsArea, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center)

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
