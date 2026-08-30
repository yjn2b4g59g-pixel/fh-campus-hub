--!nonstrict
-- Begruessung nach dem Wiedereinstieg. Zeigt auch, wie viel durch den
-- Deckel verloren ging -- das ist die Information, die zum frueheren
-- Zurueckkommen fuehrt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Format = require(ReplicatedStorage.Shared.Format)
local Theme = require(script.Parent.Theme)

local OfflinePopup = {}

function OfflinePopup.show(parent: ScreenGui, payload: any)
	local shade = Theme.frame({
		Name = "OfflineShade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		ZIndex = 20,
		Parent = parent,
	})
	TweenService:Create(shade, TweenInfo.new(0.25), { BackgroundTransparency = 0.45 }):Play()

	local card = Theme.frame({
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(360, 240),
		BackgroundColor3 = Theme.Colors.Background,
		ZIndex = 21,
		Parent = shade,
	})
	Theme.corner(card, 16)
	Theme.stroke(card, Theme.Colors.Accent, 2)
	Theme.padding(card, 20)

	Theme.label({
		Size = UDim2.new(1, 0, 0, 26),
		Font = Theme.Fonts.Bold,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "Willkommen zurueck",
		ZIndex = 21,
		Parent = card,
	})

	Theme.label({
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 14,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = string.format("Du warst %s weg", Format.duration(payload.AwaySeconds)),
		ZIndex = 21,
		Parent = card,
	})

	Theme.label({
		Position = UDim2.fromOffset(0, 66),
		Size = UDim2.new(1, 0, 0, 52),
		Font = Theme.Fonts.Bold,
		TextSize = 40,
		TextColor3 = Theme.Colors.Accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "+" .. Format.cash(payload.Amount),
		ZIndex = 21,
		Parent = card,
	})

	local note = if payload.Capped
		then string.format(
			"Dein Campus produziert offline nur %s weiter.\nDanach steht das Band still -- %s gingen verloren.",
			Format.duration(payload.CapSeconds),
			Format.duration(payload.AwaySeconds - payload.CountedSeconds)
		)
		else "Dein Campus hat die ganze Zeit weitergearbeitet."

	Theme.label({
		Position = UDim2.fromOffset(0, 124),
		Size = UDim2.new(1, 0, 0, 48),
		TextSize = 13,
		TextWrapped = true,
		TextColor3 = if payload.Capped then Theme.Colors.Warning else Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = note,
		ZIndex = 21,
		Parent = card,
	})

	local close = Theme.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 40),
		Text = "Weiter bauen",
		ZIndex = 21,
		Parent = card,
	})

	close.Activated:Connect(function()
		TweenService:Create(shade, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
		task.wait(0.2)
		shade:Destroy()
	end)
end

return OfflinePopup
