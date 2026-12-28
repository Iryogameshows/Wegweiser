# Wegweiser

Questhelfer für WoW 1.12 (OctoWoW / Turtle). Eigenständiges Addon mit eigener
Datenbank, ersetzt `pfQuest`, `pfQuest-turtle` und `pfExtend`.

Beruht auf [pfQuest](https://github.com/shagu/pfQuest) von Shagu, txtsd und Rivi
(8.0.51) und pfQuest-turtle (1.0.39), MIT-Lizenz, siehe `LICENSE`. Beute,
Questketten und Belohnungen sind nach dem Vorbild von pfExtend (1.1.2, Cliencer
und TinyStick) neu geschrieben; dessen Belohnungsdaten liegen in
`db/rewards.lua`, siehe `LICENSE-pfExtend`.

## Einrichten

1. Ordner nach `Interface\AddOns\Wegweiser` legen, Spiel neu starten.
2. Beim ersten Anmelden **Switch now** drücken. Verlauf und Einstellungen aus
   pfQuest werden übernommen, pfQuest wird für diesen Charakter abgeschaltet.
   Das gilt je Charakter: mit jedem einmal anmelden.
3. Danach können `pfQuest`, `pfQuest-turtle` und `pfExtend` gelöscht werden.

## Bedienung

| Wo | Aktion | Wirkung |
|---|---|---|
| Tracker | Klick auf Quest | Pfeil auf diese Quest, noch einmal: wieder nächstes Ziel |
| Tracker | linker Rand einer Quest | Aufgaben auf- und zuklappen |
| Tracker | Rechtsklick auf Quest | alle Aktionen |
| Tracker | Rechtsklick auf Kopfzeile | Sortierung, Sperre, Einstellungen |
| Karte | Klick auf Marker | Pfeil dorthin |
| Karte | Rechtsklick | alle Aktionen |
| Karte | Knopf „Quest List“ | alle Quests der Zone, nach Ketten eingerückt |
| Questliste | Klick auf Quest | Pfeil zum Questgeber, bei fehlender Vorquest zu dieser |
| Questliste, Tracker, Karte | Rechtsklick, „Details …“ | Text, Belohnungen, ganze Kette |
| Questlog | Knopf „Info“ | dasselbe Fenster |
| Gegner | Maus darauf | wahrscheinlichste Beute im Tooltip |
| Gegner | Strg + Alt | ganze Beuteliste |
| Pfeil | Mausrad | nächste / vorige Quest |
| Pfeil | Rechtsklick | Quest auswählen |
| Pfeil | Umschalt + Ziehen | verschieben, erst nach `/ww lock` |

Tracker, Pfeil und Minimap-Knopf sind fest; `/ww lock` löst und sperrt sie.

In einer Gruppe sieht jeder nur seine eigenen Quests. Wer den Fortschritt der
anderen sehen will, schaltet ihn unter „Party Quest Sharing“ ein; das müssen
alle tun.

Laufende NPCs verfolgt der Pfeil live, solange sie anvisiert sind (Questgeber in
der Nähe visiert er selbst an, abschaltbar). Das braucht `UnitXP_SP3` oder
SuperWoW; `/ww live` sagt, ob es läuft. UnitXP_SP3 nennt nur die Entfernung, die
Richtung steht deshalb erst nach einigen Schritten fest.

Befehle: `/ww`, `/ww arrow next|prev|auto|<Questname>`, `/ww tracker`,
`/ww list`, `/ww loot`, `/ww lock`, `/ww config`. Tastenbelegung im Spielmenü unter „Wegweiser“.

## Aufbau

- `init.lua` Startsperre und Umstieg, solange pfQuest noch läuft
- `targets.lua` welche Quest und welche Stelle der Pfeil ansteuert
- `arrow.lua` der Pfeil, `route.lua` die Punktlinie auf der Karte
- `tracker.lua`, `contextmenu.lua`, `config.lua` Oberfläche
- `questinfo.lua` Ketten, Zustand, Belohnungen; `questlist.lua`,
  `questdetails.lua`, `mobloot.lua` die Fenster dazu
- `live.lua` Verfolgung laufender NPCs
- `map.lua` Marker, Farben, Größen; `tools/marker.py` zeichnet die Symbole
- `db/`, `turtle/` Datenbank und Turtle-Ergänzungen

Neue Lua-Dateien beginnen mit `if WW_Blocked then return end`.

## Prüfen

Mit Lua 5.0 im Addon-Ordner: `lua test/run.lua` und `lua test/start.lua`.
Beide laden das ganze Addon in einem nachgebauten Client (`test/wow.lua`).
