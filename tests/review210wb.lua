-- Relecture adversariale du 14 décembre (tour 1, tests du câblage) : chaque test passe par le vrai déroulement (scène
-- du moteur, images jouées avec F.tick) et échoue quand on retire l'appel ou la garde du module (les tests LOCK_ d'origine
-- n'exerçaient que la fonction d'aide). Stratégie, stands, météo, incidents, moteur, réglages. Noms terminés par _210WB.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Allure apprise partout (comme tests/review163r2.lua).
local function learned(e,i,kmh) local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=kmh/3.6 end; s.paceMean=kmh/3.6 end
-- Réglage interne changé le temps d'un essai, toujours remis.
local function withK(values,fn)
 local keep={}; for k,v in pairs(values) do keep[k]=K[k]; K[k]=v end
 local ok,err=pcall(fn)
 for k in pairs(values) do K[k]=keep[k] end
 assert(ok,err)
end

-- Point 1 (a, b) : point difficile d'une classe, vu par le moteur : la voiture de cette classe est plafonnée à
-- l'approche (src/engine.lua, dangerCap : classe passée à Incidents.dangerCut) et y redouble de prudence
-- (src/director.lua : classe passée à Incidents.nearHotspot) ; la voiture de l'autre classe, au même endroit : rien.
tests.LOCK_CLASS_SPOT_WIRED_210WB=function()
 local I=require('src/incidents')
 local function run(cls2)
  local e,f=F.scene('C',4); local p=e.profiles.C
  p.multiClass=true; p.classPatterns='car_2:'..cls2..',car_3:'..(3-cls2)..',car_4:'..(3-cls2); p.section_accidents=true; E.changed(e)
  e.startedAt=-1000; f.started=true
  for i=1,4 do f.cars[i].lap=3 end
  F.place(f,1,-4000,150); F.place(f,2,1000,200); F.place(f,3,3000,150); F.place(f,4,5000,150)
  for i=1,4 do f.cars[i].lap=3 end
  F.tick(e,f,2/60)
  assert(e.states[2].class==cls2 and e.incidents.classes==2,'two classes seen by the engine ('..tostring(e.states[2].class)..', '..tostring(e.incidents.classes)..')')
  -- Point armé pour la classe 1 seule, 80 m devant la voiture 2 (deux sorties de cette classe).
  local L=f.length; local t=e.incidents
  I.hotspotNote(t,1080/L,L,e.time,11,false,nil,1); I.hotspotNote(t,1085/L,L,e.time,12,false,nil,1)
  assert(t.hotspotN==1 and t.hotspots[1].class==1,'spot armed for class 1')
  for i=1,4 do learned(e,i,200) end
  e.states[2].nextPerception=0
  for _=1,3 do F.place(f,2,1000,200); f.cars[2].lap=3; F.tick(e,f,1/60) end
  return e.commands[2].speedLimit,e.states[2].dangerCapped==true,e.states[2].hotspot==true
 end
 local limit1,capped1,spot1=run(1)
 local limit2,capped2,spot2=run(2)
 assert(capped1 and math.abs(limit1-200*(1-K.classDangerPct[1]))<1e-6,'car of the class: capped at -5 % of its pace before the spot ('..tostring(limit1)..')')
 assert(not capped2 and limit2==K.unlimitedSpeed,'car of the other class: never capped ('..tostring(limit2)..')')
 assert(spot1 and not spot2,'difficult spot seen by the director for the class only')
end
-- Point 1 (c) : la classe arrive jusqu'à l'apprentissage (src/incidents.lua : classe de la voiture passée à
-- M.hotspotNote) : deux voitures de la même classe arrêtées au même endroit, l'une après l'autre (deux accidents) : point
-- armé pour cette classe ; une voiture de chaque classe : rien (il en faudrait trois).
tests.LOCK_CLASS_SPOT_FEED_210WB=function()
 local function run(cls3)
  local e,f=F.scene('C',4); local p=e.profiles.C
  p.multiClass=true; p.classPatterns='car_2:1,car_3:'..cls3..',car_4:2'; p.section_accidents=true; E.changed(e)
  e.startedAt=-1000; f.started=true
  local function frame(z2,k2,z3,k3)
   F.place(f,1,-4000,150); F.place(f,2,z2,k2); F.place(f,3,z3,k3); F.place(f,4,6000,150)
   for i=1,4 do f.cars[i].lap=3 end
   F.tick(e,f,1/60)
  end
  for _=1,30 do frame(1000,150,3000,150) end
  assert(e.incidents.classes==2 and e.incidents.hotspotPause==false,'two classes, spots learned')
  -- Premier accident : la voiture 2 s'arrête à 1000 m, puis repart.
  for _=1,4*60 do frame(1000,0,3000,150) end
  assert(count(e,'incident: arret')==1,'first incident ('..count(e,'incident: arret')..')')
  for _=1,6*60 do frame(8000,150,3000,150) end
  assert(not e.incidents.cars[2].incident,'first incident over')
  -- Second accident, au même endroit : la voiture 3.
  for _=1,4*60 do frame(8000,150,1010,0) end
  assert(count(e,'incident: arret')==2,'second incident ('..count(e,'incident: arret')..')')
  local t=e.incidents
  return t.hotspotN,t.hotspotN>0 and t.hotspots[1].class or nil,count(e,'point difficile pour la classe 1')
 end
 local n,cls,line=run(1)
 assert(n==1 and cls==1 and line==1,'two cars of class 1 at the same place: spot for class 1 ('..n..', '..tostring(cls)..', '..line..')')
 n=run(2)
 assert(n==0,'one car of each class: nothing armed ('..n..')')
end
-- Point 2 : sanctions de course seulement en vraie séance de course, par le déroulement du moteur (src/sanctions.lua,
-- M.update) : une IA trop rapide dans la voie des stands, profil Course choisi à la main. Course : pénalité ; essais ou
-- qualifications : jamais. Et par l'overlay (src/hudinfo.lua, qui appelle M.watch) : pénalité non purgée à l'arrivée
-- ajoutée au résultat en course seulement.
tests.LOCK_SANCTIONS_RACE_ONLY_WIRED_210WB=function()
 local H=require('src/hudinfo')
 local function run(sessionType)
  local e,f=F.scene('C',3); local p=e.profiles.C; p.section_sanctions=true; p.sanPitSpeed=true; p.sanUnservedTime=true; E.changed(e)
  f.type=sessionType; e.g.autoProfile=false; e.g.manualProfile='C'; f.started=true; F.tick(e,f,0.2)
  assert(e.profile=='C','Race profile picked by hand')
  e.startedAt=-100
  for _=1,8*60 do F.place(f,2,1000,150); f.cars[2].pit=true; f.cars[2].inPitBox=false; F.place(f,1,-3000,150); F.place(f,3,5000,150); F.tick(e,f,1/60) end
  local speeding=count(e,'stands IA: Driver_2 a 150 km/h dans la voie')
  local c=e.sanctions.cars[2]
  local given=c.pending~='' or c.time>0
  -- Arrivée avec une pénalité encore due (posée ici pour les deux séances), vue par l'overlay.
  c.pending='drive'; c.finishAt=-1; f.cars[2].finished=true
  local h=H.new(); H.update(h,f,e,e.time)
  return speeding,given,count(e,'non purge a l arrivee'),c.finishAt>=0
 end
 local speeding,given,unserved,finished=run(3)
 assert(speeding==1 and given,'race: speeding in the pit lane is punished ('..speeding..')')
 assert(unserved==1 and finished,'race: unserved penalty added at the finish by the overlay ('..unserved..')')
 for _,kind in ipairs({2,1}) do
  speeding,given,unserved,finished=run(kind)
  assert(speeding==0 and not given,'practice or qualifying with the Race profile: never a race penalty ('..speeding..')')
  assert(unserved==0 and not finished,'practice or qualifying with the Race profile: no corrected result ('..unserved..')')
 end
end
-- Point 3 : undercut d'une IA bloquée, par le moteur (appel de M.stuckUndercut dans la boucle de Strategy.update) :
-- course aux tours, arrêt prévu pour le carburant, voiture 2 (allure apprise 216 km/h) collée derrière la voiture 3
-- (198 km/h). Un tour = 60 images ; l'écart d'un tour est tenu depuis la moitié du tour d'avant (perception relue).
--  o.gaps : écart (m, pare-chocs à pare-chocs) au passage de la ligne des tours 10, 11, 12… ; o.due : tour de l'arrêt
--  prévu ; o.finish : carburant jusqu'à l'arrivée (plan sans arrêt) ; o.off : réglage « undercut » coupé ; o.dirty : tour
--  passé en partie dans la voie des stands (tour « sale ») ; o.first=0 : la stratégie est allumée pendant le tour 0, la
--  voiture déjà collée (o.gaps : tours 1, 2, 3…).
-- Rend le tour où l'arrêt est avancé (nil : jamais) et le nombre de lignes.
local function stuckRun(o)
 local e,f=F.scene('C',3); local p=e.profiles.C
 local first=o.first or 10
 p.strategyEnabled=first>0; p.strategyUndercut=o.off~=true; p.strategySmart=false; p.mandatoryStops=0; E.changed(e)
 e.startedAt=-1000; f.started=true; f.sessionLaps=40; f.timedRace=false; f.sessionMinutes=0
 local a=f.cars[2]; a.maxFuel=100; a.fuelPerLap=2
 local due=o.due or first+5
 local lap,gap=math.max(0,first-1),o.gaps[1]
 local function frames(n)
  for k=1,n do
   F.place(f,1,-3000,150); F.place(f,2,1000,198); F.place(f,3,1000+4.4+gap,198)
   for i=1,3 do f.cars[i].lap=lap end
   a.pit=o.dirty==lap and n==30 and k>=10 and k<=14
   -- Carburant : de quoi rouler jusqu'au tour « due » (réserve et marge du réglage comprises), ou jusqu'à l'arrivée.
   a.fuel=o.finish and 90 or a.fuelPerLap*(due+0.5-lap+K.fuelReserveLaps+e.run.strategyFuelMarginLaps)
   e.states[2].persona.strategyRisk=0.5
   F.tick(e,f,1/60)
  end
 end
 frames(2); learned(e,2,216); learned(e,3,198); frames(28)
 -- Tour 0 : stratégie allumée en cours de tour (premier jugement au tour 0, la voiture déjà collée).
 if first==0 then e.profiles.C.strategyEnabled=true; E.changed(e); frames(30) end
 local c=e.strategy.cars[2]; local at=nil
 for k=1,#o.gaps do
  gap=o.gaps[k]; frames(30); lap=(first==0 and 0 or first-1)+k; frames(30)
  if c.wanted and not at then at=lap end
  if k==1 then assert(o.finish and c.stops==0 or not o.finish and c.stops>0 and c.nextLap==due,'plan: stop due on lap '..due..' ('..tostring(c.stops)..', '..tostring(c.nextLap)..')') end
 end
 return at,count(e,'bloque derriere Driver_3 depuis 3 tours, arret avance (undercut)'),c,e
end
tests.LOCK_STUCK_UNDERCUT_WIRED_210WB=function()
 -- 198 km/h = 55 m/s : 0,8 s = 44 m.
 local near,far=0.7*55,0.9*55
 local at,n,c=stuckRun({gaps={near,near,near,near}})
 assert(at==12 and n==1 and c.cause=='undercut','stuck 3 laps in a row: stop brought forward on the third lap, one line ('..tostring(at)..', '..n..')')
 at,n=stuckRun({gaps={far,far,far,far}})
 assert(at==nil and n==0,'0.9 s behind (over K.stuckGap): nothing ('..tostring(at)..')')
 -- « De suite » : un tour sans blocage remet le compte à zéro (bloquée aux tours 10, 11, 13, 14 : jamais trois de suite).
 at,n=stuckRun({gaps={near,near,far,near,near}})
 assert(at==nil and n==0,'a lap without being stuck starts the count again ('..tostring(at)..')')
 -- Arrêt prévu dans K.stuckUndercutLaps tours au plus (au troisième tour bloqué, le tour 12).
 at=stuckRun({gaps={near,near,near},due=12+K.stuckUndercutLaps}); assert(at==12,'stop due in exactly K.stuckUndercutLaps laps: brought forward ('..tostring(at)..')')
 at,n=stuckRun({gaps={near,near,near},due=13+K.stuckUndercutLaps}); assert(at==nil and n==0,'stop due later: nothing ('..tostring(at)..')')
 -- Aucun arrêt prévu (carburant jusqu'à l'arrivée) : rien. Réglage coupé : rien.
 at,n=stuckRun({gaps={near,near,near,near},finish=true}); assert(at==nil and n==0,'no stop planned: nothing')
 at,n=stuckRun({gaps={near,near,near,near},off=true}); assert(at==nil and n==0,'undercut setting off: nothing')
 -- Tour « sale » (ici : passage par la voie des stands au tour 11) : le compte repart de zéro au passage de la ligne.
 at,n=stuckRun({gaps={near,near,near,near},dirty=11}); assert(at==nil and n==0,'dirty lap: the count starts again ('..tostring(at)..')')
 -- Jamais jugée au tour 0 (départ) : collée dès le tour 0, les trois tours comptés sont les tours 1, 2 et 3.
 at,n=stuckRun({gaps={near,near,near},first=0}); assert(at==3 and n==1,'never judged on lap 0: stop brought forward on lap 3 ('..tostring(at)..')')
end
-- Point 4 : seuil d'usure adapté à l'usure mesurée, par le moteur. Course aux tours (60 tours : hors de la fin de
-- course calculée), réglage « usure avant l'arrêt » à 30 %, échelle de l'usure vérifiée, carburant hors de cause.
-- Un tour = 20 images ; l'usure de la voiture 2 suit o.wear(tour). o.each(e,f,tour,image) : mise en scène d'une image.
local function wearScene(o)
 local e,f=F.scene('C',o.count or 3); local p=e.profiles.C
 p.strategyEnabled=true; p.strategyTyreWearPct=30; p.strategySmart=o.smart==true; p.strategyUndercut=o.rivals==true; p.mandatoryStops=0; p.wearPace=o.wearPace==true
 if o.settings then for k,v in pairs(o.settings) do p[k]=v end end
 E.changed(e)
 e.startedAt=-1000; f.started=true; f.sessionLaps=o.laps or 60; f.timedRace=false; f.sessionMinutes=0
 e.strategy.wearTrust='trusted'
 return e,f
end
local function worn(a,w) a.wearKnown=true; a.tyreWear={w,w,w,w}; a.tyreKm={10,10,10,10}; a.tyreTemp={90,90,90,90}; a.tyreOptimum={90,90,90,90} end
local function wearLaps(e,f,o,from,to)
 for lap=from,to do
  for k=1,20 do
   F.place(f,1,-3000,150); F.place(f,2,1000,200); for i=3,f.count do F.place(f,i,1000+(i==3 and o.rival or (i-2)*2000),200) end
   for i=1,f.count do f.cars[i].lap=lap; f.cars[i].pit=false end
   f.leaderLaps=lap
   worn(f.cars[2],o.wear(lap)); e.states[2].persona.strategyRisk=o.risk or 0.5
   if o.each then o.each(e,f,lap,k) end
   F.tick(e,f,1/60)
  end
 end
 return e.strategy.cars[2]
end
-- (a) dans le plan : la voiture qui use 3 % par tour (deux fois K.wearAdaptRef) a son seuil doublé (60 %) : pas d'arrêt à
-- 33 % ; celle qui use 1,5 % par tour s'arrête au seuil réglé. (e) usure de référence (c.wearRateRef) : médiane des
-- trois derniers tours propres du relais ; moins de trois : celle du relais d'avant, sinon la plus basse mesurée ; un
-- tour « sale » (voie des stands, tour de sortie compris) n'est jamais compté.
-- Usure de la voiture 2 au tour 8, puis une usure par tour (rates[k] : du tour 7+k au tour 8+k).
local function wearTable(w0,rates) local t={[8]=w0}; for k,r in ipairs(rates) do t[8+k]=t[7+k]+r end return t end
tests.LOCK_WEAR_BASE_PLAN_210WB=function()
 assert(K.wearAdapt==true and K.wearAdaptRef==0.015 and K.wearAdaptMax==2 and K.wearAdaptLogStep==0.05)
 local function near(x,y) return math.abs(x-y)<1e-6 end
 local raised,back='strategie: Driver_2 seuil d usure releve','strategie: Driver_2 seuil d usure revenu au reglage'
 local function run(rate)
  local o={wear=function(lap) return 0.33-(12-lap)*rate end}
  local e,f=wearScene(o)
  local c=wearLaps(e,f,o,8,12)
  return c,e
 end
 local c,e=run(0.03)
 assert(not c.wanted and c.stops>0 and near(c.wearRateRef,0.03) and near(c.wearBaseNow,0.6),'3 % a lap: threshold doubled, no stop at 33 % ('..tostring(c.wearBaseNow)..')')
 assert(count(e,'strategie: Driver_2 seuil d usure releve a 60 % (usure mesuree 3.0 % par tour, reglage 30 %)')==1 and count(e,raised)==1,'one line')
 c,e=run(0.015)
 assert(c.wanted and c.cause=='tyres' and near(c.wearBaseNow,0.3) and count(e,raised)==0,'1.5 % a lap: the setting, stop asked')
 -- Scène tour par tour : usures par tour données, o.each pour la voie des stands.
 local function scene(w0,rates,each)
  local W=wearTable(w0,rates)
  local o={wear=function(lap) return W[lap] end,each=each}
  local e2,f2=wearScene(o)
  return e2,function(lap) return wearLaps(e2,f2,o,lap,lap) end
 end
 local play
 -- Tour « sale » (passage par la voie des stands au tour 9, usure de 0,4 % seulement) : jamais compté (un seul tour
 -- propre avant lui : compté, il serait la plus basse mesurée et le seuil reviendrait au réglage).
 e,play=scene(0.02,{0.03,0.004,0.03,0.03},function(_,f2,lap,k) if lap==9 and k>=5 and k<=10 then f2.cars[2].pit=true end end)
 play(8); play(9); c=play(10)
 assert(c.lastLapDirty==true and c.wearCleanN==1 and near(c.wearRateRef,0.03) and near(c.wearBaseNow,0.6) and count(e,back)==0,'dirty lap never counted ('..c.wearCleanN..', '..c.wearRateRef..')')
 play(11); c=play(12); assert(c.wearCleanN==3 and near(c.wearRateRef,0.03),'three clean laps')
 -- Moins de trois tours propres : la plus basse mesurée (3 % puis 1,5 % : le seuil relevé revient au réglage). Tour 5 :
 -- « revenu au reglage » seulement au troisième plan de suite au réglage (K.wearAdaptLogLaps), une ligne.
 assert(K.wearAdaptLogLaps==3)
 e,play=scene(0.02,{0.03,0.015,0.015,0.015,0.015})
 play(8); c=play(9); assert(near(c.wearBaseNow,0.6) and count(e,raised)==1,'first clean lap: its wear')
 c=play(10); assert(c.wearCleanN==2 and near(c.wearRateRef,0.015) and near(c.wearBaseNow,0.3) and count(e,back)==0,'two clean laps: the lowest measured ('..c.wearRateRef..')')
 c=play(11); assert(near(c.wearBaseNow,0.3) and count(e,back)==0,'second plan at the setting: not said yet')
 c=play(12); assert(near(c.wearBaseNow,0.3) and count(e,back)==1,'third plan in a row at the setting: said')
 c=play(13); assert(count(e,back)==1 and count(e,raised)==1,'said once')
 -- Deux plans au réglage, seuil relevé de nouveau, puis un plan au réglage : jamais trois de suite : rien n'est dit (ni
 -- une seconde ligne « releve » : le seuil affiché n'a pas bougé).
 e,play=scene(0.02,{0.03,0.03,0.03,0.015,0.015,0.03,0.03,0.015,0.015})
 play(8); play(9); play(10); play(11); c=play(12); assert(near(c.wearBaseNow,0.6))
 c=play(13); assert(near(c.wearBaseNow,0.3) and c.adaptBack==1)
 c=play(14); assert(near(c.wearBaseNow,0.3) and c.adaptBack==2 and count(e,back)==0)
 c=play(15); assert(near(c.wearBaseNow,0.6) and c.adaptBack==0,'raised again: the count starts again')
 play(16); c=play(17); assert(near(c.wearBaseNow,0.3) and c.adaptBack==1 and count(e,back)==0 and count(e,raised)==1,'never three plans in a row at the setting: nothing said ('..c.adaptBack..')')
 e,play=scene(0.02,{0.015,0.03})
 play(8); play(9); c=play(10); assert(c.wearCleanN==2 and near(c.wearRateRef,0.015) and near(c.wearBaseNow,0.3) and count(e,raised)==0,'two clean laps: the lowest measured, not the last ('..c.wearRateRef..')')
 -- Trois tours propres : la médiane. Un seul tour anormalement bas (tour lent) ne ramène pas le seuil ; un seul tour
 -- anormalement haut (blocage de roue : 10 %) ne le relève pas.
 e,play=scene(0.02,{0.03,0.03,0.004,0.03})
 play(8); play(9); play(10); c=play(11)
 assert(c.wearCleanN==3 and near(c.wearRateRef,0.03) and near(c.wearBaseNow,0.6) and count(e,back)==0,'one low lap among three: threshold unchanged ('..c.wearRateRef..')')
 c=play(12); assert(near(c.wearRateRef,0.03) and count(e,raised)==1,'still the median')
 e,play=scene(0.02,{0.015,0.015,0.10,0.015})
 play(8); play(9); play(10); c=play(11)
 assert(c.wearCleanN==3 and near(c.wearRateRef,0.015) and near(c.wearBaseNow,0.3) and count(e,raised)==0,'one high lap among three (wheel lock): threshold unchanged ('..c.wearRateRef..')')
 c=play(12); assert(near(c.wearBaseNow,0.3) and count(e,raised)==0,'still the median')
 -- Ligne du seuil : réécrite quand il bouge d'au moins K.wearAdaptLogStep (60 % puis 34 %), jamais pour moins, et
 -- « revenu au reglage » quand il retombe (34 % puis 30 %).
 e,play=scene(0.02,{0.03,0.03,0.03,0.017,0.017,0.015,0.015,0.015,0.015})
 play(8); play(9); play(10); c=play(11); assert(near(c.wearBaseNow,0.6) and count(e,raised)==1,'raised: one line, not one a lap')
 c=play(12); assert(near(c.wearBaseNow,0.6) and count(e,raised)==1)
 c=play(13); assert(near(c.wearBaseNow,0.34) and count(e,raised)==2 and count(e,'strategie: Driver_2 seuil d usure releve a 34 % (usure mesuree 1.7 % par tour, reglage 30 %)')==1,'moved by more than K.wearAdaptLogStep: written again ('..c.wearBaseNow..')')
 c=play(14); assert(count(e,raised)==2 and count(e,back)==0)
 c=play(15); assert(near(c.wearBaseNow,0.3) and count(e,raised)==2 and count(e,back)==0,'back to the setting: not said at the first plan')
 play(16); c=play(17); assert(near(c.wearBaseNow,0.3) and count(e,raised)==2 and count(e,'strategie: Driver_2 seuil d usure revenu au reglage (30 %, usure mesuree 1.5 % par tour)')==1,'back to the setting: said at the third plan in a row ('..c.wearBaseNow..')')
 -- (Tour 3 : écrite dès la première hausse, même de moins de K.wearAdaptLogStep : 1,7 % par tour, 34 %.)
 e,play=scene(0.02,{0.017,0.017,0.017})
 play(8); c=play(9); assert(near(c.wearBaseNow,0.34) and count(e,'strategie: Driver_2 seuil d usure releve a 34 %')==1,'first raise written even under K.wearAdaptLogStep ('..c.wearBaseNow..')')
 play(10); c=play(11); assert(count(e,raised)==1 and count(e,back)==0,'written once')
 -- (Tour 4 : première ligne seulement à partir de K.wearAdaptLogMin, 1 point, au-dessus du réglage : 31,2 % : écrite ;
 -- 30,6 % : rien ; seuil qui alterne entre 30,6 % et le réglage d'un tour à l'autre : aucune ligne, ni dans un sens ni
 -- dans l'autre.)
 e,play=scene(0.02,{0.0156,0.0156,0.0156})
 play(8); play(9); play(10); c=play(11); assert(near(c.wearBaseNow,0.312) and count(e,'strategie: Driver_2 seuil d usure releve a 31 %')==1 and count(e,raised)==1,'raise of more than K.wearAdaptLogMin: written once ('..c.wearBaseNow..')')
 e,play=scene(0.02,{0.0153,0.0153,0.015,0.015,0.0153,0.0153,0.015,0.015,0.0153})
 play(8); c=play(9); assert(near(c.wearBaseNow,0.306) and count(e,raised)==0,'raise under K.wearAdaptLogMin: nothing written ('..c.wearBaseNow..')')
 local high,low=0,0
 for lap=10,17 do c=play(lap); if near(c.wearBaseNow,0.306) then high=high+1 elseif near(c.wearBaseNow,0.3) then low=low+1 end end
 assert(high>=2 and low>=2 and count(e,raised)==0 and count(e,back)==0,'threshold alternating around the setting: no line at all ('..high..', '..low..')')
 e,play=scene(0.02,{0.03,0.03,0.03,0.0285,0.0285})
 play(8); play(9); play(10); play(11); play(12); c=play(13)
 assert(near(c.wearBaseNow,0.57) and count(e,raised)==1,'moved by less than K.wearAdaptLogStep: no new line ('..c.wearBaseNow..')')
 -- Arrêt (pneus changés, ligne franchie dans la voie des stands au tour 12) : l'usure du relais d'avant (3 %) est gardée
 -- tant que le nouveau relais (1,5 % par tour) n'a pas trois tours propres ; le tour de sortie (1 %) n'est pas compté.
 local W=wearTable(0.10,{0.03,0.03,0.03}); W[12]=0; W[13]=0.010; W[14]=0.025; W[15]=0.040; W[16]=0.055; W[17]=0.070; W[18]=0.085
 local function box(_,f2,lap,k)
  local a=f2.cars[2]
  if lap==11 and k>=11 then a.pit=true; if k>=13 then worn(a,0) end end
  if lap==11 and k>=13 and k<=18 then F.place(f2,2,500,0); a.lap=lap; a.pit=true; a.inPitBox=true else a.inPitBox=false end
  if lap==12 and k<=6 then a.pit=true end
 end
 do
  local o={wear=function(lap) return W[lap] end,each=box}
  local e2,f2=wearScene(o)
  e,play=e2,function(lap) return wearLaps(e2,f2,o,lap,lap) end
 end
 play(8); play(9); play(10); c=play(11)
 assert(e.pits.cars[2].visit>=1 and c.wearRefKept==true and c.wearCleanN==0 and near(c.wearRateRef,0.03),'stop: clean laps forgotten, wear of the stint before kept ('..tostring(e.pits.cars[2].visit)..')')
 play(12); c=play(13)
 assert(c.lastLapDirty==true and c.wearCleanN==0 and near(c.wearRateRef,0.03),'out-lap never counted ('..c.wearCleanN..')')
 c=play(14); assert(c.wearCleanN==1 and near(c.wearRateRef,0.03) and near(c.wearBaseNow,0.6),'one clean lap: wear of the stint before kept')
 c=play(15); assert(c.wearCleanN==2 and near(c.wearRateRef,0.03) and near(c.wearBaseNow,0.6) and count(e,back)==0,'two clean laps: still kept ('..c.wearRateRef..')')
 c=play(16); assert(c.wearCleanN==3 and near(c.wearRateRef,0.015) and c.wearRefKept==false and near(c.wearBaseNow,0.3) and count(e,back)==0,'three clean laps: the median of the new stint ('..c.wearRateRef..')')
 play(17); c=play(18); assert(near(c.wearBaseNow,0.3) and count(e,back)==1,'back to the setting said at the third plan in a row')
end
-- (b) dans l'arrêt « peu coûteux » sous neutralisation (réglage strategySmart) : pneus à 20 %, arrêt encore loin. La
-- voiture qui use 1,5 % par tour (seuil 30 % : la moitié est atteinte) s'arrête ; celle qui use 3 % par tour (seuil relevé
-- à 60 % : pneus encore trop neufs) reste en piste. Usure apprise par le moteur ; la neutralisation est posée à la main
-- (le moteur la recalcule à chaque image) et Strategy.update appelé comme le fait le moteur (tests/review160d.lua).
tests.LOCK_WEAR_BASE_NEUTRAL_210WB=function()
 local Strategy=require('src/strategy')
 local function run(rate)
  local o={smart=true,wear=function(lap) return 0.20-(10-lap)*rate end}
  local e,f=wearScene(o)
  local c=wearLaps(e,f,o,8,10)
  local t=e.pitloss; t.laneTime=30; t.frac=0.2; t.samples=1; t.known=true; t.neutralLap=160
  for i=1,f.count do e.pits.cars[i].lapTime=100 end
  assert(not c.wanted and c.stops>0 and c.nextLap-10>K.strategyNeutralLaps,'stop planned far enough ('..tostring(c.nextLap)..')')
  e.incidents.neutral=true; Strategy.update(e.strategy,e,f,e.time,1/60)
  return c.wanted==true and c.cause=='neutral',count(e,'strategie: Driver_2 arret sous neutralisation (gain')
 end
 local stop,line=run(0.015); assert(stop and line==1,'1.5 % a lap, tyres at 20 %: cheap stop under the neutralisation')
 stop,line=run(0.03); assert(not stop and line==0,'3 % a lap (threshold raised to 60 %): tyres too fresh, stays out')
end
-- (c) dans les réactions aux rivaux, par le moteur (le rival, voiture 3, entre dans la voie des stands au tour 10).
-- Voiture 2 qui use 3 % par tour (seuil relevé à 60 %) :
--  - rival devant, pneus à 40 % (sous 85 % du seuil relevé, au-dessus de 85 % du seuil réglé) : reste dehors (overcut) ;
--  - même scène, plan sans arrêt et arrêt obligatoire encore dû : arrêt obligatoire retardé (overcut) ;
--  - rival derrière, arrêt (carburant) dans 3 tours : couverture seulement avec des pneus à 35 % du seuil relevé (21 %).
tests.LOCK_WEAR_BASE_RIVALS_210WB=function()
 local function run(o)
  o.rivals=true
  o.wear=function(lap) return o.at10-(10-lap)*0.03 end
  o.each=function(e,f,lap,k)
   if lap==10 and k>=10 then f.cars[3].pit=true end
   if o.fuel then local a=f.cars[2]; a.maxFuel=100; a.fuelPerLap=2; a.fuel=2*(13.5-lap+K.fuelReserveLaps+e.run.strategyFuelMarginLaps) end
  end
  local e,f=wearScene(o)
  local c=wearLaps(e,f,o,8,9)
  local state=e.pits.state
  c=wearLaps(e,f,o,10,10)
  assert(math.abs(c.wearBaseNow-0.6)<1e-6,'threshold raised ('..tostring(c.wearBaseNow)..')')
  return c,e,state
 end
 local c,e=run({at10=0.40,rival=60})
 assert(c.shift==K.strategyOvercutLaps and count(e,'strategie: Driver_2 reste dehors (overcut sur Driver_3)')==1,'rival ahead stops, tyres under 85 % of the raised threshold: stays out')
 local state
 c,e,state=run({at10=0.40,rival=60,laps=18,settings={mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=90}})
 assert(state=='open' and c.stops==0,'mandatory stop still due, window open, no other stop planned ('..tostring(state)..', '..tostring(c.stops)..')')
 assert(c.mandShiftLap==10+K.strategyOvercutLaps and count(e,'strategie: Driver_2 arret obligatoire retarde (overcut sur Driver_3)')==1,'mandatory stop delayed (overcut)')
 c,e=run({at10=0.25,rival=-60,fuel=true})
 assert(c.wanted and c.cause=='cover','rival behind stops, stop due in 3 laps, tyres over 35 % of the raised threshold: cover')
 c,e=run({at10=0.15,rival=-60,fuel=true})
 assert(not c.wanted and c.stops>0 and c.nextLap==13,'tyres at 15 % (under 35 % of the raised threshold): no cover ('..tostring(c.cause)..')')
end
-- (d) rythme selon l'usure (src/wear.lua, réglage wearPace) au même seuil que la stratégie : à 33 % d'usure, la voiture
-- qui use 3 % par tour (seuil relevé à 60 %) n'a ni « pneus au bout » ni la perte de rythme du seuil réglé ; celle qui
-- use 1,5 % par tour a les deux, au seuil réglé (30 %).
tests.LOCK_WEAR_BASE_PACE_210WB=function()
 local Wear=require('src/wear')
 local function run(rate)
  local o={wearPace=true,wear=function(lap) return 0.33-(12-lap)*rate end}
  local e,f=wearScene(o)
  wearLaps(e,f,o,8,12)
  for _=1,6 do wearLaps(e,f,o,12,12) end -- deux secondes de plus : le rythme est revu une fois par seconde
  return e.wear.loss[2],count(e,'rythme: Driver_2 pneus au bout'),e
 end
 local loss,line=run(0.03)
 assert(line==0 and math.abs(loss-Wear.curve(0.33,0.6))<1e-9 and loss<Wear.curve(0.33,0.3)/2,'fast wear: pace loss and worn-out line at the raised threshold ('..loss..', '..line..')')
 loss,line=run(0.015)
 assert(line==1 and math.abs(loss-Wear.curve(0.33,0.3))<1e-9,'usual wear: at the setting ('..loss..', '..line..')')
end
-- Point 5 : fin de course calculée, par le moteur : seulement à K.endWearMaxLaps tours de l'arrivée au plus. Usure de
-- 1,5 % par tour, seuil réglé (30 %) atteint au tour 10, arrêt très coûteux (63 s) : à 30 tours de l'arrivée la voiture
-- reste en piste (une ligne) ; à 31 tours, pas de calcul : l'arrêt est demandé comme avant.
tests.LOCK_END_WEAR_MAX_LAPS_210WB=function()
 assert(K.endWearCalc==true and K.endWearMaxLaps==30)
 local function run(laps)
  local o={laps=laps,wear=function(lap) return 0.30-(10-lap)*0.015 end}
  o.each=function(e,f) local pl=e.pitloss; pl.laneTime=70; pl.frac=0.08; pl.samples=1; pl.known=true; for i=1,f.count do e.pits.cars[i].lapTime=90 end end
  local e,f=wearScene(o)
  local c=wearLaps(e,f,o,8,10)
  return c,count(e,'strategie: Driver_2 reste en piste jusqu a l arrivee (pneus a 30 %, 30 tours')
 end
 local c,line=run(40)
 assert(not c.wanted and c.stops==0 and line==1,'30 laps left: end of race worked out, stays out ('..tostring(c.stops)..', '..line..')')
 c,line=run(41)
 assert(c.wanted and c.cause=='tyres' and line==0,'31 laps left: no calculation, stop asked as before ('..tostring(c.stops)..')')
end
-- Point 6 : pneus sculptés, des noms des gommes (src/snapshot.lua, lecture des gommes de la voiture) jusqu'au rythme
-- sous la pluie (src/wx.lua, par le moteur). Gommes d'une voiture de route : ST (Street), SM (Semislicks), S (Slick),
-- W (Wet), AS (All Season) ; la même voiture roule en ST (sculpté), en S (slick) ou en W (pluie).
tests.LOCK_TREAD_NAMES_210WB=function()
 local S=require('src/snapshot')
 assert(K.treadTyres==true and K.wxDryLine==0.15 and K.wxWetOnDry==0.3)
 local short={[0]='ST',[1]='SM',[2]='S',[3]='W',[4]='AS'}
 local long={[0]='Street',[1]='Semislicks',[2]='Slick',[3]='Wet',[4]='All Season'}
 local function read(a,index,names,longs)
  names=names or short; longs=longs or long
  local get,getLong,legal=ac.getTyresName,ac.getTyresLongName,ac.areTyresLegal
  ac.getTyresName=function(_,i) return names[i] end; ac.getTyresLongName=function(_,i) return longs[i] end; ac.areTyresLegal=function() return true end
  a.compoundIndex=index
  local ok,err=pcall(S.tyres,a)
  ac.getTyresName,ac.getTyresLongName,ac.areTyresLegal=get,getLong,legal
  assert(ok,tostring(err))
 end
 local probe=S.new().cars[2]; probe.identity='x'; read(probe,0)
 local t=probe.tyreTread
 assert(t and t[0]==true and t[1]==true and t[4]==true and t[2]==nil and t[3]==nil,'treaded tyres found by their names (street, semi-slick, all season), never a slick or a rain tyre')
 assert(probe.dryCompounds[0] and probe.dryCompounds[1] and probe.dryCompounds[2] and probe.dryCompounds[4] and probe.wetCompound==3 and probe.currentTyreIsDry==true,'a treaded tyre stays a dry tyre')
 -- Autre voiture à la même place (slicks et pneus pluie seulement) : le drapeau est refait.
 read(probe,0,{[0]='S',[1]='W'},{[0]='Slick',[1]='Wet'})
 assert(probe.tyreTread==nil and probe.dryCompounds[0] and probe.wetCompound==1,'flag rebuilt with the tyres of the car')
 -- Par le moteur : humidité effective de la voiture 2 (s.wxWet) après 30 s, selon la gomme montée.
 local function eff(wet,index)
  local e,f=F.scene('C',3); local p=e.profiles.C; p.section_weather=true; p.weatherLive=true; p.weatherAdaptation=true; p.weatherTyresEnabled=false; E.changed(e)
  f.started=true; f.wet=wet; f.rain=0; f.water=0
  read(f.cars[2],index)
  for _=1,30*60 do F.tick(e,f,1/60) end
  return e.states[2].wxWet
 end
 -- Piste mouillée : le pneu sculpté n'a pas la pénalité du slick (rythme d'un pneu pluie).
 local wetTread,wetSlick,wetRain=eff(0.5,0),eff(0.5,2),eff(0.5,3)
 assert(wetTread<wetSlick-0.05 and math.abs(wetTread-wetRain)<1e-6,'wet track: treaded tyre paced like a rain tyre, not like a slick ('..wetTread..', '..wetSlick..', '..wetRain..')')
 -- Piste sèche (sous K.wxDryLine) : ni la pénalité du slick, ni le « pneu pluie sur le sec » : l'humidité telle quelle.
 local dryTread,drySlick,dryRain=eff(0.05,0),eff(0.05,2),eff(0.05,3)
 assert(dryTread<drySlick-0.005 and dryTread<dryRain-0.05,'dry track: neither the slick penalty nor the rain tyre on a dry track ('..dryTread..', '..drySlick..', '..dryRain..')')
 assert(math.abs(dryTread*(1+K.wxSlickPenalty)-drySlick)<0.002,'dry track: the track wetness as it is ('..dryTread..' vs slick '..drySlick..')')
end
-- Point 7 : sonde de l'eau sous les roues, par le pas du moteur (src/engine.lua, appel de M.waterProbe) : sous la
-- pluie, une ligne tout de suite puis une par minute ; piste sèche : rien.
tests.LOCK_WATER_PROBE_WIRED_210WB=function()
 local function run(wet,seconds)
  local e,f=F.scene('C',3); E.changed(e); f.started=true
  f.wet=wet; f.rain=0; f.water=0; f.cars[2].wheelWater=0.0012; f.cars[3].wheelWater=0.0004
  F.tick(e,f,seconds)
  return count(e,'meteo: eau sous les roues des IA de 0.40 a 1.20 mm (2 voitures)'),count(e,'meteo: eau sous les roues')
 end
 local n,all=run(0.5,1); assert(n==1 and all==1,'wet track: one line from the engine step ('..n..', '..all..')')
 n,all=run(0.5,K.waterProbePeriod+2); assert(n==2 and all==2,'one line a minute ('..n..')')
 n,all=run(0,5); assert(all==0,'dry track: nothing ('..all..')')
end
-- Point 7 (suite) : écurie du skin lue par la vraie lecture (src/snapshot.lua, ac.getDriverTeam sur l'imitation de CSP de
-- tests/host.lua), coupée à K.metadataLength caractères, puis reconnue par le moteur (secours « ecurie du skin » :
-- chaque voiture de l'imitation a son propre dossier). Sans cette fonction de CSP (ancien CSP) : champ absent, rien.
tests.LOCK_TEAM_READ_210WB=function()
 local Snapshot=require('src/snapshot')
 local function read(teams)
  require('tests/host').create(true)
  local keep=ac.getDriverTeam
  ac.getDriverTeam=teams and function(index) return teams[index] end or nil
  local s=Snapshot.new()
  local ok,err=pcall(Snapshot.read,s,1/60,0)
  ac.getDriverTeam=keep
  assert(ok,tostring(err))
  return s
 end
 local long=string.rep('B',K.metadataLength+20)
 local s=read({[0]='Red',[1]='Red',[2]=long,[3]=long})
 assert(s.count==4 and s.cars[1].team=='Red' and s.cars[2].team=='Red' and s.cars[3].team==string.rep('B',K.metadataLength) and s.cars[4].team==s.cars[3].team,'skin team read for every car, cut to K.metadataLength ('..tostring(s.cars[1].team)..')')
 local e=F.scene('C',4); E.changed(e)
 e.teamsAt=nil; E.teamsUpdate(e,s,e.time)
 assert(e.teamMate[1]==2 and e.teamMate[3]==4 and count(e,'coequipiers: 2 ecuries reconnues (ecurie du skin)')==1,'teams found from the skin team read by the snapshot')
 s=read(nil)
 assert(s.count==4 and s.cars[1].team==nil and s.cars[4].team==nil,'older CSP without the function: no team, no error')
 s=read({[0]=12,[1]=false})
 assert(s.cars[1].team==nil and s.cars[2].team==nil,'not a text: ignored')
end
-- Point 8 : aléas aux stands, par le moteur. Arrêt demandé par AC (a.requestingPit, lu à l'arrivée à l'emplacement ;
-- o.noRequest : aucune demande d'AC) ; o.stops arrêts de suite de la voiture o.car (2 par défaut), o.seconds s à
-- l'emplacement, o.minPit : arrêt minimal réglé, o.type : séance d'un autre genre avec le profil Course choisi à la
-- main, o.setup avant l'arrivée, o.track(e,f,a) avant la dernière image en piste, o.each(e,f,a,k) à chaque image de
-- l'arrêt. Rend par arrêt : temps tiré, temps ajouté, retenue, début et fin de la retenue, instant du compte (s depuis
-- l'arrivée) ; et le nombre de lignes.
local function pitStops(o)
 o=o or {}
 local profile=o.profile or 'C'
 local e,f=F.scene(profile,3); local p=e.profiles[profile]
 p.strategyEnabled=false; p.minPitTime=o.minPit or 0; p.mandatoryStops=0; p.pitRepair=o.repair==true
 if o.type then f.type=o.type; e.g.autoProfile=false; e.g.manualProfile='C' end
 E.changed(e); f.started=true; F.tick(e,f,0.2)
 assert(e.profile==profile,'scene: profile '..profile)
 local i=o.car or 2
 local a=f.cars[i]; local pc=e.pits.cars[i]
 local stops={}
 for n=1,o.stops or 1 do
  for k=1,60 do
   F.place(f,i,400,150); a.pit=false; a.inPitBox=false; a.requestingPit=false; a.teleport=false; a.servingNative=false; a.repairingNative=false
   if k==60 and o.track then o.track(e,f,a) end
   F.tick(e,f,1/60)
  end
  if o.setup then o.setup(e,f,a,n) end
  local st={held=0,first=nil,last=nil,countAt=nil}
  local counted=e.pits.extraCount or 0
  for k=1,(o.seconds or 16)*60 do
   F.place(f,i,500,0); a.pit=true; a.inPitBox=true; a.requestingPit=o.noRequest~=true; a.servingNative=false; a.repairingNative=false; a.teleport=false
   if o.each then o.each(e,f,a,k,n) end
   F.tick(e,f,1/60)
   if e.commands[i].pitHold then st.held=st.held+1/60; st.first=st.first or (k-1)/60; st.last=k/60 end
   if not st.countAt and (e.pits.extraCount or 0)>counted then st.countAt=k/60 end
  end
  st.time=pc.extraTime; st.done=pc.extraDone; st.asked=pc.extraAsked
  stops[n]=st
 end
 local name='Driver_'..i
 return stops,{all=count(e,'stands: arret de '..name..' allonge de'),incident=count(e,'s (incident)'),slow=count(e,'s (ecrou lent)')},e,pc
end
tests.LOCK_PIT_VARIANCE_GUARDS_210WB=function()
 assert(K.pitVariance==true and K.pitRareMin==6 and K.pitRareMax==10 and K.pitSlowMin==1.5 and K.pitSlowMax==3 and K.tyreStopSpeed==1 and K.pitExtraMin==0.5)
 withK({pitSlowShare=1,pitRareShare=0},function()
  -- Référence : écrou lent, retenue du temps tiré dès l'arrêt ; la ligne et les compteurs à la FIN de la retenue, avec le
  -- temps réellement ajouté.
  local st,n,e=pitStops()
  local T=st[1].time
  assert(n.all==1 and n.slow==1 and n.incident==0 and T>=K.pitSlowMin and T<=K.pitSlowMax and math.abs(st[1].held-T)<0.05 and st[1].first<0.05,'slow nut: held for the drawn time ('..T..', '..st[1].held..')')
  assert(math.abs(st[1].done-T)<0.05 and count(e,string.format('stands: arret de Driver_2 allonge de %.1f s (ecrou lent)',st[1].done))==1,'the line gives the time really added ('..st[1].done..')')
  assert(st[1].countAt and math.abs(st[1].countAt-st[1].last)<0.05,'line and counters written at the end of the hold ('..tostring(st[1].countAt)..' s, hold until '..st[1].last..' s)')
  assert(e.pits.extraCount==1 and math.abs(e.pits.extraTotal-st[1].done)<1e-9,'counters: the time really added')
  -- Arrêt minimal réglé qui couvre presque tout le temps tiré : moins de K.pitExtraMin s ajoutés : ni ligne ni compte ;
  -- au-delà : la ligne et le compte disent le seul temps ajouté.
  st,n,e=pitStops({minPit=T-0.3})
  assert(st[1].time==T and math.abs(st[1].held-T)<0.05 and n.all==0 and (e.pits.extraCount or 0)==0 and st[1].done==0,'0.3 s added: under K.pitExtraMin, nothing written nor counted ('..n.all..', '..st[1].done..')')
  st,n,e=pitStops({minPit=T-0.8})
  assert(st[1].time==T and n.all==1 and math.abs(st[1].done-0.8)<0.05 and count(e,'stands: arret de Driver_2 allonge de 0.8 s (ecrou lent)')==1,'0.8 s added: written with the time really added ('..st[1].done..')')
  assert(e.pits.extraCount==1 and math.abs(e.pits.extraTotal-st[1].done)<1e-9 and e.pits.extraTotal<1,'counters: 0.8 s, not the drawn time')
  -- Le temps ne court ni pendant le service d'AC, ni pendant une réparation d'AC, ni tant que la voiture roule encore.
  st=pitStops({each=function(_,_,a,k) a.servingNative=k<=4*60 end})
  assert(st[1].first>=4-0.05 and math.abs(st[1].held-st[1].time)<0.05 and math.abs(st[1].last-4-st[1].time)<0.1,'never during the service of AC ('..tostring(st[1].first)..', '..tostring(st[1].last)..')')
  st=pitStops({each=function(_,_,a,k) a.repairingNative=k<=4*60 end})
  assert(st[1].first>=4-0.05 and math.abs(st[1].held-st[1].time)<0.05 and math.abs(st[1].last-4-st[1].time)<0.1,'never during a repair by AC ('..tostring(st[1].first)..', '..tostring(st[1].last)..')')
  st=pitStops({each=function(_,f,a,k) if k<=4*60 then F.place(f,2,500,5); a.pit=true end end})
  assert(st[1].first>=4-0.05 and math.abs(st[1].held-st[1].time)<0.05,'never while the car still rolls ('..tostring(st[1].first)..')')
  -- Deux arrêts de suite : deux tirages différents, compteurs du résumé.
  st,n,e=pitStops({stops=2})
  assert(n.all==2 and math.abs(st[1].time-st[2].time)>0.01 and st[2].time>=K.pitSlowMin and math.abs(st[2].held-st[2].time)<0.05,'a different draw at each stop ('..st[1].time..', '..st[2].time..')')
  assert(e.pits.extraCount==2 and math.abs(e.pits.extraTotal-st[1].done-st[2].done)<1e-9,'counters: two stops')
  -- Jamais hors du profil Course, ni avec le profil Course choisi à la main en essais ou en qualifications.
  for _,profile in ipairs({'P','Q','J'}) do
   st,n=pitStops({profile=profile}); assert(n.all==0 and st[1].time==0,profile..': never lengthened')
  end
  for _,kind in ipairs({2,1}) do
   st,n,e=pitStops({type=kind}); assert(e.pits.realRace==false and n.all==0 and st[1].time==0 and st[1].held==0,'Race profile outside a race: never lengthened ('..n.all..')')
  end
  st,n,e=pitStops({type=3}); assert(e.pits.realRace==true and n.all==1,'Race profile picked by hand in a race: lengthened')
  -- Jamais pour une voiture renvoyée à son stand (déplacée à son emplacement par AC : suivie, c.backAt).
  local pc
  st,n,e,pc=pitStops({each=function(_,_,a,k) a.teleport=k==1 end})
  assert(pc.backAt~=nil and n.all==0 and st[1].time==0,'car sent back to its box: never lengthened ('..tostring(pc.backAt)..', '..n.all..')')
  -- Jamais pendant une réparation.
  st,n,e=pitStops({repair=true,setup=function(_,_,a) a.damageBody=100 end})
  assert(e.commands[2].pitRepair==true and n.all==0 and st[1].time==0,'repair stop: never lengthened ('..tostring(e.commands[2].pitRepair)..', '..n.all..')')
  -- Jamais la voiture du joueur (ici conduite par AC), une voiture arrivée, disqualifiée, ni sous drapeau rouge.
  st,n=pitStops({car=1,setup=function(_,_,a) a.control=true end}); assert(n.all==0 and st[1].time==0,'player car: never lengthened')
  st,n=pitStops({setup=function(_,_,a) a.finished=true end}); assert(n.all==0 and st[1].time==0,'finished car: never lengthened')
  st,n=pitStops({setup=function(e) e.penalties.ai.dq[2]=true end}); assert(n.all==0 and st[1].time==0,'disqualified car: never lengthened')
  st,n=pitStops({setup=function(e) e.incidents.red=true; e.incidents.redSince=e.time; e.incidents.redMax=1e4 end}); assert(n.all==0 and st[1].time==0,'red flag: never lengthened')
  -- Demande lue en piste (image d'avant l'entrée dans la voie, sans demande d'AC) : un arrêt des règles ou de la
  -- stratégie est allongé ; un appel pour dégâts ou pour une IA lente (même demande d'arrêt, marquée) : jamais.
  st,n=pitStops({noRequest=true,track=function(e) e.commands[2].rulePit=true end})
  assert(st[1].asked==true and n.all==1,'stop asked on track: lengthened ('..n.all..')')
  st,n=pitStops({noRequest=true,track=function(e) e.commands[2].stratCalled=true end})
  assert(st[1].asked==true and n.all==1,'stop called by the strategy on track: lengthened ('..n.all..')')
  for _,flag in ipairs({'damageCalled','slowCalled'}) do
   st,n=pitStops({noRequest=true,track=function(e) e.commands[2].rulePit=true; e.commands[2][flag]=true end})
   assert(st[1].asked==false and n.all==0 and st[1].held==0,flag..': never lengthened ('..n.all..')')
  end
  st,n=pitStops({noRequest=true}); assert(st[1].asked==false and n.all==0,'no request at all: never lengthened')
  -- Tour 3 : appel pour dégâts ou pour une IA lente ET demande d'AC levée à l'arrivée (c'est la même demande) : jamais.
  for _,flag in ipairs({'damageCalled','slowCalled'}) do
   st,n=pitStops({track=function(e) e.commands[2].rulePit=true; e.commands[2][flag]=true end})
   assert(st[1].asked==false and n.all==0 and st[1].held==0,flag..' with the request flag of AC on arrival: never lengthened ('..n.all..')')
  end
  -- Panne réparée à l'emplacement par la stratégie (retenue de la réparation) : aléa annulé, retenue de la seule réparation.
  st,n,e=pitStops({noRequest=true,setup=function(e2)
   local c=e2.strategy.cars[2]; c.failState=1; c.failKind='leak'; c.failAt=e2.time-100; c.failRamp=5; c.failLoss=0.1; c.failRepair=4; c.failVisit=e2.pits.cars[2].visit; c.failAsked=false
   for _=1,3 do F.place(e2.frame,2,400,150); F.tick(e2,e2.frame,1/60) end
   assert(e2.commands[2].stratCalled==true,'scene: failure, car called by the strategy')
  end})
  assert(count(e,'panne: Driver_2 reparee aux stands')==1 and st[1].asked==true,'scene: failure repaired at the box, stop asked on track')
  assert(n.all==0 and st[1].time==0 and st[1].done==0 and st[1].held<4.2,'failure repair held by the strategy: no pit variance on top ('..st[1].held..' s, '..st[1].time..')')
  -- Tour 3 : drapeau de réparation resté d'une visite sans aléa (panne réparée sur une voiture renvoyée à son stand par
  -- AC : le bloc des aléas ne joue pas, le drapeau n'est pas consommé) : la visite suivante garde son tirage.
  local left
  st,n,e=pitStops({stops=2,
   setup=function(e2,_,_,stop)
    local c=e2.strategy.cars[2]
    if stop==1 then c.failState=1; c.failKind='leak'; c.failAt=e2.time-100; c.failRamp=5; c.failLoss=0.1; c.failRepair=4; c.failVisit=e2.pits.cars[2].visit; c.failAsked=false
    else left=e2.pits.cars[2].repairHold end
   end,
   each=function(_,_,a,k,stop) a.teleport=stop==1 and k==1 end})
  assert(count(e,'panne: Driver_2 reparee aux stands')==1 and left==true and st[1].time==0,'scene: first visit without variance, repair flag left behind ('..tostring(left)..')')
  assert(n.all==1 and st[2].time>=K.pitSlowMin and math.abs(st[2].held-st[2].time)<0.05,'next visit keeps its own draw ('..n.all..', '..st[2].time..')')
 end)
 -- Incident rare : K.pitRareMin à K.pitRareMax s, mot « incident » ; ni l'un ni l'autre : rien.
 withK({pitSlowShare=0,pitRareShare=1},function()
  local st,n=pitStops()
  assert(n.all==1 and n.incident==1 and n.slow==0 and st[1].time>=K.pitRareMin and st[1].time<=K.pitRareMax and math.abs(st[1].held-st[1].time)<0.05,'rare incident ('..st[1].time..', '..st[1].held..')')
 end)
 withK({pitSlowShare=0,pitRareShare=0},function()
  local st,n=pitStops(); assert(n.all==0 and st[1].time==0 and st[1].held==0,'nothing drawn: nothing added')
 end)
end
-- Point 8 (de bout en bout) : scène de course de tests/race142.lua, nouveautés gardées (K.race142New), chaque arrêt
-- demandé allongé (K.pitSlowShare=1) : un arrêt appelé par la stratégie (hors panne) est retenu à l'emplacement, une
-- ligne. La scène est arrêtée dès que c'est vu (elle ne rend ses réglages qu'à la fin : rendus ici).
tests.LOCK_PIT_VARIANCE_RACE_210WB=function()
 local names={'seekLat','wakeAlignLat','diveGapRace','pitVariance','stuckUndercut','outLapBrake','repairStop','race142New','pitSlowShare','levelLift'}
 local keep={}; for _,k in ipairs(names) do keep[k]=K[k] end
 K.race142New=true; K.pitSlowShare=1; K.levelLift=1
 local asked,found={},nil
 local ok,err=pcall(require('tests/race142'),nil,function(e,f)
  for i=2,f.count do
   local sc=e.strategy.cars[i]; local pc=e.pits.cars[i]
   if e.commands[i].stratCalled and sc.cause~='failure' then asked[i]=sc.cause end
   if not f.cars[i].pit and not e.commands[i].stratCalled and not sc.wanted then asked[i]=nil end
   if asked[i] and f.cars[i].inPitBox and pc.extraLogged and e.commands[i].pitHold and pc.extraRun>0.5 then
    found={name=f.cars[i].name,cause=asked[i],time=pc.extraTime,lines=count(e,'stands: arret de '..f.cars[i].name..' allonge de'),count=e.pits.extraCount}
    error('wb: seen',0)
   end
  end
 end)
 for _,k in ipairs(names) do K[k]=keep[k] end
 assert(ok or err=='wb: seen',tostring(err))
 assert(found,'no stop called by the strategy was lengthened in the whole race')
 assert(found.lines==1 and found.time>=K.pitSlowMin and found.time<=K.pitSlowMax and found.count>=1,'stop called by the strategy ('..found.cause..') lengthened, one line ('..found.lines..', '..found.time..')')
end
-- Point 9 : arrêt de réparation (src/damagepit.lua, référence refaite au tour 5 de la relecture), par le moteur.
-- Scène du relecteur du tour 5 (passages de ligne séparés) : o.cars voitures (6), la voiture jugée est la 2 ; à chaque
-- passage de ligne n, le peloton franchit la ligne une seconde avant elle (o.order='last', défaut) ou après
-- (o.order='first'), puis o.seconds(n) s de roulage (4).
--  o.time(j,n) : tour de la voiture j qui finit au passage n (défaut : 90 s plus 0,3 s par indice) ;
--  o.pit(j,n,passage) : voiture j dans la voie des stands pendant le tour qui finit au passage n (passage : celui
--  que le plateau vient de franchir) ;
--  o.stop(j) : passage à partir duquel la voiture j ne franchit plus la ligne ; o.finished(j,n) : arrivée ;
--  o.boxNow : la voiture jugée est à son emplacement, dégâts réparés (s.more(secondes) : le tour en cours continue) ;
--  o.hurtAt : passage après lequel les dégâts arrivent (o.body : 100 km/h d'impact, sous les seuils d'appel ; o.engine :
--  vie du moteur ; o.hurtAlso : voitures du peloton endommagées avec elle ; o.hurtSeconds : roulage ensuite, 3 s) ; o.classes(j) : classe de la voiture j
--  (course multi-classe, motifs ; o.classesFrom : motifs posés seulement à partir de ce passage).
-- Rend la scène : s.run(du passage, au passage), s.called(), s.lines(), s.e, s.c (état de la voiture jugée).
local function repairTime(j) return 90+(j-3)*0.3 end
local function repairSim(o)
 local n=o.cars or 6; local S=2
 local e,f=F.scene('C',n); local p=e.profiles.C; p.damagePit=true; p.section_accidents=true; p.pitRepair=true
 local function patterns() local list={}; for j=2,n do list[#list+1]='car_'..j..':'..o.classes(j) end; p.multiClass=true; p.classPatterns=table.concat(list,','); E.changed(e) end
 if o.classes and not o.classesFrom then patterns() end
 E.changed(e); f.started=true
 f.sessionLaps=o.laps or 40; f.timedRace=false
 if o.timed then f.sessionLaps=0; f.timedRace=true; f.sessionMinutes=0 end -- course au temps de durée inconnue : tours restants inconnus
 local a=f.cars[S]; a.damageBody=0; a.damageSuspension=0
 local s={e=e,f=f}
 local function roll(frames,L,crossed)
  for _=1,frames do
   F.place(f,1,-3000,150)
   local lead=0
   for j=2,n do
    local stop=o.stop and o.stop(j) or nil
    local done=crossed[j] and not (stop and L>=stop)
    local lap=stop and L>=stop and stop-1 or (done and L or L-1)
    local b=f.cars[j]
    F.place(f,j,1000+j*400,j==S and 180 or 150)
    b.pit=(o.pit and o.pit(j,lap+1,L)) and true or false; b.inPitBox=false
    b.finished=(o.finished and o.finished(j,L)) and true or false
    if j==S and o.boxNow then F.place(f,j,500,0); b.pit=true; b.inPitBox=true; b.damageBody=0 end
    b.lap=lap; if lap>lead then lead=lap end
    if done then b.lastLap=(o.time or repairTime)(j,L) end
   end
   f.leaderLaps=lead
   F.tick(e,f,1/60)
  end
 end
 function s.run(from,to)
  for L=from,to do
   if o.classes and o.classesFrom==L then patterns() end
   local crossed={}
   if o.order=='first' then
    crossed[S]=true; roll(60,L,crossed)
    for j=2,n do crossed[j]=true end
   else
    for j=2,n do if j~=S then crossed[j]=true end end
    roll(60,L,crossed); crossed[S]=true
   end
   roll((o.seconds and o.seconds(L) or 4)*60,L,crossed)
   s.at=L; s.crossed=crossed
   if o.hurtAt==L then
    a.damageBody=o.body or 100; if o.engine then a.engineLife=o.engine end
    for _,j in ipairs(o.hurtAlso or {}) do f.cars[j].damageBody=100 end
    roll((o.hurtSeconds or 3)*60,L,crossed)
   end
  end
  s.c=e.damagePit and e.damagePit.cars[S]
  return s
 end
 function s.more(seconds) roll(seconds*60,s.at,s.crossed); return s end
 function s.called() return e.commands[S].damageCalled==true or s.c~=nil and s.c.asked==true end
 function s.lines() return count(e,'degats: Driver_2 perd') end
 return s
end
-- Une scène jouée d'un trait : appel, nombre de lignes, scène.
local function repairRun(o) local s=repairSim(o).run(o.from or 1,o.to); return s.called(),s.lines(),s end
-- Perte réelle de x s à partir du passage « from » pour la voiture jugée.
local function lossFrom(x,from) return function(j,L) return repairTime(j)+((j==2 and L>=from) and x or 0) end end
tests.LOCK_REPAIR_STOP_WIRED_210WB=function()
 -- Décision du pilote du 14 décembre : livré éteint ; allumé ici le temps du test.
 assert(K.repairStop==false,'repair stop off by default (pilot decision of 14 Dec)')
 do
  local called,lines=repairRun({to=11,hurtAt=7,time=lossFrom(3.5,9)})
  assert(not called and lines==0,'switched off: a real loss of 3.5 s is never called')
 end
 withK({repairStop=true},function()
 assert(K.repairLaps==2 and K.repairLoss==2.5 and K.repairRefMinLap==2 and K.repairFieldMin==3 and K.repairFieldAge==1.5 and K.repairFieldStable==0.015
  and K.damagePitMinLapsLeft==2 and K.damagePitConfirm==3 and K.endPitLossFallback==25)
 -- Scène de base : six passages intacte, dégâts après le passage 7, passage 8 : tour de l'accident, puis les tours jugés.
 -- Vraie perte de 3,5 s : appelée au deuxième tour lent, une ligne ; dans les deux ordres de passage ; aucune perte : rien.
 local called,lines,s
 for _,order in ipairs({'last','first'}) do
  called,lines,s=repairRun({order=order,to=11,hurtAt=7,time=lossFrom(3.5,9)})
  assert(called and lines==1 and math.abs(s.c.refQ-1)<1e-9 and count(s.e,'degats: Driver_2 perd 3.5 s au tour depuis 2 tours, arret de reparation')==1,'real loss of 3.5 s: repair stop, one line ('..order..', '..tostring(s.c.refQ)..')')
  assert(s.e.damagePit.lossCalls==1,'counted for the summary')
  called,lines=repairRun({order=order,to=13,hurtAt=7}); assert(not called and lines==0,'harmless damage: nothing ('..order..')')
 end
 -- Pas de rappel en boucle : dégâts réparés à l'emplacement (3 s), sortie, 6 s de roulage dans le même tour, puis des tours toujours lents (pneus usés).
 do
  local o={to=11,hurtAt=7,time=lossFrom(3.5,9)}
  s=repairSim(o).run(1,11); assert(s.called(),'scene: called')
  o.boxNow=true; s.more(3); assert(s.e.commands[2].pitRepair==true,'repaired at the box')
  o.boxNow=false; s.more(6); s.run(12,16)
  assert(s.e.commands[2].damageCalled==false and s.lines()==1 and count(s.e,'degats: Driver_2 appelee aux stands')==1 and s.e.damagePit.lossCalls==1,'repaired: never called again ('..count(s.e,'degats: Driver_2 appelee aux stands')..')')
 end
 -- Un seul tour lent après le tour de l'accident : rien ; K.repairLaps tours de suite ; perte d'au moins K.repairLoss s.
 called,lines=repairRun({to=9,hurtAt=7,time=lossFrom(3.5,9)}); assert(not called and lines==0,'accident lap then a single slow lap: nothing')
 called,lines=repairRun({to=11,hurtAt=7,time=function(j,L) return repairTime(j)+((j==2 and (L==9 or L==11)) and 3.5 or 0) end}); assert(not called and lines==0,'slow laps not in a row: nothing')
 called,lines=repairRun({to=12,hurtAt=7,time=lossFrom(2.4,9)}); assert(not called and lines==0,'2.4 s lost: nothing')
 called,lines=repairRun({to=10,hurtAt=7,time=lossFrom(2.6,9)}); assert(called and lines==1,'2.6 s lost: repair stop')
 -- Référence : médiane de trois tours intacts lancés, peloton stable. Scène depuis le départ (passage 0 ; passage 1 :
 -- tour du départ, jamais un tour lancé) : le peloton est connu au passage 2, les trois tours de référence sont les
 -- passages 3, 4 et 5. Dégâts après le passage 4 (deux tours seulement) : jamais jugée, même avec 3,5 s perdus ; après le
 -- passage 5 : appelée.
 called,lines,s=repairRun({from=0,to=9,hurtAt=4,time=lossFrom(3.5,6)})
 assert(not called and lines==0 and s.c.refQ==nil,'two reference laps only: no reference, never judged ('..tostring(s.c.refQ)..')')
 called,lines,s=repairRun({from=0,to=10,hurtAt=5,time=lossFrom(3.5,7)})
 assert(called and lines==1 and s.c.refQ~=nil,'three flying reference laps (the first flying lap counts for the field): repair stop')
 -- Non-régression (défaut du tour 3) : tours du départ du peloton plus lents de 7 s, dégâts légers, tours normaux :
 -- aucune perte, aucun appel, qu'elle franchisse la ligne avant ou après le peloton.
 for _,order in ipairs({'first','last'}) do
  called,lines,s=repairRun({order=order,from=0,to=10,hurtAt=5,time=function(j,L) return repairTime(j)+(L==1 and 7 or 0) end})
  assert(not called and lines==0 and s.c.slowLaps==0,'start laps of the field never make a loss ('..order..')')
 end
 -- Sa propre visite aux stands (ici un passage par la voie, tour 7) efface sa référence : dégâts au tour suivant, 3,5 s
 -- perdus : jamais jugée (plus de référence comparable) ; sans ce passage : appelée (scène de base).
 called,lines,s=repairRun({to=12,hurtAt=8,time=lossFrom(3.5,10),pit=function(j,L) return j==2 and L==7 end})
 assert(not called and lines==0 and s.c.refQ==nil,'own pit visit forgets the reference ('..tostring(s.c.refQ)..')')
 called,lines,s=repairRun({to=12,hurtAt=8,time=lossFrom(3.5,10)}); assert(called and lines==1,'(same scene without the pit visit: repair stop)')
 -- Peloton : au moins K.repairFieldMin autres voitures intactes (deux : jamais jugée ; trois : jugée).
 called,lines=repairRun({cars=4,to=11,hurtAt=7,time=lossFrom(6,9)}); assert(not called and lines==0,'two other cars: no field, never judged')
 called,lines=repairRun({cars=5,to=11,hurtAt=7,time=lossFrom(6,9)}); assert(called and lines==1,'three other cars: a field, repair stop')
 -- Médiane et non moyenne : un tour raté (20 s) d'une voiture du peloton à chaque tour jugé ne change rien.
 called,lines=repairRun({to=11,hurtAt=7,time=function(j,L) return repairTime(j)+((j==2 and L>=9) and 3.5 or 0)+((j==4 and L>=9) and 20 or 0) end})
 assert(called and lines==1,'one bad lap of a field car: the median does not move, repair stop')
 -- Tout le peloton ralentit de 10 % dès le passage 3 (avant la référence), la voiture aussi ; trois voitures (6 à 8) se
 -- sont arrêtées dans la voie des stands au passage 3 (dernier tour propre : rapide). Elles ne comptent jamais dans le
 -- peloton de la référence : 3,5 s perdus ensuite : appelée (comptées, elles relèveraient le tour dû de 4 s).
 local function slow10(x) return function(j,L) return repairTime(j)*(L>=3 and 1.1 or 1)+((j==2 and L>=11) and x or 0) end end
 called,lines=repairRun({cars=8,to=13,hurtAt=9,time=slow10(3.5),stop=function(j) return j>=6 and 3 or nil end,pit=function(j,_,L) return j>=6 and L>=3 end})
 assert(called and lines==1,'cars sitting in the pit lane are never part of the reference field: repair stop')
 -- Tout le peloton ralentit de 10 % après l'accident (passage 9), la voiture aussi : aucune perte due aux dégâts. Huit
 -- voitures : les voitures 3 à 5 roulent, les voitures 6 à 8 sont dans un autre état à partir des dégâts :
 --  - endommagées avec elle et plus lentes de 2,2 s (sous le seuil : jamais appelées elles-mêmes) : jamais comptées
 --    (scène sans pluie, vraie perte de 3,5 s : appelée ; comptées, elles relèveraient le tour dû de 1,1 s) ;
 --  - arrêtées depuis peu (elles ne franchissent plus la ligne ; leur dernier tour, rapide, date d'avant) : comptées
 --    encore (le peloton paraît moins ralenti : perte apparente, appel) ;
 --  - arrivées : jamais comptées ;
 --  - dernier passage trop vieux (tour de l'accident de 140 s : plus de K.repairFieldAge fois leur tour) : plus comptées.
 local function rain(j,L) return repairTime(j)*(L>=9 and 1.1 or 1) end
 local function others(x)
  local o={cars=8,to=12,hurtAt=7,time=rain}
  if x.hurt then o.hurtAlso={6,7,8}; o.time=function(j,L) return repairTime(j)+((j>=6 and L>=8) and 2.2 or 0)+((j==2 and L>=9) and 3.5 or 0) end end
  if x.stop then o.stop=function(j) return j>=6 and 8 or nil end end
  if x.finished then o.finished=function(j,L) return j>=6 and L>=8 end end
  if x.long then o.seconds=function(L) return L==8 and 140 or 4 end end
  local sim=repairSim(o).run(1,12)
  if x.more then x.more(sim) end
  return sim.called()
 end
 assert(others({hurt=true}),'damaged slow cars are not the field: a real loss of 3.5 s is called')
 assert(others({stop=true}),'scene: field cars stopped a moment ago, their last lap still counts')
 assert(not others({stop=true,finished=true}),'finished field cars: never counted')
 assert(not others({stop=true,long=true}),'last line crossing too old: no longer counted')
 -- Horloge du moteur recalée (E.rebase) : l'âge du dernier passage est recalé avec elle (c.lapAt).
 assert(not others({stop=true,long=true,more=function(sim) assert(sim.e.time>150); E.rebase(sim.e,100); sim.run(13,15) end}),'clock rebased: stopped cars stay out of the field')
 -- Peloton stable pour compter un tour : le peloton ralentit de 1,4 % (puis reste là) après le tour de l'accident :
 -- premier tour jugé compté, appel au second ; de 1,6 % : premier tour non compté, pas d'appel au second.
 local function shift(pct)
  return (repairRun({to=10,hurtAt=7,time=function(j,L) return repairTime(j)*(L>=9 and 1+pct or 1)+((j==2 and L>=9) and 3.5 or 0) end}))
 end
 assert(shift(0.014),'field moved by 1.4 % (within K.repairFieldStable): the lap counts, repair stop')
 assert(not shift(0.016),'field moved by 1.6 %: the lap does not count')
 -- Une voiture lente du peloton qui rentre aux stands ne déplace pas l'état du peloton (scène du relecteur du tour 4) :
 -- voiture jugée à 91 s, endommagée sans perte, les autres à 90, 90 et 98 s (plus une à 90 s dans la seconde scène) ; la
 -- voiture à 98 s passe par les stands au tour 10 : aucun appel.
 for _,cars in ipairs({5,6}) do
  called,lines,s=repairRun({cars=cars,to=15,hurtAt=7,time=function(j) return j==2 and 91 or j==5 and 98 or 90 end,pit=function(j,L) return j==5 and L==10 end})
  assert(not called and lines==0 and s.c.slowLaps==0,'slow field car through the pits: the field does not move, nothing ('..cars..' cars)')
 end
 -- Scènes du relecteur du tour 5 (appels à tort d'avant) : aucun appel, dans les deux ordres de passage.
 for _,order in ipairs({'first','last'}) do
  -- Non-régression (défaut du tour 4, S1) : tout le monde use ses pneus (0,25 s par tour) ; le peloton passe par les
  -- stands (tours 12 et 13) et repart en pneus neufs, elle (dégâts sans effet au tour 9) reste en piste.
  called,lines=repairRun({order=order,to=20,hurtAt=9,pit=function(j,L) return j~=2 and (L==12 or L==13) end,
   time=function(j,L) local age=L-2; if j~=2 and L>=14 then age=L-14 end; return repairTime(j)+0.25*age end})
  assert(not called and lines==0,'S1: the field pits for new tyres, the car stays out: nothing ('..order..')')
  -- Même défaut, ma scène du tour 4 : pneus usés pour tous (92,7 s, meilleur tour 90 s), puis le peloton en pneus neufs.
  called,lines=repairRun({order=order,to=16,hurtAt=9,pit=function(j,L) return j~=2 and L==11 end,
   time=function(j,L) return repairTime(j)+((L>=4 and (j==2 or L<=11)) and 2.7 or 0) end})
  assert(not called and lines==0,'worn tyres for all, then the field on new tyres: nothing ('..order..')')
  -- S2b : elle en pneus plus neufs à sa référence (passée aux stands aux tours 7 et 8), le peloton en vieux pneus
  -- rentre aux tours 13 et 14.
  called,lines=repairRun({order=order,to=22,hurtAt=10,pit=function(j,L) if j==2 then return L==7 or L==8 end return L==13 or L==14 end,
   time=function(j,L) local age=L-2; if j==2 and L>=9 then age=L-9 end; if j~=2 and L>=15 then age=L-15 end; return repairTime(j)+0.25*age end})
  assert(not called and lines==0,'S2b: newer tyres at its reference, then the field pits: nothing ('..order..')')
  -- S3 : piste qui sèche (pluie : 7 s de plus aux tours 5 à 8, puis 4 s, 1 s, 0), dégâts sans effet pendant le séchage.
  for _,hurtAt in ipairs({9,10}) do
   called,lines=repairRun({order=order,to=15,hurtAt=hurtAt,time=function(j,L) return repairTime(j)+(L<=4 and 0 or L<=8 and 7 or L==9 and 4 or L==10 and 1 or 0) end})
   assert(not called and lines==0,'S3: drying track, harmless damage after crossing '..hurtAt..': nothing ('..order..')')
  end
  -- F2b : petit peloton (trois autres IA), deux d'entre elles perdent 3 s sur son dernier tour intact (bagarre).
  for _,hurtAt in ipairs({6,7}) do
   called,lines=repairRun({cars=5,order=order,to=12,hurtAt=hurtAt,time=function(j,L) return repairTime(j)+((j==3 or j==4) and (L==6 or L==7) and 3 or 0) end})
   assert(not called and lines==0,'F2b: two field cars lose 3 s on its last intact lap, hurt after '..hurtAt..': nothing ('..order..')')
  end
  -- F3c : deux classes (prototypes 2 à 4, GT 5 à 8), pluie au tour 8 : 7,8 % pour les GT, 11,7 % pour les prototypes.
  called,lines=repairRun({cars=8,order=order,to=14,hurtAt=5,classes=function(j) return j<=4 and 1 or 2 end,
   time=function(j,L) local proto=j<=4; return (proto and 80 or 90)+(j-3)*0.3+(L>=8 and (proto and 80*0.117 or 90*0.078) or 0) end})
  assert(not called and lines==0,'F3c: two classes, rain costing more to the prototypes: nothing ('..order..')')
 end
 -- Dernier tour intact flatté de 1,5 s (aspiration) sans battre son meilleur tour (pneus usés pour tous : 2 s de plus
 -- depuis le passage 4), puis 1,2 s perdue en trafic : la médiane de ses trois derniers tours intacts n'est pas déplacée :
 -- aucun appel. (Le même tour flatté qui BAT son meilleur tour : voir test_defaut_propose.txt, appel à tort.)
 called,lines,s=repairRun({to=13,hurtAt=8,time=function(j,L) return repairTime(j)+(L>=4 and 2 or 0)+((j==2 and L==8) and -1.5 or 0)+((j==2 and L>=10) and 1.2 or 0) end})
 assert(not called and lines==0 and s.c.best==repairTime(2) and math.abs(s.c.refQ-1)<1e-3,'last intact lap flattered by 1.5 s, then 1.2 s lost in traffic: nothing ('..tostring(s.c.refQ)..')')
 -- Multi-classe : une vraie perte de 3,5 s reste appelée (peloton de sa classe : trois autres prototypes) ; classes
 -- reconnues seulement après la référence : même verdict.
 for _,from in ipairs({false,8}) do
  called,lines=repairRun({cars=9,to=11,hurtAt=7,classes=function(j) return j<=5 and 1 or 2 end,classesFrom=from or nil,
   time=function(j,L) return (j<=5 and 80 or 90)+(j-3)*0.3+((j==2 and L>=9) and 3.5 or 0) end})
  assert(called and lines==1,'two classes, real loss of 3.5 s: repair stop (classes '..(from and 'recognised after the reference' or 'from the start')..')')
 end
 -- Horloge recalée entre la référence et le passage du peloton aux stands (c.refAt), et après un passage du peloton aux
 -- stands d'avant la référence (c.pitAt) : mêmes verdicts.
 do
  local o={to=20,hurtAt=9,pit=function(j,L) return j~=2 and (L==12 or L==13) end,time=function(j,L) local age=L-2; if j~=2 and L>=14 then age=L-14 end; return repairTime(j)+0.25*age end}
  s=repairSim(o).run(1,10); E.rebase(s.e,math.floor(s.e.time)-2); s.run(11,20)
  assert(not s.called() and s.lines()==0,'clock rebased after the reference: cars that pit later are still left out')
  o={to=13,hurtAt=9,pit=function(j,L) return j~=2 and L==3 end,time=lossFrom(3.5,11)}
  s=repairSim(o).run(1,10); E.rebase(s.e,math.floor(s.e.time)-2); s.run(11,13)
  assert(s.called() and s.lines()==1,'clock rebased: cars that pitted before the reference still make the field')
 end
 -- Course au temps dont l'avancement est inconnu (tours restants inconnus) : appel permis.
 called,lines,s=repairRun({timed=true,to=11,hurtAt=7,time=lossFrom(3.5,9)})
 assert(s.e.race.lapsLeft<0 and called and lines==1,'timed race, laps left unknown: repair stop allowed ('..tostring(s.e.race.lapsLeft)..')')
 -- Seulement s'il se rembourse : perte × (tours restants − 1) au-dessus de 25 s d'arrêt et 13 s de réparation : 3,5 s
 -- pour 11 tours restants (35 s) : rien ; 12 tours (38,5 s) : appelée (deuxième tour lent au passage 10). Moteur entamé
 -- (vie 800 : 6 s de réparation de plus, 44 s) : 12 tours : rien ; 14 tours (45,5 s) : appelée.
 called,lines,s=repairRun({laps=21,to=10,hurtAt=7,time=lossFrom(3.5,9)}); assert(not called and lines==0,'11 laps left: 35 s to gain for 38 s lost: nothing ('..tostring(s.e.race.lapsLeft)..')')
 called,lines,s=repairRun({laps=22,to=10,hurtAt=7,time=lossFrom(3.5,9)}); assert(called and lines==1,'12 laps left: 38.5 s to gain: repair stop ('..tostring(s.e.race.lapsLeft)..')')
 called,lines=repairRun({laps=22,engine=800,to=10,hurtAt=7,time=lossFrom(3.5,9)}); assert(not called and lines==0,'worn engine, 12 laps left: 38.5 s to gain for 44 s lost: nothing')
 called,lines=repairRun({laps=24,engine=800,to=10,hurtAt=7,time=lossFrom(3.5,9)}); assert(called and lines==1,'worn engine, 14 laps left: 45.5 s to gain: repair stop')
 -- Jamais d'appel pour dégâts dans les K.damagePitMinLapsLeft derniers tours (dégâts au-delà du seuil d'appel, vus au
 -- tour 4 : l'arrêt de réparation, lui, ne se rembourse déjà plus à un tour de l'arrivée).
 local function late(laps) local sim=repairSim({laps=laps,body=200,hurtAt=4,hurtSeconds=8}).run(1,4); return sim.called(),count(sim.e,'degats: Driver_2 appelee aux stands'),sim.e.race.lapsLeft end
 local call,asked,left=late(4+K.damagePitMinLapsLeft); assert(call and asked==1 and left==K.damagePitMinLapsLeft,'K.damagePitMinLapsLeft laps left: still called ('..tostring(left)..')')
 call,asked,left=late(4+K.damagePitMinLapsLeft-1); assert(not call and asked==0,'last laps: never called ('..tostring(left)..')')
 end)
end
-- Point 10 : fin de course sous la pluie (src/weather.lua), par le moteur : la pluie arrive (confirmée après
-- K.weatherConfirm s), voiture 2 en pneus secs. Course de 20 tours : à 2 tours de l'arrivée, pneus secs gardés (consigne
-- de pluie de CSP tenue, une ligne écrite au journal du moteur) ; à 3 tours : pneus pluie comme avant ; course au temps :
-- jamais retenue.
local function weatherEnd(lap,timed,laps,grid)
 local e,f=F.scene('C',3); local p=e.profiles.C; p.section_weather=true; p.weatherTyresEnabled=true; p.weatherLive=false; E.changed(e)
 f.started=not grid; f.startIn=grid and 30 or 0; f.time=600; f.sessionLaps=laps or 20; f.timedRace=timed==true; f.sessionMinutes=timed and 30 or 0
 f.wet=0.4; f.rain=0.3; f.water=0.05
 local a=f.cars[2]; a.tyresKnown=true; a.compoundIndex=0; a.currentTyreIsDry=true; a.dryCompounds={[0]=true}; a.dryList={0}; a.dryCompound=0; a.wetCompound=2; a.interCompound=1
 for _=1,(K.weatherConfirm+2)*60 do
  F.place(f,1,-3000,grid and 0 or 150); F.place(f,2,1000,grid and 0 or 200); F.place(f,3,5000,grid and 0 or 150)
  for i=1,3 do f.cars[i].lap=lap end; f.leaderLaps=lap
  F.tick(e,f,1/60)
 end
 assert(e.weather.wet==true,'rain confirmed by the engine')
 return e.commands[2],count(e,'meteo: Driver_2 garde ses pneus secs'),e
end
tests.LOCK_WEATHER_END_GATE_WIRED_210WB=function()
 assert(K.weatherEndGate==true and K.weatherEndLaps==2)
 local run=weatherEnd
 local cmd,n=run(18)
 assert(cmd.weatherPit==false and cmd.weatherRain==false and cmd.weatherCompound==0 and n==1,'2 laps left: dry tyres kept, CSP rain hint held, one line in the engine log ('..n..')')
 cmd,n=run(17)
 assert(cmd.weatherPit==true and cmd.weatherRain==true and cmd.weatherCompound==1 and n==0,'3 laps left: rain tyres as before ('..tostring(cmd.weatherCompound)..')')
 cmd,n=run(18,true,0); assert(cmd.weatherPit==true and n==0,'timed race: never held')
 cmd,n=run(18,true,20); assert(cmd.weatherPit==true and n==0,'timed race with a lap count read: never held')
 -- Sur la grille (course de 2 tours sous la pluie, départ pas encore donné) : jamais retenue : pneus pluie montés sur place.
 cmd,n=run(0,false,2,true)
 assert(cmd.weatherGrid==true and cmd.weatherCompound==1 and cmd.weatherRain==true and n==0,'on the grid: rain tyres fitted on the spot, never held ('..tostring(cmd.weatherCompound)..', '..n..')')
end
-- Point 11 : IA libérée (fin d'un retrait) encore immobile après le départ (src/applier.lua), par le moteur et le vrai
-- applicateur sur l'imitation de CSP (tests/host.lua), comme LOCK_TOW_RACE_ONLY_2091 : voiture 3 à son emplacement,
-- retirée (garée), puis libérée avant le départ. o.during(e,f,k) : commandes posées entre le moteur et l'applicateur.
-- Rend la scène prête, course lancée, et la fonction qui joue des secondes en rendant le nombre de réveils de CSP.
local function unparked()
 local e,f=F.scene('C',4); local p=e.profiles.C
 p.neutralization='fcy'; p.redFlagEnabled=false; p.pitRepair=true
 E.changed(e); e.startedAt=-1000; e.teleportCap=true
 F.place(f,1,-6000,150); F.place(f,2,-4000,150); F.place(f,3,1000,150); F.place(f,4,-2000,150)
 F.tick(e,f,1)
 local host=require('tests/host').create(true)
 physics.preventAIFromRetiring=function() end
 local A=require('src/applier'); local ap=A.new(); assert(A.access(ap))
 host.notes={}; ap.note=function(_,text) host.notes[#host.notes+1]=text end
 local a=f.cars[3]
 local kmh=0
 local function play(seconds,during)
  local before=host.awakes[2] or 0
  for k=1,math.floor(seconds*60+0.5) do
   F.place(f,3,1000,kmh,3.7); a.pit=true; a.inPitBox=true; a.damageSuspension=0
   F.tick(e,f,1/60)
   if during then during(e.commands[3],k) end
   local saved={}; for i=1,f.count do saved[i]=e.commands[i].active; if i~=3 then e.commands[i].active=false end end
   A.apply(ap,f,e.commands,e.g,e.incidents.now)
   for i=1,f.count do e.commands[i].active=saved[i] end
  end
  return (host.awakes[2] or 0)-before
 end
 local function noted(text) local n=0; for _,x in ipairs(host.notes) do if x:find(text,1,true) then n=n+1 end end return n end
 local function done() require('src/grid').retireGuard=false; physics.preventAIFromRetiring=nil end
 local ok,err=pcall(function()
  play(1/60)
  e.states[3].retired=true; e.states[3].retiredId=a.identity or a.id
  play(K.scKickPeriod+1)
  assert(e.commands[3].scPark,'parked')
  e.states[3].retired=false; e.states[3].retiredId=nil
  f.started=false; play(1)
  assert(noted('IA liberee: Driver_3 reveillee (attentes levees)')==1,'released: woken, one line')
  f.started=true
 end)
 if not ok then done(); error(err,0) end
 return {play=play,noted=noted,done=done,speed=function(v) kmh=v end,host=host}
end
tests.LOCK_UNPARK_KICKS_210WB=function()
 assert(K.unparkWake==true and K.unparkKickMax==10 and K.unparkMovedKmh==10 and K.scKickPeriod==2)
 local line='IA liberee: Driver_3 encore immobile apres le depart, reveil et depart immediat'
 local function scene(fn) local s=unparked(); local ok,err=pcall(fn,s); s.done(); assert(ok,err) end
 -- Au plus K.unparkKickMax relances, une toutes les K.scKickPeriod s ; une seule ligne.
 scene(function(s)
  local kicks=s.play(K.scKickPeriod*3+1); assert(kicks==3,'one kick every K.scKickPeriod s ('..kicks..')')
  kicks=kicks+s.play(K.scKickPeriod*(K.unparkKickMax+6))
  assert(kicks==K.unparkKickMax and s.noted(line)==1,'at most K.unparkKickMax kicks, one line ('..kicks..')')
 end)
 -- Arrêtées dès que la voiture roule (K.unparkMovedKmh), même si elle s'arrête de nouveau ensuite ; au pas : relances gardées.
 scene(function(s)
  assert(s.play(K.scKickPeriod*2+1)==2)
  s.speed(K.unparkMovedKmh-4); assert(s.play(K.scKickPeriod*2)==2,'crawling under K.unparkMovedKmh: still kicked')
  s.speed(K.unparkMovedKmh+2); s.play(0.5); s.speed(0)
  local kicks=s.play(K.scKickPeriod*4); assert(kicks==0,'the car has moved: no more kicks ('..kicks..')')
 end)
 -- Jamais pendant une retenue de l'app ; première relance K.scKickPeriod s après la fin de la retenue.
 for _,hold in ipairs({'pitHold','stopHold','startDelay'}) do
  scene(function(s)
   local function held(cmd) if hold=='startDelay' then cmd.startDelay=3 else cmd[hold]=true end end
   local kicks=s.play(K.scKickPeriod*4,held)
   assert(kicks==0 and s.noted(line)==0,hold..': never kicked while the app holds the car ('..kicks..')')
   kicks=s.play(K.scKickPeriod-0.5); assert(kicks==0,hold..': not at once after the hold ('..kicks..')')
   kicks=s.play(1); assert(kicks==1 and s.noted(line)==1,hold..': first kick K.scKickPeriod s after the hold ('..kicks..')')
  end)
 end
end
-- Point 12 : début de la dérive (src/incidents.lua), par le moteur, scène de LOCK_ONSET_FEED_2091 : la voiture 2
-- glisse (12°) une demi-seconde à o.kmh depuis 1000 m, puis s'arrête à 1150 m (incident). o.again : encore dans cet
-- incident (elle vient de repartir), elle glisse de nouveau à 1200 m, roule 3 s, puis s'arrête à 1300 m (nouvel incident).
-- Rend les lignes « lieu retenu » à 1000 m, à 1200 m, et le nombre d'incidents.
local function onsetRun(o)
 local e,f=F.scene('C',3); E.changed(e); f.started=true; F.tick(e,f,0.2)
 local function frames(n,z,kmh,slip,step)
  for k=1,n do
   F.place(f,2,z+(step or 0)*k,kmh); F.place(f,1,-5000,150); F.place(f,3,6000,150)
   for i=1,3 do f.cars[i].lap=3 end
   f.cars[2].slip=slip or 0
   F.tick(e,f,1/60)
  end
 end
 frames(30,1000,o.kmh,12,0.5)
 frames(8*60,1150,0)
 local inIncident=e.incidents.cars[2].incident==true
 if o.again then
  frames(30,1200,200,12,0.5)
  inIncident=inIncident and e.incidents.cars[2].incident==true
  frames(3*60,1250,200)
  assert(not e.incidents.cars[2].incident,'first incident over')
  frames(4*60,1300,0)
 end
 local function lines(m) return count(e,string.format('incident: lieu retenu pour les zones %d m',m))+count(e,string.format('incident: lieu retenu pour les zones %d m',m+1)) end
 return lines(1000),lines(1200),count(e,'incident: arret'),inIncident,count(e,'lieu retenu pour les zones')
end
tests.LOCK_ONSET_GUARDS_210WB=function()
 assert(K.onsetZones==true and K.onsetKmh==60 and K.onsetRecent==8)
 local first,_,incidents,_,all=onsetRun({kmh=K.onsetKmh+5})
 assert(first==1 and all==1 and incidents==1,'slide just above K.onsetKmh: start of the slide kept ('..first..', '..all..')')
 first,_,incidents,_,all=onsetRun({kmh=K.onsetKmh-5})
 assert(all==0 and incidents==1,'slide under K.onsetKmh: never noted, the place where the car stopped ('..all..')')
 local second,during
 first,second,incidents,during,all=onsetRun({kmh=200,again=true})
 assert(during and incidents==2,'scene: second slide during the first incident, then a second incident ('..tostring(during)..', '..incidents..')')
 assert(first==1 and second==0 and all==1,'slide during an incident already under way: never noted ('..first..', '..second..', '..all..')')
end
-- Point 13 : limites des points difficiles par classe (M.classSpot de src/incidents.lua, atteinte par M.hotspotNote),
-- sur la table des incidents d'un moteur en course à deux classes (allure de la flotte donnée par le moteur) : plafond
-- K.hotspotMax, part du tour, refus là où les IA sont à fond, fenêtre de temps, voitures et accidents distincts, pas de
-- doublon.
tests.LOCK_CLASS_SPOT_LIMITS_210WB=function()
 local I=require('src/incidents')
 assert(K.hotspotMax==8 and K.hotspotClassCount==2 and K.hotspotWindow==300 and K.hotspotMeters==100 and K.hotspotLengthShare==0.25)
 local function scene()
  local e,f=F.scene('C',4); local p=e.profiles.C
  p.multiClass=true; p.classPatterns='car_2:1,car_3:1,car_4:2'; p.section_accidents=true; E.changed(e)
  e.startedAt=-1000; f.started=true
  for i=1,4 do F.place(f,i,(i-1)*2000,150); f.cars[i].lap=3 end
  F.tick(e,f,2/60)
  assert(e.incidents.classes==2 and e.incidents.flatFleet==e.delta.fleet,'two classes, fleet pace given by the engine')
  return e,f,e.incidents
 end
 local L=10000
 -- Deux sorties de la classe 1 à l'endroit z (voitures et accidents distincts).
 local function pair(t,z,length,now,k) I.hotspotNote(t,z/length,length,now,100+k,false,nil,1); I.hotspotNote(t,(z+10)/length,length,now+1,200+k,false,nil,1) end
 -- Plafond : au plus K.hotspotMax points par classe.
 local e,_,t=scene()
 for k=1,K.hotspotMax+1 do pair(t,k*1000,L,e.time+k*2,k) end
 assert(I.spotCount(t,true)==K.hotspotMax and I.spotCount(t,false)==0,'at most K.hotspotMax class spots ('..I.spotCount(t,true)..')')
 assert(I.dangerCut(t,(K.hotspotMax*1000-50)/L,L,e.time+30,false,1)>0 and I.dangerCut(t,((K.hotspotMax+1)*1000-50)/L,L,e.time+30,false,1)==0,'the ninth place is not armed')
 -- Part du tour : circuit de 3 km : trois points au plus (au-delà, plus du quart du tour serait plafonné).
 e,_,t=scene()
 for k=1,5 do pair(t,k*500,3000,e.time+k*2,k) end
 assert(I.spotCount(t,true)==3,'short track: class spots bounded by the share of the lap ('..I.spotCount(t,true)..')')
 -- Là où les IA sont à fond (allure de la flotte sans virage ni freinage) : refusé, une ligne ; avec un freinage : armé.
 local function fleet(e2,dip)
  local bins=e2.delta.bins; local fl=e2.delta.fleet[1] or {}; e2.delta.fleet[1]=fl
  for b=1,bins do local z=(b-0.5)/bins*L; fl[b]=(dip and z>=4000 and z<=4200 and 90 or 250)/3.6 end
 end
 local f
 e,f,t=scene(); fleet(e,false); F.tick(e,f,1/60)
 pair(t,4100,L,e.time,1)
 assert(t.hotspotN==0 and count(e,'zone dangereuse refusee: 4110 m, IA a fond a cet endroit')==1,'flat out: class spot refused, one line ('..t.hotspotN..')')
 e,f,t=scene(); fleet(e,true); F.tick(e,f,1/60)
 pair(t,4100,L,e.time,1)
 assert(t.hotspotN==1 and t.hotspots[1].class==1 and count(e,'zone dangereuse refusee')==0,'braking zone: class spot armed')
 -- Fenêtre de temps : deux sorties à plus de K.hotspotWindow s l'une de l'autre : rien ; dans la fenêtre : armé.
 e,_,t=scene()
 I.hotspotNote(t,5000/L,L,e.time,101,false,nil,1); I.hotspotNote(t,5010/L,L,e.time+K.hotspotWindow+1,201,false,nil,1)
 assert(t.hotspotN==0,'second car after the time window: nothing')
 I.hotspotNote(t,5020/L,L,e.time+K.hotspotWindow+2+K.hotspotWindow-1,301,false,nil,1)
 assert(t.hotspotN==1,'two cars within the time window: armed')
 -- Voitures distinctes, accidents distincts : la même voiture deux fois, ou deux voitures du même accident : rien.
 e,_,t=scene()
 I.hotspotNote(t,5000/L,L,e.time,101,false,nil,1); I.hotspotNote(t,5010/L,L,e.time+5,101,false,nil,1)
 assert(t.hotspotN==0,'the same car twice: nothing')
 I.hotspotNote(t,7000/L,L,e.time,102,false,77,1); I.hotspotNote(t,7010/L,L,e.time+5,103,false,77,1)
 assert(t.hotspotN==0,'two cars of the same accident: nothing')
 -- Pas de doublon : point déjà armé pour la classe : une troisième sortie le relève, un appel direct n'en crée pas un second.
 e,_,t=scene()
 pair(t,5000,L,e.time,1)
 I.hotspotNote(t,5020/L,L,e.time+10,301,false,nil,1)
 assert(t.hotspotN==1 and t.hotspots[1].level==2,'third car: the same spot, raised')
 assert(I.classSpot(t,5030/L,L,e.time+11,1,999)==999 and t.hotspotN==1,'never a second spot of the class at the same place')
 -- Tour 2 de la relecture : un incident pris par le point de sa classe (r.absorbed) n'est plus compté par la règle de
 -- toutes classes. Point de classe 1 armé à 5010 m ; deux autres sorties de la classe 1 à 5100 m (prises par ce point) ;
 -- puis UNE sortie de la classe 2 à 5150 m (à plus de 100 m des deux premières) : pas de point de toutes classes.
 e,_,t=scene()
 pair(t,5000,L,e.time,1)
 I.hotspotNote(t,5100/L,L,e.time+10,301,false,nil,1); I.hotspotNote(t,5100/L,L,e.time+20,302,false,nil,1)
 assert(t.hotspotN==1 and t.hotspots[1].level==3,'class spot raised twice ('..t.hotspots[1].level..')')
 I.hotspotNote(t,5150/L,L,e.time+30,401,false,nil,2)
 assert(I.spotCount(t,false)==0 and I.dangerCut(t,5100/L,L,e.time+31,false,2)==0,'incidents taken by the class spot never counted by the all-class rule ('..I.spotCount(t,false)..')')
 -- (Trois sorties de classes mélangées jamais prises par un point de classe : le point de toutes classes, comme avant.)
 I.hotspotNote(t,8000/L,L,e.time+40,501,false,nil,1); I.hotspotNote(t,8010/L,L,e.time+41,502,false,nil,2); I.hotspotNote(t,8020/L,L,e.time+42,503,false,nil,2)
 assert(I.spotCount(t,false)==1,'mixed classes, three cars: the all-class spot as before')
 -- Non-régression (défaut du tour 2, corrigé au tour 3) : les deux sorties qui ARMENT le point de classe sont prises par
 -- lui aussi : deux sorties de la classe 1 arment le point, une troisième le relève, puis UNE sortie de la classe 2 au
 -- même endroit n'arme pas le point de toutes classes (avant : voitures 101, 201 et 401 comptées, classe 2 plafonnée).
 e,_,t=scene()
 pair(t,5000,L,e.time,1)
 I.hotspotNote(t,5020/L,L,e.time+10,301,false,nil,1)
 assert(t.hotspotN==1 and t.hotspots[1].level==2,'class spot armed then raised')
 I.hotspotNote(t,5030/L,L,e.time+20,401,false,nil,2)
 assert(I.spotCount(t,false)==0 and I.dangerCut(t,4950/L,L,e.time+21,false,2)==0,'one car of class 2 at the same place: the all-class spot is not armed ('..I.spotCount(t,false)..')')
 I.hotspotNote(t,5040/L,L,e.time+30,402,false,nil,2)
 assert(I.spotCount(t,false)==0 and I.spotCount(t,true)==2,'a second car of class 2: a spot for class 2, still no all-class spot')
 -- Sans classe (une seule classe en piste) : jamais de point par classe.
 e,_,t=scene()
 I.hotspotNote(t,5000/L,L,e.time,101,false,nil,nil); I.hotspotNote(t,5010/L,L,e.time+1,201,false,nil,nil)
 assert(t.hotspotN==0,'no class: no class spot')
end
-- Point 14 : coéquipiers, par le pas du moteur (appel de M.teamsUpdate dans src/engine.lua) : dossiers des voitures
-- changés en cours de séance, relus toutes les K.teamPeriod s.
tests.LOCK_TEAMS_WIRED_210WB=function()
 assert(K.teams==true and K.teamPeriod==5 and K.teamShare==0.6)
 local function scene(ids)
  local e,f=F.scene('C',#ids); E.changed(e); f.started=true
  for i,id in ipairs(ids) do f.cars[i].id=id end
  return e,f
 end
 -- La première lecture (dossiers d'origine, tous différents) a eu lieu à la création : rien avant K.teamPeriod s.
 local e,f=scene({'a','a','b','b','c','c'})
 F.tick(e,f,K.teamPeriod-1)
 assert(e.teamMate[1]==0 and count(e,'coequipiers')==0,'not read again before K.teamPeriod s')
 F.tick(e,f,1.5)
 assert(e.teamMate[1]==2 and e.teamMate[2]==1 and e.teamMate[3]==4 and e.teamMate[5]==6 and count(e,'coequipiers: 3 ecuries reconnues (dossier de voiture)')==1,'read by the engine step every K.teamPeriod s')
 -- Une voiture change (autre dossier) : paires refaites à la lecture suivante, une ligne.
 f.cars[2].id='z'
 F.tick(e,f,K.teamPeriod+0.5)
 assert(e.teamMate[1]==0 and e.teamMate[2]==0 and e.teamMate[3]==4 and e.teamMate[5]==6 and count(e,'coequipiers: 2 ecuries reconnues')==1,'a car changes: pairs made again ('..e.teamMate[1]..')')
 -- Trois voitures dans le même dossier ne font pas une écurie (les autres paires restent).
 e,f=scene({'a','a','a','b','b','c','c','d','d'})
 F.tick(e,f,K.teamPeriod+0.5)
 assert(e.teamMate[1]==0 and e.teamMate[2]==0 and e.teamMate[3]==0 and e.teamMate[4]==5 and e.teamMate[6]==7 and e.teamMate[8]==9 and count(e,'coequipiers: 3 ecuries reconnues')==1,'three cars in one folder: not a team')
 -- La voiture de sécurité n'est jamais comptée : ni comme coéquipière de la voiture du même dossier, ni dans le
 -- nombre de voitures (2 paires sur 6 voitures : écuries ; sur 7, elles ne couvriraient pas K.teamShare).
 -- (Modèle de la voiture de sécurité aussi roulé par une concurrente : celle à la livrée « safety » l'est.)
 e,f=scene({'a','a','b','b','x','y','x'}); e.g.safetyCarModel='x'; f.cars[7].skinSafety=true
 F.tick(e,f,K.teamPeriod+0.5)
 assert(f.cars[7].safetyCar==true and not f.cars[5].safetyCar,'scene: car 7 is the safety car, car 5 races')
 assert(e.teamMate[5]==0 and e.teamMate[7]==0,'safety car: never a teammate')
 assert(e.teamMate[1]==2 and e.teamMate[3]==4 and count(e,'coequipiers: 2 ecuries reconnues')==1,'safety car: never counted in the field')
end
-- Point 15 : sélecteur des modèles (src/config.lua : C.modelKey, C.modelClass, C.setModelClass). Le clic du sélecteur
-- (D.modelBlock de src/ui.lua) est un cas d'intégration (LOCK_MODEL_SELECTOR_CLICK_210WB, proposé à part).
tests.LOCK_MODEL_KEY_210WB=function()
 local function cls(text,id) return C.modelClass((C.patterns(text)),id) end
 -- Deux dossiers qui partagent leurs K.maxPatternLength premiers caractères : un seul motif (une seule ligne du
 -- sélecteur, qui regroupe par motif), contenu dans les deux dossiers ; jamais deux motifs identiques dans le texte.
 local a,b='rss_formula_hybrid_2026_long_folder_name_s1','rss_formula_hybrid_2026_long_folder_name_s2'
 local key=C.modelKey(a)
 assert(K.maxPatternLength==32 and #key==32 and key==a:sub(1,32) and C.modelKey(b)==key,'same key for both folders ('..key..')')
 local t=C.setModelClass('',a,1)
 local rows,valid=C.patterns(t)
 assert(t==key..':1' and valid and #rows==1 and cls(t,a)==1 and cls(t,b)==1,'the key is a valid pattern that recognises both folders')
 t=C.setModelClass(t,b,2); assert(t==key..':2' and cls(t,a)==2,'one pattern, never two ('..t..')')
 assert(C.setModelClass(t,a,nil)=='','AUTO removes it')
 -- Dossier avec des points, des espaces, des majuscules : la plus longue suite permise, en minuscules (la première à
 -- égalité), toujours contenue dans le dossier : le modèle est reconnu par son propre motif.
 assert(C.modelKey('Formula.Hybrid 2026 S1')=='formula' and C.modelKey('ks.porsche 911')=='porsche' and C.modelKey('ab.cd')=='ab' and C.modelKey('GT-R_2017 (v2)')=='gt-r_2017','longest legal run, lower case, the first one when equal')
 for _,id in ipairs({'Formula.Hybrid 2026 S1','My Car.V2 Evo','GT-R_2017 (v2)','BMW_M4_GT3',a}) do
  local k=C.modelKey(id); assert(k and id:lower():find(k,1,true),'key contained in the folder: '..id)
  local text=C.setModelClass('',id,3); assert(text==k..':3' and cls(text,id)==3,'model recognised by its own pattern: '..id)
 end
 for _,id in ipairs({'','...',' . ','(!)'}) do
  assert(C.modelKey(id)==nil,'no legal character: no key'); local r,why=C.setModelClass('',id,1); assert(r==nil and why=='invalid')
 end
 assert(C.modelKey(42)==nil and C.modelKey(nil)==nil)
 -- C.modelClass : la classe et le motif qui la donne (premier motif contenu dans le dossier, sans casse) ; rien : nil.
 rows=C.patterns('gt3:3,bmw_m4_gt3:1')
 local c,by=C.modelClass(rows,'BMW_M4_GT3'); assert(c==3 and by=='gt3','class and the pattern that gives it ('..tostring(c)..', '..tostring(by)..')')
 c,by=C.modelClass(C.patterns('bmw_m4_gt3:1,gt3:3'),'bmw_m4_gt3'); assert(c==1 and by=='bmw_m4_gt3')
 c,by=C.modelClass(rows,'ferrari_488'); assert(c==nil and by==nil,'no pattern: auto')
 assert(C.modelClass(rows,nil)==nil and C.modelClass({},'bmw_m4_gt3')==nil)
 -- AUTO sur un modèle qui tient sa classe du motif d'un autre modèle (son dossier contient ce motif) : texte inchangé
 -- (le sélecteur le dit avec le motif) ; le modèle qui donne la classe, lui, retire bien son motif.
 local text='gt3_r:2,lmp1:1'
 c,by=C.modelClass(C.patterns(text),'gt3_r_2016'); assert(c==2 and by=='gt3_r')
 assert(C.setModelClass(text,'gt3_r_2016',nil)==text,'AUTO on an inherited class: text unchanged')
 assert(C.setModelClass(text,'gt3_r',nil)=='lmp1:1','AUTO on the model that gives the class: pattern removed')
 -- Une classe choisie pour ce modèle passe devant le motif hérité ; AUTO ensuite rend la classe héritée.
 t=C.setModelClass(text,'gt3_r_2016',4); assert(t=='gt3_r_2016:4,gt3_r:2,lmp1:1' and cls(t,'gt3_r_2016')==4 and cls(t,'gt3_r')==2,t)
 assert(C.setModelClass(t,'gt3_r_2016',nil)==text,'back to the inherited class')
end
-- Fin de course calculée : gain des pneus neufs plafonné comme le rythme appliqué (src/wear.lua) quand le rythme selon
-- l'usure est réglé : par tour, au plus K.wearRaceMaxLoss (et K.wearRaceMult fois la courbe). Pneus à 50 %, 1 % par tour,
-- tours de 90 s : à 21 tours de l'arrivée, gain plafonné de 53 s (plus de 80 s sans plafond). Arrêt qui coûte 63 s :
-- reste en piste ; arrêt qui coûte 40 s : l'arrêt reste.
tests.LOCK_END_WEAR_CAP_210WB=function()
 assert(K.endWearCalc==true and K.wearRaceMaxLoss==0.03 and K.wearRaceMult==1.8)
 local function run(lane)
  local o={laps=30,wearPace=true,wear=function(lap) return 0.50-(10-lap)*0.01 end}
  o.each=function(e,f) local pl=e.pitloss; pl.laneTime=lane; pl.frac=0.08; pl.samples=1; pl.known=true; for i=1,f.count do e.pits.cars[i].lapTime=90 end end
  local e,f=wearScene(o)
  local c=wearLaps(e,f,o,8,10)
  return c,count(e,'strategie: Driver_2 reste en piste jusqu a l arrivee'),e
 end
 local c,line,e=run(70)
 assert(not c.wanted and c.stops==0 and line==1,'gain capped like the applied pace: under the cost of the stop, stays out ('..tostring(c.stops)..', '..line..')')
 assert(count(e,'(pneus a 49 %, 21 tours, gain d un arret 53.3 s pour 62.8 s perdus)')==1,'capped gain written')
 c,line=run(47)
 assert(c.wanted and c.cause=='tyres' and line==0,'cheap stop: still worth it ('..tostring(c.stops)..')')
end
-- Profil Course choisi à la main hors d'une vraie course (ici en qualifications : f.type=2), par le déroulement du
-- moteur (sites de C.realRace de src/engine.lua) : (a) pas d'abandon après un dépannage, (b) pas de dépannage d'une IA
-- lente et endommagée au pas (elle reste jugée lente), (c) pas de secours de la sortie des stands après un drapeau rouge.
-- En course (profil choisi à la main aussi) : les trois ont lieu.
local function handPicked(e,f,kind) if kind then f.type=kind; e.g.autoProfile=false; e.g.manualProfile='C' end end
tests.LOCK_REAL_RACE_ENGINE_210WB=function()
 assert(K.recoverRetire==true and K.slowCrawlTow==true and K.redRescue==true)
 -- (a) Scène de LOCK_RECOVERED_RETIRE_164 : moteur cassé, immobile en piste, dépannée, puis arrivée à son stand.
 local function broken(kind)
  local e,f=F.scene('C',3); handPicked(e,f,kind); E.changed(e)
  F.place(f,1,-4000,120); F.place(f,2,-3000,200); F.place(f,3,5166,0); f.cars[3].engineLife=0
  local recovered=false
  for _=1,40 do F.place(f,3,5166,0); f.cars[3].engineLife=0; F.tick(e,f,0.25); if e.commands[3].recover then recovered=true; break end end
  assert(e.profile=='C' and recovered and e.commands[3].recoverReason=='cassee','scene: Race profile, broken car recovered ('..tostring(e.commands[3].recoverReason)..')')
  local pending=e.states[3].retirePending
  f.cars[3].pit=true; f.cars[3].inPitBox=true; F.tick(e,f,1/60)
  return pending,e.states[3].retired==true,count(e,'IA abandonnee:'),e.commands[3].scPark==true
 end
 local pending,retired,line,parked=broken(3)
 assert(pending=='cassee' and retired and line==1 and parked,'race: towed broken car retires')
 for _,kind in ipairs({2,1}) do
  pending,retired,line,parked=broken(kind)
  assert(pending==nil and not retired and line==0 and not parked,'practice or qualifying with the Race profile: towed, never retired ('..tostring(pending)..')')
 end
 -- (b) Scène de LOCK_SLOW_CRAWL_TOWED_208 : voiture 2 endommagée au pas à 30 km/h (allure de sa classe : 239 km/h), une
 -- voiture derrière elle.
 local function crawler(kind)
  local e,f=F.scene('C',3); e.profiles.C.personalLineJitter=0; handPicked(e,f,kind); E.changed(e)
  f.length=7004; F.tick(e,f,1/60)
  F.place(f,1,651,200); F.place(f,2,3651,30); F.place(f,3,3611,30)
  local towAt,abnAt
  for k=1,20*60 do
   for i=2,3 do local st=e.states[i]; st.paceCount=e.delta.bins; for bin=1,e.delta.bins do st.pace[bin]=239/3.6 end; st.paceMean=239/3.6; st.longRatio=1; st.longRatioTime=K.longRatioMin+1 end
   e.states[2].longRatioTime=0
   local a2=f.cars[2]; a2.damageSuspension=0.24; a2.damageBody=116
   e.pits.entrySpline=-1
   F.tick(e,f,1/60,true)
   if e.states[2].abnormal and not abnAt then abnAt=k/60 end
   if e.commands[2].recover and not towAt then towAt=k/60 end
  end
  return towAt,abnAt,count(e,'IA lente et endommagee au pas: Driver_2'),e.stats.slowTow or 0
 end
 local towAt,abnAt,lines,stat=crawler(3)
 assert(abnAt and towAt and towAt>=K.slowTowTime-0.1 and lines==1 and stat==1,'race: damaged crawler towed to its box ('..tostring(towAt)..')')
 towAt,abnAt,lines,stat=crawler(2)
 assert(abnAt and abnAt<=K.slowObstacleTime+1,'qualifying with the Race profile: still judged slow ('..tostring(abnAt)..')')
 assert(not towAt and lines==0 and stat==0,'qualifying with the Race profile: never towed ('..tostring(towAt)..')')
 -- (c) Scène de LOCK_RED_RESCUE_208 (sans abandons) : drapeau rouge, tout le monde à son emplacement, relance sous
 -- voiture de sécurité ; les IA libérées restent immobiles à leur emplacement.
 local function rescue(kind)
  local e,f=F.scene('C',8); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; e.profiles.C.redFlagHold=20; e.g.safetyCarModel='car_8'
  handPicked(e,f,kind); E.changed(e)
  e.positionCap=true; e.teleportCap=true
  F.place(f,8,0,0); f.cars[8].pit=true; f.cars[8].inPitBox=true
  F.block(f,{3,4,5},600); F.place(f,2,3000,120); F.place(f,6,5000,120); F.place(f,7,7000,120)
  for i=1,7 do f.cars[i].position=i end
  F.tick(e,f,K.redIncidentStill+1); local t=e.incidents; assert(e.profile=='C' and t.red and t.safety==8,'scene: red flag')
  for i=2,7 do local a=f.cars[i]; F.place(f,i,100+i*20,0); a.pit=true; a.inPitBox=true end
  F.place(f,1,100,0); f.cars[1].pit=true; f.cars[1].inPitBox=true
  for _=1,200 do if not t.red then break end; F.tick(e,f,0.5) end
  for _=1,120 do if t.safetyPhase=='place' then break end; F.tick(e,f,0.25) end
  assert(t.neutral and t.relaunch and t.safetyPhase=='place','scene: relaunch under the Safety Car')
  local at=e.commands[8].place*f.length
  f.cars[8].pit=false; f.cars[8].inPitBox=false; F.place(f,8,at,80); F.tick(e,f,0.1)
  F.place(f,8,at+200,80); F.tick(e,f,0.1)
  assert(t.safetyPhase=='out' and t.releaseN==7,'scene: Safety Car on track, seven cars to release')
  local wakes,places=0,0
  for _=1,90*60 do
   F.tick(e,f,1/60)
   for i=2,7 do local cmd=e.commands[i]; if cmd.redWake then wakes=wakes+1 end; if (cmd.place or -1)>=0 then places=places+1 end end
  end
  assert(t.openedAt[3]>-math.huge and e.time-t.openedAt[3]>K.redRescueWake+K.redRescuePlace,'scene: exit of car 3 open for long enough')
  return wakes,places,count(e,'sortie des stands: Driver_3 reveillee'),count(e,'sortie des stands: Driver_3 toujours immobile')
 end
 local wakes,places,woken,asked=rescue(3)
 assert(wakes>0 and places>0 and woken==1 and asked==1,'race: released AI stuck in its box is woken up, then placed on track ('..wakes..', '..places..')')
 wakes,places,woken,asked=rescue(2)
 assert(wakes==0 and places==0 and woken==0 and asked==0,'qualifying with the Race profile: no pit exit rescue ('..wakes..', '..places..')')
end
-- Pose de CSP en attente de contrôle au changement de séance (src/applier.lua, a.poseSession), sur le vrai applicateur
-- et l'imitation de CSP (scène de LOCK_POSE_ONCE_2091 : pose écrite, voiture jamais déplacée) : la séance change avant
-- K.placeVerify s : contrôle oublié, la pose n'est pas jugée « jamais vue » et les poses suivantes restent permises.
-- Même séance : pose jugée jamais vue, plus aucune pose.
tests.LOCK_POSE_SESSION_210WB=function()
 local A=require('src/applier')
 local function run(newSession)
  local host=require('tests/host').create(true); local e,f=F.scene('J'); local a=A.new(); assert(host and A.access(a))
  host.sim.trackLengthM=f.length
  local notes={}; a.note=function(level,text) notes[#notes+1]=level..' '..text end
  local function noted(text) local n=0; for _,line in ipairs(notes) do if line:find(text,1,true) then n=n+1 end end return n end
  for _,cmd in ipairs(e.commands) do cmd.active=false; cmd.stopHold=false; cmd.mergeHold=false end
  local cmd=e.commands[2]
  local writes=host.positionWrites or 0
  cmd.place=0.5; cmd.placeFor='rejoin2.7'
  A.apply(a,f,e.commands,e.g,10)
  assert((host.positionWrites or 0)==writes+1 and noted('INFO deplacement: pose de')==1,'scene: one placing written')
  A.apply(a,f,e.commands,e.g,10.5)
  if newSession then f.session=f.session+1 end
  for now=11,10+K.placeVerify+10,0.5 do A.apply(a,f,e.commands,e.g,now) end
  local broken,unseen=a.poseBroken==true,noted('jamais vue sur la voiture')
  -- Nouvelle demande (autre incident).
  cmd.placeFor='rejoin2.8'; A.apply(a,f,e.commands,e.g,10+K.placeVerify+20)
  return broken,unseen,(host.positionWrites or 0)-writes
 end
 local broken,unseen,writes=run(false)
 assert(broken and unseen==1 and writes==1,'same session: unseen placing, no more placing ('..writes..')')
 broken,unseen,writes=run(true)
 assert(not broken and unseen==0,'session changed before the check: never taken for an unseen placing ('..unseen..')')
 assert(writes==2,'later placing still allowed ('..writes..')')
end
-- Résumé de la minute (src/journal.lua, bloc « nouveautes ») : compteurs nourris par le vrai déroulement : undercut
-- d'une IA bloquée, pneus secs gardés en fin de course, arrêt de réparation ; chacun fait écrire le bloc à lui seul,
-- une fois (la minute suivante, sans rien de neuf : pas de bloc).
tests.LOCK_SUMMARY_NEWS_WIRED_210WB=function()
 local J=require('src/journal')
 local function block(e) local line=J.summary(e); local at=line:find('nouveautes',1,true); return at and line:sub(at) or nil end
 local near=0.7*55
 local at,_,_,e=stuckRun({gaps={near,near,near}})
 local b=block(e)
 assert(at==12 and b and b:find('undercuts d IA bloquees 1, arrets de reparation 0, pneus secs gardes en fin de course 0',1,true),'stuck undercut counted in the summary: '..tostring(b))
 assert(J.english('resume: x | '..b):find('undercuts of stuck AI 1, repair stops 0, dry tyres kept at the end 0',1,true),'translated')
 assert(block(e)==nil,'next minute, nothing new: no block')
 local n
 _,n,e=weatherEnd(18)
 b=block(e)
 assert(n==1 and b and b:find('undercuts d IA bloquees 0, arrets de reparation 0, pneus secs gardes en fin de course 1',1,true),'dry tyres kept counted in the summary: '..tostring(b))
 assert(block(e)==nil,'next minute, nothing new: no block')
 -- (Arrêt de réparation livré éteint : allumé le temps de la scène.)
 local called,sim
 withK({repairStop=true},function() local _; called,_,sim=repairRun({to=11,hurtAt=7,time=lossFrom(3.5,9)}) end)
 e=sim.e
 b=block(e)
 assert(called and b and b:find('undercuts d IA bloquees 0, arrets de reparation 1, pneus secs gardes en fin de course 0',1,true),'repair stop counted in the summary: '..tostring(b))
 assert(block(e)==nil,'next minute, nothing new: no block')
end
return tests
