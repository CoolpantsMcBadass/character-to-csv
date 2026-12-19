-- Character To CSV: a "Scan to CSV" button on the character screen. It reads
-- the character's info, gear, talents, skills and professions and stores
-- them as CSV lines in CHARTOCSV_DATA, keyed by "<Name>/<file name>.csv".
-- WoW only writes that to disk on /reload or logout; a launchd watcher on
-- the Mac then writes the file to ~/Desktop/Macbook main folder/projectsFF/Characters/<Name>/.

local PREFIX = "|cff33ff99Character To CSV|r: "

local HEADER = "Section,Group,Name,Value,Max,Details"

-- Equipment slot ids in character screen order.
local SLOTS = {
  { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulder" }, { 15, "Back" },
  { 5, "Chest" }, { 4, "Shirt" }, { 19, "Tabard" }, { 9, "Wrist" },
  { 10, "Hands" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" },
  { 11, "Ring 1" }, { 12, "Ring 2" }, { 13, "Trinket 1" }, { 14, "Trinket 2" },
  { 16, "Main Hand" }, { 17, "Off Hand" }, { 18, "Ranged" }, { 0, "Ammo" },
}

local QUALITY = {
  [0] = "Poor", [1] = "Common", [2] = "Uncommon", [3] = "Rare",
  [4] = "Epic", [5] = "Legendary", [6] = "Artifact", [7] = "Heirloom",
}

-- Skill line headers whose entries count as professions.
local PROFESSION_HEADERS = {
  ["Professions"] = true,
  ["Secondary Skills"] = true,
}

-- Forever moved some item functions into C_Item.
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local button

local function Say(msg)
  print(PREFIX .. msg)
end

local function Field(value)
  if value == nil then
    return ""
  end
  local s = tostring(value)
  if s:find('[,"\n]') then
    s = '"' .. s:gsub('"', '""') .. '"'
  end
  return s
end

local function Row(out, section, group, name, value, max, details)
  out[#out + 1] = table.concat({
    Field(section), Field(group), Field(name), Field(value), Field(max), Field(details),
  }, ",")
end

local function RealmName()
  local realm = GetRealmName()
  if (not realm or realm == "") and GetNormalizedRealmName then
    realm = GetNormalizedRealmName()
  end
  return realm or ""
end

local function AddInfo(out)
  local name = UnitName("player")
  local className = UnitClass("player")
  local raceName = UnitRace("player")
  local guild, guildRank = GetGuildInfo("player")
  local level = UnitLevel("player")

  Row(out, "Character", "Info", "Name", name)
  Row(out, "Character", "Info", "Realm", RealmName())
  Row(out, "Character", "Info", "Level", level)
  Row(out, "Character", "Info", "Race", raceName)
  Row(out, "Character", "Info", "Class", className)
  Row(out, "Character", "Info", "Faction", (UnitFactionGroup("player")))
  if guild then
    Row(out, "Character", "Info", "Guild", guild, nil, guildRank)
  end
  local maxXP = UnitXPMax("player")
  if maxXP and maxXP > 0 then
    Row(out, "Character", "Info", "Experience", UnitXP("player"), maxXP,
      string.format("%.1f%% of level %d", UnitXP("player") / maxXP * 100, level))
  end
  Row(out, "Character", "Info", "Gold", string.format("%.4f", GetMoney() / 10000), nil,
    GetCoinText and GetCoinText(GetMoney(), " ") or nil)
end

local function AddGear(out)
  for _, slot in ipairs(SLOTS) do
    local id, slotName = slot[1], slot[2]
    local link = GetInventoryItemLink("player", id)
    if link then
      -- The link name includes random suffixes ("of the Bear").
      local itemName = link:match("%[(.-)%]")
      local itemID, enchantID = link:match("item:(%d+):(%d*)")
      local _, _, _, itemLevel = GetItemInfo(link)
      local quality = GetInventoryItemQuality("player", id)
      local details = { QUALITY[quality] or quality, "item " .. itemID }
      if enchantID and enchantID ~= "" and enchantID ~= "0" then
        details[#details + 1] = "enchant " .. enchantID
      end
      local count = GetInventoryItemCount("player", id)
      if id == 0 and count and count > 0 then
        details[#details + 1] = count .. " in bags"
      end
      local durability, maxDurability = GetInventoryItemDurability(id)
      if durability and maxDurability then
        details[#details + 1] = string.format("durability %d/%d", durability, maxDurability)
      end
      Row(out, "Gear", slotName, itemName, itemLevel, nil, table.concat(details, "; "))
    else
      Row(out, "Gear", slotName, "(empty)")
    end
  end
end

local function SpellName(spellID)
  if not spellID then
    return nil
  end
  if C_Spell and C_Spell.GetSpellName then
    return C_Spell.GetSpellName(spellID)
  end
  return GetSpellInfo and (GetSpellInfo(spellID))
end

-- Row talents: C_SpecializationInfo.GetTalentInfo takes a { tier, column }
-- query and returns a table for that slot.
local function AddTierTalents(out)
  local S = C_SpecializationInfo
  if not (S and S.GetTalentInfo) then
    return 0
  end
  local group = S.GetActiveSpecGroup and S.GetActiveSpecGroup() or 1
  local found = 0
  for tier = 1, 12 do
    for column = 1, 4 do
      local ok, t = pcall(S.GetTalentInfo, { tier = tier, column = column, groupIndex = group })
      if ok and type(t) == "table" and (t.selected or (t.rank and t.rank > 0)) then
        found = found + 1
        Row(out, "Talent", "Tier " .. tier, t.name or SpellName(t.spellID), t.rank or 1, t.maxRank or 1,
          "column " .. column)
      end
    end
  end
  return found
end

-- Talent trees: C_ClassTalents gives the active loadout, C_Traits its nodes.
local function AddTraitTalents(out)
  if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits) then
    return 0
  end
  local configID = C_ClassTalents.GetActiveConfigID()
  local config = configID and C_Traits.GetConfigInfo(configID)
  if not config then
    return 0
  end
  local learned = {}
  for _, treeID in ipairs(config.treeIDs or {}) do
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
      local node = C_Traits.GetNodeInfo(configID, nodeID)
      if node and node.activeRank and node.activeRank > 0 and node.activeEntry then
        local entry = C_Traits.GetEntryInfo(configID, node.activeEntry.entryID)
        local def = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
        learned[#learned + 1] = {
          name = def and (def.overrideName or SpellName(def.spellID)) or ("node " .. nodeID),
          rank = node.activeRank, maxRank = node.maxRanks, x = node.posX or 0, y = node.posY or 0,
        }
      end
    end
  end
  table.sort(learned, function(a, b)
    if a.y ~= b.y then
      return a.y < b.y
    end
    return a.x < b.x
  end)
  local spent = 0
  for _, t in ipairs(learned) do
    spent = spent + t.rank
    Row(out, "Talent", "Talents", t.name, t.rank, t.maxRank)
  end
  if #learned > 0 then
    Row(out, "Talent Tree", "Summary", "Points spent", spent)
  end
  return #learned
end

local function AddTalentsForever(out)
  local S = C_SpecializationInfo
  if S and S.GetSpecialization then
    local specIndex = S.GetSpecialization()
    if specIndex and specIndex > 0 and S.GetSpecializationInfo then
      -- Forever reports the class name here; only a real spec is worth a row.
      local _, specName = S.GetSpecializationInfo(specIndex)
      if specName and specName ~= UnitClass("player") then
        Row(out, "Talent Tree", "Specialization", specName)
      end
    end
  end
  local found = AddTierTalents(out)
  if found == 0 then
    found = AddTraitTalents(out)
  end
  if found == 0 then
    Row(out, "Note", "Talents", "No learned talents found; see CHARTOCSV_DEBUG")
  end
end

-- GetTalentTabInfo returns (name, icon, pointsSpent, ...) on older clients
-- and (id, name, description, icon, pointsSpent, ...) on newer ones.
local function TabInfo(tab)
  local a, b, c, d, e = GetTalentTabInfo(tab)
  if type(a) == "number" then
    return b, e
  end
  return a, c
end

-- Old clients have GetTalentInfo(tab, i); Cataclysm-era clients moved it to
-- C_SpecializationInfo.GetTalentInfo, which takes and returns tables.
local function TalentInfo(tab, i)
  if GetTalentInfo then
    local name, _, tier, column, rank, maxRank = GetTalentInfo(tab, i)
    return name, tier, column, rank, maxRank
  end
  local t = C_SpecializationInfo.GetTalentInfo({ tabIndex = tab, talentIndex = i })
  if t then
    return t.name, t.tier, t.column, t.rank, t.maxRank
  end
end

local function AddTalents(out)
  if not GetTalentTabInfo then
    AddTalentsForever(out)
    return
  end
  local hasTalentInfo = GetTalentInfo or (C_SpecializationInfo and C_SpecializationInfo.GetTalentInfo)
  local summary = {}
  for tab = 1, GetNumTalentTabs and GetNumTalentTabs() or 3 do
    local treeName, spent = TabInfo(tab)
    if not treeName then
      break
    end
    summary[#summary + 1] = string.format("%s %d", treeName, spent or 0)
    local learned = {}
    if hasTalentInfo then
      for i = 1, GetNumTalents and GetNumTalents(tab) or 40 do
        local ok, name, tier, column, rank, maxRank = pcall(TalentInfo, tab, i)
        if not ok or not name then
          break
        end
        if rank and rank > 0 then
          learned[#learned + 1] = { name = name, tier = tier or 0, column = column or 0, rank = rank, maxRank = maxRank }
        end
      end
    end
    table.sort(learned, function(x, y)
      if x.tier ~= y.tier then
        return x.tier < y.tier
      end
      return x.column < y.column
    end)
    Row(out, "Talent Tree", treeName, treeName, spent)
    for _, t in ipairs(learned) do
      Row(out, "Talent", treeName, t.name, t.rank, t.maxRank, "tier " .. t.tier)
    end
  end
  if not hasTalentInfo then
    Row(out, "Note", "Talents", "Tree totals only; no per-talent API found")
  end
  local unspent = UnitCharacterPoints and UnitCharacterPoints("player")
  Row(out, "Talent Tree", "Summary", "Spec", table.concat(summary, " / "), nil,
    unspent and (unspent .. " unspent points") or nil)
end

local PRIMARY_PROFESSIONS = {
  [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy",
  [182] = "Herbalism", [186] = "Mining", [197] = "Tailoring",
  [202] = "Engineering", [333] = "Enchanting", [393] = "Skinning",
}
local SECONDARY_PROFESSIONS = { [129] = "First Aid", [185] = "Cooking", [356] = "Fishing" }

-- Skill lines read through C_SkillInfo, which only answers by id.
local KNOWN_SKILLS = {
  { "Weapon Skills", 43, "Swords" }, { "Weapon Skills", 55, "Two-Handed Swords" },
  { "Weapon Skills", 44, "Axes" }, { "Weapon Skills", 172, "Two-Handed Axes" },
  { "Weapon Skills", 54, "Maces" }, { "Weapon Skills", 160, "Two-Handed Maces" },
  { "Weapon Skills", 229, "Polearms" }, { "Weapon Skills", 136, "Staves" },
  { "Weapon Skills", 173, "Daggers" }, { "Weapon Skills", 473, "Fist Weapons" },
  { "Weapon Skills", 162, "Unarmed" }, { "Weapon Skills", 45, "Bows" },
  { "Weapon Skills", 46, "Guns" }, { "Weapon Skills", 226, "Crossbows" },
  { "Weapon Skills", 176, "Thrown" }, { "Weapon Skills", 228, "Wands" },
  { "Weapon Skills", 95, "Defense" }, { "Class Skills", 633, "Lockpicking" },
}

local function ModifierText(modifier)
  if modifier and modifier ~= 0 then
    return string.format("%+d from gear or buffs", modifier)
  end
end

-- Forever removed GetNumSkillLines; professions come from GetProfessions
-- and other skills from C_SkillInfo.GetSkillLineInfoByID.
local function AddSkillsForever(out)
  local seen = {}
  if GetProfessions then
    local indices = { GetProfessions() }
    for i = 1, select("#", GetProfessions()) do
      local index = indices[i]
      if index then
        local name, _, rank, maxRank, _, _, skillLine, modifier = GetProfessionInfo(index)
        if name then
          seen[skillLine or name] = true
          local group = SECONDARY_PROFESSIONS[skillLine] and "Secondary Skills" or "Professions"
          Row(out, "Profession", group, name, rank, maxRank, ModifierText(modifier))
        end
      end
    end
  end
  if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
    for _, ids in ipairs({ PRIMARY_PROFESSIONS, SECONDARY_PROFESSIONS }) do
      for id, name in pairs(ids) do
        if not seen[id] and not seen[name] then
          local ok, row = pcall(C_SkillInfo.GetSkillLineInfoByID, id)
          local rank = ok and type(row) == "table" and (row.rank or row.skillRank)
          if rank and rank > 0 then
            local group = SECONDARY_PROFESSIONS[id] and "Secondary Skills" or "Professions"
            Row(out, "Profession", group, row.skillName or row.name or name, rank,
              row.maxRank or row.skillMaxRank, ModifierText(row.modifier or row.skillModifier))
          end
        end
      end
    end
    for _, skill in ipairs(KNOWN_SKILLS) do
      local ok, row = pcall(C_SkillInfo.GetSkillLineInfoByID, skill[2])
      local rank = ok and type(row) == "table" and (row.rank or row.skillRank)
      if rank and rank > 0 then
        Row(out, "Skill", skill[1], row.skillName or row.name or skill[3], rank,
          row.maxRank or row.skillMaxRank, ModifierText(row.modifier or row.skillModifier))
      end
    end
  else
    Row(out, "Note", "Skills", "No C_SkillInfo on this client; weapon skills not read")
  end
end

-- The skill list API as (count, info, expand), where info(i) returns a table.
-- Old clients have it as globals returning values; Forever moved it into
-- C_SkillInfo, returning tables.
local function SkillListAPI()
  if GetNumSkillLines then
    local function info(i)
      local name, isHeader, isExpanded, rank, _, modifier, maxRank = GetSkillLineInfo(i)
      return { name = name, isHeader = isHeader, isCollapsed = isHeader and not isExpanded,
        rank = rank, modifier = modifier, maxRank = maxRank }
    end
    return GetNumSkillLines, info, ExpandSkillHeader
  end
  if C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetSkillLineInfo then
    return C_SkillInfo.GetNumSkillLines, C_SkillInfo.GetSkillLineInfo, C_SkillInfo.ExpandSkillHeader
  end
end

local function AddSkills(out)
  local count, info, expand = SkillListAPI()
  if not count then
    AddSkillsForever(out)
    return
  end
  -- Collapsed headers hide their skills. Expand from the bottom up so the
  -- indices above don't shift.
  if expand then
    for i = count(), 1, -1 do
      local row = info(i)
      if row and row.isHeader and row.isCollapsed then
        expand(i)
      end
    end
  end

  local professions, skills = {}, {}
  -- Forever lists each profession twice in the skill list, under two
  -- different skill ids, so match on the name.
  local seen = {}
  local header
  for i = 1, count() do
    local row = info(i)
    if row and row.isHeader then
      header = row.name
    elseif row and row.name and not seen[row.name] then
      seen[row.name] = true
      local id = row.skillID
      local isProfession = PROFESSION_HEADERS[header] or PRIMARY_PROFESSIONS[id] or SECONDARY_PROFESSIONS[id]
      local list = isProfession and professions or skills
      list[#list + 1] = { isProfession and "Profession" or "Skill", header, row.name, row.rank, row.maxRank,
        ModifierText(row.modifier) }
    end
  end
  for _, r in ipairs(professions) do
    Row(out, unpack(r))
  end
  for _, r in ipairs(skills) do
    Row(out, unpack(r))
  end
end

-- Records which skill and talent APIs this client has, and what they
-- return, in CHARTOCSV_DEBUG (not exported) so missing data can be traced.
local function Describe(value)
  if type(value) ~= "table" then
    return tostring(value)
  end
  local parts = {}
  for k, v in pairs(value) do
    parts[#parts + 1] = tostring(k) .. "=" .. (type(v) == "table" and "{...}" or tostring(v))
  end
  table.sort(parts)
  return "{" .. table.concat(parts, ", ") .. "}"
end

local function Probe(label, fn, ...)
  if not fn then
    return label .. ": missing"
  end
  local results = { pcall(fn, ...) }
  local parts = {}
  for i = 2, select("#", unpack(results)) do
    parts[#parts + 1] = Describe(results[i])
  end
  return label .. (results[1] and " -> " or " error: ") .. table.concat(parts, ", ")
end

local function Diagnose()
  local spec = C_SpecializationInfo or {}
  local skill = C_SkillInfo or {}
  local lines = {}
  for _, g in ipairs({ "GetNumSkillLines", "GetProfessions", "GetNumTalentTabs", "GetTalentTabInfo",
      "GetNumTalents", "GetTalentInfo", "UnitCharacterPoints", "C_SkillInfo", "C_SpecializationInfo",
      "C_ClassTalents", "C_Traits" }) do
    lines[#lines + 1] = g .. ": " .. type(_G[g])
  end
  local keys = {}
  for k in pairs(skill) do keys[#keys + 1] = k end
  for k in pairs(spec) do keys[#keys + 1] = "Spec." .. k end
  table.sort(keys)
  lines[#lines + 1] = "functions: " .. table.concat(keys, ", ")
  lines[#lines + 1] = Probe("GetRealmName()", GetRealmName)
  lines[#lines + 1] = Probe("GetProfessions()", GetProfessions)
  lines[#lines + 1] = Probe("C_SkillInfo.GetSkillLineInfoByID(136)", skill.GetSkillLineInfoByID, 136)
  lines[#lines + 1] = Probe("C_SkillInfo.GetSkillLineInfo(1)", skill.GetSkillLineInfo, 1)
  lines[#lines + 1] = Probe("Spec.GetSpecialization()", spec.GetSpecialization)
  lines[#lines + 1] = Probe("Spec.GetActiveSpecGroup()", spec.GetActiveSpecGroup)
  for _, q in ipairs({ { tier = 1, column = 1 }, { tier = 1, column = 2 }, { tier = 2, column = 1 } }) do
    lines[#lines + 1] = Probe(string.format("Spec.GetTalentInfo(tier %d, column %d)", q.tier, q.column),
      spec.GetTalentInfo, q)
  end
  local classTalents = C_ClassTalents or {}
  lines[#lines + 1] = Probe("C_ClassTalents.GetActiveConfigID()", classTalents.GetActiveConfigID)
  CHARTOCSV_DEBUG = lines
end

local function Scan()
  local out = { HEADER }
  -- One missing API shouldn't lose the whole scan.
  for _, section in ipairs({ { "Character", AddInfo }, { "Gear", AddGear },
      { "Skills", AddSkills }, { "Talents", AddTalents } }) do
    local ok, err = pcall(section[2], out)
    if not ok then
      Say(section[1] .. " section failed: " .. tostring(err))
      Row(out, "Error", section[1], tostring(err))
    end
  end
  pcall(Diagnose)

  local name = UnitName("player")
  local realm = RealmName()
  local stamp = date("%Y-%m-%d %H%M")
  local key
  if realm ~= "" then
    key = string.format("%s/%s - %s - %s.csv", name, name, realm, stamp)
  else
    key = string.format("%s/%s - %s.csv", name, name, stamp)
  end

  -- Keep only the newest scan per character; the exporter keeps every file
  -- it has already written.
  local prefix = name .. "/"
  for k in pairs(CHARTOCSV_DATA) do
    if type(k) == "string" and k:sub(1, #prefix) == prefix then
      CHARTOCSV_DATA[k] = nil
    end
  end
  CHARTOCSV_DATA[key] = out
  return #out - 1
end

local function OnClick()
  if button.readyToReload then
    ReloadUI()
    return
  end
  local count = Scan()
  Say(string.format("saved %d rows for %s. Click the button or /reload to write the CSV.",
    count, UnitName("player")))
  button:SetText("Reload to Save")
  button.readyToReload = true
end

local function CreateButton()
  button = CreateFrame("Button", "CharacterToCSVButton", PaperDollFrame, "UIPanelButtonTemplate")
  button:SetSize(96, 20)
  if CharacterLevelText then
    button:SetPoint("RIGHT", CharacterLevelText, "LEFT", -16, 0)
  else
    button:SetPoint("TOPRIGHT", CharacterFrame, "TOPRIGHT", -40, -44)
  end
  button:SetFrameStrata("HIGH")
  button:SetText("Scan to CSV")
  button:SetScript("OnClick", OnClick)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Scan to CSV")
    GameTooltip:AddLine("Saves your level, gear, talents, skills and professions to projectsFF/Characters/"
      .. UnitName("player") .. "/ after a reload.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" and arg1 == "CharacterToCSV" then
    CHARTOCSV_DATA = CHARTOCSV_DATA or {}
    CreateButton()
  end
end)
events:RegisterEvent("ADDON_LOADED")
