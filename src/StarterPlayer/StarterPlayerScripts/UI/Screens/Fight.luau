--!strict
--[[
	Fight screen
	Owner: Person 3 (World, UI and Events)

	The menu for starting fights. Everything goes through Person 2's client API,
	ReplicatedStorage.Shared.Combat.CombatNet: the server decides matches, results
	and progress, and Person 2's CombatClient plays the battle when it starts.

	  Campaign  the PvE ladder: five opponents of a tier side by side, and the chosen one's details with one big
	            button to fight it. It opens on the next opponent, so a fight is one press away ("StartFight": the
	            tutorial points at that button)
	  PvP       the casual queue, and challenges to players here (length and game mode)
	  Watch     live public fights on this server
	  My robot  the active robot's name and fighting style (abilities come from its parts)

	How hard an opponent is compares its power, worked out like the server does (Combat/Opponents), with the
	player's. Pages are only built again when what they show changed.

	Combat isn't required at build time: if its modules aren't in the place yet,
	the screen says fights aren't available instead of erroring.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local ScreenKit = require(script.Parent.Parent.Lib.ScreenKit)
local GameData = require(script.Parent.Parent.Lib.GameData)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local PartAbility = require(script.Parent.Parent.Components.PartAbility)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local BossDrops = require(ReplicatedStorage.Config.BossDrops) :: any
local BattleRewards = require(ReplicatedStorage.Config.BattleRewards) :: any
local Components = require(ReplicatedStorage.Config.Components) :: any
local Rarities = require(ReplicatedStorage.Config.Rarities) :: any
local Characters = require(ReplicatedStorage.Shared.Combat.Characters) :: any
local RobotMath = require(ReplicatedStorage.Shared.Combat.RobotMath) :: any

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Fight" }

local Net: any = nil
local Config: any = nil
local Opponents: any = nil
local Presenter: any = nil

local manager: any = nil
local page: Frame
local statusLabel: TextLabel
local markTab: (any) -> ()

local currentTab = "Campaign"
local shownKey: string? = nil -- what the page was built from
local narrow = false
local profile: any = nil
local queue: { Mode: string, Since: number }? = nil
local challenge: { Id: string, Name: string }? = nil
local rival: Player? = nil -- who to challenge
local spectating = false
local bestOf = 1
local rule = "Classic"
local tierShown: string? = nil -- nil: the one with the chosen opponent
local chosen: number? = nil -- nil: the next opponent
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
	AlreadyChallenging = "You've already challenged someone.",
	InvalidRule = "That game mode isn't available.",
	InvalidBestOf = "That fight length isn't available.",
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
		return "Your robot needs all five parts first."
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

local function loadCombat(): boolean
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local combat = shared and shared:FindFirstChild("Combat")
	local netModule = combat and combat:FindFirstChild("CombatNet")
	local presenter = combat and combat:FindFirstChild("CombatPresenter")
	local configFolder = ReplicatedStorage:FindFirstChild("Config")
	local cc = configFolder and configFolder:FindFirstChild("CombatConfig")
	local co = configFolder and configFolder:FindFirstChild("CombatOpponents")
	if not (netModule and presenter and cc and co) then
		return false
	end
	Net = require(netModule :: ModuleScript) :: any
	Net.QueueLeft.Event:Connect(function()
		queue = nil
	end)
	Config = require(cc :: ModuleScript) :: any
	Opponents = require(co :: ModuleScript) :: any
	Presenter = require(presenter :: ModuleScript) :: any
	return true
end

----------------------------------------------------------------------
-- What the profile and the configs say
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

local function tierOf(level: number): any
	for _, tier in Opponents.Tiers do
		if level >= tier.Levels[1] and level <= tier.Levels[2] then
			return tier
		end
	end
	return Opponents.Tiers[1]
end

local powers: { [number]: number } = {}

-- An opponent's power, the way the server works it out (Combat/Opponents.Get).
local function powerOf(opp: any): number
	local level = opp.Level
	if not powers[level] then
		local raw: { [string]: number } = {}
		for _, spec in opp.Parts do
			local mult = Rarities.Tiers[spec.Rarity].StatMultiplier
			for stat, range in Components.Definitions[spec.DefinitionId].BaseStats do
				raw[stat] = (raw[stat] or 0) + (range[1] + (range[2] - range[1]) * spec.Quality) * mult
			end
		end
		local stats = RobotMath.FromRaw(raw)
		stats.MaxHealth *= (tierOf(level).HealthMult or 1) * Opponents.Power[level]
		stats.Damage *= Opponents.Power[level]
		if opp.Boss then
			stats.MaxHealth *= Config.Battle.BossHealthMult
			stats.Damage *= Config.Battle.BossDamageMult
		end
		powers[level] = RobotMath.PowerRating(stats)
	end
	return powers[level]
end

-- "Easy" | "Even" | "Hard" against the player's robot, and its colour. nil while the robot can't fight.
local function hardness(opp: any): (string?, Color3)
	local mine = profile and profile.ActivePower
	if not mine or mine <= 0 then
		return nil, P.Steel400
	end
	local ratio = powerOf(opp) / mine
	if ratio < 0.85 then
		return "Easy", P.SuccessGreen
	elseif ratio <= 1.15 then
		return "Even", P.Gold
	end
	return "Hard", P.WarningRed
end

-- What winning pays: "{Scrap:80} {Credits:4} {Cores:1}". The first win against a level pays more.
local function rewardText(opp: any, first: boolean): string
	local pve = BattleRewards.Pve
	local mult = if first then pve.FirstClearMultiplier else 1
	local words = {}
	for _, id in { "Scrap", "Credits" } do
		local amount = math.floor((opp.Rewards[id] or 0) * mult) + (if id == "Credits" then pve.WinCredits else 0)
		if amount > 0 then
			table.insert(words, string.format("{%s:%d}", id, amount))
		end
	end
	local cores = first and pve.FirstClearCores[tostring(opp.Level)]
	if cores then
		table.insert(words, string.format("{Cores:%d}", cores))
	end
	return table.concat(words, "  ")
end

----------------------------------------------------------------------
-- Status and requests
----------------------------------------------------------------------

-- The line at the top right: what just happened, or else the robot that will fight.
local function setStatus(text: string, color: Color3?)
	if text == "" then
		local robot = activeRobot()
		local power = profile and profile.ActivePower
		text = if not robot then "" elseif power then string.format("%s   ·   Power %s", robot.Name, Ui.formatNumber(power)) else robot.Name .. "   ·   parts missing"
		color = if power then P.White else P.WarningRed
	end
	statusLabel.Text = text
	statusLabel.TextColor3 = color or P.White
end

-- Runs a server request once at a time, with a status line while it's in flight.
local function request(working: string, fn: () -> (any, string?), onOk: (any) -> ())
	if busy then
		return
	end
	busy = true
	setStatus(working, P.Steel400)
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
-- Building blocks
----------------------------------------------------------------------

local function sideWidth(): number
	return if narrow then 300 else 380
end

-- The page in two: a wide area, and a panel at its right.
local function twoParts(width: number): (Frame, Frame)
	local wide = ScreenKit.box({ Name = "Main", Size = UDim2.new(1, -(width + 12), 1, 0), Parent = page })
	local side = Ui.panel({ Name = "Side", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 2), Size = UDim2.new(0, width, 1, -4), BackgroundColor3 = P.Steel900, Parent = page })
	Ui.padding(side, 12)
	return wide, side
end

local function heading(text: string, props: { [string]: any }): TextLabel
	local merged: { [string]: any } = { Text = text, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, Size = UDim2.new(1, 0, 0, 28) }
	for k, v in props do
		merged[k] = v
	end
	return ScreenKit.text(merged)
end

local function pill(text: string, color: Color3, props: { [string]: any }): TextLabel
	local merged: { [string]: any } = { Text = text, Font = Theme.Fonts.Display, TextSize = 14, TextColor3 = ScreenKit.textOn(color), BackgroundTransparency = 0, BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromOffset(64, 24) }
	for k, v in props do
		merged[k] = v
	end
	local label = ScreenKit.center(merged)
	Ui.corner(label, 12)
	return label
end

----------------------------------------------------------------------
-- Campaign
----------------------------------------------------------------------

local function opponentCard(row: Instance, opp: any, tier: any, done: number, selected: boolean)
	local level = opp.Level
	local locked = level > done + 1
	local character = Characters.Get(opp.Character)
	local card: TextButton = Ui.make("TextButton", { Name = "Level" .. level, Text = "", AutoButtonColor = true, BackgroundColor3 = if selected then P.Steel700 else P.Steel800, BorderSizePixel = 0, Size = UDim2.new(0.2, -8, 1, -6), LayoutOrder = level, Parent = row })
	Ui.corner(card)
	Ui.stroke(card, if selected then P.NeonOrange elseif locked then P.Steel600 else tier.Color:Lerp(P.Steel600, 0.45), if selected then 3 else 1.5)
	Ui.sounds(card)
	card.Activated:Connect(function()
		chosen = level
		Screen.Render()
	end)
	PartIcon.robot({ Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 1, -98), Parent = card }, Characters.visual(opp), {
		Color = if locked then P.Steel600 elseif character then character.Accent else tier.Color,
		Turn = false,
		Angle = 0.42,
		Dark = locked,
	})
	if opp.Boss then
		pill("BOSS", P.WarningRed, { Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(54, 22), TextSize = 13, ZIndex = 3, Parent = card })
	end
	if level <= done then
		pill("✓", P.SuccessGreen, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 9), Size = UDim2.fromOffset(26, 22), ZIndex = 3, Parent = card })
	end
	ScreenKit.center({ Text = "Level " .. level, Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = P.Steel400, Position = UDim2.new(0, 4, 1, -90), Size = UDim2.new(1, -8, 0, 17), Parent = card })
	ScreenKit.center({ Text = opp.DisplayName, Font = Theme.Fonts.Display, TextSize = 16, TextColor3 = if locked then P.Steel400 else P.White, TextWrapped = true, Position = UDim2.new(0, 4, 1, -72), Size = UDim2.new(1, -8, 0, 36), Parent = card })
	local word, color = hardness(opp)
	if locked then
		ScreenKit.center({ Text = "🔒 Locked", Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = P.Steel400, Position = UDim2.new(0, 4, 1, -32), Size = UDim2.new(1, -8, 0, 24), Parent = card })
	elseif word then
		pill(word, color, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, -32), Parent = card })
	end
end

local function startFight(opp: any)
	request("Starting " .. opp.DisplayName .. "...", function()
		return Net.StartPve(opp.Level)
	end, function()
		manager.Close()
	end)
end

-- The chosen opponent: who it is, how strong next to the player, what winning pays, and the button.
local function opponentDetails(side: Frame, opp: any, tier: any, done: number)
	local level = opp.Level
	local locked, first = level > done + 1, level > done
	heading(opp.DisplayName, { Parent = side })
	local style = Config.Styles[opp.Style]
	ScreenKit.text({ Text = string.format("Level %d   ·   %s%s", level, if opp.Boss then "Boss   ·   " else "", if style then style.DisplayName else opp.Style), Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = tier.Color:Lerp(P.White, 0.3), Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 18), Parent = side })

	-- From the bottom up: the buttons, what it pays, the two powers. The picture gets what is left, if that is enough.
	local bottom = ScreenKit.box({ Name = "Facts", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = side })
	Ui.list(bottom, Enum.FillDirection.Vertical, 8)

	local mine = profile.ActivePower
	local word, color = hardness(opp)
	local versus = ScreenKit.box({ Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 1, Parent = bottom })
	ScreenKit.text({ Text = if mine then string.format("Power %s  vs  your %s", Ui.formatNumber(powerOf(opp)), Ui.formatNumber(mine)) else "Power " .. Ui.formatNumber(powerOf(opp)), Font = Theme.Fonts.Heading, TextSize = 16, Size = UDim2.new(1, -72, 1, 0), Parent = versus })
	if word then
		pill(word, color, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = versus })
	end

	local pays = ScreenKit.box({ Name = "Pays", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = bottom })
	Ui.list(pays, Enum.FillDirection.Vertical, 2)
	local mult = BattleRewards.Pve.FirstClearMultiplier
	ScreenKit.text({ Text = if first then string.format("First win pays %gx", mult) else "Win", Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = if first then P.Gold else P.Steel400, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1, Parent = pays })
	CurrencyIcon.line({ Font = Theme.Fonts.Display, TextSize = 19, LayoutOrder = 2, Parent = pays }, rewardText(opp, first))
	-- The chance of a part, before luck, and for a boss the parts only it drops.
	local drops = BossDrops.parts(level)
	local chance = string.format("%d%% chance of %s", math.floor(BossDrops.chance(level, 1) * 100 + 0.5), if #drops > 0 then "a boss part" else "a part")
	if #drops > 0 then
		local row = ScreenKit.box({ Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 3, Parent = pays })
		for i, id in drops do
			local part = PartIcon.part({ Position = UDim2.fromOffset(2 + (i - 1) * 48, 3), Size = UDim2.fromOffset(40, 40), Parent = row }, { DefinitionId = id, Rarity = "Legendary", Seed = level }, { Locked = locked })
			Ui.stroke(part, P.Gold, 1.5)
		end
		local left = 4 + #drops * 48
		ScreenKit.text({ Text = chance, Font = Theme.Fonts.Heading, TextSize = 15, Position = UDim2.fromOffset(left, 5), Size = UDim2.new(1, -left, 0, 18), Parent = row })
		ScreenKit.text({ Text = "Only this boss has them", TextSize = 14, TextColor3 = P.Steel400, Position = UDim2.fromOffset(left, 24), Size = UDim2.new(1, -left, 0, 17), Parent = row })
	else
		ScreenKit.text({ Text = chance, TextSize = 14, TextColor3 = P.Steel400, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 3, Parent = pays })
	end

	if locked then
		ScreenKit.center({ Text = "🔒 Beat level " .. (level - 1) .. " first", Font = Theme.Fonts.Heading, TextColor3 = P.Steel400, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 3, Parent = bottom })
		Ui.button({ Name = "BackToNext", Text = "Show my next fight", Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 4, Parent = bottom }, "Primary").Activated:Connect(function()
			chosen, tierShown = nil, nil
			Screen.Render()
		end)
	else
		Ui.button({ Name = "StartFight", Text = if not mine then "Add missing parts" elseif first then "FIGHT" else "FIGHT AGAIN", Font = Theme.Fonts.Display, TextSize = 24, Size = UDim2.new(1, 0, 0, 64), LayoutOrder = 3, Parent = bottom }, "Accent").Activated:Connect(function()
			if mine then
				startFight(opp)
			else
				manager.Open("Robots")
			end
		end)
		local auto = Ui.button({ Name = "AutoNext", Text = "", TextSize = 15, Sound = "", Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 4, Parent = bottom }, "Ghost")
		local function show()
			auto.Text = if Presenter.AutoNext then "Auto next fight: ON" else "Auto next fight: off"
			auto.TextColor3 = if Presenter.AutoNext then P.SuccessGreen else P.Steel400
		end
		show()
		auto.Activated:Connect(function()
			Presenter.AutoNext = not Presenter.AutoNext
			show()
		end)
	end

	-- On a phone there is no room for it, and its card shows it anyway.
	local character = Characters.Get(opp.Character)
	local room = ScreenKit.units(side).Y - 24 - 56 - (if #drops > 0 then 266 else 238)
	if room > 110 then
		local picture = PartIcon.robot({ Position = UDim2.fromOffset(0, 54), Size = UDim2.new(1, 0, 0, room), Parent = side }, Characters.visual(opp), {
			Color = if locked then P.Steel600 elseif character then character.Accent else tier.Color,
			Turn = false,
			Angle = 0.42,
			Moves = if locked then nil else { "Taunt", "Jab", "Cross", "Heavy" },
			Pause = 1.6,
			Dark = locked,
		})
		if character and not locked and room > 180 then
			Ui.label({ Text = "“" .. character.Line .. "”", TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -8), Size = UDim2.new(1, -20, 0, 0), ZIndex = 3, Parent = picture })
		end
	end
end

local function renderCampaign()
	local done = cleared()
	local level = chosen or math.min(done + 1, Opponents.MaxLevel)
	local tier = tierOf(level)
	for _, t in Opponents.Tiers do
		if t.Id == tierShown then
			tier = t
		end
	end
	local wide, side = twoParts(sideWidth())

	local tiers = ScreenKit.box({ Name = "Tiers", Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 0, 44), Parent = wide })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / #Opponents.Tiers, -6, 1, 0), CellPadding = UDim2.fromOffset(6, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tiers })
	local options: { ScreenKit.Option } = {}
	for i, t in Opponents.Tiers do
		table.insert(options, { Id = t.Id, Text = if t.Levels[2] <= done then "✓" elseif t.Levels[1] > done + 1 then "🔒" else tostring(i), Color = t.Color })
	end
	ScreenKit.choices(tiers, options, function(id)
		tierShown = id
		-- The tier's own opponent to look at: the next one if it is in here, else its first.
		local t = nil
		for _, other in Opponents.Tiers do
			if other.Id == id then
				t = other
			end
		end
		chosen = if done + 1 >= t.Levels[1] and done + 1 <= t.Levels[2] then nil else t.Levels[1]
		Screen.Render()
	end)(tier.Id)

	heading(tier.DisplayName, { TextColor3 = tier.Color:Lerp(P.White, 0.25), Position = UDim2.fromOffset(4, 52), Size = UDim2.new(0.65, 0, 0, 26), Parent = wide })
	ScreenKit.text({ Text = string.format("%d of %d beaten", done, Opponents.MaxLevel), Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 54), Size = UDim2.new(0.35, 0, 0, 22), Parent = wide })

	local cards = ScreenKit.box({ Name = "Opponents", Position = UDim2.fromOffset(3, 86), Size = UDim2.new(1, -6, 1, -86), Parent = wide })
	Ui.list(cards, Enum.FillDirection.Horizontal, 10)
	for l = tier.Levels[1], tier.Levels[2] do
		local opp = Opponents.Get(l)
		if opp then
			opponentCard(cards, opp, tier, done, l == level)
		end
	end
	opponentDetails(side, Opponents.Get(level), tierOf(level), done)
end

----------------------------------------------------------------------
-- PvP
----------------------------------------------------------------------

local LENGTHS = { [1] = "One fight", [3] = "Best of 3", [5] = "Best of 5" }

local function quickMatch(side: Frame)
	heading("Quick match", { Parent = side })
	Ui.label({ Text = "Fight someone about as strong as you.", TextSize = 16, TextColor3 = P.Steel400, Position = UDim2.fromOffset(0, 32), Parent = side })
	local pays = BattleRewards.Pvp and BattleRewards.Pvp.Casual
	local facts = ScreenKit.box({ Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 1, -156), Parent = side })
	Ui.list(facts, Enum.FillDirection.Vertical, 8)
	if pays then
		for i, row in { { "Win", pays.Win }, { "Draw", pays.Draw }, { "Loss", pays.Loss } } do
			CurrencyIcon.line({ Font = Theme.Fonts.Heading, TextSize = 18, LayoutOrder = i, Parent = facts }, string.format("%s  {Credits:%d}", row[1], row[2]))
		end
	end
	local pvp = profile.Pvp
	if pvp then
		Ui.label({ Text = string.format("Your record: %d won, %d lost, %d drawn", pvp.Wins, pvp.Losses, pvp.Draws), TextSize = 15, TextColor3 = P.Steel400, LayoutOrder = 5, Parent = facts })
	end
	queueTimer = nil
	if queue then
		queueTimer = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextColor3 = P.ElectricBlue, LayoutOrder = 6, Parent = facts })
		Ui.button({ Name = "StopSearching", Text = "Stop searching", TextSize = 18, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 60), Parent = side }, "Danger").Activated:Connect(function()
			request("Leaving the queue...", function()
				return Net.LeaveQueue()
			end, function()
				queue = nil
				Screen.Render()
			end)
		end)
		return
	end
	Ui.button({ Name = "FindMatch", Text = "FIND A MATCH", Font = Theme.Fonts.Display, TextSize = 21, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 60), Parent = side }, "Accent").Activated:Connect(function()
		request("Joining the queue...", function()
			local ok, err = Net.JoinQueue("Casual")
			if err == "AlreadyQueued" then -- "Next match" on the victory card already did it
				return true
			end
			return ok, err
		end, function()
			queue = { Mode = "Casual", Since = os.clock() }
			Screen.Render()
		end)
	end)
end

local function caption(text: string, y: number, parent: Instance)
	ScreenKit.text({ Text = text, Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = P.Steel400, Position = UDim2.fromOffset(2, y), Size = UDim2.new(1, 0, 0, 18), Parent = parent })
end

local function challengePanel(wide: Frame)
	local box = Ui.panel({ Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4), BackgroundColor3 = P.Steel900, Parent = wide })
	Ui.padding(box, 12)
	heading("Challenge a player", { Size = UDim2.new(0.55, 0, 0, 28), Parent = box })
	ScreenKit.text({ Text = "Just for fun: no rewards", TextSize = 14, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 5), Size = UDim2.new(0.45, 0, 0, 18), Parent = box })

	local others: { ScreenKit.Option } = {}
	for _, plr in Players:GetPlayers() do
		if plr ~= Players.LocalPlayer then
			table.insert(others, { Id = plr, Text = plr.DisplayName, Color = P.EnergyPurple })
		end
	end
	if #others == 0 then
		ScreenKit.empty(box, "Nobody else is on this server yet.\nFind a quick match, or invite a friend to challenge them.")
		return
	end
	if not rival or rival.Parent ~= Players then
		rival = others[1].Id
	end

	-- The choices scroll when they have to; the button under them never does.
	local form = ScreenKit.scroll({ Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 8, 1, -98), Parent = box }, 8)
	local function group(name: string, order: number, cells: number, height: number): Frame
		local g = ScreenKit.box({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = form })
		caption(name, 0, g)
		local grid = ScreenKit.box({ Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = g })
		Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / cells, -8, 0, height), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
		return grid
	end

	local send: TextButton = Ui.button({ Name = "SendChallenge", Text = "", TextSize = 18, TextTruncate = Enum.TextTruncate.AtEnd, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 56), Parent = box }, "Primary")
	local function name()
		send.Text = if challenge then "Waiting for " .. challenge.Name .. "..." else "Challenge " .. (rival :: Player).DisplayName
	end

	local who = group("Who", 1, if narrow then 3 else 4, 46)
	ScreenKit.choices(who, others, function(plr)
		rival = plr
		name()
	end)(rival)

	local lengths: { ScreenKit.Option } = {}
	for _, n in Config.Pvp.ChallengeLengths do
		table.insert(lengths, { Id = n, Text = LENGTHS[n] or ("Best of " .. n) })
	end
	ScreenKit.choices(group("How long", 2, #lengths, 46), lengths, function(n)
		bestOf = n
	end)(bestOf)

	local rules: { ScreenKit.Option } = {}
	for _, id in Config.ChallengeRuleOrder do
		local r = Config.ChallengeRules[id]
		table.insert(rules, { Id = id, Text = r.Icon .. " " .. r.DisplayName, Color = r.Color })
	end
	local modes = group("Game mode", 3, 4, 46)
	local about = Ui.label({ Text = Config.ChallengeRules[rule].Description, TextSize = 15, TextColor3 = P.Steel400, LayoutOrder = 4, Parent = form })
	ScreenKit.choices(modes, rules, function(id)
		rule = id
		about.Text = Config.ChallengeRules[id].Description
	end)(rule)

	name()
	send.Activated:Connect(function()
		local plr = rival
		if challenge or not plr then
			return
		end
		request("Sending a challenge to " .. plr.DisplayName .. "...", function()
			return Net.Challenge(plr.UserId, bestOf, false, rule)
		end, function(id)
			challenge = { Id = tostring(id), Name = plr.DisplayName }
			name()
		end)
	end)
end

local function renderPvp()
	local wide, side = twoParts(sideWidth())
	quickMatch(side)
	challengePanel(wide)
end

----------------------------------------------------------------------
-- Watch
----------------------------------------------------------------------

local function watchRow(list: Instance, i: number, b: any)
	local row = Ui.panel({ Size = UDim2.new(1, 0, 0, 72), BackgroundColor3 = P.Steel900, LayoutOrder = i, Parent = list })
	ScreenKit.text({ Text = string.format("%s  vs  %s", b.A, b.B), Font = Theme.Fonts.Display, TextSize = 19, Position = UDim2.fromOffset(14, 13), Size = UDim2.new(1, -180, 0, 24), Parent = row })
	local special = b.Rule and b.Rule ~= "Classic" and Config.ChallengeRules[b.Rule]
	local facts = { if special then special.DisplayName elseif b.Mode == "Pve" then "Campaign" else tostring(b.Mode) }
	if (b.BestOf or 1) > 1 then
		table.insert(facts, "Best of " .. b.BestOf)
	end
	table.insert(facts, Ui.formatDuration(b.Elapsed or 0) .. " in")
	table.insert(facts, (b.Spectators or 0) .. " watching")
	ScreenKit.text({ Text = table.concat(facts, "   ·   "), TextSize = 15, TextColor3 = if b.Mode == "Tournament" then P.Gold else P.Steel400, Position = UDim2.fromOffset(14, 39), Size = UDim2.new(1, -180, 0, 19), Parent = row })
	Ui.button({ Name = "Watch", Text = "Watch", TextSize = 18, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(140, 52), Parent = row }, "Primary").Activated:Connect(function()
		request("Joining as a spectator...", function()
			return Net.Spectate(b.BattleId)
		end, function()
			spectating = true
			manager.Close()
		end)
	end)
end

local function renderWatch()
	local list = ScreenKit.scroll({ Size = UDim2.new(1, 0, 1, -60), Parent = page }, 8)
	local bar = ScreenKit.box({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, -4, 0, 52), Parent = page })
	Ui.list(bar, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right)
	local function load()
		ScreenKit.clear(list)
		ScreenKit.empty(list, "Looking for fights...")
		task.spawn(function()
			local live = Net.ListBattles() or {}
			if not list.Parent then
				return
			end
			ScreenKit.clear(list)
			if #live == 0 then
				ScreenKit.empty(list, "No fights to watch on this server right now.\nStart one, and others can watch yours.", "Go to Campaign", function()
					currentTab = "Campaign"
					Screen.Render()
				end)
			end
			for i, b in live do
				watchRow(list, i, b)
			end
		end)
	end
	if spectating then
		Ui.button({ Name = "StopWatching", Text = "Stop watching", Size = UDim2.fromOffset(190, 52), LayoutOrder = 1, Parent = bar }, "Danger").Activated:Connect(function()
			request("Leaving...", function()
				return Net.StopSpectating()
			end, function()
				spectating = false
				Screen.Render()
			end)
		end)
	end
	Ui.button({ Name = "Refresh", Text = "Refresh", Size = UDim2.fromOffset(150, 52), LayoutOrder = 2, Parent = bar }, "Ghost").Activated:Connect(load)
	load()
end

----------------------------------------------------------------------
-- My robot
----------------------------------------------------------------------

local function renderRobot()
	local robot = activeRobot()
	if not robot then
		ScreenKit.empty(page, "Loading your robot...")
		return
	end
	local index = profile.ActiveIndex
	local wide, side = twoParts(sideWidth())

	-- The robot: picture, name, and the way to its parts.
	local save = Ui.button({ Name = "SaveName", Text = "Save name", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -60), Size = UDim2.new(1, 0, 0, 52), Parent = side }, "Primary")
	local box: TextBox = Ui.make("TextBox", { Name = "RobotName", Text = robot.Name, PlaceholderText = "Robot name", ClearTextOnFocus = false, Font = Theme.Fonts.Heading, TextSize = 18, TextColor3 = P.White, BackgroundColor3 = P.Steel800, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -120), Size = UDim2.new(1, 0, 0, 48), Parent = side })
	Ui.corner(box, 8)
	Ui.stroke(box, P.Steel600)
	save.Activated:Connect(function()
		local text = string.sub(box.Text, 1, Config.Robots.NameMaxLength)
		request("Saving the name...", function()
			return Net.RenameRobot(index, text)
		end, function()
			robot.Name = text
			setStatus("Name saved.", P.SuccessGreen)
		end)
	end)
	Ui.button({ Name = "ChangeParts", Text = "Change parts", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 52), Parent = side }, "Ghost").Activated:Connect(function()
		manager.Open("Robots")
	end)
	PartIcon.robot({ Size = UDim2.new(1, 0, 1, -178), Parent = side }, GameData.GetActiveVisual(), { Angle = 0.4, Turn = false })

	-- Its fighting style.
	heading("Fighting style", { Position = UDim2.fromOffset(4, 0), Parent = wide })
	local abilities = {}
	for _, ability in PartAbility.ofRobot(GameData.GetActiveVisual()) do
		table.insert(abilities, ability.Name)
	end
	local about = Ui.panel({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 2, 1, -2), Size = UDim2.new(1, -4, 0, 82), BackgroundColor3 = P.Steel900, Parent = wide })
	local words = Ui.label({ Text = "", TextSize = 16, Position = UDim2.fromOffset(12, 9), Size = UDim2.new(1, -24, 0, 40), AutomaticSize = Enum.AutomaticSize.None, TextTruncate = Enum.TextTruncate.AtEnd, Parent = about })
	ScreenKit.text({ Text = "Abilities from its parts: " .. (if #abilities > 0 then table.concat(abilities, ", ") else "none"), TextSize = 14, TextColor3 = P.Steel400, Position = UDim2.fromOffset(12, 54), Size = UDim2.new(1, -24, 0, 18), Parent = about })

	local grid = ScreenKit.scroll({ Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 1, -124), Parent = wide })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / (if narrow then 3 else 4), -8, 0, 56), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	local unlocked = profile.UnlockedStyles or {}
	local options: { ScreenKit.Option } = {}
	for _, id in Config.StyleOrder do
		local s = Config.Styles[id]
		if s then
			local locked = s.Rarity ~= nil and not unlocked[id]
			table.insert(options, { Id = id, Text = (if locked then "🔒 " else "") .. s.DisplayName, Color = if s.Rarity then Theme.GetRarity(s.Rarity).Color else nil })
		end
	end
	local set: (any) -> ()
	local function describe(id: string)
		local s = Config.Styles[id]
		words.Text = if s then s.DisplayName .. ": " .. s.Description else ""
	end
	set = ScreenKit.choices(grid, options, function(id)
		local s = Config.Styles[id]
		describe(id)
		if s.Rarity ~= nil and not unlocked[id] then
			setStatus(string.format("%s (%s) is locked: roll for it in Craft.", s.DisplayName, s.Rarity), P.NeonOrange)
			set(robot.Style)
			return
		end
		if id == robot.Style then
			return
		end
		set(robot.Style)
		request("Changing style...", function()
			return Net.SetStyle(index, id)
		end, function()
			robot.Style = id
			set(id)
		end)
	end)
	set(robot.Style)
	describe(robot.Style)
end

----------------------------------------------------------------------

local PAGES: { [string]: () -> () } = { Campaign = renderCampaign, PvP = renderPvp, Watch = renderWatch, Robot = renderRobot }

-- What the page on show was built from. Refreshes that change none of it leave the page alone.
local function pageKey(): string
	local key: { any } = { currentTab, narrow, math.floor(ScreenKit.units(page).Y / 40), profile ~= nil }
	if profile and currentTab == "Campaign" then
		table.insert(key, `{cleared()}|{profile.ActivePower}|{chosen}|{tierShown}|{Presenter.AutoNext}`)
	elseif profile and currentTab == "PvP" then
		local pvp = profile.Pvp
		table.insert(key, `{queue ~= nil}|{challenge and challenge.Id}|{pvp and pvp.Wins}|{pvp and pvp.Losses}|{pvp and pvp.Draws}`)
		for _, plr in Players:GetPlayers() do
			table.insert(key, plr.UserId)
		end
	elseif profile and currentTab == "Robot" then
		local robot = activeRobot()
		table.insert(key, `{profile.ActiveIndex}|{robot and robot.Name}|{robot and robot.Style}|{profile.ActivePower}`)
		for id in profile.UnlockedStyles or {} do
			table.insert(key, id)
		end
	elseif currentTab == "Watch" then
		table.insert(key, spectating)
	end
	for i, v in key do
		key[i] = tostring(v)
	end
	return table.concat(key, "|")
end

function Screen.Render()
	if not Net then
		return
	end
	if not busy then
		setStatus("")
	end
	local key = pageKey()
	if key == shownKey then
		return
	end
	shownKey = key
	markTab(currentTab)
	ScreenKit.clear(page)
	if not profile then
		ScreenKit.empty(page, "Loading your robot...")
		return
	end
	PAGES[currentTab]()
end

local function setProfile(p: any)
	local before = cleared()
	profile = p
	if cleared() ~= before then -- on to the next opponent
		chosen, tierShown = nil, nil
	end
	if manager.IsOpen("Fight") then
		Screen.Render()
	end
end

local function fetchProfile()
	task.spawn(function()
		local p = Net.GetProfile()
		if p then
			setProfile(p)
		end
	end)
end

function Screen.Build(container: Frame, mgr: any)
	manager = mgr
	if not loadCombat() then
		ScreenKit.empty(container, "Fights aren't available in this version yet. Check back soon!")
		return
	end

	local tabs = ScreenKit.box({ Name = "Tabs", Position = UDim2.fromOffset(2, 0), Size = UDim2.new(0.56, 0, 0, 46), Parent = container })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.25, -8, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabs })
	markTab = ScreenKit.choices(tabs, { { Id = "Campaign", Text = "Campaign" }, { Id = "PvP", Text = "PvP" }, { Id = "Watch", Text = "Watch" }, { Id = "Robot", Text = "My robot" } }, function(id)
		currentTab = id
		Screen.Render()
	end)
	statusLabel = ScreenKit.text({ Text = "", Font = Theme.Fonts.Heading, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 0), Size = UDim2.new(0.44, -14, 0, 46), TextWrapped = true, Parent = container })
	page = ScreenKit.box({ Name = "Page", Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56), Parent = container })
	ScreenKit.onNarrow(container, 1100, function(on)
		narrow = on
		Screen.Render()
	end)

	-- Server events. Each CombatNet.On waits (in its own thread) until combat creates the remote.
	task.spawn(Net.On, "Combat_ProfileChanged", function(p)
		if type(p) == "table" then
			setProfile(p)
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
		if manager.IsOpen("Fight") then
			Screen.Render()
		end
		if not answer.Accepted then
			setStatus(if answer.Reason == "Expired" then who .. " didn't answer in time." else who .. " declined your challenge.", P.NeonOrange)
		end
	end)
	local function whoIsHere()
		if manager.IsOpen("Fight") and currentTab == "PvP" then
			task.defer(Screen.Render)
		end
	end
	Players.PlayerAdded:Connect(whoIsHere)
	Players.PlayerRemoving:Connect(whoIsHere)

	-- Queue timer. The queue can also end elsewhere (the banner over the HUD has a button too).
	task.spawn(function()
		while container.Parent do
			local q = queue
			local label = queueTimer
			if label and label.Parent then
				if q then
					local t = math.floor(os.clock() - q.Since)
					label.Text = string.format("Searching...  %d:%02d", t // 60, t % 60)
				elseif manager.IsOpen("Fight") then
					Screen.Render()
				end
			end
			task.wait(0.5)
		end
	end)

	Screen.Render()
	fetchProfile()
end

-- Opens on the next opponent, whatever was looked at last time.
function Screen.OnOpen()
	chosen, tierShown = nil, nil
	if currentTab == "Watch" then
		shownKey = nil -- other fights are on by now
	end
	Screen.Render()
end

function Screen.Refresh()
	if Net then
		fetchProfile()
		Screen.Render()
	end
end

return Screen
