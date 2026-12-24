-- Configuration-matrix stress bench (review 2.0.5, reviewer E). Driver: ONE configuration per call, in a fresh Lua state.
-- The whole app runs (AdvancedIA.lua: snapshot, engine, applier, capabilities, calibration, windows) against the fake
-- game of tests/host.lua, extended here to n cars and to a closed-loop toy world: a rounded-rectangle circuit with four
-- corners and a pit lane, cars that obey what the app writes (offset, top speed, throttle limit, brake, stop counter,
-- start delay, pit request, teleport, position), and a scripted timeline (grid and start, stopped car, spin, contact,
-- pause, replay, rain, pit stop, slow car, finish, session changes, restart, corrupt inputs).
-- Launched by tests/matrix205.py, which enumerates the configurations. Nothing of the game is touched.
-- Invariants checked at every frame are listed in M.invariants (also printed by the launcher).
local H=require('tests/host')
local C=require('src/config')
local U=require('src/util')
local E=require('src/engine')
local K=C.K
local M={}
M.invariants={
 'update_throw: script.update raised an error that the app did not catch',
 'engine_error: engine.errors grew (a Lua error inside the engine, caught by the app; the ERROR line is given)',
 'host_error: HUMANAI.host.errors grew (stop, release, session, update or interface error caught by the app)',
 'panic: engine.panic set',
 'physics_assert: a write to the game refused by the fake game (tests/host.lua assertions: finite values, never the player, never online / replay / pause, only restitutions in the pit lane, legal ranges) - hidden by Caps.call in the app, caught here at the boundary',
 'physics_nan: a NaN or infinite number passed to a game function',
 'player_write: a per-car game function called with the index of the player car while a human drives it',
 'cmd_nan: command field not finite (offset, level, aggression, caution, brake, throttleLimit, levelScale) or NaN / not a number (speedLimit, yellowLimit, scSpeed)',
 'cmd_offset: |offset| > 1',
 'cmd_level / cmd_aggr / cmd_caution: active command outside [K.minNativeLevel, K.nativeLevelMax], [0, K.aggrCeil] (100 to 105 %: up to the native ceiling, since 2.0.9), [K.minCaution, K.maxCaution]',
 'cmd_brake: brake outside [0, 1] ; cmd_brake_max (soft): brake above K.brakeMax',
 'cmd_throttle: throttleLimit outside [0, 1] ; cmd_speed: speedLimit, yellowLimit or scSpeed < 0 ; cmd_speed_zero (soft): exactly 0 on an active command ; cmd_speed_idle (soft): 0 left on an inactive command',
 'cmd_scale: levelScale <= 0',
 'player_active: active command for the player car ; player_flag (soft): rulePit, pitHold, scPark or recover raised for the player car',
 'state_nan: lateral state not finite (offset, filtered, velocity, base) ; state_offset (soft): |state offset| > 0.95 ; dircount: directionCount > K.directionLimit',
 'nan_state: a NaN anywhere in the engine state, the applier state or the snapshot (full walk, periodic)',
 'guard: engine.guard different from the expected value (ready / nosections / disabled / paused / replay / finished)',
 'time: engine.time not finite or going backwards without a rebase',
 'applier_rejected: applier counter of rejected (non finite) commands > 0',
 'pit_residue: an offset, a top speed or a throttle limit written by the app still in the fake game after 2 s in the pit lane (rule D12 of the app) ; pit_residue_held (soft): the same on a car that the app holds or parks in its box (left untouched on purpose since Beta 1.58, tests/review158.lua) ; pit_residue_unseen (soft): the same on a car the app cannot read (index beyond carsCount, disconnected or inactive)',
 'snapshot_error / snapshot_invalid: the snapshot failed to read the session or a car (counters of src/snapshot.lua), outside the corrupt-input scenario',
 'cap_failures (soft): a capability call failed (Caps.call) although the fake game refused nothing',
 'log_error: a line of level ERROR in the journal',
 'log_flood: one message (digits removed) accepted more than the threshold, or total lines per simulated minute above the threshold',
 'growth: number of entries reachable from the engine + applier still growing between the samples (judged by the launcher)',
 'move_occupied (soft, from tests/fixture.lua): lateral state moving towards a side that perception reports occupied',
 'slow_frame (soft): one update above 250 ms of CPU',
 'release_residue (soft): after HUMANAI.release() at the end of every run, something written by the app is still in the fake game (offset, top speed, throttle limit, brake, no-input, pit request, DRS block, grip, requested fuel, level, aggression, flag)',
 'log_lost (soft): journal lines refused by the 20 lines per second limiter ; log_lost_warn (soft): a WARN or ERROR line among them',
}
-- ---------------------------------------------------------------- small tools
local function jsonStr(s) return '"'..tostring(s):gsub('[%c"\\]',function(c) return string.format('\\u%04x',c:byte()) end):gsub('[\128-\255]','?')..'"' end
local function json(v)
 local t=type(v)
 if t=='table' then
  local n=#v; local out={}
  if n>0 or next(v)==nil then for i=1,n do out[i]=json(v[i]) end; return '['..table.concat(out,',')..']' end
  local keys={}; for k in pairs(v) do keys[#keys+1]=tostring(k) end; table.sort(keys)
  for _,k in ipairs(keys) do local x=v[k]; if x==nil then x=v[tonumber(k)] end; out[#out+1]=jsonStr(k)..':'..json(x) end
  return '{'..table.concat(out,',')..'}'
 elseif t=='number' then if v~=v then return '"NaN"' elseif v==math.huge then return '"inf"' elseif v==-math.huge then return '"-inf"' end; return string.format('%.10g',v)
 elseif t=='boolean' then return v and 'true' or 'false'
 elseif v==nil then return 'null' end
 return jsonStr(v)
end
M.json=json
local function rng(seed)
 local s=(seed or 1)%2147483647; if s<=0 then s=s+2147483646 end
 return function(a,b) s=(s*48271)%2147483647; local u=(s-1)/2147483646; if a then return a+math.floor(u*(b-a+1)) end return u end
end
local function finite(x) return type(x)=='number' and x==x and x>-math.huge and x<math.huge end
-- ---------------------------------------------------------------- circuit
local function makeTrack(L)
 local Rc=math.min(70,L/24); local arc=math.pi*Rc/2
 local rest=L-4*arc; local A=rest*0.35; local B=rest*0.15
 local segs={{'S',A*0.5},{'C',arc},{'S',B},{'C',arc},{'S',A},{'C',arc},{'S',B},{'C',arc},{'S',A*0.5}}
 local corners={}; local acc=0
 for _,sg in ipairs(segs) do if sg[1]=='C' then corners[#corners+1]={acc,acc+sg[2]} end; acc=acc+sg[2] end
 local T={L=L,Rc=Rc}
 function T.at(u)
  local s=(u%1)*L; local x,z,phi=0,0,0
  for k=1,#segs do
   local kind,len=segs[k][1],segs[k][2]; local t=s<len and s or len
   if kind=='S' then x=x+math.sin(phi)*t; z=z+math.cos(phi)*t
   else local cx,cz=x+Rc*math.cos(phi),z-Rc*math.sin(phi); phi=phi+t/Rc; x=cx-Rc*math.cos(phi); z=cz+Rc*math.sin(phi) end
   s=s-t; if s<=0 then break end
  end
  return x,z,phi
 end
 -- in a corner ? ; metres to the next corner entry
 function T.corner(u)
  local s=(u%1)*L; local best=math.huge
  for _,c in ipairs(corners) do
   if s>=c[1] and s<c[2] then return true,0 end
   local d=(c[1]-s)%L; if d<best then best=d end
  end
  return false,best
 end
 function T.left(u) return 5.2+1.4*math.sin(u*4*math.pi) end
 function T.right(u) return 5.8+1.4*math.cos(u*6*math.pi) end
 return T
end
-- ---------------------------------------------------------------- state walk (sizes, NaN)
local function walk(roots)
 local seen={[_G]=true}; local sizes={}; local nans={}; local total=0
 for _,mod in pairs(package.loaded) do if type(mod)=='table' then seen[mod]=true end end
 for _,name in ipairs({'ac','physics','ui','script'}) do local t=rawget(_G,name); if type(t)=='table' then seen[t]=true end end
 for _,r in ipairs(roots) do
  local name,root,depth=r[1],r[2],r[3] or 1
  if type(root)=='table' then
   local stack={{root,name,0,name}}
   while #stack>0 do
    local item=stack[#stack]; stack[#stack]=nil
    local t,path,d,bucket=item[1],item[2],item[3],item[4]
    if not seen[t] then
     seen[t]=true
     for k,v in pairs(t) do
      total=total+1; sizes[bucket]=(sizes[bucket] or 0)+1
      local tv=type(v)
      if tv=='number' then if v~=v and #nans<12 then nans[#nans+1]=path..'.'..tostring(k) end
      elseif tv=='table' then
       local kp=path..'.'..(type(k)=='number' and '#' or tostring(k))
       stack[#stack+1]={v,type(k)=='number' and path..'['..k..']' or path..'.'..tostring(k),d+1,d<depth and kp or bucket}
      end
     end
    end
   end
  end
 end
 return total,sizes,nans
end
-- ---------------------------------------------------------------- the run
function M.run(source,cfg)
 local R={id=cfg.id,fails={},counts={},soft={},stats={},sizes={},log={},guards={},calls={}}
 local failSeen={}
 local frameNo,simT=0,0
 local function fail(kind,field,car,value,msg,soft)
  local bucket=soft and R.soft or R.counts
  bucket[kind]=(bucket[kind] or 0)+1
  local key=kind..'|'..tostring(field)
  local seen=failSeen[key]
  if seen then seen.n=seen.n+1; return end
  if #R.fails>=40 then return end
  local rec={k=kind,field=tostring(field or ''),f=frameNo,t=math.floor(simT*100+0.5)/100,car=car or -1,v=value==nil and '' or tostring(value),m=tostring(msg or ''):sub(1,400),soft=soft and true or false,n=1}
  failSeen[key]=rec; R.fails[#R.fails+1]=rec
 end
 local rand=rng(cfg.seed or 205)
 local n=cfg.cars or 12
 local dt0=cfg.dt or 1/30
 local frames=cfg.frames or 2700
 local Ttotal=frames*dt0
 local lh=cfg.world=='lh'
 local L=cfg.length or (n<=14 and 2000 or n<=32 and 3000 or 5000)
 local track=makeTrack(L)
 local vcScale=math.sqrt(track.Rc/70)
 local scenario=cfg.scenario or 'std'
 local profile=cfg.profile or 'J'
 local race=profile=='C'
 -- ------------------------------------------------------------ fake game
 local h=H.create(true,{rightHanded=not lh})
 local trackId=cfg.track or 'test'
 if trackId~='test' then ac.getTrackID=function() return trackId end; ac.readDataFile=function() return '' end end
 local V3=getmetatable(vec3(0,0,0))
 local models={'proto_lmh','gt3_evo','cup_tcr'}
 local classes=cfg.classes or 2
 local scModel=cfg.sc and 'ferrari_458_s3' or nil
 local W={t=0,cars={},stopUntil={},delayUntil={},order={}}
 local function modelOf(i)
  if i==0 then return cfg.playerModel or 'gt3_evo' end
  if scModel and i==n-1 and n>=4 then return scModel end
  if cfg.onemake then return 'gt3_evo' end
  return models[(i-1)%classes+1]
 end
 ac.getCarID=function(index) return modelOf(index) end
 ac.getDriverName=function(index)
  if index%7==3 then return 'Driver '..index..' (95%, 60%)' end
  if index%11==5 then return 'Jos\195\169 M\195\188ller-'..index end
  return 'Driver '..index
 end
 if scModel then h.skins={[n-1]='safety_car'} end
 ac.getPatchVersion=function() return '0.2.11' end
 ac.trackProgressToWorldCoordinateTo=function(v,r) local x,z=track.at(v); r.x=x; r.y=0; r.z=z end
 ac.trackProgressToWorldCoordinate=function(v) assert(type(v)=='number' and v>=0 and v<1,'track progress out of [0,1[: '..tostring(v)); local x,z=track.at(v); local p=vec3(x,0,z); p._u=v; return p end
 ac.getTrackAISplineSides=function(u) return {x=track.left(u),y=track.right(u)} end
 local catalogFull={{short='S',name='Slick Soft'},{short='M',name='Slick Medium'},{short='H',name='Slick Hard'},{short='I',name='Intermediate'},{short='W',name='Wet'}}
 for i=0,n-1 do
  local c=h.cars[i]
  if not c then
   c={}; for k,v in pairs(h.cars[1]) do c[k]=v end
   h.cars[i]=c
   local raw={brake=0}; local car=i
   h.controls[i]=setmetatable({},{__index=raw,__newindex=function(_,key,value)
    if key=='brake' and not h.releasing and (h.cars[car].isInPit or h.cars[car].isInPitlane) then assert(value==0,'brake override in pits') end
    raw[key]=value
   end})
  end
  c.index=i; c.position={x=0,y=0,z=0}; c.look={x=0,y=0,z=1}; c.side={x=-1,z=0}; c.velocity={x=0,y=0,z=0}; c.aabbSize={x=1.85+(i%3)*0.05,z=4.4+(i%4)*0.15}
  c.isAIControlled=i~=0; c.isUserControlled=i==0
  c.aiLevel=0.82+0.18*((i*37)%10)/10; c.aiAggression=0.3+0.4*((i*53)%10)/10
  c.fuel=40; c.maxFuel=60; c.fuelPerLap=0; c.drsPresent=i%2==0; c.drsAvailable=false; c.drsActive=false
  c.currentPenaltyType=0; c.currentPenaltyParameter=0; c.isLapValid=true; c.currentSector=0; c.lapTimeMs=0; c.bestLapTimeMs=0; c.previousLapTimeMs=0
  c.isRaceFinished=false; c.racePosition=i+1; c.waterTemperature=85; c.kersCharge=0.5; c.damage={[0]=0,[1]=0,[2]=0,[3]=0,[4]=0}; c.suspensionDamage={[0]=0,[1]=0,[2]=0,[3]=0}
  c.engineLifeLeft=1000; c.gearboxDamage=0; c.isRepairing=false; c.isRequestingPitStop=false; c.driverEyesPosition={x=0.3,y=1,z=0.1}
  c.wheels={}; for wl=0,3 do c.wheels[wl]={position={x=0,y=0,z=0},tyreWear=0,tyreVirtualKM=0,tyreCoreTemperature=85,tyreOptimumTemperature=90,isBlown=false} end
  h.tyreCatalog[i]=(i%5==4) and {{short='S',name='Slick Soft'}} or catalogFull
 end
 h.sim.carsCount=n; h.sim.trackLengthM=L; h.sim.pitsSpeedLimit=60; h.sim.raceFlagType=0; h.sim.fuelConsumptionRate=1; h.sim.mechanicalDamageRate=1
 h.sim.rainIntensity=0; h.sim.rainWater=0; h.sim.time=0; h.sim.pitWindowStartTime=0; h.sim.pitWindowEndTime=0; h.sim.lapSplits={0,0,0}
 h.sim.weatherConditions={currentType=cfg.rain and 1 or 0,upcomingType=cfg.rain and 6 or 0,transition=0}
 h.sim.penaltiesEnabled=true; h.sim.allowedTyresOut=2; h.sim.focusedCar=0
 -- sessions (race.ini and ac.getSession)
 local sessions
 local kinds={J={1,'Track Day'},P={1,'Practice'},Q={2,'Qualifying'},C={3,'Race'},H={4,'Hotlap'}}
 if scenario=='weekend' then sessions={{'P',0.30},{'Q',0.30},{'C',0.40}} else sessions={{profile,1}} end
 h.raceIni={}
 for k,sdef in ipairs(sessions) do h.raceIni['SESSION_'..(k-1)]={NAME=kinds[sdef[1]][2],TYPE=kinds[sdef[1]][1]} end
 -- ------------------------------------------------------------ boundary wrappers
 local worldHooks={}
 local towFrame={}
 -- tests/host.lua only knows the race fuel written before the start ; the fuel of a practice or qualifying run (Beta 1.59,
 -- src/applier.lua: car stopped in its pit box, session running) is accepted here under that rule.
 local hostFuel=physics.setCarFuel
 physics.setCarFuel=function(index,fuel)
  local c=h.cars[index]
  if h.sim.isSessionStarted and c and index~=0 and c.isAIControlled and c.isInPit and (c.speedKmh or 0)<=1 and type(fuel)=='number' and fuel>=0 and fuel<=1000 then h.calls=h.calls+1; h.fuelSets[index]=fuel; c.fuel=fuel; return end
  return hostFuel(index,fuel)
 end
 for name,fn in pairs(physics) do
  if type(fn)=='function' and name~='allowed' then
   physics[name]=function(...)
    local index=...
    R.calls[name]=(R.calls[name] or 0)+1
    for k=1,select('#',...) do
     local v=select(k,...)
     if type(v)=='number' and (v~=v or (v==math.huge or v==-math.huge) and not (name=='overrideAIRequestedFuel' and k==2)) then fail('physics_nan',name..' arg'..k,type(index)=='number' and index+1 or -1,v,name) end
    end
    -- 2.2.0 : voiture du joueur en pilote automatique : l'app la conduit (interdit au volant, comme avant).
    if index==0 and not (h.chauffeur==true and h.cars[0].isAIControlled) and name~='setCarPenalty' and name~='overrideRacingFlag' and name~='allowCarDRS' then fail('player_write',name,1,tostring((select(2,...))),'game function called with the player car index') end
    local ok,a,b,c=pcall(fn,...)
    if not ok then
     local args={}; for k=1,math.min(4,select('#',...)) do args[k]=tostring((select(k,...))) end
     local car=type(index)=='number' and h.cars[index] or nil
     local tow=type(index)=='number' and tostring(a):find('written in the pits',1,true) and (towFrame[index]==frameNo and ' [car towed to its pit by the app in this very frame]' or ' [no tow in this frame]') or ''
     fail('physics_assert',name..': '..tostring(a):gsub('^.-host%.lua:',''):sub(1,80)..tow,type(index)=='number' and index+1 or -1,table.concat(args,', '),
      string.format('%s | car: pit=%s lane=%s kmh=%.0f started=%s paused=%s replay=%s',tostring(a),car and tostring(car.isInPit) or '?',car and tostring(car.isInPitlane) or '?',car and car.speedKmh or -1,tostring(h.sim.isSessionStarted),tostring(h.sim.isPaused),tostring(h.sim.isReplayActive)))
     error(a,0)
    end
    local hook=worldHooks[name]; if hook then hook(...) end
    return a,b,c
   end
  end
 end
 -- ------------------------------------------------------------ world
 local AIcount=n-1
 local playerMode=cfg.player or 'drive'
 local startT=cfg.gridTime or 5
 local arcAll=2*math.pi*track.Rc
 local lapEst=(L-arcAll)/48+arcAll/(30*vcScale)
 local period=cfg.period or Ttotal
 local function sessionOf(t)
  local acc=0
  for k,sdef in ipairs(sessions) do local span=sdef[2]*Ttotal; if t<acc+span or k==#sessions then return k,sdef[1],acc,span end; acc=acc+span end
 end
 local cur={index=0,kind=nil,t0=0,span=Ttotal}
 local function pickAI(k) if AIcount<=0 then return nil end return 1+((cfg.seed or 205)*7+k*5)%AIcount end
 local ev={}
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
 local chaos=scenario=='chaos' and rng((cfg.seed or 205)+991) or nil
 local corrupt=nil
 local function carState(i)
  local cls=(i==0) and 2 or ((i-1)%classes+1)
  local sc=scModel and i==n-1 and n>=4
  local top=({78,68,60})[cls]*(0.96+0.08*rand()); local vc=({33,30,28})[cls]*(0.96+0.08*rand())*vcScale
  if i==0 then top=74; vc=32*vcScale end
  return {idx=i,d=0,v=0,lat=0,mode='track',top=top,vc=vc,sc=sc,lastCross=0,best=0,prev=0,stuck=0,drift=0,boxUntil=0,laneD=0,finished=false,spinA=0}
 end
 for i=0,n-1 do W.cars[i]=carState(i) end
 local pitIn,pitOut,boxAt=0.93,0.07,0.995
 local function placeSession(kind,t)
  local isRace=kind=='C'
  for i=0,n-1 do
   local w=W.cars[i]; w.finished=false; w.lastCross=t; w.spinA=0; w.stuck=0; w.drift=0; w.pitWanted=false
   h.cars[i].isRaceFinished=false; h.cars[i].lapTimeMs=0
   if w.sc then w.mode='box'; w.v=0; w.d=(boxAt-1)*L; w.boxUntil=math.huge
   elseif isRace then
    -- grid: two columns behind the line, 8 m apart
    w.mode='track'; w.v=0; w.d=-6-i*8; w.lat=(i%2==0) and -2.2 or 2.2
   elseif i==0 then
    if playerMode=='pits' then w.mode='box'; w.v=0; w.d=(boxAt-1)*L; w.boxUntil=math.huge else w.mode='track'; w.d=L*0.5; w.v=30; w.lat=0 end
   elseif cfg.spawn=='pits' then w.mode='box'; w.v=0; w.d=(boxAt-1)*L; w.boxUntil=t+0.5+((i*13)%AIcount)*math.min(1.2,9/AIcount); w.lat=0
   else w.mode='track'; w.d=(i-1)*L/math.max(1,AIcount)+((i*29)%7); w.v=25; w.lat=0 end
   W.stopUntil[i]=0; W.delayUntil[i]=0
  end
 end
 worldHooks.setAIStopCounter=function(index,value) W.stopUntil[index]=value>0 and W.t+value or 0 end
 worldHooks.setAITimeToStart=function(index,value) W.delayUntil[index]=value>0 and W.t+value or 0 end
 worldHooks.teleportCarTo=function(index) towFrame[index]=frameNo; local w=W.cars[index]; if w then w.mode='box'; w.v=0; w.boxUntil=W.t+4; w.spinA=0; w.d=math.floor(w.d/L)*L+boxAt*L end end
 worldHooks.setCarPosition=function(index,pos)
  local w=W.cars[index]; if not w then return end
  local u=pos._u
  if not u then local best=math.huge; for k=0,399 do local x,z=track.at(k/400); local d2=(x-pos.x)^2+(z-pos.z)^2; if d2<best then best=d2; u=k/400 end end end
  local laps=math.floor(w.d/L); w.d=laps*L+u*L; w.mode='track'; w.v=0; w.lat=0; w.spinA=0
 end
 worldHooks.setCarVelocity=function(index,vel) local w=W.cars[index]; if w then w.v=math.sqrt((vel.x or 0)^2+(vel.y or 0)^2+(vel.z or 0)^2) end end
 local order={}
 local function worldStep(dt,frozen)
  local t=W.t; local u=(t%period)/period; if period<Ttotal and t<period*0.1 then u=0.1 end
  local k,kind,t0,span=sessionOf(t)
  local sim=h.sim
  if cur.index~=k then
   cur.index=k; cur.kind=kind; cur.t0=t0; cur.span=span; cur.restarted=false
   sim.currentSessionIndex=k-1; sim.raceSessionType=kinds[kind][1]; sim.leaderLapCount=0
   placeSession(kind,t)
   local isRace=kind=='C'
   local racing=span-(isRace and startT or 0)-10
   if isRace then
    if cfg.timed then h.session={laps=0,durationMinutes=math.max(1,racing/60),isTimedRace=true,hasAdditionalLap=cfg.extraLap==true}
    else h.session={laps=cfg.raceLaps or math.max(2,math.floor(racing/lapEst)),durationMinutes=0,isTimedRace=false,hasAdditionalLap=false} end
   else h.session={laps=0,durationMinutes=(kind=='J' or not (cfg.endSession or scenario=='weekend')) and 30 or math.max(1,span/60),isTimedRace=true,hasAdditionalLap=false} end
  end
  local isRace=cur.kind=='C'
  local ts=t-cur.t0
  -- restart of the same session (AC "restart")
  if scenario=='restart' and not cur.restarted and ts>cur.span*0.45 then cur.restarted=true; cur.t0=t; ts=0; placeSession(cur.kind,t); sim.leaderLapCount=0; W.raceOver=false; W.raceOverAt=nil end
  local st=isRace and startT or 0
  local started=ts>=st
  sim.isSessionStarted=started; sim.timeToSessionStart=(st-ts)*1000
  sim.currentSessionTime=math.max(0,ts-st)*1000
  local ending=cfg.endSession or scenario=='weekend'
  local left=isRace and (cfg.timed and (cur.span-10-ts) or 0) or ((cur.kind=='J' or not ending) and (cfg.sessionLeft or 1500)-ts or cur.span-3-ts)
  sim.sessionTimeLeft=math.max(0,left)*1000
  sim.time=sim.time+dt*1000
  local paused=ev.pause and ev.pause.on(u) or false
  local replay=ev.replay and ev.replay.on(u) or false
  sim.isPaused=paused; sim.isReplayActive=replay
  if ev.rain then local wet=math.min(0.7,math.max(0,(u-0.48)*5)); sim.rainWetness=wet; sim.rainIntensity=wet*0.6; sim.rainWater=wet*0.4; sim.weatherConditions.transition=math.min(1,wet/0.7) end
  if cfg.wetStart then sim.rainWetness=0.6; sim.rainIntensity=0.4; sim.rainWater=0.3 end
  local wetF=1-0.25*(sim.rainWetness or 0)
  if frozen or paused then return end
  -- order along the track (cars on track only)
  local m=0
  for i=0,n-1 do local w=W.cars[i]; if w.mode=='track' and h.cars[i].isConnected~=false then m=m+1; order[m]=w end end
  for j=m+1,#order do order[j]=nil end
  table.sort(order,function(a,b) local pa,pb=a.d%L,b.d%L; if pa==pb then return a.idx<b.idx end return pa<pb end)
  for j=1,m do order[j].ahead1=m>1 and order[j%m+1] or nil; order[j].ahead2=m>2 and order[(j+1)%m+1] or nil end
  local leaderD,finishedAll=-math.huge,true
  for i=0,n-1 do
   local w=W.cars[i]; local c=h.cars[i]; local ai=i~=0 or playerMode=='ai'
   local sp=(w.d/L)%1
   local leftW,rightW=track.left(sp),track.right(sp)
   if w.mode=='track' then
    local inCorner,dn=track.corner(sp)
    local lvl=0.7+0.3*math.min(1.1,c.aiLevel or 1)
    local vt=inCorner and w.vc*wetF or math.min(w.top*lvl*wetF,math.sqrt((w.vc*wetF)^2+2*7*dn))
    if not started then vt=0 end
    if w.finished then vt=math.min(vt,25) end
    -- native following
    for q=1,2 do
     local o=q==1 and w.ahead1 or w.ahead2
     if o and o~=w then
      local gap=(o.d-w.d)%L-4.6
      if gap<math.max(8,0.6*w.v) and math.abs(o.lat-w.lat)<1.9 then vt=math.min(vt,math.max(0,o.v+(gap-3)*0.8)); if q==1 and o.v<w.top*0.8 then w.stuck=w.stuck+dt end
      elseif q==1 then w.stuck=0 end
     end
    end
    local thr,brk=1,0
    if i==0 and playerMode~='ai' then
     -- the player
     if playerMode=='erratic' then
      local u=t/Ttotal; local ph=t*0.35
      vt=vt*(0.55+0.45*math.sin(ph*1.7)); w.latT=3.5*math.sin(ph*2.1)
      if u>0.44 and u<0.50 then vt=0 end
      if u>0.82 and u<0.86 then vt=-8 end
     else if w.stuck>4 then w.drift=2.8 elseif w.stuck==0 then w.drift=0 end; w.latT=w.drift end
    else
     local sl=h.speedLimits[i]; if sl and sl<1e8 then vt=math.min(vt,sl/3.6) end
     if (W.stopUntil[i] or 0)>t or h.parked[i] then vt=0 end
     thr=h.throttleLimits[i] or 1; brk=h.controls[i].brake or 0
     local off=h.offsets[i] or 0
     w.latT=off>0 and off*rightW or off*leftW
     if w.stuck>3 and off==0 then w.drift=(i%2==0) and 2.6 or -2.6 elseif w.stuck==0 then w.drift=0 end
     w.latT=w.latT+w.drift
    end
    local blk=nil
    if ev.block and ev.block.on(u) then for q,ci in ipairs(ev.block.cars) do if ci==i then blk=q end end end
    if blk then
     if not w.blocked then w.blocked=true; local lead=W.cars[ev.block.cars[1]]; if lead~=w and lead.mode=='track' then w.d=math.floor(w.d/L)*L+(lead.d%L) end; w.v=0; w.lat=({-0.3,-3.6,3.4,1.6})[blk] or 0 end
     vt=0; w.latT=w.lat; w.drift=0; c.damage[0]=220
    elseif ev.stop and ev.stop.car==i and ev.stop.on(u) then vt=0; w.latT=1.2; c.damage[0]=220; c.engineLifeLeft=640
    elseif ev.slow and ev.slow.car==i and ev.slow.on(u) then vt=math.min(vt,11); c.suspensionDamage[1]=0.2 end
    if ev.spin and ev.spin.car==i then
     if ev.spin.on(u) then w.spinA=math.min(2.6,w.spinA+dt*3); vt=math.min(vt,6) else w.spinA=math.max(0,w.spinA-dt*2) end
    end
    if not blk then w.blocked=false end
    if vt<0 then w.v=math.max(vt,w.v-9*dt)
    elseif vt>w.v then w.v=math.min(vt,w.v+(1.5+5*thr)*dt)
    else w.v=math.max(vt,w.v-11*dt) end
    if brk>0 and w.v>0 then w.v=math.max(0,w.v-brk*12*dt) end
    c.gas=vt>w.v+0.3 and thr or 0.15; c.brake=vt<w.v-0.5 and 0.8 or brk
    local before=w.d; w.d=w.d+w.v*dt
    local rate=math.min(2.5,0.3+0.08*math.abs(w.v))
    local target=math.max(-leftW+0.9,math.min(rightW-0.9,w.latT or 0))
    if not started and isRace then target=w.lat end
    w.lat=w.lat+math.max(-rate*dt,math.min(rate*dt,target-w.lat))
    -- line crossing
    if before>=0 and math.floor(w.d/L)>math.floor(before/L) or before<0 and w.d>=0 then
     local lap=t-w.lastCross; if before>=0 then w.prev=lap; if w.best==0 or lap<w.best then w.best=lap end; c.fuel=math.max(1,c.fuel-2); c.fuelPerLap=2 end
     w.lastCross=t; c.isLapValid=true
     if isRace and W.raceOver then w.finished=true end
    end
    -- pit entry
    local spNow=(w.d/L)%1
    if ai and not w.sc and (w.pitWanted or h.pitRequests[i]) and sp<pitIn and spNow>=pitIn and started then w.mode='lane'; w.laneD=0 end
    if ev.pit and ev.pit.car==i and ev.pit.on(u) then w.pitWanted=true end
   elseif w.mode=='lane' or w.mode=='out' then
    local vt=60/3.6
    if (W.stopUntil[i] or 0)>t and w.mode=='out' then vt=0 end
    w.v=vt>w.v and math.min(vt,w.v+4*dt) or math.max(vt,w.v-8*dt); local before=w.d; w.d=w.d+w.v*dt
    w.lat=rightW+7; c.gas=0.4; c.brake=0
    local spNow=(w.d/L)%1
    if before>=0 and math.floor(w.d/L)>math.floor(before/L) then local lap=t-w.lastCross; w.prev=lap; w.lastCross=t; if isRace and W.raceOver then w.finished=true end end
    if w.mode=='lane' and (spNow>=boxAt or spNow<pitIn-0.5) then w.mode='box'; w.v=0; w.boxUntil=t+(cfg.boxTime or 5); w.pitWanted=false
    elseif w.mode=='out' and spNow>=pitOut and spNow<0.5 then w.mode='track'; w.lat=rightW-1.2 end
   else -- box
    w.v=0; w.lat=rightW+10; c.gas=0; c.brake=0
    local held=(W.stopUntil[i] or 0)>t or (W.delayUntil[i] or 0)>t or h.parked[i] or not started and isRace
    if i==0 and playerMode=='pits' then held=true end
    if not held and t>=w.boxUntil then w.mode='out' end
   end
   if w.mode=='track' and w.d>leaderD and not w.sc then leaderD=w.d end
   if not w.finished and i<n and not w.sc and w.mode~='box' then finishedAll=false end
  end
  -- race distance
  if isRace and started then
   sim.leaderLapCount=math.max(0,math.floor(leaderD/L))
   if not W.raceOver then
    if h.session.isTimedRace then W.raceOver=left<=0 else W.raceOver=sim.leaderLapCount>=h.session.laps end
    if W.raceOver then W.raceOverAt=t; local best=nil; for i=0,n-1 do local w=W.cars[i]; if w.mode=='track' and not w.sc and (not best or w.d>best.d) then best=w end end; if best then best.finished=true end end
   end
  else W.raceOver=false; W.raceOverAt=nil end
  sim.isSessionFinished=(isRace and W.raceOver and (finishedAll or t-(W.raceOverAt or t)>8)) or (not isRace and cur.kind~='J' and left<=0)
  if cur.index~=W.lastIndex then W.lastIndex=cur.index; W.raceOver=false; W.raceOverAt=nil; sim.isSessionFinished=false end
 end
 -- write the raw car structures from the world
 local rankBuf={}
 local function publish(dt)
  local u=(W.t%period)/period; if period<Ttotal and W.t<period*0.1 then u=0.1 end
  local m=0
  for i=0,n-1 do m=m+1; rankBuf[m]=W.cars[i] end
  table.sort(rankBuf,function(a,b) if a.d==b.d then return a.idx<b.idx end return a.d>b.d end)
  for r=1,m do h.cars[rankBuf[r].idx].racePosition=r end
  if corrupt then for _,undo in ipairs(corrupt) do undo() end; corrupt=nil end
  local replay=h.sim.isReplayActive
  for i=0,n-1 do
   local w=W.cars[i]; local c=h.cars[i]
   local d=w.d-(replay and 150 or 0)
   local sp=(d/L)%1
   local x,z,phi=track.at(sp)
   local rx,rz=math.cos(phi),-math.sin(phi); if not lh then rx,rz=-rx,-rz end
   local a=phi+w.spinA
   c.position.x=x+w.lat*rx; c.position.z=z+w.lat*rz; c.position.y=0
   c.look.x=math.sin(a); c.look.z=math.cos(a); c.look.y=0
   c.side.x=-math.cos(a)*(lh and 1 or -1); c.side.z=math.sin(a)*(lh and 1 or -1)
   c.velocity.x=math.sin(phi)*w.v; c.velocity.z=math.cos(phi)*w.v; c.velocity.y=0
   c.speedKmh=math.abs(w.v)*3.6
   c.splinePosition=sp; c.lapCount=math.max(0,math.floor(w.d/L))
   c.isInPit=w.mode=='box'; c.isInPitlane=w.mode~='track'
   c.wheelsOutside=(ev.cut and ev.cut.car==i and ev.cut.on(u) or ev.spin and ev.spin.car==i and ev.spin.on(u) and w.spinA>1.5 or i==0 and playerMode=='erratic' and math.sin(W.t*0.9)>0.93) and 4 or 0
   if c.wheelsOutside>2 then c.isLapValid=false end
   c.currentSector=math.floor(sp*3); c.lapTimeMs=(W.t-w.lastCross)*1000; c.bestLapTimeMs=w.best*1000; c.previousLapTimeMs=w.prev*1000
   c.isRaceFinished=w.finished
   c.collidedWith=-1
   if ev.contact and ev.contact.on(u) then if ev.contact.a==i and ev.contact.b then c.collidedWith=ev.contact.b elseif ev.contact.b==i and ev.contact.a then c.collidedWith=ev.contact.a end end
   if ev.contactPlayer and ev.contactPlayer.on(u) then if ev.contactPlayer.a==i then c.collidedWith=0 elseif i==0 and ev.contactPlayer.a then c.collidedWith=ev.contactPlayer.a end end
   c.drsAvailable=c.drsPresent and sp>0.02 and sp<0.10
   for wl=0,3 do local wh=c.wheels[wl]; local f=(wl<2) and 1.35 or -1.35; local sd=(wl%2==0) and -0.8 or 0.8
    wh.position.x=c.position.x+c.look.x*f+rx*sd; wh.position.z=c.position.z+c.look.z*f+rz*sd; wh.tyreVirtualKM=math.max(0,w.d)/1000; wh.tyreWear=math.min(1,math.max(0,w.d)/200000) end
   if i==0 then
    local fl=ev.flash and ev.flash.on(u) and math.floor(W.t*8)%2==0 or playerMode=='erratic' and math.floor(W.t*3)%7==0
    c.highBeams=fl; c.headlightsActive=fl; c.flashingLightsActive=fl; c.lowBeams=false; c.hornActive=playerMode=='erratic' and math.floor(W.t)%9==0
    h.chauffeur=playerMode=='ai'; c.isAIControlled=playerMode=='ai'; c.isUserControlled=playerMode~='ai'; c.isConnected=playerMode~='ghost'
   end
  end
  -- chaos: random perturbations of the raw data (restored the next frame by this function, except what it does not write)
  if chaos then
   local roll=chaos()
   if roll<0.03 and AIcount>0 then
    local i=chaos(1,AIcount); local c=h.cars[i]; local what=chaos(1,12); corrupt={}
    local bad=({0/0,math.huge,-math.huge,-1,1e12})[chaos(1,5)]
    local function set(tbl,key,value) local old=tbl[key]; tbl[key]=value; corrupt[#corrupt+1]=function() local cur=tbl[key]; if cur~=cur or cur==value then tbl[key]=old end end end
    if what==1 then set(c,'speedKmh',bad) elseif what==2 then set(c.position,'x',bad) elseif what==3 then set(c,'splinePosition',bad)
    elseif what==4 then set(c,'lapCount',bad) elseif what==5 then set(c,'aiLevel',bad) elseif what==6 then set(c,'isConnected',false)
    elseif what==7 then set(c.look,'x',0); set(c.look,'z',0) elseif what==8 then set(c,'wheelsOutside',bad) elseif what==9 then set(c,'fuel',bad)
    elseif what==10 then set(c,'aiAggression',bad) elseif what==11 then set(c,'bestLapTimeMs',bad) else set(c.velocity,'z',bad) end
   elseif roll<0.034 and AIcount>0 then local w=W.cars[chaos(1,AIcount)]; if w.mode=='track' then w.d=w.d+chaos(-300,300) end
   elseif roll<0.036 then corrupt={}; local old=h.sim.trackLengthM; h.sim.trackLengthM=0; corrupt[1]=function() h.sim.trackLengthM=old end
   elseif roll<0.038 and n>3 then corrupt={}; local old=h.sim.carsCount; h.sim.carsCount=math.max(1,old-chaos(1,2)); corrupt[1]=function() h.sim.carsCount=old end
   end
  end
 end
 -- ------------------------------------------------------------ journal wrapper
 local logKeys,logAccepted,logAttempts,errorsSeen,logLost={},0,0,{},0
 local logLostBy,logLostSamples={},{}
 local origLog=U.log
 U.log=function(q,t,level,message,index)
  local before=q.serial; local full=q.second==math.floor(t) and q.rateCount>=q.rate
  origLog(q,t,level,message,index)
  logAttempts=logAttempts+1
  if q.serial==before and full then local dup=false; for nn=0,q.count-1 do local row=q[(q.head-nn-1)%q.limit+1]; if t-row.time>q.dedup then break end; if row.level==level and row.message==message and row.index==index then dup=true; break end end; if not dup then logLost=logLost+1; logLostBy[level]=(logLostBy[level] or 0)+1; if #logLostSamples<4 or (level~='INFO' and level~='DEBUG' and #logLostSamples<8) then logLostSamples[#logLostSamples+1]=level..' '..tostring(message):sub(1,120) end end end
  local key=tostring(level)..' '..tostring(message):gsub('[%d%.%-%+]+','#'):sub(1,110)
  local rec=logKeys[key]; if not rec then rec={0,0,tostring(message):sub(1,160)}; logKeys[key]=rec end
  rec[2]=rec[2]+1
  if q.serial~=before then
   rec[1]=rec[1]+1; logAccepted=logAccepted+1
   if level=='ERROR' then errorsSeen[#errorsSeen+1]=tostring(message); fail('log_error',tostring(message):gsub('[%d]+','#'):sub(1,90),index or -1,'',message) end
  end
 end
 -- ------------------------------------------------------------ load the app
 local okLoad,errLoad=pcall(function() assert(loadstring(source,'=AdvancedIA.lua'))() end)
 if not okLoad then fail('update_throw','load',-1,'',errLoad); R.ok=false; return json(R) end
 local e=HUMANAI.engine; local g=e.g; local hostState=HUMANAI.host
 local errorsBefore,hostErrorsBefore=e.errors,hostState.errors
 local function applyConfig()
  local conv=cfg.conv or {offset=-1,side=-1}
  g.offsetSign=conv.offset; g.sideSign=conv.side; g.signProvisional=conv.provisional and true or nil
  if cfg.manual then g.autoProfile=false; g.manualProfile=cfg.manual end
  local base=cfg.base or 'allon'
  local list=cfg.profiles or {cfg.manual or profile}
  for _,pr in ipairs(list) do
   local p=e.profiles[pr]
   if base=='defaults' then C.validate(pr,C.defaults(pr),p)
   elseif base=='allon' then for _,grp in ipairs(C.sections) do p['section_'..grp]=true end
   elseif base:sub(1,7)=='preset:' then C.applyBuiltin(g,e.profiles,base:sub(8),pr,false,nil,trackId,L) end
  end
  if cfg.rules then C.applyRules(cfg.rules,e.profiles) end
  R.changedBy={}
  for _,pr in ipairs(list) do
   local p=e.profiles[pr]
   if cfg.sections then for grp,on in pairs(cfg.sections) do p['section_'..grp]=on end end
   if cfg.set then for key,value in pairs(cfg.set) do p[key]=value end end
   C.validate(pr,p,p); p.configured=true
   if cfg.set then for key,value in pairs(cfg.set) do if p[key]~=value and not (type(value)=='number' and type(p[key])=='number' and math.abs(p[key]-value)<1e-9) then R.changedBy[pr..'.'..key]=tostring(p[key]) end end end
  end
  if cfg.gset then
   for key,value in pairs(cfg.gset) do g[key]=value end
   C.validateGlobals(g,g)
   for key,value in pairs(cfg.gset) do if g[key]~=value then R.changedBy['g.'..key]=tostring(g[key]) end end
  end
  if cfg.keepSessionPreset==nil then g.presetBySession=(cfg.base=='session') else g.presetBySession=cfg.keepSessionPreset end
  if cfg.gset and cfg.gset.presetBySession~=nil then g.presetBySession=cfg.gset.presetBySession end
  E.changed(e)
 end
 -- ------------------------------------------------------------ main loop
 local sampleAt={}
 for _,f in ipairs(cfg.samples or {0.34,0.67,1}) do sampleAt[math.max(1,math.floor(frames*f))]=true end
 local lastTime=e.time; local plain=0; local startClock=os.clock(); local maxFrame=0
 local prevOffset={}
 local stateHist={}
 local drawEvery=cfg.draw or 0
 local dtMode=cfg.dtMode or 'fixed'
 local activeFrames,activeMax,neutralSeen,redSeen,yellowSeen,scSeen=0,0,false,false,false,false
 local flipA,flipB=math.floor(frames*0.45),math.floor(frames*0.55); local flipSaved,flipP,reapplyAt
 local pitRes,pitHeld={},{}
 for fr=1,frames do
  frameNo=fr
  local dt=dt0
  local badDt=false
  if dtMode=='jitter' then dt=dt0*(0.4+1.4*rand())
  elseif dtMode=='spikes' then local r=rand(); if r<0.01 then dt=0.3; badDt=true elseif r<0.015 then dt=0; badDt=true elseif r<0.02 then dt=-0.01; badDt=true elseif r<0.022 then dt=0/0; badDt=true elseif r<0.03 then dt=0.2 elseif r<0.04 then dt=1e-5 end end
  local wdt=finite(dt) and dt>0 and math.min(dt,0.25) or 0
  W.t=W.t+wdt; simT=W.t
  local okW,errW=pcall(worldStep,wdt,wdt==0)
  if okW then okW,errW=pcall(publish,wdt) end
  if not okW then fail('bench_error','world',-1,'',errW); break end
  h.sim.gameTime=h.sim.gameTime+wdt
  if fr==3 then local okC,errC=pcall(applyConfig); if not okC then fail('bench_error','applyConfig',-1,'',errC); break end end
  if cfg.flip then
   local okF,errF=pcall(function()
    if fr==flipA then
     if cfg.flip=='sections' then flipSaved={}; for _,grp in ipairs(C.sections) do local key='section_'..grp; flipSaved[key]=e.p[key]; if grp~='lights' then e.p[key]=false end end; flipP=e.p; E.changed(e)
     elseif cfg.flip=='disable' then g.enabled=false
     elseif cfg.flip=='profile' then E.select(e,e.profile=='C' and 'J' or 'C')
     elseif cfg.flip=='reload' then
      h.releasing=true; HUMANAI.release(); h.releasing=false
      assert(loadstring(source,'=AdvancedIA.lua'))()
      e=HUMANAI.engine; g=e.g; hostState=HUMANAI.host; errorsBefore=e.errors; hostErrorsBefore=hostState.errors; lastTime=e.time; reapplyAt=fr+2; prevOffset={}
     end
    elseif fr==flipB then
     if cfg.flip=='sections' then for key,value in pairs(flipSaved) do flipP[key]=value end; E.changed(e)
     elseif cfg.flip=='disable' then g.enabled=true
     elseif cfg.flip=='profile' then g.autoProfile=cfg.manual==nil; if cfg.manual then g.manualProfile=cfg.manual end; E.changed(e) end
    end
    if reapplyAt==fr then applyConfig() end
   end)
   if not okF then fail('update_throw','flip '..tostring(cfg.flip),-1,'',errF); break end
   if fr>=flipA and fr<=flipB+6 then plain=0 end
  end
  local c0=os.clock()
  local ok,err=xpcall(function() script.update(dt) end,debug.traceback)
  local cost=os.clock()-c0; if cost>maxFrame then maxFrame=cost end
  if cost>0.25 and fr>5 then fail('slow_frame','update',-1,string.format('%.0f ms',cost*1000),'',true) end
  if not ok then fail('update_throw','script.update',-1,'',err); break end
  if drawEvery>0 and fr%drawEvery==0 then
   local okD,errD=xpcall(function() script.HUMANAI__HUD(); if fr%(drawEvery*4)==0 then script.HUMANAI__MAIN() end end,debug.traceback)
   if not okD then fail('update_throw','draw',-1,'',errD) end
  end
  if e.errors>errorsBefore then fail('engine_error',(errorsSeen[#errorsSeen] or '?'):gsub('%d+','#'):sub(1,90),-1,e.errors,errorsSeen[#errorsSeen] or 'engine.errors grew without an ERROR line'); errorsBefore=e.errors end
  if hostState.errors>hostErrorsBefore then fail('host_error',(errorsSeen[#errorsSeen] or '?'):gsub('%d+','#'):sub(1,90),-1,hostState.errors,errorsSeen[#errorsSeen] or 'host.errors grew without an ERROR line'); hostErrorsBefore=hostState.errors end
  if e.panic then fail('panic','engine.panic',-1,'',errorsSeen[#errorsSeen] or ''); break end
  -- time
  if not finite(e.time) then fail('time','engine.time',-1,e.time,'') elseif e.time<lastTime-1e-9 and (e.rebaseDelta or 0)==0 then fail('time','engine.time',-1,e.time,'went backwards from '..lastTime) end
  lastTime=e.time
  -- guard
  local sim=h.sim
  local worldPlain=not sim.isPaused and not sim.isReplayActive and not sim.isSessionFinished and sim.trackLengthM>0 and not badDt and fr>3
  if worldPlain then plain=plain+1 else plain=0 end
  local guard=tostring(e.guard); R.guards[guard]=(R.guards[guard] or 0)+1
  if fr>6 then
   local want
   if sim.isPaused and not sim.isReplayActive and g.enabled then want='paused'
   elseif sim.isReplayActive and g.enabled then want='replay'
   elseif plain>=6 then want=(not g.enabled) and 'disabled' or (not C.any(e.p)) and 'nosections' or 'ready' end
   if want and guard~=want and not badDt and not (sim.isPaused and sim.isReplayActive) then fail('guard',guard..' instead of '..want,-1,guard,'profile '..tostring(e.profile)) end
  end
  -- commands and states
  local f=e.frame
  if f and guard~='dt' then
   local act=0
   for i=1,f.count do
    local cmd=e.commands[i]; local s=e.states[i]; local a=f.cars[i]
    if not finite(cmd.offset) then fail('cmd_nan','offset',i,cmd.offset) elseif math.abs(cmd.offset)>1+1e-9 then fail('cmd_offset','offset',i,cmd.offset) end
    if not finite(cmd.level) then fail('cmd_nan','level',i,cmd.level) end
    if not finite(cmd.aggression) then fail('cmd_nan','aggression',i,cmd.aggression) end
    if not finite(cmd.caution) then fail('cmd_nan','caution',i,cmd.caution) end
    if not finite(cmd.brake) then fail('cmd_nan','brake',i,cmd.brake) elseif cmd.brake<0 or cmd.brake>1 then fail('cmd_brake','brake',i,cmd.brake) elseif cmd.brake>K.brakeMax+1e-9 then fail('cmd_brake_max','brake',i,cmd.brake,'',true) end
    local th=cmd.throttleLimit
    if th~=nil then if not finite(th) then fail('cmd_nan','throttleLimit',i,th) elseif th<0 or th>1+1e-9 then fail('cmd_throttle','throttleLimit',i,th) end end
    local ls=cmd.levelScale
    if ls~=nil then if not finite(ls) then fail('cmd_nan','levelScale',i,ls) elseif ls<=0 then fail('cmd_scale','levelScale',i,ls) end end
    for q=1,3 do
     local key=q==1 and 'speedLimit' or q==2 and 'yellowLimit' or 'scSpeed'
     local v=cmd[key]
     if v~=nil then if type(v)~='number' or v~=v then fail('cmd_nan',key,i,v) elseif v<=0 then fail(v<0 and 'cmd_speed' or cmd.active and 'cmd_speed_zero' or 'cmd_speed_idle',key,i,v,string.format('state %s (%s), active %s, pit %s, kmh %.1f, valid %s, offtrack %s, finished %s, pitExitUntil-now %.1f, dangerLowered %s, dangerSaved %s, trafficLimit %s, yieldCapNow %s',tostring(s.state),tostring(s.reason),tostring(cmd.active),tostring(a.pit),a.kmh or -1,tostring(a.valid),tostring(a.offtrack),tostring(a.finished),(s.pitExitUntil or 0)-e.time,tostring(s.dangerLowered),tostring(s.dangerSaved),tostring(s.trafficLimit),tostring(s.yieldCapNow)),v>=0) end end
    end
    if cmd.active then
     act=act+1
     if cmd.level<K.minNativeLevel-1e-9 or cmd.level>K.nativeLevelMax+1e-9 then fail('cmd_level','level',i,cmd.level) end
     if cmd.aggression<-1e-9 or cmd.aggression>K.aggrCeil+1e-9 then fail('cmd_aggr','aggression',i,cmd.aggression) end
     if cmd.caution<K.minCaution-1e-9 or cmd.caution>K.maxCaution+1e-9 then fail('cmd_caution','caution',i,cmd.caution) end
     if a.player then fail('player_active','active',i,'true','active command for the player car') end
     stateHist[s.state]=(stateHist[s.state] or 0)+1
    end
    if a.player and (cmd.rulePit or cmd.pitHold or cmd.scPark or cmd.recover) then fail('player_flag',(cmd.rulePit and 'rulePit ' or '')..(cmd.pitHold and 'pitHold ' or '')..(cmd.scPark and 'scPark ' or '')..(cmd.recover and 'recover' or ''),i,'true','',true) end
    if not (finite(s.offset) and finite(s.filtered) and finite(s.velocity) and finite(s.base)) then fail('state_nan','offset/filtered/velocity/base',i,tostring(s.offset)..'/'..tostring(s.filtered)..'/'..tostring(s.velocity)..'/'..tostring(s.base))
    elseif math.abs(s.offset)>0.950001 then fail('state_offset','offset',i,s.offset,'',true) end
    if (s.directionCount or 0)>K.directionLimit then fail('dircount','directionCount',i,s.directionCount) end
    -- tests/fixture.lua: never a lateral move towards an occupied side
    local row=e.perception.rows[i]
    local old=prevOffset[i]
    if old and plain>=6 and not a.teleport and not a.pit and not cmd.gridWake and guard=='ready' and a.valid and a.control and not a.player and s.state~='IDLE' then
     if row.left and s.offset<old-1e-9 then fail('move_occupied','towards occupied left',i,string.format('%.4f -> %.4f',old,s.offset),'state '..tostring(s.state),true)
     elseif row.right and s.offset>old+1e-9 then fail('move_occupied','towards occupied right',i,string.format('%.4f -> %.4f',old,s.offset),'state '..tostring(s.state),true) end
    end
    prevOffset[i]=(not a.pit and guard=='ready' and a.valid) and s.offset or nil
   end
   if act>0 then activeFrames=activeFrames+1; if act>activeMax then activeMax=act end end
   local inc=e.incidents
   if inc then neutralSeen=neutralSeen or inc.neutral==true; redSeen=redSeen or inc.red==true; yellowSeen=yellowSeen or (inc.zoneCount or 0)>0; scSeen=scSeen or inc.neutralMode=='sc' end
  end
  if (hostState.rejected or 0)>0 then fail('applier_rejected','rejected',-1,hostState.rejected) end
  if f and scenario~='chaos' then
   if (f.errors or 0)>0 then fail('snapshot_error','frame.errors',-1,f.errors,'the reading of the session failed (src/snapshot.lua): '..tostring(f.readError)) end
   if (f.invalid or 0)>0 and playerMode~='ghost' then fail('snapshot_invalid','frame.invalid',-1,f.invalid,'a car could not be read (src/snapshot.lua, readCar)') end
  end
  -- rule D12 of the app (no command in the pit lane, Beta 1.58): what it wrote is given back within the ramp of the lane
  for i=1,n-1 do
   local c=h.cars[i]
   if (c.isInPitlane or c.isInPit) and guard=='ready' and plain>0 then
    local off=math.abs(h.offsets[i] or 0)>1e-6; local spd=(h.speedLimits[i] or 1e9)<1e9 and not W.cars[i].sc; local thr=(h.throttleLimits[i] or 1)<1
    if off or spd or thr then
     -- a car that the app holds or parks in its box is left untouched on purpose (Beta 1.58, tests/review158.lua): soft
     local st=hostState.cars and hostState.cars[i+1]; local held=st and (st.stop or st.parked or st.scHeld) and true or false
     -- a car the app cannot read (index beyond carsCount, or disconnected / inactive) cannot be given back: soft, timed
     -- apart (the app has its 2 s once the car is readable again). The real game never hides a car that carries a write of
     -- the app (carsCount fixed for the process; isConnected / isActive false only online, where the app writes nothing) -
     -- review 2.0.5 r3 K
     local unseen=i>=(h.sim.carsCount or n) or c.isConnected==false or c.isActive==false
     if held or unseen then pitHeld[i]=(pitHeld[i] or 0)+wdt; pitRes[i]=0 else pitRes[i]=(pitRes[i] or 0)+wdt; pitHeld[i]=0 end
     local since=(held or unseen) and pitHeld[i] or pitRes[i]
     if since>2 then fail(unseen and 'pit_residue_unseen' or held and 'pit_residue_held' or 'pit_residue',(off and 'offset ' or '')..(spd and 'top speed ' or '')..(thr and 'throttle limit ' or '')..(hostState.calibrationIndex==i+1 and '(car of the lateral-sign measure)' or ''),i+1,
      string.format('offset %.3f, top speed %s, throttle %s',h.offsets[i] or 0,tostring(h.speedLimits[i]),tostring(h.throttleLimits[i])),
      string.format('command of the app still in the game after %.1f s in the pit lane (in its box: %s, %.0f km/h%s%s)',since,tostring(c.isInPit),c.speedKmh,held and ', car held or parked by the app' or '',unseen and ', car not readable by the app' or ''),held or unseen) end
    else pitRes[i]=0; pitHeld[i]=0 end
   else pitRes[i]=0; pitHeld[i]=0 end
  end
  if cfg.hook then cfg.hook(e,fr,h,W,R) end
  if sampleAt[fr] then
   collectgarbage('collect')
   local total,sizes,nans=walk({{'engine',e,2},{'host',hostState,2}})
   for _,path in ipairs(nans) do fail('nan_state',path:gsub('%[%d+%]','[#]'),-1,'NaN',path) end
   local top={}
   for key,count in pairs(sizes) do if count>=40 then top[key]=count end end
   R.sizes[#R.sizes+1]={f=fr,t=math.floor(simT),total=total,mem=math.floor(collectgarbage('count')),by=top}
  end
 end
 if not cfg.noRelease and not R.counts.bench_error and not R.counts.update_throw then
  frameNo=frameNo+1
  h.releasing=true
  local okR,errR=xpcall(function() HUMANAI.release() end,debug.traceback)
  h.releasing=false
  if not okR then fail('update_throw','release',-1,'',errR) end
  if hostState.errors>hostErrorsBefore then fail('host_error','release: '..(errorsSeen[#errorsSeen] or '?'):gsub('%d+','#'):sub(1,80),-1,hostState.errors,errorsSeen[#errorsSeen] or '') end
  for i=1,n-1 do
   local c=h.cars[i]; local what=nil
   local function left(kind,value) fail('release_residue',kind,i+1,value,string.format('left in the game after the app was unloaded (car in pit lane %s, box %s, %.0f km/h)',tostring(c.isInPitlane),tostring(c.isInPit),c.speedKmh or -1),true) end
   if math.abs(h.offsets[i] or 0)>1e-9 then left('offset',h.offsets[i]) end
   if (h.speedLimits[i] or 1e9)<1e9 then left('top speed',h.speedLimits[i]) end
   if (h.throttleLimits[i] or 1)<1 then left('throttle limit',h.throttleLimits[i]) end
   if (h.controls[i].brake or 0)>0 then left('brake',h.controls[i].brake) end
   if h.parked[i] then left('no input (parked)','true') end
   if h.pitRequests[i] then left('pit request','true') end
   if h.drsBlocks[i] then left('DRS blocked','true') end
   if (h.grips[i] or 1.2)~=1.2 then left('grip',h.grips[i]) end
   local fr=h.fuelRequests[i]; if fr and fr.fuel~=math.huge then left('requested fuel',fr.fuel) end
   local b=h.laneBase[i]
   if b and scenario~='chaos' then
    if b.level and math.abs((c.aiLevel or 0)-b.level)>1e-6 then left('level',string.format('%.4f, was %.4f',c.aiLevel or -1,b.level)) end
    if b.aggression and math.abs((c.aiAggression or 0)-b.aggression)>1e-6 then left('aggression',string.format('%.4f, was %.4f',c.aiAggression or -1,b.aggression)) end
   end
  end
  if h.drsBlocks[0] then fail('release_residue','DRS of the player blocked',1,'true','',true) end
  if (h.flag or 0)~=0 then fail('release_residue','flag override',-1,h.flag,'',true) end
 end
 U.log=origLog
 -- ------------------------------------------------------------ report
 local minutes=math.max(1/60,simT/60)
 local floodOne=cfg.floodOne or math.max(100,60*minutes)
 local floodAll=cfg.floodAll or math.max(400,20*n)
 local top={}
 for key,rec in pairs(logKeys) do top[#top+1]={key=key,n=rec[1],tried=rec[2],sample=rec[3]} end
 table.sort(top,function(a,b) if a.n==b.n then return a.key<b.key end return a.n>b.n end)
 for k=1,#top do
  local r=top[k]
  if r.n>math.max(floodOne,(cfg.cars or 0)*math.max(2,#(cfg.profiles or {1}))) then fail('log_flood',r.key:sub(1,90),-1,r.n,string.format('%d accepted lines in %.1f simulated minutes (%d attempts): %s',r.n,minutes,r.tried,r.sample)) end
  if r.tried>frames*0.5 and r.tried>600 then fail('log_attempts',r.key:sub(1,90),-1,r.tried,string.format('%d calls of U.log in %d frames (accepted %d): %s',r.tried,frames,r.n,r.sample),true) end
 end
 if logAccepted/minutes>floodAll then fail('log_flood','total',-1,logAccepted,string.format('%.0f lines per simulated minute',logAccepted/minutes)) end
 for k=#top,13,-1 do top[k]=nil end
 local journalBytes=0
 for path,data in pairs(h.files) do if type(path)=='string' and path:sub(1,5)=='logs/' and type(data)=='string' then journalBytes=journalBytes+#data end end
 if logLost>0 then fail('log_lost','rate limiter',-1,logLost,string.format('%d line(s) refused by the %d lines per second limit of the journal ring (never written): %s',logLost,K.logRate,table.concat(logLostSamples,' || ')),true) end
 if (logLostBy.ERROR or 0)+(logLostBy.WARN or 0)>0 then fail('log_lost_warn','WARN or ERROR line refused by the rate limiter',-1,(logLostBy.ERROR or 0)+(logLostBy.WARN or 0),table.concat(logLostSamples,' || '),true) end
 R.log={lost=logLost,accepted=logAccepted,attempts=logAttempts,perMinute=math.floor(logAccepted/minutes),journalBytes=journalBytes,top=top}
 R.stats={frames=frameNo,simSeconds=math.floor(simT),cpu=math.floor((os.clock()-startClock)*1000),maxFrameMs=math.floor(maxFrame*1000),activeFrames=activeFrames,activeMax=activeMax,
  neutral=neutralSeen,red=redSeen,yellow=yellowSeen,sc=scSeen,profile=tostring(e.profile),guard=tostring(e.guard),offsetSign=g.offsetSign,sideSign=g.sideSign,provisional=g.signProvisional==true,
  capFailures=hostState.caps and hostState.caps.failureCount or 0,states=stateHist,length=L,
  leaderLaps=h.sim.leaderLapCount or 0,sessionLaps=h.session and h.session.laps or 0,raceOver=W.raceOver==true,raceOverAt=W.raceOverAt and math.floor(W.raceOverAt) or -1,lapEst=math.floor(lapEst)}
 do local fin,box,trk=0,0,0; for i=0,n-1 do local w=W.cars[i]; if w.finished then fin=fin+1 end; if w.mode=='box' then box=box+1 elseif w.mode=='track' then trk=trk+1 end end; R.stats.finishedCars=fin; R.stats.inBox=box; R.stats.onTrack=trk end
 do local refused=(R.counts.physics_assert or 0); local capf=hostState.caps and hostState.caps.failureCount or 0
  if capf>refused then local names={}; for name,cap in pairs(hostState.caps) do if type(cap)=='table' and cap.error then names[#names+1]=name..': '..tostring(cap.error):sub(1,80) end end; table.sort(names)
   fail('cap_failures','capability failures without a refused write',-1,capf-refused,table.concat(names,' | '),true) end end
 local hard=0; for _ in pairs(R.counts) do hard=hard+1 end
 R.ok=hard==0
 return json(R)
end
-- Settings of src/config.lua for the launcher: schema, bounds, choices, visibility per profile, globals.
function M.describe()
 local out={schema={},globals={},profiles=C.profiles,sections=C.sections,rules=C.ruleCategories,ruleProfiles=C.ruleProfiles,release=C.release,invariants=M.invariants}
 for _,s in ipairs(C.schema) do
  local row={key=s.key,group=s.group,defaults={},hidden={},pending=C.pendingKeys[s.key] and true or false,integer=C.integerKeys[s.key] and true or false}
  if s.min then row.min=s.min; row.max=s.max; row.kind='number' elseif s.choices then row.kind='enum'; row.choices=s.choices else row.kind='bool' end
  for _,p in ipairs(C.profiles) do row.defaults[p]=s.defaults[p]; row.hidden[p]=C.hidden(p,s.key) and true or false end
  out.schema[#out.schema+1]=row
 end
 for key,d in pairs(C.globalDefaults) do
  local row={key=key,kind=type(d),default=d,runtime=false}
  if C.globalBounds[key] then row.min=C.globalBounds[key][1]; row.max=C.globalBounds[key][2] end
  if C.globalChoices[key] then row.choices=C.globalChoices[key]; row.kind='enum' end
  for _,rk in ipairs(C.globalRuntimeKeys) do if rk==key then row.runtime=true end end
  out.globals[#out.globals+1]=row
 end
 table.sort(out.globals,function(a,b) return a.key<b.key end)
 return json(out)
end
return M
