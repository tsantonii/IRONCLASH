--!strict
--[[
	AutoScavengeService
	Owner: Person 1 (Core)

	Passive scrap income, completely separate from manual clicking:
	driven by a server timer, no remote, recorded as "AutoScavenge" in currency
	reasons and in Stats.ScrapFromAuto (never as clicks).

	Every Config.Click.AutoScavenge.TickSeconds, each loaded and connected player
	gets ModifierService.GetAutoScavengePerTick(player) scrap (fractions carried over).
	Players with no AutoScavenge upgrade get nothing.

	Offline earnings (GrantOffline, called by CoreRoot when a player's data loads):
	  seconds = Stats.LastJoin - Stats.LastSeen   (LastSeen is stamped on every save)
	  paid only if seconds >= Offline.MinSeconds, capped at Offline.MaxSeconds
	  scrap = floor(permanent per-tick rate * seconds / TickSeconds * Offline.RateMultiplier)
	Paid at most once per session (Stats.OfflinePaidAt). The payout is recorded in
	Stats.LastOffline = { Scrap, Seconds, At } so the UI can show "while you were away"
	when LastOffline.At == Stats.LastJoin. Timed boosts and events are ignored.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClickConfig = require(ReplicatedStorage.Config.Click)
local Currencies = require(ReplicatedStorage.Config.Currencies)

local Class = {}
Class.__index = Class

export type Deps = {
	data: any,
	currency: any,
	modifiers: any,
	isConnected: (player: any) -> boolean,
	log: ((string) -> ())?,
	config: any?, -- defaults to Config.Click
}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _carry = {} :: { [any]: number } }, Class)
end

function Class.Tick(self: any, players: { any })
	local deps: Deps = self._deps
	for _, player in players do
		if deps.data:IsLoaded(player) and deps.isConnected(player) then
			local perTick = deps.modifiers:GetAutoScavengePerTick(player)
			if perTick > 0 then
				local total = perTick + (self._carry[player] or 0)
				local amount = math.floor(total)
				self._carry[player] = total - amount
				if amount > 0 then
					local ok = deps.currency:Add(player, "Scrap", amount, "AutoScavenge")
					if ok then
						deps.data:Update(player, "Stats", function(stats)
							stats.ScrapFromAuto = (stats.ScrapFromAuto or 0) + amount
							return stats
						end)
					end
				end
			end
		end
	end
end

-- Pays offline earnings for the time between the last save and this join.
-- Returns (scrapPaid, secondsCounted). Never yields. Safe to call more than once.
function Class.GrantOffline(self: any, player: any): (number, number)
	local deps: Deps = self._deps
	local config = (deps.config or ClickConfig).AutoScavenge
	local offline = config.Offline
	if offline == nil or offline.Enabled ~= true then
		return 0, 0
	end
	local stats = deps.data:_peek(player, "Stats")
	if stats == nil then
		return 0, 0
	end
	local joinedAt, lastSeen = stats.LastJoin, stats.LastSeen
	if not isFinite(joinedAt) or not isFinite(lastSeen) or stats.OfflinePaidAt == joinedAt then
		return 0, 0
	end

	local seconds = joinedAt - lastSeen
	local amount = 0
	if seconds >= offline.MinSeconds then
		seconds = math.min(seconds, offline.MaxSeconds)
		local perTick = deps.modifiers:GetAutoScavengePerTick(player, true)
		local raw = perTick * (seconds / config.TickSeconds) * offline.RateMultiplier
		if isFinite(raw) and raw >= 1 then
			amount = math.min(math.floor(raw), Currencies.MaxTransaction)
		end
	else
		seconds = 0
	end

	-- Mark this session paid first; nothing here yields, so the grant below can't run twice.
	deps.data:Update(player, "Stats", function(s)
		s.OfflinePaidAt = joinedAt
		return s
	end)
	if amount <= 0 then
		return 0, seconds
	end
	local ok, err = deps.currency:Add(player, "Scrap", amount, "OfflineScavenge")
	if not ok then
		if deps.log then
			deps.log(`[AutoScavengeService] offline grant failed for {tostring(player.Name)}: {tostring(err)}`)
		end
		return 0, seconds
	end
	deps.data:Update(player, "Stats", function(s)
		s.ScrapFromOffline = (s.ScrapFromOffline or 0) + amount
		s.LastOffline = { Scrap = amount, Seconds = seconds, At = joinedAt }
		return s
	end)
	return amount, seconds
end

function Class.Forget(self: any, player: any)
	self._carry[player] = nil
end

return Class
