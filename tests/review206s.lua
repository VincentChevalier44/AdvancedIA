-- 2.0.6 (passe 35, course multiclasse d'un joueur du 28 novembre, 36 à 38 IA, CSP 0.3.2 : IA dépannées par l'app restées
-- à leur stand jusqu'à la fin ; essais et qualifications : « reste aux stands » à plus de 10 min de la fin, sorties
-- tardives après l'attente prévue ; décision du pilote du 1er décembre) : IA dépannée protégée du renvoi de CSP jusqu'à sa
-- sortie de la voie des stands (src/engine.lua, M.towBack), durée du tour d'un passage d'après le meilleur tour réel et
-- demande d'arrêt levée avant la fin de l'attente (src/runs.lua). Chargé par tests/extended.lua. Noms LOCK_*_206
-- (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local J=require('src/journal')
local K=C.K
local tests={}
-- Constantes de la passe 35 (valeurs de repli : le même test tourne sur un arbre d'avant la passe, où il doit échouer
-- par son comportement).
local function backLog() return K.towBackLog or 90 end
local function liftLead() return K.runsLiftLead or 2 end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function lines(e,text) local out={}; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then out[#out+1]=r.message end end return out end

tests.K_206S=function()
 assert(K.towBackLog==90 and K.runsLiftLead==2 and K.runsLiftLead>=K.weatherPeriod,'pass-35 constants')
end

-- Course (règles d'endurance : FCY, réparations aux stands), déplacement de CSP en service : joueur à -6000 m, voiture 2 à
-- -4000 m, voiture 3 à 1000 m, voiture 4 à -2000 m ; toutes à 150 km/h.
local function scene(mode)
 local e,f=F.scene('C',4); local p=e.profiles.C
 p.neutralization=mode or 'fcy'; p.redFlagEnabled=false; p.pitRepair=true
 E.changed(e); e.startedAt=-1000; e.teleportCap=true
 F.place(f,1,-6000,150); F.place(f,2,-4000,150); F.place(f,3,1000,150); F.place(f,4,-2000,150)
 F.tick(e,f,1)
 return e,f,e.incidents
end
local function frame(e,f,z,kmh,susp) local a=F.place(f,3,z,kmh,3.7); a.damageSuspension=susp or 0; F.place(f,4,-2000,150); F.tick(e,f,1/60); return a end
-- Dépannage vu par l'instantané à l'image suivante : voiture 3 à son stand (saut de position).
local function towed(e,f) local a=f.cars[3]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0; a.teleport=true; F.tick(e,f,1/60); a.teleport=false end
-- Applicateur sur le faux hôte, physics.preventAIFromRetiring posée pour le test (absente du faux hôte), voiture 3 seule
-- commandée ; rendu par done().
local function applier()
 local host=require('tests/host').create(true)
 physics.preventAIFromRetiring=function(index) assert(host.cars[index] and host.cars[index].isAIControlled); host.noRetires=host.noRetires or {}; host.noRetires[index]=(host.noRetires[index] or 0)+1 end
 local A=require('src/applier'); local a=A.new(); assert(A.access(a))
 local function apply(e,f,now)
  local saved={}; for i=1,f.count do saved[i]=e.commands[i].active; if i~=3 then e.commands[i].active=false end end
  A.apply(a,f,e.commands,e.g,now)
  for i=1,f.count do e.commands[i].active=saved[i] end
 end
 local function done() require('src/grid').retireGuard=false; physics.preventAIFromRetiring=nil end
 return host,a,apply,done
end
-- Scène de la course (voiture 19, 9733 s) : IA intacte arrêtée en piste, ses redémarrages sans effet (« ne repart pas
-- apres 3 essai(s) »), dépannée à son stand ; carrosserie touchée (réparation à l'emplacement). Renvoie l'image du dépannage.
local function macera(e,f,t)
 local d=t.cars[3]
 for _=1,90*60 do frame(e,f,1000,0,0); if d.cannot then break end end
 assert(tostring(d.cannot):find('^ne repart pas apres %d essai'),'scene: intact car, no restart after its attempts ('..tostring(d.cannot)..')') -- 2.0.8-test2h22 : un seul essai sur la trajectoire (décision du pilote du 7 décembre)
 for _=1,math.floor(((K.unfitTowMax or 3)+1)*60) do if e.commands[3].recover then break end; frame(e,f,1000,0,0) end
 assert(e.commands[3].recover and e.states[3].retirePending==nil,'scene: intact car towed, never retired (pass 31, Q2)')
 f.cars[3].damageBody=60
end

-- IA intacte dépannée en course : protégée du renvoi de CSP à chaque image tant qu'elle est dans la voie des stands
-- (commande et appel de CSP), retenues de l'app levées au plus tard à la fin de la réparation, aucune demande d'arrêt ni
-- impulsion d'arrêt de l'app ensuite ; une ligne quand elle repart ; plus de protection en piste. Jamais retirée tant
-- qu'elle peut rouler. Restée aux stands : une ligne de diagnostic, une fois, K.towBackLog s après la dernière retenue.
tests.LOCK_TOWED_AI_LEAVES_BOX_206=function()
 local e,f,t=scene('fcy'); macera(e,f,t)
 local host,app,apply,done=applier()
 local ok,err=pcall(function()
  apply(e,f,t.now)
  assert(host.teleports==1,'towed once (CSP)')
  towed(e,f); local arrival=t.now
  local cmd=e.commands[3]; local pc=e.pits.cars[3]
  assert(cmd.noRetire==true,'towed AI in its pit box kept from CSP retirement')
  -- Séjour à l'emplacement : protégée à chaque image ; retenues de l'app finies au plus tard à la fin de la réparation.
  local repair=pc.repairTime or 0
  assert(repair>0,'scene: a repair at the box ('..repair..')')
  local free=nil; local frames=0
  for _=1,math.floor((repair+5)*60) do
   F.tick(e,f,1/60); apply(e,f,t.now); frames=frames+1
   assert(cmd.noRetire==true,'protected every frame in its pit box')
   assert(not cmd.rulePit and not cmd.stopHold and not cmd.scPark,'no pit request, no stop hold, not parked')
   if not cmd.pitHold and not free then free=t.now end
  end
  assert(free and free-arrival<=repair+0.5,'app holds over within the repair time ('..tostring(free and free-arrival)..' / '..repair..')')
  assert((host.noRetires and host.noRetires[2] or 0)>=frames,'CSP asked every frame not to retire it ('..tostring(host.noRetires and host.noRetires[2])..' / '..frames..')')
  assert((host.stops[2] or 0)==0 and host.pitRequests[2]~=true,'no stop pulse, no pit request of the app left')
  assert(not e.states[3].retired and not e.states[3].retirePending,'never retired while it can drive')
  -- Elle repart : voie des stands (encore protégée), puis piste : une ligne, plus de protection.
  local a=f.cars[3]; a.inPitBox=false; a.kmh=40; a.speed=40/3.6; F.tick(e,f,1/60)
  assert(cmd.noRetire==true,'still protected in the pit lane')
  a.pit=false; F.place(f,3,1500,80); F.tick(e,f,1/60)
  local text=string.format('IA de nouveau en piste %.0f s apres son depannage, Driver_3',t.now-arrival)
  assert(count(e,'IA de nouveau en piste')==1 and count(e,text)==1,'one line when it is back on track ('..table.concat(lines(e,'IA de nouveau'),' | ')..')')
  assert(J.english(text)==string.format('AI back on track %.0f s after its recovery, Driver_3',t.now-arrival),tostring(J.english(text)))
  F.tick(e,f,1/60)
  assert(cmd.noRetire~=true and pc.backAt==nil,'no protection once back on track')
  assert(count(e,'IA encore aux stands')==0,'no diagnostic for a car that left')
 end)
 done(); assert(ok,err)
 -- Jamais repartie : protégée tout du long, une ligne de diagnostic K.towBackLog s après la dernière retenue de l'app,
 -- une seule, avec ce qui est vu (retraite de CSP lue pour elle, demande d'arrêt de l'app et d'AC).
 -- 2.0.8-test2g (décision du pilote du 6 décembre, questionnaire 4 : IA restée à son emplacement replacée une fois puis
 -- abandonnée, LOCK_TOWED_AI_REPLACED_BOX_208 ; même accord que le témoin « stuck in its pit box » du verrou 207) : cette
 -- partie reste vraie avec ce replacement coupé (K.towReplaceBox=false, comportement de la 2.0.7.1).
 local savedBox=K.towReplaceBox; K.towReplaceBox=false
 local okBox,errBox=pcall(function()
 local g,h,u=scene('fcy'); macera(g,h,u)
 towed(g,h); local arrival=u.now
 local cmd=g.commands[3]; local pc=g.pits.cars[3]
 local last=arrival
 for _=1,math.floor((pc.repairTime+backLog()-2)*60) do F.tick(g,h,1/60); assert(cmd.noRetire==true,'protected while it stays'); if cmd.pitHold then last=u.now end end
 assert(count(g,'IA encore aux stands')==0,'no diagnostic before K.towBackLog s without an app hold')
 h.cars[3].towRetired=true; h.cars[3].requestingPit=false
 for _=1,4*60 do F.tick(g,h,1/60) end
 local got=lines(g,'IA encore aux stands')
 assert(#got==1,'one diagnostic line ('..#got..')')
 local since,free=got[1]:match('^IA encore aux stands (%d+) s apres son depannage %(a son emplacement, (%d+) s sans retenue de l app, 0 km/h ; demande d arret de l app: indisponible ; impulsion d arret de l app: indisponible ; demande d arret AC: non ; reparation AC: non ; retraite CSP: oui%), Driver_3$')
 assert(since and math.abs(tonumber(since)-(last+backLog()-arrival))<=1 and math.abs(tonumber(free)-backLog())<=1,'diagnostic text, K.towBackLog s after the last app hold: '..got[1])
 assert(J.english(got[1])==string.format('AI still in the pits %s s after its recovery (in its pit box, %s s without an app hold, 0 km/h; app pit request: unavailable; app stop pulse: unavailable; AC pit request: no; AC repair: no; CSP retirement: yes), Driver_3',since,free),tostring(J.english(got[1])))
 for _=1,30*60 do F.tick(g,h,1/60) end
 assert(count(g,'IA encore aux stands')==1 and cmd.noRetire==true,'once; still protected')
 -- Joueur ramené à son stand : jamais suivi ni protégé.
 local p=h.cars[1]; p.pit=true; p.inPitBox=true; p.kmh=0; p.teleport=true; F.tick(g,h,1/60); p.teleport=false; F.tick(g,h,1/60)
 assert(g.pits.cars[1].backAt==nil and g.commands[1].noRetire~=true,'never the player')
 end)
 K.towReplaceBox=savedBox; assert(okBox,errBox)
end

-- Témoin (passe 31) : IA cassée dépannée sous VSC en course : abandon, garée à son stand, jamais protégée du renvoi,
-- jamais « de nouveau en piste » ni diagnostic, même longtemps après.
tests.LOCK_TOWED_BROKEN_STAYS_206=function()
 local e,f,t=scene('vsc'); local d=t.cars[3]
 for _=1,600 do frame(e,f,1000,0,0.56); if d.cannot then break end end
 assert(d.cannot=='suspension cassee','scene: broken car')
 for _=1,math.floor(((K.unfitTowMax or 3)+1)*60) do if e.commands[3].recover then break end; frame(e,f,1000,0,0.56) end
 assert(e.commands[3].recover and e.states[3].retirePending=='cassee','scene: towed, retirement pending')
 towed(e,f)
 for _=1,math.floor((backLog()+20)*60) do
  F.tick(e,f,1/60)
  assert(e.commands[3].noRetire~=true,'a retired car is never protected from retirement')
 end
 assert(e.states[3].retired and e.commands[3].scPark and e.commands[3].parkReason=='retired','retired, parked at its box (pass 31)')
 assert(count(e,'IA de nouveau en piste')==0 and count(e,'IA encore aux stands')==0,'no back-on-track line, no diagnostic')
end

-- Essais et qualifications (passages en piste) : voiture 2 à son emplacement, pneus et carburant connus.
local function runs(profile,left)
 local e,f=F.scene(profile,3)
 e.profiles[profile].qualiRuns=true; E.changed(e)
 f.left=left or 1000
 local a=f.cars[2]
 a.id='lotus_exos'; a.tyresKnown=true; a.compoundIndex=1
 a.tyreNames={[0]='H',[1]='M',[2]='S',[3]='SS'}; a.dryCompounds={[0]=true,[1]=true,[2]=true,[3]=true}
 a.fuel=40; a.maxFuel=60; a.fuelPerLap=2.5; a.lastLap=0; a.bestLap=0
 F.place(f,2,500,150)
 return e,f,a
end
-- Un tour vraiment roulé sous les yeux de l'app (src/engine.lua, passe 34) : ligne passée, `dur` s en piste, ligne de
-- nouveau, temps d'AC égal à la durée mesurée.
local function realLap(e,f,a,dur)
 local lap=a.lap
 a.lap=lap+1; F.tick(e,f,1); a.lap=lap+2; a.lastLap=dur+1
 for _=1,math.floor(dur*60+0.5) do F.tick(e,f,1/60) end
 a.lap=lap+3; F.tick(e,f,1/60); a.lastLap=dur; F.tick(e,f,0.5)
end
-- Rentrée : voie des stands, emplacement, arrêtée ; le dernier tour d'AC compte l'attente et l'arrêt d'avant (inflated).
local function boxed(e,f,a,inflated) a.pit=true; F.tick(e,f,0.2); a.inPitBox=true; a.kmh=0; a.speed=0; a.lastLap=inflated; F.tick(e,f,0.2) end

-- Dernier tour d'AC gonflé par l'attente à l'emplacement (400 s pour un tour de 100 s) : le passage prévu se fonde sur le
-- meilleur tour réel ; à 10 min de la fin, il tient (aucun « reste aux stands »). Sans tour réel connu : comme avant.
-- Qualifications : jamais un passage qui finirait après le drapeau.
tests.LOCK_RUNS_LAP_ESTIMATE_206=function()
 for _,profile in ipairs({'P','Q'}) do
  local e,f,a=runs(profile,1000)
  F.tick(e,f,0.5)
  a.lap=4; realLap(e,f,a,100)
  local r=e.bestLap.cars[2]
  assert(r and math.abs(r.best-100)<1e-6,profile..': scene: real lap known ('..tostring(r and r.best)..')')
  f.left=600; boxed(e,f,a,400)
  local c=e.runs.cars[2]
  assert(count(e,'reste aux stands')==0 and not c.stay,profile..': a run still fits with 10 min left (inflated last lap ignored)')
  local fit=math.floor(600/(100*K.runsTimeMargin))-1
  assert(c.planned>=1 and c.planned<=fit,profile..': run within the time left ('..c.planned..' / '..fit..')')
  assert((c.planned+1)*100*K.runsTimeMargin+(c.waitUntil-e.time)<=600+1e-6,profile..': out-lap, laps and wait before the flag')
 end
 -- Qualifications, 200 s : un tour de sortie et un tour lancé ne tiennent plus (le dernier essai compte) : reste.
 do
  local e,f,a=runs('Q',1000); F.tick(e,f,0.5); a.lap=4; realLap(e,f,a,100)
  f.left=200; boxed(e,f,a,400)
  assert(e.runs.cars[2].stay and count(e,'reste aux stands')==1,'qualifying: no run that would end after the flag')
 end
 -- Plateau plus rapide (60 s, une autre IA) : son propre meilleur tour réel (100 s) compte d'abord ; qualifications,
 -- 200 s : reste aux stands (le tour du plateau ferait tenir un passage).
 do
  local e,f,a=runs('Q',1000); F.tick(e,f,0.5); a.lap=4; realLap(e,f,a,100)
  local o=f.cars[3]
  e.bestLap.cars[3]={id=o.identity or o.id,lap=-1,seen=e.time,at=nil,clean=false,lv=0,gr=0,cu=0,t=0,old=-1,best=60}; e.bestLap.field=60
  f.left=200; boxed(e,f,a,400)
  assert(e.runs.cars[2].stay and count(e,'reste aux stands')==1,'qualifying: its own best real lap (100 s) first, not the faster field (60 s)')
 end
 -- Aucun tour réel connu : comme avant (dernier tour d'AC).
 do
  local e,f,a=runs('P',1000); F.tick(e,f,0.5)
  f.left=600; a.lap=9; boxed(e,f,a,400)
  assert(e.runs.cars[2].stay and count(e,'reste aux stands')==1,'no real lap known: as before')
 end
end

-- Qualifications : tour de rentrée appelé par l'app (demande d'arrêt écrite), arrêt à l'emplacement, attente prévue : la
-- demande d'arrêt de l'app est levée pendant l'attente, voiture encore retenue, avant la fin de l'attente ; à la fin de
-- l'attente, plus aucune retenue ni impulsion d'arrêt ni demande de l'app : la voiture peut partir à l'heure prévue.
tests.LOCK_RUNS_EXIT_ON_TIME_206=function()
 local host=require('tests/host').create(true)
 local A=require('src/applier'); local app=A.new(); assert(A.access(app))
 local e,f,a=runs('Q',2000)
 a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0
 local function step(seconds) for _=1,math.floor(seconds/0.1+0.5) do F.tick(e,f,0.1); A.apply(app,f,e.commands,e.g,e.time) end end
 step(0.5)
 -- Tour de sortie, tour lancé, tour de rentrée : arrêt demandé, écrit.
 a.pit=false; a.inPitBox=false; a.kmh=150; a.speed=150/3.6; a.lap=5; step(K.qualiOutGrace+1)
 a.lap=6; step(0.5); a.lap=7; step(1.5)
 local cmd=e.commands[2]
 assert(cmd.rulePit and host.pitRequests[1]==true,'scene: in-lap, pit request written')
 a.pit=true; step(0.3); a.inPitBox=true; a.kmh=0; a.speed=0; step(0.3)
 local c=e.runs.cars[2]
 local wait=c.waitUntil-e.time
 assert(cmd.pitHold and wait>liftLead()+1,'scene: held in the box for the planned wait ('..wait..')')
 -- Attente : retenue ; demande d'arrêt levée au plus tard à la fin de l'attente moins une période, voiture encore retenue.
 local lifted=nil
 while e.time<c.waitUntil-0.05 do
  step(0.1)
  if host.pitRequests[1]~=true and not lifted then lifted=e.time; assert(cmd.pitHold,'lifted while the car is still held') end
 end
 assert(lifted and lifted<=c.waitUntil-liftLead()+K.weatherPeriod+0.25,'pit request lifted before the end of the wait ('..tostring(lifted and c.waitUntil-lifted)..' s before)')
 assert(lifted>=c.waitUntil-liftLead()-0.25,'not before the last K.runsLiftLead s of the wait')
 -- Fin de l'attente : plus de retenue, plus d'impulsion d'arrêt, plus de demande : départ à l'heure prévue.
 step(0.3)
 assert(not cmd.pitHold and (host.stops[1] or 0)==0 and host.pitRequests[1]~=true,'free to leave on time after the planned wait')
 assert(count(e,'emplacement de nouveau')==0,'no rebox')
end

-- 2.0.6 (passe 35b, décisions du pilote du 2 décembre : Q1 b, Q4 « meilleur de sa classe », réparation d'AC finie).
tests.K_206S_B=function()
 assert(K.towGapNoRetire==true and K.rejoinNoRetire==true and K.rejoinNoRetireMax==60,'pass-35b constants')
end

-- Course, IA intacte arrêtée hors piste loin de la trajectoire (écartée après K.offClearTime s, dépannée comme bloquée à
-- K.stuckRecoverTime s) : protégée du renvoi de CSP à chaque image de l'attente du dépannage (protection d'incident finie),
-- jusqu'au dépannage ; dépannage tout juste fait, emplacement pas encore signalé par AC : protégée ; à son emplacement :
-- suivi de la passe 35. Au-delà de K.rejoinNoRetireMax s d'immobilité : plus protégée. Sans dépannage possible : comme
-- avant. IA cassée dans la même attente : jamais protégée.
local function parked(e,f,susp)
 local car=F.place(f,3,1000,0,20); car.offtrack=true; car.wheelsOut=4; car.splineLat=20; car.damageSuspension=susp or 0
 F.place(f,4,-2000,150); F.tick(e,f,1/60)
 return car
end
tests.LOCK_TOW_GAP_NO_RETIRE_206=function()
 local e,f,t=scene('fcy'); local c=t.cars[3]
 local gap,frames,recover=false,0,false
 for _=1,math.floor((K.stuckRecoverTime+5)*60) do
  parked(e,f)
  if e.commands[3].recover then recover=true; break end
  if c.parked and not c.incident then
   gap=true; frames=frames+1
   assert(e.commands[3].noRetire==true,'intact car waiting for its tow kept from CSP retirement (incident over, '..string.format('%.1f',c.still or 0)..' s still)')
  end
 end
 assert(gap and frames>=60*(K.stuckRecoverTime-K.offClearTime-1),'scene: dismissed 15 s, then waiting for the tow ('..frames..' frames)')
 assert(recover and e.commands[3].recoverReason=='bloquee' and e.commands[3].noRetire==true,'tow frame: still protected')
 -- Dépannage fait, AC signale la voie des stands avant l'emplacement : protégée ; à son emplacement : suivi de la passe 35.
 local a=f.cars[3]; a.pit=true; a.inPitBox=false; a.kmh=0; a.speed=0; a.teleport=true; F.tick(e,f,1/60); a.teleport=false
 assert(e.commands[3].noRetire==true,'towed, pit box not flagged yet: protected')
 a.inPitBox=true; F.tick(e,f,1/60)
 assert(e.commands[3].noRetire==true and e.pits.cars[3].backAt,'in its pit box: pass-35 protection')
 -- Borne : K.rejoinNoRetireMax s d'immobilité (réduite le temps du test).
 local max=K.rejoinNoRetireMax
 local ok,err=pcall(function()
  local g,h,u=scene('fcy'); local d=u.cars[3]; K.rejoinNoRetireMax=K.offClearTime+3
  local seenOn,seenOff=false,false
  for _=1,math.floor((K.stuckRecoverTime-1)*60) do
   parked(g,h)
   if d.parked and not d.incident then
    local stalled=math.max(d.still or 0,d.stuckFor or 0)
    if stalled<K.rejoinNoRetireMax-0.05 then seenOn=seenOn or g.commands[3].noRetire==true; assert(g.commands[3].noRetire==true,'within the bound')
    elseif stalled>=K.rejoinNoRetireMax then seenOff=true; assert(g.commands[3].noRetire~=true,'bounded at K.rejoinNoRetireMax s') end
   end
  end
  assert(seenOn and seenOff,'scene: both sides of the bound')
 end)
 K.rejoinNoRetireMax=max; assert(ok,err)
 -- Dépannage impossible (déplacement de CSP absent) : comme avant, aucune protection après l'incident.
 do
  local g,h,u=scene('fcy'); g.teleportCap=false; local d=u.cars[3]
  for _=1,math.floor((K.offClearTime+5)*60) do parked(g,h); if d.parked and not d.incident then assert(g.commands[3].noRetire~=true,'no tow possible: as before') end end
 end
 -- IA cassée dans la même attente : jamais protégée.
 do
  -- (avant son verdict, la protection d'incident d'avant, K.rejoinNoRetire, s'applique comme à toute IA accidentée)
  local g,h,u=scene('fcy'); local d=u.cars[3]; local after=0
  for _=1,math.floor((K.stuckRecoverTime+5)*60) do
   parked(g,h,0.56)
   if not (d.incident and not d.cannot) then after=after+1; assert(g.commands[3].noRetire~=true,'broken car never protected once the incident protection is over') end
   if g.commands[3].recover then break end
  end
  assert(after>0,'scene: broken car past its verdict')
 end
 -- IA cassée arrêtée en piste, voiture juste derrière : dépannage différé (au plus K.unfitTowMax s), jamais protégée.
 do
  local g,h,u=scene('fcy'); local d=u.cars[3]; local after=0
  for _=1,math.floor(((K.unfitTowMax or 3)+3)*60) do
   local a=F.place(h,3,1000,0,3.7); a.damageSuspension=0.56; F.place(h,4,975,80); F.tick(g,h,1/60)
   if g.commands[3].recover then break end
   if d.cannot then after=after+1; assert(g.commands[3].noRetire~=true,'broken car whose tow waits for the car behind: never protected') end
  end
  assert(after>0,'scene: broken car waiting for its tow ('..after..')')
 end
end

-- Qualifications, deux classes (motifs) : IA sans tour réel de la session, dernier tour d'AC gonflé (400 s) : le meilleur
-- tour réel de SA classe fixe le passage (110 s : 600 s restants, il tient ; 230 s restants, il ne tient pas alors que
-- celui du plateau, 95 s, tiendrait) ; une seule classe : celui du plateau ; aucun tour réel : comme avant.
local function classes(multi,left,laps)
 local e,f=F.scene('Q',4)
 local p=e.profiles.Q; p.qualiRuns=true; p.multiClass=multi; p.classPatterns='proto:1,gt:2'; E.changed(e)
 f.cars[2].id='gt_sub'; f.cars[3].id='gt_mate'; f.cars[4].id='proto_fast'
 local a=f.cars[2]
 a.tyresKnown=true; a.compoundIndex=1; a.tyreNames={[0]='H',[1]='M',[2]='S',[3]='SS'}; a.dryCompounds={[0]=true,[1]=true,[2]=true,[3]=true}
 a.fuel=40; a.maxFuel=60; a.fuelPerLap=2.5; a.lastLap=0; a.bestLap=0
 F.place(f,2,500,150); F.place(f,3,2500,150); F.place(f,4,4500,150)
 F.tick(e,f,K.classPeriod+1)
 -- Meilleurs tours réels de la session (tableau de la passe 34, rempli ici sans rouler les tours) : voiture 3 et 4.
 if laps then
  e.bestLap.cars[3]={id='gt_mate',lap=-1,seen=e.time,at=nil,clean=false,lv=0,gr=0,cu=0,t=0,old=-1,best=110}
  e.bestLap.cars[4]={id='proto_fast',lap=-1,seen=e.time,at=nil,clean=false,lv=0,gr=0,cu=0,t=0,old=-1,best=95}
  e.bestLap.field=95
 end
 f.left=left; a.pit=true; F.tick(e,f,0.2); a.inPitBox=true; a.kmh=0; a.speed=0; a.lastLap=400; F.tick(e,f,0.2)
 return e,f,e.runs.cars[2]
end
tests.LOCK_RUNS_LAP_FALLBACK_CLASS_206=function()
 do
  local e,f,c=classes(true,600,true)
  assert(e.incidents.classes==2 and e.states[2].class==2 and e.states[3].class==2 and e.states[4].class==1,'scene: two classes')
  assert(not c.stay and count(e,'reste aux stands')==0,'its class best real lap makes the run fit (600 s left)')
 end
 do
  local e,f,c=classes(true,230,true)
  assert(c.stay and count(e,'reste aux stands')==1,'its class lap (110 s), not the field (95 s): no run with 230 s left')
 end
 do
  local e,f,c=classes(false,230,true)
  assert(e.incidents.classes~=2,'scene: one class')
  assert(not c.stay and count(e,'reste aux stands')==0,'one class: the field best real lap (95 s), the run fits')
 end
 do
  local e,f,c=classes(true,600,false)
  assert(c.stay and count(e,'reste aux stands')==1,'nobody has a real lap: as before (AC laps)')
 end
end

-- Qualifications : AC encore au travail (réparation, ou plein / pneus) au moment de lever la demande d'arrêt : elle reste
-- posée jusqu'à la fin du travail ou la sortie de l'emplacement (comme avant la passe 35) ; travail fini dans les
-- K.runsLiftLead dernières secondes : levée, voiture encore retenue.
tests.LOCK_RUNS_LIFT_AFTER_REPAIR_206=function()
 local function run(field,upto)
  local host=require('tests/host').create(true)
  local A=require('src/applier'); local app=A.new(); assert(A.access(app))
  local e,f,a=runs('Q',2000)
  a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0
  local function step(seconds) for _=1,math.floor(seconds/0.1+0.5) do F.tick(e,f,0.1); A.apply(app,f,e.commands,e.g,e.time) end end
  step(0.5)
  a.pit=false; a.inPitBox=false; a.kmh=150; a.speed=150/3.6; a.lap=5; step(K.qualiOutGrace+1)
  a.lap=6; step(0.5); a.lap=7; step(1.5)
  assert(e.commands[2].rulePit and host.pitRequests[1]==true,'scene: in-lap, pit request written')
  a.pit=true; step(0.3); a.inPitBox=true; a.kmh=0; a.speed=0; a[field]=true; step(0.3)
  local c=e.runs.cars[2]; local cmd=e.commands[2]
  local lifted=nil
  while e.time<c.waitUntil-0.05 do
   if upto and e.time>=c.waitUntil-upto then a[field]=false end
   step(0.1)
   if host.pitRequests[1]~=true and not lifted then lifted=e.time; assert(cmd.pitHold,'lifted while still held') end
  end
  return host,e,f,a,c,lifted,step
 end
 -- AC répare toute l'attente : demande encore posée à la fin de l'attente, levée à la sortie de l'emplacement.
 local host,e,f,a,c,lifted,step=run('repairingNative',nil)
 assert(lifted==nil and host.pitRequests[1]==true,'AC still repairing: request kept through the wait')
 a.repairingNative=false; a.inPitBox=false; a.kmh=20; a.speed=20/3.6; step(1.5)
 assert(host.pitRequests[1]~=true,'lifted once the car has left its box (as before pass 35)')
 -- Plein ou pneus d'AC en cours : de même.
 host,e,f,a,c,lifted=run('servingNative',nil)
 assert(lifted==nil and host.pitRequests[1]==true,'AC still serving (fuel or tyres): request kept')
 -- Réparation finie 1,5 s avant la fin : levée dans les K.runsLiftLead dernières secondes, voiture encore retenue.
 host,e,f,a,c,lifted=run('repairingNative',1.5)
 assert(lifted and lifted>=c.waitUntil-1.5-0.05 and lifted<=c.waitUntil-1.5+K.weatherPeriod+0.25,'repair over: lifted before the end of the wait ('..tostring(lifted and c.waitUntil-lifted)..' s before)')
end
return tests
