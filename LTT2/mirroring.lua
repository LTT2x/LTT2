function calculate_map_dimensions()
  map_max_x = 0
  map_max_y = 0
  for tile in find.tiles_iterate() do
    if tile.nat_x > map_max_x then
      map_max_x = tile.nat_x
    end
    if tile.nat_y > map_max_y then
      map_max_y = tile.nat_y
    end
  end
  map_width = map_max_x + 1
  map_height = map_max_y + 1
end

function get_map_width()
  if not map_width then calculate_map_dimensions() end
  return map_width
end

function get_map_height()
  if not map_height then calculate_map_dimensions() end
  return map_height
end

function get_map_max_x()
  if not map_max_x then calculate_map_dimensions() end
  return map_max_x
end

function get_map_max_y()
  if not map_max_y then calculate_map_dimensions() end
  return map_max_y
end

function flag_is_set(flags, match)
  for flag in flags:gmatch("[^|]+") do
    if flag == match then return true end
  end
  return false
end

function topology_flags()
  return server.setting.get("topology")
end

function isometric_topology()
  return flag_is_set(topology_flags(), "ISO")
end

function hexagonal_tiles()
  return flag_is_set(topology_flags(), "HEX")
end

function clone_cargo(from, to)
  if not from or not from:exists() then return end
  if not to or not to:exists() then return end
  for cargo in from:cargo_iterate() do
    if cargo:transporter() == from then
      local mirror = edit.create_unit_full(to.owner, to.tile, cargo.utype,
                                           cargo.veteran, nil, cargo.moves_left,
                                           cargo.hp, to)
      clone_cargo(cargo, mirror)
    end
  end
end

function move_units(from, to)
  for unit in from:units_iterate() do
    if unit:transporter() == nil then
      unit:teleport(to)
    end
  end
end

function wipe_tile(tile)
  tile:change_terrain(find.terrain("Inaccessible"))
  tile:remove_extra("River")
  tile:set_primary_resource(nil)
end

function list_iterator(list)
  local index = 1
  return function()
    local curr_index = index
    index = index + 1
    return list[curr_index], curr_index
  end
end

function list_random_item(list)
  if #list < 1 then return nil end
  return list[random(1, #list)]
end

function list_any_match(list, matcher)
  for item in list_iterator(list) do
    if matcher(item) then return true end
  end
  return false
end

function tile_has_river(tile)
  return tile:has_extra("River")
end

function tile_has_shallow_ocean(tile)
  return tile.terrain == find.terrain("Ocean")
end

function is_coastal(tile)
  for adj in tile:circle_iterate(1) do
    if adj.terrain ~= find.terrain("Inaccessible") and
        adj.terrain:class_name() == "Land" then
      return true
    end
  end
  return false
end

function is_beside_sea(tile)
  for adj in tile:circle_iterate(1) do
    if adj.terrain ~= find.terrain("Lake") and
        adj.terrain:class_name() == "Oceanic" then
      return true
    end
  end
  return false
end

function fix_coasts()
  local deep_ocean = find.terrain("Deep Ocean")
  local shallow_ocean = find.terrain("Ocean")
  local total = get_map_height() * get_map_width()
  for tile in find.tiles_iterate() do
    if tile.terrain == deep_ocean and is_coastal(tile) then
      tile:change_terrain(shallow_ocean)
      server.script_execution_progress(tile.id, total)
    end
  end
end

function fix_lakes()
  local beach = find.terrain("Desert")
  local total = get_map_height() * get_map_width()
  for tile in find.tiles_iterate() do
    if tile.terrain == lake and is_beside_sea(tile) then
      tile:change_terrain(beach)
    end
  end
end

mirroring = {}
mirroring.player_list = {}

function mirroring:style()
  return mirroring_style or ""
end

function mirroring:in_x()
  return flag_is_set(mirroring:style(), "MIRROR_X")
end

function mirroring:in_y()
  return flag_is_set(mirroring:style(), "MIRROR_Y")
end

function mirroring:add_player(nation_name, player_name)
  table.insert(self.player_list, {
    name = player_name,
    nation = find.nation_type(nation_name)
  })
  log.normal("%s has been added as leader of the %s", player_name, nation_name)
end

function mirroring:mirror_unit(unit, owner, tile)
  if owner == nil then return end -- No player, no mirror unit
  if unit:transporter() then return end -- handled by transport
  local mirror = edit.create_unit_full(owner, tile, unit.utype, unit.veteran,
                                       nil, unit.moves_left, unit.hp, nil)
  clone_cargo(unit, mirror)
end

function mirroring:mirror_tile(tile, owner, mirror)
  if mirror.terrain ~= tile.terrain then
    mirror:change_terrain(tile.terrain)
  end
  if tile:has_extra("River") and not mirror:has_extra("River") then
    mirror:create_extra("River")
  elseif not tile:has_extra("River") and mirror:has_extra("River") then
    mirror:remove_extra("River")
  end
  if tile:primary_resource_name() ~= mirror:primary_resource_name() then
    mirror:set_primary_resource(tile:primary_resource_name())
  end
  -- TODO: Support multiple mirrored players in each chunk
  for unit in tile:units_iterate() do
    self:mirror_unit(unit, owner, mirror)
  end
end

function mirroring:downsample_tile(tile, samples)
  local selected = list_random_item(samples)
  tile:change_terrain(selected.terrain)
  tile:set_primary_resource(selected:primary_resource_name())
  -- don't break rivers
  if list_any_match(samples, tile_has_river) and
      selected.terrain:class_name() ~= "Oceanic" then
    tile:create_extra("River")
  else
    tile:remove_extra("River")
  end
  for sample in list_iterator(samples) do
    if tile ~= sample then
      move_units(sample, tile)
      wipe_tile(sample)
    end
  end
end

function mirroring:downsample_map_isohex_mirrorx()
  local mid_col = get_map_max_x()
  local max_row = get_map_max_y() // 2
  local total = (mid_col + 1) * (max_row + 1)
  for col = 0, mid_col do
    for row = 0, max_row do
      local nat_x = col // 2
      local nat_y = (row * 2) + (col % 2)
      local tile = find.tile(nat_x, nat_y)
      assert(tile, string.format("c%d r%d (%d, %d) does not exist",
                                 col, row, nat_x, nat_y))
      local sample1 = find.tile(col, row * 2)
      local sample2 = find.tile(col, (row * 2) + 1)
      self:downsample_tile(tile, {sample1, sample2})
      server.script_execution_progress(col * (max_row + 1) + row, total)
    end
  end
end

function mirroring:mirror_map_isohex_mirrorx()
  local get_next_player = list_iterator(self.player_list)
  local mid_col = get_map_max_x()
  local max_col = mid_col * 2
  local max_row = get_map_max_y() // 2
  local player = self:create_player(get_next_player())
  local total = mid_col * (max_row + 1)
  for col = 0, mid_col - 1 do
    for row = 0, max_row do
      local mir_col = max_col - col
      local tile = find.tile(col // 2, (row * 2) + (col % 2))
      local mirror = find.tile(mir_col // 2, (row * 2) + (mir_col % 2))
      self:mirror_tile(tile, player, mirror)
      server.script_execution_progress(col * (max_row + 1) + row, total)
    end
  end
end

function mirroring:downsample_map()
  if isometric_topology() and hexagonal_tiles() and
      mirroring:in_x() and not mirroring:in_y() then
    return self:downsample_map_isohex_mirrorx()
  end
  error(string.format("downsample for %s %s not implemented",
                      topology_flags(), mirroring:style()))
end

function mirroring:mirror_map()
  if isometric_topology() and hexagonal_tiles() and
      mirroring:in_x() and not mirroring:in_y() then
    return self:mirror_map_isohex_mirrorx()
  end
  error(string.format("mirroring for %s %s not implemented",
                      topology_flags(), mirroring:style()))
end

function mirroring_map_generated_callback()
end

if not signal.defined("map_generated", "mirroring_map_generated_callback") then
  signal.connect("map_generated", "mirroring_map_generated_callback")
end

function mirroring:create_player(pd)
  if pd == nil then return nil end
  return edit.create_player(pd.name, pd.nation, nil)
end

function mirroring:execute()
  self:downsample_map()
  fix_coasts()
  fix_lakes()
  self:mirror_map()
end

-- Hack to prevent AI from moving new players immediately
function mirroring_first_pulse()
  signal.remove("pulse", "mirroring_first_pulse") -- once only
  mirroring:execute()
end

function mirroring_first_turn_begin()
  signal.remove("turn_begin", "mirroring_first_turn_begin") -- once only
  signal.connect("pulse", "mirroring_first_pulse")
end

if not signal.defined("turn_begin", "mirroring_first_turn_begin") then
  signal.connect("turn_begin", "mirroring_first_turn_begin")
end

return mirroring

