--!strict
-- MatchPlayback
-- Owner: Person 2 (Combat)
-- Plays back a finished match (the MatchResult from ServerScriptService.Combat.MatchSimulator) over time,
-- so animations, sounds, health bars and spectators can follow the fight punch by punch.
--
-- It does no rendering and reads no clock: the caller moves it forward, for example
--   local playback = MatchPlayback.new(result)
--   RunService.Heartbeat:Connect(function(dt)
--       for _, step in playback:Advance(dt) do
--           -- step.Kind is "Hit", "Miss", "KO" or "End"; play the matching animation or effect
--       end
--   end)
-- Shared so both the server (spectating, timing rewards) and clients (UI, effects) can use it.
-- Results reaching a client come from the server, but they are still checked before use.

export type Side = "A" | "B"

export type Step = {
	Kind: "Hit" | "Miss" | "KO" | "End",
	Time: number, -- match seconds when it happened
	Attacker: Side?, -- nil for End
	Target: Side?, -- nil for End
	Damage: number, -- 0 for Miss and End
	Health: { A: number, B: number }, -- both robots' health after this step
	Winner: (Side | "Draw")?, -- only on End
	EndReason: string?, -- only on End: "KO", "Decision" or "Draw"
}

local MatchPlayback = {}
MatchPlayback.__index = MatchPlayback

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isSide(value: any): boolean
	return value == "A" or value == "B"
end

-- Checks the parts of a MatchResult playback relies on. Returns nil if fine, or a reason.
function MatchPlayback.Validate(result: any): string?
	if type(result) ~= "table" or type(result.Events) ~= "table" then
		return "InvalidResult"
	end
	for _, key in { "StartHealth", "FinalHealth" } do
		local health = result[key]
		if type(health) ~= "table" or not isNumber(health.A) or not isNumber(health.B) then
			return "Invalid" .. key
		end
	end
	if not (isSide(result.Winner) or result.Winner == "Draw") or not isNumber(result.Duration) then
		return "InvalidResult"
	end
	local last = 0
	for index, event in result.Events do
		if type(index) ~= "number" or type(event) ~= "table" or not isSide(event.Attacker)
			or not isNumber(event.Time) or event.Time < last or not isNumber(event.Damage)
			or not isNumber(event.TargetHealth) or type(event.Missed) ~= "boolean" then
			return "InvalidEvent:" .. tostring(index)
		end
		last = event.Time
	end
	return nil
end

-- Creates a playback at time 0. Errors on a malformed result (use Validate first for untrusted data).
-- speed: playback rate, 1 = real time (default), 2 = twice as fast.
function MatchPlayback.new(result: any, speed: number?)
	local reason = MatchPlayback.Validate(result)
	if reason then
		error("MatchPlayback.new: " .. reason, 2)
	end
	assert(speed == nil or (isNumber(speed) and (speed :: number) > 0), "MatchPlayback.new: speed must be above 0")
	local self = setmetatable({}, MatchPlayback)
	self._result = result
	self._speed = speed or 1
	self._time = 0
	self._nextIndex = 1
	self._ended = false
	self._health = { A = result.StartHealth.A, B = result.StartHealth.B }
	return self
end

function MatchPlayback:SetSpeed(speed: number)
	assert(isNumber(speed) and speed > 0, "MatchPlayback:SetSpeed: speed must be above 0")
	self._speed = speed
end

-- Current match time in seconds.
function MatchPlayback:GetTime(): number
	return self._time
end

-- Both robots' health as of the current time.
function MatchPlayback:GetHealth(): { A: number, B: number }
	return { A = self._health.A, B = self._health.B }
end

-- Health as a fraction of full health (0 to 1), for health bars.
function MatchPlayback:GetHealthFraction(): { A: number, B: number }
	local start = self._result.StartHealth
	local function fraction(side: Side): number
		return if start[side] > 0 then math.clamp(self._health[side] / start[side], 0, 1) else 0
	end
	return { A = fraction("A"), B = fraction("B") }
end

function MatchPlayback:IsFinished(): boolean
	return self._ended
end

function MatchPlayback:_endStep(): Step
	self._ended = true
	local result = self._result
	self._health = { A = result.FinalHealth.A, B = result.FinalHealth.B }
	return {
		Kind = "End",
		Time = result.Duration,
		Damage = 0,
		Health = self:GetHealth(),
		Winner = result.Winner,
		EndReason = result.EndReason,
	}
end

-- Moves forward by dt real seconds (scaled by the speed) and returns every step that happened, in order.
-- The last call returns an End step once the match duration is reached; later calls return nothing.
function MatchPlayback:Advance(dt: number): { Step }
	assert(isNumber(dt) and dt >= 0, "MatchPlayback:Advance: dt must be a number of seconds")
	local steps: { Step } = {}
	if self._ended then
		return steps
	end
	local result = self._result
	self._time = math.min(self._time + dt * self._speed, result.Duration)
	local events = result.Events
	while self._nextIndex <= #events and events[self._nextIndex].Time <= self._time do
		local event = events[self._nextIndex]
		self._nextIndex += 1
		local target: Side = if event.Attacker == "A" then "B" else "A"
		self._health[target] = event.TargetHealth
		local kind = if event.Missed then "Miss" elseif event.TargetHealth <= 0 then "KO" else "Hit"
		table.insert(steps, {
			Kind = kind,
			Time = event.Time,
			Attacker = event.Attacker,
			Target = target,
			Damage = if event.Missed then 0 else event.Damage,
			Health = self:GetHealth(),
		} :: Step)
	end
	if self._time >= result.Duration and self._nextIndex > #events then
		table.insert(steps, self:_endStep())
	end
	return steps
end

-- Jumps straight to the end, for a "skip" button. Returns the End step.
function MatchPlayback:Skip(): Step?
	if self._ended then
		return nil
	end
	self._time = self._result.Duration
	self._nextIndex = #self._result.Events + 1
	return self:_endStep()
end

return MatchPlayback
