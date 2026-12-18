--!strict
--[[
	CurrencyService
	Owner: Person 1 (Core). Economy rules (prices, what earns what): Person 4, who CALLS this.

	The only code that changes the `Currencies` area. Every change is validated:
	known currency id, whole positive amount, within Config.Currencies limits,
	balance never negative and never above MaxBalance.

	Server API:
	  CurrencyService.Get(player, currency): number?
	  CurrencyService.Add(player, currency, amount, reason): (ok, newBalanceOrError)
	      Grants are clamped at MaxBalance (the excess is logged, not lost silently).
	  CurrencyService.Spend(player, currency, amount, reason): (ok, newBalanceOrError)
	  CurrencyService.CanAfford(player, currency, amount): boolean
	  CurrencyService.Purchase(player, currency, cost, reason, area, applyFn): (ok, error?)
	      Charges `cost` ONLY if applyFn succeeds on `area` (via PlayerDataService.Update).
	      Use this for upgrades and anything bought with currency, so a failed apply
	      never takes money and a failed charge never grants the item.
	  CurrencyService.OnChanged(fn(player, currency, delta, newBalance, reason))

	Errors returned: "not_loaded", "bad_currency", "bad_amount", "insufficient", "apply_failed", "bad_area"
	`reason` is a short string for logs/analytics, e.g. "Click", "Machine:Foundry", "Upgrade:Luck".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Currencies = require(ReplicatedStorage.Config.Currencies)
local Signal = require(ReplicatedStorage.Shared.Signal)

local Class = {}
Class.__index = Class

export type Deps = {
	data: any, -- PlayerDataService instance
	log: (string) -> (),
}

local function validAmount(amount: any): boolean
	return type(amount) == "number"
		and amount == amount
		and amount == math.floor(amount)
		and amount > 0
		and amount <= Currencies.MaxTransaction
end

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, Changed = Signal.new() }, Class)
end

function Class.Get(self: any, player: any, currency: string): number?
	if not Currencies.isValid(currency) then
		return nil
	end
	local area = self._deps.data:_peek(player, "Currencies")
	if area == nil then
		return nil
	end
	return area[currency] or 0
end

function Class.CanAfford(self: any, player: any, currency: string, amount: number): boolean
	local balance = self:Get(player, currency)
	return balance ~= nil and validAmount(amount) and balance >= amount
end

-- Shared implementation of Add/Spend. delta > 0 adds, < 0 spends.
function Class._apply(self: any, player: any, currency: string, delta: number, reason: string): (boolean, any)
	local data = self._deps.data
	if not data:IsLoaded(player) then
		return false, "not_loaded"
	end
	local newBalance = 0
	local applied = 0
	local failure: string? = nil
	data:Update(player, "Currencies", function(c)
		local old = c[currency] or 0
		if type(old) ~= "number" or old ~= old or old < 0 then
			old = 0 -- repair corrupted values instead of propagating them
		end
		if delta < 0 and old + delta < 0 then
			failure = "insufficient"
			return c
		end
		newBalance = math.min(old + delta, Currencies.MaxBalance)
		applied = newBalance - old
		c[currency] = newBalance
		return c
	end)
	if failure then
		return false, failure
	end
	if delta > 0 and applied < delta then
		self._deps.log(`[CurrencyService] {tostring(player.Name)} hit MaxBalance for {currency}; {delta - applied} not granted ({reason})`)
	end
	if applied ~= 0 then
		self.Changed:Fire(player, currency, applied, newBalance, reason)
	end
	return true, newBalance
end

function Class.Add(self: any, player: any, currency: string, amount: number, reason: string): (boolean, any)
	if not Currencies.isValid(currency) then
		return false, "bad_currency"
	end
	if not validAmount(amount) then
		return false, "bad_amount"
	end
	return self:_apply(player, currency, amount, tostring(reason))
end

function Class.Spend(self: any, player: any, currency: string, amount: number, reason: string): (boolean, any)
	if not Currencies.isValid(currency) then
		return false, "bad_currency"
	end
	if not validAmount(amount) then
		return false, "bad_amount"
	end
	return self:_apply(player, currency, -amount, tostring(reason))
end

function Class.Purchase(
	self: any,
	player: any,
	currency: string,
	cost: number,
	reason: string,
	area: string,
	applyFn: (any) -> any
): (boolean, string?)
	if area == "Currencies" then
		return false, "bad_area"
	end
	if not Currencies.isValid(currency) then
		return false, "bad_currency"
	end
	if not validAmount(cost) then
		return false, "bad_amount"
	end
	local data = self._deps.data
	if not data:IsLoaded(player) then
		return false, "not_loaded"
	end
	if not self:CanAfford(player, currency, cost) then
		return false, "insufficient"
	end
	-- Neither Update nor Spend yields, so nothing can change the balance in between.
	local ok, err = pcall(function()
		data:Update(player, area, applyFn)
	end)
	if not ok then
		self._deps.log(`[CurrencyService] Purchase "{reason}" apply failed: {tostring(err)}`)
		return false, "apply_failed"
	end
	local spent, spendErr = self:Spend(player, currency, cost, reason)
	assert(spent, `CurrencyService.Purchase: spend failed after apply ({tostring(spendErr)})`)
	return true, nil
end

--------------------------------------------------------------------------------
-- Module API
--------------------------------------------------------------------------------

local CurrencyService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().currency
end

function CurrencyService.Get(player: Player, currency: string): number?
	return shared():Get(player, currency)
end
function CurrencyService.CanAfford(player: Player, currency: string, amount: number): boolean
	return shared():CanAfford(player, currency, amount)
end
function CurrencyService.Add(player: Player, currency: string, amount: number, reason: string)
	return shared():Add(player, currency, amount, reason)
end
function CurrencyService.Spend(player: Player, currency: string, amount: number, reason: string)
	return shared():Spend(player, currency, amount, reason)
end
function CurrencyService.Purchase(player: Player, currency: string, cost: number, reason: string, area: string, applyFn: (any) -> any)
	return shared():Purchase(player, currency, cost, reason, area, applyFn)
end
function CurrencyService.OnChanged(fn: (Player, string, number, number, string) -> ())
	return shared().Changed:Connect(fn)
end

return CurrencyService
