--!strict
--[[
	Events screen
	Owner: Person 3 (World, UI and Events)

	Current weather, active global events and the seasonal event, each with
	its effect description and countdown; the FINAL effective boosts with
	where each one comes from; and recent event history.
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local WorldState = require(script.Parent.Parent.Lib.WorldState)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Events" }

local scroll: ScrollingFrame
local timers: { { label: TextLabel, endsAt: number } } = {}

local LABELS = {
	Luck = "Luck",
	ScrapMultiplier = "Scrap",
	CritChanceBonus = "Crit chance",
	RarityWeight = "rarity chance",
	VariantWeight = "variant chance",
	CombatThemeBoost = "abilities",
}

local function section(title: string, order: number)
	Ui.label({ Text = title, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, TextColor3 = P.Steel400, LayoutOrder = order, Parent = scroll })
end

local function eventCard(title: string, description: string, accent: Color3, endsAt: number?, order: number, extra: string?)
	local card = Ui.panel({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = P.Steel900, LayoutOrder = order, Parent = scroll })
	local stroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color = accent
	stroke.Transparency = 0
	Ui.padding(card, 12)
	Ui.list(card, Enum.FillDirection.Vertical, 4)
	Ui.label({ Text = title, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, TextColor3 = accent, LayoutOrder = 1, Parent = card })
	Ui.label({ Text = description, LayoutOrder = 2, Parent = card })
	if extra then
		Ui.label({ Text = extra, TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 3, Parent = card })
	end
	if endsAt then
		local t = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextColor3 = P.White, LayoutOrder = 4, Parent = card })
		table.insert(timers, { label = t, endsAt = endsAt })
	end
end

local function describeBoosts(mods: any): { string }
	local lines = {}
	local final = mods.Final or {}
	local breakdown = mods.Breakdown or {}
	local function sources(path: string): string
		local parts = {}
		for _, s in breakdown[path] or {} do
			table.insert(parts, string.format("%s x%g", s.Id, s.Value))
		end
		return if #parts > 1 then "  (" .. table.concat(parts, " · ") .. ")" else ""
	end
	for _, key in { "Luck", "ScrapMultiplier" } do
		local v = final[key]
		if type(v) == "number" and v ~= 1 then
			table.insert(lines, string.format("%s x%g%s", LABELS[key], v, sources(key)))
		end
	end
	if type(final.CritChanceBonus) == "number" and final.CritChanceBonus > 0 then
		table.insert(lines, string.format("+%d%% crit chance", math.floor(final.CritChanceBonus * 100 + 0.5)))
	end
	for _, key in { "RarityWeight", "VariantWeight", "CombatThemeBoost" } do
		for sub, v in final[key] or {} do
			table.insert(lines, string.format("%s %s x%g%s", sub, LABELS[key], v, sources(key .. "." .. sub)))
		end
	end
	return lines
end

local function render(snapshot: WorldState.Snapshot)
	for _, c in scroll:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	table.clear(timers)

	section("ACTIVE BOOSTS", 1)
	local boosts = describeBoosts(snapshot.Modifiers)
	Ui.label({
		Text = if #boosts > 0 then table.concat(boosts, "\n") else "No boosts right now.",
		Font = Theme.Fonts.Heading,
		TextColor3 = if #boosts > 0 then P.SuccessGreen else P.Steel400,
		LayoutOrder = 2,
		Parent = scroll,
	})

	section("WEATHER", 10)
	local w = snapshot.Weather
	eventCard(w.Def.DisplayName, w.Def.Description, w.Def.Presentation.Accent, if w.Id ~= "Clear" then w.EndsAt else nil, 11)

	section("GLOBAL EVENTS", 20)
	if #snapshot.Events == 0 then
		Ui.label({ Text = "No global event right now. They start at random: keep an eye on the sky!", TextColor3 = P.Steel400, LayoutOrder = 21, Parent = scroll })
	end
	for i, ev in snapshot.Events do
		eventCard(ev.Def.Icon .. "  " .. ev.Def.DisplayName, ev.Def.Description, ev.Def.Accent, ev.EndsAt, 21 + i)
	end

	section("SEASONAL EVENT", 40)
	if snapshot.Season then
		local d = snapshot.Season.Def
		local policy = if d.ReturnPolicy == "Exclusive"
			then "Items from this event are one-time exclusives and will not return."
			else "Missed something? Seasonal items can return in future editions of this event, sometimes in a new style."
		eventCard(d.DisplayName, d.Tagline, d.Palette.Primary, snapshot.Season.EndsAt, 41, policy)
	else
		Ui.label({ Text = "No seasonal event right now.", TextColor3 = P.Steel400, LayoutOrder = 41, Parent = scroll })
	end

	section("RECENT", 60)
	if #snapshot.History == 0 then
		Ui.label({ Text = "Nothing yet this server.", TextColor3 = P.Steel400, LayoutOrder = 61, Parent = scroll })
	end
	for i, h in snapshot.History do
		local ago = math.max(0, Ui.serverNow() - (h.EndedAt or 0))
		Ui.label({
			Text = string.format("%s  ·  ended %s ago", h.Id, Ui.formatDuration(ago)),
			TextSize = Theme.TextSize.Small,
			TextColor3 = P.Steel400,
			LayoutOrder = 61 + i,
			Parent = scroll,
		})
	end
end

function Screen.Build(container: Frame)
	scroll = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = container,
	})
	Ui.list(scroll, Enum.FillDirection.Vertical, 8)
	render(WorldState.Get())
	WorldState.Changed:Connect(render)
	task.spawn(function()
		while scroll.Parent do
			local now = Ui.serverNow()
			for _, t in timers do
				t.label.Text = "Ends in " .. Ui.formatDuration(t.endsAt - now)
			end
			task.wait(1)
		end
	end)
end

function Screen.Refresh()
	render(WorldState.Get())
end

return Screen
