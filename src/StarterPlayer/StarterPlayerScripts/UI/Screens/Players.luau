--!strict
--[[
	Players screen: anyone's stats, and the leaderboards
	Owner: Person 3 (World, UI and Events)

	Players: who is in this server on the left, one player's public card on the right. The search box finds any
	Roblox player by username, whether they are here, in another server or offline. On your own card a button
	picks the title over your head from the ones you own (ProgressionClient.EquipTitle), or none.
	Leaderboards: the shared boards; a row opens that player's card. Everything shown comes from the server
	(ProgressionClient.GetPlayerStats, FindPlayer, GetLeaderboard).

	  Screen.Show(userId)      opens the screen on this player (World/PlayerClick, RobotInspect)
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local ScreenKit = require(script.Parent.Parent.Lib.ScreenKit)
local Settings = require(script.Parent.Parent.Lib.Settings)
local ScreenManager = require(script.Parent.ScreenManager)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local ControllerIcon = require(script.Parent.Parent.Components.ControllerIcon)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Boards = require(ReplicatedStorage.Config.Leaderboards).Boards
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local Components = require(ReplicatedStorage.Config.Components) :: any
local Controllers = require(ReplicatedStorage.Config.Controllers)
local Weld = require(ReplicatedStorage.Config.Weld)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Players" }

local ERRORS = {
	no_player = "No Roblox player has that username.",
	no_stats = "They haven't played IRONCLASH yet, so there are no stats.",
	bad_name = "Type a username: letters, numbers and _ only.",
	unavailable = "Stats of offline players can't be read right now.",
	rate_limited = "One moment, then try again.",
	busy = "Still searching...",
	network = "Couldn't reach the server.",
	not_loaded = "Still loading. Try again in a moment.",
}
local me = Players.LocalPlayer :: Player
local root: Frame
local pages: { [string]: Frame } = {}
local markTab: (any) -> ()
local card: ScrollingFrame
local message: Frame
local here: ScrollingFrame
local searchBox: TextBox
local boardRows: ScrollingFrame
local boardTitle: TextLabel
local boardNote: Frame
local markBoard: (any) -> ()
local current: number? = nil -- whose card is shown
local request = 0
local board = "Victories"
local boardRequest = 0
----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function headshot(parent: Instance, userId: number, size: number, props: { [string]: any }?): ImageLabel
	local image = Ui.make("ImageLabel", {
		BackgroundColor3 = P.Steel700, BorderSizePixel = 0, Size = UDim2.fromOffset(size, size),
		Image = if userId > 0 then string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", userId) else "",
	})
	for k, v in props or {} do
		(image :: any)[k] = v
	end
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = image })
	image.Parent = parent
	return image
end

local function percent(wins: number, losses: number): number?
	local played = wins + losses
	return if played > 0 then wins / played * 100 else nil
end

local function percentText(value: number?): string
	return if value then string.format("%.1f%%", value) else "-"
end

local function playTime(minutes: number): string
	if minutes < 60 then
		return math.floor(minutes) .. " min"
	end
	return string.format("%s h %d min", Ui.formatNumber(minutes // 60), minutes % 60)
end

local function ago(seconds: number): string
	if seconds < 120 then
		return "a moment ago"
	elseif seconds < 7200 then
		return math.floor(seconds / 60) .. " minutes ago"
	elseif seconds < 172800 then
		return math.floor(seconds / 3600) .. " hours ago"
	end
	return math.floor(seconds / 86400) .. " days ago"
end

-- Counts up to a number when a card opens.
local function count(label: TextLabel, target: number, format: (number) -> string)
	if Settings.Get("ReduceEffects") or target <= 0 then
		label.Text = format(target)
		return
	end
	task.spawn(function()
		local start = os.clock()
		while label.Parent do
			local a = math.min(1, (os.clock() - start) / 0.55)
			label.Text = format(target * (1 - (1 - a) ^ 3))
			if a >= 1 then
				return
			end
			task.wait()
		end
	end)
end

----------------------------------------------------------------------
-- One player's card
----------------------------------------------------------------------

-- A big number with its name; `share` 0..1 draws a bar under it. `icon` is a currency.
local function highlight(parent: Instance, order: number, name: string, value: number?, format: (number) -> string, color: Color3, detail: string, share: number?, icon: string?)
	local tile = Ui.panel({ BackgroundColor3 = P.Steel900, LayoutOrder = order, Parent = parent })
	local stroke = tile:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color, stroke.Transparency = color, 0.5
	ScreenKit.text({ Text = name, Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = color:Lerp(P.White, 0.25), Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -20, 0, 18), Parent = tile })
	local x = 12
	if icon then
		CurrencyIcon.new({ Size = 24, Position = UDim2.fromOffset(12, 30), Parent = tile }, icon)
		x = 42
	end
	local number = ScreenKit.text({ Text = "-", Font = Theme.Fonts.Display, TextSize = 24, Position = UDim2.fromOffset(x, 27), Size = UDim2.new(1, -x - 8, 0, 30), Parent = tile })
	if value then
		count(number, value, format)
	end
	CurrencyIcon.line({ TextSize = 13, TextColor3 = P.Steel400, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -8), Size = UDim2.new(1, -18, 0, 0), Parent = tile }, detail)
	if share then
		local bar = Ui.make("Frame", { BackgroundColor3 = P.WarningRed:Lerp(P.Steel800, 0.45), BorderSizePixel = 0, Position = UDim2.fromOffset(12, 60), Size = UDim2.new(1, -24, 0, 5), Parent = tile })
		Ui.corner(bar, 3)
		local fill = Ui.make("Frame", { BackgroundColor3 = P.SuccessGreen, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bar })
		Ui.corner(fill, 3)
		Ui.tween(fill, 0.25, { Size = UDim2.fromScale(share, 1) })
	end
end

-- Facts in two columns: { name, value, colour? }. A value with {Currency:n} in it is drawn with its picture.
local function section(order: number, title: string, color: Color3, rows: { { any } })
	local box = Ui.make("Frame", { BackgroundColor3 = P.Steel900, BorderSizePixel = 0, LayoutOrder = order, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), Parent = card })
	Ui.corner(box, 10)
	Ui.padding(box, 12)
	ScreenKit.text({ Text = title, Font = Theme.Fonts.Display, TextSize = 17, TextColor3 = color, Parent = box })
	local grid = ScreenKit.box({ Position = UDim2.fromOffset(0, 27), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = box })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.5, -14, 0, 26), CellPadding = UDim2.fromOffset(28, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	for i, row in rows do
		local line = ScreenKit.box({ LayoutOrder = i, Parent = grid })
		ScreenKit.text({ Text = row[1], TextSize = 15, TextColor3 = P.Steel400, Size = UDim2.new(0.5, 0, 1, 0), Parent = line })
		local place = { Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = row[3] or P.White, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.45, 0), Size = UDim2.fromScale(0.55, 1), Parent = line } :: { [string]: any }
		if string.find(row[2], "{", 1, true) then
			place.Position, place.AnchorPoint, place.Size = UDim2.fromScale(0.45, 0.5), Vector2.new(0, 0.5), UDim2.fromScale(0.55, 0)
			CurrencyIcon.line(place, row[2])
		else
			place.Text = row[2]
			ScreenKit.text(place)
		end
	end
end

-- The player's own titles, over the card: one press wears one, "No title" takes it off.
local function pickTitle()
	local shade: TextButton = Ui.make("TextButton", { Name = "Titles", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = root })
	local box = Ui.panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.8, 0, 0.94, 0), BackgroundColor3 = P.Steel900, BackgroundTransparency = 0, Active = true, ZIndex = 51, Parent = shade })
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(720, 560), Parent = box })
	ScreenKit.text({ Text = "Your title", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, Position = UDim2.fromOffset(18, 13), Size = UDim2.new(1, -80, 0, 28), ZIndex = 52, Parent = box })
	local function shut()
		shade:Destroy()
	end
	shade.Activated:Connect(shut)
	Ui.button({ Name = "Close", Text = "X", Font = Theme.Fonts.Display, TextSize = 18, Sound = "Cancel", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 6), Size = UDim2.fromOffset(44, 44), ZIndex = 53, Parent = box }, "Ghost").Activated:Connect(shut)
	local area = ScreenKit.scroll({ Position = UDim2.fromOffset(15, 58), Size = UDim2.new(1, -20, 1, -66), ZIndex = 52, Parent = box })
	local waiting = ScreenKit.empty(area, "Looking for your titles...")
	task.spawn(function()
		local getTitles = (ProgressionClient :: any).GetTitles
		local reply = if getTitles then getTitles() else { ok = false }
		if not area.Parent then
			return
		end
		waiting:Destroy()
		if not reply.ok then
			ScreenKit.empty(area, ERRORS[reply.err or ""] or "Your titles can't be read right now.")
			return
		end
		local owned = {}
		for _, title in reply.Value.Titles do
			local rarity = title.Rarity and Theme.GetRarity(title.Rarity)
			table.insert(owned, { Id = title.Id, Text = title.DisplayName, Color = if rarity then rarity.Color else nil, Order = if rarity then rarity.Order else 0 })
		end
		if #owned == 0 then
			ScreenKit.empty(area, "You don't have a title yet.")
			return
		end
		table.sort(owned, function(a, b)
			return if a.Order ~= b.Order then a.Order > b.Order else a.Text < b.Text
		end)
		local options: { ScreenKit.Option } = { { Id = "", Text = "No title" } }
		for _, title in owned do
			table.insert(options, { Id = title.Id, Text = title.Text, Color = title.Color })
		end
		Ui.make("UIGridLayout", { CellSize = UDim2.new(0.5, -5, 0, 52), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = area })
		local worn = reply.Value.Worn or ""
		local set: (any) -> ()
		set = ScreenKit.choices(area, options, function(id)
			local answer = ProgressionClient.EquipTitle(if id == "" then nil else id)
			if answer.ok then
				worn = id
				SoundKit.Play("Equip")
			else
				SoundKit.Play("Error")
			end
			set(worn)
		end)
		set(worn)
	end)
end

local function titleOf(userId: number): string?
	local player = Players:GetPlayerByUserId(userId)
	local title = player and player:GetAttribute("Title")
	return if type(title) == "string" and title ~= "" then title else nil
end

local function render(s: any)
	ScreenKit.clear(card)
	card.CanvasPosition = Vector2.zero
	local n = Ui.formatNumber

	-- Who it is, with their robot.
	local hero = ScreenKit.box({ LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 150), Parent = card })
	headshot(hero, s.UserId, 96, { Position = UDim2.fromOffset(4, 4) })
	ScreenKit.text({ Text = s.DisplayName or s.Name, Font = Theme.Fonts.Display, TextSize = 26, Position = UDim2.fromOffset(116, 4), Size = UDim2.new(1, -306, 0, 32), Parent = hero })
	local under = ScreenKit.text({ Text = "", TextColor3 = P.Steel400, TextSize = 15, Position = UDim2.fromOffset(116, 36), Size = UDim2.new(1, -306, 0, 20), Parent = hero })
	ScreenKit.text({ Text = if s.Online then "In this server" else "Last seen " .. ago(Ui.serverNow() - (s.UpdatedAt or 0)), Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = if s.Online then P.SuccessGreen else P.Steel400, Position = UDim2.fromOffset(116, 56), Size = UDim2.new(1, -306, 0, 20), Parent = hero })
	local controller = s.Controller and Controllers.List[s.Controller]
	if controller then
		ControllerIcon.new({ Size = UDim2.fromOffset(38, 27), Position = UDim2.fromOffset(115, 78), Parent = hero }, s.Controller)
		ScreenKit.text({ Text = string.format("%s +%d%%", controller.Name, controller.Buff * 100 + 0.5), Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = Theme.GetRarity(controller.Rarity).Color, Position = UDim2.fromOffset(160, 81), Size = UDim2.new(1, -350, 0, 20), Parent = hero })
	end
	local mine = s.UserId == me.UserId
	local titleButton: TextButton? = nil
	if mine then
		local button = Ui.button({ Name = "ChooseTitle", Text = "", TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(3, 106), Size = UDim2.new(1, -194, 0, 44), Parent = hero }, "Ghost")
		Ui.make("UISizeConstraint", { MaxSize = Vector2.new(420, 44), Parent = button })
		button.Activated:Connect(pickTitle)
		titleButton = button
	end
	local function showTitle()
		local title = titleOf(s.UserId)
		under.Text = "@" .. tostring(s.Name) .. (if title and not mine then "   " .. title else "")
		if titleButton then
			titleButton.Text = "Title: " .. (title or "none") .. "   (change)"
		end
	end
	showTitle()
	local player = Players:GetPlayerByUserId(s.UserId)
	if player then
		local connection = player:GetAttributeChangedSignal("Title"):Connect(showTitle)
		hero.Destroying:Once(function()
			connection:Disconnect()
		end)
	end
	if type(s.Robot) == "table" and next(s.Robot) then
		local picture = PartIcon.robot({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 2), Size = UDim2.fromOffset(170, 146), Parent = hero }, s.Robot, {})
		Ui.stroke(picture, P.Steel600, 1.5)
	end

	-- The four numbers people compare first.
	local fights = s.Pvp.Wins + s.Pvp.Losses + s.Pvp.Draws
	local pvpRate, pveRate = percent(s.Pvp.Wins, s.Pvp.Losses), percent(s.Pve.Wins, s.Pve.Losses)
	local tiles = ScreenKit.box({ LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 96), Parent = card })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.25, -8, 1, 0), CellPadding = UDim2.fromOffset(10, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tiles })
	highlight(tiles, 1, "Net worth", s.NetWorth, n, CurrencyIcon.Colors.Credits, "Everything except {Scrap}", nil, "Credits")
	highlight(tiles, 2, "Robot power", s.Power, n, P.NeonOrange, "Best ever " .. n(s.BestPower or 0))
	highlight(tiles, 3, "PvP wins", pvpRate, percentText, P.SuccessGreen, if fights > 0 then string.format("%s won, %s lost", n(s.Pvp.Wins), n(s.Pvp.Losses)) else "No fights yet", if pvpRate then pvpRate / 100 else nil)
	highlight(tiles, 4, "Best streak", s.BestStreak, n, P.Gold, "PvP wins in a row")

	section(3, "Money", CurrencyIcon.Colors.Credits, {
		{ "Scrap", string.format("{Scrap:%d}", s.Scrap) },
		{ "Credits", string.format("{Credits:%d}", s.Credits) },
		{ "Cores", string.format("{Cores:%d}", s.Cores) },
		{ "Parts are worth", string.format("{Credits:%d}", s.PartsWorth) },
	})
	section(4, "Fights", P.WarningRed, {
		{ "Fights won", n(s.Pvp.Wins + s.Pve.Wins) },
		{ "Win rate", percentText(percent(s.Pvp.Wins + s.Pve.Wins, s.Pvp.Losses + s.Pve.Losses)) },
		{ "PvP", string.format("%s won, %s lost, %s drawn", n(s.Pvp.Wins), n(s.Pvp.Losses), n(s.Pvp.Draws)) },
		{ "Campaign", string.format("%s won, %s lost", n(s.Pve.Wins), n(s.Pve.Losses)) },
		{ "Campaign level", n(s.PveCleared) },
		{ "Campaign win rate", percentText(pveRate) },
		{ "Bosses beaten", n(s.BossWins) },
		{ "Cups won", string.format("%s of %s", n(s.Cups), n(s.CupsPlayed)), if s.Cups > 0 then P.Gold else nil },
	})
	local best = s.BestPart and Components.Definitions[s.BestPart.DefinitionId]
	local style = s.Style and CombatConfig.Styles[s.Style]
	section(5, "Collection", P.EnergyPurple, {
		{ "Best part", if best then s.BestPart.Rarity .. " " .. best.DisplayName else "-", if best then Theme.GetRarity(s.BestPart.Rarity).Color else nil },
		{ "Parts owned", n(s.Parts) },
		{ "Different finds", n(s.Finds) },
		{ "Mythic or better", n(s.RareFinds) },
		{ "Mutations found", n(s.Mutations) },
		{ "Crafts", n(s.MachinesOpened) },
	})
	section(6, "Workshop", P.NeonOrange, {
		{ "Welds", n(s.Welds) },
		{ "Welding station", if Weld.Levels[s.StationLevel] then Weld.Levels[s.StationLevel].Name else "-" },
		{ "Fighting style", if style then style.DisplayName else "-" },
		{ "Time played", playTime(s.PlayMinutes or 0) },
		{ "First joined", if s.FirstJoin > 0 then os.date("%d %b %Y", s.FirstJoin) else "-" },
	})
end
local function say(text: string)
	ScreenKit.clear(card)
	ScreenKit.clear(message)
	ScreenKit.empty(message, text)
	message.Visible = true
end
local function show(fetch: () -> any)
	request += 1
	local mine = request
	say("Loading...")
	task.spawn(function()
		local reply = fetch()
		if mine ~= request then
			return -- something else was picked meanwhile
		end
		if reply.ok then
			message.Visible = false
			current = reply.Value.UserId
			render(reply.Value)
		else
			current = nil
			say(ERRORS[reply.err or ""] or "Something went wrong. Try again.")
		end
	end)
end

local function pick(userId: number)
	current = userId
	show(function()
		return ProgressionClient.GetPlayerStats(userId)
	end)
end

----------------------------------------------------------------------
-- Who is here, search
----------------------------------------------------------------------

local function renderHere()
	ScreenKit.clear(here)
	local list = Players:GetPlayers()
	table.sort(list, function(a, b)
		if a == me or b == me then
			return a == me
		end
		return a.DisplayName < b.DisplayName
	end)
	for i, player in list do
		local row = Ui.button({ Name = player.Name, Text = "", LayoutOrder = i, Size = UDim2.new(1, 0, 0, 54), Parent = here }, "Ghost")
		headshot(row, player.UserId, 40, { Position = UDim2.fromOffset(7, 7) })
		ScreenKit.text({ Text = player.DisplayName, Font = Theme.Fonts.Heading, TextSize = 16, Position = UDim2.fromOffset(56, if player == me then 8 else 16), Size = UDim2.new(1, -62, 0, 21), Parent = row })
		if player == me then
			ScreenKit.text({ Text = "You", TextSize = 14, TextColor3 = P.ElectricBlue, Position = UDim2.fromOffset(56, 29), Size = UDim2.new(1, -62, 0, 17), Parent = row })
		end
		row.Activated:Connect(function()
			pick(player.UserId)
		end)
	end
end
----------------------------------------------------------------------
-- Leaderboards
----------------------------------------------------------------------

local MEDALS = { P.Gold, Color3.fromRGB(206, 216, 228), Color3.fromRGB(214, 138, 82) }
local ORDER: { { Id: string, Name: string } } = {}
do
	local ids = {}
	for id in Boards do
		table.insert(ids, id)
	end
	-- What everyone asks first goes on top.
	local first = { Victories = 1, NetWorth = 2, Power = 3 }
	table.sort(ids, function(a, b)
		return (first[a] or Boards[a].Order + 10) < (first[b] or Boards[b].Order + 10)
	end)
	for _, id in ids do
		table.insert(ORDER, { Id = id, Name = Boards[id].DisplayName })
	end
end
if not Boards[board] then
	board = ORDER[1].Id
end

-- Boards that count money: the picture beside every number, and what the number is.
local MONEY: { [string]: { Id: string, Name: string } } = {
	NetWorth = { Id = "Credits", Name = "Highest ever, in {Credits}, without {Scrap}" },
	Season = { Id = "EventTokens", Name = "{EventTokens} earned this season" },
}

local function boardMessage(text: string, button: string?, onClick: (() -> ())?)
	ScreenKit.clear(boardRows)
	ScreenKit.empty(boardRows, text, button, onClick)
end

-- True while the server hasn't read this board yet.
local function renderBoard(value: any): boolean
	local money = MONEY[value.Id]
	local note = if money then money.Name else value.ValueName or ""
	if value.EndsAt then
		note ..= ", starts again in " .. Ui.formatDuration(value.EndsAt - Ui.serverNow())
	end
	if #value.Entries == 0 then
		CurrencyIcon.setLine(boardNote, note)
		if value.UpdatedAt == nil then
			return true
		end
		boardMessage("Nobody is on this board yet. Be the first!")
		return false
	end
	ScreenKit.clear(boardRows)
	for i, entry in value.Entries do
		local mine = entry.UserId == me.UserId
		if mine then
			note ..= ". You are #" .. entry.Rank
		end
		local medal = MEDALS[entry.Rank]
		local row = Ui.button({ Name = "Rank" .. entry.Rank, Text = "", LayoutOrder = i, Size = UDim2.new(1, 0, 0, if medal then 56 else 46), BackgroundTransparency = if mine or medal then 0 else 0.35, Parent = boardRows }, "Ghost")
		if medal or mine then
			local stroke = row:FindFirstChildOfClass("UIStroke") :: UIStroke
			stroke.Color = if mine then P.ElectricBlue else medal
		end
		ScreenKit.text({ Text = "#" .. entry.Rank, Font = Theme.Fonts.Display, TextSize = if medal then 21 else 16, TextColor3 = medal or P.Steel400, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0, 48, 1, 0), Parent = row })
		headshot(row, entry.UserId, if medal then 42 else 34, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 62, 0.5, 0) })
		ScreenKit.text({ Text = entry.Name .. (if mine then "  (you)" else ""), Font = Theme.Fonts.Heading, TextSize = 16, Position = UDim2.fromOffset(114, 0), Size = UDim2.new(0.62, -114, 1, 0), Parent = row })
		local number = { Font = Theme.Fonts.Display, TextSize = 17, TextColor3 = medal or P.White, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.new(0.38, -14, 0, 0), Parent = row } :: { [string]: any }
		if money then
			CurrencyIcon.line(number, string.format("{%s:%d}", money.Id, entry.Value))
		else
			number.Text, number.Size = if value.Id == "PlayTime" then playTime(entry.Value) else Ui.formatNumber(entry.Value), UDim2.new(0.38, -14, 1, 0)
			ScreenKit.text(number)
		end
		row.Activated:Connect(function()
			Screen.Tab("Stats")
			pick(entry.UserId)
		end)
	end
	CurrencyIcon.setLine(boardNote, note)
	return false
end

local function loadBoard(id: string)
	board = id
	boardRequest += 1
	local mine = boardRequest
	markBoard(id)
	boardTitle.Text = Boards[id].DisplayName
	CurrencyIcon.setLine(boardNote, "")
	boardMessage("Reading the board...")
	task.spawn(function()
		-- A board this server hasn't read yet comes within seconds: ask again until it does.
		for try = 1, 12 do
			local reply = ProgressionClient.GetLeaderboard(id)
			if mine ~= boardRequest then
				return
			end
			if reply.ok and not renderBoard(reply.Value) then
				return
			elseif not reply.ok or try >= 4 then
				boardMessage("The leaderboards can't be reached right now.", "Try again", function()
					loadBoard(id)
				end)
			end
			task.wait(4)
			if mine ~= boardRequest or not ScreenManager.IsOpen("Players") then
				return
			end
		end
	end)
end

----------------------------------------------------------------------

function Screen.Tab(name: string)
	for key, page in pages do
		page.Visible = key == name
	end
	markTab(name)
	if name == "Leaderboards" then
		loadBoard(board)
	end
end

function Screen.Build(container: Frame)
	root = container
	local tabs = ScreenKit.box({ Name = "Tabs", Position = UDim2.fromOffset(2, 0), Size = UDim2.new(0, 360, 0, 46), Parent = container })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.5, -8, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabs })
	markTab = ScreenKit.choices(tabs, { { Id = "Stats", Text = "Players" }, { Id = "Leaderboards", Text = "Leaderboards" } }, Screen.Tab)
	for _, name in { "Stats", "Leaderboards" } do
		pages[name] = ScreenKit.box({ Name = name, Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56), Visible = false, Parent = container })
	end

	-- Search, always there.
	local find = Ui.button({ Name = "Search", Text = "Search", Sound = "", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 0), Size = UDim2.fromOffset(110, 46), Parent = container }, "Primary")
	local field = Ui.make("Frame", { BackgroundColor3 = P.Steel900, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -121, 0, 0), Size = UDim2.new(1, -500, 0, 46), Parent = container })
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(380, 46), Parent = field })
	Ui.corner(field, 8)
	local edge = Ui.stroke(field, P.Steel600, 1.5)
	searchBox = Ui.make("TextBox", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -22, 1, 0), Text = "", PlaceholderText = "Any player's username", PlaceholderColor3 = P.Steel400, ClearTextOnFocus = false, Font = Theme.Fonts.Body, TextSize = 16, TextColor3 = P.White, TextXAlignment = Enum.TextXAlignment.Left, Parent = field })
	searchBox.Focused:Connect(function()
		Ui.tween(edge, 0.15, { Color = P.ElectricBlue })
	end)
	local function search()
		local name = searchBox.Text
		if string.match(name, "%S") then
			SoundKit.Play("Click")
			Screen.Tab("Stats")
			show(function()
				return ProgressionClient.FindPlayer(string.sub(name, 1, 40))
			end)
		end
	end
	searchBox.FocusLost:Connect(function(enter)
		Ui.tween(edge, 0.15, { Color = P.Steel600 })
		if enter then
			search()
		end
	end)
	find.Activated:Connect(search)

	-- Players page.
	local stats = pages.Stats
	ScreenKit.text({ Text = "In this server", Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = P.Steel400, Position = UDim2.fromOffset(4, 0), Size = UDim2.fromOffset(220, 22), Parent = stats })
	here = ScreenKit.scroll({ Position = UDim2.fromOffset(0, 24), Size = UDim2.new(0, 240, 1, -24), Parent = stats }, 7)
	card = ScreenKit.scroll({ Position = UDim2.fromOffset(250, 0), Size = UDim2.new(1, -250, 1, 0), Parent = stats }, 10)
	message = ScreenKit.box({ Position = UDim2.fromOffset(250, 0), Size = UDim2.new(1, -250, 1, 0), Visible = false, Parent = stats })

	-- Leaderboards page.
	local boards = pages.Leaderboards
	local boardList = ScreenKit.scroll({ Size = UDim2.new(0, 240, 1, 0), Parent = boards })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1, 0, 0, 44), CellPadding = UDim2.fromOffset(0, 7), SortOrder = Enum.SortOrder.LayoutOrder, Parent = boardList })
	local options: { ScreenKit.Option } = {}
	for _, b in ORDER do
		table.insert(options, { Id = b.Id, Text = b.Name })
	end
	markBoard = ScreenKit.choices(boardList, options, loadBoard)
	boardTitle = ScreenKit.text({ Text = "", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, TextColor3 = P.Gold, Position = UDim2.fromOffset(254, 0), Size = UDim2.new(0.5, -254, 0, 30), Parent = boards })
	boardNote = CurrencyIcon.line({ TextSize = 15, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 6), Size = UDim2.new(0.5, -12, 0, 0), Parent = boards }, "")
	boardRows = ScreenKit.scroll({ Position = UDim2.fromOffset(250, 34), Size = UDim2.new(1, -250, 1, -34), Parent = boards }, 7)

	Players.PlayerAdded:Connect(renderHere)
	Players.PlayerRemoving:Connect(function()
		task.defer(renderHere)
	end)
	Screen.Tab("Stats")
end

function Screen.OnOpen()
	renderHere()
	if pages.Leaderboards.Visible then
		loadBoard(board)
	else
		pick(current or me.UserId)
	end
end

function Screen.Show(userId: number)
	current = userId
	if ScreenManager.IsOpen("Players") then
		Screen.Tab("Stats")
		pick(userId)
		return
	end
	if pages.Stats then
		Screen.Tab("Stats")
	end
	ScreenManager.Open("Players")
end

return Screen