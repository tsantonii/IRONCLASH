--!strict
--[[
	Robots screen (parts and robots in one place)
	Owner: Person 3 (World, UI and Events)

	Left: every part the player owns (Components/PartGrid) with a tab per slot, and a bar with the part count, "+" for more
	space (Components/SpacePopup), the sorting, and "Sell many".
	Right: the robot's presets, "Equip best" and its five slots (RobotsBench). Below them the selected part with its
	pinned action bar (Components/PartPanel), or the robot itself while no part is selected: tapping a preset shows it.
	A tap on a slot shows only that kind of part and selects the one the robot is wearing.

	"Sell many" turns on picking: tap parts, or take a whole rarity, and RobotsBulk takes the right side. Locked and
	equipped parts can't be picked, parts without a sell value can only be salvaged, totals come from PartMath (the server's own numbers), and Mythic-or-better or
	serialized parts ask for a second confirmation.

	When the selected part is sold, the next one in the list is selected, so clearing out is quick.
	Everything goes through GameData (Core's CoreClient). The server decides every outcome.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local Ui = require(UI.Lib.Ui)
local GameData = require(UI.Lib.GameData)
local Dialog = require(UI.Lib.Dialog)
local PartFilter = require(UI.Lib.PartFilter)
local Fluid = require(UI.Components.Fluid)
local PartGrid = require(UI.Components.PartGrid)
local PartPanel = require(UI.Components.PartPanel)
local SpacePopup = require(UI.Components.SpacePopup)
local Toast = require(UI.Components.Toast)
local RobotsBench = require(script.Parent.RobotsBench)
local RobotsBulk = require(script.Parent.RobotsBulk)
local BestParts = require(ReplicatedStorage.Shared.BestParts)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Rarities = require(ReplicatedStorage.Config.Rarities)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Robots" }

local RARE_ORDER = 6 -- parts rarer than Legendary ask twice before salvaging or selling
local MAX_NAMED = 6 -- names listed in that second question
local SORTS = { "Rarest", "Strongest", "Newest", "Level" }
local ALL = "All"
local ROW = 44 -- tabs, and the bar under the list
local GAP = 6

local root: Frame
local screens: any = nil -- ScreenManager
local grid: any
local panel: any
local bench: any
local bulk: any
local tabs: { [string]: { Button: TextButton, Stroke: UIStroke } } = {}
local empty: Frame
local emptyText: TextLabel
local emptyButton: TextButton
local countLabel: TextLabel
local sortButton: TextButton
local bulkButton: TextButton
local below: Frame -- the panel under the robot's slots
local say: (string, boolean?) -> () = function() end

local filter = PartFilter.new(SORTS[1])
local tab = ALL
local order: { string } = {} -- the uids on show, in order
local selectedUid: string? = nil
local selecting = false
local picked: { [string]: boolean } = {}
local robotId: number? = nil
local equipping = false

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

-- What a robot is wearing: { [slot] = item }.
local function wornBy(robot: GameData.Robot?, inventory: { [string]: GameData.Item }): { [string]: GameData.Item }
	local parts = {}
	if robot then
		for slot, uid in robot.Parts do
			parts[slot] = inventory[uid]
		end
	end
	return parts
end

----------------------------------------------------------------------
-- Drawing
----------------------------------------------------------------------

local function partsOnShow(inventory: { [string]: GameData.Item }): { GameData.Item }
	local entries = {}
	for _, item in inventory do
		table.insert(entries, { Item = item })
	end
	filter.Slot = if tab == ALL then nil else tab
	local list = {}
	for i, entry in PartFilter.apply(entries, filter) do
		list[i] = entry.Item
	end
	return list
end

local function mark(item: GameData.Item): string?
	if selecting then
		return if picked[item.Uid] then "Picked" elseif canPick(item) then nil else "Dim"
	end
	return if item.Uid == selectedUid then "Selected" else nil
end

-- Those that can still be sold; the others are forgotten.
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

local function renderBulk(list: { GameData.Item }?)
	local pickable = {}
	for _, item in list or partsOnShow(GameData.GetInventory()) do
		if canPick(item) then
			table.insert(pickable, item)
		end
	end
	bulk.Render(pickable, pickedItems())
end

-- The right side: the picking tools, the selected part, or the robot.
local function renderRight(inventory: { [string]: GameData.Item })
	local robot = currentRobot()
	local worn = wornBy(robot, inventory)
	local item = if selectedUid then inventory[selectedUid] else nil
	bulk.Frame.Parent.Visible = selecting
	bench.Top.Visible = not selecting
	below.Visible = not selecting
	bench.Render(robot, worn, item == nil, tab, selectedUid)
	panel.Frame.Visible = item ~= nil
	if item then
		panel.Show(item, robot, worn[item.Slot])
	end
end

local function render()
	if not root then
		return
	end
	local inventory = GameData.GetInventory()
	local list = partsOnShow(inventory)
	if next(inventory) == nil then
		selecting = false -- nothing left to pick
	end
	if selectedUid and inventory[selectedUid] == nil then
		-- Sold or salvaged: on to the one that took its place.
		local at = table.find(order, selectedUid)
		local after = at and list[math.min(at, #list)]
		selectedUid = if after then after.Uid else nil
	end
	table.clear(order)
	for i, item in list do
		order[i] = item.Uid
	end
	grid.Set(list, inventory)
	grid.Mark(mark)

	for name, t in tabs do
		local on = name == tab
		t.Button.BackgroundColor3 = if on then P.ElectricBlue else P.Steel700
		t.Stroke.Color = if on then P.White else P.Steel600
	end
	local used, room = GameData.GetCapacity()
	local full = room > 0 and used >= room
	countLabel.Text = string.format("%d / %d%s", used, room, if full then " full" else " parts")
	countLabel.TextColor3 = if full then P.NeonOrange else P.White
	sortButton.Text = "Sort: " .. PartFilter.Sorts[filter.Sort]
	bulkButton.Text = if selecting then "Done" else "Sell many"

	empty.Visible = #list == 0
	if #list == 0 then
		local loaded = GameData.IsReady()
		emptyText.Text = if not loaded then "Loading your parts..." elseif tab == ALL then "No parts yet. Craft one!" else "No " .. tab .. " part yet. Craft one!"
		emptyButton.Visible = loaded
	end

	renderRight(inventory)
	if selecting then
		renderBulk(list)
	end
end

local function select(uid: string?)
	selectedUid = uid
	grid.Mark(mark)
	renderRight(GameData.GetInventory())
end

local function setTab(name: string)
	tab = name
	grid.Frame.CanvasPosition = Vector2.zero
	render()
end

----------------------------------------------------------------------
-- What the buttons do
----------------------------------------------------------------------

local function failed(err: string?)
	say(GameData.ErrorText(err))
end

local function equip(item: GameData.Item)
	local robot = currentRobot()
	if not robot then
		return
	end
	local before = wornBy(robot, GameData.GetInventory())
	local ok, err = GameData.RequestEquip(robot.Id, item.Uid)
	if not ok then
		return failed(err)
	end
	SoundKit.Play("Equip")
	if before[item.Slot] then
		panel.Pop(before[item.Slot], item)
	end
end

local function remove(item: GameData.Item)
	local robot = currentRobot()
	if not robot then
		return
	end
	local ok, err = GameData.RequestUnequip(robot.Id, item.Slot)
	if ok then
		SoundKit.Play("Unequip")
	else
		failed(err)
	end
end

-- Upgrade or repair, then show over the picture what it gave.
local function improve(item: GameData.Item, sound: string, request: (string) -> (boolean, string?))
	local ok, err = request(item.Uid)
	if not ok then
		return failed(err)
	end
	SoundKit.Play(sound)
	local after = GameData.GetInventory()[item.Uid]
	if after and selectedUid == item.Uid then
		panel.Pop(item, after)
	end
end

local function lock(item: GameData.Item)
	local ok, err = GameData.RequestLock(item.Uid, not item.Locked)
	if ok then
		SoundKit.Play("Lock")
	else
		failed(err)
	end
end

-- Sells or salvages these parts, after asking (twice when something rare is among them). Parts that are worth nothing in
-- Credits can only be salvaged: selling leaves them out, and they stay picked.
local function recycle(kind: string, all: { GameData.Item })
	local items: { GameData.Item } = {}
	for _, item in all do
		if kind ~= "Sell" or PartMath.sellValue(item.Raw) > 0 then
			table.insert(items, item)
		end
	end
	local left = #all - #items
	if #items == 0 then
		return
	end
	-- Best first, so the second question names the ones that hurt most.
	table.sort(items, function(a, b)
		return Theme.GetRarity(a.Rarity).Order > Theme.GetRarity(b.Rarity).Order
	end)
	local total, uids, rare, perRarity = 0, {}, {}, {}
	for _, item in items do
		total += if kind == "Sell" then PartMath.sellValue(item.Raw) else PartMath.salvageValue(item.Raw)
		table.insert(uids, item.Uid)
		perRarity[item.Rarity] = (perRarity[item.Rarity] or 0) + 1
		if Theme.GetRarity(item.Rarity).Order >= RARE_ORDER or item.Serial then
			table.insert(rare, item.DisplayName .. " (" .. item.Rarity .. (if item.Serial then " #" .. item.Serial else "") .. ")")
		end
	end
	local one = #items == 1
	local what = if one then items[1].DisplayName else #items .. " parts"
	local money = if kind == "Sell" then "Credits" else "Scrap"
	local function go()
		local ok, paid, err = GameData.RequestRecycle(kind, uids)
		if ok then
			SoundKit.Play(kind)
			say(string.format("%s for {%s:%d}", if kind == "Sell" then "Sold" else "Salvaged", money, paid), true)
		else
			failed(err)
		end
		if selecting then
			renderBulk()
		end
	end
	-- What is in there, by rarity: "12 Common, 3 Rare".
	local summary = {}
	for _, rarity in Rarities.Order do
		if perRarity[rarity] then
			table.insert(summary, perRarity[rarity] .. " " .. rarity)
		end
	end
	if #rare > MAX_NAMED then
		local more = #rare - MAX_NAMED
		rare = table.move(rare, 1, MAX_NAMED, 1, {})
		table.insert(rare, "and " .. more .. " more")
	end
	Dialog.Confirm(root, {
		Title = kind .. " " .. what .. "?",
		Text = (if one then "" else table.concat(summary, ", ") .. "\n") .. string.format("You get {%s:%d}. %s gone for good.", money, total, if one then "It is" else "They are")
			.. (if left > 0 then string.format("\n%d can only be salvaged and stay%s.", left, if left == 1 then "s" else "") else ""),
		Yes = kind,
		Danger = true,
	}, function()
		if #rare == 0 then
			return go()
		end
		Dialog.Confirm(root, {
			Title = if one then "This one is rare!" else "These are rare!",
			Text = table.concat(rare, ", ") .. ". Are you really sure?",
			Yes = "Yes, " .. string.lower(kind),
			Danger = true,
		}, go)
	end)
end

local function blocked(item: GameData.Item, action: string, reason: string)
	if reason == "Not enough" then
		local currency = if action == "Repair" then "Scrap" else "Credits"
		local cost = if action == "Repair" then PartMath.repairCost(item.Rarity, item.Condition) else PartMath.upgradeCost(item.Rarity, item.Level)
		say(string.format("You need {%s:%d} more", currency, math.max(1, math.ceil((cost or 0) - (GameData.GetCurrencies()[currency] or 0)))))
	elseif reason == "Locked" then
		say("Unlock it first")
	elseif reason == "On a robot" then
		for _, robot in GameData.GetRobots() do
			if robot.Parts[item.Slot] == item.Uid then
				return say("Take it off " .. robot.Name .. " first")
			end
		end
	elseif reason == "Salvage only" then
		say("This part can't be sold, only salvaged")
	elseif reason == "Max level" then
		say("This part is at its highest level")
	else
		say("Repairs can't improve it any further")
	end
end

local function equipBest()
	local robot = currentRobot()
	if equipping or not robot then
		return
	end
	local inventory = GameData.GetInventory()
	local before = wornBy(robot, inventory)
	local items = {}
	for _, item in inventory do
		table.insert(items, item)
	end
	if #items == 0 then
		return say("Craft some parts first")
	end
	equipping = true
	local after, changed, problem = table.clone(before), 0, nil :: string?
	local best = BestParts.pick(items, GameData.GetSlots(), before)
	for _, slot in GameData.GetSlots() do
		local item = best[slot]
		if item and (before[slot] == nil or before[slot].Uid ~= item.Uid) then
			local ok, err = GameData.RequestEquip(robot.Id, item.Uid)
			if not ok then
				problem = err or "failed"
				break
			end
			after[slot] = item
			changed += 1
		end
	end
	equipping = false
	select(nil) -- the robot itself comes into view
	if changed > 0 then
		SoundKit.Play("Equip")
		bench.Gains(before, after)
	end
	if problem then
		failed(problem)
	elseif changed == 0 then
		say("Already wearing your best parts", true)
	end
end

local function deleteRobot(robot: GameData.Robot)
	Dialog.Confirm(root, {
		Title = "Delete " .. robot.Name .. "?",
		Text = "Its parts go back to your list.",
		Yes = "Delete",
		Danger = true,
	}, function()
		local ok, err = GameData.RequestDeleteRobot(robot.Id)
		if ok then
			robotId = nil
			say(robot.Name .. " deleted", true)
			render()
		else
			failed(err)
		end
	end)
end

-- Picks every part on show, or only those of one rarity. If all of those are picked already, drops them instead.
local function togglePick(rarity: string?)
	local list, all = {}, true
	for _, item in partsOnShow(GameData.GetInventory()) do
		if canPick(item) and (rarity == nil or item.Rarity == rarity) then
			table.insert(list, item.Uid)
			all = all and picked[item.Uid] == true
		end
	end
	for _, uid in list do
		picked[uid] = if all then nil else true
	end
	grid.Mark(mark)
	renderBulk()
end

local function setSelecting(on: boolean)
	selecting = on
	table.clear(picked)
	render()
end

local function tapped(item: GameData.Item)
	if not selecting then
		SoundKit.Play("Click")
		select(item.Uid)
	elseif canPick(item) then
		picked[item.Uid] = if picked[item.Uid] then nil else true
		grid.Mark(mark)
		renderBulk()
	else
		say(if item.Locked then "Unlock that part to pick it" else "Take it off your robot first")
	end
end

----------------------------------------------------------------------

function Screen.Build(container: Frame, manager: any)
	root = container
	screens = manager

	-- Left: parts.
	local left = Ui.make("Frame", { Name = "Left", BackgroundTransparency = 1, Parent = container })
	local tabRow = Ui.make("Frame", { Name = "Tabs", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, ROW), Parent = left })
	local names = { ALL }
	for _, slot in GameData.GetSlots() do
		table.insert(names, slot)
	end
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / #names, -5, 1, 0), CellPadding = UDim2.fromOffset(6, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabRow })
	for i, name in names do
		local b = Ui.make("TextButton", { Name = name, Text = name, Font = Theme.Fonts.Heading, TextColor3 = P.White, AutoButtonColor = true, BackgroundColor3 = P.Steel700, BorderSizePixel = 0, LayoutOrder = i, Parent = tabRow })
		Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = b })
		Fluid.fitText(b, 15)
		Ui.corner(b, 8)
		Ui.sounds(b)
		tabs[name] = { Button = b, Stroke = Ui.stroke(b, P.Steel600, 1.5) }
		b.Activated:Connect(function()
			setTab(name)
		end)
	end
	local gridHost = Ui.make("Frame", { Name = "PartList", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, ROW + GAP), Size = UDim2.new(1, 0, 1, -2 * (ROW + GAP)), Parent = left })
	grid = PartGrid.new(gridHost, tapped)
	grid.Frame.Size = UDim2.fromScale(1, 1)
	empty = Ui.make("Frame", { Name = "Empty", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.new(1, -20, 0, 110), Visible = false, Parent = gridHost })
	emptyText = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, Parent = empty })
	emptyButton = Ui.button({ Name = "CraftOne", Text = "Craft", TextSize = 20, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(200, 54), Parent = empty }, "Accent")
	emptyButton.Activated:Connect(function()
		screens.Open("Craft")
	end)

	-- Under the list: how many parts fit, their order, and selling many.
	local bar = Ui.make("Frame", { Name = "ListBar", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, ROW), Parent = left })
	countLabel = Ui.label({ Name = "Count", Text = "", Font = Theme.Fonts.Heading, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(4, 0), Size = UDim2.new(0.3, -56, 1, 0), Parent = bar })
	Fluid.fitText(countLabel, 16)
	local more = Ui.button({ Name = "MoreSpace", Text = "+", Font = Theme.Fonts.Display, TextSize = 24, Position = UDim2.new(0.3, -48, 0, 0), Size = UDim2.fromOffset(44, ROW), Parent = bar }, "Primary")
	more.Activated:Connect(function()
		local _, room = GameData.GetCapacity()
		if room > 0 then
			SpacePopup.Show(root, room)
		end
	end)
	sortButton = Ui.button({ Name = "Sort", Text = "", TextSize = 15, Position = UDim2.new(0.3, 4, 0, 0), Size = UDim2.new(0.38, -10, 1, 0), Parent = bar }, "Ghost")
	sortButton.Activated:Connect(function()
		filter.Sort = SORTS[(table.find(SORTS, filter.Sort) or 0) % #SORTS + 1]
		grid.Frame.CanvasPosition = Vector2.zero
		render()
	end)
	bulkButton = Ui.button({ Name = "SellMany", Text = "", TextSize = 15, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.32, 0, 1, 0), Parent = bar }, "Ghost")
	bulkButton.Activated:Connect(function()
		setSelecting(not selecting)
	end)

	-- Right: the robot, and the selected part or the robot itself.
	local right = Ui.make("Frame", { Name = "Right", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Parent = container })
	below = Ui.panel({ Name = "Details", BackgroundColor3 = P.Steel900, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Parent = right })
	bench = RobotsBench.new(right, {
		PickRobot = function(id)
			robotId = id
			select(nil)
		end,
		NewRobot = function()
			local ok, err = GameData.RequestNewRobot()
			if not ok then
				failed(err)
			end
		end,
		EquipBest = equipBest,
		PickSlot = function(slot, item)
			selectedUid = item and item.Uid or nil
			setTab(slot)
			if item then
				grid.Reveal(item.Uid)
			end
		end,
		Use = function(robot)
			local ok, err = GameData.RequestSetActiveRobot(robot.Id)
			if not ok then
				failed(err)
			end
		end,
		Delete = deleteRobot,
	})
	bench.View.Size = UDim2.fromScale(1, 1)
	bench.View.Parent = below
	panel = PartPanel.new(below, {
		Equip = equip,
		Remove = remove,
		Upgrade = function(item)
			improve(item, "Upgrade", GameData.RequestUpgrade)
		end,
		Repair = function(item)
			improve(item, "Repair", GameData.RequestRepair)
		end,
		Sell = function(item)
			recycle("Sell", { item })
		end,
		Salvage = function(item)
			recycle("Salvage", { item })
		end,
		Lock = lock,
		Blocked = blocked,
	})
	local bulkPanel = Ui.panel({ Name = "Bulk", BackgroundColor3 = P.Steel900, Size = UDim2.fromScale(1, 1), Visible = false, Parent = right })
	bulk = RobotsBulk.new(bulkPanel, {
		Rarity = togglePick,
		All = function()
			togglePick(nil)
		end,
		Clear = function()
			table.clear(picked)
			grid.Mark(mark)
			renderBulk()
		end,
		Sell = function()
			recycle("Sell", pickedItems())
		end,
		Salvage = function()
			recycle("Salvage", pickedItems())
		end,
	})
	say = Toast.new(gridHost, { Bottom = 10 })

	Fluid.watch(container, function(size)
		local side = if size.X < Fluid.NARROW then 0.44 else 0.4
		left.Size = UDim2.new(1 - side, -12, 1, 0)
		right.Size = UDim2.new(side, 0, 1, 0)
		below.Size = UDim2.new(1, 0, 1, -bench.Layout(size.Y < Fluid.SHORT) - GAP)
	end)
	GameData.Changed:Connect(function(what)
		if what == "Currencies" and root.Visible then
			panel.RefreshMoney()
		end
	end)
	render()
end

function Screen.Refresh()
	render()
end

-- Selling many is over once the screen was closed.
function Screen.OnOpen()
	if selecting then
		setSelecting(false)
	end
end

-- Shows one part the next time the screen opens (or now, when it is open).
function Screen.Focus(uid: string?)
	selectedUid = uid
	tab = ALL
	if root then
		render()
		if uid then
			grid.Reveal(uid)
		end
	end
end

return Screen
