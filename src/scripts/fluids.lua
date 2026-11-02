-- Standalone production journal. No game output is assumed by this provider.
_G.AchaeaFluids = _G.AchaeaFluids or {}
local F = AchaeaFluids
local recipeDefinitions = F.Recipes; F.Recipes = nil
local function copy(v) if type(v)~='table' then return v end local r={} for k,x in pairs(v) do r[k]=copy(x) end return r end
local state, path, handler, guard
local observers, nextObserver = {}, 0
local function finite(n) return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge end
local function integer(n) return finite(n) and n>0 and n%1==0 end
local function same(a,b) if type(a)~=type(b) then return false end if type(a)~='table' then return a==b end for k,v in pairs(a) do if not same(v,b[k]) then return false end end for k in pairs(b) do if a[k]==nil then return false end end return true end
local function now() return os.time() end
local function yield_multiplier(recipe,request) return recipe.skill=='toxicology' and request.wear_tear==true and 2 or 1 end
local function pending_yield_safe(op)
  assert(not (op.recipe.skill~='toxicology' and op.request.wear_tear) or op.actual.quantity_basis=='user_confirmed',
    'pre-correction Remedies Tear operation: reconcile observed actual quantities before confirmation; do not resend or reuse its forecast')
end
local function save(candidate)
  local f,err=io.open(path..'.tmp','w'); assert(f,err)
  local ok,msg=f:write(F.Json.encode(candidate)); if not ok then f:close(); os.remove(path..'.tmp'); error(msg) end
  local closed,why=f:close(); assert(closed,why)
  local renamed,reason=os.rename(path..'.tmp',path); assert(renamed,reason)
  state=candidate
end
local function ready() assert(state,'Fluids journal is not initialized') end
local function emit(event,op) for _,fn in pairs(observers) do local ok,err=pcall(fn,event,copy(op)); if not ok and cecho then cecho('<red>Fluids observer error: '..tostring(err)..'\n') end end end
local function mutate(id,fn,event)
  ready(); local s=copy(state); local op=assert(s.operations[id],'unknown Fluids operation'); fn(op); save(s); if event then emit(event,op) end return copy(op)
end
local function editable(op) assert(op.status~='confirmed' and op.status~='confirming','confirmation has frozen these facts') end
function F.init(filename)
  assert(type(filename)=='string' and filename~='','journal path required'); state=nil;path=filename
  local f=io.open(path,'r'); if f then local raw=f:read('*a');f:close();local decoded=F.Json.decode(raw);assert(type(decoded)=='table' and decoded.version==1 and type(decoded.operations)=='table','unsupported or invalid Fluids journal');state=decoded
  else state=nil; save({version=1,next_id=1,identity=tostring(now())..'-'..tostring({}):gsub('[^%w]',''),operations={},requests={},profile_id='fluids-profile-'..tostring(now())..'-'..tostring({}):gsub('[^%w]','')}) end
  return true
end
function F.capabilities() return {provider_id='achaea-fluids',version=1,skills={'remedies','toxicology'},methods={'brew','compound'},actuals='user_confirmed_recipe',automatic_recognition=false} end
function F.getRecipe(id) return copy(recipeDefinitions[id]) end
function F.listRecipes() local r={} for id in pairs(recipeDefinitions) do r[#r+1]=id end table.sort(r);return r end
function F.plan(request)
  assert(type(request)=='table','request required');local r=copy(request)
  assert(type(r.request_id)=='string' and r.request_id~='','request_id required')
  assert(r.method=='brew' or r.method=='compound','method must be brew or compound')
  local recipe=F.getRecipe(r.recipe_ref);assert(recipe,'unknown fluid recipe')
  if r.method=='brew' then
    assert(recipe.brew and recipe.brew.expected_inputs,'plant recipe definition missing for '..recipe.id)
    for k,v in pairs(recipe.brew) do recipe[k]=copy(v) end
  end
  recipe.method=r.method
  assert(integer(r.batch_size),'explicit positive integer batch_size required')
  assert(r.wear_tear==nil or type(r.wear_tear)=='boolean','wear_tear must be boolean')
  local modifier_note
  if r.wear_tear and recipe.skill~='toxicology' then modifier_note='Tear applies only to Toxicology; ignored for Remedies';r.wear_tear=false end
  if r.requested_quantity~=nil then assert(finite(r.requested_quantity) and r.requested_quantity>0,'positive requested_quantity required'); local computed=math.ceil(r.requested_quantity/(r.batch_size*yield_multiplier(recipe,r)));assert(r.batches==nil or r.batches==computed,'requested quantity and batches disagree');r.batches=computed end
  assert(integer(r.batches),'positive integer batches or requested_quantity required')
  assert(r.preparation_confirmed==nil or type(r.preparation_confirmed)=='boolean','preparation_confirmed must be boolean')
  r.wear_tear=r.wear_tear==true;r.preparation_confirmed=r.preparation_confirmed==true
  local runs={};local commands={};if r.wear_tear then commands[#commands+1]='wear tear of loki' end
  local remaining=r.batches;while remaining>0 do local n=math.min(50,remaining);local rr=copy(r);rr.batches=n;rr.requested_quantity=nil;rr.request_id=r.request_id..'/run-'..(#runs+1);runs[#runs+1]={batches=n,expected_quantity=n*r.batch_size*yield_multiplier(recipe,r),request=rr};commands[#commands+1]=r.method=='compound' and ('compound '..n..' '..recipe.id..' in alembic') or ('brew '..n..' '..recipe.id..' in pot');remaining=remaining-n end
  return {request=r,recipe=recipe,expected={output_ref=recipe.id,quantity=r.batches*r.batch_size*yield_multiplier(recipe,r),unit='sip',basis='configured_forecast'},commands=commands,runs=runs,manual_preparation_required=false,modifier_note=modifier_note,preparation_note='Ingredients are consumed from rift or inventory by the production command; no completion text parser is bound.'}
end
function F.begin(request)
  ready();local plan=F.plan(request);assert(plan.request.batches<=50,'one operation supports at most 50 batches; use plan.runs requests and empty the production container between runs');local prior=state.requests[plan.request.request_id]
  if prior then local op=state.operations[prior];assert(same(op.request,plan.request),'request_id already used with different request');return copy(op) end
  local metadata=guard and guard('begin',copy(plan)) or nil
  local s=copy(state);local id='fluids-'..s.identity..'-'..s.next_id;s.next_id=s.next_id+1
  local op={operation_id=id,profile_id=s.profile_id or s.identity,request=plan.request,recipe=plan.recipe,plan=plan,status='requested',actual={inputs={},outputs={}},metadata=metadata,owner_run=metadata and metadata.owner_run,created_at=now()}
  s.operations[id]=op;s.requests[plan.request.request_id]=id;save(s);emit('requested',op);return copy(op)
end
function F.dispatch(id,options)
  local op=F.get(id);assert(op.status=='requested','dispatch already attempted; do not blindly resend uncertain commands');assert(type(send)=='function','Mudlet send unavailable');pending_yield_safe(op)
  for other_id,other in pairs(state.operations) do
    assert(other_id==id or not other.started_at or other.stopped_at,'another fluid operation is active: '..other_id..'; stop it before dispatch')
  end
  local metadata=guard and guard('dispatch',copy(op)) or nil
  op=mutate(id,function(o) if metadata then o.metadata=copy(metadata);o.owner_run=o.owner_run or metadata.owner_run end;o.status='dispatch_uncertain';o.started_at=now();o.dispatch_attempted=true end,'started')
  for _,command in ipairs(op.plan.commands) do local ok,err=pcall(send,command);if not ok or err==false then error('dispatch uncertain: '..tostring(err)) end end
  return F.get(id)
end
local function quantities(rows)
  assert(type(rows)=='table','explicit quantity list required');local count=0;for k in pairs(rows)do assert(type(k)=='number' and k>=1 and k%1==0,'quantity list must be a dense array');count=count+1 end;for i=1,count do assert(rows[i]~=nil,'quantity list must be a dense array')end;local result={}
  for i,row in ipairs(rows) do assert(type(row)=='table' and type(row.resource_ref)=='string' and row.resource_ref~='' and type(row.unit)=='string' and row.unit~='' and finite(row.quantity) and row.quantity>0,'quantity rows require resource_ref, positive finite quantity and explicit unit');result[i]=copy(row) end
  return result
end
local function money(rows)
  assert(type(rows)=='table','fee rows must be a dense array');local count=0
  for key in pairs(rows) do assert(type(key)=='number' and key>=1 and key%1==0,'fee rows must be a dense array');count=count+1 end
  local result={}
  for i=1,count do
    local row=rows[i];assert(type(row)=='table','fee rows must be a dense array')
    for key in pairs(row) do assert(key=='currency_ref' or key=='unit' or key=='amount','unsupported fee field') end
    assert(type(row.currency_ref)=='string' and row.currency_ref~='' and type(row.unit)=='string' and row.unit~='' and finite(row.amount) and row.amount>0,'fee requires currency reference, unit and positive finite amount')
    result[i]=copy(row)
  end
  return result
end
function F.actual(id,facts)
  assert(type(facts)=='table' and type(facts.evidence)=='string' and facts.evidence~='','actual evidence required')
  assert(facts.outcome=='completed' or facts.outcome=='partial' or facts.outcome=='failed','explicit completed/partial/failed outcome required')
  assert(facts.quantities_confirmed==true,'explicit complete actual quantities confirmation required')
  local inputs=quantities(facts.inputs);local outputs=quantities(facts.outputs);local fees=money(facts.fees or {})
  if facts.opening_quantity~=nil or facts.closing_quantity~=nil then
    assert(#outputs==0,'container difference and direct outputs cannot both be supplied')
    assert(finite(facts.opening_quantity) and facts.opening_quantity>=0 and finite(facts.closing_quantity) and facts.closing_quantity>=facts.opening_quantity,'invalid container quantities; transfers/consumption must be accounted separately')
    local delta=facts.closing_quantity-facts.opening_quantity
    if delta>0 then outputs=quantities({{resource_ref=facts.output_ref,quantity=delta,unit=facts.unit}}) end
  end
  return mutate(id,function(op) editable(op);assert(op.started_at,'dispatch before recording production');op.actual={inputs=inputs,outputs=outputs,outcome=facts.outcome,evidence=facts.evidence,quantities_confirmed=true,quantity_basis='user_confirmed',fees=fees,opening_quantity=facts.opening_quantity,closing_quantity=facts.closing_quantity};op.confirmation=nil end,'actual')
end
function F.stop(id) return mutate(id,function(op) editable(op);assert(op.started_at,'operation was not dispatched');if not op.stopped_at then op.stopped_at=now();op.elapsed_seconds=math.max(0,op.stopped_at-op.started_at) end;op.status='stopped' end,'stopped') end
-- Structured completion is a provider API, not a guessed game-output parser.
function F.complete(id,completion)
  completion=completion or {};assert(type(completion)=='table','completion required')
  return mutate(id,function(op)
    editable(op);assert(op.started_at,'operation was not dispatched');pending_yield_safe(op)
    local n=completion.completed_batches or op.request.batches
    assert(integer(n) and n<=op.request.batches,'completed batches must be positive and at most requested batches; reconcile failures with actual facts')
    assert(n==op.request.batches or completion.remaining_batches_unattempted==true,'partial batches require confirmation remaining batches were unattempted; otherwise reconcile actual consumption')
    assert(completion.outcome==nil or completion.outcome=='completed' or completion.outcome=='partial','ambiguous consumption requires explicit exception reconciliation')
    assert(type(op.recipe.expected_inputs)=='table','frozen recipe definition missing; do not infer quantities')
    local inputs={};for resource,quantity in pairs(op.recipe.expected_inputs) do inputs[#inputs+1]={resource_ref=resource,quantity=quantity*n,unit='unit'} end
    table.sort(inputs,function(x,y)return x.resource_ref<y.resource_ref end)
    local fees={};for _,fee in ipairs(op.recipe.fees or {}) do local f=copy(fee);f.amount=f.amount*n;fees[#fees+1]=f end
    local finished=completion.completed_at or op.stopped_at or now()
    assert(finite(finished) and finished>=op.started_at and finished<=now(),'invalid completion timestamp')
    op.stopped_at=op.stopped_at or finished;op.elapsed_seconds=math.max(0,op.stopped_at-op.started_at)
    op.actual={inputs=inputs,outputs={{resource_ref=op.recipe.id,quantity=n*op.request.batch_size*yield_multiplier(op.recipe,op.request),unit='sip'}},fees=fees,outcome=n==op.request.batches and 'completed' or 'partial',completed_batches=n,quantities_confirmed=true,quantity_basis='user_confirmed_recipe',evidence=completion.evidence or 'User confirmed successful fixed-recipe batches',recipe_provenance=copy(op.recipe.provenance),completion_origin='user_confirmed_recipe'}
    op.status='stopped';op.confirmation=nil
  end,'completed')
end
function F.confirm(id,note,options)
  local op=F.get(id);if op.status=='confirmed' then if handler then local receipt=handler(copy(op));return mutate(id,function(o)o.receipt=copy(receipt) end) end;return op end
  note=note or 'Confirmed successful fixed-recipe production'
  assert(type(note)=='string' and note~='','confirmation note required')
  if op.status~='confirming' then
    pending_yield_safe(op)
    if not op.actual.quantities_confirmed then
      local completion=copy(options or {});completion.evidence=completion.evidence or note;op=F.complete(id,completion)
    elseif not op.stopped_at then op=F.stop(id) end
  end
  assert(op.status=='stopped' or op.status=='confirming','operation not ready for confirmation')
  if guard then guard('confirm',copy(op)) end
  if op.status~='confirming' then op=mutate(id,function(o) o.status='confirming';o.confirmation={note=note,at=now()} end) end
  local receipt=handler and handler(copy(op)) or nil
  return mutate(id,function(o) o.status='confirmed';o.receipt=copy(receipt);o.confirmed_at=now() end,'confirmed')
end
function F.get(id) ready();return copy(assert(state.operations[id],'unknown Fluids operation')) end
function F.list() ready();local r={} for _,o in pairs(state.operations) do r[#r+1]=copy(o) end table.sort(r,function(a,b)return a.operation_id<b.operation_id end);return r end
function F.results_since(at) local r={} for _,o in ipairs(F.list()) do if o.status=='confirmed' and o.confirmed_at>=(at or 0) then r[#r+1]=o end end return r end
function F.observe(fn) assert(type(fn)=='function','callback required');nextObserver=nextObserver+1;observers[nextObserver]=fn;return nextObserver end
function F.unobserve(token) observers[token]=nil end
function F.setConfirmHandler(fn) assert(fn==nil or type(fn)=='function','confirmation handler required');handler=fn end
function F.setGuard(fn) assert(fn==nil or type(fn)=='function','guard required');guard=fn end
function F.shutdown()
 handler=nil;guard=nil;observers={};state=nil;path=nil
 if _G.AchaeaFluids==F then _G.AchaeaFluids=nil end
 if type(deleteNamedEventHandler)=='function' then deleteNamedEventHandler('achaea-fluids','uninstall') end
end
if type(getMudletHomeDir)=='function' then F.init(getMudletHomeDir()..'/production-fluids.json') end

if type(registerNamedEventHandler)=='function' then
 registerNamedEventHandler('achaea-fluids','uninstall','sysUninstallPackage',function(_,name) if name=='achaea-fluids' then F.shutdown() end end)
end
