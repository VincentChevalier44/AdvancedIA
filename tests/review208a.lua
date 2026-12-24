-- 2.0.8 (chantier des attaques, replays des deux courses de Spa du 5 décembre 2026, Beta 2.0.7.1 : tentatives tenues 30 s
-- et plus, une réussie après 99 s ; le compteur des vrais dépassements de l'app ne regardait que les 20 s après le début
-- de la tentative ; décision du pilote du 5 décembre, questionnaire : extension gardée, l'aspiration x2 retirée après
-- l'essai en jeu, sans effet sur les IA). Chargé par tests/extended.lua. Noms LOCK_*_208 (tests/LOCKS.md).
-- 2.0.8-test2 (aspiration faite par l'app, décision du pilote du 5 décembre : entre IA, modérée) : LOCK_APP_TOW_208,
-- APP_TOW_WORKER_208, APP_TOW_LAYOUT_208, K_208A ; LOCK_TOW_CSP_STRUCT_208 (essai du 5 décembre, structure de CSP en cdata).
-- Essai du 5 décembre au soir (décisions du pilote) : LOCK_TOW_PUSH_GATE_208 (poussée et coup de pouce décidés par le
-- point de freinage connu), LOCK_DUEL_DEFEND_208 et K_208B (prudence du défenseur au freinage).
local F=require('tests/fixture')
local E=require('src/engine')
local Snapshot=require('src/snapshot')
local TowPush=require('src/towpush')
local J=require('src/journal')
local K=require('src/config').K
local tests={}

-- Scène du verrou du coup de pouce (tests/review202f.lua) : meneur à 250 km/h (IA 2, ou le joueur), suiveur IA 3 à gap m
-- derrière, x m de côté ; carte des lignes droites : ahead m avant le freinage partout. Rend la poussée demandée à
-- chaque image (cmd.towPush de l'IA 3).
local function tow(gap,x,opts)
 opts=opts or {}
 local e,f=F.scene(opts.profile or 'C',3); local p=e.profiles[opts.profile or 'C']
 if opts.safetyCar then e.g.safetyCarModel=f.cars[opts.player and 1 or 2].id end
 if opts.care~=nil then p.firstLapCare=opts.care end
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.defenseEnabled=false; p.startDelay=0; p.startRelax=0
 p.towBreakEnabled=false; p.slipstreamEnabled=false
 E.changed(e)
 local saved=Snapshot.turnAhead; Snapshot.turnAhead=function() return 0 end
 local lead=opts.player and 1 or 2; local other=opts.player and 2 or 1
 local cmd=e.commands[3]; local seen={}
 local ok,err=pcall(function()
  local z=(opts.z or 3*f.length+1000)
  local function put(k)
   local g=type(gap)=='function' and gap(k) or gap; local xx=type(x)=='function' and x(k) or x
   F.place(f,other,z-5000,100); F.place(f,lead,z,250); F.place(f,3,z-g-4.4,250,xx)
   f.cars[lead].brake=opts.leadBrake and opts.leadBrake(k) or 0; f.cars[3].brake=opts.ownBrake and opts.ownBrake(k) or 0
  end
  put(0); F.tick(e,f,1/60)
  local m=e.aero; assert(m and m.bins>0,'aero map')
  local r=math.floor((opts.mapAhead or opts.ahead or 400)*m.bins/f.length+0.5)
 -- Point de freinage connu (src/firstlap.lua, M.nextPoint) opts.ahead m devant l'IA 3 ; opts.noPoint : aucun point.
 local bp=(f.cars[3].spline+(opts.ahead or 400)/f.length)%1
 local function seed() local fl=e.fl; fl.known=nil; fl.blind=nil; if opts.noPoint then fl.count=0 else fl.count=1; fl.points[1]=bp end end
  for b=1,m.bins do m.seen[b]=K.towMapSeen; m.st[b]=1; m.run[b]=r end
  m.at=e.time
  for k=1,(opts.steps or 40) do
   put(k); local s=e.states[3]; s.state=opts.state or 'DRIVE'; s.nextPerception=0; m.at=e.time; seed()
   if opts.each then opts.each(e,f,k) end
   F.tick(e,f,1/60); seen[k]=cmd.towPush or 0
  end
 end)
 Snapshot.turnAhead=saved
 assert(ok,err)
 return seen,e,f
end
local function last(seen) return seen[#seen] end

-- Poussée de l'aspiration faite par l'app : derrière une IA, en ligne droite, en course, hors premier tour ; pleine
-- jusqu'à K.towPushFull m, nulle à K.towBoostRange m ; jamais derrière le joueur ni la voiture de sécurité, ni au
-- freinage (le sien ou celui de la voiture devant), ni avant la fin de la ligne droite, ni sous drapeau ; gardée pendant
-- une attaque poussée (le coup de pouce de niveau, lui, s'efface) ; gardée K.towPushHold s au déboîtement.
tests.LOCK_APP_TOW_208=function()
 local eps=1e-9
 local seen,e=tow(10,0)
 assert(math.abs(last(seen)-K.towPushAccel)<eps,'10 m aligned behind an AI: full push ('..last(seen)..')')
 assert((e.stats.towBoost or 0)>0,'same scene: level boost too (shared conditions)')
 -- 2.0.8-test2h15 (décision du pilote du 7 décembre, « Pleine à 25 m, nulle à 45 m » ; adapté avec son accord) : pleine à
 -- 22,5 m (avant : moitié), moitié à 35 m (avant : nulle), nulle à 50 m.
 -- 2.0.8-test2h18 (décision du pilote du 7 décembre, « Intermédiaire : pleine à 20 m, nulle à 35 m ») : pleine à 18 m,
 -- moitié à 27,5 m, nulle à 40 m.
 seen=tow(18,0); assert(math.abs(last(seen)-K.towPushAccel)<1e-6,'18 m: full push ('..last(seen)..')')
 seen=tow(27.5,0); assert(math.abs(last(seen)-K.towPushAccel*0.5)<1e-6,'27.5 m: half push ('..last(seen)..')')
 seen=tow(40,0); assert(last(seen)==0,'40 m: no push')
 -- 2.0.8-test2h16 (décision du pilote du 7 décembre, « Couper plus tôt avant le freinage ») : collée dans l'axe, sous
 -- K.towPushMin m : plus de poussée (contrôle ajouté).
 seen=tow(4,0); assert(last(seen)==0,'4 m in line: no push (K.towPushMin)')
 seen=tow(10,0,{profile='P'}); assert(last(seen)==0,'practice: no push (races only)')
 -- Premier tour (compteur d'AC des tours terminés à 0), premier tour attentif décoché (défaut depuis la 2.0.6) : aucune
 -- poussée ; plus tard, même réglage : poussée.
 seen=tow(10,0,{care=false,z=-2000}); assert(last(seen)==0,'lap 1, careful first lap off: no push')
 seen=tow(10,0,{care=false}); assert(last(seen)>0,'later lap, careful first lap off: push')
 -- 2.2.0 (décision du pilote du 22 décembre, questionnaire) : au premier tour aussi, une fois le premier virage passé.
 do -- Course du 22 décembre à 16 h : virage pas encore appris au premier tour, freinage annoncé à 1 100 m : lu sur le tracé.
  local Snapshot=require('src/snapshot'); local real=Snapshot.turnInfo; local shape
  Snapshot.turnInfo=function() return shape() end
  local function first() return last((tow(10,0,{care=false,z=-2000,each=function(e2) e2.states[3].towCornered=true end}))) end
  local fine,why=pcall(function()
   shape=function() return 0,nil,0,nil,0 end; assert(first()>0,'lap 1 after the first corner, straight ahead: push')
   assert(last((tow(10,0,{care=false,z=-2000})))==0,'lap 1, clear straight ahead but first corner not passed yet: no push')
   shape=function() return 1,190,1.2,180,0 end; assert(first()==0,'lap 1, corner 180 m ahead, not learned yet: no push')
   shape=function() return 1,190,0.1,180,0 end; assert(first()>0,'lap 1, slight bend: push')
   shape=function() return 0,nil,0 end; assert(first()==0,'lap 1, unreadable track: no push')
  end); Snapshot.turnInfo=real; assert(fine,why)
 end
 seen=tow(10,0,{player=true}); assert(last(seen)==0,'behind the player: no push (pilot decision)')
 seen=tow(10,0,{safetyCar=true}); assert(last(seen)==0,'behind the Safety Car: no push')
 seen=tow(10,0,{leadBrake=function() return 0.6 end}); assert(last(seen)==0,'car ahead braking: no push')
 seen=tow(10,0,{ownBrake=function() return 0.6 end}); assert(last(seen)==0,'follower braking: no push')
 seen=tow(10,0,{ahead=100}); assert(last(seen)==0,'100 m before braking: no push')
 -- Drapeau jaune de l'IA (src/incidents.lua, M.cap) : aucune poussée.
 local Inc=require('src/incidents'); local cap=Inc.cap
 Inc.cap=function(...) local c=cap(...); return c,true end
 local okY,errY=pcall(function() seen=tow(10,0) end); Inc.cap=cap; assert(okY,errY)
 assert(last(seen)==0,'under yellow: no push')
 seen=tow(10,2.5); assert(last(seen)==0,'2.5 m aside from the start: no push')
 -- Attaque poussée : le coup de pouce de niveau s'efface, la poussée reste.
 local seenP,eP=tow(10,0,{each=function(e2) local s=e2.states[3]; s.pushFor=7; s.passStartAt=7; s.pushAt=e2.time end})
 assert(math.abs(last(seenP)-K.towPushAccel)<eps,'push attack: push kept')
 assert((eP.stats.towBoost or 0)==0,'push attack: level boost off (unchanged)')
 -- Déboîtement à l'image 40 (3 m de côté) : poussée gardée K.towPushHold s, puis coupée ; coupée aussitôt au freinage.
 local hold=K.towPushHold*60
 seen=tow(10,function(k) return k>40 and 3 or 0 end,{steps=40+hold+20})
 assert(seen[40]>0 and seen[41]>0 and seen[40+hold-5]>0,'pull-out: push held')
 assert(seen[40+hold+10]==0,'pull-out: push released after the hold')
 seen=tow(10,function(k) return k>40 and 3 or 0 end,{steps=50,ownBrake=function(k) return k>42 and 0.6 or 0 end})
 assert(seen[41]>0 and seen[44]==0,'pull-out then braking: push cut at once')
 seen=tow(10,function(k) return k>40 and 3 or 0 end,{steps=50,leadBrake=function(k) return k>42 and 0.6 or 0 end})
 assert(seen[41]>0 and seen[44]==0,'pull-out then the car ahead brakes: push cut at once')
 -- Écriture : force = masse × accélération, vers l'avant de la voiture, à l'horizontale ; rien pour le joueur.
 local SI={key=function(k) return {kind='key',k=k} end,int32=function() return {kind='int'} end,float=function() return {kind='float'} end,array=function(t,n) return {kind='array',n=n} end}
 local saved={ac.connect,ac.StructItem,physics.startPhysicsWorker,ac.getCar}
 local shared,started,okW,errW
 okW,errW=pcall(function()
  ac.StructItem=SI
  ac.connect=function(layout) assert(layout.key.k==TowPush.key); shared={instance=0,beat=0,count=0,steps=0,impulse=0,fx={},fz={}}; return shared end
  physics.startPhysicsWorker=function(name,inst,cb) started={name=name,inst=inst,cb=cb} end
  ac.getCar=function(i) return {mass=i==2 and 800 or nil} end
  local t=TowPush.new(); assert(TowPush.claim(t) and shared.instance==0,'claimed: instance 0')
  local _,e2,f2=tow(10,0)
  f2.cars[3].lx=0.6; f2.cars[3].lz=0.8; f2.cars[3].index=2; f2.cars[2].index=1; f2.cars[1].index=0
  local lines={}
  local st={}
  TowPush.write(t,f2,e2.commands,st,1/60,true,function(l,m) lines[#lines+1]=l..' '..m end)
  assert(started and started.name=='AdvancedIA_tow' and started.inst==shared.instance and shared.instance~=0,'worker started with a fresh instance key')
  local f=800*K.towPushAccel
  assert(math.abs(shared.fx[2]-f*0.6)<1e-6 and math.abs(shared.fz[2]-f*0.8)<1e-6,'force = mass x accel, forward')
  assert(shared.fx[0]==0 and shared.fz[0]==0 and shared.fx[1]==0,'no force on the player nor the leader')
  assert(shared.count==3 and shared.beat==1,'count and heartbeat')
  assert(#lines==1 and lines[1]:find('aspiration de l app: tache physique lancee',1,true),'start logged')
  assert(st.towPushCars==1 and st.towPush>0 and math.abs(st.towPushExpect-f/60)<1e-6,'minute counters')
  -- Voiture du joueur conduite par l'IA d'AC (Ctrl+C) et commande forcée : jamais poussée.
  local pc,pcmd=f2.cars[1],e2.commands[1]; local c0,a0,t0=pc.control,pcmd.active,pcmd.towPush
  pc.control=true; pcmd.active=true; pcmd.towPush=K.towPushAccel
  TowPush.write(t,f2,e2.commands,{},1/60,true,nil)
  pc.control,pcmd.active,pcmd.towPush=c0,a0,t0
  assert(shared.fx[0]==0 and shared.fz[0]==0,'player car never pushed')
  st.towPushSteps=nil; st.towPushImpulse=nil; t.lastSteps=shared.steps; t.lastImpulse=shared.impulse
  -- Preuve de la tâche : pas et impulsion renvoyés, comptés à la minute.
  shared.steps=shared.steps+5; shared.impulse=shared.impulse+12
  TowPush.write(t,f2,e2.commands,st,1/60,true,nil)
  assert(st.towPushSteps==5 and math.abs(st.towPushImpulse-12)<1e-9,'worker proof counted')
  -- Hors course gérée : forces à 0, pas de battement.
  local beat=shared.beat
  TowPush.write(t,f2,e2.commands,st,1/60,false,nil)
  assert(shared.fx[2]==0 and shared.fz[2]==0 and shared.beat==beat,'not wanted: forces cleared, no heartbeat')
  -- Tâche arrêtée par CSP (erreur) : forces à 0, plus de relance, ligne au journal.
  TowPush.write(t,f2,e2.commands,st,1/60,true,nil)
  started.cb('boom'); lines={}
  TowPush.write(t,f2,e2.commands,st,1/60,true,function(l,m) lines[#lines+1]=l..' '..m end)
  assert(t.state=='failed' and shared.fx[2]==0 and shared.instance==0 and lines[1]=='WARN aspiration de l app: tache physique arretee: boom','worker error handled')
  -- Arrêt de l'app : clé d'instance 0 (la tâche s'arrête).
  local t2=TowPush.new(); TowPush.claim(t2); TowPush.write(t2,f2,e2.commands,{},1/60,true,nil)
  assert(shared.instance~=0); TowPush.stop(t2); assert(shared.instance==0 and shared.fx[2]==0,'stop: instance 0, forces cleared')
  -- CSP sans tâche physique : une ligne, rien écrit.
  physics.startPhysicsWorker=nil; local t3=TowPush.new(); TowPush.claim(t3); lines={}
  TowPush.write(t3,f2,e2.commands,{},1/60,true,function(l,m) lines[#lines+1]=l..' '..m end)
  TowPush.write(t3,f2,e2.commands,{},1/60,true,function(l,m) lines[#lines+1]=l..' '..m end)
  assert(#lines==1 and lines[1]=='WARN aspiration de l app indisponible: physics.startPhysicsWorker absent' and shared.fx[2]==0,'old CSP: one line, nothing pushed')
 end)
 ac.connect,ac.StructItem,physics.startPhysicsWorker,ac.getCar=saved[1],saved[2],saved[3],saved[4]
 assert(okW,errW)
end

-- Verrou tiré du journal de l'essai du 5 décembre au soir (Spa, 2.0.8-test2b, tâche physique en marche) : poussée
-- demandée 12,4 s sur toute la course (1,8 + 3,0 + 0,7 + 5,7 + 1,2 s). Pourtant, la course précédente comptait environ
-- 180 s de suivi aligné à 5-25 m en ligne droite (replay). La carte des lignes droites se morcelle sur Kemmel
-- (accélération latérale mesurée au replay : 42 à 51 % des passages seulement sous 1 m/s² à 1 950-2 050 m et à
-- 2 150-2 200 m) et ne laissait presque jamais 150 m devant. Le prochain point de freinage connu décide.
tests.LOCK_TOW_PUSH_GATE_208=function()
 local seen,e=tow(10,0,{mapAhead=50,ahead=400})
 assert(last(seen)>0,'fragmented straight map, braking point 400 m ahead: push')
 assert((e.stats.towBoost or 0)>0,'fragmented straight map, braking point 400 m ahead: level boost too (pilot, 5 Dec)')
 local _,e2=tow(10,0,{mapAhead=400,ahead=100})
 assert((e2.stats.towBoost or 0)==0,'braking point 100 m ahead: no level boost, whatever the map')
 seen=tow(10,0,{mapAhead=400,ahead=100})
 assert(last(seen)==0,'braking point 100 m ahead: no push, whatever the map')
 seen=tow(10,0,{noPoint=true})
 assert(last(seen)==0,'no known braking point: no push')
end

-- Tâche physique (AdvancedIA_tow.lua) exécutée sur une fausse structure : force appliquée vers l'avant, plafonnée à 1 m/s²
-- × masse ; rien sans battement de l'app au-delà de 100 pas ; arrêt quand la clé d'instance change.
tests.APP_TOW_WORKER_208=function()
 local shared={instance=7,beat=1,count=3,steps=0,impulse=0,fx={[0]=0,0,0},fz={[0]=0,0,0}}
 local forces,terminated={},false
 local V={}; V.__index=V
 local function v3(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
 local env={math=math,ac={StructItem={key=function() end,int32=function() end,float=function() end,array=function() end},connect=function() return shared end,getCar=function(i) return {mass=i==2 and 800 or 0} end},
  physics={addForce=function(i,pos,posLocal,force,forceLocal) assert(pos.x==0 and pos.y==0 and pos.z==0 and posLocal==true and forceLocal==false); forces[#forces+1]={i=i,x=force.x,y=force.y,z=force.z} end},
  worker={input=7,terminate=function() terminated=true end},script={},vec3=v3}
 local chunk=assert(loadfile(assert(package.searchpath('AdvancedIA_tow',package.path)))); setfenv(chunk,env); chunk()
 shared.fx[2]=0; shared.fz[2]=280
 env.script.update(0.003)
 assert(#forces==1 and forces[1].i==2 and forces[1].z==280 and forces[1].y==0,'force applied forward')
 assert(shared.steps==1 and math.abs(shared.impulse-280*0.003)<1e-9,'proof written back')
 -- Plafond : 5000 N demandés pour 800 kg -> 800 N ; masse inconnue -> 1000 N.
 forces={}; shared.fz[2]=5000; shared.beat=2; env.script.update(0.003)
 assert(math.abs(forces[1].z-800)<1e-9,'capped at 1 m/s2 x mass')
 forces={}; shared.fz[2]=0; shared.fz[1]=5000; shared.beat=3; env.script.update(0.003)
 assert(#forces==1 and forces[1].i==1 and math.abs(forces[1].z-1000)<1e-9,'unknown mass: 1000 kg')
 -- Battement figé : 100 pas encore, puis plus rien.
 forces={}; for _=1,150 do env.script.update(0.003) end
 assert(#forces==100,'no heartbeat: stops after 100 steps ('..#forces..')')
 shared.beat=4; forces={}; env.script.update(0.003); assert(#forces==1,'heartbeat back: applies again')
 -- Nouvelle clé d'instance : arrêt, rien appliqué.
 forces={}; shared.instance=8; env.script.update(0.003)
 assert(terminated and #forces==0,'instance changed: terminated')
end

-- Verrou tiré du journal de l'essai du 5 décembre (Spa, 2.0.8-test2), à 712 s :
-- « aspiration de l app indisponible: cdata<struct 4424 *>: 0xff… ».
-- CSP rend la structure partagée en cdata (FFI), et non en table. La reprise la refusait : rien n'a été poussé de toute
-- la course. Ici, une vraie structure FFI de même forme est partagée par l'app et par la tâche physique.
tests.LOCK_TOW_CSP_STRUCT_208=function()
 local okF,ffi=pcall(require,'ffi'); assert(okF,'LuaJIT FFI needed')
 local shared=ffi.new(ffi.typeof('struct { int32_t instance, beat, count; float fx[64]; float fz[64]; int32_t steps; float impulse; }'))
 assert(type(shared)=='cdata')
 local SI={key=function(k) return {kind='key',k=k} end,int32=function() return {kind='int'} end,float=function() return {kind='float'} end,array=function(t,n) return {kind='array',n=n} end}
 local saved={ac.connect,ac.StructItem,physics.startPhysicsWorker,ac.getCar}
 local started
 local okW,errW=pcall(function()
  ac.StructItem=SI; ac.connect=function() return shared end
  physics.startPhysicsWorker=function(name,inst,cb) started={name=name,inst=inst,cb=cb} end
  ac.getCar=function(i) return {mass=i==2 and 800 or nil} end
  local t=TowPush.new(); assert(TowPush.claim(t),'CSP struct (cdata) accepted'); assert(t.state=='idle' and t.data==shared,'claimed')
  local _,e2,f2=tow(10,0)
  f2.cars[3].lx=0; f2.cars[3].lz=1; f2.cars[3].index=2; f2.cars[2].index=1; f2.cars[1].index=0
  local lines,st={},{}
  TowPush.write(t,f2,e2.commands,st,1/60,true,function(l,m) lines[#lines+1]=l..' '..m end)
  assert(t.state=='running' and started and started.inst==shared.instance and shared.beat==1,'worker started on the CSP struct')
  assert(#lines==1 and lines[1]:find('tache physique lancee',1,true),'start logged, no unavailable line')
  local f=800*K.towPushAccel
  assert(math.abs(shared.fz[2]-f)<1e-3 and shared.fx[2]==0 and shared.count==3,'force written in the CSP struct')
  -- La tâche physique lit la même structure et pousse.
  local forces={}
  local env={math=math,ac={StructItem=SI,connect=function() return shared end,getCar=function() return {mass=800} end},
   physics={addForce=function(i,pos,posLocal,force,forceLocal) forces[#forces+1]={i=i,z=force.z} end},
   worker={input=started.inst,terminate=function() end},script={},vec3=function() return {x=0,y=0,z=0} end}
  local chunk=assert(loadfile(assert(package.searchpath('AdvancedIA_tow',package.path)))); setfenv(chunk,env); chunk()
  for _=1,10 do env.script.update(1/333) end
  assert(#forces==10 and forces[1].i==2 and math.abs(forces[1].z-f)<1e-3,'worker pushes from the CSP struct')
  TowPush.write(t,f2,e2.commands,st,1/60,true,nil)
  assert(st.towPushSteps==10 and math.abs(st.towPushImpulse-f*10/333)<1e-2,'proof counted from the CSP struct')
 end)
 ac.connect,ac.StructItem,physics.startPhysicsWorker,ac.getCar=saved[1],saved[2],saved[3],saved[4]
 assert(okW,errW)
end

-- Structure partagée identique des deux côtés (app et tâche physique) : mêmes champs, mêmes types, même taille des
-- tableaux, clé propre (pas celle du pont des apps compagnes).
tests.APP_TOW_LAYOUT_208=function()
 local SI={key=function(k) return {kind='key',k=k} end,int32=function() return {kind='int32'} end,float=function() return {kind='float'} end,array=function(e,n) return {kind='array',e=e.kind,n=n} end}
 local function shape(layout) local t={}; for name,f in pairs(layout) do t[#t+1]=name..':'..f.kind..':'..tostring(f.e or '')..':'..tostring(f.n or '')..':'..tostring(f.k or '') end; table.sort(t); return table.concat(t,',') end
 local fake={instance=0,beat=0,count=0,steps=0,impulse=0,fx={},fz={}}
 local fromWorker,fromApp
 local env={math=math,ac={StructItem=SI,connect=function(l) fromWorker=shape(l); return fake end,getCar=function() return nil end},physics={addForce=function() end},worker={input=1,terminate=function() end},script={},vec3=function() return {} end}
 local chunk=assert(loadfile(assert(package.searchpath('AdvancedIA_tow',package.path)))); setfenv(chunk,env); chunk()
 local saved={ac.connect,ac.StructItem,physics.startPhysicsWorker}
 local ok,err=pcall(function()
  ac.StructItem=SI; ac.connect=function(l) fromApp=shape(l); return fake end; physics.startPhysicsWorker=function() end
  assert(TowPush.claim(TowPush.new()))
 end)
 ac.connect,ac.StructItem,physics.startPhysicsWorker=saved[1],saved[2],saved[3]
 assert(ok,err)
 assert(fromWorker and fromWorker==fromApp,'same layout in the app and the worker: '..tostring(fromWorker)..' / '..tostring(fromApp))
 assert(fromApp:find('key:key:::AdvancedIA.TowPush.v1',1,true) and TowPush.key=='AdvancedIA.TowPush.v1' and TowPush.worker=='AdvancedIA_tow')
end

tests.K_208A=function()
 assert(K.towPushAccel==0.7 and K.towPushFull==20 and K.towPushRange==35 and K.towPushHold==3 and K.towPushMassDefault==1000) -- 2.0.8-test2h14 : décision du pilote du 7 décembre (avant : 0,35 et 1 s)
 assert(K.towBoostRange==30 and K.towBoostMin==3 and K.towBoostSpeed==200 and K.towBoostEndAhead==250 and K.towLat==1.2)
end

-- Lignes de l'aspiration faite par l'app traduites (fenêtre DIAGNOSTICS).
tests.APP_TOW_ENGLISH_208=function()
 assert(J.english('aspiration de l app: tache physique lancee (0.35 m/s2 au plus, entre IA, en course)')=='app tow: physics task started (0.35 m/s2 at most, between AI, in races)')
 assert(J.english('aspiration de l app indisponible: physics.startPhysicsWorker absent')=='app tow unavailable: physics.startPhysicsWorker absent')
 assert(J.english('aspiration de l app: tache physique arretee: boom')=='app tow: physics task stopped: boom')
 local seg=J.english('resume: x | aspiration de l app : poussee 12.5 s (3 IA), pas appliques 4100, impulsion appliquee 3500 N.s sur 3600 demandes')
 assert(seg:find('app tow: push 12.5 s (3 AI), steps applied 4100, impulse applied 3500 N.s out of 3600 requested',1,true),seg)
end

-- Vrai dépassement compté pour l'app : pendant la tentative sur cette cible, ou dans les K.realPassWindow s après sa fin
-- (replay de Spa du 5 décembre : attaque réussie après 99 s de tentative, jamais comptée : fenêtre de 20 s comptée
-- depuis son début seulement).
tests.LOCK_REAL_PASS_APP_208=function()
 local function pass(state,startedAgo,endedAgo)
  local e,f=F.scene('C',3)
  e.p.overtakeEnabled=false; e.run.overtakeEnabled=false -- aucune nouvelle tentative pendant la scène
  F.place(f,2,0,150,0); F.place(f,3,10,150,0); F.tick(e,f,0.5,true)
  local s=e.states[2]
  assert(s.frontWas==3,'scene: target 10 m ahead remembered')
  local now=e.time
  s.lastPassTarget=3; s.lastPassAt=now-startedAgo; s.lastPassEndAt=endedAgo and now-endedAgo or -math.huge
  if state then s.state=state end
  local before=e.stats.realPassApp or 0
  -- L'attaquant, décalé de 3 m, passe à +40 km/h (moins de 2 s).
  F.place(f,2,f.cars[2].z,190,3); F.tick(e,f,2,true)
  assert(f.cars[2].z>f.cars[3].z,'scene: attacker ahead')
  -- Tentative quittée pendant la scène (dépassements coupés) : fin datée.
  if state=='OVT_HOLD' then assert(s.state~='OVT_HOLD' and s.lastPassEndAt>now,'end of the attempt dated ('..tostring(s.state)..')') end
  return (e.stats.realPass or 0)>0,(e.stats.realPassApp or 0)-before
 end
 -- Tentative toujours en cours après 99 s (dépassement réussi de Spa) : comptée.
 local real,app=pass('OVT_HOLD',99,nil)
 assert(real and app==1,'pass during a 99 s attempt counted for the app ('..app..')')
 -- Tentative finie 5 s avant : comptée.
 real,app=pass('IDLE',60,5)
 assert(real and app==1,'pass 5 s after the end counted ('..app..')')
 -- Tentative finie 30 s avant : pas comptée (dépassement d'AC seul).
 real,app=pass('IDLE',60,30)
 assert(real and app==0,'pass 30 s after the end not counted ('..app..')')
end

-- ---------------------------------------------------------------------------------------------------------------
-- Prudence du défenseur au freinage. Verrou tiré du replay de l'essai du 5 décembre au soir (Spa, AC_051226-193838) :
-- aux Combes, Thunström (sur la trajectoire) avait Salo 6 à 7 m derrière, 4,1 à 4,5 m de côté, pendant tout le
-- freinage : 178 km/h à 2 390 m contre 143 à 171 à ses autres tours, 8,3 m de la trajectoire à 2 450 m, tête-à-queue ;
-- Dolce, Izuno à son niveau (0 à 2 m derrière), 4,2 m de côté : 178 km/h contre 160 à 172, même fin. Décision du
-- pilote du 5 décembre au soir : en course, tour bouclé, l'IA qui freine fort (ou aborde un point de freinage connu) avec
-- une voiture à côté, à son niveau ou derrière, reçoit une prudence relevée jusqu'à la fin du freinage.
-- Scène : IA 3 sur la trajectoire à kmh, IA 2 « back » m derrière (centre à centre) et « lat » m de côté ; les deux
-- freinent (brake) ; point de freinage connu « point » m devant l'IA 3 (option). Rend le moteur.
local function defend(o)
 o=o or {}
 local e,f=F.scene(o.profile or 'C',3)
 e.g.offsetSign=1; e.g.sideSign=1; E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=1 end
 local z=o.z or 3*f.length+1000
 F.place(f,1,z-5000,100); f.started=true; F.tick(e,f,30)
 for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
 local kmh=o.kmh or 250
 local function put()
  F.place(f,1,z-5000,100); F.place(f,3,z,kmh,0)
  -- 2.0.8-test2h14 (décision du pilote du 7 décembre, « Vraiment côte à côte seulement » : K.duelDefBehind 8 -> 3 m) :
  -- voiture à côté 2 m derrière par défaut (avant : 6 m, cas de Thunström, désormais sans prudence).
  if o.alone then F.place(f,2,z-3000,kmh,0) else F.place(f,2,z-(o.back or 2),kmh,o.lat or 4.2) end
  f.cars[3].brake=o.brake or 0.95; f.cars[2].brake=o.brake or 0.95; f.cars[2].yawRate=0; f.cars[3].yawRate=0
  local fl=e.fl; fl.known=nil; fl.blind=nil
  if o.point then fl.count=1; fl.points[1]=((z+o.point)/f.length)%1 else fl.count=0 end
 end
 put(); F.tick(e,f,0.3)
 for _=1,(o.frames or 60) do put(); F.tick(e,f,1/60) end
 return e,f
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function off(o)
 local was=K.duelDefend; K.duelDefend=false
 local ok,res=pcall(function() return (defend(o)) end)
 K.duelDefend=was; assert(ok,res); return res
end
tests.LOCK_DUEL_DEFEND_208=function()
 assert(K.duelDefend==true and K.duelDefCaution>1 and K.duelDefCaution<K.duelConcedeCaution,'constants')
 -- Thunström : voiture 6 m derrière, 4,2 m de côté, gros freinage : prudence relevée, une ligne au journal, compteur.
 local e=defend()
 local s3=e.states[3]; local ref=off()
 assert(e.time<(s3.duelDefUntil or 0),'car alongside behind at heavy braking: defender window open')
 assert(e.commands[3].caution>ref.commands[3].caution+0.05,'defender caution raised ('..e.commands[3].caution..' vs '..ref.commands[3].caution..')')
 assert(count(e,'defense au freinage: ')==1 and (e.stats.duelDefend or 0)==1,'one journal line and one count per episode')
 assert(J.english('defense au freinage: Jörgen Thunström (101%, 69%) freine plus tot, Henri Salo (104%, 76%) a cote (4.2 m de cote, 6 m derriere)')
  =='braking defence: Jörgen Thunström (101%, 69%) brakes earlier, Henri Salo (104%, 76%) alongside (4.2 m aside, 6 m behind)','English line')
 -- Dolce : voiture à son niveau (1 m derrière) : pareil.
 local level=defend({back=1})
 assert(level.time<(level.states[3].duelDefUntil or 0),'car level alongside: defender caution')
 -- Abord d'un point de freinage connu 60 m devant à 250 km/h (moins de K.duelDefLead s), pas encore de frein : pareil.
 local early=defend({brake=0,point=60})
 assert(early.time<(early.states[3].duelDefUntil or 0),'known braking point under K.duelDefLead s ahead: defender caution before the pedal')
 -- Rien ne change : seule ; voiture derrière dans l'axe (sillage, 0,5 m de côté) ; voiture à côté mais devant (c'est
 -- l'autre qui défend) ; trop loin derrière ; pas de freinage ni de point proche ; lente ; hors course ; tour 1.
 local function none(o,why) local x=defend(o); assert(x.time>=(x.states[3].duelDefUntil or 0),why) end
 none({alone=true},'alone: unchanged')
 none({lat=0.5,back=6},'car behind in line (slipstream, 6 m): unchanged')
 -- 2.0.8 (série du 8 décembre) : dans l'axe à moins de K.duelDefBehind m (3 m depuis le 7 décembre) : toujours le sillage.
 none({lat=0.5,back=1},'car right behind in line (1 m): unchanged')
 none({back=-6},'car alongside but ahead: not the defender')
 none({back=12},'car more than K.duelDefBehind m behind: unchanged')
 -- Monza, 7 décembre (201,3 s : « 5.2 m de cote, 6 m derriere », puis accrochage et deux tête-à-queue) : plus de prudence.
 none({back=6,lat=5.2},'car 6 m behind, not overlapping: the defender brakes as usual')
 none({back=4},'car 4 m behind: unchanged')
 none({brake=0},'no braking and no braking point near: unchanged')
 none({brake=0,point=400},'braking point far: unchanged')
 none({kmh=90},'slow (queue): unchanged')
 none({profile='P'},'outside a race: unchanged')
 none({z=-2000},'lap 1: unchanged')
 -- La cession au gros freinage (LOCK_DUEL_CONCEDE_164) passe avant : l'IA 2, sans droit, garde sa prudence ×1,5.
 local s2=e.states[2]
 if e.time<(s2.duelConcedeUntil or 0) then assert(e.commands[2].caution>=e.commands[3].caution-1e-6,'the conceding car keeps the larger caution') end
end
tests.K_208B=function()
 assert(K.duelDefCaution==1.25 and K.duelDefLead==1 and K.duelDefBehind==3 and K.duelDefLat==2 and K.duelDefHold==0.3 and K.duelDefSpeed==120,'constants')
end

return tests
