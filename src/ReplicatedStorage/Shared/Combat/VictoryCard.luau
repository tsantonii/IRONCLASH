--!strict
-- VictoryCard
-- Owner: Person 2 (Combat). Client-only: the card at the end of a fight. It says who won, what the fight paid (each
-- amount with its currency's picture), how it went, and has one big button: the next fight when there is one, else
-- Continue.
--
--   local card = VictoryCard.new(screenGui, info, onClose)
--     info = { Kind = "Win" | "Loss" | "Draw" | "Watch", Title, Lines = { string }, Stats = { { Name, Value } },
--              Calm (Reduced Motion: nothing falls or bounces),
--              Next? = { Text, Busy, Run = () -> (ok, err?), Auto, Seconds, SetAuto = (on) -> () } }
--              Next: a button for the next fight, and a switch that starts it by itself after Seconds
--   card:ShowRewards(rewards, limited?)   { [currency] = amount }: what the fight paid; may come later
--   VictoryCard.Icon = function(props, currency) -> GuiObject   set by the UI (CurrencyIcon.new); without it words are used
--
-- The tutorial finds "Result", "Rewards" and "Continue" by name, and asks for free space above the card with the
-- attribute TopRoom (pixels) on "Result".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Config.World.Theme) :: any
local P = Theme.Palette

local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local CENTER = Vector2.new(0.5, 0.5)
local WIDTH, PAD, GAP = 520, 22, 14

local VictoryCard = {}
VictoryCard.__index = VictoryCard
VictoryCard.Icon = nil :: ((props: { [string]: any }, currency: string) -> GuiObject)?

local LOOKS: { [string]: any } = {
	Win = { Icon = "🏆", Color = P.Gold },
	Loss = { Icon = "🔧", Color = rgb(120, 170, 255) },
	Draw = { Icon = "🤝", Color = rgb(110, 225, 215) },
	Watch = { Icon = "🥊", Color = P.Gold },
}
local CONFETTI = { P.Gold, P.ElectricBlue, P.NeonOrange, P.SuccessGreen }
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

local function text(props: { [string]: any }): TextLabel
	local merged: { [string]: any } = { BackgroundTransparency = 1, Font = Theme.Fonts.Heading, TextColor3 = P.White, TextSize = 17 }
	for k, v in props do
		merged[k] = v
	end
	return make("TextLabel", merged)
end

-- One line of text that shrinks when it is long, so the card's height is always known. The limit is in real pixels:
-- _layout multiplies it (the attribute Most) by the card's scale.
local function line(props: { [string]: any }, most: number): TextLabel
	local label = text(props)
	label.TextScaled = true
	make("UITextSizeConstraint", { MaxTextSize = most, Parent = label }):SetAttribute("Most", most)
	return label
end

local function commas(n: number): string
	local grouped = string.reverse((string.gsub(string.reverse(tostring(n)), "(%d%d%d)", "%1,")))
	return (string.gsub(grouped, "^,", ""))
end

function VictoryCard.new(gui: Instance, info: any, onClose: () -> ())
	local self = setmetatable({}, VictoryCard)
	local look = LOOKS[info.Kind] or LOOKS.Watch
	local calm = info.Calm == true
	self._calm = calm
	self._height = PAD * 2 - GAP
	local root = make("Frame", { Name = "Result", Active = true, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, 200), Position = UDim2.fromOffset(0, -100), ZIndex = 10, ClipsDescendants = true, Parent = gui })
	self.Root = root
	TweenService:Create(root, TweenInfo.new(0.25), { BackgroundTransparency = 0.45 }):Play()

	local card = make("Frame", { Name = "Card", AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(WIDTH, 100), BackgroundColor3 = P.Steel900, BorderSizePixel = 0, ZIndex = 3, Parent = root })
	self._card = card
	corner(card, 16)
	make("UIStroke", { Color = look.Color, Thickness = 3, Parent = card })
	make("UIPadding", { PaddingTop = UDim.new(0, PAD), PaddingBottom = UDim.new(0, PAD), PaddingLeft = UDim.new(0, PAD), PaddingRight = UDim.new(0, PAD), Parent = card })
	make("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, GAP), Parent = card })
	self._fit = make("UIScale", { Parent = card })

	-- Everything on the card is a row of a known height.
	local function row(name: string, height: number, order: number, class: string?): any
		self._height += height + GAP
		return make(class or "Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height), LayoutOrder = order, Parent = card })
	end
	self._row = row

	line({ Text = look.Icon .. " " .. info.Title, Font = Theme.Fonts.Display, TextColor3 = look.Color, Size = UDim2.fromScale(1, 1), Parent = row("Title", 50, 1) }, 44)
	for i, words in info.Lines do
		line({ Text = words, Font = Theme.Fonts.Body, Size = UDim2.fromScale(1, 1), Parent = row("Line" .. i, 21, 1 + i) }, 17)
	end

	if #info.Stats > 0 then
		local stats = row("Stats", 54, 30)
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalFlex = Enum.UIFlexAlignment.Fill, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = stats })
		for i, stat in info.Stats do
			local tile = make("Frame", { BackgroundColor3 = P.Steel800, BorderSizePixel = 0, Size = UDim2.new(0, 60, 1, 0), LayoutOrder = i, Parent = stats })
			corner(tile, 10)
			text({ Text = stat.Value, Font = Theme.Fonts.Display, TextSize = 20, Position = UDim2.fromOffset(0, 7), Size = UDim2.new(1, 0, 0, 22), Parent = tile })
			text({ Text = stat.Name, Font = Theme.Fonts.Body, TextSize = 14, TextColor3 = P.Steel400:Lerp(WHITE, 0.3), Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 16), Parent = tile })
		end
	end

	local buttons = row("Buttons", 58, 40)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12), Parent = buttons })
	local function button(name: string, label: string, width: number, order: number, main: boolean): (TextButton, TextLabel)
		local color = if main then P.NeonOrange else P.Steel700
		local b = make("TextButton", { Name = name, AutoButtonColor = false, BackgroundColor3 = color, Size = UDim2.new(0, width, 1, 0), LayoutOrder = order, Text = "", Parent = buttons })
		corner(b, 10)
		make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = color:Lerp(WHITE, 0.25), Thickness = 1.5, Parent = b })
		local word = text({ Text = label, Font = Theme.Fonts.Display, TextSize = if main then 21 else 17, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = b })
		b.MouseEnter:Connect(function()
			TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = color:Lerp(WHITE, 0.12) }):Play()
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = color }):Play()
		end)
		return b, word
	end
	if info.Next then
		button("Continue", "Continue", 150, 1, false).Activated:Connect(onClose)
		self:_next(info.Next, button("Next", info.Next.Text, 314, 2, true))
	else
		button("Continue", "Continue", 300, 1, true).Activated:Connect(onClose)
	end

	self._sized = root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_layout()
	end)
	root:GetAttributeChangedSignal("TopRoom"):Connect(function()
		self:_layout()
	end)
	self:_layout()
	if not calm then
		local size = self._fit.Scale
		self._fit.Scale = size * 0.85
		self._grow = TweenService:Create(self._fit, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = size })
		self._grow:Play()
		if info.Kind == "Win" then
			self:_confetti()
		end
	end
	return self
end

-- As big as reads well, never bigger than the screen, whatever is on the card.
function VictoryCard:_layout()
	local top = self.Root:GetAttribute("TopRoom") or 0
	local size = self.Root.AbsoluteSize - Vector2.new(0, 200 + top)
	self._card.Size = UDim2.fromOffset(WIDTH, self._height)
	self._card.Position = UDim2.new(0.5, 0, 0.5, top / 2)
	if self._grow then
		self._grow:Cancel()
	end
	if size.Y > 0 then
		local scale = math.clamp(math.min(size.X / (WIDTH + 40), size.Y / (self._height + 24), size.Y / 640), 0.5, 1.5)
		if size.Y < 640 then -- a small screen: as big as fits
			scale = math.clamp(math.min(size.X / (WIDTH + 40), size.Y / (self._height + 24)), 0.5, 1)
		end
		self._fit.Scale = scale
		for _, limit in self._card:GetDescendants() do
			if limit:IsA("UITextSizeConstraint") then
				limit.MaxTextSize = math.max(1, math.floor(limit:GetAttribute("Most") * scale))
			end
		end
	end
end

-- One small burst of paper from behind the card.
function VictoryCard:_confetti()
	local rng = Random.new()
	for i = 1, 26 do
		local side = if i % 2 == 0 then 1 else -1
		local bit = make("Frame", { AnchorPoint = CENTER, BackgroundColor3 = CONFETTI[i % #CONFETTI + 1], BorderSizePixel = 0, Position = UDim2.new(0.5, side * 220, 0.5, -60), Size = UDim2.fromOffset(9, 14), Rotation = rng:NextInteger(0, 180), ZIndex = 1, Parent = self.Root })
		local up = UDim2.new(0.5, side * rng:NextInteger(250, 520), 0.5, -rng:NextInteger(60, 280))
		local rise = TweenService:Create(bit, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = up, Rotation = rng:NextInteger(-200, 200) })
		rise.Completed:Once(function()
			TweenService:Create(bit, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = up + UDim2.fromOffset(side * 30, 340), BackgroundTransparency = 1 }):Play()
		end)
		rise:Play()
		task.delay(1.7, bit.Destroy, bit)
	end
end

-- The next-fight button and its "auto" switch. Counting down, the button fills up and says how long is left; pressing
-- it goes at once, and turning the switch off (or Continue) stops it.
function VictoryCard:_next(nextFight: any, go: TextButton, word: TextLabel)
	local on = nextFight.Auto == true
	local running, count = false, 0
	local fill = make("Frame", { BackgroundColor3 = WHITE, BackgroundTransparency = 0.75, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 2, Parent = go })
	corner(fill, 10)

	local row = self._row("Auto", 44, 41, "TextButton")
	row.AutoButtonColor, row.Text = false, ""
	local label = text({ Text = "Auto next fight", TextSize = 16, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(0.5, 34, 1, 0), Parent = row })
	local track = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 46, 0.5, 0), Size = UDim2.fromOffset(52, 28), BorderSizePixel = 0, Parent = row })
	corner(track, 14)
	local knob = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2, Parent = track })
	corner(knob, 11)
	local function draw()
		label.TextColor3 = if on then P.White else P.Steel400:Lerp(WHITE, 0.3)
		track.BackgroundColor3 = if on then P.SuccessGreen else P.Steel600
		knob.Position = UDim2.new(0, if on then 27 else 3, 0.5, 0)
	end
	draw()

	local function run()
		if running then
			return
		end
		running = true
		count += 1
		fill.Size = UDim2.fromScale(0, 1)
		word.Text = nextFight.Busy
		local ok, err = nextFight.Run()
		if ok or self.Root.Parent == nil then
			return
		end
		running = false
		word.Text = nextFight.Text
		label.Text = if string.find(tostring(err), "Incomplete:", 1, true) then "Your robot is missing a part" else "Couldn't start it. Try again"
		label.TextColor3 = P.NeonOrange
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
			fill.Size = UDim2.fromScale(1 - left / nextFight.Seconds, 1)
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
			fill.Size = UDim2.fromScale(0, 1)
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
			line({ Text = "You reached today's limit for paid fights", TextColor3 = P.Gold, Size = UDim2.fromScale(1, 1), Parent = self._row("Limit", 21, 20) }, 16)
			self:_layout()
		end
		return
	end
	local row = self._row("Rewards", 64, 20)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = row })
	local width = math.min(200, (WIDTH - PAD * 2 - 10 * (#list - 1)) / #list)
	for i, entry in list do
		local currency = entry.Currency
		local chip = make("Frame", { Name = currency.Id, BackgroundColor3 = P.Steel800, BorderSizePixel = 0, Size = UDim2.new(0, width, 1, 0), LayoutOrder = i, Parent = row })
		corner(chip, 12)
		make("UIStroke", { Color = currency.Color, Thickness = 2, Parent = chip })
		local left = 14
		if VictoryCard.Icon then
			local size = if #list > 3 then 26 else 38
			VictoryCard.Icon({ Size = size, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), ZIndex = 2, Parent = chip }, currency.Id)
			left = 10 + size + 8
		end
		local number = line({ Text = "+0", Font = Theme.Fonts.Display, TextColor3 = currency.Color:Lerp(WHITE, 0.2), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(left, 9), Size = UDim2.new(1, -left - 6, 0, 26), Parent = chip }, 25)
		line({ Text = currency.Name, Font = Theme.Fonts.Body, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(left, 37), Size = UDim2.new(1, -left - 6, 0, 16), Parent = chip }, 14)
		task.spawn(function()
			local started = os.clock()
			while number.Parent do
				local a = if self._calm then 1 else math.clamp((os.clock() - started) / 0.6, 0, 1)
				number.Text = "+" .. commas(math.floor(entry.Amount * a + 0.5))
				if a >= 1 then
					break
				end
				task.wait()
			end
		end)
	end
	self:_layout()
end

function VictoryCard:Destroy()
	self._sized:Disconnect()
	self.Root:Destroy()
end

return VictoryCard