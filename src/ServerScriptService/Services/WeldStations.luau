--[[
	WeldStations
	Owner: Person 3 (World, UI and Events). Rules, levels and pay: Core.StationService, Config.Weld.

	Puts every player's welding station into the world while they are in the server, and takes it away
	when they leave. The map (tools/WorldBuilder) holds the places and the four looks:
	  Workspace.IRONCLASH_World.WeldSlots      invisible parts with a WeldSlot number (1..Config.Weld.Stations);
	                                           the frame's -Z looks at the hub's middle
	  ServerStorage.IRONCLASH_WeldStations     WeldStation_1 .. WeldStation_4 (Config.Weld.tier) and WelderGear

	A station Model is tagged "WeldStation" with attributes the client (World/WeldFx, UI) reads:
	  OwnerId, OwnerName, Level, UpgradeEndsAt (0 = none), Welding (someone is welding right now)

	Welding = the owner's character stands in the station's zone (Config.Weld.StandZone). Measured here from
	the character on the server, so a client can't claim to be welding. While welding, the character wears
	the helmet and holds the torch, and its hands reach for the work (IKControl), for everyone to see.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Weld = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Weld"))
local StationService = require(ServerScriptService:WaitForChild("Core"):WaitForChild("StationService"))

local WeldStations = {}

type Record = { Slot: CFrame, Model: Model?, Tier: number, Welding: boolean, Gear: { Instance } }
local records: { [Player]: Record } = {}

-- True if a point (in the station's own space) is inside the stand zone. Pure, for tests.
function WeldStations.InZone(p: Vector3): boolean
	local z = Weld.StandZone
	return math.abs(p.X) <= z.HalfX and p.Z >= z.MinZ and p.Z <= z.MaxZ and p.Y >= -2 and p.Y <= z.Height
end

local function slotFrame(slot: number): CFrame?
	local world = workspace:FindFirstChild("IRONCLASH_World")
	local slots = world and world:FindFirstChild("WeldSlots")
	for _, p in if slots then slots:GetChildren() else {} do
		if p:GetAttribute("WeldSlot") == slot then
			return (p :: BasePart).CFrame
		end
	end
	return nil
end

----------------------------------------------------------------------
-- The welder's gear
----------------------------------------------------------------------

local function attach(prop: Instance, to: BasePart, offset: CFrame, gear: { Instance })
	local clone = prop:Clone() :: Model
	local root = clone.PrimaryPart :: BasePart
	clone:PivotTo(to.CFrame * offset)
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			if d ~= root then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = root, d
				w.Parent = d
			end
		end
	end
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = to, root
	w.Parent = root
	clone.Parent = to.Parent
	table.insert(gear, clone)
end

local function reach(humanoid: Humanoid, character: Model, side: string, target: Instance?, kind: Enum.IKControlType, gear: { Instance })
	local hand, upper = character:FindFirstChild(side .. "Hand"), character:FindFirstChild(side .. "UpperArm")
	if not (hand and upper and target) then
		return -- not an R15 body: it still welds, just without the reach
	end
	local ik = Instance.new("IKControl")
	ik.Name = "WeldReach" .. side
	ik.Type = kind
	ik.ChainRoot = upper
	ik.EndEffector = hand
	ik.Target = target
	ik.SmoothTime = 0.12
	ik.Parent = humanoid
	table.insert(gear, ik)
end

local function removeGear(record: Record)
	for _, g in record.Gear do
		g:Destroy()
	end
	table.clear(record.Gear)
end

local function wearGear(player: Player, record: Record)
	removeGear(record)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local library = ServerStorage:FindFirstChild("IRONCLASH_WeldStations")
	local gear = library and library:FindFirstChild("WelderGear")
	if not (character and humanoid and gear and record.Model) then
		return
	end
	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local helmet = gear.Helmet:Clone()
		local size = math.max(head.Size.X, head.Size.Y, head.Size.Z) / 1.25
		helmet:ScaleTo(math.clamp(size, 0.7, 1.8))
		attach(helmet, head, CFrame.new(), record.Gear)
		helmet:Destroy()
	end
	local hand = character:FindFirstChild("RightHand")
	if hand and hand:IsA("BasePart") then
		-- The hand takes GripR's place and direction, so this offset points the torch at the seam.
		local grip = record.Model:FindFirstChild("GripR", true) :: Attachment
		local seam = record.Model:FindFirstChild("WeldPoint", true) :: Attachment
		local aim = CFrame.lookAt(grip.WorldPosition, seam.WorldPosition + Vector3.new(0, 0.3, 0))
		attach(gear.Torch, hand, grip.WorldCFrame:ToObjectSpace(aim), record.Gear)
	end
	reach(humanoid, character, "Right", record.Model:FindFirstChild("GripR", true), Enum.IKControlType.Transform, record.Gear)
	reach(humanoid, character, "Left", record.Model:FindFirstChild("GripL", true), Enum.IKControlType.Position, record.Gear)
end

----------------------------------------------------------------------
-- Stations
----------------------------------------------------------------------

local function place(player: Player, record: Record, level: number)
	local tier = Weld.tier(level)
	local library = ServerStorage:FindFirstChild("IRONCLASH_WeldStations")
	local template = library and library:FindFirstChild("WeldStation_" .. tier)
	if not template then
		warn("[WeldStations] WeldStation_" .. tier .. " is missing; run WorldBuilder.Build() in Edit mode")
		return
	end
	local new = template:Clone() :: Model
	new.Name = "WeldStation"
	new:PivotTo(record.Slot)
	-- The owner always has it, so the trail can lead there from anywhere; others get it when near.
	new.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	new:AddPersistentPlayer(player)
	new:SetAttribute("OwnerId", player.UserId)
	new:SetAttribute("OwnerName", player.DisplayName)
	new:SetAttribute("Level", level)
	new:SetAttribute("UpgradeEndsAt", 0)
	new:SetAttribute("Welding", record.Welding)
	CollectionService:AddTag(new, "WeldStation")
	local folder = workspace:FindFirstChild("WeldStations")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "WeldStations"
		folder.Parent = workspace
	end
	new.Parent = folder
	if record.Model then
		record.Model:Destroy()
	end
	record.Model = new
	record.Tier = tier
	if record.Welding then
		wearGear(player, record) -- the hands must reach for the new bench
	end
end

local function sync(player: Player, record: Record)
	StationService.Settle(player)
	local level = StationService.GetLevel(player)
	if record.Model == nil or Weld.tier(level) ~= record.Tier then
		place(player, record, level)
	end
	local m = record.Model
	if m then
		m:SetAttribute("Level", level)
		m:SetAttribute("UpgradeEndsAt", WeldStations._endsAt(player))
	end
end

function WeldStations._endsAt(player: Player): number
	local PlayerDataService = require(ServerScriptService.Core.PlayerDataService) :: any
	local saved = PlayerDataService.GetArea(player, "Station")
	return saved and saved.UpgradeEndsAt or 0
end

local function standing(player: Player, record: Record): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 then
		return false
	end
	return WeldStations.InZone(record.Slot:PointToObjectSpace(root.Position))
end

local function add(player: Player)
	if player.Parent == nil or records[player] then
		return
	end
	local slot = StationService.Assign(player)
	local frame = slot and slotFrame(slot)
	if not frame then
		warn("[WeldStations] no free station for " .. player.Name)
		return
	end
	local record: Record = { Slot = frame, Model = nil, Tier = 0, Welding = false, Gear = {} }
	records[player] = record
	sync(player, record)
end

local function remove(player: Player)
	local record = records[player]
	records[player] = nil
	StationService.Release(player)
	if record then
		removeGear(record)
		if record.Model then
			record.Model:Destroy()
		end
	end
end

local started = false
function WeldStations.Start()
	if started then
		return
	end
	started = true
	Players.PlayerRemoving:Connect(remove)
	-- Once the saved data (the level) is there. Core may start after this service, so don't ask it to wait.
	local PlayerDataService = require(ServerScriptService.Core.PlayerDataService) :: any
	PlayerDataService.OnLoaded(function(player)
		task.spawn(add, player)
	end)
	for _, player in Players:GetPlayers() do
		if PlayerDataService.IsLoaded(player) then
			task.spawn(add, player)
		end
	end
	-- Who is standing at their station. Quick, so the WELD button reacts at once.
	task.spawn(function()
		while true do
			task.wait(0.15)
			for player, record in records do
				local on = standing(player, record)
				if on ~= record.Welding then
					record.Welding = on
					StationService.SetWelding(player, on)
					if record.Model then
						record.Model:SetAttribute("Welding", on)
					end
					if on then
						wearGear(player, record)
					else
						removeGear(record)
					end
				end
			end
		end
	end)
	-- Levels, looks and finished upgrades.
	task.spawn(function()
		while true do
			task.wait(1)
			for player, record in records do
				local ok, err = pcall(sync, player, record)
				if not ok then
					warn("[WeldStations] " .. player.Name .. ": " .. tostring(err))
				end
			end
		end
	end)
end

return WeldStations