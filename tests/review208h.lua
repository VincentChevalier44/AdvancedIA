-- 2.0.8-test2h30 (25 courses d'essai du pilote du 7 décembre, journaux et replays ; décisions du pilote du même jour par
-- questionnaire) : repose en piste d'une IA intacte arrêtée, dégagement rapide de la trajectoire en course, reprise au
-- calme jamais sur un simple freinage, bilan chiffré de la course. Chargé par tests/extended.lua. Noms LOCK_*_208
-- (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local J=require('src/journal')
local RS=require('src/racestats')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
tests.K_208H=function()
 assert(K.rejoinPlace==true and K.rejoinPlaceTries==1 and K.rejoinPlaceWait==4 and K.rejoinPlaceAhead==60 and K.rejoinPlaceKmh==80 and K.rejoinPlaceLat==5 and K.placeMoved==5,'put back on track')
 assert(K.rejoinPlaceAhead>K.teleport and K.placeNoDamage==true and K.placeDamageShare==0.5,'placing farther than the jump threshold, never a damaged car')
 assert(K.trackClear==true and K.trackClearWait==3 and K.trackClearPlace==3 and K.trackClearVerdict==4,'racing line cleared')
 assert(K.calmNotBraking==true and K.diveInFile==true and K.cornerAtTurnIn==true and K.alongsideLateral==true and K.startT1Care==true,'owner decisions of 7 Dec')
 assert(K.towPushAccel==0.7 and K.towPushFull==20 and K.towPushRange==35 and K.towPushMin==5 and K.towBoostEndAhead==250 and K.passIgnore==45 and K.passIgnoreRace==20 and K.passIgnoreMaxRace==45,'slipstream and retry')
 assert(K.raceStats==true and K.statZones==12,'race summary')
end

-- Scène : IA 3 intacte arrêtée à 959 m, lat m de la trajectoire ; off : lue hors piste par AC. Rend le moteur, l'image
-- et une fonction qui avance : dès que la pose est commandée depuis 3 images, la voiture est mise au point visé (comme CSP).
local function stoppedScene(o)
 o=o or {}
 local e,f=F.scene(o.profile or 'C',3); e.positionCap=o.cap~=false; e.startedAt=-1000
 if o.setup then o.setup(e,f) end
 local car=F.place(f,3,959,0,o.lat or 16.4); car.offtrack=o.off~=false; car.wheelsOut=o.off~=false and 4 or 0; car.splineLat=o.lat or 16.4
 if o.suspension then car.damageSuspension=o.suspension end
 local r={placed=nil,frames=0,kmh=nil,token=nil}
 local function run(seconds)
  for _=1,math.floor(seconds*60+0.5) do
   F.place(f,2,-4000,120); F.place(f,1,-3000,100)
   if not r.placed then car.kmh=o.kmh or 0; car.speed=(o.kmh or 0)/3.6; if o.suspension then car.damageSuspension=o.suspension end end
   if o.each then o.each(e,f) end
   F.tick(e,f,1/60)
   local cmd=e.commands[3]
   if (cmd.place or -1)>=0 then
    r.frames=r.frames+1; r.kmh=cmd.placeKmh; r.token=cmd.placeFor
    if not r.placed and r.frames>=3 and o.move~=false then r.placed=cmd.place*f.length; F.place(f,3,r.placed,80,0); car.offtrack=false; car.wheelsOut=0 end
   end
   if r.placed then F.place(f,3,f.cars[3].z+80/3.6/60,80,0) end
  end
 end
 return e,f,r,run
end
-- LOCK (17 courses du 7 décembre : IA intactes arrêtées hors piste, tenues frein serré par l'IA d'AC, « ne repart pas apres
-- 3 essai(s) » puis dépannées ; diagnostic de la test2h17 : rien de l'app ne les retient ; décision du pilote, « La
-- reposer au bord de la piste » ; 35 reposes réussies ensuite sur 8 circuits) : un essai, puis pose K.rejoinPlaceAhead m
-- plus loin (au-delà du seuil de saut K.teleport), élan K.rejoinPlaceKmh, jeton ; vue en piste : une ligne, incident
-- effacé. Témoins : sans la fonction de déplacement de CSP, sous neutralisation, ou voiture abîmée : jamais de pose.
tests.LOCK_REJOIN_PLACE_208=function()
 local e,f,r,run=stoppedScene()
 run(14)
 assert(count(e,'IA accidentee: redemarrage demande (essai 1), Driver_3')==1,'one restart attempt first')
 assert(count(e,'IA accidentee: Driver_3 immobile hors piste apres 1 essai(s), repose en piste demandee')==1,'placing asked once, after one attempt')
 assert(r.placed and math.abs(r.placed-959-K.rejoinPlaceAhead)<1 and r.kmh==K.rejoinPlaceKmh and r.token=='rejoin3.1','placed '..K.rejoinPlaceAhead..' m ahead, with its launch speed and token ('..tostring(r.placed)..', '..tostring(r.kmh)..', '..tostring(r.token)..')')
 assert(count(e,'IA accidentee: Driver_3 reposee en piste a 1019 m')==1,'seen on track: one line')
 local c=e.incidents.cars[3]
 assert(not c.incident and not c.dismissed and not c.rejoining and c.placeAsked==nil,'incident cleared after the placing')
 assert(J.english('IA accidentee: Driver_3 reposee en piste a 1019 m, 0 s apres la demande (tours 1 avant, 1 apres)')=='crashed AI: Driver_3 put back on track at 1019 m, 0 s after the request (laps 1 before, 1 after)','English line')
 -- Jamais déclarée reposée sans avoir bougé (défaut de la première correction, test2h19).
 local e0,_,r0,run0=stoppedScene({move=false}); run0(14)
 assert(r0.frames>0 and count(e0,'reposee en piste')==0,'not moved: never said put back')
 for label,o in pairs({['no CSP position function']={cap=false},['damaged car']={suspension=K.slowPitSuspension*K.placeDamageShare+0.01}}) do
  local e2,_,r2,run2=stoppedScene(o); run2(14)
  assert(r2.frames==0 and count(e2,'repose en piste demandee')==0,label..': never placed')
 end
 -- Sous neutralisation : jamais (fonction appelée seule, la neutralisation étant recalculée à chaque image du moteur).
 local e3,f3,_,run3=stoppedScene({cap=false})
 local I=require('src/incidents'); local t3=e3.incidents; local c3=t3.cars[3]
 for _=1,200 do run3(0.1); if c3.rejoinTries>=1 and e3.time>=c3.rejoinNext-K.rejoinGap+K.rejoinPlaceWait+0.2 then break end end
 assert(c3.rejoining and c3.rejoinTries==1,'scene: one attempt, placing window open')
 t3.positionCap=true; t3.placeGranted=false
 t3.neutral=true; e3.commands[3].place=-1; I.rejoinPlace(t3,f3,e3.commands,e3.run,e3.time)
 assert(e3.commands[3].place==-1,'under a neutralisation: never placed')
 t3.neutral=false; I.rejoinPlace(t3,f3,e3.commands,e3.run,e3.time)
 assert(e3.commands[3].place>=0,'witness: same image without the neutralisation: placed')
end
-- LOCK (Silverstone, Imola, Monza du 7 décembre : huit IA arrêtées à 6-21 m de la trajectoire sur un dégagement compté
-- « en piste » par AC, jamais reposées) : lue en piste mais à K.rejoinPlaceLat m ou plus de la trajectoire : reposée ;
-- en essais, à 2 m (sur la piste) : jamais.
tests.LOCK_REJOIN_PLACE_FAR_ONTRACK_208=function()
 local e,_,r,run=stoppedScene({off=false}); run(14)
 assert(r.placed and count(e,'reposee en piste')==1,'read on track 16 m from the line: put back')
 local e2,_,r2,run2=stoppedScene({off=false,lat=2,profile='P'}); run2(14)
 assert(r2.frames==0 and count(e2,'repose en piste demandee')==0,'practice, 2 m from the line: never placed')
end
-- LOCK (Monza 16:49 et Spa 17:19 : IA en tête-à-queue restée 20 à 35 s sur la trajectoire, bouchons de 11 et 8 contacts ;
-- décision du pilote, « Dégager en 6 s » ; Monza 18:53 : dégagée en 8 à 13 s, 2 contacts) : en course, hors départ et
-- premier tour, sur la trajectoire : un seul essai, verdict K.trackClearVerdict s après ; en essais : K.rejoinTries essais.
tests.LOCK_TRACK_CLEAR_208=function()
 local e,_,_,run=stoppedScene({off=false,lat=0.5,cap=false})
 local c=e.incidents.cars[3]
 run(K.rejoinStill+1.5)
 assert(c.rejoinTries==1 and c.rejoining and not c.cannot,'race, on the line: one attempt running ('..tostring(c.rejoinTries)..')')
 run(K.trackClearVerdict+1)
 assert(c.cannot=='ne repart pas apres 1 essai(s)' and c.rejoinTries==1 and not c.rejoining,'verdict '..K.trackClearVerdict..' s after the single attempt ('..tostring(c.cannot)..')')
 -- Série du 8 décembre (IA accidentée qui roule au pas, 6 km/h, jugée « ne repart pas » 4 s après son essai puis dépannée) :
 -- le verdict rapide ne vaut que pour une voiture vraiment à l'arrêt (sous K.redStopSpeed km/h).
 local e3,_,_,run3=stoppedScene({off=false,lat=0.5,cap=false,kmh=6})
 local c3=e3.incidents.cars[3]
 for _=1,300 do run3(0.1); if c3.rejoinTries>=1 then break end end
 assert(c3.rejoinTries==1,'scene: crawling car, first attempt')
 run3(K.trackClearVerdict+1)
 assert(not c3.cannot,'crawling at 6 km/h on the line: no quick verdict ('..tostring(c3.cannot)..')')
 local e2,_,_,run2=stoppedScene({off=false,lat=0.5,cap=false,profile='P'})
 local c2=e2.incidents.cars[3]
 run2(K.rejoinStill+K.rejoinGap+2)
 assert(c2.rejoinTries>=2 and not c2.cannot,'practice: several attempts as before ('..tostring(c2.rejoinTries)..')')
end
-- LOCK (Monza 19:16 : 7 tentatives finies « contact, reprise au calme » sans aucun contact, attaquant à hauteur au gros
-- freinage ; 4 de ces IA, ralenties 4 s, percutées par l'arrière 2 à 3 s plus tard) : perte de K.contactDrop km/h en
-- K.contactWindow s avec une voiture toute proche : reprise au calme seulement sans freinage du pilote, ou si AC signale
-- la collision.
tests.LOCK_CALM_NOT_BRAKING_208=function()
 local function drop(brake,collided)
  local e,f=F.scene('C',3); e.startedAt=-1000; e.profiles.C.contactRecovery=true; E.changed(e)
  local z=3*f.length+1000; local s=e.states[2]; local calm=false
  for k=1,90 do
   local v=k<45 and 250 or 250-(k-45)*2.5
   z=z+v/3.6/60
   F.place(f,1,z-5000,100); F.place(f,2,z,v,0); F.place(f,3,z+2,v,3.5)
   f.cars[2].brake=k>=45 and brake or 0; f.cars[3].brake=f.cars[2].brake; f.cars[2].collided=collided and k>=45 or false
   F.tick(e,f,1/60)
   if s.state=='CALM' then calm=true end
  end
  return calm
 end
 assert(not drop(0.9,false),'heavy braking alongside, no collision: no calm recovery')
 assert(drop(0,false),'witness: same speed loss without braking: calm recovery')
 assert(drop(0.9,true),'witness: braking with a collision reported by AC: calm recovery')
 local was=K.calmNotBraking; K.calmNotBraking=false
 local ok,res=pcall(drop,0.9,false); K.calmNotBraking=was
 assert(ok and res,'rule off: as before')
end
-- LOCK (demande du pilote du 7 décembre : journal enrichi pour affiner sur tous les circuits) : dépassement réel compté
-- et classé, contact classé, bilan écrit à l'arrivée, ligne du fichier de bilan avec autant de champs que l'en-tête.
tests.LOCK_RACE_STATS_208=function()
 local e,f=F.scene('C',5); e.startedAt=-1000
 local z=3*f.length+1000
 for k=1,60*14 do
  F.place(f,1,z-6000,100); F.place(f,2,z+k*150/3.6/60,150); F.place(f,3,z-150+k*200/3.6/60,200,3)
  F.place(f,4,z+2000+k*150/3.6/60,150); F.place(f,5,z+3000+k*150/3.6/60,150)
  for i=2,5 do f.cars[i].yawRate=0; f.cars[i].brake=0 end
  F.tick(e,f,1/60)
 end
 local t=e.raceStats
 assert(t.passLine==1 and t.passBrake==0 and t.passCorner==0 and t.passSlow==0 and t.cars==4,'one real overtake on the straight ('..t.passLine..'/'..t.passBrake..'/'..t.passCorner..'/'..t.passSlow..', '..t.cars..' cars)')
 RS.contact(t,e,f,2,3,e.time)
 assert(t.contacts==1 and t.cSide==1 and t.cRear==0 and t.cHard==1,'side contact at more than '..K.statHardKmh..' km/h')
 assert(not t.done and t.row==nil,'no summary before the finish')
 f.finished=true; F.tick(e,f,1/60)
 assert(t.done and count(e,'bilan de course (arrivee): ')==1 and count(e,'bilan des contacts: 1 ')==1 and count(e,'bilan des incidents: ')==1,'summary written once at the end of the session')
 assert(count(e,'depassements reels 1 (ligne droite 1, freinage 0, virage 0 ; 0 dans un bouchon')==1,'real overtakes in the summary')
 local fields=select(2,t.row:gsub(';',';'))+1; local head=select(2,RS.header:gsub(';',';'))+1
 assert(fields==head and t.row:find('^{date};Beta '),'file row: '..fields..' fields for '..head..' headers')
 assert(J.english('bilan des contacts: 1 (en roulant 0, au freinage 0, bouchon 0, depart et premier tour 1 ; par l arriere 0, de cote 1, a plus de 30 km/h 1)')
  =='contact summary: 1 (at speed 0, under braking 0, traffic jam 0, start and first lap 1; rear-end 0, side 1, over 30 km/h 1)','English line')
 -- Hors course : rien.
 local p,fp=F.scene('P',3); for _=1,120 do F.tick(p,fp,1/60) end
 assert(p.raceStats.started==nil,'practice: no race summary')
end

return tests
