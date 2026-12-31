--!strict
--[[
	Shop screen: six parts, three controllers, and the time until new ones
	Owner: Person 3 (World, UI and Events)

	Two pages, Parts and Controllers, each with all its offers in view and the price on the button that buys it.
	The controllers page also shows the ones the player owns; pressing one puts it in use (or away).
	Buttons change in place when the player's money does; offers are only built again when the stock changes.

	What is for sale, the prices and every sale are the server's (Core.PartShopService). The part shown is
	exactly the part you get: its condition, mutation, look and stats are already rolled.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local ScreenKit = require(script.Parent.Parent.Lib.ScreenKit)
local InfoPanel = require(script.Parent.Parent.Lib.InfoPanel)
local GameData = require(script.Parent.Parent.Lib.GameData)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local ControllerIcon = require(script.Parent.Parent.Components.ControllerIcon)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local PartShop = require(ReplicatedStorage.Config.PartShop)
local Rarities = require(ReplicatedStorage.Config.Rarities)
local Controllers = require(ReplicatedStorage.Config.Controllers)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Shop" }

local CONFIRM_FROM = Rarities.Tiers.Legendary.Order -- dear things ask for a second press

local pages: { [string]: Frame } = {}
local markTab: (any) -> ()
local clock: TextLabel
local partsGrid: Frame
local offersRow: Frame
local ownedRow: Frame
local waiting: Frame? = nil
local partsShown: number? = nil -- the stock the parts were built from
local controllersShown = ""
local partButtons: { () -> () } = {}
local controllerButtons: { () -> () } = {}

local function spaced(id: string): string
	return (string.gsub(id, "(%l)(%u)", "%1 %2"))
end

type Offer = {
	Order: number,
	Name: string,
	Rarity: string,
	Badge: string?,
	Lines: { { Text: string, Color: Color3? } }, -- the last ones go first when there is little room
	Picture: (props: { [string]: any }) -> any,
	Price: number,
	Currency: string,
	Done: () -> string?, -- "Bought" once it can't be bought any more
	Buy: () -> (boolean, string?),
}

-- One thing for sale: picture, name, what matters about it, and the button with its price.
-- Returns what puts the button right again after money or ownership changed.
local function offerCard(parent: Instance, o: Offer): () -> ()
	local rarity = Theme.GetRarity(o.Rarity)
	local tile = Ui.panel({ Name = "Offer" .. o.Order, LayoutOrder = o.Order, BackgroundColor3 = P.Steel900, Parent = parent })
	Ui.styleWith(tile:FindFirstChildOfClass("UIStroke") :: UIStroke, rarity)
	local picture = o.Picture({ Position = UDim2.fromOffset(10, 10), Size = UDim2.new(0.38, -10, 1, -76), Parent = tile })
	Ui.corner(picture, 8)
	if o.Badge then
		local badge = ScreenKit.center({ Text = o.Badge, Font = Theme.Fonts.Display, TextSize = 13, TextColor3 = P.Steel900, BackgroundTransparency = 0, BackgroundColor3 = P.Gold, Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(84, 21), ZIndex = 4, Parent = tile })
		Ui.corner(badge, 6)
	end
	local info = ScreenKit.box({ Position = UDim2.new(0.38, 12, 0, 10), Size = UDim2.new(0.62, -22, 1, -74), ClipsDescendants = true, Parent = tile })
	Ui.list(info, Enum.FillDirection.Vertical, 3)
	Ui.label({ Text = o.Name, Font = Theme.Fonts.Display, TextSize = 17, LayoutOrder = 1, Parent = info })
	Ui.styleWith(ScreenKit.text({ Text = o.Rarity, Font = Theme.Fonts.Heading, TextSize = 15, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 2, Parent = info }), rarity)
	local lines: { TextLabel } = {}
	for i, line in o.Lines do
		lines[i] = Ui.label({ Text = line.Text, TextSize = 14, TextColor3 = line.Color or P.Steel400, LayoutOrder = 2 + i, Parent = info })
	end
	-- Shows as many lines as fit whole.
	local function fit()
		local room, used = info.AbsoluteSize.Y, 0
		for _, c in info:GetChildren() do
			if c:IsA("TextLabel") and not table.find(lines, c) then
				used += c.AbsoluteSize.Y + 4
			end
		end
		for _, line in lines do
			used += line.AbsoluteSize.Y + 4
			line.TextTransparency = if used <= room + 4 then 0 else 1
		end
	end
	info:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	for _, line in lines do
		line:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	end
	task.defer(fit)

	local buy = Ui.button({ Name = "Buy", Text = "", Sound = "", TextSize = 19, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(1, -20, 0, 48), Parent = tile }, "Accent")
	local handle = CurrencyIcon.price(buy, o.Currency)
	local busy, armed = false, false
	local message: string? = nil
	local function missing(): number
		return o.Price - (GameData.GetCurrencies()[o.Currency] or 0)
	end
	local function set()
		if not buy.Parent then
			return
		end
		local done = o.Done()
		if done then
			handle.Set(done)
		elseif message then
			handle.Set(message)
		else
			handle.Set(if armed then "Press again:" else "Buy", o.Price)
		end
		handle.Enable(done == nil and missing() <= 0)
	end
	local function say(text: string)
		message = text
		set()
		task.delay(2, function()
			message = nil
			set()
		end)
	end
	buy.Activated:Connect(function()
		if busy or message or o.Done() then
			return
		end
		if missing() > 0 then
			SoundKit.Play("Error")
			-- "You need (icon) 120 more" doesn't fit a button's one amount, so it says how much is short.
			handle.Set("Short by", missing())
			task.delay(2, set)
			return
		end
		if Rarities.Tiers[o.Rarity].Order >= CONFIRM_FROM and not armed then
			armed = true
			SoundKit.Play("Click")
			set()
			task.delay(3, function()
				armed = false
				set()
			end)
			return
		end
		busy = true
		local ok, err = o.Buy()
		busy, armed = false, false
		SoundKit.Play(if ok then "Upgrade" else "Error")
		if ok then
			set()
		else
			say(CurrencyIcon.plain(GameData.ErrorText(err, o.Currency)))
		end
	end)
	set()
	return set
end

----------------------------------------------------------------------
-- Parts
----------------------------------------------------------------------

local function partOffer(stock: any, offer: any)
	local item = GameData.ToItem(offer.Component)
	if not item then
		return
	end
	local lines: { { Text: string, Color: Color3? } } = {
		{ Text = string.format("Condition %d%%, %s", item.Condition, string.lower(PartMath.conditionLabel(item.Condition))), Color = P.White },
	}
	local looks = {}
	if item.Mutation ~= "None" then
		table.insert(looks, spaced(item.Mutation) .. " mutation")
	end
	if item.Variant ~= "Standard" then
		table.insert(looks, spaced(item.Variant) .. " finish")
	end
	if item.Tag then
		table.insert(looks, item.Tag)
	end
	if #looks > 0 then
		local style = Theme.GetVariant(if item.Mutation ~= "None" then item.Mutation else item.Variant)
		table.insert(lines, { Text = table.concat(looks, ", "), Color = if style then style.Color else P.Gold })
	end
	local stats = {}
	for stat, value in item.Stats do
		table.insert(stats, spaced(stat) .. " " .. Ui.formatNumber(value))
	end
	table.sort(stats)
	table.insert(lines, { Text = table.concat(stats, "\n") })
	table.insert(partButtons, offerCard(partsGrid, {
		Order = offer.Index, Name = item.DisplayName, Rarity = item.Rarity, Lines = lines,
		Badge = if offer.Special then "SPECIAL" elseif offer.Premium then "PREMIUM" else nil,
		Picture = function(props)
			return PartIcon.part(props, item.Model or offer.Component)
		end,
		Price = offer.Price, Currency = PartShop.Currency,
		Done = function()
			return if GameData.IsShopBought(offer.Index) then "Bought ✓" else nil
		end,
		Buy = function()
			return GameData.RequestBuyShopPart(stock.Window, offer.Index)
		end,
	}))
end

----------------------------------------------------------------------
-- Controllers
----------------------------------------------------------------------

local function buffText(controller: any): string
	return string.format("+%d%%", controller.Buff * 100 + 0.5)
end

local function controllerOffer(stock: any, offer: any)
	local controller = Controllers.List[offer.Id]
	table.insert(controllerButtons, offerCard(offersRow, {
		Order = offer.Index, Name = controller.Name, Rarity = controller.Rarity,
		Lines = { { Text = buffText(controller) .. " robot stats", Color = P.SuccessGreen } },
		Picture = function(props)
			local back = ScreenKit.box(props)
			back.BackgroundTransparency = 0
			back.BackgroundColor3 = P.Steel900:Lerp(Theme.GetRarity(controller.Rarity).Color, 0.16)
			local icon = ControllerIcon.new({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.86), Parent = back }, offer.Id)
			Ui.make("UIAspectRatioConstraint", { AspectRatio = 1.4, Parent = icon })
			return back
		end,
		Price = controller.Price, Currency = Controllers.Currency,
		Done = function()
			return if GameData.GetControllers().Owned[offer.Id] then "Owned ✓" else nil
		end,
		Buy = function()
			return GameData.RequestBuyController(stock.Window, offer.Index)
		end,
	}))
end

local function ownedTile(i: number, id: string, mine: any)
	local controller = Controllers.List[id]
	local owned, used = mine.Owned[id] == true, mine.Equipped == id
	local rarity = Theme.GetRarity(controller.Rarity)
	local tile = Ui.button({ Name = id, Text = "", Sound = "", LayoutOrder = i, BackgroundTransparency = if owned then 0 else 0.6, Parent = ownedRow }, "Ghost")
	local stroke = tile:FindFirstChildOfClass("UIStroke") :: UIStroke
	if used then
		stroke.Color, stroke.Thickness = P.SuccessGreen, 3
	elseif owned then
		stroke.Color = rarity.Color
	end
	local icon = ControllerIcon.new({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -20), Size = UDim2.new(0.8, 0, 1, -50), Parent = tile }, id, not owned)
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1.4, Parent = icon })
	ScreenKit.center({ Text = buffText(controller), Font = Theme.Fonts.Display, TextSize = 15, TextColor3 = if owned then P.White else P.Steel400, Position = UDim2.new(0, 0, 1, -40), Size = UDim2.new(1, 0, 0, 18), Parent = tile })
	ScreenKit.center({ Text = if used then "In use" elseif owned then "Use" else "Not yours", Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = if used then P.SuccessGreen elseif owned then P.ElectricBlue else P.Steel400, Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 17), Parent = tile })
	tile.Activated:Connect(function()
		if not owned then
			SoundKit.Play("Error")
			return
		end
		SoundKit.Play("Equip")
		GameData.RequestEquipController(if used then nil else id)
	end)
end

local function renderControllers(stock: any)
	local mine = GameData.GetControllers()
	local key = { tostring(stock.Window), tostring(mine.Equipped) }
	for _, id in Controllers.Order do
		table.insert(key, if mine.Owned[id] then "1" else "0")
	end
	local now = table.concat(key, ",")
	if now == controllersShown then
		for _, set in controllerButtons do
			set()
		end
		return
	end
	controllersShown = now
	table.clear(controllerButtons)
	ScreenKit.clear(offersRow)
	ScreenKit.clear(ownedRow)
	for _, offer in stock.Controllers do
		controllerOffer(stock, offer)
	end
	for i, id in Controllers.Order do
		ownedTile(i, id, mine)
	end
end

----------------------------------------------------------------------

function Screen.Tab(name: string)
	for key, page in pages do
		page.Visible = key == name
	end
	markTab(name)
end

local function render()
	local stock = GameData.GetShop()
	if not stock then
		return
	end
	if waiting then
		waiting:Destroy()
		waiting = nil
	end
	renderControllers(stock)
	if partsShown == stock.Window then
		for _, set in partButtons do
			set()
		end
		return
	end
	partsShown = stock.Window
	table.clear(partButtons)
	ScreenKit.clear(partsGrid)
	for _, offer in stock.Offers do
		partOffer(stock, offer)
	end
end

function Screen.Build(container: Frame)
	local tabs = ScreenKit.box({ Name = "Tabs", Position = UDim2.fromOffset(2, 0), Size = UDim2.new(0, 340, 0, 46), Parent = container })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.5, -8, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabs })
	markTab = ScreenKit.choices(tabs, { { Id = "Parts", Text = "Parts" }, { Id = "Controllers", Text = "Controllers" } }, Screen.Tab)
	InfoPanel.button(container, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 1) }, function()
		InfoPanel.open(container, "The Shop", {
			{ Title = "What you see is what you get", Text = "Condition, mutation, finish and stats are already rolled. You can buy each part once." },
			{ Title = "New stock", Text = string.format("Everything changes every %d minutes, for everyone on the server.", PartShop.RestockSeconds // 60) },
			{ Title = "Controllers", Text = "Yours forever. The one in use lifts every robot stat but weight." },
		})
	end)
	clock = ScreenKit.text({ Text = "", Font = Theme.Fonts.Display, TextSize = 18, TextColor3 = P.Gold, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -58, 0, 0), Size = UDim2.new(1, -420, 0, 46), Parent = container })

	local parts = ScreenKit.box({ Name = "Parts", Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56), Parent = container })
	partsGrid = ScreenKit.box({ Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4), Parent = parts })
	local grid = Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = partsGrid })

	-- Three offers and, under them, the ones there are with the player's own lit up.
	local controllers = ScreenKit.box({ Name = "Controllers", Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56), Parent = container })
	offersRow = ScreenKit.box({ Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 0.56, -4), Parent = controllers })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / Controllers.Offers, -8, 1, 0), CellPadding = UDim2.fromOffset(12, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = offersRow })
	ScreenKit.text({ Text = "My controllers", Font = Theme.Fonts.Display, TextSize = 17, Position = UDim2.new(0, 4, 0.56, 4), Size = UDim2.new(1, 0, 0, 24), Parent = controllers })
	ownedRow = ScreenKit.box({ Position = UDim2.new(0, 2, 0.56, 32), Size = UDim2.new(1, -4, 0.44, -36), Parent = controllers })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / #Controllers.Order, -8, 1, 0), CellPadding = UDim2.fromOffset(9, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = ownedRow })

	pages.Parts, pages.Controllers = parts, controllers
	-- Three beside each other; two on a phone held upright.
	ScreenKit.onNarrow(container, 760, function(narrow)
		grid.CellSize = if narrow then UDim2.new(1 / 2, -6, 1 / 3, -8) else UDim2.new(1 / 3, -8, 1 / 2, -6)
	end)
	Screen.Tab("Parts")
	waiting = ScreenKit.empty(parts, "Opening the shop...")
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
