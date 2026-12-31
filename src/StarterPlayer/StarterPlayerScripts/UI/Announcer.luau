--!strict
--[[
	Announcer
	Owner: Person 3 (World, UI and Events)

	Big banners that slide in from the top for weather changes, global events
	and seasons. Banners queue so two at once never overlap; one that waited too long is old news and is dropped.
	While a screen is open they come up small from the bottom, clear of its tabs.
	Subtitle can hold currency pictures: "+{Credits:1200}" (Components/CurrencyIcon.line).
]]

local Ui = require(script.Parent.Lib.Ui)
local CurrencyIcon = require(script.Parent.Components.CurrencyIcon)
local SoundKit = require(game:GetService("ReplicatedStorage").Shared.SoundKit)
local Theme = Ui.Theme
local P = Ui.P

local Announcer = {}

type Banner = { Title: string, Subtitle: string, Accent: Color3, Icon: string? }

local SECONDS = 3.5
local STALE = 8 -- seconds a banner may wait

local gui: ScreenGui
local queue: { { Banner: Banner, At: number } } = {}
local showing = false

function Announcer.Init()
	gui = Ui.screenGui("IRONCLASH_Announcements", 20)
	Ui.attachScale(gui)
end

local function screenOpen(): boolean
	local screens = gui.Parent and gui.Parent:FindFirstChild("IRONCLASH_Screens")
	local window = screens and screens:FindFirstChild("Window")
	return window ~= nil and (window :: GuiObject).Visible
end

local function showNext()
	while #queue > 0 and os.clock() - queue[1].At > STALE do
		table.remove(queue, 1)
	end
	if showing or #queue == 0 then
		return
	end
	showing = true
	SoundKit.Play("Announce")
	local b = (table.remove(queue, 1) :: any).Banner :: Banner
	local low = screenOpen()
	local edge = if low then 1 else 0

	local frame = Ui.panel({
		AnchorPoint = Vector2.new(0.5, edge),
		Position = UDim2.new(0.5, 0, edge, if low then 160 else -140),
		Size = UDim2.fromOffset(560, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = P.Steel900,
		Parent = gui,
	})
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(560, 400), Parent = frame })
	local stroke = frame:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color = b.Accent
	stroke.Thickness = 2.5
	stroke.Transparency = 0
	Ui.padding(frame, 14)
	Ui.list(frame, Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Center)

	Ui.label({
		Text = (if b.Icon then b.Icon .. "  " else "") .. string.upper(b.Title),
		Font = Theme.Fonts.Display,
		TextSize = Theme.TextSize.Heading + 4,
		TextColor3 = b.Accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 1,
		Parent = frame,
	})
	CurrencyIcon.line({
		TextSize = Theme.TextSize.Body,
		TextColor3 = P.White,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 2,
		Parent = frame,
	}, b.Subtitle)

	Ui.tween(frame, 0.45, { Position = UDim2.new(0.5, 0, edge, if low then -20 else 70) }, Enum.EasingStyle.Back)
	task.delay(SECONDS, function()
		local tw = Ui.tween(frame, 0.3, { Position = UDim2.new(0.5, 0, edge, if low then 180 else -160) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tw.Completed:Wait()
		frame:Destroy()
		showing = false
		showNext()
	end)
end

function Announcer.Show(banner: Banner)
	table.insert(queue, { Banner = banner, At = os.clock() })
	showNext()
end

return Announcer
