--!strict
--[[
	Daily gift screen (the calendar at the giant Christmas tree)
	Owner: Person 3 (World, UI and Events)

	Shows Person 4's daily rewards (DailyRewardsClient): this week's seven gifts with one button, and under them
	the month's bigger gifts for days claimed. Both say when they start again. Claiming asks the server, which
	decides everything; the screen only draws the reply. Opened by the tree's prompt and the HUD gift chip.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local Announcer = require(script.Parent.Parent.Announcer)
local Settings = require(script.Parent.Parent.Lib.Settings)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local DailyRewardsClient = require(ReplicatedStorage.Shared.DailyRewardsClient)
local Currencies = require(ReplicatedStorage.Config.Currencies)

local SoundKit = require(game:GetService("ReplicatedStorage").Shared.SoundKit)
local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Gifts" }

local setName: TextLabel
local weekClock: TextLabel
local monthName: TextLabel
local monthClock: TextLabel
local week: Frame
local month: Frame
local claim: TextButton
local note: TextLabel
local state: any = nil
local loading = false

local changed = Instance.new("BindableEvent")
Screen.Changed = changed.Event -- (state) after every load or claim; the HUD uses it for its chip

local ERRORS = {
	not_loaded = "Still loading, try again",
	already_claimed = "Already claimed",
	not_reached = "Not there yet: claim on more days this month",
	full = "Your parts list is full: salvage or sell some parts first (nothing was used up)",
	failed = "Something went wrong",
	network = "Couldn't reach the server",
}

local function currencyName(id: any): string
	local def = Currencies.Info[id]
	return if def then def.DisplayName else tostring(id)
end

local HINT = "A day you miss only costs that day's gift."

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

-- A gift's picture and name, centred in `parent` from `y` down.
local function gift(parent: Instance, reward: any, y: number, size: number, faded: boolean)
	local color, text = P.White, "?"
	if reward.Kind == "Currency" then
		CurrencyIcon.new({ Size = size, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y), Parent = parent }, reward.Currency)
		text = Ui.formatNumber(reward.Amount or 0)
		color = CurrencyIcon.Colors[reward.Currency] or color
	elseif reward.Kind == "Part" then
		PartIcon.part({ Size = UDim2.fromOffset(size + 8, size + 8), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y - 4), Parent = parent }, { DefinitionId = reward.Choices[1], Rarity = reward.Rarity })
		text = tostring(reward.Rarity) .. " part"
		color = Theme.GetRarity(reward.Rarity).Color
	end
	Ui.label({ Text = text, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextWrapped = false, TextColor3 = if faded then P.Steel400 else color:Lerp(P.White, 0.3), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, y + size + 8), Parent = parent })
end

-- A soft pulse round something that waits to be collected.
local function pulse(stroke: UIStroke)
	if not Settings.Get("ReduceEffects") then
		game:GetService("TweenService"):Create(stroke, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.65 }):Play()
	end
end

local collect: (number) -> ()

local function clocks()
	if not state then
		return
	end
	local now = Ui.serverNow()
	weekClock.Text = "New week in " .. Ui.formatDuration(state.WeekEndsAt - now)
	monthClock.Text = string.format("%d %s claimed  ·  new month in %s", state.Month.Days, if state.Month.Days == 1 then "day" else "days", Ui.formatDuration(state.Month.EndsAt - now))
	if not state.CanClaim and not loading then
		claim.Text = "Next gift in " .. Ui.formatDuration(state.NextClaimAt - now)
	end
end

local function render()
	clear(week)
	clear(month)
	claim.Visible = state ~= nil
	if not state then
		setName.Text = if loading then "Loading..." else "Couldn't load your gifts"
		return
	end
	setName.Text = if state.SetId == "Default" then "This week" else tostring(state.SetName)
	for i, r in state.Rewards do
		local today = state.CanClaim and i == state.Day
		local done = i < state.Day or (i == state.Day and not state.CanClaim)
		local tile = Ui.panel({ Size = UDim2.new(1 / #state.Rewards, -8, 1, 0), LayoutOrder = i, BackgroundColor3 = if today then P.Steel700 else P.Steel900, BackgroundTransparency = if done then 0.5 else 0.05, Parent = week })
		if today then
			local stroke = tile:FindFirstChildOfClass("UIStroke") :: UIStroke
			stroke.Color, stroke.Thickness, stroke.Transparency = P.Gold, 2.5, 0
			pulse(stroke)
		end
		Ui.label({ Text = if today then "TODAY" else tostring(i), Font = Theme.Fonts.Display, TextSize = 13, TextWrapped = false, TextColor3 = if today then P.Gold else P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 9), Parent = tile })
		if done then
			Ui.label({ Text = "✓", Font = Theme.Fonts.Display, TextSize = 34, TextColor3 = P.SuccessGreen, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 44), Parent = tile })
		else
			gift(tile, r, 40, 40, false)
		end
	end

	-- The month: a line that fills up, with a gift at each stop.
	monthName.Text = state.Month.Name
	local goals = state.Month.Goals
	local n = #goals
	local track = Ui.make("Frame", { BackgroundColor3 = P.Steel900, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0, 4), Size = UDim2.new(1, 0, 0, 8), Parent = month })
	Ui.corner(track, 4)
	local progress, before = 0, 0
	for i, goal in goals do
		-- The stops stand evenly, so each stretch fills at its own pace.
		progress += math.clamp((state.Month.Days - before) / (goal.Days - before), 0, 1) / n * (if i == 1 then 0.5 else 1)
		before = goal.Days
	end
	if state.Month.Days >= before then
		progress = 1
	end
	local fill = Ui.make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(progress, 1), Parent = track })
	Ui.corner(fill, 4)
	Ui.gradient(fill, { P.ElectricBlue, P.EnergyPurple })
	for i, goal in goals do
		local x = (i - 0.5) / n
		local reached = goal.Ready or goal.Claimed
		local stop = Ui.make("Frame", { BackgroundColor3 = if reached then P.EnergyPurple else P.Steel600, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(x, 0, 0, 0), Size = UDim2.fromOffset(16, 16), ZIndex = 2, Parent = month })
		Ui.corner(stop, 8)
		local tile = Ui.button({ Text = "", Sound = "", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(x, 0, 0, 24), Size = UDim2.new(1 / n, -12, 0, 118), BackgroundTransparency = if goal.Claimed then 0.5 else 0, Parent = month }, "Ghost")
		if goal.Claimed then
			Ui.label({ Text = "✓", Font = Theme.Fonts.Display, TextSize = 32, TextColor3 = P.SuccessGreen, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 26), Parent = tile })
		else
			gift(tile, goal.Reward, 14, 38, false)
		end
		Ui.label({ Text = if goal.Ready then "COLLECT" else goal.Days .. " days", Font = Theme.Fonts.Display, TextSize = 13, TextWrapped = false, TextColor3 = if goal.Ready then P.Gold else P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 92), Parent = tile })
		if goal.Ready then
			local stroke = tile:FindFirstChildOfClass("UIStroke") :: UIStroke
			stroke.Color, stroke.Thickness = P.Gold, 2.5
			pulse(stroke)
		end
		tile.Activated:Connect(function()
			if goal.Ready then
				collect(i)
			elseif not goal.Claimed then
				SoundKit.Play("Click")
				note.Text = string.format("Claim your gift on %d days this month to get this one (%d so far).", goal.Days, state.Month.Days)
			end
		end)
	end
	if state.CanClaim then
		claim.Text = "CLAIM TODAY'S GIFT"
	end
	claim.BackgroundTransparency = if state.CanClaim then 0 else 0.6
	clocks()
end

function Screen.Load()
	if loading then
		return
	end
	loading = true
	task.spawn(function()
		local reply = DailyRewardsClient.Get()
		loading = false
		if reply.ok then
			state = reply.Value
		end
		if daysRow then
			render()
		end
		changed:Fire(state)
	end)
end

-- True when a gift is waiting, today's or one of the month's (for the HUD chip). nil until loaded.
function Screen.CanClaim(): boolean?
	if not state then
		return nil
	end
	for _, goal in state.Month.Goals do
		if goal.Ready then
			return true
		end
	end
	return state.CanClaim == true
end

local function finish(reply: any, title: string)
	loading = false
	if reply.ok and reply.Value then
		state = reply.Value.State or state
		local g = reply.Value.Granted
		SoundKit.Play("Gift")
		local what = if type(g) == "table" and g.Currency then Ui.formatNumber(g.Amount or 0) .. " " .. currencyName(g.Currency) else "a new " .. (if type(g) == "table" and g.Rarity then g.Rarity .. " " else "") .. "part"
		Announcer.Show({ Title = title, Subtitle = "You got " .. what, Accent = P.Gold, Icon = "🎁" })
		note.Text = HINT
	else
		SoundKit.Play("Error")
		note.Text = ERRORS[reply.err or ""] or ERRORS.failed
		Screen.Load()
	end
	render()
	changed:Fire(state)
end

function collect(index: number)
	if loading then
		return
	end
	loading = true
	finish(DailyRewardsClient.ClaimMonth(index), "Monthly gift!")
end

function Screen.Build(container: Frame)
	local page = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.fromOffset(0, 478), ScrollBarThickness = 4, ScrollBarImageColor3 = P.Steel600, Parent = container })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 3), Parent = page })
	local function heading(y: number, color: Color3): (TextLabel, TextLabel)
		return Ui.label({ Text = "", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, TextColor3 = color, TextWrapped = false, Position = UDim2.fromOffset(4, y), Size = UDim2.new(0.5, 0, 0, 0), Parent = page }),
			Ui.label({ Text = "", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.5, 0, 0, y + 5), Size = UDim2.new(0.5, -4, 0, 0), Parent = page })
	end
	setName, weekClock = heading(0, P.Gold)
	week = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 0, 122), Parent = page })
	Ui.list(week, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	claim = Ui.button({ Text = "", Sound = "", Font = Theme.Fonts.Display, TextSize = 20, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 174), Size = UDim2.fromOffset(300, 54), Parent = page }, "Accent")
	note = Ui.label({ Text = HINT, TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 236), Parent = page })
	monthName, monthClock = heading(276, P.EnergyPurple:Lerp(P.White, 0.35))
	month = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 316), Size = UDim2.new(1, 0, 0, 146), Parent = page })
	claim.Activated:Connect(function()
		if not (state and state.CanClaim) or loading then
			return
		end
		loading = true
		claim.Text = "..."
		finish(DailyRewardsClient.Claim(), "Daily gift!")
	end)
	-- Keep the countdowns ticking while open; load again when a day, week or month ends.
	task.spawn(function()
		while container.Parent do
			if container.Visible and state then
				local now = Ui.serverNow()
				if (not state.CanClaim and state.NextClaimAt <= now) or state.WeekEndsAt <= now or state.Month.EndsAt <= now then
					Screen.Load()
				else
					clocks()
				end
			end
			task.wait(1)
		end
	end)
	render()
	Screen.Load()
end

function Screen.Refresh()
	Screen.Load()
end

return Screen
