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
Fire("LOOT_CLOSED")

-- a vein: each loot window is one tap, all windows of one vein count as one gather
for _ = 1, 4 do
	loot = { { guid = GUID(3763, 7), id = 2770, n = 1 } }
	Fire("LOOT_READY") Fire("LOOT_OPENED") Fire("LOOT_CLOSED")
end
local vein = ShouldIGrabCharDB.vein["Copper Vein"]
assert(vein.n == 1 and math.abs(vein.ratio - 4 / 3) < 1e-9)
target = { guid = GUID(1731), name = "Kupfervorkommen" } Tick(1) assert(label.shown)
print("Kupfervorkommen:", label.value.text)

-- nodes of a profession the character lacks stay blank unless wanted
C_SkillInfo = { GetNumSkillLines = function() return 5 end, GetSkillLineInfoByID = function(id) return id == 182 and { maxRank = 300 } or nil end }
Tick(6) assert(not label.shown)
SlashCmdList.SHOULDIGRAB("untrained") Tick(1) assert(label.shown)

for _, c in ipairs({ "", "list", "debug", "scale 120", "source bad", "source dbmarket" }) do SlashCmdList.SHOULDIGRAB(c) end
assert(ShouldIGrabDB.scale == 120)

-- the player's game settings come back; with Lueur on, nothing is written at all
Fire("PLAYER_LOGOUT")
for k, v in pairs(original) do assert(cvars[k] == v, k) end
lueur, LueurDB = true, { enabled = true }
Fire("PLAYER_ENTERING_WORLD")
for k, v in pairs(original) do assert(cvars[k] == v, k) end
print("all tests passed")
