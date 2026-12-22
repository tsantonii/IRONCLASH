--!strict
-- MatchPlayback
-- Owner: Person 2 (Combat). Shared, pure logic (no rendering, no clock).
--
-- Turns a battle packet (Combat_BattleStarted) into a timeline the presentation follows:
--   Intro -> game 1 events -> gap -> game 2 ... -> Outro -> Done
-- The caller advances it with real seconds; it returns the steps that happened, in order:
--   { Kind = "Intro" }                                  entrances start
--   { Kind = "GameStart", Game = n }                    a game of the series begins
--   { Kind = "Event", Game = n, Event = BattleEvent }   one punch / ability / burn / mechanic / KO
--   { Kind = "GameEnd", Game = n, Result = BattleResult }
--   { Kind = "Outro", Winner = side | "Draw" }          victory and defeat poses
--   { Kind = "Done" }
-- Spectators joining late pass the packet's Elapsed: everything before it is skipped silently and
-- GetState() still reports the right health and energy.
-- Speed can be changed (slow motion on big hits) without changing what happens.

local MatchPlayback = {}
MatchPlayback.__index = MatchPlayback

local function isNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function isSide(v: any): boolean
	return v == "A" or v == "B"
end

-- Checks the parts of a packet the playback relies on. Nil if fine, else a reason.
function MatchPlayback.Validate(packet: any): string?
	if type(packet) ~= "table" or type(packet.Games) ~= "table" or #packet.Games == 0 or #packet.Games > 5 then
		return "InvalidPacket"
	end
	for _, key in { "Intro", "Outro", "Gap" } do
		if not isNumber(packet[key]) or packet[key] < 0 or packet[key] > 30 then
			return "InvalidPacket"
		end
	end
	for g, game in packet.Games do
		if type(game) ~= "table" or type(game.Events) ~= "table" or not isNumber(game.Duration) or game.Duration < 0 or game.Duration > 300 then
			return "InvalidGame:" .. tostring(g)
		end
		for _, key in { "StartHealth", "FinalHealth" } do
			local h = game[key]
			if type(h) ~= "table" or not isNumber(h.A) or not isNumber(h.B) then
				return "InvalidGame:" .. tostring(g)
			end
		end
		local last = 0
		for i, e in game.Events do
			if type(e) ~= "table" or not isNumber(e.T) or e.T < last or e.T > game.Duration + 0.01 or not isSide(e.Actor)
				or type(e.Health) ~= "table" or not isNumber(e.Health.A) or not isNumber(e.Health.B) then
				return "InvalidEvent:" .. g .. ":" .. i
			end
			last = e.T
		end
	end
	return nil
end

function MatchPlayback.new(packet: any)
	local reason = MatchPlayback.Validate(packet)
	if reason then
		error("MatchPlayback.new: " .. reason, 2)
	end
	local self = setmetatable({}, MatchPlayback)
	self._packet = packet
	self._speed = 1
	self._time = 0
	self._cursor = 0 -- index into the flattened timeline
	self._timeline = MatchPlayback._buildTimeline(packet)
	self._state = { Game = 1, Health = table.clone(packet.Games[1].StartHealth), Energy = { A = 0, B = 0 }, Phase = "Intro" }
	self._done = false
	local elapsed = packet.Elapsed
	if isNumber(elapsed) and elapsed > 0 then
		self:_advanceTo(elapsed, true)
	end
	return self
end

-- Every step with its absolute time from the start of the battle.
function MatchPlayback._buildTimeline(packet: any): { any }
	local timeline = { { At = 0, Step = { Kind = "Intro" } } }
	local t = packet.Intro
	for g, game in packet.Games do
		if g > 1 then
			t += packet.Gap
		end
		table.insert(timeline, { At = t, Step = { Kind = "GameStart", Game = g } })
		for _, e in game.Events do
			table.insert(timeline, { At = t + e.T, Step = { Kind = "Event", Game = g, Event = e } })
		end
		t += game.Duration
		table.insert(timeline, { At = t, Step = { Kind = "GameEnd", Game = g, Result = game } })
	end
	table.insert(timeline, { At = t, Step = { Kind = "Outro", Winner = packet.Winner } })
	t += packet.Outro
	table.insert(timeline, { At = t, Step = { Kind = "Done" } })
	return timeline
end

function MatchPlayback:TotalTime(): number
	return self._timeline[#self._timeline].At
end

function MatchPlayback:GetTime(): number
	return self._time
end

function MatchPlayback:SetSpeed(speed: number)
	assert(isNumber(speed) and speed > 0 and speed <= 10, "speed must be between 0 and 10")
	self._speed = speed
end

function MatchPlayback:GetSpeed(): number
	return self._speed
end

function MatchPlayback:IsDone(): boolean
	return self._done
end

--[[
	The rest of the fight changed (BattlePatch): carry on with the new packet from the same moment.
	`from` is the battle time from which it is different. Anything new that should already have happened comes with
	the next Advance if it is under half a second old, and is skipped silently if it is older. False if the fight was over here already.
]]
function MatchPlayback:Patch(packet: any, from: number): boolean
	local phase = self._state.Phase
	if self._done or phase == "Outro" or phase == "Done" then
		return false
	end
	local time = self._time
	local cut = math.max(from, time - 0.5) - 1e-6
	self._packet = packet
	self._timeline = MatchPlayback._buildTimeline(packet)
	self._cursor = 0
	self._state = { Game = 1, Health = table.clone(packet.Games[1].StartHealth), Energy = { A = 0, B = 0 }, Phase = "Intro" }
	for _, entry in self._timeline do
		if entry.At > time or entry.At >= cut then
			break
		end
		self._cursor += 1
		self:_apply(entry.Step)
	end
	return true
end

-- Current game, health, energy and phase ("Intro", "Fighting", "Gap", "Outro", "Done").
function MatchPlayback:GetState(): any
	local s = self._state
	return { Game = s.Game, Health = table.clone(s.Health), Energy = table.clone(s.Energy), Phase = s.Phase }
end

function MatchPlayback:_apply(step: any)
	local s = self._state
	if step.Kind == "GameStart" then
		s.Game = step.Game
		s.Health = table.clone(self._packet.Games[step.Game].StartHealth)
		s.Phase = "Fighting"
	elseif step.Kind == "Event" then
		s.Health = table.clone(step.Event.Health)
		if type(step.Event.Energy) == "table" then
			s.Energy = table.clone(step.Event.Energy)
		end
	elseif step.Kind == "GameEnd" then
		s.Health = table.clone(step.Result.FinalHealth)
		s.Phase = "Gap"
	elseif step.Kind == "Outro" then
		s.Phase = "Outro"
	elseif step.Kind == "Done" then
		s.Phase = "Done"
		self._done = true
	end
end

function MatchPlayback:_advanceTo(time: number, silent: boolean): { any }
	local steps = {}
	self._time = math.min(time, self:TotalTime())
	while self._cursor < #self._timeline and self._timeline[self._cursor + 1].At <= self._time do
		self._cursor += 1
		local step = self._timeline[self._cursor].Step
		self:_apply(step)
		if not silent then
			table.insert(steps, step)
		end
	end
	return steps
end

-- Moves forward dt real seconds (times the speed). Returns the steps that happened.
function MatchPlayback:Advance(dt: number): { any }
	assert(isNumber(dt) and dt >= 0, "dt must be a number of seconds")
	if self._done then
		return {}
	end
	return self:_advanceTo(self._time + dt * self._speed, false)
end

-- Jumps to the end (a Skip button). Returns the remaining steps' final Outro and Done.
function MatchPlayback:Skip(): { any }
	local all = self:_advanceTo(self:TotalTime(), false)
	local tail = {}
	for _, step in all do
		if step.Kind == "Outro" or step.Kind == "Done" or step.Kind == "GameEnd" then
			table.insert(tail, step)
		end
	end
	return tail
end

-- Ends the battle right here with another result than the log's (someone left): everything still to come is
-- dropped, health stays as it is, and the next Advance returns Outro (with this winner) and Done.
function MatchPlayback:Stop(winner: string)
	for i = #self._timeline, self._cursor + 1, -1 do
		self._timeline[i] = nil
	end
	table.insert(self._timeline, { At = self._time, Step = { Kind = "Outro", Winner = winner } })
	table.insert(self._timeline, { At = self._time, Step = { Kind = "Done" } })
	self._done = false
end

return MatchPlayback
