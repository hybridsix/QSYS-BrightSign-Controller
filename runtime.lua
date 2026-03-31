-- =============================================================
-- runtime.lua -- BrightSign Controller
-- Author: Michael King
--
-- This file contains every line of code that runs on a live
-- Q-SYS Core. It is included inside the "if Controls then"
-- guard in plugin.lua, so none of this executes during design-
-- time evaluation.
--
-- Two communication paths to the BrightSign player:
--
--   1. HTTPS / DWS (Diagnostic Web Server)
--      Used for status polling and device commands. The DWS
--      sits at https://<ip>:<port>/api/v1/ and requires HTTP
--      Digest authentication (username is always "admin").
--      We hit three endpoints on each poll cycle:
--        GET  /health/              -> heartbeat
--        GET  /info/                -> model, serial, uptime, IP
--        GET  /video/hdmi/output/0/ -> HDMI power save state
--      And two on-demand:
--        PUT  /control/reboot/            -> restart the player
--        PUT  /video/hdmi/output/0/       -> toggle power save
--
--   2. UDP variable messaging
--      BrightSign presentations can listen for incoming UDP
--      packets that set variables in the running presentation.
--      Format: "varname:value" for a single variable, or
--      "var1:val1!!var2:val2" to batch multiple in one packet.
--      The dest port is configured on the BrightSign side in
--      Presentation Settings > Interactive > Networking.
-- =============================================================


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- CONFIGURATION
-- Grab all property values once at plugin start. These don't
-- change at runtime (properties are locked when the design is
-- pushed to the Core), so there's no need to re-read them.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

local host         = Properties["Hostname or IP"].Value
local dwsPassword  = Properties["DWS Password"].Value
local httpsPort    = Properties["HTTPS Port"].Value
local udpPort      = Properties["UDP Destination Port"].Value
local pollInterval = Properties["Poll Interval (s)"].Value

-- When the player goes unreachable for more than OFFLINE_COOLDOWN
-- seconds, we ease off to OFFLINE_POLL_INTERVAL to avoid hammering
-- a dead endpoint. Normal cadence resumes as soon as it comes back.
local OFFLINE_POLL_INTERVAL = 60
local OFFLINE_COOLDOWN      = 120

-- Assemble the base URL once. Every DWS call appends a path to this.
local baseUrl = string.format("https://%s:%d/api/v1", host, httpsPort)

-- Bookkeeping for the adaptive poll slowdown
local offlineSince = nil
local slowPolling  = false

-- Tracks when we sent the reboot command. The poll loop uses this
-- to tolerate a window of failed health checks without panicking.
local rebootingSince = nil


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- LOGGING
-- Quick debug printer that tags every line so you can filter
-- the Core log for "[BrightSign]" output.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

local function dbg(dir, msg)
  print("[BrightSign][" .. dir .. "] " .. msg)
end


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- STATE MACHINE
--
-- Three possible states:
--   OFFLINE    Player isn't responding (or we haven't tried yet)
--   REBOOTING  We told it to reboot; expect silence for a bit
--   ONLINE     Last health check came back 200 OK
--
-- SetState() is the single choke point for all transitions.
-- It updates the status LED, text, and color, and clears stale
-- data when going offline.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

local State = ""  -- starts blank so the first SetState always fires

local function SetState(newState)
  if State == newState then return end
  State = newState

  print("[BrightSign] State -> " .. newState)

  if newState == "ONLINE" then
    Controls.OnlineStatus.Boolean = true
    Controls.StatusText.String    = "Online"
    Controls.StatusText.Color     = "#00B400"
    offlineSince = nil
    slowPolling  = false

  elseif newState == "REBOOTING" then
    Controls.OnlineStatus.Boolean = false
    Controls.StatusText.String    = "Rebooting..."
    Controls.StatusText.Color     = "#C88200"
    rebootingSince = os.time()
    offlineSince   = nil
    slowPolling    = false

  else  -- OFFLINE
    Controls.OnlineStatus.Boolean = false
    Controls.StatusText.String    = "Offline"
    Controls.StatusText.Color     = "#B40000"
    offlineSince = os.time()
    -- Wipe the info fields so nobody thinks the stale data is current
    Controls.DeviceModel.String     = ""
    Controls.SerialNumber.String    = ""
    Controls.FirmwareVersion.String = ""
    Controls.Uptime.String          = ""
    Controls.IPAddress.String       = ""
  end
end


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- HTTP DIGEST AUTHENTICATION
--
-- The BrightSign Local DWS requires digest auth for everything.
-- Q-SYS HttpClient doesn't handle digest natively, so we roll
-- our own handshake:
--
--   (1) Fire the request unauthenticated
--   (2) Get back a 401 with a WWW-Authenticate header
--   (3) Parse realm, nonce, qop, opaque out of that header
--   (4) Compute an MD5 digest response per RFC 2617
--   (5) Resend the request with the Authorization header
--
-- After the first successful exchange we cache the server's
-- nonce and reuse it for subsequent requests (incrementing nc).
-- If the server ever rejects the cached nonce we'll get another
-- 401, clear the cache, and start over.
--
-- Crypto.Digest("md5", data) is a Q-SYS built-in that returns
-- a hex string. Should always be available on a real Core.
--
-- TLS certificate verification: BrightSign uses a self-signed
-- cert by default. HttpClient on a Q-SYS Core does not enforce
-- cert validation for internal-network connections, so this
-- works without any special handling.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

local digestNc = 0  -- nonce counter, incremented per-request

local function md5hex(data)
  if Crypto and Crypto.Digest then
    return Crypto.Digest("md5", data)
  end
  -- Should never happen on a real Core, but just in case
  print("[BrightSign] WARNING: Crypto.Digest unavailable - digest auth won't work")
  return ""
end

-- Pull the relevant fields out of the WWW-Authenticate header.
-- Example header value:
--   Digest realm="BrightSign", nonce="abc123", qop="auth"
local function parseWwwAuthenticate(header)
  local result = {}
  result.realm  = header:match('realm="([^"]*)"')
  result.nonce  = header:match('nonce="([^"]*)"')
  result.qop    = header:match('qop="([^"]*)"')
  result.opaque = header:match('opaque="([^"]*)"')
  return result
end

-- Construct the Authorization: Digest ... header value per RFC 2617.
local function buildDigestAuth(method, uri, auth)
  digestNc = digestNc + 1
  local nc = string.format("%08x", digestNc)

  -- Client nonce - we just hash a timestamp + random number. Not
  -- cryptographically rigorous, but fine for a device on a LAN.
  local cnonce = md5hex(tostring(os.time()) .. tostring(math.random(100000, 999999)))

  local ha1 = md5hex("admin:" .. (auth.realm or "") .. ":" .. dwsPassword)
  local ha2 = md5hex(method .. ":" .. uri)

  local response
  if auth.qop and auth.qop:match("auth") then
    response = md5hex(ha1 .. ":" .. auth.nonce .. ":" .. nc .. ":" .. cnonce .. ":auth:" .. ha2)
  else
    -- Fallback for servers that don't advertise qop
    response = md5hex(ha1 .. ":" .. auth.nonce .. ":" .. ha2)
  end

  local parts = {
    'Digest username="admin"',
    'realm="' .. (auth.realm or "") .. '"',
    'nonce="' .. (auth.nonce or "") .. '"',
    'uri="' .. uri .. '"',
    'response="' .. response .. '"',
    'nc=' .. nc,
    'cnonce="' .. cnonce .. '"',
    'qop=auth'
  }
  if auth.opaque then
    table.insert(parts, 'opaque="' .. auth.opaque .. '"')
  end
  return table.concat(parts, ", ")
end

-- Cached auth params from the most recent 401 challenge. Stays
-- populated until the server rejects it or we clear it on error.
local cachedAuth = nil

-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- dws_request(method, path, body, callback)
--
-- Central function for all DWS API calls. Handles the digest
-- auth dance transparently. `path` should start with a slash,
-- e.g. "/health/". The function prepends /api/v1 automatically.
--
-- callback(code, data, err) fires once the request completes.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
local function dws_request(method, path, body, callback)
  -- Bail out silently if the user left the hostname blank
  if host == "" then return end

  local url = baseUrl .. path
  local uri = "/api/v1" .. path  -- the URI component for digest calculation

  -- Inner helper - makes the actual HTTP call, optionally with auth
  local function doRequest(authHeader)
    local headers = {
      Accept           = "application/json",
      ["Content-Type"] = "application/json"
    }
    if authHeader then
      headers["Authorization"] = authHeader
    end

    HttpClient.Download {
      Url          = url,
      Headers      = headers,
      Method       = method,
      Body         = body,
      Timeout      = 10,
      EventHandler = function(tbl, code, data, err, headers_resp)
        if code == 401 and not authHeader then
          -- First try came back 401 - expected. Parse the challenge
          -- header and retry with credentials.
          local wwwAuth = nil
          if headers_resp then
            wwwAuth = headers_resp["WWW-Authenticate"]
              or headers_resp["www-authenticate"]
          end
          if wwwAuth then
            cachedAuth = parseWwwAuthenticate(wwwAuth)
            local digest = buildDigestAuth(method, uri, cachedAuth)
            doRequest(digest)
          else
            dbg("Rx", method .. " " .. path .. " 401 (no WWW-Authenticate header)")
            if callback then callback(code, data, err) end
          end

        elseif code == 401 and authHeader then
          -- We sent credentials and still got 401. Password is
          -- probably wrong, or the nonce expired mid-flight.
          dbg("Rx", method .. " " .. path .. " 401 (auth rejected - check DWS password)")
          cachedAuth = nil  -- force fresh challenge next time
          if callback then callback(code, data, err) end

        else
          -- Any other response code (200, 500, etc.) just pass through
          if callback then callback(code, data, err) end
        end
      end
    }
  end

  -- If we already have cached auth from a previous exchange, jump
  -- straight to an authenticated request. Otherwise send bare to
  -- kick off the 401 challenge flow.
  if cachedAuth then
    local digest = buildDigestAuth(method, uri, cachedAuth)
    doRequest(digest)
  else
    doRequest(nil)
  end
end


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- UDP SOCKET
-- A single socket opened at startup and reused for the lifetime
-- of the plugin instance. We bind to 0.0.0.0:0 (ephemeral port)
-- because we only send outbound - we never need to receive.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

local udpSocket = UdpSocket.New()
udpSocket:Open("0.0.0.0", 0)

-- Send a single variable update to the BrightSign player.
-- Wire format: "myVariable:someValue"
local function sendUdpVariable(name, value)
  if host == "" then return end
  if name == "" then return end
  local payload = name .. ":" .. value
  udpSocket:Send(host, udpPort, payload)
  dbg("Tx", "UDP -> " .. host .. ":" .. udpPort .. "  " .. payload)
end

-- Gather all populated variable slots and send them in a
-- single batched UDP packet, delimited by "!!".
-- Example: "zone:lobby!!volume:75!!brightness:100"
local function sendAllUdpVariables()
  if host == "" then return end
  local parts = {}
  for i = 1, 8 do
    local name  = Controls["VariableName_" .. i].String
    local value = Controls["VariableValue_" .. i].String
    if name ~= "" then
      table.insert(parts, name .. ":" .. value)
    end
  end
  if #parts == 0 then
    dbg("Tx", "Push All: nothing to send - no variable names configured")
    return
  end
  local payload = table.concat(parts, "!!")
  udpSocket:Send(host, udpPort, payload)
  dbg("Tx", "UDP -> " .. host .. ":" .. udpPort .. "  " .. payload)
end


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- DWS POLLING
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

local pollTimer = Timer.New()

-- Decode a JSON string from the DWS. Q-SYS ships with rapidjson
-- so this should always work; the fallback path is basically
-- "give up gracefully" rather than crashing.
local function parseJson(data)
  if rapidjson and rapidjson.decode then
    local ok, result = pcall(rapidjson.decode, data)
    if ok then return result end
  end
  return nil
end

-- The main poll function. Hits /health/ first as a lightweight
-- heartbeat, then chains /info/ and /video/hdmi/output/0/ to
-- grab display data and the current power-save state.
local function DoPoll()
  if host == "" then return end

  dws_request("GET", "/health/", nil, function(code, data, err)
    -- Wrap the callback body in pcall so a bad response can't
    -- crash the poll loop and leave us timer-less.
    local ok, luaErr = pcall(function()

      if code == 200 and data then
        -- Player is alive
        if State ~= "ONLINE" then SetState("ONLINE") end
        Controls.LastPoll.String = os.date("%Y-%m-%d %H:%M:%S")

        -- Chain: fetch detailed device info
        dws_request("GET", "/info/", nil, function(infoCode, infoData, infoErr)
          if infoCode == 200 and infoData then
            local info = parseJson(infoData)
            if info and info.data and info.data.result then
              local r = info.data.result
              Controls.DeviceModel.String     = r.model or ""
              Controls.SerialNumber.String    = r.serial or ""
              Controls.FirmwareVersion.String = r.fwVersion or ""
              Controls.Uptime.String          = r.uptime or ""
              -- The /info/ response nests network info under either
              -- "ethernet" or "wifi" depending on which interface is
              -- active. We check ethernet first, then wifi.
              local ip = ""
              if r.ethernet and r.ethernet.ipv4 then
                ip = r.ethernet.ipv4.address or ""
              elseif r.wifi and r.wifi.ipv4 then
                ip = r.wifi.ipv4.address or ""
              end
              Controls.IPAddress.String = ip
            end
          end
        end)

        -- Chain: check HDMI power save state
        dws_request("GET", "/video/hdmi/output/0/", nil, function(vidCode, vidData, vidErr)
          if vidCode == 200 and vidData then
            local vid = parseJson(vidData)
            if vid and vid.data and vid.data.result then
              local ps = vid.data.result.powerSave
              if ps ~= nil then
                Controls.HDMIPowerSave.Boolean = ps
              end
            end
          end
        end)

      else
        -- Player didn't answer or returned an error
        if State == "REBOOTING" then
          -- That's fine - we expect silence while it restarts
          dbg("Rx", "Still rebooting... (" .. tostring(err or code) .. ")")
        else
          SetState("OFFLINE")
        end

        if code ~= nil and code ~= 0 then
          dbg("Rx", "Poll failed: HTTP " .. tostring(code))
        else
          dbg("Rx", "Poll failed: " .. tostring(err or "unknown error"))
        end
      end

      -- If we've been stuck in REBOOTING for more than 3 minutes,
      -- something went wrong. Force OFFLINE so the adaptive slow
      -- polling kicks in and the status display reflects reality.
      if State == "REBOOTING" and rebootingSince then
        local elapsed = os.time() - rebootingSince
        if elapsed > 180 then
          print("[BrightSign] Reboot timeout (" .. elapsed .. "s) - forcing OFFLINE")
          SetState("OFFLINE")
        end
      end

    end)  -- pcall
    if not ok then
      print("[BrightSign] ERROR in poll callback: " .. tostring(luaErr))
    end
  end)
end

-- The timer callback uses a "stop, poll, restart" pattern instead
-- of a repeating timer. This way, if the poll or its callbacks
-- throw an error, we still reschedule the next poll. You never
-- end up in a state where polling silently stops.
pollTimer.EventHandler = function()
  pollTimer:Stop()
  local ok, luaErr = pcall(DoPoll)
  if not ok then
    print("[BrightSign] ERROR in DoPoll: " .. tostring(luaErr))
  end

  -- Adaptive backoff: if the player has been offline for a while,
  -- slow down to OFFLINE_POLL_INTERVAL. This keeps the Core from
  -- spending cycles polling a player that's powered off or on a
  -- different VLAN.
  local interval = pollInterval
  if State == "OFFLINE" and offlineSince then
    local elapsed = os.time() - offlineSince
    if elapsed >= OFFLINE_COOLDOWN then
      interval = OFFLINE_POLL_INTERVAL
      if not slowPolling then
        print("[BrightSign] Offline >" .. OFFLINE_COOLDOWN .. "s, slowing poll to " .. OFFLINE_POLL_INTERVAL .. "s")
        slowPolling = true
      end
    end
  end
  pollTimer:Start(interval)
end


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- ONLINE GUARD
-- A bunch of the event handlers only make sense when the player
-- is actually reachable. This helper returns false (and prints
-- a note) if we're not in the ONLINE state.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

local function RequireOnline(label)
  if State ~= "ONLINE" then
    print("[BrightSign] Command ignored (" .. label .. ") - player is " .. State)
    return false
  end
  return true
end


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- CONTROL EVENT HANDLERS
-- Each handler fires when an operator (or external pin) triggers
-- the corresponding control.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

-- Reboot: PUT /api/v1/control/reboot/ with an empty JSON body.
-- Only allowed when the player is ONLINE. On success we switch
-- to REBOOTING state so the poll loop doesn't freak out about
-- failed health checks.
Controls.Reboot.EventHandler = function()
  if not RequireOnline("Reboot") then return end
  dbg("Tx", "Sending REBOOT command")
  dws_request("PUT", "/control/reboot/", "{}", function(code, data, err)
    if code == 200 then
      SetState("REBOOTING")
    else
      print("[BrightSign] Reboot failed: HTTP " .. tostring(code) .. " / " .. tostring(err))
    end
  end)
end

-- HDMI Power Save: reads the toggle state and PUTs it to the
-- video output endpoint. The poll loop will read it back on the
-- next cycle to confirm.
Controls.HDMIPowerSave.EventHandler = function()
  if not RequireOnline("HDMI Power Save") then return end
  local enable = Controls.HDMIPowerSave.Boolean
  dbg("Tx", "Setting HDMI power save: " .. tostring(enable))
  local body = '{"powerSave":' .. (enable and "true" or "false") .. '}'
  dws_request("PUT", "/video/hdmi/output/0/", body, function(code, data, err)
    if code == 200 then
      dbg("Rx", "HDMI power save confirmed: " .. tostring(enable))
    else
      print("[BrightSign] HDMI power save failed: HTTP " .. tostring(code) .. " / " .. tostring(err))
    end
  end)
end

-- Per-slot push buttons. When the operator clicks "Send" next
-- to a variable row, we fire off that single variable over UDP.
-- If the name field is empty we skip it - no point sending an
-- unnamed variable.
for i = 1, 8 do
  Controls["VariablePush_" .. i].EventHandler = function()
    local name  = Controls["VariableName_" .. i].String
    local value = Controls["VariableValue_" .. i].String
    if name == "" then
      print("[BrightSign] Var " .. i .. " push ignored - name is blank")
      return
    end
    sendUdpVariable(name, value)
  end
end

-- Push All: batches every populated slot into one UDP packet
Controls.PushAll.EventHandler = function()
  sendAllUdpVariables()
end


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- SETUP PAGE INITIALIZATION
-- Copies property values into the read-only Setup-page controls
-- so the operator can see the current config at a glance. The
-- password is masked with asterisks for security.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

local function InitSetupControls()
  Controls.CfgPlayerName.String  = Properties["Player Name"].Value
  Controls.CfgHostname.String    = Properties["Hostname or IP"].Value

  -- Mask the password - show asterisks for the length, or a
  -- placeholder if it was never set.
  local pwd = Properties["DWS Password"].Value
  if pwd ~= "" then
    Controls.CfgDwsPassword.String = string.rep("*", #pwd)
  else
    Controls.CfgDwsPassword.String = "(not set)"
  end

  Controls.CfgHttpsPort.Value    = Properties["HTTPS Port"].Value
  Controls.CfgUdpPort.Value      = Properties["UDP Destination Port"].Value
  Controls.CfgPollInterval.Value = Properties["Poll Interval (s)"].Value
end


-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
-- STARTUP SEQUENCE
-- Runs once when the design is pushed to the Core (or when the
-- Core boots). Sets initial state, populates the setup page,
-- and kicks off the polling timer.
-- ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

SetState("OFFLINE")
InitSetupControls()
pollTimer:Start(pollInterval)

print("[BrightSign] Plugin started. Polling " .. (host ~= "" and host or "(no host)") .. " every " .. pollInterval .. "s")
print("[BrightSign] UDP target: " .. host .. ":" .. udpPort)
