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

  local function hideTriggerCombiner()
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
      local event_prototype = OptionsPrivate.Private.event_prototypes[trigger.event]
      if not event_prototype then
        return L["Trigger %i: %s"]:format(triggernum, L["Unknown Trigger Type"])
      end
      local triggerType = trigger.type
      local name
      if triggerType == "aura2" then
        name = L["Aura"]
      elseif triggerType == "custom" then
        name = L["Custom"]
      else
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
      local payload = CopyTable(check)
      payload[1] = nil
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
