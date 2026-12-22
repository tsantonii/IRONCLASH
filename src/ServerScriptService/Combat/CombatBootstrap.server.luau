--!strict
-- CombatBootstrap
-- Owner: Person 2 (Combat). Starts combat once Person 1's Core is present.
--
-- On a branch without Core (ServerScriptService.Core.LoadoutService etc.), combat stays off and says so.
-- Once core-systems is merged, this wires RobotService and BattleService to Core's PlayerDataService,
-- LoadoutService and RemoteGuard, Person 3's WorldEventService (if present) for world modifiers, and
-- runs ONE update loop (once a second) for every battle in the server.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = script.Parent
local Core = ServerScriptService:FindFirstChild("Core")

local function coreModule(name: string): any
	local m = Core and Core:FindFirstChild(name)
	return if m then require(m) :: any else nil
end

local PlayerDataService = coreModule("PlayerDataService")
local LoadoutService = coreModule("LoadoutService")
local RemoteGuard = coreModule("RemoteGuard")

if not (PlayerDataService and LoadoutService and RemoteGuard) then
	warn("[Combat] Core services not found (core-systems not merged): combat is idle. Its logic is tested on its own.")
	return
end

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local RobotService = require(Combat.RobotService)
local BattleService = require(Combat.BattleService)
local SavedRobots = require(Combat.SavedRobots)
local Leaderboard = require(Combat.Leaderboard)
local CombatRemotes = require(Combat.CombatRemotes)
local StyleService = require(Combat.StyleService)

-- Check combat's categories still match Core's, so a renamed stat fails loudly here, not mid-fight.
local componentsModule = ReplicatedStorage.Config:FindFirstChild("Components")
if componentsModule then
	local Components = require(componentsModule) :: any
	for category, stats in CombatConfig.CategoryStats do
		local coreStats = Components.CategoryStats[category]
		assert(coreStats and #coreStats == #stats, "[Combat] category mismatch with Core: " .. category)
		for _, stat in stats do
			assert(table.find(coreStats, stat), "[Combat] stat " .. stat .. " missing from Core's " .. category)
		end
	end
end

-- Remotes must be declared in Core's Definitions (see CombatRemotes); warn if they aren't yet.
local Definitions = require(ReplicatedStorage.Remotes.Definitions) :: any
for name in CombatRemotes.Definitions do
	if Definitions[name] == nil then
		warn("[Combat] remote " .. name .. " is not declared in Remotes.Definitions yet; combat remotes are off")
		return
	end
end

local function send(player: Player, name: string, payload: any)
	RemoteGuard.Fire(player, name, payload)
end

local worldModule = ServerScriptService:FindFirstChild("Services") and ServerScriptService.Services:FindFirstChild("WorldEventService")
local WorldEventService = if worldModule then require(worldModule) :: any else nil

local robots = RobotService.new({ PlayerData = PlayerDataService, Loadouts = LoadoutService })
local leaderboard = Leaderboard.new()
local battles = BattleService.new({
	Robots = robots,
	Send = send,
	Broadcast = function(name, payload)
		RemoteGuard.FireAll(name, payload)
	end,
	-- Person 3's rings: Models tagged CombatRing with a RingId number (CombatConfig.Rings).
	GetRings = function()
		local ids = {}
		for _, ring in CollectionService:GetTagged(CombatConfig.Rings.Tag) do
			local id = ring:GetAttribute("RingId")
			if type(id) == "number" then
				table.insert(ids, id)
			end
		end
		return ids
	end,
	-- Person 3's WorldEventService has no combat modifiers yet (SHARED_CONTRACTS 13.5), so this is {} until it
	-- offers GetActiveModifiers. A missing or failing call never breaks a battle.
	GetWorld = function()
		if WorldEventService and type(WorldEventService.GetActiveModifiers) == "function" then
			local ok, modifiers = pcall(WorldEventService.GetActiveModifiers)
			if ok and type(modifiers) == "table" then
				return modifiers
			end
		end
		return {}
	end,
	-- Copies of players' robots, shared by every server: fought when nobody else is queued.
	SavedRobots = SavedRobots.new(),
	-- Ranked ratings go to the cross-server leaderboard.
	OnRatingChanged = function(player, rating)
		leaderboard:Submit(player.UserId, rating, player.DisplayName)
	end,
	OnBattleFinished = nil, -- Person 4: set with CombatServices.Battles:SetOnFinished(fn)
})

-- Other systems (Person 4's rewards, tournaments) reach combat through this shared table.
-- Rollable fighting styles, paid in Credits through Core.
local CurrencyService = coreModule("CurrencyService")
local styles = CurrencyService and StyleService.new({ Robots = robots, Currency = CurrencyService })

local shared = require(Combat.CombatServices) :: any
shared.Styles = styles
shared.Robots = robots
shared.Battles = battles
shared.Leaderboard = leaderboard

CombatRemotes.BindAll(function(name, handler)
	RemoteGuard.Bind(name, handler)
end, { Robots = robots, Battles = battles, Players = Players, Send = send, Leaderboard = leaderboard, Styles = styles })

-- Deleting a robot preset moves the presets above it down; robot names and styles follow them.
if type(LoadoutService.OnLoadoutDeleted) == "function" then
	LoadoutService.OnLoadoutDeleted(function(player, deleted)
		robots:OnLoadoutDeleted(player, deleted)
	end)
end

PlayerDataService.OnLoaded(function(player)
	robots:RefilterNames(player)
	-- Players who played ranked before the leaderboard existed appear once they join.
	local area = robots:GetArea(player)
	if area and area.Pvp.Games > 0 then
		leaderboard:Submit(player.UserId, area.Pvp.Rating, player.DisplayName)
	end
end)

-- Runs before Core's final save, so a player who quits mid-fight still has the forfeit saved.
-- PlayerRemoving below stays as a fallback (RemovePlayer does nothing the second time).
if PlayerDataService.OnReleasing then
	PlayerDataService.OnReleasing(function(player)
		battles:RemovePlayer(player)
	end)
end

Players.PlayerRemoving:Connect(function(player)
	battles:RemovePlayer(player)
	robots:RemovePlayer(player)
end)

task.spawn(function()
	while true do
		task.wait(1)
		local ok, err = pcall(battles.Update, battles)
		if not ok then
			warn("[Combat] update failed: " .. tostring(err))
		end
	end
end)

-- The leaderboard writes ratings and reads the top list once a minute (DataStore calls stay well under
-- the limits). New boards (parts tagged "RankedLeaderboard") are filled as soon as they appear.
task.spawn(function()
	while true do
		local ok, err = pcall(leaderboard.Refresh, leaderboard)
		if not ok then
			warn("[Combat] leaderboard refresh failed: " .. tostring(err))
		end
		task.wait(CombatConfig.Leaderboard.RefreshSeconds)
	end
end)
CollectionService:GetInstanceAddedSignal(Leaderboard.Tag):Connect(function(part)
	pcall(Leaderboard.RenderBoard, part, leaderboard:Get().Entries)
end)
