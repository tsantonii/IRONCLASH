--!strict
--[[
	CraftCosmetics: the Cosmetics tab of the Craft screen
	Owner: Person 3 (World, UI and Events), crates and ownership from Person 4 (Progression.CosmeticService)

	Three crates (emotes, KO finishers, victory cutscenes), each opened with Credits, with every chance shown before
	buying. The same page is the wardrobe: every cosmetic there is, performed by your own robot, with where it comes
	from, and a button to use it. Nothing here changes a fight.
	The spinning names before a result are only for show and never stop on anything but the real one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local CosmeticData = require(script.Parent.Parent.Lib.CosmeticData)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local Cosmetics = require(ReplicatedStorage.Config.Cosmetics) :: any
local Achievements = require(ReplicatedStorage.Config.Achievements) :: any
local Store = require(ReplicatedStorage.Config.Store) :: any
local Currencies = require(ReplicatedStorage.Config.Currencies)

local Theme = Ui.Theme
local P = Ui.P

local CraftCosmetics = {}

local SPIN_STEPS = 14
local KINDS = {
	{ Kind = "Emote", Crate = "EmoteCrate", Text = "💃  Emotes" },
	{ Kind = "KO", Crate = "KnockoutCrate", Text = "🥊  KO finishers" },
	{ Kind = "Victory", Crate = "SpotlightCrate", Text = "🎬  Victory scenes" },
}
local page = 1
local rolling = false

-- Which achievement gives a cosmetic.
local BOOK: { [string]: string } = {}
for _, a in Achievements.List do
	for _, r in a.Rewards do
		if r.Kind == "Cosmetic" then
			BOOK[r.Id] = a.DisplayName
		end
	end
end

local function percentText(p: number): string
	local text = string.gsub(string.format("%.2f", p), "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text .. "%"
end

function CraftCosmetics.Render(card: Frame, root: Frame, manager: any)
	for _, c in card:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local info = KINDS[page]
	local crate = Cosmetics.Crates[info.Crate]
	local ids = Cosmetics.ofKind(info.Kind)
	local currency = Currencies.Info[Cosmetics.Currency].DisplayName
	local selected: string = Cosmetics.Default[info.Kind] or ids[1]
	local message: string? = nil -- what the last opening gave
	local complete = false

	-- Which kind.
	local kinds = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), Parent = card })
	Ui.list(kinds, Enum.FillDirection.Horizontal, 8)
	for i, k in KINDS do
		local b = Ui.button({ Text = k.Text, TextSize = Theme.TextSize.Small + 2, Size = UDim2.fromOffset(170, 36), LayoutOrder = i, Parent = kinds }, if i == page then "Primary" else "Ghost")
		b.Activated:Connect(function()
			if page ~= i and not rolling then
				page = i
				CraftCosmetics.Render(card, root, manager)
			end
		end)
	end
	Ui.label({ Text = "Only for show: no advantage in fights", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromOffset(545, 10), Size = UDim2.new(1, -545, 0, 0), Parent = card })

	-- Left: your robot performing the selected one, and what to do with it.
	local left = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 46), Size = UDim2.new(0.42, -8, 1, -46), Parent = card })
	local below = if info.Kind == "Emote" then 196 else 134
	local show, _, setShow = PartIcon.robot({ Size = UDim2.new(1, 0, 1, -below), Parent = left }, GameData.GetActiveVisual(), { Turn = false, Angle = 0.3, Show = selected, Color = P.EnergyPurple })
	Ui.stroke(show, P.Steel600, 1.5)
	local name = Ui.label({ Text = "", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -below + 6), Parent = left })
	local about = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -below + 34), Parent = left })
	local actions = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, if info.Kind == "Emote" then 112 else 48), Parent = left })

	-- Right: the crate, then everything there is.
	local right = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 46), Size = UDim2.new(0.58, 0, 1, -46), Parent = card })
	local box = Ui.make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 96), Parent = right })
	Ui.corner(box, 10)
	Ui.stroke(box, P.EnergyPurple, 1.5, 0.35)
	Ui.gradient(box, { P.Steel800:Lerp(P.EnergyPurple, 0.4), P.Steel800 }, false, 15)
	Ui.label({ Text = crate.Icon, TextSize = 44, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(6, 20), Size = UDim2.fromOffset(64, 0), Parent = box })
	Ui.label({ Text = crate.DisplayName, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, Position = UDim2.fromOffset(78, 8), Size = UDim2.new(1, -250, 0, 0), Parent = box })
	local rules = Ui.label({ Text = crate.Description, TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Steel400, Position = UDim2.fromOffset(78, 34), Size = UDim2.new(1, -254, 0, 0), Parent = box })
	local open = Ui.button({ Text = "Loading...", Font = Theme.Fonts.Display, TextSize = 18, Sound = "", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(156, 68), Parent = box }, "Accent")
	local list = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 104), Size = UDim2.new(1, 0, 1, -104), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = right })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 3), PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 6), Parent = list })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.25, -8, 0, 104), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })

	local function act(reply: any)
		if reply.ok then
			CosmeticData.Set(reply.Value)
		elseif show.Parent then
			SoundKit.Play("Error")
			about.Text = GameData.ErrorText(reply.err)
		end
	end

	local function drawActions(state: any)
		actions:ClearAllChildren()
		local entry = Cosmetics.List[selected]
		local function big(text: string, kind: string, fn: (() -> ())?)
			local b = Ui.button({ Text = text, Font = Theme.Fonts.Display, TextSize = 17, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 48), Parent = actions }, kind)
			if fn then
				b.Activated:Connect(fn)
			end
		end
		if state.Owned[selected] ~= true then
			if entry.Source == "Pass" then
				local pass = Store.Passes[entry.Pass]
				if pass and pass.Id ~= 0 then
					big("GET THE " .. string.upper(pass.DisplayName), "Primary", function()
						manager.Open("Store")
					end)
				else
					big("EXCLUSIVE · COMING SOON", "Ghost")
				end
			elseif entry.Source == "Achievement" then
				big("EARN IT IN THE ACHIEVEMENT BOOK", "Primary", function()
					manager.Open("Achievements")
				end)
			else
				big("FIND IT IN THE " .. string.upper(crate.DisplayName), "Ghost")
			end
		elseif info.Kind ~= "Emote" then
			local on = state.Equipped[info.Kind] == selected
			local id = selected
			big(if on then "USING THIS ONE ✓" else "USE THIS ONE", if on then "Ghost" else "Primary", if on then nil else function()
				act(ProgressionClient.EquipCosmetic(id))
			end)
		else
			-- The wheel: press a slot to put this emote there, or take it off.
			Ui.label({ Text = "YOUR EMOTE WHEEL · press a slot to put this one on it", Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Parent = actions })
			for slot = 1, Cosmetics.WheelSlots do
				local on = state.Wheel[slot]
				local mine = on == selected
				local id = selected
				local col, line = (slot - 1) % 4, (slot - 1) // 4
				local b = Ui.button({
					Text = if on ~= "" then Cosmetics.List[on].Icon .. " " .. Cosmetics.List[on].DisplayName else tostring(slot),
					TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.new(col / 4, 2, 0, 22 + line * 46), Size = UDim2.new(0.25, -4, 0, 42), Parent = actions,
				}, if mine then "Primary" else "Ghost")
				b.Activated:Connect(function()
					act(ProgressionClient.SetEmoteSlot(slot, if mine then nil else id))
				end)
			end
		end
	end

	local function draw()
		local state = CosmeticData.Get()
		if state == nil or rolling then
			return
		end
		local view: any = nil
		for _, c in state.Crates do
			if c.Id == info.Crate then
				view = c
			end
		end
		local percent: { [string]: number } = {}
		for _, o in view.Odds do
			percent[o.Id] = o.Percent
		end
		complete = view.Complete
		rules.Text = if complete
			then "You have everything this crate holds!"
			elseif view.UntilNew == 0 then "Your next one is new for sure. The chances below are exact."
			else string.format("One you already have pays %d %s back. After %d more like that, the next is new for sure. Exact chances below.", view.Refund, currency, view.UntilNew)
		open.Text = if complete then "ALL FOUND ✓" else "OPEN\n" .. Ui.formatNumber(view.Cost) .. " " .. currency

		for _, c in list:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		for i, id in ids do
			local entry = Cosmetics.List[id]
			local owned = state.Owned[id] == true
			local rarity = Theme.GetRarity(entry.Rarity)
			local using = state.Equipped[info.Kind] == id or (info.Kind == "Emote" and table.find(state.Wheel, id) ~= nil)
			local tile = Ui.make("TextButton", { AutoButtonColor = false, Text = "", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, LayoutOrder = i, Parent = list })
			Ui.corner(tile, 8)
			Ui.gradient(tile, { P.Steel700:Lerp(rarity.Color, if owned then 0.42 else 0.12), P.Steel900 }, false, 90)
			Ui.stroke(tile, if id == selected then P.White else rarity.Color, if id == selected then 2.5 else 1.5, if owned or id == selected then 0 else 0.6)
			Ui.label({ Text = entry.Icon, TextSize = 32, TextTransparency = if owned then 0 else 0.45, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 10), Parent = tile })
			Ui.label({ Text = entry.DisplayName, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small - 1, TextColor3 = if owned then P.White else P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(4, 50), Size = UDim2.new(1, -8, 0, 0), Parent = tile })
			local chance = percent[id] and percentText(percent[id])
			local status = ""
			if using then
				status = "IN USE" .. (if chance then " · " .. chance else "")
			elseif owned then
				status = "OWNED" .. (if chance then " · " .. chance else "")
			elseif chance then
				status = chance
			elseif entry.Source == "Pass" then
				status = "EXCLUSIVE"
			elseif entry.Source == "Achievement" then
				status = "ACHIEVEMENT"
			end
			Ui.label({
				Text = status, Font = Theme.Fonts.Display, TextSize = 11,
				TextColor3 = if using then P.SuccessGreen elseif entry.Source == "Pass" then P.Gold else rarity.Color:Lerp(Color3.new(1, 1, 1), 0.25),
				TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -6), Parent = tile,
			})
			Ui.sounds(tile)
			tile.Activated:Connect(function()
				if not rolling then
					selected = id
					message = nil
					setShow(id)
					draw()
				end
			end)
		end

		local entry = Cosmetics.List[selected]
		name.Text = string.upper(entry.DisplayName)
		name.TextColor3 = Theme.GetRarity(entry.Rarity).Color:Lerp(Color3.new(1, 1, 1), 0.2)
		about.Text = message or (entry.Description .. "\n" .. entry.Rarity .. (if BOOK[selected] then " · from “" .. BOOK[selected] .. "”" else ""))
		drawActions(state)
	end

	open.Activated:Connect(function()
		if rolling or complete or CosmeticData.Get() == nil then
			return
		end
		rolling = true
		local reply = ProgressionClient.OpenCosmeticCrate(info.Crate)
		if reply.ok then
			local won = reply.Value
			about.Text = ""
			local pool = Cosmetics.odds(info.Crate, {}, false)
			for step = 1, SPIN_STEPS do
				if not show.Parent then
					break
				end
				name.TextColor3 = P.Steel400
				name.Text = string.upper(Cosmetics.List[pool[(step - 1) % #pool + 1].Id].DisplayName)
				task.wait(0.03 + 0.09 * (step / SPIN_STEPS) ^ 2)
			end
			selected = won.Id
			message = if won.New then "NEW! " .. Cosmetics.List[won.Id].Description else string.format("You already have this one: %d %s back.", won.Refund, currency)
			rolling = false
			SoundKit.Play(if won.New then "Announce" else "Click")
			if show.Parent then
				setShow(won.Id)
			end
			CosmeticData.Set(won.State)
		else
			rolling = false
			SoundKit.Play("Error")
			if show.Parent then
				about.Text = GameData.ErrorText(reply.err, Cosmetics.Currency)
			end
		end
	end)

	local connection = CosmeticData.Changed:Connect(draw)
	show.Destroying:Connect(function()
		connection:Disconnect()
	end)
	draw()
	task.spawn(function()
		local state, err = CosmeticData.Load()
		if state == nil and show.Parent then
			open.Text = "Not available"
			about.Text = GameData.ErrorText(err)
		end
	end)
end

return CraftCosmetics
