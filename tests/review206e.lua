-- 2.0.6 u (passe 18, relecture du tour 13 (W2) et décision du pilote du 25 novembre, « le faire marcher ») : aspiration
-- relevée du lancement aussi après un tour de formation (le zigzag n'apprend plus à la carte des lignes droites que les
-- lignes droites sont des virages). Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
-- Cases de la carte connues (vues au moins K.towMapSeen fois : celles que les règles lisent) ; vues au moins une fois.
local function known(m) local n=0; for b=1,m.bins do if m.seen[b]>=K.towMapSeen then n=n+1 end end return n end
local function seen(m) local n=0; for b=1,m.bins do if m.seen[b]>0 then n=n+1 end end return n end

-- Tour de formation de l'app (réglage raceStart, comme tests/review206d.lua) : n IA sur la grille, tour à 100 km/h ;
-- rotation d'un vrai zigzag (0,4 rad/s, période 3 s) là où l'app le permet (plus de K.formWeaveStopBefore m avant la
-- ligne), jusqu'au drapeau vert (départ lancé) ou la fin du tour (départ arrêté : formation de la grille). Le banc ne
-- zigzague pas lui-même (Snapshot.bendLat sans vec3) : la rotation est donnée ici. Rend la scène, l'état du tour.
local function formation(kind,n)
 n=n or 9
 local e,f=F.scene('C',n); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.raceStart=kind; p.startRealism=false; p.firstLapCare=true; p.startDelay=2; p.startRelax=25; p.personalLineJitter=0
 f.length=5000; e.g.offsetSign=1; e.g.sideSign=1
 local function slotZ(k) return -(K.gridFirst+(k-1)*K.gridPitch) end
 for i=1,n do f.cars[i].position=i; F.place(f,i,slotZ(i),0); f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 E.changed(e); e.gridCaps=true; F.tick(e,f,1/60)
 f.started=false; F.tick(e,f,1/60)
 f.started=true; F.tick(e,f,1/60)
 local t=e.incidents
 assert(t.formation and t.formationKind==kind,'scene: formation lap of the app ('..tostring(t.formationKind)..')')
 local clock=0
 local function move(kmh,green)
  clock=clock+1/60
  for i=1,f.count do
   local a=f.cars[i]
   if not a.pit then
    a.kmh=kmh; a.speed=kmh/3.6; a.z=a.z+a.speed/60; a.spline=(a.z/f.length)%1
    if t.rollCall and i~=1 then a.x=i%2==1 and 0.1 or 5.5 end
    local w=not green and i~=1 and ((-a.spline)%1)*f.length>K.formWeaveStopBefore
    a.yawRate=w and 0.4*math.sin(2*math.pi*clock/3+i) or 0
   end
  end
 end
 return e,f,t,move
end
local function rolling(ahead)
 local e,f,t,move=formation('rolling')
 local called,green=false,false
 for _=1,60*460 do
  move(100,false)
  F.tick(e,f,1/60)
  called=called or t.rollCall
  if called and not t.neutral then green=true; break end
 end
 assert(green and e.launchAt==e.time,'scene: green flag given by the app')
 local atGreen=known(e.aero) -- image du vert comprise (une mesure par IA, déjà hors du tour de formation)
 local kmh=100; local lead=f.cars[2]
 for _=1,60*8 do
  kmh=math.min(250,kmh+8*3.6/60); move(kmh,true)
  for i=2,f.count do e.states[i].nextPerception=0 end
  if ahead then e.fl.count=1; e.fl.points[1]=((lead.z+ahead)/f.length)%1 else e.fl.count=0 end
  F.tick(e,f,1/60)
 end
 return e.stats.towBoost or 0,e.stats.towLaunch or 0,atGreen,seen(e.aero),e
end

-- LOCK (relecture du tour 13, W2 ; décision du pilote du 25 novembre) : départ lancé après le tour de formation de l'app,
-- zigzag sur le tour : la carte des lignes droites n'apprend rien pendant ce tour (avant : tout le tour appris en virage
-- hors des 800 derniers mètres, aucun coup de pouce au lancement) ; au drapeau vert elle est vide, le point de freinage
-- connu loin devant décide : aspiration relevée au lancement ; aucun point connu : rien ; la carte s'apprend de nouveau
-- dès le vert. Départ arrêté après un tour de formation : carte vide à la fin du tour (formation de la grille).
tests.LOCK_START_TOW_WEAVE_206=function()
 local boost,launch,atGreen,after,e=rolling(900)
 assert(atGreen==0,'formation lap with the weave: nothing learnt by the map of straights ('..atGreen..' bins known at the green)')
 assert(e.towFresh==true,'empty map at the green: launch fallback on the braking point')
 assert(boost>1 and math.abs(launch-boost)<1e-6,'rolling start after a weaving formation lap, braking point 900 m ahead: boost at the launch ('..string.format('%.2f / %.2f',boost,launch)..' s)')
 assert(after>0,'the map learns again from the green ('..after..' bins seen)')
 boost=rolling(nil); assert(boost==0,'rolling start, no braking point known: no boost ('..boost..')')
 -- Départ arrêté avec tour de formation : même tour (même zigzag), jusqu'à la formation de la grille.
 local e2,f2,t2,move=formation('formation')
 local ended=false
 for _=1,60*460 do
  move(100,false); F.tick(e2,f2,1/60)
  if not t2.formation then ended=true; break end
 end
 assert(ended,'scene: end of the formation lap (grid formation)')
 assert(known(e2.aero)==0,'standing start after a formation lap: nothing learnt on that lap ('..known(e2.aero)..' bins known)')
end
return tests
