GetNumSkillLines, GetSkillLineInfo, ExpandSkillHeader = nil, nil, nil
GetNumTalentTabs, GetNumTalents, GetTalentInfo, UnitCharacterPoints = nil, nil, nil, nil
function GetRealmName() return "" end
function GetNormalizedRealmName() return nil end
function GetProfessions() return 1, 2, nil, 4, 5 end
local profs = { { "Tailoring", "i", 180, 225, 0, 0, 197, 0 }, { "Enchanting", "i", 150, 225, 0, 0, 333, 0 },
  nil, { "Fishing", "i", 1, 75, 0, 0, 356, 0 }, { "Cooking", "i", 40, 75, 0, 0, 185, 0 } }
function GetProfessionInfo(i) return table.unpack(profs[i]) end
-- Shapes below match what Forever reported in CHARTOCSV_DEBUG on 2026-12-18.
local skillRows = {
  { name = "Professions", isHeader = true, isCollapsed = false },
  { name = "Tailoring", skillID = 197, rank = 181, maxRank = 225, modifier = 0 },
  { name = "Tailoring", skillID = 2540, rank = 181, maxRank = 225, modifier = 0 },
  { name = "Secondary Skills", isHeader = true, isCollapsed = true },
  { name = "Weapon Skills", isHeader = true, isCollapsed = false },
  { name = "Staves", skillID = 136, rank = 1, maxRank = 210, modifier = 0 },
  { name = "Wands", skillID = 228, rank = 199, maxRank = 210, modifier = 5 },
}
local hiddenSecondary = { name = "Cooking", skillID = 185, rank = 40, maxRank = 75, modifier = 0 }
C_SkillInfo = {
  GetNumSkillLines = function() return #skillRows end,
  GetSkillLineInfo = function(i) return skillRows[i] end,
  ExpandSkillHeader = function(i)
    if skillRows[i].isCollapsed then
      skillRows[i].isCollapsed = false
      table.insert(skillRows, i + 1, hiddenSecondary)
    end
  end,
}
local tierTalents = { [1] = { [2] = { name = "Spirit Tap", rank = 5, maxRank = 5 } },
  [2] = { [1] = { name = "Unbreakable Will", selected = true } } }
C_SpecializationInfo = {
  GetSpecialization = function() return 2 end,
  GetSpecializationInfo = function(i) return 256 + i, ({ "Discipline", "Holy", "Shadow" })[i] end,
  GetActiveSpecGroup = function() return 1 end,
  GetTalentInfo = function(q)
    if not q.tier then error("query.tier must be specified") end
    local t = tierTalents[q.tier] and tierTalents[q.tier][q.column]
    return t or { name = "Unlearned", selected = false, rank = 0 }
  end,
}
GetTalentTabInfo = nil
