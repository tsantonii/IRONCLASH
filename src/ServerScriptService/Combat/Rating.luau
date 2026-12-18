--!strict
-- Rating
-- Owner: Person 2 (Combat). Pure logic: ranked rating (Elo), divisions and matchmaking compatibility.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)

local P = CombatConfig.Pvp

local Rating = {}

function Rating.Expected(rating: number, opponentRating: number): number
	return 1 / (1 + 10 ^ ((opponentRating - rating) / 400))
end

-- New rating after a ranked game. score: 1 win, 0.5 draw, 0 loss.
function Rating.Update(rating: number, opponentRating: number, score: number, gamesPlayed: number): number
	local k = if gamesPlayed < P.NewPlayerGames then P.NewPlayerKFactor else P.KFactor
	return math.max(P.MinRating, math.floor(rating + k * (score - Rating.Expected(rating, opponentRating)) + 0.5))
end

function Rating.Division(rating: number): string
	local result = P.Divisions[1][1]
	for _, division in P.Divisions do
		if rating >= division[2] then
			result = division[1]
		end
	end
	return result
end

local function isBeginner(entry: any): boolean
	return entry.PveCleared < P.BeginnerPveLevel or entry.Games < P.BeginnerGames
end

--[[
	Whether two queued players may be matched. entry = { Rating, Power, PveCleared, Games, WaitedSeconds }.
	Both limits widen the longer the less-patient player has waited. Beginners are never matched with a
	robot more than BeginnerMaxPowerRatio times stronger, however long they wait. In ranked, stats are
	normalised, so only rating counts (plus beginner protection on raw power).
]]
function Rating.Compatible(a: any, b: any, ranked: boolean): boolean
	local waited = math.min(a.WaitedSeconds, b.WaitedSeconds)
	local ratingWindow = math.min(P.MaxRatingWindow, P.RatingWindow + P.RatingWindowGrowth * waited)
	if ranked and math.abs(a.Rating - b.Rating) > ratingWindow then
		return false
	end
	local low, high = math.min(a.Power, b.Power), math.max(a.Power, b.Power)
	local ratio = high / math.max(low, 1)
	if isBeginner(a) or isBeginner(b) then
		if ratio > P.BeginnerMaxPowerRatio then
			return false
		end
	end
	if not ranked then
		local maxRatio = math.min(P.MaxPowerRatio, P.PowerRatio + P.PowerRatioGrowth * waited)
		if ratio > maxRatio then
			return false
		end
	end
	return true
end

-- Lower is a better match; used to pick the best partner among compatible ones.
function Rating.MatchScore(a: any, b: any, ranked: boolean): number
	local ratio = math.max(a.Power, b.Power) / math.max(1, math.min(a.Power, b.Power))
	local ratingGap = math.abs(a.Rating - b.Rating) / 400
	return if ranked then ratingGap + (ratio - 1) * 0.25 else (ratio - 1) + ratingGap * 0.25
end

return Rating
