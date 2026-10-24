-- Player aliases are intentionally explicit; supplied rows are facts, never forecasts.
local F=AchaeaFluids
function F.command(line)
  local command,rest=line:match('^(%S+)%s*(.*)$');local result
  if command=='list' then result=F.list()
  elseif command=='recipes' then result=F.listRecipes()
  elseif command=='begin' then result=F.begin(F.Json.decode(rest))
  elseif command=='plan' then result=F.plan(F.Json.decode(rest))
  elseif command=='show' then result=F.get(rest)
  elseif command=='dispatch' then local id,prepared=rest:match('^(%S+)%s*(.*)$');assert(prepared=='prepared','usage: fluids dispatch <operation-id> prepared');result=F.dispatch(id,{preparation_confirmed=true})
  elseif command=='actual' then local id,payload=rest:match('^(%S+)%s+(.+)$');assert(id,'usage: fluids actual <operation-id> <JSON facts>');result=F.actual(id,F.Json.decode(payload))
  elseif command=='stop' then result=F.stop(rest)
  elseif command=='confirm' then local id,note=rest:match('^(%S+)%s+(.+)$');assert(id,'usage: fluids confirm <operation-id> <review note>');result=F.confirm(id,note)
  else error('fluids recipes|list|plan <JSON>|begin <JSON>|show <id>|dispatch <id> prepared|actual <id> <JSON>|stop <id>|confirm <id> <note>') end
  if cecho then cecho(F.Json.encode(result)..'\n') end
  return result
end
