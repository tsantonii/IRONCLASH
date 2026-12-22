--!strict
--[[
	Shop screen: the shop's six parts, its three controllers, and the time until new ones
	Owner: Person 3 (World, UI and Events)

	Two pages, Parts and Controllers. The controllers page also shows the ones the player owns; pressing one
	puts it in use (or away).

	What is for sale, the prices and every sale are the server's (Core.PartShopService). The part shown is
	exactly the part you get: its condition, mutation, look and stats are already rolled.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local Settings = require(script.Parent.Parent.Lib.Settings)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local PartShop = require(ReplicatedStorage.Config.PartShop)
local Rarities = require(ReplicatedStorage.Config.Rarities)

local Controllers = require(ReplicatedStorage.Config.Controllers)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local ControllerIcon = require(script.Parent.Parent.Components.ControllerIcon)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Shop" }

local CONFIRM_FROM = Rarities.Tiers.Legendary.Order -- dear parts ask for a second press

local pages: { [string]: GuiObject } = {}
local tabs: { [string]: TextButton } = {}
local hint: TextLabel
local offersRow: Frame
local ownedRow: Frame
local controllersShown = ""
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
	local coin = CurrencyIcon.onButton(buy, PartShop.Currency, 24)
	local busy, armed = false, false
	local message: string? = nil
	local function set()
		local bought = GameData.IsShopBought(offer.Index)
		local afford = (GameData.GetCurrencies()[PartShop.Currency] or 0) >= offer.Price
		buy.Text = if bought then "BOUGHT ✓" elseif message then message elseif armed then "Press again to buy" else Ui.formatNumber(offer.Price)
		coin.Visible = not (bought or message or armed)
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

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function buffText(controller: any): string
	return string.format("+%d%%", controller.Buff * 100 + 0.5)
end

local function controllerOffer(stock: any, offer: any, owned: boolean)
	local controller = Controllers.List[offer.Id]
	local rarity = Theme.GetRarity(controller.Rarity)
	local tile = Ui.panel({ Size = UDim2.new(1 / Controllers.Offers, -10, 1, 0), LayoutOrder = offer.Index, BackgroundColor3 = Color3.new(1, 1, 1), Parent = offersRow })
	Ui.gradient(tile, { P.Steel900:Lerp(rarity.Color, 0.3), P.Steel900 }, false, 90)
	Ui.styleWith(tile:FindFirstChildOfClass("UIStroke") :: UIStroke, rarity)
	local icon = ControllerIcon.new({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.fromOffset(126, 90), Parent = tile }, offer.Id)
	-- It floats a little.
	if not Settings.Get("ReduceEffects") then
		TweenService:Create(icon, TweenInfo.new(1.8 + offer.Index * 0.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Position = UDim2.new(0.5, 0, 0, 22) }):Play()
	end
	Ui.label({ Text = controller.Name, Font = Theme.Fonts.Heading, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, Position = UDim2.fromOffset(0, 118), Parent = tile })
	Ui.styleWith(Ui.label({ Text = controller.Rarity, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 138), Parent = tile }), rarity)
	Ui.label({ Text = buffText(controller) .. " robot stats", Font = Theme.Fonts.Display, TextSize = 16, TextColor3 = P.SuccessGreen, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 158), Parent = tile })
	local buy = Ui.button({ Text = if owned then "OWNED ✓" else Ui.formatNumber(controller.Price), Sound = "", Font = Theme.Fonts.Display, TextSize = 17, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(1, -20, 0, 42), Parent = tile }, if owned then "Ghost" else "Accent")
	if owned then
		buy.BackgroundTransparency = 0.5
		return
	end
	local coin = CurrencyIcon.onButton(buy, Controllers.Currency)
	if (GameData.GetCurrencies()[Controllers.Currency] or 0) < controller.Price then
		buy.BackgroundTransparency = 0.55
	end
	local busy, armed = false, false
	local function say(text: string, seconds: number, after: (() -> ())?)
		buy.Text, buy.TextSize, coin.Visible = text, 13, false
		task.delay(seconds, function()
			if after then
				after()
			end
			if buy.Parent and buy.Text == text then
				buy.Text, buy.TextSize, coin.Visible = Ui.formatNumber(controller.Price), 17, true
			end
		end)
	end
	buy.Activated:Connect(function()
		if busy then
			return
		end
		if (GameData.GetCurrencies()[Controllers.Currency] or 0) < controller.Price then
			SoundKit.Play("Error")
			say(GameData.ErrorText("insufficient", Controllers.Currency), 2)
			return
		end
		if Rarities.Tiers[controller.Rarity].Order >= CONFIRM_FROM and not armed then
			armed = true
			SoundKit.Play("Click")
			say("Press again to buy", 3, function()
				armed = false
			end)
			return
		end
		busy = true
		local ok, err = GameData.RequestBuyController(stock.Window, offer.Index)
		busy = false
		SoundKit.Play(if ok then "Upgrade" else "Error")
		if not ok and buy.Parent then
			say(GameData.ErrorText(err, Controllers.Currency), 2)
		end
	end)
end

local function renderControllers(stock: any)
	local mine = GameData.GetControllers()
	-- Build again only when something on the page changed.
	local key = { tostring(stock.Window), tostring(mine.Equipped) }
	for _, id in Controllers.Order do
		table.insert(key, if mine.Owned[id] then "1" else "0")
	end
	local money = GameData.GetCurrencies()[Controllers.Currency] or 0
	for _, offer in stock.Controllers do
		table.insert(key, if money >= Controllers.List[offer.Id].Price then "y" else "n")
	end
	local now = table.concat(key, ",")
	if now == controllersShown then
		return
	end
	controllersShown = now
	clear(offersRow)
	clear(ownedRow)
	for _, offer in stock.Controllers do
		controllerOffer(stock, offer, mine.Owned[offer.Id] == true)
	end
	for i, id in Controllers.Order do
		local controller = Controllers.List[id]
		local owned, used = mine.Owned[id] == true, mine.Equipped == id
		local rarity = Theme.GetRarity(controller.Rarity)
		local tile = Ui.button({ Text = "", Sound = "", LayoutOrder = i, BackgroundTransparency = if owned then 0 else 0.6, Parent = ownedRow }, "Ghost")
		local stroke = tile:FindFirstChildOfClass("UIStroke") :: UIStroke
		if used then
			stroke.Color, stroke.Thickness = P.SuccessGreen, 2.5
		elseif owned then
			stroke.Color = rarity.Color
		end
		ControllerIcon.new({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(59, 42), Parent = tile }, id, not owned)
		Ui.label({ Text = buffText(controller), Font = Theme.Fonts.Display, TextSize = 14, TextColor3 = if owned then rarity.Color else P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 58), Parent = tile })
		Ui.label({ Text = if used then "In use" elseif owned then "Use" else controller.Rarity, TextSize = 12, TextWrapped = false, TextColor3 = if used then P.SuccessGreen elseif owned then P.White else P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 76), Parent = tile })
		tile.Activated:Connect(function()
			if not owned then
				SoundKit.Play("Error")
				return
			end
			SoundKit.Play("Equip")
			GameData.RequestEquipController(if used then nil else id)
		end)
	end
end

local HINTS = {
	Parts = "What you see is exactly what you get. Each part can be bought once.",
	Controllers = "The controller in use lifts every robot stat but weight. Timing still wins fights.",
}

function Screen.Tab(name: string)
	for key, page in pages do
		page.Visible = key == name
		tabs[key].TextColor3 = if key == name then P.Gold else P.Steel400
		;(tabs[key]:FindFirstChildOfClass("UIStroke") :: UIStroke).Color = if key == name then P.Gold else P.Steel600
	end
	hint.Text = HINTS[name]
end

local function render()
	local stock = GameData.GetShop()
	if not stock then
		clock.Text = "Opening the shop..."
		return
	end
	renderControllers(stock)
	if shown == stock.Window then
		for _, b in buttons do
			b.Set()
		end
		return
	end
	shown = stock.Window
	table.clear(buttons)
	clear(list)
	for _, offer in stock.Offers do
		offerRow(stock, offer)
	end
end

function Screen.Build(container: Frame)
	for i, name in { "Parts", "Controllers" } do
		tabs[name] = Ui.button({ Text = if name == "Parts" then "🔧 Parts" else "🎮 Controllers", Sound = "Tab", Position = UDim2.fromOffset((i - 1) * 158, 0), Size = UDim2.fromOffset(150, 36), Parent = container }, "Ghost")
		tabs[name].Activated:Connect(function()
			Screen.Tab(name)
		end)
	end
	hint = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, Position = UDim2.fromOffset(2, 44), Parent = container })
	clock = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextColor3 = P.Gold, Position = UDim2.new(0.6, 0, 0, 4), Size = UDim2.new(0.4, -10, 0, 0), Parent = container })
	clock.TextXAlignment = Enum.TextXAlignment.Right
	list = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.new(1, 0, 1, -70),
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

	local controllers = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 1, -70), CanvasSize = UDim2.fromOffset(0, 396), ScrollBarThickness = 6, ScrollBarImageColor3 = P.Steel600, Parent = container })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 4), Parent = controllers })
	offersRow = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 240), Parent = controllers })
	Ui.list(offersRow, Enum.FillDirection.Horizontal, 14, Enum.HorizontalAlignment.Center)
	Ui.label({ Text = "MY CONTROLLERS", Font = Theme.Fonts.Display, TextSize = 13, TextColor3 = P.Steel400, Position = UDim2.fromOffset(2, 258), Parent = controllers })
	ownedRow = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 282), Size = UDim2.new(1, 0, 0, 100), Parent = controllers })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / #Controllers.Order, -8, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = ownedRow })
	pages.Parts, pages.Controllers = list, controllers
	Screen.Tab("Parts")
	render()
	task.spawn(function()
		while container.Parent do
			local stock = GameData.GetShop()
			if container.Visible and stock then
				clock.Text = "New stock in " .. Ui.formatDuration(math.max(0, stock.EndsAt - Ui.serverNow()))
			end
			task.wait(0.5)
		end
	end)
end

function Screen.Refresh()
	render()
end

return Screen
