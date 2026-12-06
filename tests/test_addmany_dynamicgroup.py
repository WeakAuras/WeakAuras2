from pathlib import Path
import unittest
from lupa.lua54 import LuaRuntime
def source(rel):return (Path(__file__).resolve().parents[1]/rel).read_text("utf-8-sig")

class WAGroupTests(unittest.TestCase):
    def test_dynamic_groups_reload_children_without_a_second_full_registration(self):
        l=LuaRuntime(unpack_returned_tuples=True)
        l.execute('''Private={regions={},Threads={},DebugLog={SetEnabled=function()end}};WeakAuras={};UIDtoID={};clones={};loadEvents={};internalVersion=90
          tinsert=table.insert;Counts={};Reloads=0;Ensures=0
          function CopyTable(t)local r={};for k,v in pairs(t)do r[k]=type(v)=="table"and CopyTable(v)or v end;return r end
          function Private.GetErrorHandlerUid()return error end
          function Private.IsGroupType(d)return d.regionType=="group"or d.regionType=="dynamicgroup"end
          function Private.ModernizeNeedsOldSnapshot()return false end
          function WeakAuras.PreAdd()end;function prettyPrint()end;L=setmetatable({},{__index=function(t,k)return k end})
          function pAdd(d)Counts[d.id]=(Counts[d.id]or 0)+1 end
          function Private.Add(d)WeakAuras.PreAdd(d);pAdd(d)end
          function WeakAuras.GetRegion(id)local v=Private.regions[id];return v and v.region end
          function Private.EnsureRegion()Ensures=Ensures+1 end
          function Private.TraverseParents(d)return function()local p=d.parent and db.displays[d.parent];if p then d=p;return p end end end
          local dg={id="dynamic",regionType="dynamicgroup",controlledChildren={"leaf"},uid="d",internalVersion=90}
          local sg={id="static",regionType="group",controlledChildren={},uid="s",internalVersion=90}
          local leaf={id="leaf",parent="dynamic",regionType="icon",uid="l",internalVersion=90}
          db={displays={dynamic=dg,static=sg,leaf=leaf}};Input={dg,sg,leaf}
          Private.regions.dynamic={region={ReloadControlledChildren=function()Reloads=Reloads+1 end}}
        ''')
        s=source('WeakAuras/WeakAuras.lua');a=s.index('local function loadOrder(');b=s.index('local function customOptionIsValid(',a)
        l.execute(s[a:b]+'\npAdd=function(d)Counts[d.id]=(Counts[d.id]or 0)+1 end');l.execute('''local co=coroutine.create(function()Private.AddMany(Input,false)end)
          while coroutine.status(co)~="dead"do local ok,e=coroutine.resume(co);assert(ok,e)end
          assert(Counts.dynamic==1 and Counts.static==2 and Counts.leaf==1 and Reloads==1)''')


if __name__=="__main__":unittest.main()
