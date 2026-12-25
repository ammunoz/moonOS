-- Menu for `moon listen`: Start > players, or Stop while a session exists,
-- then Preset >. Submenus expand in place.
local listen = "/usr/libexec/moonos/listen"
local status = (noctalia.getenv("XDG_RUNTIME_DIR") or "") .. "/moonos-listen.status"
local expanded = nil -- "start", "preset" or nil
local presets, players = {}, {}
local current = "pure"

local function button(text, action, variant)
  return ui.button({ text = text, onClick = action, variant = variant, contentAlign = "start" })
end

local function lines(s)
  local out = {}
  for line in (s or ""):gmatch("[^\n]+") do table.insert(out, line) end
  return out
end

local function toggle(name)
  return function()
    expanded = expanded ~= name and name or nil
    render()
  end
end

function render()
  local rows = {}
  if noctalia.fileExists(status) then
    table.insert(rows, button("Stop", function()
      noctalia.runAsync({ listen, "stop" })
      panel.close()
    end, "destructive"))
  else
    table.insert(rows, button(expanded == "start" and "Start  v" or "Start  >", toggle("start")))
    if expanded == "start" then
      for _, p in ipairs(players) do
        local player = p
        table.insert(rows, button("    " .. player, function()
          -- player is one of the script's three fixed names
          noctalia.runInTerminal(listen .. " start --player " .. player)
          panel.close()
        end, "ghost"))
      end
    end
  end
  table.insert(rows, button((expanded == "preset" and "Preset  v  " or "Preset  >  ") .. current, toggle("preset")))
  if expanded == "preset" then
    if noctalia.fileExists(status) then
      table.insert(rows, ui.label({ text = "Applies at the next start" }))
    end
    for _, n in ipairs(presets) do
      local preset = n
      table.insert(rows, button("    " .. preset, function()
        -- argument array: preset names are never parsed by a shell
        noctalia.runAsync({ listen, "preset", preset }, function()
          current, expanded = preset, nil
          render()
        end)
      end, preset == current and "primary" or "ghost"))
    end
  end
  panel.render(ui.column({ gap = 6, padding = 10 }, rows))
end

function onOpen()
  expanded = nil
  render()
  noctalia.runAsync({ listen, "players" }, function(r) players = lines(r and r.stdout); render() end)
  noctalia.runAsync({ listen, "presets" }, function(r) presets = lines(r and r.stdout); render() end)
  noctalia.runAsync({ listen, "preset", "--current" }, function(r)
    current = lines(r and r.stdout)[1] or "pure"
    render()
  end)
end
