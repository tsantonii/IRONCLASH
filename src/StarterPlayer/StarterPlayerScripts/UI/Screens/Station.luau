--!strict
--[[
	Station screen: your welding station's level, the next upgrade and the whole ladder
	Owner: Person 3 (World, UI and Events)

	Levels, prices and build times are Config.Weld's; the server checks and charges every upgrade.
	A build keeps going while the player is away, so the countdown comes from the server's end time.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Weld = require(ReplicatedStorage.Config.Weld)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Welding Station" }

local card: Frame
local ladder: ScrollingFrame
local barFill: Frame?
local barText: TextLabel?
local message = ""
local shownLevel = 0

function Screen.BonusText(level: number): string
	local bonus = Weld.Levels[level].Bonus
	return if bonus > 0 then string.format("+%d%% Scrap per weld", math.floor(bonus * 100 + 0.5)) else "Standard Scrap per weld"
end

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function left(station: any): number
	return math.max(0, (station.UpgradeEndsAt or 0) - Ui.serverNow())
end

local function tick()
	local station = GameData.GetStation()
	local fill, text = barFill, barText
	local nextLevel = Weld.Levels[station.Level + 1]
	if fill and text and station.Building and nextLevel then
		local seconds = left(station)
		fill.Size = UDim2.fromScale(math.clamp(1 - seconds / nextLevel.Seconds :: number, 0.001, 1), 1)
		text.Text = "Building " .. nextLevel.Name .. " · " .. Ui.formatDuration(seconds)
	end
end

local render: () -> ()

local function renderCard(station: any)
	clear(card)
	barFill, barText = nil, nil
	local now = Weld.Levels[station.Level]
	Ui.label({ Text = "LEVEL " .. station.Level .. " OF " .. Weld.MaxLevel, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 1, Parent = card })
	Ui.label({ Text = now.Name, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Title, TextColor3 = P.NeonOrange, LayoutOrder = 2, Parent = card })
	Ui.label({ Text = Screen.BonusText(station.Level), Font = Theme.Fonts.Heading, LayoutOrder = 3, Parent = card })
	Ui.label({ Text = "Stand at your station to weld. It makes Scrap slowly by itself; press WELD to go faster.", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 4, Parent = card })

	local nextLevel = Weld.Levels[station.Level + 1]
	if not nextLevel then
		Ui.label({ Text = "Your station is fully upgraded!", Font = Theme.Fonts.Heading, TextColor3 = P.Gold, LayoutOrder = 5, Parent = card })
		return
	end
	local box = Ui.panel({ BackgroundColor3 = P.Steel800, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 5, Parent = card })
	Ui.padding(box, 12)
	Ui.list(box, Enum.FillDirection.Vertical, 8)
	Ui.label({ Text = "Next: " .. nextLevel.Name, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Heading, LayoutOrder = 1, Parent = box })
	Ui.label({ Text = Screen.BonusText(station.Level + 1) .. "  ·  takes " .. Ui.formatDuration(nextLevel.Seconds :: number) .. " to build", TextSize = Theme.TextSize.Small, LayoutOrder = 2, Parent = box })
	if station.Building then
		local track = Ui.make("Frame", { BackgroundColor3 = P.Steel900, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 3, Parent = box })
		Ui.corner(track, 8)
		local fill = Ui.make("Frame", { BackgroundColor3 = P.NeonOrange, BorderSizePixel = 0, Size = UDim2.fromScale(0.001, 1), Parent = track })
		Ui.corner(fill, 8)
		local text = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, Size = UDim2.fromScale(1, 1), AutomaticSize = Enum.AutomaticSize.None, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 3, Parent = track })
		barFill, barText = fill, text
		Ui.label({ Text = "It keeps building while you play or are away.", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 4, Parent = box })
		tick()
	else
		local cost = nextLevel.Cost :: number
		local have = GameData.GetCurrencies()[Weld.Currency] or 0
		local btn = Ui.button({ Text = "Upgrade · " .. Ui.formatNumber(cost) .. " ⚙", Font = Theme.Fonts.Display, TextSize = 20, Size = UDim2.new(1, 0, 0, 52), Sound = "", LayoutOrder = 3, Parent = box }, if have >= cost then "Accent" else "Ghost")
		local line = Ui.label({ Text = if message ~= "" then message elseif have < cost then "You need " .. Ui.formatNumber(cost - have) .. " more Scrap" else "", TextSize = Theme.TextSize.Small, TextColor3 = P.NeonOrange, LayoutOrder = 4, Parent = box })
		local busy = false
		btn.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local ok, err = GameData.RequestUpgradeStation(station.Level)
			busy = false
			if ok then
				message = ""
				SoundKit.Play("BuildStart")
				render()
			else
				SoundKit.Play("Error")
				line.Text = GameData.ErrorText(err, Weld.Currency)
			end
		end)
	end
end

local function renderLadder(station: any)
	clear(ladder)
	for i, def in Weld.Levels do
		local done, current = i < station.Level, i == station.Level
		local row = Ui.panel({ BackgroundColor3 = if current then P.Steel700 else P.Steel900, Size = UDim2.new(1, -8, 0, 46), LayoutOrder = i, Parent = ladder })
		local color = if current then P.NeonOrange elseif done then P.SuccessGreen else P.Steel400
		Ui.label({ Text = if done then "✓" else tostring(i), Font = Theme.Fonts.Display, TextColor3 = color, Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(30, 0), Parent = row })
		Ui.label({ Text = def.Name, Font = Theme.Fonts.Heading, TextColor3 = if current or done then P.White else P.Steel400, Position = UDim2.fromOffset(46, 4), Size = UDim2.new(0.55, -46, 0, 0), Parent = row })
		Ui.label({ Text = Screen.BonusText(i), TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Steel400, Position = UDim2.fromOffset(46, 24), Size = UDim2.new(0.6, -46, 0, 0), Parent = row })
		local price = Ui.label({ Text = if def.Cost then Ui.formatNumber(def.Cost) .. " ⚙\n" .. Ui.formatDuration(def.Seconds :: number) else "Start", TextSize = Theme.TextSize.Small - 1, TextColor3 = color, Position = UDim2.new(0.6, 0, 0, 5), Size = UDim2.new(0.4, -12, 0, 0), Parent = row })
		price.TextXAlignment = Enum.TextXAlignment.Right
	end
end

render = function()
	local station = GameData.GetStation()
	renderCard(station)
	if station.Level ~= shownLevel then
		shownLevel = station.Level
		renderLadder(station)
	end
end

function Screen.Build(container: Frame)
	local holder = Ui.panel({ Size = UDim2.new(0.48, -8, 1, 0), BackgroundColor3 = P.Steel900, Parent = container })
	Ui.padding(holder, 18)
	Ui.list(holder, Enum.FillDirection.Vertical, 10)
	card = holder
	ladder = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.new(0.48, 8, 0, 0),
		Size = UDim2.new(0.52, -8, 1, 0),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = P.Steel600,
		Parent = container,
	})
	Ui.list(ladder, Enum.FillDirection.Vertical, 6)
	render()
	task.spawn(function()
		while container.Parent do
			task.wait(0.5)
			if container.Visible then
				local station = GameData.GetStation()
				if station.Level ~= shownLevel or station.Building ~= (barFill ~= nil) then
					render() -- a build finished
				else
					tick()
				end
			end
		end
	end)
end

function Screen.Refresh()
	message = ""
	render()
end

return Screen