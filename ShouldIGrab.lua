-- Should I grab?: what the herb or ore vein in front of you brings on average, right behind its name.
-- The game gives the object it would interact with ("softinteract") a nameplate. This addon
-- hangs its own text on that nameplate and never changes anything drawn there by the game or
-- by other addons, so it works alone and together with e.g. Lueur. The tooltip of the dots on
-- the minimap gets the same value behind each name.
local ADDON, ns = ...

local UNIT = "softinteract"
local INTERVAL = 0.1        -- seconds between two looks at the target
local NAME_GRACE = 0.4      -- seconds to wait for a visible name (Lueur fades its own in)
local PRICE_TTL = 60        -- seconds a price is kept
local MISSING_TTL = 5       -- the same for "no price" (the price addon may still be loading)
local GAP = 6               -- between the name and the value
local PRIOR_ALL, PRIOR_NODE = 10, 5 -- gathers the loot data weighs against your own

local DEFAULTS = { priceAddon = "tsm", source = "dbmarket", scale = 100, cvars = true, untrained = false, chat = true }

local L = {
	NO_PRICE = "no price",
	HELP = "Commands:\n  /grab scale <50-200> - text size in percent\n  /grab options - settings\n  /grab prices <tsm|auctionator> - which addon the prices come from\n  /grab source <TSM price source> - e.g. dbmarket\n  /grab cvars - let the addon switch on the game's object names on/off\n  /grab list - all herbs and veins by value\n  /grab untrained - also show nodes of professions you do not have on/off\n  /grab chat - add the value to the loot messages of your gathers on/off\n  /grab debug - what the addon sees right now",
	SOURCE = "TSM price source: %s", BAD_SOURCE = "TSM does not know this price source: %s",
	SCALE = "Text size: %d%%", CVARS = "Switch on object names: %s", UNTRAINED = "Nodes of other professions: %s",
	ON = "on", OFF = "off", COMBAT = "Not possible in combat.",
	LIST = "Average value per node (* = estimated chances)",
	YIELD = "Your yield: herbs %.2fx the usual amount (%d gathers), %.1f taps per vein (%d veins)",
	PRICES = "Prices from: %s", NO_ADDON = "No prices: please install TradeSkillMaster or Auctionator.",
	NOT_LOADED = "%s (not loaded)", INSTEAD = "%s (%s is not loaded)",
	OPT_PRICES = "Prices from", OPT_PRICES_TIP = "If the chosen addon is not loaded, the other one is used.",
	OPT_TSM_TIP = "Market value from the TSM desktop app. /grab source picks another TSM price source.",
	OPT_ATR_TIP = "Prices of your own auction house scans.",
	OPT_SCALE = "Text size (%)", OPT_SCALE_TIP = "Size of the value compared to the name.",
	OPT_UNTRAINED = "Nodes of other professions", OPT_UNTRAINED_TIP = "Also show nodes of professions this character does not have.",
	CHAT = "Value of your gathers in the chat: %s",
	OPT_CHAT = "Value of your gathers in the chat", OPT_CHAT_TIP = "Adds the value of what you gathered to the loot messages in the chat.",
	OPT_CVARS = "Switch on object names", OPT_CVARS_TIP = "Switches on the game settings needed to see object names, and gives yours back when you log out.",
}
if GetLocale() == "deDE" then
	L.NO_PRICE = "kein Preis"
	L.HELP = "Befehle:\n  /grab scale <50-200> - Textgröße in Prozent\n  /grab options - Einstellungen\n  /grab prices <tsm|auctionator> - aus welchem Addon die Preise kommen\n  /grab source <TSM-Preisquelle> - z. B. dbmarket\n  /grab cvars - ob das Addon die Objektnamen des Spiels einschaltet, an/aus\n  /grab list - alle Kräuter und Erzadern nach Wert\n  /grab untrained - auch Vorkommen von Berufen zeigen, die du nicht hast, an/aus\n  /grab chat - Wert an die Beutemeldungen deiner Ernte hängen, an/aus\n  /grab debug - was das Addon gerade sieht"
	L.SOURCE, L.BAD_SOURCE = "TSM-Preisquelle: %s", "TSM kennt diese Preisquelle nicht: %s"
	L.SCALE, L.CVARS = "Textgröße: %d%%", "Objektnamen einschalten: %s"
	L.UNTRAINED = "Vorkommen anderer Berufe: %s"
	L.ON, L.OFF, L.COMBAT = "an", "aus", "Im Kampf nicht möglich."
	L.LIST = "Durchschnittswert pro Vorkommen (* = geschätzte Chancen)"
	L.YIELD = "Deine Ausbeute: Kräuter %.2f-mal die übliche Menge (%d Ernten), %.1f Schläge pro Ader (%d Adern)"
	L.PRICES, L.NO_ADDON = "Preise aus: %s", "Keine Preise: Bitte installiere TradeSkillMaster oder Auctionator."
	L.NOT_LOADED, L.INSTEAD = "%s (nicht geladen)", "%s (%s ist nicht geladen)"
	L.OPT_PRICES, L.OPT_PRICES_TIP = "Preise aus", "Ist das gewählte Addon nicht geladen, wird das andere benutzt."
	L.OPT_TSM_TIP = "Marktwert aus der TSM-Desktop-App. Mit /grab source wählst du eine andere TSM-Preisquelle."
	L.OPT_ATR_TIP = "Preise aus deinen eigenen Scans im Auktionshaus."
	L.OPT_SCALE, L.OPT_SCALE_TIP = "Textgröße (%)", "Größe des Betrags im Vergleich zum Namen."
	L.OPT_UNTRAINED, L.OPT_UNTRAINED_TIP = "Vorkommen anderer Berufe", "Auch Vorkommen von Berufen zeigen, die dieser Charakter nicht hat."
	L.CHAT = "Wert deiner Ernte im Chat: %s"
	L.OPT_CHAT, L.OPT_CHAT_TIP = "Wert deiner Ernte im Chat", "Hängt an die Beutemeldungen im Chat an, was das Abgebaute wert ist."
	L.OPT_CVARS, L.OPT_CVARS_TIP = "Objektnamen einschalten", "Schaltet die Spieleinstellungen ein, die für Objektnamen nötig sind, und stellt deine beim Ausloggen wieder her."
end

local db, cdb
local seenNames -- object name -> objectID, learned from the nodes you walked up to (this client language)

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

-- The two addons prices can come from. Both are looked up at each use: they may load later.
local PRICE_ADDONS = {
	tsm = { name = "TradeSkillMaster", other = "auctionator",
		loaded = function() return TSM_API ~= nil and TSM_API.GetCustomPriceValue ~= nil end,
		price = function(itemID) return Call(TSM_API.GetCustomPriceValue, db.source, "i:" .. itemID) end },
	auctionator = { name = "Auctionator", other = "tsm",
		loaded = function()
			local api = Auctionator and Auctionator.API and Auctionator.API.v1
			return api ~= nil and api.GetAuctionPriceByItemID ~= nil
		end,
		price = function(itemID) return Call(Auctionator.API.v1.GetAuctionPriceByItemID, ADDON, itemID) end },
}

-- The chosen addon, the other one if that is not loaded, nil without both. Never a mix of them:
-- sums out of two kinds of prices could not be compared.
local function PriceAddon()
	local chosen = PRICE_ADDONS[db.priceAddon] or PRICE_ADDONS.tsm
	if chosen.loaded() then return chosen end
	local other = PRICE_ADDONS[chosen.other]
	return other.loaded() and other or nil
end

local function Price(itemID)
	local now, cached = GetTime(), prices[itemID]
	if cached and now < cached[2] then return cached[1] end
	local addon = PriceAddon()
	local value = addon and addon.price(itemID)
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

-- Some herbs have more object numbers than the loot data knows, and the minimap only gives names:
-- those are found by their name. Most plants are named like the herb item. Veins and the plants with
-- a name of their own are known in English and German; in other languages the addon learns their names when you see them.
local byName, namesMissing, namesAt = {}, true, 0
local nodeByName = {} -- veins, and plants not named like their herb
for _, node in pairs(ns.nodes) do
	local name = node[GetLocale()] or (node.kind == "vein" and node.key)
	if name then nodeByName[name] = node end
end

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
	return byName[name] and byName[name].node or nodeByName[name] or ns.nodes[seenNames[name] or 0]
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

local nodeByGUID = {} -- nodes only recognized by their name, for their loot later

-- The herb or vein the game points at: its loot data, name and GUID
local function CurrentNode()
	if Call(UnitIsGameObject, UNIT) ~= true then return nil end
	local guid, name = Call(UnitGUID, UNIT), Call(UnitName, UNIT)
	local id = ObjectID(guid)
	local node = ns.nodes[id or 0]
	if node then
		if name then seenNames[name] = id end
	else
		node = NodeByName(name)
		if node and guid then nodeByGUID[guid] = node end
	end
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
-- For other addons
---------------------------------------------------------------------------

ShouldIGrab = {}

-- What a herb or vein brings on average, the same value this addon shows.
-- node: its object number, or its name in the language of the client
-- Returns the value in copper, whether that is only a lower limit (no price for the herb or ore
-- itself), and the text with coins. Returns nil for an unknown node, without any price, and as long
-- as herb names or prices are not loaded yet: ask again a few seconds later.
-- Nodes of professions the character does not have are answered like all others.
function ShouldIGrab.GetValue(node)
	node = Plain(node)
	if not db or node == nil then return nil end
	local found
	if type(node) == "number" then found = ns.nodes[node] elseif type(node) == "string" then found = NodeByName(node) end
	if not found then return nil end
	local total, missing = NodeValue(found)
	if not total then return nil end
	return total, missing, ValueText(found)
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
-- Minimap tooltip
---------------------------------------------------------------------------

local tooltipTexts, tooltipUntil = {}, 0 -- node -> value text (the game rebuilds the tooltip every frame)
local VALUE_MARK = "|cffcccccc[~>]|r"
local doneLines = setmetatable({}, { __mode = "k" }) -- unreadable rows that have their value
local minimapSeen = {} -- reason: what was done with the last readable row

-- The bare name in a row: without icons, colors, links and spaces around it
local function BareName(row)
	return (row:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|cn.-:", "")
		:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\194\160", " "):match("^%s*(.-)%s*$"))
end

local function NodeInRow(row)
	local name = BareName(row)
	if name == "" then return nil, "empty" end
	-- (some addons put a skill, distance or count behind the name)
	local node = NodeByName(name) or NodeByName((name:gsub("%s*[%(%[:].*$", ""))) or NodeByName((name:gsub("%s+[%-x]?%s*%d.*$", "")))
	if not node then return nil, "unknown name" end
	if not (db.untrained or Trained(node.kind)) then return nil, "profession missing" end
	return node
end

-- "<icon>Dreamfoil" -> "<icon>Dreamfoil ~1g 89s" for every row that names a herb or vein
local function WithValues(text)
	local found = false
	local result = text:gsub("|n", "\n"):gsub("[^\r\n]+", function(row)
		if row:find(VALUE_MARK) or row:find(L.NO_PRICE, 1, true) then
			minimapSeen.reason = "done"
			return nil
		end
		local node, reason = NodeInRow(row)
		minimapSeen.reason = reason or "added"
		if not node then return nil end
		found = true
		tooltipTexts[node] = tooltipTexts[node] or ValueText(node)
		return row .. " " .. tooltipTexts[node]
	end)
	return found and result or nil
end

-- The log for bug reports: what each different minimap tooltip looked like and what was done.
-- Saved as ShouldIGrabDB.minimapLog at /reload or logout; "/grab debug" prints the last entries.
local LOG_MAX = 80
local minimapLog, logged = {}, {}

local function Log(text)
	if logged[text] or #minimapLog >= LOG_MAX then return end
	logged[text] = true
	minimapLog[#minimapLog + 1] = date("%H:%M:%S ") .. text
end

local function IsSecret(value) return issecretvalue ~= nil and issecretvalue(value) == true end

local function Describe(value)
	if IsSecret(value) then return "<secret>" end
	if type(value) == "string" then return '"' .. value .. '"' end
	return tostring(value)
end

local function DescribeText(region)
	local ok, text = pcall(region.GetText, region)
	return ok and Describe(text) or "error " .. Describe(text)
end

-- The normal case in Forever (seen 2026-12-26, build 71619, out of combat): the tooltip's data is
-- protected, no addon can read the name. The game's own string
-- functions still accept it: they compare it with every name the addon knows and hand back a
-- text in which only the value of the matching one is left. That text is protected as well, so
-- it can only be shown (the same way Questie shows its lines for protected unit names).
local function ValueForSecret(secret)
	local compare, strength = C_Intl.CompareStrings, Enum.CollationStrength.Identical
	local normalized, form = C_Intl.IsNormalized, Enum.NormalizationForm.Nfc
	local wrap, digits = C_StringUtil.WrapString, C_StringUtil.TruncateWhenZero
	local bare = C_StringUtil.StripHyperlinks(secret) -- (also takes the icon away)
	local result = ""
	local function Add(name, node)
		if not (db.untrained or Trained(node.kind)) then return end
		tooltipTexts[node] = tooltipTexts[node] or ValueText(node)
		-- equal: 0 -> "" -> normalized; different: a decomposed accent, which is not
		local equal = normalized(wrap(digits(compare(bare, name, strength)), "e\204\129", ""), form)
		-- "1" completes an invisible color code in front of the value, "" drops it altogether
		local gate = digits(C_CurveUtil.EvaluateColorValueFromBoolean(equal, 1, 0))
		result = result .. wrap(gate, "|c0000000", "|r " .. tooltipTexts[node])
	end
	NodeByName("")
	for name, entry in pairs(byName) do Add(name, entry.node) end
	for name, node in pairs(nodeByName) do
		if not byName[name] then Add(name, node) end
	end
	for name, id in pairs(seenNames) do
		if not byName[name] and not nodeByName[name] and ns.nodes[id] then Add(name, ns.nodes[id]) end
	end
	return result
end

-- Extends the rows the game wrote, as they are on screen now: other addons may have recolored
-- them. Rows other addons added below are theirs and stay as they are.
local function OnMinimapTooltip(tooltip, data, way)
	if not db or (tooltip.IsForbidden and tooltip:IsForbidden()) then return end
	if GetTime() >= tooltipUntil then tooltipTexts, tooltipUntil = {}, GetTime() + 1 end
	local tooltipName = Call(tooltip.GetName, tooltip)
	if not tooltipName or type(data) ~= "table" or IsSecret(data.lines) or type(data.lines) ~= "table" then
		return Log(("%s: no data (tooltip %s, data %s, lines %s)"):format(way, Describe(tooltipName), type(data),
			type(data) == "table" and Describe(data.lines) or "-"))
	end
	local changed = false
	for index, line in ipairs(data.lines) do
		local number = Plain(line.lineIndex) or index
		local region = _G[tooltipName .. "TextLeft" .. number]
		if region and not doneLines[line] then
			-- A row that once showed a protected text (e.g. a unit's name in combat) stays unreadable
			-- for addons, whatever it shows later. The tooltip's data may still have the plain text then.
			local before = DescribeText(region)
			local source = line.leftText
			local text = Call(region.GetText, region)
			if text == nil then text = Plain(source) end
			local result
			if type(text) == "string" and text ~= "" then
				local new = WithValues(text)
				result = "plain, " .. tostring(minimapSeen.reason)
				if new then
					doneLines[line] = true
					region:SetText(new)
					changed = true
				end
			elseif IsSecret(source) then
				local ok, value = pcall(ValueForSecret, source)
				if ok then
					doneLines[line] = true
					region:SetText(source .. value)
					result = "protected name compared, value " .. Describe(value)
				else
					result = "protected name, comparing failed: " .. Describe(value)
				end
			else
				result = "no text"
			end
			local entry = ("%s: %s row %s of %d, data %s, screen before %s, %s, screen after %s"):format(way, tooltipName,
				tostring(number), #data.lines, Describe(source), before, result, DescribeText(region))
			if InCombatLockdown() then entry = entry .. ", in combat" end
			Log(entry)
			-- (does somebody else change the row afterwards?)
			if doneLines[line] and way == "callback" then
				C_Timer.After(0, function() Log(("later: %s row %s shows %s"):format(tooltipName, tostring(number), DescribeText(region))) end)
			end
		end
	end
	if changed then tooltip:Show() end -- (fits its size to the longer row)
end

local function SafeMinimapTooltip(tooltip, data, way)
	-- (an error in here would come back every frame: it is logged instead)
	local ok, err = pcall(OnMinimapTooltip, tooltip, data, way)
	if not ok then Log(way .. ": error " .. Describe(err)) end
end

-- Two ways in, whichever works: the game's own callback for tooltip data, and behind the call
-- that fills the tooltip, when all other addons are done with it.
local minimapType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.MinimapMouseover
local ways = {}
if minimapType and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
	ways[#ways + 1] = "callback"
	TooltipDataProcessor.AddTooltipPostCall(minimapType, function(tooltip, data) SafeMinimapTooltip(tooltip, data, "callback") end)
end
if GameTooltip and GameTooltip.SetMinimapMouseover then
	ways[#ways + 1] = "hook"
	hooksecurefunc(GameTooltip, "SetMinimapMouseover", function(tooltip)
		local data = Call(tooltip.GetPrimaryTooltipData, tooltip)
		-- (nothing under the mouse: no data, or still that of the tooltip before)
		if type(data) == "table" and Plain(data.type) == minimapType then
			SafeMinimapTooltip(tooltip, data, "hook")
		else
			Log("hook: other data, type " .. (type(data) == "table" and Describe(data.type) or type(data)))
		end
	end)
end

---------------------------------------------------------------------------
-- Your own gathers: their value in the chat, and learning from them
---------------------------------------------------------------------------

local recent = {} -- GUIDs of nodes already counted
local windowDone = false -- the open loot window is counted (LOOT_READY and LOOT_OPENED both come)

local function NodeOf(guid)
	return guid and (ns.nodes[ObjectID(guid) or 0] or nodeByGUID[guid])
end

-- The game's own loot message gets the value behind it, so it only counts what really ended up in
-- the bags: "You receive loot: [Dreamfoil]x3. (2g 10s)"
local PENDING_TTL = 60 -- seconds a loot window waits for its messages
local pending = {} -- loot windows whose messages are still to come

local function Expect(guid, items)
	for index = #pending, 1, -1 do
		-- (the same herb opened again: what was left in it is in the new window)
		if GetTime() > pending[index].till or pending[index].guid == guid then table.remove(pending, index) end
	end
	pending[#pending + 1] = { guid = guid, items = items, till = GetTime() + PENDING_TTL }
end

local ownLoot -- patterns of the messages about your own loot
local function IsOwnLoot(text)
	if not ownLoot then
		ownLoot = {}
		for _, name in ipairs({ "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE" }) do
			local format = _G[name]
			if type(format) == "string" then
				format = format:gsub("%%%d%$", "%%"):gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
				ownLoot[#ownLoot + 1] = format:gsub("%%s", ".-"):gsub("%%d", "%%d+")
			end
		end
	end
	for _, pattern in ipairs(ownLoot) do
		if text:find(pattern) then return true end
	end
	return false
end

-- What to add to a loot message, nil if it is not about a node
local function LootSuffix(text)
	local itemID = tonumber(text:match("|Hitem:(%d+)"))
	if not itemID or #pending == 0 or not IsOwnLoot(text) then return nil end
	local quantity = tonumber((text:match(".*|h(.*)$") or ""):match("x ?(%d+)")) or 1
	for index, window in ipairs(pending) do
		if window.items[itemID] and GetTime() <= window.till then
			local rest = window.items[itemID] - quantity
			window.items[itemID] = rest > 0 and rest or nil
			if next(window.items) == nil then table.remove(pending, index) end
			local price = Price(itemID)
			return " (" .. (price and Money(price * quantity) or "|cff999999" .. L.NO_PRICE .. "|r") .. ")"
		end
	end
end

-- Every chat window asks for the same message, so the answer is kept until the next one.
local lastKey, lastSuffix
local function LootFilter(_, _, text, ...)
	if not db or not db.chat or Plain(text) == nil then return false end
	local lineID = Plain((select(10, ...)))
	local key = type(lineID) == "number" and lineID ~= 0 and lineID or text .. GetTime()
	if key ~= lastKey then
		local ok, suffix = pcall(LootSuffix, text)
		lastKey, lastSuffix = key, ok and suffix or nil
	end
	if lastSuffix then return false, text .. lastSuffix, ... end
	return false
end

local addFilter = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
if addFilter then addFilter("CHAT_MSG_LOOT", LootFilter) end

local function Learn(final)
	if windowDone or not (GetNumLootItems and GetLootSourceInfo) then return end
	local guid, items, unread = nil, {}, false
	for slot = 1, GetNumLootItems() do
		local source = Call(GetLootSourceInfo, slot)
		if NodeOf(source) and (guid == nil or guid == source) then
			guid = source
			local link = Call(GetLootSlotLink, slot)
			local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
			local ok, _, _, quantity = pcall(GetLootSlotInfo, slot)
			quantity = ok and Plain(quantity)
			if itemID and type(quantity) == "number" then
				items[itemID] = (items[itemID] or 0) + quantity
			else
				unread = true
			end
		end
	end
	-- (an item the game has not loaded yet at LOOT_READY: LOOT_OPENED follows)
	if not guid or (unread and not final) then return end
	windowDone = true
	local node = NodeOf(guid)
	local herbs = items[node[1][1]] -- (Expect uses the table up)
	Expect(guid, items)
	local known = cdb[node.kind]
	local own = known[node.key] or { n = 0, ratio = 0 }
	if node.kind == "vein" then
		-- every loot window of the same vein is one tap
		if not recent[guid] then own.n = own.n + 1 end
		own.ratio = own.ratio + 1 / node.taps
	else
		-- (no herb in the window: some of it was taken before, this says nothing about the yield)
		local herb = node[1]
		if recent[guid] or not herbs then return end
		own.n, own.ratio = own.n + 1, own.ratio + herbs / herb[3]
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
	db.names = db.names or {}
	seenNames = db.names[GetLocale()] or {}
	db.names[GetLocale()] = seenNames
	if ns.InitOptions then
		local ok, err = pcall(ns.InitOptions)
		if not ok then Log("options: error " .. Describe(err)) end
	end
	events:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since < INTERVAL then return end
		since = 0
		Update()
	end)
end

local warned = false
function handlers.PLAYER_ENTERING_WORLD()
	NodeByName("") -- asks the game for the herb names
	Log(("start: build %s, %s, ways in: %s, herbalism %s, mining %s, protected texts %s"):format(tostring(GetBuildInfo and select(2, GetBuildInfo())),
		GetLocale(), table.concat(ways, ", "), tostring(Trained("herb")), tostring(Trained("vein")),
		tostring(C_Secrets and Call(C_Secrets.HasSecretRestrictions))))
	-- account settings and other addons' values arrive a little later
	C_Timer.After(3, function()
		ApplyCVars()
		if not PriceAddon() and not warned then
			warned = true
			Print(L.NO_ADDON)
		end
	end)
end

function handlers.PLAYER_LOGOUT()
	RestoreCVars()
	db.minimapSeen = nil -- (of an unreleased version)
	db.minimapLog = minimapLog
end
function handlers.NAME_PLATE_UNIT_ADDED(unit) plateUnits[unit] = true end
function handlers.NAME_PLATE_UNIT_REMOVED(unit)
	plateUnits[unit] = nil
	if shown.plate and Call(C_NamePlate.GetNamePlateForUnit, unit) == shown.plate then Hide() end
end
function handlers.PLAYER_SOFT_INTERACT_CHANGED() Update() end
function handlers.LOOT_READY() Learn(false) end
function handlers.LOOT_OPENED() Learn(true) end
function handlers.LOOT_CLOSED() windowDone = false end

events:SetScript("OnEvent", function(_, event, ...)
	if db or event == "ADDON_LOADED" then handlers[event](...) end
end)
for event in pairs(handlers) do pcall(events.RegisterEvent, events, event) end

---------------------------------------------------------------------------
-- Settings page (Options > AddOns)
---------------------------------------------------------------------------

function ns.InitOptions()
	if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting) then return end
	local category = Settings.RegisterVerticalLayoutCategory("Should I grab?")

	local function Register(key, varType, label, onChanged)
		local setting = Settings.RegisterAddOnSetting(category, "ShouldIGrab_" .. key, key, db, varType, label, DEFAULTS[key])
		setting:SetValueChangedCallback(function()
			if onChanged then onChanged() end
			shown.retext = 0
		end)
		return setting
	end

	Settings.CreateDropdown(category, Register("priceAddon", Settings.VarType.String, L.OPT_PRICES, function() prices = {} end), function()
		local container = Settings.CreateControlTextContainer()
		for _, key in ipairs({ "tsm", "auctionator" }) do
			local addon = PRICE_ADDONS[key]
			container:Add(key, addon.loaded() and addon.name or L.NOT_LOADED:format(addon.name), key == "tsm" and L.OPT_TSM_TIP or L.OPT_ATR_TIP)
		end
		return container:GetData()
	end, L.OPT_PRICES_TIP)

	local options = Settings.CreateSliderOptions(50, 200, 5)
	if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
	end
	Settings.CreateSlider(category, Register("scale", Settings.VarType.Number, L.OPT_SCALE), options, L.OPT_SCALE_TIP)
	Settings.CreateCheckbox(category, Register("untrained", Settings.VarType.Boolean, L.OPT_UNTRAINED), L.OPT_UNTRAINED_TIP)
	Settings.CreateCheckbox(category, Register("chat", Settings.VarType.Boolean, L.OPT_CHAT), L.OPT_CHAT_TIP)
	Settings.CreateCheckbox(category, Register("cvars", Settings.VarType.Boolean, L.OPT_CVARS, function()
		if db.cvars then ApplyCVars() else RestoreCVars() end
	end), L.OPT_CVARS_TIP)

	Settings.RegisterAddOnCategory(category)
	ns.settingsCategory = category
end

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

local function PricesText()
	local chosen, used = PRICE_ADDONS[db.priceAddon] or PRICE_ADDONS.tsm, PriceAddon()
	if not used then return L.NO_ADDON end
	return L.PRICES:format(used == chosen and used.name or L.INSTEAD:format(used.name, chosen.name))
end

function commands.prices(value)
	value = value:lower()
	if value ~= "" and not PRICE_ADDONS[value] then return Print(L.HELP) end
	if value ~= "" then
		db.priceAddon, prices = value, {}
	end
	Print(PricesText())
end

function commands.options()
	if InCombatLockdown() then return Print(L.COMBAT) end
	if ns.settingsCategory then Settings.OpenToCategory(ns.settingsCategory:GetID()) end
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

function commands.chat()
	db.chat = not db.chat
	Print(L.CHAT:format(OnOff(db.chat)))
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
	print("  " .. PricesText())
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
	print("  " .. PricesText() .. ", TSM: " .. db.source)
	print("  minimap: " .. #minimapLog .. " entries, ways in: " .. table.concat(ways, ", "))
	for i = math.max(1, #minimapLog - 7), #minimapLog do print("  " .. minimapLog[i]:gsub("|", "||"):gsub("\n", "\\n")) end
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
