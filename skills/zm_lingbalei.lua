-- SPDX-License-Identifier: GPL-3.0-or-later

local skill = fk.CreateSkill {
  name = "zm_lingbalei",
  tags = { Skill.Compulsory },
}

Fk:loadTranslationTable {
  ["zm_lingbalei"] = "领八雷于众生颅顶",
  ["@zm_lingbalei_roles"] = "闪电身份",
  [":zm_lingbalei"] = "锁定技，所有角色的未亮出身份牌均视作【闪电】扣置于判定区，且其身份视作其场上身份牌，因此而场上无主公时，你调整手牌数至场上【闪电】数并视为之。",
}

local identityMark = "zm_lingbalei_identity"
local privateMark = "@zm_lingbalei_roles"

skill:addEffect("visibility", {
  global = true,
  card_visible = function(self, viewer, card)
    if card:getMark(identityMark) ~= 0 and Fk:currentRoom():getCardArea(card.id) == Card.PlayerJudge then
      return false
    end
  end,
  move_visible = function(self, viewer, info, move)
    if move.toArea == Card.PlayerJudge and Fk:getCardById(info.cardId):getMark(identityMark) ~= 0 then
      return false
    end
  end,
})

local function syncIdentityViews(room, state)
  for _, p in ipairs(room.players) do
    local roles = {}
    for _, id in ipairs(p:getCardIds(Player.Judge)) do
      if state.roles[id] then table.insert(roles, state.roles[id]) end
    end
    local key = table.concat(roles, ",")
    if key ~= (state.views[p.id] or "") then
      state.views[p.id] = key
      local value = #roles > 0 and roles or 0
      if room.setPlayerPrivateMark then
        room:setPlayerPrivateMark(p, privateMark, value)
      elseif p.serverplayer and p.serverplayer:getState() ~= fk.Player_Robot then
        p.serverplayer:doNotify("SetPlayerMark", cbor.encode({ p.id, privateMark, value }))
      end
    end
  end
end

local function updateRoles(player, state, incoming)
  local room = player.room
  local roles = {}
  local hasLord = false
  for _, p in ipairs(room.alive_players) do
    local activeCard
    local cards = p:getCardIds(Player.Judge)
    for i = #cards, 1, -1 do
      if state.roles[cards[i]] then
        activeCard = cards[i]
        break
      end
    end

    -- 闪电在处理区结算期间保留原持有者的身份，结算完毕后再转移或移除。
    local previous = state.active[p.id]
    if not (incoming and incoming[p.id]) and previous and room:getCardArea(previous) == Card.Processing then
      activeCard = previous
    end
    state.active[p.id] = activeCard

    local role = activeCard and state.roles[activeCard] or state.originalRoles[p.id]
    roles[p.id] = role
    hasLord = hasLord or role == "lord"
  end

  local actingLord = state.requiresLord and not hasLord
  local takesOver = actingLord and not state.actingLord
  state.actingLord = actingLord
  if actingLord then
    roles[player.id] = "lord"
  end
  for _, p in ipairs(room.alive_players) do
    local shown = (p == player and actingLord)
      or (not state.active[p.id] and state.revealed[p.id] ~= nil)
    if p.role_shown and not shown then
      room:setPlayerProperty(p, "role_shown", false)
    end
    if p.role ~= roles[p.id] then
      room:setPlayerProperty(p, "role", roles[p.id])
    end
    if shown and not p.role_shown then
      room:setPlayerProperty(p, "role_shown", true)
    end
  end

  if takesOver then
    local lightningCount = 0
    for _, p in ipairs(room.alive_players) do
      for _, id in ipairs(p:getCardIds("ej")) do
        local card = p:getVirtualEquip(id) or Fk:getCardById(id)
        if card.trueName == "lightning" or state.roles[id] or card:getMark("zm_wanleijiangshi_lightning") ~= 0 then
          lightningCount = lightningCount + 1
        end
      end
    end
    local difference = lightningCount - player:getHandcardNum()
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
  end
end

skill:addEffect(fk.GameStart, {
  can_refresh = function(self, event, target, player, data)
    return player:hasSkill(skill.name) and player.room:isGameMode("role_mode")
      and Fk.all_card_types["lightning"] ~= nil and player.room:getTag(skill.name) == nil
  end,
  on_refresh = function(self, event, target, player, data)
    local room = player.room
    local state = { owner = player.id, roles = {}, originalRoles = {}, revealed = {}, active = {}, views = {} }
    local moves = {}
    for _, p in ipairs(room.alive_players) do
      state.originalRoles[p.id] = p.role
      if p.role == "lord" then state.requiresLord = true end
      if p.role_shown then
        state.revealed[p.id] = true
      else
        local card = room:printCard("lightning", Card.NoSuit, 0)
        state.roles[card.id] = p.role
        room:setCardMark(card, identityMark, 1)
        table.insert(moves, {
          ids = { card.id },
          to = p,
          toArea = Card.PlayerJudge,
          moveReason = fk.ReasonPut,
          moveVisible = false,
          skillName = skill.name,
        })
      end
    end
    room:setTag(skill.name, state)
    if #moves > 0 then
      room:moveCards(table.unpack(moves))
    end
    syncIdentityViews(room, state)
    updateRoles(player, state)
  end,
})

local function movementOwner(player)
  local room = player.room
  local state = room:getTag(skill.name)
  if not state then return end
  local owner = room:getPlayerById(state.owner)
  return owner and not owner.dead and owner or nil, state
end

skill:addEffect(fk.CardsMoveApplied or fk.AfterCardsMove, {
  can_refresh = function(self, event, target, player, data)
    if player ~= player.room.current then return false end
    local state = player.room:getTag(skill.name)
    return state ~= nil and table.find(data, function(move)
      return table.find(move.moveInfo, function(info)
        return state.roles[info.cardId] ~= nil
      end) ~= nil
    end) ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    local room = player.room
    local owner, state = movementOwner(player)
    local incoming = {}
    for _, move in ipairs(data) do
      if move.toArea == Card.PlayerJudge and move.to then
        for _, info in ipairs(move.moveInfo) do
          if state.roles[info.cardId] and room:getCardOwner(info.cardId) == move.to
            and room:getCardArea(info.cardId) == Card.PlayerJudge then
            incoming[move.to.id] = true
          end
        end
      end
    end
    syncIdentityViews(room, state)
    if owner then updateRoles(owner, state, incoming) end
  end,
})

skill:addEffect(fk.BeforeGameOverJudge, {
  can_refresh = function(self, event, target, player, data)
    local state = player.room:getTag(skill.name)
    return state and state.owner == player.id and not player.dead and target.role == "lord"
  end,
  on_refresh = function(self, event, target, player, data)
    updateRoles(player, player.room:getTag(skill.name))
  end,
})

return skill
