--!strict
--[[
	Daily gift screen (the calendar at the giant Christmas tree)
	Owner: Person 3 (World, UI and Events)

	Shows Person 4's daily rewards (DailyRewardsClient): the season's themed set of seven days, today
	highlighted, the streak, and a countdown to the next gift. "Claim" asks the server, which decides
	everything; the screen only draws the reply. Opened by the tree's prompt and the HUD gift chip.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local Announcer = require(script.Parent.Parent.Announcer)
local DailyRewardsClient = require(ReplicatedStorage.Shared.DailyRewardsClient)
local Currencies = require(ReplicatedStorage.Config.Currencies)

local SoundKit = require(game:GetService("ReplicatedStorage").Shared.SoundKit)
local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Daily Gift" }

local header: TextLabel
local daysRow: Frame
local claim: TextButton
local note: TextLabel
local state: any = nil
local loading = false

local changed = Instance.new("BindableEvent")
Screen.Changed = changed.Event -- (state) after every load or claim; the HUD uses it for its chip

local ERRORS = {
	not_loaded = "Still loading, try again",
	already_claimed = "Already claimed today",
	full = "Your parts list is full: salvage or sell some parts first (nothing was used up)",
	failed = "Something went wrong",
	network = "Couldn't reach the server",
}

local function currencyName(id: any): string
	local def = Currencies.Info[id]
	return if def then def.DisplayName else tostring(id)
end

local function rewardText(r: any): string
	if type(r) ~= "table" then
		return "?"
	end
	if r.Kind == "Currency" then
		return Ui.formatNumber(r.Amount or 0) .. "\n" .. currencyName(r.Currency)
	elseif r.Kind == "Part" then
		return tostring(r.Rarity or "") .. "\npart"
	end
	return "?"
end

local function render()
	for _, c in daysRow:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	if not state then
		header.Text = if loading then "Loading..." else "Couldn't load your gifts"
		claim.Visible = false
		return
	end
	header.Text = string.format("%s · streak %d", tostring(state.SetName or "Daily gifts"), state.Streak or 0)
	for i, r in state.Rewards or {} do
		local today = i == state.Day
		local done = i < (state.Day or 1) or (today and not state.CanClaim)
		local tile = Ui.panel({ Size = UDim2.fromOffset(118, 150), LayoutOrder = i, BackgroundColor3 = if today then P.Steel700 else P.Steel900, Parent = daysRow })
		if today then
			Ui.stroke(tile, P.Gold, 3)
		end
		Ui.label({ Text = "DAY " .. i, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small, TextColor3 = if today then P.Gold else P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 10), Parent = tile })
		Ui.label({ Text = if done then "✔" else "🎁", TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 36), Parent = tile })
		Ui.label({ Text = rewardText(r), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(4, 88), Size = UDim2.new(1, -8, 0, 0), Parent = tile })
	end
	claim.Visible = true
	if state.CanClaim then
		claim.Text = "CLAIM DAY " .. tostring(state.Day)
		claim.AutoButtonColor = true
	else
		local left = (state.NextClaimAt or 0) - Ui.serverNow()
		claim.Text = "Next gift in " .. Ui.formatDuration(left)
	end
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

-- True when a gift is waiting (for the HUD chip). nil until loaded.
function Screen.CanClaim(): boolean?
	return if state then state.CanClaim == true else nil
end

function Screen.Build(container: Frame)
	header = Ui.label({ Text = "", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, TextXAlignment = Enum.TextXAlignment.Center, Parent = container })
	daysRow = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 0, 156), Parent = container })
	Ui.list(daysRow, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center)
	local scale = Ui.make("UIScale", { Parent = daysRow })
	claim = Ui.button({ Text = "", Font = Theme.Fonts.Display, TextSize = 22, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 230), Size = UDim2.fromOffset(300, 60), Parent = container }, "Accent")
	-- Seven tiles scale down to fit narrow windows (the claim button, 60 tall, tells us the UI's own scale).
	local function fit()
		local ancestor = claim.AbsoluteSize.Y / 60
		if ancestor > 0 then
			scale.Scale = math.clamp(container.AbsoluteSize.X / (7 * 128 * ancestor), 0.55, 1)
		end
	end
	container:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)
	note = Ui.label({ Text = "Come back every day: missing a day starts the streak again.", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 304), Parent = container })
	claim.Activated:Connect(function()
		if not (state and state.CanClaim) or loading then
			return
		end
		loading = true
		claim.Text = "..."
		local reply = DailyRewardsClient.Claim()
		loading = false
		if reply.ok and reply.Value then
			state = reply.Value.State or state
			local g = reply.Value.Granted
			SoundKit.Play("Gift")
			local what = if type(g) == "table" and g.Currency then Ui.formatNumber(g.Amount or 0) .. " " .. currencyName(g.Currency) else "a new part"
			Announcer.Show({ Title = "Daily gift!", Subtitle = "You got " .. what, Accent = P.Gold, Icon = "🎁" })
			note.Text = "Come back every day: missing a day starts the streak again."
		else
			note.Text = ERRORS[reply.err or ""] or ERRORS.failed
			Screen.Load()
		end
		render()
		changed:Fire(state)
	end)
	-- Keep the countdown ticking while open.
	task.spawn(function()
		while container.Parent do
			if container.Visible and state and not state.CanClaim then
				if (state.NextClaimAt or 0) - Ui.serverNow() <= 0 then
					Screen.Load()
				else
					render()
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
