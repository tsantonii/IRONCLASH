--!strict
--[[
	SuspicionLog
	Owner: Person 1 (Core)

	Counts suspicious events per player (rejected clicks, rate-limited remotes,
	malformed payloads...) in one-minute windows, for analysis. It NEVER kicks or
	bans: fast clicking alone is not cheating. Moderation decisions are for humans.

	  log:Record(player, reason)          -- cheap; call on every rejection
	  log:GetCounts(player) -> { [reason]: count } for the current window
	  log.Flagged: Signal(player, reason, count)   -- fired once per window when a
	                                               -- reason crosses its threshold
	Thresholds: { [reason] = count } with "*" as the default.
]]

local Signal = require(game:GetService("ReplicatedStorage").Shared.Signal)

local SuspicionLog = {}
SuspicionLog.__index = SuspicionLog

SuspicionLog.WINDOW_SECONDS = 60

function SuspicionLog.new(deps: { clock: () -> number, log: (string) -> (), thresholds: { [string]: number } })
	return setmetatable({
		_deps = deps,
		_players = {} :: { [any]: { windowStart: number, counts: { [string]: number }, flagged: { [string]: boolean } } },
		Flagged = Signal.new(),
	}, SuspicionLog)
end

function SuspicionLog.Record(self: any, player: any, reason: string)
	local now = self._deps.clock()
	local entry = self._players[player]
	if entry == nil or now - entry.windowStart >= SuspicionLog.WINDOW_SECONDS then
		entry = { windowStart = now, counts = {}, flagged = {} }
		self._players[player] = entry
	end
	local count = (entry.counts[reason] or 0) + 1
	entry.counts[reason] = count
	local thresholds = self._deps.thresholds
	local limit = thresholds[reason] or thresholds["*"] or math.huge
	if count >= limit and not entry.flagged[reason] then
		entry.flagged[reason] = true
		local name = if type(player) == "table" or typeof(player) == "Instance" then tostring(player.Name) else "?"
		local userId = if type(player) == "table" or typeof(player) == "Instance" then tostring(player.UserId) else "?"
		self._deps.log(`[Suspicion] {name} ({userId}): {reason} x{count} in {SuspicionLog.WINDOW_SECONDS}s`)
		self.Flagged:Fire(player, reason, count)
	end
end

function SuspicionLog.GetCounts(self: any, player: any): { [string]: number }
	local entry = self._players[player]
	return if entry then table.clone(entry.counts) else {}
end

function SuspicionLog.Forget(self: any, player: any)
	self._players[player] = nil
end

return SuspicionLog
