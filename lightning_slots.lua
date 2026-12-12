-- SPDX-License-Identifier: GPL-3.0-or-later

local slots = {
  { subtype = Card.SubtypeWeapon, key = "weapon" },
  { subtype = Card.SubtypeArmor, key = "armor" },
  { subtype = Card.SubtypeDefensiveRide, key = "defensive_ride" },
  { subtype = Card.SubtypeOffensiveRide, key = "offensive_ride" },
  { subtype = Card.SubtypeTreasure, key = "treasure" },
}

for _, slot in ipairs(slots) do
  slot.name = "zm_wanleijiangshi_" .. slot.key .. "__lightning"
  slot.label = "#zm_wanleijiangshi-slot-" .. slot.key
end

return slots
