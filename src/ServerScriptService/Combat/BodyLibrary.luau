--!strict
-- BodyLibrary
-- Owner: Person 2 (Combat). Server-only.
--
-- The modelled robot bodies (RobotBodies, written by tools/blender/robots/build.py). They stay on the server so that
-- joining players don't download all of them; a client asks for one with Combat_GetBody when it needs to show it
-- (Shared.Combat.MeshRobots). Looks only: nothing here affects a fight.

local EncodingService = game:GetService("EncodingService")

local folder = script.Parent.RobotBodies
local ready: { [string]: any } = {}

local BodyLibrary = {}

-- The body for a character id, its mesh data as a (still compressed) buffer; nil when there is none.
function BodyLibrary.Get(id: string): any?
	if ready[id] == nil then
		local module = folder:FindFirstChild(id)
		if module == nil or not module:IsA("ModuleScript") then
			return nil
		end
		local body = table.clone((require :: any)(module))
		body.Data = EncodingService:Base64Decode(buffer.fromstring(body.Data))
		ready[id] = body
	end
	return ready[id]
end

return BodyLibrary
