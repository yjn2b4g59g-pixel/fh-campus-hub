--!nonstrict
--[[
	Hud
	Kopfzeile: Kontostand, Einkommen, aktive Multiplikatoren und ein
	Fortschrittsbalken auf den naechsten Kauf. Der Balken ist absichtlich das
	groesste Element -- er beantwortet die Frage "wie lange noch".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Format = require(ReplicatedStorage.Shared.Format)
local Theme = require(script.Parent.Theme)

local Hud = {}
Hud.__index = Hud

export type Hud = typeof(setmetatable({} :: any, Hud))

function Hud.create(parent: ScreenGui): Hud
	local self = setmetatable({}, Hud)

	local root = Theme.frame({
		Name = "Hud",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.new(1, -24, 0, 118),
		BackgroundTransparency = 1,
		Parent = parent,
	})

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(560, math.huge)
	sizeConstraint.Parent = root

	local card = Theme.frame({
		Name = "Card",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Colors.Background,
		BackgroundTransparency = 0.1,
		Parent = root,
	})
	Theme.corner(card, 14)
	Theme.stroke(card, Theme.Colors.PanelLight)
	Theme.padding(card, 12)

	self.Cash = Theme.label({
		Name = "Cash",
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(0.6, 0, 0, 34),
		Font = Theme.Fonts.Bold,
		TextSize = 30,
		Text = "$0",
		Parent = card,
	})

	self.Income = Theme.label({
		Name = "Income",
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(0.6, 0, 0, 18),
		TextSize = 15,
		TextColor3 = Theme.Colors.TextDim,
		Text = "$0 / Sek.",
		Parent = card,
	})

	self.Multiplier = Theme.label({
		Name = "Multiplier",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 2),
		Size = UDim2.new(0.4, 0, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Theme.Fonts.Bold,
		TextSize = 20,
		TextColor3 = Theme.Colors.Accent,
		Text = "x1.00",
		Parent = card,
	})

	self.Rebirths = Theme.label({
		Name = "Rebirths",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 30),
		Size = UDim2.new(0.4, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextSize = 14,
		TextColor3 = Theme.Colors.Rebirth,
		Text = "Rebirths: 0",
		Parent = card,
	})

	-- Fortschritt auf den naechsten Kauf
	self.GoalLabel = Theme.label({
		Name = "GoalLabel",
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 0, 16),
		TextSize = 14,
		TextColor3 = Theme.Colors.TextDim,
		Text = "Naechstes Ziel",
		Parent = card,
	})

	local track = Theme.frame({
		Name = "Track",
		Position = UDim2.fromOffset(0, 78),
		Size = UDim2.new(1, 0, 0, 10),
		BackgroundColor3 = Theme.Colors.PanelLight,
		Parent = card,
	})
	Theme.corner(track, 5)

	self.Fill = Theme.frame({
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Colors.Accent,
		Parent = track,
	})
	Theme.corner(self.Fill, 5)

	-- Boost-Chips
	self.Boosts = Theme.frame({
		Name = "Boosts",
		Position = UDim2.fromOffset(0, 92),
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Parent = card,
	})

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = self.Boosts

	return self
end

local function chip(parent: Frame, label: string, color: Color3): Frame
	local frame = Theme.frame({
		Name = label,
		Size = UDim2.fromOffset(10, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = color,
		BackgroundTransparency = 0.75,
		Parent = parent,
	})
	Theme.corner(frame, 6)

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = frame

	Theme.label({
		Name = "Text",
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 13,
		Font = Theme.Fonts.Bold,
		TextColor3 = color,
		Text = label,
		Parent = frame,
	})

	return frame
end

function Hud.update(self: Hud, state: any)
	self.Cash.Text = Format.cash(state.Cash)
	self.Income.Text = string.format("%s / Sek.  ·  %d/%d Gebaeude", Format.cash(state.IncomePerSecond), state.OwnedCount, state.TotalBuyables)
	self.Multiplier.Text = string.format("x%.2f", state.Multiplier)
	self.Rebirths.Text = string.format("Rebirths: %d", state.Rebirths)

	if state.Next then
		local ratio = math.clamp(state.Cash / math.max(1, state.Next.Cost), 0, 1)
		self.GoalLabel.Text = string.format(
			"Naechstes: <b>%s</b>  ·  %s / %s",
			state.Next.Name,
			Format.cash(state.Cash),
			Format.cash(state.Next.Cost)
		)
		TweenService:Create(self.Fill, TweenInfo.new(0.35), { Size = UDim2.fromScale(ratio, 1) }):Play()
		self.Fill.BackgroundColor3 = if ratio >= 1 then Theme.Colors.Accent else Theme.Colors.AccentDark
	elseif state.RebirthUnlocked then
		local ratio = math.clamp(state.Cash / math.max(1, state.RebirthCost), 0, 1)
		self.GoalLabel.Text = string.format(
			"Alles gebaut. <b>Rebirth</b>  ·  %s / %s",
			Format.cash(state.Cash),
			Format.cash(state.RebirthCost)
		)
		TweenService:Create(self.Fill, TweenInfo.new(0.35), { Size = UDim2.fromScale(ratio, 1) }):Play()
		self.Fill.BackgroundColor3 = Theme.Colors.Rebirth
	else
		self.GoalLabel.Text = "Naechstes Ziel wird freigeschaltet ..."
	end

	-- Chips neu aufbauen: sind hoechstens eine Handvoll und aendern sich
	-- staendig, ein Diff lohnt hier nicht.
	self.Boosts:ClearAllChildren()
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = self.Boosts

	for _, boost in state.Boosts do
		chip(self.Boosts, string.format("%s x%g · %s", boost.Label, boost.Multiplier, Format.clock(boost.SecondsLeft)), Theme.Colors.Warning)
	end

	if not state.Rush.Active and state.Rush.SecondsLeft > 0 then
		chip(self.Boosts, string.format("Rush Hour in %s", Format.clock(state.Rush.SecondsLeft)), Theme.Colors.TextDim)
	end

	if state.Session.NextLabel ~= "" then
		chip(self.Boosts, string.format("%s-Bonus in %s", state.Session.NextLabel, Format.clock(state.Session.SecondsUntilNext)), Theme.Colors.Accent)
	end
end

return Hud
