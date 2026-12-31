--!strict
--[[
	Market screen (player market across every server)
	Owner: Person 4 (Economy and Progression), in Person 3's screen style (Lib/Ui, ScreenManager, ItemCard)

	Every page is a grid of parts with one panel at its right:
	  Buy          other players' parts for Cores; the panel shows the chosen part and buys it
	  Sell         your parts; the panel takes the price, shows the fee and what you get, and lists it
	               (locked ones can't be, ones on a robot come off it)
	  My listings  what you have for sale; the panel takes one back, or shows what you sold and bought
	  Trade        opens the Trade screen, for a part-for-part trade with someone in this server
	The Filters button puts Components/FilterPanel in the panel. The button that does something is always at the
	panel's foot, never in the part that scrolls.

	Every price, payout and result comes from the server (MarketService); the screen only draws replies.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local ScreenKit = require(script.Parent.Parent.Lib.ScreenKit)
local Dialog = require(script.Parent.Parent.Lib.Dialog)
local InfoPanel = require(script.Parent.Parent.Lib.InfoPanel)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local FilterPanel = require(script.Parent.Parent.Components.FilterPanel)
local PartAbility = require(script.Parent.Parent.Components.PartAbility)
local PartFilter = require(script.Parent.Parent.Lib.PartFilter)
local Announcer = require(script.Parent.Parent.Announcer)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local MarketConfig = require(ReplicatedStorage.Config.Market)
local Theme = Ui.Theme
local P = Ui.P

local Market = { Title = "Market" }

-- {Cores} and {Cores:n} are the currency's picture (CurrencyIcon.line).
local ERRORS: { [string]: string } = {
	unavailable = "The market can't be reached right now. Try again in a minute.",
	restricted = "The market isn't available in your region.",
	locked_feature = "The market opens once your account is 7 days old and you've crafted 25 times.",
	not_loaded = "Still loading. Try again in a moment.",
	too_many = "You have the most listings you can have. Take one back or wait for a sale.",
	held = "Parts from a trade or the market can't be listed for a day.",
	locked = "That part is locked. Unlock it first.",
	paid_item = "That part can't be sold here.",
	bad_price = string.format("Pick a price from {Cores:%d} to {Cores:%d}", MarketConfig.MinPrice, MarketConfig.MaxPrice),
	save_failed = "Couldn't save, so nothing was listed. You still have the part.",
	sold_out = "Someone else got it first.",
	stale = "The price changed. Look again.",
	insufficient = "Not enough {Cores}",
	full = "Your parts are full. Make room first.",
	pending = "Your purchase finishes in a moment. Your {Cores} are safe.",
	own_listing = "That's your own listing.",
	sold = "It already sold: your {Cores} are on the way.",
	not_listed = "That listing is already closed.",
	busy = "One moment, try again.",
	rate_limited = "One moment, try again.",
	network = "Couldn't reach the server.",
}

local function errorText(err: string?): string
	return ERRORS[err or ""] or "Something went wrong."
end

local container: Frame
local body: Frame
local note: Frame
local markTab: (any) -> ()
local manager: any = nil
local tab = "Browse"
local narrow = false
local busy = false
local show: (string) -> ()

-- What the player picked on each tab, kept while they look around.
local filters = {
	Browse = PartFilter.new("Cheapest"),
	Sell = PartFilter.new("Newest"),
	Mine = PartFilter.new("Ending"),
}
local SORTS = {
	Browse = { "Cheapest", "Priciest", "Newest", "Ending", "Rarest", "Strongest", "Level", "Condition", "Name" },
	Sell = { "Newest", "Rarest", "Strongest", "Level", "Condition", "Name" },
	Mine = { "Ending", "Newest", "Cheapest", "Priciest", "Rarest", "Strongest", "Level", "Condition" },
}
local picked: { [string]: string? } = {} -- the chosen part of each tab
local prices: { [string]: string } = {} -- typed for a part to sell, kept while looking at others
local PAGE = 40 -- parts drawn at once; "Show more" adds as many again

local function say(text: string, color: Color3?)
	local old = note
	note = CurrencyIcon.line({ TextSize = 15, Font = Theme.Fonts.Heading, TextColor3 = color or P.Steel400, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = old.Position, Size = old.Size, Parent = old.Parent }, text)
	old:Destroy()
end

local function fail(err: string?)
	SoundKit.Play("Error")
	say(errorText(err), P.WarningRed)
end

local function getMoreCores(price: number)
	local missing = price - (GameData.GetCurrencies().Cores or 0)
	Dialog.Confirm(container, { Title = "Not enough Cores", Text = string.format("You need {Cores:%d} more.", math.max(1, missing)), Yes = "Get Cores", No = "Not now" }, function()
		manager.Open("Store")
	end)
end

local function payout(price: number): number
	return price - math.floor(price * MarketConfig.FeePercent / 100)
end

-- { [uid] = { "Robot 1", ... } }: the robots wearing each part.
local function wearers(): { [string]: { string } }
	local map = {}
	for _, robot in GameData.GetRobots() do
		for _, uid in robot.Parts do
			map[uid] = map[uid] or {}
			table.insert(map[uid], robot.Name)
		end
	end
	return map
end

----------------------------------------------------------------------
-- The panel at the right
----------------------------------------------------------------------

type Fact = { Text: string, Color: Color3? }

-- A part's picture, name and facts. They scroll; `foot` units at the bottom stay free for what the player can do.
local function partFacts(side: Frame, item: GameData.Item, foot: number, extra: { Fact })
	local rarity = Theme.GetRarity(item.Rarity)
	local area = ScreenKit.scroll({ Position = UDim2.fromOffset(-3, -3), Size = UDim2.new(1, 10, 1, -foot), Parent = side }, 5)
	local size = if narrow then 72 else 104
	local top = ScreenKit.box({ Size = UDim2.new(1, 0, 0, size), LayoutOrder = 1, Parent = area })
	local picture = PartIcon.part({ Size = UDim2.fromOffset(size, size), Parent = top }, item.Model)
	Ui.corner(picture, 8)
	Ui.styleWith(Ui.stroke(picture, rarity.Color, 2), rarity)
	local words = ScreenKit.box({ Position = UDim2.fromOffset(size + 12, 0), Size = UDim2.new(1, -(size + 12), 1, 0), Parent = top })
	Ui.list(words, Enum.FillDirection.Vertical, 3, nil, Enum.VerticalAlignment.Center)
	Ui.label({ Text = item.DisplayName, Font = Theme.Fonts.Display, TextSize = 18, LayoutOrder = 1, Parent = words })
	Ui.styleWith(ScreenKit.text({ Text = item.Rarity, Font = Theme.Fonts.Heading, TextSize = 15, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 2, Parent = words }), rarity)
	ScreenKit.text({ Text = item.Slot, TextSize = 14, TextColor3 = P.Steel400, Size = UDim2.new(1, 0, 0, 17), LayoutOrder = 3, Parent = words })
	local facts: { Fact } = {}
	for _, f in extra do
		table.insert(facts, f)
	end
	table.insert(facts, { Text = string.format("Level %d, condition %d%%", item.Level, math.floor(item.Condition + 0.5)) })
	table.insert(facts, { Text = table.concat(ScreenKit.stats(item.Stats), ", "), Color = P.White:Lerp(P.Steel400, 0.4) })
	if item.Look then
		local style = Theme.GetVariant(item.Look)
		table.insert(facts, { Text = (if style then style.DisplayName else item.Look) .. " finish", Color = if style then style.Color else P.Gold })
	end
	if item.Tag then
		table.insert(facts, { Text = item.Tag, Color = P.Gold })
	end
	local ability = PartAbility.of(item.DefinitionId)
	if ability then
		table.insert(facts, { Text = ability.Name .. ": " .. ability.Description, Color = ability.Color:Lerp(P.White, 0.3) })
	end
	for i, f in facts do
		CurrencyIcon.line({ TextSize = 15, TextColor3 = f.Color or P.White, LayoutOrder = 1 + i, Parent = area }, f.Text)
	end
end

local function footButton(side: Frame, name: string, text: string, kind: string, above: number?): TextButton
	return Ui.button({ Name = name, Text = text, Sound = "", TextSize = 19, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -(above or 0)), Size = UDim2.new(1, 0, 0, 56), Parent = side }, kind)
end

----------------------------------------------------------------------
-- The grid every tab shares
----------------------------------------------------------------------

type PageOptions = {
	Price: boolean?, -- filter on price
	Status: boolean?, -- filter on locked / on a robot
	Id: (any) -> string,
	Marks: ((any) -> { { Text: string, Color: Color3 } })?, -- tags across a part's picture
	Amount: ((any) -> number?)?, -- the Cores under its card
	Details: (Frame, any) -> (), -- the panel for a chosen part
	Idle: (Frame) -> (), -- the panel while nothing is chosen
	Extra: { Text: string, Draw: (Frame) -> () }?, -- another page of the panel, with its own button
}

--[[
	The parts at the left, the panel at the right.
	  page.Set(entries)                  the parts to choose from (PartFilter entries)
	  page.Say(text, button?, onClick?)  a message in place of the parts
	  page.Side()                        draws the panel again
]]
local function partsPage(name: string, options: PageOptions): any
	local state = filters[name]
	local width = if narrow then 300 else 370
	local entries: { any } = {}
	local shown = PAGE
	local mode = "Details" -- "Filters" | "Extra"
	local borders: { [string]: UIStroke } = {}

	local left = ScreenKit.box({ Name = "Parts", Size = UDim2.new(1, -(width + 12), 1, 0), Parent = body })
	local bar = ScreenKit.box({ Size = UDim2.new(1, 0, 0, 44), Parent = left })
	local filterButton = Ui.button({ Name = "Filters", Text = "Filters", Position = UDim2.fromOffset(3, 0), Size = UDim2.fromOffset(130, 44), Parent = bar }, "Ghost")
	local extraButton: TextButton? = nil
	if options.Extra then
		extraButton = Ui.button({ Name = "Extra", Text = options.Extra.Text, Position = UDim2.fromOffset(141, 0), Size = UDim2.fromOffset(130, 44), Parent = bar }, "Ghost")
	end
	local count = ScreenKit.text({ Text = "", TextSize = 15, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromOffset(if extraButton then 280 else 142, 0), Size = UDim2.new(1, if extraButton then -290 else -152, 1, 0), Parent = bar })
	local grid = ScreenKit.scroll({ Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -50), Parent = left })
	local layout = Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(10, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	-- As many beside each other as fit, and together as wide as the list.
	local function fit()
		local columns = math.max(2, math.floor(ScreenKit.units(grid).X / 152))
		layout.CellSize = UDim2.new(1 / columns, -10, 0, if options.Amount then 192 else 156)
	end
	grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local message = ScreenKit.box({ Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -50), Parent = left })
	local side = Ui.panel({ Name = "Side", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 2), Size = UDim2.new(0, width, 1, -4), BackgroundColor3 = P.Steel900, Parent = body })
	Ui.padding(side, 12)

	local page = {} :: any
	page.Root = left

	local function chosen(): any
		for _, e in entries do
			if options.Id(e) == picked[name] then
				return e
			end
		end
		return nil
	end
	local function mark()
		for id, stroke in borders do
			stroke.Enabled = id == picked[name]
		end
		local on = PartFilter.active(state)
		filterButton.Text = if mode == "Filters" then "Close filters" elseif on > 0 then "Filters (" .. on .. ")" else "Filters"
		if extraButton and options.Extra then
			extraButton.Text = if mode == "Extra" then "Close " .. string.lower(options.Extra.Text) else options.Extra.Text
		end
	end

	local draw: () -> ()
	function page.Side()
		ScreenKit.clear(side)
		mark()
		if mode == "Filters" then
			local panel = FilterPanel.new(side, {
				State = state, Sorts = SORTS[name], Price = options.Price, Status = options.Status,
				OnChanged = function()
					shown = PAGE
					grid.CanvasPosition = Vector2.zero
					draw()
					mark()
				end,
			})
			panel.Frame.Size = UDim2.new(1, 0, 1, -64)
			footButton(side, "FiltersDone", "Show parts", "Primary").Activated:Connect(function()
				SoundKit.Play("Click")
				mode = "Details"
				page.Side()
			end)
			return
		elseif mode == "Extra" and options.Extra then
			options.Extra.Draw(side)
			return
		end
		local e = chosen()
		if e then
			options.Details(side, e)
		else
			options.Idle(side)
		end
	end

	local function tile(e: any, order: number)
		local id = options.Id(e)
		local item: GameData.Item = e.Item
		local cell = ScreenKit.box({ Name = id, LayoutOrder = order, Parent = grid })
		local card = ItemCard.new({ DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag, Size = UDim2.new(1, 0, 0, 156) })
		card.Parent = cell
		local ring = ScreenKit.box({ Position = UDim2.fromOffset(-2, -2), Size = UDim2.new(1, 4, 1, 4), Parent = cell })
		Ui.corner(ring, 12)
		borders[id] = Ui.stroke(ring, P.White, 3)
		for i, m in if options.Marks then options.Marks(e) else {} do
			local tag = ScreenKit.center({ Text = m.Text, Font = Theme.Fonts.Display, TextSize = 13, TextColor3 = ScreenKit.textOn(m.Color), BackgroundTransparency = 0, BackgroundColor3 = m.Color, Position = UDim2.fromOffset(6, 12 + (i - 1) * 24), Size = UDim2.fromOffset(96, 21), ZIndex = 4, Parent = card })
			Ui.corner(tag, 5)
		end
		local amount = options.Amount and options.Amount(e)
		if amount then
			local afford = name ~= "Browse" or (GameData.GetCurrencies().Cores or 0) >= amount
			local line = CurrencyIcon.line({ Font = Theme.Fonts.Display, TextSize = 19, TextColor3 = P.White, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 162), Parent = cell }, string.format("{Cores:%d}", amount))
			if not afford then
				for _, d in line:GetDescendants() do
					if d:IsA("TextLabel") then
						d.TextColor3 = P.WarningRed
					end
				end
			end
		end
		card.Activated:Connect(function()
			picked[name] = id
			mode = "Details"
			page.Side()
		end)
	end

	function draw()
		ScreenKit.clear(grid)
		ScreenKit.clear(message)
		table.clear(borders)
		local found = PartFilter.apply(entries, state)
		count.Text = if #found == 0 then "" elseif #found == #entries then string.format("%d part%s", #found, if #found == 1 then "" else "s") else string.format("%d of %d parts", #found, #entries)
		if #found == 0 then
			ScreenKit.empty(message, "Nothing matches your filters.", "Clear filters", function()
				PartFilter.clear(state)
				draw()
				page.Side()
			end)
			return
		end
		for i = 1, math.min(#found, shown) do
			tile(found[i], i)
		end
		if #found > shown then
			Ui.button({ Name = "ShowMore", Text = string.format("Show more\n(%d left)", #found - shown), LayoutOrder = shown + 1, Parent = grid }, "Ghost").Activated:Connect(function()
				shown += PAGE
				draw()
				mark()
			end)
		end
	end

	function page.Set(new: { any })
		entries = new
		draw()
		page.Side()
	end
	function page.Say(text: string, button: string?, onClick: (() -> ())?)
		entries = {}
		ScreenKit.clear(grid)
		ScreenKit.clear(message)
		count.Text = ""
		ScreenKit.empty(message, text, button, onClick)
		page.Side()
	end
	function page.Shown(): boolean
		return left:IsDescendantOf(body)
	end

	filterButton.Activated:Connect(function()
		mode = if mode == "Filters" then "Details" else "Filters"
		page.Side()
	end)
	if extraButton then
		extraButton.Activated:Connect(function()
			mode = if mode == "Extra" then "Details" else "Extra"
			page.Side()
		end)
	end
	return page
end

-- What an empty panel says.
local function idle(text: string): (Frame) -> ()
	return function(side)
		ScreenKit.empty(side, text)
	end
end

----------------------------------------------------------------------
-- Buy
----------------------------------------------------------------------

local function buy(e: any)
	if busy then
		return
	end
	if (GameData.GetCurrencies().Cores or 0) < e.Price then
		SoundKit.Play("Error")
		getMoreCores(e.Price)
		return
	end
	SoundKit.Play("Click")
	local name = e.Item.Rarity .. " " .. e.Item.DisplayName
	Dialog.Confirm(container, { Title = "Buy this part?", Text = string.format("%s for {Cores:%d}", name, e.Price), Yes = "Buy" }, function()
		busy = true
		say("Buying...")
		local result = ProgressionClient.MarketBuy(e.Id, e.Price)
		busy = false
		if result.ok then
			SoundKit.Play("Gift")
			Announcer.Show({ Title = "Bought!", Subtitle = name .. " is in your parts", Accent = P.SuccessGreen, Icon = "🏪" })
			picked.Browse = nil
			show("Browse")
		elseif result.err == "insufficient" then
			say("")
			getMoreCores(e.Price)
		else
			if result.err == "sold_out" or result.err == "stale" then
				picked.Browse = nil
				show("Browse")
			end
			fail(result.err)
		end
	end)
end

local function showBrowse()
	local page
	page = partsPage("Browse", {
		Price = true,
		Id = function(e)
			return e.Id
		end,
		Amount = function(e)
			return e.Price
		end,
		Idle = idle("Tap a part to see it up close."),
		Details = function(side, e)
			partFacts(side, e.Item, 66, {
				{ Text = "Sold by " .. e.SellerName, Color = P.Steel400 },
				{ Text = "Ends in " .. Ui.formatDuration((e.ExpiresAt or 0) - Ui.serverNow()), Color = P.Steel400 },
			})
			local button = footButton(side, "BuyPart", "", "Accent")
			local handle = CurrencyIcon.price(button, "Cores")
			handle.Set("Buy", e.Price)
			handle.Enable((GameData.GetCurrencies().Cores or 0) >= e.Price)
			button.Activated:Connect(function()
				buy(e)
			end)
		end,
	})
	page.Say("Looking for parts on every server...")
	task.spawn(function()
		local reply = ProgressionClient.MarketBrowse(nil, nil) -- all of them: the filters work here, at once
		if not page.Shown() then
			return
		end
		if not reply.ok then
			page.Say(CurrencyIcon.plain(errorText(reply.err)), if reply.err == "restricted" or reply.err == "locked_feature" then nil else "Try again", function()
				show("Browse")
			end)
			return
		end
		local entries = {}
		for _, e in reply.Value.Listings or {} do
			local item = GameData.ToItem(e.Part)
			if item then
				table.insert(entries, { Id = e.Id, Item = item, Price = e.Price, ExpiresAt = e.ExpiresAt, SellerName = tostring(e.SellerName or "?") })
			end
		end
		if #entries == 0 then
			page.Say("Nothing for sale yet. Be the first!", "Sell a part", function()
				show("Sell")
			end)
		else
			page.Set(entries)
		end
	end)
end

----------------------------------------------------------------------
-- Sell
----------------------------------------------------------------------

local function sellPanel(side: Frame, e: any, page: any)
	local item: GameData.Item = e.Item
	if item.Locked then
		partFacts(side, item, 66, { { Text = "Locked: unlock it to sell it.", Color = P.NeonOrange } })
		footButton(side, "Unlock", "Unlock", "Primary").Activated:Connect(function()
			local ok, err = GameData.RequestLock(item.Uid, false)
			if ok then
				SoundKit.Play("Click")
				item.Locked = false
				page.Redraw()
			else
				SoundKit.Play("Error")
				say(CurrencyIcon.plain(GameData.ErrorText(err)), P.WarningRed)
			end
		end)
		return
	end
	partFacts(side, item, 164, if #e.Robots > 0 then { { Text = "On " .. table.concat(e.Robots, ", ") .. ": selling takes it off.", Color = P.NeonOrange } } else {})

	-- Price, what the fee takes, and the button.
	local field = Ui.panel({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -98), Size = UDim2.new(1, 0, 0, 50), BackgroundColor3 = P.Steel700, Parent = side })
	CurrencyIcon.new({ Size = 26, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Parent = field }, "Cores")
	local price: TextBox = Ui.make("TextBox", {
		Name = "Price", PlaceholderText = "Your price", Text = prices[item.Uid] or "", ClearTextOnFocus = false, Font = Theme.Fonts.Display, TextSize = 20,
		TextColor3 = P.White, PlaceholderColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Left, BackgroundTransparency = 1, Position = UDim2.fromOffset(50, 0), Size = UDim2.new(1, -60, 1, 0), Parent = field,
	})
	local youGet = CurrencyIcon.line({ Font = Theme.Fonts.Heading, TextSize = 15, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 2, 1, -66), Parent = side }, "")
	local button = footButton(side, "ListPart", "List for sale", "Accent")
	local function value(): number?
		local n = tonumber(price.Text)
		return if n and n == math.floor(n) and n >= MarketConfig.MinPrice and n <= MarketConfig.MaxPrice then n else nil
	end
	local function set()
		local n = value()
		CurrencyIcon.setLine(youGet, if n then string.format("You get {Cores:%d}  (%d%% fee)", payout(n), MarketConfig.FeePercent) elseif price.Text ~= "" then string.format("Up to {Cores:%d}", MarketConfig.MaxPrice) else string.format("%d%% of the price is the fee", MarketConfig.FeePercent))
		button.BackgroundTransparency = if n then 0 else 0.45
		button.TextTransparency = if n then 0 else 0.45
	end
	price:GetPropertyChangedSignal("Text"):Connect(function()
		local digits = string.sub(string.gsub(price.Text, "%D", ""), 1, 9)
		if digits ~= price.Text then
			price.Text = digits
			return
		end
		prices[item.Uid] = digits
		set()
	end)
	set()

	local function send(n: number)
		busy = true
		button.Text = "Listing..."
		local reply = ProgressionClient.MarketList(item.Uid, n)
		busy = false
		if reply.ok then
			SoundKit.Play("Gift")
			Announcer.Show({ Title = "Listed!", Subtitle = string.format("For sale on every server for {Cores:%d}", n), Accent = P.ElectricBlue, Icon = "🏪" })
			picked.Sell, prices[item.Uid] = nil, nil
			if page.Shown() then
				task.wait(0.2) -- the inventory update arrives with the reply
				show("Sell")
			end
		else
			if button.Parent then
				button.Text = "List for sale"
			end
			fail(reply.err)
		end
	end
	button.Activated:Connect(function()
		local n = value()
		if busy then
			return
		elseif not n then
			fail("bad_price")
			price:CaptureFocus()
		elseif #e.Robots > 0 then
			SoundKit.Play("Click")
			Dialog.Confirm(container, {
				Title = "This part is on a robot",
				Text = string.format("%s can't fight until you put another %s on.", table.concat(e.Robots, " and "), item.Slot),
				Yes = "List it", No = "Keep it",
			}, function()
				send(n)
			end)
		else
			SoundKit.Play("Click")
			send(n)
		end
	end)
end

local function showSell()
	local worn = wearers()
	local entries = {}
	for uid, item in GameData.GetInventory() do
		table.insert(entries, { Item = item, Robots = worn[uid] or {} })
	end
	local page
	page = partsPage("Sell", {
		Status = true,
		Id = function(e)
			return e.Item.Uid
		end,
		Marks = function(e)
			local marks = {}
			if e.Item.Locked then
				table.insert(marks, { Text = "Locked", Color = P.WarningRed })
			end
			if #e.Robots > 0 then
				table.insert(marks, { Text = if #e.Robots == 1 then e.Robots[1] else #e.Robots .. " robots", Color = P.ElectricBlue })
			end
			return marks
		end,
		Idle = idle("Tap a part to sell it.\nIt's for sale on every server for 3 days."),
		Details = function(side, e)
			sellPanel(side, e, page)
		end,
	})
	function page.Redraw()
		page.Set(entries)
	end
	if #entries == 0 then
		page.Say("You have no parts to sell yet.", "Craft one", function()
			manager.Open("Craft")
		end)
	else
		page.Set(entries)
	end
end

----------------------------------------------------------------------
-- My listings
----------------------------------------------------------------------

local function historyPanel(side: Frame, history: { any })
	ScreenKit.text({ Text = "Sold and bought", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, Size = UDim2.new(1, 0, 0, 28), Parent = side })
	if #history == 0 then
		local area = ScreenKit.box({ Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 1, -34), Parent = side })
		ScreenKit.empty(area, "Nothing yet. What you sell and buy shows up here.")
		return
	end
	local list = ScreenKit.scroll({ Position = UDim2.fromOffset(-3, 34), Size = UDim2.new(1, 10, 1, -34), Parent = side }, 8)
	for i, h in history do
		local item = GameData.ToItem(h.Part)
		local sold = h.Kind == "Sold"
		local row = Ui.panel({ Size = UDim2.new(1, 0, 0, 58), LayoutOrder = i, Parent = list })
		ScreenKit.text({ Text = if item then item.DisplayName else "A part", Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = if item then Theme.GetRarity(item.Rarity).Color:Lerp(P.White, 0.25) else P.White, Position = UDim2.fromOffset(10, 7), Size = UDim2.new(1, -20, 0, 20), Parent = row })
		CurrencyIcon.line({ TextSize = 15, Position = UDim2.fromOffset(10, 31), Size = UDim2.new(1, -20, 0, 0), Parent = row },
			if sold then string.format("Sold, you got {Cores:%d}", h.Got or 0) else string.format("Bought for {Cores:%d}", h.Price or 0))
	end
end

local function showMine()
	local history: { any } = {}
	local page
	page = partsPage("Mine", {
		Price = true,
		Id = function(l)
			return l.Id
		end,
		Amount = function(l)
			return l.Price
		end,
		Marks = function(l)
			return if l.State == "Returning" or (l.ExpiresAt or 0) <= Ui.serverNow() then { { Text = "Ended", Color = P.NeonOrange } } else {}
		end,
		Idle = idle("Tap a listing to see it or take it back."),
		Extra = { Text = "History", Draw = function(side)
			historyPanel(side, history)
		end },
		Details = function(side, l)
			local left = (l.ExpiresAt or 0) - Ui.serverNow()
			local returning = l.State == "Returning"
			partFacts(side, l.Item, if returning then 0 else 66, {
				{ Text = string.format("For sale at {Cores:%d}", l.Price) },
				{ Text = string.format("You get {Cores:%d} when it sells", l.Payout or payout(l.Price)) },
				if returning then { Text = "Ended: make room in your parts to get it back.", Color = P.NeonOrange }
					elseif left > 0 then { Text = "Ends in " .. Ui.formatDuration(left), Color = P.Steel400 }
					else { Text = "Ended: coming back to you.", Color = P.Steel400 },
			})
			if returning then
				return
			end
			local button = footButton(side, "TakeBack", "Take it back", "Danger")
			button.Activated:Connect(function()
				if busy then
					return
				end
				busy = true
				button.Text = "One moment..."
				local result = ProgressionClient.MarketCancel(l.Id)
				busy = false
				picked.Mine = nil
				show("Mine")
				if result.ok then
					SoundKit.Play("Equip")
					say("It's back in your parts.", P.SuccessGreen)
				else
					fail(result.err)
				end
			end)
		end,
	})
	page.Say("Loading your listings...")
	task.spawn(function()
		local reply = ProgressionClient.MarketMine()
		if not page.Shown() then
			return
		end
		if not reply.ok then
			page.Say(CurrencyIcon.plain(errorText(reply.err)), if reply.err == "restricted" or reply.err == "locked_feature" then nil else "Try again", function()
				show("Mine")
			end)
			return
		end
		local mine = reply.Value
		history = mine.History or {}
		if (mine.Pending or 0) > 0 then
			say("A purchase is finishing: it arrives in a moment.")
		elseif not busy and #mine.Listings > 0 then
			say(string.format("%d of %d listings used", #mine.Listings, mine.Max or MarketConfig.MaxListings))
		end
		local entries = {}
		for _, l in mine.Listings do
			local item = GameData.ToItem(l.Part)
			if item then
				table.insert(entries, { Id = l.Id, Item = item, Price = l.Price, ExpiresAt = l.ExpiresAt, State = l.State, Payout = l.Payout })
			end
		end
		if #entries == 0 then
			page.Say("You have nothing for sale.", "Sell a part", function()
				show("Sell")
			end)
		else
			page.Set(entries)
		end
	end)
end

----------------------------------------------------------------------

local PAGES = { Browse = showBrowse, Sell = showSell, Mine = showMine }

show = function(name: string)
	tab = name
	markTab(name)
	say("")
	ScreenKit.clear(body)
	PAGES[name]()
end

function Market.Build(frame: Frame, screens: any)
	container, manager = frame, screens
	local tabs = ScreenKit.box({ Name = "Tabs", Position = UDim2.fromOffset(2, 0), Size = UDim2.new(0.56, 0, 0, 46), Parent = frame })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.25, -8, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabs })
	markTab = ScreenKit.choices(tabs, { { Id = "Browse", Text = "Buy" }, { Id = "Sell", Text = "Sell" }, { Id = "Mine", Text = "My listings" }, { Id = "Trade", Text = "Trade" } }, function(id)
		if id == "Trade" then
			markTab(tab)
			manager.Open("Trade")
		else
			show(id)
		end
	end)
	InfoPanel.button(frame, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 1) }, function()
		InfoPanel.open(frame, "The Market", {
			{ Title = "Buying", Text = "Parts from players on every server. Pay with {Cores} and the part is yours at once." },
			{ Title = "Selling", Text = string.format("Set your price. When it sells you get it minus a %d%% fee, even while you're away.", MarketConfig.FeePercent) },
			{ Title = "Not sold?", Text = "After 3 days the part comes back to you. You can take it back sooner." },
			{ Title = "Good to know", Text = string.format("You can have %d parts for sale. Parts from a trade or the market can't be sold for a day.", MarketConfig.MaxListings) },
		})
	end)
	note = ScreenKit.box({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -58, 0, 23), Size = UDim2.new(0.44, -70, 0, 0), Parent = frame })
	body = ScreenKit.box({ Name = "Page", Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56), Parent = frame })
	ScreenKit.onNarrow(frame, 1100, function(on)
		narrow = on
		show(tab)
	end)
end

function Market.Refresh()
	if body then
		show(tab)
	end
end

function Market.Init()
	ProgressionClient.OnNotice(function(notice)
		if type(notice) ~= "table" then
			return
		end
		local item = notice.Part and GameData.ToItem(notice.Part)
		local name = if item then item.DisplayName else "Your part"
		if notice.Type == "MarketSold" then
			SoundKit.Play("Gift")
			Announcer.Show({ Title = "Sold!", Subtitle = string.format("%s sold: you got {Cores:%d}", name, notice.Got or 0), Accent = P.Gold, Icon = "💰" })
		elseif notice.Type == "MarketReturned" then
			Announcer.Show({ Title = "Listing ended", Subtitle = name .. " is back in your parts", Accent = P.Steel400, Icon = "🏪" })
		end
	end)
end

return Market
