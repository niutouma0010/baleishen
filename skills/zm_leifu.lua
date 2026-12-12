-- SPDX-License-Identifier: GPL-3.0-or-later

local skill = fk.CreateSkill { name = "zm_leifu", tags = { Skill.Compulsory } }
local latentMark = "@zm_leifu_latent"
local ownerMark = "zm_leifu_lightning_owner"

Fk:loadTranslationTable {
  ["zm_leifu"] = "雷伏一日绝迹百里",
  [":zm_leifu"] = "锁定技，每轮开始时你重新选择座次，若有角色则你视为一张【闪电】，其可令你执行回合以修改判定结果；你造成伤害后，令场上一张【闪电】执行一次判定；牌堆失去最后的【闪电】时，你死亡。",
  [latentMark] = "潜伏",
  ["#zm_leifu-seat"] = "雷伏一日绝迹百里：选择空位，或潜伏到一名角色的判定区",
  ["#zm_leifu-empty"] = "第 %arg 号座位（空位）",
  ["#zm_leifu-current"] = "第 %arg 号座位（伏雷原位）",
  ["#zm_leifu-occupied"] = "%dest 的座位（%arg 号）",
  ["#zm_leifu-turn"] = "雷伏一日绝迹百里：是否令 %dest 执行一个回合以修改此【闪电】的判定结果？",
  ["#zm_leifu-result"] = "雷伏一日绝迹百里：选择这次【闪电】的判定结果",
  ["#zm_leifu-hit"] = "令【闪电】命中",
  ["#zm_leifu-miss"] = "令【闪电】未命中",
  ["#zm_leifu-judge"] = "雷伏一日绝迹百里：选择一名场上有【闪电】的角色，令其中一张立即判定",
}

local function tag(player)
  return skill.name .. "_" .. player.id
end

local function anchorId(room, player)
  return room:getTag(tag(player))
end

local function getAnchor(room, player)
  local id = anchorId(room, player)
  if id then return id end
  local card = room:printCard("lightning", Card.NoSuit, 0)
  room:setCardMark(card, ownerMark, player.id)
  room:setTag(tag(player), card.id)
  return card.id
end

local function isLightning(id)
  local card = Fk:getCardById(id)
  local original = Fk:getCardById(id, true)
  return card and (card.trueName == "lightning"
    or (original and original:getMark("zm_wanleijiangshi_lightning") ~= 0))
end

local function ownerActive(player)
  return not player.dead and player:hasSkill(skill.name)
end

local function emerge(room, player)
  local id = anchorId(room, player)
  room:setPlayerMark(player, latentMark, 0)
  if id and room:getCardArea(id) ~= Card.Void then
    room:moveCardTo(id, Card.Void, nil, fk.ReasonJustMove, skill.name)
  end
end

skill:addEffect(fk.RoundStart, {
  can_trigger = function(self, event, target, player, data)
    return ownerActive(player)
  end,
  on_cost = Util.TrueFunc,
  on_use = function(self, event, target, player, data)
    local room = player.room
    local choices, occupants = {}, {}
    for _, p in ipairs(room.players) do
      local choice
      if p == player then
        choice = "#zm_leifu-current:::" .. p.seat
      elseif p.dead or p:isRemoved() then
        choice = "#zm_leifu-empty:::" .. p.seat
      elseif not p:isJudgeAreaSealed() and Fk.all_card_types["lightning"] then
        choice = "#zm_leifu-occupied::" .. p.id .. ":" .. p.seat
        occupants[choice] = p
      end
      if choice then table.insert(choices, choice) end
    end
    local choice = room:askToChoice(player, { choices = choices, skill_name = skill.name, prompt = "#zm_leifu-seat" })
    local occupant = occupants[choice]
    if not occupant then
      emerge(room, player)
      local seat = tonumber(choice:match("(%d+)$"))
      if seat then room:moveSeatTo(player, seat) end
      return
    end

    local id = getAnchor(room, player)
    if room:getCardArea(id) ~= Card.PlayerJudge or room:getCardOwner(id) ~= occupant then
      room:moveCardTo(id, Card.PlayerJudge, occupant, fk.ReasonPut, skill.name)
    end
    if room:getCardArea(id) == Card.PlayerJudge and room:getCardOwner(id) == occupant then
      room:setPlayerMark(player, latentMark, 1)
    else
      emerge(room, player)
    end
  end,
})

skill:addEffect("targetmod", {
  remove_func = function(self, player)
    return player:getMark(latentMark) ~= 0
  end,
})

skill:addEffect("prohibit", {
  global = true,
  is_prohibited = function(self, from, to, card)
    if not to or not card or card.trueName ~= "lightning" then return false end
    local original = Fk:getCardById(card:getEffectiveId(), true)
    return original and original:getMark(ownerMark) == to.id
  end,
})

-- 普通闪电传递会按禁止目标继续寻找下家，直接移牌则也须跳过伏雷。
skill:addEffect(fk.BeforeCardsMove, {
  late_refresh = true,
  can_refresh = function(self, event, target, player, data)
    local id = anchorId(player.room, player)
    return id and table.find(data, function(move)
      return move.to == player and move.toArea == Card.PlayerJudge
        and table.find(move.moveInfo, function(info) return info.cardId == id end) ~= nil
    end) ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    local id = anchorId(player.room, player)
    local redirects = {}
    for _, move in ipairs(data) do
      if move.to == player and move.toArea == Card.PlayerJudge then
        for i = #move.moveInfo, 1, -1 do
          local info = move.moveInfo[i]
          if info.cardId == id then
            local card = info.virtualEquip or Fk:getCardById(id)
            local nextPlayer = player:getNextAlive(true)
            while nextPlayer ~= player and nextPlayer:isProhibitedTarget(card) do
              nextPlayer = nextPlayer:getNextAlive(true)
            end
            local redirect = move:copy()
            redirect.moveInfo = { table.remove(move.moveInfo, i) }
            redirect.extra_data = move.extra_data
            if nextPlayer == player then
              redirect.to, redirect.toArea = nil, Card.DiscardPile
            else
              redirect.to = nextPlayer
            end
            table.insert(redirects, MoveCardsData:new(redirect))
          end
        end
      end
    end
    for _, move in ipairs(redirects) do table.insert(data, move) end
  end,
})

skill:addEffect(fk.PreTurnStart, {
  can_refresh = function(self, event, target, player, data)
    return target == player and player:getMark(latentMark) ~= 0
  end,
  on_refresh = function(self, event, target, player, data)
    data.turn_end = true
  end,
})

skill:addEffect(fk.FinishRetrial, {
  late_refresh = true,
  can_refresh = function(self, event, target, player, data)
    if not target or target == player or target.dead or not ownerActive(player)
      or player:getMark(latentMark) == 0 or data.reason ~= "lightning" then return false end
    local effect = player.room.logic:getCurrentEvent():findParent(GameEvent.CardEffect)
    return effect and effect.data.to == target
      and effect.data.card:getEffectiveId() == anchorId(player.room, player)
  end,
  on_refresh = function(self, event, target, player, data)
    local room = player.room
    if not room:askToSkillInvoke(target, { skill_name = skill.name, prompt = "#zm_leifu-turn::" .. player.id }) then
      return
    end

    room:setPlayerMark(player, latentMark, 0)
    player:gainAnExtraTurn(false, skill.name)
    if player.dead then return end

    local id = anchorId(room, player)
    if id and room:getCardArea(id) ~= Card.Void then room:setPlayerMark(player, latentMark, 1) end
    if not target.dead then
      local choice = room:askToChoice(player, {
        choices = { "#zm_leifu-hit", "#zm_leifu-miss" },
        skill_name = skill.name,
        prompt = "#zm_leifu-result",
      })
      data.results = { choice == "#zm_leifu-hit" and "good" or "bad" }
    end
  end,
})

local function fieldLightning(player)
  return table.filter(player:getCardIds("ej"), function(id)
    local virtual = player:getVirtualEquip(id)
    return (virtual and virtual.trueName == "lightning") or isLightning(id)
  end)
end

skill:addEffect(fk.Damage, {
  can_trigger = function(self, event, target, player, data)
    return target == player and ownerActive(player) and table.find(player.room.alive_players, function(p)
      return #fieldLightning(p) > 0
    end) ~= nil
  end,
  on_cost = Util.TrueFunc,
  on_use = function(self, event, target, player, data)
    local room = player.room
    local candidates = table.filter(room.alive_players, function(p) return #fieldLightning(p) > 0 end)
    if #candidates == 0 then return end
    local host = room:askToChoosePlayers(player, {
      targets = candidates, min_num = 1, max_num = 1, cancelable = false,
      skill_name = skill.name, prompt = "#zm_leifu-judge",
    })[1]
    if not host or host.dead then return end

    local cards = fieldLightning(host)
    local id = cards[1]
    if #cards > 1 then
      room:fillAG(player, cards)
      id = room:askToAG(player, { id_list = cards, cancelable = false, skill_name = skill.name })
      room:closeAG(player)
    end
    if not id or not table.contains(fieldLightning(host), id) then return end

    local card = host:getVirtualEquip(id) or Fk:getCardById(id)
    if card.sub_type ~= Card.SubtypeDelayedTrick or card.trueName ~= "lightning" then
      local lightning = Fk:cloneCard("lightning")
      lightning:addSubcard(id)
      card = lightning
    end
    room:moveCardTo(id, Card.Processing, nil, fk.ReasonPut, skill.name)
    if room:getCardArea(id) ~= Card.Processing then return end
    if host.dead then
      room:moveCardTo(id, Card.DiscardPile, nil, fk.ReasonPutIntoDiscardPile, skill.name)
      return
    end
    if card:isVirtual() then room:sendCardVirtName({ id }, card.name) end

    local effect = CardEffectData:new { card = card, to = host, tos = { host } }
    room:doCardEffect(effect)
    if effect.isCancellOut then card.skill:onNullified(room, effect) end
  end,
})

skill:addEffect(fk.CardsMoveApplied or fk.AfterCardsMove, {
  can_refresh = function(self, event, target, player, data)
    if not ownerActive(player) then return false end
    local room = player.room
    local lostLightning = table.find(data, function(move)
      return move.toArea ~= Card.DrawPile and table.find(move.moveInfo, function(info)
        return info.fromArea == Card.DrawPile and isLightning(info.cardId)
      end) ~= nil
    end)
    return lostLightning ~= nil and table.find(room.draw_pile, isLightning) == nil
  end,
  on_refresh = function(self, event, target, player, data)
    player.room:killPlayer { who = player }
  end,
})

skill:addEffect(fk.Deathed, {
  can_refresh = function(self, event, target, player, data)
    return target == player and anchorId(player.room, player) ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    emerge(player.room, player)
  end,
})

skill:addLoseEffect(function(self, player)
  emerge(player.room, player)
end)

return skill
