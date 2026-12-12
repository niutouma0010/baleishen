-- SPDX-License-Identifier: GPL-3.0-or-later

local skill = fk.CreateSkill { name = "zm_changxiongfei" }
local rescueMark = "zm_changxiongfei_rescue"

Fk:loadTranslationTable {
  ["zm_changxiongfei"] = "敞胸扉观降雷如火",
  [":zm_changxiongfei"] = "你可交予一名角色一张牌然后令之对你生效，若因此使你与其手牌数或体力值相同，则令其选择一方以对方手牌判定一次【闪电】，然后你可再将另一项调整为相等。",
  ["#zm_changxiongfei"] = "敞胸扉观降雷如火：交给一名其他角色一张牌，令此牌对你生效",
  ["#zm_changxiongfei-rescue"] = "敞胸扉观降雷如火：交给一名其他角色一张【桃】或【酒】，令此牌对你生效",
  ["#zm_changxiongfei-judge"] = "敞胸扉观降雷如火：选择一名角色，用另一方的手牌进行一次【闪电】判定",
  ["#zm_changxiongfei-adjust"] = "敞胸扉观降雷如火：你可以将另一项调整至与 %dest 相同",
  ["#zm_changxiongfei-adjust-hand"] = "将你的手牌数调整至 %arg 张",
  ["#zm_changxiongfei-adjust-hp"] = "将你的体力值调整至 %arg 点",
}

local function canGiveTo(player, target)
  return target ~= player and not target.dead and not target:isRemoved()
end

local function hasRecipient(player)
  return table.find(Fk:currentRoom().alive_players, function(target)
    return canGiveTo(player, target)
  end) ~= nil
end

local function canRescueWith(player, card)
  return (card.trueName == "peach" or card.trueName == "analeptic")
    and not player:prohibitUse(card) and not player:isProhibited(player, card)
end

local function adjustOther(room, player, recipient, equalHand, equalHp)
  local hand = recipient:getHandcardNum()
  local hp = recipient.hp
  local handChoice = "#zm_changxiongfei-adjust-hand:::" .. hand
  local hpChoice = "#zm_changxiongfei-adjust-hp:::" .. hp
  local choices = {}
  if equalHp and player:getHandcardNum() ~= hand then table.insert(choices, handChoice) end
  if equalHand and player.hp ~= hp and hp <= player.maxHp then table.insert(choices, hpChoice) end
  if #choices == 0 then return end
  local choice = room:askToChoice(player, {
    choices = choices,
    skill_name = skill.name,
    cancelable = true,
    prompt = "#zm_changxiongfei-adjust::" .. recipient.id,
  })

  if choice == handChoice then
    local difference = hand - player:getHandcardNum()
    if difference > 0 then
      player:drawCards(difference, skill.name)
    elseif difference < 0 then
      room:askToDiscard(player, {
        min_num = -difference,
        max_num = -difference,
        include_equip = false,
        cancelable = false,
        skill_name = skill.name,
      })
    end
  elseif choice == hpChoice then
    local difference = hp - player.hp
    if difference > 0 then
      room:recover { who = player, num = difference, recoverBy = player, skillName = skill.name }
    elseif difference < 0 then
      room:loseHp(player, -difference, skill.name)
    end
  end
end

local function resolve(room, player, recipient, id, rescuing)
  if player.dead or not recipient or not canGiveTo(player, recipient) or not id then return end
  local area = room:getCardArea(id)
  if room:getCardOwner(id) ~= player or (area ~= Card.PlayerHand and area ~= Card.PlayerEquip) then return end
  local card = Fk:getCardById(id)
  if not card.skill or (rescuing and (area ~= Card.PlayerHand or not canRescueWith(player, card))) then return end

  local handWasEqual = player:getHandcardNum() == recipient:getHandcardNum()
  local hpWasEqual = player.hp == recipient.hp
  room:obtainCard(recipient, id, false, fk.ReasonGive, player, skill.name)

  if player.dead or recipient.dead or not table.contains(recipient:getCardIds("h"), id) then return end
  if card.type == Card.TypeEquip then
    room:moveCardIntoEquip(player, id, skill.name, true, recipient)
  else
    room:doCardEffect(CardEffectData:new {
      from = recipient,
      to = player,
      tos = { player },
      card = card,
      extra_data = { analepticRecover = rescuing },
    })
  end
  if player.dead or recipient.dead then return end

  local equalHand = not handWasEqual and player:getHandcardNum() == recipient:getHandcardNum()
  local equalHp = not hpWasEqual and player.hp == recipient.hp
  if not (equalHand or equalHp) or not Fk.all_card_types["lightning"] then return end

  local targets = {}
  if not recipient:isKongcheng() then table.insert(targets, player) end
  if not player:isKongcheng() then table.insert(targets, recipient) end
  if #targets == 0 then return end
  local chosen = room:askToChoosePlayers(recipient, {
    targets = targets,
    min_num = 1,
    max_num = 1,
    cancelable = false,
    skill_name = skill.name,
    prompt = "#zm_changxiongfei-judge",
  })[1]
  if not chosen then return end

  local source = chosen == player and recipient or player
  local hand = source:getCardIds("h")
  if #hand == 0 or chosen.dead or source.dead then return end
  local judge = {
    who = chosen,
    reason = "lightning",
    pattern = ".|2~9|spade",
    card = Fk:getCardById(table.random(hand), true),
  }
  room:judge(judge)
  if judge:matchPattern() and not chosen.dead then
    room:damage {
      to = chosen,
      damage = 3,
      card = Fk:cloneCard("lightning"),
      damageType = fk.ThunderDamage,
      skillName = skill.name,
    }
  end
  if not player.dead and not recipient.dead then
    adjustOther(room, player, recipient, equalHand, equalHp)
  end
end

skill:addEffect("active", {
  anim_type = "control",
  prompt = "#zm_changxiongfei",
  card_num = 1,
  target_num = 1,
  can_use = function(self, player)
    return not player:isNude() and hasRecipient(player)
  end,
  card_filter = function(self, player, to_select, selected)
    if #selected > 0 then return false end
    if player:getMark(rescueMark) == 0 then return true end
    return table.contains(player:getCardIds("h"), to_select) and canRescueWith(player, Fk:getCardById(to_select))
  end,
  target_filter = function(self, player, to_select, selected, selected_cards)
    return #selected == 0 and #selected_cards == 1 and canGiveTo(player, to_select)
  end,
  on_use = function(self, room, effect)
    resolve(room, effect.from, effect.tos[1], effect.cards[1], false)
  end,
})

skill:addEffect(fk.AskForPeaches, {
  priority = 1,
  can_trigger = function(self, event, target, player, data)
    return player == target and player == data.who and player.hp < 1 and player:hasSkill(skill.name)
      and hasRecipient(player)
      and table.find(player:getCardIds("h"), function(id)
        return canRescueWith(player, Fk:getCardById(id))
      end) ~= nil
  end,
  on_cost = function(self, event, target, player, data)
    local room = player.room
    room:setPlayerMark(player, rescueMark, 1)
    local ok, choice = room:askToUseActiveSkill(player, {
      skill_name = skill.name,
      prompt = "#zm_changxiongfei-rescue",
      cancelable = true,
      skip = true,
    })
    room:setPlayerMark(player, rescueMark, 0)
    if ok then
      event:setCostData(self, { cards = choice.cards, tos = choice.targets })
      return true
    end
  end,
  on_use = function(self, event, target, player, data)
    local cost = event:getCostData(self)
    resolve(player.room, player, cost.tos[1], cost.cards[1], true)
  end,
})

return skill
