# Wegweiser

Questhelfer für WoW 1.12 (OctoWoW / Turtle). Eigenständiges Addon mit eigener
Datenbank, ersetzt `pfQuest` und `pfQuest-turtle`.

Beruht auf [pfQuest](https://github.com/shagu/pfQuest) von Shagu, txtsd und Rivi
(8.0.51) und pfQuest-turtle (1.0.39), MIT-Lizenz, siehe `LICENSE`.

## Einrichten

1. Ordner nach `Interface\AddOns\Wegweiser` legen, Spiel neu starten.
2. Beim ersten Anmelden **Switch now** drücken. Verlauf und Einstellungen aus
   pfQuest werden übernommen, pfQuest wird für diesen Charakter abgeschaltet.
   Das gilt je Charakter: mit jedem einmal anmelden.
3. Danach können `pfQuest` und `pfQuest-turtle` gelöscht werden.

## Bedienung

| Wo | Aktion | Wirkung |
|---|---|---|
| Tracker | Klick auf Quest | Pfeil auf diese Quest, noch einmal: wieder nächstes Ziel |
| Tracker | `+` / `-` | Aufgaben auf- und zuklappen |
| Tracker | Rechtsklick auf Quest | alle Aktionen |
| Tracker | Rechtsklick auf Kopfzeile | Sortierung, Sperre, Einstellungen |
| Karte | Klick auf Marker | Pfeil dorthin |
| Karte | Rechtsklick | alle Aktionen |
| Pfeil | Mausrad | nächste / vorige Quest |
| Pfeil | Rechtsklick | Quest auswählen |
| Pfeil | Umschalt + Ziehen | verschieben |

Befehle: `/ww`, `/ww arrow next|prev|auto|<Questname>`, `/ww tracker`,
`/ww lock`, `/ww config`. Tastenbelegung im Spielmenü unter „Wegweiser“.

## Aufbau

- `init.lua` Startsperre und Umstieg, solange pfQuest noch läuft
- `targets.lua` welche Quest und welche Stelle der Pfeil ansteuert
- `arrow.lua` der Pfeil, `route.lua` die Punktlinie auf der Karte
- `tracker.lua`, `contextmenu.lua`, `config.lua` Oberfläche
- `map.lua` Marker, Farben, Größen; `tools/marker.py` zeichnet die Symbole
- `db/`, `turtle/` Datenbank und Turtle-Ergänzungen

Neue Lua-Dateien beginnen mit `if WW_Blocked then return end`.

## Prüfen

Mit Lua 5.0 im Addon-Ordner: `lua test/run.lua` und `lua test/start.lua`.
Beide laden das ganze Addon in einem nachgebauten Client (`test/wow.lua`).
