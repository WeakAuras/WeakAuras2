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
local disabledAll = OptionsPrivate.commonOptions.CreateDisabledAll("load")
local hiddenAll = OptionsPrivate.commonOptions.CreateHiddenAll("load")
local getAll = OptionsPrivate.commonOptions.CreateGetAll("load")
local setAll = OptionsPrivate.commonOptions.CreateSetAllTimeMachine("load", getAll)

local ValidateNumeric = WeakAuras.ValidateNumeric;

local spellCache = WeakAuras.spellCache;

local function CorrectSpellName(input)
  local inputId = tonumber(input)
  if(inputId) then
    return inputId
  elseif WeakAuras.IsClassicEra() and input then -- Classic does not create a hyperlink, instead returns plain spellName
    local _, _, _, _, _, _, spellId = OptionsPrivate.Private.ExecEnv.GetSpellInfo(input)
    if spellId then
      return spellId
    end
  elseif(input) then
    local link;
    if(input:sub(1,1) == "\124") then
      link = input;
    else
      link = (GetSpellLink and GetSpellLink(input)) or (C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(input));
    end
    if(link) and link ~= "" then
      local itemId = link:match("spell:(%d+)");
      return tonumber(itemId);
    else
      local spells = spellCache.GetSpellsMatching(input)
      if type(spells) == "table" then
        for id in pairs(spells) do
          if C_SpellBook.IsSpellKnown(id, Enum.SpellBookSpellBank.Player) then
            return id
          end
        end
        return next(spells)
      end
    end
  end
end

local function CorrectItemName(input)
  local inputId = tonumber(input);
  if(inputId) then
    return inputId;
  elseif(input) then
    local _, link = C_Item.GetItemInfo(input);
    if(link) then
      local itemId = link:match("item:(%d+)");
      return tonumber(itemId);
    end
  end
end

-- Also used by the GenericTrigger

local function getValue(trigger, field, multiEntry, entryNumber)
  if multiEntry then
    return type(trigger[field]) == "table" and trigger[field][entryNumber] or nil
  else
    return trigger[field] or nil
  end
end

local function getValueWithUse(trigger, use, field, multiEntry, entryNumber, tristate)
  if tristate then
    if use ~= nil then
      return nil
    end
  else
    if not use then
      return nil
    end
  end
  if multiEntry then
    return type(trigger[field]) == "table" and trigger[field][entryNumber] or nil
  else
    return trigger[field] or nil
  end
end

local loadTimeMachineEffects = {"load", "sortDisplayButtons"}
local updateThumbnailEffects = {"updateThumbnail"}

---@type fun(uid: string, triggernum: number, field: string, value: any, multiEntry?: boolean, entryNumber?: number, updateThumbnail?: boolean): actionRecord[]
local function setValue(uid, triggernum, field, value, multiEntry, entryNumber, updateThumbnail)

  local timeMachineEffects
  if triggernum == nil then
    timeMachineEffects = loadTimeMachineEffects
  elseif updateThumbnail then
    timeMachineEffects = updateThumbnailEffects
  end

--- @type actionRecord[]
  local records = {}

  if multiEntry then
    if value == "" or value == nil then
      local path = triggernum ~= nil and { "triggers", triggernum, "trigger", field } or { "load", field }
      tinsert(records, {
        actionType = "removeForceTables",
        uid = uid,
        path = path,
        payload = entryNumber,
        effects = timeMachineEffects
      })
    else
      local path = triggernum ~= nil and { "triggers", triggernum, "trigger", field, entryNumber } or { "load", field, entryNumber }

      tinsert(records, {
        actionType = "setForceTables",
        uid = uid,
        path = path,
        payload = value,
        effects = timeMachineEffects
      })
    end
  else
    local path = triggernum ~= nil and { "triggers", triggernum, "trigger", field } or { "load", field }
    tinsert(records, {
      actionType = "set",
      uid = uid,
      path = path,
      payload = value,
      effects = timeMachineEffects
    })
  end
  return records
end

---@type fun(prototype: prototypeData, data: auraData, startorder: number, triggernum: number, triggertype: string): table
function OptionsPrivate.ConstructOptions(prototype, data, startorder, triggernum, triggertype)
  local trigger
  -- For load options only the hidden property counts, but for the generic trigger
  -- we look at enabled.
  local hiddenProperty = triggertype == "load" and "hidden" or "enable"
  local timeMachineEffects = triggertype == "load" and loadTimeMachineEffects or nil
  local basePath = {}

  ---@param base (string | number)[]
  ---@param ... (string | number)
  ---@return (string | number)[]
  local function appendPath(base, ...)
    local path = CopyTable(base)
    for i = 1, select("#", ...) do
      table.insert(path, (select(i, ...)))
    end
    return path
  end

  if(data.controlledChildren) then
    trigger = {}
  elseif(triggertype == "load") then
    basePath = {"load"}
    trigger = data.load;
  elseif data.triggers[triggernum] then
    trigger = data.triggers[triggernum].trigger
    basePath = {"triggers", triggernum, "trigger"}
  else
    error("Improper argument to OptionsPrivate.ConstructOptions - trigger number not in range");
  end
  local options = {};
  local order = startorder or 10;

  local isCollapsedFunctions;
  local positionsForCollapseAnchor = {}
  for index, arg in pairs(prototype.args) do
    local hidden = nil;
    local use
    if arg.name then
      use = trigger["use_"..arg.name]
    end
    if arg.required then
      if arg.type == "multiselect" and arg.multiNoSingle then
        use = false
      else
        use = true
      end
    end

    if(type(arg.sortOrder) == "function") then
      arg.sortOrder = arg.sortOrder()
    end
    if(arg.collapse and isCollapsedFunctions[arg.collapse] and type(arg[hiddenProperty]) == "function") then
      local isCollapsed = isCollapsedFunctions[arg.collapse]
      if hiddenProperty == "hidden" then
        hidden = function() return isCollapsed() or arg[hiddenProperty](trigger) end
      else
        hidden = function() return isCollapsed() or not arg[hiddenProperty](trigger) end
      end
    elseif type(arg[hiddenProperty]) == "function" then
      if hiddenProperty == "hidden" then
        hidden = function() return arg[hiddenProperty](trigger) end
      else
        hidden = function() return not arg[hiddenProperty](trigger) end
      end
    elseif type(arg[hiddenProperty]) == "boolean" then
      if hiddenProperty == "hidden" then
        hidden = arg[hiddenProperty]
      else
        hidden = not arg[hiddenProperty]
      end
    elseif(arg.collapse and isCollapsedFunctions[arg.collapse]) then
      hidden = isCollapsedFunctions[arg.collapse]
    end
    local name = arg.name;
    local validate = arg.validate;
    if (name and arg.type == "collapse") then
      options["summary_" .. arg.name] = {
        type = "execute",
        control = "WeakAurasExpandSmall",
        width = WeakAuras.doubleWidth,
        name = type(arg.display) == "function" and arg.display(trigger) or arg.display,
        order = order,
        image = function()
          local collapsed = OptionsPrivate.Private.IsCollapsed(nil, name, "", true)
          return collapsed and "collapsed" or "expanded"
        end,
        imageWidth = 15,
        imageHeight = 15,
        func = function(info, button, secondCall)
          if not secondCall then
            local collapsed = OptionsPrivate.Private.IsCollapsed(nil, name, "", true)
            OptionsPrivate.Private.SetCollapsed(nil, name, "", not collapsed)
          end
        end,
        arg = {
          expanderName = triggernum .. "#" .. tostring(prototype) .. "#"  .. name
        }
      }
      order = order + 1;

      isCollapsedFunctions = isCollapsedFunctions or {};
      isCollapsedFunctions[name] = function()
        return OptionsPrivate.Private.IsCollapsed(nil, name, "", true);
      end
    elseif name and (hiddenProperty == "hidden" or not arg.hidden) then
      local realname = name;
      if (arg.type == "multiselect") then
        -- Ensure new line for non-toggle options
        options["spacer_"..name] = {
          type = "description",
          width = WeakAuras.doubleWidth,
          name = "",
          order = order,
          hidden = hidden,
        }
        order = order + 1;
      end
      if(arg.type == "tristate" or arg.type == "tristatestring") then
        options["use_"..name] = {
          type = "toggle",
          width = WeakAuras.normalWidth,
          name = function(input)
            local value = use
            if(value == nil) then return arg.display;
            elseif(value == false) then return "|cFFFF0000 "..L["Negator"].." "..arg.display.."|r";
            else return "|cFF00FF00"..arg.display.."|r"; end
          end,
          desc = arg.desc,
          get = function()
            local value = use
            if(value == nil) then return false;
            elseif(value == false) then return "false";
            else return "true"; end
          end,
          set = function(info, v)
            local path = appendPath(basePath, "use_"..realname)
            local payload
            if(v) then
              payload = true;
            else
              local value = use
              if(value == false) then
                payload = nil
              else
                payload = false
              end
            end

            OptionsPrivate.Private.TimeMachine:Append({
              uid = data.uid,
              actionType = "set",
              path = path,
              payload = payload,
              effects = timeMachineEffects
            })
          end,
          hidden = hidden,
          order = order
        };
      elseif(arg.type == "multiselect") then
        options["use_"..name] = {
          type = "toggle",
          width = WeakAuras.normalWidth,
          name = arg.display,
          desc = function()
            if arg.multiNoSingle or arg.desc then return arg.desc end
            local v = use
            if(v == true) then
              return L["Multiselect single tooltip"];
            elseif(v == false) then
              return L["Multiselect multiple tooltip"];
            else
              return L["Multiselect ignored tooltip"];
            end
          end,
          get = function()
            local value = use
            if arg.multiNoSingle then
              if value == nil then
                return false;
              else
                return "false"
              end
            else
              if(value == nil) then return false;
              elseif(value == false) then return "false";
              else return "true"; end
            end
          end,
          set = function(info, v)
            local payload
            local path = appendPath(basePath, "use_" .. realname)
            --- @type actionRecord[]
            local records = {}
            if arg.multiNoSingle then
              if v == true then
                payload = false
                if not trigger[realname] or not trigger[realname].multi then
                  tinsert(records, {
                    uid = data.uid,
                    actionType = "set",
                    path = appendPath(basePath, realname, "multi"),
                    payload = {},
                  })
                end
              else
                payload = nil
              end
            else
              if v then
                payload = true
              else
                local value = use
                if(value == false) then
                  payload = nil
                else
                  payload = false
                  if(trigger[realname] and trigger[realname].single) then
                    tinsert(records, {
                      uid = data.uid,
                      actionType = "set",
                      path = appendPath(basePath, realname, "multi", trigger[realname].single),
                      payload = true
                    })
                  end
                end
              end
            end
            tinsert(records, {
              uid = data.uid,
              actionType = "set",
              path = path,
              payload = payload,
              effects = timeMachineEffects
            })
            OptionsPrivate.Private.TimeMachine:AppendMany(records)
          end,
          hidden = hidden,
          order = order
        };
      elseif (arg.type == "description") then
        options["description_space_"..name] = {
          type = "description",
          width = WeakAuras.doubleWidth,
          name = "",
          order = order,
          hidden = hidden,
        }
        order = order + 1;
        options["description_title_"..name] = {
          type = "description",
          width = WeakAuras.doubleWidth,
          name = arg.display,
          order = order,
          hidden = hidden,
          fontSize = "large",
        }
        order = order + 1;
        options["description_"..name] = {
          type = "description",
          width = WeakAuras.doubleWidth,
          name = arg.text,
          order = order,
          hidden = hidden,
        }
        order = order + 1;
      elseif (arg.type == "header") then
        options["header_"..name] = {
          type = "header",
          width = WeakAuras.doubleWidth,
          name = arg.display,
          order = order,
          hidden = hidden,
        }
        order = order + 1
      else
        options["use_"..name] = {
          type = "toggle",
          width = arg.width or WeakAuras.normalWidth,
          name = arg.display,
          order = order,
          hidden = hidden,
          desc = arg.desc,
          get = function() return use end,
          set = function(info, v)
            OptionsPrivate.Private.TimeMachine:Append({
              uid = data.uid,
              actionType = "set",
              path = appendPath(basePath, "use_"..realname),
              payload = v,
              effects = timeMachineEffects
            })
          end
        };
      end
      if(arg.type == "toggle" or arg.type == "tristate") then
        options["use_"..name].width = arg.width or WeakAuras.doubleWidth;
      end
      if(arg.type == "spell" or arg.type == "aura" or arg.type == "item") then
        if not arg.showExactOption then
          options["use_"..name].width = (arg.width or WeakAuras.normalWidth) - 0.2;
        end
      end

      if(arg.type == "toggle") then
        options["use_"..name].desc = arg.desc;
      end

      if(arg.required) then
        if not(triggertype) then
          options["use_"..name].disabled = true;
        else
          options["use_"..name] = nil;
          order = order - 1;
        end
      end
      order = order + 1;

      local countEntries = 0
      local multiEntry = arg.multiEntry ~= nil
      if multiEntry then
        for childData in OptionsPrivate.Private.TraverseLeafsOrAura(data) do
          local base
          if triggertype == "load" then
            base = childData.load
          else
            base = childData.triggers[triggernum] and childData.triggers[triggernum].trigger
          end

          local skipBecauseDisabled = false
          if arg.type == "tristate" or arg.type == "tristatestring" then
            if base["use_"..realname] == nil then
              skipBecauseDisabled = true
            end
          else
            if not base["use_"..realname] then
              skipBecauseDisabled = true
            end
          end

          if not skipBecauseDisabled then
            if type(base[realname]) == "table" then
              countEntries = max(#base[realname], countEntries)
            end
          end
        end
        if arg.multiEntry.limit and countEntries + 1 > arg.multiEntry.limit then
          countEntries = arg.multiEntry.limit - 1
        end
      end

      for entryNumber = 1, countEntries + 1 do
        local suffix = multiEntry and entryNumber or ""
        if entryNumber > 1 then
          options["spacer_"..name..suffix] = {
            type = "execute",
            name = arg.multiEntry.operator == "and" and L["and"] or L["or"],
            image = function() return "", 0, 0 end,
            order = order,
            hidden = hidden,
          }
          order = order + 1
        end

        if(arg.type == "number") then
          if entryNumber > 1 then
            options["spacer_"..name..suffix].width = WeakAuras.normalWidth
          end
          local disabled = not use
          options[name..suffix .. "dummy"] = {
            type = "description",
            name = "",
            width = WeakAuras.normalWidth,
            order = order,
            hidden = not disabled or hidden,
            hiddenAllIfAnyHidden = true
          }
          order = order + 1
          if (not arg.noOperator) then
            options[name.."_operator"..suffix] = {
              type = "select",
              width = WeakAuras.halfWidth,
              name = L["Operator"],
              order = order,
              hidden = disabled or hidden,
              values = arg.operator_types == "without_equal" and OptionsPrivate.Private.operator_types_without_equal
                       or arg.operator_types == "only_equal" and OptionsPrivate.Private.equality_operator_types
                       or OptionsPrivate.Private.operator_types,

              get = function()
                return getValueWithUse(trigger, use, realname.."_operator", multiEntry, entryNumber)
              end,
              set = function(info, v)
                OptionsPrivate.Private.TimeMachine:AppendMany(setValue(data.uid, triggernum, realname.."_operator", v, multiEntry, entryNumber, arg.updateThumbnail))
              end
            };
            order = order + 1;
          end
          options[name..suffix] = {
            type = "input",
            width = arg.noOperator and WeakAuras.normalWidth or WeakAuras.halfWidth,
            validate = ValidateNumeric,
            name = arg.display,
            order = order,
            hidden = disabled or hidden,
            desc = arg.desc,
            get = function() return getValueWithUse(trigger, use, realname, multiEntry, entryNumber) end,
            set = function(info, v)
              OptionsPrivate.Private.TimeMachine:AppendMany(setValue(data.uid, triggernum, realname, v, multiEntry, entryNumber, arg.updateThumbnail))
            end
          };
          order = order + 1;
        elseif(arg.type == "string" or arg.type == "tristatestring") then
          if not arg.multiline and entryNumber > 1 then
            options["spacer_"..name..suffix].width = WeakAuras.normalWidth
          end

          local disabled
          if arg.type == "string" then
            disabled = not use
          else
            disabled = use == nil
          end

          options[name..suffix.."dummy"] = {
            type = "description",
            name = "",
            width = WeakAuras.normalWidth,
            order = order,
            hidden = not disabled or hidden,
            hiddenAllIfAnyHidden = true
          }
          order = order + 1
          options[name..suffix] = {
            type = "input",
            width = arg.multiline and WeakAuras.doubleWidth or WeakAuras.normalWidth,
            name = arg.display,
            order = order,
            hidden = disabled or hidden,
            validate = validate,
            desc = arg.desc,
            multiline = arg.multiline,
            control = arg.multiline and "WeakAuras-MultiLineEditBoxWithEnter" or nil,
            get = function()
              return getValueWithUse(trigger, use, realname, multiEntry, entryNumber, arg.type == "tristatestring")
            end,
            set = function(info, v)
              OptionsPrivate.Private.TimeMachine:AppendMany(setValue(data.uid, triggernum, realname, v, multiEntry, entryNumber, arg.updateThumbnail))
            end
          };
          order = order + 1
        elseif(arg.type == "longstring") then
          if entryNumber > 1 then
            options["spacer_"..name..suffix].width = WeakAuras.normalWidth
          end
          local disabled = not use
          options[name..suffix.."dummy"] = {
            type = "description",
            name = "",
            width = WeakAuras.normalWidth,
            order = order,
            hidden = not disabled or hidden,
            hiddenAllIfAnyHidden = true
          }
          order = order + 1;
          options[name.."_operator"..suffix] = {
            type = "select",
            width = WeakAuras.normalWidth,
            name = L["Operator"],
            order = order,
            hidden = disabled or hidden,
            values = OptionsPrivate.Private.string_operator_types,
            get = function() return getValueWithUse(trigger, use, realname.."_operator", multiEntry, entryNumber) end,
            set = function(info, v)
              OptionsPrivate.Private.TimeMachine:AppendMany(setValue(data.uid, triggernum, realname.."_operator", v, multiEntry, entryNumber, arg.updateThumbnail))
            end
          };
          order = order + 1;
          options[name..suffix] = {
            type = "input",
            width = arg.canBeCaseInsensitive and WeakAuras.normalWidth or WeakAuras.doubleWidth,
            name = arg.display,
            order = order,
            hidden = disabled or hidden,
            validate = validate,
            get = function() return getValueWithUse(trigger, use, realname, multiEntry, entryNumber) end,
            set = function(info, v)
              OptionsPrivate.Private.TimeMachine:AppendMany(setValue(data.uid, triggernum, realname, v, multiEntry, entryNumber, arg.updateThumbnail))
            end
          };
          order = order + 1;
          if arg.canBeCaseInsensitive then
            options[name.."_caseInsensitive"..suffix] = {
              type = "toggle",
              width = WeakAuras.normalWidth,
              name = L["Case Insensitive"],
              order = order,
              hidden = disabled or hidden,
              get = function() return getValueWithUse(trigger, use, realname.."_caseInsensitive", multiEntry, entryNumber) end,
              set = function(info, v)
                OptionsPrivate.Private.TimeMachine:AppendMany(setValue(data.uid, triggernum, realname.."_caseInsensitive", v, multiEntry, entryNumber, arg.updateThumbnail))
              end
            };
            order = order + 1;
          end
        elseif(arg.type == "spell" or arg.type == "aura" or arg.type == "item") then
          if entryNumber > 1 then
            options["spacer_"..name..suffix].width = WeakAuras.normalWidth - (arg.showExactOption and 0 or 0.2)
          end
          local disabled = not use
          options[name..suffix.."dummy"] = {
            type = "description",
            name = "",
            width = WeakAuras.normalWidth,
            order = order,
            hidden = not disabled or hidden,
            hiddenAllIfAnyHidden = true
          }
          order = order + 1
          if (arg.showExactOption) then
            options["exact"..name..suffix] = {
              type = "toggle",
              width = WeakAuras.normalWidth,
              name = arg.type == "item" and L["Exact Item Match"] or L["Exact Spell Match"],
              order = order,
              hidden = disabled or hidden,
              get = function()
                return getValue(trigger, "use_exact_"..realname, multiEntry, entryNumber)
              end,
              set = function(info, v)
                OptionsPrivate.Private.TimeMachine:AppendMany(setValue(data.uid, triggernum, "use_exact_"..realname, v, multiEntry, entryNumber, arg.updateThumbnail))
              end,
            };
            order = order + 1;
          end
          options["icon"..name..suffix] = {
            type = "execute",
            width = 0.2,
            name = "",
            order = order,
            hidden = disabled or hidden,
            image = function()
              local value = getValueWithUse(trigger, use, realname, multiEntry, entryNumber)
              if type(value) == "number" or type(value) == "string" then
                if(arg.type == "aura") then
                  local icon = spellCache.GetIcon(value);
                  return icon and tostring(icon) or "", 18, 18;
                elseif(arg.type == "spell") then
                  if arg.negativeIsEJ and WeakAuras.IsRetail() then
                    local key = WeakAuras.SafeToNumber(value)
                    if key and key < 0 then
                      local tbl = C_EncounterJournal.GetSectionInfo(-key)
                      if tbl and tbl.abilityIcon then
                        return tostring(tbl.abilityIcon) or "", 18, 18;
                      end
                    end
                  end
                  local name, _, icon = OptionsPrivate.Private.ExecEnv.GetSpellInfo(value)
                  if arg.noValidation then
                    -- GetSpellInfo and other wow apis are case insensitive, but the later matching we do
                    -- isn't. For validted inputs, we automatically correct the casing via GetSpellName
                    -- Since we don't do that for noValidation, we are extra picky on the input
                    if type(value) == "string" and name ~= value then
                      return "", 18, 18
                    end
                  end
                  return icon and tostring(icon) or "", 18, 18;
                elseif(arg.type == "item") then
                  local _, _, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(value);
                  return icon and tostring(icon) or "", 18, 18;
                end
              else
                return "", 18, 18;
              end
            end,
            disabled = function()
              local value = getValue(trigger, realname, multiEntry, entryNumber)
              if type(value) ~= "number" and type(value) ~= "string" then
                return true
              end
              return not ((arg.type == "aura" and value and spellCache.GetIcon(value)) or (arg.type == "spell" and value and OptionsPrivate.Private.ExecEnv.GetSpellName(value)) or (arg.type == "item" and value and C_Item.GetItemIconByID(value or '')))
            end
          };
          order = order + 1;
          options[name..suffix] = {
            type = "input",
            width = (arg.showExactOption and WeakAuras.doubleWidth or WeakAuras.normalWidth) - (arg.showExactOption and 0.2 or 0),
            name = arg.display,
            order = order,
            hidden = disabled or hidden,
            validate = validate,
            get = function()
              local value = getValueWithUse(trigger, use, realname, multiEntry, entryNumber)
              if(arg.type == "item") then
                local useExactSpellId = (arg.showExactOption and getValue(trigger, "use_exact_"..realname, multiEntry, entryNumber))
                                        or arg.only_exact
                if value and value ~= "" then
                  if useExactSpellId then
                    local itemId = tonumber(value)
                    if itemId and itemId ~= 0 then
                      local itemName = C_Item.GetItemInfo(value)
                      if itemName then
                        return ("%s (%s)"):format(itemId, itemName) .. "\0" .. value
                      end
                      return tostring(value)
                    end
                  else
                    local name = C_Item.GetItemInfo(value);
                    if name then
                      return name;
                    end
                  end
                  return (useExactSpellId and L["Invalid Item ID"] or L["Invalid Item Name/ID/Link"]) .. "\0"
                else
                  return nil;
                end
              elseif(arg.type == "spell") then
                local useExactSpellId = (arg.showExactOption and getValue(trigger, "use_exact_"..realname, multiEntry, entryNumber))
                                        or arg.only_exact
                if value and value ~= "" and (type(value) == "number" or type(value) == "string") then
                  local spellID = WeakAuras.SafeToNumber(value)
                  if spellID then
                    if arg.negativeIsEJ and WeakAuras.IsRetail() and spellID < 0 then
                      local tbl = C_EncounterJournal.GetSectionInfo(-spellID)
                      if tbl and tbl.title then
                        return ("%s (%s)"):format(spellID, tbl.title) .. "\0" .. value
                      end
                      return ("%s (%s)"):format(spellID, L["Unknown Encounter's Spell Id"]) .. "\0" .. value
                    end
                    local spellName = OptionsPrivate.Private.ExecEnv.GetSpellName(spellID)
                    if spellName then
                      return ("%s (%s)"):format(spellID, spellName) .. "\0" .. value
                    end
                    return ("%s (%s)"):format(spellID, L["Unknown Spell"]) .. "\0" .. value
                  elseif not useExactSpellId and not arg.noValidation then
                    local spellName = OptionsPrivate.Private.ExecEnv.GetSpellName(value)
                    if spellName then
                      return spellName
                    end
                  end
                end
                if arg.noValidation then
                  return value and tostring(value)
                end
                if value == nil or value == "" then
                  return nil
                end
                return (useExactSpellId and L["Invalid Spell ID"] or L["Invalid Spell Name/ID/Link"]) .. "\0"
              else
                return value or nil
              end
            end,
            set = function(info, v)
              local fixedInput = v;
              if v == "" then
                if multiEntry then
                  fixedInput = nil -- setValue removes the entry
                end
              elseif not arg.noValidation then
                if arg.type == "aura" then
                  fixedInput = WeakAuras.spellCache.CorrectAuraName(v)
                elseif arg.type == "spell" then
                  fixedInput = CorrectSpellName(v)
                elseif arg.type == "item" then
                  fixedInput = CorrectItemName(v)
                end
                if fixedInput == nil then
                  return
                end
              end
              OptionsPrivate.Private.TimeMachine:AppendMany(setValue(data.uid, triggernum, realname, fixedInput, multiEntry, entryNumber, arg.updateThumbnail))
            end,
            control = "WeakAurasInputFocus",
          };
          order = order + 1;
        elseif(arg.type == "select" or arg.type == "unit" or arg.type == "currency") then
          if entryNumber > 1 then
            options["spacer_"..name..suffix].width = WeakAuras.normalWidth
          end

          local disabled = not use
          options[name..suffix.."dummy"] = {
            type = "description",
            name = "",
            width = WeakAuras.normalWidth,
            order = order,
            hidden = not disabled or hidden,
            hiddenAllIfAnyHidden = true
          }
          order = order + 1
          local values;
          if(type(arg.values) == "function") then
            values = arg.values(trigger);
          else
            if OptionsPrivate.Private[arg.values] then
              values = OptionsPrivate.Private[arg.values]
            else
              values = WeakAuras[arg.values];
            end
          end
          local sortOrder = arg.sorted and (arg.sortOrder or OptionsPrivate.Private.SortOrderForValues(values)) or nil
          options[name..suffix] = {
            type = "select",
            width = WeakAuras.normalWidth,
            name = arg.display,
            order = order,
            hidden = disabled or hidden,
            values = values,
            sorting = sortOrder,
            desc = arg.desc,
            itemControl = arg.itemControl,
            headers = arg.headers,

            get = function()
              if((arg.type == "unit" or arg.type == "currency") and trigger["use_specific_"..realname]) then
                return "member";
              end

              if (not use) then
                return nil;
              end

              return trigger[realname] or nil;
            end,
            set = function(info, v)
              local records = setValue(data.uid, triggernum, realname, v, multiEntry, entryNumber, arg.updateThumbnail)
              if((arg.type == "unit" or arg.type == "currency") and v == "member") then
                tinsert(records, {
                  uid = data.uid,
                  actionType = "set",
                  path = appendPath(basePath, "use_specific_"..realname),
                  payload = true,
                  effects = timeMachineEffects
                })
                tinsert(records, {
                  uid = data.uid,
                  actionType = "set",
                  path = appendPath(basePath, realname),
                  payload = arg.type == "unit" and "" or nil,
                  effects = timeMachineEffects
                })
              else
                if trigger["use_specific_"..realname] then
                  tinsert(records, {
                    uid = data.uid,
                    actionType = "set",
                    path = appendPath(basePath, "use_specific_"..realname),
                    payload = nil,
                    effects = timeMachineEffects
                  })
                end
              end
              OptionsPrivate.Private.TimeMachine:AppendMany(records)
            end
          };
          if (arg.control) then
            options[name .. suffix].control = arg.control;
          end
          order = order + 1;
          if(arg.type == "unit" or arg.type == "currency") then
            local specificName = arg.type == "unit" and L["Specific Unit"] or L["Specific Currency ID"];
            local specificDesc = arg.type == "unit" and L["Can be a UID (e.g., party1)."] or nil;
            options["use_specific_"..name..suffix] = {
              type = "toggle",
              width = WeakAuras.normalWidth,
              name = specificName,
              order = order,
              hidden = disabled or function()
                return (not trigger["use_specific_"..realname] and trigger[realname] ~= "member")
                      or (type(hidden) == "function" and hidden(trigger))
                      or (type(hidden) ~= "function" and hidden)
                end,
              get = function() return true end,
              set = function(info, v)
                --- @type actionRecord[]
                local records = {}
                tinsert(records, {
                  uid = data.uid,
                  actionType = "set",
                  path = appendPath(basePath, "use_specific_"..realname),
                  payload = nil
                })

                tinsert(records, {
                  uid = data.uid,
                  actionType = "set",
                  path = appendPath(basePath, realname),
                  payload = "player",
                  effects = timeMachineEffects
                })

                OptionsPrivate.Private.TimeMachine:AppendMany(records)
              end
            }
            order = order + 1;
            options["specific_"..name..suffix] = {
              type = "input",
              width = WeakAuras.normalWidth,
              name = specificName,
              desc = specificDesc,
              order = order,
              validate = arg.type == "currency" and WeakAuras.ValidateNumeric or false,
              hidden = disabled or function() return (not trigger["use_specific_"..realname] and trigger[realname] ~= "member") or (type(hidden) == "function" and hidden(trigger)) or (type(hidden) ~= "function" and hidden) end,
              get = function() return trigger[realname] end,
              set = function(info, v)
                OptionsPrivate.Private.TimeMachine:Append({
                  uid = data.uid,
                  actionType = "set",
                  path = appendPath(basePath, realname),
                  payload = v
                })
              end
            };
            order = order + 1;
          end
        elseif(arg.type == "multiselect") then
          if entryNumber > 1 then
            options["spacer_"..name..suffix].width = WeakAuras.normalWidth
          end
          local disabled = use == nil
          options[name..suffix.."dummy"] = {
            type = "description",
            name = "",
            width = WeakAuras.normalWidth,
            order = order,
            hidden = not disabled or hidden,
            hiddenAllIfAnyHidden = true
          }
          order = order + 1
          local values;
          if(type(arg.values) == "function") then
            values = arg.values(trigger);
          else
            if OptionsPrivate.Private[arg.values] then
              values = OptionsPrivate.Private[arg.values]
            else
              values = WeakAuras[arg.values];
            end
          end
          local sortOrder = arg.sorted and (arg.sortOrder or OptionsPrivate.Private.SortOrderForValues(values)) or nil
          options[name..suffix] = {
            type = "select",
            width = WeakAuras.normalWidth,
            name = arg.display,
            order = order,
            values = values,
            sorting = sortOrder,
            control = arg.control,
            hidden = disabled or function()
              return (type(hidden) == "function" and hidden(trigger)) or (type(hidden) ~= "function" and hidden) or use == false
            end,
            get = function() return use and trigger[realname] and trigger[realname].single or nil end,
            set = function(info, v)
              OptionsPrivate.Private.TimeMachine:Append({
                uid = data.uid,
                actionType = "set",
                path = appendPath(basePath, realname, "single"),
                payload = v,
                effects = timeMachineEffects
              })
            end
          };

          if arg.extraOption then
            options["multiselect_extraOption_" .. name..suffix] =
            {
              name = arg.extraOption.display,
              type = "select",
              values = arg.extraOption.values,
              order = order,
              width = WeakAuras.normalWidth,
              hidden = disabled or function() return (type(hidden) == "function" and hidden(trigger)) or (type(hidden) ~= "function" and hidden) or use ~= false; end,
              get = function(info, v)
                return trigger[realname .. "_extraOption"] or 0
              end,
              set = function(info, v)
                OptionsPrivate.Private.TimeMachine:Append({
                  uid = data.uid,
                  actionType = "set",
                  path = appendPath(basePath, realname .. "_extraOption"),
                  payload = v,
                  effects = timeMachineEffects
                })
              end
            }
            order = order + 1
          end

          options["multiselect_"..name..suffix] = {
            type = "multiselect",
            name = arg.display,
            width = WeakAuras.doubleWidth,
            order = order,
            hidden = disabled or
              function()
                return (type(hidden) == "function" and hidden(trigger))
                       or (type(hidden) ~= "function" and hidden)
                       or use ~= false
              end,
            values = values,
            control = arg.multiUseControlWhenFalse and arg.control,
            multiTristate = arg.multiTristate,
            get = function(info, v)
              if(use == false and trigger[realname] and trigger[realname].multi) then
                if arg.multiConvertKey then
                  v = arg.multiConvertKey(trigger, v)
                end
                if v then
                  return trigger[realname].multi[v];
                end
              end
            end,
            set = function(info, v, calledFromSetAll)
              if arg.multiConvertKey then
                v = arg.multiConvertKey(trigger, v)
              end
              if v then
                local payload
                if (calledFromSetAll or arg.multiTristate) then
                  payload = calledFromSetAll
                elseif(trigger[realname].multi[v]) then
                  payload = nil
                else
                  payload = true
                end

                OptionsPrivate.Private.TimeMachine:Append({
                  uid = data.uid,
                  actionType = "set",
                  path = appendPath(basePath, realname, "multi", v),
                  payload = payload,
                  effects = timeMachineEffects
                })
              end
            end
          };
          order = order + 1;
        end
      end
    end

    if(arg.collapse and isCollapsedFunctions[arg.collapse]) then
      positionsForCollapseAnchor[arg.collapse] = order
      order = order +1
    end
  end

  if prototype.countEvents then
    options.use_count = {
      type = "toggle",
      width = WeakAuras.normalWidth,
      name = WeakAuras.newFeatureString .. L["Count"],
      order = order,
      get = function()
        return trigger.use_count
      end,
      set = function(info, v)
        OptionsPrivate.Private.TimeMachine:Append({
          uid = data.uid,
          actionType = "set",
          path = appendPath(basePath, "use_count"),
          payload = v
        })
      end
    };
    order = order + 1;

    local disabled = not trigger.use_count
    if disabled then
      options.countDummy = {
        type = "description",
        name = "",
        width = WeakAuras.normalWidth,
        order = order,
        hidden = not disabled,
        hiddenAllIfAnyHidden = true
      }
      order = order + 1
    else
      options.count = {
        type = "input",
        width = WeakAuras.normalWidth,
        name = L["Count"],
        desc = L["Occurrence of the event, reset when aura is unloaded\nCan be a range of values\nCan have multiple values separated by a comma or a space\n\nExamples:\n2nd 5th and 6th events: 2, 5, 6\n2nd to 6th: 2-6\nevery 2 events: /2\nevery 3 events starting from 2nd: 2/3\nevery 3 events starting from 2nd and ending at 11th: 2-11/3"],
        order = order,
        get = function()
          return trigger.count
        end,
        set = function(info, v)
          OptionsPrivate.Private.TimeMachine:Append({
            uid = data.uid,
            actionType = "set",
            path = appendPath(basePath, "count"),
            payload = v
          })
        end,
        hidden = disabled
      };
      order = order + 1;
    end
  end
  if prototype.delayEvents then
    options.use_delay = {
      type = "toggle",
      width = WeakAuras.normalWidth,
      name = WeakAuras.newFeatureString .. L["Delay"],
      order = order,
      get = function()
        return trigger.use_delay
      end,
      set = function(info, v)
        OptionsPrivate.Private.TimeMachine:Append({
          uid = data.uid,
          actionType = "set",
          path = appendPath(basePath, "use_delay"),
          payload = v
        })
      end
    };
    order = order + 1;

    local disabled = not trigger.use_delay
    if disabled then
      options.delayDummy = {
        type = "description",
        name = "",
        width = WeakAuras.normalWidth,
        order = order,
        hiddenAllIfAnyHidden = true
      }
      order = order + 1
    else
      options.delay = {
        type = "input",
        width = WeakAuras.normalWidth,
        name = L["Delay"],
        order = order,

        validate = WeakAuras.ValidateTime,
        get = function()
          return OptionsPrivate.Private.tinySecondFormat(trigger.delay)
        end,
        set = function(info, v)
          OptionsPrivate.Private.TimeMachine:Append({
            uid = data.uid,
            actionType = "set",
            path = appendPath(basePath, "delay"),
            payload = WeakAuras.TimeToSeconds(v)
          })
        end
      };
      order = order + 1;
    end
  end
  if prototype.timedrequired then
    options.unevent = {
      type = "toggle",
      disabled = true,
      width = WeakAuras.normalWidth,
      name = L["Hide After"],
      order = order,
      get = function()
        return true
      end,
      set = function(info, v)
        -- unevent is no longer used
      end
    };
    order = order + 1;

    options.duration = {
      type = "input",
      width = WeakAuras.normalWidth,
      name = L["Duration (s)"],
      validate = WeakAuras.ValidateTime,
      order = order,
      get = function()
        return OptionsPrivate.Private.tinySecondFormat(trigger.duration)
      end,
      set = function(info, v)
        OptionsPrivate.Private.TimeMachine:Append({
          uid = data.uid,
          actionType = "set",
          path = appendPath(basePath, "duration"),
          payload = tostring(WeakAuras.TimeToSeconds(v))
        })
      end
    }
    order = order + 1;
  end

  for name, order in pairs(positionsForCollapseAnchor) do
    options[name .. "anchor"] = {
      type = "description",
      name = "",
      control = "WeakAurasExpandAnchor",
      order = order,
      arg = {
        expanderName = triggernum .. "#" .. tostring(prototype) .. "#"  .. name
      },
      hidden = isCollapsedFunctions[name]
    }
  end

  return options;
end

function OptionsPrivate.GetLoadOptions(data)
  local load = {
    type = "group",
    name = L["Load"],
    order = 0,
    get = function(info) return data.load[info[#info]] end,
    set = function(info, v)
      OptionsPrivate.Private.TimeMachine:Append({
        uid = data.uid,
        actionType = "set",
        path = {"load", info[#info]},
        payload = (v ~= "" and v) or nil,
        effects = loadTimeMachineEffects
      })
      end,
      args = {}
    }

    load.args = OptionsPrivate.ConstructOptions(OptionsPrivate.Private.load_prototype, data, 10, nil, "load");

    if(data.controlledChildren) then
      removeFuncs(load);
      replaceNameDescFuncs(load, data, "load");
      replaceImageFuncs(load, data, "load");
      replaceValuesFuncs(load, data, "load");

      load.get = function(info, ...) return getAll(data, info, ...); end;
      load.set = function(info, ...)
        setAll(data, info, ...);
      end
      load.hidden = function(info, ...) return hiddenAll(data, info, ...); end;
      load.disabled = function(info, ...) return disabledAll(data, info, ...); end;
    end
    return load
end
