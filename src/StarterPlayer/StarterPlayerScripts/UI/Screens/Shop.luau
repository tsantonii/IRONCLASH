--!strict
--[[
	Shop screen: the parts shop's six offers and the time until new ones
	Owner: Person 3 (World, UI and Events)

	What is for sale, the prices and every sale are the server's (Core.PartShopService). The part shown is
	exactly the part you get: its condition, mutation, look and stats are already rolled.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local PartShop = require(ReplicatedStorage.Config.PartShop)
local Rarities = require(ReplicatedStorage.Config.Rarities)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Parts Shop" }

local CONFIRM_FROM = Rarities.Tiers.Legendary.Order -- dear parts ask for a second press

local list: ScrollingFrame
local clock: TextLabel
local buttons: { { Set: () -> () } } = {}
local shown: number? = nil

local function spaced(id: string): string
	return (string.gsub(id, "(%l)(%u)", "%1 %2"))
end

local function offerRow(stock: any, offer: any)
	local item = GameData.ToItem(offer.Component)
	if not item then
		return
	end
	local rarity = Theme.GetRarity(item.Rarity)
	local row = Ui.panel({ BackgroundColor3 = P.Steel900, LayoutOrder = offer.Index, Parent = list })
	local card = ItemCard.new({
		DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag,
		Size = UDim2.fromOffset(132, 162),
	})
	card.Position = UDim2.fromOffset(10, 10)
	card.Parent = row

	local info = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(154, 10), Size = UDim2.new(1, -164, 1, -66), ClipsDescendants = true, Parent = row })
	Ui.list(info, Enum.FillDirection.Vertical, 3)
	local badge = if offer.Special then "★ SPECIAL PART" elseif offer.Premium then "◆ PREMIUM PICK" else string.upper(item.Slot)
	Ui.label({ Text = badge, Font = Theme.Fonts.Display, TextSize = 12, TextColor3 = if offer.Special or offer.Premium then P.Gold else P.Steel400, LayoutOrder = 1, Parent = info })
	Ui.label({ Text = "Condition " .. item.Condition .. "% · " .. PartMath.conditionLabel(item.Condition), TextSize = Theme.TextSize.Small, LayoutOrder = 2, Parent = info })
	local looks = {}
	if item.Mutation ~= "None" then
		table.insert(looks, spaced(item.Mutation) .. " mutation")
	end
	if item.Variant ~= "Standard" then
		table.insert(looks, spaced(item.Variant) .. " look")
	end
	Ui.label({ Text = if #looks > 0 then table.concat(looks, " · ") else "No mutation", TextSize = Theme.TextSize.Small, TextColor3 = if item.Mutation ~= "None" then (Theme.GetVariant(item.Mutation) or rarity).Color else P.Steel400, LayoutOrder = 3, Parent = info })
	local stats = {}
	for stat, value in item.Stats do
		table.insert(stats, spaced(stat) .. " " .. Ui.formatNumber(math.floor(value * 10 + 0.5) / 10))
	end
	table.sort(stats)
	Ui.label({ Text = table.concat(stats, " · "), TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Steel400, LayoutOrder = 4, Parent = info })

	local buy = Ui.button({ Name = "Buy", Text = "", Sound = "", Font = Theme.Fonts.Display, TextSize = 18, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, -10), Size = UDim2.new(1, -164, 0, 46), Parent = row }, "Accent")
	local busy, armed = false, false
	local message: string? = nil
	local function set()
		local bought = GameData.IsShopBought(offer.Index)
		local afford = (GameData.GetCurrencies()[PartShop.Currency] or 0) >= offer.Price
		buy.Text = if bought then "BOUGHT ✓" elseif message then message elseif armed then "Press again to buy" else Ui.formatNumber(offer.Price) .. " ◈"
		buy.TextSize = if message or armed then 14 else 18
		buy.BackgroundTransparency = if bought or not afford then 0.55 else 0
	end
	table.insert(buttons, { Set = set })
	set()
	local function say(text: string)
		message = text
		set()
		task.delay(2, function()
			message = nil
			if buy.Parent then
				set()
			end
		end)
	end
	buy.Activated:Connect(function()
		if busy or message or GameData.IsShopBought(offer.Index) then
			return
		end
		if (GameData.GetCurrencies()[PartShop.Currency] or 0) < offer.Price then
			SoundKit.Play("Error")
			say(GameData.ErrorText("insufficient", PartShop.Currency))
			return
		end
		if Rarities.Tiers[item.Rarity].Order >= CONFIRM_FROM and not armed then
			armed = true
			SoundKit.Play("Click")
			set()
			task.delay(3, function()
				armed = false
				if buy.Parent then
					set()
				end
			end)
			return
		end
		busy = true
		local ok, err = GameData.RequestBuyShopPart(stock.Window, offer.Index)
		busy, armed = false, false
		if ok then
			SoundKit.Play("Upgrade")
			if buy.Parent then
				set()
			end
		else
			SoundKit.Play("Error")
			if buy.Parent then
				say(GameData.ErrorText(err, PartShop.Currency))
			end
		end
	end)
end

local function render()
	local stock = GameData.GetShop()
	if not stock then
		clock.Text = "Opening the shop..."
		return
	end
	if shown == stock.Window then
		for _, b in buttons do
			b.Set()
		end
		return
	end
	shown = stock.Window
	table.clear(buttons)
	for _, c in list:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for _, offer in stock.Offers do
		offerRow(stock, offer)
	end
end

function Screen.Build(container: Frame)
	Ui.label({ Text = "What you see is exactly what you get. Each part can be bought once.", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, Size = UDim2.new(0.6, 0, 0, 0), Position = UDim2.fromOffset(0, 6), Parent = container })
	clock = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextColor3 = P.Gold, Position = UDim2.new(0.6, 0, 0, 4), Size = UDim2.new(0.4, -10, 0, 0), Parent = container })
	clock.TextXAlignment = Enum.TextXAlignment.Right
	list = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = P.Steel600,
		Parent = container,
	})
	local grid = Ui.make("UIGridLayout", { CellSize = UDim2.new(0.5, -12, 0, 182), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	-- One column where two would be too narrow (phones held upright).
	local function fit()
		grid.CellSize = if list.AbsoluteSize.X < 620 then UDim2.new(1, -12, 0, 182) else UDim2.new(0.5, -12, 0, 182)
	end
	list:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	render()
	task.spawn(function()
		while container.Parent do
			local stock = GameData.GetShop()
			if container.Visible and stock then
				clock.Text = "New parts in " .. Ui.formatDuration(math.max(0, stock.EndsAt - Ui.serverNow()))
			end
			task.wait(0.5)
		end
	end)
end

function Screen.Refresh()
	render()
end

return Screen
