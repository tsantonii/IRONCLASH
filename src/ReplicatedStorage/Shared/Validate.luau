--!strict
--[[
	Validate
	Owner: Person 1 (Core)

	Checks remote payloads against the argument specs declared in
	ReplicatedStorage.Remotes.Definitions. Pure logic, safe on client and server.

	Arg spec fields:
	  Type      "integer" | "number" | "string" | "boolean" | "enum" | "primitive" | "list"
	  Of        (list) spec every item must pass
	  MaxItems  (list) most items allowed (default 50). Lists must be plain arrays 1..n, not empty.
	  Min, Max  numeric range (integer/number), inclusive
	  MaxLength string byte length limit (default 64)
	  Values    list of allowed strings (enum)
	  Optional  true = nil is allowed

	Validate.args(specs, args, argCount) -> (ok, reason?)
	  argCount is select("#", ...) of what the client sent, so extra
	  trailing arguments are rejected too.
]]

export type ArgSpec = {
	Type: string,
	Min: number?,
	Max: number?,
	MaxLength: number?,
	Values: { string }?,
	Optional: boolean?,
	Of: any?,
	MaxItems: number?,
}

local Validate = {}

Validate.DEFAULT_MAX_STRING = 64

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

-- Returns (ok, reason?) for one value.
function Validate.value(spec: ArgSpec, value: any): (boolean, string?)
	if value == nil then
		if spec.Optional then
			return true
		end
		return false, "missing"
	end
	local kind = spec.Type
	if kind == "integer" or kind == "number" then
		if type(value) ~= "number" or not isFinite(value) then
			return false, "not a finite number"
		end
		if kind == "integer" and value ~= math.floor(value) then
			return false, "not an integer"
		end
		if spec.Min and value < spec.Min then
			return false, "below minimum"
		end
		if spec.Max and value > spec.Max then
			return false, "above maximum"
		end
		return true
	elseif kind == "string" or kind == "enum" then
		if type(value) ~= "string" then
			return false, "not a string"
		end
		if #value > (spec.MaxLength or Validate.DEFAULT_MAX_STRING) then
			return false, "string too long"
		end
		if utf8.len(value) == nil then
			return false, "invalid utf8"
		end
		if kind == "enum" then
			if spec.Values == nil or table.find(spec.Values, value) == nil then
				return false, "not an allowed value"
			end
		end
		return true
	elseif kind == "boolean" then
		if type(value) ~= "boolean" then
			return false, "not a boolean"
		end
		return true
	elseif kind == "primitive" then
		-- boolean, finite number or short string; the handler checks the exact meaning.
		local t = type(value)
		if t == "boolean" then
			return true
		elseif t == "number" then
			return Validate.value({ Type = "number", Min = spec.Min, Max = spec.Max }, value)
		elseif t == "string" then
			return Validate.value({ Type = "string", MaxLength = spec.MaxLength }, value)
		end
		return false, "not a primitive"
	elseif kind == "list" then
		if type(value) ~= "table" or getmetatable(value) ~= nil then
			return false, "not a list"
		end
		local count = 0
		for key in value do
			if type(key) ~= "number" then
				return false, "not a list"
			end
			count += 1
		end
		if count == 0 then
			return false, "empty list"
		end
		if count ~= #value then
			return false, "not a list"
		end
		if count > (spec.MaxItems or 50) then
			return false, "too many items"
		end
		if spec.Of == nil or spec.Of.Type == "list" then
			return false, "bad list spec"
		end
		for i = 1, count do
			local ok, reason = Validate.value(spec.Of, value[i])
			if not ok then
				return false, `item {i}: {reason}`
			end
		end
		return true
	end
	return false, `unknown spec type {tostring(kind)}`
end

-- Validates a whole argument list. `args` is { ... } packed with argCount = select("#", ...).
function Validate.args(specs: { ArgSpec }, args: { any }, argCount: number): (boolean, string?)
	if argCount > #specs then
		return false, `too many arguments ({argCount} > {#specs})`
	end
	for i, spec in specs do
		local ok, reason = Validate.value(spec, args[i])
		if not ok then
			return false, `arg {i}: {reason}`
		end
	end
	return true
end

return Validate
