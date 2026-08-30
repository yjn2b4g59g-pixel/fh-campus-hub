--!strict
--[[
	DataService
	Laden, Autosave und Speichern beim Verlassen.

	Bewusst kein fremdes Framework: ein DataStore, UpdateAsync mit
	Retry/Backoff, und ein weicher Session-Lock damit zwei Server nicht
	gleichzeitig denselben Spielstand ueberschreiben.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

export type Profile = {
	Cash: number,
	Rebirths: number,
	Owned: { [string]: boolean },
	Stats: {
		OreCollected: number,
		TotalEarned: number,
		Playtime: number,
		Rebirths: number,
	},
	Daily: {
		Streak: number,
		LastClaim: number,
	},
	Quests: {
		RolledAt: number,
		List: { any },
	},
	-- PurchaseId -> Zeitstempel. Verhindert, dass eine wiederholte
	-- Zustellung von Roblox ein Produkt zweimal gutschreibt.
	Receipts: { [string]: number },
	LastSeen: number,
	LastIncomePerSecond: number,
	-- Session-Lock, nicht Teil des Spielstands
	SessionJobId: string?,
	SessionHeartbeat: number?,
}

local DataService = {}

local store = DataStoreService:GetDataStore(Config.Data.StoreName)
local profiles: { [Player]: Profile } = {}
local loadedCallbacks: { (Player, Profile) -> () } = {}
local releasing: { [Player]: boolean } = {}

-- Studio ohne API-Zugriff: nicht bei jedem Test in Fehler laufen.
local STUDIO_NO_ACCESS = RunService:IsStudio() and not pcall(function()
	store:GetAsync("__accesscheck__")
end)

if STUDIO_NO_ACCESS then
	warn("[DataService] Kein DataStore-Zugriff (Studio). Spielstaende sind nur fuer diese Session.")
end

local function defaultProfile(): Profile
	return {
		Cash = Config.Currency.StartingAmount,
		Rebirths = 0,
		Owned = {},
		Stats = { OreCollected = 0, TotalEarned = 0, Playtime = 0, Rebirths = 0 },
		Daily = { Streak = 0, LastClaim = 0 },
		Quests = { RolledAt = 0, List = {} },
		Receipts = {},
		LastSeen = 0,
		LastIncomePerSecond = 0,
	}
end

-- Fehlende Felder nachziehen, damit ein alter Spielstand nach einem Update
-- nicht mit nil-Zugriffen um sich wirft.
local function reconcile(target: any, template: any)
	for key, value in template do
		if target[key] == nil then
			target[key] = if typeof(value) == "table" then table.clone(value) else value
		elseif typeof(value) == "table" and typeof(target[key]) == "table" then
			reconcile(target[key], value)
		end
	end
end

local function key(player: Player): string
	return "player_" .. player.UserId
end

local function retry<T>(label: string, fn: () -> T): (boolean, T?)
	local delaySeconds = 1

	for attempt = 1, Config.Data.MaxRetries do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end

		warn(string.format("[DataService] %s fehlgeschlagen (%d/%d): %s", label, attempt, Config.Data.MaxRetries, tostring(result)))

		if attempt < Config.Data.MaxRetries then
			task.wait(delaySeconds)
			delaySeconds *= 2
		end
	end

	return false, nil
end

-- Ob ueberhaupt gespeichert werden kann. MonetizationService darf einen Kauf
-- im Studio ohne API-Zugriff nicht ewig als "noch nicht verarbeitet" melden.
function DataService.persistenceAvailable(): boolean
	return not STUDIO_NO_ACCESS
end

function DataService.onLoaded(callback: (Player, Profile) -> ())
	table.insert(loadedCallbacks, callback)

	-- Spieler, die vor der Registrierung schon geladen wurden, nachreichen.
	for player, profile in profiles do
		task.spawn(callback, player, profile)
	end
end

function DataService.get(player: Player): Profile?
	return profiles[player]
end

function DataService.await(player: Player, timeout: number?): Profile?
	local deadline = os.clock() + (timeout or 20)

	while os.clock() < deadline do
		local profile = profiles[player]
		if profile then
			return profile
		end
		if not player.Parent then
			return nil
		end
		task.wait(0.1)
	end

	return nil
end

local function load(player: Player)
	if STUDIO_NO_ACCESS then
		local profile = defaultProfile()
		profiles[player] = profile
		for _, callback in loadedCallbacks do
			task.spawn(callback, player, profile)
		end
		return
	end

	local ok, stored = retry("Laden " .. player.Name, function()
		return store:UpdateAsync(key(player), function(old: Profile?)
			local data: Profile = old or defaultProfile()
			reconcile(data, defaultProfile())

			-- Weicher Lock: eine fremde Session gilt nach 5 Minuten ohne
			-- Heartbeat als tot (Serverabsturz).
			local heldBy = data.SessionJobId
			local heartbeat = data.SessionHeartbeat or 0
			if heldBy and heldBy ~= game.JobId and os.time() - heartbeat < 300 then
				return nil -- Abbruch, jemand anderes hat den Spielstand
			end

			data.SessionJobId = game.JobId
			data.SessionHeartbeat = os.time()
			return data
		end)
	end)

	if not player.Parent then
		return
	end

	if not ok or stored == nil then
		player:Kick("Dein Spielstand wird gerade von einem anderen Server benutzt. Bitte in ein paar Sekunden neu beitreten.")
		return
	end

	local profile = stored :: Profile
	profiles[player] = profile

	for _, callback in loadedCallbacks do
		task.spawn(callback, player, profile)
	end
end

function DataService.save(player: Player, release: boolean?): boolean
	local profile = profiles[player]
	if not profile or STUDIO_NO_ACCESS then
		return false
	end

	profile.LastSeen = os.time()

	local snapshot = table.clone(profile)
	snapshot.SessionJobId = if release then nil else game.JobId
	snapshot.SessionHeartbeat = os.time()

	local ok = retry("Speichern " .. player.Name, function()
		store:UpdateAsync(key(player), function(old: Profile?)
			-- Nur ueberschreiben, wenn uns der Lock noch gehoert.
			if old and old.SessionJobId and old.SessionJobId ~= game.JobId then
				return nil
			end
			return snapshot
		end)
		return true
	end)

	return ok
end

function DataService.saveAll(release: boolean?)
	for player in profiles do
		task.spawn(DataService.save, player, release)
	end
end

local function unload(player: Player)
	if releasing[player] then
		return
	end
	releasing[player] = true

	DataService.save(player, true)
	profiles[player] = nil
	releasing[player] = nil
end

function DataService.start()
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerAdded:Connect(load)
	Players.PlayerRemoving:Connect(unload)

	-- Autosave, ueber die Spieler verteilt statt alle gleichzeitig.
	task.spawn(function()
		while true do
			task.wait(Config.Data.AutosaveSeconds)

			local list = Players:GetPlayers()
			local gap = #list > 0 and math.min(6, Config.Data.AutosaveSeconds / #list) or 0

			for _, player in list do
				if profiles[player] then
					DataService.save(player, false)
				end
				task.wait(gap)
			end
		end
	end)

	game:BindToClose(function()
		if STUDIO_NO_ACCESS then
			return
		end

		for player in profiles do
			task.spawn(unload, player)
		end

		-- Genug Zeit fuer die letzten UpdateAsync-Aufrufe.
		local deadline = os.clock() + 20
		while next(profiles) and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return DataService
