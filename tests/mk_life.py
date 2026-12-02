"""Builds tests/life205.lua (lifecycle / sequence / long-run driver, review 2.0.5 round 2, reviewer I) from
tests/matrix205.lua by exact textual replacements, so that the world model and the per-frame invariants of the
configuration bench stay ONE source. Usage: python mk_life.py <tree>   (writes <tree>/tests/life205.lua)

What changes compared with matrix205.lua:
  - sessions are scripted (api.session) instead of derived from the time; ac.onSessionStart callbacks are called;
  - events (stopped car, block, spin, pause, replay, online, pit, slow...) are started by the script (api.event);
  - a scenario is a Lua coroutine (tests/life205_scen.lua) resumed once per frame, with an api to act on the fake game
    and on the app (reload with or without release and with fresh modules, app off, panic, pause, replay, online,
    cars count, teleport, track change, dt function) and to wait for a state of the app (formation lap, lights,
    safety car, red flag, lateral measure, tow, pit stop, overtake);
  - api.dump(label): flat dump of every scalar reachable from the engine, the applier and the fake game, for the
    differential comparison (same script with / without the awkward event) done by life205.py;
  - journal lines are kept with their frame and the session generation;
  - heap (collectgarbage('count')) and table sizes can be sampled on a period (cfg.sampleEvery, simulated seconds).
"""
import sys
from pathlib import Path

tree = Path(sys.argv[1])
src = (tree / 'tests' / 'matrix205.lua').read_text(encoding='utf-8')
n_done = 0


def rep(old, new, count=1):
    global src, n_done
    assert src.count(old) == count, (src.count(old), old[:90])
    src = src.replace(old, new)
    n_done += 1


# ---- fake game: the folder of the kept danger zones (src/dangerfile.lua) is unknown to tests/host.lua (every write refused)
rep(""" local h=H.create(true,{rightHanded=not lh})
""", """ local h=H.create(true,{rightHanded=not lh})
 do local save,del=io.save,io.deleteFile
  local function danger(path) return type(path)=='string' and (path:match('.danger.[%w_%-]+%.ini$') or path:match('.danger.[%w_%-]+%.ini%.bak$')) and true or false end
  io.save=function(path,data,ensure)
   if danger(path) then assert(type(data)=='string' and ensure==true,'track file write'); if h.trackReadonly then return false end
    if h.files[path]~=nil then h.files[path..'.bak']=h.files[path] end; h.files[path]=data; h.trackWrites=(h.trackWrites or 0)+1; return true end
   return save(path,data,ensure)
  end
  io.deleteFile=function(path) if danger(path) then h.files[path]=nil; return true end; return del(path) end
 end
""")
# ---- sessions: scripted
rep(""" local sessions
 local kinds={J={1,'Track Day'},P={1,'Practice'},Q={2,'Qualifying'},C={3,'Race'},H={4,'Hotlap'}}
 if scenario=='weekend' then sessions={{'P',0.30},{'Q',0.30},{'C',0.40}} else sessions={{profile,1}} end
""", """ local sessions={}
 local kinds={J={1,'Track Day'},P={1,'Practice'},Q={2,'Qualifying'},C={3,'Race'},H={4,'Hotlap'}}
 for k,kind in ipairs(cfg.sessions or {profile}) do sessions[k]={kind,1} end
""")
rep(""" local function sessionOf(t)
  local acc=0
  for k,sdef in ipairs(sessions) do local span=sdef[2]*Ttotal; if t<acc+span or k==#sessions then return k,sdef[1],acc,span end; acc=acc+span end
 end
""", """ W.sessIndex=1; W.sessT0=0; W.sessSpan=cfg.sessionSpan or Ttotal; W.sessGen=1
 local function sessionOf(t) return W.sessIndex,sessions[W.sessIndex][1],W.sessT0,W.sessSpan end
""")
# ---- events: started by the script
rep(""" local ev={}
 local function window(a,b) return function(u) return u>=a and u<b end end
 if scenario~='quiet' then
  ev.stop={car=pickAI(1),on=window(0.15,cfg.longStop and 0.75 or 0.42)}
  ev.flash={on=window(0.20,0.23)}
  ev.spin={car=pickAI(2),on=window(0.25,0.29)}
  ev.contact={a=pickAI(3),b=pickAI(4),on=window(0.30,0.31)}
  ev.contactPlayer={a=pickAI(5),on=window(0.32,0.33)}
  ev.pause={on=window(0.36,0.38)}
  ev.replay={on=window(0.40,0.42)}
  ev.pit={car=pickAI(6),on=window(0.50,0.56)}
  ev.slow={car=pickAI(7),on=window(0.60,0.80)}
  ev.cut={car=pickAI(8),on=window(0.66,0.70)}
  if cfg.rain then ev.rain={on=window(0.48,2)} end
  if cfg.block and AIcount>=4 then ev.block={cars={pickAI(1),pickAI(9),pickAI(10),pickAI(11)},on=window(0.15,cfg.longStop and 0.75 or 0.42)} end
 end
""", """ local function timed(car) local o={car=car,from=math.huge,to=-math.huge}; o.on=function() return W.t>=o.from and W.t<o.to end; return o end
 local ev={stop=timed(pickAI(1)),flash=timed(),spin=timed(pickAI(2)),contact=timed(),contactPlayer=timed(),pause=timed(),replay=timed(),
  pit=timed(pickAI(6)),slow=timed(pickAI(7)),cut=timed(pickAI(8)),online=timed(),menu=timed()}
 ev.contact.a=pickAI(3); ev.contact.b=pickAI(4); ev.contactPlayer.a=pickAI(5)
 if AIcount>=4 then ev.block=timed(); ev.block.cars={pickAI(1),pickAI(9),pickAI(10),pickAI(11)} end
""")
rep("""  if ev.rain then local wet=math.min(0.7,math.max(0,(u-0.48)*5)); sim.rainWetness=wet; sim.rainIntensity=wet*0.6; sim.rainWater=wet*0.4; sim.weatherConditions.transition=math.min(1,wet/0.7) end
""", """  if W.wet then local wet=W.wet; sim.rainWetness=wet; sim.rainIntensity=wet*0.6; sim.rainWater=wet*0.4; sim.weatherConditions.transition=math.min(1,wet/0.7) end
  sim.isOnlineRace=ev.online.on(); sim.isInMainMenu=ev.menu.on()
""")
# ---- session placement: everything of the world is new (AC resets damage, fuel, laps at a session start)
rep("""   local w=W.cars[i]; w.finished=false; w.lastCross=t; w.spinA=0; w.stuck=0; w.drift=0; w.pitWanted=false
   h.cars[i].isRaceFinished=false; h.cars[i].lapTimeMs=0
""", """   local w=W.cars[i]; w.finished=false; w.lastCross=t; w.spinA=0; w.stuck=0; w.drift=0; w.pitWanted=false
   w.best=0; w.prev=0; w.blocked=false; w.latT=nil; w.lat=0; w.boxUntil=0; w.laneD=0; w.ahead1=nil; w.ahead2=nil
   h.cars[i].isRaceFinished=false; h.cars[i].lapTimeMs=0
   do local c=h.cars[i]; c.damage={[0]=0,[1]=0,[2]=0,[3]=0,[4]=0}; c.suspensionDamage={[0]=0,[1]=0,[2]=0,[3]=0}; c.engineLifeLeft=1000; c.fuel=40; c.fuelPerLap=0 end
""")
rep("""  if cur.index~=k then
   cur.index=k; cur.kind=kind; cur.t0=t0; cur.span=span; cur.restarted=false
""", """  if cur.index~=k or cur.gen~=W.sessGen then
   cur.index=k; cur.gen=W.sessGen; cur.kind=kind; cur.t0=t0; cur.span=span; cur.restarted=false
   W.raceOver=false; W.raceOverAt=nil; W.lastIndex=nil
""")
# ---- journal lines kept
rep("""  if q.serial~=before then
   rec[1]=rec[1]+1; logAccepted=logAccepted+1
""", """  if q.serial~=before then
   rec[1]=rec[1]+1; logAccepted=logAccepted+1
   if #W.lines<(cfg.keepLines or 6000) and simT>=(cfg.keepFrom or 0) then W.lines[#W.lines+1]={f=frameNo,t=simT,gen=W.sessGen,load=W.loadGen or 1,level=level,m=tostring(message),i=index or -1} end
""")
rep(""" local origLog=U.log
 U.log=function(q,t,level,message,index)
""", """ W.lines={}
 local origLog=U.log
 local logWrapper
 logWrapper=function(q,t,level,message,index)
""")
rep("""   if level=='ERROR' then errorsSeen[#errorsSeen+1]=tostring(message); fail('log_error',tostring(message):gsub('[%d]+','#'):sub(1,90),index or -1,'',message) end
  end
 end
""", """   if level=='ERROR' then errorsSeen[#errorsSeen+1]=tostring(message); fail('log_error',tostring(message):gsub('[%d]+','#'):sub(1,90),index or -1,'',message) end
  end
 end
 U.log=logWrapper
 -- fresh modules, as in a new Lua state of CSP (script reloaded): every src/ module is read again
 local function freshModules()
  for name in pairs(package.loaded) do if type(name)=='string' and name:sub(1,4)=='src/' then package.loaded[name]=nil end end
  HUMANAI=false
  U=require('src/util'); C=require('src/config'); K=C.K; E=require('src/engine')
  origLog=U.log; U.log=logWrapper
  if cfg.K then for key,value in pairs(cfg.K) do K[key]=value end end
 end
 if cfg.K then for key,value in pairs(cfg.K) do K[key]=value end end
 if cfg.prepare then LIFE_SCEN.prepare[cfg.prepare](h,cfg) end
""")
# ---- main loop: scenario coroutine, dt function, dumps, periodic samples
rep(""" local sampleAt={}
 for _,f in ipairs(cfg.samples or {0.34,0.67,1}) do sampleAt[math.max(1,math.floor(frames*f))]=true end
""", """ local sampleAt={}
 for _,f in ipairs(cfg.samples or {}) do sampleAt[math.max(1,math.floor(frames*f))]=true end
 local sampleEvery,nextSample=cfg.sampleEvery,cfg.sampleEvery or math.huge
 R.dumps={}; R.marks={}; R.notes={}; R.heap={}
 local scriptDone=false
 local api=LIFE_API(function() return e,g,hostState end,function(ne) e=HUMANAI.engine; g=e.g; hostState=HUMANAI.host end,
  {h=h,W=W,R=R,cfg=cfg,ev=ev,fail=fail,source=source,freshModules=freshModules,placeSession=placeSession,walk=walk,track=track,L=L,n=n,
   frameNo=function() return frameNo end,towFrame=towFrame,setPlayer=function(m) playerMode=m end,sessions=sessions,kinds=kinds,getK=function() return K,C,E,U end})
 local co=cfg.script and coroutine.create(function() LIFE_SCEN.scripts[cfg.script](api,cfg) end) or nil
""")
rep("""  local dt=dt0
  local badDt=false
""", """  local dt=dt0
  local badDt=false
  if W.dtFn then dt=W.dtFn(fr,dt0); badDt=not (finite(dt) and dt>0 and dt<=K.dtMax) end
  if W.resync then W.resync=false; e=HUMANAI.engine; g=e.g; hostState=HUMANAI.host; errorsBefore=e.errors; hostErrorsBefore=hostState.errors; lastTime=e.time; prevOffset={}; plain=0 end
""")
rep("""  if fr==3 then local okC,errC=pcall(applyConfig); if not okC then fail('bench_error','applyConfig',-1,'',errC); break end end
""", """  if fr==3 and not cfg.noConfig then local okC,errC=pcall(applyConfig); if not okC then fail('bench_error','applyConfig',-1,'',errC); break end end
  if W.reconfig==fr then W.reconfig=nil; local okC,errC=pcall(applyConfig); if not okC then fail('bench_error','applyConfig',-1,'',errC); break end end
  if W.fireSession then local how=W.fireSession; W.fireSession=nil; for fn in pairs(h.sessions) do local okS,errS=pcall(fn,h.sim.currentSessionIndex,how=='restart'); if not okS then fail('update_throw','onSessionStart',-1,'',errS) end end end
""")
rep("""  local worldPlain=not sim.isPaused and not sim.isReplayActive and not sim.isSessionFinished and sim.trackLengthM>0 and not badDt and fr>3
  if worldPlain then plain=plain+1 else plain=0 end
""", """  local worldPlain=not sim.isPaused and not sim.isReplayActive and not sim.isSessionFinished and sim.trackLengthM>0 and not badDt and fr>3 and not sim.isOnlineRace and not W.unplain
  if worldPlain then plain=plain+1 else plain=0 end
  if W.noGuardCheck then plain=0 end
""")
rep("""  if e.panic then fail('panic','engine.panic',-1,'',errorsSeen[#errorsSeen] or ''); break end
""", """  if e.panic and not W.panicWanted then fail('panic','engine.panic',-1,'',errorsSeen[#errorsSeen] or ''); break end
""")
rep("""   elseif plain>=6 then want=(not g.enabled) and 'disabled' or (not C.any(e.p)) and 'nosections' or 'ready' end
""", """   elseif plain>=6 then want=(not g.enabled) and 'disabled' or e.panic and 'panic' or (not C.any(e.p)) and 'nosections' or 'ready' end
""")
rep("""  if cfg.hook then cfg.hook(e,fr,h,W,R) end
""", """  if cfg.heapEvery and simT>=(W.nextHeap or 0) then W.nextHeap=simT+cfg.heapEvery; R.heap[#R.heap+1]=math.floor(collectgarbage('count')) end
  if sampleEvery and simT>=nextSample then
   nextSample=nextSample+sampleEvery
   collectgarbage('collect'); collectgarbage('collect')
   local total,sizes,nans=walk({{'engine',e,2},{'host',hostState,2}})
   for _,path in ipairs(nans) do fail('nan_state',path:gsub('%[%d+%]','[#]'),-1,'NaN',path) end
   local top={}
   for key,count in pairs(sizes) do if count>=(cfg.sizeMin or 40) then top[key]=count end end
   R.sizes[#R.sizes+1]={f=fr,t=math.floor(simT),total=total,mem=math.floor(collectgarbage('count')),by=top,etime=e.time}
  end
  if co and not scriptDone then
   api._frame(fr,simT,dt)
   local okS,errS=coroutine.resume(co)
   if not okS then fail('bench_error','script',-1,'',debug.traceback(co,tostring(errS))); break end
   if coroutine.status(co)=='dead' then scriptDone=true; break end
  end
""")
rep(""" R.ok=hard==0
 return json(R)
""", """ R.ok=hard==0
 R.lines=cfg.returnLines and W.lines or nil
 return json(R)
""")
# release: optional skip already exists (cfg.noRelease). The app may have been released by the script.
rep(""" if not cfg.noRelease and not R.counts.bench_error and not R.counts.update_throw then
""", """ e=HUMANAI.engine; g=e.g; hostState=HUMANAI.host
 if not cfg.noRelease and not R.counts.bench_error and not R.counts.update_throw then
""")
rep("""-- Configuration-matrix stress bench (review 2.0.5, reviewer E). Driver: ONE configuration per call, in a fresh Lua state.
""", """-- GENERATED by mk_life.py from tests/matrix205.lua (review 2.0.5 round 2, reviewer I): lifecycle / sequence / long-run driver.
-- Scenarios and the api are in tests/life205_scen.lua (globals LIFE_API, LIFE_SCEN). Launcher: tests/life205.py.
-- Configuration-matrix stress bench (review 2.0.5, reviewer E). Driver: ONE configuration per call, in a fresh Lua state.
""")
rep("""local K=C.K
local M={}
M.invariants={""", """local K=C.K
local M={}
rawset(_G,'LIFE_API',false); rawset(_G,'LIFE_SCEN',false)
do local S=require('tests/life205_scen'); LIFE_API=S.api; LIFE_SCEN=S end
M.invariants={""")
(tree / 'tests' / 'life205.lua').write_text(src, encoding='utf-8', newline='\n')
print('life205.lua written,', n_done, 'replacements')
