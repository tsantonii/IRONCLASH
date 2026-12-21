--!strict
--[[
	FightScreens
	Owner: Person 3 (World, UI and Events)

	Draws the fights happening in this server on the world's TVs:
	  - each ring's hanging scoreboard (parts tagged "FightScreen" with a RingId): the two robots,
	    their owners and health, and the winner, or "OPEN" when the ring is free;
	  - the two big billboards (FightScreen with Billboard = true): every live fight, and the
	    weather with its boost.
	Data comes from Person 2's BattleFeed (one message per battle start and end; health is replayed
	locally), so redrawing costs no network traffic. Display only.

	The SurfaceGuis live in PlayerGui with Adornee set to the screen parts, so they are local to this
	player and never fight with the server's copy of the world.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local WorldState = require(UI:WaitForChild("Lib"):WaitForChild("WorldState"))

local FightScreens = {}

local RED = Color3.fromRGB(235, 60, 70)
local BLUE = Color3.fromRGB(50, 160, 255)
local GOLD = Color3.fromRGB(255, 200, 40)
local DARK = Color3.fromRGB(16, 18, 22)
local DIM = Color3.fromRGB(130, 140, 155)
local WHITE = Color3.fromRGB(240, 244, 250)

type Panel = { Root: Frame, Title: TextLabel, NameA: TextLabel, NameB: TextLabel, OwnerA: TextLabel, OwnerB: TextLabel, BarA: Frame, BarB: Frame, Status: TextLabel, Versus: TextLabel }
type BoardRow = { Frame: Frame, Ring: TextLabel, NameA: TextLabel, NameB: TextLabel, BarA: Frame, BarB: Frame }
type Board = { Rows: { BoardRow }, Empty: TextLabel, Weather: TextLabel }

local ringPanels: { [number]: { Panel } } = {}
local boards: { Board } = {}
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
-- Ring scoreboards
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

local function drawPanel(panel: Panel, b: any?)
	local live = b ~= nil
	panel.NameA.Visible = live
	panel.NameB.Visible = live
	panel.OwnerA.Visible = live
	panel.OwnerB.Visible = live
	panel.Versus.Visible = live
	panel.BarA.Parent.Visible = live
	panel.BarB.Parent.Visible = live
	if not b then
		panel.Status.Text = "OPEN · WALK UP TO WATCH"
		panel.Status.TextColor3 = DIM
		return
	end
	panel.NameA.Text = string.upper(tostring(b.A.Name or "?"))
	panel.NameB.Text = string.upper(tostring(b.B.Name or "?"))
	panel.OwnerA.Text = if b.A.Owner then "@" .. tostring(b.A.Owner) else ""
	panel.OwnerB.Text = if b.B.Owner then "@" .. tostring(b.B.Owner) else (if b.Mode == "Pve" then "CAMPAIGN" else "")
	panel.BarA.Size = UDim2.fromScale(math.clamp(b.A.Health / b.A.MaxHealth, 0, 1), 1)
	panel.BarB.Size = UDim2.fromScale(math.clamp(b.B.Health / b.B.MaxHealth, 0, 1), 1)
	if b.Winner == "Draw" then
		panel.Status.Text = "DRAW!"
		panel.Status.TextColor3 = GOLD
	elseif b.Winner then
		local w = b[b.Winner]
		panel.Status.Text = string.upper(tostring(w.Name)) .. " WINS!"
		panel.Status.TextColor3 = if b.Winner == "A" then RED else BLUE
	else
		panel.Status.Text = if (b.BestOf or 1) > 1 then string.format("LIVE · GAME %d OF %d", b.Game or 1, b.BestOf) else "LIVE"
		panel.Status.TextColor3 = WHITE
	end
end

----------------------------------------------------------------------
-- Billboards
----------------------------------------------------------------------

local MAX_ROWS = 4

local function billboard(gui: SurfaceGui): Board
	local root = make("Frame", { BackgroundColor3 = DARK, Size = UDim2.fromScale(1, 1), Parent = gui })
	text(root, { Text = "LIVE FIGHTS", TextColor3 = GOLD, Position = UDim2.fromScale(0.04, 0.03), Size = UDim2.fromScale(0.92, 0.14) })
	local rows = {}
	for i = 1, MAX_ROWS do
		local y = 0.2 + (i - 1) * 0.16
		local row = make("Frame", { BackgroundColor3 = Color3.fromRGB(26, 29, 36), BorderSizePixel = 0, Position = UDim2.fromScale(0.03, y), Size = UDim2.fromScale(0.94, 0.14), Parent = root })
		make("UICorner", { CornerRadius = UDim.new(0.2, 0), Parent = row })
		local ring = text(row, { Text = "", TextColor3 = GOLD, Position = UDim2.fromScale(0.01, 0.1), Size = UDim2.fromScale(0.12, 0.8) })
		local nameA = text(row, { Text = "", TextColor3 = RED, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.15, 0.05), Size = UDim2.fromScale(0.33, 0.5) })
		local nameB = text(row, { Text = "", TextColor3 = BLUE, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.52, 0.05), Size = UDim2.fromScale(0.45, 0.5) })
		local barA = bar(row, UDim2.fromScale(0.15, 0.65), UDim2.fromScale(0.36, 0.2), RED, false)
		local barB = bar(row, UDim2.fromScale(0.6, 0.65), UDim2.fromScale(0.37, 0.2), BLUE, true)
		table.insert(rows, { Frame = row, Ring = ring, NameA = nameA, NameB = nameB, BarA = barA, BarB = barB })
	end
	local empty = text(root, { Text = "NO FIGHTS RIGHT NOW · START ONE AT THE FIGHTS STATION", Font = Enum.Font.GothamBold, TextColor3 = DIM, Position = UDim2.fromScale(0.06, 0.38), Size = UDim2.fromScale(0.88, 0.14) })
	local weather = text(root, { Text = "", Font = Enum.Font.GothamBold, TextColor3 = WHITE, Position = UDim2.fromScale(0.04, 0.86), Size = UDim2.fromScale(0.92, 0.1) })
	return { Rows = rows, Empty = empty, Weather = weather }
end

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

local function drawBoard(board: Board, live: { any }, weatherLine: string)
	for i, row in board.Rows do
		local b = live[i]
		row.Frame.Visible = b ~= nil
		if b then
			row.Ring.Text = if b.RingId then "R" .. b.RingId else "—"
			row.NameA.Text = string.upper(tostring(b.A.Name or "?"))
			row.NameB.Text = if b.Winner and b.Winner ~= "Draw" then string.upper(tostring(b[b.Winner].Name)) .. " WINS" elseif b.Winner == "Draw" then "DRAW" else string.upper(tostring(b.B.Name or "?"))
			row.BarA.Size = UDim2.fromScale(math.clamp(b.A.Health / b.A.MaxHealth, 0, 1), 1)
			row.BarB.Size = UDim2.fromScale(math.clamp(b.B.Health / b.B.MaxHealth, 0, 1), 1)
		end
	end
	board.Empty.Visible = #live == 0
	board.Weather.Text = "WEATHER: " .. weatherLine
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
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
			table.insert(list, ringPanel(surface(part, face, 25), ringId))
		end
		ringPanels[ringId] = list
	elseif part:GetAttribute("Billboard") then
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			table.insert(boards, billboard(surface(part, face, 25)))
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
				drawBoard(board, live, weatherLine)
			end
			task.wait(0.25)
		end
	end)
end

return FightScreens
