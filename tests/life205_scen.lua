-- Lifecycle / sequence / long-run scenarios (review 2.0.5 round 2, reviewer I). Used by tests/life205.lua (generated from
-- tests/matrix205.lua by mk_life.py). A scenario is a coroutine resumed once per frame, after the invariants of the frame.
local S={scripts={},prepare={}}
local function finite(x) return type(x)=='number' and x==x and x>-math.huge and x<math.huge end
-- ---------------------------------------------------------------- flat dump of every scalar (differential comparison)
local function flat(out,prefix,root,n,skip)
 local seen={[_G]=true}
 for _,mod in pairs(package.loaded) do if type(mod)=='table' then seen[mod]=true end end
 -- breadth first, keys sorted: an alias is always named after its shortest path (same name in two runs)
 local queue={{root,prefix,0}}; local head=1
 if type(root)~='table' then return end
 seen[root]=true
 while queue[head] do
  local t,path,depth=queue[head][1],queue[head][2],queue[head][3]; queue[head]=nil; head=head+1
  local big=#t>=40
  local keys={}
  for k in pairs(t) do local tk=type(k); if (tk=='string' or tk=='number' or tk=='boolean') and not (depth==0 and skip and skip[k]) and not (big and tk=='number' and k>n) then keys[#keys+1]=k end end
  table.sort(keys,function(x,y) local tx,ty=type(x),type(y); if tx~=ty then return tx<ty end; if tx=='boolean' then return (x and 1 or 0)<(y and 1 or 0) end; return x<y end)
  for _,k in ipairs(keys) do
   local v=t[k]; local tk=type(k)
   local p=path..(tk=='number' and '['..k..']' or '.'..tostring(k))
   local tv=type(v)
   if tv=='table' then if not seen[v] and depth<8 then seen[v]=true; queue[#queue+1]={v,p,depth+1} end
   elseif tv=='number' then out[p]=(v~=v) and 'NaN' or string.format('%.9g',v)
   elseif tv=='boolean' then out[p]=v and 'true' or 'false'
   elseif tv=='string' then out[p]='s:'..v:sub(1,60):gsub('[%c'..string.char(128)..'-'..string.char(255)..']','?') end
  end
 end
end
-- ---------------------------------------------------------------- api
function S.api(get,set,X)
 local h,W,R,cfg,ev,fail=X.h,X.W,X.R,X.cfg,X.ev,X.fail
 local api={h=h,W=W,R=R,ev=ev,X=X,cfg=cfg}
 local fr,t,dt=0,0,0
 function api._frame(f,simT,d) fr=f; t=simT; dt=d end
 function api.e() local e=get(); return e end
 function api.g() local _,g=get(); return g end
 function api.host() local _,_,hs=get(); return hs end
 function api.now() return t end
 function api.fr() return fr end
 function api.frame(count) for _=1,(count or 1) do coroutine.yield() end end
 function api.wait(seconds) local to=t+seconds; while t<to-1e-9 do coroutine.yield() end end
 function api.waitUntilT(when) while t<when-1e-9 do coroutine.yield() end end
 function api.waitUntil(name,fn,timeout)
  local to=t+(timeout or 60)
  while t<to do if fn() then R.marks[name]=math.floor(t*100)/100; return true end; coroutine.yield() end
  R.marks[name]=false; return false
 end
 function api.note(key,value) R.notes[key]=value end
 function api.event(name,seconds,opts) local o=ev[name]; if not o then return end; o.from=W.t; o.to=W.t+seconds; if opts then for k,v in pairs(opts) do o[k]=v end end end
 function api.stopEvent(name) if ev[name] then ev[name].to=-math.huge end end
 -- settings written as the window does: stored (the next load reads them)
 function api.persist() local hs=api.host(); hs.dirty=true; hs.dirtyAt=0; hs.lastSave=-math.huge end
 local function fire(restart) for fn in pairs(h.sessions) do local ok,err=pcall(fn,W.sessIndex-1,restart) ; if not ok then fail('update_throw','onSessionStart',-1,'',err) end end end
 -- session change: index of cfg.sessions (same index = restart). cb: 'after' (default: the game shows the new session, then
 -- calls ac.onSessionStart, then the update), 'none' (callback never called), 'early' (callback, some updates, then the
 -- new session), 'late' (new session, some updates, then the callback).
 function api.session(index,opts)
  opts=opts or {}
  local restart=index==W.sessIndex
  local cb=opts.cb or 'after'
  local function world() W.sessIndex=index; W.sessT0=W.t; W.sessGen=W.sessGen+1; if opts.span then W.sessSpan=opts.span end end
  if cb=='early' then fire(restart); api.frame(opts.lag or 3); world()
  elseif cb=='late' then world(); api.frame(opts.lag or 3); fire(restart)
  elseif cb=='none' then world()
  else world(); W.fireSession=restart and 'restart' or 'next' end
 end
 -- what the app wrote and left in the fake game (soft failure 'residue:<label>')
 function api.residue(label,opts)
  opts=opts or {}
  local n=X.n; local found=0
  local function left(i,kind,value) found=found+1; local c=h.cars[i]; fail('residue',label..': '..kind,i+1,value,string.format('left in the game (%s): car in pit lane %s, box %s, %.0f km/h',label,tostring(c.isInPitlane),tostring(c.isInPit),c.speedKmh or -1),not opts.hard) end
  for i=1,n-1 do
   local c=h.cars[i]
   if math.abs(h.offsets[i] or 0)>1e-9 then left(i,'offset',h.offsets[i]) end
   if (h.speedLimits[i] or 1e9)<1e9 then left(i,'top speed',h.speedLimits[i]) end
   if (h.throttleLimits[i] or 1)<1 then left(i,'throttle limit',h.throttleLimits[i]) end
   if (h.controls[i].brake or 0)>0 then left(i,'brake',h.controls[i].brake) end
   if h.parked[i] then left(i,'no input (parked)','true') end
   if h.pitRequests[i] then left(i,'pit request','true') end
   if h.drsBlocks[i] then left(i,'DRS blocked','true') end
   if (h.grips[i] or 1.2)~=1.2 then left(i,'grip',h.grips[i]) end
   if (W.stopUntil[i] or 0)>W.t+0.5 then left(i,'stop counter',string.format('%.1f s',W.stopUntil[i]-W.t)) end
   if (W.delayUntil[i] or 0)>W.t+0.5 and not opts.delays then left(i,'time to start',string.format('%.1f s',W.delayUntil[i]-W.t)) end
   local q=h.fuelRequests[i]; if q and q.fuel~=math.huge then left(i,'requested fuel',q.fuel) end
   local b=h.laneBase[i]
   if b then
    if b.level and math.abs((c.aiLevel or 0)-b.level)>1e-6 then left(i,'level',string.format('%.4f, was %.4f',c.aiLevel or -1,b.level)) end
    if b.aggression and math.abs((c.aiAggression or 0)-b.aggression)>1e-6 then left(i,'aggression',string.format('%.4f, was %.4f',c.aiAggression or -1,b.aggression)) end
   end
  end
  if h.drsBlocks[0] then found=found+1; fail('residue',label..': DRS of the player blocked',1,'true','',not opts.hard) end
  if (h.flag or 0)~=0 then found=found+1; fail('residue',label..': flag override',-1,h.flag,'',not opts.hard) end
  if h.blocked>0 and opts.messages then found=found+1; fail('residue',label..': system messages still blocked',-1,h.blocked,'',not opts.hard) end
  if h.hudHidden.sessionTime and opts.messages then found=found+1; fail('residue',label..': session box of AC still hidden',-1,'true','',not opts.hard) end
  R.notes['residue:'..label]=found
  return found
 end
 -- reload of the script. release: ac.onRelease callbacks called first (CSP unloads the script); false: the Lua state
 -- is lost without a word (script error, crash). fresh: modules read again (new Lua state). newGame: ac.store emptied.
 function api.reload(opts)
  opts=opts or {}
  if opts.release~=false then
   h.releasing=true
   local any=false
   for fn in pairs(h.releases) do any=true; local ok,err=pcall(fn); if not ok then fail('update_throw','onRelease',-1,'',err) end end
   if not any then local ok,err=pcall(HUMANAI.release); if not ok then fail('update_throw','release',-1,'',err) end end
   h.releasing=false
   if opts.residue~=false then api.residue('after release'..(opts.tag and ' '..opts.tag or ''),{messages=true}) end
  end
  -- everything a script holds dies with its Lua state
  h.releases={}; h.sessions={}; h.messageListeners={}; h.guiWatchers={}; h.blocked=0
  if opts.newGame then
   h.values={}
   -- review 2.0.5 r3 K: a new game is a new acs.exe process (docs/API_NOTES.md: ac.store survives an app reload, not a
   -- game restart): every physics override of the previous process is gone too. Before: the fake game kept the old
   -- instance's offsets, top speeds, levels... while ac.store (the recovery rows that name them) was emptied, a state the
   -- real game cannot produce. Stored settings (h.storage) and files (h.files) are kept: they live on disk.
   for i=1,X.n-1 do
    local c=h.cars[i]; local b=h.laneBase[i]
    if b then if b.level then c.aiLevel=b.level end; if b.aggression then c.aiAggression=b.aggression end end
    h.offsets[i]=nil; h.speedLimits[i]=nil; h.throttleLimits[i]=nil; h.parked[i]=nil; h.pitRequests[i]=nil; h.drsBlocks[i]=nil; h.drsOpen[i]=nil
    h.grips[i]=nil; h.fuelRequests[i]=nil; h.stops[i]=nil; h.startDelays[i]=nil; W.stopUntil[i]=0; W.delayUntil[i]=0
    h.releasing=true; h.controls[i].brake=0; h.releasing=false
    c.position.x=0
   end
   if h.drsBlocks then h.drsBlocks[0]=nil end
   h.laneBase={}; h.flag=0; h.sim.raceFlagType=h.nativeFlag or 0; h.hudHidden={}
  end
  if opts.before then opts.before() end
  if opts.fresh~=false then X.freshModules() end
  local ok,err=pcall(function() assert(loadstring(X.source,'=AdvancedIA.lua'))() end)
  if not ok then fail('update_throw','load (reload)',-1,'',err); error('reload failed: '..tostring(err),0) end
  set(); W.resync=true; W.loadGen=(W.loadGen or 1)+1
  if opts.reconfig then W.reconfig=fr+3 end
 end
 function api.appOff() api.g().enabled=false end
 function api.appOn() api.g().enabled=true end
 function api.panic(on)
  local e=api.e(); W.panicWanted=on; e.panic=on
  if not on then local _,_,E=X.getK(); E.reset(e,e.time,true) end
 end
 function api.cars(count) h.sim.carsCount=count end
 function api.teleport(i,meters) local w=W.cars[i]; if w then w.d=w.d+meters end end
 function api.dtFn(fn) W.dtFn=fn end
 function api.dump(label)
  local e,g,hs=get(); local out={}
  flat(out,'e',e,X.n+1,{log=true,frame=true,profiles=true,g=true,p=true,stats=true})
  flat(out,'g',g,X.n+1); flat(out,'p',e.p,X.n+1)
  flat(out,'host',hs,X.n+1,{caps=true,timer=true,stores=true,presetStores=true,presets=true,aiFunctions=true,updater=true,updatePort=true,cspgui=true})
  flat(out,'frame',e.frame,X.n+1,{})
  local game={offsets=h.offsets,speedLimits=h.speedLimits,throttleLimits=h.throttleLimits,parked=h.parked,pitRequests=h.pitRequests,drsBlocks=h.drsBlocks,grips=h.grips,
   startDelays={},stops={},flag=h.flag,blocked=h.blocked,brake={},level={},aggression={},compound={},rainTyres={},fuelReq={}}
  for i=1,X.n-1 do local c=h.cars[i]
   game.brake[i]=h.controls[i].brake or 0; game.level[i]=c.aiLevel; game.aggression[i]=c.aiAggression; game.compound[i]=c.compoundIndex; game.rainTyres[i]=c.isAIUsingRainTyres
   game.stops[i]=math.max(0,(W.stopUntil[i] or 0)-W.t); game.startDelays[i]=math.max(0,(W.delayUntil[i] or 0)-W.t)
   local q=h.fuelRequests[i]; game.fuelReq[i]=q and q.fuel~=math.huge and q.fuel or -1
  end
  flat(out,'game',game,1e9)
  R.dumps[label]=out
 end
 -- states of the app used as "awkward moments"
 local cond={}
 function cond.formation() local f=api.e().formation; return f~=nil and f.phase=='lap' end
 function cond.lights() local e=api.e(); return (e.formation~=nil and e.formation.phase=='lights') or (e.grid~=nil and e.grid.phase=='lights') end
 function cond.gridPhase() local e=api.e(); return (e.formation~=nil and (e.formation.phase=='grid' or e.formation.phase=='lights')) or (e.grid~=nil and (e.grid.phase=='grid' or e.grid.phase=='lights')) end
 function cond.sc() local t2=api.e().incidents; return t2.neutral==true and t2.neutralMode=='sc' end
 function cond.neutral() return api.e().incidents.neutral==true end
 function cond.red() return api.e().incidents.red==true end
 function cond.yellow() return (api.e().incidents.zoneCount or 0)>0 end
 function cond.calib() return (api.host().calibrationIndex or 0)>0 end
 function cond.tow() local f=X.frameNo(); for _,at in pairs(X.towFrame) do if f-at<=2 then return true end end return false end
 function cond.pit() local e=api.e(); for i=1,X.n-1 do local w=W.cars[i]; if w.mode=='box' and not w.sc and h.sim.isSessionStarted and w.boxUntil>W.t and w.boxUntil<W.t+30 and (e.commands[i+1].rulePit or h.pitRequests[i] ) then return true end end return false end
 function cond.pitlane() for i=1,X.n-1 do if W.cars[i].mode=='lane' then return true end end return false end
 function cond.overtake() local e=api.e(); for i=1,X.n do local s=e.states[i].state; if s=='OVT_OUT' or s=='OVT_HOLD' then return true end end return false end
 function cond.offsets() for i=1,X.n-1 do if math.abs(h.offsets[i] or 0)>0.2 then return true end end return false end
 function cond.finished() return h.sim.isSessionFinished==true end
 function cond.countdown() return h.sim.isSessionStarted==false end
 function cond.quiet() return true end
 api.cond=cond
 return api
end
-- ---------------------------------------------------------------- arming of the awkward moments
-- each: arm(api) starts what leads to the moment ; cond name ; maxWait
local moments={
 quiet={cond='quiet',wait=0},
 countdown={cond='countdown',wait=0,at=2},
 formation={cond='formation',wait=40},
 lights={cond='lights',wait=400},
 gridPhase={cond='gridPhase',wait=400},
 sc={cond='sc',wait=240,arm=function(api) api.event('stop',600) end},
 neutral={cond='neutral',wait=240,arm=function(api) api.event('stop',600) end},
 red={cond='red',wait=240,arm=function(api) api.event('block',900,{cars={1,2,3,4}}) end},
 yellow={cond='yellow',wait=120,arm=function(api) api.event('spin',30) end},
 tow={cond='tow',wait=300,arm=function(api) api.event('stop',600) end},
 pit={cond='pitlane',wait=200,arm=function(api) api.event('pit',120) end},
 overtake={cond='overtake',wait=200,arm=function(api) api.event('slow',200) end},
 offsets={cond='offsets',wait=200,arm=function(api) api.event('slow',200) end},
 -- 2.0.7 (décision du pilote du 3 décembre) : 400 s (avant 120) : avec le déclencheur des attaques sur l'écart en temps, les
 -- IA restent un peu plus longtemps en file et la mesure du sens latéral démarre à 154 s au lieu de 130 s.
 calib={cond='calib',wait=400},
 finished={cond='finished',wait=600},
}
S.moments=moments
-- waits for the moment (awkward run) or for the recorded time (baseline run, cfg.T) ; returns true when reached
local function reach(api,cfg)
 local m=moments[cfg.moment or 'quiet']
 api.waitUntilT(cfg.armAt or 20)
 if cfg.T then
  -- baseline: same times, nothing armed (cfg.armBaseline: the event is armed too, only the lifecycle action differs)
  if cfg.armBaseline and m.arm then m.arm(api) end
  while api.fr()<cfg.T do coroutine.yield() end; api.R.notes.T=api.fr(); return true
 end
 if m.arm then m.arm(api) end
 local ok=api.waitUntil('moment',api.cond[m.cond],m.wait+(m.at or 0))
 api.R.notes.T=api.fr(); api.R.notes.reached=ok; api.R.notes.Tsec=api.now()
 return ok
end
-- ---------------------------------------------------------------- scripts
-- sequence: session 1, awkward moment, change to cfg.target (index in cfg.sessions), then observe
S.scripts.awk=function(api,cfg)
 api.frame(4); api.persist()
 local ok=reach(api,cfg)
 api.dump('pre')
 -- the awkward event ends with the session (AC repairs and replaces every car)
 for name in pairs(api.ev) do api.stopEvent(name) end
 api.session(cfg.target or 1,{cb=cfg.cb,lag=cfg.lag})
 api.frame(2); api.dump('post0')
 api.wait(2); api.dump('post2')
 api.stopEvent('stop'); api.stopEvent('block'); api.stopEvent('spin'); api.stopEvent('pit'); api.stopEvent('slow')
 api.wait(13); api.dump('post15')
 api.wait(cfg.tail or 25)
 api.dump('end')
end
-- whole weekend with a change at an awkward moment of every session, restart of the race, back to practice
S.scripts.weekend=function(api,cfg)
 api.frame(4); api.persist()
 local plan=cfg.plan or {{'yellow',2},{'pit',3},{'sc',3},{'red',3},{'formation',1},{'quiet',2},{'quiet',3},{'finished',1}}
 for k,step in ipairs(plan) do
  local m=moments[step[1]]
  api.wait(cfg.gap or 15)
  if m.arm then m.arm(api) end
  api.waitUntil('step'..k..':'..step[1],api.cond[m.cond],m.wait)
  api.session(step[2],{cb=step[3] or cfg.cb})
  api.wait(2)
  for name in pairs(api.ev) do api.stopEvent(name) end
 end
 api.wait(30)
end
-- lifecycle action at an awkward moment
S.scripts.life=function(api,cfg)
 local h,W=api.h,api.W
 api.frame(4); api.persist()
 reach(api,cfg)
 local act=cfg.action
 api.dump('pre')
 if act=='appoff' then
  api.appOff(); api.wait(cfg.off or 8); api.residue('app off'); api.dump('off'); api.wait(4); api.appOn()
 elseif act=='panic' then
  api.panic(true); api.wait(cfg.off or 8); api.residue('panic'); api.wait(4); api.panic(false)
 elseif act=='reload' then api.reload({})
 elseif act=='reload-hard' then api.reload({release=false})
 elseif act=='reload-same' then api.reload({fresh=false})
 elseif act=='newgame' then api.reload({newGame=true})
 elseif act=='newgame-hard' then api.reload({release=false,newGame=true})
 -- review 2.0.5 r3 K: fewer cars or a single AI in the next launch (the real counterpart of 'fewer' / 'one': carsCount
 -- is fixed for a process, so a different count means a new game; settings and track files kept)
 elseif act=='newgame-fewer' then api.reload({newGame=true,before=function() api.cars(math.max(2,api.X.n-3)) end})
 elseif act=='newgame-one' then api.reload({newGame=true,before=function() api.cars(2) end})
 elseif act=='newgame-hard-fewer' then api.reload({release=false,newGame=true,before=function() api.cars(math.max(2,api.X.n-3)) end})
 elseif act=='reload-twice' then api.reload({}); api.frame(1); api.reload({tag='second'})
 elseif act=='reload-hard-twice' then api.reload({release=false}); api.frame(2); api.reload({release=false})
 elseif act=='pause' then api.event('pause',cfg.long or 900); api.wait((cfg.long or 900)+0.5)
 elseif act=='replay' then api.event('replay',cfg.long or 60); api.wait((cfg.long or 60)+0.5)
 elseif act=='pause-replay' then api.event('pause',20); api.event('replay',40); api.wait(41)
 elseif act=='online' then api.event('online',20); api.wait(21)
 elseif act=='menu' then api.event('menu',20); api.wait(21)
 elseif act=='fewer' then api.cars(math.max(2,api.X.n-3)); api.wait(20); api.cars(api.X.n)
 elseif act=='fewer-stay' then api.cars(math.max(2,api.X.n-3))
 elseif act=='one' then api.cars(1); api.wait(10); api.cars(api.X.n)
 elseif act=='teleport' then for i=1,api.X.n-1,2 do api.teleport(i,(i%3-1)*500+250) end
 elseif act=='teleport-pit' then for i=1,api.X.n-1,3 do local w=W.cars[i]; w.mode='box'; w.v=0; w.boxUntil=W.t+6 end
 elseif act=='disconnect' then for i=2,api.X.n-1,3 do h.cars[i].isConnected=false end; api.wait(15); for i=2,api.X.n-1,3 do h.cars[i].isConnected=true end
 elseif act=='swap' then
  -- the player hands his car to the AI, then takes it back
  api.X.setPlayer('ai'); api.wait(20); api.X.setPlayer('drive')
 elseif act=='track' then api.reload({newGame=true,before=function() ac.getTrackID=function() return 'other_track' end; ac.readDataFile=function() return '' end; h.trackLayout='gp' end})
 elseif act=='track-live' then ac.getTrackID=function() return 'other_track' end; ac.readDataFile=function() return '' end; h.trackLayout='gp'
 elseif act=='length' then h.sim.trackLengthM=h.sim.trackLengthM*0.5; api.wait(5); h.sim.trackLengthM=h.sim.trackLengthM*2
 elseif act=='time-back' then h.sim.currentSessionTime=0
 end
 api.frame(2); api.dump('post0')
 api.wait(15); api.dump('post15')
 for name in pairs(api.ev) do if name~='pause' and name~='replay' then api.stopEvent(name) end end
 api.wait(cfg.tail or 30)
 api.dump('end')
end
-- long run: events on a period, periodic samples
S.scripts.long=function(api,cfg)
 local W=api.W
 api.frame(4); api.persist()
 local period=cfg.eventPeriod or 240
 local list=cfg.events or {{'slow',60},{'pit',60},{'spin',20},{'stop',90},{'contact',2},{'flash',6},{'cut',10},{'contactPlayer',2},{'block',120}}
 local k=0
 local total=cfg.total or 3600
 while api.now()<total do
  if cfg.dumpAt and api.now()<cfg.dumpAt and api.now()+period>=cfg.dumpAt then
   -- dump just after the re-base, then go on with the events
   api.waitUntilT(cfg.dumpAt); api.dump('rebased')
  end
  k=k+1
  local evn=list[(k-1)%#list+1]
  api.event(evn[1],evn[2])
  if cfg.pauses and k%5==0 then api.event('pause',3) end
  if cfg.dumpAt and not api.R.dumps.rebased and api.now()>=cfg.dumpAt then api.dump('rebased') end
  if cfg.replays and k%7==0 then api.event('replay',5) end
  api.wait(period)
 end
end
-- same events at fixed times, for the comparison of two runs that differ by K.timeWrap only
S.scripts.wrap=function(api,cfg)
 api.frame(4); api.persist()
 local plan=cfg.plan or {{40,'slow',60},{130,'pit',60},{200,'spin',20},{260,'stop',200},{500,'contact',2},{520,'pit',60},{600,'slow',90},{700,'block',150},{900,'flash',6},{950,'stop',120},{1100,'pit',60}}
 for _,step in ipairs(plan) do api.waitUntilT(step[1]); api.event(step[2],step[3]) end
 api.waitUntilT(cfg.total or 1300)
 api.dump('end')
end
-- frame-time extremes
S.scripts.dt=function(api,cfg)
 api.frame(4); api.persist()
 local mode=cfg.mode
 local dt0=cfg.dt or 1/30
 local fns={
  zeros=function(fr) return fr%7<3 and 0 or dt0 end,
  tiny=function(fr) return fr%2==0 and 1e-7 or dt0 end,
  alltiny=function() return 1e-4 end,
  cap=function() return 0.25 end,
  overcap=function(fr) return fr%5==0 and 0.2500001 or 0.25 end,
  alt=function(fr) return fr%2==0 and 0.25 or 1e-4 end,
  alt2=function(fr) return fr%3==0 and 0.25 or fr%3==1 and 0 or 0.001 end,
  neg=function(fr) return fr%11==0 and -dt0 or dt0 end,
  nan=function(fr) return fr%13==0 and 0/0 or fr%17==0 and math.huge or dt0 end,
  huge=function(fr) return fr%40==0 and 5 or dt0 end,
  ramp=function(fr) return 0.0005+0.2495*((fr%200)/199) end,
  fps1000=function() return 0.001 end,
  fps4=function() return 0.25 end,
  fps500=function() return 0.002 end,
 }
 api.dtFn(fns[mode])
 local list={{'slow',40},{'pit',40},{'stop',60},{'spin',15},{'block',60}}
 local k=0
 local total=cfg.total or 400
 while api.now()<total do k=k+1; local evn=list[(k-1)%#list+1]; api.event(evn[1],evn[2]); api.wait(cfg.eventPeriod or 70) end
end
-- ---------------------------------------------------------------- stored data (family store)
local function lcg(seed) local x=seed%2147483647; if x<=0 then x=x+2147483646 end; return function(a,b) x=(x*48271)%2147483647; local u=(x-1)/2147483646; if a then return a+math.floor(u*(b-a+1)) end return u end end
local function badValue(r)
 local k=r(1,14)
 return ({0/0,math.huge,-math.huge,-1e12,1e12,'x',true,false,'',string.rep('z',5000),{},-0.5,7.25,'1'})[k]
end
local function storeOf(h,prefix) local t=h.storage[prefix]; if not t then t={}; h.storage[prefix]=t end; return t end
S.prepare.empty=function(h) end
S.prepare['g-types']=function(h,cfg)
 local C=require('src/config'); local r=lcg(cfg.seed or 1); local g=storeOf(h,'humanai:g:')
 for key in pairs(C.globalDefaults) do if r()<0.6 then g[key]=badValue(r) end end
end
S.prepare['g-newer']=function(h) local g=storeOf(h,'humanai:g:'); g.dataRevision=999; g.schemaVersion=99; g.offsetSign=-1; g.sideSign=-1; g.futureKey='abc' end
S.prepare['g-old']=function(h,cfg) local g=storeOf(h,'humanai:g:'); g.dataRevision=cfg.rev or 3; g.offsetSign=0; g.sideSign=0; g.presetsUsed=true
 local p=storeOf(h,'humanai:p:C:'); p.configured=true; p.schemaVersion=2; p.section_general=true end
S.prepare['g-bounds']=function(h) local g=storeOf(h,'humanai:g:'); g.overlayScale=99; g.overlayX=-50; g.panelOpacity=101; g.seed=2^40; g.dataRevision=-3; g.offsetSign=1; g.sideSign=-1; g.manualProfile='C'; g.autoProfile=false end
S.prepare['p-types']=function(h,cfg)
 local C=require('src/config'); local r=lcg((cfg.seed or 1)*7)
 for _,pr in ipairs(C.profiles) do local p=storeOf(h,'humanai:p:'..pr..':')
  for _,sch in ipairs(C.schema) do if r()<0.5 then p[sch.key]=badValue(r) end end
  for _,grp in ipairs(C.sections) do if r()<0.5 then p['section_'..grp]=badValue(r) end end
  if r()<0.3 then p.schemaVersion=badValue(r) end
 end
end
S.prepare['p-extreme']=function(h,cfg)
 local C=require('src/config'); local r=lcg((cfg.seed or 1)*13)
 for _,pr in ipairs(C.profiles) do local p=storeOf(h,'humanai:p:'..pr..':')
  for _,sch in ipairs(C.schema) do
   if sch.min then p[sch.key]=r()<0.5 and sch.min or sch.max elseif sch.choices then p[sch.key]=sch.choices[r(1,#sch.choices)] else p[sch.key]=r()<0.5 end
  end
  for _,grp in ipairs(C.sections) do p['section_'..grp]=true end
  p.configured=true; p.schemaVersion=C.version
 end
 local g=storeOf(h,'humanai:g:'); g.dataRevision=C.dataRevision; g.offsetSign=-1; g.sideSign=-1
end
S.prepare.custom=function(h,cfg)
 local r=lcg((cfg.seed or 1)*17)
 for i=1,6 do local c=storeOf(h,'humanai:custom:'..i..':')
  c.name=({'ok','',string.rep('n',400),'a\nb','x'})[r(1,5)]; c.profile=({'C','Z','J',3})[r(1,4)]; c.schemaVersion=({1,99,'x',0/0})[r(1,4)]; c.revision=({0,1e9,-1,'x'})[r(1,4)]
  c.p_seed=badValue(r); c.p_classPatterns=badValue(r); c.g_levelMode=badValue(r); c.p_section_general=badValue(r)
 end
end
-- ac.store keys of the app: recovery, race checkpoints, preset session ; same session index as the run (0)
local junk={'', '0', '0\n', '0\n1', '0\n1,model_1,abc', '0;F;D\n1,model_1,0.9,0.5,0.3,1,1,1,1,1,1,1,1,1,1,1,1,9999999999,1',
 '0\n999,x,1,1,1,1,1,1,1,1', '0\n2,gt3_evo,nan,inf,-inf,1,1,1,1,1', '0\n2,gt3_evo,0.9,0.5,1e308,1,1,1,1,1', '0\n'..string.rep('3,gt3_evo,0.9,0.5,0.2,1,1,1,1,1\n',3000),
 string.rep('\n',70000), '0\n*sprint,1,abc,def,1', '0\n*sprint,u', '0\nx,99999999999999999999', '0\n'..string.rep('a,1\n',5000), '0 garbage \0 \255\254',
 '0\n2,proto_lmh,0.9,0.5,0.4,1,1,1,1,1,1,0,0,0,1,1,1,30,0'}
S.prepare.stores=function(h,cfg)
 local r=lcg((cfg.seed or 1)*31)
 for _,key in ipairs({'humanai:recovery','humanai:pits','humanai:penalties','humanai:strategy','humanai:sanctions','humanai:presetsession'}) do h.values[key]=junk[r(1,#junk)] end
end
-- per-track files (zones, pace, danger) and the preset file: present and corrupt, or too big
S.prepare.files=function(h,cfg)
 local r=lcg((cfg.seed or 1)*37)
 local bodies={'', '[x', '\0\0\0', string.rep('[zone]\nstart=0.1\nend=0.2\n',3000), string.rep(' ',300000), '[meta]\nformat=1\ntrack=test\nlength=2000\n[zone_1]\nstart=nan\nend=inf\nkind=x\n',
  '[meta]\nformat=99\n', '[meta]\nformat=1\ntrack=test\nlayout=\nlength=2000\n'..string.rep('[s]\nk=v\n',600), string.rep('a',20000), '[meta]\nformat=1\ntrack=test\nlength=-1\n[bins]\n1=1e400\n'}
 local load,exists,size=io.load,io.fileExists,io.fileSize
 local chosen={}
 local function track(path) return type(path)=='string' and (path:find('[\\/]tracks[\\/]') or path:find('[\\/]pace[\\/]') or path:find('[\\/]danger[\\/]') or path:find('presets%.ini')) and not path:find('refused',1,true) end
 io.load=function(path) if track(path) and h.files[path]==nil then chosen[path]=chosen[path] or bodies[r(1,#bodies)]; return chosen[path] end return load(path) end
 io.fileExists=function(path) if track(path) and h.files[path]==nil then return true end return exists(path) end
 io.fileSize=function(path) if track(path) and h.files[path]==nil then chosen[path]=chosen[path] or bodies[r(1,#bodies)]; return #chosen[path] end return size(path) end
 S.filesChosen=chosen
end
-- check of what the app stored: every stored setting valid (no garbage written back)
function S.checkStored(api)
 local C=require('src/config'); local h=api.h; local bad={}
 local g=h.storage['humanai:g:']
 if g then local _,errs=C.validateGlobals(g); if errs>0 then local list={}; for key,d in pairs(C.globalDefaults) do local v=rawget(g,key); if v~=nil and type(v)~=type(d) then list[#list+1]=key end end; bad[#bad+1]='globals: '..errs..' invalid '..table.concat(list,',') end end
 for _,pr in ipairs(C.profiles) do local p=h.storage['humanai:p:'..pr..':']
  if p then local _,errs=C.validate(pr,p); if errs>0 then local list={}
   for _,sch in ipairs(C.schema) do local v=rawget(p,sch.key); if v~=nil then local ok; if sch.min then ok=type(v)=='number' and v==v and v>=sch.min and v<=sch.max elseif sch.choices then ok=false; for _,c in ipairs(sch.choices) do if c==v then ok=true end end else ok=type(v)=='boolean' end; if not ok then list[#list+1]=sch.key..'='..tostring(v):sub(1,20) end end end
   bad[#bad+1]=pr..': '..errs..' invalid '..table.concat(list,','):sub(1,300) end end
 end
 for _,msg in ipairs(bad) do api.X.fail('stored_garbage',msg:sub(1,60),-1,'',msg) end
 api.R.notes.storedBad=(api.R.notes.storedBad or 0)+#bad
end
S.scripts.store=function(api,cfg)
 api.frame(30)
 api.event('slow',30)
 api.wait(cfg.run or 20)
 api.persist(); api.wait(3)
 S.checkStored(api)
 api.R.notes.storageErrors1=api.host().storageErrors
 api.reload({residue=false})
 api.wait(cfg.run or 20)
 api.persist(); api.wait(3)
 S.checkStored(api)
 api.R.notes.storageErrors2=api.host().storageErrors
end
return S
