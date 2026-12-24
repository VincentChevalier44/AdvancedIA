-- 2.2.0 (correction annoncée à MaxFrames, Overtake, 21 décembre 2026) : une IA lente n'est plus traitée comme un
-- obstacle. Journal réel : AdvancedIA_garde/utilisateurs/MaxFrames_2026-12-20_BTGW (journée circuit, Nordschleife, 22
-- voitures, 2.1.0). À 283,8 s, Miikka Tuominen (lp_alfaromeo_33_qv_1986, aucun dégât, moteur 1000) roule à 36 km/h là
-- où son allure habituelle est de 97 km/h : « IA lente a contourner ». Ensuite, jusqu'à 430 s : évitements de 9 à
-- 112 m par les voitures qui la rattrapent (Nicolas Gilsoul à +42 km/h, 77 m), souvent « cote bloque » (niveau
-- réduit), dépassements en cours coupés (« evitement d un obstacle »), et 4 à 5 voitures en file derrière elle à moins
-- de 60 m. Désormais : une IA saine qui roule encore est dépassée normalement par une voiture qui la rattrape ; la
-- voiture retenue derrière elle (Beta 1.41), une IA abîmée ou plus lente que la vitesse de fin d'évitement restent des
-- obstacles. Chargé par tests/extended.lua. Noms LOCK_*_220E (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
local function logged(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return true end end return false end
local function learned(e,first,last,speed)
 for i=first,last do
  local s=e.states[i]; s.paceCount=e.delta.bins
  for b=1,e.delta.bins do s.pace[b]=speed end
  s.longRatio=1; s.longRatioTime=K.longRatioMin
 end
end
-- Joueur loin derrière ; voiture 2 = Miikka Tuominen (allure habituelle 97 km/h, ici à slowKmh), voiture 3 = la voiture
-- qui la rattrape, partie gap m derrière à followKmh ; voiture 4 loin devant. Voitures en mouvement (cinématique).
local function run(slowKmh,followKmh,gap,setup)
 local e,f=F.scene('J',4); e.p.personalLineJitter=0; E.changed(e)
 f.length=33346; F.tick(e,f,1/60)
 learned(e,2,4,97/3.6)
 F.place(f,1,-20000,0); F.place(f,2,16000,slowKmh); F.place(f,3,16000-gap,followKmh); F.place(f,4,30000,97)
 if setup then setup(e,f) end
 local out={avoid=false,avoidFar=nil,pass=false,flagged=nil}
 for k=1,60*60 do
  for i=2,4 do learned(e,i,i,97/3.6) end
  F.tick(e,f,1/60,true)
  local s=e.states[3]
  if e.states[2].abnormal and not out.flagged then out.flagged=k/60 end
  if s.state=='AVOID' and s.target==2 then out.avoid=true; out.avoidFar=out.avoidFar or (f.cars[2].z-f.cars[3].z) end
  if F.passing(s.state) and s.target==2 then out.pass=true end
  if f.cars[3].z>=f.cars[2].z-5 then break end
 end
 return out,e,f
end

-- Le cas du journal : 36 km/h sans dégâts, rattrapée à +42 km/h depuis 400 m : signalée lente (journal, cession,
-- avertissement au joueur inchangés), mais jamais évitée : la voiture qui la rattrape la double normalement.
tests.LOCK_SLOW_CAR_NOT_OBSTACLE_220E=function()
 local out,e=run(36,78,400)
 assert(out.flagged,'slow healthy car still flagged as abnormal (diagnostic, yield, warning)')
 assert(logged(e,'IA lente a contourner: Driver_2'),'logged as in the real journal')
 assert(not out.avoid,'caught at +42 km/h: never avoided as an obstacle (first avoidance '..tostring(out.avoidFar)..' m)')
 assert(out.pass,'caught at +42 km/h: a normal overtake on the slow car')
 -- Rattrapée plus vite encore (voiture rapide de la journée circuit) : pareil.
 local fast=run(45,140,500)
 assert(not fast.avoid and fast.pass,'caught at +95 km/h: overtake, no avoidance ('..tostring(fast.avoidFar)..' m)')
end

-- Ce qui reste un obstacle : la voiture retenue derrière elle (1.41), une IA abîmée, plus lente que la vitesse de fin
-- d'évitement, et le tout quand la correction est coupée (K.slowMoverPass).
tests.LOCK_REAL_OBSTACLES_KEPT_220E=function()
 local stuck=run(36,36,15)
 assert(stuck.flagged and stuck.avoid,'held behind it at the same speed: still goes round it as an obstacle (1.41)')
 local hurt=run(36,78,400,function(_,f) f.cars[2].damageSuspension=K.slowPitSuspension2 end)
 assert(hurt.avoid,'damaged slow car: obstacle')
 local body=run(36,78,400,function(_,f) f.cars[2].damageBody=K.slowPitBody2 end)
 assert(body.avoid,'heavily damaged body: obstacle')
 local crawl=run(30,78,400)
 assert(crawl.flagged and crawl.avoid,'below the avoidance end speed (obstacle speed + margin): obstacle')
 -- Relecture du 22 déc. : les deux gardes de la décision du 21 déc. (soir), chacune seule : dépassements coupés ; chute
 -- brutale de vitesse notée (moteur encore intact).
 local off=run(36,78,400,function(e) e.p.overtakeEnabled=false; E.changed(e) end)
 assert(off.flagged and off.avoid,'overtakes off: the healthy slow car is avoided, never hit')
 local dropped=run(36,78,400,function(e) local s=e.states[2]; s.dropLogged=true end)
 assert(dropped.avoid,'sudden drop of speed already noted: avoided, engine alive or not')
 local was=K.slowMoverPass; K.slowMoverPass=false
 local ok,off=pcall(run,36,78,400); K.slowMoverPass=was
 assert(ok,tostring(off)); assert(off.avoid,'correction switched off: avoided as before (2.1.0)')
end

return tests
