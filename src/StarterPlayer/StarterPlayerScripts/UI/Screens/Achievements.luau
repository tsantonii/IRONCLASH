--!strict
--[[
	Achievements screen: the Achievement Book
	Owner: Person 3 (World, UI and Events), quests and rewards from Person 4 (Progression.AchievementService)

	An open book. The left page has the chapters, how far you are and the title you wear; the right page has the
	chapter's achievements with their rewards and a CLAIM button, or every title there is.
	Everything shown comes from the server.

	  Achievements.ReadyChanged   fires with the number of rewards waiting, after every load
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local Reveal = require(script.Parent.Parent.Reveal)
local Announcer = require(script.Parent.Parent.Announcer)
local CosmeticData = require(script.Parent.Parent.Lib.CosmeticData)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local Config = require(ReplicatedStorage.Config.Achievements) :: any
local Cosmetics = require(ReplicatedStorage.Config.Cosmetics) :: any
local Currencies = require(ReplicatedStorage.Config.Currencies)
local Titles = require(ReplicatedStorage.Config.Titles) :: any

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Achievement Book" }

local TITLES = "Titles"
local PAPER, PAPER_DARK = Color3.fromRGB(244, 233, 208), Color3.fromRGB(226, 209, 174)
local INK, FADED = Color3.fromRGB(62, 42, 28), Color3.fromRGB(138, 112, 84)
local LEATHER = Color3.fromRGB(96, 42, 30)
local COIN = { Scrap = { "⚙", P.NeonOrange }, Credits = { "◈", P.ElectricBlue }, Cores = { "◆", P.EnergyPurple } } :: { [string]: { any } }

-- Which achievement gives a title.
local SOURCE: { [string]: string } = {}
for _, a in Config.List do
	for _, r in a.Rewards do
		if r.Kind == "Unlock" then
			SOURCE[r.Id] = a.DisplayName
		end
	end
end

local leftPage: ScrollingFrame
local rightPage: ScrollingFrame
local chapter: string = Config.Chapters[1].Id
local state: any = nil
local overview: any = nil
local claiming = false
local changed = Instance.new("BindableEvent")
Screen.ReadyChanged = changed.Event

local render: () -> ()

-- Dark enough to read on paper.
local function titleColor(rarity: string?): Color3
	return if rarity then Theme.GetRarity(rarity).Color:Lerp(INK, 0.5) else INK
end

local function load()
	task.spawn(function()
		local reply = ProgressionClient.GetAchievements()
		if reply.ok then
			state = reply.Value
			changed:Fire(state.Ready)
		end
		if leftPage then
			render()
		end
	end)
	task.spawn(function()
		local reply = ProgressionClient.GetOverview()
		if reply.ok then
			overview = reply.Value.Progress
			if leftPage then
				render()
			end
		end
	end)
end

local function claim(a: any)
	if claiming then
		return
	end
	claiming = true
	local reply = ProgressionClient.ClaimAchievement(a.Id)
	claiming = false
	if not reply.ok then
		SoundKit.Play("Error")
		Announcer.Show({ Title = "Couldn't claim that", Subtitle = GameData.ErrorText(reply.err), Accent = P.WarningRed })
	else
		SoundKit.Play("Gift")
		for _, r in a.Rewards do
			if r.Kind == "Unlock" then
				Announcer.Show({ Title = "New title: " .. Titles[r.Id].DisplayName, Subtitle = "Wear it from the Titles page of the book", Accent = Config.Colors[a.Difficulty], Icon = "🏷️" })
			elseif r.Kind == "Cosmetic" then
				local c = Cosmetics.List[r.Id]
				Announcer.Show({ Title = "Unlocked: " .. c.DisplayName, Subtitle = "Use it from Craft, Cosmetics", Accent = Config.Colors[a.Difficulty], Icon = c.Icon })
				task.spawn(CosmeticData.Load)
			end
		end
		for _, g in reply.Value.Granted or {} do
			local item = g.Kind == "Part" and g.Component and GameData.ToItem(g.Component)
			if item then
				task.spawn(Reveal.Play, { DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag })
			end
		end
	end
	load()
end

local function clear(page: Instance)
	for _, c in page:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function pill(parent: Instance, order: number, text: string, color: Color3)
	local p = Ui.make("TextLabel", { BackgroundColor3 = color, BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 24), Font = Theme.Fonts.Heading, TextSize = 13, TextColor3 = P.White, Text = text, LayoutOrder = order, Parent = parent })
	Ui.corner(p, 12)
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), Parent = p })
end

local function rewards(parent: Instance, a: any)
	local row = Ui.make("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 3, Parent = parent })
	Ui.list(row, Enum.FillDirection.Horizontal, 6, nil, Enum.VerticalAlignment.Center).Wraps = true
	for i, r in a.Rewards do
		if r.Kind == "Currency" then
			local coin = COIN[r.Currency]
			pill(row, i, coin[1] .. " " .. Ui.formatNumber(r.Amount) .. " " .. Currencies.Info[r.Currency].DisplayName, coin[2]:Lerp(INK, 0.35))
		elseif r.Kind == "Part" then
			PartIcon.part({ Size = UDim2.fromOffset(38, 38), LayoutOrder = i, Parent = row }, { DefinitionId = r.Choices[1], Rarity = r.Rarity, Seed = 1 })
			pill(row, i, r.Rarity .. " part", Theme.GetRarity(r.Rarity).Color:Lerp(INK, 0.4))
		elseif r.Kind == "Unlock" then
			pill(row, i, "🏷️ “" .. Titles[r.Id].DisplayName .. "”", titleColor(Titles[r.Id].Rarity))
		elseif r.Kind == "Cosmetic" then
			pill(row, i, Cosmetics.List[r.Id].Icon .. " " .. Cosmetics.List[r.Id].DisplayName, LEATHER)
		end
	end
end

local function entry(a: any, order: number)
	local color = Config.Colors[a.Difficulty]
	local ready = a.Have >= a.Goal and not a.Claimed
	local card = Ui.make("Frame", { BackgroundColor3 = if ready then Color3.fromRGB(255, 243, 196) else PAPER_DARK, BackgroundTransparency = if a.Claimed then 0.55 else 0.1, BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = order, Parent = rightPage })
	Ui.corner(card, 8)
	Ui.stroke(card, if ready then P.Gold else color, if ready then 2.5 else 1.2, if ready then 0 else 0.55)
	Ui.padding(card, 11)
	Ui.list(card, Enum.FillDirection.Vertical, 5)
	local head = Ui.make("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 1, Parent = card })
	Ui.label({ Text = if a.Hidden then "? ? ?" else a.DisplayName, Font = Theme.Fonts.Display, TextSize = 18, TextColor3 = INK, Size = UDim2.new(1, -100, 0, 0), Parent = head })
	Ui.label({ Text = string.upper(a.Difficulty), Font = Theme.Fonts.Display, TextSize = 12, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 3), Size = UDim2.fromOffset(96, 0), Parent = head })
	Ui.label({ Text = a.Description, TextSize = Theme.TextSize.Small + 1, TextColor3 = FADED:Lerp(INK, 0.4), LayoutOrder = 2, Parent = card })
	rewards(card, a)
	if a.Claimed then
		Ui.label({ Text = "Done and claimed ✓", Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextColor3 = Color3.fromRGB(60, 130, 70), LayoutOrder = 4, Parent = card })
	elseif ready then
		local b = Ui.button({ Text = "CLAIM", Font = Theme.Fonts.Display, TextSize = 17, Sound = "", Size = UDim2.new(1, 0, 0, 38), LayoutOrder = 4, Parent = card }, "Accent")
		b.Activated:Connect(function()
			claim(a)
		end)
	else
		local bar = Ui.make("Frame", { BackgroundColor3 = FADED, BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 4, Parent = card })
		Ui.corner(bar, 8)
		local fill = Ui.make("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromScale(a.Have / a.Goal, 1), Visible = a.Have > 0, Parent = bar })
		Ui.corner(fill, 8)
		Ui.make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Theme.Fonts.Display, TextSize = 11, TextColor3 = INK, Text = if a.Hidden then "?" else Ui.formatNumber(a.Have) .. " / " .. Ui.formatNumber(a.Goal), Parent = bar })
	end
end

local function wear(id: string?)
	local reply = ProgressionClient.EquipTitle(id)
	if reply.ok and overview then
		overview.Title = id
		render()
	elseif not reply.ok then
		SoundKit.Play("Error")
	end
end

local function titlesPage()
	if overview == nil then
		Ui.label({ Text = "Looking for your name tags...", TextColor3 = FADED, Parent = rightPage })
		return
	end
	local ids = {}
	for id, u in overview.Unlocks do
		if u.Kind == "Title" then
			table.insert(ids, id)
		end
	end
	local function rank(id: string): number
		local u = overview.Unlocks[id]
		return (if u.Owned then 0 else 1000) - (if u.Rarity then Theme.GetRarity(u.Rarity).Order else 0)
	end
	table.sort(ids, function(a, b)
		local ra, rb = rank(a), rank(b)
		return if ra ~= rb then ra < rb else a < b
	end)
	for i, id in ids do
		local u = overview.Unlocks[id]
		local worn = overview.Title == id
		local row = Ui.make("Frame", { BackgroundColor3 = PAPER_DARK, BackgroundTransparency = if u.Owned then 0.1 else 0.6, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = i, Parent = rightPage })
		Ui.corner(row, 8)
		Ui.label({ Text = u.DisplayName, Font = Theme.Fonts.Display, TextSize = 17, TextColor3 = titleColor(u.Rarity), TextTransparency = if u.Owned then 0 else 0.15, Position = UDim2.fromOffset(12, 5), Size = UDim2.new(1, -140, 0, 0), Parent = row })
		Ui.label({ Text = (u.Rarity or "Common") .. (if SOURCE[id] then " · “" .. SOURCE[id] .. "”" else ""), TextSize = 12, TextColor3 = FADED, Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -140, 0, 0), Parent = row })
		if u.Owned then
			local b = Ui.button({ Text = if worn then "TAKE OFF" else "WEAR", Font = Theme.Fonts.Display, TextSize = 14, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(110, 32), Parent = row }, if worn then "Ghost" else "Primary")
			b.Activated:Connect(function()
				wear(if worn then nil else id)
			end)
		else
			Ui.label({ Text = "🔒", TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(110, 0), Parent = row })
		end
	end
end

render = function()
	clear(leftPage)
	local at = rightPage.CanvasPosition
	clear(rightPage)

	local worn = overview and overview.Title and overview.Unlocks[overview.Title]
	local function centred(order: number, text: string, font: Enum.Font, size: number, color: Color3)
		Ui.label({ Text = text, Font = font, TextSize = size, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = order, Parent = leftPage })
	end
	centred(1, "THE BOOK OF", Theme.Fonts.Heading, 14, FADED)
	centred(2, (Players.LocalPlayer :: Player).DisplayName, Theme.Fonts.Display, 24, INK)
	centred(3, if worn then worn.DisplayName else "(no title yet)", Theme.Fonts.Heading, 16, titleColor(worn and worn.Rarity))
	Ui.make("Frame", { BackgroundColor3 = FADED, BackgroundTransparency = 0.5, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 2), LayoutOrder = 4, Parent = leftPage })

	local function tab(order: number, id: string, icon: string, text: string, sub: string, ready: number)
		local on = chapter == id
		local b = Ui.make("TextButton", { AutoButtonColor = false, Text = "", BackgroundColor3 = if on then LEATHER else PAPER_DARK, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 54), LayoutOrder = order, Parent = leftPage })
		Ui.corner(b, 8)
		Ui.label({ Text = icon, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(6, 13), Size = UDim2.fromOffset(40, 0), Parent = b })
		Ui.label({ Text = text, Font = Theme.Fonts.Display, TextSize = 16, TextColor3 = if on then PAPER else INK, Position = UDim2.fromOffset(54, 9), Size = UDim2.new(1, -92, 0, 0), Parent = b })
		Ui.label({ Text = sub, TextSize = 13, TextColor3 = if on then PAPER_DARK else FADED, Position = UDim2.fromOffset(54, 30), Size = UDim2.new(1, -92, 0, 0), Parent = b })
		if ready > 0 then
			local dot = Ui.make("TextLabel", { BackgroundColor3 = P.WarningRed, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(26, 26), Font = Theme.Fonts.Display, TextSize = 14, TextColor3 = P.White, Text = tostring(ready), Parent = b })
			Ui.corner(dot, 13)
		end
		Ui.sounds(b, "Open")
		b.Activated:Connect(function()
			chapter = id
			rightPage.CanvasPosition = Vector2.zero
			render()
		end)
	end

	local all, claimedAll = 0, 0
	for i, c in Config.Chapters do
		local total, claimed, ready = 0, 0, 0
		for _, a in if state then state.Achievements else {} do
			if a.Chapter == c.Id then
				total += 1
				claimed += if a.Claimed then 1 else 0
				ready += if a.Have >= a.Goal and not a.Claimed then 1 else 0
			end
		end
		all += total
		claimedAll += claimed
		tab(10 + i, c.Id, c.Icon, c.DisplayName, string.format("%d of %d done", claimed, total), ready)
	end
	local ownedTitles, titles = 0, 0
	for _, u in if overview then overview.Unlocks else {} do
		if u.Kind == "Title" then
			titles += 1
			ownedTitles += if u.Owned then 1 else 0
		end
	end
	tab(20, TITLES, "🏷️", "Titles", string.format("%d of %d yours", ownedTitles, titles), 0)
	centred(30, if state then string.format("%d of %d achievements claimed", claimedAll, all) else "Opening the book...", Theme.Fonts.Heading, 14, FADED)

	if chapter == TITLES then
		titlesPage()
	elseif state then
		-- Rewards waiting first, finished ones last.
		for i, a in state.Achievements do
			if a.Chapter == chapter then
				entry(a, i + (if a.Claimed then 1000 elseif a.Have >= a.Goal then -1000 else 0))
			end
		end
	end
	rightPage.CanvasPosition = at
end

function Screen.Build(container: Frame)
	local cover = Ui.make("Frame", { BackgroundColor3 = LEATHER, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = container })
	Ui.corner(cover, 12)
	Ui.stroke(cover, Color3.fromRGB(196, 150, 70), 2)
	-- Two sheets of paper, darker towards the spine.
	local spine = PAPER:Lerp(FADED, 0.45)
	local function sheet(position: UDim2, size: UDim2, colors: { ColorSequenceKeypoint }): Frame
		local page = Ui.make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = position, Size = size, Parent = cover })
		Ui.corner(page, 6)
		Ui.make("UIGradient", { Color = ColorSequence.new(colors), Parent = page })
		return page
	end
	local key = ColorSequenceKeypoint.new
	local first = sheet(UDim2.fromOffset(10, 10), UDim2.new(0.36, -10, 1, -20), { key(0, PAPER), key(0.9, PAPER), key(1, spine) })
	local second = sheet(UDim2.new(0.36, 0, 0, 10), UDim2.new(0.64, -10, 1, -20), { key(0, spine), key(0.06, PAPER), key(1, PAPER) })
	leftPage = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(16, 14), Size = UDim2.new(1, -36, 1, -28), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = first })
	Ui.list(leftPage, Enum.FillDirection.Vertical, 8)
	rightPage = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(30, 14), Size = UDim2.new(1, -42, 1, -28), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, ScrollBarImageColor3 = FADED, Parent = second })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingTop = UDim.new(0, 2), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 4), Parent = rightPage })
	Ui.list(rightPage, Enum.FillDirection.Vertical, 8)
	render()
	load()
end

function Screen.Refresh()
	load()
end

return Screen
