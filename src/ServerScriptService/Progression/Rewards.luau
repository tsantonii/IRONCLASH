--!strict
--[[
	Rewards
	Owner: Person 4 (Economy and Progression)

	Pays a reward list (kinds: Config.Milestones). Every system that rewards players uses this.

	  Rewards.validate(list, where, allowedKinds?) -> { string }     problems; empty = fine
	  Rewards.check(core, player, list) -> err?                       nil = it can all be paid right now
	      err = "not_loaded" | "full" (no room for parts) | "boost_full" (the boost timer is at its limit)
	          | "space_full" (no more inventory space can be added)
	  Rewards.applySpace(core, player)                                bought space takes effect; call once data has loaded
	  Rewards.grant(core, player, list, reason) -> { granted }        for showing to the player

	Nothing here yields, so `check`, the caller's own "already paid" record and `grant`, run one after the
	other, can't be interrupted. Always record BEFORE granting. Parts must be unserialized for that reason.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components) :: any
local Rarities = require(Config.Rarities) :: any
local Currencies = require(Config.Currencies) :: any
local InventoryConfig = require(Config.Inventory) :: any
local Titles = require(Config.Titles) :: any
local Cosmetics = require(Config.Cosmetics) :: any

local Rewards = {}

local MAX_AMOUNT = 1000000
local SPACE_SOURCE = "Store:InventorySpace"

local function partProblem(definitionId: any, rarity: any, variant: any?): string?
	local def = Components.Definitions[definitionId]
	local tier = Rarities.Tiers[rarity]
	if def == nil then
		return `unknown part {tostring(definitionId)}`
	elseif tier == nil then
		return `unknown rarity {tostring(rarity)}`
	elseif tier.Serialized or def.EditionCap then
		return `{definitionId} at {rarity} is serialized; use an unserialized part`
	elseif tier.Order < Rarities.Tiers[def.MinRarity].Order or tier.Order > Rarities.Tiers[def.MaxRarity].Order then
		return `{definitionId} can't be {rarity}`
	elseif variant ~= nil and not Components.allowsVariant(def, variant) then
		return `{definitionId} has no variant {tostring(variant)}`
	end
	return nil
end

local function kitDefinition(category: string): string
	return category .. "_Mk1"
end

function Rewards.validate(list: any, where: string, allowedKinds: { string }?): { string }
	local problems = {}
	local function fail(message: string)
		table.insert(problems, where .. ": " .. message)
	end
	if type(list) ~= "table" or #list == 0 then
		fail("needs at least one reward")
		return problems
	end
	for _, r in list do
		if allowedKinds and not table.find(allowedKinds, r.Kind) then
			fail(`reward kind {tostring(r.Kind)} isn't allowed here`)
		elseif r.Kind == "Currency" then
			if not Currencies.isValid(r.Currency) then
				fail(`unknown currency {tostring(r.Currency)}`)
			end
			if type(r.Amount) ~= "number" or r.Amount % 1 ~= 0 or r.Amount < 1 or r.Amount > MAX_AMOUNT then
				fail("Amount must be a whole number from 1 to 1,000,000")
			end
		elseif r.Kind == "Part" then
			if type(r.Choices) ~= "table" or #r.Choices == 0 then
				fail("Part needs Choices")
			else
				for _, id in r.Choices do
					local problem = partProblem(id, r.Rarity, r.Variant)
					if problem then
						fail(problem)
					end
				end
			end
		elseif r.Kind == "RobotKit" then
			for _, category in Components.Categories do
				local problem = partProblem(kitDefinition(category), r.Rarity)
				if problem then
					fail(problem)
				end
			end
		elseif r.Kind == "Boost" then
			local limit = InventoryConfig.ModifierLimits[r.Modifier]
			if type(r.Id) ~= "string" or #r.Id == 0 or #r.Id > 40 then
				fail("Boost needs an Id of 1 to 40 characters")
			end
			if limit == nil then
				fail(`unknown modifier {tostring(r.Modifier)}`)
			elseif type(r.Value) ~= "number" or r.Value <= 0 or r.Value > limit.Add then
				fail("Boost Value is out of range")
			end
			if type(r.Seconds) ~= "number" or r.Seconds <= 0 or r.Seconds > InventoryConfig.MaxBoostSeconds then
				fail("Boost Seconds is out of range")
			end
		elseif r.Kind == "InventorySpace" then
			if type(r.Amount) ~= "number" or r.Amount % 1 ~= 0 or r.Amount < 1 or r.Amount > InventoryConfig.MaxBonus.Capacity then
				fail("InventorySpace Amount is out of range")
			end
		elseif r.Kind == "Unlock" then
			if Titles[r.Id] == nil then
				fail(`unknown unlock {tostring(r.Id)}`)
			elseif Titles[r.Id].Pass then
				fail(`{r.Id} belongs to a game pass and can't be given away`)
			end
		elseif r.Kind == "Cosmetic" then
			local entry = Cosmetics.List[r.Id]
			if entry == nil then
				fail(`unknown cosmetic {tostring(r.Id)}`)
			elseif entry.Source ~= "Achievement" then
				fail(`{r.Id} isn't an Achievement cosmetic`)
			end
		else
			fail(`unknown reward kind {tostring(r.Kind)}`)
		end
	end
	return problems
end

-- Categories the player owns no part for.
local function missingCategories(core: any, player: any): { string }
	local have = {}
	for _, c in core.components(player) or {} do
		have[c.Category] = true
	end
	local missing = {}
	for _, category in Components.Categories do
		if not have[category] then
			table.insert(missing, category)
		end
	end
	return missing
end

-- Extra spaces this player has bought. Saved in Entitlements.InventorySpace.
local function boughtSpace(core: any, player: any): number
	return (core.area(player, "Entitlements") or {}).InventorySpace or 0
end

function Rewards.applySpace(core: any, player: any): (boolean, string?)
	return core.setBonusCapacity(player, SPACE_SOURCE, math.min(boughtSpace(core, player), InventoryConfig.MaxBonus.Capacity))
end

function Rewards.check(core: any, player: any, list: { any }): string?
	if not core.isLoaded(player) then
		return "not_loaded"
	end
	local parts, space = 0, 0
	local boostSeconds: { [string]: number } = {}
	for _, r in list do
		if r.Kind == "Part" then
			parts += 1
		elseif r.Kind == "RobotKit" then
			parts += #missingCategories(core, player)
		elseif r.Kind == "Boost" then
			boostSeconds[r.Id] = (boostSeconds[r.Id] or 0) + r.Seconds
		elseif r.Kind == "InventorySpace" then
			space += r.Amount
		end
	end
	if space > 0 and boughtSpace(core, player) + space > InventoryConfig.MaxBonus.Capacity then
		return "space_full" -- Core caps the total, so the player would pay for nothing
	end
	if parts > 0 and core.count(player) + parts > core.capacity(player) then
		return "full"
	end
	if next(boostSeconds) then
		local active = core.boosts(player)
		for id, seconds in boostSeconds do
			local remaining = if active[id] then active[id].ExpiresAt - core.now() else 0
			if remaining + seconds > InventoryConfig.MaxBoostSeconds then
				return "boost_full" -- Core would cut the time short, so the player wouldn't get what was promised
			end
		end
	end
	return nil
end

function Rewards.grant(core: any, player: any, list: { any }, reason: string): { any }
	local granted = {}
	local function failed(r: any, err: any)
		core.log(`[Rewards] {tostring(player.Name)} ({tostring(player.UserId)}): {reason}: {r.Kind} not paid: {tostring(err)}`)
	end
	local function part(r: any, definitionId: string)
		local component, err = core.grantPart(player, definitionId, r.Rarity, "Event", { SourceId = reason, Variant = r.Variant })
		if component then
			table.insert(granted, { Kind = "Part", Uid = component.Uid, DefinitionId = definitionId, Rarity = r.Rarity, Component = component })
		else
			failed(r, err)
		end
	end
	for _, r in list do
		if r.Kind == "Currency" then
			local ok, err = core.add(player, r.Currency, r.Amount, reason)
			if ok then
				table.insert(granted, { Kind = "Currency", Currency = r.Currency, Amount = r.Amount })
			else
				failed(r, err)
			end
		elseif r.Kind == "Part" then
			part(r, r.Choices[core.rng:NextInteger(1, #r.Choices)])
		elseif r.Kind == "RobotKit" then
			for _, category in missingCategories(core, player) do
				part(r, kitDefinition(category))
			end
		elseif r.Kind == "Boost" then
			local ok, err = core.addBoost(player, r.Id, r.Modifier, r.Value, r.Seconds, reason)
			if ok then
				table.insert(granted, { Kind = "Boost", Modifier = r.Modifier, Value = r.Value, Seconds = r.Seconds })
			else
				failed(r, err)
			end
		elseif r.Kind == "InventorySpace" then
			core.update(player, "Entitlements", function(e)
				e.InventorySpace = (e.InventorySpace or 0) + r.Amount
				return e
			end)
			local ok, err = Rewards.applySpace(core, player)
			if not ok then
				failed(r, err) -- saved all the same: it takes effect on the next visit
			end
			table.insert(granted, { Kind = "InventorySpace", Amount = r.Amount })
		elseif r.Kind == "Unlock" then
			core.update(player, "Progression", function(p)
				p.Unlocks = p.Unlocks or {}
				p.Unlocks[r.Id] = true
				return p
			end)
			table.insert(granted, { Kind = "Unlock", Id = r.Id, DisplayName = Titles[r.Id].DisplayName })
		elseif r.Kind == "Cosmetic" then
			core.update(player, "Progression", function(p)
				p.Cosmetics = p.Cosmetics or {}
				p.Cosmetics.Owned = p.Cosmetics.Owned or {}
				p.Cosmetics.Owned[r.Id] = true
				return p
			end)
			table.insert(granted, { Kind = "Cosmetic", Id = r.Id, DisplayName = Cosmetics.List[r.Id].DisplayName })
		end
	end
	return granted
end

return Rewards
