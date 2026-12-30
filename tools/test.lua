-- Offline smoke test with a mocked game. Run from the repo: luajit tools/test.lua [path to TSM AppData.lua]
local now, cvars = 100, { SoftTargetInteract = "1", SoftTargetIconGameObject = "0", SoftTargetInteractOnlyInRange = "1",
	SoftTargetInteractRange = "10", SoftTargetInteractArc = "0", nameplateGameObjectMaxDistance = "30" }
local original = {}
for k, v in pairs(cvars) do original[k] = v end

-- prices: dbmarket (recent market value) from TSM's desktop app file, else 1 gold each
local market = {}
if arg[1] then
	local function dec(s)
		if type(s) == "number" then s = tostring(s) end
		if #s > 6 then return tonumber(s:sub(1, -7), 32) * 2 ^ 30 + tonumber(s:sub(-6), 32) end
		return tonumber(s, 32)
	end
	for line in io.lines(arg[1]) do
		local kind = line:match('LoadData%("([%w_]+)"')
		if kind == "AUCTIONDB_REGION_STAT" then
			for id, value in line:gmatch('{"?(%d+)"?,"?(%w+)"?}') do market[tonumber(id)] = dec(value) end
		end
	end
end

local methods = {}
local function Region(parent, isText)
	local r = { parent = parent, alpha = 1, shown = true, children = {}, regions = {}, points = {}, scripts = {}, scale = 1, justify = "CENTER", width = 0 }
	if parent then table.insert(isText and parent.regions or parent.children, r) end
	return setmetatable(r, { __index = function(_, k)
		if k == "GetText" and not isText then return nil end
		return methods[k]
	end })
end
function methods:SetText(t) self.text = t end
function methods:GetText() return self.text end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:SetShown(v) self.shown = v end
function methods:IsVisible() local c = self while c do if not c.shown then return false end c = c.parent end return true end
function methods:GetAlpha() return self.alpha end
function methods:IsIgnoringParentAlpha() return self.ignore or false end
function methods:GetParent() return self.parent end
function methods:SetParent(p)
	for i, c in ipairs(self.parent.children) do if c == self then table.remove(self.parent.children, i) break end end
	self.parent = p table.insert(p.children, self)
end
function methods:GetRegions() return unpack(self.regions) end
function methods:GetChildren() return unpack(self.children) end
function methods:ClearAllPoints() self.points = {} end
function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function methods:SetFont(f, s) self.font, self.fsize = f, s return true end
function methods:GetFont() return self.font or "font", self.fsize or 12, "" end
function methods:GetStringWidth() return #(self.text or "") * 6 end
function methods:GetWidth() return self.width end
function methods:GetJustifyH() return self.justify end
function methods:GetEffectiveScale() return self.scale end
function methods:GetFrameLevel() return 1 end
function methods:SetFrameLevel() end
function methods:SetSize() end
function methods:SetTextColor() end
function methods:IsForbidden() return false end
function methods:CreateFontString() return Region(self, true) end
function methods:SetScript(n, f) self.scripts[n] = f end
function methods:RegisterEvent() end
function methods:UnregisterEvent() end

UIParent = Region()
GameFontNormal = Region(nil, true)
local frames = {}
function CreateFrame(_, _, parent) local f = Region(parent) frames[#frames + 1] = f return f end
function GetTime() return now end
function GetLocale() return "deDE" end
function InCombatLockdown() return false end
DECIMAL_SEPERATOR = ","
SlashCmdList = {}
C_CVar = { GetCVar = function(n) return cvars[n] end, SetCVar = function(n, v) cvars[n] = v end }
C_Timer = { After = function(_, f) f() end }
C_Item = { GetItemIconByID = function(id) return id end, RequestLoadItemDataByID = function() end,
	GetItemNameByID = function(id) return ({ [13463] = "Traumblatt", [2447] = "Friedensblume" })[id] or ("Item" .. id) end }
TSM_API = { GetCustomPriceValue = function(_, s) local id = tonumber(s:match("%d+")) if arg[1] then return market[id] end return 10000 end,
	IsCustomPriceValid = function(s) return s ~= "bad" end }
local lueur = false
C_AddOns = { IsAddOnLoaded = function(n) return n == "Lueur" and lueur end }

local target, plate -- the soft target: { guid, name }
function UnitIsGameObject() return target ~= nil end
function UnitGUID() return target and target.guid end
function UnitName() return target and target.name end
function UnitIsUnit() return false end
C_NamePlate = { GetNamePlateForUnit = function() return target and plate end }
local loot = {}
function GetNumLootItems() return #loot end
function GetLootSourceInfo(i) return loot[i].guid, loot[i].n end
function GetLootSlotLink(i) return "|Hitem:" .. loot[i].id .. "::|h[x]|h" end
function GetLootSlotInfo(i) return 1, "x", loot[i].n end

Enum = { TooltipDataType = { MinimapMouseover = 21 } }
local minimapCall, minimapHook
GameTooltip = { SetMinimapMouseover = function() end }
function hooksecurefunc(_, name, f) assert(name == "SetMinimapMouseover") minimapHook = f end
date = os.date
-- protected texts: a table that knows its text, usable only by the game's string functions
local Secret = {}
Secret.__index = Secret
Secret.__concat = function(a, b)
	return setmetatable({ s = (getmetatable(a) == Secret and a.s or a) .. (getmetatable(b) == Secret and b.s or b) }, Secret)
end
local function S(v) return setmetatable({ s = v }, Secret) end
local function R(v) if getmetatable(v) == Secret then return v.s end return v end
local SECRET = S("Briefkasten")
function issecretvalue(v) return type(v) == "table" and getmetatable(v) == Secret end
local function Native() -- the client's functions, as documented
	Enum.CollationStrength, Enum.NormalizationForm = { Identical = 1 }, { Nfc = 1 }
	C_Intl = { CompareStrings = function(a, b) a, b = R(a), R(b) return S(a == b and 0 or a < b and -1 or 1) end,
		IsNormalized = function(t) return S(not R(t):find("e\204\129")) end }
	C_StringUtil = { StripHyperlinks = function(t) return S((R(t):gsub("|T.-|t", ""))) end,
		TruncateWhenZero = function(n) return S(R(n) == 0 and "" or tostring(R(n))) end,
		WrapString = function(t, a, b) return S(R(t) == "" and "" or a .. R(t) .. b) end }
	C_CurveUtil = { EvaluateColorValueFromBoolean = function(c, a, b) return S(R(c) and a or b) end }
end
TooltipDataProcessor = { AddTooltipPostCall = function(kind, f) assert(kind == 21) minimapCall = f end }

-- the settings page: a setting writes into the saved table and tells the addon
local settings, options = {}, nil
Settings = { VarType = { Boolean = "boolean", String = "string", Number = "number" },
	RegisterVerticalLayoutCategory = function() return { GetID = function() return 1 end } end,
	RegisterAddOnSetting = function(_, _, key, tbl, varType, _, default)
		assert(type(default) == varType and type(tbl[key]) == varType, key)
		local s = { SetValueChangedCallback = function(self, f) self.changed = f end }
		s.Set = function(value) tbl[key] = value s.changed() end
		settings[key] = s
		return s
	end,
	CreateControlTextContainer = function()
		local data = {}
		return { Add = function(_, value, label) data[#data + 1] = { value = value, label = label } end, GetData = function() return data end }
	end,
	CreateDropdown = function(_, _, getOptions) options = getOptions end,
	CreateSliderOptions = function() return {} end, CreateSlider = function() end, CreateCheckbox = function() end,
	RegisterAddOnCategory = function() end, OpenToCategory = function() end }

LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Ihr erhaltet Beute: %s.", "Ihr erhaltet Beute: %sx%d."
ChatFrameUtil = { AddMessageEventFilter = function(event, f) assert(event == "CHAT_MSG_LOOT") lootFilter = f end }
local ns = {}
assert(loadfile("Data.lua"))("ShouldIGrab", ns)
assert(loadfile("ShouldIGrab.lua"))("ShouldIGrab", ns)
local label, events = frames[1], frames[2]
local function Fire(...) events.scripts.OnEvent(events, ...) end
local function Tick(t) for _ = 1, math.ceil(t / 0.1) do now = now + 0.1 events.scripts.OnUpdate(events, 0.11) end end
local function GUID(id, n) return "GameObject-0-1-0-1-" .. id .. "-00000" .. (n or 1) end

Fire("ADDON_LOADED", "ShouldIGrab")
Fire("PLAYER_ENTERING_WORLD")
assert(cvars.SoftTargetInteract == "3" and cvars.SoftTargetInteractRange == "15" and cvars.nameplateGameObjectMaxDistance == "30")

-- the game's own nameplate: the name is centered in a wide region
plate = Region(UIParent)
local unitFrame = Region(plate)
local native = unitFrame:CreateFontString()
native.text, native.width = "Traumblatt", 200
target = { guid = GUID(176584), name = "Traumblatt" }
Tick(0.1)
assert(label.shown and label.parent == plate)
local p = label.value.points[1]
assert(p[1] == "LEFT" and p[2] == native and p[3] == "CENTER" and p[4] == 30 + 6)
print("Traumblatt:", label.value.text)
assert(arg[1] or label.value.text:find("~|r|cffffd7004|r|T"), "4 herbs and 0.15 extras at 1g each")

-- Lueur: the game's frame faded out, its own name elsewhere on the plate, fading in
unitFrame.alpha = 0
local glow = Region(plate) glow.ignore = true
local glowLabel = Region(glow) glowLabel.alpha = 0
local glowName = glowLabel:CreateFontString() glowName.text = "Traumblatt"
Tick(0.1) assert(not label.shown, "waits for Lueur's name")
glowLabel.alpha = 0.5
Tick(0.1) assert(label.shown and label.value.points[1][2] == glowName)
glowLabel.shown = false -- names switched off everywhere: the value alone
Tick(1) assert(label.shown and label.value.points[1][2] == plate)

-- unknown object number: found by its name; an unknown object shows nothing
target = { guid = GUID(999999), name = "Friedensblume" } Tick(1) assert(label.shown)
target = { guid = GUID(999998), name = "Briefkasten" } Tick(0.1) assert(not label.shown)
target = { guid = "Creature-0-1-0-1-1618-1", name = "Wolf" } Tick(0.1) assert(not label.shown)

-- own gathers count once per node and raise the yield
loot = { { guid = GUID(176584, 5), id = 13463, n = 3 }, { guid = GUID(176584, 5), id = 13463, n = 3 }, { guid = GUID(176584, 5), id = 13468, n = 1 } }
Fire("LOOT_READY") Fire("LOOT_OPENED")
assert(ShouldIGrabCharDB.herb[13463].n == 1 and ShouldIGrabCharDB.herb[13463].ratio == 1.5)
loot = { { guid = "Creature-0-1-0-1-1618-1", id = 2447, n = 1 } } Fire("LOOT_READY")
assert(not ShouldIGrabCharDB.herb[2447])
-- ... and the loot messages get their value; in every chat window the same
local line = 0
local function Message(format, id, n, again)
	if not again then line = line + 1 end
	local text = format:format("|cffffffff|Hitem:" .. id .. "::|h[x]|h|r", n)
	local discard, new, player = lootFilter(nil, "CHAT_MSG_LOOT", text, "Wulfos", "", "", "", "", 0, 0, "", 0, line, "guid")
	assert(discard == false and (new == nil or (new:sub(1, #text) == text and player == "Wulfos")))
	return new and new:sub(#text + 1)
end
assert(Message("Anna erhält Beute: %sx%d.", 13463, 6) == nil, "somebody else's")
local suffix = Message(LOOT_ITEM_SELF_MULTIPLE, 13463, 6)
print("loot message:", suffix)
assert(suffix:find("^ %(.-%)$"))
assert(Message(LOOT_ITEM_SELF_MULTIPLE, 13463, 6, true) == suffix)
suffix = Message(LOOT_ITEM_SELF, 13468)
print("loot message:", suffix)
assert(suffix:find("^ %(.-%)$") and not suffix:find(",", 1, true))
assert(Message(LOOT_ITEM_SELF, 13468) == nil, "bought or looted elsewhere")
Fire("LOOT_CLOSED")

-- a vein: each loot window is one tap, all windows of one vein count as one gather
for _ = 1, 4 do
	loot = { { guid = GUID(3763, 7), id = 2770, n = 1 } }
	Fire("LOOT_READY") Fire("LOOT_OPENED") Fire("LOOT_CLOSED")
	assert(Message(LOOT_ITEM_SELF, 2770))
end
local vein = ShouldIGrabCharDB.vein["Copper Vein"]
-- an item that is not loaded yet is read at LOOT_OPENED; no message while switched off
local getLink = GetLootSlotLink
GetLootSlotLink = function() end
loot = { { guid = GUID(1618, 9), id = 2447, n = 3 } } Fire("LOOT_READY")
assert(Message(LOOT_ITEM_SELF_MULTIPLE, 2447, 3) == nil)
GetLootSlotLink = getLink Fire("LOOT_OPENED") Fire("LOOT_CLOSED")
SlashCmdList.SHOULDIGRAB("chat") assert(Message(LOOT_ITEM_SELF_MULTIPLE, 2447, 3) == nil)
SlashCmdList.SHOULDIGRAB("chat") assert(Message(LOOT_ITEM_SELF_MULTIPLE, 2447, 3))
ShouldIGrabCharDB.herb[2447] = nil
assert(vein.n == 1 and math.abs(vein.ratio - 4 / 3) < 1e-9)
target = { guid = GUID(1731), name = "Kupfervorkommen" } Tick(1) assert(label.shown)
print("Kupfervorkommen:", label.value.text)

-- the minimap's tooltip: each row that names a node gets its value, once; others stay as they are
local shows, tipData = 0
local tip = { GetName = function() return "Tip" end, Show = function() shows = shows + 1 end, GetPrimaryTooltipData = function() return tipData end }
local unreadable -- the row once showed a protected text
local rewrite -- another addon changing the first row before this one sees it
local function Hover(...)
	local data = { lines = {} }
	for i, text in ipairs({ ... }) do
		data.lines[i] = { leftText = text, lineIndex = i }
		_G["TipTextLeft" .. i] = Region(UIParent, true)
		_G["TipTextLeft" .. i].text = text
	end
	data.type = 21
	tipData = data
	if rewrite then TipTextLeft1.text = rewrite(TipTextLeft1.text) end
	if unreadable then rawset(TipTextLeft1, "GetText", function() return SECRET end) end
	minimapCall(tip, data) -- both ways in, and nothing twice
	minimapHook(tip)
	return TipTextLeft1.text, TipTextLeft2 and TipTextLeft2.text
end
local one, two = Hover("|T136065:0|tTraumblatt", "Briefkasten")
print("minimap:", one)
assert(one:find("^|T136065:0|tTraumblatt |cffcccccc~") and select(2, one:gsub("~", "")) == 1 and two == "Briefkasten")
one = Hover("|A:x:0:0|aFriedensblume\nWolf\n|cffffffffKupfervorkommen|r")
assert(one:find("^|A:x:0:0|aFriedensblume |c[^\n]+\nWolf\n|cffffffffKupfervorkommen|r |cffcccccc~"))
assert(shows > 0)
rewrite = function(text) return "|cffff8000" .. text .. "|r" end
assert(Hover("Traumblatt"):find("^|cffff8000Traumblatt|r |cffcccccc~"))
rewrite = function(text) return text .. " (270)" end
assert(Hover("Traumblatt"):find("^Traumblatt %(270%) |cffcccccc~"))
rewrite = nil
one = Hover("Mageres Kupfervorkommen|nTraumblatt")
assert(select(2, one:gsub("~", "")) == 2)
assert(Hover(SECRET) == SECRET) -- hidden from addons: left alone, no error
SlashCmdList.SHOULDIGRAB("debug")
unreadable = true -- but its data is plain: value added, once
one = Hover("Sonnengras") assert(one == "Sonnengras")
one = Hover("Traumblatt")
assert(one:find("^Traumblatt |cffcccccc~") and select(2, one:gsub("~", "")) == 1, one)
-- the data is protected too: without the client's functions nothing happens, with them the value shows
assert(Hover(SECRET) == SECRET)
Native()
unreadable = false
local shown = Hover(S("|T136065:0|tTraumblatt"))
assert(issecretvalue(shown) and shown.s:find("^|T136065:0|tTraumblatt|c00000001|r |cffcccccc~") and select(2, shown.s:gsub("~", "")) == 1, shown.s)
print("protected:", shown.s)
-- plants that are not named like their herb
for _, name in ipairs({ "Bergsilbersalbei", "Verwelkte Friedensblume", "Arthas’ Tränen" }) do
	assert(Hover(name):find("~"), name)
	assert(select(2, Hover(S(name)).s:gsub("~", "")) == 1, name)
end
assert(Hover(S("Kupfervorkommen")).s:find("~") and Hover(S("Briefkasten")).s == "Briefkasten")
-- without the callback the other way in is enough
local keep = minimapCall
minimapCall = function() end
assert(Hover("Traumblatt"):find("~"))
minimapCall = keep
-- a name only known from walking up to the node
assert(Hover("Filon de cuivre") == "Filon de cuivre")
target = { guid = GUID(1731), name = "Filon de cuivre" } Tick(0.1)
assert(Hover("Filon de cuivre"):find("~"))
assert(ShouldIGrabDB.names.deDE["Filon de cuivre"] == 1731)

-- nodes of a profession the character lacks stay blank unless wanted
C_SkillInfo = { GetNumSkillLines = function() return 5 end, GetSkillLineInfoByID = function(id) return id == 182 and { maxRank = 300 } or nil end }
Tick(6) assert(not label.shown)
assert(Hover("Kupfervorkommen") == "Kupfervorkommen")
SlashCmdList.SHOULDIGRAB("untrained") Tick(1) assert(label.shown)

for _, c in ipairs({ "", "list", "debug", "scale 120", "source bad", "source dbmarket" }) do SlashCmdList.SHOULDIGRAB(c) end
assert(ShouldIGrabDB.scale == 120)

-- prices from Auctionator: by choice, or because TSM is missing; without both there is no price
target = { guid = GUID(176584), name = "Traumblatt" } Tick(1)
local function Shown() Tick(1) return label.value.text end
local fromTSM = Shown()
assert(settings.priceAddon and settings.scale and settings.untrained and settings.cvars)
assert(options()[2].label == "Auctionator (nicht geladen)" and options()[1].label == "TradeSkillMaster")
settings.priceAddon.Set("auctionator") assert(Shown() == fromTSM, "not loaded: TSM is used")
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
	assert(caller == "ShouldIGrab" and type(id) == "number") return 70000000 end } } }
now = now + 61
local fromAuctionator = Shown() assert(fromAuctionator ~= fromTSM)
assert(options()[2].label == "Auctionator")
SlashCmdList.SHOULDIGRAB("prices tsm") assert(ShouldIGrabDB.priceAddon == "tsm" and Shown() == fromTSM)
SlashCmdList.SHOULDIGRAB("prices nonsense") assert(ShouldIGrabDB.priceAddon == "tsm")
local tsm = TSM_API
TSM_API = nil now = now + 61 assert(Shown() == fromAuctionator)
SlashCmdList.SHOULDIGRAB("prices") SlashCmdList.SHOULDIGRAB("source x") SlashCmdList.SHOULDIGRAB("options")
Auctionator = nil now = now + 61 assert(Shown():find("kein Preis"))
Fire("PLAYER_ENTERING_WORLD")
TSM_API = tsm now = now + 61 assert(Shown() == fromTSM)
settings.cvars.Set(false) assert(cvars.SoftTargetInteract == original.SoftTargetInteract)
settings.cvars.Set(true) assert(cvars.SoftTargetInteract == "3")

-- other addons get the same value as shown, by object number or name
local copper, lowerLimit, text = ShouldIGrab.GetValue(176584)
assert(copper > 0 and lowerLimit == false and text == Shown())
assert(ShouldIGrab.GetValue("Traumblatt") == copper and ShouldIGrab.GetValue("Kupfervorkommen") > 0)
assert(ShouldIGrab.GetValue("Briefkasten") == nil and ShouldIGrab.GetValue(1) == nil and ShouldIGrab.GetValue() == nil)
assert(ShouldIGrab.GetValue(SECRET) == nil and ShouldIGrab.GetValue({}) == nil)
TSM_API = nil now = now + 61 assert(ShouldIGrab.GetValue(176584) == nil)
TSM_API = tsm now = now + 61 assert(ShouldIGrab.GetValue(176584) == copper)

-- the player's game settings come back; with Lueur on, nothing is written at all
Fire("PLAYER_LOGOUT")
for k, v in pairs(original) do assert(cvars[k] == v, k) end
lueur, LueurDB = true, { enabled = true }
Fire("PLAYER_ENTERING_WORLD")
for k, v in pairs(original) do assert(cvars[k] == v, k) end
assert(#ShouldIGrabDB.minimapLog > 3)
for _, line in ipairs(ShouldIGrabDB.minimapLog) do print("  log", line) assert(not line:find(": error")) end
print("all tests passed")
