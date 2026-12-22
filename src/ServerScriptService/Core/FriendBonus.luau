--!strict
--[[
	FriendBonus
	Owner: Person 1 (Core)

	Luck for playing with friends (numbers: Config.FriendLuck). Started by Services/FriendLuck.
	Friendships are asked from Roblox once per pair when somebody joins and remembered; GetLuck never yields.

	  FriendBonus.new({ areFriends = fn(a, b) -> boolean (may yield or error), changed = fn(player, count)? })
	  bonus:Add(player)       checks them against everyone already here (yields)
	  bonus:Remove(player)
	  bonus:Count(player) -> number
	  bonus:Luck(player) -> number     additive luck, capped
	  bonus:Currency(player) -> number     extra Scrap and Credits as a share, capped
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config.FriendLuck)

local FriendBonus = {}
FriendBonus.__index = FriendBonus

function FriendBonus.new(deps: { areFriends: (any, any) -> boolean, changed: ((any, number) -> ())? })
	return setmetatable({ _deps = deps, _friends = {} :: { [any]: { [any]: boolean } } }, FriendBonus)
end

function FriendBonus._notify(self: any, player: any)
	if self._deps.changed and self._friends[player] then
		self._deps.changed(player, self:Count(player))
	end
end

function FriendBonus.Add(self: any, player: any)
	if self._friends[player] then
		return
	end
	self._friends[player] = {}
	local others = {}
	for other in self._friends do
		if other ~= player then
			table.insert(others, other)
		end
	end
	for _, other in others do
		local ok, friends = pcall(self._deps.areFriends, player, other)
		-- Either may have left while Roblox answered.
		if ok and friends == true and self._friends[player] and self._friends[other] then
			self._friends[player][other] = true
			self._friends[other][player] = true
			self:_notify(player)
			self:_notify(other)
		end
	end
end

function FriendBonus.Remove(self: any, player: any)
	local list = self._friends[player]
	self._friends[player] = nil
	for other in list or {} do
		if self._friends[other] then
			self._friends[other][player] = nil
			self:_notify(other)
		end
	end
end

function FriendBonus.Count(self: any, player: any): number
	local n = 0
	for _ in self._friends[player] or {} do
		n += 1
	end
	return n
end

function FriendBonus.Luck(self: any, player: any): number
	return math.min(self:Count(player), Config.MaxFriends) * Config.PerFriend
end

-- Extra Scrap and Credits as a share: 0.1 = +10%.
function FriendBonus.Currency(self: any, player: any): number
	return math.min(self:Count(player), Config.MaxFriends) * Config.CurrencyPerFriend
end

return FriendBonus