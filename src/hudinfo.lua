-- Informations de l'overlay en jeu (Beta 1.25), décisions pures, aucun dessin : passage de la ligne (tour, dernier et
-- meilleur tour), ligne de session (position, tours ou temps restant, meilleur tour, carburant, arrêt obligatoire),
-- messages d'AC repris, récapitulatif de course du joueur (place au départ et à l'arrivée, meilleur tour comparé à
-- tout le plateau, dépassements en piste). Textes refaits seulement quand leur valeur affichée change.
local U=require('src/util')
local Progress=require('src/raceprogress')
local C=require('src/config')
local L=require('src/lang')
local Sanctions=require('src/sanctions')
local K=C.K
local M={}
-- Beta 1.63 (Random776, Overtake : récapitulatif « course finie » après un replay vu en pleine course) : pendant un
-- replay, rien n'est relevé (tour, arrivée, dépassements, sanctions) ; au retour, RK.settle s de stabilisation : tour
-- resynchronisé sans annonce, aucune arrivée retenue.
local RK={settle=2}
M.RK=RK
function M.new()
 return {session=-1,lap=-1,lapUntil=-math.huge,lapTitle='',lapDetail='',lapCode='',lapSerial=0,best=0,
  msgTitle='',msgDetail='',msgText='',msgIllegal=false,msgUntil=-math.huge,msgAt=-math.huge,msgCount=0,seen={},
  aiSerial=0,aiCode='',aiTitle='',aiShort='',aiLabel='',aiBlack=false,aiFallback='',aiUntil=-math.huge,aiAt=-math.huge,
  started=false,grid=0,finished=false,dnf=false,dq=false,final=0,passes=0,lost=0,rel={},at=-math.huge,cars=0,
  fieldBest=0,fieldBestName='',recap={},recapSerial=0,recapNew=false,strip={},stripCount=0,stripAt=-math.huge,stripKey='',corrected=0}
end
-- Relecture 1.52 : échéances décalées avec l'horloge de l'app (Engine.rebase), sinon figées près de 24 h.
function M.rebase(h,amount)
 for _,key in ipairs({'lapUntil','msgUntil','msgAt','aiUntil','aiAt','at','stripAt','settleUntil'}) do if U.finite(h[key]) then h[key]=h[key]-amount end end
end
-- Temps au tour « 2:01,456 » (séparateur décimal de la langue) ; 0 ou moins : aucun.
function M.lapTime(seconds)
 if not seconds or seconds<=0 then return '' end
 -- Relecture 2.0.4 (B7) : arrondi au millième avant la coupe en minutes (59,9996 s s'affichait « 0:60.000 »).
 seconds=math.floor(seconds*1000+0.5)/1000
 local m=math.floor(seconds/60); local s=seconds-m*60
 return (string.format('%d:%06.3f',m,s):gsub('%.',L.decimalMark))
end
-- Temps restant « 12:34 » (ou « 1:02:03 » au-delà d'une heure).
function M.clock(seconds)
 seconds=math.max(0,math.floor(seconds or 0))
 local h=math.floor(seconds/3600); local m=math.floor(seconds%3600/60); local s=seconds%60
 if h>0 then return string.format('%d:%02d:%02d',h,m,s) end
 return string.format('%d:%02d',m,s)
end
-- 2.2.0 (qualifications en jeu du 23 déc.) : le « meilleur tour » de CSP garde un tour qu'AC a annulé (coupe de piste) : c'est alors
-- le meilleur tour valide du joueur qui compte (0 : aucun).
local function best(h,a)
 local value=a.bestLap or 0
 if h.voidBest and math.abs(value-h.voidBest)<1e-3 then return h.validBest or 0 end
 return value
end
M.best=best
local function reset(h,session)
 h.session=session; h.lap=-1; h.lapUntil=-math.huge; h.best=0; h.seen={}; h.msgUntil=-math.huge; h.aiUntil=-math.huge
 h.started=false; h.grid=0; h.finished=false; h.dnf=false; h.dq=false; h.final=0; h.passes=0; h.lost=0; h.rel={}; h.done={}; h.online=false
 h.validBest=0; h.voidBest=nil
 h.fieldBest=0; h.fieldBestName=''; h.recap={}; h.recapNew=false; h.stripKey=''; h.corrected=0; h.trackLimits=nil; h.tyreResult=''
end
-- Beta 1.59 (course du 10 novembre, relancée : second « fin de course » faux, P15 / départ P1 gardés, publiés au pont) :
-- même course relancée par AC (même indice de session, src/engine.lua : départ retombé) : état de course de l'overlay
-- remis à zéro, comme à une nouvelle session.
function M.restart(h) reset(h,h.session) end
-- Message d'AC (ac.onMessage) : affiché sur la ligne de session pendant sa durée (bornée) ; renvoie vrai la première
-- fois qu'un titre apparaît dans la session (journal).
function M.message(h,title,description,kind,time,now)
 title=type(title)=='string' and title:gsub('%s*:%s*$','') or ''; -- « Replay enregistré : » : jamais de deux-points orphelin
 description=type(description)=='string' and description or ''
 if title=='' and description=='' then h.msgUntil=-math.huge; return false end
 h.msgTitle=title; h.msgDetail=description; h.msgIllegal=kind=='illegal'
 -- 2.2.0 (image du 22 décembre : « Formation lap · Formation lap: keep your grid place ») : titre pas répété quand le texte
 -- commence déjà par lui (mot entier).
 local repeated=title~='' and #description>#title and description:sub(1,#title):lower()==title:lower() and not description:sub(#title+1,#title+1):find('[%w\128-\255]')
 h.msgText=repeated and description or title~='' and description~='' and title..' · '..description or title~='' and title or description
 h.msgUntil=now+U.clamp(tonumber(time) or K.hudMessageTime,K.hudMessageMin,K.hudMessageMax); h.msgAt=now
 h.msgCount=math.min(K.counterMax,h.msgCount+1)
 local key=title~='' and title or description
 if h.seen[key] then return false end
 h.seen[key]=true; return true
end
-- AI flood de CSP réglé par l'app (Beta 1.26) : annonce sur la ligne de session.
function M.flood(h,decision,count,range,now)
 local text=decision=='off' and string.format(L.floodOff,count) or decision=='on' and string.format(L.floodOn,count,range) or L.floodRestored
 M.message(h,L.floodTitle,text,nil,K.hudMessageMax,now)
end
-- Dépassements en piste du joueur : progression (tour et position sur le tour) de chaque voiture du même tour à moins
-- de K.recapPassGap m ; un changement d'ordre entre deux relevés proches compte. Stands, saut de position (dépannage),
-- voiture lapée et voiture de sécurité : jamais.
local function passes(h,frame)
 local a=frame.cars[frame.player]
 local mine=Progress.distance(a)
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=frame.player then
   local d=nil
   if b.valid and b.splineValid and not b.pit and not b.safetyCar and not b.teleport and not a.pit and not a.teleport then
    local rel=Progress.distance(b)-mine
    if math.abs(rel)<0.5 and math.abs(rel)*frame.length<=K.recapPassGap then d=rel end
   end
   local before=h.rel[j]
   if d and before then
    if before>0 and d<0 then h.passes=h.passes+1 elseif before<0 and d>0 then h.lost=h.lost+1 end
   end
   h.rel[j]=d
  end
 end
end
-- Récapitulatif (lignes prêtes à afficher et à noter au journal) : félicitations selon la place, places gagnées ou
-- perdues depuis le départ, meilleur tour, dépassements et tours.
-- 2.0.7 (K.recapNoSafetyCar, course du pilote du 3 décembre : « Arrivée P23 sur 22 ») : place du joueur sans la voiture
-- de sécurité classée devant lui (le total des voitures ne la compte pas).
local function placeOf(frame,a)
 local p=a.position or 0
 if K.recapNoSafetyCar and p>0 then
  for i=1,frame.count do local b=frame.cars[i]; if b.valid and b.safetyCar and (b.position or 0)>0 and b.position<a.position then p=p-1 end end
 end
 return p
end
local function recap(h,a)
 local lines=h.recap; for k=#lines,1,-1 do lines[k]=nil end
 local place=h.final
 local cheer=h.dq and L.recapCheer.dq or h.dnf and L.recapCheer.dnf or place==1 and L.recapCheer.win or place==2 and L.recapCheer.second
  or place==3 and L.recapCheer.third or place>0 and place<=5 and L.recapCheer.top5 or place>0 and place<=10 and L.recapCheer.top10 or L.recapCheer.other
 lines[1]=cheer
 local gained=h.grid>0 and place>0 and h.grid-place or 0
 local change=gained>0 and string.format(gained>1 and L.recapGained or L.recapGainedOne,gained) or gained<0 and string.format(-gained>1 and L.recapLost or L.recapLostOne,-gained) or L.recapKept
 lines[2]=place>0 and string.format(L.recapPlace,place,math.max(h.cars,place),h.grid>0 and h.grid or place,change) or L.recapNoPlace
 local best=best(h,a)
 if best<=0 then lines[3]=L.recapNoLap
 elseif h.fieldBest<=0 or best<=h.fieldBest+1e-4 then lines[3]=string.format(L.recapFastest,M.lapTime(best))
 else lines[3]=string.format(L.recapBest,M.lapTime(best),M.lapTime(h.fieldBest),h.fieldBestName) end
 lines[4]=string.format(L.recapStats,h.passes,h.lost,math.max(0,a.lap))
 -- Beta 1.42 : place corrigée par les pénalités de temps des IA (classement de l'app ; celui d'AC ne change pas).
 if h.corrected>0 and h.corrected~=place and not h.dq and not h.dnf and not h.online then lines[5]=string.format(L.sanctionTexts.classification,'P'..h.corrected) end

 if h.tyreResult=='dq' then lines[1]=L.qTyreDQ
 elseif h.tyreResult=='review' then lines[#lines+1]=L.qTyreReview end
 -- Beta 1.56 : vos limites de piste gérées par l'app (avertissements et temps ajouté), seulement s'il y en a eu.
 if h.trackLimits then lines[#lines+1]=h.trackLimits end
 h.recapSerial=h.recapSerial+1; h.recapNew=true
end
-- Ligne de session : éléments {label, valeur, alerte}, refaits au plus toutes les K.hudStripPeriod s.
-- best (Beta 1.38) : valeur en violet (meilleur tour).
local function item(h,label,value,warn,best)
 h.stripCount=h.stripCount+1; local it=h.strip[h.stripCount]
 if not it then it={}; h.strip[h.stripCount]=it end
 it.label=label; it.value=value; it.warn=warn==true; it.best=best==true
end
local function strip(h,frame,e,a)
 h.stripCount=0
 local q=e.profile=='Q' and e.runs and e.runs.schedule
 if q and q.active and q.heat then
  local r=q.player
  item(h,q.interval and L.qBreak or q.heat.label,M.clock(math.ceil(q.left or 0)))
  if r then
   local wait=r.out or not r.inGroup or q.interval
   local status=r.out and L.qEliminated or r.finishLap and L.qFinish or wait and L.qStandby or L.qTimed
   item(h,status,r.best>0 and r.rank>0 and ('P'..r.rank) or '—',wait)
   if r.best>0 then item(h,L.qTime,M.lapTime(r.best),false,true) end
  end
  return
 end
 -- Beta 1.48 : place de l'ordre figé au drapeau rouge tant que la reprise dure.
 local rank=e.incidents and e.incidents.restartRank or 0
 if rank>0 then item(h,L.hudPosition,string.format('%d/%d',rank,h.cars))
 -- 2.0.7.1 (décision du pilote du 5 décembre) : place sans la voiture de sécurité classée devant, comme le récapitulatif.
 elseif a.position>0 then item(h,L.hudPosition,string.format('%d/%d',placeOf(frame,a),h.cars)) end
 local race=e.profile=='C'
 if race and frame.sessionLaps>0 and not frame.timedRace then
  item(h,L.hudLap,string.format('%d/%d',math.min(math.max(1,a.lap+1),frame.sessionLaps),frame.sessionLaps))
 elseif frame.left>0 then item(h,L.hudLeft,M.clock(frame.left)) end
 if best(h,a)>0 then item(h,L.hudBest,M.lapTime(best(h,a)),false,true) end
 -- Relecture 1.52 : arrêt levé (F1, course devenue mouillée) : plus affiché.
 if race and e.run.mandatoryStops>0 and e.pits.cars[frame.player] and not e.pits.waived then
  local done=math.min(e.pits.cars[frame.player].windowStops,e.run.mandatoryStops)
  local pc=e.pits.cars[frame.player]
  if e.pits.tyreRule then
   if e.run.monacoSets then item(h,L.qSets,string.format('%d/3',1+math.min(2,pc.setVisits or 0)),(pc.setVisits or 0)<2) end
   if not pc.wetUsed and not pc.noSecondDry then item(h,L.qDry,string.format('%d/2',math.min(2,pc.usedCount or 0)),(pc.usedCount or 0)<2) end
  else item(h,L.hudStops,string.format('%d/%d',done,e.run.mandatoryStops),done<e.run.mandatoryStops and e.pits.state=='open') end
 end
 if (a.fuelPerLap or 0)>0 and (a.fuel or -1)>=0 then
  local laps=a.fuel/a.fuelPerLap
  item(h,L.hudFuel,(string.format(L.hudFuelLaps,laps):gsub('%.',L.decimalMark)),laps<K.hudFuelWarn)
 end
end
function M.update(h,frame,e,now)
 if frame.replay then h.replay=true; return end
 if h.replay then h.replay=false; h.settleUntil=now+RK.settle end
 local settling=h.settleUntil~=nil and now<h.settleUntil
 if frame.session~=h.session then reset(h,frame.session) end
 -- Beta 1.42 : arrivées et classement corrigé des sanctions des IA, même course finie (moteur arrêté).
 if e.sanctions and not settling then Sanctions.watch(e.sanctions,frame,e,now) end
 -- Beta 1.43 (maquette) : annonce de sanction d'une IA, en panneau dédié de l'overlay pendant K.hudMessageTime s ;
 -- seulement si l'overlay reprend les messages d'AC (sinon AC l'affiche lui-même, comme avant).
 local s=e.sanctions
 if s and s.aiSerial~=h.aiSerial then
  h.aiSerial=s.aiSerial
  if e.g and e.g.overlayMessages then
   h.aiCode=s.aiCode; h.aiTitle=s.aiTitle; h.aiShort=s.aiShort; h.aiLabel=s.aiLabel; h.aiBlack=s.aiBlack; h.aiFallback=s.aiFallback
   h.aiUntil=now+K.hudMessageTime; h.aiAt=now
  end
 end
 if frame.player<=0 then h.stripCount=0; return end
 local a=frame.cars[frame.player]
 -- Relecture : place corrigée du joueur suivie après son arrivée (les IA arrivées ensuite peuvent la changer).
 -- Beta 1.59 : seulement la course en cours finie (après une remise à zéro, plus de récapitulatif refait à vide).
 if h.finished and h.recapSerial>0 and e.sanctions then local pos=Sanctions.position(e.sanctions,frame.player); if pos~=h.corrected then h.corrected=pos; recap(h,a) end end
 if not a.valid then return end
 local cars=0; for i=1,frame.count do local b=frame.cars[i]; if b.valid and not b.safetyCar then cars=cars+1 end end
 h.cars=cars
 -- Passage de la ligne : tour suivant, dernier tour (et nouveau meilleur tour) pendant quelques secondes.
 local race=e.profile=='C'
 if h.lap>=0 and a.lap>h.lap and not a.finished and frame.started and not settling then
  local laps=race and frame.sessionLaps>0 and not frame.timedRace and frame.sessionLaps or 0
  local shown=a.lap+1
  h.lapTitle=laps>0 and string.format(L.hudLapTitle,math.min(shown,laps),laps) or string.format(L.hudLapOpen,shown)
  h.lapCode=tostring(laps>0 and math.min(shown,laps) or shown)
  local last=a.lastLap or 0
  -- Mesuré en jeu : en pilote automatique, AC marque « coupé » chaque tour de la voiture du joueur, même propre ; en course, un tour
  -- coupé garde son temps. Annulé donc seulement hors course, joueur au volant.
  local void=last>0 and a.lastLapValid==false and not race and a.autopilot~=true
  if void and math.abs((a.bestLap or 0)-last)<1e-3 then h.voidBest=a.bestLap
  elseif not void and last>0 and ((h.validBest or 0)<=0 or last<h.validBest) then h.validBest=last end
  local top=best(h,a)
  local record=not void and top>0 and (h.best<=0 or top<h.best-1e-4) and math.abs(top-last)<1e-3
  -- 2.2.0 (photo en jeu) : au dernier tour, « TOUR 10/10 » au-dessus de « Dernier tour 1:33,958 » (le tour d'avant) prêtait à confusion.
  local final=laps>0 and shown>=laps; if final then h.lapTitle=L.hudLapFinal end
  h.lapDetail=void and string.format(final and L.hudPrevVoid or L.hudLapVoid,M.lapTime(last)) or last>0 and string.format(record and (final and L.hudPrevRecord or L.hudLapRecord) or final and L.hudPrevDetail or L.hudLapDetail,M.lapTime(last),M.lapTime(top)) or L.hudLapNoTime
  -- Beta 1.38 : nouveau meilleur tour, consigne en violet dans l'overlay.
  h.lapRecord=last>0 and record==true
  h.lapUntil=now+K.hudLapTime; h.lapSerial=h.lapSerial+1
 end
 h.lap=a.lap
 if best(h,a)>0 then h.best=best(h,a) end
 -- Récapitulatif de course : place au premier feu vert de la session (une relance après drapeau rouge ne la change pas).
 if race then
  -- Beta 1.59 : jamais sur une image encore marquée finie (course précédente lue au moment de la relance).
  if not h.started and not settling and frame.started and not frame.finished and not a.finished and a.position>0 then h.started=true; h.grid=placeOf(frame,a) end
  -- 2.2.0 (MaxFrames, 24 décembre : course en ligne à quatre, rejointe déjà partie, arrivé 4e à un tour, félicité pour un podium) : en ligne, une voiture
  -- arrivée puis partie du serveur n'est plus au classement : voitures arrivées avant le joueur gardées (h.done : leurs tours), comptées devant lui.
  if frame.online and h.started and not h.finished and not settling then
   h.online=true
   for i=1,frame.count do local b=frame.cars[i]; if i~=frame.player and b.valid and b.finished and not h.done[i] then h.done[i]=b.lap or 0 end end
  end
  if h.started and not h.finished and not settling then
   if now>=h.at then h.at=now+K.recapPeriod; if frame.length>0 then passes(h,frame) end end
   if a.finished or frame.finished then
    h.tyreResult=e.sanctions and e.sanctions.cars[frame.player].tyreResult or ''
    h.finished=true; h.dnf=not a.finished; h.dq=e.penalties.disqualified==true or h.tyreResult=='dq'; h.final=placeOf(frame,a)
    if h.online then local n=1; for _,laps in pairs(h.done) do if laps>=(a.lap or 0) then n=n+1 end end; h.final=math.max(h.final,n) end
    h.fieldBest=0; h.fieldBestName=''
    for i=1,frame.count do
     local b=frame.cars[i]
     if b.valid and not b.safetyCar and (b.bestLap or 0)>0 and (h.fieldBest<=0 or b.bestLap<h.fieldBest) then h.fieldBest=b.bestLap; h.fieldBestName=b.name~='' and b.name or b.id end
    end
    h.corrected=e.sanctions and Sanctions.position(e.sanctions,frame.player) or 0
    h.trackLimits=e.sanctions and Sanctions.playerSummary(e.sanctions,frame.player) or nil
    recap(h,a)
   end
  end
 end
 if now>=h.stripAt then h.stripAt=now+K.hudStripPeriod; strip(h,frame,e,a) end
end
return M
