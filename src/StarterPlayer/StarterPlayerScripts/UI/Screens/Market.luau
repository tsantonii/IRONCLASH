--!strict
--[[
	Market screen (player market across every server)
	Owner: Person 4 (Economy and Progression), in Person 3's screen style (Lib/Ui, ScreenManager, ItemCard)

	Tabs: Browse (buy other players' parts for Cores), Sell (list one of your parts), My listings, and Trade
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
	equipped = "That part is on a robot. Take it off first.",
	paid_item = "That part can't be sold here.",
	bad_price = "Pick a price between " .. MarketConfig.MinPrice .. " and " .. Ui.formatNumber(MarketConfig.MaxPrice) .. " Cores.",
	save_failed = "Couldn't save, nothing changed. Try again.",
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

local RARITY_FILTERS = { "All", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }

local container: Frame
local body: Frame
local note: TextLabel
local tabButtons: { [string]: TextButton } = {}
local tab = "Browse"
local rarityFilter: string? = nil
local selectedUid: string? = nil
local busy = false

local function clear(frame: Instance)
	for _, c in frame:GetChildren() do
		if c:IsA("GuiObject") or c:IsA("UIGridLayout") or c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
end

local function scroller(parent: Instance, top: number, bottom: number?): ScrollingFrame
	local s = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, top), Size = UDim2.new(1, 0, 1, -top - (bottom or 0)),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = parent,
	})
	Ui.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(150, 236), CellPadding = UDim2.fromOffset(10, 10),
		HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = s,
	})
	return s
end

-- One part card with lines of text and an optional button under it.
local function partTile(parent: Instance, part: any, order: number, lines: { string }, button: string?, kind: string?): (Frame, TextButton?)
	local tile = Ui.make("Frame", { BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
	local item = GameData.ToItem(part)
	if item then
		local cardButton = ItemCard.new({
			DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look,
			Model = item.Model, Tag = item.Tag, Size = UDim2.fromOffset(150, 150),
		})
		cardButton.Parent = tile
	end
	local text = table.concat(lines, "\n")
	if item then
		text = "Lv " .. item.Level .. " · " .. item.Condition .. "% condition\n" .. text
	end
	Ui.label({ Text = text, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 152), Parent = tile })
	local btn = nil
	if button then
		btn = Ui.button({ Text = button, TextSize = Theme.TextSize.Small + 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.new(1, -8, 0, 32), Parent = tile }, kind or "Primary")
	end
	return tile, btn
end

local function coresText(n: number): string
	return "◆ " .. Ui.formatNumber(n)
end

---------------------------------------------------------------- Browse

local function showBrowse()
	clear(body)
	local filters = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), Parent = body })
	Ui.list(filters, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center)
	for i, name in RARITY_FILTERS do
		local on = (rarityFilter or "All") == name
		local b = Ui.button({ Text = name, TextSize = Theme.TextSize.Small, Size = UDim2.fromOffset(96, 30), LayoutOrder = i, Parent = filters }, if on then "Primary" else "Ghost")
		b.Activated:Connect(function()
			rarityFilter = if name == "All" then nil else name
			showBrowse()
		end)
	end
	local grid = scroller(body, 42)
	note.Text = "Loading listings from every server..."
	task.spawn(function()
		local reply = ProgressionClient.MarketBrowse(rarityFilter, nil)
		if tab ~= "Browse" or not grid.Parent then
			return
		end
		if not reply.ok then
			note.Text = errorText(reply.err)
			return
		end
		local listings = reply.Value.Listings or {}
		note.Text = if #listings == 0
			then "Nothing for sale here yet. Be the first: list a part in the Sell tab."
			else #listings .. " parts for sale, cheapest first. Prices are in Cores."
		for i, e in listings do
			local _, buy = partTile(grid, e.Part, i, { "by " .. tostring(e.SellerName or "?") }, "BUY " .. coresText(e.Price), "Accent")
			if buy then
				buy.Activated:Connect(function()
					if busy then
						return
					end
					local item = GameData.ToItem(e.Part)
					local name = if item then item.Rarity .. " " .. item.DisplayName else "this part"
					Dialog.Confirm(container, {
						Title = "Buy part",
						Text = string.format("Buy %s from %s for %s Cores?", name, tostring(e.SellerName or "?"), Ui.formatNumber(e.Price)),
						Yes = "Buy",
					}, function()
						busy = true
						local result = ProgressionClient.MarketBuy(e.Id, e.Price)
						busy = false
						if result.ok then
							SoundKit.Play("Gift")
							Announcer.Show({ Title = "Bought!", Subtitle = name .. " is in your parts", Accent = P.SuccessGreen, Icon = "🏪" })
							showBrowse()
						elseif result.err == "insufficient" then
							Dialog.Confirm(container, { Title = "Not enough Cores", Text = "You need " .. Ui.formatNumber(e.Price) .. " Cores. Get more in the shop?", Yes = "Open store", No = "Not now" }, function()
								(Market :: any).Manager.Open("Store")
							end)
						else
							note.Text = errorText(result.err)
							if result.err == "sold_out" or result.err == "stale" then
								showBrowse()
							end
						end
					end)
				end)
			end
		end
	end)
end

---------------------------------------------------------------- Sell

local function payout(price: number): number
	return price - math.floor(price * MarketConfig.FeePercent / 100)
end

local function showSell()
	clear(body)
	local sellBar = Ui.panel({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 64), Parent = body })
	local picked = Ui.label({ Text = "Pick a part to sell", Font = Theme.Fonts.Heading, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(0.4, 0, 0, 0), Parent = sellBar })
	local price = Ui.make("TextBox", {
		PlaceholderText = "Price in Cores", Text = "", ClearTextOnFocus = false, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Body,
		TextColor3 = P.White, PlaceholderColor3 = P.Steel400, BackgroundColor3 = P.Steel900, Position = UDim2.new(0.42, 0, 0, 12),
		Size = UDim2.new(0.2, 0, 0, 40), Parent = sellBar,
	})
	Ui.corner(price, 8)
	local youGet = Ui.label({ Text = "", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, Position = UDim2.new(0.42, 0, 0, 52), Size = UDim2.new(0.3, 0, 0, 0), Parent = sellBar })
	local list = Ui.button({ Text = "LIST FOR SALE", Font = Theme.Fonts.Display, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(200, 44), Parent = sellBar }, "Accent")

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

	local grid = scroller(body, 0, 72)
	local parts = {}
	for uid, item in GameData.GetInventory() do
		if not item.Locked and not GameData.IsEquipped(uid) then
			table.insert(parts, item)
		end
	end
	table.sort(parts, function(a, b)
		return a.AcquiredAt > b.AcquiredAt
	end)
	note.Text = if #parts == 0 then "No parts you can sell: parts on a robot or locked can't be listed." else "Tap a part, set a price, list it. It's for sale on every server for 3 days."
	for i, item in parts do
		local _, pick = partTile(grid, item.Raw, i, {}, if selectedUid == item.Uid then "SELECTED ✔" else "SELECT", if selectedUid == item.Uid then "Primary" else "Ghost")
		if pick then
			pick.Activated:Connect(function()
				selectedUid = item.Uid
				showSell()
			end)
		end
		if selectedUid == item.Uid then
			picked.Text = item.Rarity .. " " .. item.DisplayName
		end
	end
	list.Activated:Connect(function()
		local n = priceValue()
		if busy or not selectedUid then
			note.Text = "Pick a part first."
			return
		end
		if not n then
			note.Text = errorText("bad_price")
			return
		end
		busy = true
		list.Text = "..."
		local reply = ProgressionClient.MarketList(selectedUid :: string, n)
		busy = false
		list.Text = "LIST FOR SALE"
		if reply.ok then
			SoundKit.Play("Gift")
			Announcer.Show({ Title = "Listed!", Subtitle = "For sale on every server for " .. Ui.formatNumber(n) .. " Cores", Accent = P.ElectricBlue, Icon = "🏪" })
			selectedUid = nil
			showSell()
		else
			note.Text = errorText(reply.err)
		end
	end)
end

---------------------------------------------------------------- My listings

local function showMine()
	clear(body)
	local grid = scroller(body, 0, 0)
	note.Text = "Loading your listings..."
	task.spawn(function()
		local reply = ProgressionClient.MarketMine()
		if tab ~= "Mine" or not grid.Parent then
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
		for i, l in mine.Listings do
			local left = (l.ExpiresAt or 0) - Ui.serverNow()
			local status = if l.State == "Returning" then "Ended: make room to get it back" elseif left > 0 then "Ends in " .. Ui.formatDuration(left) else "Ended: coming back"
			local _, cancel = partTile(grid, l.Part, i, { coresText(l.Price) .. " · you get " .. Ui.formatNumber(l.Payout or 0), status }, if l.State == "Returning" then nil else "CANCEL", "Danger")
			if cancel then
				cancel.Activated:Connect(function()
					if busy then
						return
					end
					busy = true
					local result = ProgressionClient.MarketCancel(l.Id)
					busy = false
					note.Text = if result.ok then "Cancelled: the part is back in your parts." else errorText(result.err)
					showMine()
				end)
			end
		end
	end)
end

---------------------------------------------------------------- Tabs

local function show(name: string)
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
