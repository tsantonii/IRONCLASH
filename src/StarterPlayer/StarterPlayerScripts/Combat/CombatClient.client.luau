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

local player = Players.LocalPlayer
local current: any = nil
local pendingSummary: { [string]: any } = {}
local prompts: { [ScreenGui]: true } = {} -- open challenge invitations

local function closePrompts()
	for gui in prompts do
		gui:Destroy()
	end
	table.clear(prompts)
end

local function play(packet: any)
	if MatchPlayback.Validate(packet) ~= nil then
		warn("[CombatClient] ignored a malformed battle packet")
		return
	end
	-- A battle is starting (often the challenge just accepted): invitations are stale now.
	if packet.YourSide then
		closePrompts()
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
		presenter:ShowSummary(summary)
	end
end

local function finished(summary: any)
	if type(summary) ~= "table" then
		return
	end
	if current and current.Packet.BattleId == summary.BattleId then
		current:ShowSummary(summary)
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
	card.Size = UDim2.fromOffset(340, 104)
	card.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
	card.Parent = gui
	Instance.new("UICorner").Parent = card
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(12, 8)
	text.Size = UDim2.new(1, -24, 0, 40)
	text.Font = Enum.Font.GothamBold
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextScaled = true
	local from = challenge.FromName or "Someone"
	text.Text = string.format("%s challenges you%s!", from, if (challenge.BestOf or 1) > 1 then " (best of 3)" else "")
	text.Parent = card
	local function button(label: string, x: number, color: Color3, accept: boolean)
		local b = Instance.new("TextButton")
		b.Position = UDim2.fromOffset(x, 54)
		b.Size = UDim2.fromOffset(150, 40)
		b.BackgroundColor3 = color
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 16
		b.Text = label
		b.Parent = card
		Instance.new("UICorner").Parent = b
		b.Activated:Connect(function()
			prompts[gui] = nil
			gui:Destroy()
			CombatNet.RespondChallenge(challenge.ChallengeId, accept)
		end)
	end
	button("Fight", 12, Color3.fromRGB(60, 170, 90), true)
	button("Decline", 178, Color3.fromRGB(150, 60, 60), false)
	gui.Parent = player:WaitForChild("PlayerGui")
	prompts[gui] = true
	task.delay(challenge.ExpiresIn or 30, function()
		prompts[gui] = nil
		gui:Destroy()
	end)
end

-- Each waits (in its own thread) until the server has created that remote.
task.spawn(CombatNet.On, "Combat_BattleStarted", play)
task.spawn(CombatNet.On, "Combat_BattleFinished", finished)
task.spawn(CombatNet.On, "Combat_ChallengeReceived", challengePrompt)
