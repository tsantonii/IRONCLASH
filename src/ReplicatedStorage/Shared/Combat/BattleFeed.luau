--!strict
-- BattleFeed
-- Owner: Person 2 (Combat). Client-only. The fights happening in this server, for Person 3's TVs and
-- billboards.
--
-- The server sends each public battle once when it starts (Combat_FeedStarted, the whole fight log) and
-- once when it ends (Combat_FeedFinished); while its fighters hit timing circles, what changed (Combat_FeedUpdate). Health at any moment comes from replaying that log locally,
-- so screens cost no extra network traffic however often they redraw. Battles already running when the
-- player joined are fetched once (Combat_GetFeed).
--
--   local BattleFeed = require(ReplicatedStorage.Shared.Combat.BattleFeed)
--   BattleFeed.Start()                       -- once per client (safe to call again)
--   BattleFeed.Changed.Event:Connect(fn)     -- a battle started or finished
--   for _, b in BattleFeed.GetLive() do      -- call when drawing (e.g. a few times a second)
--     -- b = { BattleId, Mode, BestOf, RingId?, Game, Phase, Winner?, Saved,
--     --       Forfeit (someone left; Winner is the one who stayed),
--     --       A = { Name, Owner?, Health, MaxHealth }, B = { ... } }
--   end
-- Finished battles stay in the list for KeepFinishedSeconds with Winner set ("A" | "B" | "Draw").
-- Cancelled ones (the player left a campaign fight) go at once: nobody won.

local MatchPlayback = require(script.Parent.MatchPlayback)
local CombatNet = require(script.Parent.CombatNet)
local BattlePatch = require(script.Parent.BattlePatch) :: any

local BattleFeed = {}
BattleFeed.Changed = Instance.new("BindableEvent")
BattleFeed.KeepFinishedSeconds = 8

type Entry = { Packet: any, Playback: any, Clock: number, Winner: string?, FinishedAt: number?, Forfeit: boolean?, From: number? }
local battles: { [string]: Entry } = {}
local started = false

-- Adds a battle from a spectator packet. Returns false if the packet is malformed. Exposed for tests.
function BattleFeed._add(packet: any, now: number?): boolean
	if type(packet) ~= "table" or type(packet.BattleId) ~= "string" or MatchPlayback.Validate(packet) ~= nil then
		return false
	end
	local ok, playback = pcall(MatchPlayback.new, packet)
	if not ok then
		return false
	end
	if type(packet.Speed) == "number" and packet.Speed > 0 and packet.Speed <= 10 then
		playback:SetSpeed(packet.Speed)
	end
	battles[packet.BattleId] = { Packet = packet, Playback = playback, Clock = now or os.clock() }
	BattleFeed.Changed:Fire()
	return true
end

function BattleFeed._finish(summary: any, now: number?)
	if type(summary) ~= "table" or type(summary.BattleId) ~= "string" then
		return
	end
	local entry = battles[summary.BattleId]
	if entry then
		local t = now or os.clock()
		entry.Winner = if summary.Winner == "A" or summary.Winner == "B" or summary.Winner == "Draw" then summary.Winner else nil
		entry.FinishedAt = t
		if entry.Winner == nil then
			battles[summary.BattleId] = nil
		elseif summary.Reason == "Forfeit" then
			entry.Forfeit = true
			entry.Playback:Advance(math.max(0, t - entry.Clock))
			entry.Clock = t
			entry.Playback:Stop(entry.Winner)
		end
		BattleFeed.Changed:Fire()
	end
end

-- The rest of a fight changed (BattlePatch).
function BattleFeed._update(update: any, now: number?)
	local entry = type(update) == "table" and battles[update.BattleId]
	local packet = entry and BattlePatch.Apply(entry.Packet, update)
	if not packet then
		return
	end
	local t = now or os.clock()
	entry.Playback:Advance(math.max(0, t - entry.Clock))
	entry.Clock = t
	local from = BattlePatch.From(packet, update)
	if entry.Playback:Patch(packet, from) then
		entry.Packet, entry.From = packet, from
	end
end

-- A fight's 2x button was used: { BattleId, Speed, Position }.
function BattleFeed._speed(info: any, now: number?)
	local entry = type(info) == "table" and battles[info.BattleId]
	if not entry or type(info.Speed) ~= "number" or info.Speed <= 0 or info.Speed > 10 then
		return
	end
	local t = now or os.clock()
	entry.Playback:Advance(math.max(0, t - entry.Clock))
	entry.Clock = t
	entry.Playback:SetSpeed(info.Speed)
end

-- How fast a fight is playing (1 if it isn't known).
function BattleFeed.GetSpeed(id: string): number
	local entry = battles[id]
	return if entry then entry.Playback:GetSpeed() else 1
end

function BattleFeed._clear()
	table.clear(battles)
end

local function side(entry: Entry, s: string, state: any): any
	local f = entry.Packet.Fighters[s] or {}
	local game = entry.Packet.Games[state.Game] or entry.Packet.Games[1]
	return {
		Name = f.Name,
		Owner = f.OwnerName,
		Health = math.max(0, state.Health[s] or 0),
		MaxHealth = math.max(1, game.StartHealth[s] or 1),
	}
end

-- Every live (and recently finished) public battle, as it stands right now. Never yields.
function BattleFeed.GetLive(now: number?): { any }
	local t = now or os.clock()
	local list = {}
	for id, entry in battles do
		if entry.FinishedAt and t - entry.FinishedAt > BattleFeed.KeepFinishedSeconds then
			battles[id] = nil
			continue
		end
		local dt = t - entry.Clock
		if dt > 0 then
			entry.Playback:Advance(dt)
			entry.Clock = t
		end
		local state = entry.Playback:GetState()
		table.insert(list, {
			BattleId = id,
			Mode = entry.Packet.Mode,
			Rule = entry.Packet.Rule,
			RingId = entry.Packet.RingId,
			BestOf = entry.Packet.BestOf,
			Game = state.Game,
			Phase = state.Phase,
			Winner = entry.Winner,
			Forfeit = entry.Forfeit == true,
			Saved = entry.Packet.Fighters.B and entry.Packet.Fighters.B.Saved == true,
			A = side(entry, "A", state),
			B = side(entry, "B", state),
		})
	end
	table.sort(list, function(a, b)
		return a.BattleId < b.BattleId
	end)
	return list
end

-- The fight log itself, how many seconds in it is, and from which second the last update changed it, for showing the
-- fight. Nil if it isn't live. Read only. A new table means the rest of the fight changed (FightStage:Patch).
function BattleFeed.GetPacket(id: string): (any, number, number?)
	local entry = battles[id]
	if entry == nil then
		return nil, 0
	end
	return entry.Packet, entry.Playback:GetTime() + math.max(0, os.clock() - entry.Clock) * entry.Playback:GetSpeed(), entry.From
end

-- Connects to the server's feed and fetches battles already running. Yields until the remotes exist,
-- so it runs in its own thread.
function BattleFeed.Start()
	if started then
		return
	end
	started = true
	task.spawn(CombatNet.On, "Combat_FeedStarted", function(packet)
		BattleFeed._add(packet)
	end)
	task.spawn(CombatNet.On, "Combat_BattleSpeed", function(info)
		BattleFeed._speed(info)
	end)
	task.spawn(CombatNet.On, "Combat_FeedUpdate", function(update)
		BattleFeed._update(update)
	end)
	task.spawn(CombatNet.On, "Combat_FeedFinished", function(summary)
		BattleFeed._finish(summary)
	end)
	task.spawn(function()
		local list = CombatNet.GetFeed()
		if type(list) == "table" then
			for _, packet in list do
				if battles[packet.BattleId] == nil then
					BattleFeed._add(packet)
				end
			end
		end
	end)
end

return BattleFeed
