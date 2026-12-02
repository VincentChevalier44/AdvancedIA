-- 2.0.5 f / g (verrous de la Beta 2.0.5 portés par la 2.0.6) : verrous de la version 2.0.5 absents jusque-là de cet arbre,
-- mêmes noms et mêmes textes que tests/review205f.lua de la 2.0.5 ; les autres verrous de ce module de la 2.0.5
-- (LOCK_SIGN_MEASURE_RESTORED_205, LOCK_SIGN_PROVISIONAL_LINE_205, LOCK_RESTORE_FRAME_ORIGINALS_205) sont déjà dans
-- tests/review205e.lua, review205d.lua et review205h.lua. Noms terminés par _205. Chargé par tests/extended.lua.
-- LOCK_RUNS_RESET_RESTART_205 protège la même correction que LOCK_RUNS_RESTART_205 (tests/review205g.lua), sous son
-- nom de la 2.0.5 ; LOCK_CORNER_EXIT_PASS_SIDE_205 et LOCK_SIGN_OFFTRACK_205 (relecture, tour 5, relecteurs O et N)
-- échouent sur l'arbre d'avant et passent après.
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local K=C.K
local tests={}

-- Essais et qualifications (src/runs.lua) : session relancée par le joueur (même indice ; l'hôte remet engine.session à
-- -1, AdvancedIA.lua session()). Une IA arrivée à son stand en fin de session sans assez de temps pour un passage y est
-- gardée (stay) ; avant : cet état survivait à la relance et l'IA restait à son stand toute la nouvelle session (relecture
-- du 18 novembre, deuxième tour, relecteur H).
do
 local function tyres(a)
  a.id='lotus_exos'; a.tyresKnown=true; a.compoundIndex=1
  a.tyreNames={[0]='H',[1]='M',[2]='S',[3]='SS'}; a.tyreLongNames={[0]='Slick Hard',[1]='Slick Medium',[2]='Slick Soft',[3]='Slick SuperSoft'}
  a.dryCompounds={[0]=true,[1]=true,[2]=true,[3]=true}
  a.fuel=40; a.maxFuel=60; a.fuelPerLap=2.5; a.lastLap=90; a.bestLap=88
 end
 tests.LOCK_RUNS_RESET_RESTART_205=function()
  local e,f=F.scene('Q',3)
  e.profiles.Q.qualiRuns=true; E.changed(e)
  local a=f.cars[2]; tyres(a)
  F.tick(e,f,0.2)
  f.left=60 -- une minute avant le drapeau : aucun passage ne tient (tour de 90 s)
  a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0
  F.tick(e,f,0.5)
  assert(e.runs.cars[2].stay==true,'scene: stay expected at the end of the session')
  assert(e.commands[2].pitHold==true,'scene: held in its box at the end of the session')
  -- Session relancée par le joueur (même indice) : comme AdvancedIA.lua session().
  E.reset(e,e.time,true); e.session=-1
  f.left=1000; f.time=0; a.lap=0; a.lastLap=0; a.bestLap=0
  F.tick(e,f,5)
  local c=e.runs.cars[2]
  assert(c.stay~=true and e.commands[2].pitHold~=true,'stay kept across the restart: stay='..tostring(c.stay)..' lanePlanned='..tostring(c.lanePlanned)..' phase='..tostring(c.phase)..' pitHold='..tostring(e.commands[2].pitHold))
  F.tick(e,f,200)
  assert(e.runs.cars[2].stay~=true,'AI held in its box for the whole new session')
 end
end

-- 2.0.5 g (relecture, tour 5, O) : déboîtement en sortie de virage (K.exitPassEnabled) et sur une erreur devant : côté
-- opposé à la cible, aussi quand la cible n'est décalée que de 0,3 à 1 m et qu'elle n'occupe pas encore ce côté (hors de
-- portée de l'occupation) ; repère de la perception : cible à lat<0 (côté interne +1) -> déboîtement vers -1. Avant : le
-- côté de la cible (LOCK_CORNER_EXIT_PASS_164 ne passait que par les replis pullOutTargetLat et occupation).
do
 local function scene(x,gap,sa,sign)
  local e,f=F.scene('C',4); local p=e.profiles.C
  if sign then e.g.offsetSign=sign; if e.runtimeG then e.runtimeG.offsetSign=sign end end
  p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.passAid=false; p.startDelay=0; p.startRelax=0
  E.changed(e); if sign then e.g.offsetSign=sign; if e.runtimeG then e.runtimeG.offsetSign=sign end end
  F.tick(e,f,0.2)
  F.place(f,1,-5000,100); F.place(f,4,5000,100)
  local s=e.states[2]
  s.state='OVT_ARM'; s.reason='pass'; s.since=e.time; s.target=3; s.targetSide=1; s.passStartAt=e.time; s.passMinGap=gap; s.passName='Cible'
  s.abortSlow=0; s.passStall=0; s.passAlongside=false; s.passProgRef=gap; s.passProgTime=0; s.lastPassTarget=3; s.nextPerception=0
  local t=0; local pulled=false
  while t<1.5 do
   local yaw=t<0.5 and 1.5 or 0
   f.cars[2].yawRate=yaw; f.cars[3].yawRate=yaw
   F.place(f,2,0,150+sa,0); F.place(f,3,gap+4.4,150,x); s.nextPerception=0
   e.fl.points={(f.cars[2].spline+2000/f.length)%1}; e.fl.count=1
   F.tick(e,f,1/60); t=t+1/60
   if s.state=='OVT_IN' then pulled=true; break end
  end
  return s,e,pulled
 end
 tests.LOCK_CORNER_EXIT_PASS_SIDE_205=function()
  local bad={}
  for _,sign in ipairs({1,-1}) do
   for _,c in ipairs({{0.6,14,16},{-0.6,14,16},{0.8,14,16},{-0.8,14,16},{0.6,10,31},{-0.6,10,31}}) do
    local x,gap,sa=c[1],c[2],c[3]
    local s,e,pulled=scene(x,gap,sa,sign)
    local want=x>0 and -1 or 1 -- x>0 : cible du côté perception lat<0 (interne +1) ; opposé : -1
    if not (pulled and (e.stats.exitPass or 0)>=1 and s.targetSide==want) then
     bad[#bad+1]=string.format('sign %+d, target x=%+.1f m, gap %d m, +%d km/h: pulled=%s side=%d (want %d)',sign,x,gap,sa,tostring(pulled),s.targetSide,want)
    end
   end
  end
  assert(#bad==0,'exit pass towards the target: '..table.concat(bad,' | '))
 end
end

-- 2.0.5 g (relecture, tour 5, relecteur N) : mesure du sens latéral (src/calibration.lua) interrompue par une courte
-- sortie de piste de la voiture mesurée : jamais conclue, même revenue avant la fin des trois secondes, et jamais
-- comptée comme mesure contraire ; avant : conclue à 3 s avec l'écart de l'excursion.
do
 local Calibration=require('src/calibration')
 local Caps=require('src/caps')
 local function globals(offset,side,provisional)
  local g=C.validateGlobals({schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=offset,sideSign=side}); g.signProvisional=provisional==true; return g
 end
 local function bench()
  local _,f=F.scene('J',3)
  local cap=Caps.new({present=function() return true end,write=function() return true end})
  return f,cap,Calibration.new()
 end
 local function own(a) return a.x end
 local function start(c,f,cap,g,t0)
  F.place(f,1,-1000,100); F.place(f,2,0,180); F.place(f,3,120,180)
  for i=1,3 do local a=f.cars[i]; a.sideDot=-1; a.lx=0; a.lz=1; a.cornerYaw=1; a.pit=false; a.offtrack=false end
  Calibration.step(c,f,cap,g,t0,own); assert(c.index==2,'measurement started ('..tostring(c.phase)..')')
 end
 -- 2.0.5 g (relecture, tour 5, N) : voiture mesurée sortie de la piste pendant la mesure (à 1 s, écart de 3 m à droite),
 -- revenue en piste 0,5 s plus tard encore à 0,8 m à droite : mesure jamais conclue, même quand la voiture revient
 -- avant la fin des trois secondes ; avant : conclue à 3 s avec l'écart de la sortie de piste (sens 1 / -1 retenu, ou
 -- compté comme mesure contraire quand -1 / -1 est provisoire).
 tests.LOCK_SIGN_OFFTRACK_205=function()
  local f,cap,c=bench(); local g=globals(0,0,false)
  start(c,f,cap,g,0)
  for t=0.1,0.9,0.1 do Calibration.step(c,f,cap,g,t,own) end
  f.cars[2].offtrack=true; f.cars[2].x=3
  Calibration.step(c,f,cap,g,1.0,own); Calibration.step(c,f,cap,g,1.2,own)
  assert(c.index==2,'scene: measurement still running while off the track')
  f.cars[2].offtrack=false; f.cars[2].x=0.8
  for t=1.5,2.9,0.1 do Calibration.step(c,f,cap,g,t,own) end
  Calibration.step(c,f,cap,g,3.05,own)
  assert(g.offsetSign==0 and g.sideSign==0 and c.phase~='ready','measurement with a trip off the track concluded: '..g.offsetSign..' / '..g.sideSign..' phase '..c.phase)
  -- -1 / -1 provisoire : la sortie de piste n'est pas comptée comme une mesure contraire.
  f,cap,c=bench(); g=globals(-1,-1,true)
  start(c,f,cap,g,0)
  f.cars[2].offtrack=true; f.cars[2].x=3; Calibration.step(c,f,cap,g,1.0,own)
  f.cars[2].offtrack=false; f.cars[2].x=0.8; Calibration.step(c,f,cap,g,1.5,own)
  Calibration.step(c,f,cap,g,3.05,own)
  assert(c.refused==nil and (c.contra or 0)==0,'trip off the track counted as a contrary measurement: '..tostring(c.refused)..' '..tostring(c.contra))
 end
end

-- 2.0.5 h (relecture, tour 6, Q) : journal au lancement avec un CSP sans io.move (aucun décalage possible) : vidé comme
-- avant, jamais poursuivi (poursuivi, il atteindrait la taille limite pour de bon et couperait le journal de tous les
-- lancements suivants).
tests.LOCK_JOURNAL_NO_MOVE_205=function()
 local A=require('src/applier')
 local host=require('tests/host').create(true)
 local base=ac.getFolder(ac.FolderID.Logs)..'/AdvancedIA'
 host.files[base..'.log']='OLD'
 local move=io.move; io.move=nil
 local d=A.new(); d.note=function() end
 local ok,err=pcall(function() assert(A.journalOpen(d)); assert(A.journalWrite(d,'now\n')) end)
 io.move=move; assert(ok,err)
 assert(host.files[base..'.log']=='now\n' and d.journalBytes==4,'without io.move the previous log is continued: '..tostring(host.files[base..'.log'])..' bytes '..tostring(d.journalBytes))
end

return tests
