--!strict
--[[
	Collection index
	Owner: Person 3 (World, UI and Events)

	Left: every part there is as a card, with a tab per slot that also shows how many of them are found. Parts not found
	yet are a dark outline. A card's gold line counts its finds: one per rarity it can have.
	Right: how far the whole collection is, per rarity, or, for a tapped part, its rarities with the Credits a first find
	pays (Core pays them; PartMath.discoveryReward has the amounts).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local Ui = require(UI.Lib.Ui)
local GameData = require(UI.Lib.GameData)
local CurrencyIcon = require(UI.Components.CurrencyIcon)
local Fluid = require(UI.Components.Fluid)
local ItemCard = require(UI.Components.ItemCard)
local PartIcon = require(UI.Components.PartIcon)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local PartEconomy = require(ReplicatedStorage.Config.PartEconomy)
local Rarities = require(ReplicatedStorage.Config.Rarities)
local Seasons = require(ReplicatedStorage.Config.World.Seasons) :: any

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Collection" }

local ALL = "All"
local CURRENCY = PartEconomy.Discovery.Currency
local TABS = 52

type Card = { Button: TextButton, Key: string, Ring: UIStroke? }

local grid: ScrollingFrame
local side: ScrollingFrame
local back: TextButton
local tabs: { [string]: { Button: TextButton, Stroke: UIStroke, Count: TextLabel, Fill: Frame } } = {}
local cards: { [string]: Card } = {}
local tab = ALL
local selectedDef: string? = nil

local sorted: { GameData.Definition } = {} -- by slot, then by name of the line
for _, def in GameData.GetDefinitions() do
	table.insert(sorted, def)
end
do
	local slotOrder = {}
	for i, slot in GameData.GetSlots() do
		slotOrder[slot] = i
	end
	table.sort(sorted, function(a, b)
		if a.Slot ~= b.Slot then
			return slotOrder[a.Slot] < slotOrder[b.Slot]
		end
		return a.Id < b.Id
	end)
end

-- Rarities this part can have that pay a first-find reward, in order.
local function rewardRarities(definition: any): { string }
	local list = {}
	for _, r in Rarities.Order do
		if PartMath.discoveryReward(r) > 0 and Rarities.canHave(definition, r) then
			table.insert(list, r)
		end
	end
	return list
end

-- Highest rarity the player has found of this definition ("Common" styling if none).
local function bestRarity(entry: any): string
	local best, bestOrder = "Common", 0
	for rarity in entry and entry.Rarities or {} do
		local order = Theme.GetRarity(rarity).Order
		if order > bestOrder then
			best, bestOrder = rarity, order
		end
	end
	return best
end

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

----------------------------------------------------------------------
-- The right side
----------------------------------------------------------------------

-- A row with a name at the left and something at the right, over a bar that shows how far it is.
local function row(order: number, name: string, color: Color3, share: number, right: string)
	local frame = Ui.make("Frame", { BackgroundColor3 = P.Steel700, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = order, Parent = side })
	Ui.corner(frame, 6)
	if share > 0 then
		local bar = Ui.make("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.7, BorderSizePixel = 0, Size = UDim2.fromScale(math.clamp(share, 0.02, 1), 1), Parent = frame })
		Ui.corner(bar, 6)
	end
	Ui.label({ Text = name, Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = color, TextWrapped = false, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.5, -10, 1, 0), Parent = frame })
	CurrencyIcon.line({ Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = if right == "✓ Found" then P.SuccessGreen else P.White, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.new(0.5, 0, 0, 0), Parent = frame }, right)
end

local function heading(order: number, text: string)
	Ui.label({ Text = text, Font = Theme.Fonts.Display, TextSize = 20, LayoutOrder = order, Parent = side })
end

local function renderOverview(discovered: any)
	local found, finds, possible = 0, {} :: { [string]: number }, {} :: { [string]: number }
	local waiting = 0
	for _, def in sorted do
		local entry = discovered[def.Id]
		found += if entry then 1 else 0
		for _, rarity in rewardRarities(def) do
			possible[rarity] = (possible[rarity] or 0) + 1
			if entry and entry.Rarities and entry.Rarities[rarity] then
				finds[rarity] = (finds[rarity] or 0) + 1
			else
				waiting += PartMath.discoveryReward(rarity)
			end
		end
	end
	heading(1, string.format("%d of %d parts found", found, #sorted))
	CurrencyIcon.line({ TextSize = 15, TextColor3 = P.Steel400:Lerp(P.White, 0.4), LayoutOrder = 2, Parent = side }, string.format("Rewards still to earn: {%s:%d}", CURRENCY, waiting))
	for i, rarity in Rarities.Order do
		if possible[rarity] then
			local have = finds[rarity] or 0
			row(10 + i, rarity, ItemCard.color(rarity), have / possible[rarity], have .. " / " .. possible[rarity])
		end
	end
end

local function renderPart(def: GameData.Definition, entry: any)
	local best = bestRarity(entry)
	local head = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 108), LayoutOrder = 1, Parent = side })
	local picture = PartIcon.part({ Size = UDim2.fromOffset(108, 108), Parent = head }, { DefinitionId = def.Id, Rarity = best, Condition = 95 }, { Locked = entry == nil })
	Ui.stroke(picture, if entry then Theme.GetRarity(best).Color else P.Steel600, 2)
	local where = if def.Boss then "Dropped by the boss of level " .. def.Boss
		elseif def.Contender then "A rare drop from fights past level 20"
		elseif def.Season then "Only during " .. (if Seasons.Get(def.Season) then Seasons.Get(def.Season).DisplayName else def.Season)
		elseif def.Limited then "From the Limited Press"
		else "From the machines in Craft"
	local words = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(120, 0), Size = UDim2.new(1, -120, 1, 0), Parent = head })
	Ui.make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center, Parent = words })
	Ui.label({ Text = if entry then def.DisplayName else "???", Font = Theme.Fonts.Display, TextSize = 19, LayoutOrder = 1, Parent = words })
	Ui.label({ Text = def.Slot, Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = P.Steel400:Lerp(P.White, 0.3), LayoutOrder = 2, Parent = words })
	Ui.label({ Text = where, TextSize = 14, TextColor3 = P.Gold, LayoutOrder = 3, Parent = words })
	Ui.label({ Text = "Rewards for the first find of each rarity", TextSize = 14, TextColor3 = P.Steel400:Lerp(P.White, 0.3), LayoutOrder = 2, Parent = side })
	for i, rarity in rewardRarities(def) do
		local earned = entry ~= nil and entry.Rarities ~= nil and entry.Rarities[rarity] == true
		row(10 + i, rarity, ItemCard.color(rarity), if earned then 1 else 0, if earned then "✓ Found" else string.format("{%s:%d}", CURRENCY, PartMath.discoveryReward(rarity)))
	end
end

----------------------------------------------------------------------

local render: () -> ()

local function markSelected()
	for id, card in cards do
		local on = id == selectedDef
		if on and not card.Ring then
			local ring = Ui.make("Frame", { Name = "Ring", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = card.Button })
			Ui.corner(ring, 10)
			card.Ring = Ui.stroke(ring, P.White, 3.5)
		elseif not on and card.Ring then
			(card.Ring.Parent :: Instance):Destroy()
			card.Ring = nil
		end
	end
end

local function renderSide()
	clear(side)
	local discovered = GameData.GetDiscovered()
	local def = selectedDef and GameData.GetDefinition(selectedDef)
	back.Visible = def ~= nil
	side.Size = UDim2.new(1, 0, 1, if def then -60 else 0)
	if def then
		renderPart(def, discovered[def.Id])
	else
		renderOverview(discovered)
	end
end

local function select(id: string?)
	selectedDef = id
	side.CanvasPosition = Vector2.zero
	markSelected()
	renderSide()
end

render = function()
	local discovered = GameData.GetDiscovered()
	local found, total = { [ALL] = 0 }, { [ALL] = #sorted }
	for i, def in sorted do
		local entry = discovered[def.Id]
		total[def.Slot] = (total[def.Slot] or 0) + 1
		if entry then
			found[def.Slot] = (found[def.Slot] or 0) + 1
			found[ALL] += 1
		end
		local earned, possible = 0, 0
		for _, r in rewardRarities(def) do
			possible += 1
			earned += if entry and entry.Rarities and entry.Rarities[r] then 1 else 0
		end
		-- A card is made anew only when something was found.
		local best = bestRarity(entry)
		local key = string.format("%s|%d|%s", best, earned, tostring(entry ~= nil))
		local card = cards[def.Id]
		if not card or card.Key ~= key then
			if card then
				card.Button:Destroy()
			end
			local button = ItemCard.new({
				DisplayName = def.DisplayName,
				Rarity = best,
				Slot = def.Slot,
				Locked = entry == nil,
				Model = { DefinitionId = def.Id, Rarity = best, Condition = 95 },
				Note = string.format("★ %d / %d", earned, possible),
				Size = UDim2.fromScale(1, 1),
				LayoutOrder = i,
			})
			button.Name = def.Id
			button.Activated:Connect(function()
				select(if selectedDef == def.Id then nil else def.Id)
			end)
			button.Parent = grid
			cards[def.Id] = { Button = button, Key = key, Ring = nil }
		end
		cards[def.Id].Button.Visible = tab == ALL or tab == def.Slot
	end
	for name, t in tabs do
		local have, all = found[name] or 0, total[name] or 0
		local on = name == tab
		t.Count.Text = have .. " / " .. all
		t.Fill.Size = UDim2.fromScale(if all > 0 then have / all else 0, 1)
		t.Button.BackgroundColor3 = if on then P.Steel700:Lerp(P.ElectricBlue, 0.45) else P.Steel700
		t.Stroke.Color = if on then P.White else P.Steel600
	end
	markSelected()
	renderSide()
end

function Screen.Build(container: Frame)
	local left = Ui.make("Frame", { Name = "Left", BackgroundTransparency = 1, Size = UDim2.new(0.66, -10, 1, 0), Parent = container })
	local tabRow = Ui.make("Frame", { Name = "Tabs", BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 0, TABS), Parent = left })
	local names = { ALL }
	for _, slot in GameData.GetSlots() do
		table.insert(names, slot)
	end
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / #names, -5, 1, 0), CellPadding = UDim2.fromOffset(6, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabRow })
	for i, name in names do
		local b = Ui.make("TextButton", { Name = name, Text = "", AutoButtonColor = true, BackgroundColor3 = P.Steel700, BorderSizePixel = 0, LayoutOrder = i, Parent = tabRow })
		Ui.corner(b, 8)
		Ui.sounds(b)
		local function text(y: number, height: number, props: { [string]: any }): TextLabel
			props.TextXAlignment, props.TextYAlignment, props.AutomaticSize, props.Parent = Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Enum.AutomaticSize.None, b
			props.Position, props.Size = UDim2.fromOffset(4, y), UDim2.new(1, -8, 0, height)
			local label = Ui.label(props)
			Fluid.fitText(label, 15)
			return label
		end
		text(5, 18, { Text = name, Font = Theme.Fonts.Heading })
		local track = Ui.make("Frame", { BackgroundColor3 = P.Steel900, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -5), Size = UDim2.new(1, -16, 0, 5), Parent = b })
		Ui.corner(track, 3)
		local fill = Ui.make("Frame", { BackgroundColor3 = P.SuccessGreen, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = track })
		Ui.corner(fill, 3)
		tabs[name] = { Button = b, Stroke = Ui.stroke(b, P.Steel600, 1.5), Count = text(23, 17, { Text = "", Font = Theme.Fonts.Display, TextColor3 = P.Steel400:Lerp(P.White, 0.5) }), Fill = fill }
		b.Activated:Connect(function()
			if tab ~= name then
				tab = name
				grid.CanvasPosition = Vector2.zero
				render()
			end
		end)
	end
	grid = Ui.make("ScrollingFrame", { Name = "Parts", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, TABS + 8), Size = UDim2.new(1, 0, 1, -TABS - 8), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, ScrollBarImageColor3 = P.Steel600, Parent = left })
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 12), Parent = grid })
	local layout: UIGridLayout = Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	Fluid.watch(grid, function(size)
		local room = size.X - 16
		local columns = math.max(4, math.floor((room + 10) / 164))
		local width = math.floor((room - (columns - 1) * 10) / columns) - 1
		layout.CellSize = UDim2.fromOffset(width, math.floor(width * 1.14))
	end)

	local panel = Ui.panel({ Name = "Details", BackgroundColor3 = P.Steel900, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.34, 0, 1, 0), Parent = container })
	side = Ui.make("ScrollingFrame", { Name = "Rewards", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, ScrollBarImageColor3 = P.Steel600, Parent = panel })
	Ui.padding(side, 12)
	Ui.list(side, Enum.FillDirection.Vertical, 5)
	back = Ui.button({ Name = "ShowAll", Text = "Show everything", TextSize = 16, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -8), Size = UDim2.new(1, -20, 0, 46), Visible = false, Parent = panel }, "Ghost")
	back.Activated:Connect(function()
		select(nil)
	end)
	render()
end

function Screen.Refresh()
	render()
end

return Screen
