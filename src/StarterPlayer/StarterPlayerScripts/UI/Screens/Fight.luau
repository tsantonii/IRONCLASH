--!strict
--[[
	Fight screen
	Owner: Person 3 (World, UI and Events)

	The menu for starting fights. Everything goes through Person 2's client API,
	ReplicatedStorage.Shared.Combat.CombatNet: the server decides matches, results
	and progress, and Person 2's CombatClient plays the battle when it starts.

	Tabs:
	  Campaign  the 60-level PvE ladder, a tier at a time (locked until the level before is beaten)
	  PvP       casual and ranked queues, rating and record, challenges to players here
	  Watch     live public fights on this server
	  Setup     the active robot's name, fighting style (abilities come from its parts)

	Combat isn't required at build time: if its modules aren't in the place yet,
	the screen says fights aren't available instead of erroring.

	PvE rewards are declared by combat but paid by Person 4's economy, which
	doesn't exist yet, so this screen doesn't show reward amounts.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local PartAbility = require(script.Parent.Parent.Components.PartAbility)
local BossDrops = require(ReplicatedStorage.Config.BossDrops) :: any
local Characters = require(ReplicatedStorage.Shared.Combat.Characters) :: any

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Fight" }

local Net: any = nil
local Config: any = nil
local Opponents: any = nil

local manager: any = nil
local tabsRow: Frame
local page: ScrollingFrame
local statusLabel: TextLabel
local robotCard: Frame

local TABS = { "Campaign", "PvP", "Watch", "Setup" }
local currentTab = "Campaign"
local profile: any = nil
local queue: { Mode: string, Since: number }? = nil
local challenge: { Id: string, Name: string }? = nil
local spectating = false
local bestOf = 1
local tierShown: string? = nil -- nil: the one with the next fight
local busy = false
local queueTimer: TextLabel? = nil

local ERRORS: { [string]: string } = {
	Busy = "You're already in a fight.",
	NotLoaded = "Still loading your robot. Try again in a moment.",
	LevelLocked = "Beat the level before this one first.",
	InvalidLevel = "That level doesn't exist.",
	AlreadyQueued = "You're already searching for a match.",
	InvalidMode = "That match type isn't available.",
	InvalidTarget = "That player isn't here any more.",
	TargetBusy = "That player is busy right now.",
	AlreadyChallenging = "You've already challenged someone. Wait for their answer.",
	InvalidChallenge = "That challenge has expired.",
	InvalidBattle = "That fight has already ended.",
	Private = "That fight is private.",
	Full = "That fight has too many spectators.",
	InvalidName = "Names need 1 to 20 characters.",
	FilterFailed = "That name couldn't be checked. Try another.",
	NameCooldown = "You can rename once a minute.",
	InvalidStyle = "That style isn't available.",
	StyleLocked = "Roll for that style in Craft first.",
	InvalidRobot = "That robot doesn't exist.",
	unavailable = "Fights aren't available right now.",
	server_error = "Something went wrong. Try again.",
}

local function errorText(err: string?): string
	local e = err or "failed"
	if string.sub(e, 1, 11) == "Incomplete:" then
		return "Your robot needs all five parts. Equip them in Robots first."
	end
	-- Combat prefixes some codes with the fighter side ("A:", "B:").
	local stripped = string.match(e, "^[AB]:(.+)$")
	if stripped then
		e = stripped
		if string.sub(e, 1, 11) == "Incomplete:" then
			return "A robot in this match isn't complete."
		end
	end
	return ERRORS[e] or ("Couldn't do that (" .. e .. ").")
end

local function setStatus(text: string, color: Color3?)
	statusLabel.Text = text
	statusLabel.TextColor3 = color or P.Steel400
end

local function loadCombat(): boolean
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local combat = shared and shared:FindFirstChild("Combat")
	local netModule = combat and combat:FindFirstChild("CombatNet")
	local configFolder = ReplicatedStorage:FindFirstChild("Config")
	local cc = configFolder and configFolder:FindFirstChild("CombatConfig")
	local co = configFolder and configFolder:FindFirstChild("CombatOpponents")
	if not (netModule and cc and co) then
		return false
	end
	Net = require(netModule :: ModuleScript) :: any
	Config = require(cc :: ModuleScript) :: any
	Opponents = require(co :: ModuleScript) :: any
	return true
end

----------------------------------------------------------------------
-- Profile helpers
----------------------------------------------------------------------

local function activeRobot(): any?
	if not profile or not profile.Robots then
		return nil
	end
	local i = profile.ActiveIndex
	return profile.Robots[tostring(i)] or profile.Robots[i]
end

local function cleared(): number
	return if profile and profile.Pve then profile.Pve.Cleared or 0 else 0
end

local function division(rating: number): string
	local name = "Bronze"
	for _, d in Config.Pvp.Divisions do
		if rating >= d[2] then
			name = d[1]
		end
	end
	return name
end

local DIVISION_COLORS: { [string]: Color3 } = {
	Bronze = Color3.fromRGB(205, 127, 70),
	Silver = Color3.fromRGB(200, 210, 225),
	Gold = Color3.fromRGB(255, 200, 40),
	Platinum = Color3.fromRGB(120, 230, 220),
	Diamond = Color3.fromRGB(110, 170, 255),
	Champion = Color3.fromRGB(255, 80, 90),
}

----------------------------------------------------------------------
-- Building blocks
----------------------------------------------------------------------

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function heading(text: string, order: number, color: Color3?, parent: Instance?)
	return Ui.label({
		Text = text,
		Font = Theme.Fonts.Display,
		TextSize = Theme.TextSize.Heading,
		TextColor3 = color or P.Steel400,
		LayoutOrder = order,
		Parent = parent or page,
	})
end

local function note(text: string, order: number, parent: Instance?)
	return Ui.label({ Text = text, TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = order, Parent = parent or page })
end

local function card(order: number, accent: Color3?, parent: Instance?): Frame
	local f = Ui.panel({
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = P.Steel900,
		LayoutOrder = order,
		Parent = parent or page,
	})
	if accent then
		local s = f:FindFirstChildOfClass("UIStroke") :: UIStroke
		s.Color = accent
		s.Transparency = 0.1
	end
	Ui.padding(f, 12)
	Ui.list(f, Enum.FillDirection.Vertical, 6)
	return f
end

local function row(parent: Instance, order: number): Frame
	local f = Ui.make("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = order,
		Parent = parent,
	})
	Ui.list(f, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	return f
end

-- Runs a server request once at a time, with a status line while it's in flight.
local function request(working: string, fn: () -> (any, string?), onOk: (any) -> ())
	if busy then
		return
	end
	busy = true
	setStatus(working, P.White)
	task.spawn(function()
		local value, err = fn()
		busy = false
		if err ~= nil then
			setStatus(errorText(err), P.WarningRed)
		else
			setStatus("")
			onOk(value)
		end
	end)
end

----------------------------------------------------------------------
-- Robot summary (always visible)
----------------------------------------------------------------------

local function renderRobotCard()
	clear(robotCard)
	local robot = activeRobot()
	if not robot then
		Ui.label({ Text = "Loading your robot...", TextColor3 = P.Steel400, LayoutOrder = 1, Parent = robotCard })
		return
	end
	local style = Config.Styles[robot.Style]
	local abilities = {}
	for _, ability in PartAbility.ofRobot(GameData.GetActiveVisual()) do -- its parts bring them
		table.insert(abilities, ability.Name)
	end
	local power = profile.ActivePower
	local picture = PartIcon.robot({ Name = "Picture", Size = UDim2.fromOffset(72, 72), Parent = robotCard }, GameData.GetActiveVisual(), { Angle = 0.4, Turn = false })
	picture.LayoutOrder = 0
	local left = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -262, 1, 0), LayoutOrder = 1, Parent = robotCard })
	Ui.list(left, Enum.FillDirection.Vertical, 2)
	Ui.label({ Text = robot.Name, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, LayoutOrder = 1, Parent = left })
	Ui.label({
		Text = string.format(
			"%s  ·  %s",
			if style then style.DisplayName else tostring(robot.Style),
			if #abilities > 0 then table.concat(abilities, ", ") else "No abilities"
		),
		TextColor3 = P.Steel400,
		LayoutOrder = 2,
		Parent = left,
	})
	Ui.label({
		Text = if power then "Power " .. Ui.formatNumber(math.floor(power)) else "⚠ Missing parts: this robot can't fight yet",
		Font = Theme.Fonts.Heading,
		TextColor3 = if power then P.NeonOrange else P.WarningRed,
		LayoutOrder = 3,
		Parent = left,
	})
	local parts = Ui.button({ Text = "Change parts", Size = UDim2.fromOffset(160, 40), LayoutOrder = 2, Parent = robotCard }, "Ghost")
	parts.Activated:Connect(function()
		manager.Open("Robots")
	end)
end

----------------------------------------------------------------------
-- Campaign
----------------------------------------------------------------------

-- One opponent: what it looks like (it moves), who it is, what it says and the button to fight it.
local function opponentCard(grid: Instance, opp: any, tier: any, done: number)
	local level = opp.Level
	local locked, isNext = level > done + 1, level == done + 1
	local character = Characters.Get(opp.Character)
	local c = Ui.panel({ BackgroundColor3 = if locked then P.Steel900 else P.Steel800, LayoutOrder = level, Parent = grid })
	local stroke = c:FindFirstChildOfClass("UIStroke") :: UIStroke
	if isNext then
		stroke.Color = P.NeonOrange
		stroke.Transparency = 0
		stroke.Thickness = 2
	elseif not locked then
		stroke.Color = tier.Color
	end
	Ui.padding(c, 8)
	local picture = PartIcon.robot({ Size = UDim2.new(1, 0, 0, 170), Parent = c }, Characters.visual(opp), {
		Color = if locked then P.Steel600 elseif character then character.Accent else tier.Color,
		Turn = false,
		Angle = 0.42,
		Moves = if locked then nil else { "Taunt", "Jab", "Cross", "Heavy" },
		Pause = 1.6,
		Dark = locked,
	})
	local drop = BossDrops.part(level)
	if drop then
		-- What only this boss drops.
		local part = PartIcon.part({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(46, 46), ZIndex = 2, Parent = picture }, { DefinitionId = drop, Rarity = "Legendary", Seed = level }, { Locked = locked })
		Ui.stroke(part, P.Gold, 1.5)
	end
	local function row(text: string, y: number, height: number, size: number, color: Color3, font: Enum.Font?)
		return Ui.label({
			Text = text,
			Font = font or Theme.Fonts.Body,
			TextSize = size,
			TextColor3 = color,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, height),
			AutomaticSize = Enum.AutomaticSize.None,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = c,
		})
	end
	row(string.format("LV %d%s", level, if opp.Boss then "  ·  BOSS" else ""), 176, 16, Theme.TextSize.Small, if opp.Boss then P.WarningRed else tier.Color, Theme.Fonts.Heading)
	row(opp.DisplayName, 193, 22, 18, if locked then P.Steel400 else P.White, Theme.Fonts.Display).TextWrapped = false
	local style = Config.Styles[opp.Style]
	row(string.format("%s  ·  %s", if style then style.DisplayName else opp.Style, string.rep("★", math.clamp(math.ceil(opp.Difficulty / 2), 1, 5))), 216, 16, 12, P.Steel400)
	row(if locked or not character then "" else "“" .. character.Line .. "”", 234, 32, 12, P.Steel400)
	local b = Ui.button({
		Text = if locked then "🔒 Locked" elseif level <= done then "✓ Rematch" else "Fight",
		Size = UDim2.new(1, 0, 0, 38),
		Position = UDim2.new(0, 0, 1, -38),
		TextSize = 15,
		Parent = c,
	}, if locked then "Ghost" elseif isNext then "Accent" else "Primary")
	if locked then
		b.AutoButtonColor = false
		b.TextColor3 = P.Steel400
	else
		b.Activated:Connect(function()
			request("Starting " .. opp.DisplayName .. "...", function()
				return Net.StartPve(level)
			end, function()
				manager.Close()
			end)
		end)
	end
end

local function renderCampaign()
	local done = cleared()
	note(string.format("Beat each robot to unlock the next. Cleared %d of %d.", done, Opponents.MaxLevel), 1)
	-- The tiers, then the opponents of one of them.
	local current: any = nil
	for _, tier in Opponents.Tiers do
		if tier.Id == tierShown or tierShown == nil and (current == nil or done + 1 >= tier.Levels[1]) then
			current = tier
		end
	end
	local chips = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = page })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / 6, -6, 0, 40), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = chips })
	for i, tier in Opponents.Tiers do
		local locked, cleared = tier.Levels[1] > done + 1, tier.Levels[2] <= done
		local b = Ui.button({
			Text = (if locked then "🔒 " elseif cleared then "✓ " else "") .. tier.DisplayName,
			TextSize = 12,
			TextWrapped = true,
			LayoutOrder = i,
			Parent = chips,
		}, if tier == current then "Primary" else "Ghost")
		if tier ~= current then
			b.TextColor3 = if locked then P.Steel400 else tier.Color
		end
		b.Activated:Connect(function()
			tierShown = tier.Id
			Screen.Render()
		end)
	end
	heading(string.upper(current.DisplayName) .. string.format("   ·   levels %d–%d", current.Levels[1], current.Levels[2]), 10, current.Color)
	local grid = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 11, Parent = page })
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(196, 326), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	for level = current.Levels[1], current.Levels[2] do
		local opp = Opponents.Get(level)
		if opp then
			opponentCard(grid, opp, current, done)
		end
	end
end

----------------------------------------------------------------------
-- PvP
----------------------------------------------------------------------

local function renderPvp()
	local pvp = profile and profile.Pvp
	if pvp then
		local div = division(pvp.Rating)
		local c = card(1, DIVISION_COLORS[div])
		Ui.label({ Text = string.upper(div) .. "   " .. math.floor(pvp.Rating), Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Title, TextColor3 = DIVISION_COLORS[div], LayoutOrder = 1, Parent = c })
		Ui.label({
			Text = string.format("Ranked record: %d wins · %d losses · %d draws   ·   Best %d", pvp.Wins, pvp.Losses, pvp.Draws, math.floor(pvp.Peak)),
			TextColor3 = P.Steel400,
			LayoutOrder = 2,
			Parent = c,
		})
	end

	heading("FIND A MATCH", 10)
	if queue then
		local c = card(11, P.ElectricBlue)
		queueTimer = Ui.label({ Text = "", Font = Theme.Fonts.Heading, LayoutOrder = 1, Parent = c })
		local cancel = Ui.button({ Text = "Stop searching", LayoutOrder = 2, Parent = c }, "Danger")
		cancel.Activated:Connect(function()
			request("Leaving the queue...", function()
				return Net.LeaveQueue()
			end, function()
				queue = nil
				Screen.Render()
			end)
		end)
	else
		queueTimer = nil
		for i, mode in { "Casual", "Ranked" } do
			local c = card(10 + i, if mode == "Ranked" then P.Gold else P.ElectricBlue)
			Ui.label({ Text = if mode == "Ranked" then "🏆 RANKED" else "🥊 CASUAL", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, LayoutOrder = 1, Parent = c })
			note(
				if mode == "Ranked"
					then "Robots are evened out so skill, style and abilities decide it. Wins and losses change your rating."
					else "Fight someone with a robot of similar power. Your rating doesn't change.",
				2,
				c
			)
			local b = Ui.button({ Text = "Find " .. string.lower(mode) .. " match", Size = UDim2.fromOffset(220, 44), LayoutOrder = 3, Parent = c }, if mode == "Ranked" then "Accent" else "Primary")
			b.Activated:Connect(function()
				request("Joining the queue...", function()
					return Net.JoinQueue(mode)
				end, function()
					queue = { Mode = mode, Since = os.clock() }
					Screen.Render()
				end)
			end)
		end
	end

	heading("CHALLENGE A PLAYER", 20)
	local opts = row(page, 21)
	for _, n in { 1, 3 } do
		local b = Ui.button({ Text = if n == 1 then "Single fight" else "Best of 3", Size = UDim2.fromOffset(150, 38), Parent = opts }, if bestOf == n then "Primary" else "Ghost")
		b.Activated:Connect(function()
			bestOf = n
			Screen.Render()
		end)
	end
	if challenge then
		note("Waiting for " .. challenge.Name .. " to answer...", 22)
	end
	local others = 0
	for i, plr in Players:GetPlayers() do
		if plr ~= Players.LocalPlayer then
			others += 1
			local r = row(page, 30 + i)
			Ui.label({ Text = plr.DisplayName, Font = Theme.Fonts.Heading, Size = UDim2.new(1, -170, 0, 24), AutomaticSize = Enum.AutomaticSize.None, TextTruncate = Enum.TextTruncate.AtEnd, Parent = r })
			local b = Ui.button({ Text = "Challenge", Size = UDim2.fromOffset(150, 38), Parent = r }, "Ghost")
			b.Activated:Connect(function()
				request("Sending a challenge to " .. plr.DisplayName .. "...", function()
					return Net.Challenge(plr.UserId, bestOf, false)
				end, function(id)
					challenge = { Id = tostring(id), Name = plr.DisplayName }
					Screen.Render()
				end)
			end)
		end
	end
	if others == 0 then
		note("Nobody else is on this server right now.", 23)
	end
end

----------------------------------------------------------------------
-- Watch
----------------------------------------------------------------------

local function renderWatch(list: { any }?)
	local top = row(page, 1)
	local refresh = Ui.button({ Text = "Refresh", Size = UDim2.fromOffset(130, 38), Parent = top }, "Ghost")
	refresh.Activated:Connect(function()
		Screen.Render()
	end)
	if spectating then
		local stop = Ui.button({ Text = "Stop watching", Size = UDim2.fromOffset(160, 38), Parent = top }, "Danger")
		stop.Activated:Connect(function()
			request("Leaving...", function()
				return Net.StopSpectating()
			end, function()
				spectating = false
				Screen.Render()
			end)
		end)
	end
	if list == nil then
		note("Looking for fights...", 2)
		task.spawn(function()
			local live = Net.ListBattles()
			if currentTab == "Watch" and page.Parent then
				clear(page)
				renderWatch(live or {})
			end
		end)
		return
	end
	if #list == 0 then
		note("No public fights on this server right now.", 2)
	end
	for i, b in list do
		local c = card(10 + i, if b.Mode == "Ranked" then P.Gold elseif b.Mode == "Pve" then P.Steel600 else P.ElectricBlue)
		Ui.label({ Text = string.format("%s  vs  %s", b.A, b.B), Font = Theme.Fonts.Heading, LayoutOrder = 1, Parent = c })
		note(
			string.format(
				"%s%s  ·  %s in  ·  %d watching",
				tostring(b.Mode),
				if (b.BestOf or 1) > 1 then " · best of 3" else "",
				Ui.formatDuration(b.Elapsed or 0),
				b.Spectators or 0
			),
			2,
			c
		)
		local w = Ui.button({ Text = "Watch", Size = UDim2.fromOffset(140, 38), LayoutOrder = 3, Parent = c }, "Primary")
		w.Activated:Connect(function()
			request("Joining as a spectator...", function()
				return Net.Spectate(b.BattleId)
			end, function()
				spectating = true
				manager.Close()
			end)
		end)
	end
end

----------------------------------------------------------------------
-- Setup
----------------------------------------------------------------------

local function renderSetup()
	local robot = activeRobot()
	if not robot then
		note("Loading your robot...", 1)
		return
	end
	local index = profile.ActiveIndex
	note("These settings are for your active robot. Switch robots in Robots.", 1)

	heading("NAME", 10)
	local nameRow = row(page, 11)
	local box = Ui.make("TextBox", {
		Text = robot.Name,
		PlaceholderText = "Robot name",
		ClearTextOnFocus = false,
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Body,
		TextColor3 = P.White,
		BackgroundColor3 = P.Steel900,
		Size = UDim2.fromOffset(260, 40),
		Parent = nameRow,
	})
	Ui.corner(box, 8)
	Ui.stroke(box, P.Steel600)
	local save = Ui.button({ Text = "Save name", Size = UDim2.fromOffset(140, 40), Parent = nameRow }, "Primary")
	save.Activated:Connect(function()
		local text = string.sub(box.Text, 1, Config.Robots.NameMaxLength)
		request("Saving the name...", function()
			return Net.RenameRobot(index, text)
		end, function()
			setStatus("Name saved.", P.SuccessGreen)
		end)
	end)

	heading("FIGHTING STYLE", 20)
	local styles = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 21, Parent = page })
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(150, 40), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = styles })
	local unlocked = profile.UnlockedStyles or {}
	for i, id in Config.StyleOrder do
		local s = Config.Styles[id]
		if s then
			local locked = s.Rarity ~= nil and not unlocked[id]
			local b = Ui.button({ Text = s.DisplayName, LayoutOrder = i, Parent = styles }, if robot.Style == id then "Accent" else "Ghost")
			if locked then
				b.TextTransparency = 0.55
			elseif s.Rarity then
				b.TextColor3 = if robot.Style == id then P.White else Theme.GetRarity(s.Rarity).Color
			end
			b.Activated:Connect(function()
				if locked then
					setStatus(s.DisplayName .. " (" .. s.Rarity .. ") is locked. Roll for it in Craft, Styles.", P.NeonOrange)
					return
				end
				request("Changing style...", function()
					return Net.SetStyle(index, id)
				end, function()
					robot.Style = id
					Screen.Render()
				end)
			end)
		end
	end
	local current = Config.Styles[robot.Style]
	if current then
		note(current.Description, 22)
	end
end

----------------------------------------------------------------------

local function renderTabs()
	clear(tabsRow)
	for i, name in TABS do
		local b = Ui.button({ Text = name, Size = UDim2.fromOffset(130, 40), LayoutOrder = i, Parent = tabsRow }, if name == currentTab then "Primary" else "Ghost")
		b.Activated:Connect(function()
			if currentTab ~= name then
				currentTab = name
				setStatus("")
				Screen.Render()
			end
		end)
	end
end

function Screen.Render()
	if not Net then
		return
	end
	renderTabs()
	renderRobotCard()
	clear(page)
	page.CanvasPosition = Vector2.zero
	if not profile then
		note("Loading...", 1)
		return
	end
	if currentTab == "Campaign" then
		renderCampaign()
	elseif currentTab == "PvP" then
		renderPvp()
	elseif currentTab == "Watch" then
		renderWatch(nil)
	else
		renderSetup()
	end
end

local function fetchProfile()
	task.spawn(function()
		local p = Net.GetProfile()
		if p then
			profile = p
			Screen.Render()
		end
	end)
end

function Screen.Build(container: Frame, mgr: any)
	manager = mgr
	if not loadCombat() then
		Ui.label({
			Text = "Fights aren't available in this version yet. Check back soon!",
			Font = Theme.Fonts.Heading,
			TextColor3 = P.Steel400,
			Parent = container,
		})
		return
	end

	local layout = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	robotCard = Ui.panel({ Size = UDim2.new(1, 0, 0, 96), BackgroundColor3 = P.Steel900, Parent = layout })
	Ui.padding(robotCard, 10)
	Ui.list(robotCard, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	tabsRow = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 104), Size = UDim2.new(1, 0, 0, 40), Parent = layout })
	Ui.list(tabsRow, Enum.FillDirection.Horizontal, 8)
	statusLabel = Ui.label({
		Text = "",
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 112),
		Size = UDim2.new(0.5, 0, 0, 24),
		AutomaticSize = Enum.AutomaticSize.None,
		Parent = layout,
	})
	page = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 154),
		Size = UDim2.new(1, 0, 1, -154),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = layout,
	})
	Ui.list(page, Enum.FillDirection.Vertical, 8)

	-- Server events. Each CombatNet.On waits (in its own thread) until combat creates the remote.
	task.spawn(Net.On, "Combat_ProfileChanged", function(p)
		if type(p) == "table" then
			profile = p
			setStatus("") -- an older error (e.g. "needs all five parts") may no longer be true
			if manager.IsOpen("Fight") then
				Screen.Render()
			end
		end
	end)
	task.spawn(Net.On, "Combat_BattleStarted", function()
		queue = nil
		challenge = nil
		if manager.IsOpen("Fight") then
			manager.Close()
		end
	end)
	task.spawn(Net.On, "Combat_BattleFinished", function()
		spectating = false
		fetchProfile()
	end)
	task.spawn(Net.On, "Combat_ChallengeAnswered", function(answer)
		if type(answer) ~= "table" or not challenge or tostring(answer.ChallengeId) ~= challenge.Id then
			return
		end
		local who = challenge.Name
		challenge = nil
		if not answer.Accepted then
			setStatus(if answer.Reason == "Expired" then who .. " didn't answer in time." else who .. " declined your challenge.", P.Steel400)
		end
		if manager.IsOpen("Fight") then
			Screen.Render()
		end
	end)

	-- Queue timer.
	task.spawn(function()
		while container.Parent do
			local q = queue
			if q and queueTimer and queueTimer.Parent then
				local t = math.floor(os.clock() - q.Since)
				queueTimer.Text = string.format("Searching for a %s opponent...  %d:%02d", string.lower(q.Mode), t // 60, t % 60)
			end
			task.wait(1)
		end
	end)

	Screen.Render()
	fetchProfile()
end

function Screen.Refresh()
	if Net then
		fetchProfile()
		Screen.Render()
	end
end

return Screen
