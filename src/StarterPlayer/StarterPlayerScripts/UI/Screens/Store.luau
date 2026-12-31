--!strict
--[[
	Store screen (Robux store)
	Owner: Person 4 (Economy and Progression), in Person 3's screen style (Lib/Ui, ScreenManager)

	Game passes and developer products from Person 4's StoreService (ProgressionClient.GetStore), in four groups:
	Cores, boosts, passes and show-only packs. The server decides what may be shown to this player and opens
	Roblox's own purchase window; prices are read live from Roblox, never from code. What isn't on sale yet
	(Id 0 in Config.Store) shows as "Coming soon" and can't be pressed; things that would change random odds
	are left out until the server offers them, because some players may not be sold those.
	Opened by the HUD's Store button, the "+" by Cores and the offer pop-ups (UI/Offers).

	  Store.Load()            fetches the store again
	  Store.GetItems()        the last list (for UI/Offers): { Kind, Key, Id, DisplayName, Description, Owned, Blocked? }
	  Store.GetPrice(kind, key)   its live Robux price, once it is known
	  Store.Changed           fires after every load
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local ScreenKit = require(script.Parent.Parent.Lib.ScreenKit)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local Announcer = require(script.Parent.Parent.Announcer)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local StoreConfig = require(ReplicatedStorage.Config.Store) :: any
local Theme = Ui.Theme
local P = Ui.P

local ROBUX = utf8.char(0xE002) -- Roblox's Robux icon in its own fonts

local Store = { Title = "Store" }

local changed = Instance.new("BindableEvent")
Store.Changed = changed.Event

-- Pictures: a currency's own (its id), or a sign.
local ICONS: { [string]: string } = {
	DoubleLuck = "🍀", DoubleScrap = "Scrap", VipWorkshop = "👑", AutoScavenge = "Scrap", AutoOpen = "📦", FasterProduction = "⏩",
	CoresSmall = "Cores", CoresMedium = "Cores", CoresLarge = "Cores", DanceFloorPack = "🕺", FinisherPack = "☄️", ShowstopperPack = "🎬",
	LuckBoost = "🍀", ScrapBoost = "Scrap", InventorySpace = "🎒",
}

local GROUPS = { { Id = "Cores", Text = "Cores" }, { Id = "Boosts", Text = "Boosts" }, { Id = "Passes", Text = "Passes" }, { Id = "Packs", Text = "Show packs" } }
local ABOUT: { [string]: string } = {
	Cores = "Use them on the Market and for premium crates.",
	Boosts = "Work right away, for everything you do.",
	Passes = "Buy once, yours forever.",
	Packs = "Only for show, yours forever.",
}

local BLOCKED = { boost_full = "Boost is full", space_full = "All space bought" }

local loaded = false
local loading = false
local items: { any } = {}
local prices: { [string]: number } = {}
local group = "Cores"
local shownKey = ""
local grid: ScrollingFrame? = nil
local count = 0 -- how many cards are on the page
local note: TextLabel
local priceTags: { [string]: () -> () } = {} -- sets a card's button right again

local function itemKey(kind: string, key: string): string
	return kind .. ":" .. key
end

local function configOf(item: any): any
	return (if item.Kind == "Pass" then StoreConfig.Passes else StoreConfig.Products)[item.Key]
end

local function groupOf(item: any): string
	local config = configOf(item)
	if item.Kind == "Pass" then
		return if config and config.Cosmetics then "Packs" else "Passes"
	end
	local reward = config and config.Rewards and config.Rewards[1]
	return if reward and reward.Kind == "Currency" then "Cores" else "Boosts"
end

-- What isn't on sale yet but may be shown to everyone: Id 0, and nothing in it touches random odds.
local function comingSoon(): { any }
	local list = {}
	for kind, all in { Pass = StoreConfig.Passes, Product = StoreConfig.Products } do
		for key, config in all do
			local odds = false
			for _, m in config.Modifiers or {} do
				odds = odds or m.Kind ~= "ClickScrap" and m.Kind ~= "AutoScavenge"
			end
			for _, r in config.Rewards or {} do
				odds = odds or r.Kind == "Boost" and r.Modifier ~= "ClickScrap" and r.Modifier ~= "AutoScavenge"
			end
			if config.Id == 0 and not odds then
				table.insert(list, { Kind = kind, Key = key, Id = 0, DisplayName = config.DisplayName, Description = config.Description, Soon = true })
			end
		end
	end
	return list
end

-- "110 Cores." -> "{Cores:110}.": the store's own texts with the currencies' pictures.
local function pictured(text: string): string
	for id, name in CurrencyIcon.Names do
		text = string.gsub(text, "(%d+) " .. name, "{" .. id .. ":%1}")
		text = string.gsub(text, "(%f[%a])" .. name .. "(%f[%A])", function()
			return "{" .. id .. "}"
		end)
	end
	-- The first pass put names inside braces too; those stay as they are.
	return (string.gsub(string.gsub(text, "{{(%a+)}:(%d+)}", "{%1:%2}"), "{{(%a+)}}", "{%1}"))
end

local function card(item: any, order: number, parent: Instance)
	local accent = if item.Soon then P.Steel600 elseif item.Kind == "Pass" then P.Gold else P.ElectricBlue
	local tile = Ui.panel({ Name = item.Key, LayoutOrder = order, BackgroundColor3 = P.Steel900, Parent = parent })
	local stroke = tile:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color, stroke.Transparency = accent, 0.2

	local back = ScreenKit.box({ BackgroundTransparency = 0, BackgroundColor3 = P.Steel900:Lerp(accent, 0.14), Position = UDim2.fromOffset(10, 10), Size = UDim2.new(0.32, -10, 1, -78), Parent = tile })
	Ui.corner(back, 8)
	local sign = ICONS[item.Key] or "★"
	if CurrencyIcon.Names[sign] then
		-- As big as fits; the icon itself has a fixed size, so a scale does it.
		local icon = CurrencyIcon.new({ Size = 60, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = back }, sign)
		local scale = icon:FindFirstChildOfClass("UIScale") :: UIScale
		local function fit()
			local size = ScreenKit.units(back)
			scale.Scale = math.clamp(math.min(size.X, size.Y) * 0.62 / 60, 0.6, 1.9)
		end
		back:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
	else
		ScreenKit.center({ Text = sign, TextSize = 64, Size = UDim2.fromScale(1, 1), Parent = back })
	end

	local info = ScreenKit.box({ Position = UDim2.new(0.32, 12, 0, 10), Size = UDim2.new(0.68, -22, 1, -76), Parent = tile })
	Ui.list(info, Enum.FillDirection.Vertical, 4, nil, Enum.VerticalAlignment.Center)
	local config = configOf(item)
	local reward = config and config.Rewards and config.Rewards[1]
	if reward and reward.Kind == "Currency" then
		ScreenKit.text({ Text = Ui.formatNumber(reward.Amount), Font = Theme.Fonts.Display, TextSize = 40, TextColor3 = CurrencyIcon.Colors[reward.Currency]:Lerp(P.White, 0.35), Size = UDim2.new(1, 0, 0, 42), LayoutOrder = 1, Parent = info })
		ScreenKit.text({ Text = item.DisplayName, Font = Theme.Fonts.Heading, TextSize = 16, LayoutOrder = 2, Parent = info })
	else
		Ui.label({ Text = item.DisplayName, Font = Theme.Fonts.Display, TextSize = 19, LayoutOrder = 1, Parent = info })
		CurrencyIcon.line({ TextSize = 15, TextColor3 = P.Steel400:Lerp(P.White, 0.4), LayoutOrder = 2, Parent = info }, pictured(item.Description or ""))
	end

	local open = not (item.Owned or item.Soon or item.Blocked)
	local buy = Ui.button({ Name = "Buy", Text = "", Font = Theme.Fonts.Display, TextSize = 21, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(1, -20, 0, 50), Active = open, Parent = tile }, if open then "Primary" else "Ghost")
	local k = itemKey(item.Kind, item.Key)
	local function set()
		buy.Text = if item.Soon then "Coming soon"
			elseif item.Owned then "Owned ✓"
			elseif item.Blocked then BLOCKED[item.Blocked] or "Not available now"
			else ROBUX .. " " .. (if prices[k] then Ui.formatNumber(prices[k]) else "...")
	end
	priceTags[k] = set
	set()
	if not open then
		buy.TextColor3 = if item.Owned then P.SuccessGreen else P.Steel400
		buy.TextSize = 18
		return
	end
	buy.Activated:Connect(function()
		local reply = ProgressionClient.BuyStoreItem(item.Kind, item.Key)
		if not reply.ok then
			note.Text = if reply.err == "owned" then "You already own this." else "Couldn't open the purchase. Try again."
		end
	end)
end

-- Three cards beside each other (two on a narrow window) in one or two rows, never too low for their text: on a
-- phone the second row scrolls. The message takes the whole page.
local function fit()
	local page = grid :: ScrollingFrame
	local layout = page:FindFirstChildOfClass("UIGridLayout") :: UIGridLayout
	if not loaded then
		layout.CellSize = UDim2.new(1, 0, 1, -9)
		return
	end
	local size = ScreenKit.units(page)
	local columns = if size.X < 760 then 2 else 3
	local height = if count <= columns then math.min(size.Y - 9, 340) else math.clamp((size.Y - 21) / 2, 176, 270)
	layout.CellSize = UDim2.new(1 / columns, -math.ceil(12 * (columns - 1) / columns), 0, height)
end

local function render()
	if not grid then
		return
	end
	local list = {}
	for _, item in items do
		table.insert(list, item)
	end
	for _, item in comingSoon() do
		table.insert(list, item)
	end
	local key = { group, tostring(loaded), tostring(loading and not loaded) }
	local mine = {}
	for _, item in list do
		if groupOf(item) == group then
			table.insert(mine, item)
			table.insert(key, string.format("%s%s%s", item.Key, tostring(item.Owned), tostring(item.Blocked)))
		end
	end
	local now = table.concat(key, "|")
	if now == shownKey then
		return
	end
	shownKey = now
	note.Text = ABOUT[group]
	ScreenKit.clear(grid)
	table.clear(priceTags)
	count = #mine
	fit()
	if not loaded then
		if loading then
			ScreenKit.empty(grid, "Opening the store...")
		else
			ScreenKit.empty(grid, "The store can't be reached right now.", "Try again", Store.Load)
		end
		return
	end
	table.sort(mine, function(a, b)
		local ca, cb = configOf(a), configOf(b)
		if (a.Soon == true) ~= (b.Soon == true) then
			return b.Soon == true
		end
		return (ca and ca.Order or 99) < (cb and cb.Order or 99)
	end)
	for i, item in mine do
		card(item, i, grid)
	end
end

-- Live prices from Roblox, one request each; each button gets its price when it arrives.
local function fetchPrices()
	for _, item in items do
		local k = itemKey(item.Kind, item.Key)
		if prices[k] == nil then
			task.spawn(function()
				local price = ProgressionClient.GetPrice(item.Kind, item.Id)
				if price then
					prices[k] = price
					if priceTags[k] then
						priceTags[k]()
					end
				end
			end)
		end
	end
end

function Store.Load()
	if loading then
		return
	end
	loading = true
	task.spawn(function()
		local reply = ProgressionClient.GetStore()
		loading = false
		if reply.ok and type(reply.Value) == "table" then
			loaded = true
			items = {}
			for _, kind in { "Pass", "Product" } do
				for _, item in reply.Value[if kind == "Pass" then "Passes" else "Products"] or {} do
					local entry = table.clone(item)
					entry.Kind = kind
					table.insert(items, entry)
				end
			end
			fetchPrices()
		end
		render()
		changed:Fire()
	end)
	render()
end

function Store.GetItems(): { any }
	return items
end

-- A Robux price already read from Roblox, or nil.
function Store.GetPrice(kind: string, key: string): number?
	return prices[itemKey(kind, key)]
end

function Store.Build(container: Frame)
	local tabs = ScreenKit.box({ Name = "Tabs", Position = UDim2.fromOffset(2, 0), Size = UDim2.new(0.56, 0, 0, 46), Parent = container })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / #GROUPS, -8, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabs })
	ScreenKit.choices(tabs, GROUPS, function(id)
		group = id
		render()
	end)(group)
	note = ScreenKit.text({ Text = "", TextSize = 16, TextColor3 = P.Steel400, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 0), Size = UDim2.new(0.44, -14, 0, 46), Parent = container })
	grid = ScreenKit.scroll({ Name = "Cards", Position = UDim2.fromOffset(-1, 55), Size = UDim2.new(1, 8, 1, -52), Parent = container })
	Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	render()
	Store.Load()
end

function Store.Refresh()
	Store.Load()
end

-- Thanks banners and a fresh list after anything is bought.
ProgressionClient.OnNotice(function(notice)
	if type(notice) ~= "table" then
		return
	end
	if notice.Type == "Purchase" then
		SoundKit.Play("Gift")
		Announcer.Show({ Title = "Thank you!", Subtitle = tostring(notice.DisplayName or "Purchase") .. " is yours", Accent = P.Gold, Icon = "🛒" })
		Store.Load()
	elseif notice.Type == "PassesChanged" then
		Store.Load()
	end
end)

return Store
