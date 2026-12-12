-- SPDX-License-Identifier: GPL-3.0-or-later

local skill = fk.CreateSkill { name = "zm_yuzang", tags = { Skill.Compulsory } }
local generals = {
  "zm_dalei", "zm_huolei", "zm_heilei", "zm_chailei",
  "zm_ruolei", "zm_tulei", "zm_minglei", "zm_fulei",
}

Fk:loadTranslationTable {
  ["zm_yuzang"] = "雨葬荒田十方鬼哭",
  [":zm_yuzang"] = "法则技，游戏开始时，你将未登场八雷神作为【闪电】洗入牌堆，当之移动途径死亡角色时，你将之作为角色获得该座次和额定回合。",
}

local function stateOf(room)
  return room:getTag(skill.name)
end

local function eligibleSeat(player)
  return player.dead and player.rest == 0
end

local function selectController(room, state)
  local selected, selectedCount, selectedDeath
  for _, entry in ipairs(state.controllers) do
    local player = entry.player
    local count = 0
    for _, p in ipairs(room.alive_players) do
      if player:isControlling(p) then count = count + 1 end
    end
    local death = count == 0 and (entry.deathOrder or math.huge) or math.huge
    if not selected or count < selectedCount
      or (count == selectedCount and (death < selectedDeath
        or (death == selectedDeath and player.seat < selected.seat))) then
      selected, selectedCount, selectedDeath = player, count, death
    end
  end
  return selected
end

local function openSeat(room, state, seat, general)
  local controller = selectController(room, state)
  if not controller then return end
  local oldController = state.seatControllers[seat.id]
  if oldController and oldController ~= controller then oldController:uncontrol(seat) end
  if not controller:isControlling(seat) then
    controller:control(seat)
    state.seatControllers[seat.id] = controller
  elseif oldController ~= controller then
    state.seatControllers[seat.id] = nil
  end

  if seat.deputyGeneral ~= "" then room:removeDeputy(seat, { change_max_hp = false, recover = false, send_log = false }) end
  room:setPlayerMark(seat, "__hidden_general", 0)
  room:setPlayerMark(seat, "__hidden_deputy", 0)
  room:changeHero(seat, general, true, false, true, true, false)
  room:changeKingdom(seat, Fk.generals[general].kingdom, true)
  if not seat.faceup then room:setPlayerProperty(seat, "faceup", true) end
  if seat.chained then room:setPlayerProperty(seat, "chained", false) end
  -- 复用原角色对象，座次和本轮额定回合表中的位置一并保留。
  room:revivePlayer(seat, true, skill.name)
end

skill:addEffect(fk.GameStart, {
  global = true,
  can_refresh = function(self, event, target, player)
    return player == player.room.current and not stateOf(player.room)
      and Fk.all_card_types["lightning"] ~= nil
  end,
  on_refresh = function(self, event, target, player)
    local room = player.room
    local state = { cards = {}, origins = {}, controllers = {}, seatControllers = {}, deaths = 0 }
    local present = {}
    for _, p in ipairs(room.players) do
      local main = p:getMark("__hidden_general")
      local deputy = p:getMark("__hidden_deputy")
      main = type(main) == "string" and main or p.general
      deputy = type(deputy) == "string" and deputy or p.deputyGeneral
      present[main] = true
      present[deputy] = true
      if table.contains(generals, main) or table.contains(generals, deputy) then
        table.insert(state.controllers, { player = p })
      end
    end
    if #state.controllers == 0 then return end

    local moves = {}
    for _, name in ipairs(generals) do
      if not present[name] then
        local card = room:printCard("lightning", Card.NoSuit, 0)
        state.cards[card.id] = name
        table.insert(moves, {
          ids = { card.id },
          toArea = Card.DrawPile,
          drawPilePosition = math.random(#room.draw_pile + #moves + 1),
          moveReason = fk.ReasonPut,
          moveVisible = false,
          skillName = skill.name,
        })
      end
    end
    room:setTag(skill.name, state)
    if #moves > 0 then room:moveCards(table.unpack(moves)) end
  end,
})

skill:addEffect(fk.BeforeGameOverJudge, {
  global = true,
  can_refresh = function(self, event, target, player)
    return player == player.room.current and stateOf(player.room) ~= nil
  end,
  on_refresh = function(self, event, target, player)
    local state = stateOf(player.room)
    state.deaths = state.deaths + 1
    for _, entry in ipairs(state.controllers) do
      if not entry.deathOrder and (target == entry.player or entry.player:isControlling(target)) then
        entry.deathOrder = state.deaths
      end
    end
  end,
})

local function findSeat(from, to, reserved)
  local seat = from.next
  while seat ~= to and seat ~= from do
    if eligibleSeat(seat) and not reserved[seat.id] then return seat end
    seat = seat.next
  end
  if seat == to and seat ~= from and eligibleSeat(seat) and not reserved[seat.id] then return seat end
end

skill:addEffect(fk.BeforeCardsMove, {
  global = true,
  late_refresh = true,
  can_refresh = function(self, event, target, player)
    local state = stateOf(player.room)
    return player == player.room.current and state and next(state.cards) ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    local state = stateOf(player.room)
    local diverted, reserved = {}, {}
    for _, move in ipairs(data) do
      for index = #move.moveInfo, 1, -1 do
        local info = move.moveInfo[index]
        if state.cards[info.cardId] then
          local origin = info.fromArea == Card.Processing and state.origins[info.cardId]
          local from = origin and origin.player or move.from
          local into = move.to
          -- 闪电绕一圈后回到原处，仍可能经过中间的死亡座位。
          local fullLap = origin and origin.area == Card.PlayerJudge
            and (move.toArea == Card.PlayerJudge or (move.toArea == Card.DiscardPile and move.moveReason == fk.ReasonPut))
          if from and ((into and into ~= from) or fullLap) then
            local seat = findSeat(from, into or from, reserved)
            if seat then
              reserved[seat.id] = true
              info.zm_yuzang_seat = seat.id
              local placement = move:copy()
              placement.moveInfo = { table.remove(move.moveInfo, index) }
              placement.to, placement.toArea = nil, Card.Void
              placement.specialName, placement.drawPilePosition = nil, nil
              table.insert(diverted, MoveCardsData:new(placement))
            end
          end
        end
      end
    end
    for _, move in ipairs(diverted) do table.insert(data, move) end
  end,
})

skill:addEffect(fk.CardsMoveApplied or fk.AfterCardsMove, {
  global = true,
  can_refresh = function(self, event, target, player)
    local state = stateOf(player.room)
    return player == player.room.current and state and next(state.cards) ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    local room = player.room
    local state = stateOf(room)
    for _, move in ipairs(data) do
      for _, info in ipairs(move.moveInfo) do
        local id = info.cardId
        local general = state.cards[id]
        if general then
          local seat = info.zm_yuzang_seat and room:getPlayerById(info.zm_yuzang_seat)
          if seat and eligibleSeat(seat) and room:getCardArea(id) == Card.Void then
            state.cards[id] = nil
            state.origins[id] = nil
            openSeat(room, state, seat, general)
          elseif move.toArea == Card.Processing and move.from then
            state.origins[id] = { player = move.from, area = info.fromArea }
          elseif move.toArea ~= Card.Processing then
            state.origins[id] = nil
          end
        end
      end
    end
  end,
})

return skill
