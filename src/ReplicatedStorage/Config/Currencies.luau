--!strict
--[[
	Currencies
	Owner: Person 1 (Core) for ids and limits. What they're earned from and spent on: Person 4.

	Ids are stable save-data identifiers: never rename one.
	All balances are whole numbers >= 0.
]]

local Currencies = {}

Currencies.Ids = { "Scrap", "Credits", "Cores", "EventTokens" }

Currencies.Info = {
	Scrap = { DisplayName = "Scrap", RobuxPurchasable = false },
	Credits = { DisplayName = "Credits", RobuxPurchasable = false },
	-- Person 4 to confirm. If true, anything random bought with Cores is a paid random item.
	Cores = { DisplayName = "Cores", RobuxPurchasable = true },
	EventTokens = { DisplayName = "Event Tokens", RobuxPurchasable = false },
}

-- Largest balance allowed (well inside the exact-integer range of a double).
Currencies.MaxBalance = 1e15
-- Largest single Add or Spend. Anything bigger is treated as a bug and refused.
Currencies.MaxTransaction = 1e13

function Currencies.isValid(id: any): boolean
	return type(id) == "string" and Currencies.Info[id] ~= nil
end

return Currencies
