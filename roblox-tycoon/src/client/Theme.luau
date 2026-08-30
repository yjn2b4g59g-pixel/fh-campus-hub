--!strict
-- Farben und ein paar Bau-Helfer, damit die UI-Module nicht jedes Mal
-- dieselben zehn Properties setzen.

local Theme = {}

Theme.Colors = {
	Background = Color3.fromRGB(14, 18, 22),
	Panel = Color3.fromRGB(22, 28, 34),
	PanelLight = Color3.fromRGB(32, 40, 48),
	Accent = Color3.fromRGB(0, 190, 140),
	AccentDark = Color3.fromRGB(0, 120, 90),
	Warning = Color3.fromRGB(255, 176, 60),
	Danger = Color3.fromRGB(235, 92, 88),
	Rebirth = Color3.fromRGB(176, 108, 245),
	Shop = Color3.fromRGB(255, 205, 90),
	Text = Color3.fromRGB(238, 244, 248),
	TextDim = Color3.fromRGB(150, 164, 176),
}

Theme.Fonts = {
	Bold = Enum.Font.GothamBold,
	Medium = Enum.Font.GothamMedium,
	Regular = Enum.Font.Gotham,
}

function Theme.corner(parent: Instance, radius: number?): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 10)
	corner.Parent = parent
	return corner
end

function Theme.stroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Theme.Colors.PanelLight
	stroke.Thickness = thickness or 1
	stroke.Transparency = 0.35
	stroke.Parent = parent
	return stroke
end

function Theme.padding(parent: Instance, amount: number): UIPadding
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, amount)
	padding.PaddingBottom = UDim.new(0, amount)
	padding.PaddingLeft = UDim.new(0, amount)
	padding.PaddingRight = UDim.new(0, amount)
	padding.Parent = parent
	return padding
end

function Theme.new(className: string, props: { [string]: any }, children: { Instance }?): any
	local instance = Instance.new(className)

	-- Parent immer zuletzt: sonst sieht der Renderer halbfertige Objekte.
	local parent = props.Parent
	props.Parent = nil

	for key, value in props do
		(instance :: any)[key] = value
	end

	if children then
		for _, child in children do
			child.Parent = instance
		end
	end

	if parent then
		instance.Parent = parent
	end

	return instance
end

function Theme.frame(props: { [string]: any }, children: { Instance }?): Frame
	local defaults: { [string]: any } = {
		BackgroundColor3 = Theme.Colors.Panel,
		BorderSizePixel = 0,
	}
	for key, value in props do
		defaults[key] = value
	end

	return Theme.new("Frame", defaults, children)
end

function Theme.label(props: { [string]: any }): TextLabel
	local defaults: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = Theme.Fonts.Medium,
		TextColor3 = Theme.Colors.Text,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		RichText = true,
	}
	for key, value in props do
		defaults[key] = value
	end

	return Theme.new("TextLabel", defaults)
end

function Theme.button(props: { [string]: any }): TextButton
	local defaults: { [string]: any } = {
		BackgroundColor3 = Theme.Colors.Accent,
		BorderSizePixel = 0,
		AutoButtonColor = true,
		Font = Theme.Fonts.Bold,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 16,
	}
	for key, value in props do
		defaults[key] = value
	end

	local button = Theme.new("TextButton", defaults) :: TextButton
	Theme.corner(button, 8)
	return button
end

return Theme
