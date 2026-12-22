--!strict
--[[
	EconomyLog
	Owner: Person 4 (Economy and Progression)

	Sends every currency change to Roblox's economy analytics (Creator Dashboard > Economy), so balancing uses
	real numbers. Changes are added up per player, currency and reason and sent once per flush: clicks alone would
	blow the rate limit (120 + 20 per player each minute).

	  log:Record(player, currency, delta, balance, reason)    from CurrencyService.OnChanged
	  log:Flush(player?)                                       one player (leaving) or everyone
]]

local Class = {}
Class.__index = Class

-- send(player, isSource, currency, amount, balance, transactionType, sku)
function Class.new(send: (any, boolean, string, number, number, string, string) -> (), onError: (string) -> ())
	return setmetatable({ _send = send, _onError = onError, _totals = {} :: { [any]: { [string]: any } } }, Class)
end

-- Names match Enum.AnalyticsEconomyTransactionType, which the dashboard groups by.
local TYPES = {
	Store = "IAP",
	DailyReward = "TimedReward",
	WeeklyPrize = "TimedReward",
	OfflineScavenge = "TimedReward",
	Upgrade = "Shop",
	Machine = "Shop",
	SeasonShop = "Shop",
	Sell = "Shop",
	Salvage = "Shop",
	Market = "Shop",
}

local function transactionType(reason: string): string
	return TYPES[string.match(reason, "^[^:]+") or ""] or "Gameplay"
end

function Class.Record(self: any, player: any, currency: string, delta: number, balance: number, reason: string)
	local totals = self._totals[player]
	if totals == nil then
		totals = {}
		self._totals[player] = totals
	end
	local source = delta > 0
	local key = `{currency}|{source}|{reason}`
	local entry = totals[key]
	if entry == nil then
		entry = { Source = source, Currency = currency, Amount = 0, Reason = reason }
		totals[key] = entry
	end
	entry.Amount += math.abs(delta)
	entry.Balance = balance
end

function Class.Flush(self: any, only: any?)
	for player, totals in table.clone(self._totals) do
		if only == nil or only == player then
			self._totals[player] = nil
			for _, e in totals do
				local ok, err = pcall(self._send, player, e.Source, e.Currency, e.Amount, e.Balance, transactionType(e.Reason), e.Reason)
				if not ok then
					self._onError(`[EconomyLog] {tostring(err)}`)
				end
			end
		end
	end
end

return { new = Class.new, Class = Class, transactionType = transactionType }
