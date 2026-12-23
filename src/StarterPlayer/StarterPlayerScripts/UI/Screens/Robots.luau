--!strict
--[[
	Robots screen (parts and robots in one place)
	Owner: Person 3 (World, UI and Events)

	Left: every part you own, with slot filters, sorted rarest first. Each card shows its level and
	condition. The "+" by the part count sells more space (Components.SpacePopup).
	"Bulk sell or salvage" turns on picking: tap parts, or a rarity to pick (or drop) every part of it on show.
	Locked and equipped parts can't be picked, totals come from PartMath (the server's own numbers), and
	Mythic-or-better or serialized parts ask for a second confirmation.
	Right: robot preset tabs (with Delete, confirmed, disabled for the last preset), the robot's
	five slots, and the selected part: condition, level, stats, equip/remove, upgrade and lock.
	Under the robot: "Equip best" puts on the strongest parts you own (Shared.BestParts). Whatever got
	better pops up over the robot in green (Components.StatPop).

	Everything goes through GameData (Core's CoreClient). The server decides every outcome.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local Dialog = require(script.Parent.Parent.Lib.Dialog)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local PartAbility = require(script.Parent.Parent.Components.PartAbility)
local StatPop = require(script.Parent.Parent.Components.StatPop)
local SpacePopup = require(script.Parent.Parent.Components.SpacePopup)
local BestParts = require(ReplicatedStorage.Shared.BestParts)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local PartEconomy = require(ReplicatedStorage.Config.PartEconomy)
local Rarities = require(ReplicatedStorage.Config.Rarities)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Robots" }

local RARE_ORDER = 6 -- Mythic and above ask twice before salvaging or selling
local MAX_NAMED = 6 -- names listed in that second question

local root: Frame
local filterRow: Frame
local grid: ScrollingFrame
local recycleBar: Frame -- the bottom of the parts list: a button to start, or the picking tools
local startBar: Frame
type Chip = { Button: TextButton, Stroke: UIStroke, Name: TextLabel, Count: TextLabel, Dot: Frame }
local chips: { [string]: Chip } = {} -- one per rarity
local salvageButton: TextButton
local sellButton: TextButton
local recycleLabel: TextLabel
local tabs: Frame
local slotsRow: Frame
local readyRow: Frame
local detail: ScrollingFrame
local pops: Frame -- over the robot's picture
local bestButton: TextButton
local equipping = false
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

local PICK_HEIGHT = 192 -- the picking tools

-- Each rarity's chip: how many can be picked on show, and whether they are.
local function refreshChips()
	local total, on = {}, {}
	for _, item in sortedParts() do
		if canPick(item) then
			total[item.Rarity] = (total[item.Rarity] or 0) + 1
			if picked[item.Uid] then
				on[item.Rarity] = (on[item.Rarity] or 0) + 1
			end
		end
	end
	for rarity, chip in chips do
		local all, some = total[rarity] or 0, on[rarity] or 0
		local color = Theme.GetRarity(rarity).Color
		local full = all > 0 and some == all
		chip.Button.BackgroundColor3 = if full then P.Steel700:Lerp(color, 0.45) else P.Steel700
		chip.Button.BackgroundTransparency = if all == 0 then 0.6 else 0
		chip.Button.AutoButtonColor = all > 0
		chip.Stroke.Color = if some > 0 then P.White else P.Steel600
		chip.Stroke.Thickness = if full then 2 else 1.5
		chip.Name.TextTransparency = if all == 0 then 0.6 else 0
		chip.Dot.BackgroundTransparency = if all == 0 then 0.6 else 0
		chip.Count.Text = if all == 0 then "" elseif full then "✓ " .. all elseif some > 0 then some .. "/" .. all else tostring(all)
	end
end

local function refreshRecycleBar()
	recycleBar.Visible = selecting
	startBar.Visible = not selecting
	grid.Size = UDim2.new(1, 0, 1, -44 - (if selecting then PICK_HEIGHT + 6 else 58))
	if not selecting then
		return
	end
	refreshChips()
	local items = pickedItems()
	local scrap, credits = 0, 0
	for _, item in items do
		scrap += PartMath.salvageValue(item.Raw)
		credits += PartMath.sellValue(item.Raw)
	end
	recycleLabel.Text = if #items == 0 then "Tap a rarity to pick all of it, or tap single parts" else string.format("%d part%s picked", #items, if #items == 1 then "" else "s")
	salvageButton.Text = if #items == 0 then "Salvage" else "Salvage · " .. Ui.formatNumber(scrap) .. " Scrap"
	sellButton.Text = if #items == 0 then "Sell" else "Sell · " .. Ui.formatNumber(credits) .. " Credits"
	for _, b in { salvageButton, sellButton } do
		b.TextTransparency = if #items == 0 then 0.5 else 0
	end
end

-- What the list looked like last time: picking or selecting a part only moves the marks, so the pictures stay.
local gridKey = ""
local gridCards: { [string]: GuiObject } = {}

-- Hundreds of cards in one frame are a hitch. Every part gets an empty cell at once, so order and scrolling are right;
-- the cards in sight are made at once too, and the others a few per frame.
local CELL, GAP = Vector2.new(132, 150), 10
local CARDS_PER_FRAME = 6
local gridRun = 0 -- goes up when the list is made anew: the old one stops filling

-- The first and last card in sight.
local function cardsInSight(): (number, number)
	local scale = tabs.AbsoluteSize.Y / 40 -- on-screen sizes include the window's UIScale; the tab row is 40 tall
	if scale <= 0 or grid.AbsoluteSize.X <= 0 then
		return 1, 24
	end
	local columns = math.max(1, math.floor((grid.AbsoluteSize.X / scale - 4 + GAP) / (CELL.X + GAP)))
	local row = CELL.Y + GAP
	local top = math.max(0, math.floor((grid.CanvasPosition.Y / scale - 4) / row))
	local bottom = math.ceil((grid.CanvasPosition.Y + grid.AbsoluteSize.Y) / scale / row)
	return top * columns + 1, bottom * columns
end

local function markCard(uid: string, card: GuiObject)
	local mark = card:FindFirstChild("Mark")
	if mark then
		mark:Destroy()
	end
	if selecting and picked[uid] then
		local tick = Ui.make("TextLabel", { Name = "Mark", Text = "✓", Font = Theme.Fonts.Display, TextSize = 26, TextColor3 = P.White, BackgroundColor3 = P.SuccessGreen, Size = UDim2.fromOffset(34, 34), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.32), ZIndex = 4, Parent = card })
		Ui.corner(tick, 17)
	elseif not selecting and uid == selectedUid then
		local ring = Ui.make("Frame", { Name = "Mark", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = card })
		Ui.corner(ring, 10)
		Ui.stroke(ring, P.White, 3)
	end
end

local function markCards()
	for uid, card in gridCards do
		markCard(uid, card)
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
	gridRun += 1
	local run = gridRun
	local cells: { [number]: Frame } = {} -- those without their card yet
	for i in list do
		cells[i] = Ui.make("Frame", { Name = "Cell", BackgroundTransparency = 1, LayoutOrder = i, Parent = grid })
	end
	local function fill(i: number)
		local item, cell = list[i], cells[i]
		cells[i] = nil
		local card = ItemCard.new({
			DisplayName = item.DisplayName,
			Rarity = item.Rarity,
			Slot = item.Slot,
			Variant = item.Look,
			Model = item.Model,
			Tag = item.Tag,
			Equipped = GameData.IsEquipped(item.Uid),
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
		markCard(item.Uid, card)
		card.Parent = cell
	end
	local from, to = cardsInSight()
	for i = from, math.min(to, #list) do
		fill(i)
	end
	if next(cells) then
		task.spawn(function()
			local upcoming = 1
			while next(cells) do
				task.wait()
				if run ~= gridRun or not grid.Parent then
					return
				end
				local seen, last = cardsInSight() -- where the player has scrolled to comes first
				for _ = 1, CARDS_PER_FRAME do
					while seen <= last and cells[seen] == nil do
						seen += 1
					end
					while upcoming <= #list and cells[upcoming] == nil do
						upcoming += 1
					end
					if seen <= last then
						fill(seen)
					elseif upcoming <= #list then
						fill(upcoming)
					else
						return
					end
				end
			end
		end)
	end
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
			refreshRecycleBar() -- the rarities count what is on show
		end)
	end
	local count, cap = GameData.GetCapacity()
	Ui.label({ Text = string.format("%d/%d", count, cap), TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, AutomaticSize = Enum.AutomaticSize.None, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, Size = UDim2.fromOffset(58, 34), LayoutOrder = 60, Parent = filterRow })
	local more = Ui.button({ Name = "MoreSpace", Text = "+", Font = Theme.Fonts.Display, TextSize = 20, Size = UDim2.fromOffset(28, 28), LayoutOrder = 61, Parent = filterRow }, "Primary")
	more.Activated:Connect(function()
		if cap > 0 then
			SpacePopup.Show(root, cap)
		end
	end)
end

local function setSelecting(on: boolean)
	selecting = on
	table.clear(picked)
	renderGrid()
	refreshRecycleBar()
end

-- Picks every part on show, or only those of one rarity. If all of those are picked already, drops them instead.
local function togglePick(rarity: string?)
	local list, all = {}, true
	for _, item in sortedParts() do
		if canPick(item) and (rarity == nil or item.Rarity == rarity) then
			table.insert(list, item.Uid)
			all = all and picked[item.Uid] == true
		end
	end
	for _, uid in list do
		picked[uid] = if all then nil else true
	end
	markCards()
	refreshRecycleBar()
end

local function recycle(kind: string, only: { GameData.Item }?)
	local items = only or pickedItems()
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
			setStatus(string.format("%s %s for %s %s", if kind == "Sell" then "Sold" else "Salvaged", if #uids == 1 then items[1].DisplayName else #uids .. " parts", Ui.formatNumber(paid), currency), true)
			table.clear(picked)
			refreshRecycleBar()
		else
			setStatus(GameData.ErrorText(err))
		end
	end
	-- What is in there, by rarity: "12 Common, 3 Rare".
	local perRarity, summary = {}, {}
	for _, item in items do
		perRarity[item.Rarity] = (perRarity[item.Rarity] or 0) + 1
	end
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
		Title = (if kind == "Sell" then "Sell " else "Salvage ") .. (if #uids == 1 then items[1].DisplayName else #uids .. " parts") .. "?",
		Text = (if #uids == 1 then "" else table.concat(summary, ", ") .. ".\n") .. string.format("You get %s %s. %s gone for good.", Ui.formatNumber(total), currency, if #uids == 1 then "It is" else "They are"),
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

-- What a robot is wearing: { [slot] = item }.
local function worn(robot: GameData.Robot): { [string]: GameData.Item }
	local inventory = GameData.GetInventory()
	local parts = {}
	for slot, uid in robot.Parts do
		parts[slot] = inventory[uid]
	end
	return parts
end

local function showGains(before: { [string]: GameData.Item }, after: { [string]: GameData.Item })
	local slots = GameData.GetSlots()
	StatPop.Play(pops, BestParts.gains(before, after, slots), BestParts.power(after) - BestParts.power(before))
end

local function equipBest()
	local robot = currentRobot()
	if equipping or not robot then
		return
	end
	local before = worn(robot)
	local items = {}
	for _, item in GameData.GetInventory() do
		table.insert(items, item)
	end
	if #items == 0 then
		setStatus("Craft some parts first")
		return
	end
	equipping = true
	bestButton.Text = "..."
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
	bestButton.Text = "Equip best"
	if changed > 0 then
		SoundKit.Play("Equip")
		showGains(before, after)
	end
	if problem then
		setStatus(GameData.ErrorText(problem))
	elseif changed == 0 then
		setStatus("Already wearing your best parts", true)
	else
		setStatus(string.format("Best parts on: %d swapped", changed), true)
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
	PartAbility.panel({ LayoutOrder = 9, Parent = detail }, item.DefinitionId)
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
			local before = worn(robot)
			if onRobot then
				ok, err = GameData.RequestUnequip(robot.Id, item.Slot)
			else
				ok, err = GameData.RequestEquip(robot.Id, item.Uid)
			end
			if ok then
				SoundKit.Play(if onRobot then "Unequip" else "Equip")
				if not onRobot then
					local after = table.clone(before)
					after[item.Slot] = item
					showGains(before, after)
				end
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
	if canPick(item) then
		for i, kind in { "Salvage", "Sell" } do
			local value = if kind == "Sell" then PartMath.sellValue(item.Raw) else PartMath.salvageValue(item.Raw)
			local b = Ui.button({ Text = kind .. " · " .. Ui.formatNumber(value), TextSize = 14, LayoutOrder = 4 + i, Parent = buttons }, "Ghost")
			CurrencyIcon.onButton(b, if kind == "Sell" then "Credits" else "Scrap")
			b.Activated:Connect(function()
				recycle(kind, { item })
			end)
		end
	else
		line(if item.Locked then "Unlock it to sell or salvage it." else "Take it off your robot to sell or salvage it.", P.Steel400, 60)
	end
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
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(CELL.X, CELL.Y), CellPadding = UDim2.fromOffset(GAP, GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), Parent = grid })
	startBar = Ui.panel({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = P.Steel900, Parent = left })
	Ui.label({ Text = "Too many parts? Clear out lots at once.", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -260, 0, 40), AutomaticSize = Enum.AutomaticSize.None, TextYAlignment = Enum.TextYAlignment.Center, Parent = startBar })
	local begin = Ui.button({ Text = "Bulk sell or salvage", TextSize = 15, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(230, 40), Parent = startBar }, "Accent")
	begin.Activated:Connect(function()
		setSelecting(true)
	end)

	recycleBar = Ui.panel({ Name = "PickTools", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, PICK_HEIGHT), BackgroundColor3 = P.Steel900, Visible = false, Parent = left })
	recycleLabel = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -262, 0, 28), AutomaticSize = Enum.AutomaticSize.None, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Center, Parent = recycleBar })
	local tools = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(236, 28), Parent = recycleBar })
	Ui.list(tools, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	local function tool(order: number, text: string, fn: () -> ())
		Ui.button({ Name = text, Text = text, TextSize = 12, LayoutOrder = order, Size = UDim2.fromOffset(74, 28), Parent = tools }, "Ghost").Activated:Connect(fn)
	end
	tool(1, "Pick all", function()
		togglePick(nil)
	end)
	tool(2, "Clear", function()
		table.clear(picked)
		markCards()
		refreshRecycleBar()
	end)
	tool(3, "Done", function()
		setSelecting(false)
	end)

	-- Every rarity, lowest first.
	local rarityGrid = Ui.make("Frame", { Name = "Rarities", BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 44), Size = UDim2.new(1, -16, 0, 94), Parent = recycleBar })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.2, -5, 0, 28), CellPadding = UDim2.fromOffset(6, 5), SortOrder = Enum.SortOrder.LayoutOrder, Parent = rarityGrid })
	for i, rarity in Rarities.Order do
		local chip = Ui.make("TextButton", { Name = rarity, Text = "", BackgroundColor3 = P.Steel700, LayoutOrder = i, Parent = rarityGrid })
		Ui.corner(chip, 7)
		Ui.sounds(chip)
		local dot = Ui.make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 7, 0.5, 0), Size = UDim2.fromOffset(9, 9), Parent = chip })
		Ui.corner(dot, 5)
		Ui.stroke(dot, P.White, 1, 0.6) -- Secret is nearly black
		Ui.styleWith(dot, Theme.GetRarity(rarity))
		local function text(props: { [string]: any }): TextLabel
			props.Font, props.TextSize, props.TextWrapped = Theme.Fonts.Heading, 12, false
			props.AutomaticSize, props.TextYAlignment = Enum.AutomaticSize.None, Enum.TextYAlignment.Center
			props.Position, props.Size, props.Parent = UDim2.fromOffset(21, 0), UDim2.new(1, -27, 1, 0), chip
			return Ui.label(props)
		end
		chips[rarity] = {
			Button = chip,
			Dot = dot,
			Stroke = Ui.stroke(chip, P.Steel600, 1.5),
			Name = text({ Text = rarity }),
			Count = text({ Text = "", TextXAlignment = Enum.TextXAlignment.Right }),
		}
		chip.Activated:Connect(function()
			togglePick(rarity)
		end)
	end

	salvageButton = Ui.button({ Name = "Salvage", Text = "Salvage", TextSize = 14, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -8), Size = UDim2.new(0.5, -11, 0, 38), Parent = recycleBar }, "Accent")
	sellButton = Ui.button({ Name = "Sell", Text = "Sell", TextSize = 14, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -8), Size = UDim2.new(0.5, -11, 0, 38), Parent = recycleBar }, "Primary")
	salvageButton.Activated:Connect(function()
		recycle("Salvage")
	end)
	sellButton.Activated:Connect(function()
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
	preview, setPreview = PartIcon.robot({ Name = "RobotPreview", Position = UDim2.fromOffset(0, 230), Size = UDim2.new(0.36, -6, 1, -278), Parent = right }, {})
	Ui.stroke(preview, P.Steel600, 1.5, 0.3)
	pops = Ui.make("Frame", { Name = "StatPops", BackgroundTransparency = 1, Position = preview.Position, Size = preview.Size, ZIndex = 10, Parent = right })
	bestButton = Ui.button({ Name = "EquipBest", Text = "Equip best", TextSize = 15, Sound = "", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(0.36, -6, 0, 40), Parent = right }, "Primary")
	bestButton.Activated:Connect(equipBest)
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
