--!strict
--[[
	PlayerStatsService
	Owner: Person 4 (Economy and Progression). Numbers: Config.PlayerStats.

	The public stats card of any player: fights and win rates, net worth, robot, collection. Read-only for
	everybody; it holds nothing private (no settings, purchases or support notes).

	  service:View(player) -> Card?              a player in this server, live
	  service:Get(userId) -> (Card?, err?)       anyone; offline players from their last saved card. May yield.
	  service:Find(name) -> (Card?, err?)        by username (or the start of a name in this server). May yield.
	      err = "no_player" (no such account) | "no_stats" (never played, or not since cards exist) | "bad_name" | "unavailable"
	  service:Minute(player)                     once a minute: play time and best power, then the slow boards
	  service:Save(player)                       writes the public card. Yields.

	Offline cards are copies in their own DataStore (Config.PlayerStats.Store, keyed by UserId), written every few
	minutes and when a player leaves, so looking someone up never touches real player data or its session lock.
	Studio test players (UserId <= 0) are never written.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PartMath = require(ReplicatedStorage.Shared.PartMath) :: any
local Rarities = require(ReplicatedStorage.Config.Rarities) :: any
local Metrics = require(script.Parent.Metrics)

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.PlayerStats
	fighter: (player: any) -> any?, -- the active robot as combat builds it, or nil
	division: (rating: number) -> any?,
	getPlayer: (userId: number) -> any?,
	players: () -> { any },
	userIdOf: (name: string) -> number?, -- may yield and error
	store: any?, -- { Get(userId) -> card?, Set(userId, card) }; may yield and error. nil = no DataStores
	submitSlow: (player: any) -> (), -- LeaderboardService:SubmitAllTime(player, true)
}

function Class.new(deps: Deps)
	return setmetatable({
		_deps = deps,
		_cache = {} :: { [number]: { At: number, Card: any } }, -- Card = false: nothing saved
		_ids = {} :: { [string]: number },
	}, Class)
end

local function num(value: any): number
	return if type(value) == "number" and value == value then value else 0
end

function Class.View(self: any, player: any): any?
	local deps: Deps = self._deps
	local core = deps.core
	if not core.isLoaded(player) then
		return nil
	end
	local read = Metrics.reader(core, player)
	local stats = core.area(player, "Stats") or {}
	local money = core.area(player, "Currencies") or {}
	local counters = (core.area(player, "Progression") or {}).Counters or {}
	local pvp = (core.area(player, "Robots") or {}).Pvp or {}
	local controllers = core.area(player, "Controllers") or {}

	local parts, partsWorth, best = 0, 0, nil :: any
	for _, component in core.components(player) or {} do
		parts += 1
		partsWorth += PartMath.sellValue(component)
		local tier = Rarities.Tiers[component.Rarity]
		if tier and (best == nil or tier.Order > Rarities.Tiers[best.Rarity].Order) then
			best = component
		end
	end
	local ok, fighter = pcall(deps.fighter, player)
	fighter = if ok then fighter else nil
	local rating = if num(pvp.Games) > 0 then num(pvp.Rating) else nil
	return {
		UserId = player.UserId,
		Name = player.Name,
		DisplayName = player.DisplayName or player.Name,
		Online = true,
		UpdatedAt = core.now(),
		FirstJoin = num(stats.FirstJoin),
		PlayMinutes = read("PlayMinutes"),

		NetWorth = read("NetWorth"),
		PartsWorth = partsWorth,
		Scrap = num(money.Scrap),
		Credits = num(money.Credits),
		Cores = num(money.Cores),

		Pvp = { Wins = num(pvp.Wins), Losses = num(pvp.Losses), Draws = num(pvp.Draws) },
		Pve = { Wins = num(counters.PveWins), Losses = num(counters.PveLosses) },
		Rating = rating,
		PeakRating = if rating then num(pvp.Peak) else nil,
		Division = if rating then deps.division(rating) else nil,
		BestStreak = read("BestStreak"),
		BossWins = read("BossWins"),
		PveCleared = read("PveCleared"),
		Cups = read("TournamentWins"),
		CupsPlayed = read("TournamentsPlayed"),

		Power = if fighter then math.floor(fighter.PowerRating) else nil,
		BestPower = math.max(read("BestPower"), if fighter then math.floor(fighter.PowerRating) else 0),
		Style = if fighter then fighter.Style else nil,
		Robot = if fighter then fighter.Visual else nil,
		Controller = controllers.Equipped,

		Parts = parts,
		BestPart = if best then { DefinitionId = best.DefinitionId, Rarity = best.Rarity } else nil,
		Finds = read("Finds"),
		RareFinds = read("RareFinds"),
		Mutations = read("MutationFinds"),
		MachinesOpened = read("MachinesOpened"),
		Welds = read("Clicks"),
		StationLevel = num((core.area(player, "Station") or {}).Level),
	}
end

function Class.Get(self: any, userId: number): (any?, string?)
	local deps: Deps = self._deps
	local player = deps.getPlayer(userId)
	local live = player and self:View(player)
	if live then
		return live, nil
	end
	local now = deps.core.now()
	local cached = self._cache[userId]
	if cached == nil or now - cached.At >= deps.config.CacheSeconds then
		if deps.store == nil then
			return nil, "unavailable"
		end
		local ok, card = pcall(deps.store.Get, userId)
		if not ok then
			deps.core.log(`[PlayerStats] reading {userId} failed: {tostring(card)}`)
			return nil, "unavailable"
		end
		cached = { At = now, Card = if type(card) == "table" then card else false }
		-- Old entries go, so a long-lived server doesn't collect everyone ever looked up.
		for id, entry in self._cache do
			if now - entry.At >= deps.config.CacheSeconds then
				self._cache[id] = nil
			end
		end
		self._cache[userId] = cached
	end
	if not cached.Card then
		return nil, "no_stats"
	end
	local card = table.clone(cached.Card)
	card.Online = false
	return card, nil
end

function Class.Find(self: any, name: string): (any?, string?)
	local deps: Deps = self._deps
	local wanted = string.lower(string.match(name, "^[%s@]*(.-)%s*$") or "")
	if #wanted < 3 or #wanted > 20 or string.find(wanted, "[^%w_]") then
		return nil, "bad_name"
	end
	-- Someone in this server: the exact name first, then a name that starts like this.
	local close = nil
	for _, player in deps.players() do
		for _, own in { player.Name, player.DisplayName or player.Name } do
			local lower = string.lower(own)
			if lower == wanted then
				return self:Get(player.UserId)
			elseif string.sub(lower, 1, #wanted) == wanted then
				close = close or player
			end
		end
	end
	local userId = self._ids[wanted]
	if userId == nil then
		local ok, found = pcall(deps.userIdOf, wanted)
		if ok and type(found) == "number" then
			userId = found
			self._ids[wanted] = found
		end
	end
	if userId == nil then
		if close then
			return self:Get(close.UserId)
		end
		return nil, "no_player"
	end
	local card, err = self:Get(userId)
	if card == nil and close then
		return self:Get(close.UserId)
	end
	return card, err
end

function Class.Minute(self: any, player: any)
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return
	end
	local ok, fighter = pcall(deps.fighter, player)
	local power = if ok and fighter then math.floor(fighter.PowerRating) else 0
	deps.core.update(player, "Progression", function(p)
		p.PlayMinutes = num(p.PlayMinutes) + 1
		p.BestPower = math.max(num(p.BestPower), power)
		return p
	end)
	deps.submitSlow(player)
end

function Class.Save(self: any, player: any)
	local deps: Deps = self._deps
	if deps.store == nil or player.UserId <= 0 then
		return
	end
	local card = self:View(player)
	if card == nil then
		return
	end
	self._cache[player.UserId] = nil
	local ok, err = pcall(deps.store.Set, player.UserId, card)
	if not ok then
		deps.core.log(`[PlayerStats] saving {player.UserId} failed: {tostring(err)}`)
	end
end

return { new = Class.new, Class = Class }
