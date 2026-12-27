if not WeakAuras.IsLibsOK() then return end
---@type string
local AddonName = ...
---@class OptionsPrivate
local OptionsPrivate = select(2, ...)

local L = WeakAuras.L

local removeFuncs = OptionsPrivate.commonOptions.removeFuncs
local replaceNameDescFuncs = OptionsPrivate.commonOptions.replaceNameDescFuncs
local replaceImageFuncs = OptionsPrivate.commonOptions.replaceImageFuncs
local replaceValuesFuncs = OptionsPrivate.commonOptions.replaceValuesFuncs
local disabledAll = OptionsPrivate.commonOptions.CreateDisabledAll("trigger")
local hiddenAll = OptionsPrivate.commonOptions.CreateHiddenAll("trigger")
local getAll = OptionsPrivate.commonOptions.CreateGetAll("trigger")
local setAll = OptionsPrivate.commonOptions.CreateSetAllTimeMachine("trigger", getAll)
local executeAll = OptionsPrivate.commonOptions.CreateExecuteAll("trigger")

local flattenRegionOptions = OptionsPrivate.commonOptions.flattenRegionOptions
local fixMetaOrders = OptionsPrivate.commonOptions.fixMetaOrders

local function union(table1, table2)
  local meta = {};
  for i,v in pairs(table1) do
    meta[i] = v;
  end
  for i,v in pairs(table2) do
    meta[i] = v;
  end
  return meta;
end

local function GetGlobalOptions(data)

  local globalTriggerOptions = {
    __title = L["Trigger Combination"],
    __order = 1,
    disjunctive = {
      type = "select",
      name = L["Required for Activation"],
      width = WeakAuras.doubleWidth,
      order = 2,
      values = function()
        if #data.triggers > 1 then
          return OptionsPrivate.Private.trigger_require_types;
        else
          return  OptionsPrivate.Private.trigger_require_types_one;
        end
      end,
      get = function()
        if #data.triggers > 1 then
          return data.triggers.disjunctive or "all";
        else
          return (data.triggers.disjunctive and data.triggers.disjunctive ~= "all") and data.triggers.disjunctive or "any";
        end
      end,
      set = function(info, v)
        OptionsPrivate.Private.TimeMachine:Append({
          actionType = "set",
          uid = data.uid,
          path = {"triggers", "disjunctive" },
          payload = v
        })
      end
    },
    -- custom trigger combiner text editor added below
    activeTriggerMode = {
      type = "select",
      name = L["Dynamic Information"],
      width = WeakAuras.doubleWidth,
      order = 2.3,
      values = function()
        local vals = {};
        vals[OptionsPrivate.Private.trigger_modes.first_active] = L["Dynamic information from first active trigger"];
        for i = 1, #data.triggers do
          vals[i] = L["Dynamic information from Trigger %i"]:format(i);
        end
        return vals;
      end,
      get = function()
        return data.triggers.activeTriggerMode or OptionsPrivate.Private.trigger_modes.first_active;
      end,
      set = function(info, v)
        OptionsPrivate.Private.TimeMachine:Append({
          actionType = "set",
          uid = data.uid,
          path = {"triggers", "activeTriggerMode" },
          payload = v,
          effects = { "updateThumbnail"}
        })
      end,
      hidden = function() return #data.triggers <= 1 end
    }
  }

  local function hideTriggerCombiner(data)
    return not (data.triggers.disjunctive == "custom")
  end
  OptionsPrivate.commonOptions.AddCodeOptionTimeMachine(globalTriggerOptions, data, L["Custom"], "custom_trigger_combination", "https://github.com/WeakAuras/WeakAuras2/wiki/Custom-Code-Blocks#custom-activation",
                          2.4, hideTriggerCombiner, {"triggers", "customTriggerLogic"}, false);

  return {
    global = globalTriggerOptions
  }
end


local maxTriggerNumForExpand = 0

local function AddOptions(allOptions, data)
  allOptions = union(allOptions, GetGlobalOptions(data))

  local triggerOptions = {}
  for index, trigger in ipairs(data.triggers) do
    local triggerSystemOptionsFunction = trigger.trigger.type and OptionsPrivate.Private.triggerTypesOptions[trigger.trigger.type]
    if (triggerSystemOptionsFunction) then
      triggerOptions = union(triggerOptions, triggerSystemOptionsFunction(data, index))
    else
      -- Unknown trigger system, empty options
      local options = {};
      OptionsPrivate.commonOptions.AddCommonTriggerOptions(options, data, index)
      OptionsPrivate.AddTriggerMetaFunctions(options, data, index)
      triggerOptions = union(triggerOptions, {
          ["trigger." .. index .. ".unknown"] = options
      })
    end
  end

  triggerOptions["addTriggerOption"] = {
    __title = L["Add Trigger"],
    __order = 5000,
    __withoutheader = true,
    __topLine = true,
    __collapsed = false,
    addTrigger = {
      type = "execute",
      width = WeakAuras.normalWidth,
      name = L["Add Trigger"],
      order = 1,
      func = function()
        --- @type actionRecord[]
        local records = {}
        tinsert(records, {
          uid = data.uid,
          actionType = "insert",
          path = {"triggers"},
          payload = {
            value = {
              trigger = {
                type = "aura2"
              },
            }
          }
        })

        tinsert(records, {
          actionType = "collapseSet",
          payload = {
            namespace = "trigger",
            path = #data.triggers + 1,
            value = false
          }
        })

        OptionsPrivate.Private.TimeMachine:AppendMany(records)

        maxTriggerNumForExpand = max(maxTriggerNumForExpand, #data.triggers + 1)
      end
    },
    pasteTrigger = {
      type = "execute",
      width = WeakAuras.normalWidth,
      name = L["Paste Trigger"],
      order = 2,
      hidden = function()
        return not OptionsPrivate.clipboard or OptionsPrivate.clipboard.type ~= "trigger"
      end,
      func = function(info, button, secondCall)
        if not secondCall then
          ---@type actionRecord[]
          local records = {}
          for child in OptionsPrivate.Private.TraverseLeafsOrAura(OptionsPrivate.GetPickedDisplay()) do
            local triggernum = #child.triggers + 1

            tinsert(records, {
              actionType = "collapseSet",
              payload = {
                id = nil,
                namespace = "trigger",
                path = triggernum,
                value = false
              }
            })

            maxTriggerNumForExpand = max(maxTriggerNumForExpand, triggernum)
            tinsert(records, {
              uid = child.uid,
              actionType = "insert",
              path = {"triggers"},
              payload = {
                index = triggernum,
                value = CopyTable(OptionsPrivate.clipboard.data)
              }
            })
          end
          OptionsPrivate.Private.TimeMachine:AppendMany(records)
        end
      end
    }
  }

  return union(allOptions, triggerOptions)
end

function OptionsPrivate.GetTriggerOptions(data)
  local allOptions = {}
  for child in OptionsPrivate.Private.TraverseLeafsOrAura(data) do
    allOptions = AddOptions(allOptions, child)
  end

  fixMetaOrders(allOptions)

  local triggerOptions = {
    type = "group",
    name = L["Trigger"],
    order = 20,
    args = flattenRegionOptions(allOptions, false)
  }

  if data.controlledChildren then
    removeFuncs(triggerOptions, true);
    replaceNameDescFuncs(triggerOptions, data, "trigger");
    replaceImageFuncs(triggerOptions, data, "trigger");
    replaceValuesFuncs(triggerOptions, data, "trigger");

    triggerOptions.get = function(info, ...)
      return getAll(data, info, ...)
    end
    triggerOptions.set = function(info, ...)
      setAll(data, info, ...)
    end
    triggerOptions.hidden = function(info, ...)
      return hiddenAll(data, info, ...)
    end
    triggerOptions.disabled = function(info, ...)
      return disabledAll(data, info, ...)
    end

    triggerOptions.func = function(info, ...)
      return executeAll(data, info, ...)
    end
  end

  return triggerOptions
end

---@type fun(records: actionRecord[], data: auraData, triggernum: number)
local function ChangeConditionsForDeleteTrigger(records, data, triggernum)
  local createRecord = function(check, path)
    if check.trigger == triggernum then
      local p = CopyTable(path)
      tinsert(p, "trigger")
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = p,
        payload = nil
      })
    elseif check.trigger and check.trigger > triggernum then
      local p = CopyTable(path)
      tinsert(p, "trigger")
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = p,
        payload = check.trigger - 1
      })
    end
  end

  local matcher = OptionsPrivate.Private.MatcherForEachConditionCheck()
  OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, matcher, createRecord)
end

---@type fun(records: actionRecord[], data: auraData, triggernum: number)
local function ChangeConditionsForDuplicateTrigger(records, data, triggernum)
  local createRecord = function(check, path)
    if check.trigger and check.trigger > triggernum then
      local p = CopyTable(path)
      tinsert(p, "trigger")
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = p,
        payload = check.trigger + 1
      })
    end
  end

  local matcher = OptionsPrivate.Private.MatcherForEachConditionCheck()
  OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, matcher, createRecord)
end


---@type fun(records: actionRecord[], data: auraData, triggernum: number)
local function ChangeConditionsForTriggerDown(records, data, triggernum)
  local createRecord = function(check, path)
    if check.trigger and check.trigger == triggernum then
      local p = CopyTable(path)
      tinsert(p, "trigger")
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = p,
        payload = triggernum + 1
      })
    elseif check.trigger and check.trigger == triggernum + 1 then
      local p = CopyTable(path)
      tinsert(p, "trigger")
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = p,
        payload = triggernum
      })
    end
  end

  local matcher = OptionsPrivate.Private.MatcherForEachConditionCheck()
  OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, matcher, createRecord)
end

---@type fun(records: actionRecord[], data: auraData, triggernum: number)
local function ChangeProgressSourceForTriggerDown(records, data, triggernum)
  local createRecord = function(check, path)
    if check[1] == triggernum then
      local payload = CopyTable(check)
      payload[1] = triggernum + 1
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    elseif check[1] == triggernum + 1 then
      local payload = CopyTable(check)
      payload[1] = triggernum
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    end
  end

  local matcher = OptionsPrivate.Private.MatcherForEachProgressSource()
  OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, matcher, createRecord)
end

---@type fun(records: actionRecord[], data: auraData, triggernum: number)
local function ChangeTriggerModeForTriggerDown(records, data, triggernum)
  if data.triggers.activeTriggerMode == triggernum then
    tinsert(records, {
      uid = data.uid,
      actionType = "set",
      path = {"triggers", "activeTriggerMode"},
      payload = triggernum + 1
    })
  elseif data.triggers.activeTriggerMode == triggernum + 1 then
    tinsert(records, {
      uid = data.uid,
      actionType = "set",
      path = {"triggers", "activeTriggerMode"},
      payload = triggernum
    })
  end
end

local ChangeTextReplacementForDeleteTrigger
local ChangeTextReplacementForDuplicateTrigger
local ChangeTextReplacementForTriggerDown

-- What follows is a true work of art. Adjusting text replacements when triggers are deleted/moved or duplicated
do
  --- @class symbolPosition
  --- @field symbol string
  --- @field oldSymbol string?
  --- @field startPos number
  --- @field endPos number

  --- @param base table
  --- @param path (string|number)[]
  --- @return string[], string[], string, string?
  local function GetPropertyPaths(base, path)
    if #path == 0 then
      return {"displayText"}, {}, "displayText_format_"
    elseif path[1] == "subRegions" then
      local propertyPath = CopyTable(path)
      tinsert(propertyPath, "text_text")
      local formatPath = CopyTable(path)
      return propertyPath, formatPath, "text_text_format_"
    elseif path[1] == "actions" then
      local propertyPath = CopyTable(path)
      tinsert(propertyPath, "message")
      local whisperDest = CopyTable(path)
      tinsert(whisperDest, "message_dest")
      local formatPath = CopyTable(path)
      return propertyPath, formatPath, "message_format_", whisperDest
    elseif path[1] == "conditions" then
      if base.property == "chat" then
        local propertyPath = CopyTable(path)
        tinsert(propertyPath, "value")
        tinsert(propertyPath, "message")
        local formatPath = CopyTable(path)
        tinsert(formatPath, "value")
        local whisperDest = CopyTable(path)
        tinsert(whisperDest, "value")
        tinsert(whisperDest, "message_dest")
        return propertyPath, formatPath, "message_format_", whisperDest
      elseif base.property == "displayText" then
        local propertyPath = CopyTable(path)
        tinsert(propertyPath, "value")
        return propertyPath, {}, "displayText_format_"
      else -- Sub text: "^sub%.%d+%.text_text$"
        local subRegionIndex = tonumber(base.property:match("^sub%.(%d+)%."))
        local propertyPath = CopyTable(path)
        tinsert(propertyPath, "value")
        return propertyPath, {"subRegions", subRegionIndex}, "text_text_format_"
      end
    end
  end

  local function GetFromPath(data, path)
    local tbl = data
    for _, key in ipairs(path) do
      if type(tbl) ~= "table" then
        return
      end
      tbl = tbl[key]
    end
    return tbl
  end

  local function CreateRecords(records, data, perSymbolCallback)
    -- First we gather all replacements, that is oldSymbol -> newSymbol and their string positions
    -- via ContainsPlaceHoldersPredicate
    -- For the simple string change, that's easy enough. For the format replacement, we remember
    -- the replacements we need to do in formatReplacements
    -- Kept symbols are symbols who are unchanged, their settings should not be overwritten
    -- Which can happen if a text contains e.g. %2.p, on delete, we convert that to %p
    -- If the text contains a %p, we don't overwrite, otherwise we move format settings for %2.p to %p
    local formatReplacements = {}
    local keptSymbols = {}
    local function Change(base, path)
      local propertyPath, formatBasePath, formatPrefix, whisperDest = GetPropertyPaths(base, path)

      local function handleOneText(propertyPath, moveFormat)
        --- @type symbolPosition[]
        local replacements = {}

        local formatBase = moveFormat and GetFromPath(data, formatBasePath)

        local function symbolCallback(symbol, startPos, endPos)
          local replaced = perSymbolCallback(replacements, {symbol = symbol, startPos = startPos, endPos = endPos})
          if not replaced and formatBase then
            keptSymbols[formatBase] = keptSymbols[formatBase] or {}
            keptSymbols[formatBase][formatPrefix .. symbol] = true
          end
        end

        local text = GetFromPath(data, propertyPath)

        if type(text) == "string" then
          OptionsPrivate.Private.ContainsPlaceHoldersPredicate(text, symbolCallback, false)

          for i = #replacements, 1, -1 do
            local replacement = replacements[i]
            text = string.sub(text, 1, replacement.startPos - 1)
                  .. replacement.symbol
                  .. string.sub(text, replacement.endPos + 1)
          end

          if #replacements > 0 then
            tinsert(records, {
              actionType = "set",
              uid = data.uid,
              path = propertyPath,
              payload = text
            })

            if moveFormat then
              for i = #replacements, 1, -1 do
                local replacement = replacements[i]
                local base = GetFromPath(data, formatBasePath)
                if base then
                  formatReplacements[base] = formatReplacements[base] or {}
                  formatReplacements[base][formatPrefix] = formatReplacements[base][formatPrefix] or {}
                  formatReplacements[base][formatPrefix][replacement.oldSymbol] = {
                    formatBasePath = formatBasePath,
                    newSymbol = replacement.symbol
                  }
                end
              end
            end
          end
        end
      end
      handleOneText(propertyPath, true)
      if whisperDest then
        handleOneText(whisperDest, false)
      end
    end

    OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, OptionsPrivate.Private.MatcherForEachText(), Change)

    -- On e.g. deleting a trigger, the settings for e.g. %3.p and %2.p need to be moved to %2.p and %1.p,
    -- naively that would simply shift them down one number, and set the old settings to nil
    -- But that would conflict on the %2.p settings. So we need to track which settings we set and only unset
    -- the settings that we don't override. Records for these are kept in setToNilRecords, and pathSet are the path
    -- we set, and thus don't want to nil

    -- Unfortunately to figure out what the "settings" are, we need to iterate every key and check if starts with
    -- the formatPrefix + symbol

    --- @type actionRecord[]
    local setToNilRecords = {}

    --- @type string[]
    local pathSet = {}

    for base, baseData in pairs(formatReplacements) do
      for key, value in pairs(base) do
        for formatPrefix, formatPrefixData in pairs(baseData) do
          if type(key) == "string" and key:sub(1, formatPrefix:len()) == formatPrefix then
            for oldSymbol, replacementData in pairs(formatPrefixData) do
              local symbolStart = formatPrefix:len() + 1
              if key:sub(symbolStart, symbolStart + #oldSymbol) == oldSymbol .. "_" then
                -- Handle case where deleting a trigger would move %2.p to %p, but we don't want to
                -- overwrite %p's format settings
                local dontOverwrite = keptSymbols[base] and keptSymbols[base][formatPrefix .. replacementData.newSymbol]
                if not dontOverwrite then
                  local path = CopyTable(replacementData.formatBasePath)
                  tinsert(path, formatPrefix .. replacementData.newSymbol .. key:sub(symbolStart + #oldSymbol))
                  tinsert(records, {
                    actionType = "set",
                    uid = data.uid,
                    path = path,
                    payload = value
                  })

                  pathSet[table.concat(path, ".")] = true
                end

                local oldPath = CopyTable(replacementData.formatBasePath)
                tinsert(oldPath, key)

                tinsert(setToNilRecords, {
                  actionType = "set",
                  uid = data.uid,
                  path = oldPath,
                  payload = nil
                })
              end
            end
          end
        end
      end
    end

    for _, record in ipairs(setToNilRecords) do
      local path = table.concat(record.path, ".")
      if not pathSet[path] then
        tinsert(records, record)
      end
    end
  end

  ---@type fun(records: actionRecord[], data: auraData, triggernum: number)
  ChangeTextReplacementForDeleteTrigger = function(records, data, triggernum)
    CreateRecords(records, data, function(replacements, symbol)
      local trigger, sym = symbol.symbol:match("^(%d+)%.(.+)")
      trigger = tonumber(trigger)
      if trigger and trigger == triggernum then
        tinsert(replacements, {startPos = symbol.startPos,
                               endPos = symbol.endPos,
                               symbol = sym,
                               oldSymbol = symbol.symbol})
        return true
      elseif trigger and trigger > triggernum then
        tinsert(replacements, {startPos = symbol.startPos,
                               endPos = symbol.endPos,
                               symbol = tostring(trigger - 1) .. "." .. sym,
                               oldSymbol = symbol.symbol})
        return true
      end
      return false
    end)
  end

  ---@type fun(records: actionRecord[], data: auraData, triggernum: number)
  ChangeTextReplacementForDuplicateTrigger = function(records, data, triggernum)
    CreateRecords(records, data, function(replacements, symbol)
      local trigger, sym = symbol.symbol:match("^(%d+)%.(.+)")
      trigger = tonumber(trigger)
      if trigger and trigger > triggernum then
        tinsert(replacements, {startPos = symbol.startPos,
                              endPos = symbol.endPos,
                              symbol = tostring(trigger + 1) .. "." .. sym,
                              oldSymbol = symbol.symbol})
        return true
      end
      return false
    end)
  end

  ---@type fun(records: actionRecord[], data: auraData, triggernum: number)
  ChangeTextReplacementForTriggerDown = function(records, data, triggernum)
    CreateRecords(records, data, function(replacements, symbol)
      local trigger, sym = symbol.symbol:match("^(%d+)%.(.+)")
      trigger = tonumber(trigger)
      if trigger and trigger == triggernum then
        tinsert(replacements, {startPos = symbol.startPos,
                              endPos = symbol.endPos,
                              symbol = tostring(trigger + 1) .. "." .. sym,
                              oldSymbol = symbol.symbol})
        return true
      elseif trigger and trigger == triggernum + 1 then
        tinsert(replacements, {startPos = symbol.startPos,
                              endPos = symbol.endPos,
                              symbol = tostring(triggernum) .. "." .. sym,
                              oldSymbol = symbol.symbol})
        return true
      end
      return false
    end)
  end
end

local function ChangeIconSourceForTriggerDown(records, data, triggernum)
  local createRecord = function(iconSource, path)
    if iconSource == triggernum then
      local payload = triggernum + 1
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    elseif iconSource == triggernum + 1 then
      local payload = triggernum
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    end
  end

  local matcher = OptionsPrivate.Private.MatcherForIconSource()
  OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, matcher, createRecord)
end

local function ChangeIconSourceForDeleteTrigger(records, data, triggernum)
  local createRecord = function(iconSource, path)
    if iconSource == triggernum then
      local payload = -1
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    elseif iconSource and iconSource > triggernum then
      local payload = iconSource - 1
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    end
  end

  local matcher = OptionsPrivate.Private.MatcherForIconSource()
  OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, matcher, createRecord)
end

local function ChangeIconSourceForDuplicateTrigger(records, data, triggernum)
  local createRecord = function(iconSource, path)
    if iconSource and iconSource > triggernum then
      local payload = iconSource + 1
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    end
  end

  local matcher = OptionsPrivate.Private.MatcherForIconSource()
  OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, matcher, createRecord)
end

---@type fun(data: auraData, i: number): boolean
local function moveTriggerDownImpl(data, i)
  if (i < 1 or i >= #data.triggers) then
    return false;
  end
  ---@type actionRecord[]
  local records = {{
    uid = data.uid,
    actionType = "swap",
    path = {"triggers"},
    payload = {i, i + 1}
  }}

  ChangeConditionsForTriggerDown(records, data, i)
  ChangeProgressSourceForTriggerDown(records, data, i)
  ChangeTriggerModeForTriggerDown(records, data, i)
  ChangeTextReplacementForTriggerDown(records, data, i)
  ChangeIconSourceForTriggerDown(records, data, i)

  tinsert(records, {
    actionType = "collapseMoveDown",
    payload = {
      namespace = "trigger",
      path = {i},
    }
  })

  OptionsPrivate.Private.TimeMachine:AppendMany(records)
  return true;
end

function OptionsPrivate.ClearTriggerExpandState()
  for i = 1, maxTriggerNumForExpand do
    OptionsPrivate.Private.SetCollapsed(nil, "trigger", i, nil)
  end
  maxTriggerNumForExpand = 0
end

function OptionsPrivate.GetTriggerTitle(data, triggernum)
  if data.triggers[triggernum] then
    local trigger = data.triggers[triggernum].trigger
    if trigger then
      local triggerType = trigger.type
      local name
      if triggerType == "aura2" then
        name = L["Aura"]
      elseif triggerType == "custom" then
        name = L["Custom"]
      else
        local event_prototype = OptionsPrivate.Private.event_prototypes[trigger.event]
        if not event_prototype then
          return L["Trigger %i: %s"]:format(triggernum, L["Unknown Trigger Type"])
        end
        name = event_prototype.name
      end
      return L["Trigger %i: %s"]:format(triggernum, name)
    end
  end
  return L["Trigger %i"]:format(triggernum)
end

---@type fun(records: actionRecord[], data: auraData, triggernum: number)
local function ChangeProgressSourceForDeleteTrigger(records, data, triggernum)
  local createRecord = function(check, path)
    if check[1] == triggernum then
      -- Automatic is a different index in regions vs subRegions
      local payload = {path[1] == "subRegions" and -2 or -1, ""}
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    elseif check[1] and check[1] > triggernum then
      local payload = CopyTable(check)
      payload[1] = check[1] - 1
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    end
  end

  local matcher = OptionsPrivate.Private.MatcherForEachProgressSource()
  OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, matcher, createRecord)
end

---@type fun(records: actionRecord[], data: auraData, triggernum: number)
local function ChangeProgressSourceForDuplicateTrigger(records, data, triggernum)
  local createRecord = function(check, path)
    if check[1] and check[1] > triggernum then
      local payload = CopyTable(check)
      payload[1] = check[1] + 1
      tinsert(records, {
        uid = data.uid,
        actionType = "set",
        path = CopyTable(path),
        payload = payload
      })
    end
  end

  local matcher = OptionsPrivate.Private.MatcherForEachProgressSource()
  OptionsPrivate.Private.TreeMatcher.evaluate(data, {}, matcher, createRecord)
end

---@type fun(records: actionRecord[], data: auraData, triggernum: number)
local function ChangeTriggerModeForDeleteTrigger(records, data, triggernum)
  if data.triggers.activeTriggerMode == triggernum then
    tinsert(records, {
      uid = data.uid,
      actionType = "set",
      path = {"triggers", "activeTriggerMode"},
      payload = OptionsPrivate.Private.trigger_modes.first_active
    })
  elseif data.triggers.activeTriggerMode and data.triggers.activeTriggerMode > triggernum then
    tinsert(records, {
      uid = data.uid,
      actionType = "set",
      path = {"triggers", "activeTriggerMode"},
      payload = data.triggers.activeTriggerMode - 1
    })
  end
end

---@type fun(records: actionRecord[], data: auraData, triggernum: number)
local function ChangeTriggerModeForDuplicateTrigger(records, data, triggernum)
  if data.triggers.activeTriggerMode and data.triggers.activeTriggerMode > triggernum then
    tinsert(records, {
      uid = data.uid,
      actionType = "set",
      path = {"triggers", "activeTriggerMode"},
      payload = data.triggers.activeTriggerMode + 1
    })
  end
end

---@param options any
---@param data auraData
---@param triggernum number
function OptionsPrivate.AddTriggerMetaFunctions(options, data, triggernum)
  options.__title = OptionsPrivate.GetTriggerTitle(data, triggernum)
  options.__order = triggernum * 10
  options.__collapsed = #data.triggers > 1
  options.__isCollapsed = function()
    return OptionsPrivate.Private.IsCollapsed(nil, "trigger", triggernum, #data.triggers > 1)
  end
  options.__setCollapsed = function(info, button, secondCall)
    if not secondCall then
      local isCollapsed = OptionsPrivate.Private.IsCollapsed(nil, "trigger", triggernum, #data.triggers > 1)
      OptionsPrivate.Private.SetCollapsed(nil, "trigger", triggernum, not isCollapsed)
      maxTriggerNumForExpand = max(maxTriggerNumForExpand, triggernum)
    end
  end
  options.__up =
  {
    disabled = function()
      return triggernum < 2
    end,
    func = function()
      moveTriggerDownImpl(data, triggernum - 1)
    end
  }
  options.__down =
  {
    disabled = function()
      return triggernum == #data.triggers
    end,
    func = function()
      moveTriggerDownImpl(data, triggernum)
    end
  }
  options.__duplicate = function()
    if #data.triggers >= triggernum then
      --- @type actionRecord[]
      local records = {}
      local trigger = CopyTable(data.triggers[triggernum])
      tinsert(records, {
        uid = data.uid,
        actionType = "insert",
        path = {"triggers"},
        payload = {
          index = triggernum + 1,
          value = trigger
        }
      })
      ChangeConditionsForDuplicateTrigger(records, data, triggernum)
      ChangeProgressSourceForDuplicateTrigger(records, data, triggernum)
      ChangeTriggerModeForDuplicateTrigger(records, data, triggernum)
      ChangeTextReplacementForDuplicateTrigger(records, data, triggernum)
      ChangeIconSourceForDuplicateTrigger(records, data, triggernum)

      local isCollapsed = OptionsPrivate.Private.IsCollapsed(nil, "trigger", {triggernum})
      tinsert(records, {
        actionType = "collapseInsert",
        payload = {
          namespace = "trigger",
          path = {triggernum  + 1},
          value = isCollapsed
        }
      })

      OptionsPrivate.Private.TimeMachine:AppendMany(records)
    end
  end
  options.__copy = {
    disabled = function()
      return OptionsPrivate.GetPickedDisplay().controlledChildren ~= nil
    end,
    func = function()
      OptionsPrivate.clipboard = {
        type = "trigger",
        data = CopyTable(data.triggers[triggernum])
      }
    end
  }
  options.__delete = {
    disabled = function()
      return #data.triggers == 1
    end,
    func = function(...)
      if #data.triggers > 1 and #data.triggers >= triggernum then
        --- @type actionRecord[]
        local records = {}
        tinsert(records, {
            uid = data.uid,
            actionType = "remove",
            path = {"triggers"},
            payload = triggernum
        })

        ChangeConditionsForDeleteTrigger(records, data, triggernum)
        ChangeProgressSourceForDeleteTrigger(records, data, triggernum)
        ChangeTriggerModeForDeleteTrigger(records, data, triggernum)
        ChangeTextReplacementForDeleteTrigger(records, data, triggernum)
        ChangeIconSourceForDeleteTrigger(records, data, triggernum)

        tinsert(records, {
          actionType = "collapseRemove",
          payload = {
            namespace = "trigger",
            path = {triggernum}
          }
        })

        OptionsPrivate.Private.TimeMachine:AppendMany(records)
      end
    end
  }
  if (C_AddOns.GetAddOnEnableState("WeakAurasTemplates") ~= Enum.AddOnEnableState.None) then
    options.__applyTemplate = function()
      -- If we have more than a single aura selected,
      -- we want to open the template view with the group/multi selection
      OptionsPrivate.OpenTriggerTemplate(OptionsPrivate.GetPickedDisplay())
    end
  end
end
