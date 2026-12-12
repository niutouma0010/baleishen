-- SPDX-License-Identifier: GPL-3.0-or-later

local skill = fk.CreateSkill { name = "zm_shitianke" }

Fk:loadTranslationTable {
  ["zm_shitianke"] = "蚀天壳泻骇然阴雷",
  [":zm_shitianke"] = "所有角色每轮摸牌数超过其【闪电】判定次数时减一，但摸牌时可以改为判定二次【闪电】并获得判定牌，此中第一次你先可见结果且可交换手牌与判定牌，然后其可终止判定。",
  ["#zm_shitianke-draw"] = "蚀天壳泻骇然阴雷：是否改为进行两次【闪电】判定，并获得判定牌？",
  ["#zm_shitianke-preview"] = "蚀天壳泻骇然阴雷：观看首次判定的牌",
  ["#zm_shitianke-swap"] = "蚀天壳泻骇然阴雷：你可以用一张手牌交换刚观看的判定牌",
  ["#zm_shitianke-stop"] = "蚀天壳泻骇然阴雷：是否在首次判定公开前终止此次判定流程？",
}

local function roundCounts(room)
  local round = room:getBanner("RoundCount") or 0
  local counts = room:getTag(skill.name)
  if not counts or counts.round ~= round then
    counts = { round = round, draws = {}, judgments = {} }
    room:setTag(skill.name, counts)
  end
  return counts
end

local function isDraw(move)
  return move.moveReason == fk.ReasonDraw and move.toArea == Card.PlayerHand and move.to ~= nil
end

skill:addEffect(fk.CardsMoveApplied or fk.AfterCardsMove, {
  global = true,
  can_refresh = function(self, event, target, player, data)
    return player == player.room.current and table.find(data, isDraw) ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    local draws = roundCounts(player.room).draws
    for _, move in ipairs(data) do
      if isDraw(move) then
        local id = move.to.id
        draws[id] = (draws[id] or 0) + #move.moveInfo
      end
    end
  end,
})

skill:addEffect(fk.FinishJudge, {
  global = true,
  can_refresh = function(self, event, target, player, data)
    return target == player and data.reason == "lightning"
  end,
  on_refresh = function(self, event, target, player, data)
    local judgments = roundCounts(player.room).judgments
    judgments[player.id] = (judgments[player.id] or 0) + 1
  end,
})

-- 先让角色选择是否以判定替代摸牌，再扣减实际还要摸的张数。
skill:addEffect(fk.BeforeDrawCard, {
  global = true,
  late_refresh = true,
  can_refresh = function(self, event, target, player, data)
    return target == player and not player.dead and data.num > 0
      and (player.room:getBanner("RoundCount") or 0) > 0
      and table.find(player.room.alive_players, function(p)
        return p:hasSkill(skill.name)
      end) ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    local counts = roundCounts(player.room)
    local drawn = counts.draws[player.id] or 0
    local judged = counts.judgments[player.id] or 0
    if drawn + data.num > judged then data.num = data.num - 1 end
  end,
})

local function previewAndSwap(room, player, judge)
  local card = judge.card
  if not card then
    local id = room:getNCards(1)[1]
    if not id then return end
    card = Fk:getCardById(id, true)
  end
  judge.card = card
  local id = card:getEffectiveId()
  room:viewCards(player, { cards = { id }, skill_name = skill.name, prompt = "#zm_shitianke-preview" })
  if player.dead or player:isKongcheng() then return end

  local replacement = room:askToCards(player, {
    min_num = 1,
    max_num = 1,
    include_equip = false,
    cancelable = true,
    skill_name = skill.name,
    prompt = "#zm_shitianke-swap",
  })[1]
  if not replacement or not table.contains(player:getCardIds("h"), replacement) then return end

  local area = room:getCardArea(id)
  local owner = room:getCardOwner(id)
  if area ~= Card.DrawPile and area ~= Card.PlayerHand then return end
  if owner ~= player then
    room:moveCards(
      {
        ids = { id },
        to = player,
        toArea = Card.PlayerHand,
        moveReason = fk.ReasonExchange,
        moveVisible = false,
        visiblePlayers = player,
        skillName = skill.name,
      },
      {
        ids = { replacement },
        to = owner,
        toArea = area,
        drawPilePosition = area == Card.DrawPile and 1 or nil,
        moveReason = fk.ReasonExchange,
        moveVisible = false,
        visiblePlayers = player,
        skillName = skill.name,
      }
    )
  end
  if room:getCardArea(replacement) == area and room:getCardOwner(replacement) == owner then
    judge.card = Fk:getCardById(replacement, true)
  end
end

skill:addEffect(fk.StartJudge, {
  late_refresh = true,
  can_refresh = function(self, event, target, player, data)
    return data.zm_shitianke and data.zm_shitianke.owner == player and not player.dead
  end,
  on_refresh = function(self, event, target, player, data)
    local room = player.room
    previewAndSwap(room, player, data)
    if not target.dead and room:askToSkillInvoke(target, { skill_name = skill.name, prompt = "#zm_shitianke-stop" }) then
      data.zm_shitianke.stopped = true
      room.logic:breakEvent()
    end
  end,
})

skill:addEffect(fk.BeforeDrawCard, {
  can_trigger = function(self, event, target, player, data)
    return target and not target.dead and data.num > 0 and player:hasSkill(skill.name)
      and Fk.all_card_types["lightning"] ~= nil
  end,
  on_cost = function(self, event, target, player, data)
    return player.room:askToSkillInvoke(target, {
      skill_name = skill.name,
      prompt = "#zm_shitianke-draw",
    })
  end,
  on_use = function(self, event, target, player, data)
    if data.num <= 0 or target.dead then return end
    data.num = 0
    local room = player.room
    local lightning = Fk:cloneCard("lightning")
    local first = { owner = player }
    for index = 1, 2 do
      if target.dead then break end
      local judge = {
        who = target,
        reason = "lightning",
        pattern = ".|2~9|spade",
        skipDrop = true,
        zm_shitianke = index == 1 and first or nil,
      }
      room:judge(judge)
      if first.stopped then break end
      local hit = judge:matchPattern()
      local id = judge.card and judge.card:getEffectiveId()
      if id and room:getCardArea(id) == Card.Processing then
        if target.dead then
          room:moveCardTo(id, Card.DiscardPile, nil, fk.ReasonJudge, skill.name)
        else
          room:obtainCard(target, id, true, fk.ReasonPrey, target, skill.name)
        end
      end
      if hit and not target.dead then
        room:damage {
          to = target,
          damage = 3,
          card = lightning,
          damageType = fk.ThunderDamage,
          skillName = skill.name,
        }
      end
    end
  end,
})

return skill
