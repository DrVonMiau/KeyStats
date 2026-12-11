-- KeyStats: a short list of the stats that matter for your spec, shown beside
-- the character sheet. When you change gear, each stat shows how much it
-- went up or down (green / red), so comparing items needs no scrolling.
--
--   /keystats         turn the panel on or off
--   /keystats reset   put it back beside the character sheet

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Reading values safely (in combat the game may hide them)
---------------------------------------------------------------------------
local issecret = issecretvalue or function() return false end

local function Num(f, ...)
	if type(f) ~= "function" then return nil end
	local ok, v = pcall(f, ...)
	if not ok or v == nil or issecret(v) or type(v) ~= "number" then return nil end
	return v
end

local function Sum(...)
	local t = 0
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if v == nil or issecret(v) or type(v) ~= "number" then return nil end
		t = t + v
	end
	return t
end

local function Call(f, ...)
	if type(f) ~= "function" then return nil end
	return pcall(f, ...)
end

local function Stat(i)
	local ok, _, eff = Call(UnitStat, "player", i)
	if ok and type(eff) == "number" and not issecret(eff) then return eff end
end

local function AP()
	local ok, base, pos, neg = Call(UnitAttackPower, "player")
	if ok then return Sum(base, pos or 0, neg or 0) end
end

local function RangedAP()
	local ok, base, pos, neg = Call(UnitRangedAttackPower, "player")
	if ok then return Sum(base, pos or 0, neg or 0) end
end

-- rating bonus plus the flat modifier (talents, gear)
local function Rating(cr)
	if not cr then return 0 end
	return Num(GetCombatRatingBonus, cr) or 0
end

local function MeleeHit()
	local m = Num(GetHitModifier)
	if not m then return nil end
	return m + Rating(CR_HIT_MELEE)
end

local function RangedHit()
	local m = Num(GetRangedHitModifier) or Num(GetHitModifier)
	if not m then return nil end
	return m + Rating(CR_HIT_RANGED)
end

local function SpellHit()
	local m = Num(GetSpellHitModifier)
	if not m then return nil end
	return m + Rating(CR_HIT_SPELL)
end

-- best of the magic schools (2 holy ... 7 arcane)
local function BestSchool(f)
	local best
	for school = 2, 7 do
		local v = Num(f, school)
		if v and (not best or v > best) then best = v end
	end
	return best or Num(f)
end

local function SpellCrit() return BestSchool(GetSpellCritChance) end
local function SpellPower() return BestSchool(GetSpellBonusDamage) end

local function RangedHaste()
	local ok, a, b = Call(GetRangedHaste)
	if ok then return Sum(a, b or 0) end
end

local function Defense()
	local ok, base, mod = Call(UnitDefenseSkill, "player")
	if ok then return Sum(base, mod or 0) end
end

local function Armor()
	local ok, _, eff = Call(UnitArmor, "player")
	if ok and type(eff) == "number" and not issecret(eff) then return eff end
end

-- mana per 5 seconds: { not casting, while casting }
local function Regen()
	local ok, base, casting = Call(GetManaRegen)
	if not ok or type(base) ~= "number" or issecret(base) or issecret(casting) then return nil end
	return base * 5, (casting or 0) * 5
end

---------------------------------------------------------------------------
-- What each role shows
---------------------------------------------------------------------------
local INT, PCT = "%d", "%.2f%%"

local S = {
	ap        = { "Attack power", AP, INT },
	rap       = { "Ranged attack power", RangedAP, INT },
	str       = { "Strength", function() return Stat(1) end, INT },
	agi       = { "Agility", function() return Stat(2) end, INT },
	sta       = { "Stamina", function() return Stat(3) end, INT },
	int       = { "Intellect", function() return Stat(4) end, INT },
	spi       = { "Spirit", function() return Stat(5) end, INT },
	crit      = { "Crit chance", function() return Num(GetCritChance) end, PCT },
	rcrit     = { "Crit chance", function() return Num(GetRangedCritChance) end, PCT },
	scrit     = { "Spell crit", SpellCrit, PCT },
	hit       = { "Hit chance", MeleeHit, PCT },
	rhit      = { "Hit chance", RangedHit, PCT },
	shit      = { "Spell hit", SpellHit, PCT },
	haste     = { "Haste", function() return Num(GetMeleeHaste) end, PCT },
	rhaste    = { "Haste", RangedHaste, PCT },
	shaste    = { "Spell haste", function() return Num(UnitSpellHaste, "player") end, PCT },
	sp        = { "Spell power", SpellPower, INT },
	heal      = { "Healing power", function() return Num(GetSpellBonusHealing) end, INT },
	regen     = { "Mana regen (5s)", function() return (Regen()) end, INT },
	cregen    = { "  while casting", function() return select(2, Regen()) end, INT },
	mana      = { "Mana", function() return Num(UnitPowerMax, "player", 0) end, INT },
	health    = { "Health", function() return Num(UnitHealthMax, "player") end, INT },
	armor     = { "Armor", Armor, INT },
	defense   = { "Defense", Defense, INT },
	dodge     = { "Dodge", function() return Num(GetDodgeChance) end, PCT },
	parry     = { "Parry", function() return Num(GetParryChance) end, PCT },
	block     = { "Block", function() return Num(GetBlockChance) end, PCT },
}
ns.S = S

local ROLES = {
	melee  = { name = "Melee", "ap", "str", "agi", "crit", "hit", "haste", "sta" },
	ranged = { name = "Ranged", "rap", "agi", "rcrit", "rhit", "rhaste", "sta" },
	caster = { name = "Caster", "sp", "int", "scrit", "shit", "shaste", "regen", "cregen" },
	healer = { name = "Healer", "heal", "int", "spi", "scrit", "shaste", "regen", "cregen", "mana" },
	tank   = { name = "Tank", "armor", "defense", "dodge", "parry", "block", "sta", "health" },
}
ns.ROLES = ROLES

-- class -> role per spec (1-3, the talent columns left to right); a single
-- role means every spec
local CLASS = {
	WARRIOR = { "melee", "melee", "tank" },
	PALADIN = { "healer", "tank", "melee" },
	HUNTER = "ranged",
	ROGUE = "melee",
	PRIEST = { "healer", "healer", "caster" },
	SHAMAN = { "caster", "melee", "healer" },
	MAGE = "caster",
	WARLOCK = "caster",
	DRUID = { "caster", "melee", "healer" },
	DEATHKNIGHT = "melee",
}

-- spec names that settle the role on their own (Holy and Restoration heal
-- for every class that has them)
local BY_NAME = {
	Elemental = "caster", Enhancement = "melee", Restoration = "healer",
	Arms = "melee", Fury = "melee", Protection = "tank",
	Holy = "healer", Retribution = "melee", Discipline = "healer", Shadow = "caster",
	Balance = "caster", Feral = "melee", ["Feral Combat"] = "melee",
}

local function Str(v)
	if type(v) == "string" and not issecret(v) then return v end
end

---------------------------------------------------------------------------
-- Which spec: Forever keeps a class's talents in one tree whose spec columns
-- are node groups; the old per-tree points read 0 there. The spec is the
-- column with the most points spent, in the active dual-spec group's talents.
---------------------------------------------------------------------------
local function Configs()
	local out = {}
	local S, CT = C_SpecializationInfo, C_ClassTalents
	if S and S.GetActiveSpecGroup and S.GetCombatConfigIDForSpecGroup then
		local g = Num(S.GetActiveSpecGroup)
		local c = g and Num(S.GetCombatConfigIDForSpecGroup, g)
		if c then out[#out + 1] = c end
	end
	local c = CT and Num(CT.GetActiveConfigID)
	if c and c ~= out[1] then out[#out + 1] = c end
	return out
end

-- -> { { name, points }, ... } left to right, or nil
local function Columns(config)
	local T = C_Traits
	if not (T and T.GetConfigInfo and T.GetGroupDisplayInfoByTreeID) then return nil end
	local ok, info = Call(T.GetConfigInfo, config)
	local tree = ok and type(info) == "table" and type(info.treeIDs) == "table" and info.treeIDs[1]
	if type(tree) ~= "number" or issecret(tree) then return nil end
	local ok2, groups = Call(T.GetGroupDisplayInfoByTreeID, tree)
	if not (ok2 and type(groups) == "table" and groups[1]) then return nil end
	local cols = {}
	for i, g in ipairs(groups) do
		if type(g) == "table" and g.groupID then
			cols[#cols + 1] = { id = g.groupID, name = Str(g.displayName), order = tonumber(g.orderIndex) or i, seq = i, points = 0 }
		end
	end
	table.sort(cols, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		return a.seq < b.seq
	end)
	local byID = {}
	for i, c in ipairs(cols) do byID[c.id] = c end

	-- points spent per column, as the talent frame heads them
	local found
	if T.GetGroupCurrencyInfo then
		local ids = {}
		for i, c in ipairs(cols) do ids[i] = c.id end
		local ok3, spent = Call(T.GetGroupCurrencyInfo, config, ids)
		if ok3 and type(spent) == "table" then
			for _, g in ipairs(spent) do
				local cur = type(g) == "table" and type(g.currencyInfos) == "table" and g.currencyInfos[1]
				local c = cur and byID[g.traitNodeGroupID]
				if c and type(cur.spent) == "number" and not issecret(cur.spent) then
					c.points, found = cur.spent, true
				end
			end
		end
	end
	-- otherwise add up the ranks bought on each column's talents
	if not found and T.GetTreeNodes and T.GetNodeInfo then
		local ok4, nodes = Call(T.GetTreeNodes, tree)
		if ok4 and type(nodes) == "table" then
			for _, id in ipairs(nodes) do
				local ok5, n = Call(T.GetNodeInfo, config, id)
				if ok5 and type(n) == "table" and type(n.groupIDs) == "table" then
					local rank = n.ranksPurchased
					if type(rank) ~= "number" or issecret(rank) then rank = 0 end
					if rank > 0 then
						for _, gid in ipairs(n.groupIDs) do
							local c = byID[gid]
							if c then c.points = c.points + rank; break end
						end
					end
				end
			end
		end
	end
	return cols
end

-- One talent tab of the older kind: its name and points spent. Older
-- clients return name, icon, points...; newer ones id, name, description, icon, points...
local function Tree(tab)
	local r = { Call(GetTalentTabInfo, tab) }
	if not r[1] then return nil end
	local name, points
	if type(r[2]) == "number" then name, points = r[3], r[6] else name, points = r[2], r[4] end
	if type(points) ~= "number" or issecret(points) then return nil end
	return Str(name), points
end

local function Best(list)
	local best, pts
	for i, c in ipairs(list) do
		if c.points > 0 and (not pts or c.points > pts) then best, pts = i, c.points end
	end
	return best
end

-- -> spec index, spec name, how it was found
local function SpecIndex()
	for _, config in ipairs(Configs()) do
		local cols = Columns(config)
		local i = cols and Best(cols)
		if i then return i, cols[i].name, "talent columns" end
	end
	local tabs = {}
	for tab = 1, (Num(GetNumTalentTabs) or 3) do
		local name, pts = Tree(tab)
		tabs[tab] = { name = name, points = pts or 0 }
	end
	local i = Best(tabs)
	if i then return i, tabs[i].name, "talent tabs" end
	local C = C_SpecializationInfo
	i = Num((C and C.GetSpecialization) or GetSpecialization)
	if i and i > 0 then
		local ok, _, name = Call((C and C.GetSpecializationInfo) or GetSpecializationInfo, i)
		return i, ok and Str(name) or nil, "game spec"
	end
end
ns.SpecIndex = SpecIndex

function ns.Role()
	local _, class = UnitClass("player")
	local r = CLASS[class] or "melee"
	local spec, specName = SpecIndex()
	if type(r) == "table" then r = (specName and BY_NAME[specName]) or r[spec or 1] or r[1] end
	return r, specName
end

---------------------------------------------------------------------------
-- The panel: inside the character sheet in place of the stat list (a button
-- switches between the two), or a box beside the sheet if that list isn't there
---------------------------------------------------------------------------
local db
local W, ROW, PAD, HEAD = 250, 20, 6, 26
local panel, title, rows, toggle = nil, nil, {}, nil
local values, baseline = {}, nil -- baseline: values before the first gear change
local role, inSheet

local function StatList()
	return _G.CharacterStatsPaneScrollBox
end

local function DefaultPoint()
	panel:ClearAllPoints()
	local tab = _G.PaperDollSidebarTab1
	if tab and tab.GetRight and tab:GetRight() then
		panel:SetPoint("TOPLEFT", tab, "TOPRIGHT", 6, 0)
	else
		panel:SetPoint("TOPLEFT", CharacterFrame, "TOPRIGHT", 4, -40)
	end
end

local function Place()
	if inSheet then return end
	if db.pos then
		panel:ClearAllPoints()
		panel:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", db.pos[1], db.pos[2])
	else
		DefaultPoint()
	end
end

-- A texture from the game's own art (an atlas), or a plain color if this
-- client doesn't have it.
local function Art(tex, atlas, r, g, b, a)
	local ok = tex.SetAtlas and pcall(tex.SetAtlas, tex, atlas)
	if ok and tex.GetAtlas and tex:GetAtlas() then return end
	tex:SetColorTexture(r, g, b, a)
end

-- Rows like the game's stat list: gold label left, value right, every
-- other row shaded ("zebra").
local function Row(i)
	local r = rows[i]
	if r then return r end
	r = {}
	local top = -(PAD + HEAD + 4 + (i - 1) * ROW)
	r.bg = panel:CreateTexture(nil, "BACKGROUND")
	r.bg:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, top)
	r.bg:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, top)
	r.bg:SetHeight(ROW)
	Art(r.bg, "UI-Character-Info-Line-Bounce", 1, 1, 1, 0.07)
	r.bg:SetShown(i % 2 == 1)
	r.label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	r.label:SetPoint("LEFT", r.bg, "LEFT", 10, 0)
	r.label:SetJustifyH("LEFT")
	r.value = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.value:SetPoint("RIGHT", r.bg, "RIGHT", -10, 0)
	r.value:SetJustifyH("RIGHT")
	rows[i] = r
	return r
end

local function Delta(key, v, fmt)
	local b = baseline and baseline[key]
	if not (b and v) then return "" end
	local d = v - b
	if math.abs(d) < (fmt == PCT and 0.005 or 0.5) then return "" end
	local s = (fmt == PCT) and string.format("%+.2f", d) or string.format("%+d", math.floor(d + 0.5))
	return (d > 0 and "|cff20ff20" or "|cffff4040") .. s .. "|r  "
end

-- what the game reports about talents and spec, kept in the saved data
local function Diagnose()
	local d = { time = date and date("%Y-%m-%d %H:%M") or "" }
	local i, name, how = SpecIndex()
	d.using = tostring(i) .. " " .. tostring(name) .. " (" .. tostring(how) .. ") -> " .. tostring((ns.Role()))
	local cfg = Configs()
	d.configs = table.concat(cfg, ", ")
	for _, config in ipairs(cfg) do
		local cols = Columns(config)
		local parts = {}
		for _, c in ipairs(cols or {}) do parts[#parts + 1] = tostring(c.name) .. "=" .. c.points end
		d["columns " .. config] = cols and table.concat(parts, ", ") or "none"
	end
	local tabs = {}
	for tab = 1, (Num(GetNumTalentTabs) or 3) do
		local n, pts = Tree(tab)
		tabs[#tabs + 1] = tostring(n) .. "=" .. tostring(pts)
	end
	d.tabs = table.concat(tabs, ", ")
	local C = C_SpecializationInfo
	local g = Num((C and C.GetSpecialization) or GetSpecialization)
	local ok, _, gn = Call((C and C.GetSpecializationInfo) or GetSpecializationInfo, g or 0)
	local list = StatList()
	local function nm(f) return f and (f.GetName and f:GetName() or "unnamed") or "none" end
	d.frames = "list " .. nm(list) .. " in " .. nm(list and list:GetParent()) .. ", panel visible " ..
		tostring(panel and panel:IsVisible()) .. ", list visible " .. tostring(list and list:IsVisible())
	d.game = tostring(g) .. " " .. tostring(ok and gn) .. ", group " ..
		tostring(Num(C and C.GetActiveSpecGroup) or Num(GetActiveTalentGroup))
	return d
end
ns.Diagnose = Diagnose

function ns.Refresh()
	if not panel or not panel:IsShown() then return end
	local specName
	role, specName = ns.Role()
	local list = ROLES[role]
	title:SetText(specName or list.name)
	local n = 0
	for _, key in ipairs(list) do
		local s = S[key]
		local v = s[2]()
		values[key] = v
		n = n + 1
		local r = Row(n)
		r.label:SetText(s[1])
		local shown = v and (s[3] == INT and math.floor(v + 0.5) or v)
		r.value:SetText(v and (Delta(key, v, s[3]) .. string.format(s[3], shown)) or "?")
		r.label:Show(); r.value:Show(); r.bg:SetShown(n % 2 == 1)
	end
	for i = n + 1, #rows do rows[i].label:Hide(); rows[i].value:Hide(); rows[i].bg:Hide() end
	if not inSheet then panel:SetHeight(PAD * 2 + HEAD + 4 + n * ROW) end
	if db then db.diag = Diagnose() end
end

-- Refresh once, a moment later (stat events come in bursts)
local queued
local function Queue()
	if queued or not panel or not panel:IsShown() then return end
	queued = true
	C_Timer.After(0.15, function() queued = false; ns.Refresh() end)
end

-- In the sheet: key stats or the game's full list, one at a time. The game's
-- list is hidden only once ours is really on screen, so the sheet never ends
-- up blank.
local sidebar = 1 -- which of the sheet's side tabs is open (1 = stats)

function ns.ApplyView()
	if not panel then return end
	if inSheet then
		local all = db.view == "all"
		local list = StatList()
		panel:SetShown(not all and sidebar == 1)
		if all then
			if sidebar == 1 then list:Show() end
		elseif list:IsVisible() or panel:IsVisible() then
			-- the sheet is open: swap only if our panel shows
			if panel:IsVisible() then list:Hide() else list:Show() end
		end
		if toggle and toggle.SetSelected then toggle:SetSelected(not all) end
	else
		panel:SetShown(db.enabled ~= false)
	end
end

-- The switch: the game's own checkbox on the title bar, by the close button.
-- Ticked: key stats. Unticked: the game's full list.
local function MakeSwitch(parent)
	local b = CreateFrame("CheckButton", "KeyStatsToggle", _G.PaperDollFrame or parent, "UICheckButtonTemplate")
	b:SetSize(24, 24)
	local close = _G.CharacterFrameCloseButton or (CharacterFrame and CharacterFrame.CloseButton)
	if close then
		b:SetPoint("RIGHT", close, "LEFT", -4, 0)
	else
		b:SetPoint("TOPRIGHT", CharacterFrame, "TOPRIGHT", -36, -2)
	end
	b:SetFrameStrata("HIGH")
	local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("RIGHT", b, "LEFT", -1, 1)
	label:SetText("Key stats")
	b.label = label
	function b:SetSelected(on) self:SetChecked(on) end
	b:SetScript("OnClick", function(self)
		db.view = self:GetChecked() and "key" or "all"
		ns.ApplyView()
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText("Key stats")
		GameTooltip:AddLine("Ticked: only the stats that matter for your spec. Unticked: the game's full list.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

-- follow the sheet's side tabs (stats, titles, equipment)
local function FollowTabs()
	if type(hooksecurefunc) == "function" and PaperDollFrame_SetSidebar then
		hooksecurefunc("PaperDollFrame_SetSidebar", function(_, index)
			if type(index) == "number" then sidebar = index; ns.ApplyView() end
		end)
	end
	for i = 1, 3 do
		local t = _G["PaperDollSidebarTab" .. i]
		if t and t.HookScript then
			t:HookScript("OnClick", function() sidebar = i; ns.ApplyView() end)
		end
	end
end

local function Backdrop(f, alpha)
	if not f.SetBackdrop then return end
	f:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 14,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	f:SetBackdropColor(0.05, 0.05, 0.05, alpha)
	f:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
end

local function Build()
	if panel or not CharacterFrame then return end
	local list = StatList()
	local holder = list and list.GetParent and list:GetParent()
	inSheet = holder ~= nil
	local parent = holder or _G.PaperDollFrame or CharacterFrame
	panel = CreateFrame("Frame", "KeyStatsPanel", parent, "BackdropTemplate")
	-- a header bar like the game's "General"
	local head = panel:CreateTexture(nil, "BACKGROUND")
	head:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -PAD)
	head:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, -PAD)
	head:SetHeight(HEAD)
	Art(head, "UI-Character-Info-Title", 0.35, 0.27, 0.12, 0.8)
	title = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	title:SetPoint("CENTER", head, "CENTER", 0, 0)
	-- a fresh look at the sheet starts without old +/- numbers
	panel:SetScript("OnShow", function()
		baseline = nil
		ns.Refresh()
		if inSheet and db.view ~= "all" and panel:IsVisible() then StatList():Hide() end
	end)
	panel:SetScript("OnHide", function() baseline = nil end)

	if inSheet then
		-- take the stat list's place, inside the frame that holds it
		panel:SetAllPoints(list)
		panel:SetFrameLevel((list:GetFrameLevel() or 1) + 5)
		-- the game shows its list again when you come back to the tab: keep our choice
		list:HookScript("OnShow", function() ns.ApplyView() end)
		toggle = MakeSwitch(parent)
		FollowTabs()
	else
		-- a box beside the sheet; drag to move
		panel:SetSize(W, 100)
		panel:SetFrameStrata("HIGH")
		Backdrop(panel, 0.9)
		panel:SetMovable(true)
		panel:EnableMouse(true)
		panel:RegisterForDrag("LeftButton")
		panel:SetScript("OnDragStart", panel.StartMoving)
		panel:SetScript("OnDragStop", function(self)
			self:StopMovingOrSizing()
			local l, t = self:GetLeft(), self:GetTop()
			local cl, ct = CharacterFrame:GetLeft(), CharacterFrame:GetTop()
			if l and t and cl and ct then
				db.pos = { l - cl, t - ct }
				Place()
			end
		end)
		Place()
	end
	ns.panel, ns.rows, ns.title, ns.toggle = panel, rows, title, toggle
	ns.ApplyView()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local EVENTS = {
	"PLAYER_LOGIN", "PLAYER_EQUIPMENT_CHANGED", "UNIT_STATS", "UNIT_ATTACK_POWER",
	"UNIT_RANGED_ATTACK_POWER", "UNIT_ATTACK_SPEED", "UNIT_SPELL_HASTE", "UNIT_RESISTANCES",
	"UNIT_MAXHEALTH", "UNIT_MAXPOWER", "UNIT_AURA", "COMBAT_RATING_UPDATE", "SPELL_POWER_CHANGED",
	"PLAYER_DAMAGE_DONE_MODS", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
	"PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_REGEN_ENABLED",
}
for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end

ev:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_LOGIN" then
		KeyStatsDB = KeyStatsDB or {}
		db = KeyStatsDB
		Build()
		return
	end
	if not panel then return end
	if unit and type(unit) == "string" and unit:sub(1, 4) ~= "play" and event:sub(1, 5) == "UNIT_" then
		return -- someone else's stats
	end
	if event == "PLAYER_EQUIPMENT_CHANGED" and panel:IsShown() then
		-- compare against what you wore when you opened the sheet
		if not baseline then
			baseline = {}
			for k, v in pairs(values) do baseline[k] = v end
		end
	end
	Queue()
end)

SLASH_KEYSTATS1 = "/keystats"
SlashCmdList.KEYSTATS = function(msg)
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	if not db then return end
	local P = function(s) print("|cffffd100KeyStats|r: " .. s) end
	if msg == "spec" then
		local d = Diagnose()
		db.diag = d
		for _, k in ipairs({ "using", "configs", "tabs", "game", "frames" }) do P(k .. ": " .. tostring(d[k])) end
		for k, v in pairs(d) do
			if k:sub(1, 8) == "columns " then P(k .. ": " .. v) end
		end
		return
	end
	if inSheet then
		db.view = (db.view == "all") and "key" or "all"
		ns.ApplyView()
		P(db.view == "all" and "showing the game's full list." or "showing key stats.")
		return
	end
	if msg == "reset" then
		db.pos = nil
		if panel then Place() end
		P("back beside the character sheet.")
		return
	end
	db.enabled = db.enabled == false
	ns.ApplyView()
	P(db.enabled and "on." or "off.")
end
