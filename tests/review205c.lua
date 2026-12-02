-- 2.0.5 c (relecture adversariale du 18 novembre) : verrous des corrections de la relecture. Noms terminés par _205.
-- Chargé par tests/extended.lua. Chaque test échoue sur la version d'avant la relecture et passe après.
--
-- Banc cinématique S du tour de formation, de la grille et des feux (IA qui suivent les limites, retenues et freins de
-- l'app ; le joueur suit une fonction ; recalage de l'applicateur émulé avec la convention relevée en jeu).
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local K=C.K
local S={}
function S.count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
function S.log(e,words)
 local out=''
 for k=1,e.log.limit do local r=e.log[(e.log.head+k-1)%e.log.limit+1]; if r and r.message and r.time>-math.huge then
  local hit=not words; if words then for _,w in ipairs(words) do if r.message:find(w,1,true) then hit=true end end end
  if hit then out=out..' | '..string.format('%.1f ',r.time)..r.message:sub(1,200) end end end
 return out
end
-- o: n cars (1 = player), L, raceStart, grid after the line (o.after m), o.setup(e,f), o.realism
function S.new(o)
 o=o or {}
 local n=o.n or 6; local L=o.L or 5000
 local sim={n=n,L=L,z={},v={},x={},frozen={},o=o,snapFor={}}
 local nodes={}
 for k=1,n do nodes[k]={spline=((-(10+(k-1)*8)+(o.after or 0))/L)%1,lateral=k%2==1 and -0.5 or 0.5} end
 local e,f=F.scene('C',n); C.preset('Course','C',e.profiles.C); e.profiles.C.raceStart=o.raceStart or 'formation'; e.profiles.C.startRealism=o.realism==true; f.length=L
 if o.profile then o.profile(e.profiles.C) end
 for i=1,n do f.cars[i].position=i; sim.z[i]=-(10+(i-1)*8)+(o.after or 0); sim.v[i]=0; sim.x[i]=(i%2==1) and -3 or 3; local a=F.place(f,i,sim.z[i],0,sim.x[i]); a.lx=0; a.lz=1 end
 E.changed(e); e.gridCaps=true; e.grid.nodes=nodes; F.tick(e,f,1/60)
 f.started=false; F.tick(e,f,1/60)
 for i=1,n do e.incidents.cars[i].moved=false; e.incidents.cars[i].halt=0 end
 f.started=true; f.time=0; F.tick(e,f,1/60)
 sim.e=e; sim.f=f; sim.nodes=nodes
 return sim
end
-- one frame; o.player(sim,t) returns the player's target speed (m/s) ; sim.frozen[i] : car does not move
function S.step(sim)
 local e,f=sim.e,sim.f
 for i=1,sim.n do
  local a=f.cars[i]
  if not sim.frozen[i] and not a.pit then
   local cmd=e.commands[i]; local limit
   if i==1 then limit=(sim.playerSpeed and sim.playerSpeed(sim)) or 0
   else limit=math.min(cmd.speedLimit or K.unlimitedSpeed,cmd.yellowLimit or K.unlimitedSpeed,sim.top or 250)/3.6; if cmd.stopHold then limit=0 end end
   local v=sim.v[i]
   if i~=1 and ((cmd.brake or 0)>=K.brakeMax or cmd.stopHold) then v=math.max(0,v-12/60)
   elseif v>limit then v=math.max(limit,v-(4+8*((i~=1) and (cmd.brake or 0) or 1))/60) else v=math.min(limit,v+4/60) end
   sim.v[i]=v; sim.z[i]=sim.z[i]+v/60
  elseif sim.frozen[i] then sim.v[i]=0 end
  local b=F.place(f,i,sim.z[i],sim.v[i]*3.6,sim.x[i]); b.lx=0; b.lz=1
  -- world coordinates wrap with the lap (the fixture keeps z growing): poses are compared in world coordinates
  b.z=(sim.z[i]+sim.L*0.5)%sim.L-sim.L*0.5
  -- applier emulation: exact re-seat on the grid place (CSP convention learnt in game: opposite heading, 0.49 m ahead)
  local snap=e.commands[i].gridSnap
  if snap and sim.snapFor[i]~=snap.id and not sim.noSnap then
   sim.snapFor[i]=snap.id; sim.snaps=(sim.snaps or 0)+1
   local wz=snap.z+0.49*(-snap.lz)
   local lap=math.floor((sim.z[i]+sim.L*0.5)/sim.L)
   sim.z[i]=lap*sim.L+wz; sim.x[i]=snap.x+0.49*(-snap.lx)
  end
 end
 f.time=f.time+1/60
 F.tick(e,f,1/60)
 if sim.each then sim.each(sim) end
end
function S.run(sim,seconds,stop) for _=1,math.floor(seconds*60+0.5) do S.step(sim); if stop and stop(sim) then return true end end return false end
local G=require('src/grid')
local tests={}
local words={'grille','feux','depart','formation','incident'}
local function follow(s)
 local g=s.e.grid
 if s.e.incidents.standing=='grid' or s.e.incidents.standing=='lights' then local d=G.gap(g,s.f,1); if d<=1 then return 0 end; return math.min(100/3.6,math.sqrt(2*3*math.max(0,d-0.5))) end
 return 100/3.6
end
-- B1 : voiture qui ne quitte jamais sa place au feu vert du tour de formation (joueur en pole qui attend, IA calee) :
-- la file stricte ne l'attend pas indefiniment (avant : toute la file derriere elle immobile jusqu'a K.neutralMax s).
tests.LOCK_FORMATION_STUCK_CAR_205=function()
 for _,who in ipairs({1,3}) do
  local sim=S.new({n=6}); sim.frozen[who]=true; if who~=1 then sim.playerSpeed=function() return 80/3.6 end end
  local z0={}; for i=1,6 do z0[i]=sim.z[i] end
  S.run(sim,60)
  assert(sim.e.incidents.formation,'scene: formation lap still running')
  for i=who+1,6 do assert(sim.z[i]-z0[i]>200,string.format('car %d stays put: car %d behind it drove %.0f m in 60 s',who,i,sim.z[i]-z0[i])) end
 end
end
-- B2 : meneur du tour arrete en piste (incident jamais depanne) : la fin du tour est jugee sur la voiture suivante.
tests.LOCK_FORMATION_LEADER_INCIDENT_205=function()
 local sim=S.new({n=6}); sim.playerSpeed=follow
 sim.each=function(s) if s.z[2]>2000 then s.frozen[2]=true end end
 local ok=S.run(sim,400,function(s) return s.e.incidents.standing=='grid' end)
 assert(ok,string.format('leader stopped at 2000 m: no grid after %.0f s (leader still car %d)',sim.e.time,sim.e.incidents.relaunchLeader)..S.log(sim.e,{'neutralisation','drapeau vert','incident:'}))
end
-- B3 : derniere IA arrivee a sa place, joueur deja en place (ici : parti de la voie des stands) : reposee comme les autres.
tests.LOCK_GRID_LAST_CAR_RESEATED_205=function()
 local keep=G.retireGuard; G.retireGuard=true
 local ok,err=pcall(function()
  local sim=S.new({n=5}); local e=sim.e
  sim.f.cars[1].pit=true; sim.playerSpeed=function() return 0 end
  local lit=S.run(sim,400,function(s)
   if s.e.incidents.standing=='grid' and G.gap(s.e.grid,s.f,5)>40 then s.v[5]=math.min(s.v[5],30/3.6) end
   return s.e.incidents.standing=='lights' end)
  assert(lit,'scene: lights on')
  for i=2,5 do assert(sim.snapFor[i]~=nil,string.format('car %d not re-seated before the lights (%.2f m from its place)',i,math.abs(G.gap(e.grid,sim.f,i)))..S.log(e,{'grille aux feux'})) end
 end)
 G.retireGuard=keep; assert(ok,err)
end
-- B4 : depart lance, incident entre la tete et la ligne : un tour de plus, comme juste apres la ligne.
tests.LOCK_ROLL_INCIDENT_BEFORE_LINE_205=function()
 for _,at in ipairs({25,-25}) do
  local sim=S.new({n=6,raceStart='rolling'}); local e=sim.e
  sim.playerSpeed=function() return 100/3.6 end
  sim.x[6]=0; sim.z[6]=40
  sim.each=function(s) local z=(s.z[6]+s.L*0.5)%s.L-s.L*0.5; if not s.frozen[6] and s.z[6]>100 and math.abs(z-at)<1 then s.frozen[6]=true end end
  S.run(sim,500,function(s) return S.count(s.e,'depart lance: drapeau vert')>0 or S.count(s.e,'un tour de plus (incident')>0 end)
  assert(S.count(e,'un tour de plus (incident')>0,string.format('incident %d m %s the line, on the racing line: green flag given all the same',math.abs(at),at>0 and 'after' or 'before')..S.log(e,{'depart lance','incident:'}))
 end
end
-- ---------------------------------------------------------------------------------------------------------------
-- Mesure du sens latéral (relecture, src/calibration.lua) : banc du module seul (piste droite le long de z : écart à la
-- trajectoire = x).
do
 local Calibration=require('src/calibration')
 local Caps=require('src/caps')
 local function globals(offset,side,provisional)
  local g=C.validateGlobals({schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=offset,sideSign=side}); g.signProvisional=provisional==true; return g
 end
 local function bench()
  local _,f=F.scene('J',3)
  local writes={}
  local cap=Caps.new({present=function() return true end,write=function(name,index,value) writes[#writes+1]=name..':'..index..':'..tostring(value); return true end})
  return f,cap,Calibration.new(),writes
 end
 local function own(a) return a.x end
 local function start(c,f,cap,g,t0)
  F.place(f,1,-1000,100); F.place(f,2,0,180); F.place(f,3,120,180)
  for i=1,3 do local a=f.cars[i]; a.sideDot=-1; a.lx=0; a.lz=1; a.cornerYaw=1; a.pit=false; a.offtrack=false end
  Calibration.step(c,f,cap,g,t0,own); assert(c.index==2,'measurement started ('..tostring(c.phase)..')')
 end
 -- Le sens est jugé sur le déplacement de la voiture mesurée elle-même (écart à la trajectoire), plus sur le cap de la
 -- voiture de référence (avant : une référence qui tournait de 1 degré inversait le sens mesuré).
 tests.LOCK_SIGN_OWN_MOVE_205=function()
  local f,cap,c=bench(); local g=globals(-1,-1,true)
  start(c,f,cap,g,0)
  local b=f.cars[3]; local th=math.rad(1)
  f.cars[2].x=-1.0; b.lx=math.sin(th); b.lz=math.cos(th); b.cornerYaw=0.988
  Calibration.step(c,f,cap,g,3.1,own)
  assert(c.refused==nil and g.offsetSign==-1 and g.sideSign==-1 and g.signProvisional==false and c.confirmed==true and c.phase=='ready',
   'a 1 m move to the left confirms -1 / -1 whatever the reference car does: refused='..tostring(c.refused)..' phase='..c.phase)
  -- Un vrai déplacement à droite reste une mesure contraire (trois de suite toujours exigées).
  f,cap,c=bench(); g=globals(-1,-1,true)
  start(c,f,cap,g,0); f.cars[2].x=0.8; Calibration.step(c,f,cap,g,3.1,own)
  assert(c.refused=='1 / -1' and c.refusedCount==1 and g.offsetSign==-1 and g.signProvisional==true,'real contrary move: counted, not kept')
  -- Sans la lecture (ancienne version de CSP) : voiture de référence, comme avant.
  f,cap,c=bench(); g=globals(0,0,false)
  F.place(f,1,-1000,100); F.place(f,2,0,180); F.place(f,3,120,180); for i=1,3 do f.cars[i].sideDot=-1 end
  Calibration.step(c,f,cap,g,0); f.cars[2].x=-0.8; Calibration.step(c,f,cap,g,3.1)
  assert(g.offsetSign==-1 and c.phase=='ready','fallback on the reference car')
 end
 -- Une mesure qui n'a pas pu être conclue à temps n'est jamais conclue plus tard (voiture sortie puis revenue ailleurs).
 tests.LOCK_SIGN_STALE_205=function()
  local f,cap,c=bench(); local g=globals(0,0,false)
  start(c,f,cap,g,0)
  f.cars[2].offtrack=true
  for t=1,20 do Calibration.step(c,f,cap,g,t,own) end
  f.cars[2].offtrack=false; f.cars[2].x=3
  local b=f.cars[3]; b.x=900; b.z=1500; b.lx=1; b.lz=0
  Calibration.step(c,f,cap,g,21,own)
  assert(g.offsetSign==0 and g.sideSign==0 and c.phase=='aborted' and c.index==0,'stale measurement dropped: '..g.offsetSign..' '..c.phase..' '..c.index)
 end
 -- La voiture mesurée entre dans la voie des stands : mesure abandonnée aussitôt (l'applicateur y rend le décalage).
 tests.LOCK_SIGN_PIT_205=function()
  local f,cap,c=bench(); local g=globals(-1,-1,true)
  start(c,f,cap,g,0)
  f.cars[2].pit=true
  Calibration.step(c,f,cap,g,1,own)
  assert(c.index==0 and c.phase=='aborted' and g.signProvisional==true,'dropped in the pit lane: '..c.index..' '..c.phase)
  start(c,f,cap,g,100); f.cars[2].pit=true
  assert(Calibration.cancel(c,f,cap,g,own)==true and c.index==0,'cancel does not wait for the pit stop to end')
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Mise à jour (relecture, src/update.lua) : la version précédente ne contient que les fichiers remplacés par la version
-- installée par-dessus : elle n'est proposée que tant que cette version-là est la version installée.
do
 local Up=require('src/update')
 local Remote=require('src/remote')
 local Fake=require('tests/updatefake')
 local J=require('src/journal')
 tests.LOCK_UPDATE_STALE_BACKUP_205=function()
  local f=Fake.install({})
  local ok,err=pcall(function()
   f.app('Beta 1.33',{['src/engine.lua']='engine A'}); f.release('Beta 1.34',{entries={[Fake.prefix..'src/engine.lua']='engine A'}})
   local p=Remote.new(function() end); local u=Up.new('Beta 1.33'); Up.start(u,p,Up.recover(p))
   Up.check(u,p,0); f.flush(); assert(Up.install(u,p,true)); f.flush(); Up.tick(u,p,true,10); assert(u.phase=='restarting',u.phase)
   assert(f.files[f.work..'/backup/.for']=='Beta 1.34','target version kept with the previous version')
   local p2=Remote.new(function() end); local u2=Up.new('Beta 1.34'); Up.start(u2,p2,Up.recover(p2)); p2.bootOk(); Up.tidy(u2,p2)
   assert(u2.previous=='Beta 1.33' and f.files[f.work..'/backup/.for']=='Beta 1.34','offered while 1.34 is installed, kept by the cleaning')
   -- 1.35 installée à la main par-dessus la 1.34
   f.app('Beta 1.35',{['src/engine.lua']='engine 1.35'})
   local p3=Remote.new(function() end); local u3=Up.new('Beta 1.35'); Up.start(u3,p3,Up.recover(p3))
   assert(u3.previous==nil,'stale previous version not offered: '..tostring(u3.previous))
   assert(not Up.rollback(u3,p3,true),'rollback refused')
   assert(f.files[f.root..'/AdvancedIA.lua']=='main Beta 1.35' and f.files[f.root..'/src/engine.lua']=='engine 1.35','nothing copied')
   local said=false
   for _,e in ipairs(Up.take(u3,{})) do if e[2]=='mise a jour: version precedente Beta 1.33 non proposee (gardee pour la Beta 1.34, version installee Beta 1.35)' then said=true; local t,rule=J.english(e[2],true); assert(rule and t:find('not offered',1,true),'english rule') end end
   assert(said,'said in the journal')
   -- Version précédente gardée par une version plus ancienne de l'app (pas de repère) : proposée comme avant.
   f.app('Beta 1.34',{['src/engine.lua']='engine A'}); f.files[f.work..'/backup/.for']=nil
   local p4=Remote.new(function() end); local u4=Up.new('Beta 1.34'); Up.start(u4,p4,Up.recover(p4)); assert(u4.previous=='Beta 1.33','unknown target: as before')
  end)
  f.restore(); assert(ok,err)
  -- 2.0.6 g (relecture, deuxième tour, relecteur G constat 6) : même mise à jour, renommage de dossier refusé (copie de
  -- secours de la promotion) : le repère de la version cible est copié avec la version précédente, qui n'est donc plus
  -- proposée après une version installée à la main.
  local f2=Fake.install({})
  local ok2,err2=pcall(function()
   f2.app('Beta 1.33',{['src/engine.lua']='engine A'}); f2.release('Beta 1.34',{entries={[Fake.prefix..'src/engine.lua']='engine A'}})
   f2.failDirMove=true
   local p=Remote.new(function() end); local u=Up.new('Beta 1.33'); Up.start(u,p,Up.recover(p))
   Up.check(u,p,0); f2.flush(); assert(Up.install(u,p,true)); f2.flush(); Up.tick(u,p,true,10); assert(u.phase=='restarting',u.phase)
   assert(f2.files[f2.work..'/backup/AdvancedIA.lua']=='main Beta 1.33' and f2.files[f2.work..'/current/AdvancedIA.lua']==nil,'copy: previous version kept by the copy fallback')
   assert(f2.files[f2.work..'/backup/.for']=='Beta 1.34','copy: target version kept with the previous version')
   f2.failDirMove=false
   local p2=Remote.new(function() end); local u2=Up.new('Beta 1.34'); Up.start(u2,p2,Up.recover(p2)); p2.bootOk(); Up.tidy(u2,p2)
   assert(u2.previous=='Beta 1.33','copy: offered while 1.34 is installed')
   f2.app('Beta 1.35',{['src/engine.lua']='engine 1.35'})
   local p3=Remote.new(function() end); local u3=Up.new('Beta 1.35'); Up.start(u3,p3,Up.recover(p3))
   assert(u3.previous==nil,'copy: stale previous version not offered: '..tostring(u3.previous))
  end)
  f2.restore(); assert(ok2,err2)
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Départ lancé (relecture, src/director.lua et src/formation.lua) : voiture dans la voie des stands à l'appel des files.
do
 local Snapshot=require('src/snapshot')
 local Formation=require('src/formation')
 -- Scène de LOCK_ROLLING_PAIRS_204 : 5 IA en piste en deux files, le joueur (indice 1) dans la voie des stands, classé
 -- playerPos par AC.
 local function scene(playerPos)
  local e,f=F.scene('C',6); f.length=5236; C.preset('Course','C',e.profiles.C); E.changed(e)
  local pos={playerPos,1,2,4,5,6}
  if playerPos==6 then pos={6,1,2,3,4,5} end
  for i=1,6 do local a=f.cars[i]; a.position=pos[i]; a.leftWidth=6; a.rightWidth=6; a.width=1.85; a.length=5 end
  local z={-3000,-1500,-1502.5,-1512,-1514.5,-1524}
  local x={0,-2,2,-2,2,-2}
  local function put() for i=1,6 do F.place(f,i,z[i],80,x[i]) end; f.cars[1].pit=true end
  put(); F.tick(e,f,0.2)
  local t=e.incidents; t.neutral=true; t.relaunch=true; t.formation=true; t.formationKind='rolling'; t.rollCall=true; t.relaunchTravel=0.8; t.formationKmh=200
  for _=1,30 do F.tick(e,f,1/60); put() end
  return e,f,t
 end
 -- Une voiture sans place dans les files (voie des stands) n'est plus cherchée par son classement d'AC (autre
 -- numérotation) : avant, classée à une place impaire, elle défaisait les paires des deux IA suivantes.
 tests.LOCK_ROLL_PAIR_PIT_CAR_205=function()
  local bend=Snapshot.bendLat
  Snapshot.bendLat=function(a) return 0,a.x end
  local ok,err=pcall(function()
   local e=scene(6)
   assert(e.states[5].rollPaired and e.states[6].rollPaired,'control (pit car classified last): places 4 and 5 are paired')
   local e2=scene(3)
   assert(e2.states[5].rollPaired and e2.states[6].rollPaired,'a car in the pit lane with AC position 3 must not break the pairs of places 4 and 5')
   assert(math.abs(e2.commands[6].yellowLimit-e.commands[6].yellowLimit)<1e-9,'same pace limit as in the control: '..e2.commands[6].yellowLimit..' / '..e.commands[6].yellowLimit)
  end)
  Snapshot.bendLat=bend; assert(ok,err)
 end
 -- Message de l'appel au joueur : place comptée parmi les voitures en piste (comme les files des IA), voiture à suivre =
 -- celle classée juste devant lui EN PISTE (avant : voiture classée juste devant dans les stands : « vous menez »).
 tests.LOCK_ROLL_CALL_PLACE_205=function()
  local e,f=F.scene('C',4); F.tick(e,f,0.1)
  -- Classement d'AC : voiture 2 = P1 (en piste), voiture 3 = P2 (voie des stands), joueur = P3, voiture 4 = P4.
  f.cars[1].position=3; f.cars[2].position=1; f.cars[3].position=2; f.cars[4].position=4
  F.place(f,2,-1000,80); F.place(f,1,-1010,80); F.place(f,4,-1020,80); F.place(f,3,-3000,0); f.cars[3].pit=true
  local t=e.incidents; t.formation=true; t.formationKind='rolling'; t.rollCall=true; t.neutral=true; t.relaunch=true
  e.formation.phase='lap'; e.formation.called=false
  Formation.step(e.formation,e,f,e.time,1/60)
  assert(t.messageKind=='rollStart','scene: two-file call message')
  assert(t.messageExtra==1,'the player follows car 2 (on track), not told that he leads the field: '..tostring(t.messageExtra))
  assert(t.messageValue==2,'place counted among the cars on track: '..tostring(t.messageValue))
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Arrêt obligatoire selon la distance (relecture, src/pits.lua) : course au temps sans meilleur tour utilisable, compteur
-- de tours du meneur du jeu resté à 0 (repli de la 2.0.3 a) : la décision est prise quand même.
do
 local Pits=require('src/pits')
 local function timed(minutes,length)
  local e,f=F.scene('C',3); local p=e.run
  p.mandatoryStops=1; p.pitWindowOpenPct=20; p.pitWindowClosePct=95; p.pitCompoundChange=true; p.redFlagWork=true; p.pitMessage=true; p.pitTyres=true
  p.mandatoryByDistance=true
  f.sessionLaps=0; f.leaderLaps=0; f.timedRace=true; f.sessionMinutes=minutes; f.left=minutes*60; f.pitWindowStart=0; f.pitWindowEnd=0; f.started=true; f.length=length
  for i=1,f.count do f.cars[i].lap=0; f.cars[i].bestLap=0 end
  return e,f,p
 end
 local function laps(f,lap,best) for i=2,f.count do f.cars[i].lap=lap; f.cars[i].bestLap=best end end
 local function step(t,f,e,p,now) Pits.update(t,f,e.commands,p,'C',now,1,nil,false) end
 local function run(counter)
  local e,f,p=timed(15,5000); local t=Pits.new(); t.note=function() end
  step(t,f,e,p,100)
  for lap=1,8 do laps(f,lap,0); f.leaderLaps=counter and lap or 0; f.left=900-lap*100; step(t,f,e,p,100+lap); step(t,f,e,p,100.5+lap) end
  return t,f
 end
 tests.LOCK_SPRINT_LEADER_FALLBACK_205=function()
  local t=run(true)
  assert(t.sprint==false and t.state~='pending','control (game counter works): stop kept, window no longer pending')
  local t2,f=run(false)
  assert(Pits.leaderLaps(f)==8,'scene: the fallback counts 8 laps')
  assert(t2.sprint==false and t2.state~='pending','leader counter read at 0: the window must not stay pending for the whole race (sprint '..tostring(t2.sprint)..', state '..tostring(t2.state)..')')
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Recalage sur la grille (relecture, src/grid.lua) : banc de tests/review204h.lua (scène, modèle de la fonction de CSP).
do
 local L=5000
 local nodes={}
 for k=1,6 do nodes[k]={spline=((-(10+(k-1)*8))/L)%1,lateral=k%2==1 and -0.3 or 0.3} end
 local function slotZ(k) return -(10+(k-1)*8) end
 local function slotX(k) return (k%2==1 and -1 or 1)*1.5 end
 local function scene(n)
  local e,f=F.scene('C',n); C.preset('Course','C',e.profiles.C); E.changed(e); e.gridCaps=true; f.length=L
  for i=1,n do f.cars[i].position=i end
  e.grid.nodes=nodes; e.grid.conv=nil
  for i=1,n do local a=F.place(f,i,slotZ(i),0,slotX(i)); a.lx=0; a.lz=1; a.ly=0; a.y=0.3 end
  local node={}; for i=1,n do node[i]=i end
  assert(G.recordPoses(e.grid,f,node)==n,'poses recorded for the cars standing on their places')
  for i=1,n do F.place(f,i,slotZ(i)-300,60) end
  F.tick(e,f,0.2)
  local t=e.incidents; t.formationRank={}; for i=1,n do t.formationRank[i]=i end
  t.formationRankN=n; t.formationAt=e.time-30; t.formationNode=node
  t.standing='grid'; F.tick(e,f,0.1)
  return e,f
 end
 local function park(f,i,dz,dx,ang)
  local a=F.place(f,i,slotZ(i)+dz,0,slotX(i)+dx)
  a.lx=math.sin(math.rad(ang)); a.lz=math.cos(math.rad(ang)); a.ly=0
  return a
 end
 local function csp(f,i,cmd,sign,of,ol)
  local a=f.cars[i]
  local fx,fz=sign*cmd.lx,sign*cmd.lz; local n=math.sqrt(fx*fx+fz*fz); fx,fz=fx/n,fz/n
  a.lx=fx; a.lz=fz
  a.x=cmd.x-of*fx-ol*(-fz); a.z=cmd.z-of*fz-ol*fx
  a.spline=(a.z/f.length)%1; a.splineLat=a.x; a.kmh=0; a.speed=0
 end
 local function hold(f,i,dz,dx,ang,frozen)
  local a=park(f,i,dz,dx,ang); frozen[i]={x=a.x,z=a.z,lx=a.lx,lz=a.lz}
 end
 local function residual(e,f,i)
  local a=f.cars[i]; local p=e.grid.pose[i]
  return math.sqrt((a.x-p.x)^2+(a.z-p.z)^2)
 end
 -- La voiture 2 ne peut pas être déplacée (ses écritures sont perdues) ; la voiture 3 s'arrête 1,8 s plus tard, fonction
 -- de CSP en état (convention du jeu -1 / -0,49 m) : elle est posée sur sa pose à la première écriture (avant : l'écart de
 -- la voiture 2 passait dans la convention partagée, la voiture 3 était posée à 3,8 m de sa pose).
 tests.LOCK_GRID_SNAP_UNMOVED_205=function()
  local e,f=scene(4); local fr={}
  hold(f,2,-1.2,0.4,6,fr); hold(f,3,-1.0,-0.3,-4,fr)
  local first=nil; local writes=0
  for k=1,6*60 do
   for i=2,3 do local p=fr[i]; local a=f.cars[i]; a.x=p.x; a.z=p.z; a.lx=p.lx; a.lz=p.lz; a.spline=(a.z/L)%1; a.splineLat=a.x; a.kmh=0; a.speed=0 end
   if k<1.8*60 then f.cars[3].kmh=2; f.cars[3].speed=2/3.6 end
   f.senseOff=true
   E.step(e,f,1/60)
   local cmd=e.commands[3].gridSnap
   if cmd then
    writes=writes+1; csp(f,3,cmd,-1,-0.49,0); local a=f.cars[3]; fr[3]={x=a.x,z=a.z,lx=a.lx,lz=a.lz}
    if not first then first=residual(e,f,3) end
   end
  end
  assert(first and first<0.1,'a car that could not be moved must not shift where the next car is set: '..tostring(first)..' m')
  assert(writes==1 and residual(e,f,3)<0.01,'car 3 set on its pose by its first write: '..writes..' write(s), '..residual(e,f,3)..' m')
 end
end
-- ---------------------------------------------------------------------------------------------------------------
-- Fichiers lus sans être crus (relecture, src/trackfile.lua et src/lights.lua) : espaces coupés en temps linéaire, même
-- résultat que l'ancienne coupe.
do
 local T=require('src/trackfile')
 local Lt=require('src/lights')
 local U=require('src/util')
 -- Anciennes coupes (référence) : celles du code d'avant la relecture.
 local function old(line) return (line:gsub('^%s+',''):gsub('%s+$','')) end
 local function oldItems(value) local list={}; for item in value:gmatch('[^,]+') do local f=item:match('^%s*(.-)%s*$'); if f~='' then list[#list+1]=f end end return list end
 local function same(a,b) if #a~=#b then return false end; for k=1,#a do if a[k]~=b[k] then return false end end return true end
 local function show(s) return (s:gsub('%c','?')) end
 tests.LOCK_TRACKFILE_LINEAR_205=function()
  -- 1. Temps linéaire : longue suite d'espaces suivie d'un caractère (avant : 2 s pour 20 000 espaces, 20 s pour 64 Ko).
  -- 2.0.6 h (relecture, tour 2 : os.clock est l'horloge murale sous Windows, une machine chargée faisait échouer la seule
  -- borne de 0,25 s) : chaque ligne hostile est aussi comparée à une ligne normale de même longueur (mots séparés d'un
  -- espace), lue dans le même test : meilleure de trois mesures d'au moins 20 ms chacune ; au plus 20 fois plus lente
  -- (coupe linéaire : quelques fois ; quadratique : des milliers). Borne absolue gardée, portée à 1 s (quadratique : 2 s).
  local run=string.rep(' ',20000)
  local plain=string.rep('ab ',6666)..'ab'
  local function cost(fn) local best=math.huge; for _=1,3 do local n,t0=0,os.clock(); repeat fn(); n=n+1 until os.clock()-t0>=0.02; best=math.min(best,(os.clock()-t0)/n) end; return best end
  local function timed(what,make)
   local t=os.clock(); local out=make(run); local dt=os.clock()-t; assert(dt<1,string.format('%s: %.2f s for a run of 20000 spaces',what,dt))
   local hostile,normal=cost(function() make(run) end),cost(function() make(plain) end)
   assert(hostile<=20*normal,string.format('%s: %.1f times the time of a normal line of the same length (%.5f s / %.5f s)',what,hostile/normal,hostile,normal))
   return out
  end
  local doc=timed('track file',function(s) return T.parse('[AdvancedIA]\nformat='..K.trackFileFormat..'\nkind=zones\n[zone.1]\nnote=a'..s..'b\n') end)
  assert(doc and doc.sections[1] and doc.dropped==1,'hostile file read; its oversized value dropped as before (K.trackFileMaxValue)')
  timed('track config, key',function(s) Lt.scan('[LIGHT_0]\nCONDITION=a'..s..'b\n') end)
  timed('track config, included files',function(s) Lt.scan('[LIGHT_0]\nINCLUDE=a'..s..'b,c\n') end)
  timed('track config, include header',function(s) Lt.scan('[INCLUDE: a'..s..'b]\n') end)
  -- 2. Même résultat que l'ancienne coupe sur 20 000 lignes quelconques, par les fonctions en service.
  local chars={' ','\t','a','=','[',']','%',';','\r','x','_','1',' ',' ',',',':'}
  local state=12345
  for _=1,20000 do
   local parts={}; local len
   state,len=U.random(state); len=math.floor(len*12)
   for k=1,len do local v; state,v=U.random(state); parts[k]=chars[math.floor(v*#chars)+1] end
   local s=table.concat(parts)
   assert(T.trim(s)==old(s),'trim differs on ['..show(s)..']')
   -- Configuration de circuit : valeur d'une clé (liste de fichiers inclus) et en-tête [INCLUDE: …].
   local line=('INCLUDE='..s):gsub(';.*$',''):gsub('\r','')
   local _,value=line:match('^%s*([%w_]+)%s*=%s*(.-)%s*$')
   local out=Lt.scan('[LIGHT_0]\nINCLUDE='..s)
   assert(same(out.includes,oldItems(value)),'included files differ on ['..show(s)..']')
   local head=('[include:'..s..']'):gsub(';.*$',''):gsub('\r','')
   local header=head:match('^%s*%[([^%]]+)%]')
   local include=header and header:match('^%s*[Ii][Nn][Cc][Ll][Uu][Dd][Ee]%s*:%s*(.-)%s*$')
   local want={}; if include and include~='' then want[1]=include end
   -- Le reste de la ligne après l'en-tête n'est pas lu : seule l'inclusion de l'en-tête compte.
   assert(same(Lt.scan('[include:'..s..']').includes,want),'include header differs on ['..show(s)..']')
  end
 end
end
-- ---------------------------------------------------------------------------------------------------------------
-- B5 : la règle du drapeau rouge ne juge pas les IA tenues sur la grille (banc S). Le joueur s'arrête à mi-tour : les IA
-- l'attendent sur la grille plus de K.redIncidentStill s (avant : « pas de drapeau rouge: 3 voitures arretees dont 2
-- dans la file » pendant un départ normal, et la piste jugée bloquée ou non à chaque image sur ces voitures).
tests.LOCK_RED_RULE_NOT_ON_GRID_205=function()
 local keep=G.retireGuard; G.retireGuard=true
 local ok,err=pcall(function()
  local sim=S.new({n=8}); local e=sim.e
  assert(e.run.redFlagEnabled,'scene: red flag rule on (race preset)')
  sim.playerSpeed=function(s) return s.z[1]<2000 and 100/3.6 or 0 end
  local held=0
  sim.each=function(s) if s.e.incidents.standing=='grid' and s.e.grid.heldCount>=3 then held=held+1; assert(s.e.incidents.redStopped==0,'cars held on the grid counted as stopped cars by the red flag rule: '..s.e.incidents.redStopped) end end
  local out=S.run(sim,400,function(s) return s.e.incidents.standing=='go' end)
  assert(out,'scene: lights out')
  assert(held>K.redIncidentStill*60,'scene: AI held on the grid for more than K.redIncidentStill s')
  assert(S.count(e,'pas de drapeau rouge')==0,'red flag rule evaluated on the cars held on the grid:'..S.log(e,{'pas de drapeau rouge','feux: allumage','grille: formation'}))
 end)
 G.retireGuard=keep; assert(ok,err)
end
-- ---------------------------------------------------------------------------------------------------------------
-- B7 + F11 : session relancée pendant le tour de formation : la ligne « file stricte » de la session précédente n'est
-- plus écrite au début de la nouvelle (état de la file stricte oublié avec la session).
tests.LOCK_CONVOY_RESET_SESSION_205=function()
 local sim=S.new({n=6}); sim.playerSpeed=function() return 80/3.6 end
 S.run(sim,20)
 local e,f=sim.e,sim.f
 assert(e.incidents.formation and e.convoy and e.convoy.lap==true,'scene: formation lap running in strict single file')
 assert(S.count(e,'tour de formation: file stricte')==0,'scene: nothing reported yet')
 f.session=f.session+1; f.started=false
 for _=1,30 do F.tick(e,f,1/60) end
 assert(not e.incidents.formation,'scene: new session, no formation lap')
 assert(S.count(e,'tour de formation: file stricte')==0,'report line of the previous session written in the new one:'..S.log(e,{'file stricte'}))
 assert(e.convoy.lap==false and e.convoy.near==0,'strict single file state forgotten with the session')
end
-- B7 + F11 : dates de la 2.0.4 décalées avec l'horloge (K.timeWrap) : grille (recalage, immobilité, arrêt court, faux
-- départ), burnout (incidents et tour de formation), mesure du zigzag, files serrées, ligne « appel des files ».
tests.LOCK_START_REBASE_205=function()
 local e,f=F.scene('C',3); F.tick(e,f,0.1)
 local g,inc,a,fo=e.grid,e.incidents,e.antics,e.formation
 g.snapAt=g.snapAt or {}; g.stillAt=g.stillAt or {}; g.shortAt=g.shortAt or {}
 g.snapAt[2]=1000; g.stillAt[2]=1001; g.shortAt[2]=1002; g.jumpLaunchAt=1003; g.lastNow=1004
 inc.cars[2].burnUntil=1005
 a.sampleAt[2]=1006; a.okSince[2]=1007; a.burnUntil=a.burnUntil or {}; a.burnUntil[2]=1008; a.compactAt=1009
 fo.rollLogAt=1010
 E.rebase(e,400)
 local got={g.snapAt[2],g.stillAt[2],g.shortAt[2],g.jumpLaunchAt,g.lastNow,inc.cars[2].burnUntil,a.sampleAt[2],a.okSince[2],a.burnUntil[2],a.compactAt,fo.rollLogAt}
 local names={'grid snapAt','grid stillAt','grid shortAt','grid jumpLaunchAt','grid lastNow','incidents burnUntil','antics sampleAt','antics okSince','antics burnUntil','antics compactAt','formation rollLogAt'}
 for k=1,#names do assert(got[k]==600+k-1,names[k]..' not shifted with the clock: '..tostring(got[k])) end
 assert(a.sampleAt[3]==-math.huge,'a date never set stays unset')
end
-- ---------------------------------------------------------------------------------------------------------------
-- S3-3 : humidité effective par voiture (météo en direct, s.wxWet) oubliée avec la session (avant : une session sèche
-- après une session mouillée commençait avec l'ancienne humidité).
tests.LOCK_WX_WET_RESET_SESSION_205=function()
 local e,f=F.scene('P',3)
 for _,p in pairs(e.profiles) do p.weatherLive=true; p.weatherAdaptation=true end
 E.changed(e)
 f.wet=0.6; f.rain=0.5; f.water=0.3
 F.tick(e,f,40)
 local before=e.states[2].wxWet
 assert(before and before>0.4,'scene: wet session, effective wetness followed: '..tostring(before))
 f.session=1; f.type=2; f.wet=0; f.rain=0; f.water=0; f.time=0
 F.tick(e,f,2/60)
 local after=e.states[2].wxWet
 assert(after==nil or after<0.05,string.format('new dry session starts with the wetness of the previous session: %.3f (was %.3f, track 0.000)',after or -1,before))
end
-- S3-4, S2-12, B1, S3-5 : journal en anglais (fenêtre DIAGNOSTICS) : raisons des panneaux lumineux et de la stratégie
-- illisible traduites en entier, lignes nouvelles de la relecture reconnues ; aucun mot français laissé.
tests.LOCK_JOURNAL_EN_205=function()
 local J=require('src/journal')
 local want={
  ['panneaux lumineux du circuit: jaune (voiture de securite)']='track light panels: yellow (Safety Car)',
  ['panneaux lumineux du circuit: jaune (voiture lente au bord)']='track light panels: yellow (slow car at the edge)',
  ['strategie des stands illisible (lecture refusee)']='pit strategy unreadable (read refused)',
  ['tour de formation: Driver_3 immobile piste libre devant elle depuis 5 s, la file ne l attend plus']='formation lap: Driver_3 stationary with a clear track ahead for 5 s, the queue no longer waits for it',
  ['fichiers du circuit: nom du circuit ou du trace inutilisable comme nom de fichier, rien n est lu ni garde pour ce circuit']='track files: the track or layout folder name cannot be used as a file name, nothing is read or kept for this track',
 }
 for line,english in pairs(want) do
  local text,rule=J.english(line)
  assert(rule~=nil and text==english,'['..line..'] => ['..tostring(text)..']')
 end
end
-- ---------------------------------------------------------------------------------------------------------------
-- Arrêts aux stands et stratégie (relecture, src/pits.lua et src/strategy.lua).
do
 local Pits=require('src/pits')
 local function logged(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
 -- S2-1 : course de 37 km, la distance lève l'arrêt à la première image ; le joueur allume l'interrupteur sur la grille
 -- (src/ui.lua : mandatoryManual) : l'arrêt s'applique aussitôt (avant : levé jusqu'à la session suivante).
 tests.LOCK_MANUAL_STOP_AFTER_DISTANCE_205=function()
  local e,f=F.scene('C',3)
  local p=C.defaults('C'); p.section_rules=true; p.mandatoryStops=0; p.pitWindowOpenPct=20; p.pitWindowClosePct=80
  f.sessionLaps=8; f.leaderLaps=0; f.timedRace=false; f.sessionMinutes=0; f.pitWindowStart=0; f.pitWindowEnd=0; f.started=false; f.length=4591
  for i=1,f.count do f.cars[i].bestLap=0; f.cars[i].lap=0 end
  local function run(g) local r=C.distanceDefault('C',p,g,C.effective('C',p,{})); r.pitMessage=true; r.pitTyres=true; return r end
  local g={mandatoryManual=false}
  local t=Pits.new(); t.note=function() end
  local function step(r,now) Pits.update(t,f,e.commands,r,'C',now,1,function() end,false) end
  step(run(g),100)
  assert(t.sprint==true and t.waived,'scene: 37 km, the distance waives the stop')
  p.mandatoryStops=1; g.mandatoryManual=true
  local r=run(g)
  assert(r.mandatoryByDistance==false and r.mandatoryStops==1,'scene: the manual choice reaches the run settings')
  step(r,101); f.started=true
  local called=false
  for lap=0,7 do
   f.leaderLaps=lap; for i=1,f.count do f.cars[i].lap=lap end
   step(r,102+lap)
   for i=2,f.count do if e.commands[i].rulePit then called=true end end
  end
  assert(not t.waived,'switch turned on by the player: the mandatory stop must apply (still waived, state '..t.state..')')
  assert(t.opened and called,'window opened and AI called')
 end
 -- S2-4 : 45 s sur la grille avant le départ, premier tour bouclé 100 s après : appris à 100 s (avant : 145 s, tours
 -- restants d'une course au temps sous-estimés).
 tests.LOCK_LAPTIME_FROM_GREEN_205=function()
  local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); C.applyRules('GT',e.profiles); E.changed(e)
  f.sessionLaps=0; f.timedRace=true; f.sessionMinutes=60; f.left=3600; f.started=false; f.leaderLaps=0
  for i=1,f.count do f.cars[i].lap=0; f.cars[i].kmh=0; f.cars[i].speed=0 end
  F.tick(e,f,45)
  f.started=true
  for i=1,f.count do f.cars[i].kmh=180; f.cars[i].speed=50 end
  F.tick(e,f,100); f.left=3500
  for i=1,f.count do f.cars[i].lap=1 end; f.leaderLaps=1
  F.tick(e,f,0.5)
  local lapTime=e.pits.cars[2].lapTime
  assert(lapTime>0,'scene: lap time learnt')
  local left=Pits.lapsLeft(f,f.cars[2],lapTime)
  assert(math.abs(lapTime-100)<=2 and left>=36,string.format('first lap of 100 s learnt as %.0f s (grid wait counted): %d laps left estimated instead of 36',lapTime,left))
 end
 -- S2-6 : pneus jamais changés à l'arrêt (pneus neufs décochés) : un arrêt inutile au plus, quel que soit le seuil d'usure
 -- réglé (avant : rappelée à chaque tour avec un seuil de 20 % ou 10 %, tant que l'usure n'avait pas atteint 25 %).
 tests.LOCK_TYRE_STOP_NO_LOOP_205=function()
  local function worn(a,w) a.wearKnown=true; a.tyreWear={w,w,w,w}; a.tyreKm={10,10,10,10}; a.tyreTemp={90,90,90,90}; a.tyreOptimum={90,90,90,90} end
  -- changed : les pneus sont vraiment changés à l'arrêt (usure remise à 2 %).
  local function stops(pct,changed)
   local e,f=F.scene('C',3)
   f.sessionLaps=60; f.leaderLaps=2; f.timedRace=false; f.sessionMinutes=0; f.started=true; f.fuelRate=0
   for i=1,f.count do f.cars[i].lap=2 end
   e.strategy.wearTrust='trusted'
   for k,v in pairs({strategyEnabled=true,strategyTyreWearPct=pct,mandatoryStops=0,pitTyres=false}) do e.p[k]=v end
   E.changed(e); F.tick(e,f,1/60)
   local a=f.cars[2]; e.states[2].persona.strategyRisk=0.5
   local wear,n=0.02,0
   for lap=2,40 do
    a.lap=lap; f.leaderLaps=lap; worn(a,wear); F.tick(e,f,K.strategyRetry+0.2)
    if e.commands[2].rulePit then
     n=n+1
     a.pit=true; a.inPitBox=true; a.kmh=0; F.tick(e,f,1)
     if changed then wear=0.02; worn(a,wear) end
     a.inPitBox=false; a.kmh=60; F.tick(e,f,0.5)
     a.pit=false; a.kmh=150; F.tick(e,f,K.strategyCheckDelay+1)
    end
    wear=wear+0.02
   end
   return n,logged(e,'pneus non changes a l arret')
  end
  local n40,said40=stops(40)
  assert(n40==1 and said40==1,string.format('threshold 40 %%, as before: one useless stop then the cause is dropped (%d stops, %d lines)',n40,said40))
  local n20,said20=stops(20); local n10,said10=stops(10)
  assert(n20==1 and n10==1 and said20==1 and said10==1,string.format('tyres never changed at the stop: AI called in %d times with the threshold at 20 %%, %d times at 10 %% (lines %d, %d)',n20,n10,said20,said10))
  -- Pneus vraiment changés : la cause n'est jamais abandonnée, l'IA revient quand ils sont de nouveau usés.
  local m20,saidChanged=stops(20,true)
  assert(m20>=2 and saidChanged==0,string.format('tyres really changed at each stop, threshold 20 %%: %d stops, %d line(s) « non changes »',m20,saidChanged))
  assert(K.strategyTyreKeptShare==0.5 and K.strategyTyreCheckMin==0.25)
 end
 -- S2-8 : course aux tours, 60 IA, 600 images sans rien de neuf : ni tri des temps au tour ni chaîne fabriquée (avant : un
 -- tri et une chaîne par image) ; course au temps : la fenêtre effective est la même qu'avec la durée de tour de référence.
 tests.LOCK_PITS_NO_SORT_LAP_RACE_205=function()
  local e,f=F.scene('C',61)
  local p=C.defaults('C'); p.section_rules=true; p.mandatoryStops=1; p.pitWindowOpenPct=20; p.pitWindowClosePct=95
  local run=C.distanceDefault('C',p,{mandatoryManual=true},C.effective('C',p,{}))
  f.sessionLaps=20; f.leaderLaps=3; f.timedRace=false; f.sessionMinutes=0; f.pitWindowStart=0; f.pitWindowEnd=0; f.started=true
  local t=Pits.new(); local lines=0; t.note=function(_,text) if text:find('fenetre d arret ajustee',1,true) then lines=lines+1 end end
  for i=1,f.count do f.cars[i].lap=3 end
  for k=1,5 do Pits.update(t,f,e.commands,run,'C',100+k/60,1,nil,false) end
  for i=1,f.count do t.cars[i].lapTime=90+i*0.1 end
  local sorts,formats=0,0; local sort,format=table.sort,string.format
  table.sort=function(...) sorts=sorts+1; return sort(...) end
  string.format=function(...) formats=formats+1; return format(...) end
  local ok,err=pcall(function() for k=1,600 do Pits.update(t,f,e.commands,run,'C',101+k/60,1,nil,false) end end)
  table.sort=sort; string.format=format; assert(ok,err)
  assert(sorts==0 and formats==0,string.format('lap race, 60 AI, 600 frames with nothing happening: %d table.sort calls, %d string.format calls',sorts,formats))
  assert(lines==1 and math.abs(t.close-(20-K.pitCloseLaps)/20)<1e-9,'adjusted window said once, as before (95 % closes K.pitCloseLaps laps before the end): '..lines..' line(s), close '..t.close)
  -- Course au temps : même fenêtre effective que M.effective avec la durée de tour de référence.
  f.sessionLaps=0; f.timedRace=true; f.sessionMinutes=30; f.left=1500
  local t2=Pits.new(); t2.note=function() end
  Pits.update(t2,f,e.commands,run,'C',200,1,nil,false)
  for i=1,f.count do t2.cars[i].lapTime=90+i*0.1 end
  Pits.update(t2,f,e.commands,run,'C',200.1,1,nil,false)
  local o,c,_,callBy=Pits.effective(0.2,0.95,f,Pits.refLap(t2,f))
  assert(Pits.refLap(t2,f)>0 and c<0.95 and t2.open==o and t2.close==c and t2.callBy==callBy,'timed race: effective window still computed from the reference lap')
 end
 -- S2-13 : retenue à la sortie de l'emplacement (prête à partir depuis…) oubliée avec la session.
 tests.LOCK_PIT_RELEASE_RESET_205=function()
  local e,f=F.scene('C',3)
  local a=f.cars[2]; a.pit=true; a.inPitBox=true; a.kmh=K.boxReleaseStill+1
  Pits.releaseGuard(e.pits,f,e.commands,10,e.log)
  assert(e.pits.release and e.pits.release[2].readyAt==10,'scene: car ready to leave its box, date kept')
  Pits.reset(e.pits,20)
  assert(e.pits.release==nil,'release state of the previous session kept')
  a.kmh=0; Pits.releaseGuard(e.pits,f,e.commands,21,e.log)
  assert(e.pits.release[2].readyAt<0,'new session: the car is not ready until it moves again')
 end
end
-- ---------------------------------------------------------------------------------------------------------------
-- Pénalités et sanctions (relecture, src/penalties.lua et src/sanctions.lua).
do
 local P=require('src/perception')
 local Pe=require('src/penalties')
 local Sanctions=require('src/sanctions')
 -- S1-1 : relance arrêtée après un drapeau rouge : une place due pendant le tour de relance (à rendre d'abord, délai
 -- K.aiGiveBackMax s) est abandonnée quand la grille se forme (avant : son délai courait pendant la retenue, l'IA était
 -- sanctionnée « delai depasse » à l'extinction des feux, voiture doublée revenue devant elle sur la grille).
 tests.LOCK_GRID_NO_AI_OWE_205=function()
  local e,f=F.scene('C',3); local p=e.run
  p.aiPenalties=true
  local t=Pe.new()
  local inc={cars=e.incidents.cars,neutral=true,red=false,neutralMode='fcy',safetyPhase='none',safety=0,standing='none'}
  F.place(f,1,5000,100)
  local now=0
  local function frame(a2,a3,kmh)
   F.place(f,2,a2,kmh or 100); F.place(f,3,a3,kmh or 100)
   for i=1,3 do P.refresh(e.perception,f.cars,f.count,i,f.length) end
   return Pe.ai(t,f,p,'C',inc,e.states,e.perception.rows,now)
  end
  while now<K.passGiveBack+2 do frame(0,20); now=now+0.5 end
  frame(40,20)
  assert(t.ai.owe[2]==3 and (t.ai.count[2] or 0)==0,'scene: restart lap, place owed first, no sanction')
  for _=1,10 do now=now+0.5; frame(40,20) end
  inc.neutral=false; inc.standing='grid'
  now=now+0.5; assert(frame(0,20,0)==nil,'grid: nothing judged')
  assert(t.ai.owe[2]==nil and t.ai.oweUntil[2]==nil,'place owed dropped when the grid forms')
  local dropped=0; for _,n in ipairs(t.ai.notes) do if n.kind=='dropped' and n.i==2 and n.j==3 and n.why=='depart arrete' then dropped=dropped+1 end end
  assert(dropped==1,'dropped place noted once (standing start): '..dropped)
  for _=1,100 do now=now+0.5; assert(frame(0,20,0)==nil,'grid: nothing judged') end
  inc.standing='lights'
  for _=1,20 do now=now+0.5; assert(frame(0,20,0)==nil,'lights: nothing judged') end
  inc.standing='go'
  now=now+0.5; local events=frame(1,22,20)
  assert(events==nil and (t.ai.count[2] or 0)==0,string.format('AI 2 sanctioned at lights out for the place owed before the grid: infractions %d, AI 3 is %.0f m ahead of it',t.ai.count[2] or 0,f.cars[3].z-f.cars[2].z))
  -- Hors grille : place rendue constatée même à l'échéance (voiture doublée de nouveau devant : rendue, jamais sanctionnée).
  local t2=Pe.new(); t=t2; inc.standing='none'; inc.neutral=true; now=0
  while now<K.passGiveBack+2 do frame(0,20); now=now+0.5 end
  frame(40,20); assert(t2.ai.owe[2]==3,'scene: place owed')
  now=now+K.aiGiveBackMax+1; local late=frame(0,20)
  assert(late==nil and (t2.ai.count[2] or 0)==0 and t2.ai.owe[2]==nil,'place given back, seen at the deadline: no sanction')
  -- Jamais rendue : sanction à l'échéance, comme avant.
  local t3=Pe.new(); t=t3; now=0
  while now<K.passGiveBack+2 do frame(0,20); now=now+0.5 end
  frame(40,20); assert(t3.ai.owe[2]==3,'scene: place owed')
  now=now+K.aiGiveBackMax+1; frame(40,20)
  assert((t3.ai.count[2] or 0)==1,'never given back: sanctioned at the deadline, as before')
 end
 -- S1-6 : sauvegarde des sanctions avec un nombre mal formé : la ligne est écartée, jamais d'erreur (avant : erreur levée,
 -- les rappels de l'app n'étaient plus posés pour ce chargement).
 tests.LOCK_SANCTIONS_RESTORE_CORRUPT_205=function()
  local t=Sanctions.new()
  local ok,err=pcall(Sanctions.restore,t,'0\n2,car_2,1.2.3,1,-,0,0,0\n3,car_3,7.5,2,drive,1,0,0',0)
  assert(ok,'Sanctions.restore raised on a corrupt time field: '..tostring(err))
  assert(t.pending and #t.pending.rows==1 and t.pending.rows[1].index==3 and t.pending.rows[1].time==7.5 and t.pending.rows[1].kind=='drive','corrupt line dropped, sound line kept')
 end
 -- S1-7 : coupure des gaz d'AC pour les limites de piste du joueur : annoncée « limites de piste » (avant : « virage
 -- coupé », le texte de la pénalité des virages coupés), dans les deux langues.
 tests.LOCK_LIMITS_THROTTLE_TEXT_205=function()
  local Lf=require('src/lang'); local Le=require('src/lang_en')
  local e,f=F.scene('C',4)
  for k,v in pairs({sanPlayerTrackLimits=true,sanPlayerPenalty='throttle',sanTrackWarnings=0}) do e.profiles.C[k]=v end
  E.changed(e); F.tick(e,f,0.1)
  e.penaltyCap=true
  local a=f.cars[1]; a.wheelsOut=4; a.offtrack=true; F.tick(e,f,1); a.wheelsOut=0; a.offtrack=false; F.tick(e,f,0.1)
  local c=e.sanctions.cars[1]
  assert(c.cutRequest==e.penalties.requestId and c.cutRequest>0,'scene: AC throttle cut requested for track limits')
  local first=e.sanctions.events[1]
  assert(first and (first.text:find('limites de piste',1,true) or first.text:find('track limits',1,true)) and not first.text:find('virage coup',1,true) and not first.text:find('corner cut',1,true),'announced as a track-limits penalty: '..tostring(first and first.text))
  local fr=string.format(Lf.sanctionTexts.limitsThrottle,'x',5); local en=string.format(Le.sanctionTexts.limitsThrottle,'x',5)
  assert(fr:find('limites de piste',1,true) and not fr:find('virage',1,true) and en:find('track limits',1,true) and not en:find('corner',1,true),'texts: '..fr..' | '..en)
 end
end
return tests
