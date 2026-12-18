--!strict
--[[
	SessionLock
	Owner: Person 1 (Core)

	Decides whether this server may take a player's saved data.
	Only one server at a time may own a player's data; this stops two servers
	from saving over each other (a classic duplication exploit).

	A lock is { Id: string, Time: number } stored next to the data.
	The owning server refreshes Time on every save. A lock older than
	EXPIRY_SECONDS is treated as abandoned (e.g. the server crashed).
	Pure logic: no Roblox services, so it can be unit tested.
]]

local SessionLock = {}

export type Lock = {
	Id: string,
	Time: number,
}

-- Autosave refreshes the lock every ~60s, so 5 minutes means several missed saves.
SessionLock.EXPIRY_SECONDS = 300

-- Returns true if a server with session id `myId` may take data that has `lock`, at time `now`.
function SessionLock.canAcquire(lock: Lock?, myId: string, now: number): boolean
	if lock == nil then
		return true
	end
	if type(lock) ~= "table" or type(lock.Id) ~= "string" or type(lock.Time) ~= "number" then
		-- Malformed lock: nobody can be relying on it.
		return true
	end
	if lock.Id == myId then
		return true
	end
	return now - lock.Time > SessionLock.EXPIRY_SECONDS
end

-- Returns true if this server still owns the data, i.e. it is safe to save over it.
function SessionLock.stillOwns(lock: Lock?, myId: string): boolean
	return type(lock) == "table" and lock.Id == myId
end

function SessionLock.new(myId: string, now: number): Lock
	return { Id = myId, Time = now }
end

return SessionLock
