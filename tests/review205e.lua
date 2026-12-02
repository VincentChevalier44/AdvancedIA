-- 2.0.5 e (relecture adversariale du 18 novembre, troisième passe : tour de formation, banc des configurations du
-- relecteur E) : verrous des corrections. Noms terminés par _205. Chargé par tests/extended.lua. Chaque verrou échoue sur
-- l'arbre d'avant cette passe et passe après.
--
-- Banc cinématique S du tour de formation, de la grille et des feux : copie de celui de tests/review205c.lua (IA qui
-- suivent les limites, retenues et freins de l'app ; le joueur suit une fonction).
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local K=C.K
local Convoy=require('src/convoy')
local CK=Convoy.CK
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
local function follow(s)
 local g=s.e.grid
 if s.e.incidents.standing=='grid' or s.e.incidents.standing=='lights' then local d=G.gap(g,s.f,1); if d<=1 then return 0 end; return math.min(100/3.6,math.sqrt(2*3*math.max(0,d-0.5))) end
 return 100/3.6
end
local stuckLine='immobile piste libre devant elle'
-- Tour de formation, IA en tête (voiture 2 : le joueur en pole ne mène jamais le tour) qui ne quitte jamais sa place :
-- le peloton la double et la grille se forme quand il a bouclé le tour, bien avant K.neutralMax s (avant : la voiture
-- restait le meneur du tour, qui ne finissait qu'à K.neutralMax s) ; la ligne « immobile » est écrite une seule fois
-- (avant : réécrite à chaque voiture qui la doublait) ; le repère de la fiche de la voiture ne survit ni à la grille ni
-- à un changement de session.
tests.LOCK_FORMATION_STUCK_LEADER_205=function()
 local sim=S.new({n=6}); sim.frozen[2]=true; sim.playerSpeed=follow
 local e=sim.e; local flagged,led,dropped=false,0,0
 sim.each=function(s)
  local c=s.e.incidents.cars[2]; local inc=s.e.incidents
  if c.formStuck then
   flagged=true
   if inc.relaunchLeader==2 then led=led+1 end -- une image : la fiche est lue à l'image suivante
  elseif flagged and inc.formation and inc.standing~='grid' and inc.standing~='lights' then dropped=dropped+1 end
 end
 local ok=S.run(sim,K.neutralMax*0.5,function(s) return s.e.incidents.standing=='grid' end)
 assert(ok,string.format('AI at the head never leaves its place: no grid after %.0f s (leader of the lap: car %s)',e.time,tostring(e.incidents.relaunchLeader))..S.log(e,{'immobile','fin du tour'}))
 assert(e.time<K.neutralMax*0.5,'grid formed well before K.neutralMax')
 assert(flagged,'the stationary car is flagged on its incidents record')
 assert(dropped==0,'flagged for as long as it is stationary, whatever drives past in front of it ('..dropped..' frames unflagged)')
 assert(led<=1 and e.incidents.relaunchLeader~=2,'the stationary car is not the leader of the formation lap once flagged ('..led..' frames)')
 assert(S.count(e,stuckLine)==1,'line written exactly once: '..S.count(e,stuckLine)..S.log(e,{'immobile'}))
 S.run(sim,0.5)
 assert(e.incidents.cars[2].formStuck==nil and not e.convoy.stuck[2],'mark cleared when the strict single file of the lap stops (grid)')
 -- La voiture qui avance un peu (au pas : en dessous de K.rejoinSpeed, elle ne devient pas un incident en s'arrêtant) puis
 -- cale de nouveau dans le même tour : de nouveau repérée, la ligne n'est pas réécrite.
 sim=S.new({n=6}); sim.frozen[2]=true; sim.playerSpeed=follow; e=sim.e
 S.run(sim,CK.stuckTime+4)
 assert(e.incidents.cars[2].formStuck==true and S.count(e,stuckLine)==1,'scene: flagged, one line')
 sim.frozen[2]=false; sim.each=function(s) s.v[2]=math.min(s.v[2],6/3.6) end; S.run(sim,3); sim.each=nil
 assert(sim.v[2]*3.6>CK.stopKmh and e.incidents.cars[2].formStuck==nil and not e.convoy.stuck[2],'moving again: counted again at once, mark cleared')
 sim.frozen[2]=true; S.run(sim,CK.stuckTime+4)
 assert(e.incidents.formation and e.incidents.cars[2].formStuck==true,string.format('stalled again in the same lap: flagged again (formation %s, still %.1f s, speed %.1f, ahead %s)',tostring(e.incidents.formation),e.convoy.still[2] or -1,sim.v[2],tostring((Convoy.ahead(e,sim.f,2,false)))))
 assert(S.count(e,stuckLine)==1,'line written once per car and per formation lap: '..S.count(e,stuckLine))
 -- Changement de session pendant le tour : rien ne reste sur la fiche de la voiture.
 -- (moteur joué sans les contrôles de mouvement latéral de F.tick : la nouvelle session pose chaque IA sur le côté de sa
 -- place de grille alors que le banc laisse les voitures côte à côte en piste ; ce n'est pas l'objet de ce verrou)
 local f=sim.f; f.session=f.session+1; f.started=false
 for _=1,30 do F.sense(f); E.step(e,f,1/60); assert(e.errors==0,'unhandled car error') end
 assert(not e.incidents.formation and e.incidents.cars[2].formStuck==nil and not e.convoy.stuck[2],'mark forgotten with the session')
end
-- Joueur en pole qui met 8 s à partir au feu vert du tour de formation puis roule : aucune voiture ne le double, aucune
-- ligne « immobile » (avant : tout le peloton le doublait après 5 s). Joueur immobile 30 s : le peloton part après
-- CK.stuckTime = 20 s, pas avant.
tests.LOCK_FORMATION_PLAYER_SLOW_AWAY_205=function()
 local sim=S.new({n=6}); local e=sim.e; local t0=e.time
 sim.playerSpeed=function(s) if s.e.time-t0<8 then return 0 end; return follow(s) end
 local passed=nil
 sim.each=function(s) if s.e.incidents.formation then for i=2,6 do if s.z[i]>=s.z[1] and not passed then passed=string.format('car %d ahead of the player at %.1f s',i,s.e.time-t0) end end end end
 local ok=S.run(sim,K.neutralMax*0.5,function(s) return s.e.incidents.standing=='grid' end)
 assert(ok,'scene: the lap ends with the grid')
 assert(not passed,'player away after 8 s: '..tostring(passed))
 assert(S.count(e,stuckLine)==0,'player away after 8 s: no line'..S.log(e,{'immobile'}))
 -- Joueur immobile 30 s.
 sim=S.new({n=6}); e=sim.e; t0=e.time
 sim.playerSpeed=function(s) if s.e.time-t0<30 then return 0 end; return follow(s) end
 local z0={}; for i=1,6 do z0[i]=sim.z[i] end
 S.run(sim,CK.stuckTime-2)
 assert(e.incidents.formation,'scene: formation lap running')
 for i=2,6 do assert(sim.z[i]<sim.z[1] and sim.z[i]-z0[i]<10,string.format('player still for %d s: car %d waits behind him (moved %.1f m)',CK.stuckTime-2,i,sim.z[i]-z0[i])) end
 assert(S.count(e,stuckLine)==0 and e.incidents.cars[1].formStuck==nil,'nothing said before CK.stuckTime s')
 S.run(sim,10)
 assert(S.count(e,stuckLine)==1 and e.incidents.cars[1].formStuck==true,'said once at CK.stuckTime s'..S.log(e,{'immobile'}))
 for i=2,6 do assert(sim.z[i]-z0[i]>20,string.format('player still for 30 s: car %d has left after CK.stuckTime s (moved %.1f m at %d s)',i,sim.z[i]-z0[i],CK.stuckTime+8)) end
 S.run(sim,6)
 assert(e.incidents.cars[1].formStuck==nil,'player driving again: counted again')
end
-- ---------------------------------------------------------------------------------------------------------------
-- Banc des configurations (relecteur E).
-- Garde de sortie des stands (src/director.lua) : derrière une voiture qui est un obstacle (sous la vitesse d'obstacle
-- depuis K.obstacleTime s), plus de borne de la garde (elle tombait à 0 km/h : arrêt complet en piste à côté de
-- l'obstacle jusqu'à la fin de la garde) ; derrière une voiture qui roule, la garde ne change pas (rattrapage borné).
tests.LOCK_PIT_GUARD_OBSTACLE_205=function()
 local function scene(profile,gap,lateral,frontKmh)
  local e,f=F.scene(profile,3); C.preset(profile=='J' and 'Circuit' or 'Essais',profile,e.profiles[profile]); E.changed(e); F.tick(e,f,1/60)
  F.place(f,1,5000,100); F.place(f,3,gap+4.4,frontKmh,lateral); F.place(f,2,-200,60)
  f.cars[2].pit=true; F.tick(e,f,K.obstacleTime+1) -- la voiture de devant est arrêtée depuis plus de K.obstacleTime s
  f.cars[2].pit=false; F.place(f,2,0,90); e.states[2].nextPerception=0
  F.tick(e,f,0.5)
  assert(e.time<e.states[2].pitGuardUntil,'guard still running')
  return e.commands[2]
 end
 for _,profile in ipairs({'J','P'}) do
  for _,case in ipairs({{30,0},{30,2.5},{10,2.5},{60,-2.5}}) do
   local cmd=scene(profile,case[1],case[2],0)
   assert(cmd.active and cmd.speedLimit>=K.trafficMinSpeed,string.format('%s, stopped car %d m ahead, %.1f m aside: speed limit %.1f km/h',profile,case[1],case[2],cmd.speedLimit))
  end
  local moving=scene(profile,30,0,40)
  assert(moving.speedLimit<=40+K.pitGuardAllowance+1e-6,profile..': bounded catch-up behind a moving car kept ('..moving.speedLimit..')')
  local close=scene(profile,10,0,40)
  assert(close.speedLimit<=40-K.pitGuardBack+1e-6,profile..': slower than a moving car too close ('..close.speedLimit..')')
 end
end
-- Dépannage au stand (src/applier.lua, recover) : l'instantané de l'image croit encore la voiture en piste ; aucune
-- commande de pilotage (décalage, vitesse limite, niveau, agressivité, prudence) ne suit le dépannage dans la même image
-- (règle D12 : aucune commande aux stands). tests/host.lua déplace la voiture aussitôt et refuse une telle écriture ;
-- Caps.call masque le refus : compté ici.
tests.LOCK_TOW_NO_COMMAND_205=function()
 local A=require('src/applier')
 local host=require('tests/host').create(true); local e,f=F.scene('J'); local a=A.new(); assert(A.access(a))
 for _,cmd in ipairs(e.commands) do cmd.active=false end
 local cmd=e.commands[3]
 f.cars[3].aiLevel=host.cars[2].aiLevel; f.cars[3].aiAggression=host.cars[2].aiAggression -- valeurs rendues : celles du jeu
 cmd.active=true; cmd.offset=0.4; cmd.level=0.9; cmd.aggression=0.4; cmd.caution=1.5; cmd.speedLimit=120; cmd.yellowLimit=K.unlimitedSpeed
 A.apply(a,f,e.commands,e.g,1)
 assert(math.abs((host.offsets[2] or 0)-0.4)<1e-9 and host.speedLimits[2]==120,'driven on the track')
 local failures=a.caps.failureCount or 0
 cmd.recover=true; cmd.recoverReason='en piste'; cmd.recoverStill=30; cmd.offset=0.6; cmd.speedLimit=90; cmd.caution=2
 A.apply(a,f,e.commands,e.g,2)
 assert(host.teleports==1 and host.cars[2].isInPit,'towed to its pit')
 assert((a.caps.failureCount or 0)==failures,string.format('command written to the towed car in the same frame: %d write(s) refused by the game (offset %s, top speed %s)',(a.caps.failureCount or 0)-failures,tostring(a.caps.offset.error),tostring(a.caps.speed.error)))
 assert(math.abs(host.offsets[2]-0.4)<1e-9 and host.speedLimits[2]==120,'nothing written after the tow')
 -- Image suivante : l'instantané montre la voie des stands, la restitution habituelle prend le relais.
 f.cars[3].pit=true; f.cars[3].inPitBox=true; f.cars[3].kmh=0; cmd.recover=false; cmd.active=false
 for k=1,40 do A.restore(a,f,true,2+k*0.05); A.apply(a,f,e.commands,e.g,2+k*0.05) end -- comme le fichier d'entrée à chaque image
 assert(math.abs(host.offsets[2])<1e-9 and host.speedLimits[2]>=K.unlimitedSpeed,'given back to the game in the pit lane')
 assert((a.caps.failureCount or 0)==failures,'no refused write during the restitution: '..tostring(a.caps.level.error)..' / '..tostring(a.caps.aggression.error)..' / '..tostring(a.caps.caution.error))
end
-- Mesure du sens latéral (src/calibration.lua) : quand la mesure rend elle-même son décalage (fin de la mesure en
-- piste, annulation en piste), elle note la voiture (restoredIndex) : le fichier d'entrée remet à zéro le suivi de
-- l'applicateur (cas d'intégration LOCK_SIGN_MEASURE_RECORD_205). Dans la voie des stands rien n'est noté : le décalage
-- y est rendu par l'applicateur (laneRelease), qui a besoin de son suivi.
tests.LOCK_SIGN_MEASURE_RESTORED_205=function()
 local Calibration=require('src/calibration'); local Caps=require('src/caps')
 local function bench()
  local _,f=F.scene('J',3); local writes={}
  local cap=Caps.new({present=function() return true end,write=function(name,index,value) writes[#writes+1]=name..':'..index..':'..tostring(value); return true end})
  local g=C.validateGlobals({schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=0,sideSign=0}); g.signProvisional=false
  local c=Calibration.new()
  F.place(f,1,-1000,100); F.place(f,2,0,180); F.place(f,3,120,180)
  for i=1,3 do local a=f.cars[i]; a.sideDot=-1; a.lx=0; a.lz=1; a.cornerYaw=1; a.pit=false; a.offtrack=false end
  Calibration.step(c,f,cap,g,0); assert(c.index==2 and c.restoredIndex==nil,'scene: measurement started ('..tostring(c.phase)..')')
  return f,cap,c,g,writes
 end
 -- Fin de la mesure en piste, sans conclusion (la voiture n'a pas bougé) : décalage rendu par la mesure, voiture notée.
 local f,cap,c,g,writes=bench()
 Calibration.step(c,f,cap,g,K.calibrationTime+0.1)
 assert(c.index==0 and c.phase=='inconclusive' and g.offsetSign==0,'scene: measurement ended without a conclusion ('..tostring(c.phase)..')')
 assert(writes[#writes]=='offset:1:0','scene: offset given back by the measurement ('..tostring(writes[#writes])..')')
 assert(c.restoredIndex==2,'measured car noted when the measurement gives its offset back: '..tostring(c.restoredIndex))
 -- Annulation en piste : de même.
 f,cap,c,g,writes=bench()
 assert(Calibration.cancel(c,f,cap,g)==true and c.index==0 and writes[#writes]=='offset:1:0','scene: cancelled on the track, offset given back')
 assert(c.restoredIndex==2,'measured car noted at a cancel on the track: '..tostring(c.restoredIndex))
 -- Voie des stands : mesure abandonnée, rien de rendu par la mesure, rien de noté.
 f,cap,c,g,writes=bench(); local n=#writes
 f.cars[2].pit=true; Calibration.step(c,f,cap,g,1)
 assert(c.index==0 and #writes==n and c.restoredIndex==nil,'pit lane: offset left to the applier, nothing noted')
 f,cap,c,g,writes=bench(); n=#writes
 f.cars[2].pit=true
 assert(Calibration.cancel(c,f,cap,g)==true and #writes==n and c.restoredIndex==nil,'cancel in the pit lane: nothing noted')
end
-- Journal (src/util.lua, anneau) : une seconde chargée de lignes INFO (K.logRate) ne chasse plus les lignes WARN et
-- ERROR de cette seconde ; un flot de lignes WARN reste borné (même limite, comptée à part). Textes des lignes factices :
-- ceux que tests/journal_coverage.py reconnaît comme écrits par les bancs (flood<n>, ligne <n>, row).
tests.LOCK_LOG_RATE_KEEPS_ERRORS_205=function()
 local U=require('src/util')
 local q=U.newLog(K.logLines,K.logRate,K.logDedup)
 for i=1,K.logRate+5 do U.log(q,10.2,'INFO','ligne '..i,-1) end
 assert(q.serial==K.logRate,'INFO lines still limited to K.logRate per second')
 U.log(q,10.9,'ERROR','row',-1); U.log(q,10.95,'WARN','row',-1)
 local kept=0; for k=1,q.limit do if q[k].level=='ERROR' or q[k].level=='WARN' then kept=kept+1 end end
 assert(kept==2,'WARN and ERROR lines dropped by the rate limiter: kept '..kept..' of 2')
 U.log(q,10.96,'ERROR','row',-1)
 assert(q.serial==K.logRate+2,'same line within K.logDedup s still written once')
 for i=1,1000 do U.log(q,10.97,'WARN','flood'..i,-1) end
 assert(q.serial==2*K.logRate,'a flood of WARN lines is still bounded: '..q.serial)
 U.log(q,11.1,'INFO','ligne 9001',-1); U.log(q,11.2,'WARN','flood9001',-1)
 assert(q.serial==2*K.logRate+2,'both counts start again at the next second')
end
return tests
