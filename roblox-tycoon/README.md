# Campus Tycoon

Ein Roblox-Tycoon im Stil der klassischen "Dropper → Fließband → Kasse"-Spiele,
thematisch auf den Campus gemünzt. Komplett in Luau, komplett aus Code gebaut:
es liegt kein einziges `.rbxm` im Repo, die ganze Welt entsteht beim Serverstart.

## Starten

Das Projekt ist ein [Rojo](https://rojo.space/)-Projekt.

```bash
# Rojo installieren (einmalig), z. B. über Aftman/Rokit oder cargo
rojo serve roblox-tycoon/default.project.json
```

Dann in Roblox Studio das Rojo-Plugin öffnen und verbinden. Alternativ einmalig
eine Place-Datei bauen:

```bash
rojo build roblox-tycoon/default.project.json -o CampusTycoon.rbxlx
```

In den Studio-Einstellungen muss **Studio Access to API Services** an sein,
sonst gibt es keine Spielstände (das Spiel läuft trotzdem, warnt aber einmal in
der Konsole und speichert nur für die laufende Session).

## Spielablauf

1. Beim Beitritt bekommt man automatisch eins von sechs Grundstücken zugewiesen.
2. Der Kaffeewagen läuft von Anfang an und wirft Erze aufs Band, die Kasse am
   Bandende zahlt aus.
3. Auf den grünen Pads steht, was sie kosten. Draufstellen kauft.
4. Der Kaufpfad ist streng linear — jedes Pad braucht das vorherige. Deshalb
   gibt es immer genau ein nächstes Ziel, und das steht oben im HUD.
5. Sind alle 13 Gebäude gebaut, erscheint das Rebirth-Pad: alles zurück auf
   Anfang, dafür dauerhaft +25 % Einkommen.

## Aufbau

```
src/shared/     ReplicatedStorage.Shared  — von Server und Client benutzt
  Config.luau     alle Balance-Zahlen an einer Stelle
  Format.luau     Zahlen- und Zeitformatierung
  Net.luau        Remotes anlegen/finden
  Quests.luau     Quest-Vorlagen

src/server/     ServerScriptService.Server
  init.server.luau    Startreihenfolge
  DataService         DataStore, Autosave, Session-Lock
  EconomyService      Geld, Multiplikatoren, Boosts, leaderstats
  Passes              Gamepass-Besitz (eigenes Modul, sonst gäbe es einen
                      require-Ring zwischen Wirtschaft und Shop)
  MonetizationService Developer Products, ProcessReceipt
  PlotBuilder         baut ein Grundstück aus Code
  PlotService         legt Grundstücke an und verteilt sie
  TycoonService       Dropper, Band, Kasse, Kauf-Pads, Rebirth
  QuestService        Tagesaufgaben
  RetentionService    Offline-Ertrag, Streak, Session-Boni, Rush Hour
  StateService        Zustandspaket an den Client + Remote-Handler
  LeaderboardService  globale Bestenliste (OrderedDataStore)

src/client/     StarterPlayerScripts.Client
  init.client.luau   verdrahtet Remotes und UI
  Theme / Hud / Panels / Toasts / OfflinePopup
```

Der Client rechnet nichts. Er bekommt einmal pro Sekunde ein fertiges
Zustandspaket vom Server und zeichnet es; jede Aktion geht als Remote zurück.
Damit gibt es genau eine Wahrheit, und die steht auf dem Server.

## Die Schleifen, die zum Wiederkommen führen

Das war die eigentliche Anforderung, deshalb hier explizit, was eingebaut ist
und wo die Schraube sitzt. Alles davon steht in `Config.Retention` und lässt
sich einzeln über `Enabled = false` abschalten.

| Mechanik | Wirkung | Config |
|---|---|---|
| **Offline-Ertrag** | 40 % des Einkommens, aber **gedeckelt auf 2 Stunden**. Der Deckel ist der Punkt: das Popup beim Wiedereinstieg zeigt, wie viel durch das Wegbleiben verloren ging. | `Offline` |
| **Täglicher Streak** | Tag 1 bis 7 mit steigender Belohnung (1× bis 5×), ab Tag 3 zusätzlich ein 30-Minuten-Boost. Nach 48 h Pause fällt der Streak auf 1 zurück. | `DailyStreak` |
| **Session-Boni** | Nach 5 / 15 / 30 / 60 Minuten **am Stück**. Beim Verlassen zurückgesetzt, nicht gespeichert. | `Playtime` |
| **Rush Hour** | Alle 15 Minuten serverweit 2 Minuten lang ×3 Einkommen, mit Ankündigung im HUD. | `RushHour` |
| **Tagesaufgaben** | Drei pro Tag, Ziele skalieren am eigenen Einkommen. Der Würfel hängt an UserId + Tag, Serverhopping bringt also keine neuen. | `Quests` |
| **Rebirth** | Prestige-Schleife, +25 % pro Stufe, Kosten ×6 je Stufe. | `Config.Rebirth` |
| **Boosts aus dem Shop** | ×2 für 30 Min bzw. ×4 für 15 Min, als Developer Product. | `Config.Monetization` |
| **Bestenliste** | Globale Rangliste nach Gesamtverdienst (nicht Kontostand, sonst fällt man durch einen Rebirth raus). | `Config.Data` |

Das sind bewusst die üblichen Tycoon-Mechaniken. Zwei davon sind die
aggressiven: der Offline-Deckel und die Session-Boni, die beim Verlassen
verfallen — beide bestrafen Pausen, statt Anwesenheit zu belohnen. Wenn das
Spiel entspannter werden soll, sind das die zwei Stellen:
`Offline.MaxSeconds` hochsetzen und `Playtime.Enabled` auf `false`.

## Robux: schneller vorankommen

Eingebaut ist beides — Gamepasses (dauerhaft) und Developer Products
(Verbrauch). **Die Asset-IDs stehen in `Config.Monetization` auf `0` und
müssen von Hand eingetragen werden**: eine ID entsteht erst, wenn man den
Gamepass bzw. das Produkt im Creator Dashboard anlegt, aus dem Code heraus
lässt sie sich nicht erfinden. Ein Eintrag mit `Id = 0` wird überall
ausgeblendet, und der Server listet beim Start einmal auf, was noch fehlt.
Solange gar nichts eingetragen ist, erscheint der Shop-Knopf nicht.

| Gamepass | Wirkung |
|---|---|
| VIP-Campus | +50 % Einkommen, dauerhaft |
| Doppeltes Einkommen | ×2 auf alles, dauerhaft |
| Nachtschicht | Offline 100 % statt 40 %, Deckel 12 h statt 2 h |

| Produkt | Wirkung |
|---|---|
| Kleines / Mittleres / Großes Bündel | 15 Min / 1 Std / 4 Std Produktion |
| x2 Boost | 30 Minuten ×2 |
| x4 Boost | 15 Minuten ×4 |

Zwei Entscheidungen dahinter:

**Kein Paket ist ein fester Geldbetrag.** Alles rechnet in „Sekunden
Produktion" und skaliert am eigenen Einkommen. Ein fester Betrag wäre nach
zwei Stunden Spielzeit wertlos, und genau daran scheitern viele Tycoons —
der Shop verkauft dann Beträge, die niemand mehr braucht. Im Shop steht
deshalb neben jedem Paket, was es *gerade jetzt* einbringt.

**Nichts ist hinter Robux gesperrt.** Alle Käufe beschleunigen, keiner
schaltet Inhalt frei. Der letzte Satz im Shop sagt das auch so.

Die Kaufabwicklung (`MonetizationService`) ist der Teil, an dem man Geld
kaputtmachen kann, deshalb explizit: Roblox stellt einen Kauf so lange
erneut zu, bis er mit `PurchaseGranted` bestätigt wird. Wer zu früh
bestätigt, verschenkt den Kauf; wer doppelt gutschreibt, verschenkt
Währung. `ProcessReceipt` merkt sich deshalb jede `PurchaseId` im Spielstand,
schreibt gut, speichert sofort — und bestätigt erst danach. Bricht der
Server dazwischen ab, kommt der Kauf beim nächsten Versuch an. Unbekannte
Produkt-IDs werden nie bestätigt, sonst hätte jemand bezahlt und nichts
bekommen.

Preise holt der Client über `GetProductInfo` direkt von Roblox, nicht aus
der Config — wer den Preis im Dashboard ändert, soll ihn nicht auch noch im
Code pflegen müssen.

## Balance ändern

Alles in `src/shared/Config.luau`. Der Kaufpfad ist eine Liste — ein neues
Gebäude ist ein neuer Eintrag mit `Requires` auf den Vorgänger. `PlotBuilder`
verteilt Dropper und Pads automatisch, solange genug Positionen frei sind
(aktuell 8 Dropper-Plätze und 14 Pad-Plätze).

Grobe Kurve: jedes Dropper-Tier bringt rund das 3,5-fache des vorherigen und
kostet rund das 4-fache. Das ergibt pro Tier ungefähr gleich lange Wartezeiten,
und die Upgrades der Kasse (`Collector`) sind die Stellen, an denen die Kurve
kurz abflacht.

## Bekannte Grenzen

* Die Asset-IDs für Gamepasses und Produkte fehlen (siehe oben). Der Code
  dafür ist vollständig, aber ungetestet, bis echte IDs eingetragen sind —
  `ProcessReceipt` lässt sich ohne veröffentlichtes Produkt nicht auslösen.
* Sechs Grundstücke pro Server. Wer beitritt, wenn alle belegt sind, wird mit
  Hinweis auf einen anderen Server gekickt.
* Der Session-Lock im `DataService` ist weich: eine fremde Session gilt nach
  5 Minuten ohne Heartbeat als tot. Das deckt Serverabstürze ab, ist aber
  keine harte Garantie gegen Doppelbelegung.
* `luau-analyze` meldet außerhalb von Studio Typfehler, weil weder die
  Roblox-API noch `require`-Pfade auflösbar sind. Geprüft ist die Syntax
  (`luau-compile`); die Typprüfung ist erst in Studio bzw. mit
  Roblox-Typdefinitionen aussagekräftig.
