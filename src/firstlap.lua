-- Premier tour attentif (Beta 1.47, idée du pilote : « sur le premier tour, tout le monde est vraiment très
-- attentif ») : en course, au départ et à chaque relance (drapeau vert derrière la voiture de sécurité, fin du tour de
-- relance d'un drapeau rouge, extinction des feux d'un départ arrêté), chaque IA roule en mode attentif jusqu'à son
-- premier passage de la ligne (passage dans les K.firstLapLineGrace premières secondes ignoré : relance juste avant
-- la ligne), jusqu'à ce que le peloton soit étiré autour d'elle (plus de K.firstLapSpread s devant et derrière
-- pendant K.firstLapSpreadTime s), ou au plus K.firstLapMax s ; entrée aux stands : fini. Puis le mode est rendu en
-- K.firstLapRelease s. Les effets sont lus par le directeur (s.flW, poids de 0 à 1 ; s.flApproach) : écart en temps,
-- anticipation de chaque freinage du tour, radar qui lève le pied d'abord, ni défense ni aspiration cassée ni air
-- sale, dépassements seulement en vraie ligne droite, évitement seulement d'une voiture arrêtée ou très lente,
-- agressivité plafonnée. Points de freinage du tour : appris en direct, là où une IA libre devant (personne à moins
-- de K.firstLapPointFree s) freine depuis K.firstLapPointKmh km/h au moins ; aucune distance fixe. 2.0.6 (passe 27) :
-- au lancement d'un départ arrêté, point retiré si l'IA relâche le frein avant un vrai freinage (M.realBrake).
-- Journal : une ligne au début, une à la fin (pour tout le peloton), compteurs dans le résumé de la minute.
-- 2.0.6 (passe 32, décision du pilote du 30 novembre : « décocher + apprendre quand même ») : réglage coupé (défaut),
-- points de freinage du premier tour appris quand même, en silence (M.learnArm), sans aucun effet de pilotage.
local U=require('src/util')
local K=require('src/config').K
local Zones=require('src/zones')
local max,abs=math.max,math.abs
local M={}
function M.new() return {on=false,forced=false,age=0,kind='',armed=0,why={ligne=0,etire=0,delai=0,stands=0,virage=0},points={},count=0,restartSerial=0,learn=false,quiet={},blind={}} end
function M.reset(fl) fl.on=false; fl.forced=false; fl.age=0; fl.kind=''; fl.armed=0; fl.count=0; for k in pairs(fl.why) do fl.why[k]=0 end
 -- 2.0.6 (passe 32) : apprentissage seul arrêté, aucune IA aveugle.
 fl.learn=false; fl.addQuiet=false; if fl.blind then for k in pairs(fl.blind) do fl.blind[k]=nil end end
end
-- 2.0.6 (passe 32, décision du pilote du 30 novembre) : apprentissage seul (premier tour attentif coupé) : chaque IA en
-- piste a sa fenêtre (s.flQ : mêmes fins que le mode attentif, ligne, peloton étiré, délai, stands ; puis
-- K.firstLapRelease s d'apprentissage, s.flQW, comme le rendu du mode) ; mêmes règles d'ajout et de fusion, mêmes règles
-- du lancement (passes 27 à 29). Jamais s.flW, s.flOn ni fl.on : aucun effet de pilotage du mode attentif. Un point posé
-- hors du mode attentif (fl.quiet) est caché à une IA encore dans sa fenêtre (fl.blind, M.nextPoint) : son premier tour
-- reste celui d'avant (lancement, aspiration, dépassements) ; elle le voit dès la fin de sa fenêtre (C1, C2...).
local function learnCars(fl,e,frame)
 local n=0
 for i=1,frame.count do
  local a=frame.cars[i]; local s=e.states[i]
  s.flQ=false; s.flQW=0; fl.blind[i]=nil
  if a.valid and a.control and not a.player and not a.safetyCar and not a.pit and not a.finished then
   s.flQ=true; s.flQW=1; s.flQLap=a.lap or 0; s.flQAge=0; s.flQSpread=0; fl.blind[i]=true; n=n+1
  end
 end
 fl.learn=n>0; fl.learnArmed=n
 return n
end
-- Réglage coupé (pas imposé) : apprentissage seul ; le mode attentif n'est pas armé (fl.on reste faux).
function M.learnArm(e,frame,kind)
 local fl=e.fl
 M.reset(fl); fl.kind=kind
 local launch=K.firstLapLaunchReal==true and (kind=='depart arrete' or kind=='depart')
 for i=1,frame.count do
  local s=e.states[i]
  s.flW=0; s.flOn=false; s.flCare=0; s.flApproach=false; s.flT1=false; s.flBrakeWas=false
  s.flPend=false; s.flPendAdded=false; s.flPendNoted=false; s.flPendOff=0; s.flLaunch=launch
 end
 fl.armed=learnCars(fl,e,frame)
 return fl.armed>0
end
-- Début du mode : chaque IA en piste, avec son tour du moment ; points de freinage oubliés.
-- Beta 1.60 (tranche E) : force (départ lancé de la course) : mode imposé même réglage coupé, alors seulement jusqu'au
-- premier freinage terminé de chaque IA (jamais avant K.rollT1Min s) ou K.rollT1Max s : garde-fou du premier virage.
function M.arm(e,frame,now,kind,force)
 local fl=e.fl
 if not force then
 -- 2.0.6 (passe 32) : réglage coupé : points de freinage appris quand même (M.learnArm), sans le mode attentif ; jamais
 -- pendant un premier virage attentif imposé encore en cours (départ lancé).
 if not e.run.firstLapCare and K.firstLapLearnQuiet and e.profile=='C' and not fl.on then M.learnArm(e,frame,kind) end
 if not e.run.firstLapCare then return false end
 end
 if e.profile~='C' then return false end
 M.reset(fl); fl.on=true; fl.kind=kind; fl.forced=force==true and not e.run.firstLapCare
 -- 2.0.6 (passe 27) : lancement d'un départ arrêté (feu vert, extinction des feux d'un départ arrêté) : jusqu'au premier
 -- vrai freinage de chaque IA, un début de freinage reste en attente (s.flPend) tant qu'il n'est pas un vrai freinage ;
 -- relance, départ lancé : comme avant.
 local launch=K.firstLapLaunchReal==true and (kind=='depart' or kind=='depart arrete')
 for i=1,frame.count do
  local a=frame.cars[i]; local s=e.states[i]
  s.flOn=false; s.flW=0; s.flCare=0; s.flApproach=false; s.flBrakeWas=false; s.flT1=false
  s.flLaunch=launch; s.flPend=false; s.flPendAdded=false; s.flPendNoted=false; s.flPendOff=0
  if a.valid and a.control and not a.player and not a.safetyCar and not a.pit and not a.finished then
   s.flOn=true; s.flW=1; s.flLap=a.lap or 0; s.flAge=0; s.flSpread=0; fl.armed=fl.armed+1
  end
 end
 if fl.armed==0 then fl.on=false; return false end
 -- 2.0.6 (passe 32) : départ lancé, réglage coupé : premier virage attentif imposé comme avant, et apprentissage seul
 -- jusqu'à la fin du premier tour de chaque IA (les points du premier virage attentif restent vus de toutes).
 if fl.forced and K.firstLapLearnQuiet then learnCars(fl,e,frame) end
 -- 2.0.6 q (étude 14, décision du pilote du 25 novembre) : « ni dépassement au freinage » retiré de la ligne : faux
 -- depuis la 1.63 (attaque au freinage permise au premier tour, src/director.lua firstLapHeld).
 U.log(e.log,now,'INFO',string.format('premier tour: mode attentif pour %d IA (%s) : ecart en temps, anticipation des freinages, radar en levee de pied, ni defense',fl.armed,kind),-1)
 return true
end
local function finish(fl,s,why) s.flOn=false; fl.why[why]=fl.why[why]+1 end
-- Point de freinage du tour (fraction de tour), fusionné avec un point voisin. 2.0.6 (passe 27) : vrai si le point est
-- ajouté (ni fusionné ni au-delà de K.firstLapPoints).
-- 2.0.6 (passe 32) : fl.addQuiet (posé par M.update pour l'IA du moment) : point de l'apprentissage seul (fl.quiet) ;
-- un point du mode attentif fusionné avec lui le rend visible de toutes.
local function addPoint(fl,spline,length)
 local merge=K.firstLapPointMerge/max(1,length)
 local q=fl.addQuiet==true
 for j=1,fl.count do if abs(U.spline(fl.points[j]-spline))<=merge then if not q and fl.quiet then fl.quiet[j]=false end return end end
 if fl.count>=K.firstLapPoints then return end
 fl.count=fl.count+1; fl.points[fl.count]=spline; if fl.quiet then fl.quiet[fl.count]=q end return true
end
-- 2.0.6 (passe 27) : point retiré (frein relâché au lancement avant un vrai freinage), ordre des autres gardé.
local function removePoint(fl,spline)
 for j=1,fl.count do
  if fl.points[j]==spline then
   for k=j,fl.count-1 do fl.points[k]=fl.points[k+1] end
   fl.points[fl.count]=nil; fl.count=fl.count-1
   if fl.quiet then for k=j,fl.count do fl.quiet[k]=fl.quiet[k+1] end fl.quiet[fl.count+1]=nil end -- 2.0.6 (passe 32)
   return
  end
 end
end
-- Distance (m) jusqu'au prochain point de freinage connu devant la voiture ; math.huge sans point.
-- Beta 1.61 : fl.known, points de freinage du circuit (src/zones.lua : fichier ou appris, fractions triées).
function M.nextPoint(fl,a,length)
 if not a.splineValid or length<=0 then return math.huge end
 local best=math.huge
 -- 2.0.6 (passe 32) : IA encore dans sa fenêtre d'apprentissage seul : points de cet apprentissage cachés.
 local blind=fl.blind~=nil and a.slot~=nil and fl.blind[a.slot]==true
 for j=1,fl.count do if not (blind and fl.quiet[j]) then local d=((fl.points[j]-a.spline)%1)*length; if d<best then best=d end end end
 if fl.known then local d=Zones.ahead(fl.known,a.spline); if d and d*length<best then best=d*length end end
 return best
end
-- Beta 1.61 : la voiture freine-t-elle d'elle-même (frein au-delà de celui de l'app) ?
function M.braking(a,s)
 local own=a.brake>(s.appBrake or 0)+K.brakeEcho and a.brake or 0
 return own>K.ruleBrake
end
-- Beta 1.61 : début de freinage qui vaut point de freinage : depuis une vitesse de ligne droite, IA libre devant
-- (aucune voisine devant à moins de K.firstLapPointFree s).
function M.freePoint(a,row)
 if not (a.kmh>=K.firstLapPointKmh and (a.cornerYaw or a.corner or 1)>=K.firstLapPointCorner and a.splineValid) then return false end
 for j=1,row.count do local r=row.neighbors[j]; if r.long>0 and abs(r.lat)<=K.latPass and M.headway(r.gap,a.speed)<K.firstLapPointFree then return false end end
 return true
end
-- 2.0.6 (passe 27) : vrai freinage depuis fromKmh : vitesse tombée d'au moins K.firstLapRealDrop km/h et d'au moins
-- K.firstLapRealPct de fromKmh.
function M.realBrake(fromKmh,kmh) return kmh<=fromKmh-K.firstLapRealDrop and kmh<=fromKmh*(1-K.firstLapRealPct) end
-- 2.0.6 (passe 29) : frein d'un début de freinage en attente (passes 27 et 28) : relâché (braking faux) compté seulement
-- après K.firstLapReleaseHold s ; plus court (creux de pédale d'AC dans un vrai freinage) : encore le même freinage.
-- off : temps relâché jusqu'ici. Rend : freinage tenu, nouveau temps relâché.
function M.brakeHeld(braking,off,dt)
 if braking then return true,0 end
 off=(off or 0)+dt
 return off<K.firstLapReleaseHold,off
end
-- 2.0.6 (passe 27) : début de freinage en attente au lancement (s.flPend). Vrai freinage atteint, frein encore appuyé
-- (passe 29 : ou relâché depuis moins de K.firstLapReleaseHold s, M.brakeHeld) : fin du lancement de l'IA, point gardé
-- (reposé s'il avait été fusionné avec un point retiré depuis). Frein relâché avant (passe 29 : depuis
-- K.firstLapReleaseHold s) : point retiré (s'il avait été ajouté), une ligne au journal (une fois par IA et par premier
-- tour).
local function pending(e,fl,s,a,braking,length,now,i)
 if braking then
  if a.kmh<s.flPendMin then s.flPendMin=a.kmh end
  if M.realBrake(s.flPendKmh,a.kmh) then
   s.flPend=false; s.flLaunch=false
   if s.flPendFree then addPoint(fl,s.flPendSpline,length) end
  end
 else
  s.flPend=false
  if s.flPendAdded then removePoint(fl,s.flPendSpline) end
  if s.flPendFree and not s.flPendNoted then
   s.flPendNoted=true
   U.log(e.log,now,'INFO',string.format('premier tour: freinage leger au lancement ignore, %s a %.0f m (%.0f -> %.0f km/h, frein relache) : pas un point de freinage',a.name,s.flPendSpline*length,s.flPendKmh,s.flPendMin),i)
  end
 end
end
-- 2.0.6 (passe 32) : fin de la fenêtre d'apprentissage seul de l'IA i : stands, ligne (passage dans les
-- K.firstLapLineGrace premières secondes ignoré), délai, peloton étiré, comme le mode attentif non imposé.
local function learnEnd(fl,s,a,row,dt,i)
 s.flQAge=s.flQAge+dt
 local done=false
 if not a.valid or a.pit then done=true
 elseif (a.lap or 0)>s.flQLap then if s.flQAge<K.firstLapLineGrace then s.flQLap=a.lap else done=true end
 elseif s.flQAge>=K.firstLapMax then done=true
 else
  local spread=true; local near=K.firstLapSpread*max(a.speed,K.firstLapSpeedMin)
  for j=1,row.count do if row.neighbors[j].gap<near then spread=false; break end end
  s.flQSpread=spread and s.flQSpread+dt or 0
  done=s.flQSpread>=K.firstLapSpreadTime
 end
 if done then s.flQ=false; fl.blind[i]=nil end
end
-- Écart en temps (s) d'une voisine : distance sur la vitesse de la voiture (plancher K.firstLapSpeedMin m/s).
function M.headway(gap,speed) return gap/max(speed,K.firstLapSpeedMin) end
-- Avant le pilotage de chaque image : fin du mode par voiture, rendu progressif, points de freinage, fin au journal.
function M.update(e,frame,now,dt)
 local fl=e.fl
 if not fl.on and not fl.learn then return end
 fl.age=fl.age+dt
 local rows=e.perception.rows
 local alive=false
 local learning=false -- 2.0.6 (passe 32) : une IA encore en apprentissage seul
 for i=1,frame.count do
  local a=frame.cars[i]; local s=e.states[i]
  if s.flOn then
   s.flAge=s.flAge+dt
   if not a.valid or a.pit then finish(fl,s,'stands')
   elseif (a.lap or 0)>s.flLap then
    if s.flAge<K.firstLapLineGrace then s.flLap=a.lap else finish(fl,s,'ligne') end
   elseif s.flAge>=K.firstLapMax then finish(fl,s,'delai')
   elseif fl.forced and s.flT1 then finish(fl,s,'virage')
   elseif fl.forced and s.flAge>=K.rollT1Max then finish(fl,s,'delai')
   else
    local row=rows[i]; local spread=true
    for j=1,row.count do local r=row.neighbors[j]; if r.gap<K.firstLapSpread*max(a.speed,K.firstLapSpeedMin) then spread=false; break end end
    s.flSpread=spread and s.flSpread+dt or 0
    if s.flSpread>=K.firstLapSpreadTime then finish(fl,s,'etire') end
   end
  end
  if not s.flOn and s.flW>0 then s.flW=max(0,s.flW-dt/K.firstLapRelease); if s.flW==0 then s.flApproach=false; s.flCare=0 end end
  -- 2.0.6 (passe 32) : apprentissage seul : fenêtre de l'IA, puis K.firstLapRelease s.
  local quiet=false
  if fl.learn then
   if s.flQ then learnEnd(fl,s,a,rows[i],dt,i) end
   if not s.flQ and (s.flQW or 0)>0 then s.flQW=max(0,s.flQW-dt/K.firstLapRelease) end
   quiet=(s.flQW or 0)>0; if quiet then learning=true end
  end
  if s.flOn or s.flW>0 or quiet then
   if s.flOn or s.flW>0 then alive=true end
   fl.addQuiet=not (s.flOn or s.flW>0)
   -- Point de freinage : IA libre devant (aucune voisine devant à moins de K.firstLapPointFree s) qui freine elle-même
   -- depuis une vitesse de ligne droite.
   -- 2.0.6 (passe 27, course du 29 novembre : point fantôme en pleine ligne droite, frein léger 3 s après le feu vert) :
   -- au lancement d'un départ arrêté (s.flLaunch), tout début de freinage depuis K.firstLapPointKmh km/h attend d'être
   -- un vrai freinage (libre devant ou non : le premier vrai freinage finit le lancement) ; le point d'un début de
   -- freinage libre est posé tout de suite, comme avant, et retiré si le frein est relâché avant. s.flBrakeWas inchangé.
   local braking=M.braking(a,s)
   -- 2.0.6 (passe 29) : début de freinage en attente : creux de pédale plus court que K.firstLapReleaseHold s, encore un
   -- freinage (ni relâché ni nouveau début de freinage).
   if s.flPend then braking,s.flPendOff=M.brakeHeld(braking,s.flPendOff,dt) end
   if braking and not s.flBrakeWas then
    if s.flLaunch then
     if a.kmh>=K.firstLapPointKmh then
      s.flPend=true; s.flPendSpline=a.spline; s.flPendKmh=a.kmh; s.flPendMin=a.kmh; s.flPendFree=M.freePoint(a,rows[i]); s.flPendOff=0
      s.flPendAdded=s.flPendFree and addPoint(fl,a.spline,frame.length)==true
     end
    elseif M.freePoint(a,rows[i]) then addPoint(fl,a.spline,frame.length) end
   end
   if s.flPend then pending(e,fl,s,a,braking,frame.length,now,i) end
   if fl.forced and s.flOn and s.flBrakeWas and not braking and s.flAge>=K.rollT1Min then s.flT1=true end
   s.flBrakeWas=braking
  end
 end
 if not alive and fl.forced then
  fl.forced=false; fl.on=false
  -- 2.0.8-test2h25 : aussi après un départ arrêté (K.startT1Care) : la ligne dit lequel.
  U.log(e.log,now,'INFO',string.format('%s: fin du premier virage attentif apres %%.0f s (%%d IA : premier freinage fait %%d, delai %%d, ligne franchie %%d, peloton etire %%d, stands %%d)',fl.kind=='depart lance' and 'depart lance' or 'depart arrete'):format(
   fl.age,fl.armed,fl.why.virage,fl.why.delai,fl.why.ligne,fl.why.etire,fl.why.stands),-1)
  return
 end
 -- 2.0.6 (passe 32) : apprentissage seul (mode attentif jamais armé, ou premier virage imposé fini) : une ligne à la fin.
 if not fl.on then
  if not learning then
   fl.learn=false
   U.log(e.log,now,'INFO',string.format('premier tour: %d point(s) de freinage appris en %.0f s (%d IA)',fl.count,fl.age,fl.learnArmed or 0),-1)
  end
  return
 end
 if not alive then
  fl.on=false
  U.log(e.log,now,'INFO',string.format('premier tour: fin du mode attentif apres %.0f s (%d IA : ligne franchie %d, peloton etire %d, delai %d, stands %d ; %d point(s) de freinage appris)',
   fl.age,fl.armed,fl.why.ligne,fl.why.etire,fl.why.delai,fl.why.stands,fl.count),-1)
 end
end
-- 2.0.8 (décision du pilote du 6 décembre, B1 ; relecture B : les points du premier tour ne viennent que des IA libres
-- au départ, au plus K.firstLapPoints, et rien si l'app est allumée après le feu vert ou si le joueur mène le premier
-- tour : la poussée de l'aspiration et le coup de pouce de niveau ne s'ouvraient jamais, ou duraient jusque dans un
-- freinage pas appris) : points de freinage de la session, appris pendant toute la course sur toutes les IA, mêmes règles
-- que le premier tour (IA libre devant qui freine elle-même depuis une vitesse de ligne droite), gardés seulement après un
-- vrai freinage (M.realBrake, creux de pédale de moins de K.firstLapReleaseHold s tolérés, comme au lancement) ; jamais
-- avant le départ (tour de formation, grille, feux), sous drapeau jaune de l'IA (neutralisation et drapeau rouge
-- compris), en évitement ni au calme ; fusionnés à
-- K.firstLapPointMerge m, au plus K.sessionBrakePoints ; jamais enregistrés, oubliés à la nouvelle session
-- (M.sessionReset). Lus seulement par M.nextGate (porte du coup de pouce et de la poussée) ; les autres règles lisent
-- toujours M.nextPoint.
local function sessionPoints(fl) local t=fl.sess; if not t then t={points={},count=0,from={},last={},ready=false}; fl.sess=t end return t end
function M.sessionReset(fl)
 local t=sessionPoints(fl)
 for j=t.count,1,-1 do t.points[j]=nil end
 for k in pairs(t.from) do t.from[k]=nil end
 for k in pairs(t.last) do t.last[k]=nil end
 t.count=0; t.ready=false
end
local function sessionAdd(t,spline,length)
 local merge=K.firstLapPointMerge/length
 for j=1,t.count do if abs(U.spline(t.points[j]-spline))<=merge then return end end
 if t.count<K.sessionBrakePoints then t.count=t.count+1; t.points[t.count]=spline end
end
function M.sessionLearn(e,frame,dt)
 if e.profile~='C' then return end
 local length=frame.length or 0
 if length<=0 then return end
 local t=sessionPoints(e.fl); local rows=e.perception.rows
 local inc=e.incidents
 -- Ni avant le départ, ni pendant le tour de formation de l'app, la formation de la grille ou les feux : rien appris, le
 -- tour complet se compte depuis le départ.
 if not frame.started or inc and (inc.formation or inc.standing=='grid' or inc.standing=='lights') then
  for i=1,frame.count do local s=e.states[i]; s.slPend=false; s.slBrakeWas=nil; t.from[i]=nil; t.last[i]=nil end
  return
 end
 for i=1,frame.count do
  local a=frame.cars[i]; local s=e.states[i]
  local braking=false
  if a.valid and a.control and not a.player and not a.safetyCar and not a.pit and not a.finished and a.splineValid and a.lapValid then
   -- Prêt quand une IA a fait un tour complet pendant l'apprentissage : avant, la porte garde les seuls points du
   -- premier tour (sans point : ni poussée ni coup de pouce, comme avant). Voiture reculée ou déplacée d'un coup (plus de
   -- K.sessionJump tour d'une image à l'autre) : son tour repart de là.
   -- 2.0.8-test2g (course du pilote du 6 décembre à Spa, test2f : « en attente d un tour complet » pendant 6 min ; le
   -- compteur de tours d'AC change à la ligne d'arrivée, la position sur la boucle à son propre départ : a.lap+a.spline
   -- sautait d'un tour à l'un des deux endroits et le tour repartait de zéro à chaque passage) : t.from[i] est la
   -- distance parcourue (en tours), cumulée de l'écart sur la boucle d'une image à l'autre (U.spline), jamais du compteur
   -- de tours ; recul de plus de K.sessionBack tour ou saut de plus de K.sessionJump tour en une image : repart de zéro.
   local last=t.last[i]
   if last then
    local d=U.spline(a.spline-last)
    if d<-K.sessionBack or d>K.sessionJump then t.from[i]=0
    elseif d>0 then t.from[i]=(t.from[i] or 0)+d; if t.from[i]>=1 then t.ready=true end end
   else t.from[i]=0 end
   t.last[i]=a.spline
   braking=M.braking(a,s)
   if s.slPend then braking,s.slPendOff=M.brakeHeld(braking,s.slPendOff,dt or 0) end
   if s.yellow or s.state=='AVOID' or s.state=='CALM' then s.slPend=false
   elseif braking and not s.slBrakeWas then
    if rows[i] and M.freePoint(a,rows[i]) then s.slPend=true; s.slPendSpline=a.spline; s.slPendKmh=a.kmh; s.slPendOff=0 end
   end
   if s.slPend then
    if M.realBrake(s.slPendKmh,a.kmh) then s.slPend=false; sessionAdd(t,s.slPendSpline,length)
    elseif not braking then s.slPend=false end
   end
  else s.slPend=false; t.from[i]=nil; t.last[i]=nil end
  s.slBrakeWas=braking
 end
end
-- Distance (m) jusqu'au prochain point de freinage connu, points de la session compris dès qu'une IA a fait un tour
-- complet pendant leur apprentissage ; math.huge sans point.
function M.nextGate(fl,a,length)
 local best=M.nextPoint(fl,a,length)
 local t=fl.sess
 if t and t.ready and t.count>0 and a.splineValid and length>0 then
  for j=1,t.count do local d=((t.points[j]-a.spline)%1)*length; if d<best then best=d end end
 end
 return best
end
return M
