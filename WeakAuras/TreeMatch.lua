---@type string
local AddonName = ...
---@class Private
local Private = select(2, ...)

---@alias nextMatcher fun(base: table, path: string[], index: number)

---@alias TreeMatch fun(base: table, path: string[], nextMatcher: nextMatcher, index: number)

local TreeMatcher

---@class TreeMatcher
TreeMatcher = {
  -- Various matchers

  ---@type fun(lit: string): TreeMatch
  literal = function(lit)
    --- @type TreeMatch
    return function(base, path, nextMatcher, index)
      if type(base) == "table" and base[lit] then
        tinsert(path, lit)
        nextMatcher(base[lit], path, index)
        tremove(path)
      end
    end
  end,
  ---@type fun(n): TreeMatch
  any = function()
    --- @type TreeMatch
    return function(base, path, nextMatcher, index)
      if type(base) == "table" then
        for k, v in pairs(base) do
          tinsert(path, k)
          nextMatcher(v, path, index)
          tremove(path)
        end
      end
    end
  end,
  assert = function(assertion)
    --- @type TreeMatch
    return function(base, path, nextMatcher, index)
      if type(base) == "table" then
        if assertion(base) then
          -- Don't descend
          nextMatcher(base, path, index)
        end
      end
    end
  end,
  ---@type fun(...: TreeMatch[][]): TreeMatch
  either = function(...)
    local matchers = {...}
    --- @type TreeMatch
    return function(base, path, nextMatcher, index)
      local cont = function(base, path)
        nextMatcher(base, path, index)
      end

      for _, matcher in ipairs(matchers) do
        TreeMatcher.evaluate(base, path, matcher, cont)
      end
    end
  end,

  ---@type fun(seq: TreeMatch[]): TreeMatch
  onceOrMore = function(seq)
    --- @type TreeMatch
    return function(base, path, nextMatcher, index)
      local cont
      cont = function(base, path)
        TreeMatcher.evaluate(base, path, seq, cont)
        nextMatcher(base, path, index)
      end

      TreeMatcher.evaluate(base, path, seq, cont)
    end
  end,

  -- core functions
  ---@type fun(base: table, path: string[], matchers: TreeMatch[], cont: function)
  evaluate = function(base, path, matchers, cont)
    local nextMatcher
    nextMatcher = function(base, path, index)
      index = index + 1
      if index == #matchers + 1 then
        cont(base, path)
      else
        local next = matchers[index]
        next(base, path, nextMatcher, index)
      end
    end
    nextMatcher(base, path, 0)
  end
}

Private.TreeMatcher = TreeMatcher
