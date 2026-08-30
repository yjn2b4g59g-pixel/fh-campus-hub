--!nonstrict
-- Kurze Meldungen unten links. Neueste oben, alte laufen nach unten raus.

local TweenService = game:GetService("TweenService")
local Theme = require(script.Parent.Theme)

local Toasts = {}

local COLORS = {
	info = Theme.Colors.PanelLight,
	good = Theme.Colors.Accent,
	warn = Theme.Colors.Warning,
}

function Toasts.create(parent: ScreenGui)
	local container = Theme.frame({
		Name = "Toasts",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.fromOffset(320, 240),
		BackgroundTransparency = 1,
		Parent = parent,
	})

	local layout = Instance.new("UIListLayout")
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = container

	local counter = 0

	return {
		show = function(message: string, kind: string?)
			counter += 1

			local color = COLORS[kind or "info"] or COLORS.info

			local toast = Theme.frame({
				Name = "Toast" .. counter,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = Theme.Colors.Background,
				BackgroundTransparency = 0.08,
				LayoutOrder = counter,
				Parent = container,
			})
			Theme.corner(toast, 10)
			Theme.stroke(toast, color, 1.5)
			Theme.padding(toast, 10)

			Theme.label({
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				TextSize = 15,
				TextColor3 = color,
				Font = Theme.Fonts.Bold,
				Text = message,
				Parent = toast,
			})

			task.delay(4.5, function()
				if not toast.Parent then
					return
				end
				TweenService:Create(toast, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
				task.wait(0.35)
				toast:Destroy()
			end)
		end,
	}
end

return Toasts
