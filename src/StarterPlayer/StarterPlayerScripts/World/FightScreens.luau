--!strict
--[[
	FightScreens
	Owner: Person 3 (World, UI and Events)

	Draws the fights happening in this server on the world's TVs:
	  - each ring's own screen, on the gate in front of it (parts tagged "FightScreen" with a RingId): the two robots,
	    their owners and health, and the winner, or "OPEN" when the ring is free;
	  - the four big screens flying around the hub (FightScreen with Billboard = true): a live picture of a
	    fight from its camera drones (World/LiveBoard), and the weather with its boost. World/FlyingScreens
	    keeps them in the air.
	Data comes from Person 2's BattleFeed (one message per battle start and end; health is replayed
	locally), so redrawing costs no network traffic. Display only.

	The SurfaceGuis live in PlayerGui with Adornee set to the screen parts, so they are local to this
	player and never fight with the server's copy of the world.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = script.Parent.Parent:WaitForChild("UI")
local WorldState = require(UI:WaitForChild("Lib"):WaitForChild("WorldState"))

local LiveBoard = require(script.Parent:WaitForChild("LiveBoard"))

local FightScreens = {}

local RED = Color3.fromRGB(235, 60, 70)
local BLUE = Color3.fromRGB(50, 160, 255)
local GOLD = Color3.fromRGB(255, 200, 40)
local DARK = Color3.fromRGB(16, 18, 22)
local DIM = Color3.fromRGB(130, 140, 155)
local WHITE = Color3.fromRGB(240, 244, 250)

type Panel = { Root: Frame, Title: TextLabel, NameA: TextLabel, NameB: TextLabel, OwnerA: TextLabel, OwnerB: TextLabel, BarA: Frame, BarB: Frame, Status: TextLabel, Versus: TextLabel }
local ringPanels: { [number]: { Panel } } = {}
local boards: { any } = {}
local folder: Instance -- PlayerGui (SurfaceGuis there with ResetOnSpawn = false survive respawns)

local function make(className: string, props: { [string]: any }): any
	local inst = Instance.new(className)
	local parent = props.Parent
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	inst.Parent = parent
	return inst
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local base = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = WHITE,
		Parent = parent,
	}
	for k, v in props do
		base[k] = v
	end
	return make("TextLabel", base)
end

local function bar(parent: Instance, pos: UDim2, size: UDim2, color: Color3, rightToLeft: boolean): Frame
	local back = make("Frame", { BackgroundColor3 = Color3.fromRGB(40, 44, 52), BorderSizePixel = 0, Position = pos, Size = size, Parent = parent })
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = back })
	local fill = make("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(if rightToLeft then 1 else 0, 0),
		Position = UDim2.fromScale(if rightToLeft then 1 else 0, 0),
		Size = UDim2.fromScale(1, 1),
		Parent = back,
	})
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = fill })
	return fill
end

local function surface(part: BasePart, face: Enum.NormalId, pixelsPerStud: number): SurfaceGui
	return make("SurfaceGui", {
		Name = part.Name .. "_" .. face.Name,
		Adornee = part,
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = pixelsPerStud,
		LightInfluence = 0,
		Brightness = 1.4,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ResetOnSpawn = false,
		Parent = folder,
	})
end

----------------------------------------------------------------------
-- Ring screens
----------------------------------------------------------------------

local function ringPanel(gui: SurfaceGui, ringId: number): Panel
	local root = make("Frame", { BackgroundColor3 = DARK, Size = UDim2.fromScale(1, 1), Parent = gui })
	local title = text(root, { Text = "RING " .. ringId, TextColor3 = GOLD, Position = UDim2.fromScale(0.05, 0.03), Size = UDim2.fromScale(0.9, 0.2) })
	local nameA = text(root, { Text = "", TextColor3 = RED, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.05, 0.27), Size = UDim2.fromScale(0.38, 0.17) })
	local nameB = text(root, { Text = "", TextColor3 = BLUE, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.57, 0.27), Size = UDim2.fromScale(0.38, 0.17) })
	local versus = text(root, { Text = "VS", TextColor3 = DIM, Position = UDim2.fromScale(0.43, 0.29), Size = UDim2.fromScale(0.14, 0.13) })
	local ownerA = text(root, { Text = "", Font = Enum.Font.GothamMedium, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.05, 0.45), Size = UDim2.fromScale(0.4, 0.1) })
	local ownerB = text(root, { Text = "", Font = Enum.Font.GothamMedium, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.55, 0.45), Size = UDim2.fromScale(0.4, 0.1) })
	local barA = bar(root, UDim2.fromScale(0.05, 0.6), UDim2.fromScale(0.42, 0.1), RED, false)
	local barB = bar(root, UDim2.fromScale(0.53, 0.6), UDim2.fromScale(0.42, 0.1), BLUE, true)
	local status = text(root, { Text = "OPEN", TextColor3 = WHITE, Position = UDim2.fromScale(0.05, 0.76), Size = UDim2.fromScale(0.9, 0.18) })
	return { Root = root, Title = title, NameA = nameA, NameB = nameB, OwnerA = ownerA, OwnerB = ownerB, BarA = barA, BarB = barB, Status = status, Versus = versus }
end

-- Health is read four times a second: the bars glide from one reading to the next.
local REDRAW = 0.25
local GLIDE = TweenInfo.new(REDRAW, Enum.EasingStyle.Linear)
local function setBar(fill: Frame, side: any)
	TweenService:Create(fill, GLIDE, { Size = UDim2.fromScale(math.clamp(side.Health / side.MaxHealth, 0, 1), 1) }):Play()
end

local function drawPanel(panel: Panel, b: any?)
	local live = b ~= nil
	panel.NameA.Visible = live
	panel.NameB.Visible = live
	panel.OwnerA.Visible = live
	panel.OwnerB.Visible = live
	panel.Versus.Visible = live
	panel.BarA.Parent.Visible = live
	panel.BarB.Parent.Visible = live
	-- A free ring just shows its number, large.
	panel.Title.Position = UDim2.fromScale(0.05, if live then 0.03 else 0.14)
	panel.Title.Size = UDim2.fromScale(0.9, if live then 0.2 else 0.46)
	panel.Status.Position = UDim2.fromScale(0.05, if live then 0.76 else 0.66)
	if not b then
		panel.Status.Text = "OPEN"
		panel.Status.TextColor3 = DIM
		return
	end
	panel.NameA.Text = string.upper(tostring(b.A.Name or "?"))
	panel.NameB.Text = string.upper(tostring(b.B.Name or "?"))
	panel.OwnerA.Text = if b.A.Owner then "@" .. tostring(b.A.Owner) else ""
	panel.OwnerB.Text = if b.B.Owner then "@" .. tostring(b.B.Owner) else (if b.Mode == "Pve" then "CAMPAIGN" else "")
	setBar(panel.BarA, b.A)
	setBar(panel.BarB, b.B)
	if b.Winner == "Draw" then
		panel.Status.Text = "DRAW!"
		panel.Status.TextColor3 = GOLD
	elseif b.Winner then
		local w = b[b.Winner]
		panel.Status.Text = LiveBoard.Label(w) .. " WINS!"
		panel.Status.TextColor3 = if b.Winner == "A" then RED else BLUE
	else
		panel.Status.Text = if (b.BestOf or 1) > 1 then string.format("LIVE · GAME %d OF %d", b.Game or 1, b.BestOf) else "LIVE"
		panel.Status.TextColor3 = WHITE
	end
end

----------------------------------------------------------------------
-- Billboards
----------------------------------------------------------------------

-- "Blizzard · Luck +0.25" (the boost Core applies through EventModifierService; display only).
function FightScreens.WeatherLine(def: any): string
	local boosts = {}
	if type(def.Modifiers) == "table" then
		for _, m in def.Modifiers do
			local s = if m.Mode == "Add" then { Add = m.Value, Multiply = 1 } else { Add = 0, Multiply = m.Value }
			local line = WorldState.FormatKind(m.Kind, s)
			if line then
				table.insert(boosts, line)
			end
		end
	end
	return string.upper(tostring(def.DisplayName)) .. " · " .. (if #boosts > 0 then table.concat(boosts, ", ") else "no boost")
end

----------------------------------------------------------------------

local attached: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function attach(part: Instance)
	-- With streaming on, a screen that streams out and back in is reported again: draw it once.
	if not part:IsA("BasePart") or attached[part] then
		return
	end
	attached[part] = true
	local ringId = part:GetAttribute("RingId")
	if type(ringId) == "number" then
		local list = {}
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			table.insert(list, ringPanel(surface(part, face, 25), ringId))
		end
		ringPanels[ringId] = list
	elseif part:GetAttribute("Billboard") then
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			table.insert(boards, LiveBoard.new(surface(part, face, 30), part, face, #boards // 2 + 1))
		end
	end
end

local started = false
function FightScreens.Init()
	if started then
		return
	end
	started = true
	folder = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	for _, part in CollectionService:GetTagged("FightScreen") do
		attach(part)
	end
	CollectionService:GetInstanceAddedSignal("FightScreen"):Connect(attach)

	local ok, BattleFeed = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat"):WaitForChild("BattleFeed")) :: any
	end)
	if not ok then
		warn("[FightScreens] no battle feed: " .. tostring(BattleFeed))
		return
	end
	BattleFeed.Start()
	RunService.RenderStepped:Connect(function(dt)
		for _, board in boards do
			board:Step(dt)
		end
	end)
	task.spawn(function()
		while true do
			local live = BattleFeed.GetLive()
			local byRing = {}
			for _, b in live do
				if b.RingId then
					-- A finished fight stays up briefly; a new one in the same ring replaces it.
					local old = byRing[b.RingId]
					if old == nil or (old.Winner ~= nil and b.Winner == nil) then
						byRing[b.RingId] = b
					end
				end
			end
			for ringId, panels in ringPanels do
				for _, panel in panels do
					drawPanel(panel, byRing[ringId])
				end
			end
			local weatherLine = FightScreens.WeatherLine(WorldState.Get().Weather.Def)
			for _, board in boards do
				board:Draw(live, weatherLine)
			end
			task.wait(REDRAW)
		end
	end)
end

return FightScreens
