--!strict
--[[
	PlotBuilder
	Baut ein Grundstueck komplett aus Code. Kein .rbxm noetig -- das Projekt
	laeuft aus dem Repo heraus, ohne dass jemand vorher Modelle in Studio
	zusammenklickt.

	Alle Positionen sind lokal zum Plot-Mittelpunkt und werden am Ende ueber
	den Origin-CFrame verschoben.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Pad = {
	Id: string,
	Model: Model,
	Base: BasePart,
	Label: TextLabel,
	Cost: TextLabel,
	Beam: BasePart,
}

export type Plot = {
	Index: number,
	Model: Model,
	Origin: CFrame,
	Base: BasePart,
	Belt: { BasePart },
	Collector: BasePart,
	Droppers: { [string]: BasePart },
	Pads: { [string]: Pad },
	RebirthPad: Pad,
	ClaimPad: BasePart,
	SignTitle: TextLabel,
	SignIncome: TextLabel,
	SignRebirths: TextLabel,
	OreFolder: Folder,
}

local PlotBuilder = {}

-- Feste Geometrie des Plots (lokal, Plotmitte = 0,0,0)
local BELT_Z = 18
local BELT_Y = 4
local BELT_SEGMENTS = { -28, -20, -12, -4, 4, 12, 20, 28 }
local DROPPER_X = { -30, -22, -14, -6, 2, 10, 18, 26 }
local COLLECTOR_X = 35
local PAD_ROWS = {
	{ Z = -4, X = { -30, -20, -10, 0, 10, 20, 30 } },
	{ Z = -18, X = { -30, -20, -10, 0, 10, 20, 30 } },
}

local function makePart(props: { [string]: any }): BasePart
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic

	-- Parent zuletzt: die Reihenfolge einer Dictionary-Iteration ist nicht
	-- festgelegt, sonst haengt halbfertige Geometrie kurz in der Welt.
	local parent = props.Parent
	props.Parent = nil

	for key, value in props do
		(part :: any)[key] = value
	end

	part.Parent = parent
	return part
end

local function makeLabel(parent: Instance, props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.6

	for key, value in props do
		(label :: any)[key] = value
	end

	label.Parent = parent
	return label
end

local function buildPad(id: string, displayName: string, position: Vector3, color: Color3, parent: Instance): Pad
	local model = Instance.new("Model")
	model.Name = "Pad_" .. id

	local base = makePart({
		Name = "Base",
		Size = Vector3.new(8, 0.6, 8),
		Position = position,
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.15,
		Parent = model,
	})

	-- Lichtsaeule, damit man ein kaufbares Pad quer ueber den Campus sieht.
	local beam = makePart({
		Name = "Beam",
		Size = Vector3.new(6, 22, 6),
		Position = position + Vector3.new(0, 11, 0),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.85,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})

	local gui = Instance.new("BillboardGui")
	gui.Name = "Info"
	gui.Size = UDim2.fromScale(9, 3.2)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 5.5, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 120
	gui.Adornee = base
	gui.Parent = base

	local label = makeLabel(gui, {
		Name = "Title",
		Size = UDim2.fromScale(1, 0.55),
		Text = displayName,
		TextColor3 = Color3.fromRGB(255, 255, 255),
	})

	local cost = makeLabel(gui, {
		Name = "Cost",
		Position = UDim2.fromScale(0, 0.55),
		Size = UDim2.fromScale(1, 0.45),
		Text = "",
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(190, 255, 210),
	})

	model.PrimaryPart = base
	model.Parent = parent

	return { Id = id, Model = model, Base = base, Label = label, Cost = cost, Beam = beam }
end

function PlotBuilder.build(index: number, origin: CFrame, parent: Instance): Plot
	local model = Instance.new("Model")
	model.Name = string.format("Plot_%d", index)

	local size = Config.Plot.Size

	local base = makePart({
		Name = "Base",
		Size = size,
		Position = Vector3.new(0, 0, 0),
		Color = Config.Plot.BaseColor,
		Material = Enum.Material.Concrete,
		Parent = model,
	})

	-- Umrandung
	local half = size.X / 2
	for _, offset in { Vector3.new(0, 1.5, -half), Vector3.new(0, 1.5, half), Vector3.new(-half, 1.5, 0), Vector3.new(half, 1.5, 0) } do
		local along = offset.X == 0
		makePart({
			Name = "Border",
			Size = if along then Vector3.new(size.X, 3, 2) else Vector3.new(2, 3, size.Z),
			Position = offset,
			Color = Color3.fromRGB(30, 34, 40),
			Parent = model,
		})
	end

	-- Foerderband
	local belt: { BasePart } = {}
	for _, x in BELT_SEGMENTS do
		local segment = makePart({
			Name = "Belt",
			Size = Vector3.new(8, 1, 12),
			Position = Vector3.new(x, BELT_Y, BELT_Z),
			Color = Color3.fromRGB(38, 40, 46),
			Material = Enum.Material.Metal,
			Parent = model,
		})
		table.insert(belt, segment)
	end

	-- Stuetzen unter dem Band, rein optisch
	for _, x in BELT_SEGMENTS do
		makePart({
			Name = "BeltLeg",
			Size = Vector3.new(1.2, BELT_Y, 1.2),
			Position = Vector3.new(x, BELT_Y / 2, BELT_Z),
			Color = Color3.fromRGB(24, 26, 30),
			CanCollide = false,
			Parent = model,
		})
	end

	local collector = makePart({
		Name = "Collector",
		Size = Vector3.new(6, 10, 14),
		Position = Vector3.new(COLLECTOR_X, BELT_Y + 4, BELT_Z),
		Color = Color3.fromRGB(0, 168, 122),
		Material = Enum.Material.Neon,
		Transparency = 0.35,
		CanCollide = false,
		Parent = model,
	})

	-- Droppers: vorhanden, aber unsichtbar bis sie gekauft sind.
	local droppers: { [string]: BasePart } = {}
	local dropperIndex = 0
	for _, buyable in Config.Buyables do
		if buyable.Kind ~= "Dropper" then
			continue
		end

		dropperIndex += 1
		local x = DROPPER_X[math.min(dropperIndex, #DROPPER_X)]

		local dropper = makePart({
			Name = "Dropper_" .. buyable.Id,
			Size = Vector3.new(6, 5, 8),
			Position = Vector3.new(x, BELT_Y + 6, BELT_Z),
			Color = buyable.OreColor or Color3.fromRGB(120, 120, 120),
			Material = Enum.Material.Metal,
			CanCollide = false,
			Transparency = 1,
			Parent = model,
		})

		local nozzle = makePart({
			Name = "Nozzle",
			Size = Vector3.new(2.4, 1.4, 2.4),
			Position = Vector3.new(x, BELT_Y + 3.4, BELT_Z),
			Color = Color3.fromRGB(20, 22, 26),
			CanCollide = false,
			Transparency = 1,
			Parent = dropper,
		})
		nozzle.Name = "Nozzle"

		droppers[buyable.Id] = dropper
	end

	-- Kauf-Pads
	local pads: { [string]: Pad } = {}
	local slot = 0
	for _, buyable in Config.Buyables do
		if buyable.Cost <= 0 then
			continue -- Startgebaeude, braucht kein Pad
		end

		slot += 1
		local row = PAD_ROWS[math.min(math.ceil(slot / #PAD_ROWS[1].X), #PAD_ROWS)]
		local column = ((slot - 1) % #row.X) + 1

		pads[buyable.Id] = buildPad(
			buyable.Id,
			buyable.Name,
			Vector3.new(row.X[column], 0.8, row.Z),
			Color3.fromRGB(0, 132, 96),
			model
		)
	end

	local rebirthPad = buildPad("rebirth", "REBIRTH", Vector3.new(0, 0.8, -32), Color3.fromRGB(168, 84, 236), model)

	local claimPad = makePart({
		Name = "ClaimPad",
		Size = Vector3.new(14, 0.6, 14),
		Position = Vector3.new(0, 0.8, 34),
		Color = Color3.fromRGB(240, 190, 60),
		Material = Enum.Material.Neon,
		Parent = model,
	})

	local claimGui = Instance.new("BillboardGui")
	claimGui.Size = UDim2.fromScale(14, 4)
	claimGui.StudsOffsetWorldSpace = Vector3.new(0, 6, 0)
	claimGui.MaxDistance = 250
	claimGui.Adornee = claimPad
	claimGui.Parent = claimPad
	makeLabel(claimGui, {
		Size = UDim2.fromScale(1, 1),
		Text = "FREIER CAMPUS\nDraufstellen zum Uebernehmen",
		TextColor3 = Color3.fromRGB(255, 235, 170),
	})

	-- Anzeigetafel
	local sign = makePart({
		Name = "Sign",
		Size = Vector3.new(34, 14, 1),
		Position = Vector3.new(0, 8, -(size.Z / 2) + 2),
		Color = Color3.fromRGB(18, 20, 24),
		Parent = model,
	})

	local signGui = Instance.new("SurfaceGui")
	signGui.Face = Enum.NormalId.Front
	signGui.PixelsPerStud = 32
	signGui.MaxDistance = 300
	signGui.Adornee = sign
	signGui.Parent = sign

	local signTitle = makeLabel(signGui, {
		Name = "Title",
		Size = UDim2.fromScale(1, 0.4),
		Text = "Freier Campus",
	})
	local signIncome = makeLabel(signGui, {
		Name = "Income",
		Position = UDim2.fromScale(0, 0.4),
		Size = UDim2.fromScale(1, 0.34),
		Text = "$0 / Sek.",
		TextColor3 = Color3.fromRGB(150, 255, 200),
	})
	local signRebirths = makeLabel(signGui, {
		Name = "Rebirths",
		Position = UDim2.fromScale(0, 0.74),
		Size = UDim2.fromScale(1, 0.26),
		Text = "Rebirths: 0",
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(200, 170, 255),
	})

	local oreFolder = Instance.new("Folder")
	oreFolder.Name = "Ore"
	oreFolder.Parent = model

	-- Ohne PrimaryPart pivotiert PivotTo um die Bounding-Box-Mitte, und die
	-- liegt nicht auf der Plattenmitte -- die Plots staenden dann versetzt.
	model.PrimaryPart = base
	model.Parent = parent
	model:PivotTo(origin)

	return {
		Index = index,
		Model = model,
		Origin = origin,
		Base = base,
		Belt = belt,
		Collector = collector,
		Droppers = droppers,
		Pads = pads,
		RebirthPad = rebirthPad,
		ClaimPad = claimPad,
		SignTitle = signTitle,
		SignIncome = signIncome,
		SignRebirths = signRebirths,
		OreFolder = oreFolder,
	}
end

return PlotBuilder
