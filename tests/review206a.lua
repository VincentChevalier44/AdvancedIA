-- 2.0.6 q (étude 14 du 25 novembre, décisions du pilote du 25 novembre : « seulement de vraies améliorations, plus
-- humain, rien de cassé ») : premier tour attentif (évitement d'une voiture en incident, attaque restée à moitié de son
-- décalage avant un freinage), niveau relevé de 2 %. Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
-- 2.0.6 (passe 32, décision du pilote du 30 novembre : premier tour attentif coupé par défaut) : scènes réglées par le
-- préréglage Course : premier tour attentif coché exprès (firstLapCare=true), comme avec l'ancien défaut ; assertions
-- inchangées.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local FirstLap=require('src/firstlap')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Mode attentif armé en pleine course (comme une relance), hors fenêtre de départ (comme tests/firstlap147.lua).
local function careful(n)
 local e,f=F.scene('C',n); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; E.changed(e); F.tick(e,f,1/60)
 assert(FirstLap.arm(e,f,e.time,'relance'))
 return e,f
end

-- ---------------------------------------------------------------------------------------------------------------
-- Course du pilote du 25 novembre (contact à 85,5 s) : au premier tour, une voiture partie en tête-à-queue (perte de
-- 60 km/h) encore à 40 km/h dans la voie d'une voiture à 90 km/h n'était pas évitée (« pas assez lente » : plus de 0,3
-- fois la vitesse du suiveur) ; elle l'est maintenant, comme dans les autres tours : pendant sa glissade, et ensuite
-- tant qu'elle reste en incident sous la vitesse où elle compte comme repartie (vitesse d'obstacle + K.avoidClearMargin,
-- LOCK_REJOIN_NO_AVOID_202). Une glissade à l'allure du peloton, sans incident, reste refusée (1.47), et le refus est
-- dit une fois au journal, voiture nommée.
-- spinGap : écart (m) au moment du tête-à-queue ; from / to : vitesses (km/h) avant et après la glissade de 0,8 s.
local function spun(spinGap,from,to)
 local e,f=careful(3)
 local s=e.states[2]
 local z2,z3=0,spinGap
 local seenAvoid,inc=false,false
 for k=1,60*3 do
  local t=k/60
  local v3=t<0.8 and from+(to-from)*t/0.8 or to
  z2=z2+90/3.6/60; z3=z3+v3/3.6/60
  F.place(f,1,-3000,90); F.place(f,2,z2,90); F.place(f,3,z3,v3)
  f.cars[3].slip=t<0.8 and 60 or 0
  s.nextPerception=0; F.tick(e,f,1/60)
  inc=inc or e.incidents.cars[3].incident==true
  if s.state=='AVOID' and s.target==3 then seenAvoid=true end
 end
 return seenAvoid,inc,e
end
tests.LOCK_FL_AVOID_SPUN_206=function()
 -- Tête-à-queue de 100 à 40 km/h à 50 m, devant le suiveur : évitée pendant la glissade.
 local avoid,inc=spun(50,100,40); assert(inc,'scene: the spun car is in incident'); assert(avoid,'lap 1: spun car 50 m ahead avoided')
 -- Tête-à-queue de 90 à 30 km/h au-delà de la détection (175 m) : elle roule à 30 km/h sans glisser, encore en
 -- incident, quand le suiveur arrive.
 avoid,inc=spun(175,90,30); assert(inc,'scene: the spun car is in incident'); assert(avoid,'lap 1: spun car rolling at 30 km/h avoided')
 -- Glissade à l'allure du peloton (110 km/h, sans perte de vitesse) : toujours refusée, dite une fois au journal.
 local e,f=careful(3)
 F.place(f,1,-3000,150); F.place(f,2,0,150); F.place(f,3,60,110); f.cars[3].slip=60; e.states[2].nextPerception=0
 F.tick(e,f,0.7)
 assert(not e.incidents.cars[3].incident,'scene: a slide at pack speed is no incident')
 assert(e.states[2].state~='AVOID' and (e.stats.flAvoid or 0)==1,'lap 1: slide at pack speed not avoided, refusal counted')
 -- Même voiture refusée, vitesse un peu différente (texte différent : le journal ne le fusionnerait pas) : pas de
 -- nouvelle ligne.
 f.cars[3].kmh=112; f.cars[3].speed=112/3.6; F.tick(e,f,0.5)
 assert(count(e,'premier tour: evitement refuse, Driver_3 (110 km/h) devant Driver_2')==1,'refusal logged once, cars named')
 assert(count(e,'premier tour: evitement refuse, Driver_3')==1,'refusal logged once per refused car')
end

-- ---------------------------------------------------------------------------------------------------------------
-- Course du pilote du 25 novembre (contact à 80,2 s) : au premier tour, une attaque tenue à 0,23 de 0,57 (borne la plus
-- basse 0,00) jusque dans le freinage d'un virage lent restait à cheval sur la voie de la voiture de derrière. Attaque
-- restée sous 60 % de son décalage voulu, côté visé fermé par la largeur (borne sous le décalage atteint), cible encore
-- devant, point de freinage à moins de 2 s : abandon (« fl_half ») avant le freinage, décalage rendu. Course, ligne
-- droite : attaquant (voiture 2, 262 km/h) dans le sillage de sa cible (voiture 3, 250 km/h) ; quand son déboîtement
-- atteint 0,2, le côté visé se resserre (1,2 m) et un point de freinage est posé pointAt m devant lui.
-- opt : lap1 (premier tour), narrow (côté visé resserré), pointAt (m), brake (l'attaquant freine), noWidths (largeurs
-- inconnues : 0), sign (sens latéral) ; 2.0.6 t (passe 17) : yaw (rotation des deux voitures après le déboîtement,
-- rad/s : courbe rapide).
local function halfOffset(opt)
 local sign=opt.sign or 1
 local e,f=F.scene('C',3); e.g.offsetSign=sign; e.g.sideSign=sign
 local p=e.profiles.C; p.personalLineJitter=0; p.startDelay=0; p.startRelax=0; E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=sign end
 F.place(f,1,-5000,100); f.started=true; F.tick(e,f,40)
 local s=e.states[2]; local a=f.cars[2]; local z=0; local gap=40
 local armedAt,offsetAt,reason,brakeSeen=nil,nil,nil,false
 for k=1,60*12 do
  local t=k/60; local va=gap>9.05 and 262 or 250; z=z+va/3.6/60; gap=gap-(va-250)/3.6/60
  F.place(f,2,z,va,0); F.place(f,3,z+gap+4.4,250,0)
  if opt.lap1 then s.flW=1 end
  if not armedAt and s.state=='OVT_IN' and math.abs(s.offset)>=0.2 then
   armedAt=t; offsetAt=math.abs(s.offset)
  end
  if armedAt then
   local right=s.targetSide*sign>0
   if opt.narrow then if right then a.rightWidth=1.2 else a.leftWidth=1.2 end end
   if opt.noWidths then a.leftWidth=0; a.rightWidth=0 end
   e.fl.points={((z+opt.pointAt)/f.length)%1}; e.fl.count=1
   a.brake=opt.brake and 0.6 or 0
   if opt.yaw then a.yawRate=opt.yaw; f.cars[3].yawRate=opt.yaw end
  end
  s.nextPerception=0; F.tick(e,f,1/60)
  if armedAt and not reason and s.state=='OVT_OUT' then reason=s.reason; brakeSeen=a.brake>0 end
  if armedAt and t-armedAt>=0.6 then break end
 end
 return armedAt,reason,offsetAt,s,brakeSeen
end
tests.LOCK_FL_HALF_OFFSET_ABORT_206=function()
 for _,sign in ipairs({1,-1}) do
  local armed,reason,at,s,brake=halfOffset({lap1=true,narrow=true,pointAt=100,sign=sign})
  assert(armed,sign..': scene: lap-1 attack pulled out')
  assert(reason=='fl_half' and not brake,sign..': lap 1, side closed, braking point 100 m ahead: attack given up before braking ('..tostring(reason)..')')
  assert(math.abs(s.offset)<at,sign..': offset given back ('..math.abs(s.offset)..' after '..at..')')
  -- Hors premier tour : règles de la course, inchangées.
  armed,reason=halfOffset({narrow=true,pointAt=100,sign=sign}); assert(armed and reason~='fl_half',sign..': not lap 1: no lap-1 abort')
  -- Côté libre (borne pleine) : l'attaque continue.
  armed,reason=halfOffset({lap1=true,pointAt=100,sign=sign}); assert(armed and reason~='fl_half',sign..': free side: attack goes on')
  -- Point de freinage loin (400 m) : l'attaque continue.
  armed,reason=halfOffset({lap1=true,narrow=true,pointAt=400,sign=sign}); assert(armed and reason~='fl_half',sign..': braking point far: attack goes on')
  -- Déjà au freinage : jamais (la ligne y est figée).
  armed,reason=halfOffset({lap1=true,narrow=true,pointAt=100,brake=true,sign=sign}); assert(armed and reason~='fl_half',sign..': under braking: never')
  -- Largeurs inconnues (borne 0) : jamais.
  armed,reason=halfOffset({lap1=true,noWidths=true,pointAt=100,sign=sign}); assert(armed and reason~='fl_half',sign..': unknown widths: never')
  -- 2.0.6 t (passe 17, relecture du tour 12) : courbe rapide (0,08 rad/s, décalage voulu réduit en virage) : côté libre,
  -- l'attaque continue (avant : abandonnée, la borne était prise pour le décalage réduit) ; côté fermé : abandonnée.
  -- 2.0.9.1 : dépassement jusqu'au bord (K.passToEdge, 2.0.9) coupé le temps de ce cas : il relève le décalage voulu
  -- en courbe et la scène ne distinguerait plus la borne du décalage entier de celle du décalage réduit.
  local edge=K.passToEdge; K.passToEdge=false
  local okEdge,errEdge=pcall(function()
   armed,reason=halfOffset({lap1=true,pointAt=100,sign=sign,yaw=0.08}); assert(armed and reason~='fl_half',sign..': free side in a fast curve: attack goes on ('..tostring(reason)..')')
  end)
  K.passToEdge=edge; assert(okEdge,errEdge)
  armed,reason=halfOffset({lap1=true,narrow=true,pointAt=100,sign=sign,yaw=0.08}); assert(armed and reason=='fl_half',sign..': side closed in a fast curve: given up ('..tostring(reason)..')')
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Décision du pilote du 25 novembre (« +2 % tout de suite ») : le niveau réglé (onglet Général) donne aux IA 2 % de plus
-- (100 % : 1,02 ; 95 % : 0,969), plafonné à 1,10 (110 % : 1,10) ; onglet décoché : niveau natif de chaque IA, inchangé.
-- Dispersion et variation lente à 0, ligne droite, voitures à 3 km l'une de l'autre. Valeurs écrites en clair (jamais
-- lues dans K) : le verrou échoue sans le relèvement.
local function liftLevel(pct,section,profile)
 profile=profile or 'C'
 local e,f=F.scene(profile,3); local p=e.profiles[profile]
 p.paceSpreadPct=0; p.paceDriftPct=0; p.levelPct=pct; p.section_general=section~=false; E.changed(e)
 for i=1,f.count do f.cars[i].aiLevel=0.9 end
 F.place(f,1,-3000,100); F.place(f,2,0,100); F.place(f,3,3000,100)
 F.tick(e,f,5,true)
 assert(e.states[2].persona.levelSpread==0,'scene: no level spread')
 return e.commands[2].level or 0
end
tests.LOCK_LEVEL_LIFT_206=function()
 local function near(x,want,what) assert(math.abs(x-want)<0.002,what..': '..x..' (want '..want..')') end
 near(liftLevel(100),1.02,'race, 100%')
 near(liftLevel(95),0.969,'race, 95%')
 near(liftLevel(110),1.10,'race, 110%: native cap')
 near(liftLevel(100,nil,'P'),1.02,'practice, 100%')
 near(liftLevel(95,nil,'J'),0.969,'track day, 95%')
 near(liftLevel(100,false),0.9,'section off: native level of the AI, unchanged')
end

return tests
