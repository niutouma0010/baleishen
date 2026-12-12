-- SPDX-License-Identifier: GPL-3.0-or-later

local skill = fk.CreateSkill { name = "zm_wanleijiangshi" }
local mark = "zm_wanleijiangshi_lightning"
local slots = require "packages.baleishen.lightning_slots"

Fk:loadTranslationTable {
  ["zm_wanleijiangshi"] = "顽雷降世奔扰四野",
  [":zm_wanleijiangshi"] = "你可以将使用后的牌置于你手牌区外的任意位置，这些牌为始终可见的【闪电】，然后你下次摸牌时改为从其中变动过位置的所在获得。",
  ["#zm_wanleijiangshi-place"] = "顽雷降世奔扰四野：选择放置【闪电】的位置",
  ["#zm_wanleijiangshi-index"] = "顽雷降世奔扰四野：选择第几张牌的位置",
  ["#zm_wanleijiangshi-obtain"] = "顽雷降世奔扰四野：从明置【闪电】离开的牌区获得牌",
  ["#zm_wanleijiangshi-draw"] = "牌堆",
  ["#zm_wanleijiangshi-discard"] = "弃牌堆",
  ["#zm_wanleijiangshi-hand"] = "%dest 的手牌区",
  ["#zm_wanleijiangshi-equip"] = "%dest 的装备区",
  ["#zm_wanleijiangshi-judge"] = "%dest 的判定区",
  ["#zm_wanleijiangshi-special"] = "%dest 的「%arg」",
  ["#zm_wanleijiangshi-position"] = "第 %arg 张",
  ["#zm_wanleijiangshi-equip-position"] = "顽雷降世奔扰四野：选择 %dest 的空置装备栏",
  ["#zm_wanleijiangshi-slot-weapon"] = "武器栏",
  ["#zm_wanleijiangshi-slot-armor"] = "防具栏",
  ["#zm_wanleijiangshi-slot-defensive_ride"] = "防御马栏",
  ["#zm_wanleijiangshi-slot-offensive_ride"] = "进攻马栏",
  ["#zm_wanleijiangshi-slot-treasure"] = "宝物栏",
}

local function tag(player)
  return skill.name .. "_" .. player.id
end

local function isLightning(card)
  return card and card:getMark(mark) ~= 0
end

local function asLightning(card)
  return Fk:cloneCard("lightning", card.suit, card.number)
end

skill:addEffect("filter", {
  global = true,
  mute = true,
  card_filter = function(self, card, player, judgeEvent) return isLightning(card) end,
  view_as = function(self, player, card) return asLightning(card) end,
})

skill:addEffect("visibility", {
  global = true,
  card_visible = function(self, viewer, card)
    if isLightning(card) then return true end
  end,
  move_visible = function(self, viewer, info, move)
    if isLightning(Fk:getCardById(info.cardId, true)) then return true end
  end,
})

local function zoneLabel(area, owner, pile)
  if area == Card.DrawPile then return "#zm_wanleijiangshi-draw" end
  if area == Card.DiscardPile then return "#zm_wanleijiangshi-discard" end
  if not owner then return end
  local to = "::" .. owner.id
  if area == Card.PlayerHand then return "#zm_wanleijiangshi-hand" .. to end
  if area == Card.PlayerEquip then return "#zm_wanleijiangshi-equip" .. to end
  if area == Card.PlayerJudge then return "#zm_wanleijiangshi-judge" .. to end
  if area == Card.PlayerSpecial and pile then
    return "#zm_wanleijiangshi-special" .. to .. ":" .. pile
  end
end

local function chooseZone(player, zones, prompt, cancelable)
  local choices = {}
  for _, zone in ipairs(zones) do table.insert(choices, zone.label) end
  local choice = player.room:askToChoice(player, {
    choices = choices, skill_name = skill.name, prompt = prompt, cancelable = cancelable,
  })
  return table.find(zones, function(zone) return zone.label == choice end)
end

local function emptySlots(player)
  local available = {}
  for _, slot in ipairs(slots) do
    local count = #player:getAvailableEquipSlots(slot.subtype) - #player:getEquipments(slot.subtype)
    for _ = 1, count do table.insert(available, slot) end
  end
  return available
end

local function chooseEquipments(player, recipient, ids)
  local available = emptySlots(recipient)
  if #available < #ids then return end
  local equips = {}
  for _, id in ipairs(ids) do
    local choices = {}
    for _, slot in ipairs(available) do table.insertIfNeed(choices, slot.label) end
    local label = player.room:askToChoice(player, {
      choices = choices, skill_name = skill.name,
      prompt = "#zm_wanleijiangshi-equip-position::" .. recipient.id,
    })
    local index = table.findIndex(available, function(slot) return slot.label == label end)
    if index == -1 then return end
    local slot = table.remove(available, index)
    local original = Fk:getCardById(id, true)
    local equip = Fk:cloneCard(slot.name, original.suit, original.number)
    equip:addSubcard(id)
    equips[id] = equip
  end
  return equips
end

local function placementZones(player, count)
  local zones = {}
  local function add(area, owner, pile)
    table.insert(zones, { area = area, owner = owner, pile = pile, label = zoneLabel(area, owner, pile) })
  end
  add(Card.DrawPile)
  add(Card.DiscardPile)
  for _, p in ipairs(player.room.alive_players) do
    if p ~= player and not p:isHandAreaSealed() then add(Card.PlayerHand, p) end
    if not p:isJudgeAreaSealed() then add(Card.PlayerJudge, p) end
    if #emptySlots(p) >= count then add(Card.PlayerEquip, p) end
    local piles = {}
    for name, ids in pairs(p.special_cards) do
      if #ids > 0 then table.insert(piles, name) end
    end
    table.sort(piles)
    for _, name in ipairs(piles) do add(Card.PlayerSpecial, p, name) end
  end
  return zones
end

skill:addEffect(fk.CardUseFinished, {
  can_trigger = function(self, event, target, player, data)
    return target == player and player:hasSkill(skill.name) and Fk.all_card_types["lightning"] ~= nil
      and #player.room:getSubcardsByRule(data.card, { Card.Processing }) > 0
  end,
  on_cost = function(self, event, target, player, data)
    local count = #player.room:getSubcardsByRule(data.card, { Card.Processing })
    local zone = chooseZone(player, placementZones(player, count), "#zm_wanleijiangshi-place", true)
    if not zone then return false end
    event:setCostData(self, zone)
    return true
  end,
  on_use = function(self, event, target, player, data)
    local room = player.room
    local zone = event:getCostData(self)
    local ids = room:getSubcardsByRule(data.card, { Card.Processing })
    if #ids == 0 then return end

    local position
    if zone.area == Card.DrawPile then
      local choices = {}
      for i = 1, #room.draw_pile + 1 do choices[i] = "#zm_wanleijiangshi-position:::" .. i end
      local choice = room:askToChoice(player, {
        choices = choices, skill_name = skill.name, prompt = "#zm_wanleijiangshi-index",
      })
      position = tonumber(choice:match("(%d+)$")) or 1
    end

    local equips
    if zone.area == Card.PlayerEquip then
      equips = chooseEquipments(player, zone.owner, ids)
      if not equips then return end
    end

    local tracked = room:getTag(tag(player)) or {}
    local moves = {}
    for _, id in ipairs(ids) do
      if tracked[id] == nil then tracked[id] = false end
      local virtual = equips and equips[id]
      if zone.area == Card.PlayerJudge then
        virtual = asLightning(Fk:getCardById(id, true))
        virtual:addSubcard(id)
      end
      table.insert(moves, {
        ids = { id },
        toArea = zone.area,
        to = zone.owner,
        specialName = zone.pile,
        drawPilePosition = position,
        moveReason = fk.ReasonPut,
        moveVisible = true,
        moveMark = { mark, player.id },
        virtualEquip = virtual,
        skillName = skill.name,
      })
      if position then position = position + 1 end
    end
    room:setTag(tag(player), tracked)
    room:moveCards(table.unpack(moves))
    for _, id in ipairs(ids) do
      if tracked[id] == false and not isLightning(Fk:getCardById(id, true)) then tracked[id] = nil end
    end
    if next(tracked) == nil then room:setTag(tag(player), nil) end
  end,
})

skill:addEffect(fk.AfterCardsMove, {
  can_refresh = function(self, event, target, player, data)
    return not player.dead and player.room:getTag(tag(player)) ~= nil
  end,
  on_refresh = function(self, event, target, player, data)
    local tracked = player.room:getTag(tag(player))
    for _, move in ipairs(data) do
      -- 刚由本技能置入的位置是起点，之后实际移牌才记作变动。
      if move.skillName ~= skill.name or move.moveReason ~= fk.ReasonPut then
        for _, info in ipairs(move.moveInfo) do
          if tracked[info.cardId] == false then
            local area, owner, pile = info.fromArea, move.from, info.fromSpecialName
            local leftZone = area ~= move.toArea or owner ~= move.to
              or (area == Card.PlayerSpecial and pile ~= move.specialName)
            local label = leftZone and zoneLabel(area, owner, pile)
            if label then
              tracked[info.cardId] = { area = area, owner = owner, pile = pile, label = label }
            end
          end
        end
      end
    end
  end,
})

local function sourceCards(room, area, owner, pile)
  if area == Card.DiscardPile then return room.discard_pile end
  if area == Card.PlayerHand then return owner:getCardIds("h") end
  if area == Card.PlayerEquip then return owner:getCardIds("e") end
  if area == Card.PlayerJudge then return owner:getCardIds("j") end
  return owner:getPile(pile)
end

local function sourceZones(player, tracked, selected)
  local room = player.room
  local byLabel, zones = {}, {}
  for _, source in pairs(tracked) do
    if source and source.area ~= Card.DrawPile and not byLabel[source.label]
      and (source.area ~= Card.PlayerHand or source.owner ~= player) then
      local pool = table.filter(sourceCards(room, source.area, source.owner, source.pile), function(id)
        return not selected[id]
      end)
      if #pool > 0 then
        local zone = { label = source.label, cards = pool }
        byLabel[source.label] = zone
        table.insert(zones, zone)
      end
    end
  end
  table.sort(zones, function(a, b) return a.label < b.label end)
  return zones
end

skill:addEffect(fk.BeforeDrawCard, {
  can_trigger = function(self, event, target, player, data)
    return target == player and data.num > 0 and player:hasSkill(skill.name)
      and player.room:getTag(tag(player)) ~= nil
  end,
  on_cost = Util.TrueFunc,
  on_use = function(self, event, target, player, data)
    local room = player.room
    local tracked = room:getTag(tag(player))
    if not tracked or data.num <= 0 then return end
    room:setTag(tag(player), nil)
    local ids, selected = {}, {}
    for _ = 1, data.num do
      local sources = sourceZones(player, tracked, selected)
      if #sources == 0 then break end
      local zone = chooseZone(player, sources, "#zm_wanleijiangshi-obtain", false)
      if not zone then break end
      local id = table.random(zone.cards)
      selected[id] = true
      table.insert(ids, id)
    end
    data.num = data.num - #ids
    if #ids > 0 then room:obtainCard(player, ids, false, fk.ReasonPrey, player, skill.name) end
  end,
})

return skill
