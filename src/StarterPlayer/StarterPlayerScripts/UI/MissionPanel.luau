--!strict
--[[
	MissionPanel
	Owner: Person 3 (World, UI and Events), missions from Person 4 (Progression.MissionService)

	Daily, weekly and event missions on the left of the screen. Each group is a header that drops down its
	missions with progress, reward and a CLAIM button; one group is open at a time. Everything shown comes from
	the server, asked for while a group is open and whenever the server says a reward is waiting.

	  MissionPanel.Init(gui, position)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Lib.Ui)
local GameData = require(script.Parent.Lib.GameData)
local PartIcon = require(script.Parent.Components.PartIcon)
local Reveal = require(script.Parent.Reveal)
local Announcer = require(script.Parent.Announcer)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local Currencies = require(ReplicatedStorage.Config.Currencies)

local Theme = Ui.Theme
local P = Ui.P

local MissionPanel = {}

local WIDTH = 252
local REFRESH = 5
local GROUP_COLORS = { Daily = P.ElectricBlue, Weekly = P.EnergyPurple, Event = P.Gold }
local DIFFICULTY_COLORS = { Easy = P.SuccessGreen, Medium = P.NeonOrange, Hard = P.WarningRed }

local screen: ScreenGui
local column: Frame
local open: string? = nil
local state: any = nil
local loading, again, claiming = false, false, false
local timers: { { Label: TextLabel, EndsAt: number } } = {}
local load: () -> ()

local function rewardText(rewards: { any }): string
	local words = {}
	for _, r in rewards do
		if r.Kind == "Currency" then
			table.insert(words, "+" .. Ui.formatNumber(r.Amount) .. " " .. Currencies.Info[r.Currency].DisplayName)
		elseif r.Kind == "Part" then
			table.insert(words, string.format("Exclusive %s%s part", if r.Variant then r.Variant .. " " else "", r.Rarity))
		end
	end
	return table.concat(words, ", ")
end

local function claim(groupId: string, missionId: string)
	if claiming then
		return
	end
	claiming = true
	local reply = ProgressionClient.ClaimMission(groupId, missionId)
	claiming = false
	if not reply.ok then
		SoundKit.Play("Error")
		Announcer.Show({ Title = "Couldn't claim that", Subtitle = GameData.ErrorText(reply.err), Accent = P.WarningRed })
	else
		SoundKit.Play("Click")
		for _, g in reply.Value.Granted or {} do
			local item = g.Kind == "Part" and g.Component and GameData.ToItem(g.Component)
			if item then
				task.spawn(Reveal.Play, { DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag })
			end
		end
	end
	load()
end

local function missionRow(parent: Instance, group: any, mission: any, order: number)
	local done = mission.Have >= mission.Goal
	local row = Ui.make("Frame", { BackgroundColor3 = P.Steel800, BackgroundTransparency = if mission.Claimed then 0.45 else 0, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = parent })
	Ui.corner(row, 7)
	Ui.padding(row, 8)
	Ui.list(row, Enum.FillDirection.Vertical, 4)
	local color = DIFFICULTY_COLORS[mission.Difficulty] or P.Steel400
	Ui.label({ Text = string.upper(mission.Difficulty), Font = Theme.Fonts.Display, TextSize = 11, TextColor3 = color, LayoutOrder = 1, Parent = row })
	Ui.label({ Text = mission.DisplayName, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, LayoutOrder = 2, Parent = row })
	local prize = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Parent = row })
	local inset = 0
	for _, r in mission.Rewards do
		if r.Kind == "Part" then
			PartIcon.part({ Size = UDim2.fromOffset(40, 40), Parent = prize }, { DefinitionId = r.Choices[1], Rarity = r.Rarity, Variant = r.Variant, Seed = 1 })
			inset = 48
			break
		end
	end
	Ui.label({ Text = rewardText(mission.Rewards), TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Gold, Position = UDim2.fromOffset(inset, 0), Size = UDim2.new(1, -inset, 0, 0), Parent = prize })
	if mission.Claimed then
		Ui.label({ Text = "Claimed ✓", Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small - 1, TextColor3 = P.SuccessGreen, LayoutOrder = 4, Parent = row })
	elseif done then
		local b = Ui.button({ Text = "CLAIM", Font = Theme.Fonts.Display, TextSize = 15, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 4, Sound = "", Parent = row }, "Accent")
		b.Activated:Connect(function()
			claim(group.Id, mission.Id)
		end)
	else
		local bar = Ui.make("Frame", { BackgroundColor3 = P.Steel600, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 4, Parent = row })
		Ui.corner(bar, 8)
		local fill = Ui.make("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromScale(mission.Have / mission.Goal, 1), Parent = bar })
		Ui.corner(fill, 8)
		Ui.make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Theme.Fonts.Display, TextSize = 11, TextColor3 = P.White, Text = Ui.formatNumber(mission.Have) .. " / " .. Ui.formatNumber(mission.Goal), Parent = bar })
	end
end

local function draw()
	column:ClearAllChildren()
	table.clear(timers)
	Ui.list(column, Enum.FillDirection.Vertical, 6)
	if state == nil then
		return
	end
	for i, group in state.Groups do
		local color = GROUP_COLORS[group.Id] or P.ElectricBlue
		local ready, claimed = 0, 0
		for _, m in group.Missions do
			if m.Claimed then
				claimed += 1
			elseif m.Have >= m.Goal then
				ready += 1
			end
		end
		local expanded = open == group.Id
		local head = Ui.button({ Name = group.Id, Text = "", Size = UDim2.fromOffset(if expanded then WIDTH else 190, 34), LayoutOrder = i * 2, Parent = column }, "Ghost")
		local stroke = head:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Color = color
		local title = if group.Id == "Event" then "Event missions" else group.DisplayName
		Ui.label({ Text = (if expanded then "–  " else "+  ") .. title, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small + 1, TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.3), Position = UDim2.fromOffset(10, 9), Size = UDim2.new(1, -56, 0, 0), Parent = head })
		local badge = Ui.make("TextLabel", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(34, 20), BorderSizePixel = 0,
			BackgroundColor3 = if ready > 0 then P.NeonOrange else P.Steel600, TextColor3 = P.White, Font = Theme.Fonts.Display, TextSize = 12,
			Text = if ready > 0 then "!" .. ready else claimed .. "/" .. #group.Missions, Parent = head,
		})
		Ui.corner(badge, 10)
		head.Activated:Connect(function()
			open = if expanded then nil else group.Id
			draw()
			if open then
				load()
			end
		end)
		if expanded then
			-- As tall as its missions, but never past the bottom of the screen.
			local box = Ui.make("ScrollingFrame", { BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.1, BorderSizePixel = 0, Size = UDim2.fromOffset(WIDTH, 0), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, LayoutOrder = i * 2 + 1, Parent = column })
			Ui.corner(box, 8)
			Ui.padding(box, 8)
			local layout = Ui.list(box, Enum.FillDirection.Vertical, 6)
			local timer = Ui.label({ Text = "", TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Steel400, LayoutOrder = 0, Parent = box })
			table.insert(timers, { Label = timer, EndsAt = group.EndsAt })
			for n, mission in group.Missions do
				missionRow(box, group, mission, n)
			end
			local function fit()
				local uiScale = screen:FindFirstChildOfClass("UIScale")
				local scale = if uiScale then uiScale.Scale else 1
				local room = (screen.AbsoluteSize.Y - column.AbsolutePosition.Y) / scale - 3 * 40 - 30 - (if Ui.isTouch() then 0 else 206) -- the Hud's three left bars sit below on desktop
				box.Size = UDim2.fromOffset(WIDTH, math.clamp(layout.AbsoluteContentSize.Y / scale + 16, 60, math.max(120, room)))
			end
			layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
			fit()
		end
	end
end

local function tick()
	local now = Ui.serverNow()
	for _, t in timers do
		t.Label.Text = "Ends in " .. Ui.formatDuration(math.max(0, t.EndsAt - now))
	end
end

-- Asks the server; a call while one is running asks once more after it.
load = function()
	if loading then
		again = true
		return
	end
	loading = true
	repeat
		again = false
		local reply = ProgressionClient.GetMissions()
		if reply.ok then
			state = reply.Value
			draw()
			tick()
		end
	until not again
	loading = false
end

function MissionPanel.Init(gui: ScreenGui, position: UDim2)
	screen = gui
	column = Ui.make("Frame", { Name = "Missions", BackgroundTransparency = 1, Position = position, Size = UDim2.fromOffset(WIDTH, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = gui })
	ProgressionClient.OnNotice(function(notice)
		if notice.Type == "Missions" then
			if notice.Ready > 0 then
				Announcer.Show({ Title = "Mission complete!", Subtitle = "Claim your reward in the missions on the left", Accent = P.Gold, Icon = "★" })
			end
			load()
		end
	end)
	task.spawn(function()
		local since = math.huge
		while true do
			since += 1
			if (state == nil or open ~= nil) and gui.Enabled and since >= REFRESH and GameData.IsReady() then
				since = 0
				load()
			end
			tick()
			-- A new day or week: get the new missions.
			for _, group in state and state.Groups or {} do
				if group.EndsAt <= Ui.serverNow() - 1 and since >= REFRESH then
					since = 0
					load()
					break
				end
			end
			task.wait(1)
		end
	end)
end

return MissionPanel
