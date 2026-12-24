-- 2.0.8, relecture adversariale du 5 décembre au soir (tour 1, relecteurs A, C et D ; mandat du pilote : corriger, ne
-- rien casser). Chargé par tests/extended.lua. Noms LOCK_*_208 dans tests/LOCKS.md.
-- - Compteur des vrais dépassements de l'app : une fois par tentative (REAL_PASS_ONCE_208), jamais après une voiture
--   déplacée d'un coup (REAL_PASS_NO_TELEPORT_208), fin de tentative datée aussi à la remise à zéro et sur erreur
--   (REAL_PASS_RESET_END_208).
-- - Aspiration faite par l'app : impulsion renvoyée modulo 65 536 N.s (APP_TOW_IMPULSE_WRAP_208), pas de table neuve à
--   chaque image (TOW_SEEN_NO_ALLOC_208), reprise tout ou rien (APP_TOW_CLAIM_208), poussée gardée au déboîtement
--   soumise à la marge du point de freinage (LOCK_TOW_PUSH_HOLD_GATE_208).
-- - Conditions de la poussée : neutralisation, drapeau rouge, phase de départ (LOCK_TOW_PUSH_FLAGS_208).
-- - Prudence du défenseur : relâchée après le duel, tenue pendant tout le freinage, plus faible que la cession
--   (LOCK_DUEL_DEFEND_RELEASE_208, LOCK_DUEL_DEFEND_CONT_208, LOCK_DUEL_DEFEND_CONCEDE_208).
-- - Résumé par minute : défenses au freinage, départs refusés sur cible au freinage (JOURNAL_MINUTE_208).
-- - Tour de formation de l'app compté par AC : ni poussée ni défense au premier tour de course (LOCK_TOW_FORMATION_LAP_208) ;
--   défense tenue jusqu'à la fin du freinage, même sous K.duelDefSpeed km/h (LOCK_DUEL_DEFEND_BRAKING_END_208).
-- - Relecteur L (tour 6) : tâche physique orpheline après rechargement (APP_TOW_WORKER_ORPHAN_208), échec immédiat de
--   la tâche physique (APP_TOW_START_FAIL_208).
local F=require('tests/fixture')
local E=require('src/engine')
local Snapshot=require('src/snapshot')
local TowPush=require('src/towpush')
local Director=require('src/director')
local J=require('src/journal')
local K=require('src/config').K
local tests={}

-- Scène de LOCK_REAL_PASS_APP_208 : IA 2 suit l'IA 3 à 10 m, cible retenue (frontWas).
local function scene()
 local e,f=F.scene('C',3)
 e.p.overtakeEnabled=false; e.run.overtakeEnabled=false
 F.place(f,2,0,150,0); F.place(f,3,10,150,0); F.tick(e,f,0.5,true)
 local s=e.states[2]
 assert(s.frontWas==3,'scene: target 10 m ahead remembered')
 return e,f,s
end
local function attempt(e,s,ago) s.state='OVT_HOLD'; s.lastPassTarget=3; s.lastPassAt=e.time-(ago or 60); s.lastPassEndAt=-math.huge end

-- Long duel (attaquant 2,5 m de côté) : les places s'échangent de ±6 m (plus d'une demi-longueur de chaque voiture,
-- décision du pilote du 6 décembre) toutes les 0,5 s pendant 3 s, pendant une tentative commencée il y a 60 s. Vrai
-- dépassement de l'app crédité une fois par tentative (avant : à chaque échange) ; nouvelle tentative : de nouveau crédité.
-- (Avant la demi-longueur, la scène échangeait les nez de ±1 m : LOCK_REAL_PASS_HALF_LENGTH_208 garde ce cas, jamais compté.)
tests.REAL_PASS_ONCE_208=function()
 local e,f,s=scene(); attempt(e,s,60)
 local r0,a0=e.stats.realPass or 0,e.stats.realPassApp or 0
 local z=f.cars[3].z
 for k=1,6 do
  local d=(k%2==1) and 6 or -6
  F.place(f,3,z,150,0); F.place(f,2,z+d,150,2.5)
  F.tick(e,f,0.5,true); z=f.cars[3].z
 end
 local real,app=(e.stats.realPass or 0)-r0,(e.stats.realPassApp or 0)-a0
 assert(real>=2,'scene: several clear place swaps counted as real passes ('..real..')')
 assert(app==1,string.format('one attempt: credited once to the app (%d, real %d)',app,real))
 -- Nouvelle tentative sur la même cible : l'attaquant derrière, puis devant.
 F.place(f,3,z,150,0); F.place(f,2,z-6,150,0); F.tick(e,f,0.5,true); assert(s.frontWas==3,'scene: target ahead again')
 attempt(e,s,5); local a1=e.stats.realPassApp or 0
 z=f.cars[3].z; F.place(f,3,z,150,0); F.place(f,2,z+6,150,2.5); F.tick(e,f,0.5,true)
 assert((e.stats.realPassApp or 0)==a1+1,'new attempt: credited again')
end

-- Décision du pilote du 6 décembre (relecteur C ; Spa test2e : 29 vrais dépassements comptés pour 1 attaque réussie) :
-- un vrai dépassement n'est compté qu'une fois dégagé d'une demi-longueur de chaque voiture. Long côte à côte où les nez
-- s'échangent de ±1 m : rien (avant : chaque échange comptait, dans les deux sens) ; témoin : 6 m devant, compté une fois.
tests.LOCK_REAL_PASS_HALF_LENGTH_208=function()
 local e,f,s=scene(); attempt(e,s,60)
 local r0,a0=e.stats.realPass or 0,e.stats.realPassApp or 0
 local z=f.cars[3].z
 for k=1,6 do
  local d=(k%2==1) and 1 or -1
  F.place(f,3,z,150,0); F.place(f,2,z+d,150,2.5)
  F.tick(e,f,0.5,true); z=f.cars[3].z
 end
 local real,app=(e.stats.realPass or 0)-r0,(e.stats.realPassApp or 0)-a0
 assert(real==0 and app==0,string.format('nose swaps of 1 m side by side: %d real passes, %d app (half a length needed)',real,app))
 -- Témoin : l'attaquant 6 m derrière, puis 6 m devant (plus d'une demi-longueur) : compté une fois, crédité à l'app.
 F.place(f,3,z,150,0); F.place(f,2,z-6,150,0); F.tick(e,f,0.5,true); assert(s.frontWas==3,'witness: target clearly ahead remembered')
 z=f.cars[3].z; F.place(f,3,z,150,0); F.place(f,2,z+6,150,2.5); F.tick(e,f,0.5,true)
 real,app=(e.stats.realPass or 0)-r0,(e.stats.realPassApp or 0)-a0
 assert(real==1 and app==1,string.format('witness: clear pass (6 m) counted once (%d real, %d app)',real,app))
 -- 3 m devant seulement (moins d'une demi-longueur de deux voitures de 4,4 m) : pas encore compté.
 local e2,f2,s2=scene(); attempt(e2,s2,60); local r2=e2.stats.realPass or 0
 local z2=f2.cars[3].z; F.place(f2,3,z2,150,0); F.place(f2,2,z2+3,150,2.5); F.tick(e2,f2,0.5,true)
 assert((e2.stats.realPass or 0)==r2,'3 m ahead: not yet a real pass')
end

-- Voiture déplacée d'un coup (course relancée, dépannage) : jamais un vrai dépassement. L'attaquant seul, la cible
-- seule, puis les deux ; témoin : le même saut sans le drapeau de téléportation est compté.
tests.REAL_PASS_NO_TELEPORT_208=function()
 local function jump(flag2,flag3)
  local e,f,s=scene(); attempt(e,s,60)
  local r0,a0=e.stats.realPass or 0,e.stats.realPassApp or 0
  F.place(f,2,500,150,0); F.place(f,3,492,150,0)
  f.cars[2].teleport=flag2; f.cars[3].teleport=flag3
  F.tick(e,f,1/60)
  f.cars[2].teleport=false; f.cars[3].teleport=false
  F.tick(e,f,0.5)
  return (e.stats.realPass or 0)-r0,(e.stats.realPassApp or 0)-a0
 end
 local r,a=jump(false,false); assert(r==1 and a==1,'witness: same jump without the teleport flag counted ('..r..', '..a..')')
 r,a=jump(true,false); assert(r==0 and a==0,'attacker moved: not a real pass ('..r..', '..a..')')
 r,a=jump(false,true); assert(r==0 and a==0,'target moved: not a real pass ('..r..', '..a..')')
 r,a=jump(true,true); assert(r==0 and a==0,'race restarted: not a real pass ('..r..', '..a..')')
end

-- Tentative coupée par une remise à zéro du moteur (réglage changé) ou par une erreur de la voiture : la fin est datée,
-- le vrai dépassement fait 2 s après est crédité à l'app (comme une fin par transition).
tests.REAL_PASS_RESET_END_208=function()
 local function cut(how)
  local e,f,s=scene(); attempt(e,s,60)
  if how=='reset' then E.changed(e)
  elseif how=='error' then
   local step=Director.step
   Director.step=function(e2,i,...) if i==2 then error('test: car error') end return step(e2,i,...) end
   local ok,err=pcall(function() F.sense(f); E.step(e,f,1/60) end)
   Director.step=step; assert(ok,err)
   assert(e.errors==1 and s.state=='IDLE','scene: car error, attempt cut'); e.errors=0
  end
  local before=e.stats.realPassApp or 0
  F.place(f,2,f.cars[2].z,190,3); F.tick(e,f,2,true)
  assert(f.cars[2].z>f.cars[3].z,'scene: attacker ahead')
  assert((e.stats.realPass or 0)>0,'scene: real pass')
  return (e.stats.realPassApp or 0)-before
 end
 assert(cut(nil)==1,'witness: attempt ended by transition(): credited')
 assert(cut('reset')==1,'attempt cut by an engine reset 2 s before the pass: credited')
 assert(cut('error')==1,'attempt cut by a car error 2 s before the pass: credited')
end

-- Preuve de la tâche physique : impulsion cumulée en double dans la tâche, renvoyée modulo 65 536 N.s dans la structure
-- (float) ; avant, un float jamais remis à zéro perdait les petits pas après quelques heures-voitures de poussée. Vraie
-- structure FFI, vraie tâche, 1 s de poussée à 420 N, depuis divers cumuls de départ.
local function worker(start)
 local ffi=require('ffi')
 local shared=ffi.new(ffi.typeof('struct { int32_t instance, beat, count; float fx[64]; float fz[64]; int32_t steps; float impulse; }'))
 local SI={key=function(k) return {kind='key',k=k} end,int32=function() return {kind='int'} end,float=function() return {kind='float'} end,array=function(t,n) return {kind='array',n=n} end}
 local saved={ac.connect,ac.StructItem,physics.startPhysicsWorker}
 local reported
 local ok,err=pcall(function()
  ac.StructItem=SI; ac.connect=function() return shared end; physics.startPhysicsWorker=function() end
  shared.impulse=start
  local t=TowPush.new(); assert(TowPush.claim(t))
  local env={math=math,ac={StructItem=SI,connect=function() return shared end,getCar=function() return {mass=1200} end},
   physics={addForce=function() end},worker={input=7,terminate=function() end},script={},vec3=function() return {x=0,y=0,z=0} end}
  shared.instance=7; shared.count=3; shared.fz[2]=1200*K.towPushAccel
  local chunk=assert(loadfile(assert(package.searchpath('AdvancedIA_tow',package.path)))); setfenv(chunk,env); chunk()
  for k=1,333 do shared.beat=k; env.script.update(1/333) end
  assert(shared.impulse>=0 and shared.impulse<TowPush.impulseWrap,'worker publishes its total modulo '..TowPush.impulseWrap..' ('..shared.impulse..')')
  local st={}
  TowPush.write(t,{count=0,cars={}},{},st,1/60,false,nil)
  reported=st.towPushImpulse or 0
 end)
 ac.connect,ac.StructItem,physics.startPhysicsWorker=saved[1],saved[2],saved[3]
 assert(ok,err)
 return 1200*K.towPushAccel,reported
end
tests.APP_TOW_IMPULSE_WRAP_208=function()
 for _,start in ipairs({0,65400,2^22,2^24,2^25}) do
  local applied,reported=worker(start)
  assert(math.abs(reported-applied)<applied*0.01,string.format('start %.0f N.s: applied %.0f, reported %.1f',start,applied,reported))
 end
end

-- Pas de table neuve à chaque image d'une minute sans poussée (t.seen).
tests.TOW_SEEN_NO_ALLOC_208=function()
 local t=TowPush.new(); t.data={instance=0,beat=0,count=0,steps=0,impulse=0,fx={},fz={}}; t.state='idle'
 local st={}; local seen={}; local distinct=0
 for _=1,60 do
  TowPush.write(t,{count=0,cars={}},{},st,1/60,true,nil)
  if not seen[t.seen] then seen[t.seen]=true; distinct=distinct+1 end
 end
 assert(distinct<=1,'new t.seen table on '..distinct..' of 60 frames without any push')
end

-- Reprise tout ou rien : une structure qui ne se laisse pas lire n'est pas gardée ; l'écriture suivante ne lève pas
-- d'erreur.
tests.APP_TOW_CLAIM_208=function()
 local SI={key=function(k) return {kind='key',k=k} end,int32=function() return {kind='int'} end,float=function() return {kind='float'} end,array=function(t,n) return {kind='array',n=n} end}
 local saved={ac.connect,ac.StructItem,physics.startPhysicsWorker}
 local okW,errW=pcall(function()
  ac.StructItem=SI; ac.connect=function() return {} end; physics.startPhysicsWorker=function() end
  local t=TowPush.new()
  local okC,res=pcall(TowPush.claim,t)
  assert(okC and res==false and t.data==nil and t.state=='unavailable','failed claim: nothing kept ('..tostring(res)..', '..tostring(t.data)..')')
  local e,f=F.scene('C',3); F.tick(e,f,1/60)
  local okWr,errWr=pcall(TowPush.write,t,f,e.commands,{},1/60,true,nil)
  assert(okWr,'write after a failed claim: '..tostring(errWr))
 end)
 ac.connect,ac.StructItem,physics.startPhysicsWorker=saved[1],saved[2],saved[3]
 assert(okW,errW)
end

-- Scène de la poussée (relecteur D) : IA 3 à 10 m derrière l'IA 2, kmh, x(k) m de côté, lacet yaw(k), point de
-- freinage ahead(k) m devant l'IA 3. Rend la poussée demandée à chaque image.
local function tow(o)
 local e,f=F.scene('C',3); local p=e.profiles.C
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.defenseEnabled=false; p.startDelay=0; p.startRelax=0
 p.towBreakEnabled=false; p.slipstreamEnabled=false
 if o.setup then o.setup(e,f,p) end
 E.changed(e)
 local saved=Snapshot.turnAhead; Snapshot.turnAhead=function() return 0 end
 local cmd=e.commands[3]; local seen={}
 local ok,err=pcall(function()
  local z=3*f.length+1000; local kmh=o.kmh or 250
  local function put(k)
   F.place(f,1,z-5000,100); F.place(f,2,z,kmh); F.place(f,3,z-10-4.4,kmh,o.x and o.x(k) or 0)
   f.cars[2].brake=0; f.cars[3].brake=0; f.cars[3].yawRate=o.yaw and o.yaw(k) or 0
  end
  put(0); F.tick(e,f,1/60)
  if o.lapBase then e.lapBase=o.lapBase end
  for k=1,o.steps do
   put(k); local s=e.states[3]; s.state='DRIVE'; s.nextPerception=0
   local fl=e.fl; fl.known=nil; fl.blind=nil; fl.count=1; fl.points[1]=(f.cars[3].spline+(o.ahead and o.ahead(k) or 400)/f.length)%1
   if o.each then o.each(e,f,k) end
   F.tick(e,f,1/60); seen[k]=cmd.towPush or 0
  end
 end)
 Snapshot.turnAhead=saved
 assert(ok,err)
 return seen
end
-- La poussée, gardée ou non, jamais dans les K.towBoostEndAhead derniers mètres avant le prochain point de freinage
-- connu (avant : gardée 1 s au déboîtement, jusqu'à 70-80 m du freinage) ; jamais en virage, gardée ou non ; jamais à
-- K.towBoostSpeed km/h ou moins.
tests.LOCK_TOW_PUSH_HOLD_GATE_208=function()
 local v=250/3.6
 -- 2.2.0 : décision du pilote du 22 décembre (questionnaire « Oui, l'ouvrir largement ») : porte en temps (Director.pushEnd) et
 -- poussée dès K.towPushSpeed km/h ; mêmes contrôles à la nouvelle porte. Vitesse des F1 : marge de la décision du 7 décembre gardée.
 local END=Director.pushEnd({speed=v}); assert(END>=175 and END<=185,'250 km/h: '..END); assert(Director.pushEnd({speed=340/3.6})>=245 and Director.pushEnd({speed=400/3.6})==K.towBoostEndAhead,'F1 speed: about 250 m as decided on 7 Dec'); assert(Director.pushEnd({speed=130/3.6})==K.towPushEndMin and K.towPushEndMin>=120 and K.towPushSpeed==130,'never closer than 120 m, never under 130 km/h')
 -- 2.0.8-test2h16 (END 150 -> 250 m, décision du pilote du 7 décembre) : scène partie 100 m avant la porte
 -- (avant : 250 m du freinage, soit 100 m avant la porte de 150 m) ; contrôles inchangés.
 local seen=tow({steps=160,ahead=function(k) return (END+100)-v*k/60 end})
 local first,bad=nil,0
 for k=1,160 do local np=(END+100)-v*k/60; if np>=END+2 and seen[k]>0 then first=first or k end; if np<END and seen[k]>0 then bad=bad+1 end end
 assert(first,'scene: push before the gate')
 assert(bad==0,'push requested inside the last '..END..' m before the braking point ('..bad..' frames)')
 seen=tow({steps=80,yaw=function(k) return k>40 and 0.3 or 0 end})
 assert(seen[40]>0 and seen[42]==0 and seen[70]==0,'corner: no push, never held ('..seen[42]..')')
 seen=tow({steps=80,x=function(k) return k>40 and 3 or 0 end,yaw=function(k) return k>40 and 0.3 or 0 end})
 assert(seen[40]>0 and seen[42]==0,'pull-out into a corner: hold cut')
 seen=tow({steps=40,kmh=120}); assert(seen[40]==0,'120 km/h: no push'); seen=tow({steps=40,kmh=190}); assert(seen[40]>0,'190 km/h: push since 22 Dec')
 -- Poussée établie à 250 km/h, puis 120 km/h, toujours alignée : jamais gardée à K.towPushSpeed km/h ou moins.
 seen=tow({steps=60,each=function(e,f,k) if k>40 then F.place(f,3,f.cars[3].z,120,0) end end})
 assert(seen[40]>0 and seen[42]==0 and seen[60]==0,'slowed under '..K.towPushSpeed..' km/h after a push: never held ('..seen[42]..')')
 -- Relecture H (tour 3) : la poussée gardée ne vaut plus qu'au déboîtement : mêmes portes, voiture déboîtée (3 m).
 seen=tow({steps=60,each=function(e,f,k) if k>40 then F.place(f,3,f.cars[3].z,120,3) end end})
 assert(seen[40]>0 and seen[42]==0 and seen[60]==0,'pulled out and slowed under '..K.towPushSpeed..' km/h: never held ('..seen[42]..')')
 seen=tow({steps=160,ahead=function(k) return (END+100)-v*k/60 end,x=function(k) return (END+100)-v*k/60<END+20 and 3 or 0 end})
 first,bad=nil,0
 for k=1,160 do local np=(END+100)-v*k/60; if np>=END and np<END+20 and seen[k]>0 then first=first or k end; if np<END and seen[k]>0 then bad=bad+1 end end
 assert(first,'scene: pull-out push held before the gate')
 assert(bad==0,'pull-out push held inside the last '..END..' m before the braking point ('..bad..' frames)')
end

-- Prudence du défenseur (scène de LOCK_DUEL_DEFEND_208) : IA 3 sur la trajectoire, IA 2 à 4,2 m de côté et back m
-- derrière, freinage pedal ; rend l'état après 60 images de duel puis 240 images où l'autre voiture recule de 40 m.
local function defend(pedalAfter,backAfter,lapBase)
 local e,f=F.scene('C',3)
 e.g.offsetSign=1; e.g.sideSign=1; E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=1 end
 local z=3*f.length+1000
 F.place(f,1,z-5000,100); f.started=true; F.tick(e,f,30)
 if lapBase then e.lapBase=lapBase end
 for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
 -- 2.0.8-test2h14 (décision du pilote du 7 décembre, « Vraiment côte à côte seulement » : K.duelDefBehind 8 -> 3 m) : scène à 2 m derrière (avant : 6 m).
 local back,pedal=2,0.95
 local function put()
  F.place(f,1,z-5000,100); F.place(f,3,z,250,0); F.place(f,2,z-back,250,4.2)
  f.cars[3].brake=pedal; f.cars[2].brake=pedal; f.cars[2].yawRate=0; f.cars[3].yawRate=0
  e.fl.known=nil; e.fl.blind=nil; e.fl.count=0
 end
 put(); F.tick(e,f,0.3)
 for _=1,60 do put(); F.tick(e,f,1/60) end
 local open=e.time<(e.states[3].duelDefUntil or 0)
 back=backAfter or back; pedal=pedalAfter or pedal
 return open,e,function(n) for _=1,n do put(); F.tick(e,f,1/60) end end
end
-- Relâchée : l'autre voiture n'est plus à côté (40 m derrière, toujours au freinage) : fenêtre refermée, prudence
-- revenue à celle de la règle coupée.
tests.LOCK_DUEL_DEFEND_RELEASE_208=function()
 local open,e,run=defend(nil,40); run(240)
 assert(open,'scene: defender window open during the duel')
 assert(e.time>=(e.states[3].duelDefUntil or 0),'car no longer alongside: window closed')
 local was=K.duelDefend; K.duelDefend=false
 local ok,ref=pcall(function() local _,r,run2=defend(nil,40); run2(240); return r end)
 K.duelDefend=was; assert(ok,ref)
 assert(math.abs(e.commands[3].caution-ref.commands[3].caution)<0.02,'caution back to the rule-off value ('..e.commands[3].caution..' vs '..ref.commands[3].caution..')')
end
-- Tenue pendant tout le freinage : gros freinage avec la voiture à côté, puis pédale à 0,5 (sous K.duelHeavyBrake),
-- aucun point connu, voiture toujours à côté : fenêtre gardée ; frein relâché : fenêtre refermée.
tests.LOCK_DUEL_DEFEND_CONT_208=function()
 local open,e,run=defend(0.5,nil)
 assert(open,'scene: heavy braking, window open')
 run(60); assert(e.time<(e.states[3].duelDefUntil or 0),'still braking (0.5), car still alongside: window kept')
 local _,e2,run2=defend(0,nil); run2(60)
 assert(e2.time>=(e2.states[3].duelDefUntil or 0),'brake released: window closed')
end
-- Scène du virage de review164n1 : la voiture qui cède (sans droit à l'espace) garde la plus forte prudence, la voiture
-- qui défend la sienne (×K.duelDefCaution) ; dans les deux sens de la piste.
local function corner(sign)
 local e,f=F.scene('C',4)
 e.g.offsetSign=sign; e.g.sideSign=sign; E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=sign end
 F.place(f,1,-5000,100); f.started=true; F.tick(e,f,30)
 for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
 F.place(f,2,0,150,-2.5*sign); F.place(f,3,2,150,0); F.tick(e,f,0.3)
 for _=1,60 do
  F.place(f,2,0,150,-2.5*sign); F.place(f,3,2,150,0)
  f.cars[2].brake=0.95; f.cars[3].brake=0.95; f.cars[2].yawRate=0.3*sign; f.cars[3].yawRate=0.3*sign
  F.tick(e,f,1/60)
 end
 return e
end
tests.LOCK_DUEL_DEFEND_CONCEDE_208=function()
 for _,sign in ipairs({1,-1}) do
  local e=corner(sign); local s2,s3=e.states[2],e.states[3]
  -- Décision du pilote du 16 déc. (Laguna Seca ; mise à jour du verrou acceptée le même jour) : la voiture 2 cède aussi
  -- la priorité au virage à la voiture 3 : pas de défense au freinage contre elle (avant : la voiture 3 défendait).
  assert(e.time<(s2.duelConcedeUntil or 0) and s2.cornerGiveTo==3,sign..': scene: car 2 concedes and gives way to car 3')
  assert(not (e.time<(s3.duelDefUntil or 0)),sign..': no braking defence against the car that gives way')
  -- Contrôle d'origine gardé : la voiture 3 défend à ce moment contre une autre voiture (la 4) : la prudence de celle qui
  -- cède reste plus forte que celle du défenseur.
  local f=e.frame
  for _=1,30 do
   s3.duelDefUntil=e.time+5; s3.duelDefVs=4; s3.duelDefAt=e.time
   F.place(f,2,0,150,-2.5*sign); F.place(f,3,2,150,0)
   f.cars[2].brake=0.95; f.cars[3].brake=0.95; f.cars[2].yawRate=0.3*sign; f.cars[3].yawRate=0.3*sign
   F.tick(e,f,1/60)
  end
  assert(e.time<(s2.duelConcedeUntil or 0),sign..': car 2 still conceding')
  assert(e.time<s3.duelDefUntil,sign..': defence against car 4 kept')
  assert(e.commands[2].caution>e.commands[3].caution+0.1,sign..': the conceding car keeps the larger caution ('..e.commands[2].caution..' vs '..e.commands[3].caution..')')
 end
end

-- Résumé par minute : défenses au freinage et départs refusés sur cible au freinage écrits (lus avant la remise à zéro
-- des compteurs ; le second ne sortait jamais depuis la 2.0.7), puis rien à la minute suivante ; en anglais aussi.
tests.JOURNAL_MINUTE_208=function()
 local e,f=F.scene('C',3); F.tick(e,f,1)
 e.stats.duelDefend=2; e.stats.refTargetBrake=3
 local line=J.summary(e)
 assert(line:find(' | defenses au freinage 2',1,true),line)
 assert(line:find(' | departs refuses sur cible au freinage 3',1,true),line)
 local en=J.english(line)
 assert(en:find('braking defences 2',1,true) and en:find('starts refused on a braking target 3',1,true),en)
 line=J.summary(e)
 assert(not line:find('defenses au freinage',1,true) and not line:find('departs refuses sur cible',1,true),'next minute: nothing')
end

-- Relecteur B. Tour de formation de l'app : AC le compte comme le tour 1 (README « Formation lap and rolling start »).
-- Sans base, la poussée de l'aspiration et la prudence du défenseur (« jamais au premier tour ») tournaient au premier
-- tour de course (17 102 images de poussée au premier tour de course dans la scène du départ lancé). e.lapBase : compteur
-- de tours de chaque voiture au départ de la course (src/engine.lua M.raceLapBase).
-- Départ lancé après le tour de formation, premier tour attentif décoché (défaut) : scène de tests/review206d.lua
-- rolling(), point de freinage connu 1500 m devant le meneur.
local function rollingRace()
 local C=require('src/config')
 local n=9
 local e,f=F.scene('C',n); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.raceStart='rolling'; p.startRealism=false; p.firstLapCare=false; p.startDelay=2; p.startRelax=25; p.personalLineJitter=0
 f.length=5000; e.g.offsetSign=1; e.g.sideSign=1
 local function slotZ(k) return -(K.gridFirst+(k-1)*K.gridPitch) end
 for i=1,n do f.cars[i].position=i; F.place(f,i,slotZ(i),0); f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 E.changed(e); e.gridCaps=true; F.tick(e,f,1/60)
 f.started=false; F.tick(e,f,1/60)
 f.started=true; F.tick(e,f,1/60)
 local t=e.incidents
 assert(t.formationKind=='rolling','scene: rolling start chosen')
 local function move(kmh)
  for i=1,f.count do
   local a=f.cars[i]
   if not a.pit then
    a.kmh=kmh; a.speed=kmh/3.6; a.z=a.z+a.speed/60; a.spline=(a.z/f.length)%1; a.lap=1+math.floor(a.z/f.length)
    if t.rollCall and i~=1 then a.x=i%2==1 and 0.1 or 5.5 end
   end
  end
 end
 local called,green=false,false
 for _=1,60*460 do
  move(100); F.tick(e,f,1/60)
  called=called or t.rollCall
  if called and not t.neutral then green=true; break end
 end
 assert(green and e.launchAt==e.time,'scene: green flag given by the app')
 local lead=f.cars[2]; local z0=lead.z
 local lapsAtGreen={}; for i=2,n do lapsAtGreen[i]=f.cars[i].lap end
 local kmh=100; local first,second=0,0
 for _=1,60*90 do
  kmh=math.min(250,kmh+8*3.6/60); move(kmh)
  for i=2,n do e.states[i].nextPerception=0 end
  e.fl.count=1; e.fl.points[1]=((lead.z+1500)/f.length)%1; e.fl.known=nil; e.fl.quiet[1]=false
  F.tick(e,f,1/60)
  for i=2,n do if (e.commands[i].towPush or 0)>0 then
   if f.cars[i].lap<=lapsAtGreen[i]+1 then first=first+1 else second=second+1 end
  end end
  if lead.z-z0>=f.length+2000 then break end
 end
 return first,second,e
end
-- Départ arrêté après le tour de formation (scène de tests/review164b.lua) : rend le moteur à l'extinction des feux.
local function standingRace()
 local C=require('src/config'); local U=require('src/util')
 local function slotZ(k) return -(K.gridFirst+(k-1)*K.gridPitch) end
 local function place(i) return i==2 and 1 or i==3 and 2 or i==1 and 3 or i end
 local e,f=F.scene('C',4); e.log=U.newLog(4000,K.logRate,K.logDedup); C.preset('Course','C',e.profiles.C)
 e.profiles.C.raceStart='formation'; e.profiles.C.startRealism=false; f.length=1200
 for i=1,4 do f.cars[i].position=place(i); F.place(f,i,slotZ(place(i)),0) end
 E.changed(e); e.gridCaps=true; F.tick(e,f,1/60)
 f.started=false; F.tick(e,f,1/60)
 f.started=true; F.tick(e,f,1/60)
 local t=e.incidents
 for i=1,f.count do local a=f.cars[i]; if not a.pit and not a.frozen then a.kmh=a.own or 100; a.speed=a.kmh/3.6 end end
 local grid=false
 for _=1,90*60 do
  if t.standing=='grid' then grid=true; break end
  for i=1,f.count do local a=f.cars[i]; if not a.frozen and not a.pit then a.z=a.z+a.speed/60; a.spline=(a.z/f.length)%1 end end
  F.tick(e,f,1/60)
 end
 assert(grid,'scene: grid called after the formation lap')
 assert(e.lapBase==nil,'scene: no lap base before the launch')
 for i=1,f.count do f.cars[i].frozen=false; local k=e.grid.slotOf[i]; if k>0 then F.place(f,i,slotZ(k),0) end end
 for _=1,240 do if t.standing=='lights' then break end; F.tick(e,f,0.5) end
 assert(t.standing=='lights','scene: lights on')
 for _=1,60*90 do if t.standing=='go' then break end; F.tick(e,f,1/60) end
 assert(t.standing=='go','scene: lights out')
 return e,f
end
tests.LOCK_TOW_FORMATION_LAP_208=function()
 -- Départ lancé : aucune poussée au premier tour de course, poussée de nouveau au second.
 local first,second=rollingRace()
 assert(first==0,'rolling start after the formation lap: push on the first racing lap ('..first..' frames)')
 assert(second>0,'second racing lap: push again ('..second..')')
 -- Départ arrêté : base posée à l'extinction des feux (voitures sur la grille, avant la ligne : AC comptera le tour de
 -- formation en la franchissant).
 local e,f=standingRace()
 assert(e.lapBase,'standing start after the formation lap: lap base taken at lights out')
 for i=1,f.count do assert(e.lapBase[i]==1,'car '..i..': base 1 ('..tostring(e.lapBase[i])..')') end
 -- Règles : premier tour de course (compteur = base) : ni poussée ni défense ; tour suivant : les deux.
 local cars=4 -- scènes à z = 3 tours + 1000 m : compteur d'AC 4
 local pushFirst=tow({steps=40,lapBase={cars,cars,cars}})
 local pushNext=tow({steps=40,lapBase={cars-1,cars-1,cars-1}})
 assert(pushFirst[40]==0,'tow push: none on the first racing lap')
 assert(pushNext[40]>0,'tow push: on the next lap')
 local openFirst=defend(nil,nil,{cars,cars,cars})
 local openNext=defend(nil,nil,{cars-1,cars-1,cars-1})
 assert(not openFirst,'defender caution: none on the first racing lap')
 assert(openNext,'defender caution: on the next lap')
end

-- Relecteur B : un épisode commencé au-dessus de K.duelDefSpeed km/h est tenu jusqu'à la fin du freinage, même plus lent
-- (avant : coupé vers 78 km/h dans une épingle, en plein freinage, voiture toujours à côté). Freinage 0,95, vitesse de
-- 250 à 60 km/h (2,5 km/h par image), voiture 6 m derrière, 4,2 m de côté.
tests.LOCK_DUEL_DEFEND_BRAKING_END_208=function()
 local function run(on)
  local was=K.duelDefend; K.duelDefend=on
  local ok,res=pcall(function()
   local e,f=F.scene('C',3)
   e.g.offsetSign=1; e.g.sideSign=1; E.changed(e)
   for i=1,f.count do f.cars[i].sideDot=1 end
   local z=3*f.length+1000
   F.place(f,1,z-5000,100); f.started=true; F.tick(e,f,30)
   for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
   local kmh=250; local trace={}
   local function put()
    F.place(f,1,z-5000,100); F.place(f,3,z,kmh,0); F.place(f,2,z-2,kmh,4.2)
    f.cars[3].brake=0.95; f.cars[2].brake=0.95; f.cars[2].yawRate=0; f.cars[3].yawRate=0
    e.fl.known=nil; e.fl.blind=nil; e.fl.count=0
   end
   put(); F.tick(e,f,0.3)
   for k=1,120 do put(); F.tick(e,f,1/60); trace[k]={kmh=kmh,open=e.time<(e.states[3].duelDefUntil or 0),caution=e.commands[3].caution}; kmh=math.max(60,kmh-2.5) end
   return trace
  end)
  K.duelDefend=was; assert(ok,res)
  return res
 end
 local tr,ref=run(true),run(false)
 -- 2.0.8-test2h14 (K.duelDefBehind 8 -> 3 m, décision du pilote du 7 décembre ; verrou adapté avec son accord du même
 -- jour, « ok go ») : voiture qui chevauche (2 m derrière) : la prudence du côte à côte s'ajoute déjà sans la règle
 -- (référence 1,61, règle 1,63) : fenêtre ouverte et prudence au-dessus de la référence (avant : au moins +0,1, à 6 m).
 assert(tr[40].open and tr[40].caution>ref[40].caution,'scene: window open at speed ('..tostring(tr[40].open)..', '..tr[40].caution..' vs '..ref[40].caution..')')
 assert(tr[120].kmh<K.duelDefSpeed and tr[120].open,'60 km/h, still braking with the car alongside: window kept')
 assert(tr[120].caution>ref[120].caution,'60 km/h: caution still raised ('..tr[120].caution..' vs '..ref[120].caution..')')
 -- Un épisode ne commence jamais sous K.duelDefSpeed (LOCK_DUEL_DEFEND_208, 90 km/h) : inchangé.
end

-- Relecteur D (constat 3) : conditions de la poussée promises par LOCK_APP_TOW_208 sans test. Jamais sous neutralisation
-- (voiture de sécurité, FCY), sous drapeau rouge ni pendant la phase de départ ; la poussée gardée au déboîtement est
-- coupée elle aussi dès la neutralisation ou le drapeau rouge (témoin : gardée sans drapeau). Neutralisation et drapeau
-- rouge posés après la mise à jour des incidents de chaque image (src/incidents.lua M.update), comme dans la course.
local function flagged(o,key,from)
 local I=require('src/incidents'); local up=I.update
 local k=0
 I.update=function(t,...) local r={up(t,...)}; if k>=(from or 0) then t[key]=true end; return unpack(r) end
 local each=o.each
 o.each=function(e,f,kk) k=kk; if each then each(e,f,kk) end end
 local ok,res=pcall(tow,o)
 I.update=up; assert(ok,res)
 return res
end
tests.LOCK_TOW_PUSH_FLAGS_208=function()
 local seen=tow({steps=40}); assert(seen[40]>0,'scene: push')
 seen=flagged({steps=40},'neutral'); assert(seen[40]==0,'neutralisation: no push')
 seen=flagged({steps=40},'red'); assert(seen[40]==0,'red flag: no push')
 seen=tow({steps=40,setup=function(e,f,p) p.startDelay=2; p.startRelax=25 end,each=function(e) e.startedAt=e.time-1 end}); assert(seen[40]==0,'start phase: no push')
 seen=tow({steps=60,x=function(k) return k>40 and 3 or 0 end})
 assert(seen[40]>0 and seen[42]>0,'witness: pull-out without a flag: held')
 seen=flagged({steps=60,x=function(k) return k>40 and 3 or 0 end},'neutral',41)
 assert(seen[40]>0 and seen[42]==0,'pull-out under neutralisation: hold cut')
 seen=flagged({steps=60,x=function(k) return k>40 and 3 or 0 end},'red',41)
 assert(seen[40]>0 and seen[42]==0,'pull-out under a red flag: hold cut')
end


-- Relecteur L (tour 6, aucun défaut trouvé) : deux sondes gardées en tests simples (pas de comportement changé).
-- Tâche physique orpheline après un rechargement de l'app : arrêtée sans pousser (APP_TOW_WORKER_ORPHAN_208) ; tâche
-- qui échoue tout de suite (rappel appelé dans startPhysicsWorker) : une ligne WARN, forces remises à 0
-- (APP_TOW_START_FAIL_208).
local SI={key=function(k) return {kind='key',k=k} end,int32=function() return {kind='int'} end,float=function() return {kind='float'} end,array=function(t,n) return {kind='array',n=n} end}
local function struct()
 local ffi=require('ffi')
 return ffi.new(ffi.typeof('struct { int32_t instance, beat, count; float fx[64]; float fz[64]; int32_t steps; float impulse; }'))
end
local function loadWorker(shared,input,useGlobal)
 local forces,terminated={},{n=0}
 local env={math=math,ac={StructItem=SI,connect=function() return shared end,getCar=function() return {mass=1000} end},
  physics={addForce=function(i,pos,posLocal,force,forceLocal) forces[#forces+1]={i=i,x=force.x,z=force.z} end},
  script={},vec3=function() return {x=0,y=0,z=0} end}
 if useGlobal then env.worker={terminate=function() terminated.n=terminated.n+1 end}; env.__input=input
 else env.worker={input=input,terminate=function() terminated.n=terminated.n+1 end} end
 local chunk=assert(loadfile(assert(package.searchpath('AdvancedIA_tow',package.path)))); setfenv(chunk,env); chunk()
 return env,forces,terminated
end
local function withCsp(shared,startFn,fn)
 local saved={ac.connect,ac.StructItem,physics.startPhysicsWorker,ac.getCar}
 local ok,err=pcall(function()
  ac.StructItem=SI; ac.connect=function() return shared end; physics.startPhysicsWorker=startFn
  ac.getCar=function() return {mass=1000} end
  fn()
 end)
 ac.connect,ac.StructItem,physics.startPhysicsWorker,ac.getCar=saved[1],saved[2],saved[3],saved[4]
 assert(ok,err)
end
-- Reload while the old worker is still alive: the orphan never pushes again and terminates.
tests.APP_TOW_WORKER_ORPHAN_208=function()
 local shared=struct(); shared.instance=7; shared.beat=1; shared.count=3; shared.fz[2]=350
 local env,forces,term=loadWorker(shared,7)
 env.script.update(1/333); assert(#forces==1,'scene: orphan pushing')
 withCsp(shared,function() end,function()
  local t=TowPush.new(); assert(TowPush.claim(t))
  shared.fz[2]=350; shared.beat=shared.beat+1 -- forces written again by the new load before the orphan's next step
  forces[1]=nil
  env.script.update(1/333)
  assert(#forces==0 and term.n==1,'orphan terminated without pushing ('..#forces..' forces, '..term.n..' terminate)')
 end)
end
-- Worker that fails at once (callback called inside startPhysicsWorker): one WARN, forces cleared at the next frame,
-- never restarted, no unavailable line.
tests.APP_TOW_START_FAIL_208=function()
 local shared=struct()
 withCsp(shared,function(name,inst,cb) cb('cannot load '..name) end,function()
  local t=TowPush.new(); assert(TowPush.claim(t))
  local e,f=F.scene('C',3); F.tick(e,f,1/60)
  for i=1,3 do f.cars[i].index=i-1; f.cars[i].lx=0; f.cars[i].lz=1 end
  local cmd=e.commands[3]; cmd.active=true; cmd.towPush=K.towPushAccel; f.cars[3].control=true; f.cars[3].player=false; f.cars[3].pit=false; f.cars[3].safetyCar=false; f.cars[3].valid=true
  local lines={}; local log=function(l,m) lines[#lines+1]=l..' '..m end
  for _=1,5 do TowPush.write(t,f,e.commands,{},1/60,true,log) end
  assert(t.state=='failed' and shared.instance==0 and shared.fz[2]==0,'failed, cleared ('..t.state..', fz '..shared.fz[2]..')')
  local warns=0; for _,l in ipairs(lines) do if l:find('WARN',1,true) then warns=warns+1 end end
  assert(warns==1 and lines[#lines]=='WARN aspiration de l app: tache physique arretee: cannot load AdvancedIA_tow','one WARN line: '..table.concat(lines,' / '))
 end)
end
return tests
