--!strict
-- BattlePatch
-- Owner: Person 2 (Combat). Shared, pure logic.
--
-- When a fighter hits a timing circle, the server works out the rest of the fight again and sends only what is
-- different (Combat_BattleUpdate to the fighters and spectators, Combat_FeedUpdate to the screens):
--   update = { BattleId, Winner, Count = games now, Games = { { Index, From, Events (T >= From), Duration, Winner,
--              EndReason, StartHealth, FinalHealth, MaxEnergy, Totals } } }     From = 0: a whole game
--
--   BattlePatch.Piece(index, game, from) -> one entry of update.Games
--   BattlePatch.Apply(packet, update)    -> a new packet, or nil if the update doesn't fit
--   BattlePatch.From(packet, update)     -> the battle time from which it is different

local MatchPlayback = require(script.Parent.MatchPlayback) :: any

local BattlePatch = {}

local FIELDS = { "Duration", "Winner", "EndReason", "StartHealth", "FinalHealth", "MaxEnergy", "Totals" }

function BattlePatch.Piece(index: number, game: any, from: number): any
	local piece: any = { Index = index, From = from, Events = {} }
	for _, field in FIELDS do
		piece[field] = game[field]
	end
	for _, e in game.Events do
		if e.T >= from then
			table.insert(piece.Events, e)
		end
	end
	return piece
end

function BattlePatch.Apply(packet: any, update: any): any?
	if type(update) ~= "table" or type(update.Games) ~= "table" or type(update.Count) ~= "number" or update.Count < 1 then
		return nil
	end
	-- Every game heard of, also ones that are not played as things stand now (a series can get shorter and longer).
	local known = table.clone(packet.Known or packet.Games)
	for _, piece in update.Games do
		if type(piece) ~= "table" or type(piece.Index) ~= "number" or type(piece.From) ~= "number" or type(piece.Events) ~= "table" then
			return nil
		end
		local game: any = { Events = {} }
		if piece.From > 0 then
			local old = known[piece.Index]
			if old == nil then
				return nil
			end
			for _, e in old.Events do
				if e.T < piece.From then
					table.insert(game.Events, e)
				end
			end
		end
		table.move(piece.Events, 1, #piece.Events, #game.Events + 1, game.Events)
		for _, field in FIELDS do
			game[field] = piece[field]
		end
		known[piece.Index] = game
	end
	local new = table.clone(packet)
	new.Known = known
	new.Games = {}
	for g = 1, update.Count do
		if known[g] == nil then
			return nil
		end
		new.Games[g] = known[g]
	end
	new.Winner = update.Winner
	return if MatchPlayback.Validate(new) == nil then new else nil
end

-- When game g starts, in battle time.
function BattlePatch.StartOf(packet: any, g: number): number
	local t = packet.Intro
	for i = 1, g - 1 do
		t += packet.Games[i].Duration + packet.Gap
	end
	return t
end

function BattlePatch.From(packet: any, update: any): number
	local from = math.huge
	for _, piece in update.Games do
		if packet.Games[piece.Index] then
			from = math.min(from, BattlePatch.StartOf(packet, piece.Index) + piece.From)
		end
	end
	return from
end

return BattlePatch