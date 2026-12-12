-- SPDX-License-Identifier: GPL-3.0-or-later

local skill = fk.CreateSkill { name = "zm_zhangdi" }
local lightningEffect = fk.CreateSkill { name = "#zm_zhangdi_lightning" }
local stateTag = "zm_zhangdi_lightnings"

Fk:loadTranslationTable {
  ["zm_zhangdi"] = "杖地百余雷鸣无数",
  [":zm_zhangdi"] = "你可将任意张牌当【闪电】对一名角色使用，每次判定后，你弃置、添加或获得共计两张底牌，然后若底牌伤害和等于此【闪电】造成过伤害值，你将之重新置于场上，若已等于则你摸底牌数张牌。",
  ["$zm_zhangdi_base"] = "鸣雷底牌",
  ["#zm_zhangdi-use"] = "杖地百余雷鸣无数：选择一张或多张牌，当【闪电】对一名角色使用",
  ["#zm_zhangdi-adjust"] = "杖地百余雷鸣无数：底牌伤害和为 %arg，此【闪电】累计造成 %arg2 点伤害",
  ["#zm_zhangdi-add"] = "添加一张手牌或装备牌为底牌",
  ["#zm_zhangdi-obtain"] = "获得一张底牌",
  ["#zm_zhangdi-discard"] = "弃置一张底牌",
  ["#zm_zhangdi-replace"] = "杖地百余雷鸣无数：选择一名角色，将此【闪电】重新置入其判定区",
}

local function states(room)
  return room:getTag(stateTag) or Util.DummyTable
end

local function getBottom(state)
  return table.filter(state.owner:getPile(state.pile), function(id)
    return state.cards[id] ~= nil
  end)
end

local function bottomDamage(room, state)
  local otherCount = math.max(0, #table.filter(room.alive_players, function(player)
    return not player:isRemoved()
  end) - 1)
  local total = 0
  for _, id in ipairs(getBottom(state)) do
    local value = state.cards[id]
    total = total + (value == "other_players" and otherCount or value)
  end
  return total
end

local function valueOf(id)
  local card = Fk:getCardById(id)
  if card.trueName == "lightning" or card:getMark("zm_wanleijiangshi_lightning") ~= 0 then
    return 3
  end
  if card.trueName == "savage_assault" or card.trueName == "archery_attack" then
    return "other_players"
  end
  return card.is_damage_card and 1 or 0
end

local function addBottom(room, state, ids)
  local values = {}
  for _, id in ipairs(ids) do values[id] = valueOf(id) end
  state.owner:addToPile(state.pile, ids, true, skill.name)
  local pile = state.owner:getPile(state.pile)
  for _, id in ipairs(ids) do
    if table.contains(pile, id) then state.cards[id] = values[id] end
  end
end

local function cleanup(room, id, state)
  states(room)[id] = nil
  local cards = getBottom(state)
  if #cards > 0 then room:moveCardTo(cards, Card.DiscardPile, nil, fk.ReasonPutIntoDiscardPile, skill.name) end
  if room:getCardArea(id) ~= Card.Void then room:moveCardTo(id, Card.Void, nil, fk.ReasonJustMove, skill.name) end
end

local function canPlace(target, card)
  return not target.dead and not target:isRemoved() and not target:isJudgeAreaSealed()
    and not target:hasDelayedTrick("lightning") and not target:isProhibitedTarget(card)
end

local function chooseCard(room, player, cards)
  if #cards <= 1 then return cards[1] end
  room:fillAG(player, cards)
  local id = room:askToAG(player, { id_list = cards, cancelable = false, skill_name = skill.name })
  room:closeAG(player)
  return id
end

local function adjustBottom(room, state)
  local owner = state.owner
  local operated = {}
  local function unused(id) return not operated[id] end
  for _ = 1, 2 do
    if owner.dead then break end
    local bottom = table.filter(getBottom(state), unused)
    local addable = table.filter(owner:getCardIds("he"), unused)
    local choices = {}
    if #bottom > 0 then
      table.insert(choices, "#zm_zhangdi-discard")
      table.insert(choices, "#zm_zhangdi-obtain")
    end
    if #addable > 0 then table.insert(choices, "#zm_zhangdi-add") end
    if #choices == 0 then break end
    local choice = room:askToChoice(owner, {
      choices = choices,
      skill_name = skill.name,
      prompt = "#zm_zhangdi-adjust:::" .. bottomDamage(room, state) .. ":" .. state.damage,
    })
    local id = chooseCard(room, owner, choice == "#zm_zhangdi-add" and addable or bottom)
    if not id then break end
    operated[id] = true
    if choice == "#zm_zhangdi-add" then
      addBottom(room, state, { id })
    elseif choice == "#zm_zhangdi-discard" then
      room:moveCardTo(id, Card.DiscardPile, nil, fk.ReasonPutIntoDiscardPile, skill.name)
    else
      room:obtainCard(owner, id, true, fk.ReasonPrey, owner, skill.name)
    end
  end
end

skill:addEffect("active", {
  max_card_num = function(self, player) return #player:getCardIds("he") end,
  min_card_num = 1,
  target_num = 1,
  prompt = "#zm_zhangdi-use",
  can_use = function(self, player)
    return Fk.all_card_types["lightning"] ~= nil and not player:isNude()
      and not player:prohibitUse(Fk:cloneCard("lightning"))
  end,
  card_filter = function(self, player, to_select, selected)
    return table.contains(player:getCardIds("he"), to_select)
  end,
  target_filter = function(self, player, to_select, selected, selected_cards)
    if #selected > 0 or #selected_cards == 0 then return false end
    local lightning = Fk:cloneCard("lightning")
    lightning:addSubcards(selected_cards)
    return not player:isProhibited(to_select, lightning) and canPlace(to_select, lightning)
  end,
  on_use = function(self, room, effect)
    local owner, target = effect.from, effect.tos[1]
    local ids = table.filter(effect.cards, function(id) return table.contains(owner:getCardIds("he"), id) end)
    if #ids == 0 then return end
    local lightning = Fk:cloneCard("lightning")
    lightning:addSubcards(ids)
    if not target or not canPlace(target, lightning) or owner:isProhibited(target, lightning)
      or owner:prohibitUse(lightning) then return end

    local anchor = room:printCard("lightning", lightning.suit, lightning.number)
    local all = room:getTag(stateTag) or {}
    local state = { owner = owner, damage = 0, cards = {}, pile = "$zm_zhangdi_base" }
    all[anchor.id] = state
    room:setTag(stateTag, all)
    addBottom(room, state, ids)
    if not owner.dead and not target.dead and #getBottom(state) > 0 then
      room:useCard { from = owner, tos = { target }, card = anchor }
    end
    if all[anchor.id] and room:getCardArea(anchor.id) ~= Card.PlayerJudge then cleanup(room, anchor.id, state) end
  end,
})

lightningEffect:addEffect("cardskill", {
  on_effect = function(self, room, effect)
    local id = effect.card:getEffectiveId()
    local state = states(room)[id]
    if not state then return end
    local target = effect.to
    local judge = { who = target, reason = "lightning", pattern = ".|2~9|spade" }
    room:judge(judge)
    if judge:matchPattern() and not target.dead then
      room:damage {
        to = target,
        damage = 3,
        card = effect.card,
        damageType = fk.ThunderDamage,
        skillName = skill.name,
      }
    end

    if states(room)[id] ~= state then return end
    if state.owner.dead or room:getCardArea(id) ~= Card.Processing then
      cleanup(room, id, state)
      return
    end

    local alreadyEqual = bottomDamage(room, state) == state.damage
    adjustBottom(room, state)
    if states(room)[id] ~= state then return end

    local destination = target
    if not state.owner.dead and bottomDamage(room, state) == state.damage then
      if alreadyEqual then
        local count = #getBottom(state)
        if count > 0 then state.owner:drawCards(count, skill.name) end
      else
        local candidates = table.filter(room.alive_players, function(player)
          return canPlace(player, effect.card)
        end)
        if #candidates > 0 then
          local chosen = room:askToChoosePlayers(state.owner, {
            targets = candidates, min_num = 1, max_num = 1, cancelable = false,
            skill_name = skill.name, prompt = "#zm_zhangdi-replace",
          })
          destination = chosen[1] or target
        end
      end
    end

    if states(room)[id] ~= state then return end
    if state.owner.dead or room:getCardArea(id) ~= Card.Processing then
      cleanup(room, id, state)
      return
    end
    if canPlace(destination, effect.card) then
      room:moveCardTo(id, Card.PlayerJudge, destination, fk.ReasonPut, skill.name)
    else
      cleanup(room, id, state)
    end
  end,
})

skill:addEffect(fk.BeforeCardEffect, {
  can_refresh = function(self, event, target, player, data)
    return target == player and data.card.trueName == "lightning"
      and states(player.room)[data.card:getEffectiveId()] ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    data.skill = Fk.skills[lightningEffect.name]
  end,
})

skill:addEffect(fk.Damaged, {
  can_refresh = function(self, event, target, player, data)
    return target == player and not data.chain and data.skillName == skill.name
      and data.card and states(player.room)[data.card:getEffectiveId()] ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    local state = states(player.room)[data.card:getEffectiveId()]
    state.damage = state.damage + data.damage
  end,
})

skill:addEffect(fk.AfterCardsMove, {
  can_refresh = function(self, event, target, player, data)
    return player == player.room.current and next(states(player.room)) ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    local room = player.room
    local all = states(room)
    for _, state in pairs(all) do
      local pile = state.owner:getPile(state.pile)
      for id in pairs(state.cards) do
        if not table.contains(pile, id) then state.cards[id] = nil end
      end
    end
    for _, move in ipairs(data) do
      if move.toArea ~= Card.PlayerJudge and move.toArea ~= Card.Processing then
        for _, info in ipairs(move.moveInfo) do
          local state = all[info.cardId]
          if state and (info.fromArea == Card.PlayerJudge or info.fromArea == Card.Processing) then
            cleanup(room, info.cardId, state)
          end
        end
      end
    end
  end,
})

return { skill, lightningEffect }
