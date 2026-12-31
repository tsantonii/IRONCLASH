--!strict
--[[
	Toast
	Owner: Person 3 (World, UI and Events)

	A short message at the foot of a panel ("Sold for (coin) 120"): it comes up, stays a moment and goes. Text may hold
	currency pictures (Components/CurrencyIcon.line).

	  local say = Toast.new(parent, { Bottom = 60 })     Bottom: how far above the parent's lower edge
	  say("You need {Scrap:20} more")                    a problem, with the error sound
	  say("Sold for {Credits:120}", true)                good news, silent
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local CurrencyIcon = require(script.Parent.CurrencyIcon)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)

local Theme = Ui.Theme
local P = Ui.P

local Toast = {}

local SECONDS = 2.6

function Toast.new(parent: GuiObject, options: { Bottom: number? }?): (string, boolean?) -> ()
	local rest = UDim2.new(0.5, 0, 1, -(if options and options.Bottom then options.Bottom else 8))
	local box: Frame = Ui.make("Frame", {
		Name = "Toast", AnchorPoint = Vector2.new(0.5, 1), Position = rest, Size = UDim2.new(1, -16, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = P.Steel900, BorderSizePixel = 0, Visible = false, ZIndex = 30, Parent = parent,
	})
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(460, 200), Parent = box })
	Ui.corner(box, 10)
	local edge = Ui.stroke(box, P.NeonOrange, 2)
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = box })
	local line = CurrencyIcon.line({ Font = Theme.Fonts.Heading, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 31, Parent = box }, "")
	local run = 0
	return function(text: string, good: boolean?)
		run += 1
		local mine = run
		if text == "" then
			box.Visible = false
			return
		end
		if not good then
			SoundKit.Play("Error")
		end
		CurrencyIcon.setLine(line, text)
		edge.Color = if good then P.SuccessGreen else P.NeonOrange
		box.Visible = true
		box.Position = rest + UDim2.fromOffset(0, 10)
		Ui.tween(box, Theme.TweenFast, { Position = rest })
		task.delay(SECONDS, function()
			if mine == run then
				box.Visible = false
			end
		end)
	end
end

return Toast
