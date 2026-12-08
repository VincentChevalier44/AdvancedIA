-- 2.0.6 (passe 28, course du pilote du 29 novembre, décision du pilote du 29 novembre) : le frein léger d'une IA libre
-- au lancement d'un départ arrêté (0,3 vers 80 km/h 3 s après le feu vert, 80 -> 67 km/h puis réaccélération) ne pose
-- plus le premier freinage du peloton du départ (src/director.lua) : les voitures derrière gardent leur lancement libre
-- (aspiration relevée, aucune anticipation) jusqu'au vrai premier freinage. Chargé par tests/extended.lua. Noms
-- LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local FirstLap=require('src/firstlap')
local K=C.K
local tests={}
tests.K_206M=function()
 assert(K.startPackReal==true,'pass 28 switch')
 assert(FirstLap.realBrake(80,55) and not FirstLap.realBrake(80,67) and not FirstLap.realBrake(200,173),'one shared definition of a real braking (pass 27)')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local LINE='depart: freinage leger de Driver_2 a '

-- ---------------------------------------------------------------------------------------------------------------
-- Scène : circuit de 5000 m, départ arrêté (feu vert d'AC), préréglage Course, premier tour attentif en service, attente
-- 2 s (phase de départ de 12 s), carte des lignes droites apprise (600 m de ligne droite devant partout). Voiture 2 seule
-- devant (libre), voiture 3 derrière dans la même file, joueur 2500 m devant (jamais à portée). Vitesses et pédale de la
-- voiture 2 écrites image par image (l'IA d'AC), la voiture 3 ne freine jamais elle-même :
--  1. lancement jusqu'à 80 km/h (3 s), la voiture 3 à 1,5 s derrière (33 m) ;
--  2. light : frein 0,3, 80 -> 67 km/h, relâché ; puis 120 km/h, frein 0,3, 120 -> 105 km/h, relâché (own3 : la voiture 3
--     freine aussi elle-même pendant le premier frein léger : sa propre prudence de départ) ;
--  3. les deux à 250 km/h, la voiture 3 se rapproche à 12 m (dans l'aspiration), 1,5 s de ligne droite ;
--  4. 280 km/h, vrai premier freinage : 280 -> 90 km/h (frein 0,8), relâché.
-- notStanding : lancement déclaré non arrêté juste après le feu vert (départ lancé, tour de formation) : règle d'avant.
-- trace : une ligne par image (premier freinage du peloton, lancement et prudence de la voiture 3, aspiration).
local function scene(light,notStanding,own3)
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.firstLapCare=true; p.startDelay=2; p.startRelax=25; p.startLaneHold=false; p.personalLineJitter=0
 E.changed(e); E.configure(e); e.g.offsetSign=-1
 f.length=5000; f.started=false
 for i=2,3 do f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 local seed
 -- 2.0.8 (décision du pilote du 5 décembre) : le coup de pouce lit le prochain point de freinage connu, plus la carte :
 -- pendant la fenêtre de l'aspiration, un point connu 1 500 m devant (seed), les points appris rendus ensuite.
 local function fill() local m=e.aero; local r=math.floor(600*m.bins/f.length+0.5); for b=1,m.bins do m.seen[b]=K.towMapSeen; m.st[b]=1; m.run[b]=r end; m.at=e.time+K.towMapPeriod-0.1
  if seed then local fl=e.fl; fl.count=1; fl.points[1]=seed; if fl.quiet then fl.quiet[1]=false end; fl.known=nil; fl.blind=nil end end
 local z=150; local v=0; local gap=80/3.6*1.5
 local s2,s3=e.states[2],e.states[3]
 local r={e=e,f=f,trace={},s3Lost=0,markerSeen=0}
 local function place()
  F.place(f,2,z,v,0); F.place(f,3,z-gap-4.4,v,0); F.place(f,1,z+2500,v,0)
  for i=2,3 do e.states[i].nextPerception=0 end
 end
 fill(); place(); F.tick(e,f,2)
 f.started=true
 local phase=''; local b3=0
 local function frame(brake,hook)
  z=z+v/3.6/60; place(); f.cars[2].brake=brake; f.cars[3].brake=brake>0 and b3 or 0; fill()
  F.tick(e,f,1/60)
  if r.standing==nil then r.standing=e.launchStanding end
  if notStanding then e.launchStanding=false end
  r.trace[#r.trace+1]=string.format('%s %s %s %s %.9f %.9f %.9f %.9f',phase,tostring(e.startPackSpline),tostring(s3.startBraked),tostring(s3.startAhead),s3.startCare or 0,e.commands[3].caution,e.commands[3].level,e.stats.towLaunch or 0)
  if hook then hook() end
 end
 local function accel(to,rate,closeTo)
  local v0,g0=v,gap
  while v<to do v=math.min(to,v+rate/60); if closeTo then gap=g0+(closeTo-g0)*(v-v0)/(to-v0) end; frame(0,closeTo and function() if s3.startBraked or s3.startAhead then r.s3Lost=r.s3Lost+1 end; if e.startPackSpline~=nil then r.markerSeen=r.markerSeen+1 end end) end
 end
 -- Freinage (pédale enfoncée à la vitesse atteinte, puis la vitesse tombe de rate km/h par seconde) : point du peloton,
-- voiture 3 et numéro de l'image à la première image de freinage.
 local function brakeTo(to,rate,pedal)
  local o={}
  frame(pedal,function() o.frame=#r.trace; o.t=e.time-e.startedAt; o.spline=f.cars[2].spline; o.marker=e.startPackSpline; o.ahead3=s3.startAhead; o.braked3=s3.startBraked end)
  while v>to do v=math.max(to,v-rate/60); frame(pedal) end
  phase=phase..'r'; frame(0) -- frein relâché
  -- 2.0.6 (passe 29, décision du pilote du 30 novembre) : relâché compté après K.firstLapReleaseHold s
  if phase:find('light',1,true) then for _=1,math.ceil(K.firstLapReleaseHold*60) do frame(0) end end
  o.after=e.startPackSpline; o.braked2=s2.startBraked; o.after3=s3.startBraked; o.ahead3after=s3.startAhead
  return o
 end
 phase='launch'; accel(80,80/3)
 if light then
  phase='light'; b3=own3 and 0.3 or 0; r.light=brakeTo(67,20,0.3); b3=0; r.linesLight=count(e,LINE)
  phase='light2'; accel(120,60); r.light2=brakeTo(105,20,0.3); r.linesLight2=count(e,LINE)
 end
 phase='tow'; accel(250,60,12)
 local t0=e.stats.towLaunch or 0
 local fl=e.fl; local keep={count=fl.count,points={},quiet={},known=fl.known,blind=fl.blind}
 for j=1,fl.count do keep.points[j]=fl.points[j]; keep.quiet[j]=fl.quiet and fl.quiet[j] end
 seed=((z+1500)/f.length)%1
 for _=1,90 do frame(0,function() if s3.startBraked or s3.startAhead then r.s3Lost=r.s3Lost+1 end; if e.startPackSpline~=nil then r.markerSeen=r.markerSeen+1 end end) end
 r.tow=(e.stats.towLaunch or 0)-t0
 seed=nil; fl.count=keep.count; fl.known=keep.known; fl.blind=keep.blind
 for j=1,keep.count do fl.points[j]=keep.points[j]; if fl.quiet then fl.quiet[j]=keep.quiet[j] end end
 for j=keep.count+1,#fl.points do fl.points[j]=nil end
 phase='corner'; accel(280,60)
 r.corner=brakeTo(90,150,0.8)
 r.pend=e.startPackPend; r.lines=count(e,LINE)
 -- Session suivante déjà lancée (app chargée en course) : pas un départ arrêté.
 f.session=f.session+1; F.tick(e,f,1/60); r.nextSession=e.launchStanding
 return r
end
local function same(a,b) if #a~=#b then return false,'frames '..#a..' vs '..#b end; for k=1,#a do if a[k]~=b[k] then return false,'frame '..k..': '..a[k]..' | '..b[k] end end return true end
-- Grille de l'app (tests/review160e.lua) : tour de formation puis départ arrêté ou lancé.
local LENGTH=1200
local function slotZ(k) return -(K.gridFirst+(k-1)*K.gridPitch) end
local function place(i) return i==2 and 1 or i==3 and 2 or i==1 and 3 or i end
local function start(n,want)
 local e,f=F.scene('C',n); C.preset('Course','C',e.profiles.C); e.profiles.C.raceStart=want; e.profiles.C.startRealism=false; e.profiles.C.redRestart='rolling'; f.length=LENGTH
 for i=1,n do f.cars[i].position=place(i); F.place(f,i,slotZ(place(i)),0) end
 E.changed(e); e.gridCaps=true; F.tick(e,f,1/60)
 f.started=false; F.tick(e,f,1/60)
 f.started=true; F.tick(e,f,1/60)
 return e,f
end
local function roll(e,f,seconds,cond)
 for i=1,f.count do local a=f.cars[i]; if not a.pit and not a.frozen then a.kmh=a.own or 100; a.speed=a.kmh/3.6 end end
 for _=1,math.floor(seconds*60) do
  if cond() then return true end
  for i=1,f.count do local a=f.cars[i]; if not a.frozen and not a.pit then a.z=a.z+a.speed/60; a.spline=(a.z/f.length)%1 end end
  F.tick(e,f,1/60)
 end
 return cond()
end

tests.LOCK_START_PACK_NO_LIGHT_BRAKE_206=function()
 local r=scene(true); local e=r.e
 -- Frein léger : premier freinage du peloton posé au début du freinage comme avant, la voiture 3 (1,5 s derrière) y
 -- prend l'anticipation ; frein relâché à 67 km/h : retiré, la voiture 3 reprend son lancement, la 2 garde sa prudence.
 assert(r.light.marker==r.light.spline and r.light.ahead3==true and r.light.braked3==true,'light brake: pack point set at the onset as before, follower anticipating ('..tostring(r.light.marker)..' '..tostring(r.light.spline)..' '..tostring(r.light.ahead3)..' '..tostring(r.light.braked3)..')')
 assert(r.light.after==nil,'light brake 80 -> 67 km/h, released: no pack first braking left')
 assert(r.light.after3==false and r.light.ahead3after==false,'follower 1.5 s behind: launch given back at the release')
 assert(r.light.braked2==true,'the light braker keeps its own start caution (as before)')
 assert(r.linesLight==1 and count(e,' m (80 -> 67 km/h, frein relache) : pas le premier freinage du peloton, 1 IA derriere gardent leur lancement')==1,'one INFO line')
 -- Second frein léger du lancement (120 -> 105 km/h) : retiré aussi, voiture 3 rendue, sans seconde ligne.
 assert(r.light2.marker==r.light2.spline and r.light2.braked3==true and r.light2.after==nil and r.light2.after3==false and r.linesLight2==1,'second light brake: pack point removed again, follower given back, no second line')
 -- Jusqu'au vrai premier freinage : aucun point du peloton, la voiture 3 garde son lancement libre et l'aspiration
 -- relevée du lancement (avant : lancement perdu, aucune aspiration au premier tour attentif).
 assert(r.markerSeen==0,'no pack first braking afterwards ('..r.markerSeen..' frames)')
 assert(r.s3Lost==0,'follower keeps launchFree up to the real first braking ('..r.s3Lost..' frames lost)')
 assert(r.tow>1.2,'follower in the tow at 12 m, 250 km/h: launch tow boost ('..string.format('%.2f',r.tow)..' s of 1.5)')
 -- Vrai premier freinage 280 -> 90 km/h : point du peloton à la première image du freinage, au début du freinage,
 -- gardé ; la voiture 3 l'anticipe et ne revient pas au lancement ; aucune seconde ligne.
 assert(r.corner.t<12,'scene: inside the start window ('..string.format('%.1f',r.corner.t)..' s)')
 assert(r.corner.marker==r.corner.spline and r.corner.ahead3==true and r.corner.braked3==true,'real first braking: pack point at its onset from the first braking frame, follower anticipating')
 assert(r.corner.after==r.corner.spline and r.pend==false and r.corner.after3==true,'real braking: pack point kept after the release, follower launch over')
 assert(r.lines==1,'no line for a real braking')
 -- La voiture 3 freine aussi elle-même pendant le frein léger : elle garde sa propre prudence de départ, la ligne n'en
 -- compte aucune.
 local o3=scene(true,false,true)
 assert(o3.light.after==nil and o3.light.after3==true and count(o3.e,' m (80 -> 67 km/h, frein relache) : pas le premier freinage du peloton, 0 IA derriere gardent leur lancement')==1,'follower braking itself: its own caution kept, 0 given back')
 -- Témoin : départ sans frein léger, règle en service et règle coupée (= règle d'avant) : mêmes images une à une (point
 -- du peloton, lancement, anticipation et commandes de la voiture 3, aspiration du lancement).
 local was=K.startPackReal
 local on=scene(false)
 K.startPackReal=false
 local ok,off=pcall(scene,false)
 local ok2,offLight=pcall(scene,true)
 K.startPackReal=was; assert(ok,off); assert(ok2,offLight)
 local eq,why=same(on.trace,off.trace)
 assert(eq,'real first braking: same pack point, same time, same follower anticipation as before ('..tostring(why)..')')
 assert(on.corner.marker==on.corner.spline and on.corner.frame==off.corner.frame and on.tow>1.2,'witness: pack point at the onset, same frame')
 assert(count(on.e,LINE)==0,'witness: no line')
 -- Interrupteur coupé : la règle d'avant (point du frein léger gardé, voiture 3 hors lancement, pas d'aspiration).
 assert(offLight.light.after==offLight.light.spline and offLight.s3Lost>0 and offLight.tow==0 and count(offLight.e,LINE)==0,'switch off: light brake kept as the pack point as before')
 -- Lancement non arrêté (départ lancé, tour de formation) : règle d'avant.
 local ns=scene(true,true)
 assert(ns.light.after==ns.light.spline and ns.light.after3==true and ns.s3Lost>0 and count(ns.e,LINE)==0,'not a standing launch: light brake kept as the pack point as before')
 -- Moteur : départ lancé de l'app, pas un départ arrêté ; tour de formation : pas un départ arrêté avant l'extinction des
 -- feux, puis départ arrêté.
 assert(r.standing==true and r.nextSession==false,'AC green: standing launch; next session already started: not standing')
 do
  local g,h=start(4,'rolling'); local t=g.incidents
  assert(roll(g,h,60,function() return t.rollCall end) and roll(g,h,30,function() return not t.neutral end) and g.launchAt==g.time,'rolling start: green')
  assert(g.launchStanding==false,'rolling start: not a standing launch')
 end
 do
  local g,h=start(4,'formation'); local t=g.incidents
  assert(g.launchStanding==false,'formation lap: not a standing launch')
  assert(roll(g,h,60,function() return t.standing=='grid' end),'grid called')
  for i=1,4 do F.place(h,i,slotZ(place(i)),0) end
  for _=1,1200 do if t.standing=='go' then break end; F.tick(g,h,1/60) end
  assert(t.standing=='go' and g.launchAt~=nil and g.launchStanding==true,'lights out after the formation lap: standing launch')
 end
end
return tests
