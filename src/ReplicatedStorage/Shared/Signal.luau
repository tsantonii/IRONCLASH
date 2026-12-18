--!strict
--[[
	Signal
	Owner: Person 1 (Core)

	A tiny synchronous event, used by Core services so other areas can react
	(e.g. PlayerDataService.OnChanged, CurrencyService.OnChanged).

	  local s = Signal.new()
	  local conn = s:Connect(function(a, b) ... end)
	  s:Fire(1, 2)          -- each listener runs in its own thread (task.spawn),
	                        -- so a listener that errors or yields can't break the caller.
	  conn:Disconnect()
]]

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _listeners = {} :: { any } }, Signal)
end

function Signal.Connect(self: any, fn: (...any) -> ()): Connection
	assert(type(fn) == "function", "Signal:Connect expects a function")
	local listener = { fn = fn }
	table.insert(self._listeners, listener)
	local connection = { Connected = true } :: any
	function connection.Disconnect(conn: any)
		if not conn.Connected then
			return
		end
		conn.Connected = false
		local index = table.find(self._listeners, listener)
		if index then
			table.remove(self._listeners, index)
		end
	end
	return connection
end

function Signal.Fire(self: any, ...: any)
	-- Copy so listeners that disconnect during Fire don't skip others.
	for _, listener in table.clone(self._listeners) do
		task.spawn(listener.fn, ...)
	end
end

function Signal.DisconnectAll(self: any)
	table.clear(self._listeners)
end

return Signal
