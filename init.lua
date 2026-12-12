-- SPDX-License-Identifier: GPL-3.0-or-later

local extension = Package:new("baleishen")
extension:loadSkillSkelsByPath("./packages/baleishen/skills")
extension:loadSkillSkels(require "packages.baleishen.zm_zhangdi")

-- 只注册占栏模板，实体牌仍由若雷使用过的牌提供。
local slots = require "packages.baleishen.lightning_slots"
local slotCards, slotNames = {}, {}
for _, slot in ipairs(slots) do
  table.insert(slotCards, fk.CreateCard {
    name = "&" .. slot.name,
    type = Card.TypeEquip,
    sub_type = slot.subtype,
    ui_name = "lightning",
  })
  slotNames[slot.name] = "闪电"
end
extension:loadCardSkels(slotCards)
Fk:loadTranslationTable(slotNames)

-- 001
local dalei = General:new(extension, "zm_dalei", "god", 4, 4, General.Agender)
dalei:addSkills { "zm_lingbalei", "zm_yuzang" }

-- 002
local huolei = General:new(extension, "zm_huolei", "god", 4, 4, General.Agender)
huolei:addSkills { "zm_changxiongfei", "zm_yuzang" }

-- 003
local heilei = General:new(extension, "zm_heilei", "god", 4, 4, General.Agender)
heilei:addSkills { "zm_rufuzhong", "zm_yuzang" }

-- 004
local chailei = General:new(extension, "zm_chailei", "god", 4, 4, General.Agender)
chailei:addSkills { "zm_shitianke", "zm_yuzang" }

-- 005
local ruolei = General:new(extension, "zm_ruolei", "god", 4, 4, General.Agender)
ruolei:addSkills { "zm_wanleijiangshi", "zm_yuzang" }

-- 006
local tulei = General:new(extension, "zm_tulei", "god", 4, 4, General.Agender)
tulei:addSkills { "zm_honglongjunlei", "zm_yuzang" }

-- 007
local minglei = General:new(extension, "zm_minglei", "god", 4, 4, General.Agender)
minglei:addSkills { "zm_zhangdi", "zm_yuzang" }

-- 008
local fulei = General:new(extension, "zm_fulei", "god", 4, 4, General.Agender)
fulei:addSkills { "zm_leifu", "zm_yuzang" }

local translations = {
  ["zm_fulei"] = "伏雷",
  ["#zm_fulei"] = "道敷の右足",
  ["illustrator:zm_fulei"] = "光荣",
  ["designer:zm_fulei"] = "牛头马",
  ["zm_minglei"] = "鸣雷",
  ["#zm_minglei"] = "道敷の左足",
  ["illustrator:zm_minglei"] = "光荣",
  ["designer:zm_minglei"] = "牛头马",
  ["zm_tulei"] = "土雷",
  ["#zm_tulei"] = "道敷の右手",
  ["illustrator:zm_tulei"] = "光荣",
  ["designer:zm_tulei"] = "牛头马",
  ["zm_ruolei"] = "若雷",
  ["#zm_ruolei"] = "道敷の左手",
  ["illustrator:zm_ruolei"] = "光荣",
  ["designer:zm_ruolei"] = "牛头马",
  ["zm_chailei"] = "拆雷",
  ["#zm_chailei"] = "道敷の陰",
  ["illustrator:zm_chailei"] = "光荣",
  ["designer:zm_chailei"] = "牛头马",
  ["zm_heilei"] = "黑雷",
  ["#zm_heilei"] = "道敷の腹",
  ["illustrator:zm_heilei"] = "光荣",
  ["designer:zm_heilei"] = "牛头马",
  ["zm_huolei"] = "火雷",
  ["#zm_huolei"] = "道敷の胸",
  ["illustrator:zm_huolei"] = "光荣",
  ["designer:zm_huolei"] = "牛头马",
  ["baleishen"] = "八雷神",
  ["zm_dalei"] = "大雷",
  ["#zm_dalei"] = "道敷の頭",
  ["illustrator:zm_dalei"] = "光荣",
  ["designer:zm_dalei"] = "牛头马",
}

Fk:loadTranslationTable(translations)

return extension
