-- 2.0.8.1 (demande du pilote du 9 décembre, « les glissades sont trop nombreuses » ; décision « anti-glissade en direct »,
-- case visible cochée) : anti-glissade des IA. Course de Spa app coupée (replay du 9 décembre, 22 IA, 898 km) : 1 539
-- dérives de plus de 4°, 14 tête-à-queue ; une dérive de 6 à 12° est la limite normale de la voiture (jamais touchée) ;
-- un tête-à-queue se reconnaît à une dérive d'au moins K.slideOnDeg qui grandit d'au moins K.slideRate °/s (10 sur 14,
-- contre 32 dérives ordinaires sur 620) et passe de 8 à 30° en 0,3 s environ. Alors, un court instant, l'IA reçoit
-- K.slideGrip fois son adhérence (CSP, setExtraAIGrip), tenue K.slideHold s depuis le dernier signe de dérive puis rendue
-- en K.slideFade s ; écrite à l'image même par l'applicateur (src/applier.lua). Jamais pour le joueur, aux stands, sous
-- K.slideMinKmh, une voiture déjà en tête-à-queue (K.slideSpinDeg), une téléportation, ni la voiture de sécurité.
-- Décisions pures : cmd.slideGrip (1 = rien) ; une ligne de journal par dérive, K.slideReport s après son début (angle
-- 0,2 s et 0,5 s après, pour mesurer l'effet en jeu).
local U=require('src/util')
local K=require('src/config').K
local M={}
-- 2.2.0 (le pilote, 23 décembre : « beaucoup de tête-à-queue, ça fait beaucoup d'incidents ») : dix courses, 84 glissades : 88 % rattrapées ;
-- 7 des 10 tête-à-queue suivent une touchette, de 0,7 à 2 s après (16 % de ratées après un contact, 7 % sans). (1) Voiture touchée depuis
-- moins de K.slideHitTime s : aide dès K.slideHitDeg et K.slideHitRate, adhérence K.slideHitGrip fois. (2) Aide commencée : tenue jusqu'à
-- K.slideKeepKmh (elle était coupée en pleine glissade sous K.slideMinKmh). Sans contact : rien ne change.
local function car() return {grip=nil,offAt=-math.huge,prev=0,rate=0,untilT=-math.huge,startAt=-math.huge,startDeg=0,startRate=0,startKmh=0,peak=0,at02=nil,at05=nil,reported=true} end
function M.new()
 local t={cars={},count=0,total=0}
 for i=1,K.maxCars do t.cars[i]=car() end
 return t
end
function M.reset(t)
 for i=1,K.maxCars do t.cars[i]=car() end
 t.count=0
end
function M.rebase(t,amount)
 for i=1,K.maxCars do local c=t.cars[i]; c.untilT=c.untilT-amount; c.startAt=c.startAt-amount; c.offAt=c.offAt-amount end
end
-- Facteur d'adhérence demandé à l'instant now (1 : rien).
function M.factor(c,now)
 local top=c.grip or K.slideGrip
 if now<c.untilT then return top end
 local x=(now-c.untilT)/K.slideFade
 if x<1 then return 1+(top-1)*(1-x) end
 return 1
end
-- contacts : instant du dernier contact de chaque voiture (e.lastContactAt), facultatif.
function M.step(t,frame,commands,now,dt,enabled,log,contacts)
 for i=1,frame.count do
  local a,cmd,c=frame.cars[i],commands[i],t.cars[i]
  local slip=U.number(a.slip,0,180,0)
  local raw=dt and dt>0 and (slip-c.prev)/dt or 0
  c.rate=a.teleport and 0 or U.ema(c.rate,raw,dt or 0,K.slideRateTau)
  c.prev=slip
  -- 2.2.0 (nuit du 23 au 24 décembre : sept courses à Monza, la plupart des tête-à-queue d'IA seules 0,5 à 1 s après leur retour en piste, vers
  -- 100 km/h : dehors, l'IA est rendue à AC, l'aide coupée ; au retour elle ne se déclenchait qu'à 20 ou 40 degrés) : pendant K.slideBackTime s
  -- après une sortie, adhérence K.slideBackGrip d'emblée (rendue en K.slideBackFade s) et mêmes seuils qu'après une touchette.
  if a.offtrack then c.offAt=now end
  local since=now-c.offAt; local back=since>=0 and since<=K.slideBackTime
  local ok=enabled and a.valid and a.control and not a.player and not a.pit and not a.teleport and not a.safetyCar and not a.finished
   and (a.kmh or 0)>=((back or now<c.untilT) and K.slideKeepKmh or K.slideMinKmh) and slip<K.slideSpinDeg
  local at=contacts and contacts[i]; local hit=back or at~=nil and now>=at and now-at<=K.slideHitTime
  if ok and slip>=(hit and K.slideHitDeg or K.slideOnDeg) and c.rate>=(hit and K.slideHitRate or K.slideRate) then
   if hit then c.grip=K.slideHitGrip elseif now>=c.untilT then c.grip=nil end
   if now>=c.untilT then
    t.count=t.count+1; t.total=t.total+1
    c.startAt=now; c.startDeg=slip; c.startRate=c.rate; c.startKmh=a.kmh or 0; c.peak=slip; c.at02=nil; c.at05=nil; c.reported=false
   end
   c.untilT=now+K.slideHold
  end
  if not ok then c.untilT=-math.huge end
  -- Mesure de l'effet (une ligne par dérive).
  if not c.reported then
   local age=now-c.startAt
   if age<=K.slideReport then c.peak=math.max(c.peak,slip) end
   if c.at02==nil and age>=0.2 then c.at02=slip end
   if c.at05==nil and age>=K.slideReport then c.at05=slip end
   if age>=K.slideReport then
    c.reported=true
    if log then U.log(log,now,'INFO',string.format('anti-glissade: %s derive %.0f deg a %.0f deg/s (%.0f km/h), %.0f deg 0,2 s apres, %.0f deg 0,5 s apres, max %.0f deg',
     a.name or '?',c.startDeg,c.startRate,c.startKmh,c.at02 or slip,c.at05 or slip,c.peak),i) end
   end
  end
  cmd.slideGrip=ok and M.factor(c,now) or 1
  if ok and back and not a.offtrack then cmd.slideGrip=math.max(cmd.slideGrip,1+(K.slideBackGrip-1)*math.min(1,(K.slideBackTime-since)/K.slideBackFade)) end
 end
end
return M
