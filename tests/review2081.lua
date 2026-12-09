-- 2.0.8.1 (course du pilote du 8 décembre à Silverstone, journal et replay ; décision du pilote du même jour par
-- questionnaire) : le premier virage attentif imposé finit une fois la zone de freinage du premier virage passée, plus au
-- premier frein relâché n'importe où (accordéon du peloton dans la ligne droite du départ). Chargé par
-- tests/extended.lua. Noms LOCK_*_2081 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local FirstLap=require('src/firstlap')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local LENGTH=5802
local POINT=275 -- zone de freinage du premier virage (Abbey, apprise des IA de tête au départ)

tests.K_2081=function()
 assert(K.startT1Care==true and K.startT1Pass==30 and K.startT1After==100 and K.rollT1Min==4 and K.rollT1Max==25,'careful first corner after a start')
end

-- Départ arrêté, réglage « premier tour attentif » coupé : premier virage imposé ; point de freinage à POINT m ; IA 2, 3
-- et 4 au départ ; joueur loin.
local function scene()
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=false; f.length=LENGTH; E.changed(e)
 F.place(f,1,-3000,100); F.place(f,2,40,180); F.place(f,3,20,180); F.place(f,4,0,180)
 F.tick(e,f,1/60)
 assert(FirstLap.arm(e,f,e.time,'depart arrete',true),'armed')
 assert(e.fl.on and e.fl.forced and e.states[2].flOn and e.states[3].flOn and e.states[4].flOn,'forced for the three AI')
 e.fl.count=1; e.fl.points[1]=POINT/LENGTH; if e.fl.quiet then e.fl.quiet[1]=false end
 for i=2,4 do e.states[i].nextPerception=0 end
 return e,f
end
-- Une image à z m pour l'IA i (les autres là où elles sont), frein donné.
local function at(e,f,i,z,kmh,brake,ahead)
 if ahead then F.place(f,1,z+ahead,kmh) end
 F.place(f,i,z,kmh); f.cars[i].brake=brake or 0; e.states[i].nextPerception=0; F.tick(e,f,1/60)
end

-- Journal du 8 décembre : fin du premier virage attentif à 26,3 s (22 IA, premier freinage fait 22), donc toutes rendues
-- vers 23,3 s ; le milieu du peloton freine pour le premier virage à 25-26 s ; contacts par l'arrière à 24,9, 25,9 et
-- 26,3 s ; tête-à-queue à 377 et 376 m. Replay : freinages de 40 à 70 km/h dans la ligne droite du départ (18-21 s).
tests.LOCK_FIRST_CORNER_ACCORDION_2081=function()
 local e,f=scene()
 local s=e.states[2]
 F.tick(e,f,K.rollT1Min+0.5)
 -- Accordéon dans la ligne droite : vrai freinage (180 -> 110 km/h) derrière une voiture à 12 m, puis frein relâché,
 -- loin de la zone de freinage.
 for k=1,10 do at(e,f,2,30+k,180,0,12) end
 for k=1,30 do at(e,f,2,40+k,180-k*70/30,0.8,12) end
 for k=1,30 do at(e,f,2,70+k,110,0,12) end
 F.place(f,1,-3000,100)
 assert(s.flOn and s.flW==1 and e.fl.why.virage==0,'straight-line braking 200 m before the first corner: still careful')
 -- Zone de freinage : freine en arrivant, passe le point en freinant, relâche au virage.
 at(e,f,2,POINT-60,230,0); at(e,f,2,POINT-10,220,0.8); at(e,f,2,POINT+5,210,0.8)
 assert(s.flOn and s.flReached,'braking zone reached, still careful while braking')
 for k=1,60 do at(e,f,2,POINT+5+k,170,0.8) end
 -- 2.0.8.1 d (relecture du 8 décembre au soir ; décision du pilote) : relâchement tenu K.firstLapReleaseHold s.
 at(e,f,2,POINT+70,165,0); F.tick(e,f,K.firstLapReleaseHold+1/60)
 assert(not s.flOn and e.fl.why.virage==1,'ended once the braking zone is passed')
 assert(count(e,'premier virage attentif fini: Driver_2 (zone de freinage passee) a 345 m')==1,'one line for the AI: reason, where')
 -- Sans freiner : fin K.startT1After m après la zone.
 local t=e.states[3]
 at(e,f,3,POINT-10,220,0); at(e,f,3,POINT+5,220,0)
 assert(t.flOn and t.flReached and not t.flReachBrake,'car 3 at the zone without braking')
 at(e,f,3,POINT+5+K.startT1After-10,220,0); assert(t.flOn,'not yet K.startT1After m after the zone')
 at(e,f,3,POINT+5+K.startT1After+5,220,0); F.tick(e,f,1/60)
 assert(not t.flOn and e.fl.why.virage==2,'flat corner: ended K.startT1After m after the zone')
 -- Jamais à la zone : fin comme avant (ici peloton étiré, seule loin derrière ; au plus K.rollT1Max s).
 F.tick(e,f,K.rollT1Max)
 assert(not e.states[4].flOn and e.fl.why.virage==2 and e.fl.why.delai+e.fl.why.etire==1,'never at the zone: ended as before')
 assert(count(e,'premier virage attentif fini: Driver_4 (')==1,'logged')
 assert(not e.fl.on and count(e,'depart arrete: fin du premier virage attentif')==1,'end of the first corner logged once')
end

-- Point retiré (freinage léger au lancement) : la zone passée sur ce point ne compte plus.
tests.LOCK_FIRST_CORNER_LIGHT_POINT_2081=function()
 local e,f=scene()
 local s=e.states[2]
 e.fl.count=0; e.fl.points[1]=nil
 F.tick(e,f,K.rollT1Min+0.5)
 s.flReached=true; s.flReachP=(POINT/LENGTH)%1; s.flReachBrake=true
 s.flPend=true; s.flPendSpline=POINT/LENGTH; s.flPendKmh=230; s.flPendMin=220; s.flPendFree=false; s.flPendAdded=false; s.flPendOff=1
 at(e,f,2,POINT+20,220,0); at(e,f,2,POINT+21,220,0)
 assert(not s.flReached and s.flOn,'light braking: not a braking zone, still careful')
end

-- Réglage coché (mode attentif du premier tour) : inchangé, fin à la ligne, au peloton étiré ou au délai, sans ligne
-- par IA.
tests.LOCK_FIRST_LAP_CARE_UNCHANGED_2081=function()
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; f.length=LENGTH; E.changed(e)
 F.place(f,1,-3000,100); F.place(f,2,40,180); F.place(f,3,20,180); F.tick(e,f,1/60)
 assert(FirstLap.arm(e,f,e.time,'depart arrete',false) and e.fl.on and not e.fl.forced,'setting on: careful first lap, not forced')
 F.tick(e,f,K.rollT1Min+1)
 for k=1,30 do at(e,f,2,40+k,180-k*2,0.8) end
 for k=1,30 do at(e,f,2,70+k,110,0) end
 assert(e.states[2].flOn,'braking does not end the careful first lap')
 f.cars[3].pit=true; F.tick(e,f,0.1)
 assert(not e.states[3].flOn and e.fl.why.stands==1,'car 3 in the pits: careful first lap over')
 assert(count(e,'premier virage attentif fini')==0,'no per-AI line outside the forced first corner')
end

return tests
