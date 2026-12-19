# Character To CSV

WoW Forever addon: a "Scan to CSV" button on the character screen that saves level, gear, talents, skills and professions to `~/Desktop/Macbook main folder/projectsFF/Characters/<Name>/<Name> - <Realm> - <date time>.csv`.

## Pieces

- `addon/CharacterToCSV/`: the addon. Stores CSV lines in `CHARTOCSV_DATA["<Name>/<file>.csv"]`, keeping only the newest scan per character. Addons can only write on /reload or logout, so the button becomes "Reload to Save" after a scan. Live copy: `/Applications/World of Warcraft/_forever_/Interface/AddOns/CharacterToCSV/` (fully restart WoW after changing files).
- `addon/tests/fake_character.lua`: runs the addon against a fake character (old-style skill and talent API) and writes a fake saved variables file. `lua addon/tests/fake_character.lua addon/CharacterToCSV/CharacterToCSV.lua out.lua`
- `addon/tests/forever_overrides.lua`: swaps in a guess at Forever's API (no GetNumSkillLines, GetProfessions + C_SkillInfo, C_SpecializationInfo.GetTalentInfo). Insert `dofile("addon/tests/forever_overrides.lua")` before the harness's `dofile(arg[1])` to use it.
- `exporter/export.py`: writes each scan that isn't on disk yet. Never overwrites, so old scans stay as history. Live copy `~/.character-to-csv/export.py`, run by launchd `com.williamparker.character-to-csv` watching the saved variables file.

## CSV columns

Section, Group, Name, Value, Max, Details. Sections: Character (info), Gear (Group = slot, Value = item level), Profession and Skill (Value/Max = rank), Talent Tree (points spent), Talent (rank / max rank, learned talents only).

## Forever API notes

- Forever removed `GetItemInfo` (use `C_Item.GetItemInfo`) and `GetNumSkillLines`/`GetSkillLineInfo`. Professions come from `GetProfessions`/`GetProfessionInfo`; weapon skills from `C_SkillInfo.GetSkillLineInfoByID(id)`, which only answers by id, so the addon has a list of known skill ids.
- `GetRealmName()` returned "" on Forever; the file name drops the realm when it is blank.
- Each scan also writes `CHARTOCSV_DEBUG` (not exported) listing which skill and talent functions exist and what they returned. Read it from the saved variables file when a section comes out empty.
- Second scan (2026-12-18) confirmed `GetProfessions` and `C_SkillInfo.GetSkillLineInfoByID`. Its debug output showed Forever also has `C_SkillInfo.GetNumSkillLines`/`GetSkillLineInfo`/`ExpandSkillHeader` (index based, rows are tables with name, isHeader, isCollapsed, rank, maxRank, modifier, skillID), now the main skill path.
- No `GetTalentTabInfo`. `C_SpecializationInfo.GetTalentInfo` errors with "query.tier must be specified", so the addon tries { tier, column } slots first, but on Forever those come back empty. Talents actually come from `C_ClassTalents.GetActiveConfigID()` + `C_Traits` nodes (confirmed 2026-12-18 third scan: 14 talents, 33 points at level 42). Talents aren't grouped by tree because the trait nodes carry no tree name.
- The Forever skill list repeats each profession; under different skill ids, so rows are deduped by name. `GetSpecializationInfo` returns the class name ("Priest"), so no spec row is written then.
