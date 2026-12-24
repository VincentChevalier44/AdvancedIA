-- 2.0.6 (passe 27, course du pilote du 29 novembre, décision du pilote du 29 novembre) : plus de point de freinage du
-- premier tour attentif appris sur un frein léger au lancement d'un départ arrêté (une IA libre freine à 0,3 vers
-- 80 km/h 3 s après le feu vert, perd 13 km/h et réaccélère : point fantôme en pleine ligne droite, la suite libre en
-- ligne droite fermée avant lui à chaque tour). Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
-- 2.0.6 (passe 32, décision du pilote du 30 novembre : premier tour attentif coupé par défaut) : scènes réglées par le
-- préréglage Course : premier tour attentif coché exprès (firstLapCare=true), comme avec l'ancien défaut ; assertions
-- inchangées.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local FirstLap=require('src/firstlap')
local K=C.K
local tests={}
tests.K_206L=function()
 assert(K.firstLapLaunchReal==true and K.firstLapRealDrop==25 and K.firstLapRealPct==0.15,'pass 27 constants')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local LINE='premier tour: freinage leger au lancement ignore, Driver_2'

-- ---------------------------------------------------------------------------------------------------------------
-- Scène : circuit de 5000 m, départ arrêté, premier tour attentif en service. Voiture 2 seule devant (libre), voiture 3
-- 40 m derrière dans la même file (le peloton n'est pas étiré : le mode dure), joueur 2500 m devant à la même allure
-- (jamais à portée). Vitesses et pédale de frein de la voiture 2 écrites image par image (l'IA d'AC) :
--  1. lancement jusqu'à 80 km/h (3 s), frein 0,3, 80 -> 67 km/h, relâché ; 200 km/h, frein 0,3, 200 -> 173 km/h
--     (27 km/h, moins de 15 %), relâché ;
--  2. 280 km/h, freinage d'un vrai virage à 1500 m : 280 -> 90 km/h (frein 0,8) ;
--  3. 260 km/h, chicane rapide à 3000 m : 260 -> 200 km/h (frein 0,6) ;
--  4. 270 km/h, frein léger à 4000 m après le lancement : 270 -> 262 km/h (frein 0,3) : appris comme avant ;
--  5. voiture 3 laissée 1250 m derrière : mode fini (peloton étiré, puis rendu) ; au tour 2, voiture 3 à 12 m derrière
--     la 2, 2 m de côté, 250 km/h toutes deux, sans rapprochement, sur la ligne droite avant l'endroit du frein léger
--     du lancement : prudence la plus haute de la voiture 3 (en fois la base).
local function scene()
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true
 local p=e.profiles.C; p.firstLapCare=true; p.startLaneHold=false; p.personalLineJitter=0
 E.changed(e); E.configure(e); e.g.offsetSign=-1
 f.length=5000; f.started=false
 for i=2,3 do f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 local z=150; local v=0; local gap3=40; local lat3=0
 local r={e=e,f=f}
 local function place()
  F.place(f,2,z,v,0)
  if gap3 then F.place(f,3,z-gap3-4.4,v,lat3) end
  F.place(f,1,z+2500,v,0)
  for i=2,3 do e.states[i].nextPerception=0 end
 end
 place(); F.tick(e,f,2)
 f.started=true
 local function frame(brake,hook)
  z=z+v/3.6/60; place(); f.cars[2].brake=brake; f.cars[3].brake=0
  F.tick(e,f,1/60)
  if hook then hook() end
 end
 local function accel(to,rate) while v<to do v=math.min(to,v+rate/60); frame(0) end end
 local function cruiseTo(zz,hook) while z<zz do frame(0,hook) end end
 -- Freinage : rend le point du début du freinage (fraction de tour vue par le moteur à cette image) et le nombre de
 -- points juste après cette première image de freinage.
 local function brakeTo(to,rate,pedal)
  local onset,atOnset=nil,nil
  while v>to do
   v=math.max(to,v-rate/60)
   frame(pedal,function() if not onset then onset=f.cars[2].spline; atOnset=e.fl.count end end)
  end
  frame(0) -- frein relâché
  return onset,atOnset
 end
 -- 1. Lancement.
 accel(80,80/3)
 r.launchZ=z; r.launchSpline,r.lightAtOnset0=brakeTo(67,20,0.3)
 -- 2.0.6 (passe 29, décision du pilote du 30 novembre) : relâché compté après K.firstLapReleaseHold s
 for _=1,math.ceil(K.firstLapReleaseHold*60) do frame(0) end
 r.afterLight=e.fl.count; r.linesLight=count(e,LINE)
 accel(200,30); r.light2Spline=brakeTo(173,20,0.3)
 for _=1,math.ceil(K.firstLapReleaseHold*60) do frame(0) end
 r.afterLight2=e.fl.count; r.linesLight2=count(e,LINE)
 -- 2. Vrai virage depuis 280 km/h.
 accel(280,30); cruiseTo(1500)
 r.cornerSpline,r.cornerAtOnset=brakeTo(90,150,0.8)
 r.afterCorner=e.fl.count; r.points={}; for k=1,e.fl.count do r.points[k]=e.fl.points[k] end
 r.launchAfter=e.states[2].flLaunch
 -- 3. Chicane rapide.
 accel(260,30); cruiseTo(3000)
 r.chicaneSpline,r.chicaneAtOnset=brakeTo(200,100,0.6)
 r.afterChicane=e.fl.count; r.points2={}; for k=1,e.fl.count do r.points2[k]=e.fl.points[k] end
 -- 4. Frein léger après le premier vrai freinage : comme avant (appris au début du freinage, gardé).
 accel(270,30); cruiseTo(4000)
 local n0=e.fl.count
 r.lateSpline0,r.lateAtOnset=brakeTo(262,25,0.3)
 r.lateAtOnset=r.lateAtOnset-n0; r.afterLate=e.fl.count; r.lateSpline=e.fl.points[e.fl.count]
 -- 5. Fin du mode, puis la ligne droite du tour 2 derrière une voiture qui ne se rapproche pas.
 v=250; gap3=1250
 cruiseTo(4900)
 r.flOn=e.fl.on; r.flW3=e.states[3].flW; r.flW2=e.states[2].flW
 gap3=12; lat3=2
 local zPh=f.length+r.launchZ
 local s=e.states[3]; local c=e.commands[3]; local cau=0; local np=math.huge
 cruiseTo(zPh-130)
 cruiseTo(zPh-10,function()
  cau=math.max(cau,c.caution/(s.baseCaution>0 and s.baseCaution or 1))
  np=math.min(np,FirstLap.nextPoint(e.fl,f.cars[3],f.length))
 end)
 r.c2cau=cau; r.c2np=np
 return r
end
local function near(x,y) return math.abs(((x-y+0.5)%1)-0.5)<1e-12 end
local function has(list,x) for k=1,#list do if near(list[k],x) then return true end end return false end
tests.LOCK_FIRSTLAP_NO_LAUNCH_POINT_206=function()
 local r=scene(); local e=r.e
 -- Frein léger au lancement, relâché après 13 km/h perdus : point posé au début du freinage comme avant, retiré au
 -- relâché ; une ligne. Le second frein léger du lancement (200 -> 173 km/h : 27 km/h, moins de 15 %) non plus, sans
 -- seconde ligne.
 assert(r.lightAtOnset0==1,'launch: point placed at the onset as before ('..tostring(r.lightAtOnset0)..')')
 assert(r.afterLight==0,'launch: light brake 80 -> 67 km/h, released: no braking point left ('..r.afterLight..')')
 assert(r.linesLight==1,'one INFO line for the refused onset ('..r.linesLight..')')
 assert(r.afterLight2==0 and r.linesLight2==1,'second light brake in the launch (200 -> 173 km/h): no point, no second line ('..r.afterLight2..', '..r.linesLight2..')')
 -- Vrai virage 280 -> 90 km/h : point au début du freinage, dès la première image de freinage (comme avant), gardé ;
 -- le lancement est fini.
 assert(r.cornerAtOnset==1 and r.afterCorner==1 and near(r.points[1],r.cornerSpline),'280 -> 90 km/h: one point at the onset spline, from the first braking frame')
 assert(r.launchAfter==false,'first real braking: launch over')
 -- Chicane rapide 260 -> 200 km/h : apprise au début du freinage.
 assert(r.chicaneAtOnset==2 and r.afterChicane==2 and near(r.points2[2],r.chicaneSpline),'260 -> 200 km/h fast chicane: learnt at the onset spline')
 -- Après le premier vrai freinage, un frein léger est appris et gardé comme avant.
 assert(r.lateAtOnset==1 and r.afterLate==3 and near(r.lateSpline,r.lateSpline0),'after the launch: light brake learnt as before')
 -- Mode fini, ligne droite du tour 2 avant l'endroit du frein léger : prochain point = le virage (plus de 2 s), la suite
 -- libre en ligne droite (C2) n'est pas fermée : prudence au plus base x 0,9.
 assert(not r.flOn and r.flW3==0 and r.flW2==0,'careful lap over before the lap-2 straight')
 assert(r.c2np>=250/3.6*K.overlapYieldBrakeLead,'lap 2: next braking point beyond 2 s on the stretch ('..string.format('%.0f',r.c2np)..' m)')
 assert(r.c2cau<=0.9,'lap 2: no C2 closure on the stretch before the launch spot ('..string.format('%.2f',r.c2cau)..')')
 -- Interrupteur coupé : la règle d'avant (points fantômes appris, C2 fermée), et les vrais freinages aux mêmes endroits.
 -- 2.2.0 : témoin joué sans la règle « à fond jusqu'au freinage » (K.flatLate, demande du pilote du 23 décembre 2026), qui a ses propres verrous.
 local was,late=K.firstLapLaunchReal,K.flatLate
 K.firstLapLaunchReal=false; K.flatLate=false
 local ok,o=pcall(scene)
 K.firstLapLaunchReal=was; K.flatLate=late; assert(ok,o)
 assert(o.afterLight==1 and near(o.points[1],o.launchSpline) and has(o.points,o.light2Spline) and count(o.e,LINE)==0,'switch off: phantoms learnt as before, no line')
 assert(has(o.points,r.cornerSpline) and has(o.points2,r.chicaneSpline) and near(o.cornerSpline,r.cornerSpline),'same corner and chicane splines as the rule before')
 assert(o.c2cau>1.0,'switch off: C2 closed before the phantom as before ('..string.format('%.2f',o.c2cau)..')')
 -- Deux IA au lancement : la 3 (2 m de côté, 20 m devant : la 2 reste libre devant) freine légèrement, point posé ; la 2
 -- freine vraiment 20 m derrière pendant ce temps (fusionné) ; la 3 relâche : point retiré ; la vitesse de la 2 tombe
 -- de 30 % : son point est reposé au début de son freinage.
 do
  local g,h=F.scene('C',3); C.preset('Course','C',g.profiles.C); g.profiles.C.firstLapCare=true; E.changed(g); F.tick(g,h,1/60)
  assert(FirstLap.arm(g,h,g.time,'depart'),'standing start: armed')
  F.place(h,1,-3000,100); F.place(h,2,500,150); F.place(h,3,520,150,5); for i=2,3 do g.states[i].nextPerception=0 end
  F.tick(g,h,0.2)
  h.cars[3].brake=0.4; F.tick(g,h,0.2)
  local s3=h.cars[3].spline; local one=g.fl.count==1 and near(g.fl.points[1],s3)
  h.cars[2].brake=0.7; F.tick(g,h,0.2)
  local s2=h.cars[2].spline; local merged=g.fl.count
  h.cars[3].brake=0; F.tick(g,h,0.2+K.firstLapReleaseHold) -- 2.0.6 (passe 29) : relâché compté après l'attente
  local removed=g.fl.count
  F.place(h,2,500,100); F.tick(g,h,0.2)
  assert(one and merged==1 and removed==0 and g.fl.count==1 and near(g.fl.points[1],s2),'real braking merged into a removed light-brake point: placed again at its onset ('..merged..', '..removed..', '..g.fl.count..')')
  assert(count(g,'premier tour: freinage leger au lancement ignore, Driver_3 a ')==1 and count(g,'Driver_2 a ')==0,'one line, for the light brake only')
 end
 -- Autres armements : départ arrêté d'une relance au drapeau rouge (extinction des feux) : la règle s'applique ; relance
 -- et départ lancé (réglage en service ou imposé) : comme avant (point au début du freinage gardé, même à vitesse tenue).
 for _,kind in ipairs({{'depart arrete',false,false},{'relance',false,true},{'depart lance',false,true},{'depart lance',true,true}}) do
  local g,h=F.scene('C',3); C.preset('Course','C',g.profiles.C); g.profiles.C.firstLapCare=true; g.profiles.C.firstLapCare=not kind[2]; E.changed(g); F.tick(g,h,1/60)
  assert(FirstLap.arm(g,h,g.time,kind[1],kind[2]),kind[1]..': armed')
  F.place(h,1,-3000,100); F.place(h,2,500,150); F.place(h,3,480,150); for i=2,3 do g.states[i].nextPerception=0 end
  F.tick(g,h,0.2)
  h.cars[2].brake=0.7; F.tick(g,h,0.2)
  local learnt=g.fl.count
  h.cars[2].brake=0; F.tick(g,h,0.2+K.firstLapReleaseHold) -- 2.0.6 (passe 29) : relâché compté après l'attente
  if kind[3] then assert(learnt==1 and g.fl.count==1 and count(g,'freinage leger au lancement')==0,kind[1]..(kind[2] and ' (forced)' or '')..': learnt as before')
  else assert(learnt==1 and g.fl.count==0 and count(g,'premier tour: freinage leger au lancement ignore, Driver_2 a ')==1,kind[1]..': standing launch, braking at a held speed: point removed at the release, one line') end
 end
end
-- Accord du pilote du 24 décembre 2026 (questionnaire) : la même décision du 29 novembre, vérifiée avec la règle « à fond jusqu'au point de freinage »
-- (K.flatLate) en service : aucun point laissé par un frein léger du lancement, vrais virages appris ; règle du lancement coupée : le point fantôme revient.
tests.LOCK_NO_LAUNCH_POINT_WHILE_FLAT_OUT_220W=function()
 assert(K.flatLate==true,'flat-out rule on by default')
 local r=scene()
 assert(K.flatLate==true and r.afterLight==0 and r.linesLight==1 and r.afterLight2==0,'flat-out rule on: a light brake of the launch leaves no braking point ('..r.afterLight..', '..r.afterLight2..')')
 assert(r.cornerAtOnset==1 and near(r.points[1],r.cornerSpline) and near(r.points2[2],r.chicaneSpline),'flat-out rule on: real corners learnt at their onset')
 local was=K.firstLapLaunchReal; K.firstLapLaunchReal=false; local ok,o=pcall(scene); K.firstLapLaunchReal=was; assert(ok,o)
 assert(o.afterLight==1 and near(o.points[1],o.launchSpline),'launch rule off: the phantom point is back, so this check really sees it')
end
return tests
