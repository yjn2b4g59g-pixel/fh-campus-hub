--!nonstrict
--[[
	Panels
	Rechte Knopfleiste und die dazugehoerigen Fenster: Tagesbonus, Aufgaben,
	Rebirth, Rangliste. Ein Fenster ist immer offen oder keins.

	Alle Aktionen gehen als Remote an den Server; der Client entscheidet
	nichts, er zeigt nur an was zuletzt kam.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Theme)

local Panels = {}

local TABS = {
	{ Id = "shop", Label = "Shop", Color = Theme.Colors.Shop },
	{ Id = "daily", Label = "Tagesbonus", Color = Theme.Colors.Warning },
	{ Id = "quests", Label = "Aufgaben", Color = Theme.Colors.Accent },
	{ Id = "rebirth", Label = "Rebirth", Color = Theme.Colors.Rebirth },
	{ Id = "board", Label = "Rangliste", Color = Theme.Colors.PanelLight },
}

--[[ Preise kommen von Roblox, nicht aus der Config: wer den Preis im
	Creator Dashboard aendert, soll ihn nicht auch noch im Code pflegen
	muessen. GetProductInfo ist ein Web-Call, also einmal pro ID abfragen
	und danach aus dem Cache lesen. Bis die Antwort da ist, steht "..." --
	das Panel zeichnet sich ohnehin jede Sekunde neu. ]]
local priceCache: { [number]: string } = {}
local pricePending: { [number]: boolean } = {}

local function priceText(assetId: number, infoType: Enum.InfoType): string
	local cached = priceCache[assetId]
	if cached then
		return cached
	end

	if not pricePending[assetId] then
		pricePending[assetId] = true

		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(assetId, infoType)
			end)

			if ok and info and info.PriceInRobux then
				priceCache[assetId] = string.format("%d R$", info.PriceInRobux)
			else
				priceCache[assetId] = "Preis unbekannt"
			end
		end)
	end

	return "..."
end

local function listRow(parent: Instance, order: number): Frame
	local row = Theme.frame({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Colors.Panel,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.corner(row, 10)
	Theme.padding(row, 10)
	return row
end

function Panels.create(parent: ScreenGui)
	local self = {}

	self.State = nil
	self.Leaderboard = {}
	self.Open = nil :: string?

	--------------------------------------------------------------------
	-- Knopfleiste
	--------------------------------------------------------------------
	local bar = Theme.frame({
		Name = "TabBar",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(132, 4),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = parent,
	})

	local barLayout = Instance.new("UIListLayout")
	barLayout.Padding = UDim.new(0, 8)
	barLayout.SortOrder = Enum.SortOrder.LayoutOrder
	barLayout.Parent = bar

	--------------------------------------------------------------------
	-- Fenster
	--------------------------------------------------------------------
	local window = Theme.frame({
		Name = "Window",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -160, 0.5, 0),
		Size = UDim2.fromOffset(340, 380),
		BackgroundColor3 = Theme.Colors.Background,
		BackgroundTransparency = 0.05,
		Visible = false,
		Parent = parent,
	})
	Theme.corner(window, 14)
	Theme.stroke(window, Theme.Colors.PanelLight)
	Theme.padding(window, 14)

	local title = Theme.label({
		Name = "Title",
		Size = UDim2.new(1, 0, 0, 24),
		Font = Theme.Fonts.Bold,
		TextSize = 20,
		Text = "",
		Parent = window,
	})

	local subtitle = Theme.label({
		Name = "Subtitle",
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 13,
		TextColor3 = Theme.Colors.TextDim,
		Text = "",
		Parent = window,
	})

	local content = Theme.new("ScrollingFrame", {
		Name = "Content",
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.new(1, 0, 1, -52),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Colors.PanelLight,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = window,
	})

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.Padding = UDim.new(0, 8)
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Parent = content

	--------------------------------------------------------------------
	-- Inhalte
	--------------------------------------------------------------------
	local renderers = {}

	renderers.shop = function(state)
		title.Text = "Shop"
		subtitle.Text = "Schneller vorankommen"

		local owned = state.Passes or {}
		local order = 0

		local function section(text: string)
			order += 1
			Theme.label({
				Size = UDim2.new(1, 0, 0, 18),
				LayoutOrder = order,
				Font = Theme.Fonts.Bold,
				TextSize = 13,
				TextColor3 = Theme.Colors.TextDim,
				Text = text,
				Parent = content,
			})
		end

		local passes = Config.activeGamePasses()
		local products = Config.activeProducts()

		if #passes > 0 then
			section("DAUERHAFT")
		end

		for _, pass in passes do
			order += 1
			local row = listRow(content, order)
			local isOwned = owned[pass.Key] == true

			Theme.label({
				Size = UDim2.new(1, -86, 0, 20),
				Font = Theme.Fonts.Bold,
				TextSize = 15,
				TextColor3 = if isOwned then Theme.Colors.Accent else Theme.Colors.Text,
				Text = pass.Name,
				Parent = row,
			})

			Theme.label({
				Position = UDim2.fromOffset(0, 20),
				Size = UDim2.new(1, -86, 0, 32),
				TextSize = 12,
				TextWrapped = true,
				TextColor3 = Theme.Colors.TextDim,
				Text = pass.Description,
				Parent = row,
			})

			local button = Theme.button({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 8),
				Size = UDim2.fromOffset(80, 36),
				TextSize = 13,
				Text = if isOwned then "Aktiv" else priceText(pass.Id, Enum.InfoType.GamePass),
				BackgroundColor3 = if isOwned then Theme.Colors.PanelLight else Theme.Colors.Shop,
				TextColor3 = if isOwned then Theme.Colors.Accent else Color3.fromRGB(30, 24, 10),
				AutoButtonColor = not isOwned,
				Parent = row,
			})

			if not isOwned then
				local assetId = pass.Id
				button.Activated:Connect(function()
					MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, assetId)
				end)
			end
		end

		if #products > 0 then
			section("EINMALIG")
		end

		for _, product in products do
			order += 1
			local row = listRow(content, order)

			Theme.label({
				Size = UDim2.new(1, -86, 0, 20),
				Font = Theme.Fonts.Bold,
				TextSize = 15,
				Text = product.Name,
				Parent = row,
			})

			-- Bei den Geldpaketen steht der tatsaechliche Betrag dabei: "1
			-- Stunde Produktion" heisst je nach Fortschritt etwas voellig
			-- anderes, und das soll vor dem Kauf sichtbar sein.
			local detail = product.Description
			if product.SecondsOfIncome then
				local amount = math.max(product.Minimum or 0, math.floor(state.BaseIncomePerSecond * product.SecondsOfIncome))
				detail ..= string.format("  ·  aktuell %s", Format.cash(amount))
			end

			Theme.label({
				Position = UDim2.fromOffset(0, 20),
				Size = UDim2.new(1, -86, 0, 32),
				TextSize = 12,
				TextWrapped = true,
				TextColor3 = Theme.Colors.TextDim,
				Text = detail,
				Parent = row,
			})

			local assetId = product.Id
			local button = Theme.button({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 8),
				Size = UDim2.fromOffset(80, 36),
				TextSize = 13,
				Text = priceText(assetId, Enum.InfoType.Product),
				BackgroundColor3 = Theme.Colors.Shop,
				TextColor3 = Color3.fromRGB(30, 24, 10),
				Parent = row,
			})

			button.Activated:Connect(function()
				MarketplaceService:PromptProductPurchase(Players.LocalPlayer, assetId)
			end)
		end

		order += 1
		Theme.label({
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = order,
			TextSize = 11,
			TextWrapped = true,
			TextColor3 = Theme.Colors.TextDim,
			Text = "Alles hier ist optional. Ohne Kauf ist nichts gesperrt, es geht nur langsamer.",
			Parent = content,
		})
	end

	renderers.daily = function(state)
		title.Text = "Tagesbonus"

		local daily = state.Daily
		subtitle.Text = string.format("Streak: %d Tage in Folge", daily.Streak)

		local row = listRow(content, 1)

		Theme.label({
			Size = UDim2.new(1, 0, 0, 22),
			Font = Theme.Fonts.Bold,
			TextSize = 17,
			Text = string.format("Tag %d", daily.NextStreak),
			Parent = row,
		})

		Theme.label({
			Position = UDim2.fromOffset(0, 24),
			Size = UDim2.new(1, 0, 0, 20),
			TextSize = 15,
			TextColor3 = Theme.Colors.Accent,
			Text = "Belohnung: " .. Format.cash(daily.Reward),
			Parent = row,
		})

		Theme.label({
			Position = UDim2.fromOffset(0, 46),
			Size = UDim2.new(1, 0, 0, 34),
			TextSize = 12,
			TextWrapped = true,
			TextColor3 = Theme.Colors.TextDim,
			Text = string.format(
				"Ab Tag %d gibt es zusaetzlich einen Einkommens-Boost. Ein Tag Pause und der Streak laeuft weiter, zwei Tage Pause setzen ihn zurueck.",
				daily.BoostFromDay or 3
			),
			Parent = row,
		})

		local button = Theme.button({
			Position = UDim2.fromOffset(0, 86),
			Size = UDim2.new(1, 0, 0, 38),
			Text = if daily.Available then "Abholen" else "Naechster in " .. Format.duration(daily.SecondsUntil),
			BackgroundColor3 = if daily.Available then Theme.Colors.Accent else Theme.Colors.PanelLight,
			AutoButtonColor = daily.Available,
			Parent = row,
		})

		if daily.Available then
			button.Activated:Connect(function()
				Net.event(Net.Events.ClaimDaily):FireServer()
			end)
		end
	end

	renderers.quests = function(state)
		title.Text = "Aufgaben"

		local done = 0
		for _, quest in state.Quests do
			if quest.Claimed then
				done += 1
			end
		end
		subtitle.Text = string.format("%d von %d erledigt · neue Aufgaben taeglich", done, #state.Quests)

		for index, quest in state.Quests do
			local row = listRow(content, index)

			Theme.label({
				Size = UDim2.new(1, -70, 0, 20),
				Font = Theme.Fonts.Bold,
				TextSize = 16,
				Text = quest.Title,
				Parent = row,
			})

			Theme.label({
				Position = UDim2.fromOffset(0, 20),
				Size = UDim2.new(1, -70, 0, 18),
				TextSize = 13,
				TextColor3 = Theme.Colors.TextDim,
				Text = quest.Description,
				Parent = row,
			})

			local ratio = math.clamp(quest.Progress / math.max(1, quest.Target), 0, 1)

			local track = Theme.frame({
				Position = UDim2.fromOffset(0, 44),
				Size = UDim2.new(1, -70, 0, 8),
				BackgroundColor3 = Theme.Colors.PanelLight,
				Parent = row,
			})
			Theme.corner(track, 4)

			local fill = Theme.frame({
				Size = UDim2.fromScale(ratio, 1),
				BackgroundColor3 = if quest.Claimed then Theme.Colors.TextDim else Theme.Colors.Accent,
				Parent = track,
			})
			Theme.corner(fill, 4)

			Theme.label({
				Position = UDim2.fromOffset(0, 56),
				Size = UDim2.new(1, -70, 0, 16),
				TextSize = 12,
				TextColor3 = Theme.Colors.TextDim,
				Text = string.format("%s / %s  ·  Belohnung %s",
					Format.short(quest.Progress),
					Format.short(quest.Target),
					Format.cash(quest.Reward)),
				Parent = row,
			})

			local ready = not quest.Claimed and quest.Progress >= quest.Target

			local button = Theme.button({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 14),
				Size = UDim2.fromOffset(64, 40),
				TextSize = 14,
				Text = if quest.Claimed then "Fertig" elseif ready then "Abholen" else Format.short(math.floor(ratio * 100)) .. "%",
				BackgroundColor3 = if ready then Theme.Colors.Accent else Theme.Colors.PanelLight,
				AutoButtonColor = ready,
				Parent = row,
			})

			if ready then
				local questId = quest.Id
				button.Activated:Connect(function()
					Net.event(Net.Events.ClaimQuest):FireServer(questId)
				end)
			end
		end
	end

	renderers.rebirth = function(state)
		title.Text = "Rebirth"
		subtitle.Text = string.format("Aktuell: %d Rebirths · x%.2f", state.Rebirths, 1 + state.Rebirths * Config.Rebirth.MultiplierPerRebirth)

		local row = listRow(content, 1)

		Theme.label({
			Size = UDim2.new(1, 0, 0, 60),
			TextSize = 13,
			TextWrapped = true,
			TextColor3 = Theme.Colors.TextDim,
			Text = string.format(
				"Ein Rebirth setzt Geld und alle Gebaeude zurueck und gibt dafuer dauerhaft +%d %% Einkommen. Voraussetzung: alle Gebaeude gebaut und die Kosten auf dem Konto.",
				math.floor(Config.Rebirth.MultiplierPerRebirth * 100)
			),
			Parent = row,
		})

		Theme.label({
			Position = UDim2.fromOffset(0, 64),
			Size = UDim2.new(1, 0, 0, 22),
			Font = Theme.Fonts.Bold,
			TextSize = 16,
			TextColor3 = Theme.Colors.Rebirth,
			Text = "Kosten: " .. Format.cash(state.RebirthCost),
			Parent = row,
		})

		local reason = if not state.RebirthUnlocked
			then "Erst alle Gebaeude bauen"
			elseif not state.RebirthReady then "Noch " .. Format.cash(state.RebirthCost - state.Cash)
			else "Rebirth machen"

		local button = Theme.button({
			Position = UDim2.fromOffset(0, 92),
			Size = UDim2.new(1, 0, 0, 40),
			Text = reason,
			BackgroundColor3 = if state.RebirthReady then Theme.Colors.Rebirth else Theme.Colors.PanelLight,
			AutoButtonColor = state.RebirthReady,
			Parent = row,
		})

		if state.RebirthReady then
			button.Activated:Connect(function()
				Net.event(Net.Events.RequestRebirth):FireServer()
			end)
		end
	end

	renderers.board = function(_state)
		title.Text = "Rangliste"
		subtitle.Text = "Gesamtverdienst aller Server"

		if #self.Leaderboard == 0 then
			Theme.label({
				Size = UDim2.new(1, 0, 0, 40),
				TextSize = 14,
				TextColor3 = Theme.Colors.TextDim,
				Text = "Noch keine Eintraege.",
				Parent = content,
			})
			return
		end

		for index, entry in self.Leaderboard do
			local row = listRow(content, index)

			Theme.label({
				Size = UDim2.new(1, -90, 0, 20),
				Font = Theme.Fonts.Bold,
				TextSize = 15,
				Text = string.format("%d. %s", index, entry.Name),
				Parent = row,
			})

			Theme.label({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 0),
				Size = UDim2.fromOffset(90, 20),
				TextXAlignment = Enum.TextXAlignment.Right,
				TextSize = 15,
				TextColor3 = Theme.Colors.Accent,
				Text = Format.cash(entry.Value),
				Parent = row,
			})
		end
	end

	local function redraw()
		if not self.Open or not self.State then
			window.Visible = false
			return
		end

		window.Visible = true

		-- Der Inhalt wird jede Sekunde neu gebaut; ohne das hier springt
		-- die Liste beim Scrollen jedes Mal nach oben.
		local scroll = content.CanvasPosition
		content:ClearAllChildren()

		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 8)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = content

		local renderer = renderers[self.Open]
		if renderer then
			renderer(self.State)
		end

		content.CanvasPosition = scroll
	end

	--------------------------------------------------------------------
	-- Knoepfe bauen
	--------------------------------------------------------------------
	local badges = {}

	-- Solange keine Asset-ID eingetragen ist, gaebe der Shop-Tab ein leeres
	-- Fenster her. Dann lieber gar keinen Knopf.
	local shopConfigured = #Config.activeGamePasses() > 0 or #Config.activeProducts() > 0

	for order, tab in TABS do
		if tab.Id == "shop" and not shopConfigured then
			continue
		end

		local button = Theme.button({
			Name = tab.Id,
			Size = UDim2.new(1, 0, 0, 42),
			LayoutOrder = order,
			BackgroundColor3 = Theme.Colors.Panel,
			TextColor3 = tab.Color,
			TextSize = 15,
			Text = tab.Label,
			Parent = bar,
		})
		Theme.stroke(button, tab.Color)

		local badge = Theme.frame({
			Name = "Badge",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 4, 0, -4),
			Size = UDim2.fromOffset(20, 20),
			BackgroundColor3 = Theme.Colors.Danger,
			Visible = false,
			Parent = button,
		})
		Theme.corner(badge, 10)

		Theme.label({
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Font = Theme.Fonts.Bold,
			TextSize = 13,
			Text = "!",
			Parent = badge,
		})

		badges[tab.Id] = badge

		button.Activated:Connect(function()
			self.Open = if self.Open == tab.Id then nil else tab.Id
			redraw()
		end)
	end

	--------------------------------------------------------------------

	function self.update(state)
		self.State = state

		badges.daily.Visible = state.Daily.Available


		local claimable = 0
		for _, quest in state.Quests do
			if not quest.Claimed and quest.Progress >= quest.Target then
				claimable += 1
			end
		end
		badges.quests.Visible = claimable > 0
		badges.rebirth.Visible = state.RebirthReady

		redraw()
	end

	function self.setLeaderboard(entries)
		self.Leaderboard = entries or {}
		if self.Open == "board" then
			redraw()
		end
	end

	return self
end

return Panels
