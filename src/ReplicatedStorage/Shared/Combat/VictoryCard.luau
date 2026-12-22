--!strict
-- VictoryCard
-- Owner: Person 2 (Combat). Client-only: the card at the end of a fight.
--
--   local card = VictoryCard.new(screenGui, info, onClose)
--     info = { Kind = "Win" | "Loss" | "Draw" | "Watch", Title, Lines = { string }, Stats = { { Name, Value } },
--              Calm (Reduced Motion: nothing turns, falls or bounces), Color? (Watch: the winner's corner),
--              Next? = { Text, Busy, Run = () -> (ok, err?), Auto, Seconds, SetAuto = (on) -> () } }
--              Next: a button for the next fight, and a switch that starts it by itself after Seconds
--   card:ShowRewards(rewards, limited?)   { [currency] = amount }: what the fight paid; may come later
--   VictoryCard.Icon = function(props, currency) -> GuiObject   set by the UI (CurrencyIcon.new); without it words are used

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local CENTER = Vector2.new(0.5, 0.5)

local VictoryCard = {}
VictoryCard.__index = VictoryCard
VictoryCard.Icon = nil :: ((props: { [string]: any }, currency: string) -> GuiObject)?

local LOOKS: { [string]: any } = {
	Win = { Icon = "🏆", Title = { rgb(255, 250, 190), rgb(255, 190, 40), rgb(255, 120, 40) }, Card = { rgb(92, 40, 160), rgb(40, 24, 96), rgb(20, 40, 110) }, Edge = { rgb(255, 214, 80), rgb(255, 90, 160), rgb(90, 200, 255) }, Rays = rgb(255, 205, 80), Button = { rgb(255, 196, 50), rgb(255, 120, 40) }, Dark = rgb(70, 26, 6) },
	Loss = { Icon = "🔧", Title = { rgb(220, 235, 255), rgb(120, 170, 255) }, Card = { rgb(44, 54, 96), rgb(26, 28, 56), rgb(40, 26, 64) }, Edge = { rgb(120, 160, 255), rgb(170, 110, 255) }, Rays = rgb(90, 120, 220), Button = { rgb(110, 160, 255), rgb(120, 90, 240) }, Dark = rgb(14, 18, 48) },
	Draw = { Icon = "🤝", Title = { WHITE, rgb(170, 230, 230) }, Card = { rgb(30, 80, 90), rgb(24, 40, 66) }, Edge = { rgb(120, 240, 220), rgb(120, 180, 255) }, Rays = rgb(120, 220, 220), Button = { rgb(90, 220, 200), rgb(60, 150, 220) }, Dark = rgb(8, 36, 44) },
	Watch = { Icon = "🥊", Title = { WHITE, rgb(255, 220, 140) }, Card = { rgb(40, 46, 80), rgb(24, 26, 48) }, Edge = { rgb(255, 214, 80), rgb(90, 180, 255) }, Rays = rgb(255, 205, 80), Button = { rgb(110, 160, 255), rgb(90, 110, 230) }, Dark = rgb(14, 18, 48) },
}
local CONFETTI = { rgb(255, 90, 110), rgb(255, 210, 70), rgb(90, 220, 255), rgb(150, 110, 255), rgb(110, 240, 130), rgb(255, 140, 60) }
local CURRENCIES = {
	{ Id = "Scrap", Name = "Scrap", Color = rgb(255, 146, 54) }, { Id = "Credits", Name = "Credits", Color = rgb(64, 178, 255) },
	{ Id = "Cores", Name = "Cores", Color = rgb(196, 140, 255) }, { Id = "EventTokens", Name = "Event Tokens", Color = rgb(255, 206, 92) },
}

local function make(class: string, props: { [string]: any }): any
	local inst = Instance.new(class)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	inst.Parent = props.Parent
	return inst
end

local function corner(parent: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

local function colors(list: { Color3 }): ColorSequence
	local keys = {}
	for i, c in list do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#list - 1), c))
	end
	return ColorSequence.new(keys)
end

local function text(props: { [string]: any }): TextLabel
	local merged: { [string]: any } = { BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextSize = 17 }
	for k, v in props do
		merged[k] = v
	end
	return make("TextLabel", merged)
end

local function pop(target: GuiObject, delay: number, from: number, calm: boolean)
	if calm then
		return
	end
	local scale = make("UIScale", { Scale = 0, Parent = target })
	task.delay(delay, function()
		scale.Scale = from
		TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end)
end

function VictoryCard.new(gui: Instance, info: any, onClose: () -> ())
	local self = setmetatable({}, VictoryCard)
	local look = LOOKS[info.Kind] or LOOKS.Watch
	local calm = info.Calm == true
	self._calm = calm
	local root = make("Frame", { Name = "Result", BackgroundColor3 = rgb(8, 6, 18), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, 200), Position = UDim2.fromOffset(0, -100), ZIndex = 10, ClipsDescendants = true, Parent = gui })
	self.Root = root
	TweenService:Create(root, TweenInfo.new(0.35), { BackgroundTransparency = 0.4 }):Play()

	-- Turning rays of light behind the card.
	local rays = make("Frame", { AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, Parent = root })
	for i = 0, if info.Kind == "Loss" then -1 else 7 do
		local ray = make("Frame", { AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1500, 74), Rotation = i * 22.5, BackgroundColor3 = look.Rays, BorderSizePixel = 0, Parent = rays })
		make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.72), NumberSequenceKeypoint.new(1, 1) }), Parent = ray })
	end

	local card = make("Frame", { Name = "Card", AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(460, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3, Parent = root })
	corner(card, 22)
	make("UIGradient", { Color = colors(look.Card), Rotation = 65, Parent = card })
	local edge = make("UIStroke", { Color = WHITE, Thickness = 4, Parent = card })
	local edgeColor = make("UIGradient", { Color = colors(look.Edge), Parent = edge })
	make("UIPadding", { PaddingTop = UDim.new(0, 52), PaddingBottom = UDim.new(0, 20), PaddingLeft = UDim.new(0, 22), PaddingRight = UDim.new(0, 22), Parent = card })
	local fit = make("UIScale", { Parent = card })
	self._fit = fit

	-- The badge sits half above the card (its own frame, so the list below doesn't move it).
	local content = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
	make("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = content })
	local badge = make("Frame", { AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0, -56), Size = UDim2.fromOffset(92, 92), BackgroundColor3 = WHITE, ZIndex = 5, Parent = card })
	corner(badge, 46)
	make("UIGradient", { Color = colors(look.Edge), Rotation = 60, Parent = badge })
	make("UIStroke", { Color = WHITE, Thickness = 4, Parent = badge })
	text({ Text = look.Icon, TextSize = 50, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = badge })
	pop(badge, 0.25, 2.2, calm)

	local titleHolder = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 62), LayoutOrder = 1, Parent = content })
	local title = text({ Text = info.Title, Font = Enum.Font.GothamBlack, TextScaled = true, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = titleHolder })
	make("UITextSizeConstraint", { MaxTextSize = 58, Parent = title })
	make("UIGradient", { Color = colors(look.Title), Rotation = 90, Parent = title })
	make("UIStroke", { Color = look.Dark, Thickness = 4, Parent = title })
	pop(title, 0.1, 2, calm)

	for i, line in info.Lines do
		text({ Text = line, TextColor3 = rgb(226, 228, 246), TextSize = 17, TextWrapped = true, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 + i, ZIndex = 4, Parent = content })
	end

	if #info.Stats > 0 then
		local row = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 62), LayoutOrder = 20, Parent = content })
		make("UIGridLayout", { CellSize = UDim2.new(1 / #info.Stats, -10, 1, 0), CellPadding = UDim2.fromOffset(10, 0), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
		for i, stat in info.Stats do
			local tile = make("Frame", { BackgroundColor3 = rgb(10, 8, 26), BackgroundTransparency = 0.45, LayoutOrder = i, Parent = row })
			corner(tile, 12)
			text({ Text = stat.Value, Font = Enum.Font.GothamBlack, TextSize = 23, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 26), ZIndex = 4, Parent = tile })
			text({ Text = stat.Name, TextSize = 13, TextColor3 = rgb(176, 178, 214), Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 0, 16), ZIndex = 4, Parent = tile })
		end
	end

	self._rewards = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 30, Visible = false, Parent = content })
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Wraps = true, Parent = self._rewards })

	local buttons = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 40, Parent = content })
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12), Parent = buttons })
	local function button(name: string, label: string, width: number, order: number, tint: { Color3 }): (TextButton, TextLabel)
		local b = make("TextButton", { Name = name, AutoButtonColor = false, BackgroundColor3 = WHITE, Size = UDim2.fromOffset(width, 52), LayoutOrder = order, Text = "", ZIndex = 4, Parent = buttons })
		corner(b, 16)
		make("UIGradient", { Color = colors(tint), Rotation = 90, Parent = b })
		local word = text({ Text = label, Font = Enum.Font.GothamBlack, TextSize = if width < 200 then 17 else 20, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = b })
		make("UIStroke", { Color = look.Dark, Thickness = 2, Parent = word })
		make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = WHITE, Transparency = 0.35, Thickness = 2, Parent = b })
		local press = make("UIScale", { Parent = b })
		b.MouseEnter:Connect(function()
			TweenService:Create(press, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(press, TweenInfo.new(0.12), { Scale = 1 }):Play()
		end)
		return b, word
	end
	if info.Next then
		button("Continue", "CONTINUE", 140, 1, { rgb(96, 88, 160), rgb(62, 56, 118) }).Activated:Connect(onClose)
		self:_next(info.Next, content, button("Next", info.Next.Text, 252, 2, look.Button))
	else
		button("Continue", "CONTINUE", 240, 1, look.Button).Activated:Connect(onClose)
	end

	-- Confetti for a win.
	local paper = {}
	if info.Kind == "Win" and not calm then
		local rng = Random.new()
		for i = 1, 54 do
			local bit = make("Frame", { AnchorPoint = CENTER, BackgroundColor3 = CONFETTI[(i - 1) % #CONFETTI + 1], BorderSizePixel = 0, Size = UDim2.fromOffset(rng:NextInteger(7, 13), rng:NextInteger(10, 18)), Position = UDim2.fromScale(-1, -1), ZIndex = if i % 3 == 0 then 4 else 2, Parent = root })
			if i % 4 == 0 then
				corner(bit, 9)
			end
			table.insert(paper, { Frame = bit, X = rng:NextNumber(0, 1), Y = rng:NextNumber(-1.1, -0.05), Speed = rng:NextNumber(0.22, 0.42), Sway = rng:NextNumber(0.01, 0.035), Phase = rng:NextNumber(0, 6), Turn = rng:NextNumber(-260, 260), Width = bit.Size.X.Offset })
		end
	end

	-- Never bigger than the screen, whatever is on the card.
	local function fitScreen(): number
		local size = root.AbsoluteSize - Vector2.new(0, 200)
		local height = math.max(card.AbsoluteSize.Y / math.max(fit.Scale, 0.01), 1) + 70
		return math.clamp(math.min(size.X / 500, size.Y / height), 0.45, 1.15)
	end
	local start = os.clock()
	self._connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		local grow = 1
		if not calm then
			-- Springs up a little past its size and settles.
			local a = math.clamp(t / 0.45, 0, 1) - 1
			grow = 1 + 2.4 * a ^ 3 + 1.4 * a ^ 2
			rays.Rotation = t * 14
			edgeColor.Rotation = t * 70 % 360
			title.Rotation = 1.5 * math.sin(t * 2.4)
		end
		fit.Scale = math.max(0.01, fitScreen() * grow)
		for _, p in paper do
			local y = p.Y + p.Speed * t
			if t < 9 then
				y = (y + 0.1) % 1.25 - 0.1 -- round again for a while, then the last ones fall away
				if p.Y + p.Speed * t < -0.1 then
					y = p.Y + p.Speed * t
				end
			else
				y = p.Frame.Position.Y.Scale + p.Speed / 60
			end
			p.Frame.Position = UDim2.fromScale(p.X + p.Sway * math.sin(t * 2.3 + p.Phase), y)
			p.Frame.Rotation = p.Turn * t
			p.Frame.Size = UDim2.fromOffset(math.max(2, p.Width * math.abs(math.cos(t * 3 + p.Phase))), p.Frame.Size.Y.Offset)
		end
	end)
	return self
end

-- The next-fight button and its "auto" switch. Counting down, the button fills up and says how long is left; pressing
-- it goes at once, and turning the switch off (or Continue) stops it.
function VictoryCard:_next(nextFight: any, content: Instance, go: TextButton, word: TextLabel)
	local on = nextFight.Auto == true
	local running, count = false, 0
	local fillClip = make("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromScale(0, 1), ZIndex = 4, Parent = go })
	local fill = make("Frame", { BackgroundColor3 = WHITE, BackgroundTransparency = 0.72, BorderSizePixel = 0, Size = UDim2.new(0, 252, 1, 0), ZIndex = 4, Parent = fillClip })
	corner(fill, 16)

	local row = make("TextButton", { Name = "Auto", AutoButtonColor = false, Text = "", BackgroundTransparency = 1, Size = UDim2.fromOffset(280, 30), LayoutOrder = 41, ZIndex = 4, Parent = content })
	local label = text({ Text = "Auto next fight", TextSize = 16, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(0.5, 34, 1, 0), ZIndex = 4, Parent = row })
	local track = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 46, 0.5, 0), Size = UDim2.fromOffset(46, 24), BorderSizePixel = 0, ZIndex = 4, Parent = row })
	corner(track, 12)
	local knob = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 5, Parent = track })
	corner(knob, 9)
	local function draw()
		label.TextColor3 = if on then WHITE else rgb(186, 188, 220)
		track.BackgroundColor3 = if on then rgb(52, 200, 110) else rgb(70, 66, 110)
		knob.Position = UDim2.new(0, if on then 25 else 3, 0.5, 0)
	end
	draw()

	local function run()
		if running then
			return
		end
		running = true
		count += 1
		fillClip.Size = UDim2.fromScale(0, 1)
		word.Text = nextFight.Busy
		local ok, err = nextFight.Run()
		if ok or self.Root.Parent == nil then
			return
		end
		running = false
		word.Text = nextFight.Text
		label.Text = if string.find(tostring(err), "Incomplete:", 1, true) then "Your robot is missing a part" else "Couldn't start it. Try again"
		label.TextColor3 = rgb(255, 190, 120)
	end
	local function countDown()
		count += 1
		local mine = count
		local start = os.clock()
		while mine == count and self.Root.Parent do
			local left = nextFight.Seconds - (os.clock() - start)
			if left <= 0 then
				run()
				return
			end
			word.Text = nextFight.Text .. "  ·  " .. math.ceil(left)
			fillClip.Size = UDim2.fromScale(1 - left / nextFight.Seconds, 1)
			task.wait()
		end
	end
	go.Activated:Connect(run)
	row.Activated:Connect(function()
		if running then
			return
		end
		on = not on
		nextFight.SetAuto(on)
		label.Text = "Auto next fight"
		draw()
		if on then
			task.spawn(countDown)
		else
			count += 1
			fillClip.Size = UDim2.fromScale(0, 1)
			word.Text = nextFight.Text
		end
	end)
	if on then
		task.spawn(countDown)
	end
end

function VictoryCard:ShowRewards(rewards: any, limited: boolean?)
	if self._paid or self.Root.Parent == nil then
		return
	end
	self._paid = true
	local list = {}
	for _, currency in CURRENCIES do
		local amount = type(rewards) == "table" and rewards[currency.Id]
		if type(amount) == "number" and amount > 0 then
			table.insert(list, { Currency = currency, Amount = amount })
		end
	end
	if #list == 0 then
		if limited then
			self._rewards.Visible = true
			text({ Text = "You reached today's limit for paid fights", TextSize = 15, TextColor3 = rgb(255, 210, 130), Size = UDim2.new(1, 0, 0, 20), ZIndex = 4, Parent = self._rewards })
		end
		return
	end
	self._rewards.Visible = true
	for i, entry in list do
		local currency = entry.Currency
		local chip = make("Frame", { BackgroundColor3 = rgb(10, 8, 26), BackgroundTransparency = 0.25, Size = UDim2.fromOffset(if #list > 2 then 126 else 190, 54), LayoutOrder = i, Parent = self._rewards })
		corner(chip, 14)
		make("UIStroke", { Color = currency.Color, Thickness = 2, Parent = chip })
		local left = 14
		if VictoryCard.Icon then
			VictoryCard.Icon({ Size = 32, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 11, 0.5, 0), ZIndex = 5, Parent = chip }, currency.Id)
			left = 51
		end
		local number = text({ Text = "+0", Font = Enum.Font.GothamBlack, TextSize = 22, TextColor3 = currency.Color, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(left, 7), Size = UDim2.new(1, -left - 6, 0, 24), ZIndex = 4, Parent = chip })
		text({ Text = currency.Name, TextSize = 12, TextColor3 = rgb(196, 198, 226), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(left, 31), Size = UDim2.new(1, -left - 6, 0, 14), ZIndex = 4, Parent = chip })
		pop(chip, 0.35 + i * 0.15, 1.6, self._calm)
		task.spawn(function()
			local started = os.clock() + (if self._calm then -1 else 0.45 + i * 0.15)
			while number.Parent do
				local a = math.clamp((os.clock() - started) / 0.7, 0, 1)
				number.Text = "+" .. string.reverse((string.gsub(string.reverse(tostring(math.floor(entry.Amount * a + 0.5))), "(%d%d%d)(%f[%d])", "%1,%2")))
				if a >= 1 then
					break
				end
				task.wait()
			end
		end)
	end
end

function VictoryCard:Destroy()
	self._connection:Disconnect()
	self.Root:Destroy()
end

return VictoryCard