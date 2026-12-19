-- Runs the addon outside the game against a fake character, clicks the
-- button, and writes CHARTOCSV_DATA in WoW's saved variables format.
-- lua addon/tests/fake_character.lua addon/CharacterToCSV/CharacterToCSV.lua out.lua

unpack = table.unpack
function print(...) io.stderr:write(table.concat({ ... }, " "), "\n") end
function date(fmt) return os.date(fmt, 1797000000) end

local frames = {}
function CreateFrame(_, name)
  local f = { scripts = {}, events = {} }
  function f:SetScript(k, fn) self.scripts[k] = fn end
  function f:RegisterEvent(e) self.events[e] = true end
  function f:SetText(t) self.text = t end
  function f:SetSize() end
  function f:SetPoint() end
  function f:SetFrameStrata() end
  frames[#frames + 1] = f
  if name then _G[name] = f end
  return f
end
PaperDollFrame, CharacterFrame = {}, {}
function ReloadUI() print("ReloadUI called") end

function UnitName() return "Testchar" end
function GetRealmName() return "Forever, Realm" end
function UnitLevel() return 42 end
function UnitClass() return "Mage", "MAGE" end
function UnitRace() return "Gnome", "Gnome" end
function UnitFactionGroup() return "Alliance" end
function GetGuildInfo() return nil end
function UnitXP() return 12000 end
function UnitXPMax() return 48000 end
function GetMoney() return 1234567 end
function UnitCharacterPoints() return 2 end

local gear = {
  [1] = { "|cff1eff00|Hitem:7720:0:0:0|h[Whitemane's Chapeau]|h|r", 2, 40 },
  [16] = { "|cff0070dd|Hitem:9419:1897:0:0|h[Galgann's \"Fireblaster\"]|h|r", 3, 47 },
  [11] = { "|cff1eff00|Hitem:15283:0:0:0|h[Jade Ring of the Owl]|h|r", 2, 38 },
}
function GetInventoryItemLink(_, slot) return gear[slot] and gear[slot][1] end
function GetInventoryItemQuality(_, slot) return gear[slot] and gear[slot][2] end
function GetInventoryItemCount() return 0 end
function GetInventoryItemDurability(slot) if slot == 1 then return 35, 50 end end
C_Item = {}
function C_Item.GetItemInfo(link)
  for _, g in pairs(gear) do
    if g[1] == link then return "x", link, g[2], g[3] end
  end
end

-- Newer GetTalentTabInfo signature, with talents out of tier order.
local tabs = {
  { "Arcane", { { "Arcane Focus", 2, 2, 3, 5 }, { "Arcane Subtlety", 1, 1, 2, 2 } } },
  { "Fire", { { "Improved Fireball", 1, 2, 5, 5 } } },
  { "Frost", {} },
}
function GetNumTalentTabs() return #tabs end
function GetTalentTabInfo(t)
  local spent = 0
  for _, x in ipairs(tabs[t][2]) do spent = spent + x[4] end
  return 100 + t, tabs[t][1], "desc", "icon", spent
end
function GetNumTalents(t) return #tabs[t][2] + 1 end
function GetTalentInfo(t, i)
  local x = tabs[t][2][i]
  if not x then return "Unlearned", "icon", 3, 1, 0, 3 end
  return x[1], "icon", x[2], x[3], x[4], x[5]
end

-- "Secondary Skills" starts collapsed.
local skills = {
  { "Class Skills", true, true },
  { "Arcane", false, false, 210, 0, 0, 210 },
  { "Professions", true, true },
  { "Enchanting", false, false, 150, 0, 0, 225 },
  { "Tailoring", false, false, 180, 0, 0, 225 },
  { "Secondary Skills", true, false },
  { "Weapon Skills", true, true },
  { "Staves", false, false, 198, 0, 5, 210 },
}
local hidden = { { "First Aid", false, false, 75, 0, 0, 150 }, { "Fishing", false, false, 1, 0, 0, 75 } }
local function visible()
  local v, skip = {}, false
  for _, s in ipairs(skills) do
    if s[2] then skip = not s[3] end
    if s[2] or not skip then v[#v + 1] = s end
  end
  return v
end
function GetNumSkillLines() return #visible() end
function GetSkillLineInfo(i) return unpack(visible()[i]) end
function ExpandSkillHeader(i)
  local s = visible()[i]
  s[3] = true
  if s[1] == "Secondary Skills" then
    for at, h in ipairs(skills) do
      if h == s then
        table.insert(skills, at + 1, hidden[2])
        table.insert(skills, at + 1, hidden[1])
        break
      end
    end
  end
end

dofile(arg[1])
for _, f in ipairs(frames) do
  if f.scripts.OnEvent then f.scripts.OnEvent(f, "ADDON_LOADED", "CharacterToCSV") end
end
CHARTOCSV_DATA["Othername/old.csv"] = { "a", "b" }
CHARTOCSV_DATA["Testchar/Testchar - Forever, Realm - 2020-01-01 0000.csv"] = { "stale", "x" }
CharacterToCSVButton.scripts.OnClick()
CharacterToCSVButton.scripts.OnClick()
assert(CharacterToCSVButton.text == "Reload to Save")

local function q(s)
  return '"' .. s:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n') .. '"'
end
local out = io.open(arg[2], "w")
out:write("\nCHARTOCSV_DATA = {\n")
for k, rows in pairs(CHARTOCSV_DATA) do
  out:write("[" .. q(k) .. "] = {\n")
  for _, r in ipairs(rows) do out:write(q(r) .. ", -- [x]\n") end
  out:write("},\n")
end
out:write("}\n")
out:close()
