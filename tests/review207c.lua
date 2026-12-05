-- 2.0.7-test5 (quatre courses du pilote du 4 décembre 2026 en 2.0.7-test4, journaux et replays ; décision du pilote du
-- 4 décembre) : attaques en course seulement si la ligne droite laisse le temps d'arriver à hauteur, fausses alertes
-- « IA qui ralentit d'un coup » (sortie des stands, juste après un gros freinage). Le réveil dans la voie des stands est
-- dans tests/review207a.lua (mêmes outils de scène). Chargé par tests/extended.lua. Noms LOCK_*_207 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local K=require('src/config').K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Drapeau du réglage K[key] posé à value pendant fn, rendu ensuite même en cas d'échec.
local function with(key,value,fn) local saved=K[key]; K[key]=value; local ok,err=pcall(fn); K[key]=saved; assert(ok,err) end

-- Attaques (Spa, replay : départs à 37 m en médiane, 8 à 10 km/h de plus, 3 à 4 s de ligne droite avant le freinage ;
-- 35 sur 56 tenues 30 s à travers les virages, aucune réussie ; exemple : 36 m, 305 contre 315 km/h, freinage 350 m
-- plus loin, encore 24 m derrière au freinage). Scène de tests/review207b.lua : voiture 3 derrière la voiture 4.
local passStates={OVT_ARM=true,OVT_IN=true,OVT_HOLD=true,OVT_OUT=true}
local function duel(kmh,gap)
 local e,f=F.scene('C',4); local p=e.profiles.C
 p.personalLineJitter=0; p.flashObliviousPct=0; p.pressureEnabled=false; p.yieldEnabled=false; p.redFlagEnabled=false
 E.changed(e); e.startedAt=-1000
 F.place(f,1,14000,kmh); F.place(f,2,16000,kmh); F.place(f,3,20000,kmh); F.place(f,4,20000+gap,kmh)
 F.tick(e,f,6,true)
 assert(not passStates[e.states[3].state],'scene: no attack at the same speed')
 return e,f
end
-- Voiture 3 plus rapide de dv km/h ; renvoie l'instant (s) et l'écart (m) du départ de son attaque, nil sans départ.
local function start(e,f,dv,seconds,each)
 local a=f.cars[3]; a.kmh=a.kmh+dv; a.speed=a.kmh/3.6
 for k=1,math.floor(seconds*60) do
  if each then each(e,f) end
  F.tick(e,f,1/60,true)
  if passStates[e.states[3].state] then return k/60,f.cars[4].z-f.cars[3].z end
 end
end
-- Point de freinage appris metres devant la voiture 3, à chaque image.
local function point(metres) return function(ee,ff) local fl=ee.fl; fl.count=1; fl.points[1]=(ff.cars[3].spline+metres/ff.length)%1; fl.quiet[1]=false end end
tests.LOCK_RACE_REACH_207=function()
 -- Cas de Spa : 36 m, +10 km/h à 305 km/h, freinage 350 m plus loin (4 s ; 14,5 s pour arriver à hauteur) : aucun départ
 -- sur rapprochement en 6 s (encore plus de K.diveGapRace m derrière : l'attaque au freinage, décision 1.63 w2, n'est
 -- jamais concernée), compté « ligne droite trop courte ». Témoin, garde coupée (2.0.7-test4) : départ loin derrière.
 local e,f=duel(305,36); local t=start(e,f,10,6,point(350))
 assert(t==nil and (e.stats.refShort or 0)>=1 and (e.stats.diveOpen or 0)==0,'36 m behind, +10 km/h, braking 4 s ahead: no start ('..tostring(t)..')')
 with('raceReach',false,function()
  local e2,f2=duel(305,36); local t2,g2=start(e2,f2,10,6,point(350))
  assert(t2 and g2>25,'guard off (2.0.7-test4): started far behind ('..tostring(t2)..' s, '..tostring(g2)..' m)')
  -- Garde coupée, la règle de la 2.0.7-test4 refuse toujours seule un point de freinage à moins de K.raceStartLead s
  -- (cas de LOCK_RACE_TIME_START_207 : 45 m, +25 km/h, 100 m à 240 km/h ; les deux règles le refusent quand la garde
  -- est là).
  local e5,f5=duel(215,45); local t5=start(e5,f5,25,3,point(100))
  assert(t5==nil and (e5.stats.refShort or 0)>=1,'guard off: the 2.0.7-test4 rule alone still refuses ('..tostring(t5)..')')
 end)
 -- Nettement plus rapide (45 m, +25 km/h), freinage 600 m plus loin (9 s ; 7,1 s pour arriver à hauteur) : départ
 -- aussitôt, comme en 2.0.7-test4 (tests/review207b.lua).
 local e3,f3=duel(215,45); local t3=start(e3,f3,25,3,point(600))
 assert(t3 and t3<1.5,'45 m behind, +25 km/h, braking 9 s ahead: started ('..tostring(t3)..')')
 -- Point de freinage inconnu : comme avant (départ sur le gain en temps).
 local e4,f4=duel(305,36); local t4,g4=start(e4,f4,10,6)
 assert(t4 and g4>25,'braking point unknown: started as before ('..tostring(t4)..')')
end

-- IA qui ralentit d'un coup : allure apprise de chaque IA (m/s) partout, rythme relatif habituel connu (tests/ai141.lua).
local function learned(e,first,last,speed)
 for i=first,last do local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=speed end; s.longRatio=1; s.longRatioTime=K.longRatioMin end
end
-- Voiture 3 sur la trace kmhAt(t) de t0 à t1 (allure apprise 250 km/h), voiture 4 loin devant, 1 et 2 loin derrière ;
-- each(e,f,t) avant chaque image ; renvoie l'instant où elle devient un obstacle, nil sinon (tests/review207b.lua).
local function drop(kmhAt,t0,t1,each)
 local e,f=F.scene('C',4); local p=e.profiles.C
 p.personalLineJitter=0; p.pressureEnabled=false; p.redFlagEnabled=false; p.yieldEnabled=false
 E.changed(e); e.startedAt=-1000
 F.place(f,1,1000,250); F.place(f,2,2000,250); F.place(f,3,5000,250); F.place(f,4,9000,250)
 F.tick(e,f,1/60); learned(e,1,4,250/3.6); F.tick(e,f,12,true)
 local z,z4=f.cars[3].z,f.cars[4].z
 for k=0,math.floor((t1-t0)*60) do
  local t=t0+k/60; local v=kmhAt(t)
  z=z+v/3.6/60; z4=z4+250/3.6/60
  F.place(f,3,z,v); F.place(f,4,z4,250); F.place(f,1,f.cars[1].z+250/3.6/60,250); F.place(f,2,f.cars[2].z+250/3.6/60,250)
  if each then each(e,f,t) end
  F.tick(e,f,1/60)
  if e.states[3].abnormal then return t,e end
 end
 return nil,e
end
-- Singapour (replay : 266 -> 120 km/h en 2 s en pleine ligne droite derrière une voiture lente, freinage réel ; alerte
-- « 11,6 m/s2 sans freiner » juste après le relâchement) : freinage de 266 à 110 km/h en 2 s, puis 110 km/h.
local function braking(t) return t<2 and 266-78*t or 110 end
-- Spa (replay : 12 alertes sur 12 en sortie des stands, 2 s après la voie, à 25-30 m de la trajectoire) : 80 km/h dans la
-- voie 3 s, puis 108 km/h, levée de pied à 63 km/h en 1,5 s sans freiner, puis accélération.
local function pitExit(t) if t<3 then return 80 elseif t<4 then return 80+28*(t-3) elseif t<5.5 then return 108-30*(t-4) else return math.min(250,63+29*(t-5.5)) end end
tests.LOCK_SUDDEN_DROP_NO_FALSE_207=function()
 -- Gros freinage à la pédale puis relâchement : jamais un obstacle (avant que la règle d'avant ne compte K.slowObstacleTime
 -- s de lenteur). Témoin, fenêtre coupée (2.0.7-test4) : obstacle aussitôt le frein relâché.
 local pedal=function(_,f,t) f.cars[3].brake=t<2 and 1 or 0 end
 local t1=drop(braking,0,4.5,pedal); assert(t1==nil,'hard braking then release: never an obstacle ('..tostring(t1)..')')
 -- Le témoin garde aussi la règle de la 2.0.7-test4 : pédale enfoncée à cette image, jamais un obstacle (t2>=2 ; la
 -- fenêtre la couvre quand elle est là).
 with('dropBrakeFree',0,function()
  local t2,e2=drop(braking,0,4.5,pedal)
  assert(t2 and t2>=2 and t2<2.5 and count(e2,'IA qui ralentit d un coup: Driver_3')==1,'window off (2.0.7-test4): obstacle at the release, never while braking ('..tostring(t2)..')')
 end)
 -- Même freinage commandé par l'app (frein de l'app, pédale à zéro) : jamais un obstacle ; témoin : obstacle.
 local app=function(e,f,t) f.cars[3].brake=0; if t<2 then e.commands[3].brake=0.45 end end
 local t3=drop(braking,0,4.5,app); assert(t3==nil,'app braking then release: never an obstacle ('..tostring(t3)..')')
 with('dropBrakeFree',0,function() local t4=drop(braking,0,4.5,app); assert(t4 and t4<2.5,'window off: obstacle ('..tostring(t4)..')') end)
 -- Sortie des stands : jamais un obstacle. Témoin, sortie non exclue (2.0.7-test4) : obstacle sur la route de sortie.
 local lane=function(_,f,t) f.cars[3].pit=t<3; f.cars[3].brake=0 end
 local t5=drop(pitExit,0,7,lane); assert(t5==nil,'pit exit: never an obstacle ('..tostring(t5)..')')
 with('dropPitGrace',0,function() local t6=drop(pitExit,0,7,lane); assert(t6 and t6>4 and t6<5.6,'grace off (2.0.7-test4): obstacle on the exit road ('..tostring(t6)..')') end)
end

return tests
