--!strict
--[[
	Market screen (player market across every server)
	Owner: Person 4 (Economy and Progression), in Person 3's screen style (Lib/Ui, ScreenManager, ItemCard)

	Tabs: Browse (buy other players' parts for Cores), Sell (list one of your parts: locked ones can't be, ones on a
	robot come off it), My listings, each with its own filters and sorting (Components/FilterPanel), and Trade
	(opens the Trade screen for a part-for-part trade with someone in this server). Every price, payout and
	result comes from the server (MarketService); the screen only draws replies. Opened by the HUD's Market
	button and the Trading Plaza in the hub.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Ui = require(script.Parent.Parent.Lib.Ui)
local Dialog = require(script.Parent.Parent.Lib.Dialog)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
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

local ERRORS = {
	unavailable = "The market can't be reached right now. Try again in a minute.",
	restricted = "The market isn't available in your region.",
	locked_feature = "The market opens once your account is 7 days old and you've opened 25 machines.",
	not_loaded = "Still loading, try again.",
	too_many = "You have the most listings you can have. Cancel one or wait for a sale.",
	held = "A part you got from a trade or the market can't be listed for a day.",
	locked = "That part is locked. Unlock it first.",
	paid_item = "That part can't be sold here.",
	bad_price = "Pick a price between " .. MarketConfig.MinPrice .. " and " .. Ui.formatNumber(MarketConfig.MaxPrice) .. " Cores.",
	save_failed = "Couldn't save, so nothing was sold: the part is in your parts. Try again.",
	sold_out = "Someone else got it first.",
	stale = "The price changed. Look again.",
	insufficient = "You don't have enough Cores.",
	full = "Your parts list is full: make room first.",
	pending = "Almost done: your purchase finishes in a moment. Your Cores are safe.",
	own_listing = "That's your own listing.",
	sold = "It already sold: your Cores are on the way.",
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
local note: TextLabel
local tabButtons: { [string]: TextButton } = {}
local tab = "Browse"
local selectedUid: string? = nil
local busy = false
local show: (string) -> ()
local filtersOpen = false -- small screens: the filter column covers the list while it is open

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
local PAGE = 40 -- parts drawn at once; "Show more" adds as many again
local COLUMN = 226

local function clear(frame: Instance)
	for _, c in frame:GetChildren() do
		if c:IsA("GuiObject") or c:IsA("UIGridLayout") or c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
end

-- One part card with lines of text and an optional button under it. marks: tags across its picture.
local function partTile(parent: Instance, item: GameData.Item, order: number, lines: { string }, marks: { { Text: string, Color: Color3 } }?, button: string?, kind: string?): (Frame, TextButton?)
	local tile = Ui.make("Frame", { BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
	local card = ItemCard.new({
		DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look,
		Model = item.Model, Tag = item.Tag, Size = UDim2.fromOffset(150, 150),
	})
	card.Parent = tile
	for i, mark in marks or {} do
		local tag = Ui.make("TextLabel", {
			Text = mark.Text, Font = Theme.Fonts.Display, TextSize = 11, TextColor3 = P.White, BackgroundColor3 = mark.Color, BorderSizePixel = 0,
			TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(6, 10 + (i - 1) * 21), Size = UDim2.fromOffset(92, 18), ZIndex = 4, Parent = card,
		})
		Ui.corner(tag, 4)
	end
	local ability = PartAbility.of(item.DefinitionId)
	Ui.label({
		Text = string.format("Lv %d · %d%% condition%s", item.Level, math.floor(item.Condition + 0.5), if #lines > 0 then "\n" .. table.concat(lines, "\n") else ""),
		TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 169), Parent = tile,
	})
	if ability then
		Ui.label({ Text = (if ability.Passive then "◈ " else "⚡ ") .. ability.Name, Font = Theme.Fonts.Heading, TextSize = 12, TextColor3 = ability.Color, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 153), Parent = tile })
	end
	local btn = nil
	if button then
		btn = Ui.button({ Text = button, TextSize = Theme.TextSize.Small + 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.new(1, -8, 0, 32), Parent = tile }, kind or "Primary")
	end
	return tile, btn
end

--[[
	The part of a tab every tab shares: the filter column on the left and the parts on the right.
	  list.Set(entries)   the parts to choose from (PartFilter entries)
	  list.Draw()         draws them again
	tile(grid, entry, order) draws one; empty = what to say when there are none at all; bottom = pixels kept free.
]]
local function filteredList(name: string, options: { Price: boolean?, Status: boolean?, Bottom: number?, Empty: string, Tile: (Instance, any, number) -> () }): any
	local state = filters[name]
	local bottom = options.Bottom or 0
	local entries: { any } = {}
	local ready = false
	local shown = PAGE
	local right = Ui.make("Frame", { BackgroundTransparency = 1, Parent = body })
	local bar = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), Parent = right })
	local toggle = Ui.button({ Text = "Filters", TextSize = 13, Size = UDim2.fromOffset(120, 30), Parent = bar }, "Primary")
	local count = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Parent = bar })
	local grid = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 1, -36),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = right,
	})

	local list = { Grid = grid } :: any
	function list.Draw()
		clear(grid)
		Ui.make("UIGridLayout", {
			CellSize = UDim2.fromOffset(150, 250), CellPadding = UDim2.fromOffset(10, 10),
			HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid,
		})
		local on = PartFilter.active(state)
		toggle.Text = if on > 0 then "Filters · " .. on else "Filters"
		if not ready then
			count.Text = ""
			return
		end
		local found = PartFilter.apply(entries, state)
		count.Text = if #entries == 0 then options.Empty
			elseif #found == 0 then "Nothing matches. Clear a filter to see more."
			else string.format("%d of %d parts · %s", #found, #entries, PartFilter.Sorts[state.Sort])
		for i = 1, math.min(#found, shown) do
			options.Tile(grid, found[i], i)
		end
		if #found > shown then
			local more = Ui.button({ Text = string.format("Show more\n(%d left)", #found - shown), LayoutOrder = shown + 1, Parent = grid }, "Ghost")
			more.Activated:Connect(function()
				shown += PAGE
				list.Draw()
			end)
		end
	end
	function list.Set(new: { any })
		entries, ready = new, true
		list.Draw()
	end

	local panel = FilterPanel.new(body, {
		State = state,
		Sorts = SORTS[name],
		Price = options.Price,
		Status = options.Status,
		OnChanged = function()
			shown = PAGE
			grid.CanvasPosition = Vector2.zero
			list.Draw()
		end,
	})
	local function layout()
		-- On-screen sizes include the UI scale; the bar is 30 tall, so it tells us that scale.
		local scale = bar.AbsoluteSize.Y / 30
		local narrow = scale > 0 and body.AbsoluteSize.X / scale < 720
		panel.Frame.Visible = not narrow or filtersOpen
		panel.Frame.Size = UDim2.new(0, COLUMN, 1, -bottom)
		local left = if panel.Frame.Visible then COLUMN + 10 else 0
		right.Position = UDim2.fromOffset(left, 0)
		right.Size = UDim2.new(1, -left, 1, -bottom)
		toggle.Visible = narrow
		count.Position = UDim2.fromOffset(if narrow then 128 else 4, 0)
		count.Size = UDim2.new(1, if narrow then -128 else -4, 1, 0)
	end
	toggle.Activated:Connect(function()
		filtersOpen = not filtersOpen
		layout()
	end)
	local resized = body:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	right.Destroying:Once(function()
		resized:Disconnect()
	end)
	layout()
	task.defer(layout)
	return list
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

local function coresText(n: number): string
	return "◆ " .. Ui.formatNumber(n)
end

---------------------------------------------------------------- Browse

local function buy(e: any)
	if busy then
		return
	end
	local name = e.Item.Rarity .. " " .. e.Item.DisplayName
	Dialog.Confirm(container, {
		Title = "Buy part",
		Text = string.format("Buy %s from %s for %s Cores?", name, e.SellerName, Ui.formatNumber(e.Price)),
		Yes = "Buy",
	}, function()
		busy = true
		local result = ProgressionClient.MarketBuy(e.Id, e.Price)
		busy = false
		if result.ok then
			SoundKit.Play("Gift")
			Announcer.Show({ Title = "Bought!", Subtitle = name .. " is in your parts", Accent = P.SuccessGreen, Icon = "🏪" })
			show("Browse")
		elseif result.err == "insufficient" then
			Dialog.Confirm(container, { Title = "Not enough Cores", Text = "You need " .. Ui.formatNumber(e.Price) .. " Cores. Get more in the shop?", Yes = "Open store", No = "Not now" }, function()
				(Market :: any).Manager.Open("Store")
			end)
		else
			if result.err == "sold_out" or result.err == "stale" then
				show("Browse")
			end
			note.Text = errorText(result.err)
		end
	end)
end

local function showBrowse()
	clear(body)
	local list = filteredList("Browse", {
		Price = true,
		Empty = "Nothing for sale yet. Be the first: list a part in the Sell tab.",
		Tile = function(grid, e, i)
			local left = (e.ExpiresAt or 0) - Ui.serverNow()
			local _, button = partTile(grid, e.Item, i, { "by " .. e.SellerName, "Ends in " .. Ui.formatDuration(left) }, nil, "BUY " .. coresText(e.Price), "Accent")
			if button then
				button.Activated:Connect(function()
					buy(e)
				end)
			end
		end,
	})
	note.Text = "Loading listings from every server..."
	task.spawn(function()
		local reply = ProgressionClient.MarketBrowse(nil, nil) -- all of them: the filters work here, at once
		if tab ~= "Browse" or not body:IsAncestorOf(list.Grid) then
			return
		end
		if not reply.ok then
			note.Text = errorText(reply.err)
			return
		end
		local entries = {}
		for _, e in reply.Value.Listings or {} do
			local item = GameData.ToItem(e.Part)
			if item then
				table.insert(entries, { Id = e.Id, Item = item, Price = e.Price, ExpiresAt = e.ExpiresAt, SellerName = tostring(e.SellerName or "?") })
			end
		end
		note.Text = "Parts from players on every server. Prices are in Cores."
		list.Set(entries)
	end)
end

---------------------------------------------------------------- Sell

local function payout(price: number): number
	return price - math.floor(price * MarketConfig.FeePercent / 100)
end

local function showSell()
	clear(body)
	local sellBar = Ui.panel({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 64), Parent = body })
	local pickedLabel = Ui.label({ Text = "", Font = Theme.Fonts.Heading, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0.4, -20, 1, 0), AutomaticSize = Enum.AutomaticSize.None, TextYAlignment = Enum.TextYAlignment.Center, Parent = sellBar })
	local price = Ui.make("TextBox", {
		PlaceholderText = "Price in Cores", Text = "", ClearTextOnFocus = false, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Body,
		TextColor3 = P.White, PlaceholderColor3 = P.Steel400, BackgroundColor3 = P.Steel900, Position = UDim2.new(0.42, 0, 0, 7),
		Size = UDim2.new(0.24, 0, 0, 34), Parent = sellBar,
	})
	Ui.corner(price, 8)
	local youGet = Ui.label({ Text = "", TextColor3 = P.Steel400, TextSize = 12, Position = UDim2.new(0.42, 0, 0, 44), Size = UDim2.new(0.34, 0, 0, 0), Parent = sellBar })
	local listButton = Ui.button({ Text = "LIST FOR SALE", Font = Theme.Fonts.Display, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.new(0.22, 0, 0, 44), Parent = sellBar }, "Accent")

	local function priceValue(): number?
		local n = tonumber(price.Text)
		return if n and n == math.floor(n) and n >= MarketConfig.MinPrice and n <= MarketConfig.MaxPrice then n else nil
	end
	price:GetPropertyChangedSignal("Text"):Connect(function()
		local digits = string.gsub(price.Text, "%D", "")
		if digits ~= price.Text then
			price.Text = digits
			return
		end
		local n = priceValue()
		youGet.Text = if n then string.format("You get %s Cores after the %d%% fee", Ui.formatNumber(payout(n)), MarketConfig.FeePercent) else ""
	end)

	local worn = wearers()
	local entries = {}
	for uid, item in GameData.GetInventory() do
		table.insert(entries, { Item = item, Robots = worn[uid] or {} })
	end
	local function selected(): any
		for _, e in entries do
			if e.Item.Uid == selectedUid and not e.Item.Locked then
				return e
			end
		end
		return nil
	end

	local list: any
	local function pick(e: any?)
		selectedUid = if e then e.Item.Uid else nil
		pickedLabel.Text = if e == nil then "Pick a part to sell"
			elseif #e.Robots > 0 then string.format("%s %s\nComes off %s", e.Item.Rarity, e.Item.DisplayName, table.concat(e.Robots, ", "))
			else e.Item.Rarity .. " " .. e.Item.DisplayName
	end
	list = filteredList("Sell", {
		Status = true,
		Bottom = 72,
		Empty = "You have no parts yet.",
		Tile = function(grid, e, i)
			local marks, lines = {}, {}
			if e.Item.Locked then
				table.insert(marks, { Text = "🔒 LOCKED", Color = P.WarningRed })
				table.insert(lines, "Unlock it to list it")
			end
			if #e.Robots > 0 then
				table.insert(marks, { Text = "🤖 " .. string.upper(if #e.Robots == 1 then e.Robots[1] else #e.Robots .. " robots"), Color = P.ElectricBlue })
				if not e.Item.Locked then
					table.insert(lines, "In use on " .. (if #e.Robots == 1 then e.Robots[1] else #e.Robots .. " robots"))
				end
			end
			local on = selectedUid == e.Item.Uid and not e.Item.Locked
			local tile, button = partTile(grid, e.Item, i, lines, marks, if e.Item.Locked then "UNLOCK" elseif on then "SELECTED ✓" else "SELECT", if on then "Primary" else "Ghost")
			if e.Item.Locked then
				for _, d in tile:GetDescendants() do -- the picture steps back: it can't be picked
					if d:IsA("ViewportFrame") then
						d.ImageTransparency = 0.5
					end
				end
			end
			if button then
				button.Activated:Connect(function()
					if e.Item.Locked then
						local ok, err = GameData.RequestLock(e.Item.Uid, false)
						if ok then
							e.Item.Locked = false
							note.Text = e.Item.DisplayName .. " is unlocked: you can list it now."
							list.Draw()
						else
							note.Text = GameData.ErrorText(err)
						end
						return
					end
					pick(e)
					list.Draw()
				end)
			end
		end,
	})
	note.Text = "Tap a part, set a price, list it: it's for sale on every server for 3 days. Locked parts can't be listed."
	pick(selected())
	list.Set(entries)

	local function send(e: any, n: number)
		busy = true
		listButton.Text = "..."
		local reply = ProgressionClient.MarketList(e.Item.Uid, n)
		busy = false
		listButton.Text = "LIST FOR SALE"
		if reply.ok then
			SoundKit.Play("Gift")
			Announcer.Show({ Title = "Listed!", Subtitle = "For sale on every server for " .. Ui.formatNumber(n) .. " Cores", Accent = P.ElectricBlue, Icon = "🏪" })
			selectedUid = nil
			if tab == "Sell" then
				task.wait(0.2) -- the inventory update arrives with the reply
				show("Sell")
			end
		else
			note.Text = errorText(reply.err)
		end
	end
	listButton.Activated:Connect(function()
		local e = selected()
		local n = priceValue()
		if busy then
			return
		elseif not e then
			note.Text = "Pick a part first."
		elseif not n then
			note.Text = errorText("bad_price")
		elseif #e.Robots > 0 then
			Dialog.Confirm(container, {
				Title = "This part is on a robot",
				Text = string.format("Listing %s takes it off %s, which can't fight until you put another %s on.", e.Item.DisplayName, table.concat(e.Robots, " and "), e.Item.Slot),
				Yes = "List it",
				No = "Keep it",
			}, function()
				send(e, n)
			end)
		else
			send(e, n)
		end
	end)
end

---------------------------------------------------------------- My listings

local function showMine()
	clear(body)
	local list
	list = filteredList("Mine", {
		Price = true,
		Empty = "You have nothing for sale. List a part in the Sell tab.",
		Tile = function(grid, l, i)
			local left = (l.ExpiresAt or 0) - Ui.serverNow()
			local status = if l.State == "Returning" then "Ended: make room to get it" elseif left > 0 then "Ends in " .. Ui.formatDuration(left) else "Ended: coming back"
			local _, cancel = partTile(grid, l.Item, i, { coresText(l.Price) .. " · you get " .. Ui.formatNumber(l.Payout or 0), status }, nil, if l.State == "Returning" then nil else "CANCEL", "Danger")
			if cancel then
				cancel.Activated:Connect(function()
					if busy then
						return
					end
					busy = true
					local result = ProgressionClient.MarketCancel(l.Id)
					busy = false
					show("Mine")
					note.Text = if result.ok then "Cancelled: the part is back in your parts." else errorText(result.err)
				end)
			end
		end,
	})
	note.Text = "Loading your listings..."
	task.spawn(function()
		local reply = ProgressionClient.MarketMine()
		if tab ~= "Mine" or not body:IsAncestorOf(list.Grid) then
			return
		end
		if not reply.ok then
			note.Text = errorText(reply.err)
			return
		end
		local mine = reply.Value
		local recent = {}
		for i = 1, math.min(3, #(mine.History or {})) do
			local h = mine.History[i]
			local item = GameData.ToItem(h.Part)
			local name = if item then item.DisplayName else "a part"
			table.insert(recent, if h.Kind == "Sold" then "Sold " .. name .. " for " .. Ui.formatNumber(h.Got or 0) .. " Cores" else "Bought " .. name)
		end
		note.Text = string.format("%d of %d listings used.%s", #mine.Listings, mine.Max or MarketConfig.MaxListings,
			if #recent > 0 then "  Recent: " .. table.concat(recent, " · ") else "")
		if (mine.Pending or 0) > 0 then
			note.Text ..= "  A purchase is finishing: it arrives in a moment."
		end
		local entries = {}
		for _, l in mine.Listings do
			local item = GameData.ToItem(l.Part)
			if item then
				table.insert(entries, { Id = l.Id, Item = item, Price = l.Price, ExpiresAt = l.ExpiresAt, State = l.State, Payout = l.Payout })
			end
		end
		list.Set(entries)
	end)
end

---------------------------------------------------------------- Tabs

show = function(name: string)
	tab = name
	for id, b in tabButtons do
		b.BackgroundColor3 = if id == name then P.ElectricBlue else P.Steel700
	end
	if name == "Browse" then
		showBrowse()
	elseif name == "Sell" then
		showSell()
	elseif name == "Mine" then
		showMine()
	end
end

-- The hub's Trading Plaza was built before the market existed: point its prompt and sign here.
local function wirePlaza()
	local plaza = Workspace:FindFirstChild("TradingPlaza", true)
	if not plaza then
		return
	end
	for _, d in plaza:GetDescendants() do
		if d:IsA("ProximityPrompt") and d:GetAttribute("OpensScreen") == nil then
			d:SetAttribute("OpensScreen", "Market")
			d.ActionText = "Open"
			d.ObjectText = "Market"
		elseif (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text == "Coming soon" then
			d.Text = "Buy · sell · trade"
		end
	end
end

function Market.Build(frame: Frame, manager: any)
	container = frame;
	(Market :: any).Manager = manager
	local tabs = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = frame })
	Ui.list(tabs, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	for i, t in { { "Browse", "🏪 Browse" }, { "Sell", "💰 Sell a part" }, { "Mine", "📋 My listings" }, { "Trade", "🤝 Trade a player" } } do
		local b = Ui.button({ Text = t[2], LayoutOrder = i, Size = UDim2.fromOffset(170, 38), Parent = tabs }, "Ghost")
		tabButtons[t[1]] = b
		b.Activated:Connect(function()
			if t[1] == "Trade" then
				manager.Open("Trade")
			else
				show(t[1])
			end
		end)
	end
	local cores = Ui.button({ Text = "◆ + Cores", TextSize = Theme.TextSize.Small, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(110, 38), Parent = frame }, "Primary")
	cores.BackgroundColor3 = P.EnergyPurple
	cores.Activated:Connect(function()
		manager.Open("Store")
	end)
	note = Ui.label({ Text = "", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 46), Parent = frame })
	body = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 1, -72), Parent = frame })
	show(tab)
end

function Market.Refresh()
	if body then
		show(tab)
	end
end

function Market.Init()
	task.defer(wirePlaza)
	ProgressionClient.OnNotice(function(notice)
		if type(notice) ~= "table" then
			return
		end
		local item = notice.Part and GameData.ToItem(notice.Part)
		local name = if item then item.DisplayName else "Your part"
		if notice.Type == "MarketSold" then
			SoundKit.Play("Gift")
			Announcer.Show({ Title = "Sold!", Subtitle = string.format("%s sold for %s: +%s Cores", name, Ui.formatNumber(notice.Price or 0), Ui.formatNumber(notice.Got or 0)), Accent = P.Gold, Icon = "💰" })
		elseif notice.Type == "MarketReturned" then
			Announcer.Show({ Title = "Listing ended", Subtitle = name .. " is back in your parts", Accent = P.Steel400, Icon = "🏪" })
		end
	end)
end

return Market
