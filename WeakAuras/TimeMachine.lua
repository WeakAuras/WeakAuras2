---@type string
local AddonName = ...
---@class Private
local Private = select(2, ...)

Private.Features:Register({
  id = "undo",
  autoEnable = {"dev", "pr", "alpha"},
  enabled = true,
  persist = true,
})

---@class TimeMachine
local TimeMachine = {
  ---@type change
  next = {
    forward = {},
    backward = {}
  },
  transaction = false,
  ---@type change[]
  changes = {},
  ---@type table<actionType, Action>
  actions = {},
  ---@type table<string, {idempotent: boolean, globalIdempotent: boolean, func: function}>
  effects = {},
  index = 0,
  sub = Private.CreateSubscribableObject(),
}

Private.TimeMachine = TimeMachine

---@alias keyPath key | (key)[]
---@alias Actor fun(data: table, path: keyPath, payload: any)
---@alias Inverter fun(data: table, path: keyPath, payload?: any): actionType, keyPath, any
---@alias actionType string
---@alias effectType string

---@class Action
---@field actor Actor
---@field inverter Inverter
---@field autoEffects? effectType[]

---@class actionRecord
---@field uid? uid
---@field actionType actionType
---@field path? keyPath
---@field payload any
---@field effects? effectType[]
---@field suppressAutoEffects? table<effectType, boolean>
---@field invertRecord? actionRecord? -- Link to the invertRecord, if that invertRecord needs to be filled

---@class change
---@field forward actionRecord[]
---@field backward actionRecord[]

---@param data table
---@param path keyPath
---@return table, key
local function resolveKey(data, path)
  if type(path) ~= 'table' then
    return data, path
  end
  local tbl = data
  local i = 1
  while i < #path do
    if tbl[path[i]] == nil then
      tbl[path[i]] = {}
    elseif type(tbl[path[i]]) ~= 'table' then
      error("Path is not valid: " .. table.concat(path, '.') .. " at " .. path[i])
    end
    tbl = tbl[path[i]]
    i = i + 1
  end
  return tbl, path[#path]
end

---@param data table
---@param path keyPath
---@return table, number
local function findFirstNonTable(data, path)
  if type(path) ~= 'table' then
    return data, 0
  end
  local tbl = data
  local i = 1
  while i < #path do
    if type(tbl[path[i]]) ~= 'table' then
      return tbl, i
    end
    tbl = tbl[path[i]]
    i = i + 1
  end
  return tbl, i
end

---@param value any
---@param path key[]
---@param i number index of the last key that is not wrapped
---@return any
local function wrapValue(value, path, i)
  for j = #path, i + 1, -1 do
    value = {[path[j]] = value}
  end
  return value
end

local function copy(tbl, key)
  if type(tbl[key]) == "table" then
    return CopyTable(tbl[key])
  else
    return tbl[key]
  end
end

---@type fun(self: self, tag: effectType, func: fun(uid:uid, data: auraData), priority: number, idempotent?: boolean, globalIdempotent?: boolean)
function TimeMachine:RegisterEffect(tag, func, priority, idempotent, globalIdempotent)
  if self.effects[tag] then
    error("Effect already registered: " .. tag)
  end
  if globalIdempotent and not idempotent then
    error("Global Idempotent Effect must be idempotent for effect: " .. tag)
  end
  self.effects[tag] = {
    idempotent = idempotent and true or false,
    globalIdempotent = globalIdempotent and true or false,
    func = func,
    priority = priority
  }
end

-- Auto Effect on all actions (except none)
TimeMachine:RegisterEffect("add", function(uid, data)
  Private.Add(data)
end, 1, true)

-- Auto Effect on all actions (except none)
TimeMachine:RegisterEffect("options_cu", function(uid, data)
  if WeakAuras.IsOptionsOpen() then
    WeakAuras.ClearOptions(data.id)
  end
end, 2, true)

-- Special Effect added on specific changes for ScanForLoads
TimeMachine:RegisterEffect("load", function(uid, data)
   Private.ScanForLoads({[data.id] = true}, true);
end, 3, true)

-- Special Effect added on specifc changes for SortDisplayButtons
TimeMachine:RegisterEffect("sortDisplayButtons", function()
  if WeakAuras.IsOptionsOpen() then
    Private.callbacks:Fire("SortDisplayButtons")
  end
end, 4, true, true)

TimeMachine:RegisterEffect("updateThumbnail", function(uid, data)
  WeakAuras.UpdateThumbnail(Private.GetDataByUID(uid))
end, 5, true)

TimeMachine.sub:AddSubscriber("Step", {
  Step = function()
    if WeakAuras.IsOptionsOpen() then
      WeakAuras.ClearAndUpdateOptions()
    end
  end
  })

---@type fun(self: self, actionType: actionType, action: Actor<any>, inverter: Inverter<any, any>, autoEffects?: effectType[])
function TimeMachine:RegisterAction(actionType, actor, inverter, autoEffects)
  if self.actions[actionType] then
    error("Action already registered: " .. actionType)
  end
  self.actions[actionType] = {
    actor = actor,
    inverter = inverter,
    autoEffects = autoEffects,
  }
end
TimeMachine:RegisterAction("none",
  function(_data, _path)
  end,
  function(_data, path)
    return 'none', path, nil
  end
)

TimeMachine:RegisterAction("set",
  function(data, path, value)
    local tbl, key = resolveKey(data, path)
    tbl[key] = value
  end,
  function(data, path)
    local tbl, i = findFirstNonTable(data, path)
    return 'set', {unpack(path, 1, i)}, copy(tbl, path[i])
  end,
  {"add", "options_cu"}
)

TimeMachine:RegisterAction("setForceTables",
  function(data, path, value)
    local tbl, i = findFirstNonTable(data, path)
    value = wrapValue(value, path, i)
    tbl[path[i]] = value
  end,
  function(data, path)
    local tbl, i = findFirstNonTable(data, path)
    return 'set', {unpack(path, 1, i)}, copy(tbl, path[i])
  end,
  {"add", "options_cu"}
)

TimeMachine:RegisterAction("setmany",
  function(data, path, values)
    local tbl, key = resolveKey(data, path)
    for k, v in pairs(values) do
      tbl[key][k] = v
    end
  end,
  function(data, path, values)
    local tbl, key = resolveKey(data, path)
    local inverse = {}
    for k, v in pairs(values) do
      inverse[k] = copy(tbl[key], k)
    end
    return 'setmany', path, inverse
  end,
  {"add", "options_cu"}
)

TimeMachine:RegisterAction("insert",
  function(data, path, payload)
    local tbl, key = resolveKey(data, path)
    if payload.index == nil then
      table.insert(tbl[key], payload.value)
    else
      table.insert(tbl[key], payload.index, payload.value)
    end
  end,
  function(data, path, payload)
    return 'remove', path, payload.index
  end,
  {"add", "options_cu"}
)

TimeMachine:RegisterAction("remove",
  function(data, path, payload)
    local tbl, key = resolveKey(data, path)
    if payload == nil then
      table.remove(tbl[key])
    else
      table.remove(tbl[key], payload)
    end
  end,
  function(data, path, payload)
    local tbl, key = resolveKey(data, path)
    return 'insert', path, {index = payload, value = copy(tbl[key], payload or #tbl[key])}
  end,
  {"add", "options_cu"}
)

TimeMachine:RegisterAction("removeForceTables",
  function(data, path, payload)
    local tbl, i = findFirstNonTable(data, path)
    if i ~= #path or type(tbl[path[i]]) ~= "table" then
      payload = wrapValue({}, path, i)
      tbl[path[i]] = payload
    else
      local tbl, key = resolveKey(data, path)
      if payload == nil then
        table.remove(tbl[key])
      else
        table.remove(tbl[key], payload)
      end
    end
  end,
  function(data, path, payload)
    local tbl, i = findFirstNonTable(data, path)
    if i ~= #path or type(tbl[path[i]]) ~= "table" then
      return 'set', {unpack(path, 1, i)}, copy(tbl, path[i])
    else
      local tbl, key = resolveKey(data, path)
      return 'insert', path, {index = payload, value = copy(tbl[key], payload or #tbl[key])}
    end
  end,
  {"add", "options_cu"}
)

TimeMachine:RegisterAction("swap",
  function(data, path, payload)
    local tbl, key = resolveKey(data, path)
    tbl[key][payload[1]], tbl[key][payload[2]] = tbl[key][payload[2]], tbl[key][payload[1]]
  end,
  function(data, path, payload)
    return 'swap', path, {payload[2], payload[1]}
  end,
  {"add", "options_cu"}
)

TimeMachine:RegisterAction("move",
  function(data, path, payload)
    local tbl, key = resolveKey(data, path)
    local value = table.remove(tbl, payload[1])
    table.insert(tbl[key], payload[2], value)
  end,
  function(data, path, payload)
    return 'move', path, {payload[2], payload[1]}
  end,
  {"add", "options_cu"}
)

TimeMachine:RegisterAction("collapseSet",
  function(data, path, payload)
    Private.SetCollapsed(payload.id, payload.namespace, payload.path, payload.value)
  end,
  function(data, path, payload)
    local newPayload = CopyTable(payload)
    -- CopyTable makes a deep copy, but id can be a magic table value that needs to keep its magic value
    newPayload.id = payload.id
    newPayload.value = Private.IsCollapsed(payload.id, payload.namespace, payload.path)
    return 'collapseSet', path, newPayload
  end,
  {}
)

TimeMachine:RegisterAction("collapseInsert",
  function(data, path, payload)
    Private.InsertCollapsed(payload.id, payload.namespace, payload.path, payload.value)
  end,
  function(data, path, payload)
    local newPayload = CopyTable(payload)
    -- CopyTable makes a deep copy, but id can be a magic table value that needs to keep its magic value
    newPayload.id = payload.id
    return 'collapseRemove', path, newPayload
  end,
  {}
)

TimeMachine:RegisterAction("collapseRemove",
  function(data, path, payload)
    Private.RemoveCollapsed(payload.id, payload.namespace, payload.path)
  end,
  function(data, path, payload)
    local newPayload = CopyTable(payload)
    -- CopyTable makes a deep copy, but id can be a magic table value that needs to keep its magic value
    newPayload.id = payload.id
    newPayload.value = Private.IsCollapsed(payload.id, payload.namespace, payload.path)
    return 'collapseInsert', path, newPayload
  end,
  {}
)

TimeMachine:RegisterAction("collapseMoveDown",
  function(data, path, payload)
    Private.MoveCollapseDataDown(payload.id, payload.namespace, payload.path)
  end,
  function(data, path, payload)
    local newPayload = CopyTable(payload)
    -- CopyTable makes a deep copy, but id can be a magic table value that needs to keep its magic value
    newPayload.id = payload.id
    return 'collapseMoveDown', path, newPayload
  end,
  {}
)

TimeMachine:RegisterAction("collapseMoveUp",
  function(data, path, payload)
    Private.MoveCollapseDataUp(payload.id, payload.namespace, payload.path)
  end,
  function(data, path, payload)
    local newPayload = CopyTable(payload)
    -- CopyTable makes a deep copy, but id can be a magic table value that needs to keep its magic value
    newPayload.id = payload.id
    return 'collapseMoveUp', path, newPayload
  end,
  {}
)

TimeMachine:RegisterAction("collapseSetData",
  function(data, path, payload)
    Private.SetCollapsedData(payload.id, payload.namespace, payload.value)
  end,
  function(data, path, payload)
    local existingData = Private.GetCollapsedData(payload.id, payload.namespace)
    if existingData then
      local newPayload = CopyTable(payload)
      -- CopyTable makes a deep copy, but id can be a magic table value that needs to keep its magic value
      newPayload.id = payload.id
      newPayload.value = existingData
      return 'collapseSetData', path, newPayload
    else
      local newPayload = CopyTable(payload)
      -- CopyTable makes a deep copy, but id can be a magic table value that needs to keep its magic value
      newPayload.id = payload.id
      return 'collapseResetData', path, newPayload
    end
  end
)

TimeMachine:RegisterAction("collapseResetData",
  function(data, path, payload)
    Private.ResetCollapsedData(payload.id, payload.namespace)
  end,
  function(data, path, payload)
    local newPayload = CopyTable(payload)
    -- CopyTable makes a deep copy, but id can be a magic table value that needs to keep its magic value
    newPayload.id = payload.id
    newPayload.value = Private.GetCollapsedData(payload.id, payload.namespace)
    return 'collapseSetData', path, newPayload
  end
)

---@param path keyPath
local function keyPathToString(path)
  if type(path) == 'table' then
    return table.concat(path, '.')
  else
    return path
  end
end

---@param effects effectType[]
local function invertEffects(effects)
  local inverted = {}
  for i = #effects, 1, -1 do
    table.insert(inverted, effects[i])
  end
  return inverted
end

function TimeMachine:StartTransaction()
  if self.transaction then
    WeakAuras.prettyPrint("If you're reading this, a time machine transaction was started, but there was already one in  progress. That's not supposed to happen. Please report this to the WeakAuras developers, thanks!")
    self:Reject()
  end
  self.transaction = true
end

local function FormatPayload(payload)
  if type(payload) == "table" then
    local result = {}
    for k, v in pairs(payload) do
      if type(v) == "table" then
        tinsert(result, k .. ": (table)")
      else
        tinsert(result, k .. ":" .. tostring(v))
      end
    end
    return table.concat(result, ", ")
  end
  return payload
end

---@param record actionRecord
function TimeMachine:Append(record)
  local action = self.actions[record.actionType]
  Private.DebugPrint("Forward action", record.actionType, "for", record.uid, "at", keyPathToString(record.path), "with", FormatPayload(record.payload))
  if not action then
    error("No action for actionType: " .. record.actionType)
  end
  local inverter = action.inverter
  if not inverter then
    error("No inverter for action: " .. record.actionType)
  end

  -- We don't immediately create the inverseRecord, because if we are appending e.g. A, B
  -- B's inverse record might depend on what A did.
  -- So we create the inverse record just before running the action for the first time
  -- To do that we link up record with its inverse via record.invertRecord
  ---@type actionRecord
  local inverseRecord = {
    uid = record.uid,
    actionType = "",
    suppressAutoEffects = record.suppressAutoEffects and CopyTable(record.suppressAutoEffects) or nil,
    effects = record.effects and invertEffects(record.effects) or nil,
  }
  record.invertRecord = inverseRecord

  table.insert(self.next.forward, record)
  table.insert(self.next.backward, 1, inverseRecord)
  if not self.transaction then
    self:Commit(true)
  end
end

---@param records actionRecord[]
function TimeMachine:AppendMany(records)
  local commit = false
  if not self.transaction then
    self:StartTransaction()
    commit = true
  end
  for _, record in ipairs(records) do
    self:Append(record)
  end
  if commit then
    self:Commit()
  end
end

function TimeMachine:Reject()
  self.next = {
    forward = {},
    backward = {}
  }
  self.transaction = false
end

---@param instant? boolean
function TimeMachine:Commit(instant)
  if not self.transaction and not instant then
    WeakAuras.prettyPrint("If you're reading this, a time machine transaction was committed, but there was no transaction in progress. That's not supposed to happen. Please report this to the WeakAuras developers, thanks!")
    return
  end

  if next(self.next.forward) == nil then
    -- No actual changes, probably because of old code
    self.transaction = false
    return
  end

  while self.index < #self.changes do
    table.remove(self.changes)
  end
  table.insert(self.changes, self.next)
  self.next = {
    forward = {},
    backward = {}
  }
  self.transaction = false
  return self:StepForward()
end

---@param records actionRecord[]
---@param delayedEffects table<uid, table<effectType, boolean>>
---@param globalDelayedEffects table<effectType, boolean>
function TimeMachine:Apply(records, delayedEffects, globalDelayedEffects)
  for _, record in ipairs(records) do
    local action = self.actions[record.actionType]
    if not action then
      error("No action for actionType: " .. record.actionType)
    end

    if record.invertRecord then
      -- The invert record needs to be created immediately before applying the record
      -- and after the previous record has been applied, so that the invert record can be affected
      -- by the previous record
      local inverter = action.inverter
      local actionType, path, payload = inverter(record.uid and Private.GetDataByUID(record.uid) or nil, record.path, record.payload)
      record.invertRecord.actionType = actionType
      record.invertRecord.path = path
      record.invertRecord.payload = payload
      record.invertRecord = nil
      Private.DebugPrint("  Backward action", actionType, "for", record.uid, "at", keyPathToString(path), "with", FormatPayload(payload))
    end

    local data = record.uid and Private.GetDataByUID(record.uid) or nil
    action.actor(data, record.path, record.payload)
    if action.autoEffects or record.effects then
      ---@type effectType[]
      local effects = {}
      if action.autoEffects then
        for _, effect in ipairs(action.autoEffects) do
          if record.suppressAutoEffects and record.suppressAutoEffects[effect] then
            -- Skipping effect
          else
            table.insert(effects, effect)
          end
        end
      end
      if record.effects then
        for _, effect in ipairs(record.effects) do
          table.insert(effects, effect)
        end
      end
      for _, effectType in ipairs(effects) do
        local effect = self.effects[effectType]
        if not effect then
          error("No effect for effectType: " .. effectType)
        end
        if effect.idempotent then
          if effect.globalIdempotent then
            globalDelayedEffects[effectType] = true
          else
            if not record.uid then
              error("Delayed effect without aura: " .. effectType)
            end
            delayedEffects[record.uid] = delayedEffects[record.uid] or {}
            delayedEffects[record.uid][effectType] = true
          end
        else
          effect.func(record.uid, data)
        end
      end
    end
  end
end

---@param delayedEffects table<uid, table<effectType, boolean>>
---@param globalDelayedEffects table<effectType, boolean>
function TimeMachine:RunDelayedEffects(delayedEffects, globalDelayedEffects)
  for uid, effectTypes in pairs(delayedEffects) do
    ---@type effectType[]
    local sortedEffects = {}
    for effectType in pairs(effectTypes) do
      tinsert(sortedEffects, effectType)
    end
    table.sort(sortedEffects, function(a, b)
      return self.effects[a].priority < self.effects[b].priority
    end)

    for _, effectType in ipairs(sortedEffects) do
      local data = Private.GetDataByUID(uid)
      local effect = self.effects[effectType]
      if not effect then
        error("No effect for effectType: " .. effectType)
      end
      effect.func(uid, data)
    end
  end

  for effectType in pairs(globalDelayedEffects) do
    local effect = self.effects[effectType]
    if not effect then
      error("No effect for effectType: " .. effectType)
    end
    effect.func()
  end

end

function TimeMachine:StepForward()
  if self.index < #self.changes then
    self.index = self.index + 1
    local delayedEffects, globalDelayedEffects = {}, {}
    self:Apply(self.changes[self.index].forward, delayedEffects, globalDelayedEffects)
    self:RunDelayedEffects(delayedEffects, globalDelayedEffects)
    if self.sub:HasSubscribers("Step") then
      self.sub:Notify("Step", self.index)
    end
  end
end

function TimeMachine:StepBackward()
  if self.index > 0 then
    local delayedEffects, globalDelayedEffects = {}, {}
    self:Apply(self.changes[self.index].backward, delayedEffects, globalDelayedEffects)
    self:RunDelayedEffects(delayedEffects, globalDelayedEffects)
    self.index = self.index - 1
    if self.sub:HasSubscribers("Step") then
      self.sub:Notify("Step", self.index)
    end
  end
end

--- much safer than the name suggests!
---@param id string
function TimeMachine:DestroyTheUniverse(id)
  if self.transaction then
    WeakAuras.prettyPrint("If you're reading this, a time machine transaction was destroyed, but there was one in progress. That's not supposed to happen. Please report this to the WeakAuras developers, thanks!")
    self:Reject()
  end
  if #self.changes > 0 then
    Private.DebugPrint(string.format("Destroying the universe where %i change(s) happpened, because an unexpected change happened to %q.", #self.changes, id))
  end
  self.changes = {}
  self.index = 0
  if self.sub:HasSubscribers("Step") then
    self.sub:Notify("Step", self.index)
  end
end

function TimeMachine:DescribeNext()
  return self.changes[self.index + 1] and self.changes[self.index + 1].forward
end

function TimeMachine:DescribePrevious()
  return self.changes[self.index] and self.changes[self.index].backward
end
