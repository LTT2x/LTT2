local json = require("json")

if type(logging) == "table" and type(logging.disable) == "function" then
  logging.disable()
end

logging = {}
logging.signals = {}

function logging.enable()
  for _, reg in ipairs(logging.signals) do
    if signal.defined(reg.event, reg.callback_name) then
      signal.remove(reg.event, reg.callback_name)
    end
    return signal.connect(reg.event, reg.callback_name)
  end
end

function logging.disable()
  for _, reg in ipairs(logging.signals) do
    if signal.defined(reg.event, reg.callback_name) then
      signal.remove(reg.event, reg.callback_name)
    end
  end
end

function logging.register_signal(event, callback_name)
  table.insert(logging.signals, {
    event = event,
    callback_name = callback_name
  })
end

function logging.log_and_store_event(event)
  logging.log_event(event)
  logging.store_event(event)
end

function logging.log_event(event)
  log.normal(json.encode(event))
end

function logging.store_event(event)
  local events = logging.events_get()
  local turn = game.current_turn()
  if logging.turn and turn > logging.turn then
    logging.events_clear()
  end
  event.timestamp = os.time()
  table.insert(events, event)
  logging.events_save()
end

function logging.player_tag(player)
  return {
    id = player.id,
    name = player.name,
    nation = player.nation:rule_name()
  }
end

function logging.tile_tag(tile)
  return { x = tile.x, y = tile.y, nat_x = tile.nat_x, nat_y = tile.nat_y }
end

function logging.unit_tag(unit)
  if not unit or not unit:exists() then return nil end
  return {
    owner = logging.player_tag(unit.owner),
    utype = unit.utype:rule_name(),
    id = unit.id,
    tile = logging.tile_tag(unit.tile)
  }
end

function logging.city_tag(city)
  if not city or not city:exists() then return nil end
  return {
    owner = logging.player_tag(city.owner),
    id = city.id,
    name = city.name,
    size = city.size,
    tile = logging.tile_tag(city.tile)
  }
end

function logging_turn_begin(turn, year)
  logging.log_event {
    event = "turn_begin",
    turn = turn,
    year = game.current_year()
  }
end
logging.register_signal("turn_begin", "logging_turn_begin")

function logging.events_clear()
  logging.turn = game.current_turn()
  logging.events = {}
  logging.events_save()
end

function logging.events_get()
  if logging.events then return logging.events end
  if _G["events"] then
    logging.events = json.decode(_G["events"])
  else
    logging.events = {}
    logging.events_save()
  end
  return events
end

function logging.events_save()
  _G["events"] = json.encode(logging.events)
end

function logging_unit_moved(unit, tile_from, tile_to)
  logging.store_event {
    event = "unit_moved",
    unit = logging.unit_tag(unit),
    tile_from = logging.tile_tag(tile_from),
    tile_to = logging.tile_tag(tile_to)
  }
end
logging.register_signal("unit_moved", "logging_unit_moved")

function logging_city_built(city)
  logging.log_and_store_event {
    event = "city_built",
    city = logging.city_tag(city)
  }
end
logging.register_signal("city_built", "logging_city_built")

function logging_city_size_change(city, change, reason)
  logging.log_and_store_event {
    event = "city_size_change",
    change = change,
    city = logging.city_tag(city),
    reason = reason
  }
end
logging.register_signal("city_size_change", "logging_city_size_change")

function logging_unit_built(unit, city)
  logging.log_and_store_event {
    event = "unit_built",
    city = logging.city_tag(city),
    unit = logging.unit_tag(unit)
  }
end
logging.register_signal("unit_built", "logging_unit_built")

function logging_building_built(building, city)
  logging.log_and_store_event {
    event = "building_built",
    city = logging.city_tag(city),
    building = building:rule_name()
  }
end
logging.register_signal("building_built", "logging_building_built")

function logging_building_lost(city, building, reason, destroyer)
  logging.log_and_store_event {
    event = "building_lost",
    city = logging.city_tag(city),
    building = building:rule_name(),
    reason = reason,
    unit = logging.unit_tag(destroyer)
  }
end
logging.register_signal("building_lost", "logging_building_lost")

function logging_tech_researched(tech, player, source)
  logging.log_and_store_event {
    event = "tech_researched",
    player = logging.player_tag(player),
    tech = tech:rule_name(),
    source = source
  }
end
logging.register_signal("tech_researched", "logging_tech_researched")

function logging_city_destroyed(city, owner, enemy)
  logging.log_and_store_event {
    event = "city_destroyed",
    city = logging.city_tag(city),
    enemy = logging.player_tag(enemy),
  }
end
logging.register_signal("city_destroyed", "logging_city_destroyed")

function logging_city_transferred(city, former_owner, new_owner, reason)
  logging.log_and_store_event {
    event = "city_transferred",
    former_owner = logging.player_tag(former_owner),
    new_owner = logging.player_tag(new_owner),
    reason = reason
  }
end
logging.register_signal("city_transferred", "logging_city_transferred")

function logging_hut_enter(unit, extra)
  logging.log_and_store_event {
    event = "hut_enter",
    unit = logging.unit_tag(unit),
    extra = extra
  }
end
logging.register_signal("hut_enter", "logging_hut_enter")

function logging_hut_frighten(unit, extra)
  logging.log_and_store_event {
    event = "hut_frighten",
    unit = logging.unit_tag(unit),
    extra = extra
  }
end
logging.register_signal("hut_frighten", "logging_hut_frighten")

function logging_unit_lost(unit, player, reason)
  logging.log_and_store_event {
    event = "unit_lost",
    unit = logging.unit_tag(unit),
    reason = reason
  }
end
logging.register_signal("unit_lost", "logging_unit_lost")

function logging_disaster_occurred(disaster, city)
  logging.log_and_store_event {
    event = "disaster_occurred",
    disaster = disaster:rule_name(),
    city = logging.city_tag(city)
  }
end
logging.register_signal("disaster_occurred", "logging_disaster_occurred")

function logging_nuke_exploded(tile, player)
  logging.log_and_store_event {
    event = "nuke_exploded",
    tile = logging.tile_tag(tile),
    player = logging.player_tag(player)
  }
end
logging.register_signal("nuke_exploded", "logging_nuke_exploded")

function logging_achievement_gained(achievement, player, first)
  logging.log_and_store_event {
    event = "achievement_gained",
    achievement = achievement:rule_name(),
    player = logging.player_tag(player),
    first = first
  }
end
logging.register_signal("achievement_gained", "logging_achievement_gained")

function logging_action_on_self(action, actor)
  logging.log_and_store_event {
    event = "action_started_unit_self",
    action = action:rule_name(),
    actor = logging.unit_tag(actor)
  }
end
logging.register_signal("action_started_unit_self", "logging_action_on_self")

function logging_action_on_tile(action, actor, target)
  logging.log_and_store_event {
    event = "action_started_unit_tile",
    action = action:rule_name(),
    actor = logging.unit_tag(actor),
    target = logging.tile_tag(target)
  }
end
logging.register_signal("action_started_unit_units", "logging_action_on_units")

function logging_action_on_units(action, actor, target)
  logging.log_and_store_event {
    event = "action_started_unit_units",
    action = action:rule_name(),
    actor = logging.unit_tag(actor),
    target = logging.tile_tag(target)
  }
end
logging.register_signal("action_started_unit_tile", "logging_action_on_tile")

function logging_action_on_city(action, actor, target)
  logging.log_and_store_event {
    event = "action_started_unit_city",
    action = action:rule_name(),
    actor = logging.unit_tag(actor),
    target = logging.city_tag(target)
  }
end
logging.register_signal("action_started_unit_city", "logging_action_on_city")

function logging_action_on_unit(action, actor, target)
  logging.log_and_store_event {
    event = "action_started_unit_unit",
    action = action:rule_name(),
    actor = logging.unit_tag(actor),
    target = logging.unit_tag(target)
  }
end
logging.register_signal("action_started_unit_unit", "logging_action_on_unit")

logging.enable()

