-- Dragon Environment v0.3.3
-- Cross-platform Lua visual environment layer for DragonLR.
-- Uses the native environment API from on_frame; visual changes are applied by scene shaders.
-- No HUD overlays are used; the fight simulation is never changed.

local CONFIG = {
    mode = "dynamic",             -- "dynamic" or "manual"
    start_hour = 8.0,
    day_cycle_minutes = 5.0,      -- real minutes per in-game 24-hour cycle

    lightning = {
        enabled = true,
        min_interval = 7.0,
        max_interval = 15.0,
        min_duration = 0.16,
        max_duration = 0.30,
        strength = 0.82,
    },

    weather = {
        enabled = true,
        initial = "sunny",
        frozen = "sunny",
        check_interval_hours = 6.0,
        precipitation_cooldown_hours = 24.0,
        probabilities = {
            sunny = 45.0,
            partly_cloudy = 15.0,
            cloudy = 12.0,
            storm = 7.0,
            fog = 4.0,
            snow = 3.0, -- weather state
        },
        transitions = {
            enabled = true,
            fade_out_min = 7.0,
            fade_out_max = 13.0,
            fade_in_min = 9.0,
            fade_in_max = 17.0,
        },
    },
}

local WEATHER_ORDER = {
    "sunny", "partly_cloudy", "cloudy", "storm", "fog", "snow"
}

local PRECIPITATION = { storm = true, snow = true }
local WEATHER_LABELS = {
    sunny = "sunny",
    partly_cloudy = "partly cloudy",
    cloudy = "cloudy",
    storm = "storm",
    fog = "fog",
    snow = "snow",
}

local function setting(id, fallback)
    if bt3 and bt3.setting then
        local value = bt3.setting(id)
        if value ~= nil then
            return value
        end
    end
    return fallback
end

local function clamp(value, low, high)
    value = tonumber(value) or low
    if value ~= value then return low end
    return math.max(low, math.min(high, value))
end

local function valid_hour(value)
    if type(value) ~= "number" then return 8.0 end
    return value % 24.0
end

local function format_time(hour)
    local total = math.floor(valid_hour(hour) * 60.0 + 0.5) % 1440
    return string.format("%02d:%02d", math.floor(total / 60), total % 60)
end

local function time_phase(hour)
    hour = valid_hour(hour)
    -- Lighting changes continuously; these labels only identify the current
    -- broad part of the day and never trigger abrupt color or brightness swaps.
    if hour >= 22.0 or hour < 4.0 then return "midnight"
    elseif hour < 6.0 then return "dawn"
    elseif hour < 13.0 then return "day"
    elseif hour < 16.0 then return "afternoon"
    elseif hour < 18.0 then return "dusk"
    end
    return "night"
end

local function new_clock()
    return {
        hour = valid_hour(CONFIG.start_hour),
        elapsed_hours = 0.0,
        last_time = nil,
    }
end

-- game.time is a monotonic clock in seconds supplied by the native mod API.
-- Using it avoids assuming that every platform renders exactly 60 frames per second.
-- Advance only during a confirmed battle. This clock is independent of the match timer.
local function update_clock(clock, now, environment_battle)
    if type(now) ~= "number" then return end
    if CONFIG.mode ~= "dynamic" or not environment_battle then
        clock.last_time = now -- discard menu/loading time instead of catching up on battle entry
        return
    end
    if clock.last_time == nil then
        clock.last_time = now
        return
    end

    local delta = now - clock.last_time
    clock.last_time = now
    if delta <= 0 then return end
    if delta > 1.0 then delta = 1.0 end -- avoid a large jump after a pause or resume

    local cycle = clamp(setting("cycle_minutes", CONFIG.day_cycle_minutes), 1.0, 1440.0)
    local added = delta * 24.0 / (cycle * 60.0)
    clock.elapsed_hours = clock.elapsed_hours + added
    clock.hour = (clock.hour + added) % 24.0
end

local function positive_weight(value)
    local weight = tonumber(value) or 0.0
    if weight ~= weight or weight < 0.0 then return 0.0 end
    return weight
end

local function roll_weather(precipitation_blocked)
    local weights, total = {}, 0.0
    for _, name in ipairs(WEATHER_ORDER) do
        local weight = positive_weight(CONFIG.weather.probabilities[name])
        if precipitation_blocked and PRECIPITATION[name] then weight = 0.0 end
        weights[name] = weight
        total = total + weight
    end
    if total <= 0.0 then return "sunny" end

    local roll, accumulated = math.random() * total, 0.0
    for _, name in ipairs(WEATHER_ORDER) do
        accumulated = accumulated + weights[name]
        if roll < accumulated then return name end
    end
    return "sunny"
end

local function new_weather()
    local selected = CONFIG.mode == "frozen" and CONFIG.weather.frozen or CONFIG.weather.initial
    if type(selected) ~= "string" or WEATHER_LABELS[selected] == nil then selected = "sunny" end

    local interval = clamp(CONFIG.weather.check_interval_hours, 1.0, 240.0)
    return {
        current = selected,
        next_roll_hour = interval,
        last_precipitation_hour = -math.huge,
        transition = nil,
    }
end

local function update_weather(weather, elapsed_hours)
    if CONFIG.mode ~= "dynamic" or not setting("weather_enabled", CONFIG.weather.enabled) then return nil end
    if weather.transition ~= nil or elapsed_hours < weather.next_roll_hour then return nil end

    local interval = clamp(CONFIG.weather.check_interval_hours, 1.0, 240.0)
    weather.next_roll_hour = elapsed_hours + interval

    local cooldown = clamp(CONFIG.weather.precipitation_cooldown_hours, 0.0, 240.0)
    local blocked = elapsed_hours - weather.last_precipitation_hour < cooldown
    local selected = roll_weather(blocked)

    if PRECIPITATION[selected] then weather.last_precipitation_hour = elapsed_hours end
    if selected ~= weather.current then return selected end
    return nil
end

-- Weather types are discrete in the native API, so transition through a neutral
-- intensity: fade the outgoing weather to zero, switch its type, then fade the
-- incoming weather up. This avoids a visible pop in fog, color grading and
-- environment intensity without replacing BT3's original particle systems.
local function begin_weather_transition(weather, target, now)
    if target == nil or target == weather.current or weather.transition ~= nil then return false end
    if not CONFIG.weather.transitions.enabled or type(now) ~= "number" then
        weather.current = target
        weather.transition = nil
        return true
    end

    local cfg = CONFIG.weather.transitions
    weather.transition = {
        target = target,
        phase = "out",
        started_at = now,
        duration = clamp(cfg.fade_out_min, 0.1, 120.0)
            + math.random() * math.max(0.0, clamp(cfg.fade_out_max, 0.1, 120.0)
                - clamp(cfg.fade_out_min, 0.1, 120.0)),
        scale = 1.0,
    }
    return true
end

local function update_weather_transition(weather, now)
    local transition = weather.transition
    if transition == nil then return 1.0, nil end
    if type(now) ~= "number" then return 1.0, nil end

    local elapsed = math.max(0.0, now - transition.started_at)
    local progress = clamp(elapsed / math.max(0.1, transition.duration), 0.0, 1.0)
    -- Smoothstep keeps the start and end of each fade from feeling mechanical.
    local eased = progress * progress * (3.0 - 2.0 * progress)

    if transition.phase == "out" then
        if progress >= 1.0 then
            weather.current = transition.target
            transition.phase = "in"
            transition.started_at = now
            local cfg = CONFIG.weather.transitions
            local low = clamp(cfg.fade_in_min, 0.1, 120.0)
            local high = clamp(cfg.fade_in_max, low, 120.0)
            transition.duration = low + math.random() * (high - low)
            transition.scale = 0.0
            return 0.0, nil
        end
        transition.scale = 1.0 - eased
        return transition.scale, nil
    end

    if progress >= 1.0 then
        local completed = transition.target
        weather.transition = nil
        return 1.0, completed
    end
    transition.scale = eased
    return transition.scale, nil
end

local function log(message)
    if bt3 and bt3.log then bt3.log("[Dragon Environment] " .. message) end
end

-- Continuous 24-hour color curve. Keyframes describe the ambient and sunlight
-- tint only; phase labels never cause discrete lighting changes.
local LIGHTING_KEYS = {
    -- Midnight: deep blue ambience that stays readable, with no hard night switch.
    { hour = 0.0,  ambient = { r = 0.22, g = 0.27, b = 0.44 }, sun = { r = 0.28, g = 0.36, b = 0.62 } },
    { hour = 2.0,  ambient = { r = 0.22, g = 0.27, b = 0.44 }, sun = { r = 0.28, g = 0.36, b = 0.62 } },
    { hour = 3.5,  ambient = { r = 0.25, g = 0.30, b = 0.48 }, sun = { r = 0.30, g = 0.39, b = 0.66 } },
    -- Dawn: cool violet gradually warms into pink and soft orange.
    { hour = 4.5,  ambient = { r = 0.34, g = 0.37, b = 0.55 }, sun = { r = 0.48, g = 0.48, b = 0.70 } },
    { hour = 5.5,  ambient = { r = 0.60, g = 0.46, b = 0.55 }, sun = { r = 0.92, g = 0.48, b = 0.42 } },
    { hour = 6.5,  ambient = { r = 0.82, g = 0.60, b = 0.54 }, sun = { r = 1.00, g = 0.60, b = 0.40 } },
    -- Morning and midday: the warm sunrise fades into neutral daylight.
    { hour = 8.0,  ambient = { r = 0.96, g = 0.88, b = 0.78 }, sun = { r = 1.00, g = 0.84, b = 0.66 } },
    { hour = 11.5, ambient = { r = 1.00, g = 1.00, b = 0.96 }, sun = { r = 1.00, g = 0.98, b = 0.90 } },
    { hour = 14.0, ambient = { r = 1.00, g = 0.97, b = 0.88 }, sun = { r = 1.00, g = 0.91, b = 0.76 } },
    -- Afternoon and sunset: daylight slowly gains gold, amber, then rose tones.
    { hour = 16.0, ambient = { r = 0.98, g = 0.83, b = 0.70 }, sun = { r = 1.00, g = 0.73, b = 0.48 } },
    { hour = 17.5, ambient = { r = 0.82, g = 0.55, b = 0.52 }, sun = { r = 1.00, g = 0.47, b = 0.30 } },
    { hour = 18.5, ambient = { r = 0.55, g = 0.39, b = 0.53 }, sun = { r = 0.80, g = 0.38, b = 0.40 } },
    -- Night gradually cools from the sunset colors into the midnight blue.
    { hour = 20.0, ambient = { r = 0.31, g = 0.34, b = 0.52 }, sun = { r = 0.42, g = 0.45, b = 0.70 } },
    { hour = 22.0, ambient = { r = 0.25, g = 0.30, b = 0.47 }, sun = { r = 0.31, g = 0.39, b = 0.64 } },
    { hour = 24.0, ambient = { r = 0.22, g = 0.27, b = 0.44 }, sun = { r = 0.28, g = 0.36, b = 0.62 } },
}

local function mix_color(a, b, t)
    return {
        r = a.r + (b.r - a.r) * t,
        g = a.g + (b.g - a.g) * t,
        b = a.b + (b.b - a.b) * t,
    }
end

local function lighting_at_hour(hour)
    hour = valid_hour(hour)
    local left, right = LIGHTING_KEYS[1], LIGHTING_KEYS[#LIGHTING_KEYS]
    for i = 1, #LIGHTING_KEYS - 1 do
        if hour >= LIGHTING_KEYS[i].hour and hour <= LIGHTING_KEYS[i + 1].hour then
            left, right = LIGHTING_KEYS[i], LIGHTING_KEYS[i + 1]
            break
        end
    end

    local span = math.max(0.001, right.hour - left.hour)
    local t = clamp((hour - left.hour) / span, 0.0, 1.0)
    -- Smootherstep eases both the start and end of each interval, avoiding
    -- abrupt color/brightness ramps as the clock crosses a phase boundary.
    t = t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
    return mix_color(left.ambient, right.ambient, t),
        mix_color(left.sun, right.sun, t)
end

local function native_environment_state(hour, phase, weather_name, enabled, lightning_strength, weather_scale)
    local ambient, sun = lighting_at_hour(hour)
    weather_scale = clamp(weather_scale or 1.0, 0.0, 1.0)

    local native_weather, intensity = "clear", 0.0
    if weather_name == "partly_cloudy" then
        native_weather, intensity = "cloudy", 0.18
    elseif weather_name == "cloudy" then
        native_weather, intensity = "cloudy", 0.42
    elseif weather_name == "storm" then
        native_weather, intensity = "storm", 0.88
    elseif weather_name == "snow" then
        native_weather, intensity = "snow", 0.52
    end

    local weather_enabled = setting("weather_enabled", CONFIG.weather.enabled)
    if not weather_enabled then native_weather, intensity = "clear", 0.0 end
    intensity = intensity * weather_scale
    local fog_density = weather_enabled and (weather_name == "fog" and 1.0
        or weather_name == "cloudy" and 0.24
        or weather_name == "storm" and 0.78
        or weather_name == "snow" and 0.34 or 0.0) or 0.0
    fog_density = fog_density * weather_scale
    local strength = clamp(setting("visual_strength", 70), 0, 100) / 100.0
    if not setting("day_night", true) then
        ambient = { r = 1.0, g = 1.0, b = 1.0 }
    else
        ambient = {
            r = 1.0 + (ambient.r - 1.0) * strength,
            g = 1.0 + (ambient.g - 1.0) * strength,
            b = 1.0 + (ambient.b - 1.0) * strength,
        }
    end

    -- Overcast weather hides direct sunlight and cools/dims the whole scene,
    -- including sky geometry, without changing the in-game clock.
    local overcast = weather_name == "cloudy" or weather_name == "storm"
        or weather_name == "snow"
    if overcast then
        local overcast_mix = weather_scale
        ambient = {
            r = ambient.r * (1.0 - 0.18 * overcast_mix),
            g = ambient.g * (1.0 - 0.16 * overcast_mix),
            b = ambient.b * (1.0 - 0.12 * overcast_mix),
        }
        sun = {
            r = sun.r * (1.0 - overcast_mix),
            g = sun.g * (1.0 - overcast_mix),
            b = sun.b * (1.0 - overcast_mix),
        }
    end

    -- Night darkness is part of the continuous color curve above; do not
    -- hard-switch to a separate value, which would create a visible lighting pop.
    -- Dense fog should remain strong even when general visual effects are reduced.
    fog_density = fog_density * (weather_name == "fog" and math.max(strength, 0.85) or strength)

    -- A storm flash is a short scene-wide light pulse, not a screen overlay.
    -- The native vertex shaders already apply the ambient multiplier to world geometry.
    lightning_strength = clamp(lightning_strength or 0.0, 0.0, 1.0)
    if lightning_strength > 0.0 then
        local flash = lightning_strength * CONFIG.lightning.strength
        ambient = {
            r = clamp(ambient.r + flash * 0.78, 0.0, 2.0),
            g = clamp(ambient.g + flash * 0.84, 0.0, 2.0),
            b = clamp(ambient.b + flash, 0.0, 2.0),
        }
    end

    local sun_angle = (hour - 6.0) * math.pi / 12.0
    return {
        enabled = enabled,
        time = hour,
        ambient = ambient,
        sun_color = sun,
        sun_direction = { x = math.cos(sun_angle), y = -math.sin(sun_angle), z = 0.0 },
        fog = {
            color = lightning_strength > 0.0
                and { r = 0.82, g = 0.87, b = 0.98 }
                or weather_name == "storm" and { r = 0.48, g = 0.52, b = 0.58 }
                or weather_name == "snow" and { r = 0.82, g = 0.85, b = 0.90 }
                or weather_name == "fog" and { r = 0.62, g = 0.66, b = 0.70 }
                or { r = 0.72, g = 0.74, b = 0.76 },
            start = weather_name == "fog" and 8.0 or weather_name == "storm" and 28.0
                or weather_name == "snow" and 40.0
                or weather_name == "cloudy" and 80.0 or 120.0,
            finish = weather_name == "fog" and 180.0 or weather_name == "storm" and 360.0
                or weather_name == "snow" and 480.0
                or weather_name == "cloudy" and 700.0 or 900.0,
            density = fog_density,
        },
        weather = native_weather,
        intensity = intensity,
        wind = { x = 0.04 + ((weather_name == "storm" and 0.92
            or weather_name == "snow" and 0.16 or weather_name == "cloudy" and 0.08 or 0.04) - 0.04)
            * weather_scale, y = 0.0 },
    }
end

local clock = new_clock()
local weather = new_weather()
local lightning = { next_at = nil, started_at = nil, duration = 0.0, peak = 0.0 }
local previous_phase = time_phase(clock.hour)
local previous_battle = false
local previous_excluded_stage = false
local previous_stage = nil
local started = false

-- BT3 stage 0x0F is Ruined Earth: its native overcast sky, rain and thunder stay untouched.
local RUINED_EARTH_STAGE = 0x0F
local publish_failed = false

local audio_state = { weather = nil, next_thunder = nil, rain_volume = nil }
local THUNDER_FILES = {
    "Effects/mixkit-big-thunder-rumble-1297.wav",
    "Effects/mixkit-distant-thunder-storm-explosion-1292.wav",
    "Effects/mixkit-mid-strength-single-thunder-1298.wav",
}

local function update_weather_audio(now, in_battle, weather_name)
    local enabled = setting("weather_audio", true) == true
    local rain_volume = clamp(setting("rain_volume", 100), 0, 100) / 100.0
    local precipitation = weather_name == "storm"
    if not in_battle or not enabled then
        if audio_state.weather ~= nil then
            bt3.audio_stop()
            audio_state.weather = nil
            audio_state.next_thunder = nil
            audio_state.rain_volume = nil
        end
        return
    end

    -- Both rain and storm use the same continuous rain loop. Restart it only
    -- when the weather or the user's volume setting changes.
    if weather_name ~= audio_state.weather or
        (precipitation and rain_volume ~= audio_state.rain_volume) then
        bt3.audio_stop("rain")
        bt3.audio_stop("storm")
        bt3.audio_stop("thunder1")
        bt3.audio_stop("thunder2")
        bt3.audio_stop("thunder3")
        audio_state.weather = weather_name
        audio_state.rain_volume = rain_volume
        audio_state.next_thunder = nil

        if precipitation and rain_volume > 0.0 then
            if not bt3.audio("rain", "Effects/mixkit-forest-rain-loop-1225.wav", true, rain_volume) then
                log("could not start rain ambience")
            end
        end
        if weather_name == "storm" and type(now) == "number" then
            audio_state.next_thunder = now + 8.0 + math.random() * 8.0
        end
    end

    if weather_name == "storm" and type(now) == "number"
        and audio_state.next_thunder ~= nil and now >= audio_state.next_thunder then
        local index = math.random(1, #THUNDER_FILES)
        local id = "thunder" .. tostring(math.random(1, 3))
        if not bt3.audio(id, THUNDER_FILES[index], false, 0.70) then
            log("could not play thunder effect")
        end
        audio_state.next_thunder = now + 9.0 + math.random() * 10.0
    end
end

local function update_lightning(state, now, weather_name)
    if not CONFIG.lightning.enabled
        or not setting("lightning_enabled", true)
        or weather_name ~= "storm"
        or type(now) ~= "number" then
        state.next_at = nil
        state.started_at = nil
        return 0.0, false
    end

    if state.next_at == nil then
        state.next_at = now + CONFIG.lightning.min_interval
            + math.random() * (CONFIG.lightning.max_interval - CONFIG.lightning.min_interval)
    end

    if state.started_at == nil and now >= state.next_at then
        state.started_at = now
        state.duration = CONFIG.lightning.min_duration
            + math.random() * (CONFIG.lightning.max_duration - CONFIG.lightning.min_duration)
        state.peak = 0.78 + math.random() * 0.22
        return state.peak, true
    end

    if state.started_at ~= nil then
        local elapsed = now - state.started_at
        if elapsed >= state.duration then
            state.started_at = nil
            state.next_at = now + CONFIG.lightning.min_interval
                + math.random() * (CONFIG.lightning.max_interval - CONFIG.lightning.min_interval)
            return 0.0, false
        end
        local fade = 1.0 - clamp(elapsed / state.duration, 0.0, 1.0)
        return state.peak * fade * fade, false
    end

    return 0.0, false
end

return {
    name = "Dragon Environment",
    version = "0.3.4",
    author = "DragonLR community",
    description = "Battle-only day/night lighting, dynamic weather, native 3D rain control, storm ambience, thunder and lightning.",

    settings = {
        { id = "freeze_environment", label = "Freeze time and weather", type = "toggle", default = false,
          tip = "Keeps the current time and weather fixed until you turn this off." },
        { id = "control_mode", label = "Time and weather control", type = "choice",
          choices = { "Dynamic", "Manual" }, default = 1,
          tip = "Dynamic changes the environment automatically. Manual lets you choose the hour and weather." },
        { id = "manual_hour", label = "Manual time (hour)", type = "slider", min = 0, max = 23.75, step = 0.25, default = 8,
          tip = "Set the time from 00:00 to 23:45. Used in Manual mode." },
        { id = "manual_weather", label = "Manual weather", type = "choice",
          choices = { "Sunny", "Partly cloudy", "Cloudy", "Storm", "Fog", "Snow" }, default = 1,
          tip = "Choose the weather independently from the time. Used in Manual mode." },
        { id = "day_night", label = "3D day/night lighting", type = "toggle", default = true },
        { id = "weather_enabled", label = "Weather fog response", type = "toggle", default = true },
        { id = "weather_audio", label = "Storm ambience and thunder audio", type = "toggle", default = true,
          tip = "Rain ambience and thunder play only during storms." },
        { id = "rain_volume", label = "Storm rain ambience volume", type = "slider", min = 0, max = 100, step = 5, default = 100,
          tip = "Adjusts the rain loop volume during storms." },
        { id = "lightning_enabled", label = "Storm lightning flashes", type = "toggle", default = true },

        { id = "rain_particles", label = "Native 3D rain particles", type = "toggle", default = true,
          tip = "Controls BT3 native rain. Other stages can use it after you have visited Ruined Earth once; no extra particle system is created." },
        { id = "snow_particles", label = "3D snow particles", type = "toggle", default = true,
          tip = "Falling snow in the stage. Disable independently from glass effects." },
        { id = "rain_glass_drops", label = "Rain drops on camera glass", type = "toggle", default = true,
          tip = "Sparse animated drops on the camera glass." },
        { id = "snow_glass_flakes", label = "Snow on camera glass", type = "toggle", default = false,
          tip = "A small number of snowflakes briefly stick to the camera glass." },
        { id = "weather_particle_quality", label = "Weather particle quality", type = "slider", min = 25, max = 100, step = 5, default = 100,
          tip = "Limits the number of weather particles for lower-powered devices." },
        { id = "cycle_minutes", label = "Day cycle (minutes)", type = "slider", min = 1, max = 240, step = 1, default = 5 },
        { id = "visual_strength", label = "Environment strength", type = "slider", min = 0, max = 100, step = 5, default = 70 },
    },

    on_frame = function(game)
        local now = type(game) == "table" and game.time or nil
        local in_battle = type(game) == "table" and game.battle == true
        local current_stage = type(game) == "table" and type(game.stage) == "number"
            and math.floor(game.stage) or nil
        if in_battle and current_stage ~= nil then
            if current_stage ~= previous_stage then
                log(string.format("stage detected: id=0x%02X (%d)", current_stage, current_stage))
                previous_stage = current_stage
            end
        elseif not in_battle then
            previous_stage = nil
        end
        local excluded_stage = in_battle and current_stage == RUINED_EARTH_STAGE
        local environment_battle = in_battle and not excluded_stage
        local panels_battle = type(game) == "table" and game.battle_panels == true
        local fighters_battle = type(game) == "table" and game.battle_fighters == true

        -- The settings panel exposes time and weather independently. Keep the automatic
        -- simulation intact in Dynamic mode; Manual mode pins each selected value.
        local frozen = setting("freeze_environment", false) == true
        CONFIG.mode = setting("control_mode", 1) == 2 and "manual" or "dynamic"
        if frozen then
            -- Freeze the current snapshot: discard elapsed wall time so unfreezing
            -- never causes a jump, and stop weather rolls and storm flashes.
            clock.last_time = now
            lightning.next_at = nil
            lightning.started_at = nil
        elseif CONFIG.mode == "manual" then
            clock.hour = valid_hour(setting("manual_hour", CONFIG.start_hour))
            local selected_weather = WEATHER_ORDER[math.floor(clamp(setting("manual_weather", 1), 1, #WEATHER_ORDER))]
            if selected_weather and selected_weather ~= weather.current and weather.transition == nil then
                begin_weather_transition(weather, selected_weather, now)
            end
            lightning.next_at = nil
            lightning.started_at = nil
        else
            update_clock(clock, now, environment_battle)
        end

        if in_battle ~= previous_battle then
            if in_battle then
                log("battle gate active (panels=true, fighters=true); environment clock started")
            else
                log("battle gate inactive (panels=" .. tostring(panels_battle)
                    .. ", fighters=" .. tostring(fighters_battle) .. ")")
            end
            previous_battle = in_battle
        end
        if excluded_stage ~= previous_excluded_stage then
            if excluded_stage then
                log("Ruined Earth detected; native sky and thunder remain; Dragon Environment controls native 3D rain")
            elseif previous_excluded_stage then
                log("left Ruined Earth; Dragon Environment resumed")
            end
            previous_excluded_stage = excluded_stage
        end

        if environment_battle and not started then
            log("started at " .. format_time(clock.hour) .. "; weather: " .. weather.current)
            started = true
        end

        local phase = time_phase(clock.hour)
        if phase ~= previous_phase then
            previous_phase = phase
            log("time: " .. format_time(clock.hour) .. " (" .. phase .. ")")
        end

        local changed = not frozen and in_battle
            and update_weather(weather, clock.elapsed_hours) or nil
        if changed then begin_weather_transition(weather, changed, now) end

        local weather_scale, completed_weather
        if not frozen and in_battle then
            weather_scale, completed_weather = update_weather_transition(weather, now)
        elseif weather.transition ~= nil then
            weather_scale = weather.transition.scale or 1.0
            if type(now) == "number" then weather.transition.started_at = now end
        else
            weather_scale = 1.0
        end
        if completed_weather then
            log("weather transition completed: " .. WEATHER_LABELS[completed_weather])
        end

        local flash, flash_started = 0.0, false
        if not frozen and environment_battle then
            flash, flash_started = update_lightning(lightning, now, weather.current)
        else
            lightning.next_at = nil
            lightning.started_at = nil
        end
        if flash_started then log("lightning flash") end
        update_weather_audio(now, environment_battle, weather.current)

        if bt3 and bt3.environment then
            local environment = native_environment_state(
                clock.hour, phase, weather.current, environment_battle, flash, weather_scale
            )
            -- Ruined Earth owns the game's original 3D rain task. Keep its
            -- native sky and thunder untouched, but let this mod switch only
            -- that existing rain task according to the selected weather.
            environment.native_rain_control = in_battle
            environment.native_rain_intensity = in_battle and weather.current == "storm"
                and setting("weather_enabled", CONFIG.weather.enabled) == true
                and setting("rain_particles", true) == true and weather_scale or 0.0
            environment.native_rain_enabled = environment.native_rain_intensity > 0.0
            local accepted = bt3.environment(environment)
            if not accepted and not publish_failed then
                log("native environment publication was rejected")
                publish_failed = true
            elseif accepted then
                publish_failed = false
            end
        elseif not publish_failed then
            log("native bt3.environment API is unavailable")
            publish_failed = true
        end
    end,

}
