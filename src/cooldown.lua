-- Beta 1.63 (demande du pilote, 12 novembre au soir) : tour de décélération après le drapeau à damier, en course.
-- Une IA qui a passé la ligne d'arrivée (a.finished) ne refait plus son tour de rentrée à fond : plafond d'allure à
-- K.coolPace de son allure apprise à cet endroit (repli : de sa vitesse au moment où elle a fini), qui baisse d'au plus
-- K.coolDecel m/s² (jamais de freinage brusque), jamais sous K.coolMinKmh km/h. Une voiture encore en course à moins de
-- K.coolRoomRange m derrière : décalage K.coolOffset vers le côté libre (jamais vers une voiture à côté), rendu ensuite.
-- Le moteur ne pilote plus une voiture arrivée (ni toute la grille une fois la session finie) : ce module ne donne que
-- ces deux consignes (src/applier.lua, M.cooldown) ; voie des stands et fin de session : tout est rendu à AC.
-- Le joueur n'est jamais touché ; sa voiture sous pilote automatique (frame.view) fait le même tour, mais n'est jamais garée d'office :
-- il doit pouvoir reprendre le volant.
-- 2.0.8-test2h4 (course du pilote du 6 décembre, voir K.finishParkWindow) : session finie, une IA (arrivée ou non) que le
-- jeu pose d'un coup à son stand (retrait de CSP, « will rejoin ») y reste garée sans pilote jusqu'à la fin de la session
-- (c.park, servi par src/applier.lua, M.cooldown) : elle ne repart plus se traîner en piste, la course est finie.
local K=require('src/config').K
local U=require('src/util')
local Delta=require('src/delta')
local Perception=require('src/perception')
local M={}
-- 2.0.8 (relecture de la test2h7, point 7, retiré à la relecture de la test2h8) : course finie pour le garage après
-- l'arrivée : garde « finished » seulement. Arrivée derrière la voiture de sécurité (garde « ready ») : le moteur conduit
-- encore et l'applicateur lève à chaque image tout garage qu'il n'a pas demandé (src/applier.lua, safety) ; y garer
-- faisait 60 poses et levées par seconde, et une IA relâchée n'était jamais ramenée.
function M.ended(guard) return guard=='finished' end
function M.new()
 local t={cars={},count=0,time=0}
 for i=1,K.maxCars do t.cars[i]={on=false,cap=0,ref=0,offset=0,noted=false,identity='',park=false,teleAt=-math.huge} end
 return t
end
local function clear(c) c.on=false; c.cap=0; c.ref=0; c.offset=0; c.stuck=0; c.home=false end
-- Voiture encore en course derrière, à moins de K.coolRoomRange m : côté libre vers lequel se décaler, dans le repère
-- interne (celui du moteur et de Perception.occupancy ; 0 : rien à faire). Le côté est celui de la piste le plus large
-- (bords connus), jamais celui d'une voiture déjà à côté (Perception.occupancy).
-- 2.0.5 d (relecture) : la valeur écrite au jeu est le côté interne × le sens latéral (src/applier.lua, M.cooldown) et
-- une valeur écrite positive va vers la largeur de droite (src/director.lua, src/grid.lua) : le côté de la largeur de
-- droite est donc +1 × le sens latéral (avant : +1 quel que soit le sens, soit le côté étroit quand le sens vaut -1).
local occ={left=false,right=false}
local function room(frame,i,g)
 local a=frame.cars[i]; local length=frame.length
 if length<=0 or not a.splineValid then return 0 end
 local behind=false
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=i and b.valid and not b.pit and b.splineValid and not b.finished then
   local d=U.spline(a.spline-b.spline)*length
   if d>0 and d<K.coolRoomRange then behind=true; break end
  end
 end
 if not behind then return 0 end
 Perception.occupancy(frame.cars,frame.count,i,g,occ)
 local side=((a.rightWidth or 0)>(a.leftWidth or 0) and 1 or -1)*(g.offsetSign<0 and -1 or 1)
 if side<0 and occ.left or side>0 and occ.right then side=-side end
 if side<0 and occ.left or side>0 and occ.right then return 0 end
 return side
end
-- states : états du moteur (allure apprise, m/s par case) ; bins : cases d'allure du circuit ; race : course en cours ou
-- finie ; dt : pas de l'image ; g : réglages globaux (sens latéral) ; ended : course et session finies (garde
-- « finished »). Rend t (t.cars[i].on, .cap en km/h, .offset de -1 à 1, repère interne ; .park : garée à son stand).
function M.step(t,frame,states,bins,race,dt,note,g,ended)
 t.count=0; t.time=(t.time or 0)+(dt or 0)
 for i=1,frame.count do
  local a=frame.cars[i]; local c=t.cars[i]
  local identity=a.identity or a.id or ''
  if c.identity~=identity then clear(c); c.noted=false; c.identity=identity; c.park=false; c.teleAt=-math.huge; c.parkLater=false end
  if not (race and ended) then
   c.park=false
   -- Relecture de la test2h8 : arrivée neutralisée (course finie pour le meneur, garde encore « ready », le moteur conduit
   -- encore) : jamais garée pendant cette fenêtre ; une IA déjà arrivée posée à son stand par le jeu y est notée, et garée
   -- dès la fin de la fenêtre si elle y est encore.
   if race and frame.finished==true and a.finished and a.valid and a.control and not a.player and i~=frame.view and not a.safetyCar then
    if a.teleport then c.teleAt=t.time end
    c.parkLater=a.inPitBox and (c.parkLater or t.time-c.teleAt<=K.finishParkWindow)
   else c.teleAt=-math.huge; c.parkLater=false end
  elseif not c.park and a.valid and a.control and not a.player and i~=frame.view and not a.safetyCar then
   if a.teleport then c.teleAt=t.time end
   if a.inPitBox and (t.time-c.teleAt<=K.finishParkWindow or c.parkLater) then
    c.parkLater=false
    c.park=true
    if note then note('INFO',string.format('apres l arrivee: %s ramenee a son stand par le jeu, garee jusqu a la fin de la session',a.name~='' and a.name or a.id),i) end
   end
  end
  local eligible=race and a.valid and a.control and not a.player and not a.safetyCar and a.finished and not a.pit and not a.offtrack and a.splineValid
  if not eligible then
   if not a.finished then c.noted=false end
   clear(c)
  else
   local s=states and states[i]
   local own=0
   if s and bins and bins>0 and s.paceCount and s.paceCount>=K.paceMinBins then own=(s.pace[Delta.bin(a.spline,bins)] or 0)*3.6 end
   if not c.on then
    c.on=true; c.cap=math.max(a.kmh,K.coolMinKmh); c.ref=a.kmh; c.offset=0
    if not c.noted then c.noted=true; if note then note('INFO',string.format('tour de deceleration: %s',a.name~='' and a.name or a.id),i) end end
   end
   -- 2.2.0 (le pilote, 23 décembre : « après la ligne d'arrivée il y a eu un carambolage et ça bug complètement » ; trace : au Red Bull
   -- Ring, dans la montée, deux voitures calent et s'arrêtent, treize s'immobilisent derrière ; vu aussi app coupée) : arrivée, arrêtée en
   -- piste depuis K.coolStuckTime s : ramenée à son stand (src/applier.lua, M.cooldown). Jamais la voiture du joueur.
   c.stuck=a.kmh<K.coolStuckKmh and (c.stuck or 0)+(dt or 0) or 0; c.home=c.stuck>=K.coolStuckTime and i~=frame.view
   local ref=own>0 and own or c.ref
   local target=math.max(K.coolMinKmh,K.coolPace*ref)
   local step=K.coolDecel*3.6*(dt or 0)
   if target<c.cap then c.cap=math.max(target,c.cap-step) else c.cap=target end
   local side=g and g.offsetSign~=0 and room(frame,i,g) or 0
   local goal=side*K.coolOffset
   local move=K.coolOffsetRate*(dt or 0)
   if math.abs(goal-c.offset)<=move then c.offset=goal else c.offset=c.offset+U.sign(goal-c.offset)*move end
   t.count=t.count+1
  end
 end
 return t
end
return M
