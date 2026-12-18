--!strict
--[[
	RateLimiter
	Owner: Person 1 (Core)

	Token bucket per key (usually a Player). Pure logic with an injected clock.

	  local limiter = RateLimiter.new(capacity, perSecond, clock)
	  if limiter:Take(player) then ... end   -- false = over the limit
	  limiter:Forget(player)                  -- on PlayerRemoving
]]

local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(capacity: number, perSecond: number, clock: () -> number)
	assert(capacity >= 1 and perSecond > 0, "RateLimiter: bad limits")
	return setmetatable({
		_capacity = capacity,
		_perSecond = perSecond,
		_clock = clock,
		_buckets = {} :: { [any]: { tokens: number, at: number } },
	}, RateLimiter)
end

function RateLimiter.Take(self: any, key: any, cost: number?): boolean
	local now = self._clock()
	local bucket = self._buckets[key]
	if bucket == nil then
		bucket = { tokens = self._capacity, at = now }
		self._buckets[key] = bucket
	else
		local elapsed = math.max(0, now - bucket.at)
		bucket.tokens = math.min(self._capacity, bucket.tokens + elapsed * self._perSecond)
		bucket.at = now
	end
	local need = cost or 1
	if bucket.tokens < need then
		return false
	end
	bucket.tokens -= need
	return true
end

function RateLimiter.Forget(self: any, key: any)
	self._buckets[key] = nil
end

return RateLimiter
