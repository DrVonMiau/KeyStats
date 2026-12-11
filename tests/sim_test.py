"""Simulated-WoW tests for KeyStats (not shipped in the addon).

Run:  python -m venv .venv && .venv/bin/pip install lupa && .venv/bin/python tests/sim_test.py
"""
import os
import sys

import lupa

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

STUB = r'''
secret = {}
issecretvalue = function(v) return secret[v] == true end
SECRET = setmetatable({}, {}); secret[SECRET] = true
local Obj = {}
local function new() return setmetatable({_shown=true}, Obj) end
Obj.__index = function(t, k)
  if k=="SetText" then return function(self,s) rawset(self,"_text",s) end end
  if k=="Show" then return function(self) rawset(self,"_shown",true) end end
  if k=="Hide" then return function(self) rawset(self,"_shown",false) end end
  if k=="SetShown" then return function(self,v) rawset(self,"_shown",v and true or false) end end
  if k=="IsShown" then return function(self) return rawget(self,"_shown") end end
  if k=="GetParent" then return function(self) return rawget(self,"_parent") end end
  if k=="GetName" then return function(self) return rawget(self,"_name") end end
  if k=="IsVisible" then return function(self)
    local f = self
    while f do if not rawget(f,"_shown") then return false end; f = rawget(f,"_parent") end
    return true end end
  if k=="CreateFontString" or k=="CreateTexture" then return function() return new() end end
  if k=="SetScript" then return function(self,n,fn) rawset(self,"s_"..n,fn) end end
  if k=="SetHeight" then return function(self,h) rawset(self,"_h",h) end end
  if k=="GetLeft" then return function() return 500 end end
  if k=="GetTop" then return function() return 700 end end
  if k=="GetRight" then return function() return nil end end
  if k=="SetPoint" then return function(self,pt,rel) if not rawget(self,"_pt") then rawset(self,"_pt",pt); rawset(self,"_rel",rel) end end end
  if k=="SetChecked" then return function(self,v) rawset(self,"_checked",v and true or false) end end
  if k=="GetChecked" then return function(self) return rawget(self,"_checked") end end
  if k=="HookScript" then return function(self,n,fn) rawset(self,"h_"..n,fn) end end
  if k=="SetParent" then return function(self,p) rawset(self,"_parent",p) end end
  if k=="RegisterEvent" then return function(self,e) local r=rawget(self,"_ev") or {}; r[e]=true; rawset(self,"_ev",r) end end
  return function() end
end
frames = {}
CreateFrame = function(kind, name, parent)
  local f = new(); rawset(f, "_parent", parent); frames[#frames+1] = f; if name then _G[name] = f end; return f
end
date = function() return "2026-12-09 23:30" end
UIParent = new(); CharacterFrame = new(); PaperDollFrame = new(); newFrame = new
timers = {}
C_Timer = { After = function(d, fn) timers[#timers+1] = fn end }
function runTimers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
SlashCmdList = {}
chat = {}
print = function(s) chat[#chat+1] = s end

class = "SHAMAN"; specIdx = 2
specNames = {"Elemental", "Enhancement", "Restoration"}
C_SpecializationInfo = {
  GetSpecialization = function() return specIdx end,
  GetSpecializationInfo = function(i) return 260 + i, specNames[i] end,
}
UnitClass = function() return "Shaman", class end
st = { 152, 60, 168, 122, 102 }
UnitStat = function(u, i) return st[i], st[i], 0, 0 end
ap = 512
UnitAttackPower = function() return ap, 0, 0 end
UnitRangedAttackPower = function() return 100, 0, 0 end
GetCritChance = function() return 5.25 end
GetRangedCritChance = function() return 4 end
GetSpellCritChance = function(school) return school == 4 and 6.5 or 3 end
GetHitModifier = function() return 2 end
GetSpellHitModifier = function() return 1 end
GetCombatRatingBonus = function(cr) return 0 end
CR_HIT_MELEE, CR_HIT_RANGED, CR_HIT_SPELL = 6, 7, 8
GetMeleeHaste = function() return 3 end
UnitSpellHaste = function() return 1 end
GetSpellBonusDamage = function(school) return school == 3 and 40 or 20 end
heal = 120
GetSpellBonusHealing = function() return heal end
GetManaRegen = function() return 8.06, 2 end
UnitPowerMax = function() return 2805 end
UnitHealthMax = function() return 3425 end
'''

passed = 0
def check(name, got, want):
    global passed
    if got != want:
        print(f"FAIL {name}: got {got!r}, want {want!r}")
        sys.exit(1)
    passed += 1
    print(f"ok   {name}: {got!r}")

def load(extra=""):
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    L.execute(STUB + extra)
    src = open(os.path.join(BASE, "KeyStats.lua")).read()
    ns = L.table()
    L.execute("local f, ns = ...; f('KeyStats', ns)", L.eval("load")(src, "KeyStats.lua"), ns)
    G = L.globals()
    ev = [f for f in G.frames.values() if f["_ev"]][0]
    def fire(e, *a): ev["s_OnEvent"](ev, e, *a)
    fire("PLAYER_LOGIN")
    return L, G, ns, fire

L, G, ns, fire = load()
p = G.KeyStatsPanel
check("panel built beside the sheet", p is not None, True)

def dump(L, ns):
    ns.Refresh()
    return [r.label["_text"] + " = " + r.value["_text"] for r in ns.rows.values() if r.label["_shown"]]

def title(L, ns):
    ns.Refresh(); return ns.title["_text"]

check("enhancement title", title(L, ns), "Enhancement")
check("enhancement rows", dump(L, ns), [
    "Attack power = 512", "Strength = 152", "Agility = 60", "Crit chance = 5.25%",
    "Hit chance = 2.00%", "Haste = 3.00%", "Stamina = 168"])

# swap to resto: healer stats
L.execute("specIdx = 3"); fire("ACTIVE_TALENT_GROUP_CHANGED"); G.runTimers()
check("resto title", title(L, ns), "Restoration")
check("resto rows", dump(L, ns), [
    "Healing power = 120", "Intellect = 122", "Spirit = 102", "Spell crit = 6.50%",
    "Spell haste = 1.00%", "Mana regen (5s) = 40", "  while casting = 10", "Mana = 2805"])

# elemental: best school's spell power
L.execute("specIdx = 1")
check("elemental spell power: best school", dump(L, ns)[0], "Spell power = 40")

# gear swap shows the change, green up / red down
L.execute("specIdx = 3")
dump(L, ns)
fire("PLAYER_EQUIPMENT_CHANGED", 1, False)
L.execute("heal = 150; st[4] = 110"); fire("UNIT_STATS", "player"); G.runTimers()
r = dump(L, ns)
check("healing up shows +30 in green", r[0], "Healing power = |cff20ff20+30|r  150")
check("intellect down shows -12 in red", r[1], "Intellect = |cffff4040-12|r  110")
check("unchanged stat has no number", r[2], "Spirit = 102")
# a second item compares against what you had when the sheet opened
fire("PLAYER_EQUIPMENT_CHANGED", 2, False)
L.execute("heal = 125"); G.runTimers()
check("second swap: still against the start", dump(L, ns)[0], "Healing power = |cff20ff20+5|r  125")
# closing the sheet clears the numbers
p.s_OnHide(p); p.s_OnShow(p)
check("reopened: no old numbers", dump(L, ns)[0], "Healing power = 125")

# others' stat events are ignored; hidden values show '?'
L.execute("GetSpellBonusHealing = function() return SECRET end")
check("hidden value shows ?", dump(L, ns)[0], "Healing power = ?")
fire("UNIT_STATS", "party1")
check("party stats don't queue a refresh", len(list(G.timers.values())), 0)

# other classes
for cls, spec, first in (("WARRIOR", 3, "Armor = ?"), ("HUNTER", 1, "Ranged attack power = 100"),
                         ("MAGE", 1, "Spell power = 40"), ("PRIEST", 2, "Healing power = 120")):
    names = {"WARRIOR": '"Arms", "Fury", "Protection"', "PRIEST": '"Discipline", "Holy", "Shadow"'}.get(cls, '"A", "B", "C"')
    L, G, ns, fire = load(f'class = "{cls}"; specIdx = {spec}; specNames = {{ {names} }}')
    check(f"{cls} first row", dump(L, ns)[0], first)

# no spec info: the class's first spec
L, G, ns, fire = load('C_SpecializationInfo = nil')
check("no spec info: shaman shows elemental-style caster stats", title(L, ns), "Caster")

# Forever: the game's spec function says Restoration, but the talents are Enhancement
TREES = 'pts = {5, 31, 0}; trees = {"Elemental", "Enhancement", "Restoration"}; GetNumTalentTabs = function() return 3 end; C_SpecializationInfo.GetSpecialization = function() return 3 end; '
L, G, ns, fire = load(TREES + 'GetTalentTabInfo = function(t) return trees[t], 1234, pts[t], "bg" end')
check("talent points win (old format)", title(L, ns), "Enhancement")
check("talent points: melee rows", dump(L, ns)[0], "Attack power = 512")
L.execute("pts = {0, 5, 31}"); fire("CHARACTER_POINTS_CHANGED")
check("dual-spec swap follows the talents", title(L, ns), "Restoration")
L, G, ns, fire = load(TREES + 'GetTalentTabInfo = function(t) return 260 + t, trees[t], "desc", 1234, pts[t], "bg" end')
check("talent points win (new format)", title(L, ns), "Enhancement")
L, G, ns, fire = load(TREES + 'pts = {0, 0, 0}; GetTalentTabInfo = function(t) return trees[t], 1234, pts[t] end')
check("no talents spent: the game's spec", title(L, ns), "Restoration")
L, G, ns, fire = load(TREES + 'GetTalentTabInfo = function(t) return trees[t], 1234, pts[t] end')
G.SlashCmdList.KEYSTATS("spec")
out = list(G.chat.values())
check("/keystats spec explains", any("Enhancement=31" in l for l in out) and any("game: 3" in l for l in out), True)

# --- Forever's talents: one tree, spec columns (C_Traits) ------------------
TRAITS = """
grp = 1; spent = { [101] = { [11] = 0, [12] = 31, [13] = 0 }, [102] = { [11] = 0, [12] = 0, [13] = 31 } }
C_SpecializationInfo.GetSpecialization = function() return 3 end
C_SpecializationInfo.GetActiveSpecGroup = function() return grp end
C_SpecializationInfo.GetCombatConfigIDForSpecGroup = function(g) return 100 + g end
GetTalentTabInfo = function(t) return "x", 1, 0 end
C_Traits = {
  GetConfigInfo = function(c) return { treeIDs = { 7 } } end,
  GetGroupDisplayInfoByTreeID = function(t) return {
    { groupID = 13, displayName = "Restoration", orderIndex = 2 },
    { groupID = 11, displayName = "Elemental", orderIndex = 0 },
    { groupID = 12, displayName = "Enhancement", orderIndex = 1 } } end,
  GetGroupCurrencyInfo = function(c, ids)
    local out = {}
    for _, id in ipairs(ids) do out[#out+1] = { traitNodeGroupID = id, currencyInfos = { { spent = spent[c][id] } } } end
    return out end,
}
"""
L, G, ns, fire = load(TRAITS)
check("talent columns: enhancement (game says resto)", title(L, ns), "Enhancement")
check("talent columns: melee stats", dump(L, ns)[0], "Attack power = 512")
L.execute("grp = 2"); fire("ACTIVE_TALENT_GROUP_CHANGED")
check("dual spec group 2: restoration", title(L, ns), "Restoration")
check("saved diagnosis", "talent columns" in G.KeyStatsDB.diag.using, True)
check("saved diagnosis columns", G.KeyStatsDB.diag["columns 102"], "Elemental=0, Enhancement=0, Restoration=31")
# no group currency: count the ranks on each column's talents
L, G, ns, fire = load(TRAITS + """
C_Traits.GetGroupCurrencyInfo = nil
C_Traits.GetTreeNodes = function() return { 1, 2, 3, 4 } end
local nodes = { [1] = { groupIDs = { 11 }, ranksPurchased = 2 }, [2] = { groupIDs = { 12 }, ranksPurchased = 5 },
  [3] = { groupIDs = { 12 }, ranksPurchased = 3 }, [4] = { groupIDs = { 99 }, ranksPurchased = 9 } }
C_Traits.GetNodeInfo = function(c, id) return nodes[id] end
""")
check("talent ranks per column: enhancement", title(L, ns), "Enhancement")
# a druid's Restoration is healer, wherever its column is
L, G, ns, fire = load(TRAITS + 'class = "DRUID"; grp = 2')
check("druid restoration: healer stats", dump(L, ns)[0], "Healing power = 120")

# --- inside the character sheet, switchable ------------------------------------
SHEET = 'CharacterStatsPane = newFrame(); CharacterStatsPaneScrollBox = newFrame(); rawset(CharacterStatsPaneScrollBox, "_parent", CharacterStatsPane); rawset(CharacterStatsPaneScrollBox, "_name", "CharacterStatsPaneScrollBox"); '
L, G, ns, fire = load(SHEET + TRAITS)
p, lst, tg = G.KeyStatsPanel, G.CharacterStatsPaneScrollBox, G.KeyStatsToggle
check("in the sheet: inside the stats pane", L.eval("rawget(KeyStatsPanel, \"_parent\") == CharacterStatsPane"), True)
check("key stats shown, game list hidden", (p["_shown"], lst["_shown"]), (True, False))
check("key stats box ticked", tg["_checked"], True)
tg.SetChecked(tg, not tg["_checked"]); tg.s_OnClick(tg)
check("switched: game list back, unticked", (p["_shown"], lst["_shown"], tg["_checked"]), (False, True, False))
tg.SetChecked(tg, not tg["_checked"]); tg.s_OnClick(tg)
check("switched back to key stats", (p["_shown"], lst["_shown"]), (True, False))
lst["_shown"] = True; lst.h_OnShow(lst)
check("the game re-showing its list is undone", lst["_shown"], False)
G.SlashCmdList.KEYSTATS("")
check("/keystats switches too", lst["_shown"], True)
# Forever: the list sits in another frame than CharacterStatsPane, which stays hidden
L, G, ns, fire = load(TRAITS + 'CharacterStatsPane = newFrame(); rawset(CharacterStatsPane, "_shown", false); holder = newFrame(); CharacterStatsPaneScrollBox = newFrame(); rawset(CharacterStatsPaneScrollBox, "_parent", holder)')
check("panel goes in the frame that holds the list", L.eval('rawget(KeyStatsPanel, "_parent") == holder'), True)
check("and shows there, list hidden", (G.KeyStatsPanel.IsVisible(G.KeyStatsPanel), G.CharacterStatsPaneScrollBox["_shown"]), (True, False))
# if our panel can't show, the game's list stays: never a blank sheet
L, G, ns, fire = load(TRAITS + 'holder = newFrame(); CharacterStatsPaneScrollBox = newFrame(); rawset(CharacterStatsPaneScrollBox, "_parent", holder)')
L.execute('KeyStatsPanel.IsVisible = function() return false end; CharacterStatsPaneScrollBox:Show()')
G.CharacterStatsPaneScrollBox.h_OnShow(G.CharacterStatsPaneScrollBox)
check("panel not on screen: game list kept", G.CharacterStatsPaneScrollBox["_shown"], True)
G.SlashCmdList.KEYSTATS("spec")
check("/keystats spec names the frames", any("frames: list" in l for l in G.chat.values()), True)
# zebra: every other row shaded
L, G, ns, fire = load(SHEET + TRAITS); dump(L, ns)
bgs = [r.bg["_shown"] for r in ns.rows.values() if r.label["_shown"]]
check("zebra rows", bgs[:4], [True, False, True, False])
check("header names the spec", ns.title["_text"], "Enhancement")

# the switch as a fourth side tab; titles / equipment tabs hide key stats
TABS = SHEET + """
CharacterFrameCloseButton = newFrame()
for i = 1, 3 do
  local t = newFrame(); rawset(t, "_name", "PaperDollSidebarTab" .. i); _G["PaperDollSidebarTab" .. i] = t
  rawset(t, "Click", function(self) if rawget(self, "h_OnClick") then self.h_OnClick(self) end end)
  rawset(t, "GetSize", function() return 32, 32 end)
end
tabsHolder = newFrame()
PaperDollSidebarTab3.GetPoint = function() return "BOTTOMRIGHT", tabsHolder, "BOTTOMRIGHT", 0, 0 end
PaperDollSidebarTab2.GetPoint = function() return "RIGHT", PaperDollSidebarTab3, "LEFT", -4, 0 end
PaperDollSidebarTab1.GetPoint = function() return "RIGHT", PaperDollSidebarTab2, "LEFT", -4, 0 end
PaperDollSidebarTab3.ClearAllPoints = function(self) rawset(self, "_cleared", true) end
PaperDollSidebarTab3.SetPoint = function(self, p, rel, rp, x) if rawget(self, "_cleared") then rawset(self, "_x", x) end end
"""
L, G, ns, fire = load(TABS + TRAITS)
p, lst, tg = G.KeyStatsPanel, G.CharacterStatsPaneScrollBox, G.KeyStatsToggle
check("switch sits left of the close button", L.eval('KeyStatsToggle._pt == "RIGHT" and KeyStatsToggle._rel == CharacterFrameCloseButton'), True)
G.PaperDollSidebarTab2.Click(G.PaperDollSidebarTab2)
check("titles tab: key stats hidden, switch stays on", (p["_shown"], tg["_checked"]), (False, True))
G.PaperDollSidebarTab1.Click(G.PaperDollSidebarTab1)
check("back on the stats tab: key stats again", p["_shown"], True)
tg.SetChecked(tg, not tg["_checked"]); tg.s_OnClick(tg)
check("unticked: full list", (p["_shown"], tg["_checked"], G.KeyStatsDB.view), (False, False, "all"))

L, G, ns, fire = load(SHEET + TRAITS + 'KeyStatsDB = { view = "all" }')
check("choice kept after reload", (G.KeyStatsPanel["_shown"], G.CharacterStatsPaneScrollBox["_shown"]), (False, True))

# slash command
L, G, ns, fire = load()
G.SlashCmdList.KEYSTATS("")
check("/keystats turns it off", G.KeyStatsPanel["_shown"], False)
G.SlashCmdList.KEYSTATS("")
check("/keystats turns it back on", G.KeyStatsPanel["_shown"], True)
G.SlashCmdList.KEYSTATS("reset")
check("/keystats reset", "back beside" in list(G.chat.values())[-1], True)

print(f"\nALL {passed} CHECKS PASSED")
