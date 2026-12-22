--!strict
--[[
	Store screen (Robux store)
	Owner: Person 4 (Economy and Progression), in Person 3's screen style (Lib/Ui, ScreenManager)

	Game passes and developer products from Person 4's StoreService (ProgressionClient.GetStore). The server
	decides what may be shown to this player and opens Roblox's own purchase window; prices are read live from
	Roblox, never from code. Opened by the HUD's Store button, the "+" by Cores and the offer pop-ups (UI/Offers).

	  Store.Load()            fetches the store again
	  Store.GetItems()        the last list (for UI/Offers): { Kind, Key, Id, DisplayName, Description, Owned }
	  Store.Changed           fires after every load
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local Announcer = require(script.Parent.Parent.Announcer)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local StoreConfig = require(ReplicatedStorage.Config.Store) :: any
local Theme = Ui.Theme
local P = Ui.P

local ROBUX = utf8.char(0xE002) -- Roblox's Robux icon in its own fonts

local Store = { Title = "Robux Store" }

local changed = Instance.new("BindableEvent")
Store.Changed = changed.Event

local ICONS = {
	DoubleLuck = "🍀", DoubleScrap = "⚙", VipWorkshop = "👑", AutoScavenge = "🧲", AutoOpen = "📦", FasterProduction = "⏩",
	CoresSmall = "◆", CoresMedium = "◆◆", CoresLarge = "💎", DanceFloorPack = "🕺", FinisherPack = "☄️", ShowstopperPack = "👑", LuckBoost = "🍀", ScrapBoost = "⚡",
}

local store: any = nil
local items: { any } = {}
local prices: { [string]: number } = {}
local loading = false
local list: ScrollingFrame
local note: TextLabel

local function itemKey(kind: string, key: string): string
	return kind .. ":" .. key
end

local function card(item: any, order: number, parent: Instance)
	local tile = Ui.panel({ Size = UDim2.fromOffset(220, 200), LayoutOrder = order, BackgroundColor3 = P.Steel700, Parent = parent })
	if item.Kind == "Pass" then
		Ui.stroke(tile, P.Gold, 2)
	end
	Ui.label({ Text = ICONS[item.Key] or "★", TextSize = 34, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 10), Parent = tile })
	Ui.label({ Text = item.DisplayName, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Body, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(8, 56), Size = UDim2.new(1, -16, 0, 0), Parent = tile })
	Ui.label({ Text = item.Description or "", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(8, 80), Size = UDim2.new(1, -16, 0, 0), Parent = tile })
	local price = prices[itemKey(item.Kind, item.Key)]
	local buy = Ui.button({
		Text = if item.Owned then "OWNED ✔" elseif price then ROBUX .. " " .. Ui.formatNumber(price) else ROBUX .. " …",
		Font = Theme.Fonts.Display, TextSize = 20,
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(1, -20, 0, 42),
		Parent = tile,
	}, if item.Owned then "Ghost" else "Primary")
	if item.Owned then
		buy.AutoButtonColor = false
		return
	end
	buy.Activated:Connect(function()
		local reply = ProgressionClient.BuyStoreItem(item.Kind, item.Key)
		if not reply.ok then
			note.Text = if reply.err == "owned" then "You already own this." else "Couldn't open the purchase, try again."
		end
	end)
end

-- A titled block of cards that grows to fit them.
local function sectionFrame(title: string, order: number): Frame
	Ui.label({ Text = title, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, LayoutOrder = order, Size = UDim2.new(1, -12, 0, 30), Parent = list })
	local grid = Ui.make("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, -12, 0, 0), LayoutOrder = order + 1, Parent = list })
	Ui.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(220, 200), CellPadding = UDim2.fromOffset(12, 12),
		HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid,
	})
	return grid
end

local function render()
	if not list then
		return
	end
	for _, c in list:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	if not store then
		note.Text = if loading then "Loading the shop..." else "Couldn't load the shop, try again in a moment."
		return
	end
	note.Text = "Purchases go through Roblox. Passes are yours forever; Cores and boosts are used up."
	local order = 0
	local function section(title: string, kind: string, looks: boolean)
		local grid: Frame? = nil
		for i, item in items do
			-- Packs that are only for show have their own place.
			local pass = if kind == "Pass" then StoreConfig.Passes[item.Key] else nil
			if item.Kind == kind and (pass ~= nil and pass.Cosmetics ~= nil) == looks then
				if grid == nil then
					order += 2
					grid = sectionFrame(title, order)
				end
				card(item, i, grid :: Frame)
			end
		end
	end
	section("Game passes · yours forever", "Pass", false)
	section("Exclusive cosmetics · only for show, yours forever", "Pass", true)
	section("Cores and boosts", "Product", false)
end

-- Live prices from Roblox, one request each, then the cards are redrawn.
local function fetchPrices()
	for _, item in items do
		local k = itemKey(item.Kind, item.Key)
		if prices[k] == nil then
			task.spawn(function()
				local price = ProgressionClient.GetPrice(item.Kind, item.Id)
				if price then
					prices[k] = price
					render()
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
			store = reply.Value
			items = {}
			for _, kind in { "Pass", "Product" } do
				for _, item in store[kind == "Pass" and "Passes" or "Products"] or {} do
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
end

function Store.GetItems(): { any }
	return items
end

-- A Robux price already read from Roblox, or nil.
function Store.GetPrice(kind: string, key: string): number?
	return prices[itemKey(kind, key)]
end

function Store.Build(container: Frame)
	note = Ui.label({ Text = "", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Parent = container })
	list = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 1, -28),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = container,
	})
	Ui.list(list, Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center)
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
