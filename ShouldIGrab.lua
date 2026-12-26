-- Should I grab?: what the herb or ore vein in front of you brings on average, right behind its name.
-- The game gives the object it would interact with ("softinteract") a nameplate. This addon
-- hangs its own text on that nameplate and never changes anything drawn there by the game or
-- by other addons, so it works alone and together with e.g. Lueur.
local ADDON, ns = ...

local UNIT = "softinteract"
local INTERVAL = 0.1        -- seconds between two looks at the target
local NAME_GRACE = 0.4      -- seconds to wait for a visible name (Lueur fades its own in)
local PRICE_TTL = 60        -- seconds a price is kept
local MISSING_TTL = 5       -- the same for "no price" (TSM may still be loading)
local GAP = 6               -- between the name and the value
local PRIOR_ALL, PRIOR_NODE = 10, 5 -- gathers the loot data weighs against your own

local DEFAULTS = { source = "dbmarket", scale = 100, cvars = true, untrained = false }

local L = {
	NO_PRICE = "no price",
	HELP = "Commands:\n  /grab scale <50-200> - text size in percent\n  /grab source <TSM price source> - e.g. dbmarket\n  /grab cvars - let the addon switch on the game's object names on/off\n  /grab list - all herbs and veins by value\n  /grab untrained - also show nodes of professions you do not have on/off\n  /grab debug - what the addon sees right now",
	SOURCE = "Price source: %s", BAD_SOURCE = "TSM does not know this price source: %s",
	SCALE = "Text size: %d%%", CVARS = "Switch on object names: %s", UNTRAINED = "Nodes of other professions: %s",
	ON = "on", OFF = "off", COMBAT = "Not possible in combat.",
	LIST = "Average value per node (* = estimated chances)",
	YIELD = "Your yield: herbs %.2fx the usual amount (%d gathers), %.1f taps per vein (%d veins)",
}
if GetLocale() == "deDE" then
	L.NO_PRICE = "kein Preis"
	L.HELP = "Befehle:\n  /grab scale <50-200> - Textgröße in Prozent\n  /grab source <TSM-Preisquelle> - z. B. dbmarket\n  /grab cvars - ob das Addon die Objektnamen des Spiels einschaltet, an/aus\n  /grab list - alle Kräuter und Erzadern nach Wert\n  /grab untrained - auch Vorkommen von Berufen zeigen, die du nicht hast, an/aus\n  /grab debug - was das Addon gerade sieht"
	L.SOURCE, L.BAD_SOURCE = "Preisquelle: %s", "TSM kennt diese Preisquelle nicht: %s"
	L.SCALE, L.CVARS = "Textgröße: %d%%", "Objektnamen einschalten: %s"
	L.UNTRAINED = "Vorkommen anderer Berufe: %s"
	L.ON, L.OFF, L.COMBAT = "an", "aus", "Im Kampf nicht möglich."
	L.LIST = "Durchschnittswert pro Vorkommen (* = geschätzte Chancen)"
	L.YIELD = "Deine Ausbeute: Kräuter %.2f-mal die übliche Menge (%d Ernten), %.1f Schläge pro Ader (%d Adern)"
end

local db, cdb

local function Print(text) print("|cff66dd66Should I grab?|r " .. text) end

-- Names and GUIDs can be "secret" to addons in some places: treat them as unknown there.
local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

local function Call(func, ...)
	if not func then return nil end
	local ok, value = pcall(func, ...)
	if ok then return Plain(value) end
end

---------------------------------------------------------------------------
-- Value of a node
---------------------------------------------------------------------------

local prices = {} -- itemID -> { value or nil, time it runs out }

local function Price(itemID)
	local now, cached = GetTime(), prices[itemID]
	if cached and now < cached[2] then return cached[1] end
	local value = TSM_API and Call(TSM_API.GetCustomPriceValue, db.source, "i:" .. itemID)
	if type(value) ~= "number" or value <= 0 then value = nil end
	prices[itemID] = { value, now + (value and PRICE_TTL or MISSING_TTL) }
	return value
end

-- How your own gathers compare to the loot data (1 = the same): the amount of the herb for
-- herbs, the number of taps for veins. All nodes of a kind together first, then the single one.
local function Yield(kind, key)
	local n, sum = 0, 0
	for _, own in pairs(cdb[kind]) do n, sum = n + own.n, sum + own.ratio end
	local all = (PRIOR_ALL + sum) / (PRIOR_ALL + n)
	local own = key and cdb[kind][key]
	if not own then return all, n end
	return (PRIOR_NODE * all + own.ratio) / (PRIOR_NODE + own.n), n
end

-- Returns the average value in copper (nil without any price) and whether the herb or ore
-- itself has no price.
local function NodeValue(node)
	local total, missing = nil, false
	local yield = Yield(node.kind, node.key)
	for index, loot in ipairs(node) do
		local amount = loot[2] * loot[3]
		if node.kind == "vein" then
			amount = amount * node.taps * yield -- (every tap can give everything)
		elseif index == 1 then
			amount = amount * yield
		end
		local price = Price(loot[1])
		if price then
			total = (total or 0) + price * amount
		elseif index == 1 then
			missing = true
		end
	end
	return total, missing
end

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------

local function Coin(kind) return "|TInterface\\MoneyFrame\\UI-" .. kind .. "Icon:0:0:1:0|t" end
local GOLD, SILVER, COPPER = Coin("Gold"), Coin("Silver"), Coin("Copper")

-- Numbers in the color of their coin
local function Gold(n) return "|cffffd700" .. n .. "|r" .. GOLD end
local function Silver(n) return "|cffc7c7cf" .. n .. "|r" .. SILVER end
local function Copper(n) return "|cffeda55f" .. n .. "|r" .. COPPER end

local function Money(copper)
	copper = math.floor(copper + 0.5)
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	if g >= 100 then return Gold(g) end
	if g > 0 then return Gold(g) .. " " .. Silver(s) end
	if s > 0 then return Silver(s) .. " " .. Copper(c) end
	return Copper(c)
end

local function ItemIcon(itemID)
	local icon = C_Item and Call(C_Item.GetItemIconByID, itemID)
	return icon and ("|T" .. icon .. ":0:0:0:0:64:64:5:59:5:59|t") or ""
end

local function ValueText(node)
	local total, missing = NodeValue(node)
	if not total then return "|cff999999" .. L.NO_PRICE .. "|r" end
	-- (without a price for the herb or ore itself the sum is only a lower limit)
	return "|cffcccccc" .. (missing and ">" or "~") .. "|r" .. Money(total)
end

---------------------------------------------------------------------------
-- Which node
---------------------------------------------------------------------------

local function ObjectID(guid)
	return type(guid) == "string" and tonumber(guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)")) or nil
end

-- Some herbs have more object numbers than the loot data knows: those are found by their
-- name, which is the name of the herb item in every client language.
local byName, namesMissing, namesAt = {}, true, 0

local function NodeByName(name)
	if not name then return nil end
	if namesMissing and GetTime() >= namesAt then
		namesMissing, namesAt = false, GetTime() + 5
		for id, node in pairs(ns.nodes) do
			local herb = C_Item and node.kind == "herb" and Call(C_Item.GetItemNameByID, node[1][1])
			if node.kind ~= "herb" then
				-- (a vein is not named after its ore)
			elseif not herb or herb == "" then
				namesMissing = true
				if C_Item then Call(C_Item.RequestLoadItemDataByID, node[1][1]) end
			elseif not byName[herb] or #node > #byName[herb].node or (#node == #byName[herb].node and id < byName[herb].id) then
				byName[herb] = { id = id, node = node }
			end
		end
	end
	return byName[name] and byName[name].node
end

local SKILL_LINES = { herb = 182, vein = 186 }
local trained, trainedUntil = {}, 0

-- Does the character have the profession? Only false when the game clearly says no.
local function Trained(kind)
	if GetTime() >= trainedUntil then trained, trainedUntil = {}, GetTime() + 5 end
	if trained[kind] == nil then
		trained[kind] = true
		if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and (Call(C_SkillInfo.GetNumSkillLines) or 0) > 0 then
			local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, SKILL_LINES[kind])
			if ok and info == nil then
				trained[kind] = false
			elseif ok and type(info) == "table" and Plain(info.maxRank) == 0 then
				trained[kind] = false
			end
		end
	end
	return trained[kind]
end

-- The herb or vein the game points at: its loot data, name and GUID
local function CurrentNode()
	if Call(UnitIsGameObject, UNIT) ~= true then return nil end
	local guid, name = Call(UnitGUID, UNIT), Call(UnitName, UNIT)
	local node = ns.nodes[ObjectID(guid) or 0] or NodeByName(name)
	if node and (db.untrained or Trained(node.kind)) then return node, name, guid end
end

local plateUnits = {} -- nameplateN -> true

local function CurrentPlate()
	local plate = Call(C_NamePlate.GetNamePlateForUnit, UNIT)
	if plate then return plate end
	for unit in pairs(plateUnits) do
		if Call(UnitIsUnit, unit, UNIT) == true then return Call(C_NamePlate.GetNamePlateForUnit, unit) end
	end
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------

local label = CreateFrame("Frame", nil, UIParent)
label:SetSize(1, 1)
label:Hide()
label.value = label:CreateFontString(nil, "OVERLAY", "GameFontNormal")

local FONT, FONT_SIZE = GameFontNormal:GetFont()

-- Is this region drawn: shown, and neither it nor a parent up to the nameplate faded out?
local function Visible(region, plate)
	if Call(region.IsVisible, region) ~= true then return false end
	local current = region
	while current and current ~= plate do
		if (Call(current.GetAlpha, current) or 1) < 0.02 then return false end
		if current.IsIgnoringParentAlpha and Call(current.IsIgnoringParentAlpha, current) == true then break end
		current = current:GetParent()
	end
	return true
end

local function ShowsName(region, name, plate)
	local text = Call(region.GetText, region)
	return type(text) == "string" and text:find(name, 1, true) ~= nil and Visible(region, plate)
end

-- The font string that shows the node's name on the nameplate, whoever drew it
local function FindName(frame, name, plate, depth)
	for _, region in ipairs({ frame:GetRegions() }) do
		if region.GetText and ShowsName(region, name, plate) then return region end
	end
	if depth >= 5 then return nil end
	for _, child in ipairs({ frame:GetChildren() }) do
		if child ~= label and not (child.IsForbidden and child:IsForbidden()) then
			local found = FindName(child, name, plate, depth + 1)
			if found then return found end
		end
	end
end

local shown = {} -- plate, guid, since, anchor, retext

local function Hide()
	if not shown.plate then return end
	shown = {}
	label:Hide()
	label:ClearAllPoints()
	label:SetParent(UIParent)
end

local function SetFonts(file, size, flags)
	size = size * db.scale / 100
	if label.file == file and label.size == size and label.flags == flags then return end
	label.file, label.size, label.flags = file, size, flags
	if not label.value:SetFont(file, size, flags) then label.value:SetFont(FONT, size, flags) end
end

-- Behind the name: a name can be wider than its text (the game centers it over the hidden
-- health bar), so the place is reckoned from the text, not from the region's edge.
local function Place(anchor, plate)
	label.value:ClearAllPoints()
	if not anchor then
		SetFonts(FONT, FONT_SIZE, "OUTLINE")
		label.value:SetPoint("CENTER", plate, "CENTER", 0, 0)
		return
	end
	local ratio = (Call(anchor.GetEffectiveScale, anchor) or 1) / label:GetEffectiveScale()
	local file, size, flags = anchor:GetFont()
	SetFonts(file or FONT, (size or FONT_SIZE) * ratio, flags or "")
	local width = (Call(anchor.GetStringWidth, anchor) or 0) * ratio
	local region = (Call(anchor.GetWidth, anchor) or 0) * ratio
	if region > 0 then width = math.min(width, region) end
	local justify = Call(anchor.GetJustifyH, anchor)
	if justify == "LEFT" then
		label.value:SetPoint("LEFT", anchor, "LEFT", width + GAP, 0)
	elseif justify == "RIGHT" then
		label.value:SetPoint("LEFT", anchor, "RIGHT", GAP, 0)
	else
		label.value:SetPoint("LEFT", anchor, "CENTER", width / 2 + GAP, 0)
	end
end

local function Update()
	local node, name, guid = CurrentNode()
	local plate = node and CurrentPlate()
	if not plate or (plate.IsForbidden and plate:IsForbidden()) then return Hide() end

	local now = GetTime()
	if shown.plate ~= plate or shown.guid ~= guid or shown.node ~= node then
		Hide()
		shown = { plate = plate, guid = guid, node = node, since = now, retext = 0 }
		label:SetParent(plate)
		label:SetPoint("CENTER", plate, "CENTER")
		label:SetFrameLevel(plate:GetFrameLevel() + 10)
	end

	-- keep the name found last as long as it is still there, else look for it again
	local anchor = shown.anchor
	if name and not (anchor and ShowsName(anchor, name, plate)) then
		anchor = FindName(plate, name, plate, 0)
	end
	if anchor then
		shown.nameless = nil
	else
		shown.nameless = shown.nameless or now
		if now - shown.nameless < NAME_GRACE then return label:Hide() end
	end
	shown.anchor = anchor

	if now >= shown.retext then
		shown.retext = now + 1
		label.value:SetText(ValueText(node))
	end
	Place(anchor, plate)
	label:Show()
end

---------------------------------------------------------------------------
-- Learning from your own gathers
---------------------------------------------------------------------------

local recent = {} -- GUIDs of nodes already counted
local windowDone = false -- the open loot window is counted (LOOT_READY and LOOT_OPENED both come)

local function Learn()
	if windowDone or not (GetNumLootItems and GetLootSourceInfo) then return end
	local guid, items = nil, {}
	for slot = 1, GetNumLootItems() do
		local source = Call(GetLootSourceInfo, slot)
		if ns.nodes[ObjectID(source) or 0] and (guid == nil or guid == source) then
			guid = source
			local link = Call(GetLootSlotLink, slot)
			local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
			local ok, _, _, quantity = pcall(GetLootSlotInfo, slot)
			quantity = ok and Plain(quantity)
			if itemID and type(quantity) == "number" then items[itemID] = (items[itemID] or 0) + quantity end
		end
	end
	if not guid then return end
	windowDone = true
	local node = ns.nodes[ObjectID(guid)]
	local known = cdb[node.kind]
	local own = known[node.key] or { n = 0, ratio = 0 }
	if node.kind == "vein" then
		-- every loot window of the same vein is one tap
		if not recent[guid] then own.n = own.n + 1 end
		own.ratio = own.ratio + 1 / node.taps
	else
		-- (no herb in the window: some of it was taken before, this says nothing about the yield)
		local herb = node[1]
		if recent[guid] or not items[herb[1]] then return end
		own.n, own.ratio = own.n + 1, own.ratio + items[herb[1]] / herb[3]
	end
	recent[guid] = true
	known[node.key] = own
end

---------------------------------------------------------------------------
-- Game settings
---------------------------------------------------------------------------

-- Without these the game gives objects no nameplate. The addon only raises what is missing,
-- leaves everything to Lueur while that is switched on, never fights over a value, and gives
-- yours back when you log out.
local NEEDED = {
	{ "SoftTargetInteract", 3, function(v) return v == 3 end },
	{ "SoftTargetIconGameObject", 1, function(v) return v == 1 end },
	{ "SoftTargetInteractOnlyInRange", 0, function(v) return v == 0 end },
	{ "SoftTargetInteractRange", 15, function(v) return v >= 15 end },
	{ "SoftTargetInteractArc", 2, function(v) return v == 2 end },
	{ "nameplateGameObjectMaxDistance", 30, function(v) return v >= 30 end },
}

local function LueurActive()
	return C_AddOns and C_AddOns.IsAddOnLoaded("Lueur") and type(LueurDB) == "table" and LueurDB.enabled ~= false
end

local function RestoreCVars()
	if InCombatLockdown() then return end
	for _, entry in ipairs(NEEDED) do
		local name, wanted = entry[1], entry[2]
		local original = db.saved[name]
		if original ~= nil then
			-- (changed by someone else since: theirs is newer and stays)
			if tonumber(C_CVar.GetCVar(name)) == wanted then pcall(C_CVar.SetCVar, name, original) end
			db.saved[name] = nil
		end
	end
end

local function ApplyCVars()
	if not db.cvars or InCombatLockdown() then return end
	if LueurActive() then return RestoreCVars() end
	for _, entry in ipairs(NEEDED) do
		local name, wanted, enough = entry[1], entry[2], entry[3]
		local value = C_CVar.GetCVar(name)
		if tonumber(value) and not enough(tonumber(value)) then
			if db.saved[name] == nil then db.saved[name] = value end
			pcall(C_CVar.SetCVar, name, tostring(wanted))
		end
	end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
local handlers = {}
local since = 0

function handlers.ADDON_LOADED(name)
	if name ~= ADDON then return end
	events:UnregisterEvent("ADDON_LOADED")
	ShouldIGrabDB = type(ShouldIGrabDB) == "table" and ShouldIGrabDB or {}
	ShouldIGrabCharDB = type(ShouldIGrabCharDB) == "table" and ShouldIGrabCharDB or {}
	db, cdb = ShouldIGrabDB, ShouldIGrabCharDB
	for key, value in pairs(DEFAULTS) do
		if db[key] == nil then db[key] = value end
	end
	db.saved = db.saved or {}
	cdb.herb, cdb.vein = cdb.herb or {}, cdb.vein or {}
	events:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since < INTERVAL then return end
		since = 0
		Update()
	end)
end

function handlers.PLAYER_ENTERING_WORLD()
	NodeByName("") -- asks the game for the herb names
	-- account settings and other addons' values arrive a little later
	C_Timer.After(3, ApplyCVars)
end

function handlers.PLAYER_LOGOUT() RestoreCVars() end
function handlers.NAME_PLATE_UNIT_ADDED(unit) plateUnits[unit] = true end
function handlers.NAME_PLATE_UNIT_REMOVED(unit)
	plateUnits[unit] = nil
	if shown.plate and Call(C_NamePlate.GetNamePlateForUnit, unit) == shown.plate then Hide() end
end
function handlers.PLAYER_SOFT_INTERACT_CHANGED() Update() end
function handlers.LOOT_READY() Learn() end
handlers.LOOT_OPENED = handlers.LOOT_READY
function handlers.LOOT_CLOSED() windowDone = false end

events:SetScript("OnEvent", function(_, event, ...)
	if db or event == "ADDON_LOADED" then handlers[event](...) end
end)
for event in pairs(handlers) do pcall(events.RegisterEvent, events, event) end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

local function OnOff(value) return value and L.ON or L.OFF end

local commands = {}

function commands.scale(value)
	value = tonumber(value)
	if value then db.scale = math.max(50, math.min(200, math.floor(value))) end
	Print(L.SCALE:format(db.scale))
end

function commands.source(value)
	if value ~= "" then
		if Call(TSM_API and TSM_API.IsCustomPriceValid, value) ~= true then return Print(L.BAD_SOURCE:format(value)) end
		db.source, prices = value, {}
	end
	Print(L.SOURCE:format(db.source))
end

function commands.cvars()
	if InCombatLockdown() then return Print(L.COMBAT) end
	db.cvars = not db.cvars
	if db.cvars then ApplyCVars() else RestoreCVars() end
	Print(L.CVARS:format(OnOff(db.cvars)))
end

function commands.untrained()
	db.untrained = not db.untrained
	Print(L.UNTRAINED:format(OnOff(db.untrained)))
end

local function NodeName(node)
	if node.kind == "vein" then return node[GetLocale()] or node.key end
	return Call(C_Item.GetItemNameByID, node.key) or ("item:" .. node.key)
end

function commands.list()
	local rows, seen = {}, {}
	for _, node in pairs(ns.nodes) do
		local total, missing = NodeValue(node)
		if total and not missing and (not seen[node.key] or total > seen[node.key].total) then
			seen[node.key] = { total = total, node = node }
		end
	end
	for _, row in pairs(seen) do rows[#rows + 1] = row end
	table.sort(rows, function(a, b) return a.total > b.total end)
	local yield, herbs = Yield("herb")
	local taps, veins = Yield("vein")
	Print(L.LIST)
	for _, row in ipairs(rows) do
		print(("  %s %s%s  %s"):format(ItemIcon(row.node[1][1]), NodeName(row.node), row.node.estimate and "*" or "", Money(row.total)))
	end
	print("  " .. L.YIELD:format(yield, herbs, taps * ns.nodes[1731].taps, veins))
end

function commands.debug()
	local node, name = CurrentNode()
	Print(("object=%s id=%s name=%s node=%s plate=%s anchor=%s lueur=%s"):format(tostring(Call(UnitIsGameObject, UNIT)),
		tostring(ObjectID(Call(UnitGUID, UNIT))), tostring(name or Call(UnitName, UNIT)), tostring(node ~= nil),
		tostring(CurrentPlate() ~= nil), tostring(shown.anchor ~= nil), tostring(LueurActive())))
	for _, entry in ipairs(NEEDED) do print("  " .. entry[1] .. " = " .. tostring(C_CVar.GetCVar(entry[1]))) end
end

SLASH_SHOULDIGRAB1, SLASH_SHOULDIGRAB2 = "/grab", "/shouldigrab"
SlashCmdList.SHOULDIGRAB = function(message)
	local command, rest = message:match("^%s*(%S*)%s*(.-)%s*$")
	local run = commands[command:lower()]
	if run then
		run(rest)
		shown.retext = 0
	else
		Print(L.HELP)
	end
end
