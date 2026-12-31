--!strict
--[[
	Events screen
	Owner: Person 3 (World, UI and Events)

	Left: what is on now (weather, events, season), each with what it does in plain words, the time left and
	what comes next. Right: the season's shop, where Event Tokens from fights are spent
	(ProgressionClient.GetSeason / BuySeasonItem: the server sells, this only draws).
	The "i" lists every boost with where it comes from, and what happened lately.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local ScreenKit = require(script.Parent.Parent.Lib.ScreenKit)
local InfoPanel = require(script.Parent.Parent.Lib.InfoPanel)
local WorldState = require(script.Parent.Parent.Lib.WorldState)
local GameData = require(script.Parent.Parent.Lib.GameData)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Components = require(ReplicatedStorage.Config.Components) :: any

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Events" }

local TOKENS = "EventTokens"
local BUY_ERRORS: { [string]: string } = {
	full = "Parts are full", boost_full = "Boost is full", limit = "Sold out", insufficient = "Not enough", no_season = "Season is over",
	rate_limited = "One moment", busy = "One moment", network = "No connection",
}

local now: ScrollingFrame
local shop: Frame
local manager: any = nil
local timers: { { Label: TextLabel, At: number, Text: string } } = {}
local shownKey = ""
local priceTags: { () -> () } = {}
local shopRequest = 0

----------------------------------------------------------------------
-- What is on now
----------------------------------------------------------------------

type Card = {
	Order: number,
	Kind: string, -- "Weather" | "Event" | "Season"
	Icon: string,
	Name: string,
	Color: Color3,
	Effects: { string }, -- lines with currency pictures (CurrencyIcon.line)
	EndsAt: number?,
	Next: string?, -- what comes after it; "%s" is the time until NextAt
	NextAt: number?,
}

local function draw(c: Card)
	local on = c.EndsAt ~= nil
	local card = Ui.panel({ Name = c.Kind, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = P.Steel900, LayoutOrder = c.Order, Parent = now })
	local stroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color, stroke.Transparency = if on then c.Color else P.Steel600, 0.2
	Ui.make("UISizeConstraint", { MinSize = Vector2.new(0, 104), Parent = card })
	Ui.padding(card, 12)
	local badge = ScreenKit.center({ Text = c.Icon, TextSize = 38, BackgroundTransparency = 0, BackgroundColor3 = P.Steel900:Lerp(c.Color, 0.2), Size = UDim2.fromOffset(80, 80), Parent = card })
	Ui.corner(badge, 12)
	local words = ScreenKit.box({ Position = UDim2.fromOffset(94, 0), Size = UDim2.new(1, -94, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
	Ui.list(words, Enum.FillDirection.Vertical, 3)
	local top = ScreenKit.box({ Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 1, Parent = words })
	ScreenKit.text({ Text = c.Name, Font = Theme.Fonts.Display, TextSize = 20, TextColor3 = if on then c.Color:Lerp(P.White, 0.25) else P.White, Size = UDim2.new(1, -130, 1, 0), Parent = top })
	if c.EndsAt then
		local left = ScreenKit.text({ Text = "", Font = Theme.Fonts.Display, TextSize = 17, TextColor3 = P.Gold, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 126, 1, 0), Parent = top })
		table.insert(timers, { Label = left, At = c.EndsAt, Text = "%s left" })
	end
	for i, effect in c.Effects do
		CurrencyIcon.line({ Font = Theme.Fonts.Heading, TextSize = 16, TextColor3 = if on then P.SuccessGreen:Lerp(P.White, 0.35) else P.Steel400, LayoutOrder = 1 + i, Parent = words }, effect)
	end
	if c.Next then
		local nextUp = ScreenKit.text({ Text = c.Next, TextSize = 14, TextColor3 = P.Steel400, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 20, Parent = words })
		if c.NextAt then
			table.insert(timers, { Label = nextUp, At = c.NextAt, Text = c.Next })
		end
	end
end

local function tick()
	local t = Ui.serverNow()
	for _, timer in timers do
		timer.Label.Text = string.format(timer.Text, Ui.formatDuration(timer.At - t))
	end
end

local function render(snapshot: WorldState.Snapshot)
	local key = { snapshot.Weather.Id, tostring(snapshot.Weather.EndsAt), if snapshot.Season then snapshot.Season.Id else "" }
	for _, ev in snapshot.Events do
		table.insert(key, ev.Id .. ev.EndsAt)
	end
	local is = table.concat(key, "|")
	if is == shownKey then
		return
	end
	shownKey = is
	ScreenKit.clear(now)
	table.clear(timers)

	local w = snapshot.Weather
	if w.Id == "Clear" then
		draw({ Order = 1, Kind = "Weather", Icon = WorldState.Icon("Clear"), Name = "Clear skies", Color = P.ElectricBlue, Effects = { "No weather boost right now" }, Next = if w.EndsAt > 0 then "New weather in %s" else nil, NextAt = if w.EndsAt > 0 then w.EndsAt else nil })
	else
		draw({ Order = 1, Kind = "Weather", Icon = WorldState.Icon(w.Id), Name = w.Def.DisplayName, Color = w.Def.Presentation.Accent, Effects = WorldState.Effects(w.Def.Modifiers), EndsAt = w.EndsAt, Next = "Then: clear skies" })
	end

	for i, ev in snapshot.Events do
		draw({ Order = 1 + i, Kind = "Event", Icon = ev.Def.Icon, Name = ev.Def.DisplayName, Color = ev.Def.Accent, Effects = WorldState.Effects(ev.Def.Modifiers), EndsAt = ev.EndsAt })
	end
	if #snapshot.Events == 0 then
		draw({ Order = 2, Kind = "Event", Icon = "🎲", Name = "No event right now", Color = P.EnergyPurple, Effects = { "Boosts for everyone, up to 3x luck" }, Next = "One can start at any moment" })
	end

	local upcoming, startsAt = WorldState.NextSeason(Ui.serverNow())
	local after = if upcoming then "Next: " .. upcoming.DisplayName .. " in %s" else nil
	if snapshot.Season then
		local d = snapshot.Season.Def
		local effects = WorldState.Effects(d.Modifiers)
		table.insert(effects, 1, "Win fights to earn {EventTokens}")
		draw({ Order = 30, Kind = "Season", Icon = WorldState.Icon(d.Id), Name = d.DisplayName, Color = d.Palette.Primary, Effects = effects, EndsAt = snapshot.Season.EndsAt, Next = after, NextAt = startsAt })
	else
		draw({ Order = 30, Kind = "Season", Icon = "📅", Name = "No season right now", Color = P.Gold, Effects = { "Seasons bring {EventTokens} and their own shop" }, Next = after, NextAt = startsAt })
	end
	tick()
end

-- Every boost there is now with its sources, and what was on before.
local function showInfo(container: Frame)
	local snapshot = WorldState.Get()
	local boosts = {}
	for _, kind in WorldState.KIND_ORDER do
		local s = snapshot.Modifiers[kind]
		local text = s and WorldState.FormatKind(kind, s)
		if text then
			local from = {}
			for _, source in s.Sources do
				table.insert(from, WorldState.NameOf(source.Source))
			end
			table.insert(boosts, text .. "  (" .. table.concat(from, ", ") .. ")")
		end
	end
	local past = {}
	for _, h in snapshot.History do
		table.insert(past, string.format("%s, %s ago", WorldState.NameOf(h.Id), Ui.formatDuration(math.max(0, Ui.serverNow() - (h.EndedAt or 0)))))
	end
	local sections = {
		{ Title = "Boosts right now", Text = if #boosts > 0 then table.concat(boosts, "\n") else "None from weather, events or the season." },
		{ Title = "Who gets them", Text = "Everyone on this server. Your own upgrades and boosts come on top." },
		{ Title = "Lately", Text = if #past > 0 then table.concat(past, "\n") else "Nothing yet on this server." },
	}
	local season = snapshot.Season
	if season then
		table.insert(sections, { Title = season.Def.DisplayName, Text = if season.Def.ReturnPolicy == "Exclusive" then "Its items are one-time only and never return." else "Its items can return in a later season, sometimes in a new style." })
	end
	InfoPanel.open(container, "Events", sections)
end

----------------------------------------------------------------------
-- The season's shop
----------------------------------------------------------------------

-- "2,500 (icon)", "+0.5 luck when you craft, 30 min", ...
local function rewardText(rewards: { any }): string
	local words = {}
	for _, r in rewards do
		if r.Kind == "Currency" then
			table.insert(words, string.format("{%s:%d}", r.Currency, r.Amount))
		elseif r.Kind == "Boost" then
			table.insert(words, string.format("%s for %d min", WorldState.Effect(r.Modifier, "Add", r.Value), r.Seconds // 60))
		elseif r.Kind == "Part" then
			table.insert(words, (r.Rarity or "New") .. " robot part")
		else
			table.insert(words, "Only for show, yours forever")
		end
	end
	return table.concat(words, ", ")
end

local function rewardPicture(row: Frame, item: any)
	local r = item.Rewards[1]
	local back = ScreenKit.box({ BackgroundTransparency = 0, BackgroundColor3 = P.Steel800, Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(56, 56), Parent = row })
	Ui.corner(back, 8)
	if r and r.Kind == "Currency" then
		CurrencyIcon.new({ Size = 34, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = back }, r.Currency)
	elseif r and r.Kind == "Part" and r.Choices and Components.Definitions[r.Choices[1]] then
		PartIcon.part({ Size = UDim2.fromScale(1, 1), Parent = back }, { DefinitionId = r.Choices[1], Rarity = r.Rarity })
	else
		ScreenKit.center({ Text = if r and r.Kind == "Boost" then "🍀" else "🚩", TextSize = 30, Size = UDim2.fromScale(1, 1), Parent = back })
	end
end

local loadShop: () -> ()

local function shopRow(list: Instance, i: number, item: any)
	local row = Ui.panel({ Name = item.Id, Size = UDim2.new(1, 0, 0, 72), BackgroundColor3 = P.Steel700, LayoutOrder = i, Parent = list })
	rewardPicture(row, item)
	local soldOut = item.Bought >= item.Limit
	ScreenKit.text({ Text = item.DisplayName, Font = Theme.Fonts.Heading, TextSize = 15, Position = UDim2.fromOffset(74, 8), Size = UDim2.new(1, -190, 0, 19), Parent = row })
	CurrencyIcon.line({ TextSize = 14, TextColor3 = P.Steel400:Lerp(P.White, 0.4), Position = UDim2.fromOffset(74, 29), Size = UDim2.new(1, -190, 0, 0), Parent = row }, rewardText(item.Rewards))
	local buy = Ui.button({ Name = "Buy", Text = "", Sound = "", TextSize = 17, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 7), Size = UDim2.fromOffset(100, 44), Parent = row }, "Accent")
	ScreenKit.center({ Text = string.format("%d of %d", math.min(item.Bought, item.Limit), item.Limit), TextSize = 13, TextColor3 = P.Steel400, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 52), Size = UDim2.fromOffset(100, 16), Parent = row })
	local handle = CurrencyIcon.price(buy, TOKENS)
	local message: string? = nil
	local function set()
		local afford = (GameData.GetCurrencies()[TOKENS] or 0) >= item.Cost
		if message then
			handle.Set(message)
		elseif soldOut then
			handle.Set("Bought ✓")
		else
			handle.Set("", item.Cost)
		end
		handle.Enable(afford and not soldOut)
	end
	set()
	table.insert(priceTags, set)
	local busy = false
	local function say(text: string)
		message = text
		set()
		task.delay(1.8, function()
			message = nil
			if buy.Parent then
				set()
			end
		end)
	end
	buy.Activated:Connect(function()
		if busy or soldOut or message then
			return
		end
		if (GameData.GetCurrencies()[TOKENS] or 0) < item.Cost then
			SoundKit.Play("Error")
			say(BUY_ERRORS.insufficient)
			return
		end
		busy = true
		local reply = ProgressionClient.BuySeasonItem(item.Id)
		busy = false
		if reply.ok then
			SoundKit.Play("Upgrade")
			item.Bought += 1
			loadShop()
		else
			SoundKit.Play("Error")
			say(BUY_ERRORS[reply.err or ""] or "Try again")
		end
	end)
end

local list: ScrollingFrame? = nil

loadShop = function()
	shopRequest += 1
	local mine = shopRequest
	task.spawn(function()
		local reply = ProgressionClient.GetSeason()
		if mine ~= shopRequest or not shop.Parent then
			return
		end
		local at = if list then list.CanvasPosition else Vector2.zero
		ScreenKit.clear(shop)
		table.clear(priceTags)
		list = nil
		local season = reply.ok and reply.Value
		if not season then
			ScreenKit.empty(shop, "The season shop can't be reached right now.", "Try again", loadShop)
			return
		elseif not season.Active or #(season.Shop or {}) == 0 then
			ScreenKit.empty(shop, "The season shop opens with the next season.")
			return
		end
		ScreenKit.text({ Text = "Season shop", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, Size = UDim2.new(0.6, 0, 0, 28), Parent = shop })
		CurrencyIcon.line({ Font = Theme.Fonts.Display, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 2), Size = UDim2.new(0.4, 0, 0, 0), Parent = shop }, string.format("{%s:%d}", TOKENS, season.Balance or 0))
		local area = ScreenKit.scroll({ Position = UDim2.fromOffset(-3, 36), Size = UDim2.new(1, 10, 1, -36), Parent = shop }, 8)
		list = area
		for i, item in season.Shop do
			shopRow(area, i, item)
		end
		task.defer(function()
			area.CanvasPosition = at
		end)
	end)
end

----------------------------------------------------------------------

function Screen.Build(container: Frame, screens: any)
	manager = screens
	now = ScreenKit.scroll({ Name = "Now", Parent = container }, 10)
	shop = Ui.panel({ Name = "SeasonShop", AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = P.Steel900, Parent = container })
	Ui.padding(shop, 12)
	ScreenKit.empty(shop, "Opening the season shop...")
	ScreenKit.onNarrow(container, 1100, function(narrow)
		local width = if narrow then 380 else 470
		now.Size = UDim2.new(1, -(width + 8), 1, 0)
		shop.Position, shop.Size = UDim2.new(1, -2, 0, 52), UDim2.new(0, width, 1, -54)
	end)
	Ui.button({ Name = "Fight", Text = "Fight for tokens", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -56, 0, 0), Size = UDim2.fromOffset(200, 44), Parent = container }, "Ghost").Activated:Connect(function()
		manager.Open("Fight")
	end)
	InfoPanel.button(container, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 0) }, function()
		showInfo(container)
	end)

	render(WorldState.Get())
	WorldState.Changed:Connect(function(snapshot)
		render(snapshot)
	end)
	GameData.Changed:Connect(function(what)
		if what == "Currencies" and manager.IsOpen("Events") then
			for _, set in priceTags do
				set()
			end
		end
	end)
	loadShop()
	task.spawn(function()
		while container.Parent do
			if container.Visible then
				tick()
			end
			task.wait(1)
		end
	end)
end

function Screen.Refresh()
	render(WorldState.Get())
	loadShop()
end

return Screen
