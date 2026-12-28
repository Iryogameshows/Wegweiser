if WW_Blocked then return end pfQuestChangelog:Register("Wegweiser", {
{ ["version"] = "1.3.0", ["date"] = "2026-12-29", ["notes"] = {
"Party: everyone only sees their own quests. Sharing progress is off by default, and when turned on, party quests are listed below your own instead of replacing them.",
"Tracker, arrow and minimap button are locked in place. /ww lock unlocks them."
} },
{ ["version"] = "1.2.0", ["date"] = "2026-12-27", ["notes"] = {
"Arrow, map and minimap follow walking NPCs live. Needs UnitXP_SP3 or SuperWoW; /ww live shows whether it works."
} },
{ ["version"] = "1.1.0", ["date"] = "2026-12-27", ["notes"] = {
"Replaces pfExtend: creature loot in tooltips, quest list with quest chains on the map, quest details with rewards.",
"Tracker: the whole left side folds a quest, and every quest now has something to unfold."
} },
{ ["version"] = "1.0.0", ["date"] = "2026-12-27", ["notes"] = {
"First release, based on pfQuest 8.0.51 and pfQuest-turtle 1.0.39.",
"Arrow: pick any quest by clicking it in the tracker, on the map or in the arrow menu. It leads across zones and shows yards and progress.",
"Tracker: distance and zone for every quest, sorting by level, distance or zone, one-click folding, right-click menu.",
"Map: new markers with clearly different quest colors, separate sizes, up to three areas per objective, selected quest highlighted.",
"Settings: own pages for tracker and arrow, plus and minus buttons instead of text fields."
} },
}, "lua")
