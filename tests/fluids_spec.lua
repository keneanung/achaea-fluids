describe('standalone Fluids',function()
 local F,path,sends,clock
 local function req(extra) local r={request_id='one',method='compound',recipe_ref='health',batches=1,batch_size=50};for k,v in pairs(extra or {})do r[k]=v end;return r end
 local function started(extra) local o=F.begin(req(extra));F.dispatch(o.operation_id,{preparation_confirmed=true});return o.operation_id end
 local function facts(extra) local r={inputs={{resource_ref='ferrum',quantity=1,unit='unit'}},outputs={{resource_ref='health',quantity=50,unit='sip'}},outcome='completed',evidence='explicit observed facts',quantities_confirmed=true};for k,v in pairs(extra or {})do r[k]=v end;return r end
 before_each(function()
  _G.AchaeaFluids=nil;_G.getMudletHomeDir=nil;sends={};_G.send=function(c)sends[#sends+1]=c end
  dofile('src/scripts/json.lua');dofile('src/scripts/recipes.lua');dofile('src/scripts/fluids.lua');dofile('src/scripts/commands.lua');F=AchaeaFluids;path=os.tmpname();os.remove(path);F.init(path)
 end)
 after_each(function() os.remove(path);os.remove(path..'.tmp') end)
 it('loads without sending or external dependencies',function()assert.are.equal(0,#sends);assert.are.equal(18,#F.listRecipes());assert.is_false(F.capabilities().automatic_recognition)end)
 it('returns defensive sorted recipe copies',function()local a=F.getRecipe('health');a.expected_inputs.ferrum=99;assert.are.equal(1,F.getRecipe('health').expected_inputs.ferrum);local ids=F.listRecipes();assert.are.equal('caloric',ids[1])end)
 it('splits requests using owned yield settings',function()local p=F.plan(req{recipe_ref='curare',batches=101,wear_tear=true});assert.are.equal(10100,p.expected.quantity);assert.are.equal(3,#p.runs);assert.are.equal(50,p.runs[1].batches);assert.are.equal('wear tear of loki',p.commands[1]);assert.are.equal('compound 1 curare in alembic',p.commands[4]);assert.is_false(p.manual_preparation_required)end)

 it('ignores Tear for Remedies health and venom for both methods and requested quantities',function()
  for _,recipe in ipairs({'health','venom'}) do for _,method in ipairs({'brew','compound'}) do
   local r=req{recipe_ref=recipe,method=method,wear_tear=true,requested_quantity=5050};r.batches=nil
   local p=F.plan(r);assert.equal(101,p.request.batches);assert.equal(5050,p.expected.quantity);assert.equal(3,#p.runs)
   assert.is_false(p.request.wear_tear);assert.matches('only to Toxicology',p.modifier_note);assert.equal(3,#p.commands)
   assert.is_false(p.runs[1].request.wear_tear)
   local id=started{request_id=recipe..method,recipe_ref=recipe,method=method,wear_tear=true,batches=2};assert.equal(100,F.confirm(id).actual.outputs[1].quantity)
  end end
 end)
 it('applies Tear to Toxicology brew and compound plans and partial completion',function()
  for _,method in ipairs({'brew','compound'}) do
   local r=req{recipe_ref='curare',method=method,wear_tear=true,requested_quantity=5050};r.batches=nil
   local p=F.plan(r);assert.equal(51,p.request.batches);assert.equal(5100,p.expected.quantity);assert.equal(2,#p.runs)
   assert.equal(5000,p.runs[1].expected_quantity);assert.equal('wear tear of loki',p.commands[1])
   local id=started{request_id=method,recipe_ref='curare',method=method,wear_tear=true,batches=3}
   assert.equal(200,F.confirm(id,nil,{completed_batches=2,remaining_batches_unattempted=true}).actual.outputs[1].quantity)
  end
 end)
 it('blocks old pending Remedies Tear forecasts but preserves frozen receipt recovery',function()
  local id=started();local h=assert(io.open(path));local saved=F.Json.decode(h:read('*a'));h:close()
  local op=saved.operations[id];op.request.wear_tear=true;op.plan.expected.quantity=100
  local function reload()local out=assert(io.open(path,'w'));out:write(F.Json.encode(saved));out:close();F.init(path)end
  reload();assert.has_error(function()F.complete(id)end);assert.has_error(function()F.confirm(id)end)
  F.actual(id,facts());assert.equal(50,F.confirm(id).actual.outputs[1].quantity)
  op.actual=facts();op.actual.quantity_basis='user_confirmed_recipe';op.actual.outputs[1].quantity=100;op.status='confirming';op.stopped_at=op.started_at;op.confirmation={note='frozen',at=op.started_at};reload()
  local posted;F.setConfirmHandler(function(o)posted=o.actual.outputs[1].quantity;return{}end);F.confirm(id);assert.equal(100,posted)
  op.status='requested';op.started_at=nil;op.stopped_at=nil;op.actual={inputs={},outputs={}};reload();local n=#sends
  assert.has_error(function()F.dispatch(id)end);assert.equal(n,#sends)
 end)
 it('accepts desired sip quantity and exposes independent run requests',function()local r=req{requested_quantity=5050};r.batches=nil;local p=F.plan(r);assert.are.equal(101,p.request.batches);assert.are.equal(50,p.runs[1].request.batches);assert.is_nil(p.runs[1].request.requested_quantity);assert.are.equal('one/run-1',p.runs[1].request.request_id)end)
 it('gates missing plant recipe metadata without guessing mineral consumption',function()local recipe=F.getRecipe('health');if not recipe.brew then assert.has_error(function()F.plan(req{method='brew'})end) else assert.are.same({'brew 1 health in pot'},F.plan(req{method='brew'}).commands) end end)
 it('derives normal compound materials and yield with one confirmation',function()
  local id=started{batches=3,wear_tear=true};local op=F.command('confirm '..id)
  assert.equal('confirmed',op.status);assert.equal('user_confirmed_recipe',op.actual.quantity_basis);assert.equal(150,op.actual.outputs[1].quantity)
  assert.equal(4,#op.actual.inputs);for _,row in ipairs(op.actual.inputs) do assert.equal(3,row.quantity);assert.equal('unit',row.unit) end
  assert.is_number(op.stopped_at);assert.equal(0,op.elapsed_seconds)
 end)
 it('requires exception reconciliation when incomplete batches may consume inputs',function()
  local id=started{batches=3};assert.has_error(function()F.confirm(id,nil,{completed_batches=2})end)
  assert.has_error(function()F.confirm(id,nil,{outcome='failed'})end)
  local op=F.confirm(id,nil,{completed_batches=2,remaining_batches_unattempted=true});assert.equal(100,op.actual.outputs[1].quantity);assert.equal('partial',op.actual.outcome)
 end)
 it('preserves frozen recipe snapshots and completion stop across later confirmation',function()
  local id=started{batches=2};local recipe=F.getRecipe('health');recipe.expected_inputs.ferrum=999
  local op=F.complete(id,{completed_batches=2,evidence='structured successful completion'});local stop=op.stopped_at
  local confirmed=F.confirm(id);assert.equal(stop,confirmed.stopped_at);assert.equal(100,confirmed.actual.outputs[1].quantity)
  for _,row in ipairs(confirmed.actual.inputs)do assert.equal(2,row.quantity)end
 end)
 it('dispatches without a separate manual preparation acknowledgement',function()
  local id=F.begin(req()).operation_id;assert.has_error(function()F.command('dispatch '..id..' prepared')end);F.command('dispatch '..id);assert.same({'compound 1 health in alembic'},sends)
 end)
 it('owns distinct plant brewing recipes and includes restoration gold fees',function()
  local id=started{method='brew',recipe_ref='restoration',batches=2};local op=F.confirm(id)
  assert.equal('brew 2 restoration in pot',sends[1]);assert.equal(100,op.actual.outputs[1].quantity)
  assert.same({{currency_ref='gold',unit='gold',amount=80}},op.actual.fees)
  assert.same({{resource_ref='bellwort',quantity=2,unit='unit'},{resource_ref='kuzu',quantity=4,unit='unit'},{resource_ref='valerian',quantity=2,unit='unit'}},op.actual.inputs)
  assert.equal('https://wiki.achaea.com/Remedies',op.actual.recipe_provenance.source)
 end)
 it('derives all eighteen fixed recipes for both methods without mixing plant and mineral inputs',function()
  for _,id in ipairs(F.listRecipes()) do for _,method in ipairs({'compound','brew'}) do
    local op=F.begin(req{request_id=id..method,recipe_ref=id,method=method,batches=2});F.dispatch(op.operation_id);op=F.confirm(op.operation_id)
    local recipe=F.getRecipe(id);local expected=method=='brew' and recipe.brew.expected_inputs or recipe.expected_inputs
    for _,row in ipairs(op.actual.inputs)do assert.equal(expected[row.resource_ref]*2,row.quantity)end
  end end
 end)
 it('enforces idempotent request identity across reload',function()local a=F.begin(req());F.init(path);assert.are.equal(a.operation_id,F.begin(req()).operation_id);assert.has_error(function()F.begin(req{batches=2})end)end)
 it('persists dispatch uncertainty before send and never resends',function()local o=F.begin(req());_G.send=function()error('network')end;assert.has_error(function()F.dispatch(o.operation_id,{preparation_confirmed=true})end);F.init(path);assert.are.equal('dispatch_uncertain',F.get(o.operation_id).status);assert.has_error(function()F.dispatch(o.operation_id,{preparation_confirmed=true})end)end)
 it('keeps raw dispatch separate from actual production',function()local id=started();assert.are.same({},F.get(id).actual.outputs);F.stop(id);assert.are.equal('confirmed',F.confirm(id,'reviewed').status)end)
 it('confirms explicitly supplied actual facts and excludes review delay',function()local id=started();F.actual(id,facts());F.stop(id);local elapsed=F.get(id).elapsed_seconds;local o=F.confirm(id,'reviewed');assert.are.equal('confirmed',o.status);assert.are.equal(elapsed,o.elapsed_seconds);assert.are.equal(50,o.actual.outputs[1].quantity);assert.are.equal(1,#F.results_since(0));assert.has_error(function()F.actual(id,facts())end)end)
 it('accepts partial and failed zero output without inferred recipe consumption',function()local id=started();F.actual(id,facts{inputs={},outputs={},outcome='failed'});F.stop(id);local o=F.confirm(id,'failurechecked');assert.are.same({},o.actual.inputs);assert.are.same({},o.actual.outputs)end)
 it('counts only new fluid from explicit container difference',function()local id=started();F.actual(id,facts{outputs={},opening_quantity=200,closing_quantity=230,output_ref='health',unit='sip',outcome='partial'});assert.are.equal(30,F.get(id).actual.outputs[1].quantity);assert.has_error(function()F.actual(id,facts{opening_quantity=20,closing_quantity=70})end)end)
 it('validates complete evidence and finite quantities',function()local id=started();assert.has_error(function()F.actual(id,facts{quantities_confirmed=false})end);assert.has_error(function()F.actual(id,facts{inputs={{resource_ref='x',quantity=0/0,unit='unit'}}})end);assert.has_error(function()F.actual(id,facts{inputs={{resource_ref='x',quantity=-1,unit='unit'}}})end)end)
 it('freezes facts before optional accounting and retries exact facts',function()local id=started();F.actual(id,facts());F.stop(id);local attempts=0;F.setConfirmHandler(function(o)attempts=attempts+1;assert.are.equal('confirming',F.get(id).status);assert.are.equal(50,o.actual.outputs[1].quantity);if attempts==1 then error('uncertain receipt')end;return{event_id='stable'}end);assert.has_error(function()F.confirm(id,'reviewed')end);assert.has_error(function()F.actual(id,facts{outputs={}})end);F.init(path);local o=F.confirm(id,'retry');assert.are.equal('stable',o.receipt.event_id);assert.are.equal('reviewed',o.confirmation.note)end)
 it('does not post on handler installation and permits explicit late accounting',function()local id=started();F.actual(id,facts());F.stop(id);F.confirm(id,'reviewed');local n=0;F.setConfirmHandler(function()n=n+1;return{receipt='late'}end);assert.are.equal(0,n);assert.are.equal('late',F.confirm(id,'account now').receipt.receipt);assert.are.equal(1,n)end)
 it('persists guard ownership before dispatch action',function()local id=F.begin(req()).operation_id;F.setGuard(function(event)if event=='dispatch'then return{owner_run='run1'}end end);_G.send=function()assert.are.equal('run1',F.get(id).owner_run)end;F.dispatch(id,{preparation_confirmed=true});assert.are.equal('run1',F.get(id).owner_run)end)
 it('blocks actions through guards and isolates observer mutations',function()local seen;F.observe(function(_,o)seen=o;o.request.batches=999 end);local o=F.begin(req());assert.are.equal(1,F.get(o.operation_id).request.batches);assert.is_table(seen);F.setGuard(function()error('net run blocked')end);assert.has_error(function()F.dispatch(o.operation_id,{preparation_confirmed=true})end);assert.are.equal(0,#sends)end)
 it('preserves unsupported journals rather than resetting',function()local f=assert(io.open(path,'w'));f:write('{"version":99,"operations":{}}');f:close();assert.has_error(function()F.init(path)end);local h=assert(io.open(path));assert.matches('99',h:read('*a'));h:close()end)
 it('rejects multi-run dispatch operations and malformed quantity lists',function()assert.has_error(function()F.begin(req{batches=51})end);local id=started();assert.has_error(function()F.actual(id,facts{inputs={ferrum=2}})end);assert.has_error(function()F.actual(id,facts{outputs={[2]={resource_ref='health',quantity=50,unit='sip'}}})end)end)
 it('treats false send return as uncertain failure',function()local id=F.begin(req()).operation_id;_G.send=function()return false end;assert.has_error(function()F.dispatch(id,{preparation_confirmed=true})end);assert.are.equal('dispatch_uncertain',F.get(id).status)end)
 it('does not update memory when atomic rename fails',function()local rename=os.rename;os.rename=function()return nil,'failure'end;local ok=pcall(F.begin,req());os.rename=rename;assert.is_false(ok);assert.are.equal(0,#F.list())end)
 it('fails closed after invalid reinitialization without overwriting its journal',function()
  local h=assert(io.open(path,'w'));h:write('{"version":999,"operations":{}}');h:close()
  assert.has_error(function()F.init(path)end);assert.has_error(function()F.begin(req())end)
  h=assert(io.open(path));assert.equal('{"version":999,"operations":{}}',h:read('*a'));h:close()
 end)
 it('blocks overlapping dispatch without sending into a shared container',function()
  local first=started();local second=F.begin(req{request_id='two'})
  local sent=#sends;assert.has_error(function()F.dispatch(second.operation_id,{preparation_confirmed=true})end);assert.equal(sent,#sends)
  F.stop(first);F.dispatch(second.operation_id,{preparation_confirmed=true});assert.equal(sent+1,#sends)
 end)

 it('invalidates global and retained provider references on uninstall without losing saved requests',function()
  local callbacks={};local oldregister,olddelete=_G.registerNamedEventHandler,_G.deleteNamedEventHandler
  _G.registerNamedEventHandler=function(_,name,_,fn)callbacks[name]=fn end
  _G.deleteNamedEventHandler=function(_,name)callbacks[name]=nil end
  dofile('src/scripts/recipes.lua');dofile('src/scripts/fluids.lua');F=AchaeaFluids;F.init(path)
  local op=F.begin(req());local h=assert(io.open(path));local bytes=h:read('*a');h:close()
  callbacks.uninstall('', 'other-package');assert.is_table(AchaeaFluids)
  callbacks.uninstall('', 'achaea-fluids');assert.is_nil(AchaeaFluids);assert.is_nil(callbacks.uninstall)
  assert.has_error(function()F.dispatch(op.operation_id,{preparation_confirmed=true})end);assert.has_error(function()F.begin(req())end);assert.equal(0,#sends)
  h=assert(io.open(path));assert.equal(bytes,h:read('*a'));h:close()
  dofile('src/scripts/json.lua');dofile('src/scripts/recipes.lua');dofile('src/scripts/fluids.lua');F=AchaeaFluids;F.init(path);assert.equal(op.operation_id,F.begin(req()).operation_id)
  _G.registerNamedEventHandler=oldregister;_G.deleteNamedEventHandler=olddelete
 end)

 it('validates exception currency facts before accepting or freezing them',function()
  local id=started{method='brew',recipe_ref='restoration'}
  for _,bad in ipairs({{amount=0,currency_ref='gold',unit='gold'},{amount=0/0,currency_ref='gold',unit='gold'},{amount=40,unit='gold'},{amount=40,currency_ref='gold',unit='gold',unknown=true}}) do
    assert.has_error(function()F.actual(id,facts{inputs={},outputs={},outcome='failed',fees={bad}})end)
    assert.is_nil(F.get(id).actual.quantities_confirmed)
  end
  assert.has_error(function()F.actual(id,facts{fees={[2]={amount=40,currency_ref='gold',unit='gold'}}})end)
  F.actual(id,facts{inputs={},outputs={},outcome='failed',fees={{amount=40,currency_ref='gold',unit='gold'}}})
  local op=F.confirm(id);assert.equal(40,op.actual.fees[1].amount);assert.equal('failed',op.actual.outcome)
 end)

end)
