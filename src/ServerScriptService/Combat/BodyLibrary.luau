--!strict
-- BodyLibrary
-- Owner: Person 2 (Combat). Server-only.
--
-- The modelled robot bodies (RobotBodies, written by tools/blender/robots/build.py). They stay on the server so that
-- joining players don't download all of them; a client asks for one with Combat_GetBody when it needs to show it
-- (Shared.Combat.MeshRobots). Looks only: nothing here affects a fight.
-- PartBodies holds the players' robot parts (tools/blender/robots/player). Each has sections: the id alone gives the
-- whole model, "Shell_Mk1_Lite" the light one, "_Crack" and "_Patch" what some finishes lay over it.

local EncodingService = game:GetService("EncodingService")

local folder = script.Parent.RobotBodies
local parts = script.Parent.PartBodies
local ready: { [string]: any } = {}

local BodyLibrary = {}

local function partSection(id: string): any?
	local module, section = parts:FindFirstChild(id), "Full"
	if module == nil then
		local base, name = string.match(id, "^(.+)_(%a+)$")
		module, section = if base then parts:FindFirstChild(base) else nil, name or ""
		if section == "Full" then
			return nil
		end
	end
	return if module and module:IsA("ModuleScript") then (require :: any)(module).Sections[section] else nil
end

-- The body for a character or part id, its mesh data as a (still compressed) buffer; nil when there is none.
function BodyLibrary.Get(id: string): any?
	if ready[id] == nil then
		local module = folder:FindFirstChild(id)
		local source = if module and module:IsA("ModuleScript") then (require :: any)(module) else partSection(id)
		if source == nil then
			return nil
		end
		local body = table.clone(source)
		body.Data = EncodingService:Base64Decode(buffer.fromstring(body.Data))
		ready[id] = body
	end
	return ready[id]
end

return BodyLibrary
