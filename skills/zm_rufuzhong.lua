-- SPDX-License-Identifier: GPL-3.0-or-later

local skill = fk.CreateSkill { name = "zm_rufuzhong", tags = { Skill.Compulsory } }
local dialog = "packages/baleishen/qml/"

Fk:loadTranslationTable {
  ["zm_rufuzhong"] = "入腹中见乌黑雷云",
  [":zm_rufuzhong"] = "锁定技，你须用手牌尽可能盖住武将牌与体力牌，其他角色判定时改为翻面其一，若其下存在勾玉，你摸一张牌；你有扣置的牌时，所有角色仅能判定【闪电】以响应牌。",
  ["#zm_rufuzhong-response"] = "入腹中见乌黑雷云：是否判定【闪电】响应此牌？",
}

local function getState(player)
  local room = player.room
  local key = skill.name .. player.id
  local state = room:getTag(key)
  if not state then
    state = { positions = {}, revealed = {} }
    room:setTag(key, state)
  end
  return state
end

local function pointsFor(hp)
  local points = { 52 }
  for i = 1, hp do
    points[i + 1] = 110 + 23 * (i - 1)
  end
  return points
end

local function covers(point, row)
  return row[1] <= point and point <= row[1] + 92 and row[2] <= 64 and 64 <= row[2] + 118
end

local function coverage(points, positions)
  local count = 0
  for _, point in ipairs(points) do
    for _, row in pairs(positions) do
      if covers(point, row) then
        count = count + 1
        break
      end
    end
  end
  return count
end

local function arrangeDefaults(points, hand, width, positions)
  local left = table.filter(points, function(point)
    return coverage({ point }, positions) == 0
  end)
  local topLayer = 0
  for _, row in pairs(positions) do topLayer = math.max(topLayer, row[3]) end

  for index, id in ipairs(hand) do
    if not positions[id] then
      local best = math.min(12 + ((index - 1) % 5) * 22, width - 92)
      local bestCount = 0
      for _, point in ipairs(left) do
        local x = math.max(0, math.min(point - 5, width - 92))
        local count = 0
        for _, candidate in ipairs(left) do
          if x <= candidate and candidate <= x + 92 then count = count + 1 end
        end
        if count > bestCount then best, bestCount = x, count end
      end
      topLayer = topLayer + 1
      local row = { best, 4 + ((index - 1) % 5) * 3, topLayer }
      positions[id] = row
      left = table.filter(left, function(point) return not covers(point, row) end)
    end
  end
  return positions
end

local function arrange(player, prompt)
  local room = player.room
  local state = getState(player)
  local hand = player:getCardIds("h")
  local hp = math.max(player.hp, 0)
  local points = pointsFor(hp)
  local width = math.max(245, points[#points] + 25)

  for id in pairs(state.revealed) do
    if not table.contains(hand, id) then state.revealed[id] = nil end
  end
  for id, row in pairs(state.positions) do
    if not table.contains(hand, id) then
      state.positions[id] = nil
    else
      row[1] = math.min(row[1], width - 92)
    end
  end

  local coveredHand = table.filter(hand, function(id) return not state.revealed[id] end)
  local missing = table.find(coveredHand, function(id) return not state.positions[id] end)
  if not missing then return end

  local fallback = arrangeDefaults(points, coveredHand, width, table.simpleClone(state.positions))
  if not prompt or not player.serverplayer or player.serverplayer:getState() ~= fk.Player_Online then
    state.positions = fallback
    return
  end

  local cards, positions = {}, {}
  for index, id in ipairs(hand) do
    local card = Fk:getCardById(id)
    cards[index] = {
      name = card.name,
      suit = card:getSuitString(),
      number = card:getNumberStr(),
      label = Fk:translate(card.name),
      revealed = state.revealed[id] == true,
    }
    positions[index] = fallback[id] or false
  end

  local reply = room:askToCustomDialog(player, {
    skill_name = skill.name,
    component = {
      url = dialog .. "ThunderCover.qml",
      model = {
        url = dialog .. "ThunderCoverModel.qml",
        prop = { hp = hp, boardWidth = width, cards = cards, positions = positions },
      },
    },
  })
  if type(reply) == "string" and reply ~= "" then
    local ok, decoded = pcall(json.decode, reply)
    reply = ok and decoded or nil
  end
  if type(reply) == "table" and #reply == #hand then
    for index, row in ipairs(reply) do
      local id = hand[index]
      if not state.revealed[id] and type(row) == "table" and type(row[1]) == "number" and row[1] % 1 == 0
        and row[1] >= 0 and row[1] <= width - 92 and type(row[2]) == "number"
        and row[2] % 1 == 0 and row[2] >= 0 and row[2] <= 26
        and type(row[3]) == "number" and row[3] % 1 == 0 and row[3] > 0 then
        fallback[id] = { row[1], row[2], row[3] }
      end
    end
  end
  state.positions = fallback
end

local function hasSkill(player)
  return not player.dead and player:hasSkill(skill.name)
end

local function ownRefresh(self, event, target, player)
  return target == player and hasSkill(player)
end

for _, eventName in ipairs({ fk.AfterDrawInitialCards, fk.HpChanged, fk.MaxHpChanged }) do
  skill:addEffect(eventName, {
    can_refresh = ownRefresh,
    on_refresh = function(self, event, target, player) arrange(player, eventName == fk.AfterDrawInitialCards) end,
  })
end

skill:addEffect(fk.AfterCardsMove, {
  can_refresh = function(self, event, target, player, data)
    return hasSkill(player) and table.find(data, function(move)
      return (move.to == player and move.toArea == Card.PlayerHand)
        or (move.from == player and table.find(move.moveInfo, function(info)
          return info.fromArea == Card.PlayerHand
        end) ~= nil)
    end) ~= nil
  end,
  on_refresh = function(self, event, target, player) arrange(player, true) end,
})

skill:addEffect(fk.StartJudge, {
  can_refresh = function(self, event, target, player, data)
    return target ~= player and hasSkill(player) and not data.zm_rufuzhong_judge_owner
      and not player:isKongcheng()
  end,
  on_refresh = function(self, event, target, player, data)
    arrange(player, false)
    local state = getState(player)
    local positions = state.positions
    local candidates = table.filter(player:getCardIds("h"), function(id) return not state.revealed[id] end)
    if #candidates == 0 then return end
    local id = table.random(candidates)
    local row = positions[id]
    positions[id] = nil
    state.revealed[id] = true
    local points = pointsFor(math.max(player.hp, 0))
    table.remove(points, 1)
    local coversHp = table.find(points, function(point) return covers(point, row) end) ~= nil
    data.card = Fk:getCardById(id, true)
    data.zm_rufuzhong_judge_owner = player.id
    data.zm_rufuzhong_covers_hp = coversHp
  end,
})

skill:addEffect(fk.FinishJudge, {
  can_refresh = function(self, event, target, player, data)
    return data.zm_rufuzhong_judge_owner == player.id and data.zm_rufuzhong_covers_hp and not player.dead
  end,
  on_refresh = function(self, event, target, player) player:drawCards(1, skill.name) end,
})

local function hasCoveredHand(player)
  if not hasSkill(player) then return false end
  local state = getState(player)
  return table.find(player:getCardIds("h"), function(id) return not state.revealed[id] end) ~= nil
end

local function lightningResponse(room, player)
  if player.dead or not room:askToSkillInvoke(player, {
    skill_name = skill.name,
    prompt = "#zm_rufuzhong-response",
  }) then return false end

  local judge = { who = player, reason = "lightning", pattern = ".|2~9|spade" }
  room:judge(judge)
  if not judge:matchPattern() then return false end
  if not player.dead then
    room:damage { to = player, damage = 3, damageType = fk.ThunderDamage, skillName = skill.name }
  end
  return true
end

local function canOffset(effect, player)
  return not player.dead and not effect:isDisresponsive(player) and not effect:isUnoffsetable(player)
end

skill:addEffect(fk.PreCardEffect, {
  can_refresh = function(self, event, target, player, data)
    return player == player.room.current and not data.isCancellOut and not data:isNullified()
      and table.find(player.room.alive_players, hasCoveredHand) ~= nil
      and ((data.to and data.card.trueName == "slash") or data.card.type == Card.TypeTrick)
  end,
  on_refresh = function(self, event, target, player, data)
    local room = player.room
    if data.card.trueName == "slash" and data.to then
      local responder = data.to
      local allowed = canOffset(data, responder)
      local times = allowed and data:getResponseTimes() or 0
      data.unoffsetable = true
      for i = 1, times do
        if not lightningResponse(room, responder) then return end
        if i == times then data.isCancellOut = true end
      end
    else
      local responders = table.filter(room:getAlivePlayers(), function(p) return canOffset(data, p) end)
      data.unoffsetable = true
      for _, responder in ipairs(responders) do
        if lightningResponse(room, responder) then
          data.isCancellOut = true
          return
        end
      end
    end
  end,
})

-- 决斗、南蛮等牌在生效过程中仍会单独询问出牌，替换这些询问的响应方式。
for _, askEvent in ipairs({ fk.AskForCardUse, fk.AskForCardResponse }) do
  skill:addEffect(askEvent, {
    late_refresh = true,
    can_refresh = function(self, event, target, player, data)
      return target == player and not player.dead and data.eventData and data.eventData.card and data.pattern
        and table.find(player.room.alive_players, hasCoveredHand) ~= nil
    end,
    on_refresh = function(self, event, target, player, data)
      -- 非表结果会让引擎跳过通常的响应请求并返回未响应。
      data.result = skill.name
      if not lightningResponse(player.room, player) or player.dead then return end

      local pattern = Exppattern:Parse(data.pattern)
      local name = data.skillName
      local card = name and Fk.all_card_types[name] and Fk:cloneCard(name)
      if not card or not pattern:match(card) then
        for candidate in pairs(Fk.all_card_types) do
          local check = Fk:cloneCard(candidate)
          if pattern:match(check) then
            card = check
            break
          end
        end
      end
      if not card or not pattern:match(card) then return end
      card.skillName = skill.name
      data.result = { from = player, card = card, tos = {}, responseToEvent = data.eventData }
    end,
  })
end

return skill
