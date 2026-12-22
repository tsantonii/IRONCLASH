--!strict
--[[
	Trade screen (part for part with someone in this server)
	Owner: Person 4 (Economy and Progression), in Person 3's screen style (Lib/Ui, ScreenManager, ItemCard)

	Person 4's TradeService does everything; this draws its view (ProgressionClient.OnTrade):
	  - no trade open: everyone in the server with an Invite button
	  - a trade open: "You give" and "You get" with the full parts, your parts to add, Confirm and Cancel,
	    the 5 second last look after both confirm, and a warning when only one side gives anything
	Trade.Init() also shows invitations as a pop-up on any screen (Accept / Decline).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
local Announcer = require(script.Parent.Parent.Announcer)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Theme = Ui.Theme
local P = Ui.P

local Trade = { Title = "Trade" }

local ERRORS = {
	disabled = "Trading isn't open yet. It switches on after the team's last safety test.",
	locked_feature = "Trading opens once your account is 7 days old and you've opened 25 machines.",
	bad_target = "That player can't trade right now.",
	busy = "One of you is already trading.",
	cooldown = "Wait a few seconds before inviting again.",
	daily_limit = "You've made all your trades for today.",
	no_invite = "That invitation has expired.",
	not_owned = "You don't have that part any more.",
	locked = "That part is locked. Unlock it first.",
	equipped = "That part is on a robot. Take it off first.",
	paid_item = "That part can't be traded in your region.",
	held = "A part you got from a trade can't be traded again for a day.",
	too_many = "That's the most parts one side can offer.",
	stale = "The trade changed. Check it again.",
	empty = "Add at least one part first.",
	committing = "Finishing the trade...",
	no_trade = "The trade has closed.",
	rate_limited = "One moment, try again.",
	network = "Couldn't reach the server.",
}
local CLOSED = {
	completed = "Trade complete!", declined = "They said no.", expired = "The invitation expired.", left = "They left the server.",
	idle = "The trade timed out.", cancelled = "The trade was cancelled.", disabled = "Trading was switched off.",
	save_failed = "Couldn't save: nothing changed hands.", failed = "Something went wrong: nothing changed hands.",
}

local function errorText(err: string?): string
	return ERRORS[err or ""] or "Something went wrong."
end

local container: Frame
local body: Frame
local note: TextLabel
local view: any = nil
local manager: any = nil

local function clear(frame: Instance)
	for _, c in frame:GetChildren() do
		if c:IsA("GuiObject") or c:IsA("UIListLayout") or c:IsA("UIGridLayout") then
			c:Destroy()
		end
	end
end

local function row(parent: Instance, top: number, height: number): ScrollingFrame
	local s = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, top), Size = UDim2.new(1, 0, 0, height),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 6, Parent = parent,
	})
	Ui.list(s, Enum.FillDirection.Horizontal, 8)
	return s
end

local function card(parent: Instance, part: any, order: number): TextButton?
	local item = GameData.ToItem(part)
	if not item then
		return nil
	end
	local c = ItemCard.new({ DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag, Size = UDim2.fromOffset(120, 140), LayoutOrder = order })
	Ui.label({ Text = "Lv " .. item.Level .. " · " .. item.Condition .. "%", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -2), ZIndex = 5, Parent = c })
	c.Parent = parent
	return c
end

local function act(reply: any)
	if not reply.ok then
		note.Text = errorText(reply.err)
	end
end

local function showPlayers()
	clear(body)
	note.Text = "Invite someone in this server. You both pick parts, check them, then both confirm."
	local list = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = body,
	})
	Ui.list(list, Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center)
	local others = 0
	for _, other in Players:GetPlayers() do
		if other ~= Players.LocalPlayer then
			others += 1
			local line = Ui.panel({ Size = UDim2.new(1, -20, 0, 52), LayoutOrder = others, Parent = list })
			Ui.label({ Text = other.DisplayName .. "  @" .. other.Name, Font = Theme.Fonts.Heading, Position = UDim2.fromOffset(14, 15), Size = UDim2.new(1, -160, 0, 0), Parent = line })
			local invite = Ui.button({ Text = "INVITE", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(120, 38), Parent = line }, "Primary")
			invite.Activated:Connect(function()
				local reply = ProgressionClient.TradeInvite(other.UserId)
				note.Text = if reply.ok then "Invitation sent to " .. other.DisplayName .. "." else errorText(reply.err)
			end)
		end
	end
	if others == 0 then
		note.Text = "Nobody else is in this server. To sell to anyone on any server, use the Market."
	end
end

local function showTrade()
	clear(body)
	local v = view
	local offered = {}
	for _, part in v.Mine do
		offered[part.Uid] = true
	end
	Ui.label({ Text = "YOU GIVE" .. (if v.MyConfirmed then "  ✔ confirmed" else ""), Font = Theme.Fonts.Heading, TextColor3 = if v.MyConfirmed then P.SuccessGreen else P.White, Parent = body })
	local mine = row(body, 22, 146)
	for i, part in v.Mine do
		local c = card(mine, part, i)
		if c then
			c.Activated:Connect(function()
				act(ProgressionClient.TradeSetItem(part.Uid, false))
			end)
		end
	end
	Ui.label({ Text = "YOU GET from " .. tostring(v.WithName) .. (if v.TheirConfirmed then "  ✔ confirmed" else ""), Font = Theme.Fonts.Heading, TextColor3 = if v.TheirConfirmed then P.SuccessGreen else P.White, Position = UDim2.fromOffset(0, 172), Parent = body })
	local theirs = row(body, 194, 146)
	for i, part in v.Theirs do
		card(theirs, part, i)
	end
	Ui.label({ Text = "YOUR PARTS · tap to add (tap a part above to take it back)", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, Position = UDim2.fromOffset(0, 344), Parent = body })
	local pick = row(body, 364, 146)
	local order = 0
	for uid, item in GameData.GetInventory() do
		if not offered[uid] and not item.Locked and not GameData.IsEquipped(uid) then
			order += 1
			local c = card(pick, item.Raw, order)
			if c then
				c.Activated:Connect(function()
					act(ProgressionClient.TradeSetItem(uid, true))
				end)
			end
		end
	end
	local bar = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 46), Parent = body })
	local confirm = Ui.button({ Text = if v.MyConfirmed then "WAITING..." else "CONFIRM", Font = Theme.Fonts.Display, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(200, 44), Parent = bar }, "Accent")
	local cancel = Ui.button({ Text = "CANCEL", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -210, 0, 0), Size = UDim2.fromOffset(140, 44), Parent = bar }, "Danger")
	confirm.Activated:Connect(function()
		if not v.MyConfirmed then
			act(ProgressionClient.TradeConfirm(v.Revision))
		end
	end)
	cancel.Activated:Connect(function()
		act(ProgressionClient.TradeCancel())
	end)
	if v.ReviewEndsAt then
		note.Text = "Both confirmed: last look. The trade happens in " .. math.max(0, math.ceil(v.ReviewEndsAt - Ui.serverNow())) .. "s. Cancel now if something is wrong."
	elseif v.OneSided then
		note.Text = "⚠ Only one side is giving anything. Make sure that's what you want."
		note.TextColor3 = P.WarningRed
		return
	else
		note.Text = "Check every part before confirming. Changing anything un-confirms both of you."
	end
	note.TextColor3 = P.Steel400
end

local function render()
	if not body then
		return
	end
	note.TextColor3 = P.Steel400
	if view then
		showTrade()
	else
		showPlayers()
	end
end

function Trade.Build(frame: Frame, screens: any)
	container = frame
	manager = screens
	local market = Ui.button({ Text = "🏪 Market", TextSize = Theme.TextSize.Small, Size = UDim2.fromOffset(120, 34), Parent = frame }, "Ghost")
	market.Activated:Connect(function()
		manager.Open("Market")
	end)
	note = Ui.label({ Text = "", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(130, 8), Size = UDim2.new(1, -260, 0, 0), Parent = frame })
	body = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 1, -44), Parent = frame })
	render()
	-- The last-look countdown ticks while open.
	task.spawn(function()
		while frame.Parent do
			if frame.Visible and view and view.ReviewEndsAt then
				render()
			end
			task.wait(1)
		end
	end)
end

function Trade.Refresh()
	render()
end

-- An invitation pop-up over everything, with its own 30 second timer.
local function invitePopup(notice: any)
	local gui = Ui.screenGui("IRONCLASH_TradeInvite", 30)
	Ui.attachScale(gui)
	local panel = Ui.panel({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(380, 120), Parent = gui })
	Ui.stroke(panel, P.ElectricBlue, 2)
	Ui.label({ Text = "🤝 " .. tostring(notice.FromName) .. " wants to trade", Font = Theme.Fonts.Heading, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(10, 14), Size = UDim2.new(1, -20, 0, 0), Parent = panel })
	local yes = Ui.button({ Text = "ACCEPT", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(0.5, -6, 1, -14), Size = UDim2.fromOffset(150, 42), Parent = panel }, "Primary")
	local no = Ui.button({ Text = "DECLINE", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.5, 6, 1, -14), Size = UDim2.fromOffset(150, 42), Parent = panel }, "Ghost")
	local done = false
	local function answer(accept: boolean)
		if done then
			return
		end
		done = true
		gui:Destroy()
		local reply = ProgressionClient.TradeRespond(notice.FromUserId, accept)
		if accept then
			if reply.ok then
				if manager then
					manager.Open("Trade")
				end
			else
				Announcer.Show({ Title = "Couldn't start the trade", Subtitle = errorText(reply.err), Accent = P.WarningRed })
			end
		end
	end
	yes.Activated:Connect(function()
		answer(true)
	end)
	no.Activated:Connect(function()
		answer(false)
	end)
	SoundKit.Play("Open")
	task.delay(tonumber(notice.ExpiresIn) or 30, function()
		if not done then
			done = true
			gui:Destroy()
		end
	end)
end

function Trade.Init(screens: any)
	manager = screens
	ProgressionClient.OnTrade(function(newView)
		local opened = view == nil and newView ~= nil
		view = newView
		if opened and manager then
			manager.Open("Trade")
		end
		if manager and manager.IsOpen("Trade") then
			render()
		end
	end)
	ProgressionClient.OnNotice(function(notice)
		if type(notice) ~= "table" then
			return
		end
		if notice.Type == "TradeInvite" then
			invitePopup(notice)
		elseif notice.Type == "TradeClosed" then
			local ok = notice.Reason == "completed"
			if ok then
				SoundKit.Play("Gift")
			end
			Announcer.Show({ Title = if ok then "Trade complete!" else "Trade closed", Subtitle = CLOSED[notice.Reason or ""] or tostring(notice.Reason), Accent = if ok then P.SuccessGreen else P.Steel400, Icon = "🤝" })
		end
	end)
end

return Trade
