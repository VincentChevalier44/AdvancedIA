-- 2.0.8, relecture adversariale du 5 décembre au soir (tour 2, relecteur G ; mandat du pilote : corriger, ne rien
-- casser). Chargé par tests/extended.lua. Noms LOCK_*_208 dans tests/LOCKS.md.
-- - Aspiration faite par l'app : jamais sur une voiture que l'app retient elle-même (cession, évitement, calme après un
--   contact, coupure d'accélérateur d'une pénalité), ni derrière une voiture arrivée (LOCK_TOW_PUSH_RESTRAINT_208) ;
--   la retenue n'est pas le plafond d'accélérateur de la remise des gaz : force écrite dès la demande à la sortie d'un
--   virage (LOCK_TOW_PUSH_NOT_DELAYED_208).
-- - Relecteur H (tour 3) : cession du chevauchement jamais annulée par la poussée (LOCK_TOW_PUSH_OVERLAP_YIELD_208).
-- - Géométrie de la poussée gardée (collée derrière, restée dans l'axe) : comme test2d, décision du pilote en attente ;
--   verrous proposés rangés hors de l'app (relecture du 5 décembre, rv208/t5aside).
-- - Relecteur J (tour 4) : dépassement fini pendant un à-coup compté (REAL_PASS_STUTTER_PASS_208), seuil du saut relu en
--   m/s (REAL_PASS_STUTTER_THRESHOLD_208).
-- - Prudence du défenseur (relecteurs G et E) : un épisode compté par freinage (LOCK_DUEL_DEFEND_EPISODE_208), jamais
--   pour une voiture arrêtée sur le bas-côté (LOCK_DUEL_DEFEND_MOVING_208), pas tenue sous K.duelDefSpeed km/h sans
--   freinage (LOCK_DUEL_DEFEND_NO_BRAKE_208), jamais au tour de formation (LOCK_DUEL_DEFEND_FORMATION_208).
-- - Vrais dépassements de l'app (relecteur E) : images sautées (REAL_PASS_SKIPPED_FRAME_208), tentative coupée par une
--   téléportation (REAL_PASS_TELEPORT_RESET_208), changement de session (REAL_PASS_SESSION_CHANGE_208) ; base des
--   tours oubliée à la course relancée vue par l'horloge (LAP_BASE_CLOCK_RESTART_208).
-- - Relecteur I (tour 3) : image longue à grande vitesse, pas un déplacement d'un coup (REAL_PASS_STUTTER_208) ; épisode
--   de défense compté depuis la dernière image à côté, prudence rendue au retour à côté (LOCK_DUEL_DEFEND_EPISODE_208).
local F=require('tests/fixture')
local E=require('src/engine')
local Snapshot=require('src/snapshot')
local TowPush=require('src/towpush')
local K=require('src/config').K
local tests={}

-- Scène de l'aspiration (comme tests/review208b.lua tow()) avec écart variable : IA 3 à gap(k) m derrière l'IA 2
-- (pare-choc à pare-choc), même vitesse, point de freinage 400 m devant l'IA 3. Rend la poussée de chaque image.
local function tow(o)
 local e,f=F.scene('C',o.n or 3); local p=e.profiles.C
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.defenseEnabled=false; p.startDelay=0; p.startRelax=0
 p.towBreakEnabled=false; p.slipstreamEnabled=false
 if o.setup then o.setup(e,f,p) end
 E.changed(e)
 local saved=Snapshot.turnAhead; Snapshot.turnAhead=function() return 0 end
 local cmd=e.commands[3]; local seen={}; local thr={}; local st={}
 local ok,err=pcall(function()
  local z=3*f.length+1000; local kmh=o.kmh or 250
  local function put(k)
   local gap=o.gap and o.gap(k) or 10
   F.place(f,1,z-5000,100); F.place(f,2,z,kmh); F.place(f,3,z-gap-4.4,kmh,0)
   f.cars[2].brake=0; f.cars[3].brake=0; f.cars[3].yawRate=0
  end
  put(0); F.tick(e,f,1/60)
  for k=1,o.steps do
   put(k); local s=e.states[3]; if not o.keepState then s.state='DRIVE' end; s.nextPerception=0
   local fl=e.fl; fl.known=nil; fl.blind=nil; fl.count=1; fl.points[1]=(f.cars[3].spline+400/f.length)%1
   if o.each then o.each(e,f,k) end
   F.tick(e,f,1/60); seen[k]=cmd.towPush or 0; thr[k]=cmd.throttleLimit or 1; st[k]=e.states[3].state
   if o.after then o.after(e,f,k) end
  end
 end)
 Snapshot.turnAhead=saved
 assert(ok,err)
 return seen,e,f,thr,st
end
-- Force écrite pour l'IA 3 par TowPush.write (après tous les modules), structure inscriptible à la place de celle de CSP.
local function written(e,f)
 local d={instance=0,beat=0,count=0,steps=0,impulse=0,fx={},fz={}}; for i=0,63 do d.fx[i]=0; d.fz[i]=0 end
 local t=TowPush.new(); t.data=d; t.state='running'
 TowPush.write(t,f,e.commands,{},1/60,true,nil)
 return math.sqrt(d.fx[f.cars[3].index]^2+d.fz[f.cars[3].index]^2)
end

-- Relecteur H (tour 3) : même scène, n voitures, état jamais forcé ; o.put(e,f,k,z) place les autres voitures, o.each
-- avant chaque image ; perception rafraîchie pour toutes les IA.
local function towN(o)
 local e,f=F.scene('C',o.n or 3); local p=e.profiles.C
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.defenseEnabled=false; p.startDelay=0; p.startRelax=0
 p.towBreakEnabled=false; p.slipstreamEnabled=false
 E.changed(e)
 local saved=Snapshot.turnAhead; Snapshot.turnAhead=function() return 0 end
 local cmd=e.commands[3]; local seen={}; local st={}
 local ok,err=pcall(function()
  local z=3*f.length+1000; local kmh=250
  local function put(k)
   F.place(f,1,z-5000,100); F.place(f,2,z,kmh); F.place(f,3,z-10-4.4,kmh,0)
   f.cars[2].brake=0; f.cars[3].brake=0; f.cars[3].yawRate=0
   if o.put then o.put(e,f,k,z) end
  end
  put(0); F.tick(e,f,1/60)
  for k=1,o.steps do
   put(k); for i=2,f.count do e.states[i].nextPerception=0 end
   local fl=e.fl; fl.known=nil; fl.blind=nil; fl.count=1; fl.points[1]=(f.cars[3].spline+400/f.length)%1
   if o.each then o.each(e,f,k) end
   F.tick(e,f,1/60); seen[k]=cmd.towPush or 0; st[k]=e.states[3].state
  end
 end)
 Snapshot.turnAhead=saved
 assert(ok,err)
 return seen,st,e,f
end
local function inStateCount(seen,st,from,to,state)
 local n,inState=0,0
 for k=from,to do if st[k]==state then inState=inState+1; if seen[k]>0 then n=n+1 end end end
 return n,inState
end

-- Relecteur G (constat 1) : poussée décidée sur la seule géométrie : voiture en cession, voiture qui purge une coupure
-- d'accélérateur (pénalité, écrite après le directeur), voiture arrivée devant.
tests.LOCK_TOW_PUSH_RESTRAINT_208=function()
 -- Coupure d'accélérateur d'une pénalité : force jamais écrite (contrôle au moment de l'écriture).
 local _,e,f,thr=tow({steps=120,setup=function(e,f,p) p.sanCutPenalty=true; p.section_sanctions=true end,
  each=function(e,f,k) if k==1 then local c=e.sanctions.cars[3]; c.cutLeft=30; c.rejoinAt=-math.huge end end})
 assert(e.time-(e.states[3].towPushAt or -math.huge)<0.05 and thr[120]<1,'scene: push asked by the director and throttle cut served')
 local force=written(e,f)
 assert(force==0,string.format('force written on a car serving a throttle cut: %.0f N',force))
 local _,e2,f2=tow({steps=30})
 assert(written(e2,f2)>0,'witness: force written without the cut')
 -- Retenues posées après le directeur (zone dangereuse, place à rendre, cession, garde de la sortie des stands, frein
 -- de l'app, arrêt imposé, voiture garée) : lues au moment de l'écriture.
 local cmd=e2.commands[3]
 assert((cmd.towPush or 0)>0,'scene: push asked')
 for _,case in ipairs({{'speedLimit',200},{'yellowLimit',200},{'brake',0.1},{'stopHold',true},{'scPark',true}}) do
  local key,value=case[1],case[2]; local was=cmd[key]
  cmd[key]=value; local force=written(e2,f2); cmd[key]=was
  assert(force==0,string.format('force written with %s=%s: %.0f N',key,tostring(value),force))
 end
 assert(written(e2,f2)>0,'witness: force written again once the restraint is gone')
 -- Cession (état laissé par la logique de cession) : aucune poussée.
 local seen,_,_,_,st=tow({steps=40,keepState=true,each=function(e,f,k) local s=e.states[3]; if k>=10 then s.state='YIELD_HOLD'; s.yieldBlue=true; s.target=1 else s.state='DRIVE' end end})
 assert(seen[9]>0,'witness: pushed before the yield')
 local both=0; for k=11,40 do if (st[k]=='YIELD_HOLD' or st[k]=='YIELD_IN') and seen[k]>0 then both=both+1 end end
 assert(both==0,'pushed on '..both..' frames while in a yield state')
 -- Calme après un contact (s.calmUntil tenu comme au contact), évitement d'une voiture arrêtée 110 m devant, 2 m de côté
 -- (relecteur H : un état forcé à chaque image était quitté avant la poussée, le contrôle ne pouvait pas échouer).
 local n,inState
 seen,st=towN({steps=120,each=function(e,f,k) if k==31 then local s=e.states[3]; s.calmUntil=e.time+K.calmTime; s.lastContact=e.time; s.state='CALM' end end})
 assert(seen[30]>0,'witness: push before the contact')
 n,inState=inStateCount(seen,st,31,120,'CALM')
 assert(inState>=60 and n==0,'CALM: pushed on '..n..' frames ('..inState..' frames in CALM)')
 seen,st=towN({n=4,steps=120,put=function(e,f,k,z)
  if k>30 then F.place(f,4,z+110,0,2.0); f.cars[4].stopped=100 else F.place(f,4,z-8000,100,0); f.cars[4].stopped=0 end
 end})
 assert(seen[30]>0,'witness: push before the obstacle')
 n,inState=inStateCount(seen,st,31,120,'AVOID')
 assert(inState>=60 and n==0,'AVOID: pushed on '..n..' frames ('..inState..' frames in AVOID)')
 -- Poussée gardée (au déboîtement seulement, relecture H) : IA déboîtée de 2,5 m au moment où la retenue commence.
 local function pulled(k,z,f) if k>30 then F.place(f,3,z-10-4.4,250,2.5) end end
 seen,st=towN({steps=120,put=function(e,f,k,z) pulled(k,z,f) end,each=function(e,f,k) if k==31 then local s=e.states[3]; s.calmUntil=e.time+K.calmTime; s.lastContact=e.time; s.state='CALM' end end})
 n,inState=inStateCount(seen,st,31,120,'CALM')
 assert(seen[30]>0 and inState>=60 and n==0,'pulled out, CALM: held on '..n..' frames ('..inState..' frames in CALM)')
 seen,st=towN({n=4,steps=120,put=function(e,f,k,z)
  pulled(k,z,f)
  if k>30 then F.place(f,4,z+110,0,2.0); f.cars[4].stopped=100 else F.place(f,4,z-8000,100,0); f.cars[4].stopped=0 end
 end})
 n,inState=inStateCount(seen,st,31,120,'AVOID')
 assert(seen[30]>0 and inState>=30 and n==0,'pulled out, AVOID: held on '..n..' frames ('..inState..' frames in AVOID)')
 seen,st=towN({steps=60,put=function(e,f,k,z) pulled(k,z,f) end,each=function(e,f,k) local s=e.states[3]; if k>30 then s.state='YIELD_HOLD'; s.yieldBlue=true; s.target=1 end end})
 local yielding=0; n=0
 for k=31,60 do if st[k]=='YIELD_HOLD' or st[k]=='YIELD_IN' then yielding=yielding+1; if seen[k]>0 then n=n+1 end end end
 assert(seen[30]>0 and yielding>=20 and n==0,'pulled out, yielding: held on '..n..' frames ('..yielding..' frames yielding)')
 seen=towN({steps=60,put=function(e,f,k,z) pulled(k,z,f) end,each=function(e,f,k) f.cars[2].finished=k>30 end})
 local held=0; for k=31,60 do if seen[k]>0 then held=held+1 end end
 assert(seen[30]>0 and held==0,'pulled out, car ahead finished: held on '..held..' frames')
 -- Témoin du déboîtement (relecteur H) : 1,5 m derrière mais 2,5 m de côté : la poussée gardée continue.
 seen=towN({steps=90,put=function(e,f,k,z) if k>30 then F.place(f,3,z-4.4-1.5,250,2.5) end end})
 held=0; for k=31,90 do if seen[k]>0 then held=held+1 end end
 assert(seen[30]>0 and held>=50,string.format('pull-out at 1.5 m, 2.5 m aside: hold kept only %d frames',held))
 -- Témoin : déboîtée sans retenue, la poussée est gardée.
 seen=towN({steps=60,put=function(e,f,k,z) pulled(k,z,f) end})
 held=0; for k=31,60 do if seen[k]>0 then held=held+1 end end
 assert(held>=25,'witness: pulled out without a restraint: held only '..held..' frames')
 -- Poussée gardée : voiture suivie entrée aux stands, puis invalide : plus gardée.
 for _,key in ipairs({'pit','valid'}) do
  seen=towN({steps=60,put=function(e,f,k,z) pulled(k,z,f) end,each=function(e,f,k) if k>30 then if key=='pit' then f.cars[2].pit=true else f.cars[2].valid=false end end end})
  assert(seen[30]>0,'witness')
  held=0; for k=31,60 do if seen[k]>0 then held=held+1 end end
  assert(held==0,key..': hold kept on '..held..' frames')
 end
 -- Voiture arrivée devant (drapeau à damier, tour de décélération) : plus une aspiration.
 seen=tow({steps=40,each=function(e,f,k) f.cars[2].finished=true end})
 assert(seen[40]==0,string.format('pushed behind a finished car (%.2f m/s2)',seen[40]))
 -- Arrivée de la voiture suivie pendant la poussée : la poussée gardée ne continue pas derrière elle.
 seen=tow({steps=60,each=function(e,f,k) f.cars[2].finished=k>30 end})
 assert(seen[30]>0 and seen[32]==0,string.format('car ahead finished during the push: held (%.2f m/s2)',seen[32]))
end

-- Relecteur G : la retenue lue à l'écriture n'est pas le plafond d'accélérateur : la remise des gaz en sortie de virage
-- (préréglage Course, pilotage plus fin) le tient sous 1 jusqu'à 1,4 s après chaque virage ; la force est écrite dès
-- que le directeur demande la poussée.
tests.LOCK_TOW_PUSH_NOT_DELAYED_208=function()
 local C=require('src/config')
 for _,style in ipairs({0,0.5,1}) do
  local req,wr,minThr=nil,nil,1
  local _,e=tow({steps=240,kmh=230,setup=function(e,f,p) C.preset('Course','C',p); p.section_human=true; p.fineInputs=true; p.startDelay=0; p.startRelax=0; p.personalLineJitter=0 end,
   each=function(e,f,k)
    e.states[3].persona.style=style
    local yaw=k<=60 and 0.35 or 0
    -- 2.0.8-test2g (décision du pilote du 6 décembre, questionnaire 5) : rampe seulement après un vrai lever de pied dans
    -- le virage : la voiture qui suit lève le pied (0,4) dans le virage, à fond ensuite (avant : à fond dans le virage).
    f.cars[3].yawRate=yaw; f.cars[2].yawRate=yaw; f.cars[3].gas=k<=60 and 0.4 or 1; f.cars[2].gas=1
   end,
   after=function(e,f,k)
    if k>60 then
     if (e.commands[3].towPush or 0)>0 and not req then req=k end
     if written(e,f)>0 and not wr then wr=k end
     minThr=math.min(minThr,e.commands[3].throttleLimit or 1)
    end
   end})
  assert(e.run.fineInputs and (e.stats.exitRamp or 0)>0 and minThr<1,'scene: exit ramp served after the corner')
  assert(req and wr and wr-req<=1,string.format('style %.1f: push asked from frame %s, force written from frame %s',style,tostring(req),tostring(wr)))
 end
end

-- Relecteur G (constat 3) : un freinage, voiture à côté dont l'écart oscille autour de K.duelDefBehind m (7,4 / 8,6 m
-- toutes les 0,5 s) : un seul épisode compté et une seule ligne (avant : 3) ; la prudence revient à chaque retour à côté.
-- Relecteur I (tour 3) : long freinage (300 km/h, 0,8 km/h par image, une GT à un gros freinage), écart qui oscille toutes
-- les 0,6 s : la réouverture 3,6 s après le début de l'épisode, encore au-dessus de K.duelDefSpeed km/h, n'est pas un
-- second épisode (écart compté depuis la dernière image à côté ; avant : deux lignes et deux comptes).
local function episode(kmh0,decel,frames,period)
 local e,f=F.scene('C',3)
 e.g.offsetSign=1; e.g.sideSign=1; E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=1 end
 local z=3*f.length+1000
 F.place(f,1,z-5000,100); f.started=true; F.tick(e,f,30)
 for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
 local kmh=kmh0; local n0=e.stats.duelDefend or 0
 local q=e.log; local serial=q.serial; local open,speed={},{}
 for k=1,frames do
  kmh=math.max(80,kmh-decel)
  -- 2.0.8-test2h14 (K.duelDefBehind 8 -> 3 m, décision du pilote du 7 décembre) : 2,4 / 3,6 m (avant : 7,4 / 8,6 m).
  local back=(math.floor(k/period)%2==0) and 2.4 or 3.6
  F.place(f,1,z-5000,100); F.place(f,3,z,kmh,0); F.place(f,2,z-back,kmh,4.0+0.1*math.floor(k/period))
  f.cars[3].brake=0.95; f.cars[2].brake=0.95; f.cars[2].yawRate=0; f.cars[3].yawRate=0
  e.fl.known=nil; e.fl.blind=nil; e.fl.count=0
  F.tick(e,f,1/60)
  open[k]=e.time<(e.states[3].duelDefUntil or 0); speed[k]=kmh
 end
 local lines=0
 for k=1,q.limit do local r=q[k]; if r and r.serial and r.serial>serial and type(r.message)=='string' and r.message:find('defense au freinage:',1,true) then lines=lines+1 end end
 return open,(e.stats.duelDefend or 0)-n0,lines,speed
end
tests.LOCK_DUEL_DEFEND_EPISODE_208=function()
 local open,n,lines=episode(250,1,180,30)
 assert(open[10] and n>=1,'scene: defender caution opened')
 assert(not open[55],'scene: window closed while the car is 3.6 m behind')
 assert(n==1 and lines==1,string.format('one braking with the same car alongside: %d episodes counted, %d journal lines',n,lines))
 assert(open[75] and open[89] and open[135],'caution not applied again when the car came back alongside within K.duelDefLogGap s')
 local open2,n2,lines2,speed=episode(300,0.8,230,36)
 assert(open2[220] and speed[216]>K.duelDefSpeed,'scene: re-opened above '..K.duelDefSpeed..' km/h 3.6 s into the braking')
 assert(n2==1 and lines2==1,string.format('long braking with the same car alongside: %d episodes counted, %d journal lines',n2,lines2))
end

-- Relecteur G (constat 4) : voiture arrêtée sur le bas-côté (0 km/h, 4,2 m de côté, 4 m derrière) dans un freinage :
-- jamais une défense. Témoin : la même voiture roulant à la même vitesse ouvre la fenêtre.
tests.LOCK_DUEL_DEFEND_MOVING_208=function()
 local function defendWith(kmhOther)
  local e,f=F.scene('C',3)
  e.g.offsetSign=1; e.g.sideSign=1; E.changed(e)
  for i=1,f.count do f.cars[i].sideDot=1 end
  local z=3*f.length+1000
  F.place(f,1,z-5000,100); F.place(f,2,z-6000,100); f.started=true; F.tick(e,f,30)
  for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
  for _=1,40 do
   F.place(f,1,z-5000,100); F.place(f,3,z,250,0); F.place(f,2,z-2,kmhOther,4.2)
   f.cars[3].brake=0.95; f.cars[2].brake=kmhOther>0 and 0.95 or 0; f.cars[2].yawRate=0; f.cars[3].yawRate=0
   e.fl.known=nil; e.fl.blind=nil; e.fl.count=0
   F.tick(e,f,1/60)
  end
  return e.time<(e.states[3].duelDefUntil or 0),(e.stats.duelDefend or 0)
 end
 local open=defendWith(250)
 assert(open,'witness: a moving car alongside opens the window')
 local stopped,n=defendWith(0)
 assert(not stopped and n==0,'defender caution opened for a stopped car on the verge ('..n..' episode)')
end

-- Relecteur E (tour 2) : vrais dépassements de l'app. Scène de LOCK_REAL_PASS_APP_208 : IA 2 suit l'IA 3 à 10 m.
local function passScene()
 local e,f=F.scene('C',3)
 e.p.overtakeEnabled=false; e.run.overtakeEnabled=false
 F.place(f,2,0,150,0); F.place(f,3,10,150,0); F.tick(e,f,0.5,true)
 local s=e.states[2]
 assert(s.frontWas==3,'scene: target 10 m ahead remembered')
 return e,f,s
end
local function attempt(e,s,ago) s.state='OVT_HOLD'; s.lastPassTarget=3; s.lastPassAt=e.time-(ago or 60); s.lastPassEndAt=-math.huge end
-- Voitures déplacées d'un coup (grille reformée) sur une image que le moteur ne traite pas (pause, garde dt) : le drapeau
-- a.teleport ne vit qu'une image. Rend les vrais dépassements comptés juste après (devant) ou 1 s plus tard (derrière).
local function skipped(how,behind)
 local e,f,s=passScene(); attempt(e,s,60)
 local r0,a0=e.stats.realPass or 0,e.stats.realPassApp or 0
 local z=f.cars[3].z+3000
 F.place(f,3,z,0,0); F.place(f,2,behind and z-8 or z+8,0,0)
 f.cars[2].teleport=true; f.cars[3].teleport=true
 F.sense(f)
 if how=='paused' then f.paused=true; E.step(e,f,1/60); f.paused=false
 elseif how=='dt' then E.step(e,f,0.5)
 else E.step(e,f,1/60) end
 f.cars[2].teleport=false; f.cars[3].teleport=false
 if not behind then F.tick(e,f,1/60); return (e.stats.realPass or 0)-r0,(e.stats.realPassApp or 0)-a0 end
 F.place(f,3,z,100,0); F.place(f,2,z-8,100,0); F.tick(e,f,1,true)
 a0=e.stats.realPassApp or 0
 F.place(f,2,f.cars[3].z+3,140,3); F.tick(e,f,1,true)
 assert((e.stats.realPass or 0)>0,'scene: real pass')
 return nil,(e.stats.realPassApp or 0)-a0
end
-- Relecteur K (tour 5) : image que le moteur ne traite pas pour une autre raison que la garde dt (PANIQUE, aucun onglet
-- coché, course finie, pause, replay) : Engine.skipPasses y est appelé sans dt, la voiture suivie est toujours oubliée,
-- même sans déplacement d'un coup (voitures lues à chaque image). Dépassement fait par AC pendant 3 s de PANIQUE (180
-- contre 150 km/h, de 10 m derrière à environ 15 m devant), PANIQUE levée (Engine.reset, comme src/ui.lua) : jamais
-- compté. Témoin : app en service, compté et crédité.
local function panicPass(panic)
 local e,f,s=passScene(); attempt(e,s,60)
 local r0,a0=e.stats.realPass or 0,e.stats.realPassApp or 0
 F.place(f,2,f.cars[2].z,180,0); e.panic=panic
 for _=1,180 do
  for i=1,f.count do local a=f.cars[i]; a.z=a.z+a.speed/60; a.spline=(a.z/f.length)%1 end
  F.sense(f); E.step(e,f,1/60)
 end
 local ahead=f.cars[2].z-f.cars[3].z
 assert(ahead>0 and ahead<K.realPassGap and (not panic or e.guard=='panic'),'scene: attacker ahead within '..K.realPassGap..' m ('..ahead..'), guard '..tostring(e.guard))
 if panic then e.panic=false; E.reset(e,e.time,true) end
 F.tick(e,f,1/60,true)
 return (e.stats.realPass or 0)-r0,(e.stats.realPassApp or 0)-a0
end
tests.REAL_PASS_SKIPPED_FRAME_208=function()
 local r,a=skipped('ready'); assert(r==0 and a==0,'witness: teleport on a processed frame: nothing ('..r..', '..a..')')
 for _,how in ipairs({'paused','dt'}) do
  r,a=skipped(how); assert(r==0 and a==0,how..': teleport on a skipped frame counted as a real pass ('..r..', app '..a..')')
  _,a=skipped(how,true); assert(a==0,how..': pass 1 s after a teleport seen only on a skipped frame credited to the app ('..a..')')
 end
 r,a=panicPass(false); assert(r==1 and a==1,'witness: pass with the app in service: '..r..' real, '..a..' credited to the app')
 r,a=panicPass(true); assert(r==0 and a==0,'pass made by AC during PANIC counted once PANIC is lifted ('..r..', app '..a..')')
end
-- Relecteur I (tour 3) : image longue (0,8 s, garde dt) à 250 km/h. Lue avec K.dtMax (AdvancedIA.lua), le saut de 56 m
-- passe le seuil de K.teleport m : a.teleport posé sans déplacement d'un coup. La tentative continue (le directeur ne
-- voit pas le drapeau) : sa cible n'est pas oubliée, le vrai dépassement qui suit est crédité à l'app (avant : cible
-- oubliée, tentative toujours en cours, crédit perdu et, hors course, appel de phares jamais retenu après son abandon).
-- Témoin : vrai déplacement d'un coup sur une image longue (3 000 m, voiture arrêtée) : cible oubliée.
tests.REAL_PASS_STUTTER_208=function()
 local H=require('tests/host')
 local function read(move,kmh)
  local host=H.create(true); local sf=Snapshot.new()
  local car=host.cars[1]; car.speedKmh=250; car.velocity={x=0,z=250/3.6}
  Snapshot.read(sf,1/60,0)
  car.position={x=0,y=0,z=car.position.z+move}; car.speedKmh=kmh; car.velocity={x=0,z=kmh/3.6}
  Snapshot.read(sf,K.dtMax,0.8) -- AdvancedIA.lua : image de plus de K.dtMax s lue avec K.dtMax
  local a=sf.cars[2]; assert(a.valid and a.kmh==kmh,'scene: snapshot')
  return a.teleport,a.moved2
 end
 local function run(move,kmh)
  local flag,moved2=read(move,kmh)
  assert(flag,'scene: teleport flag on the long frame')
  local e,f,s=passScene(); attempt(e,s,60)
  for i=2,3 do local a=f.cars[i]; a.z=a.z+move; a.spline=(a.z/f.length)%1; a.kmh=kmh; a.speed=kmh/3.6; a.teleport=flag; a.moved2=moved2 end
  F.sense(f); E.step(e,f,0.8)
  for i=2,3 do f.cars[i].teleport=false end
  return s,e,f
 end
 local s,e,f=run(250/3.6*0.8,250)
 assert(s.lastPassTarget==3 and require('src/director').passStates[s.state],'stutter at 250 km/h: attempt target dropped ('..s.lastPassTarget..', '..s.state..')')
 F.tick(e,f,0.5,true)
 local a0=e.stats.realPassApp or 0
 F.place(f,2,f.cars[3].z+3,280,3); F.tick(e,f,1,true)
 assert((e.stats.realPass or 0)>0,'scene: real pass')
 assert((e.stats.realPassApp or 0)-a0==1,'real pass after a stutter not credited to the app')
 s=run(3000,0)
 assert(s.lastPassTarget==0,'witness: moved at once (3000 m, stopped) on a long frame: target kept')
end
-- Tentative coupée par une téléportation sur une image traitée (course relancée, grille) : un dépassement de la même
-- cible au départ de la course relancée n'est pas crédité à l'app (avant : fin datée, crédit pendant 20 s).
tests.REAL_PASS_TELEPORT_RESET_208=function()
 local e,f,s=passScene(); attempt(e,s,60)
 local z=f.cars[3].z+3000
 F.place(f,3,z,0,0); F.place(f,2,z-8,0,0)
 f.cars[2].teleport=true; f.cars[3].teleport=true
 F.tick(e,f,1/60)
 f.cars[2].teleport=false; f.cars[3].teleport=false
 assert(not require('src/director').passStates[s.state],'scene: attempt cut by the teleport ('..s.state..')')
 F.place(f,3,z,100,0); F.place(f,2,z-8,100,0); F.tick(e,f,1,true)
 assert(s.frontWas==3,'scene: old target ahead again')
 local a0=e.stats.realPassApp or 0
 F.place(f,2,f.cars[3].z+3,140,3); F.tick(e,f,1,true)
 assert((e.stats.realPass or 0)>0,'scene: real pass')
 assert((e.stats.realPassApp or 0)-a0==0,'pass after a teleport (race restart) credited to the app')
end
-- Changement de session (vu sur une image traitée, puis après une image sautée) : jamais crédité à la tentative de la
-- session d'avant.
tests.REAL_PASS_SESSION_CHANGE_208=function()
 for _,skip in ipairs({false,true}) do
  local e,f,s=passScene(); attempt(e,s,60)
  f.session=1
  local z=f.cars[3].z+3000
  F.place(f,3,z,100,0); F.place(f,2,z-8,100,0)
  f.cars[2].teleport=true; f.cars[3].teleport=true
  if skip then F.sense(f); E.step(e,f,0.5) else F.tick(e,f,1/60) end
  f.cars[2].teleport=false; f.cars[3].teleport=false
  if skip then F.tick(e,f,1/60) end
  e.startedAt=-100
  F.tick(e,f,1,true)
  local a0=e.stats.realPassApp or 0
  F.place(f,2,f.cars[3].z+3,140,3); F.tick(e,f,1,true)
  assert((e.stats.realPass or 0)>0,'scene: real pass')
  assert((e.stats.realPassApp or 0)-a0==0,'pass in a new session credited to the previous attempt (skipped frame: '..tostring(skip)..')')
 end
end
-- Course relancée vue par l'horloge de session (2.0.6 y) : base des tours de la course d'avant oubliée.
tests.LAP_BASE_CLOCK_RESTART_208=function()
 local e,f=F.scene('C',3)
 F.tick(e,f,1)
 e.lapBase={2,2,2}
 e.hud.finished=true
 f.time=f.time+60; F.tick(e,f,0.2)
 f.time=5
 for _=1,60 do f.time=f.time+1/60; F.tick(e,f,1/60) end
 local found=false
 for k=1,e.log.limit do local r=e.log[k]; if r and type(r.message)=='string' and r.message:find('course relancee',1,true) then found=true end end
 assert(found,'scene: race restart detected by the clock')
 assert(e.lapBase==nil,'race restarted: lap base of the previous race kept')
end

-- Relecteur E (tour 2) : prudence du défenseur. Fenêtre ouverte à 250 km/h au gros freinage, voiture à côté.
local function duel(noAssert)
 local e,f=F.scene('C',3)
 e.g.offsetSign=1; e.g.sideSign=1; E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=1 end
 local z=3*f.length+1000
 F.place(f,1,z-5000,100); f.started=true; F.tick(e,f,30)
 for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
 local st={kmh=250,pedal=0.95,point=nil}
 local function put()
  F.place(f,1,z-5000,100); F.place(f,3,z,st.kmh,0); F.place(f,2,z-2,st.kmh,4.2)
  f.cars[3].brake=st.pedal; f.cars[2].brake=st.pedal; f.cars[2].yawRate=0; f.cars[3].yawRate=0
  e.fl.known=nil; e.fl.blind=nil
  if st.point then e.fl.count=1; e.fl.points[1]=(f.cars[3].spline+st.point/f.length)%1; e.fl.quiet[1]=false else e.fl.count=0 end
 end
 put(); F.tick(e,f,0.3)
 for _=1,60 do put(); F.tick(e,f,1/60) end
 if not noAssert then assert(e.time<(e.states[3].duelDefUntil or 0),'scene: window open at 250 km/h') end
 return e,f,st,function(n) for _=1,n do put(); F.tick(e,f,1/60) end end
end
-- Sous K.duelDefSpeed km/h, frein relâché, point de freinage connu tout près : la fenêtre n'est plus tenue (tenue
-- seulement jusqu'à la fin du freinage, LOCK_DUEL_DEFEND_BRAKING_END_208).
tests.LOCK_DUEL_DEFEND_NO_BRAKE_208=function()
 local e,_,st,run=duel()
 st.kmh=80; st.pedal=0; st.point=15
 run(60)
 assert(e.time>=(e.states[3].duelDefUntil or 0),'80 km/h, brake released, known point 15 m ahead: window still open after 1 s')
 -- Témoin : au-dessus de K.duelDefSpeed km/h, le point connu tout près ouvre toujours la fenêtre sans freinage.
 local e2,_,st2,run2=duel()
 st2.kmh=200; st2.pedal=0; st2.point=40
 run2(60)
 assert(e2.time<(e2.states[3].duelDefUntil or 0),'witness: 200 km/h, known point 40 m ahead: window open')
end
-- Tour de formation (en plus : départ avorté, tour de plus du départ lancé ; base des tours pas encore posée) : jamais de
-- prudence du défenseur.
tests.LOCK_DUEL_DEFEND_FORMATION_208=function()
 local I=require('src/incidents'); local up=I.update
 I.update=function(t,...) local r={up(t,...)}; t.formation=true; t.neutral=true; t.relaunch=true; t.neutralMode='fcy'; return unpack(r) end
 local ok,res=pcall(function()
  local e=duel(true)
  assert(e.lapBase==nil and e.incidents.formation,'scene: formation lap, no lap base')
  return {open=e.time<(e.states[3].duelDefUntil or 0),count=e.stats.duelDefend or 0}
 end)
 I.update=up
 assert(ok,res)
 assert(not res.open,'defender window opened during the formation lap (episodes '..res.count..')')
end

-- Relecteur H (tour 3) : train de trois IA en ligne droite, préréglage Course ; IA 3 dans le sillage de l'IA 2 (10 m,
-- alignée), poussée établie ; une autre IA arrive à sa hauteur (3 m de côté). Rend les images poussées après son arrivée
-- et les images de cession du chevauchement, et les images à la fois en cession et avec une force écrite.
local function alongside(who,state,pull)
 local C=require('src/config')
 local e,f=F.scene('C',4); local p=e.profiles.C
 C.preset('Course','C',p)
 E.changed(e)
 local saved=Snapshot.turnAhead; Snapshot.turnAhead=function() return 0 end
 local pushedAfter,ovy,both=0,0,0
 local ok,err=pcall(function()
  local z=3*f.length+1000; local kmh=250
  local other=who=='player' and 1 or 4
  local idle=who=='player' and 4 or 1
  local function put(k)
   F.place(f,idle,z-5000,100); F.place(f,2,z,kmh); F.place(f,3,z-14.4,kmh,k<60 and 0 or (pull or 0))
   if k<60 then F.place(f,other,z-14.4-25,kmh,0) else F.place(f,other,z-14.4-1.5,kmh,3.0+(pull or 0)) end
   for i=1,4 do local c=f.cars[i]; c.brake=0; c.gas=1; c.yawRate=0 end
  end
  put(0); F.tick(e,f,1/60)
  for k=1,240 do
   put(k)
   for i=2,4 do e.states[i].nextPerception=0 end
   if k>=60 and state then local s4=e.states[4]; s4.state=state; s4.target=3 end
   local fl=e.fl; fl.known=nil; fl.blind=nil; fl.count=1; fl.points[1]=(f.cars[3].spline+400/f.length)%1
   F.tick(e,f,1/60)
   local cmd=e.commands[3]
   local conceding=e.states[3].ovyOn==true and (cmd.throttleLimit or 1)<=1-K.overlapYieldThrottle+1e-9
   if conceding then ovy=ovy+1 end
   if k>=61 and (cmd.towPush or 0)>0 then pushedAfter=pushedAfter+1 end
   if conceding and written(e,f)>0 then both=both+1 end
  end
 end)
 Snapshot.turnAhead=saved
 assert(ok,err)
 return pushedAfter,ovy,both
end
-- La cession du chevauchement (pied levé pour laisser passer l'attaquant) n'est pas annulée par la poussée gardée (avant :
-- force écrite 0,88 s pendant la cession).
tests.LOCK_TOW_PUSH_OVERLAP_YIELD_208=function()
 for _,pull in ipairs({0,2}) do
  local _,ovy,both=alongside('ai','OVT_HOLD',pull)
  assert(ovy>0,'scene: overlap concession served (pulled out '..pull..' m)')
  assert(both==0,string.format('pulled out %d m: app tow force written on %d frames on a car the app makes lift to concede an overlap',pull,both))
 end
end
-- Relecteur J (tour 4) : dépassement fini pendant une image de 0,8 s (plus longue que K.dtMax) : compté.
local function stutterPass(jump3)
 local e,f,s=passScene()
 s.state='OVT_HOLD'; s.lastPassTarget=3; s.lastPassAt=e.time-5; s.lastPassEndAt=-math.huge
 -- side by side at 250 / 290 km/h, attacker centre 2 m behind the target, 3 m aside (2.0.8, owner decision of 6 Dec:
 -- a real pass needs half a length of each car, so the attacker must end more than 4.4 m ahead: 290 km/h, not 268)
 local z3=f.cars[3].z
 F.place(f,3,z3,250,0); F.place(f,2,z3-2,290,3); F.tick(e,f,0.1,true)
 assert(s.frontWas==3,'scene: target alongside remembered ('..s.frontWas..')')
 local r0,a0=e.stats.realPass or 0,e.stats.realPassApp or 0
 -- 0.8 s frame: both cars move as they drive (attacker gains 8.9 m: 6.9 m ahead), the snapshot (read with K.dtMax) flags
 -- both as moved at once (more than K.teleport m). Witnesses (jump3): the target really moved at once (put back 10 m
 -- behind the attacker, stopped), or the attacker (put 5 m ahead of the target, stopped).
 local c2,c3=f.cars[2],f.cars[3]
 local d2,d3=290/3.6*0.8,250/3.6*0.8
 F.place(f,2,c2.z+d2,290,3); c2.teleport=true; c2.moved2=d2*d2
 if jump3=='target' then local z=c2.z-10; local m=z-c3.z; F.place(f,3,z,0,0); c3.teleport=true; c3.moved2=m*m
 else F.place(f,3,c3.z+d3,250,0); c3.teleport=true; c3.moved2=d3*d3 end
 if jump3=='attacker' then local z=c3.z+5; local m=z-(c2.z-d2); F.place(f,2,z,0,3); c2.teleport=true; c2.moved2=m*m end
 F.sense(f); E.step(e,f,0.8)
 c2.teleport=false; c3.teleport=false
 F.tick(e,f,1/60)
 return (e.stats.realPass or 0)-r0,(e.stats.realPassApp or 0)-a0
end
tests.REAL_PASS_STUTTER_PASS_208=function()
 local r,a=stutterPass(false)
 assert(r==1 and a==1,string.format('pass completed during a 0.8 s stutter at 250 km/h: %d real passes, %d credited to the app',r,a))
 r,a=stutterPass('target')
 assert(r==0 and a==0,'witness: target moved at once (put back 10 m behind, stopped) during the long frame: pass counted ('..r..')')
 r,a=stutterPass('attacker')
 assert(r==0 and a==0,'witness: attacker moved at once (put 5 m ahead, stopped) during the long frame: pass counted ('..r..')')
end

-- Test-quality gap of REAL_PASS_STUTTER_208 (reviewer J): its witness is a stopped car, so the speed term of the
-- re-checked threshold is never exercised (a km/h vs m/s slip survives). A car moved at once at speed (setCarPosition then
-- setCarVelocity, src/applier.lua launch) by 120 m on a 0.8 s frame at 250 km/h (threshold 1.5 x 69.4 x 0.8 = 83 m) is a
-- move at once; 56 m is a stutter.
tests.REAL_PASS_STUTTER_THRESHOLD_208=function()
 local function after(moved)
  local e,f=F.scene('C',3); local s=e.states[2]; s.lastPassTarget=3
  local c=f.cars[2]; c.kmh=250; c.teleport=true; c.moved2=moved*moved
  E.skipPasses(e,f,0.8); return s.lastPassTarget
 end
 assert(after(250/3.6*0.8)==3,'stutter (56 m in 0.8 s at 250 km/h): target dropped')
 assert(after(120)==0,'moved at once at speed (120 m in 0.8 s at 250 km/h, threshold 83 m): target kept')
end

return tests
