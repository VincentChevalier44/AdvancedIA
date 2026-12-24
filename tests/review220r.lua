-- 2.2.0, relecture adversariale du 21 décembre 2026 (soir, 5 relecteurs, code changé depuis la 2.1.0) et alignement des
-- règlements sur les textes officiels (FIA : F1 2007 à 2027, WEC 2026, Coupe du monde GT 2026 ; SRO : GT World Challenge
-- Europe 2026 ; ACO : Le Mans 2026). Chaque test rejoue le défaut prouvé. Chargé par tests/extended.lua. Noms LOCK_*_220R
-- (tests/LOCKS.md) ; les restitutions à AC (erreur répétée, déchargement) sont dans tests/integration_cases.lua.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local J=require('src/journal')
local Sport=require('src/regulations')
local Pits=require('src/pits')
local K=C.K
local tests={}

-- Rythme réaliste : une bosse apprise, course relancée, nouvelles bosses. La liste repartait avec un trou (index gardé) :
-- src/surface.lua plantait et toute l'app s'arrêtait (panique).
tests.LOCK_ROUGH_RESTART_NO_PANIC_220R=function()
 local S=require('src/surface')
 for before=0,3 do
  local s={persona={}}; local e={session=0,raceGen=0,stats={},incidents={},runtimeG={useSlideAssist=true},states={s},commands={{active=true}}}
  local a={id='x',valid=true,control=true,splineValid=true,spline=0,kmh=200,speed=55,slip=0,slot=1,gas=1,brake=0,verticalSpeed=0}
  local f={count=1,length=5000,started=true,cars={a}}; local now=100
  local function bump(x)
   a.spline=x; a.slip=0; a.verticalSpeed=0; for _=1,3 do now=now+1/60; S.observe(e,f,a,s,0,now,1/60) end
   a.verticalSpeed=(K.bumpAy+10)/60; now=now+1/60; S.observe(e,f,a,s,0,now,1/60)
   a.slip=12; now=now+1/60; S.observe(e,f,a,s,0,now,1/60); now=now+1
  end
  for k=1,before do bump(k*0.1) end
  e.raceGen=1
  for k=1,6 do bump(k*0.1+0.03); S.resolve(e,f,now+20,1/60) end
  assert(#s.roughList==6,before..' learnt before the restart: list without a hole, '..#s.roughList)
 end
end

local function learnt(cars,patterns)
 local Classes=require('src/classes'); local states={}; local n=#cars
 for i=1,n do
  states[i]={pace={},paceCount=60,paceMean=cars[i].v/3.6,class=2,classified=false,classCandidate=0,classCycles=0}
  for b=1,60 do states[i].pace[b]=cars[i].v/3.6 end
  cars[i].valid=true; cars[i].identity=cars[i].id..'/'..i; cars[i].name=cars[i].id
 end
 local t=Classes.new(); local p={classGapPct=8,classPatterns=patterns or '',multiClass=true}; Classes.configure(t,p)
 local now=0; for _=0,4 do Classes.update(t,cars,states,n,p,now,1); now=now+61 end
 return states
end
-- Modèle inconnu parmi des GT3 et des GT4 reconnues : classe d'allure la plus proche, jamais « devant » les GT3 (rang 1 ou 2).
tests.LOCK_UNKNOWN_MODEL_CLASS_220R=function()
 local s=learnt({{id='ks_audi_r8_lms_2016',v=214},{id='ks_ferrari_488_gt3',v=214},{id='ks_porsche_718_gt4',v=190},{id='acme_cayman_clubsport',v=190},{id='acme_tcr',v=185}})
 assert(s[1].class==3 and s[3].class==4,'known models'); assert(s[4].class==4 and s[5].class==4,'slower unknown cars never ahead of the GT3: '..s[4].class..' '..s[5].class)
 s=learnt({{id='ks_audi_r8_lms_2016',v=214},{id='ks_ferrari_488_gt3',v=214},{id='ks_porsche_718_gt4',v=190},{id='acme_gt3evo_x',v=214}})
 assert(s[4].class==3,'unknown car at GT3 pace: GT3 class, '..s[4].class)
 -- Une seule classe reconnue : comme la 2.1.0 (rang d'allure).
 s=learnt({{id='ks_audi_r8_lms_2016',v=214},{id='acme_proto',v=243}},'r8_lms:3')
 assert(s[2].class==1,'single known class: pace rank kept, '..s[2].class)
end

-- Deux changements de session sans mesure entre eux : la mémoire des classes du week-end reste.
tests.LOCK_CLASS_MEMORY_TWO_CHANGES_220R=function()
 for _,case in ipairs({'off','paused'}) do
  local e,f=F.scene('P',4); for _,k in ipairs({'P','Q','C'}) do e.profiles[k].multiClass=true end
  if case=='off' then e.profiles.Q.multiClass=false end; E.changed(e)
  for i=1,4 do f.cars[i].id='mod_'..(i<3 and 'proto' or 'gt'); f.cars[i].identity='mod'..i end
  F.tick(e,f,1/60)
  for _=1,3 do
   for i=1,4 do local s=e.states[i]; s.paceCount=60; s.paceMean=i<3 and 67 or 58; for b=1,60 do s.pace[b]=s.paceMean end end
   e.classes.nextAt=0; F.tick(e,f,1/60)
  end
  if case=='off' then f.session=1; f.type=2; f.configType=2; F.tick(e,f,1/60)
  else f.session=2; f.type=3; f.configType=3; f.paused=true; F.tick(e,f,1/60); f.paused=false; E.sessionStarted(e) end
  f.session=2; f.type=3; f.configType=3; f.configTrackDay=false; F.tick(e,f,1/60)
  for i=1,4 do local s=e.states[i]; assert(s.classified and s.class==(i<3 and 1 or 2),case..': car '..i..' lost its class') end
 end
end

-- IA qui perd brutalement son allure (moteur cassé) ou IA lente saine : évitée quand elle ne peut pas être doublée.
local function slowAhead(set)
 local e,f=F.scene('C',4); local p=e.profiles.C; p.personalLineJitter=0; p.pressureEnabled=false; p.redFlagEnabled=false; p.yieldEnabled=false
 if set then set(p) end; E.changed(e); e.startedAt=-1000
 F.place(f,1,1000,250); F.place(f,2,4700,250); F.place(f,3,5000,250); F.place(f,4,9000,250); F.tick(e,f,1/60)
 for i=1,4 do local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=250/3.6 end; s.longRatio=1; s.longRatioTime=K.longRatioMin end
 F.tick(e,f,12,true)
 return e,f
end
local function avoids(e,f,dead,gap)
 local z=f.cars[3].z; local seen=false
 for k=0,360 do
  local v=math.max(60,230-k); z=z+v/3.6/60; F.place(f,3,z,v); if dead then f.cars[3].engineLife=0 end
  if not seen and e.states[3].abnormal then seen=true end
  F.place(f,2,z-gap,seen and v+60 or v+2); F.place(f,1,1000,250); F.place(f,4,z+4000,250); F.tick(e,f,1/60)
  if e.states[2].state=='AVOID' then return true end
 end
 return false
end
tests.LOCK_CANNOT_PASS_THEN_AVOID_220R=function()
 local e,f=slowAhead(); assert(avoids(e,f,true,90),'broken engine: always avoided (LOCK_SUDDEN_DROP_207)')
 e,f=slowAhead(function(p) p.overtakeEnabled=false end); assert(avoids(e,f,false,90),'overtakes off: the slow car is avoided, never hit')
end

-- Arrêt imposé sur toute la course (fenêtre 0-100 %) : aucune IA appelée avant K.stopEarliest, joueur pas rappelé avant.
tests.LOCK_NO_EARLY_MANDATORY_STOP_220R=function()
 local e,f=F.scene('C',20); C.preset('Course','C',e.profiles.C); C.applyRules('F1',e.profiles); e.g.mandatoryManual=false; e.profiles.C.raceStart='standing'; E.changed(e)
 f.sessionLaps=50; f.leaderLaps=0; f.timedRace=false; f.sessionMinutes=0; f.length=5000; f.started=false
 local v={}
 for i=1,f.count do local a=f.cars[i]; v[i]=4900-i*12; F.place(f,i,v[i],0); a.lap=0; a.fuel=110; a.maxFuel=110; a.fuelPerLap=0; a.tyresKnown=true; a.compoundIndex=0; a.currentTyreIsDry=true
  a.dryCompounds={[0]=true,[1]=true}; a.tyreNames={[0]='S',[1]='M'}; a.dryList={0,1}; a.wearKnown=true; a.tyreWear={0,0,0,0} end
 e.session=-1; F.tick(e,f,1); f.started=true; F.tick(e,f,0.1)
 assert(e.pits.tyreRule and e.pits.state=='open','two-compound rule over the whole race')
 while f.leaderLaps<9 do
  for i=1,f.count do local a=f.cars[i]; local sp=5000/90*(1-0.0002*i); v[i]=v[i]+sp*0.5; a.z=v[i]; a.spline=(v[i]/5000)%1; a.kmh=sp*3.6; a.speed=sp; a.lap=math.max(0,math.floor(v[i]/5000)-1); a.fuel=a.fuel-0.012
   local w=(a.tyreWear[1] or 0)+0.012*0.5/90; a.tyreWear={w,w,w,w}; a.x=0 end
  f.leaderLaps=f.cars[1].lap; f.time=f.time+0.5; F.sense(f); for _=1,2 do E.step(e,f,0.25) end
  for i=2,f.count do local cmd=e.commands[i]; assert(not (cmd.rulePit or cmd.stratCalled),'AI '..i..' called on lap '..(f.cars[i].lap+1)..' of 50') end
  assert(e.incidents.playerPitDue==0 and e.incidents.playerPitHint~=true,'player not reminded before 20 % of the race')
 end
end

-- Règle des gommes levée sous 5 tours ; Monaco avec une fenêtre changée : un seul arrêt ; règle remplie : plus de rappel.
tests.LOCK_TYRE_RULE_LIMITS_220R=function()
 local function scene(laps,track,set)
  local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); C.applyRules('F1',e.profiles); e.g.mandatoryManual=false; e.profiles.C.raceStart='standing'
  for k,v in pairs(set or {}) do e.profiles.C[k]=v end; E.changed(e)
  f.track=track or 'test'; f.sessionLaps=laps; f.timedRace=false; f.sessionMinutes=0; f.leaderLaps=0; f.started=false
  for i=1,3 do local a=f.cars[i]; a.lap=0; a.tyresKnown=true; a.compoundIndex=0; a.currentTyreIsDry=true; a.dryCompounds={[0]=true,[1]=true}; a.tyreNames={[0]='S',[1]='M'}; a.dryList={0,1} end
  e.session=-1; F.tick(e,f,1); f.started=true; F.tick(e,f,1); return e,f
 end
 local e=scene(4); assert(e.pits.waived and e.pits.state=='off','4 laps: no stop required, '..e.pits.state)
 e=scene(5); assert(not e.pits.waived and e.pits.state=='open','5 laps: FIA rule')
 e=scene(20,'ks_monaco'); assert(e.run.monacoSets and e.run.mandatoryStops==2,'Monaco 2025: three sets')
 e=scene(20,'ks_monaco',{pitWindowOpenPct=20,pitWindowClosePct=95}); assert(not e.run.monacoSets and e.run.mandatoryStops==1,'Monaco, own window: one stop, no unfair penalty')
 local f; e,f=scene(20); local pc=e.pits.cars[1]; f.leaderLaps=10; for i=1,3 do f.cars[i].lap=10; f.cars[i].spline=0.5 end; F.tick(e,f,1)
 assert(e.incidents.playerPitDue==1,'one compound at half distance: stop due')
 pc.usedCount=2; pc.windowStops=0; assert(not Pits.compoundDue(e,pc)); F.tick(e,f,0.2); assert(e.incidents.playerPitDue==0,'two compounds used: no more reminder')
end

-- Fenêtre publiée à SpotterEngineer : du tour 1 pour tout le monde quand la règle court sur toute la course (avant : -1).
tests.LOCK_PLAN_WINDOW_FROM_START_220R=function()
 local Plan=require('src/plan'); local Layout=require('src/plan_layout')
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); C.applyRules('F1',e.profiles); e.g.mandatoryManual=false; e.profiles.C.raceStart='standing'; E.changed(e)
 f.sessionLaps=20; f.timedRace=false; f.sessionMinutes=0; f.leaderLaps=5; f.configType=3
 for i=1,4 do local a=f.cars[i]; a.lap=5; a.spline=0.5-0.05*i; a.tyresKnown=true; a.compoundIndex=0; a.dryCompounds={[0]=true,[1]=true}; a.tyreNames={[0]='S',[1]='M'}; a.dryList={0,1}; a.position=i end
 F.tick(e,f,0.2)
 local o={cars={},mandatoryStops=-9,totalLaps=-9,planVersion=0,serial=0}; for i=0,Layout.maxCars-1 do o.cars[i]={valid=false,compound='',nextCompound=''} end
 Plan.publish(Plan.new(),o,e,f)
 for i=0,3 do assert(o.cars[i].windowFromLap==1 and o.cars[i].windowToLap==20,'car '..(i+1)..': '..tostring(o.cars[i].windowFromLap)..'-'..tostring(o.cars[i].windowToLap)) end
end

-- Séance de qualifications simulée : Runs.update et le format officiel, voitures sur un tour de `lap` secondes.
local function qualify(o)
 local Runs=require('src/runs'); local n,lap,dt=o.n,o.lap or 85,o.dt or 0.5
 local e={run={sport=o.sport,format=Sport.info[o.sport].format,series=Sport.info[o.sport].series,qualiRuns=true,realisticPace=false},profile='Q',states={},commands={},g={},runtimeG={seed=1},
  incidents={red=false,neutral=false,gate={},cars={}},weather={wet=false},pits={cars={}},bestLap={cars={},field=0},stats={},stopCap=true,pitCap=true,note=function() end}
 for i=1,K.maxCars do
  e.commands[i]={}; e.states[i]={persona={grade=(i%4)+1,strategyRisk=0.5},class=o.class and o.class(i) or 2,classified=o.class~=nil}
  e.pits.cars[i]={visit=1,laneStopped=true,perLap=0}
 end
 local f={type=2,session=1,online=false,replay=false,paused=false,started=true,finished=false,time=0,left=o.minutes*60,sessionMinutes=o.minutes,length=4500,count=n,player=1,track='t',layout='',cars={},fuelRate=1}
 for i=1,n do f.cars[i]={valid=true,control=i~=1,player=i==1,identity='c'..i,id='m',name='D'..i,lap=0,lapValid=true,lastLap=0,spline=0,pit=true,inPitBox=true,fuelPerLap=0,maxFuel=0,at='box',pace=lap*(1+0.002*i)} end
 local late,groups=0,{}
 for step=0,math.floor((o.minutes*60+120)/dt) do
  local time=step*dt; f.time=time; f.left=math.max(0,o.minutes*60-time); if o.hook then o.hook(e,f,time) end
  for i=1,n do local c=e.commands[i]; c.rulePit=false; c.pitHold=false; c.laneServed=false end
  Runs.update(e,f,1000+time)
  local q=e.runs.schedule
  if q and q.active and q.heat and groups[#groups]~=q.heat then groups[#groups+1]=q.heat; local k=0; for i=1,n do if not q.rows[i].out then k=k+1 end end; q.heat.left=k end
  for i=1,n do
   local a,c=f.cars[i],e.commands[i]
   if a.at=='box' then
    if a.control and not c.pitHold then a.at='exit'; a.t=0; a.inPitBox=false; if f.left<=0 or q and q.rows and q.rows[i].out then late=late+1 end end
   elseif a.at=='exit' then a.t=a.t+dt; if a.t>=20 then a.at='track'; a.pit=false; a.spline=0.03; a.slow=1.15 end
   elseif a.at=='track' then
    a.spline=a.spline+dt/(a.pace*(a.slow or 1)); if c.rulePit then a.want=true end
    if a.want and a.spline>=0.95 then a.at='in'; a.pit=true; a.t=0; a.want=false; a.slow=1
    elseif a.spline>=1 then a.spline=a.spline-1; a.lap=a.lap+1; a.lastLap=a.pace*a.slow; a.slow=1 end
   else a.t=a.t+dt; if a.t>=25 then a.at='box'; a.inPitBox=true; a.lap=a.lap+1; a.spline=0; e.pits.cars[i].visit=e.pits.cars[i].visit+1 end end
  end
 end
 return groups,late,e.runs.schedule or e.lastQualifying
end
-- Format officiel des qualifications : éliminés au rang seulement, une image à trois roues dehors n'annule pas le tour,
-- personne ne sort après 0:00 ni après son élimination.
tests.LOCK_QUALI_FORMAT_ELIMINATIONS_220R=function()
 local function wide(_,f) for i=2,f.count do local a=f.cars[i]; a.offtrack=a.at=='track' and a.spline>0.4 and a.spline<0.41 end end
 for name,hook in pairs({normal=function() end,wide=wide}) do
  local heats,late,q=qualify({n=20,sport='F1',minutes=60,hook=hook})
  assert(#heats==3 and heats[1].left==20 and heats[2].left==15 and heats[3].left==10,name..': 20, 15, 10 cars, '..#heats)
  assert(late==0,name..': '..late..' forbidden exits'); assert(q.rows[2].best>0,name..': the AI set times')
 end
 local heats=qualify({n=20,sport='F1',minutes=60,hook=function(e,_,t) e.incidents.red=t>215 and t<1100 end})
 assert(heats[2] and heats[2].left==15,'red flag in Q1: five cars out, not every car without a time')
end
-- Qualifications en jeu du 23 décembre 2026 : voiture du joueur en pilote automatique : AC marque chaque tour « coupé », même propre :
-- elle n'avait jamais de chrono et finissait éliminée. Au volant, ou pour une IA, un tour coupé ne compte toujours pas.
tests.LOCK_AUTOPILOT_LAPS_COUNT_IN_QUALIFYING_220R=function()
 for _,auto in ipairs({true,false}) do
  local _,_,q=qualify({n=20,sport='F1',minutes=60,hook=function(_,f) for i=1,f.count do f.cars[i].index=i-1; f.cars[i].autopilot=i>1 or auto end
   for _,i in ipairs({1,5}) do f.cars[i].control=true; f.cars[i].lapNowValid=false; f.cars[i].lastLapValid=false end end})
  assert((q.rows[1].times[1]~=nil)==auto,'player car, autopilot '..tostring(auto)..': '..tostring(q.rows[1].times[1])); assert(q.rows[5].times[1]==nil,'AI with a cut lap: no time'); assert(q.rows[2].times[1]~=nil,'scene: the others set times')
 end
end
-- 24 Heures du Mans 2026 : 12 puis 8 voitures en LMP2 et en LMGT3, 15 puis 10 Hypercar.
tests.LOCK_LE_MANS_HYPERPOLE_220R=function()
 local Format=require('src/qualifyingformat')
 local q=Format.plan('LeMans',4*3600,{6,1},210,60); local seen={}
 for _,h in ipairs(q.heats or q) do if h.advance then seen[#seen+1]=h.group..':'..h.advance end end
 assert(table.concat(seen,' ')=='6:12 1:15 6:8 1:10',table.concat(seen,' '))
end

-- Règlements officiels et décisions du pilote du 21 déc. 2026 (soir).
tests.LOCK_RULES_FROM_REGULATIONS_220R=function()
 local P=C.rulePresets
 assert(P.F1_2007.redRestart=='rolling' and P.F1_2010.redRestart=='rolling' and P.F1_2011.redRestart=='rolling' and P.F1_2015.redRestart=='rolling','until 2017 a suspended race resumes behind the Safety Car')
 assert(P.F1_2018.redRestart=='standing' and P.F1_2024.redRestart=='standing' and P.F1.redRestart=='standing' and P.F1_2026.redRestart=='standing','from 2018: standing restart')
 assert(P.F1_2015.rulesDrsLaps==2 and P.F1_2018.rulesDrsLaps==2 and P.F1_2024.rulesDrsLaps==1 and P.F1.rulesDrsLaps==1 and P.F1_2010.rulesDrs==false,'DRS by season')
 assert(P.F1_2007.pitFuel=='refuel' and P.F1_2010.pitFuel=='plan','refuelling until 2009')
 assert(P.F1_2026.overtakeModeBoostPct==2 and P.Sprint26.overtakeModeBoostPct==2 and P.F1_2027.overtakeModeBoostPct==3,'Overtake Mode gain (owner)')
 local function run(set,minutes,laps)
  local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); C.applyRules(set,e.profiles); e.g.mandatoryManual=false; E.changed(e)
  f.sessionMinutes=minutes or 0; f.sessionLaps=laps or 0; f.timedRace=(minutes or 0)>0
  C.effective('C',e.profiles.C,e.run); C.distanceDefault('C',e.profiles.C,e.g,e.run,f); return e.run,e.profiles.C,e
 end
 for _,set in ipairs({'Endurance','LeMans','Macau'}) do local r=run(set,360); assert(r.mandatoryStops==0 and not r.mandatoryByDistance,set..': no mandatory stop') end
 assert(run('GT_Endurance',180).mandatoryStops==2 and run('GT_Endurance',60).mandatoryStops==0 and run('GT_Endurance',0,30).mandatoryStops==0,'GT Endurance: two stops in three hours')
 assert(run('GT',60).mandatoryByDistance,'GT Sprint: unchanged')
 for _,set in ipairs({'GT','GT_Endurance','Macau','Endurance','LeMans'}) do
  local r,p=run(set,60); assert(r.fcyLimit==80,set..': fixed 80 km/h under FCY'); assert(p.raceStart=='rolling',set..': rolling start')
 end
 do local r,p,e=run('GT',60); p.section_rules=false; C.effective('C',p,e.run); C.distanceDefault('C',p,e.g,e.run,nil); assert(r.fcyLimit==nil and not r.mandatoryByDistance,'racing rules off: no trace of the rule set') end
 assert(run('F1').fcyLimit==nil,'F1: no FCY limit'); assert(run('F1_2010').noUnlap and run('F1_2011').noUnlap and not run('F1_2007').noUnlap and not run('F1').noUnlap,'no unlapping in 2010 and 2011')
 -- Revenir à la F1 ou aux règles de base : départ arrêté ; un choix du joueur sans rapport avec le règlement reste.
 local _,p,e=run('GT'); C.applyRules('F1',e.profiles); assert(p.raceStart=='standing','back to F1'); C.applyRules('Endurance',e.profiles); C.applyRules('base',e.profiles); assert(p.raceStart=='standing','back to base')
 p.raceStart='formation'; C.applyRules('F1',e.profiles); assert(p.raceStart=='formation','own formation lap kept'); p.raceStart='rolling'; C.applyRules('base',e.profiles); assert(p.raceStart=='rolling','own rolling start kept with base rules')
end
-- WEC 14.5.4 : entrée des stands fermée trois tours sous voiture de sécurité, deux après un FCY d'au moins un tour.
tests.LOCK_WEC_PIT_ENTRY_220R=function()
 local I=require('src/incidents'); local f={length=5000}; local p={pitsClosed='pitFcySc'}; local lap=f.length/(K.scNominalKmh/3.6)
 local function closed(fcy,after) return I.pitAccess({neutral=true,neutralMode='sc',neutralSince=0,fcyBefore=fcy},f,p,'C',after) end
 assert(closed(0,2.5*lap) and not closed(0,3.1*lap),'three laps'); assert(closed(300,1.5*lap) and not closed(300,2.5*lap),'two laps after a long FCY'); assert(closed(60,2.5*lap),'short FCY: three laps')
end
-- Hors course, l'Overtake Mode 2026 ne change rien sans le rythme réaliste (densité de l'air et droits de la 2.1.0).
tests.LOCK_OVERTAKE_RACE_ONLY_220R=function()
 for _,realistic in ipairs({false,true}) do
  local e,f=F.scene('Q',3); C.applyRules('F1_2026',e.profiles); e.profiles.Q.realisticPace=realistic; E.changed(e)
  for i=1,3 do f.cars[i].drsPresent=true end; F.tick(e,f,2,true)
  assert((e.states[2].overtakeArmed==true)==realistic,'qualifying, realistic pace '..tostring(realistic)..': '..tostring(e.states[2].overtakeArmed))
 end
end
-- AI flood changé hors de l'app (Content Manager, plantage entre la sauvegarde et l'écriture) : nouvelle valeur d'origine,
-- et l'app applique le sien ; avant, elle ne le gérait plus jamais.
tests.LOCK_FLOOD_FOREIGN_CHANGE_220R=function()
 local Flood=require('src/flood'); local function ini(v) return '['..Flood.section..']\r\nENABLED='..v..'\r\n' end
 local g={floodBackup='',floodWritten=''}; local on,off=Flood.values(true,1),Flood.values(false,1)
 local text,backup,written,foreign=Flood.prepare(ini(1),g,off); assert(text and not foreign); g.floodBackup,g.floodWritten=backup,written
 text,backup,written,foreign=Flood.prepare(ini(1),g,off); assert(foreign and Flood.get(text,Flood.section,'ENABLED')=='0','applied again, not dropped'); g.floodBackup,g.floodWritten=backup,written
 local back=Flood.prepare(text,g,nil); assert(Flood.get(back,Flood.section,'ENABLED')=='1','original value given back')
 back=Flood.prepare((text:gsub('ENABLED=0','ENABLED=1')),g,nil); assert(Flood.get(back,Flood.section,'ENABLED')=='1','changed outside: left as it is')
 assert(J.english('AI flood de CSP: reglage change hors de l app, garde comme valeur d origine')=='CSP AI flood: setting changed outside the app, kept as the original value')
end
-- Interface : le règlement d'une 2.1.0 reconnu par ses valeurs se choisit d'un clic ; le clic droit de l'arrêt F1 rend la
-- règle de la saison ; « Tout rendre à AC » ne dit réussi que si tout l'est.
tests.LOCK_RULE_BUTTONS_220R=function()
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review220r%.lua$','')
 local parts={}; for line in io.lines(here..'src/ui.lua') do parts[#parts+1]=line end; local ui=table.concat(parts,'\n') -- io.lines : test_pdr remplace io.open
 local _,n=ui:gsub('D%.ruleUnsaved%(e,name%)%) then C%.applyRules',''); assert(n==4,'four rule selectors: '..n)
 for _,s in ipairs({"C.weekendSwitch(e.profiles,'mandatoryStops',D.seasonStop(v,e))","g.floodBackup=='' and e.nativeRestored~=false","waiting and L.restoreQueued or done and L.allResetDone or L.allResetFailed"}) do assert(ui:find(s,1,true),s) end
 local fr,en=require('src/lang'),require('src/lang_en'); for _,k in ipairs({'mandatorySeasonNote','mandatoryGtNote','allResetFailed'}) do assert(type(fr[k])=='string' and type(en[k])=='string',k) end
end
-- Dépassement figé en journée circuit (MaxFrames, 20 déc., « Janne Ania -> Volodymyr Gorban », 138 à 167 s) : la cible cède,
-- l'attaquant est décalé, voie libre, mais il garde 6 à 9 m et la vitesse de la cible. Prudence baissée pendant le passage
-- franc hors course ; et avec une voiture retenue derrière, la tentative sans progrès est rendue.
-- event (à 7 s) : 'near' = attaquant ramené à 1,4 m d'écart latéral ; 'brake' = son pilote freine ; 'point' = point de freinage proche.
local function besideYielder(profile,follower,wet,event)
 local e,f=F.scene(profile,4); if profile=='J' then C.preset('Nordschleife','J',e.profiles.J) else C.preset('Course','C',e.profiles.C) end
 local p=e.profiles[profile]; p.personalLineJitter=0; p.lapseEnabled=false; p.mistakesEnabled=false; p.incidentStop=false; p.weatherAdaptation=false
 E.changed(e); e.startedAt=-1000; f.length=20000; f.track='test'
 f.wet=wet or 0; for i=1,4 do f.cars[i].leftWidth=5; f.cars[i].rightWidth=5 end
 local z={follower and 4990 or 500,15000,5010,5030}; local x={type(follower)=='number' and follower or 0,0,0,0} -- follower : écart latéral (m) de la voiture retenue
 local function place(v) for i=1,4 do z[i]=z[i]+v[i]/3.6/60; F.place(f,i,z[i],v[i],x[i]) end end
 local function learned() for i=1,4 do local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=(i==4 and 100 or 116)/3.6 end; s.freePace=(i==4 and 100 or 116)/3.6; s.longRatio=1; s.longRatioTime=K.longRatioMin end end
 place({100,110,112,100}); F.tick(e,f,1/60); learned()
 local low,ended,frank=math.huge,nil,0
 for k=1,60*(event and 8 or 16) do
  if event=='point' and k==420 then e.fl.count=1; e.fl.points[1]=((z[3]+50)/f.length)%1; e.fl.quiet[1]=nil end
  -- Même vitesse que la cible dès 8,5 m, à quelques km/h près : ce que montre le journal.
  local gap=z[4]-z[3]-4.5; local v=gap>8.5 and 112 or 100+7*math.sin(k/60*2.2)
  place({v,110,v,100}); if k%30==1 then learned() end
  for i=3,4 do local want=(e.states[i].offset or 0)*5; x[i]=x[i]+math.max(-1.6/60,math.min(1.6/60,want-x[i])) end
  if event=='near' and k>=420 then x[3]=x[4]-1.4; F.place(f,3,z[3],f.cars[3].kmh,x[3]) end
  f.cars[3].brake=event=='brake' and k>=420 and 0.6 or 0
  F.tick(e,f,1/60); local s=e.states[3]
  if event and k==(event=='brake' and 422 or 470) then return e.commands[3].caution,s.frankNowAt==e.time end
  if s.frankNowAt==e.time then frank=frank+1; low=math.min(low,e.commands[3].caution or 9) end
  if frank>0 and s.state=='OVT_OUT' then ended=s.reason; return low,ended,k/60,frank end
 end
 return low,ended,16,frank
end
tests.LOCK_STALLED_PASS_TRACKDAY_220R=function()
 local low,ended,after,frank=besideYielder('J',false)
 assert(frank>60,'scene: the target yields, free side, '..frank..' frames'); assert(low<=0.6,'track day: attacker closes in, caution '..low)
 assert(ended==nil,'nobody behind: the attempt goes on while the target yields, '..tostring(ended))
 low=besideYielder('J',false,1); assert(low>=0.75 and low<=0.9,'wet track: smaller cut, '..low)
 low,ended,after=besideYielder('J',true)
 assert(ended=='abort_noprogress' and after<=14,'a car held behind: given up after 8 s without progress, '..tostring(ended)..' at '..after..' s')
 low,ended,after=besideYielder('J',1)
 assert(ended=='abort_noprogress' and after<=14,'held car more than 4 m to the side (still on the line): given up too, '..tostring(ended)..' at '..after..' s')
end
-- Relecture du 22 déc. : prudence baissée jamais derrière le pare-chocs (écart latéral trop faible), au freinage du pilote,
-- ni juste avant un point de freinage connu.
tests.LOCK_STALLED_PASS_STAYS_SAFE_220R=function()
 local c,frank=besideYielder('J',false,0,'open'); assert(frank and c<=0.6,'reference: closes in, '..tostring(c))
 for _,event in ipairs({'near','brake','point'}) do
  c,frank=besideYielder('J',false,0,event); assert(frank and c>=0.95,event..': normal caution kept, '..tostring(c)..' '..tostring(frank))
 end
end

return tests
