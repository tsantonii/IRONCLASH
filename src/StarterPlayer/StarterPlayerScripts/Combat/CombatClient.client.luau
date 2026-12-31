--!strict
-- CombatClient
-- Owner: Person 2 (Combat). Plays battles the server sends, and shows challenge invitations.
-- Menus (start PvE, queue, challenge, spectate) are Person 3's UI and call Shared.Combat.CombatNet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat")
local CombatNet = require(Combat:WaitForChild("CombatNet")) :: any
local CombatPresenter = require(Combat:WaitForChild("CombatPresenter")) :: any
local MatchPlayback = require(Combat:WaitForChild("MatchPlayback")) :: any
local CoreClient = require(ReplicatedStorage.Shared:WaitForChild("CoreClient")) :: any

local MeshRobots = require(Combat:WaitForChild("MeshRobots")) :: any
local Opponents = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("CombatOpponents")) :: any
local CombatConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("CombatConfig")) :: any
local Theme = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("World"):WaitForChild("Theme")) :: any
local ProgressionClient = require(ReplicatedStorage.Shared:WaitForChild("ProgressionClient")) :: any

local player = Players.LocalPlayer
local current: any = nil
local pendingSummary: { [string]: any } = {}
local rewards: { [string]: any } = {} -- BattleReward notices, for the result card
local prompts: { [ScreenGui]: true } = {} -- open challenge invitations

local function closePrompts()
	for gui in prompts do
		gui:Destroy()
	end
	table.clear(prompts)
end

-- Searching for another match after "Next match" on the victory card: a small pill with a way out.
local searching: ScreenGui? = nil
local function stopSearching()
	if searching then
		searching:Destroy()
		searching = nil
	end
end
local function showSearching()
	stopSearching()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatSearching"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 25
	local pill = Instance.new("Frame")
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, 104)
	pill.Size = UDim2.fromOffset(370, 56)
	pill.BackgroundColor3 = Theme.Palette.Steel900
	pill.Parent = gui
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 14)
	round.Parent = pill
	local edge = Instance.new("UIStroke")
	edge.Color = Color3.fromRGB(255, 190, 80)
	edge.Thickness = 2
	edge.Parent = pill
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(20, 0)
	text.Size = UDim2.new(1, -120, 1, 0)
	text.Font = Theme.Fonts.Heading
	text.TextSize = 17
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Parent = pill
	local stop = Instance.new("TextButton")
	stop.AnchorPoint = Vector2.new(1, 0.5)
	stop.Position = UDim2.new(1, -7, 0.5, 0)
	stop.Size = UDim2.fromOffset(92, 44)
	stop.BackgroundColor3 = Color3.fromRGB(190, 60, 66)
	stop.TextColor3 = Color3.new(1, 1, 1)
	stop.Font = Theme.Fonts.Heading
	stop.TextSize = 16
	stop.Text = "Stop"
	stop.Parent = pill
	round:Clone().Parent = stop
	stop.Activated:Connect(function()
		CombatNet.LeaveQueue()
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
	searching = gui
	local since = os.clock()
	task.spawn(function()
		while searching == gui do
			local s = math.floor(os.clock() - since)
			text.Text = string.format("🔎 Finding a match  %d:%02d", s // 60, s % 60)
			task.wait(0.5)
		end
	end)
end
CombatPresenter.Searching.Event:Connect(showSearching)
CombatNet.QueueLeft.Event:Connect(stopSearching)

local function play(packet: any)
	if MatchPlayback.Validate(packet) ~= nil then
		warn("[CombatClient] ignored a malformed battle packet")
		return
	end
	-- A battle is starting (often the challenge just accepted): invitations are stale now.
	if packet.YourSide then
		closePrompts()
		stopSearching()
	end
	if current then
		current:Destroy()
		current = nil
	end
	-- The player's comfort settings (Core's Settings screen): ReducedMotion and SoundEffects.
	local settings = nil
	pcall(function()
		local profile = CoreClient.GetProfile()
		settings = profile and profile.Settings
	end)
	local ok, presenter = pcall(CombatPresenter.new, packet, CombatPresenter.ComfortFrom(settings))
	if not ok then
		warn("[CombatClient] could not show battle: " .. tostring(presenter))
		return
	end
	current = presenter
	presenter.Finished.Event:Connect(function()
		if current == presenter then
			current = nil
		end
	end)
	local summary = pendingSummary[packet.BattleId]
	if summary then
		pendingSummary[packet.BattleId] = nil
		presenter:ShowSummary(summary, rewards[packet.BattleId])
	end
end

local function finished(summary: any)
	if type(summary) ~= "table" then
		return
	end
	if summary.Reason == "Cancelled" then
		-- The player we were watching left a campaign fight: nobody won, so just give the camera back.
		if current and current.Packet.BattleId == summary.BattleId then
			current:Destroy()
			current = nil
		end
	elseif current and current.Packet.BattleId == summary.BattleId then
		current:ShowSummary(summary, rewards[summary.BattleId])
	else
		pendingSummary[summary.BattleId] = summary
	end
end

-- Minimal invitation prompt (Person 3 can replace it; it only calls CombatNet.RespondChallenge).
local function challengePrompt(challenge: any)
	if type(challenge) ~= "table" then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatChallenge"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.Position = UDim2.new(0.5, 0, 0, 120)
	card.Size = UDim2.fromOffset(440, 178)
	card.BackgroundColor3 = Theme.Palette.Steel900
	card.Parent = gui
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 12)
	round.Parent = card
	local edge = Instance.new("UIStroke")
	edge.Color = Theme.Palette.Gold
	edge.Thickness = 2
	edge.Parent = card
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(12, 12)
	text.Size = UDim2.new(1, -24, 0, 28)
	text.Font = Theme.Fonts.Heading
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextScaled = true
	local from = challenge.FromName or "Someone"
	text.Text = string.format("%s challenges you!", from)
	local rules = CombatConfig.ChallengeRules[challenge.Rule or "Classic"] or CombatConfig.ChallengeRules.Classic
	local detail = text:Clone()
	detail.Position = UDim2.fromOffset(12, 46)
	detail.Size = UDim2.new(1, -24, 0, 20)
	detail.TextColor3 = rules.Color
	detail.Text = string.format("%s %s  ·  %s", rules.Icon, rules.DisplayName, if (challenge.BestOf or 1) > 1 then "best of " .. challenge.BestOf else "single fight")
	detail.Parent = card
	local what = detail:Clone()
	what.Position = UDim2.fromOffset(12, 72)
	what.Size = UDim2.new(1, -24, 0, 18)
	what.Font = Theme.Fonts.Body
	what.TextColor3 = Color3.fromRGB(190, 195, 210)
	what.Text = rules.Description
	what.Parent = card
	text.Parent = card
	local function button(label: string, x: number, color: Color3, accept: boolean)
		local b = Instance.new("TextButton")
		b.Position = UDim2.fromOffset(x, 106)
		b.Size = UDim2.fromOffset(202, 58)
		b.BackgroundColor3 = color
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Theme.Fonts.Heading
		b.TextSize = 20
		b.Text = label
		b.Parent = card
		round:Clone().Parent = b
		b.Activated:Connect(function()
			prompts[gui] = nil
			gui:Destroy()
			CombatNet.RespondChallenge(challenge.ChallengeId, accept)
		end)
	end
	button("Fight", 12, Color3.fromRGB(60, 170, 90), true)
	button("Decline", 226, Color3.fromRGB(150, 60, 60), false)
	gui.Parent = player:WaitForChild("PlayerGui")
	prompts[gui] = true
	task.delay(challenge.ExpiresIn or 30, function()
		prompts[gui] = nil
		gui:Destroy()
	end)
end

-- What the fight paid (Person 4's notice). It may come before or after the summary.
task.spawn(ProgressionClient.OnNotice, function(notice)
	if notice.Type == "BattleReward" and type(notice.BattleId) == "string" then
		rewards = { [notice.BattleId] = notice } -- only the last fight's matters
		if current and current.Packet.BattleId == notice.BattleId then
			current:ShowRewards(notice)
		end
	end
end)

-- Each waits (in its own thread) until the server has created that remote.
task.spawn(CombatNet.On, "Combat_BattleStarted", play)
task.spawn(CombatNet.On, "Combat_BattleFinished", finished)
task.spawn(CombatNet.On, "Combat_ChallengeReceived", challengePrompt)
task.spawn(CombatNet.On, "Combat_BattleUpdate", function(update)
	if type(update) == "table" and current and current.Packet.BattleId == update.BattleId then
		current:Update(update)
	end
end)
task.spawn(CombatNet.On, "Combat_BattleSpeed", function(info)
	if type(info) == "table" and current and current.Packet.BattleId == info.BattleId then
		current:SetBattleSpeed(info)
	end
end)

-- The battle feed for TVs and billboards (Shared.Combat.BattleFeed): always running, so any screen can read it.
local BattleFeed = require(Combat:WaitForChild("BattleFeed")) :: any
BattleFeed.Start()

---------------------------------------------------------------- Watching a ring
-- Walking up to one of Person 3's rings (CombatConfig.Rings) while a fight is on there spectates it;
-- walking away gives the normal camera back. Never while the player is in a fight of their own.
local CollectionService = game:GetService("CollectionService")
local R = CombatConfig.Rings
local watching: string? = nil -- battle id this script started spectating

local function ringNear(position: Vector3): number?
	local best, bestDistance = nil, math.huge
	for _, ring in CollectionService:GetTagged(R.Tag) do
		local id = ring:GetAttribute("RingId")
		if type(id) == "number" and (ring:IsA("Model") or ring:IsA("BasePart")) then
			local centre = if ring:IsA("Model") then ring:GetPivot().Position else (ring :: BasePart).Position
			local radius = ring:GetAttribute("WatchRadius")
			local distance = (centre - position).Magnitude
			if distance <= (if type(radius) == "number" then radius else R.WatchRadius) and distance < bestDistance then
				best, bestDistance = id, distance
			end
		end
	end
	return best
end

local function stopWatching()
	if watching == nil then
		return
	end
	local id = watching
	watching = nil
	task.spawn(CombatNet.StopSpectating)
	if current and current.YourSide == nil and current.Packet.BattleId == id then
		current:Destroy()
		current = nil
	end
end

-- Gets the robots of the campaign page the menu opens on ready before it is opened, a little at a time.
local pageReady: any = nil
local function preparePage(profile: any)
	local done = if type(profile) == "table" and type(profile.Pve) == "table" then tonumber(profile.Pve.Cleared) or 0 else 0
	local page: any = nil
	for _, tier in Opponents.Tiers do
		if page == nil or done + 1 >= tier.Levels[1] then
			page = tier
		end
	end
	if page == nil or page == pageReady then
		return
	end
	pageReady = page
	local ids = {}
	for level = page.Levels[1], page.Levels[2] do
		local opponent = Opponents.Get(level)
		if opponent then
			table.insert(ids, opponent.Character)
		end
	end
	MeshRobots.Preload(ids)
end
task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	task.wait(3) -- let the game settle first
	preparePage(CombatNet.GetProfile())
	CombatNet.On("Combat_ProfileChanged", preparePage)
end)

task.spawn(function()
	while true do
		task.wait(R.CheckSeconds)
		local ownFight = current ~= nil and current.YourSide ~= nil
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if ownFight or root == nil then
			if ownFight then
				watching = nil -- the server stops spectating when a fight of your own starts
			end
			continue
		end
		local ringId = ringNear(root.Position)
		local target = nil
		if ringId then
			for _, b in BattleFeed.GetLive() do
				if b.RingId == ringId and b.Winner == nil then
					target = b.BattleId
				end
			end
		end
		if target == nil then
			-- Walked away (or the fight ended): give the camera back once its result card is gone.
			if watching and (ringId == nil or not (current and current.Packet.BattleId == watching)) then
				stopWatching()
			end
		elseif target ~= watching then
			stopWatching()
			local ok = CombatNet.Spectate(target)
			if ok then
				watching = target
			end
		end
	end
end)
