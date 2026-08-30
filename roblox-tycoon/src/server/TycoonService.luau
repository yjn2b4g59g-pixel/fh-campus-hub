--!strict
--[[
	TycoonService
	Das eigentliche Spiel: Dropper produzieren Erze, das Band schiebt sie in
	die Kasse, Pads verkaufen den naechsten Ausbau, und das Rebirth-Pad setzt
	alles gegen einen dauerhaften Multiplikator zurueck.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local PlotBuilder = require(script.Parent.PlotBuilder)
local PlotService = require(script.Parent.PlotService)
local QuestService = require(script.Parent.QuestService)
local Notify = require(script.Parent.Notify)

local TycoonService = {}

type PlotRuntime = {
	Plot: PlotService.Plot,
	Player: Player,
	Timers: { [string]: number },
	Connections: { RBXScriptConnection },
	PadDebounce: { [string]: number },
}

local runtimes: { [Player]: PlotRuntime } = {}
local rebirthListeners: { (Player, number) -> () } = {}

function TycoonService.onRebirth(callback: (Player, number) -> ())
	table.insert(rebirthListeners, callback)
end

-- Ist der Kauf laut Kaufpfad ueberhaupt schon sichtbar?
local function isUnlocked(profile: DataService.Profile, buyable: Config.Buyable): boolean
	if not buyable.Requires then
		return true
	end
	return profile.Owned[buyable.Requires] == true
end

local function conveyorSpeed(profile: DataService.Profile): number
	local speed = Config.Ore.ConveyorBaseSpeed

	for id, owned in profile.Owned do
		if not owned then
			continue
		end
		local buyable = Config.getBuyable(id)
		if buyable and buyable.Kind == "Conveyor" and buyable.SpeedBonus then
			speed += buyable.SpeedBonus
		end
	end

	return speed
end

local function applyOwnership(player: Player)
	local runtime = runtimes[player]
	local profile = DataService.get(player)
	if not runtime or not profile then
		return
	end

	local plot = runtime.Plot

	-- Startgebaeude gehoert immer dazu.
	for _, buyable in Config.Buyables do
		if buyable.Cost <= 0 then
			profile.Owned[buyable.Id] = true
		end
	end

	for id, dropper in plot.Droppers do
		local owned = profile.Owned[id] == true
		dropper.Transparency = owned and 0 or 1
		local nozzle = dropper:FindFirstChild("Nozzle") :: BasePart?
		if nozzle then
			nozzle.Transparency = owned and 0 or 1
		end
	end

	local speed = conveyorSpeed(profile)
	local direction = plot.Origin.RightVector -- lokales +X
	for _, segment in plot.Belt do
		segment.AssemblyLinearVelocity = direction * speed
	end

	for id, pad in plot.Pads do
		local buyable = Config.getBuyable(id)
		if not buyable then
			continue
		end

		local owned = profile.Owned[id] == true
		local unlocked = isUnlocked(profile, buyable)
		local visible = not owned and unlocked

		pad.Base.Transparency = visible and 0.15 or 1
		pad.Base.CanTouch = visible
		pad.Base.CanCollide = visible
		pad.Beam.Transparency = visible and 0.85 or 1

		local gui = pad.Base:FindFirstChildOfClass("BillboardGui")
		if gui then
			gui.Enabled = visible
		end

		if visible then
			pad.Label.Text = buyable.Name
			pad.Cost.Text = Format.cash(buyable.Cost)
		end
	end

	-- Rebirth-Pad erscheint erst, wenn der Kaufpfad durch ist.
	local last = Config.Buyables[#Config.Buyables]
	local rebirthVisible = profile.Owned[last.Id] == true and profile.Rebirths < Config.Rebirth.MaxRebirths
	local rebirthPad = plot.RebirthPad
	rebirthPad.Base.Transparency = rebirthVisible and 0.15 or 1
	rebirthPad.Base.CanTouch = rebirthVisible
	rebirthPad.Base.CanCollide = rebirthVisible
	rebirthPad.Beam.Transparency = rebirthVisible and 0.8 or 1
	local rebirthGui = rebirthPad.Base:FindFirstChildOfClass("BillboardGui")
	if rebirthGui then
		rebirthGui.Enabled = rebirthVisible
	end
	rebirthPad.Label.Text = string.format("REBIRTH %d", profile.Rebirths + 1)
	rebirthPad.Cost.Text = string.format(
		"%s  ->  +%d%% dauerhaft",
		Format.cash(Config.rebirthCost(profile.Rebirths)),
		math.floor(Config.Rebirth.MultiplierPerRebirth * 100)
	)

	plot.SignTitle.Text = player.DisplayName
	plot.SignRebirths.Text = string.format("Rebirths: %d  ·  x%.2f", profile.Rebirths, EconomyService.rebirthMultiplier(player))
end

TycoonService.refresh = applyOwnership

local function spawnOre(runtime: PlotRuntime, buyable: Config.Buyable)
	local plot = runtime.Plot
	if #plot.OreFolder:GetChildren() >= Config.Ore.MaxPerPlot then
		return
	end

	local dropper = plot.Droppers[buyable.Id]
	if not dropper then
		return
	end

	local ore = Instance.new("Part")
	ore.Name = "Ore"
	ore.Size = Config.Ore.Size
	ore.Color = buyable.OreColor or Color3.fromRGB(200, 200, 200)
	ore.Material = Enum.Material.Neon
	ore.TopSurface = Enum.SurfaceType.Smooth
	ore.BottomSurface = Enum.SurfaceType.Smooth
	ore.CFrame = dropper.CFrame * CFrame.new(0, -3.4, 0)
	ore:SetAttribute("Value", buyable.OreValue or 0)
	ore.Parent = plot.OreFolder

	-- Der Server besitzt die Physik: sonst rechnet jeder Client sein eigenes
	-- Band und Erze bleiben unterschiedlich weit liegen.
	pcall(function()
		ore:SetNetworkOwner(nil)
	end)

	Debris:AddItem(ore, Config.Ore.Lifetime)
end

local function collect(runtime: PlotRuntime, ore: BasePart)
	if ore:GetAttribute("Collected") then
		return
	end
	ore:SetAttribute("Collected", true)

	local player = runtime.Player
	local profile = DataService.get(player)
	if not profile then
		ore:Destroy()
		return
	end

	local value = (ore:GetAttribute("Value") :: number?) or 0
	local payout = math.floor(value * EconomyService.totalMultiplier(player))

	EconomyService.addCash(player, payout)
	profile.Stats.OreCollected += 1

	QuestService.report(player, "collect", 1)
	QuestService.report(player, "earn", payout)

	ore:Destroy()
end

local function tryPurchase(runtime: PlotRuntime, id: string)
	local player = runtime.Player
	local profile = DataService.get(player)
	local buyable = Config.getBuyable(id)
	if not profile or not buyable then
		return
	end

	if profile.Owned[id] or not isUnlocked(profile, buyable) then
		return
	end

	if not EconomyService.trySpend(player, buyable.Cost) then
		Notify.send(player, string.format("Noch %s bis %s", Format.cash(buyable.Cost - profile.Cash), buyable.Name), "warn")
		return
	end

	profile.Owned[id] = true
	QuestService.report(player, "build", 1)
	applyOwnership(player)

	Notify.send(player, string.format("%s gebaut!", buyable.Name), "good")
end

function TycoonService.tryRebirth(player: Player): (boolean, string)
	local profile = DataService.get(player)
	if not profile then
		return false, "Spielstand nicht geladen."
	end

	if profile.Rebirths >= Config.Rebirth.MaxRebirths then
		return false, "Maximale Rebirths erreicht."
	end

	local last = Config.Buyables[#Config.Buyables]
	if not profile.Owned[last.Id] then
		return false, string.format("Du brauchst erst alle Gebaeude (fehlt: %s).", last.Name)
	end

	local cost = Config.rebirthCost(profile.Rebirths)
	if profile.Cash < cost then
		return false, string.format("Rebirth kostet %s, dir fehlen %s.", Format.cash(cost), Format.cash(cost - profile.Cash))
	end

	profile.Cash = 0
	profile.Rebirths += 1
	profile.Stats.Rebirths += 1
	profile.Owned = {}

	local runtime = runtimes[player]
	if runtime then
		runtime.Plot.OreFolder:ClearAllChildren()
		table.clear(runtime.Timers)
	end

	applyOwnership(player)
	QuestService.report(player, "rebirth", 1)

	for _, callback in rebirthListeners do
		task.spawn(callback, player, profile.Rebirths)
	end

	Notify.send(player, string.format("Rebirth %d! Einkommen jetzt x%.2f", profile.Rebirths, EconomyService.rebirthMultiplier(player)), "good")
	return true, "ok"
end

local function bindPlot(player: Player, plot: PlotService.Plot)
	-- Alte Verbindungen kappen, falls derselbe Plot neu vergeben wird.
	local previous = runtimes[player]
	if previous then
		for _, connection in previous.Connections do
			connection:Disconnect()
		end
	end

	local runtime: PlotRuntime = {
		Plot = plot,
		Player = player,
		Timers = {},
		Connections = {},
		PadDebounce = {},
	}
	runtimes[player] = runtime

	table.insert(runtime.Connections, plot.Collector.Touched:Connect(function(hit)
		if hit.Name == "Ore" and hit.Parent == plot.OreFolder then
			collect(runtime, hit)
		end
	end))

	local function bindPad(id: string, pad: PlotBuilder.Pad, handler: () -> ())
		table.insert(runtime.Connections, pad.Base.Touched:Connect(function(hit)
			local character = hit:FindFirstAncestorOfClass("Model")
			if not character or Players:GetPlayerFromCharacter(character) ~= player then
				return
			end

			-- Touched feuert waehrend man auf dem Pad steht dauernd.
			local now = os.clock()
			if (runtime.PadDebounce[id] or 0) > now then
				return
			end
			runtime.PadDebounce[id] = now + 0.35

			handler()
		end))
	end

	for id, pad in plot.Pads do
		bindPad(id, pad, function()
			tryPurchase(runtime, id)
		end)
	end

	bindPad("rebirth", plot.RebirthPad, function()
		local ok, message = TycoonService.tryRebirth(player)
		if not ok then
			Notify.send(player, message, "warn")
		end
	end)

	applyOwnership(player)
end

local function unbindPlot(player: Player)
	local runtime = runtimes[player]
	if not runtime then
		return
	end

	for _, connection in runtime.Connections do
		connection:Disconnect()
	end
	runtimes[player] = nil
end

function TycoonService.start()
	PlotService.onAssigned(bindPlot)
	PlotService.onReleased(function(player)
		unbindPlot(player)
	end)
	Players.PlayerRemoving:Connect(unbindPlot)

	DataService.onLoaded(function(player)
		if runtimes[player] then
			applyOwnership(player)
		end
	end)

	-- Produktionsschleife. Ein Heartbeat fuer alle Plots; jeder Dropper
	-- fuehrt seinen eigenen Timer, damit unterschiedliche Raten stimmen.
	RunService.Heartbeat:Connect(function(deltaTime)
		for player, runtime in runtimes do
			local profile = DataService.get(player)
			if not profile then
				continue
			end

			for _, buyable in Config.Buyables do
				if buyable.Kind ~= "Dropper" or not profile.Owned[buyable.Id] then
					continue
				end

				local rate = buyable.DropRate or 2
				local timer = (runtime.Timers[buyable.Id] or rate) + deltaTime

				if timer >= rate then
					timer -= rate
					spawnOre(runtime, buyable)
				end

				runtime.Timers[buyable.Id] = timer
			end
		end
	end)

	-- Schild und Pad-Preise aktuell halten.
	task.spawn(function()
		while true do
			task.wait(1)
			for player, runtime in runtimes do
				runtime.Plot.SignIncome.Text = EconomyService.describeIncome(player)

				local profile = DataService.get(player)
				if not profile then
					continue
				end

				for id, pad in runtime.Plot.Pads do
					local buyable = Config.getBuyable(id)
					if buyable and pad.Base.CanTouch then
						pad.Cost.TextColor3 = if profile.Cash >= buyable.Cost
							then Color3.fromRGB(150, 255, 190)
							else Color3.fromRGB(255, 170, 170)
					end
				end
			end
		end
	end)
end

return TycoonService
