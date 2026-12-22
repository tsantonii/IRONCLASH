--!strict
--[[
	Players screen: anyone's stats, and the leaderboards
	Owner: Person 3 (World, UI and Events)

	Stats: who is in this server on the left, one player's public card on the right, and a search box that finds
	any Roblox player by username whether they are here, in another server or offline. Leaderboards: the shared
	boards; a row opens that player's card. Everything shown comes from the server
	(ProgressionClient.GetPlayerStats, FindPlayer, GetLeaderboard).

	  Screen.Show(userId)      opens the screen on this player (World/PlayerClick, RobotInspect)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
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
	no_player = "No Roblox player has that username",
	no_stats = "They haven't played IRONCLASH yet, so there are no stats",
	bad_name = "Type a username: letters, numbers and _ only",
	unavailable = "Stats of offline players can't be read right now",
	rate_limited = "One moment, then try again",
	busy = "Still searching...",
	network = "Couldn't reach the server",
	not_loaded = "Still loading, try again",
}

local me = Players.LocalPlayer :: Player
local pages: { [string]: Frame } = {}
local tabs: { [string]: TextButton } = {}
local card: ScrollingFrame
local message: TextLabel
local here: ScrollingFrame
local searchBox: TextBox
local boardList: ScrollingFrame
local boardRows: ScrollingFrame
local boardTitle: TextLabel
local boardNote: TextLabel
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

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function scroller(parent: Instance, position: UDim2, size: UDim2): ScrollingFrame
	return Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = position, Size = size, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, ScrollBarImageColor3 = P.Steel600, Parent = parent })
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
	local tile = Ui.make("Frame", { BackgroundColor3 = P.Steel900, BorderSizePixel = 0, LayoutOrder = order, Parent = parent })
	Ui.corner(tile, 10)
	Ui.stroke(tile, color, 1.5, 0.55)
	Ui.gradient(tile, { color:Lerp(P.Steel900, 0.78), P.Steel900 }, false, 90)
	tile.BackgroundColor3 = Color3.new(1, 1, 1)
	Ui.label({ Text = string.upper(name), Font = Theme.Fonts.Heading, TextSize = 12, TextColor3 = color:Lerp(P.White, 0.25), Position = UDim2.fromOffset(12, 9), Size = UDim2.new(1, -20, 0, 14), AutomaticSize = Enum.AutomaticSize.None, Parent = tile })
	local x = 12
	if icon then
		CurrencyIcon.new({ Size = 22, Position = UDim2.fromOffset(12, 30), Parent = tile }, icon)
		x = 40
	end
	local number = Ui.label({ Text = "-", Font = Theme.Fonts.Display, TextSize = 23, TextWrapped = false, Position = UDim2.fromOffset(x, 27), Size = UDim2.new(1, -x - 8, 0, 28), AutomaticSize = Enum.AutomaticSize.None, Parent = tile })
	if value then
		count(number, value, format)
	end
	Ui.label({ Text = detail, TextSize = 12, TextColor3 = P.Steel400, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.new(0, 12, 1, -22), Size = UDim2.new(1, -20, 0, 14), AutomaticSize = Enum.AutomaticSize.None, Parent = tile })
	if share then
		local bar = Ui.make("Frame", { BackgroundColor3 = P.WarningRed:Lerp(P.Steel800, 0.45), BorderSizePixel = 0, Position = UDim2.fromOffset(12, 58), Size = UDim2.new(1, -24, 0, 5), Parent = tile })
		Ui.corner(bar, 3)
		local fill = Ui.make("Frame", { BackgroundColor3 = P.SuccessGreen, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bar })
		Ui.corner(fill, 3)
		Ui.tween(fill, 0.6, { Size = UDim2.fromScale(share, 1) }, Enum.EasingStyle.Quint)
	end
end

local function section(order: number, title: string, color: Color3, rows: { { any } })
	local box = Ui.make("Frame", { BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.25, BorderSizePixel = 0, LayoutOrder = order, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), Parent = card })
	Ui.corner(box, 10)
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), Parent = box })
	Ui.label({ Text = title, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small, TextColor3 = color, Parent = box })
	local grid = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = box })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.5, -14, 0, 24), CellPadding = UDim2.fromOffset(28, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	for i, row in rows do
		local line = Ui.make("Frame", { BackgroundTransparency = 1, LayoutOrder = i, Parent = grid })
		Ui.label({ Text = row[1], TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, TextWrapped = false, Position = UDim2.fromOffset(0, 4), Size = UDim2.new(0.6, 0, 0, 16), AutomaticSize = Enum.AutomaticSize.None, Parent = line })
		Ui.label({ Text = tostring(row[2]), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextColor3 = row[3] or P.White, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.4, 0, 0, 4), Size = UDim2.new(0.6, 0, 0, 16), AutomaticSize = Enum.AutomaticSize.None, Parent = line })
	end
end

local function render(s: any)
	clear(card)
	card.CanvasPosition = Vector2.zero
	local n = Ui.formatNumber

	-- Who it is, with their robot.
	local hero = Ui.make("Frame", { BackgroundTransparency = 1, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 150), Parent = card })
	local ring = Ui.make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromOffset(4, 22), Size = UDim2.fromOffset(98, 98), Parent = hero })
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = ring })
	Ui.gradient(ring, { P.ElectricBlue, P.EnergyPurple, P.NeonOrange }, true)
	headshot(ring, s.UserId, 90, { Position = UDim2.fromOffset(4, 4) })
	Ui.label({ Text = s.DisplayName or s.Name, Font = Theme.Fonts.Display, TextSize = 26, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(118, 26), Size = UDim2.new(1, -300, 0, 30), AutomaticSize = Enum.AutomaticSize.None, Parent = hero })
	local player = Players:GetPlayerByUserId(s.UserId)
	local title = player and player:GetAttribute("Title")
	Ui.label({ Text = "@" .. tostring(s.Name) .. (if type(title) == "string" then "  ·  " .. title else ""), TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, TextWrapped = false, Position = UDim2.fromOffset(118, 58), Size = UDim2.new(1, -300, 0, 16), AutomaticSize = Enum.AutomaticSize.None, Parent = hero })
	local dot = Ui.make("Frame", { BackgroundColor3 = if s.Online then P.SuccessGreen else P.Steel400, BorderSizePixel = 0, Position = UDim2.fromOffset(119, 84), Size = UDim2.fromOffset(9, 9), Parent = hero })
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = dot })
	Ui.label({ Text = if s.Online then "In this server" else "Last seen " .. ago(Ui.serverNow() - (s.UpdatedAt or 0)), TextSize = Theme.TextSize.Small, TextColor3 = if s.Online then P.SuccessGreen else P.Steel400, Position = UDim2.fromOffset(134, 80), Size = UDim2.new(1, -310, 0, 0), Parent = hero })
	local controller = s.Controller and Controllers.List[s.Controller]
	if controller then
		ControllerIcon.new({ Size = UDim2.fromOffset(38, 27), Position = UDim2.fromOffset(117, 104), Parent = hero }, s.Controller)
		Ui.label({ Text = string.format("%s +%d%%", controller.Name, controller.Buff * 100 + 0.5), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextColor3 = Theme.GetRarity(controller.Rarity).Color, Position = UDim2.fromOffset(162, 109), Size = UDim2.new(1, -340, 0, 0), Parent = hero })
	end
	if type(s.Robot) == "table" and next(s.Robot) then
		local picture = PartIcon.robot({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 2), Size = UDim2.fromOffset(170, 146), Parent = hero }, s.Robot, {})
		Ui.stroke(picture, P.Steel600, 1.5)
	end

	-- The four numbers people compare first.
	local fights = s.Pvp.Wins + s.Pvp.Losses + s.Pvp.Draws
	local pvpRate, pveRate = percent(s.Pvp.Wins, s.Pvp.Losses), percent(s.Pve.Wins, s.Pve.Losses)
	local tiles = Ui.make("Frame", { BackgroundTransparency = 1, LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 90), Parent = card })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.25, -8, 1, 0), CellPadding = UDim2.fromOffset(10, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tiles })
	highlight(tiles, 1, "Win rate", pvpRate, percentText, P.SuccessGreen, if fights > 0 then string.format("%s W  ·  %s L vs players", n(s.Pvp.Wins), n(s.Pvp.Losses)) else "No player fights yet", if pvpRate then pvpRate / 100 else nil)
	highlight(tiles, 2, "Net worth", s.NetWorth, n, CurrencyIcon.Colors.Credits, "All they own, in Credits", nil, "Credits")
	highlight(tiles, 3, "Robot power", s.Power, n, P.NeonOrange, "Best ever " .. n(s.BestPower or 0))
	highlight(tiles, 4, "Rating", s.Rating, n, P.Gold, if s.Rating then tostring(s.Division) .. "  ·  best " .. n(s.PeakRating) else "Not ranked yet")

	section(3, "FIGHTS", P.WarningRed, {
		{ "Total wins", n(s.Pvp.Wins + s.Pve.Wins) },
		{ "Total win rate", percentText(percent(s.Pvp.Wins + s.Pve.Wins, s.Pvp.Losses + s.Pve.Losses)), P.SuccessGreen },
		{ "Player fights", string.format("%s W / %s L / %s D", n(s.Pvp.Wins), n(s.Pvp.Losses), n(s.Pvp.Draws)) },
		{ "Challenge fights", string.format("%s W / %s L", n(s.Pve.Wins), n(s.Pve.Losses)) },
		{ "Challenge win rate", percentText(pveRate) },
		{ "Challenge level reached", n(s.PveCleared) },
		{ "Bosses beaten", n(s.BossWins) },
		{ "Best win streak", n(s.BestStreak) },
		{ "Championships won", n(s.Cups), if s.Cups > 0 then P.Gold else nil },
		{ "Tournaments played", n(s.CupsPlayed) },
	})
	local best = s.BestPart and Components.Definitions[s.BestPart.DefinitionId]
	section(4, "WEALTH", CurrencyIcon.Colors.Credits, {
		{ "Scrap", n(s.Scrap), CurrencyIcon.Colors.Scrap },
		{ "Credits", n(s.Credits), CurrencyIcon.Colors.Credits },
		{ "Cores", n(s.Cores), CurrencyIcon.Colors.Cores },
		{ "Parts are worth", n(s.PartsWorth) },
	})
	local style = s.Style and CombatConfig.Styles[s.Style]
	section(5, "COLLECTION AND WORKSHOP", P.EnergyPurple, {
		{ "Parts owned", n(s.Parts) },
		{ "Best part", if best then s.BestPart.Rarity .. " " .. best.DisplayName else "-", if best then Theme.GetRarity(s.BestPart.Rarity).Color else nil },
		{ "Collection entries", n(s.Finds) },
		{ "Mythic or better finds", n(s.RareFinds) },
		{ "Mutations found", n(s.Mutations) },
		{ "Capsules opened", n(s.MachinesOpened) },
		{ "Welds", n(s.Welds) },
		{ "Station", if Weld.Levels[s.StationLevel] then string.format("%s (level %d)", Weld.Levels[s.StationLevel].Name, s.StationLevel) else "-" },
		{ "Fighting style", if style then style.DisplayName else "-" },
		{ "Time played", playTime(s.PlayMinutes or 0) },
		{ "First joined", if s.FirstJoin > 0 then os.date("%d %b %Y", s.FirstJoin) else "-" },
	})
end

local function say(text: string)
	clear(card)
	message.Text = text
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
			say(ERRORS[reply.err or ""] or "Something went wrong, try again")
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
	clear(here)
	local list = Players:GetPlayers()
	table.sort(list, function(a, b)
		if a == me or b == me then
			return a == me
		end
		return a.DisplayName < b.DisplayName
	end)
	for i, player in list do
		local row = Ui.button({ Text = "", LayoutOrder = i, Size = UDim2.new(1, -8, 0, 46), Parent = here }, "Ghost")
		headshot(row, player.UserId, 34, { Position = UDim2.fromOffset(6, 6) })
		Ui.label({ Text = player.DisplayName, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(48, if player == me then 7 else 15), Size = UDim2.new(1, -54, 0, 16), AutomaticSize = Enum.AutomaticSize.None, Parent = row })
		if player == me then
			Ui.label({ Text = "You", TextSize = 12, TextColor3 = P.ElectricBlue, Position = UDim2.fromOffset(48, 24), Size = UDim2.new(1, -54, 0, 14), AutomaticSize = Enum.AutomaticSize.None, Parent = row })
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
local ORDER: { { Id: string, Name: string } } = { { Id = "Global", Name = "Ranked Rating" } }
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
local boardButtons: { [string]: TextButton } = {}

local function boardValue(id: string, entry: any): string
	if id == "PlayTime" then
		return playTime(entry.Value)
	elseif id == "Global" and entry.Division then
		return Ui.formatNumber(entry.Value) .. "  ·  " .. tostring(entry.Division)
	end
	return Ui.formatNumber(entry.Value)
end

local function renderBoard(value: any)
	clear(boardRows)
	boardTitle.Text = value.DisplayName
	local note = value.ValueName or ""
	if value.EndsAt then
		note ..= "  ·  starts again in " .. Ui.formatDuration(value.EndsAt - Ui.serverNow())
	end
	local waiting = value.Id ~= "Global" and value.UpdatedAt == nil and #value.Entries == 0
	local own = nil
	for i, entry in value.Entries do
		local mine = entry.UserId == me.UserId
		if mine then
			own = entry.Rank
		end
		local medal = MEDALS[entry.Rank]
		local row = Ui.button({ Text = "", LayoutOrder = i, Size = UDim2.new(1, -10, 0, if medal then 52 else 42), BackgroundTransparency = if mine or medal then 0 else 0.35, Parent = boardRows }, "Ghost")
		if medal or mine then
			local stroke = row:FindFirstChildOfClass("UIStroke") :: UIStroke
			stroke.Color = if mine then P.ElectricBlue else medal
		end
		Ui.label({ Text = "#" .. entry.Rank, Font = Theme.Fonts.Display, TextSize = if medal then 20 else 15, TextColor3 = medal or P.Steel400, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(46, 0), Parent = row })
		local size = if medal then 38 else 30
		headshot(row, entry.UserId, size, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 60, 0.5, 0) })
		Ui.label({ Text = entry.Name .. (if mine then "  (you)" else ""), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small + 1, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 108, 0.5, 0), Size = UDim2.new(0.62, -108, 0, 0), Parent = row })
		Ui.label({ Text = boardValue(value.Id, entry), Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small + 1, TextColor3 = medal or P.White, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.new(0.38, -14, 0, 0), Parent = row })
		row.Activated:Connect(function()
			Screen.Tab("Stats")
			pick(entry.UserId)
		end)
	end
	if #value.Entries == 0 then
		Ui.label({ Text = if waiting then "Reading the board..." else "Nobody is on this board yet. Be the first!", TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -10, 0, 60), Parent = boardRows })
	end
	boardNote.Text = note .. (if own then "  ·  you are #" .. own else "")
	return waiting
end

local function loadBoard(id: string)
	board = id
	boardRequest += 1
	local mine = boardRequest
	for key, button in boardButtons do
		(button:FindFirstChildOfClass("UIStroke") :: UIStroke).Color = if key == id then P.Gold else P.Steel600
		button.TextColor3 = if key == id then P.Gold else P.White
	end
	clear(boardRows)
	boardNote.Text = ""
	task.spawn(function()
		-- A board this server hasn't read yet comes within seconds: ask again until it does.
		for _ = 1, 12 do
			local reply = ProgressionClient.GetLeaderboard(id)
			if mine ~= boardRequest then
				return
			end
			if reply.ok and not renderBoard(reply.Value) then
				return
			elseif not reply.ok then
				boardNote.Text = ERRORS[reply.err or ""] or "Couldn't load this board"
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
		local tab = tabs[key]
		tab.TextColor3 = if key == name then P.Gold else P.Steel400
		;(tab:FindFirstChildOfClass("UIStroke") :: UIStroke).Color = if key == name then P.Gold else P.Steel600
	end
	if name == "Leaderboards" then
		loadBoard(board)
	end
end

function Screen.Build(container: Frame)
	for i, name in { "Stats", "Leaderboards" } do
		local tab = Ui.button({ Text = if name == "Stats" then "📊 Stats" else "🏆 Leaderboards", Sound = "Tab", Position = UDim2.fromOffset((i - 1) * 172, 0), Size = UDim2.fromOffset(164, 38), Parent = container }, "Ghost")
		tabs[name] = tab
		tab.Activated:Connect(function()
			Screen.Tab(name)
		end)
		pages[name] = Ui.make("Frame", { Name = name, BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -50), Visible = false, Parent = container })
	end

	-- Search, always there.
	local find = Ui.button({ Text = "Search", Sound = "", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 0), Size = UDim2.fromOffset(92, 38), Parent = container }, "Primary")
	local field = Ui.make("Frame", { BackgroundColor3 = P.Steel900, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -102, 0, 0), Size = UDim2.new(1, -454, 0, 38), Parent = container })
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(330, 38), Parent = field })
	Ui.corner(field, 8)
	local edge = Ui.stroke(field, P.Steel600, 1.5)
	searchBox = Ui.make("TextBox", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -20, 1, 0), Text = "", PlaceholderText = "Any player's username", PlaceholderColor3 = P.Steel400, ClearTextOnFocus = false, Font = Theme.Fonts.Body, TextSize = Theme.TextSize.Small + 1, TextColor3 = P.White, TextXAlignment = Enum.TextXAlignment.Left, Parent = field })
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

	-- Stats page.
	local stats = pages.Stats
	Ui.label({ Text = "IN THIS SERVER", Font = Theme.Fonts.Display, TextSize = 12, TextColor3 = P.Steel400, Position = UDim2.fromOffset(4, 2), Size = UDim2.fromOffset(190, 0), Parent = stats })
	here = scroller(stats, UDim2.fromOffset(0, 22), UDim2.new(0, 206, 1, -22))
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 3), Parent = here })
	Ui.list(here, Enum.FillDirection.Vertical, 6)
	card = scroller(stats, UDim2.fromOffset(222, 0), UDim2.new(1, -222, 1, 0))
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 4), Parent = card })
	Ui.list(card, Enum.FillDirection.Vertical, 10)
	message = Ui.label({ Text = "", TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 222, 0.4, 0), Size = UDim2.new(1, -222, 0, 0), Visible = false, Parent = stats })

	-- Leaderboards page.
	local boards = pages.Leaderboards
	boardList = scroller(boards, UDim2.fromOffset(0, 0), UDim2.new(0, 206, 1, 0))
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3), Parent = boardList })
	Ui.list(boardList, Enum.FillDirection.Vertical, 6)
	for i, b in ORDER do
		local button = Ui.button({ Text = b.Name, Sound = "Tab", TextSize = Theme.TextSize.Small + 1, LayoutOrder = i, Size = UDim2.new(1, -10, 0, 38), Parent = boardList }, "Ghost")
		boardButtons[b.Id] = button
		button.Activated:Connect(function()
			loadBoard(b.Id)
		end)
	end
	boardTitle = Ui.label({ Text = "", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, TextColor3 = P.Gold, Position = UDim2.fromOffset(226, 0), Size = UDim2.new(1, -230, 0, 0), Parent = boards })
	boardNote = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, Position = UDim2.fromOffset(226, 28), Size = UDim2.new(1, -230, 0, 0), Parent = boards })
	boardRows = scroller(boards, UDim2.fromOffset(222, 54), UDim2.new(1, -222, 1, -54))
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3), Parent = boardRows })
	Ui.list(boardRows, Enum.FillDirection.Vertical, 6)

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
