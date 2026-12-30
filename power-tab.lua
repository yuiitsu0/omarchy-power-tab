-- >>> io.github.yuiitsu0.power-tab >>>
-- Power Tab trigger. Watches real keyboard/pointer input instead of binding
-- Super_L, so a 3-second hold runs on wall-clock time and a chord (Super + any
-- key or mouse button) cancels it instead of opening the rail. Clean Super
-- taps, clean 3-second holds, and "some other input arrived" are sent to the
-- plugin as io.github.yuiitsu0:power-tab-tap / -hold / -cancel global
-- shortcuts. The plugin counts three taps inside its own 450 ms window and
-- ignores these events while the session is locked. Disabling the plugin
-- leaves the shortcuts unregistered, so these dispatches become harmless
-- no-ops.
do
  local APP_ID = "io.github.yuiitsu0"
  local HOLD_MS = 3000
  local TAP_MAX_MS = 500
  local TAP_WINDOW_MS = 450
  -- XKB keycodes (evdev + 8) for the left and right Super keys.
  local SUPER = { [133] = true, [134] = true }

  local superCode = nil       -- the Super key currently driving a press, if any
  local superPressAt = nil
  local chord = false         -- another key or pointer button joined this hold
  local holdFired = false
  local otherDown = {}        -- non-Super keys (and a second Super) still down
  local otherCount = 0
  local lastTapAt = nil       -- timestamp of the last clean tap until cancelled/expired

  local function emit(name)
    -- Dispatched without keybind input, this sends an "activated" event,
    -- which Quickshell's GlobalShortcut reports as onPressed().
    hl.dispatch(hl.dsp.global(APP_ID .. ":" .. name))
  end

  local function cancelPendingTap(now)
    if not lastTapAt then return end
    local stale = now ~= nil and (now - lastTapAt) > TAP_WINDOW_MS
    lastTapAt = nil
    if not stale then emit("power-tab-cancel") end
  end

  local holdTimer
  holdTimer = hl.timer(function()
    holdTimer:set_enabled(false)
    if superCode ~= nil and not chord and otherCount == 0 and not holdFired then
      holdFired = true
      lastTapAt = nil
      emit("power-tab-hold")
    end
  end, { timeout = HOLD_MS, type = "repeat" })
  holdTimer:set_enabled(false)

  local function otherKeyPressed(code, now)
    if not otherDown[code] then
      otherDown[code] = true
      otherCount = otherCount + 1
    end
    if superCode ~= nil then
      if not chord then
        chord = true
        holdTimer:set_enabled(false)
        cancelPendingTap(now)
      end
    else
      cancelPendingTap(now)
    end
  end

  local function otherKeyReleased(code)
    if not otherDown[code] then return end
    otherDown[code] = nil
    otherCount = otherCount - 1
  end

  hl.on("input.keyboard.key", function(code, timestamp, state)
    if state == 1 then
      if SUPER[code] then
        if superCode == nil then
          superCode = code
          superPressAt = timestamp
          holdFired = false
          chord = otherCount > 0
          if chord then
            cancelPendingTap(timestamp)
          else
            holdTimer:set_enabled(true)
          end
        elseif code ~= superCode then
          -- The other Super joined this hold: count it as chord input.
          otherKeyPressed(code, timestamp)
        end
      else
        otherKeyPressed(code, timestamp)
      end
      return
    end

    if state == 2 then return end -- autorepeat is not new input
    if state ~= 0 then return end

    if code == superCode then
      local heldMs = timestamp - (superPressAt or timestamp)
      holdTimer:set_enabled(false)
      if not chord and not holdFired and heldMs <= TAP_MAX_MS then
        lastTapAt = timestamp
        emit("power-tab-tap")
      elseif not chord and not holdFired then
        cancelPendingTap(timestamp)
      end
      superCode = nil
      superPressAt = nil
      chord = false
      holdFired = false
    else
      otherKeyReleased(code)
    end
  end)

  -- Mouse buttons/scroll never reach a Lua event, so observe them through
  -- non-consuming binds that leave the original input for the focused window.
  -- They are transparent so another bind (e.g. Super+drag) cannot shadow them.
  local function pointerPressed()
    if superCode ~= nil and not chord then
      chord = true
      holdTimer:set_enabled(false)
    end
    lastTapAt = nil
    emit("power-tab-cancel")
  end

  local pointerInputs = { "mouse:272", "mouse:273", "mouse:274", "mouse:275", "mouse:276",
    "mouse_up", "mouse_down", "mouse_left", "mouse_right" }
  for _, input in ipairs(pointerInputs) do
    hl.bind(input, pointerPressed, {
      ignore_mods = true,
      non_consuming = true,
      transparent = true,
      submap_universal = true,
    })
  end
end
-- <<< io.github.yuiitsu0.power-tab <<<
