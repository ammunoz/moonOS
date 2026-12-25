-- Always shows the headphones glyph, so there is something to right-click,
-- and adds the preset name while a listening session is running.
noctalia.setUpdateInterval(2000)

local function refresh()
  barWidget.setGlyph("headphones")
  -- "stale" covers a session that was killed without cleaning up
  local cmd = 'f="$XDG_RUNTIME_DIR/moonos-listen"; [ -f "$f.status" ] || exit 0; '
    -- the command line check keeps a reused PID from looking like a session
    .. 'grep -qa moonos/listen "/proc/$(cat "$f.pid")/cmdline" 2>/dev/null && cut -f2 "$f.status" || echo stale'
  noctalia.runAsync(cmd, function(r)
    local text = ((r and r.stdout) or ""):gsub("%s+$", "")
    barWidget.setText(text)
    barWidget.setTooltip(text == "" and "Listening mode off" or "Listening mode: " .. text)
  end)
end

local function open() noctalia.togglePanel("moonos/listen:menu") end
function update() refresh() end
function onClick() open() end
function onRightClick() open() end
