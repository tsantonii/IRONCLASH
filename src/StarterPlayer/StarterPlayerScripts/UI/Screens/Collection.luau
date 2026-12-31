--!strict
--[[
	Collection index
	Owner: Person 3 (World, UI and Events)

	Every component definition grouped by slot, discovered ones shown in full
	(coloured by the best rarity found so far, from Core's Collection data)
	and undiscovered ones as "???", with overall progress.
	Tap a part line to see its achievements: one per rarity, earned (✓) or the Credits still waiting
	for the first find at that rarity (Core pays them; PartMath.discoveryReward has the amounts).
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local Rarities = require(ReplicatedStorage.Config.Rarities)

local Theme = Ui.Theme
local P = Ui.P

local Seasons = require(game:GetService("ReplicatedStorage").Config.World.Seasons) :: any

local Screen = { Title = "Collection" }

local scroll: ScrollingFrame
local progressFill: Frame
local progressText: TextLabel
local achievements: ScrollingFrame
local selectedDef: string? = nil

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

local function renderAchievements()
	for _, c in achievements:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local def = selectedDef and GameData.GetDefinition(selectedDef)
	if not def then
		Ui.label({ Text = "Tap a part to see its achievements.", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, Parent = achievements })
		return
	end
	local entry = GameData.GetDiscovered()[def.Id]
	local have = entry and entry.Rarities or {}
	Ui.label({ Text = def.DisplayName, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, LayoutOrder = 0, Parent = achievements })
	local waiting = 0
	local where = if def.Boss then "Dropped only by the boss of level " .. def.Boss
		elseif def.Contender then "A rare drop from campaign robots past level 20, and sometimes in the parts shop"
		elseif def.Season then "Only during " .. (Seasons.Get(def.Season) and Seasons.Get(def.Season).DisplayName or def.Season)
		elseif def.Limited then "Only from the Limited Press while it is featured"
		else nil
	if where then
		Ui.label({ Text = where, TextColor3 = P.Gold, TextSize = Theme.TextSize.Small, LayoutOrder = 0, Parent = achievements })
	end
	for i, rarity in rewardRarities(def) do
		local earned = have[rarity] == true
		local amount = PartMath.discoveryReward(rarity)
		if not earned then
			waiting += amount
		end
		local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = i, Parent = achievements })
		Ui.label({ Text = rarity, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextColor3 = Theme.GetRarity(rarity).Color, Size = UDim2.new(0.55, 0, 0, 0), Parent = row })
		local v = Ui.label({
			Text = if earned then "✓ Earned" else "+" .. Ui.formatNumber(amount),
			TextSize = Theme.TextSize.Small,
			TextColor3 = if earned then P.SuccessGreen else P.Steel400,
			Position = UDim2.fromScale(0.55, 0),
			Size = UDim2.new(0.45, 0, 0, 0),
			Parent = row,
		})
		v.TextXAlignment = Enum.TextXAlignment.Right
		if not earned then
			v.Size = UDim2.new(0.45, -20, 0, 0)
			CurrencyIcon.new({ Size = 14, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 1), Parent = row }, "Credits")
		end
	end
	Ui.label({ Text = string.format("Still to earn: %s Credits", Ui.formatNumber(waiting)), TextColor3 = P.ElectricBlue, TextSize = Theme.TextSize.Small, LayoutOrder = 100, Parent = achievements })
end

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
				Model = { DefinitionId = def.Id, Rarity = bestRarity(discovered[def.Id]), Condition = 95 },
				LayoutOrder = i,
			})
			local entry = discovered[def.Id]
			local earned, possible = 0, 0
			for _, r in rewardRarities(def) do
				possible += 1
				if entry and entry.Rarities and entry.Rarities[r] then
					earned += 1
				end
			end
			local tag = Ui.make("TextLabel", { Text = string.format("★ %d/%d", earned, possible), Font = Theme.Fonts.Heading, TextSize = 11, TextColor3 = P.Gold, BackgroundColor3 = P.Steel900, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 66), Size = UDim2.fromOffset(56, 16), ZIndex = 3, Parent = card })
			Ui.corner(tag, 4)
			if def.Id == selectedDef then
				Ui.stroke(card, P.White, 3)
			end
			card.Activated:Connect(function()
				selectedDef = def.Id
				render()
			end)
			card.Parent = row
		end
	end

	local pct = if total > 0 then found / total else 0
	progressFill.Size = UDim2.fromScale(pct, 1)
	progressText.Text = string.format("%d / %d discovered (%d%%)", found, total, math.floor(pct * 100))
	renderAchievements()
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
		Size = UDim2.new(1, -250, 1, -36),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = container,
	})
	Ui.list(scroll, Enum.FillDirection.Vertical, 8)
	local side = Ui.panel({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 36), Size = UDim2.new(0, 238, 1, -36), BackgroundColor3 = P.Steel900, Parent = container })
	achievements = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = side })
	Ui.padding(achievements, 12)
	Ui.list(achievements, Enum.FillDirection.Vertical, 4)
	render()
end

function Screen.Refresh()
	render()
end

return Screen
