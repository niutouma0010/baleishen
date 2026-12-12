-- SPDX-License-Identifier: GPL-3.0-or-later

local skill = fk.CreateSkill { name = "zm_honglongjunlei" }
local discardMark = "zm_honglongjunlei_no_limit-phase"
local slashMode = "zm_honglongjunlei_slash_check"

Fk:loadTranslationTable {
  ["zm_honglongjunlei"] = "轰隆钧雷惊恸土龙",
  [":zm_honglongjunlei"] = "你手牌的花色亦作为【闪电】的生效花色；你可见的【闪电】为你提供出【杀】次数；你可见【杀】时可忽视上两者和手牌上限；所有角色可质疑你且不多余时其摸一张牌；若多余时则你令其将一张牌当上述牌使用。",
  ["#zm_honglongjunlei-lightning"] = "轰隆钧雷惊恸土龙：是否尝试无视这次【闪电】？",
  ["#zm_honglongjunlei-discard"] = "轰隆钧雷惊恸土龙：是否尝试无视本弃牌阶段的手牌上限？",
  ["#zm_honglongjunlei-challenge"] = "轰隆钧雷惊恸土龙：是否质疑 %dest 的发动（%arg）？",
  ["#zm_honglongjunlei-force"] = "轰隆钧雷惊恸土龙：选择令 %dest 将一张牌当哪张牌使用",
  ["#zm_honglongjunlei-use"] = "轰隆钧雷惊恸土龙：将一张牌当【%arg】使用",
  ["zm_honglongjunlei-extra_slash"] = "额外出【杀】",
  ["zm_honglongjunlei-ignore_lightning"] = "无视【闪电】",
  ["zm_honglongjunlei-ignore_hand"] = "无视手牌上限",
}

local function countVisible(player, name)
  local room = player.room or Fk:currentRoom()
  local count = 0
  local function scan(ids, area, owner, pile)
    local known = player.card_tracker:getKnownCardsByArea(area, owner, pile)
    for _, id in ipairs(ids) do
      local card = owner and owner:getVirtualEquip(id) or Fk:getCardById(id)
      local original = Fk:getCardById(id, true)
      local markedLightning = original and original:getMark("zm_wanleijiangshi_lightning") ~= 0
      local matches = card and (card.trueName == name or (name == "lightning" and markedLightning))
      if matches and (player:cardVisible(id) or (known and table.contains(known.known_cards, id))) then
        count = count + 1
      end
    end
  end

  scan(room.draw_pile, Card.DrawPile)
  scan(room.discard_pile, Card.DiscardPile)
  scan(room.processing_area, Card.Processing)
  for _, p in ipairs(room.players) do
    scan(p:getCardIds("h"), Card.PlayerHand, p)
    scan(p:getCardIds("e"), Card.PlayerEquip, p)
    scan(p:getCardIds("j"), Card.PlayerJudge, p)
    for pile, cards in pairs(p.special_cards) do
      scan(cards, Card.PlayerSpecial, p, pile)
    end
  end
  return count
end

skill:addEffect(fk.StartJudge, {
  can_refresh = function(self, event, target, player, data)
    return data.reason == "lightning" and not player.dead and player:hasSkill(skill.name)
  end,
  on_refresh = function(self, event, target, player, data)
    local suits = {}
    for _, id in ipairs(player:getCardIds("h")) do
      local suit = Fk:getCardById(id):getSuitString()
      if suit == "heart" or suit == "club" or suit == "diamond" then suits[suit] = true end
    end
    for suit in pairs(suits) do data:addPattern(".|2~9|" .. suit, "good") end
  end,
})

local function contest(player, qualified, action, cardName)
  local room = player.room
  for _, challenger in ipairs(room:getAlivePlayers()) do
    if player.dead then return false end
    if challenger ~= player and not challenger.dead and room:askToSkillInvoke(challenger, {
      skill_name = skill.name,
      prompt = "#zm_honglongjunlei-challenge::" .. player.id .. ":" .. action,
    }) then
      if not qualified then
        challenger:drawCards(1, skill.name)
        return false
      end

      local name = cardName
      if not name then
        local choices = { "slash" }
        if Fk.all_card_types["lightning"] then table.insert(choices, "lightning") end
        name = room:askToChoice(player, {
          choices = choices,
          skill_name = skill.name,
          prompt = "#zm_honglongjunlei-force::" .. challenger.id,
        })
      end
      local cards = challenger:getCardIds("he")
      if #cards > 0 then
        room:askToUseVirtualCard(challenger, {
          name = name,
          card_filter = { n = 1, cards = cards },
          cancelable = false,
          skill_name = skill.name,
          prompt = "#zm_honglongjunlei-use:::" .. name,
        })
      end
    end
  end
  return not player.dead
end

local function hasVisibleSlash(player)
  return countVisible(player, "slash") > 0
end

local function isPhaseSlash(player, scope, card)
  return player.phase == Player.Play and scope == Player.HistoryPhase and card and card.trueName == "slash"
    and player:hasSkill(skill.name)
end

local function slashCheckMode(player)
  local room = player.room or Fk:currentRoom()
  return room.getTag and room:getTag(slashMode)
end

skill:addEffect("targetmod", {
  bypass_times = function(self, player, cardSkill, scope, card)
    if isPhaseSlash(player, scope, card) then
      -- 派发用牌请求时放行，实际发动在 PreCardUse 中接受质疑。
      return not slashCheckMode(player)
    end
  end,
  residue_func = function(self, player, cardSkill, scope, card)
    if isPhaseSlash(player, scope, card) and slashCheckMode(player) ~= "base" then
      return countVisible(player, "lightning")
    end
  end,
})

local function withinSlashLimit(player, data, mode)
  local room = player.room
  local card = data.card
  room:setTag(slashMode, mode)
  local allowed = card.skill:withinTimesLimit(player, Player.HistoryPhase, card, "slash", data.tos[1])
  room:setTag(slashMode, nil)
  return allowed
end

skill:addEffect(fk.PreCardUse, {
  can_trigger = function(self, event, target, player, data)
    return target == player and isPhaseSlash(player, Player.HistoryPhase, data.card)
      and not data.extraUse and not (data.extra_data and data.extra_data.bypass_times)
      and not withinSlashLimit(player, data, "base")
  end,
  on_trigger = function(self, event, target, player, data)
    local qualified = hasVisibleSlash(player) or withinSlashLimit(player, data, "qualified")
    return not contest(player, qualified, "zm_honglongjunlei-extra_slash", "slash")
  end,
})

local function lightningHits(data)
  if next(data.results) then return data:matchPattern() end
  for pattern, outcomes in pairs(data.pattern) do
    local hits = outcomes == "good" or (type(outcomes) == "table" and table.contains(outcomes, "good"))
    if pattern ~= "else" and hits and data.card:matchPattern(pattern) then
      return true
    end
  end
  return false
end

skill:addEffect(fk.FinishRetrial, {
  late_refresh = true,
  can_refresh = function(self, event, target, player, data)
    return target == player and not player.dead and player:hasSkill(skill.name)
      and data.reason == "lightning" and lightningHits(data)
  end,
  on_refresh = function(self, event, target, player, data)
    if player.room:askToSkillInvoke(player, {
      skill_name = skill.name,
      prompt = "#zm_honglongjunlei-lightning",
    }) and contest(player, hasVisibleSlash(player), "zm_honglongjunlei-ignore_lightning", "lightning") then
      data.results = { "bad" }
    end
  end,
})

skill:addEffect(fk.EventPhaseStart, {
  can_trigger = function(self, event, target, player, data)
    return target == player and player.phase == Player.Discard and player:hasSkill(skill.name)
  end,
  on_cost = function(self, event, target, player, data)
    return player.room:askToSkillInvoke(player, {
      skill_name = skill.name,
      prompt = "#zm_honglongjunlei-discard",
    })
  end,
  on_use = function(self, event, target, player, data)
    if contest(player, hasVisibleSlash(player), "zm_honglongjunlei-ignore_hand") then
      player.room:setPlayerMark(player, discardMark, 1)
    end
  end,
})

skill:addEffect("maxcards", {
  exclude_from = function(self, player, card)
    return player.phase == Player.Discard and player:getMark(discardMark) ~= 0
  end,
})

return skill
