-- 2.0.8-test2h14 (course du pilote du 7 décembre à Monza, test2h13, journal et replay AC_071226-113545 ; décisions du
-- pilote du 7 décembre par questionnaire) : IA intactes arrêtées hors piste qui ne repartaient pas, défense au freinage
-- seulement vraiment côte à côte, aspiration de l'app doublée et gardée au déboîtement. Chargé par tests/extended.lua.
-- Noms LOCK_*_208 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local I=require('src/incidents')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
tests.K_208G=function()
 assert(K.rejoinNearOffStill==true and K.rejoinDismissed==true,'rejoin rules on')
 assert(K.duelDefBehind==3 and K.towPushAccel==0.7 and K.towPushHold==3,'owner decisions of 7 Dec')
end

-- LOCK (Monza, 415-442 s : Chvála arrêtée à 959 m, 16,4 m de la trajectoire, Prokop arrêtée à 956 m, 9,8 m, jamais en
-- incident ; aucun « redemarrage demande », Chvála dépannée à 30 s, Prokop renvoyée aux stands par AC) : une voiture
-- arrêtée hors piste toute proche n'est pas du trafic ; témoins : la même voiture arrêtée en piste (file sous double
-- jaune, LOCK_REJOIN_NEAR_QUEUE_202) ou qui roule hors piste retient toujours ; réglage coupé : comme avant.
tests.LOCK_REJOIN_PAIR_OFFTRACK_208=function()
 local L=5757
 local function frame(d,kmh,off)
  local a={valid=true,splineValid=true,spline=959/L,kmh=0,pit=false,offtrack=true}
  local b={valid=true,splineValid=true,spline=(959-d)/L,kmh=kmh,pit=false,offtrack=off}
  return {length=L,count=2,cars={a,b}}
 end
 local p={rejoinGap=120}
 local t={cars={{incident=true},{incident=false}}}
 for _,wide in ipairs({false,true}) do
  assert(not I.trafficTest(frame(3,0,true),1,p,wide,t),'car stopped off track 3 m behind: not traffic')
  assert(not I.trafficTest(frame(-3,0,true),1,p,wide,t),'car stopped off track 3 m ahead: not traffic')
  assert(I.trafficTest(frame(3,0,false),1,p,wide,t),'witness: car stopped on track 3 m behind still holds')
  assert(I.trafficTest(frame(3,20,true),1,p,wide,t),'witness: car moving off track 3 m behind still holds')
 end
 K.rejoinNearOffStill=false
 local held=I.trafficTest(frame(3,0,true),1,p,false,t)
 K.rejoinNearOffStill=true
 assert(held,'rule off: as before')
end

-- Scène : course, IA 3 intacte arrêtée hors piste à 959 m, 16,4 m de la trajectoire (comme Chvála) ; busy s : une voiture
-- lancée (IA 2, 200 km/h) arrive sans cesse 60 m derrière (le peloton passe), puis plus personne. Rend le moteur, la
-- voiture de l'incident, et une fonction qui avance de n secondes (la voiture ne bouge jamais).
local function parkedScene(busy)
 local e,f=F.scene('C',3)
 local car=F.place(f,3,959,0,16.4); car.offtrack=true; car.wheelsOut=4; car.splineLat=16.4
 local c=e.incidents.cars[3]
 local t0=e.time
 local function run(seconds)
  for _=1,math.floor(seconds*60+0.5) do
   if e.time-t0<busy then F.place(f,2,959-60,200) else F.place(f,2,-4000,120) end
   F.place(f,1,-3000,100)
   car.kmh=0; car.speed=0
   F.tick(e,f,1/60)
  end
 end
 return e,c,run,car
end
-- LOCK (Monza : « incident ecarte: arretee hors piste, loin de la trajectoire depuis 15 s » à 428,7 s, puis « IA immobile
-- depannee a son stand (bloquee, immobile depuis 30 s) » à 442,4 s, sans aucun essai ; décision du pilote du 7 décembre,
-- « Elle essaie toujours de repartir ») : peloton qui passe pendant 17 s, incident écarté à K.offClearTime s (zone jaune
-- fermée, inchangé) ; piste libre : redémarrage demandé aussitôt, K.rejoinTries essais ; en essai (c.rejoining), le
-- dépannage attend ; elle ne bouge jamais : verdict « ne repart pas », puis dépannage. Réglage coupé : comme avant
-- (aucun essai après l'incident écarté).
tests.LOCK_REJOIN_AFTER_DISMISS_208=function()
 local e,c,run,car=parkedScene(17)
 run(16.5)
 assert(count(e,'incident ecarte: arretee hors piste, loin de la trajectoire')==1 and c.dismissed and c.parked==true,'dismissed after '..K.offClearTime..' s (unchanged)')
 assert(count(e,'redemarrage demande')==0,'field passing: no restart asked yet')
 run(1.5)
 assert(count(e,'IA accidentee: redemarrage demande (essai 1), Driver_3')==1,'track clear: restart asked at once ('..count(e,'redemarrage demande')..')')
 assert(c.rejoining==true,'trying: the tow waits (rejoining)')
 run(K.rejoinGap*(K.rejoinTries-1)+1)
 assert(count(e,'redemarrage demande')==K.rejoinTries and c.rejoining==true,K.rejoinTries..' tries ('..count(e,'redemarrage demande')..')')
 assert(count(e,'ne repart pas')==0,'no verdict before the last wait')
 run(K.rejoinGap+K.rejoinLastWait+1)
 assert(count(e,'IA accidentee ne peut plus rouler: ne repart pas apres '..K.rejoinTries..' essai(s), Driver_3')==1 and c.rejoining==false,'never moved: verdict, tow no longer held')
 assert(count(e,'redemarrage demande')==K.rejoinTries,'no more tries after the verdict')
 -- 2.0.8 (série du 8 décembre) : verdict gardé quand la voiture écartée cesse un instant de pouvoir être relancée (ici
 -- reprise par AC pendant une image) : aucun nouvel essai ensuite.
 assert(car.control~=false,'scene: car under the app control')
 car.control=false; run(0.1); car.control=true; run(K.rejoinGap+2)
 assert(c.cannot and count(e,'redemarrage demande')==K.rejoinTries,'verdict kept across a frame without control: no new try ('..count(e,'redemarrage demande')..')')
 -- Réglage coupé : comme avant.
 K.rejoinDismissed=false
 local ok,err=pcall(function()
  local e2,c2,run2=parkedScene(17)
  run2(30)
  assert(c2.dismissed and count(e2,'redemarrage demande')==0 and c2.rejoining==false,'rule off: no try after the dismissal')
 end)
 K.rejoinDismissed=true; assert(ok,err)
end

return tests
