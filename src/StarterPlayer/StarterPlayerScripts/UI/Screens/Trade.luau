--!strict
--[[
	Trade screen (part for part with someone in this server)
	Owner: Person 4 (Economy and Progression), in Person 3's screen style (Lib/Ui, ScreenManager, ItemCard)

	Person 4's TradeService does everything; this draws its view (ProgressionClient.OnTrade):
	  - no trade open: everyone in the server with an Invite button
	  - a trade open: your parts at the left (tap to add), and at the right "You give" beside "You get", with
	    Confirm and Cancel always in reach under them, the last look after both confirm, and a warning when only
	    one side gives anything. Changes are drawn in place, so the parts list never jumps.
	Trade.Init() also shows invitations as a pop-up on any screen (Accept / Decline).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local ScreenKit = require(script.Parent.Parent.Lib.ScreenKit)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.Parent.Components.ItemCard)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local Announcer = require(script.Parent.Parent.Announcer)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Theme = Ui.Theme
local P = Ui.P

local Trade = { Title = "Trade" }

local ERRORS: { [string]: string } = {
	disabled = "Trading isn't open yet.",
	locked_feature = "Trading opens once your account is 7 days old and you've crafted 25 times.",
	bad_target = "That player can't trade right now.",
	busy = "One of you is already trading.",
	cooldown = "Wait a few seconds before inviting again.",
	daily_limit = "You've made all your trades for today.",
	no_invite = "That invitation has expired.",
	not_owned = "You don't have that part any more.",
	locked = "That part is locked. Unlock it first.",
	equipped = "That part is on a robot. Take it off first.",
	paid_item = "That part can't be traded in your region.",
	held = "Parts from a trade can't be traded again for a day.",
	too_many = "That's the most parts one side can offer.",
	stale = "The trade changed. Check it again.",
	empty = "Add at least one part first.",
	committing = "Finishing the trade...",
	no_trade = "The trade has closed.",
	rate_limited = "One moment, try again.",
	network = "Couldn't reach the server.",
}
local CLOSED = {
	completed = "Your new parts are in Robots", declined = "They said no.", expired = "The invitation expired.", left = "They left the server.",
	idle = "The trade timed out.", cancelled = "The trade was cancelled.", disabled = "Trading was switched off.",
	save_failed = "Couldn't save: nothing changed hands.", failed = "Something went wrong: nothing changed hands.",
}

local function errorText(err: string?): string
	return ERRORS[err or ""] or "Something went wrong."
end

local body: Frame
local back: TextButton -- to the Market
local note: TextLabel
local view: any = nil
local manager: any = nil
local update: (() -> ())? = nil -- draws the open trade again, in place

local function say(text: string, color: Color3?)
	note.Text = text
	note.TextColor3 = color or P.Steel400
end

local function act(reply: any)
	if reply.ok then
		say("")
	else
		SoundKit.Play("Error")
		say(errorText(reply.err), P.WarningRed)
	end
end

----------------------------------------------------------------------
-- Who to trade with
----------------------------------------------------------------------

local function showPlayers()
	ScreenKit.clear(body)
	local others = {}
	for _, other in Players:GetPlayers() do
		if other ~= Players.LocalPlayer then
			table.insert(others, other)
		end
	end
	back.Visible = #others > 0
	if #others == 0 then
		ScreenKit.empty(body, "Nobody else is on this server.\nOn the Market you can sell to players everywhere.", "Open the Market", function()
			manager.Open("Market")
		end)
		return
	end
	local list = ScreenKit.scroll({ Parent = body }, 8)
	for i, other in others do
		local line = Ui.panel({ Name = other.Name, Size = UDim2.new(1, 0, 0, 68), BackgroundColor3 = P.Steel900, LayoutOrder = i, Parent = list })
		local face: ImageLabel = Ui.make("ImageLabel", { BackgroundColor3 = P.Steel700, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(48, 48), Image = if other.UserId > 0 then string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", other.UserId) else "", Parent = line })
		Ui.corner(face, 24)
		ScreenKit.text({ Text = other.DisplayName, Font = Theme.Fonts.Display, TextSize = 18, Position = UDim2.fromOffset(72, 12), Size = UDim2.new(1, -240, 0, 24), Parent = line })
		ScreenKit.text({ Text = "@" .. other.Name, TextSize = 14, TextColor3 = P.Steel400, Position = UDim2.fromOffset(72, 37), Size = UDim2.new(1, -240, 0, 18), Parent = line })
		Ui.button({ Name = "Invite", Text = "Invite", TextSize = 18, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(140, 50), Parent = line }, "Primary").Activated:Connect(function()
			local reply = ProgressionClient.TradeInvite(other.UserId)
			if reply.ok then
				say("Invitation sent to " .. other.DisplayName .. ".", P.SuccessGreen)
			else
				act(reply)
			end
		end)
	end
end

----------------------------------------------------------------------
-- An open trade
----------------------------------------------------------------------

-- One offered part in full: who trades should see everything that matters without another press.
local function offerRow(parent: Instance, part: any, order: number, onTake: (() -> ())?)
	local item = GameData.ToItem(part)
	if not item then
		return
	end
	local rarity = Theme.GetRarity(item.Rarity)
	local row: TextButton = Ui.make("TextButton", { Name = part.Uid, Text = "", AutoButtonColor = onTake ~= nil, BackgroundColor3 = P.Steel800, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 62), LayoutOrder = order, Parent = parent })
	Ui.corner(row, 8)
	Ui.styleWith(Ui.stroke(row, rarity.Color, 1.5), rarity)
	PartIcon.part({ Position = UDim2.fromOffset(5, 5), Size = UDim2.fromOffset(52, 52), Parent = row }, item.Model)
	ScreenKit.text({ Text = item.DisplayName, Font = Theme.Fonts.Heading, TextSize = 15, Position = UDim2.fromOffset(66, 7), Size = UDim2.new(1, -72, 0, 18), Parent = row })
	Ui.styleWith(ScreenKit.text({ Text = item.Rarity, Font = Theme.Fonts.Heading, TextSize = 14, Position = UDim2.fromOffset(66, 25), Size = UDim2.new(1, -72, 0, 16), Parent = row }), rarity)
	local facts = { "Level " .. item.Level, item.Condition .. "%" }
	if item.Look then
		local style = Theme.GetVariant(item.Look)
		table.insert(facts, if style then style.DisplayName else item.Look)
	end
	ScreenKit.text({ Text = table.concat(facts, ", "), TextSize = 13, TextColor3 = P.Steel400, Position = UDim2.fromOffset(66, 41), Size = UDim2.new(1, -72, 0, 16), Parent = row })
	if onTake then
		Ui.sounds(row)
		row.Activated:Connect(onTake)
	end
end

local function uidsOf(parts: { any }): string
	local ids = {}
	for _, part in parts do
		table.insert(ids, part.Uid)
	end
	return table.concat(ids, ",")
end

-- One side of the deal. Returns what draws it again when its parts changed.
local function offerColumn(parent: Frame, x: number, name: string, color: Color3, emptyText: string, onTake: ((string) -> ())?): (parts: { any }, confirmed: boolean) -> ()
	local column = Ui.panel({ Position = UDim2.new(x, if x > 0 then 5 else 0, 0, 0), Size = UDim2.new(0.5, -5, 1, -128), BackgroundColor3 = P.Steel900, Parent = parent })
	local stroke = column:FindFirstChildOfClass("UIStroke") :: UIStroke
	Ui.padding(column, 10)
	ScreenKit.text({ Text = name, Font = Theme.Fonts.Display, TextSize = 18, TextColor3 = color, Size = UDim2.new(1, -96, 0, 24), Parent = column })
	local ready = ScreenKit.text({ Text = "✓ Ready", Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = P.SuccessGreen, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(92, 24), Parent = column })
	local list = ScreenKit.scroll({ Position = UDim2.fromOffset(-3, 30), Size = UDim2.new(1, 10, 1, -30), Parent = column }, 7)
	local drawn: string? = nil
	return function(parts, confirmed)
		ready.Visible = confirmed
		stroke.Color = if confirmed then P.SuccessGreen else P.Steel600
		local now = uidsOf(parts)
		if now == drawn then
			return
		end
		drawn = now
		ScreenKit.clear(list)
		if #parts == 0 then
			Ui.label({ Text = emptyText, TextSize = 15, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 80), AutomaticSize = Enum.AutomaticSize.None, Parent = list })
		end
		for i, part in parts do
			offerRow(list, part, i, if onTake then function()
				onTake(part.Uid)
			end else nil)
		end
	end
end

local function showTrade()
	ScreenKit.clear(body)
	back.Visible = true
	-- Your parts.
	local left = ScreenKit.box({ Size = UDim2.new(0.4, -6, 1, 0), Parent = body })
	ScreenKit.text({ Text = "Your parts: tap to add", Font = Theme.Fonts.Heading, TextSize = 16, Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, 0, 0, 24), Parent = left })
	local grid = ScreenKit.scroll({ Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 1, -28), Parent = left })
	local layout = Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(9, 9), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	-- As many beside each other as fit, and together as wide as the list.
	local function fit()
		layout.CellSize = UDim2.new(1 / math.max(2, math.floor(ScreenKit.units(grid).X / 125)), -9, 0, 142)
	end
	grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local mine = {}
	for uid, item in GameData.GetInventory() do
		if not item.Locked and not GameData.IsEquipped(uid) then
			table.insert(mine, item)
		end
	end
	table.sort(mine, function(a, b)
		local ra, rb = Theme.GetRarity(a.Rarity).Order, Theme.GetRarity(b.Rarity).Order
		return if ra ~= rb then ra > rb else a.Uid < b.Uid
	end)
	local cards: { [string]: TextButton } = {}
	for i, item in mine do
		local c = ItemCard.new({ DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag, Size = UDim2.fromOffset(116, 142), LayoutOrder = i })
		c.Parent = grid
		c.Activated:Connect(function()
			act(ProgressionClient.TradeSetItem(item.Uid, true))
		end)
		cards[item.Uid] = c
	end
	if #mine == 0 then
		local area = ScreenKit.box({ Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 1, -28), Parent = left })
		ScreenKit.empty(area, "No parts to give: locked parts and parts on a robot stay with you.")
	end

	-- The deal.
	local deal = ScreenKit.box({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 2), Size = UDim2.new(0.6, -8, 1, -4), Parent = body })
	local drawMine = offerColumn(deal, 0, "You give", P.NeonOrange, "Tap your parts to add them.", function(uid)
		act(ProgressionClient.TradeSetItem(uid, false))
	end)
	local drawTheirs = offerColumn(deal, 0.5, "You get", P.SuccessGreen, tostring(view.WithName) .. " hasn't added anything yet.", nil)
	local hint = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -66), Size = UDim2.new(1, 0, 0, 54), AutomaticSize = Enum.AutomaticSize.None, Parent = deal })
	local cancel = Ui.button({ Name = "CancelTrade", Text = "Cancel", TextSize = 18, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(0.3, -5, 0, 60), Parent = deal }, "Danger")
	local confirm = Ui.button({ Name = "ConfirmTrade", Text = "", Font = Theme.Fonts.Display, TextSize = 21, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.new(0.7, -5, 0, 60), Parent = deal }, "Accent")
	confirm.Activated:Connect(function()
		if view and not view.MyConfirmed then
			act(ProgressionClient.TradeConfirm(view.Revision))
		end
	end)
	cancel.Activated:Connect(function()
		act(ProgressionClient.TradeCancel())
	end)

	update = function()
		local v = view
		if not v then
			return
		end
		local offered = {}
		for _, part in v.Mine do
			offered[part.Uid] = true
		end
		for uid, c in cards do
			c.Visible = not offered[uid]
		end
		drawMine(v.Mine, v.MyConfirmed == true)
		drawTheirs(v.Theirs, v.TheirConfirmed == true)
		confirm.Text = if v.ReviewEndsAt then string.format("Trading in %d...", math.max(0, math.ceil(v.ReviewEndsAt - Ui.serverNow()))) elseif v.MyConfirmed then "Waiting for them..." else "Confirm"
		confirm.BackgroundTransparency = if v.MyConfirmed then 0.45 else 0
		if v.ReviewEndsAt then
			hint.Text, hint.TextColor3 = "Last look! Cancel now if something is wrong.", P.Gold
		elseif v.OneSided then
			hint.Text, hint.TextColor3 = "⚠ Only one side is giving anything. Is that what you want?", P.WarningRed
		else
			hint.Text, hint.TextColor3 = "Any change takes back both confirms.", P.Steel400
		end
	end
	local draw = update
	draw()
end

----------------------------------------------------------------------

local function render()
	if not body then
		return
	end
	if view then
		if not update then
			say("Trading with " .. tostring(view.WithName), P.White)
			showTrade()
		else
			update()
		end
	else
		update = nil
		say("You both pick parts, check them, then confirm.")
		showPlayers()
	end
end

function Trade.Build(frame: Frame, screens: any)
	manager = screens
	back = Ui.button({ Name = "ToMarket", Text = "Back to Market", Position = UDim2.fromOffset(3, 0), Size = UDim2.fromOffset(180, 46), Parent = frame }, "Ghost")
	back.Activated:Connect(function()
		manager.Open("Market")
	end)
	note = ScreenKit.text({ Text = "", Font = Theme.Fonts.Heading, TextSize = 16, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 0), Size = UDim2.new(1, -210, 0, 46), Parent = frame })
	body = ScreenKit.box({ Name = "Page", Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56), Parent = frame })
	render()
	-- The last-look countdown ticks while open.
	task.spawn(function()
		while frame.Parent do
			if frame.Visible and view and view.ReviewEndsAt and update then
				update()
			end
			task.wait(0.25)
		end
	end)
	local function whoIsHere()
		task.defer(function()
			if not view and manager.IsOpen("Trade") then
				render()
			end
		end)
	end
	Players.PlayerAdded:Connect(whoIsHere)
	Players.PlayerRemoving:Connect(whoIsHere)
end

function Trade.Refresh()
	update = nil -- the parts may be others by now
	render()
end

-- An invitation pop-up over everything, with its own 30 second timer.
local function invitePopup(notice: any)
	local gui = Ui.screenGui("IRONCLASH_TradeInvite", 30)
	Ui.attachScale(gui)
	local panel = Ui.panel({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(400, 146), BackgroundColor3 = P.Steel900, Parent = gui })
	local stroke = panel:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color, stroke.Thickness, stroke.Transparency = P.ElectricBlue, 2, 0
	-- The name on its own line, so a long one never pushes the question out.
	ScreenKit.center({ Text = tostring(notice.FromName), Font = Theme.Fonts.Display, TextSize = 18, Position = UDim2.fromOffset(12, 12), Size = UDim2.new(1, -24, 0, 26), Parent = panel })
	ScreenKit.center({ Text = "wants to trade with you", TextSize = 16, TextColor3 = P.Steel400, Position = UDim2.fromOffset(12, 40), Size = UDim2.new(1, -24, 0, 22), Parent = panel })
	local no = Ui.button({ Name = "Decline", Text = "Decline", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -14), Size = UDim2.new(0.5, -20, 0, 52), Parent = panel }, "Ghost")
	local yes = Ui.button({ Name = "Accept", Text = "Accept", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -14), Size = UDim2.new(0.5, -20, 0, 52), Parent = panel }, "Primary")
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
		if opened then
			update = nil
			if manager then
				manager.Open("Trade")
			end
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
