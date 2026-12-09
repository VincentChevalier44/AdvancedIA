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
local function car() return {prev=0,rate=0,untilT=-math.huge,startAt=-math.huge,startDeg=0,startRate=0,startKmh=0,peak=0,at02=nil,at05=nil,reported=true} end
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
 for i=1,K.maxCars do local c=t.cars[i]; c.untilT=c.untilT-amount; c.startAt=c.startAt-amount end
end
-- Facteur d'adhérence demandé à l'instant now (1 : rien).
function M.factor(c,now)
 if now<c.untilT then return K.slideGrip end
 local x=(now-c.untilT)/K.slideFade
 if x<1 then return 1+(K.slideGrip-1)*(1-x) end
 return 1
end
function M.step(t,frame,commands,now,dt,enabled,log)
 for i=1,frame.count do
  local a,cmd,c=frame.cars[i],commands[i],t.cars[i]
  local slip=U.number(a.slip,0,180,0)
  local raw=dt and dt>0 and (slip-c.prev)/dt or 0
  c.rate=a.teleport and 0 or U.ema(c.rate,raw,dt or 0,K.slideRateTau)
  c.prev=slip
  local ok=enabled and a.valid and a.control and not a.player and not a.pit and not a.teleport and not a.safetyCar and not a.finished
   and (a.kmh or 0)>=K.slideMinKmh and slip<K.slideSpinDeg
  if ok and slip>=K.slideOnDeg and c.rate>=K.slideRate then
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
 end
end
return M
