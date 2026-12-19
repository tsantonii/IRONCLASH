--!strict
--[[
	TradeService
	Owner: Person 4 (Economy and Progression). Limits: Config.Trading (shipped with Enabled = false).

	Parts for parts between two players in the same server. Closed unless Config.Trading.Enabled is true AND Core
	offers a crash-safe joint save (deps.commitTogether, proposed as PlayerDataService.SaveTogether in
	SHARED_CONTRACTS 15.5). Without that, a server crash between the two players' saves could copy or destroy a part.

	Flow: Invite -> Respond -> both edit their offers -> both Confirm -> review countdown -> swap.
	  * Every change to either offer raises Revision and clears both confirmations. Confirm names the revision
	    the player was looking at, so nobody can swap an item out from under a confirmation.
	  * During the countdown either player can still change or cancel.
	  * Ownership, locks, equipped parts, space and limits are checked when a part is offered AND again at the swap.

	  service:IsOpen() -> boolean
	  service:Invite(from, to) -> (ok, err?)
	  service:Respond(player, fromUserId, accept) -> (ok, err?)     yields (policy check)
	  service:SetItem(player, uid, offered) -> (ok, err?)
	  service:Confirm(player, revision) -> (ok, err?)
	  service:Cancel(player) -> (ok, err?)
	  service:GetView(player) -> View?
	  service:Update() / :RemovePlayer(player)

	Errors: "disabled" | "not_loaded" | "bad_target" | "busy" | "cooldown" | "daily_limit" | "locked_feature" (account
	too new or not enough progress) | "no_invite" | "no_trade" | "stale" | "not_owned" | "locked" | "equipped" |
	"held" (came from a trade recently) | "paid_item" | "too_many" | "full" | "empty" | "committing" | "failed"

	commitTogether(a, b, apply) -> (ok, err?): Core runs apply() (never yields; returns true, or false and a reason
	having changed nothing), stores both players together, and restores both if it can't.

	Saved in Progression.Trades = { Day, Count, History = { { At, With, WithName, Gave, Got } } }.
	Notices: { Type = "TradeInvite", FromUserId, FromName, ExpiresIn }, { Type = "TradeClosed", Reason }.
]]

local Metrics = require(script.Parent.Metrics)

local DAY = 86400

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.Trading
	commitTogether: ((a: any, b: any, apply: () -> (boolean, string?)) -> (boolean, string?))?,
	notify: (player: any, payload: any) -> (),
	sendView: (player: any, view: any) -> (),
}

function Class.new(deps: Deps)
	return setmetatable({
		_deps = deps,
		_invites = {} :: { [any]: any }, -- [from] = { To, ExpiresAt }: one open invitation per player
		_cooldown = {} :: { [any]: number },
		_trades = {} :: { [any]: any }, -- [player] = trade (both players point at the same one)
	}, Class)
end

function Class.IsOpen(self: any): boolean
	return self._deps.config.Enabled == true and self._deps.commitTogether ~= nil
end

local function otherOf(trade: any, player: any): any
	return if trade.A == player then trade.B else trade.A
end

function Class._tradesToday(self: any, player: any): number
	local t = self._deps.core.area(player, "Progression").Trades
	return if t and t.Day == math.floor(self._deps.core.now() / DAY) then t.Count else 0
end

-- Why this player can't trade at all right now, or nil.
function Class._playerProblem(self: any, player: any): string?
	local core, config = self._deps.core, self._deps.config
	if not core.isLoaded(player) then
		return "not_loaded"
	end
	if (player.AccountAge or 0) < config.MinAccountAgeDays or not Metrics.requirements(Metrics.reader(core, player), config.Requires) then
		return "locked_feature"
	end
	if self:_tradesToday(player) >= config.MaxPerDay then
		return "daily_limit"
	end
	return nil
end

function Class.Invite(self: any, from: any, to: any): (boolean, string?)
	if not self:IsOpen() then
		return false, "disabled"
	end
	if to == nil or to == from or to.UserId == from.UserId then
		return false, "bad_target"
	end
	local problem = self:_playerProblem(from)
	if problem then
		return false, problem
	end
	if self:_playerProblem(to) then
		return false, "bad_target"
	end
	if self._trades[from] or self._trades[to] then
		return false, "busy"
	end
	local now = self._deps.core.now()
	if now < (self._cooldown[from] or 0) then
		return false, "cooldown"
	end
	self._cooldown[from] = now + self._deps.config.InviteCooldownSeconds
	self._invites[from] = { To = to, ExpiresAt = now + self._deps.config.InviteSeconds }
	self._deps.notify(to, {
		Type = "TradeInvite", FromUserId = from.UserId, FromName = from.DisplayName or from.Name, ExpiresIn = self._deps.config.InviteSeconds,
	})
	return true, nil
end

function Class._findInvite(self: any, player: any, fromUserId: number): any?
	for from, invite in self._invites do
		if invite.To == player and from.UserId == fromUserId and self._deps.core.now() < invite.ExpiresAt then
			return from
		end
	end
	return nil
end

function Class.Respond(self: any, player: any, fromUserId: number, accept: boolean): (boolean, string?)
	if not self:IsOpen() then
		return false, "disabled"
	end
	local from = self:_findInvite(player, fromUserId)
	if from == nil then
		return false, "no_invite"
	end
	self._invites[from] = nil
	if not accept then
		self._deps.notify(from, { Type = "TradeClosed", Reason = "declined" })
		return true, nil
	end
	local core = self._deps.core
	local paidAllowed = core.isPaidTradingAllowed(from) and core.isPaidTradingAllowed(player) -- yields
	local problem = self:_playerProblem(player) or self:_playerProblem(from)
	if problem then
		return false, problem
	end
	if self._trades[from] or self._trades[player] then
		return false, "busy"
	end
	local trade = {
		A = from, B = player,
		Offers = { [from] = {}, [player] = {} },
		Confirmed = {} :: { [any]: boolean },
		Revision = 1,
		ReviewEndsAt = nil,
		TouchedAt = core.now(),
		PaidAllowed = paidAllowed,
		Committing = false,
	}
	self._trades[from], self._trades[player] = trade, trade
	self:_send(trade)
	return true, nil
end

-- Why this part can't be traded by its owner, or nil.
function Class._itemProblem(self: any, trade: any, owner: any, uid: string): string?
	local core = self._deps.core
	local c = core.component(owner, uid)
	if c == nil then
		return "not_owned"
	elseif c.Locked then
		return "locked"
	elseif core.isEquipped(owner, uid) then
		return "equipped"
	elseif c.PaidRandom and not trade.PaidAllowed then
		return "paid_item"
	elseif c.Source == "Trade" and core.now() < (c.AcquiredAt or 0) + self._deps.config.HoldSeconds then
		return "held"
	end
	return nil
end

function Class._touch(self: any, trade: any)
	trade.Revision += 1
	trade.Confirmed = {}
	trade.ReviewEndsAt = nil
	trade.TouchedAt = self._deps.core.now()
	self:_send(trade)
end

function Class.SetItem(self: any, player: any, uid: string, offered: boolean): (boolean, string?)
	local trade = self._trades[player]
	if trade == nil then
		return false, "no_trade"
	end
	if trade.Committing then
		return false, "committing"
	end
	local offer = trade.Offers[player]
	local index = table.find(offer, uid)
	if offered then
		if index then
			return true, nil
		end
		if #offer >= self._deps.config.MaxItems then
			return false, "too_many"
		end
		local problem = self:_itemProblem(trade, player, uid)
		if problem then
			return false, problem
		end
		table.insert(offer, uid)
	else
		if not index then
			return true, nil
		end
		table.remove(offer, index)
	end
	self:_touch(trade)
	return true, nil
end

function Class.Confirm(self: any, player: any, revision: number): (boolean, string?)
	local trade = self._trades[player]
	if trade == nil then
		return false, "no_trade"
	end
	if trade.Committing then
		return false, "committing"
	end
	if revision ~= trade.Revision then
		return false, "stale"
	end
	if #trade.Offers[trade.A] + #trade.Offers[trade.B] == 0 then
		return false, "empty"
	end
	local now = self._deps.core.now()
	trade.Confirmed[player] = true
	trade.TouchedAt = now
	if trade.Confirmed[trade.A] and trade.Confirmed[trade.B] and trade.ReviewEndsAt == nil then
		trade.ReviewEndsAt = now + self._deps.config.ReviewSeconds
	end
	self:_send(trade)
	return true, nil
end

function Class.Cancel(self: any, player: any): (boolean, string?)
	local trade = self._trades[player]
	if trade == nil then
		return false, "no_trade"
	end
	if trade.Committing then
		return false, "committing"
	end
	self:_close(trade, "cancelled")
	return true, nil
end

function Class._close(self: any, trade: any, reason: string)
	for _, player in { trade.A, trade.B } do
		if self._trades[player] == trade then
			self._trades[player] = nil
			self._deps.notify(player, { Type = "TradeClosed", Reason = reason })
		end
	end
end

---------------------------------------------------------------- The swap

-- Checks the whole trade again. Never yields.
function Class._tradeProblem(self: any, trade: any): string?
	local core = self._deps.core
	for _, player in { trade.A, trade.B } do
		local problem = self:_playerProblem(player)
		if problem then
			return problem
		end
		for _, uid in trade.Offers[player] do
			local itemProblem = self:_itemProblem(trade, player, uid)
			if itemProblem then
				return itemProblem
			end
		end
		-- Room for everything coming in, without counting on what goes out: each part is moved on its own.
		if core.count(player) + #trade.Offers[otherOf(trade, player)] > core.capacity(player) then
			return "full"
		end
	end
	return nil
end

function Class._summaries(self: any, player: any, uids: { string }): { any }
	local list = {}
	for _, uid in uids do
		local c = self._deps.core.component(player, uid)
		table.insert(list, { Uid = uid, DefinitionId = c.DefinitionId, Rarity = c.Rarity, Mutation = c.Mutation })
	end
	return list
end

-- Moves everything and records it, or changes nothing. Never yields.
function Class._swap(self: any, trade: any): (boolean, string?)
	local core, config = self._deps.core, self._deps.config
	local problem = self:_tradeProblem(trade)
	if problem then
		return false, problem
	end
	local gave = { [trade.A] = self:_summaries(trade.A, trade.Offers[trade.A]), [trade.B] = self:_summaries(trade.B, trade.Offers[trade.B]) }
	local options = { AllowPaidRandom = trade.PaidAllowed }
	local moved = {}
	for _, from in { trade.A, trade.B } do
		local to = otherOf(trade, from)
		for _, uid in trade.Offers[from] do
			local ok, err = core.transfer(from, to, uid, "Trade", options)
			if not ok then
				-- Everything was checked a moment ago, so this shouldn't happen. Put back what moved.
				for i = #moved, 1, -1 do
					local m = moved[i]
					local back, backErr = core.transfer(m.To, m.From, m.Uid, "TradeUndo", { AllowPaidRandom = true })
					if not back then
						core.log(`[Trading] UNDO FAILED {m.Uid} {m.To.UserId} -> {m.From.UserId}: {tostring(backErr)}`)
					end
				end
				return false, err or "failed"
			end
			table.insert(moved, { From = from, To = to, Uid = uid })
		end
	end
	local now = core.now()
	local today = math.floor(now / DAY)
	for _, player in { trade.A, trade.B } do
		local other = otherOf(trade, player)
		core.update(player, "Progression", function(p)
			local t = p.Trades or { Day = today, Count = 0, History = {} }
			if t.Day ~= today then
				t.Day, t.Count = today, 0
			end
			t.Count += 1
			table.insert(t.History, 1, { At = now, With = other.UserId, WithName = other.DisplayName or other.Name, Gave = gave[player], Got = gave[other] })
			while #t.History > config.HistorySize do
				table.remove(t.History)
			end
			p.Trades = t
			return p
		end)
	end
	return true, nil
end

function Class._commit(self: any, trade: any)
	trade.Committing = true
	local done, swapped = false, false
	local callOk, ok, err = pcall(self._deps.commitTogether, trade.A, trade.B, function(): (boolean, string?)
		if done then
			return false, "failed" -- one trade, one swap, whatever the caller does
		end
		done = true
		local result, problem = self:_swap(trade)
		swapped = result
		return result, problem
	end)
	if not callOk then
		self._deps.core.log(`[Trading] commit errored: {tostring(ok)}`)
		ok, err = false, "failed"
	end
	self:_close(trade, if ok and swapped then "completed" else err or "failed")
end

function Class.Update(self: any)
	local core, config = self._deps.core, self._deps.config
	local now = core.now()
	for from, invite in table.clone(self._invites) do
		if now >= invite.ExpiresAt then
			self._invites[from] = nil
			self._deps.notify(from, { Type = "TradeClosed", Reason = "expired" })
		end
	end
	local seen = {}
	for _, trade in table.clone(self._trades) do
		if not seen[trade] and not trade.Committing then
			seen[trade] = true
			if not self:IsOpen() then
				self:_close(trade, "disabled")
			elseif trade.ReviewEndsAt and now >= trade.ReviewEndsAt then
				task.spawn(self._commit, self, trade)
			elseif trade.ReviewEndsAt == nil and now >= trade.TouchedAt + config.IdleSeconds then
				self:_close(trade, "idle")
			end
		end
	end
end

function Class.RemovePlayer(self: any, player: any)
	self._invites[player] = nil
	self._cooldown[player] = nil
	for from, invite in table.clone(self._invites) do
		if invite.To == player then
			self._invites[from] = nil
		end
	end
	local trade = self._trades[player]
	if trade and not trade.Committing then
		self:_close(trade, "left")
	end
end

---------------------------------------------------------------- Views

function Class.GetView(self: any, player: any): any?
	local trade = self._trades[player]
	if trade == nil then
		return nil
	end
	local core = self._deps.core
	local other = otherOf(trade, player)
	local function offerOf(owner: any): { any }
		local list = {}
		for _, uid in trade.Offers[owner] do
			local c = core.component(owner, uid)
			if c then
				table.insert(list, c) -- the whole part, so stats, level and condition are visible before confirming
			end
		end
		return list
	end
	return {
		WithUserId = other.UserId,
		WithName = other.DisplayName or other.Name,
		Mine = offerOf(player),
		Theirs = offerOf(other),
		MyConfirmed = trade.Confirmed[player] == true,
		TheirConfirmed = trade.Confirmed[other] == true,
		Revision = trade.Revision,
		ReviewEndsAt = trade.ReviewEndsAt,
		-- Shown as a warning: one side gives everything.
		OneSided = (#trade.Offers[player] == 0) ~= (#trade.Offers[other] == 0),
	}
end

function Class._send(self: any, trade: any)
	for _, player in { trade.A, trade.B } do
		self._deps.sendView(player, self:GetView(player))
	end
end

return { new = Class.new, Class = Class }
