-- 2.1.0 (cahier des charges du pilote du 14 décembre) : tests de la version (noms terminés par _210). Chargé par
-- tests/extended.lua.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end

-- Pack F1 2005 de The Race Project (lu chez le pilote le 14 décembre) : un dossier de voiture par écurie, deux skins, un
-- par pilote ; champ team du skin différent entre les deux pilotes de Renault. Écurie = dossier partagé par exactement
-- deux voitures (au moins deux dossiers ainsi) ; secours : champ team ; série monomarque : aucune écurie.
tests.LOCK_TEAMS_210=function()
 assert(K.teams==true and K.teamPeriod==5 and K.mateAggression==0.8 and K.teamShare==0.6)
 local function scene(ids,teams)
  local e,f=F.scene('C',#ids); E.changed(e)
  for i,id in ipairs(ids) do f.cars[i].id=id; f.cars[i].team=teams and teams[i] or nil end
  e.teamsAt=nil; E.teamsUpdate(e,f,e.time)
  return e,f
 end
 local e=scene({'f1_2005_renault_r25','f1_2005_renault_r25','f1_2005_ferrari_f2005','f1_2005_ferrari_f2005','f1_2005_minardi_ps05','f1_2005_minardi_ps05'},
  {'renault','Mild Seven Renault F1 Team','Scuderia Ferrari Marlboro','Scuderia Ferrari Marlboro','Minardi F1 Team','Minardi F1 Team'})
 assert(e.teamMate[1]==2 and e.teamMate[2]==1 and e.teamMate[3]==4 and e.teamMate[5]==6,'one folder per team: teammates (Renault with two team names)')
 assert(count(e,'coequipiers: 3 ecuries reconnues (dossier de voiture)')==1,'one line')
 e=scene({'cup_car','cup_car','cup_car','cup_car'})
 assert(e.teamMate[1]==0 and e.teamMate[2]==0 and count(e,'coequipiers')==0,'one-make series: no teams')
 e=scene({'a','b','c','d','e'},{'Red','Red','Blue','Blue',''})
 assert(e.teamMate[1]==2 and e.teamMate[3]==4 and e.teamMate[5]==0 and count(e,'(ecurie du skin)')==1,'fallback: skin team shared by two cars')
 e=scene({'a','a','b','c'})
 assert(e.teamMate[1]==0,'a single pair is not a team field')
 local D=require('src/director')
 e=scene({'f1_2005_renault_r25','f1_2005_renault_r25','f1_2005_bar_007','f1_2005_bar_007','x'})
 assert(D.isMate(e,1,2) and D.isMate(e,2,1) and D.isMate(e,3,4) and not D.isMate(e,1,3) and not D.isMate(e,1,5) and not D.isMate(e,1,0),'isMate')
 local keep=K.teams; K.teams=false; local off=D.isMate(e,1,2); K.teams=keep; assert(not off,'switch off: no teammates')
 -- Relecture du 14 décembre : grille mélangée (deux modèles pris par deux voitures sur dix voitures : 40 %) : aucune
 -- écurie ; quatre voitures en paires sur six (67 %) : écuries ; nouvelle séance : ligne écrite de nouveau.
 e=scene({'a','a','b'})
 assert(e.teamMate[1]==0 and count(e,'coequipiers')==0,'a single pair: no teams')
 e=scene({'a','a','b','b','c','d','e','f','g','h'})
 assert(e.teamMate[1]==0 and e.teamMate[3]==0 and count(e,'coequipiers')==0,'mixed grid, pairs cover 40 % of the cars: no teams')
 local f2
 e,f2=scene({'a','a','b','b','c','d'})
 assert(e.teamMate[1]==2 and e.teamMate[3]==4 and e.teamMate[5]==0 and count(e,'coequipiers: 2 ecuries')==1,'pairs cover 67 %: teams')
 -- (Le journal écarte une ligne identique trop proche : relue une minute plus tard.)
 f2.session=(f2.session or 0)+1; e.teamMate[1]=0; E.teamsUpdate(e,f2,e.time+60)
 assert(e.teamMate[1]==2 and e.teamsSession==f2.session and count(e,'coequipiers: 2 ecuries')==2,'new session: read again at once, line written again ('..count(e,'coequipiers: 2 ecuries')..')')
end
-- Coéquipiers en piste : jamais de défense contre son coéquipier (scène de la cassure d'aspiration de la 1.42, la voiture
-- de derrière étant son coéquipier) ; une ligne ; sans écurie : la défense de toujours.
tests.LOCK_TEAM_NO_DEFENSE_210=function()
 local function run(mates)
  local keep=K.towChance; K.towChance=1
  local ok,res=pcall(function()
   local e,f=F.scene('C',4); e.p.personalLineJitter=0; E.changed(e)
   F.place(f,1,-4000,100); F.place(f,2,1000,200); F.place(f,3,1000-15-4.4,200); F.place(f,4,-8000,100)
   for k=1,f.count do f.cars[k].lap=2 end
   F.tick(e,f,1/60)
   local m=e.aero; for b=1,m.bins do local x=(b-0.5)/m.bins; m.st[b]=(x>=0.5 and x<0.55) and 0 or 1; m.seen[b]=K.towMapSeen end; m.at=-math.huge
   if mates then f.cars[2].id='team_a'; f.cars[3].id='team_a'; f.cars[1].id='team_b'; f.cars[4].id='team_b' end
   e.teamsAt=nil
   local defended=false
   for _=1,60 do F.tick(e,f,1/60,true); if e.states[2].state=='DEFEND' then defended=true end end
   return {defended,count(e,'coequipiers')}
  end)
  K.towChance=keep
  assert(ok,res)
  return res[1],res[2]
 end
 local d=run(false); assert(d,'no teams: the usual defence')
 local dm=run(true); assert(not dm,'teammate behind: never a defence')
end
-- Cahier des charges (axe 5, « aléas aux stands ») : arrêt demandé allongé, voiture arrêtée, hors service d'AC (écrou lent
-- ou incident, tiré par la graine), une ligne ; seul le temps réellement ajouté est retiré de la perte apprise d'un arrêt.
-- Relecture du 14 décembre : demande mémorisée en piste (règles ou stratégie), état oublié avec la session, rien d'ajouté
-- quand l'arrêt minimal réglé couvre déjà le temps tiré.
tests.LOCK_PIT_VARIANCE_210=function()
 assert(K.pitVariance==true and K.pitSlowShare==0.15 and K.pitRareShare==0.02 and K.pitSlowMin==1.5 and K.pitRareMax==10)
 local Pits=require('src/pits')
 local keep=K.pitSlowShare; K.pitSlowShare=1
 local ok,err=pcall(function()
  local function stop(minPit,asked,service)
   service=service or 30
   local e,f=F.scene('C',3); local p=e.profiles.C; p.strategyEnabled=true; p.strategySmart=true; p.minPitTime=minPit or 0; p.mandatoryStops=0; E.changed(e); f.started=true; F.tick(e,f,0.2)
   local a=f.cars[2]; local pc=e.pits.cars[2]
   -- En piste, arrêt demandé par la stratégie à l'image d'avant (cmd.stratCalled), puis arrivée à l'emplacement.
   F.place(f,2,400,150); if asked~=false then e.commands[2].stratCalled=true end
   if asked=='damage' then e.commands[2].rulePit=true; e.commands[2].damageCalled=true; e.commands[2].slowCalled=true end
   F.tick(e,f,1/60)
   local held,early=0,0
   for k=1,30*60 do F.place(f,2,500,0); a.pit=true; a.inPitBox=true; a.requestingPit=asked=='damage'; a.servingNative=k<service; F.tick(e,f,1/60); if e.commands[2].pitHold then held=held+1/60; if k<service then early=early+1 end end end
   local line=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('stands: arret de Driver_2 allonge de',1,true) then line=line+1 end end
   return e,f,pc,held,line,early
  end
  local e,f,pc,held,line,early=stop()
  local drawn=pc.extraTime
  assert(early==0,'never held while AC is still servicing the car ('..early..' frames)')
  assert(pc.extraAsked==true and pc.extraTime>=K.pitSlowMin and pc.extraTime<=K.pitSlowMax,'stop asked on track, slow nut drawn ('..tostring(pc.extraTime)..')')
  assert(math.abs(held-pc.extraTime)<0.1,'held for the drawn time after the service ('..held..' s for '..pc.extraTime..')')
  assert(line==1 and math.abs(pc.extraDone-pc.extraTime)<0.1,'one line, time really added kept for the learned loss ('..pc.extraDone..')')
  -- Perte apprise : le temps ajouté retiré du passage.
  local Pitloss=require('src/pitloss'); local pl=e.pitloss; pl.samples=0; pl.known=false
  pc.extraDone=5
  local c=pl.cars[2]; c.timed=true; c.lane=true; c.at=e.time-35; c.spline=0.9; c.served=true; c.bad=false
  local a=f.cars[2]; a.pit=false; a.inPitBox=false; a.spline=0.05; a.teleport=false
  Pitloss.update(pl,e,f,e.time)
  assert(pl.known and math.abs(pl.laneTime-30)<0.1,'5 s added by the drawn delay never learned ('..tostring(pl.laneTime)..')')
  -- Nouvelle session : état des aléas oublié.
  Pits.reset(e.pits,e.time); assert(pc.extraDone==0 and pc.extraTime==0 and pc.extraSeen==nil and pc.askedTrack==false,'forgotten with the session')
  -- Sans demande d'arrêt (voiture garée à son stand) : jamais allongée.
  local _,_,pn,heldN,lineN=stop(0,false); assert(heldN==0 and lineN==0 and pn.extraAsked==false,'no stop request: never lengthened')
  -- Tour 2 de la relecture : arrêt demandé pour des dégâts (réparation) : jamais allongé.
  local _,_,pd,heldD,lineD=stop(0,'damage'); assert(heldD==0 and lineD==0 and pd.extraAsked==false,'damage call, AC request flag on at the box: never lengthened ('..heldD..')')
  -- Arrêt minimal réglé de 20 s : retenue de 20 s exactement, rien d'ajouté ni de retiré de la perte apprise.
  -- Tour 3 : arrêt minimal qui couvre une partie du temps tiré : seul le reste est ajouté, écrit et compté ; il en reste
  -- moins de K.pitExtraMin s : rien d'ajouté, rien d'écrit.
  -- (Temps tiré : 2,28 s. Arrêt minimal de 2 s, service de 0,5 s : le tirage finit à 2,78 s, 0,78 s ajouté. Arrêt minimal
  -- de 3 s, service de 0,9 s : il finit à 3,18 s, 0,18 s : sous le minimum.)
  assert(drawn>2.1 and drawn<2.5,'(drawn time of the scene: '..drawn..')')
  local eP,_,pp,_,lineP=stop(2)
  local rest=0.5+drawn-2
  assert(lineP==1 and math.abs(pp.extraDone-rest)<0.1 and math.abs(eP.pits.extraTotal-pp.extraDone)<0.05,'part covered by the minimum pit time: only the rest is added and counted ('..pp.extraDone..' for '..rest..', '..tostring(eP.pits.extraTotal)..')')
  local eQ,_,pq,_,lineQ=stop(3,nil,54)
  assert(lineQ==0 and pq.extraDone==0 and (eQ.pits.extraCount or 0)==0,'under K.pitExtraMin left: nothing added, nothing written ('..pq.extraDone..')')
  local _,_,pm,heldM,lineM=stop(20)
  assert(math.abs(heldM-20)<0.1 and pm.extraDone==0 and lineM==0,'minimum pit time covers the drawn time: nothing added, nothing written ('..heldM..' s, '..pm.extraDone..', '..lineM..')')
 end)
 K.pitSlowShare=keep
 assert(ok,err)
end
-- Cahier des charges (axe 5, undercut actif) : à moins de 0,8 s derrière une voiture plus lente 3 tours de suite, arrêt
-- prévu dans 4 tours au plus : arrêt avancé tout de suite, une ligne ; voiture devant plus rapide ou d'allure égale (marge
-- de 1 %), tours derrière la voiture de sécurité, grille (tour 0, à l'arrêt) : rien.
tests.LOCK_STUCK_UNDERCUT_210=function()
 local S=require('src/strategy')
 assert(K.stuckUndercut==true and K.stuckGap==0.8 and K.stuckLaps==3 and K.stuckUndercutLaps==4 and K.stuckMinKmh==60 and K.stuckPaceMargin==0.01)
 local function run(theirPace,dirty,lap0,kmh,dist)
  local e,f=F.scene('C',3); e.profiles.C.strategyEnabled=true; e.profiles.C.strategyUndercut=true; E.changed(e); f.started=true; F.tick(e,f,0.2)
  F.place(f,2,1000,kmh or 200); F.place(f,3,1000+(dist or 15),kmh or 200); F.place(f,1,-3000,150)
  e.states[2].freePace=60; e.states[3].freePace=theirPace
  e.states[2].nextPerception=0; F.tick(e,f,1/60)
  e.states[2].freePace=60; e.states[3].freePace=theirPace
  local c=e.strategy.cars[2]; c.stops=1; c.planned=true; c.wanted=false
  lap0=lap0 or 10
  for lap=lap0,lap0+2 do f.cars[2].lap=lap; c.nextLap=lap0+4; c.lastLapDirty=dirty==true; e.perception.rows[2].front=0; for j=1,e.perception.rows[2].count do if e.perception.rows[2].neighbors[j].index==3 then e.perception.rows[2].front=j end end; S.stuckUndercut(e.strategy,e,f,c,f.cars[2],2,e.run,e.time) end
  local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('bloque derriere Driver_3 depuis 3 tours',1,true) then n=n+1 end end
  return c.wanted==true and c.cause=='undercut',n
 end
 local w,n=run(55); assert(w and n==1,'stuck 3 laps behind a slower car: stop brought forward, one line')
 assert(not run(65),'faster car ahead: no stop')
 assert(not run(59.7),'same pace within the margin: no stop')
 assert(not run(55,true),'laps behind the safety car: never counted')
 assert(run(55,false,10,200,9),'(nose to tail at speed: judged)')
 assert(not run(55,false,0),'from the grid: lap 0 never counted (two laps only)')
 assert(not run(55,false,10,30,9),'nose to tail but crawling (under K.stuckMinKmh): never judged')
 -- La neutralisation est vue par le moteur à chaque image.
 local e,f=F.scene('C',3); e.profiles.C.strategyEnabled=true; E.changed(e); f.started=true; F.tick(e,f,0.2)
 local c=e.strategy.cars[2]; e.incidents.neutral=true; c.lapDirty=false; S.update(e.strategy,e,f,e.time,1/60)
 assert(c.lapDirty==true,'neutralisation seen by the engine: lap marked')
 -- Tour 3 de la relecture : et à la ligne suivante, ce tour fini est « sale » (lu par M.stuckUndercut), le nouveau est propre.
 e.incidents.neutral=false; f.cars[2].lap=(f.cars[2].lap or 0)+1; S.update(e.strategy,e,f,e.time,1/60)
 assert(c.lastLapDirty==true and c.lapDirty==false,'at the next line: the finished lap is dirty, the new one clean')
 f.cars[2].lap=f.cars[2].lap+1; S.update(e.strategy,e,f,e.time,1/60)
 assert(c.lastLapDirty==false,'one clean lap later: clean again')
end
-- Cahier des charges (axe 5, arrêt de réparation). Relecture du 14 décembre : dans src/damagepit.lua (dégâts lus en
-- roulant, gardes des arrêts pour dégâts). Dégâts sous les seuils d'appel mais réels (75 km/h d'impact), tours propres
-- plus lents de 2,5 s que le dernier tour d'avant les dégâts, 2 tours de suite : appelée, une ligne ; éraflure, voiture
-- intacte lente (pneus usés), tours sous neutralisation : jamais.
tests.LOCK_REPAIR_STOP_210=function()
 -- Décision du pilote du 14 décembre : livré éteint ; le code reste vérifié, allumé le temps du test.
 assert(K.repairStop==false,'off by default (pilot decision of 14 Dec)')
 local keepRepair=K.repairStop; K.repairStop=true
 local okR,errR=pcall(function()
 assert( K.repairLoss==2.5 and K.repairLaps==2 and K.repairLossBody==75 and K.repairLossSuspension==0.04 and K.repairLossBody<K.damagePitBody)
 local DP=require('src/damagepit')
 local function run(body,slow,neutral,o)
  o=o or {}
  local e,f=F.scene(o.profile or 'C',o.cars or 5); local p=e.profiles[o.profile or 'C']; p.damagePit=true; p.section_accidents=true; p.pitRepair=true; E.changed(e); f.started=true
  f.sessionLaps=o.laps or 30; f.timedRace=false
  local S=o.who or 2; local a=f.cars[S]; local base=o.base or 90
  -- Un tour : la ligne franchie par toutes les IA (dernier tour connu ; les trois autres IA, intactes, donnent l'allure du
  -- peloton), puis 5 s de roulage ; les dégâts arrivent en cours de tour (lus en roulant par le module, une voiture par
  -- image, toutes les K.damagePitScanPeriod s).
  local function lap(n,last,field)
   if field==0 then field=nil end
   a.lastLap=last
   for j=2,f.count do if j~=S then f.cars[j].lastLap=base+(j-3)*0.3+(field or 0)+(n<=1 and (o.start or 0) or 0) end end
   for _=1,5*60 do
    F.place(f,1,-3000,150); for j=2,f.count do if j~=S then F.place(f,j,1000+j*400,150); f.cars[j].lap=n end end; F.place(f,S,1000,180); a.lap=n
    -- Par le moteur ; sous neutralisation (le moteur la recalcule à chaque image) : le module seul, drapeau tenu.
    if neutral and e.incidents.neutral then e.time=e.time+1/60; e.incidents.neutral=true; DP.step(e,f,e.time,false) else F.tick(e,f,1/60) end
   end
  end
  -- Six tours intacte : sa place dans le peloton est connue (référence : médiane de trois tours pris peloton stable).
  a.damageBody=0
  if o.start then lap(1,base+o.start) end
  -- (o.wobble : peloton qui alterne +wobble s un tour sur deux pendant les tours intacts ; o.blip : dernier tour intact
  -- plus lent de blip s.)
  for n=2,6 do lap(n,base,o.wobble and n%2==0 and o.wobble or nil) end; lap(7,base+0.2+(o.blip or 0))
  a.damageBody=body; a.damageSuspension=o.susp or 0; lap(7,base+0.2+(o.blip or 0))
  if neutral then e.incidents.neutral=true end
  -- Tour 8 : celui de l'accident (jamais compté) ; puis trois tours jugés.
  local s=o.slows or {slow,slow,slow}
  local r=o.ramp or 0
  lap(8,base+12,(o.field or 0)+r); lap(9,base+0.2+s[1]+2*r,(o.field or 0)+2*r); lap(10,base+0.2+s[2]+3*r,(o.field or 0)+3*r); lap(11,base+0.2+s[3]+4*r,(o.field or 0)+4*r)
  local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('degats: Driver_'..S..' perd',1,true) then n=n+1 end end
  return e.commands[S].damageCalled==true,n,e
 end
 local called,n=run(100,3.5); assert(called and n==1,'real damage under the call threshold, 3.5 s lost twice: repair stop, one line')
 assert(not run(40,3.5),'a scratch: no stop')
 assert(not run(0,3.5),'intact car, slow laps (worn tyres): no stop')
 assert(not run(100,1.0),'damaged but hardly slower: no stop')
 local calledN,_,eN=run(100,3.5,true)
 assert(not calledN and eN.damagePit.cars[2].slowLaps==0,'slow laps under a neutralisation: never counted ('..tostring(eN.damagePit.cars[2].slowLaps)..')')
 -- Relecture du 14 décembre (mutations) : un seul tour lent entre deux tours normaux : rien ; dégâts de suspension :
 -- 0,02 : rien ; 0,05 : appelée.
 assert(not run(100,0,false,{slows={3.5,0,3.5}}),'slow laps not in a row: no stop')
 assert(not run(0,3.5,false,{susp=0.02}),'light suspension damage: no stop')
 assert(run(0,3.5,false,{susp=0.05}),'suspension damage over K.repairLossSuspension: repair stop')
 -- Tour 2 de la relecture : arrêt qui ne se rembourse pas avant l'arrivée (13 tours : 2 tours restants, 7 s à gagner pour
 -- plus de 25 s perdus) : jamais ; tour long (480 s) : 2,5 s de perte ne suffisent pas (2,5 % du tour : 12 s).
 assert(not run(100,3.5,false,{laps=13}),'not worth it before the finish: no stop')
 assert(not run(100,3.5,false,{base=480}),'long lap, small relative loss: no stop')
 assert(run(100,13,false,{base=480}),'long lap, loss over 2.5 % of the lap: repair stop')
 -- Tout le peloton ralentit autant (pluie) : la perte commune n'est pas une perte due aux dégâts.
 assert(not run(100,6,false,{field=6}),'whole field slower by as much: no stop')
 assert(run(100,6,false,{field=1}),'field slower by 1 s, car by 6 s: repair stop')
 -- Tour 3 de la relecture : le peloton franchit la ligne avant elle (voiture 5) : même verdict dans les deux sens ;
 -- sans peloton (une seule autre IA) : jamais jugée, même plus lente de 6 s. Tour 4 : peloton qui s'améliore (piste qui
 -- sèche : 6 s plus vite, elle seulement 2,5 s) : chaque voiture étant rapportée à son meilleur tour, qui s'améliore
 -- avec elle, cette perte-là n'est pas vue : jamais d'appel (prudence voulue : jamais d'appel à tort).
 assert(not run(100,6,false,{field=6,who=5}),'field crossing the line first, all slower by as much: no stop')
 assert(run(100,3.5,false,{who=5}),'field crossing the line first, 3.5 s lost: repair stop')
 assert(not run(100,-2.5,false,{field=-6}),'field getting faster: a hidden loss is not called (never a false call)')
 assert(not run(100,6,false,{cars=3}),'no field to compare with: never judged')
 -- Tour 4 : peloton instable (averse qui arrive : chaque tour 3 s plus lent pour tout le monde) : aucun tour compté.
 assert(not run(100,0,false,{ramp=3}),'whole field slowing down lap after lap: never counted')
 -- Tours du départ arrêté du peloton (6 s plus lents) jamais comptés dans son état : dégâts sans perte : aucun appel.
 assert(not run(100,0,false,{start=6}),'standing-start laps of the field never counted: no false loss')
 -- Référence : médiane de trois tours intacts pris peloton stable. Un dernier tour intact lent de 3 s ne la déplace pas
 -- (une vraie perte de 3,5 s reste appelée) ; peloton qui alterne +3 s un tour sur deux : jamais de référence, jamais jugée.
 assert(run(100,3.5,false,{blip=3}),'one slow last intact lap does not move the reference: real loss still called')
 assert(not run(100,3.5,false,{wobble=3}),'field never steady while intact: no reference, never judged')
 local calledP,nP=run(100,3.5,false,{profile='P'}); assert(nP==0,'outside a race: never ('..tostring(calledP)..', '..nP..')')
 end)
 K.repairStop=keepRepair
 assert(okR,errR)
end
-- Cahier des charges (axe 5, tour de sortie) : freinage un peu plus tôt (prudence × K.outLapBrake) pendant le tour de sortie.
tests.LOCK_OUTLAP_BRAKE_210=function()
 assert(K.outLapBrake==1.1)
 local function caution(out)
  local e,f=F.scene('C',3); E.changed(e); f.started=true; F.tick(e,f,0.2)
  F.place(f,2,1000,150); F.place(f,1,-3000,150); F.place(f,3,4000,150)
  F.tick(e,f,1/60)
  e.strategy.cars[2].outLap=out; e.states[2].nextPerception=0; f.cars[2].brake=0.8 -- au freinage (seul endroit de cette prudence)
  require('src/director').step(e,2,1/60,e.time)
  return e.commands[2].caution
 end
 local hot,cold=caution(false),caution(true)
 assert(cold>hot*1.005,'cold tyres on the out-lap: brakes earlier (caution smoothed over frames) ('..hot..' -> '..cold..')')
end
-- Cahier des charges (axe 6) : course aux tours, 2 derniers tours, pluie qui arrive : pneus secs gardés et consigne de pluie
-- de CSP tenue (une ligne) ; plus tôt : passage aux pneus pluie comme avant ; pneus secs sous forte pluie : toujours.
-- Relecture du 14 décembre : voiture déjà dans la voie des stands (changement en cours), forte pluie sans la météo en
-- direct, tours comptés sur le leader.
tests.LOCK_WEATHER_END_GATE_210=function()
 local W=require('src/weather')
 assert(K.weatherEndGate==true and K.weatherEndLaps==2 and K.weatherHeavy==0.6)
 local function run(lap,o)
  o=o or {}
  local w=W.new()
  local e,f=F.scene('C',2); E.changed(e); w.log=e.log
  local wet=o.heavy and 0.8 or 0.4
  f.started=true; f.startIn=0; f.time=600; f.sessionLaps=20; f.timedRace=false; f.wet=wet; f.rain=0.3; f.water=0.05; f.leaderLaps=o.leader or lap
  local a=f.cars[2]; a.lap=lap; a.tyresKnown=true; a.compoundIndex=0; a.currentTyreIsDry=true; a.dryCompounds={[0]=true}; a.dryList={0}; a.dryCompound=0; a.wetCompound=2; a.interCompound=1; a.kmh=200; a.pit=o.pit==true
  w.initialized=true; w.wet=true; w.pending=true; w.pendingAt=0
  if o.critical~=nil then w.live={carWet={},critical={[2]=o.critical},called={},calledAt={},skipUntil={},urgency={}}; w.live.carWet[2]=true end
  local p=e.run; p.section_weather=true; p.weatherTyresEnabled=true
  W.step(w,f,e.commands,p,1000,e.states,1)
  local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('garde ses pneus secs',1,true) then n=n+1 end end
  return e.commands[2],n
 end
 local cmd,n=run(19); assert(cmd.weatherPit==false and cmd.weatherRain==false and n==1,'last laps: dry tyres kept, CSP rain hint held, one line')
 cmd,n=run(10); assert(cmd.weatherPit==true and n==0,'mid-race: rain tyres as before')
 cmd=run(19,{critical=true}); assert(cmd.weatherPit==true,'live weather, dry tyres in heavy rain: always')
 cmd=run(19,{heavy=true}); assert(cmd.weatherPit==true,'no live weather, heavy rain: always')
 cmd,n=run(19,{pit=true}); assert(cmd.weatherCompound==1 and n==0,'already in the pit lane: the tyre change goes on ('..tostring(cmd.weatherCompound)..')')
 cmd,n=run(10,{leader=19}); assert(cmd.weatherPit==false and n==1,'lapped car, leader in its last laps: kept too')
end
-- Cahier des charges (axe 6) : pneu sculpté (route, semi-slick, toutes saisons) repéré par son nom, jamais retiré des
-- gommes sèches ; sous la pluie, rythme comme des intermédiaires (pas la pénalité des slicks).
tests.LOCK_TREAD_TYRES_210=function()
 local X=require('src/wx')
 assert(K.treadTyres==true)
 local dry=X.carWet(0.5,false,true,false,false,1,false)
 local tread=X.carWet(0.5,false,false,true,true,1,false)
 assert(tread<dry,'treaded tyre in the wet: no slick penalty ('..tread..' < '..dry..')')
 -- Par le moteur (relecture du 14 décembre : sur piste sèche, le pneu sculpté était ralenti comme un pneu pluie sur le
 -- sec) : piste sèche : même humidité effective qu'un slick (0) ; piste mouillée : moins qu'un slick.
 local function eff(wet,tread)
  local e,f=F.scene('C',3); local p=e.profiles.C; p.section_weather=true; p.weatherLive=true; p.weatherAdaptation=true; p.weatherTyresEnabled=true; E.changed(e)
  f.started=true; f.wet=wet; f.rain=0; f.water=0
  local a=f.cars[2]; a.tyresKnown=true; a.compoundIndex=0; a.currentTyreIsDry=true; a.dryCompounds={[0]=true}; a.dryList={0}; a.dryCompound=0; a.wetCompound=-1; a.interCompound=-1
  a.tyreTread=tread and {[0]=true} or nil
  for _=1,20*60 do F.tick(e,f,1/60) end
  return e.states[2].wxWet
 end
 local dryS,dryT=eff(0,false),eff(0,true)
 assert(dryS~=nil and dryT~=nil and math.abs(dryT-dryS)<1e-6,'dry track: a treaded tyre is a dry tyre ('..tostring(dryT)..' vs '..tostring(dryS)..')')
 local wetS,wetT=eff(0.5,false),eff(0.5,true)
 assert(wetT<wetS-0.05,'wet track: treaded tyre paced like an intermediate ('..tostring(wetT)..' < '..tostring(wetS)..')')
end
-- Cahier des charges (axe 6, trajectoire séchante) : sonde de l'eau sous les roues des IA, une ligne par minute sous la pluie.
tests.LOCK_WATER_PROBE_210=function()
 assert(K.waterProbe==true and K.waterProbePeriod==60)
 local e,f=F.scene('C',3); E.changed(e); F.tick(e,f,0.2)
 f.wet=0.5; f.rain=0.4
 f.cars[2].wheelWater=0.0012; f.cars[3].wheelWater=0.0004
 e.waterProbeAt=nil; E.waterProbe(e,f,100)
 local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('meteo: eau sous les roues des IA de 0.40 a 1.20 mm (2 voitures)',1,true) then n=n+1 end end
 assert(n==1,'one line with the lowest and highest water')
 E.waterProbe(e,f,130); E.waterProbe(e,f,170)
 local function lines() local m=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('meteo: eau sous les roues',1,true) then m=m+1 end end return m end
 assert(lines()==2,'one line per minute ('..lines()..')')
 -- Relecture du 14 décembre : aucune IA en piste : rien n'est écrit ; eau illisible : une seule ligne par lancement.
 f.cars[2].pit=true; f.cars[3].pit=true; E.waterProbe(e,f,300); E.waterProbe(e,f,400)
 assert(lines()==2,'no AI on track: nothing written')
 f.cars[2].pit=false; f.cars[3].pit=false; f.cars[2].wheelWater=-1; f.cars[3].wheelWater=-1
 E.waterProbe(e,f,500); E.waterProbe(e,f,600); E.waterProbe(e,f,700)
 assert(count(e,'illisible')==1,'unreadable: said once ('..count(e,'illisible')..')')
end
-- Cahier des charges (axe 2, bulle de réinsertion) : point de repose refusé si la voiture posée (lancée à 80 km/h)
-- rattraperait en moins de 4 s une voiture plus lente devant elle ; une voiture plus rapide devant : accepté.
tests.LOCK_PLACE_AHEAD_TTC_210=function()
 local I=require('src/incidents')
 assert(K.placeAheadTTC==6 and K.rejoinPlaceKmh==80 and K.scPlaceFree==80)
 local L=5000
 local function frame(gap,speed)
  return {length=L,count=2,cars={{valid=true,pit=false,splineValid=true,spline=0.5,speed=0},{valid=true,pit=false,splineValid=true,spline=(0.2+gap/L)%1,speed=speed}}}
 end
 local s0=0.2
 assert(math.abs(I.rescueFreeTest(frame(85,25),s0,1)-s0)<1e-9,'faster car 85 m ahead: the first point')
 -- Voiture arrêtée devant : refusé jusqu'à 80 / 3,6 x 6 = 133 m (au-delà des 80 m de toujours), accepté ensuite.
 assert(I.rescueFreeTest(frame(120,0),s0,1)~=s0,'stopped car 120 m ahead (contact in 5.4 s): never the first point')
 assert(math.abs(I.rescueFreeTest(frame(140,0),s0,1)-s0)<1e-9,'stopped car 140 m ahead: accepted')
 assert(math.abs(I.rescueFreeTest(frame(100,30/3.6),s0,1)-s0)<1e-9,'car at 30 km/h 100 m ahead (contact in 7.2 s): accepted')
end
-- Relecture du 14 décembre : l'eau sous les roues est lue à part ; sur un CSP sans ce champ (lecture qui échoue), l'usure
-- des pneus reste connue et la sonde vaut -1, essayée une seule fois.
tests.LOCK_WATER_READ_GUARD_210=function()
 local Snapshot=require('src/snapshot')
 local a={}
 Snapshot.wheelWaterTest(a,{[0]={waterThickness=0.0004},[1]={waterThickness=0.0012},[2]={waterThickness=0},[3]={waterThickness=0.0001}},true)
 assert(math.abs(a.wheelWater-0.0012)<1e-9,'highest of the four wheels ('..tostring(a.wheelWater)..')')
 local raising=setmetatable({},{__index=function() error('no such field') end})
 local ok=pcall(Snapshot.wheelWaterTest,a,{[0]=raising,[1]=raising,[2]=raising,[3]=raising})
 assert(ok and a.wheelWater==-1,'field missing: no error, -1')
 Snapshot.wheelWaterTest(a,{[0]={waterThickness=0.002}})
 assert(a.wheelWater==-1,'tried once per launch')
 Snapshot.wheelWaterTest(a,{[0]={waterThickness=0.002}},true); assert(a.wheelWater==0.002,'test reset')
end
-- Relecture du 14 décembre : profil Course choisi à la main hors d'une vraie course : genre de séance lu comme le choix
-- automatique du profil (race.ini d'abord) ; une ligne par séance, traduite.
tests.LOCK_REAL_RACE_KIND_210=function()
 assert(C.realRace({profile='C'},{type=3}) and not C.realRace({profile='C'},{type=2}) and not C.realRace({profile='Q'},{type=3}))
 assert(not C.realRace({profile='C'},{type=3,configType=2}),'race.ini says qualifying: not a race')
 assert(C.realRace({profile='C'},{type=1,configType=3}),'race.ini says race: a race')
 assert(not C.realRace({profile='C'},{type=1,configType=1,configTrackDay=true}),'track day with the Race profile: not a race')
 local e,f=F.scene('C',3); f.type=2; e.g.autoProfile=false; e.g.manualProfile='C'; E.changed(e); f.started=true
 for _=1,30 do F.tick(e,f,1/60) end
 local line='profil Course hors course (essais ou qualifications) : remplacements, retraits et sanctions de course coupes'
 for _=1,180 do F.tick(e,f,1) end
 assert(count(e,line)==1,'one line per session, three minutes later ('..count(e,line)..')')
 assert(require('src/journal').english(line)=='Race profile outside a race (practice or qualifying): race put-backs, retirements and penalties off','translated')
end
-- Relecture du 14 décembre : bloc « nouveautes » du résumé de la minute : compteurs lus avant leur remise à zéro (avant :
-- toujours 0), tout compté sur la minute, jamais écrit pour les seuls coéquipiers.
tests.LOCK_SUMMARY_NEWS_210=function()
 local J=require('src/journal')
 local e,f=F.scene('C',4); E.changed(e)
 local function block() local line=J.summary(e); local at=line:find('nouveautes',1,true); return at and line:sub(at) or nil end
 e.teamMate={2,1,4,3}
 assert(block()==nil,'teams alone: no block')
 e.stats.passCorner=5; e.stats.yieldBesideLift=12.4; e.stats.mateNoDefence=3
 local b=block()
 assert(b and b:find('depassements rendus avant une courbe 5, cessions levees en virage 12 s, cotes tenus 0, coequipiers 4, defenses entre coequipiers evitees 3,',1,true),'counters read before the reset: '..tostring(b))
 assert(block()==nil,'next minute, nothing new: no block')
 e.pits.extraCount=2; e.pits.extraTotal=5.5; e.states[2].sideKept=3
 b=block(); assert(b and b:find('cotes tenus 3,',1,true) and b:find('arrets allonges 2 (6 s)',1,true),'counters kept elsewhere: '..tostring(b))
 e.pits.extraCount=3; e.pits.extraTotal=8
 b=block(); assert(b and b:find('cotes tenus 0,',1,true) and b:find('arrets allonges 1 (2 s)',1,true),'only what happened since the last summary: '..tostring(b))
 assert(J.english('resume: x | nouveautes : depassements rendus avant une courbe 1, cessions levees en virage 2 s'):find('new features: passes pulled back before a fast corner 1',1,true),'translated')
end
return tests
