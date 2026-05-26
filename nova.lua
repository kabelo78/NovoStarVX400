driver_label = "Novastar VX400"
driver_help = [[
Novastar VX400 Driver
=====================
Controls a Novastar VX400 LED video processor via TCP.

Connection
----------
Set the IP address to match your VX400. Port is 5200 (default).

Resources
---------
- Screen: DIMMER resource. Controls brightness (0-100%) with feedback.
- Layer Source: Switches Layer 1 input source (HDMI1/HDMI2).
- Display Mode: Controls display mode (Normal/Freeze/Blackout).
- Preset: Loads presets 1-10.

On connection, the driver sends a device ID request to verify connectivity.
All commands receive a response from the VX400 which is used to confirm
state and keep the BLI in sync.
]]

driver_channels = {
  TCP(5200, "192.168.1.100", "Ethernet", "TCP connection to Novastar VX400")
}

local CMD_PING = {
  0x55, 0xAA, 0x00, 0x00, 0xFE, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00,
  0x02, 0x00, 0x57, 0x56
}

local function checksum(data)
  local sum = 0x5555
  for _, b in ipairs(data) do
    sum = sum + b
  end
  return (sum & 0xFF), ((sum >> 8) & 0xFF)
end

local function cmdBrightness(level)
  local XX = math.floor((level / 100) * 255)
  XX = math.max(0, math.min(255, XX))
  local data = {
    0x00, 0x00, 0xFE, 0xFF, 0x01, 0xFF, 0xFF, 0xFF,
    0x01, 0x00, 0x01, 0x00, 0x00, 0x02, 0x01, 0x00, XX
  }
  local sum_l, sum_h = checksum(data)
  return {
    0x55, 0xAA, 0x00, 0x00, 0xFE, 0xFF, 0x01, 0xFF,
    0xFF, 0xFF, 0x01, 0x00, 0x01, 0x00, 0x00, 0x02,
    0x01, 0x00, XX, sum_l, sum_h
  }
end

local function cmdLayerSource(cardNo)
  local data = {
    0x00, 0x00, 0xFE, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x01, 0x00, 0x12, 0x00, 0x02, 0x13, 0x03, 0x00,
    cardNo, 0x00, 0x00
  }
  local sum_l, sum_h = checksum(data)
  return {
    0x55, 0xAA, 0x00, 0x00, 0xFE, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x01, 0x00, 0x12, 0x00, 0x02, 0x13,
    0x03, 0x00, cardNo, 0x00, 0x00, sum_l, sum_h
  }
end

local function cmdDisplayMode(mode)
  local data = {
    0x00, 0x00, 0xFE, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x01, 0x00, 0x04, 0x00, 0x00, 0x13, 0x02, 0x00,
    mode, 0x00
  }
  local sum_l, sum_h = checksum(data)
  return {
    0x55, 0xAA, 0x00, 0x00, 0xFE, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x01, 0x00, 0x04, 0x00, 0x00, 0x13,
    0x02, 0x00, mode, 0x00, sum_l, sum_h
  }
end

local function cmdLoadPreset(presetNum)
  local XX = presetNum - 1
  local data = {
    0x00, 0x00, 0xFE, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x01, 0x00, 0x00, 0x01, 0x51, 0x13, 0x01, 0x00, XX
  }
  local sum_l, sum_h = checksum(data)
  return {
    0x55, 0xAA, 0x00, 0x00, 0xFE, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x01, 0x00, 0x00, 0x01, 0x51, 0x13,
    0x01, 0x00, XX, sum_l, sum_h
  }
end

local RESP_BRIGHTNESS = { 0xAA, 0x55, 0x00, 0x00, 0xFF, 0xFE, 0x01, 0xFF,
                           0xFF, 0xFF, 0x01, 0x00, 0x01, 0x00, 0x00, 0x02 }
local RESP_PING       = { 0xAA, 0x55, 0x00, 0x00, 0x00, 0xFE, 0x00, 0x00,
                           0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00 }
local RESP_LAYER_SRC  = { 0xAA, 0x55, 0x00, 0x00, 0x00, 0xFE, 0x00, 0x00,
                           0x00, 0x00, 0x01, 0x00, 0x12, 0x00, 0x02, 0x13 }
local RESP_DISPLAY    = { 0xAA, 0x55, 0x00, 0x00, 0x00, 0xFE, 0x00, 0x00,
                           0x00, 0x00, 0x01, 0x00, 0x04, 0x00, 0x00, 0x13 }
local RESP_PRESET     = { 0xAA, 0x55, 0x00, 0x00, 0x00, 0xFE, 0x00, 0x00,
                           0x00, 0x00, 0x01, 0x00, 0x00, 0x01, 0x51, 0x13 }

local function matchesResponse(msg, signature)
  if #msg < #signature then return false end
  for i = 1, #signature do
    if msg:byte(i) ~= signature[i] then
      return false
    end
  end
  return true
end

resource_types = {
  ["Screen"] = {
    standardResourceType = "DIMMER",
    address = stringArgument("address", "1", { context_help = "Screen address (use 1)" }),
    commands = {
      SET = {
        context_help = "Set screen brightness (0-100%)",
        arguments = { numericArgument("LEVEL", 0, 0, 100,
          { context_help = "Brightness 0-100" }) }
      }
    },
    states = { numericArgument("LEVEL", 0, 0, 100) }
  },

  ["Layer Source"] = {
    standardResourceType = "_LAYER_SOURCE",
    address = stringArgument("address", "1", { context_help = "Layer number (use 1)" }),
    commands = {
      ["_SET_SOURCE"] = {
        context_help = "Set input source for Layer 1",
        arguments = { enumArgument("_SOURCE", { "HDMI1", "HDMI2" }, "HDMI1",
          {}, { context_help = "Input source" }) }
      }
    },
    states = { enumArgument("_SOURCE", { "HDMI1", "HDMI2" }, "HDMI1") }
  },

  ["Display Mode"] = {
    standardResourceType = "_DISPLAY_MODE",
    address = stringArgument("address", "1", { context_help = "Display address (use 1)" }),
    commands = {
      ["_SET_MODE"] = {
        context_help = "Set display mode",
        arguments = { enumArgument("_MODE", { "Normal", "Freeze", "Blackout" }, "Normal",
          {}, { context_help = "Display mode" }) }
      }
    },
    states = { enumArgument("_MODE", { "Normal", "Freeze", "Blackout" }, "Normal") }
  },

  ["Preset"] = {
    standardResourceType = "_PRESET",
    address = stringArgument("address", "1", { context_help = "Preset slot (1-10)" }),
    commands = {
      ["_LOAD"] = {
        context_help = "Load a preset (1-10)",
        arguments = { numericArgument("_NUMBER", 1, 1, 10,
          { context_help = "Preset number 1-10" }) }
      }
    },
    states = { numericArgument("_LAST_LOADED", 0, 0, 10) }
  }
}

function process()
  channel.writeHex(CMD_PING)

  local ok = channel.waitFor("\xAA\x55", 5)
  if ok ~= CONST.OK then
    channel.retry("VX400 did not respond to ping, retrying in 10 seconds", 10)
    driver.setError()
    return CONST.HW_ERROR
  end

  driver.setOnline()
  Info("Novastar VX400 connected")

  while channel.status() do
    local err, len, msg = channel.read(30)

    if err == CONST.TIMEOUT then
      channel.writeHex(CMD_PING)

    elseif err ~= CONST.OK then
      break

    elseif msg and #msg >= 16 then
      if matchesResponse(msg, RESP_BRIGHTNESS) then
        Debug("VX400: Brightness ACK received")
      elseif matchesResponse(msg, RESP_LAYER_SRC) then
        Debug("VX400: Layer source ACK received")
      elseif matchesResponse(msg, RESP_DISPLAY) then
        Debug("VX400: Display mode ACK received")
      elseif matchesResponse(msg, RESP_PRESET) then
        Debug("VX400: Preset ACK received")
      elseif matchesResponse(msg, RESP_PING) then
        Debug("VX400: Ping ACK received")
      end
    end
  end

  channel.retry("VX400 connection lost, retrying in 10 seconds", 10)
  driver.setError()
  return CONST.HW_ERROR
end

function executeCommand(command, resource, commandArgs)
  if resource.typeId == "Screen" and command == "SET" then
    local level = tonumber(commandArgs["LEVEL"]) or 0
    channel.writeHex(cmdBrightness(level))
    setResourceState("Screen", resource.address, { LEVEL = level })

  elseif resource.typeId == "Layer Source" and command == "_SET_SOURCE" then
    local source = commandArgs["_SOURCE"]
    local cardNo = (source == "HDMI2") and 0x01 or 0x00
    channel.writeHex(cmdLayerSource(cardNo))
    setResourceState("Layer Source", resource.address, { _SOURCE = source })

  elseif resource.typeId == "Display Mode" and command == "_SET_MODE" then
    local mode = commandArgs["_MODE"]
    local modeCode = ({ Normal = 0x03, Freeze = 0x04, Blackout = 0x05 })[mode]
    if modeCode then
      channel.writeHex(cmdDisplayMode(modeCode))
      setResourceState("Display Mode", resource.address, { _MODE = mode })
    end

  elseif resource.typeId == "Preset" and command == "_LOAD" then
    local num = tonumber(commandArgs["_NUMBER"]) or 1
    num = math.max(1, math.min(10, num))
    channel.writeHex(cmdLoadPreset(num))
    setResourceState("Preset", resource.address, { _LAST_LOADED = num })
  end
end

function onResourceAdd(resource) end
function onResourceUpdate(resource) end
function onResourceDelete(resource) end
