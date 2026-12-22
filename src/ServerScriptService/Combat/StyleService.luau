--!strict
-- StyleService
-- Owner: Person 2 (Combat). Server-only. Rolls fighting styles for Credits (Config.StyleRolls).
--
--   service:GetState(player) -> { Owned = { [id] = true }, Odds = { { Style, Rarity, Percent } }, Currency, Cost,
--                                 Refund, UntilNew, Complete }?      nil = data not loaded
--   service:Roll(player) -> ({ Style, New, Refund, State }?, err?)
--       err = "NotLoaded" | "Complete" (every style owned) | "insufficient" | "failed"
--
-- What a player owns is in the Robots area (RobotService). The price and the new style are saved together
-- (CurrencyService.Purchase), so one can never happen without the other.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local StyleRolls = require(ReplicatedStorage.Config.StyleRolls)
local RobotService = require(script.Parent.RobotService) :: any

local StyleService = {}
StyleService.__index = StyleService

-- deps: Robots (RobotService), Currency (Core's CurrencyService), Rng?
function StyleService.new(deps: any)
	return setmetatable({ _robots = deps.Robots, _currency = deps.Currency, _rng = deps.Rng or Random.new() }, StyleService)
end

-- Every style that can come out of the next roll with its exact chance. onlyNew leaves out owned ones.
function StyleService.Odds(owned: { [string]: boolean }, onlyNew: boolean): { any }
	local byRarity: { [string]: { string } } = {}
	for _, id in CombatConfig.StyleOrder do
		local rarity = CombatConfig.Styles[id].Rarity
		if rarity and not (onlyNew and owned[id]) then
			byRarity[rarity] = byRarity[rarity] or {}
			table.insert(byRarity[rarity], id)
		end
	end
	local total = 0
	for rarity in byRarity do
		total += StyleRolls.Weights[rarity]
	end
	local odds = {}
	for _, id in CombatConfig.StyleOrder do
		local rarity = CombatConfig.Styles[id].Rarity
		local group = rarity and byRarity[rarity]
		if group and table.find(group, id) then
			table.insert(odds, { Style = id, Rarity = rarity, Percent = StyleRolls.Weights[rarity] / total / #group * 100 })
		end
	end
	return odds
end

local function complete(owned: { [string]: boolean }): boolean
	return #StyleService.Odds(owned, true) == 0
end

function StyleService:_state(area: any): any
	local owned = area.Styles.Unlocked
	local forced = area.Styles.SinceNew >= StyleRolls.GuaranteedNew
	return {
		Owned = owned,
		Odds = StyleService.Odds(owned, forced and not complete(owned)),
		Currency = StyleRolls.Currency,
		Cost = StyleRolls.Cost,
		Refund = StyleRolls.Refund,
		UntilNew = math.max(0, StyleRolls.GuaranteedNew - area.Styles.SinceNew), -- repeats left before a sure new one
		Complete = complete(owned),
	}
end

function StyleService:GetState(player: any): any?
	local area = self._robots:GetArea(player)
	return area and self:_state(area)
end

function StyleService:Roll(player: any): (any?, string?)
	local area = self._robots:GetArea(player)
	if area == nil then
		return nil, "NotLoaded"
	end
	local owned = area.Styles.Unlocked
	if complete(owned) then
		return nil, "Complete"
	end
	if not self._currency.CanAfford(player, StyleRolls.Currency, StyleRolls.Cost) then
		return nil, "insufficient"
	end
	local odds = self:_state(area).Odds
	local at = self._rng:NextNumber() * 100
	local pick = odds[#odds].Style
	for _, entry in odds do
		at -= entry.Percent
		if at < 0 then
			pick = entry.Style
			break
		end
	end
	local new = owned[pick] ~= true
	-- No yields since the checks above.
	local ok = self._currency.Purchase(player, StyleRolls.Currency, StyleRolls.Cost, "StyleRoll", RobotService.AREA, function(current)
		local next = RobotService.Normalize(current)
		next.Styles.Unlocked[pick] = true
		next.Styles.SinceNew = if new then 0 else next.Styles.SinceNew + 1
		return next
	end)
	if not ok then
		return nil, "failed"
	end
	local refund = 0
	if not new and self._currency.Add(player, StyleRolls.Currency, StyleRolls.Refund, "StyleRefund") then
		refund = StyleRolls.Refund
	end
	return { Style = pick, New = new, Refund = refund, State = self:GetState(player) }
end

return StyleService
