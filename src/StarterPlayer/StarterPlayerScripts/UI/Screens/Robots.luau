--!strict
--[[
	Robots screen (parts and robots in one place)
	Owner: Person 3 (World, UI and Events)

	Left: every part you own, with slot filters, sorted rarest first. Each card shows its level and
	condition. "Select" turns on multi-select for salvaging (Scrap) or selling (Credits); locked
	and equipped parts can't be picked, totals come from PartMath (the server's own numbers), and
	Mythic-or-better or serialized parts ask for a second confirmation.
	Right: robot preset tabs (with Delete, confirmed, disabled for the last preset), the robot's
	five slots, and the selected part: condition, level, stats, equip/remove, upgrade and lock.

	Everything goes through GameData (Core's CoreClient). The server decides every outcome.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local Dialog = require(script.Parent.Parent.Lib.Dialog)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local PartEconomy = require(ReplicatedStorage.Config.PartEconomy)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Robots" }

local RARE_ORDER = 6 -- Mythic and above ask twice before salvaging or selling

local root: Frame
local filterRow: Frame
local grid: ScrollingFrame
local recycleBar: Frame
local recycleLabel: TextLabel
local tabs: Frame
local slotsRow: Frame
local readyRow: Frame
local detail: ScrollingFrame
local status: TextLabel

local setPreview: (any) -> () = function() end -- shows the robot wearing its parts
local previewKey = ""

local filter = "All"
local selectedUid: string? = nil
local selecting = false
local picked: { [string]: boolean } = {}
local robotId: number? = nil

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

local function setStatus(text: string, good: boolean?)
	if text ~= "" and not good then
		SoundKit.Play("Error")
	end
	status.Text = text
	status.TextColor3 = if good then P.SuccessGreen else P.NeonOrange
end

local function currentRobot(): GameData.Robot?
	local robots = GameData.GetRobots()
	for _, r in robots do
		if r.Id == robotId then
			return r
		end
	end
	for _, r in robots do
		if r.Active then
			robotId = r.Id
			return r
		end
	end
	robotId = if robots[1] then robots[1].Id else nil
	return robots[1]
end

local function canPick(item: GameData.Item): boolean
	return not item.Locked and not GameData.IsEquipped(item.Uid)
end

local renderAll: () -> ()

----------------------------------------------------------------------
-- Parts list
----------------------------------------------------------------------

local function badge(card: GuiObject, item: GameData.Item)
	local text = string.format("Lv %d · %d%%", item.Level, math.floor(item.Condition + 0.5))
	local tag = Ui.make("TextLabel", {
		Text = text,
		Font = Theme.Fonts.Heading,
		TextSize = 11,
		TextColor3 = P.White,
		BackgroundColor3 = P.Steel900,
		BackgroundTransparency = 0.15,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 16),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 66),
		ZIndex = 3,
		Parent = card,
	})
	Ui.corner(tag, 4)
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = tag })
	if item.Locked then
		Ui.make("TextLabel", { Text = "🔒", BackgroundTransparency = 1, TextSize = 14, Size = UDim2.fromOffset(18, 18), Position = UDim2.new(1, -24, 1, -42), ZIndex = 3, Parent = card })
	end
end

local function sortedParts(): { GameData.Item }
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
		if a.Level ~= b.Level then
			return a.Level > b.Level
		end
		if a.DisplayName ~= b.DisplayName then
			return a.DisplayName < b.DisplayName
		end
		return a.Uid < b.Uid
	end)
	return list
end

local function pickedItems(): { GameData.Item }
	local inventory = GameData.GetInventory()
	local list = {}
	for uid in picked do
		local item = inventory[uid]
		if item and canPick(item) then
			table.insert(list, item)
		else
			picked[uid] = nil
		end
	end
	return list
end

local function refreshRecycleBar()
	recycleBar.Visible = selecting
	if not selecting then
		return
	end
	local items = pickedItems()
	local scrap, credits = 0, 0
	for _, item in items do
		scrap += PartMath.salvageValue(item.Raw)
		credits += PartMath.sellValue(item.Raw)
	end
	recycleLabel.Text = if #items == 0 then "Tap parts to pick them (locked and equipped parts can't be picked)" else string.format("%d picked · Salvage: %s Scrap · Sell: %s Credits", #items, Ui.formatNumber(scrap), Ui.formatNumber(credits))
end

-- What the list looked like last time: picking or selecting a part only moves the marks, so the pictures stay.
local gridKey = ""
local gridCards: { [string]: GuiObject } = {}

local function markCards()
	for uid, card in gridCards do
		local mark = card:FindFirstChild("Mark")
		if mark then
			mark:Destroy()
		end
		if selecting and picked[uid] then
			local tick = Ui.make("TextLabel", { Name = "Mark", Text = "✔", Font = Theme.Fonts.Display, TextSize = 26, TextColor3 = P.White, BackgroundColor3 = P.SuccessGreen, Size = UDim2.fromOffset(34, 34), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.32), ZIndex = 4, Parent = card })
			Ui.corner(tick, 17)
		elseif not selecting and uid == selectedUid then
			local ring = Ui.make("Frame", { Name = "Mark", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = card })
			Ui.corner(ring, 10)
			Ui.stroke(ring, P.White, 3)
		end
	end
end

local function renderGrid()
	local list = sortedParts()
	local keys = { filter, tostring(selecting), tostring(GameData.IsReady()) }
	for _, item in list do
		table.insert(keys, string.format("%s:%d:%g:%s:%s", item.Uid, item.Level, item.Condition, tostring(item.Locked), tostring(GameData.IsEquipped(item.Uid))))
	end
	local key = table.concat(keys, "|")
	if key == gridKey then
		markCards()
		return
	end
	gridKey = key
	table.clear(gridCards)
	clear(grid)
	for i, item in list do
		local card = ItemCard.new({
			DisplayName = item.DisplayName,
			Rarity = item.Rarity,
			Slot = item.Slot,
			Variant = item.Look,
			Model = item.Model,
			Tag = item.Tag,
			Equipped = GameData.IsEquipped(item.Uid),
			LayoutOrder = i,
		})
		badge(card, item)
		gridCards[item.Uid] = card
		if selecting and not canPick(item) then
			card.BackgroundTransparency = 0.5
		end
		card.Activated:Connect(function()
			if selecting then
				if canPick(item) then
					picked[item.Uid] = if picked[item.Uid] then nil else true
					renderGrid()
					refreshRecycleBar()
				else
					setStatus(if item.Locked then "Unlock that part to pick it" else "Take it off your robot first")
				end
			else
				selectedUid = item.Uid
				renderAll()
			end
		end)
		card.Parent = grid
	end
	markCards()
	if #list == 0 then
		Ui.label({ Text = if GameData.IsReady() then "No parts here yet. Craft some at the Craft station!" else "Loading your parts...", TextColor3 = P.Steel400, Parent = grid })
	end
end

local function renderFilters()
	clear(filterRow)
	local options = { "All" }
	for _, s in GameData.GetSlots() do
		table.insert(options, s)
	end
	for i, opt in options do
		local b = Ui.button({ Text = opt, TextSize = 13, Size = UDim2.fromOffset(if opt == "All" then 44 else 76, 34), LayoutOrder = i, Parent = filterRow }, if opt == filter then "Primary" else "Ghost")
		b.Activated:Connect(function()
			filter = opt
			renderFilters()
			renderGrid()
		end)
	end
	local sel = Ui.button({ Text = if selecting then "Done" else "Select", TextSize = 13, Size = UDim2.fromOffset(70, 34), LayoutOrder = 50, Parent = filterRow }, if selecting then "Accent" else "Ghost")
	sel.Activated:Connect(function()
		selecting = not selecting
		table.clear(picked)
		renderFilters()
		renderGrid()
		refreshRecycleBar()
	end)
	local count, cap = GameData.GetCapacity()
	Ui.label({ Text = string.format("%d/%d", count, cap), TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.fromOffset(60, 34), LayoutOrder = 60, Parent = filterRow })
end

local function recycle(kind: string)
	local items = pickedItems()
	if #items == 0 then
		setStatus("Pick some parts first")
		return
	end
	local total, uids, rare = 0, {}, {}
	for _, item in items do
		total += if kind == "Sell" then PartMath.sellValue(item.Raw) else PartMath.salvageValue(item.Raw)
		table.insert(uids, item.Uid)
		if Theme.GetRarity(item.Rarity).Order >= RARE_ORDER or item.Serial then
			table.insert(rare, item.DisplayName .. " (" .. item.Rarity .. (if item.Serial then " #" .. item.Serial else "") .. ")")
		end
	end
	local currency = if kind == "Sell" then "Credits" else "Scrap"
	local function go()
		setStatus("...", true)
		local ok, paid, err = GameData.RequestRecycle(kind, uids)
		if ok then
			SoundKit.Play(kind)
			setStatus(string.format("%s %d parts for %s %s", if kind == "Sell" then "Sold" else "Salvaged", #uids, Ui.formatNumber(paid), currency), true)
			table.clear(picked)
		else
			setStatus(GameData.ErrorText(err))
		end
	end
	Dialog.Confirm(root, {
		Title = (if kind == "Sell" then "Sell " else "Salvage ") .. #uids .. " parts?",
		Text = string.format("You get %s %s. The parts are gone for good.", Ui.formatNumber(total), currency),
		Yes = kind,
		Danger = true,
	}, function()
		if #rare == 0 then
			go()
			return
		end
		Dialog.Confirm(root, {
			Title = "These are rare!",
			Text = "This includes " .. table.concat(rare, ", ") .. ". Are you really sure?",
			Yes = "Yes, " .. string.lower(kind),
			Danger = true,
		}, go)
	end)
end

----------------------------------------------------------------------
-- Robot presets
----------------------------------------------------------------------

local function renderTabs()
	clear(tabs)
	local robots = GameData.GetRobots()
	local robot = currentRobot()
	for i, r in robots do
		local b = Ui.button({ Text = r.Name .. (if r.Active then " ★" else ""), TextSize = 14, Size = UDim2.fromOffset(98, 38), LayoutOrder = i, Parent = tabs }, if robot and r.Id == robot.Id then "Primary" else "Ghost")
		b.Activated:Connect(function()
			robotId = r.Id
			renderAll()
		end)
	end
	if #robots < GameData.GetMaxRobots() then
		local add = Ui.button({ Text = "+", TextSize = 20, Size = UDim2.fromOffset(38, 38), LayoutOrder = 90, Parent = tabs }, "Ghost")
		add.Activated:Connect(function()
			local ok, err = GameData.RequestNewRobot()
			if not ok then
				setStatus(GameData.ErrorText(err))
			end
		end)
	end
	if robot then
		local only = #robots <= 1
		local del = Ui.button({ Text = "Delete", TextSize = 13, Size = UDim2.fromOffset(70, 38), LayoutOrder = 100, AutoButtonColor = false, Parent = tabs }, if only then "Ghost" else "Danger")
		if only then
			del.TextTransparency = 0.5
		end
		del.Activated:Connect(function()
			if only then
				setStatus("You need at least one robot")
				return
			end
			Dialog.Confirm(root, {
				Title = "Delete " .. robot.Name .. "?",
				Text = "Its parts go back to your parts list. The robot preset itself is gone.",
				Yes = "Delete",
				Danger = true,
			}, function()
				local ok, err = GameData.RequestDeleteRobot(robot.Id)
				if ok then
					robotId = nil
					setStatus(robot.Name .. " deleted", true)
				else
					setStatus(GameData.ErrorText(err))
				end
			end)
		end)
	end
end

local function renderSlots()
	clear(slotsRow)
	clear(readyRow)
	local robot = currentRobot()
	if not robot then
		Ui.label({ Text = if GameData.IsReady() then "No robots yet." else "Loading...", TextColor3 = P.Steel400, Parent = slotsRow })
		return
	end
	local inventory = GameData.GetInventory()
	local visual, visualKey = {}, {}
	for slot, uid in robot.Parts do
		local item = inventory[uid]
		if item then
			visual[slot] = item.Model
			table.insert(visualKey, slot .. uid .. item.Condition)
		end
	end
	table.sort(visualKey)
	local newKey = table.concat(visualKey, "|")
	if newKey ~= previewKey then
		previewKey = newKey
		setPreview(visual)
	end
	local filled = 0
	for i, slot in GameData.GetSlots() do
		local uid = robot.Parts[slot]
		local item = uid and inventory[uid]
		if item then
			filled += 1
		end
		local holder = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(84, 118), LayoutOrder = i, Parent = slotsRow })
		Ui.label({ Text = string.upper(slot), Font = Theme.Fonts.Display, TextSize = 10, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Parent = holder })
		local card: GuiButton
		if item then
			card = ItemCard.new({ DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = slot, Variant = item.Look, Model = item.Model, Tag = item.Tag, Size = UDim2.fromOffset(132, 150) })
			Ui.make("UIScale", { Scale = 84 / 132, Parent = card })
		else
			card = Ui.make("TextButton", { Text = "+\nEmpty", Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = P.Steel400, BackgroundColor3 = P.Steel900, AutoButtonColor = false, Size = UDim2.fromOffset(84, 96) })
			Ui.corner(card, 8)
			Ui.stroke(card, if filter == slot then P.ElectricBlue else P.Steel600, 2)
		end
		card.Position = UDim2.fromOffset(0, 18)
		card.Parent = holder
		card.Activated:Connect(function()
			-- Show only this kind of part, with the equipped one selected.
			filter = slot
			selectedUid = item and item.Uid or nil
			renderAll()
		end)
	end
	local total = #GameData.GetSlots()
	Ui.label({
		Text = if filled == total then "✔ Ready to fight" else string.format("%d/%d slots filled", filled, total),
		TextColor3 = if filled == total then P.SuccessGreen else P.NeonOrange,
		TextSize = Theme.TextSize.Small,
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.fromOffset(170, 34),
		LayoutOrder = 1,
		Parent = readyRow,
	})
	if robot.Active then
		Ui.label({ Text = "★ Fights with this robot", TextColor3 = P.ElectricBlue, TextSize = Theme.TextSize.Small, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.fromOffset(200, 34), LayoutOrder = 2, Parent = readyRow })
	else
		local use = Ui.button({ Text = "Fight with this robot", TextSize = 13, Size = UDim2.fromOffset(190, 34), LayoutOrder = 2, Parent = readyRow }, "Primary")
		use.Activated:Connect(function()
			local ok, err = GameData.RequestSetActiveRobot(robot.Id)
			if not ok then
				setStatus(GameData.ErrorText(err))
			end
		end)
	end
end

----------------------------------------------------------------------
-- Selected part
----------------------------------------------------------------------

local function line(text: string, color: Color3?, order: number, font: Enum.Font?)
	return Ui.label({ Text = text, TextColor3 = color or P.White, Font = font or Theme.Fonts.Body, TextSize = Theme.TextSize.Small + 1, LayoutOrder = order, Parent = detail })
end

local renderDetail: () -> ()
renderDetail = function()
	clear(detail)
	local item = if selectedUid then GameData.GetInventory()[selectedUid] else nil
	if not item then
		selectedUid = nil
		line("Tap a part to see it here. Tap a slot to show only that kind of part.", P.Steel400, 1)
		return
	end
	local rarity = Theme.GetRarity(item.Rarity)
	local serial = if item.Serial then string.format("  #%d%s", item.Serial, if item.EditionCap then "/" .. item.EditionCap else "") else ""
	line(item.DisplayName, P.White, 1, Theme.Fonts.Display)
	line(item.Rarity .. " · " .. item.Slot .. serial, rarity.Color, 2, Theme.Fonts.Heading)
	if item.Mutation ~= "None" then
		local style = Theme.GetVariant(item.Mutation)
		line("Mutation: " .. item.Mutation, if style then style.Color else P.White, 3)
	end
	if item.Variant ~= "Standard" then
		local style = Theme.GetVariant(item.Variant)
		line("Finish: " .. item.Variant, if style then style.Color else P.Steel400, 4)
	end
	if item.Tag then
		line("From: " .. item.Tag, P.Gold, 4)
	end
	local maxLevel = PartEconomy.Upgrade.MaxLevel
	line(string.format("Condition: %d%% (%s)", math.floor(item.Condition + 0.5), PartMath.conditionLabel(item.Condition)), P.White, 5)
	line(string.format("Level: %d / %d", item.Level, maxLevel), P.White, 6)

	-- Stats exactly as the server has them (rarity, condition, finish and upgrades applied).
	local names = {}
	for stat in item.Stats do
		table.insert(names, stat)
	end
	table.sort(names)
	for i, stat in names do
		local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 10 + i, Parent = detail })
		Ui.label({ Text = stat, Size = UDim2.new(0.6, 0, 0, 0), TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, Parent = row })
		local v = Ui.label({ Text = statText(item.Stats[stat]), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, Position = UDim2.fromScale(0.6, 0), Size = UDim2.new(0.4, 0, 0, 0), Parent = row })
		v.TextXAlignment = Enum.TextXAlignment.Right
	end

	local buttons = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 50, Parent = detail })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.5, -4, 0, 40), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = buttons })
	local robot = currentRobot()
	if robot then
		local onRobot = robot.Parts[item.Slot] == item.Uid
		local equip = Ui.button({ Text = if onRobot then "Remove" else "Equip", TextSize = 14, Sound = "", LayoutOrder = 1, Parent = buttons }, if onRobot then "Ghost" else "Primary")
		equip.Activated:Connect(function()
			local ok, err
			if onRobot then
				ok, err = GameData.RequestUnequip(robot.Id, item.Slot)
			else
				ok, err = GameData.RequestEquip(robot.Id, item.Uid)
			end
			if ok then
				SoundKit.Play(if onRobot then "Unequip" else "Equip")
			else
				setStatus(GameData.ErrorText(err))
			end
		end)
	end
	-- What costs something gets a row of its own, so the picture, the words and the price all fit.
	local costs = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 51, Parent = detail })
	Ui.list(costs, Enum.FillDirection.Vertical, 8)
	local cost = PartMath.upgradeCost(item.Rarity, item.Level)
	if cost then
		local up = Ui.button({ Text = "Upgrade · " .. Ui.formatNumber(cost), TextSize = 14, Sound = "", LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 40), Parent = costs }, "Accent")
		CurrencyIcon.onButton(up, "Credits")
		up.Activated:Connect(function()
			up.Text = "..."
			local ok, err = GameData.RequestUpgrade(item.Uid)
			if ok then
				SoundKit.Play("Upgrade")
				setStatus(item.DisplayName .. " is now level " .. (item.Level + 1), true)
			else
				setStatus(GameData.ErrorText(err, "Credits"))
				up.Text = "Upgrade · " .. Ui.formatNumber(cost)
			end
		end)
	end
	-- Scrap keeps its use: a repair raises the condition, and with it the part's stats.
	local repair = PartMath.repairCost(item.Rarity, item.Condition)
	if repair then
		local better = PartMath.repairedCondition(item.Condition)
		local fix = Ui.button({ Text = "Repair to " .. math.floor(better + 0.5) .. "% · " .. Ui.formatNumber(repair), TextSize = 14, Sound = "", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 40), Parent = costs }, "Accent")
		CurrencyIcon.onButton(fix, "Scrap")
		fix.Activated:Connect(function()
			fix.Text = "..."
			local ok, err = GameData.RequestRepair(item.Uid)
			if ok then
				SoundKit.Play("Repair")
				setStatus(string.format("%s repaired to %d%%", item.DisplayName, math.floor(better + 0.5)), true)
			else
				setStatus(GameData.ErrorText(err, "Scrap"))
				renderDetail()
			end
		end)
	end
	local lock = Ui.button({ Text = if item.Locked then "Unlock" else "Lock", TextSize = 14, Sound = "Lock", LayoutOrder = 4, Parent = buttons }, "Ghost")
	lock.Activated:Connect(function()
		local ok, err = GameData.RequestLock(item.Uid, not item.Locked)
		if not ok then
			setStatus(GameData.ErrorText(err))
		end
	end)
	line(string.format("Salvage for %s Scrap · Sell for %s Credits", Ui.formatNumber(PartMath.salvageValue(item.Raw)), Ui.formatNumber(PartMath.sellValue(item.Raw))), P.Steel400, 60)
end

renderAll = function()
	if not root then
		return
	end
	renderFilters()
	renderGrid()
	refreshRecycleBar()
	renderTabs()
	renderSlots()
	renderDetail()
end

----------------------------------------------------------------------

function Screen.Build(container: Frame)
	root = container

	-- Left: parts.
	local left = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.55, -8, 1, 0), Parent = container })
	filterRow = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), Parent = left })
	Ui.list(filterRow, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	grid = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 44),
		Size = UDim2.new(1, 0, 1, -44 - 58),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = P.Steel600,
		Parent = left,
	})
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(132, 150), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), Parent = grid })
	recycleBar = Ui.panel({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = P.Steel900, Visible = false, Parent = left })
	recycleLabel = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -250, 0, 40), AutomaticSize = Enum.AutomaticSize.None, TextYAlignment = Enum.TextYAlignment.Center, Parent = recycleBar })
	local salvage = Ui.button({ Text = "Salvage", TextSize = 14, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -124, 0.5, 0), Size = UDim2.fromOffset(110, 40), Parent = recycleBar }, "Accent")
	local sell = Ui.button({ Text = "Sell", TextSize = 14, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(110, 40), Parent = recycleBar }, "Primary")
	salvage.Activated:Connect(function()
		recycle("Salvage")
	end)
	sell.Activated:Connect(function()
		recycle("Sell")
	end)

	-- Right: robot.
	local right = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0.55, 8, 0, 0), Size = UDim2.new(0.45, -8, 1, 0), Parent = container })
	tabs = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = right })
	Ui.list(tabs, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	slotsRow = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 0, 118), Parent = right })
	Ui.list(slotsRow, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center)
	readyRow = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 170), Size = UDim2.new(1, 0, 0, 34), Parent = right })
	Ui.list(readyRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	status = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, TextColor3 = P.NeonOrange, Position = UDim2.fromOffset(0, 208), Size = UDim2.new(1, 0, 0, 18), AutomaticSize = Enum.AutomaticSize.None, Parent = right })
	local preview
	preview, setPreview = PartIcon.robot({ Name = "RobotPreview", Position = UDim2.fromOffset(0, 230), Size = UDim2.new(0.36, -6, 1, -230), Parent = right }, {})
	Ui.stroke(preview, P.Steel600, 1.5, 0.3)
	local panel = Ui.panel({ Position = UDim2.new(0.36, 2, 0, 230), Size = UDim2.new(0.64, -2, 1, -230), BackgroundColor3 = P.Steel900, Parent = right })
	detail = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		Parent = panel,
	})
	Ui.padding(detail, 12)
	Ui.list(detail, Enum.FillDirection.Vertical, 6)

	-- The slot row scales down to fit narrow windows.
	local scale = Ui.make("UIScale", { Parent = slotsRow })
	local function fit()
		-- On-screen sizes include any ancestor UIScale; the tab row (40 tall) tells us that scale.
		local ancestor = tabs.AbsoluteSize.Y / 40
		if ancestor <= 0 then
			return
		end
		local want = #GameData.GetSlots() * 90 * ancestor
		scale.Scale = math.clamp(right.AbsoluteSize.X / want, 0.6, 1)
	end
	right:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)

	renderAll()
end

function Screen.Refresh()
	renderAll()
end

-- Opens the screen showing one part (used by the tutorial and other screens).
function Screen.Focus(uid: string?)
	selectedUid = uid
	filter = "All"
	renderAll()
end

return Screen
