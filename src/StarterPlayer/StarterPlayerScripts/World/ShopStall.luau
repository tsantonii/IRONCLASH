--!strict
--[[
	ShopStall (client)
	Owner: Person 3 (World, UI and Events)

	Brings the parts shop to life for whoever is near: the parts for sale turn slowly on their stands with their
	rarity and price above them, the dealer robot stands behind the counter, and the sign counts down.
	The stall itself is built by Services/ShopStall; the stock is GameData.GetShop().
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Ui = require(UI.Lib.Ui)
local GameData = require(UI.Lib.GameData)
local PartIcon = require(UI.Components.PartIcon) :: any
local PartModels = require(ReplicatedStorage.Shared.PartModels)
local RobotRig = require(ReplicatedStorage.Shared.Combat.RobotRig) :: any

local ShopStall = {}

local NEAR = 130 -- studs
local SIZE = 1.25 -- how big a part is on its stand
local DEALER = {
	Skeleton = { DefinitionId = "Skeleton_Vector", Rarity = "Rare", Variant = "Carbon" },
	Systems = { DefinitionId = "Systems_Bastion", Rarity = "Legendary", Variant = "Gilded" },
	Neuroptics = { DefinitionId = "Neuroptics_Mk1", Rarity = "Legendary" },
	Wiring = { DefinitionId = "Wiring_Mk1", Rarity = "Epic" },
	Shell = { DefinitionId = "Shell_Vector", Rarity = "Rare", Variant = "Weathered" },
}

type Show = { Model: Model, Rest: CFrame, Phase: number }

local started = false
function ShopStall.Init()
	if started then
		return
	end
	started = true
	local stall: Model? = nil
	local folder: Folder? = nil
	local shows: { Show } = {}
	local rig: any = nil
	local builtFor: number? = nil

	local function clear()
		if folder then
			folder:Destroy()
		end
		folder = nil
		table.clear(shows)
		if rig then
			rig:Destroy()
		end
		rig = nil
		builtFor = nil
	end

	local function build(model: Model, stock: any)
		clear()
		local f = Instance.new("Folder")
		f.Name = "PartsShopStock"
		f.Parent = workspace
		folder = f
		builtFor = stock.Window
		for _, stand in model:GetChildren() do
			local offer = stock.Offers[stand:GetAttribute("Offer") or 0]
			local item = offer and GameData.ToItem(offer.Component)
			if not item or not stand:IsA("BasePart") then
				continue
			end
			local function place(show: Model): CFrame
				local _, size = show:GetBoundingBox()
				local fit = math.min(1.5 / math.max(size.X, size.Z), 1.9 / size.Y, 1)
				show:ScaleTo(show:GetScale() * fit)
				local frame, scaled = show:GetBoundingBox()
				show.WorldPivot = frame
				local rest = CFrame.new(stand.Position + Vector3.new(0, 0.3 + scaled.Y / 2, 0)) * model:GetPivot().Rotation
				show:PivotTo(rest)
				show.Parent = f
				return rest
			end
			local blocks = PartIcon.model(item.Model, SIZE) :: Model
			local entry = { Model = blocks, Rest = place(blocks), Phase = #shows }
			table.insert(shows, entry)
			task.spawn(function()
				local show = PartIcon.meshModel(item.Model, SIZE)
				if show and f.Parent then
					entry.Rest = place(show)
					entry.Model = show
					blocks:Destroy()
				elseif show then
					show:Destroy()
				end
			end)
			local rarity = Ui.Theme.GetRarity(item.Rarity)
			local spot = Instance.new("Part")
			spot.Size = Vector3.one * 0.1
			spot.Transparency = 1
			spot.Anchored = true
			spot.CanCollide, spot.CanQuery, spot.CanTouch = false, false, false
			spot.CFrame = CFrame.new(stand.Position + Vector3.new(0, 2.5, 0))
			spot.Parent = f
			local label = Instance.new("BillboardGui")
			label.Size = UDim2.fromScale(1.7, 0.62)
			label.MaxDistance = 45
			label.Adornee = spot
			label.LightInfluence = 0
			label.Parent = f
			local function line(text: string, y: number, color: Color3)
				Ui.make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromScale(0, y), Size = UDim2.fromScale(1, 0.5), Text = text, TextScaled = true, Font = Ui.Theme.Fonts.Display, TextColor3 = color, TextStrokeTransparency = 0.3, Parent = label })
			end
			line(string.upper(item.Rarity), 0, rarity.Color)
			line(Ui.formatNumber(offer.Price) .. " ◈", 0.5, Color3.new(1, 1, 1))
		end
		rig = RobotRig.new(DEALER, { Scale = 0.95, Parent = f, Heavy = true, Name = "Dealer" })
		rig:SetBase(model:GetPivot() * CFrame.new(0, 0.3, 0.9))
		rig:Step(0)
	end

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		local camera = workspace.CurrentCamera
		if acc > 0.5 then
			acc = 0
			stall = CollectionService:GetTagged("PartsShop")[1] :: any
			local stock = GameData.GetShop()
			local near = stall ~= nil and camera ~= nil and ((stall :: Model):GetPivot().Position - camera.CFrame.Position).Magnitude < NEAR
			if near and stock then
				if builtFor ~= stock.Window and #(stall :: Model):GetChildren() > 40 then
					build(stall :: Model, stock)
				end
				local sign = (stall :: Model):FindFirstChild("Sign")
				local face = sign and sign:FindFirstChild("Face")
				local clock = face and face:FindFirstChild("Clock") :: TextLabel?
				if clock then
					clock.Text = "New parts in " .. Ui.formatDuration(math.max(0, stock.EndsAt - Ui.serverNow()))
				end
			elseif not near and folder then
				clear()
			end
		end
		if #shows > 0 then
			local t = os.clock()
			for _, s in shows do
				s.Model:PivotTo(s.Rest * CFrame.new(0, 0.08 * math.sin(t * 1.6 + s.Phase), 0) * CFrame.Angles(0, t * 0.7 + s.Phase, 0))
			end
			if rig then
				rig:Step(dt)
			end
		end
	end)
end

return ShopStall
