--!strict
--[[
	CosmeticService
	Owner: Person 4 (Economy and Progression). Contents, prices and odds: Config.Cosmetics.

	Emotes, KO finishers and victory cutscenes: what a player owns, uses and wins from the Credits crates.
	Only for show: no other service may read these to decide a fight, a price or a drop.

	  service:GetState(player) -> State?                    nil = data not loaded
	      State = { Owned = { [id] = true }, Equipped = { KO, Victory }, Wheel = { id | "" }, Currency,
	                Crates = { { Id, Cost, Refund, Odds = { { Id, Rarity, Percent } }, UntilNew, Complete } } }
	  service:Equip(player, id) -> (true?, err?)            a KO finisher or victory cutscene
	  service:SetWheel(player, slot, id?) -> (true?, err?)  nil empties the slot
	  service:OpenCrate(player, crateId) -> ({ Id, New, Refund, State }?, err?)
	      err = "not_loaded" | "bad_item" | "complete" | "insufficient" | "failed"
	  service:Emote(player, id) -> (true?, err?)            err also "not_owned" | "busy" | "cooldown"
	  service:Look(player) -> { KO, Victory }               for the battle packet; no yields

	Saved in Progression.Cosmetics = { Owned, Equipped, Wheel, SinceNew = { [crateId] = repeats in a row } }.
	Pass items are never saved as owned: they work while the pass does, then the default comes back.
	The price and the new item are saved together (Core's Purchase), so one can't happen without the other.
]]

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.Cosmetics
	hasPass: (player: any, key: string) -> boolean,
	clock: () -> number,
	canEmote: (player: any) -> boolean, -- alive and not in a fight
	showEmote: (player: any, id: string) -> (), -- tells every client
	dancersNear: (player: any) -> number, -- other players dancing next to them
}

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _shown = {} :: { [any]: number }, _counted = {} :: { [any]: number } }, Class)
end

function Class._owns(self: any, player: any, saved: any, id: any): boolean
	local entry = type(id) == "string" and self._deps.config.List[id]
	if not entry then
		return false
	elseif entry.Source == "Default" then
		return true
	elseif entry.Source == "Pass" then
		return self._deps.hasPass(player, entry.Pass)
	end
	return saved.Owned ~= nil and saved.Owned[id] == true
end

function Class._saved(self: any, player: any): any
	return self._deps.core.area(player, "Progression").Cosmetics or {}
end

function Class._update(self: any, player: any, fn: (saved: any) -> ())
	self._deps.core.update(player, "Progression", function(p)
		p.Cosmetics = p.Cosmetics or {}
		fn(p.Cosmetics)
		return p
	end)
end

function Class._equipped(self: any, player: any, saved: any): { [string]: string }
	local result = {}
	for kind, default in self._deps.config.Default do
		local id = saved.Equipped and saved.Equipped[kind]
		result[kind] = if id and self:_owns(player, saved, id) then id else default
	end
	return result
end

function Class._wheel(self: any, player: any, saved: any): { string }
	local config = self._deps.config
	local wheel = {}
	for slot = 1, config.WheelSlots do
		local id = (saved.Wheel or config.DefaultWheel)[slot]
		wheel[slot] = if id and self:_owns(player, saved, id) then id else ""
	end
	return wheel
end

local function isComplete(config: any, crateId: string, owned: any): boolean
	return #config.odds(crateId, owned, true) == 0
end

function Class._crate(self: any, saved: any, crateId: string): any
	local config = self._deps.config
	local crate = config.Crates[crateId]
	local owned = saved.Owned or {}
	local since = (saved.SinceNew or {})[crateId] or 0
	local complete = isComplete(config, crateId, owned)
	return {
		Id = crateId, Cost = crate.Cost, Refund = crate.Refund, Complete = complete,
		UntilNew = math.max(0, crate.GuaranteedNew - since), -- repeats left before a sure new one
		Odds = config.odds(crateId, owned, since >= crate.GuaranteedNew and not complete),
	}
end

function Class.GetState(self: any, player: any): any?
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return nil
	end
	local saved = self:_saved(player)
	local owned = {}
	for id in deps.config.List do
		if self:_owns(player, saved, id) then
			owned[id] = true
		end
	end
	local crates = {}
	for _, crateId in deps.config.CrateOrder do
		table.insert(crates, self:_crate(saved, crateId))
	end
	return { Owned = owned, Equipped = self:_equipped(player, saved), Wheel = self:_wheel(player, saved), Crates = crates, Currency = deps.config.Currency }
end

function Class.Look(self: any, player: any): any
	if not self._deps.core.isLoaded(player) then
		return self._deps.config.Default
	end
	return self:_equipped(player, self:_saved(player))
end

function Class.Equip(self: any, player: any, id: string): (boolean?, string?)
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return nil, "not_loaded"
	end
	local entry = deps.config.List[id]
	if entry == nil or deps.config.Default[entry.Kind] == nil then
		return nil, "bad_item"
	elseif not self:_owns(player, self:_saved(player), id) then
		return nil, "not_owned"
	end
	self:_update(player, function(saved)
		saved.Equipped = saved.Equipped or {}
		saved.Equipped[entry.Kind] = id
	end)
	return true, nil
end

function Class.SetWheel(self: any, player: any, slot: number, id: string?): (boolean?, string?)
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return nil, "not_loaded"
	end
	local entry = id and deps.config.List[id]
	if slot % 1 ~= 0 or slot < 1 or slot > deps.config.WheelSlots or (id ~= nil and (entry == nil or entry.Kind ~= "Emote")) then
		return nil, "bad_item"
	end
	local before = self:_saved(player)
	if id ~= nil and not self:_owns(player, before, id) then
		return nil, "not_owned"
	end
	local wheel = self:_wheel(player, before)
	for i, other in wheel do
		if other == id then
			wheel[i] = "" -- an emote is on the wheel once
		end
	end
	wheel[slot] = id or ""
	self:_update(player, function(saved)
		saved.Wheel = wheel
	end)
	return true, nil
end

function Class.OpenCrate(self: any, player: any, crateId: string): (any?, string?)
	local deps: Deps = self._deps
	local core, config = deps.core, deps.config
	if not core.isLoaded(player) then
		return nil, "not_loaded"
	end
	local crate = config.Crates[crateId]
	if crate == nil then
		return nil, "bad_item"
	end
	local before = self:_saved(player)
	local view = self:_crate(before, crateId)
	if view.Complete then
		return nil, "complete"
	elseif not core.canAfford(player, config.Currency, crate.Cost) then
		return nil, "insufficient"
	end
	local at = core.rng:NextNumber() * 100
	local pick = view.Odds[#view.Odds].Id
	for _, entry in view.Odds do
		at -= entry.Percent
		if at < 0 then
			pick = entry.Id
			break
		end
	end
	local new = not (before.Owned and before.Owned[pick])
	-- Nothing yields between the checks above and this.
	local ok = core.purchase(player, config.Currency, crate.Cost, "CosmeticCrate", "Progression", function(p)
		p.Cosmetics = p.Cosmetics or {}
		local saved = p.Cosmetics
		saved.Owned = saved.Owned or {}
		saved.Owned[pick] = true
		saved.SinceNew = saved.SinceNew or {}
		saved.SinceNew[crateId] = if new then 0 else (saved.SinceNew[crateId] or 0) + 1
		p.Counters = p.Counters or {}
		p.Counters.CosmeticCrates = (p.Counters.CosmeticCrates or 0) + 1
		return p
	end)
	if not ok then
		return nil, "failed"
	end
	-- A new emote goes on the wheel by itself while there is room.
	if new and crate.Kind == "Emote" then
		local free = table.find(self:_wheel(player, self:_saved(player)), "")
		if free then
			self:SetWheel(player, free, pick)
		end
	end
	local refund = 0
	if not new and core.add(player, config.Currency, crate.Refund, "CosmeticRefund") then
		refund = crate.Refund
	end
	return { Id = pick, New = new, Refund = refund, State = self:GetState(player) }, nil
end

function Class.Emote(self: any, player: any, id: string): (boolean?, string?)
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return nil, "not_loaded"
	end
	local entry = deps.config.List[id]
	if entry == nil or entry.Kind ~= "Emote" then
		return nil, "bad_item"
	elseif not self:_owns(player, self:_saved(player), id) then
		return nil, "not_owned"
	elseif not deps.canEmote(player) then
		return nil, "busy"
	end
	local now = deps.clock()
	if now - (self._shown[player] or -math.huge) < deps.config.EmoteCooldown then
		return nil, "cooldown"
	end
	self._shown[player] = now
	local company = deps.dancersNear(player) > 0
	deps.showEmote(player, id)
	-- Counted for achievements now and then, so mashing the button isn't the way to finish them.
	if now - (self._counted[player] or -math.huge) >= deps.config.EmoteCountSeconds then
		self._counted[player] = now
		deps.core.update(player, "Progression", function(p)
			p.Counters = p.Counters or {}
			p.Counters.EmotesUsed = (p.Counters.EmotesUsed or 0) + 1
			if company then
				p.Counters.DanceParties = (p.Counters.DanceParties or 0) + 1
			end
			p.Seen = p.Seen or {}
			p.Seen.Emotes = p.Seen.Emotes or {}
			p.Seen.Emotes[id] = true
			return p
		end)
	end
	return true, nil
end

function Class.Forget(self: any, player: any)
	self._shown[player] = nil
	self._counted[player] = nil
end

return { new = Class.new, Class = Class }