-- Beta 1.59 (décision du pilote, réglage damagePit, section Accidents, coupé par défaut) : arrêt aux stands pour dégâts,
-- en course, essais et qualifications. Avant, une IA endommagée qui roulait encore près de son allure n'était jamais
-- appelée : ses dégâts n'étaient même pas lus au-dessus de 25 km/h (src/snapshot.lua). Réglage allumé, ils sont lus en
-- roulant, une IA par image (a.damageScan), au plus toutes les K.damagePitScanPeriod s par IA. Champs de CSP lus :
-- damage[] (carrosserie, km/h d'impact), suspensionDamage[] (0 à 1), gearboxDamage (0 à 1), engineLifeLeft (1000 neuf).
-- Appel quand un seuil est dépassé pendant K.damagePitConfirm s : jamais sous drapeau rouge ; jamais sous drapeau jaune,
-- neutralisation ou stands fermés, sauf voiture dangereuse (suspension) ; la boîte n'appelle pas, elle est
-- seulement écrite au journal (décision de la 1.59) ; en course, jamais dans les
-- K.damagePitMinLapsLeft derniers tours ; dans la limite d'appels partagée (compté comme cmd.slowCalled par
-- src/pits.lua et src/strategy.lua). Réparée à son emplacement : en course, même sans réparations réglementaires ;
-- hors course, par la réparation des IA endommagées à leur emplacement (src/engine.lua). Un appel par épisode ; après
-- un passage aux stands, appelée de nouveau seulement si les dégâts ont encore augmenté.
local C=require('src/config')
local K=C.K
local U=require('src/util')
local Pitloss=require('src/pitloss')
local M={}
local function fresh(c,id)
 c.id=id; c.body=0; c.susp=0; c.gear=0; c.engine=K.engineLifeNew; c.scanAt=-math.huge; c.overSince=nil
 c.asked=false; c.visited=false; c.base=nil; c.waitLogged=false
 c.lapSeen=nil; c.lapDirty=false; c.refLap=nil; c.slowLaps=0; c.slowLoss=0 -- 2.1.0 : perte au tour
 c.lapClean=false; c.lapTime=0; c.lapRatio=1; c.lapAt=nil; c.hurtSeen=false; c.best=nil; c.refQ=nil; c.fieldPrev=nil
 c.q1=nil; c.q2=nil; c.q3=nil; c.fieldIntact=nil; c.refAt=nil; c.pitAt=nil
end
-- 2.0.8-test2h12 (courses du pilote des 6 et 7 décembre : 7 moteurs d'IA cassés à Madrid, 5 à Monaco, aucun sur les
-- circuits ouverts ; au replay, ni voiture ni mur touché au moment de la casse ; décision du pilote du 7 décembre :
-- diagnostic d'abord) : chaque baisse de la vie du moteur d'une IA d'au moins K.engineDiagStep depuis la dernière ligne
-- est écrite au journal (au plus une ligne toutes les K.engineDiagGap s par voiture, toujours la casse) avec la vitesse,
-- le rapport, le régime, le plus haut régime des K.engineDiagWindow dernières secondes, le limiteur (0 : inconnu), les
-- pédales et la position sur la piste. Une vie qui remonte (réparation, nouvelle séance) devient la nouvelle référence.
-- Journal seulement : rien n'est commandé.
function M.engineDiag(e,frame,now)
 local g=e.engineDiag
 local gen=e.raceGen or 0
 if not g or g.session~=frame.session or g.gen~=gen then g={session=frame.session,gen=gen,cars={}}; e.engineDiag=g end
 for i=1,frame.count do
  local a=frame.cars[i]
  local id=a.identity or a.id
  local c=g.cars[i]
  if not c or c.id~=id then c={id=id,logged=nil,at=-math.huge,peak=0,peakAt=-math.huge}; g.cars[i]=c end
  local life=a.engineLeft or -1
  if a.valid and a.control and not a.player and not a.safetyCar and life>=0 then
   local rpm=a.rpm or 0
   if rpm>=c.peak or now-c.peakAt>K.engineDiagWindow then c.peak=rpm; c.peakAt=now end
   if c.logged==nil or life>c.logged then c.logged=life
   elseif c.logged-life>=K.engineDiagStep and (now-c.at>=K.engineDiagGap or life<=K.brokenEngine and c.logged>K.brokenEngine) then
    U.log(e.log,now,'INFO',string.format('moteur IA: %s vie %.0f -> %.0f (%.0f km/h, rapport %d, regime %.0f tr/min, max %.0f sur %.0f s, limiteur %.0f, gaz %.2f, frein %.2f, %.0f m)',
     a.name,c.logged,life,a.kmh or 0,a.gear or 0,rpm,c.peak,K.engineDiagWindow,a.rpmLimiter or 0,a.gas or 0,a.brake or 0,(a.spline or 0)*(frame.length or 0)),i)
    c.logged=life; c.at=now
   end
  end
 end
end
-- 2.1.0 (tours 2 à 4 de la relecture) : état du peloton pour l'arrêt de réparation, au passage de la ligne de la voiture
-- i : médiane, sur les autres voitures intactes qui roulent encore (ni stands, ni arrivée), de leur dernier tour propre
-- et lancé rapporté à leur propre meilleur tour (c.lapRatio : 1 = à son meilleur ; 1,07 sous la pluie), si ce tour date
-- d'au plus K.repairFieldAge fois sa durée. Chaque voiture n'est comparée qu'à elle-même : la médiane ne dépend ni de
-- qui est dans le peloton (une voiture lente qui rentre aux stands), ni des tours du départ arrêté (jamais comptés).
-- Tour 5 de la relecture : cls : en multi-classe, seulement les voitures de sa classe (la pluie ne coûte pas le même
-- pourcentage à toutes les classes) ; since : jamais une voiture passée aux stands depuis cet instant (pneus neufs :
-- l'usure n'est commune au peloton que dans le même relais). Moins de K.repairFieldMin voitures : nil (jamais jugé
-- sans peloton). Appelée seulement à un passage de ligne ; aucune table créée (d.fieldBuf réutilisé).
function M.fieldRatio(d,frame,states,i,cls,since,now)
 local buf=d.fieldBuf; if not buf then buf={}; d.fieldBuf=buf end
 local n=0
 for j=1,frame.count do
  local c=d.cars[j]; local b=frame.cars[j]
  if j~=i and c and c.lapClean and (c.lapTime or 0)>0 and not b.pit and not b.finished and now-(c.lapAt or -math.huge)<=K.repairFieldAge*c.lapTime
   and (cls==nil or states[j].class==cls) and (since==nil or (c.pitAt or -math.huge)<=since) then n=n+1; buf[n]=c.lapRatio end
 end
 for k=#buf,n+1,-1 do buf[k]=nil end
 if n<K.repairFieldMin then return nil end
 table.sort(buf)
 return n%2==1 and buf[(n+1)/2] or (buf[n/2]+buf[n/2+1])*0.5
end
-- L'arrêt de réparation se rembourse-t-il ? Perte au tour x tours à courir après l'arrêt (tours restants moins celui de
-- l'arrêt) au-dessus de la perte d'un arrêt (apprise, sinon K.endPitLossFallback) plus la réparation (comme
-- Pits.repairTime, moteur compris) ; tours restants inconnus : oui.
function M.repairWorth(e,c,race)
 local left=race and e.race and e.race.lapsLeft or -1
 if left<0 then return true end
 local stop=e.pitloss and e.pitloss.known and Pitloss.loss(e.pitloss,c.refLap or 0) or K.endPitLossFallback
 local repair=math.min(K.repairMax,K.repairBase+c.body*K.repairBodyRate+c.susp*K.repairSuspensionRate+(K.engineLifeNew-c.engine)/K.engineLifeNew*K.repairEngineTime)
 return c.slowLoss*math.max(0,left-1)>stop+repair
end
function M.step(e,frame,now,red)
 local p=e.run
 local on=p.damagePit and p.section_accidents and not C.solo(e.profile) and frame.started==true
 local d=e.damagePit
 if not on then
  -- Réglage coupé : aucune lecture en roulant, aucun appel (rien n'est touché tant qu'il n'a jamais servi).
  if d and d.any then for i=1,frame.count do frame.cars[i].damageScan=false; e.commands[i].damageCalled=false end; d.any=false end
  return
 end
 -- Relecture 1.59 : remis à zéro aussi quand la même séance redémarre (e.raceGen, src/engine.lua).
 local gen=e.raceGen or 0
 if not d or d.session~=frame.session or d.gen~=gen then d={session=frame.session,gen=gen,cars={},next=1,any=false}; e.damagePit=d end
 d.any=true
 local race=e.profile=='C'
 -- Appels déjà en cours hors de la voie des stands (règles, stratégie, sanctions, IA lente) : limite partagée.
 local requested=0
 for i=1,frame.count do
  local a=frame.cars[i]; local cmd=e.commands[i]
  -- Relecture 1.59 : appels pour dégâts encore en cours comptés (leurs drapeaux viennent d'être remis à zéro).
  if not a.pit and not (e.pits and e.pits.cars[i].requestIgnored) and (cmd.rulePit or cmd.stratCalled or cmd.sanCalled or cmd.slowCalled or (d.cars[i] and d.cars[i].asked)) then requested=requested+1 end
 end
 for i=1,frame.count do
  local a=frame.cars[i]; local cmd=e.commands[i]
  cmd.damageCalled=false
  local id=a.identity or a.id
  local c=d.cars[i]
  if not c then c={}; fresh(c,id); d.cars[i]=c elseif c.id~=id then fresh(c,id) end
  -- Dégâts lus à cette image (lecture en roulant demandée à l'image précédente, à l'emplacement, à basse vitesse).
  if a.damageScan or a.inPitBox or (a.kmh or 0)<K.damageReadSpeed or a.watchDamage then
   c.body=a.damageBody or 0; c.susp=a.damageSuspension or 0; c.gear=a.damageGearbox or 0; c.engine=a.engineLife or K.engineLifeNew
  end
  a.damageScan=false
  if a.valid and a.control and not a.player and not a.finished and not a.safetyCar then
   -- Relecture 1.59 : à l'emplacement pour une autre raison avec des dégâts au-delà d'un seuil : réparée aussi (sinon
   -- rappelée aussitôt). La boîte de vitesses n'a pas de réparation (journal seulement).
   -- 2.1.0 (cahier des charges du 14 décembre, axe 5 ; relecture du même jour : ici et non dans la stratégie, où les
   -- dégâts ne sont pas lus en roulant) : arrêt de réparation pour des dégâts sous les seuils qui coûtent du temps. En
   -- course, dégâts d'au moins K.repairLossBody km/h d'impact ou K.repairLossSuspension. Seuls les tours propres et
   -- lancés comptent (ni neutralisation, ni drapeau rouge, ni tour de formation, ni zone jaune, ni stands ; jamais le
   -- tour du départ, K.repairRefMinLap), pour elle comme pour le peloton. Intacte : son meilleur tour (c.best) et sa
   -- forme rapportée à celle du peloton au même instant (son tour / son meilleur, divisé par M.fieldRatio ; c.refQ :
   -- médiane de trois tours pris peloton stable ; oubliée dès qu'elle passe aux stands). Endommagée : le tour de l'accident n'est pas compté ; ensuite, tour dû = son meilleur x c.refQ x
   -- état du peloton du moment ; perte = tour - tour dû, comptée si elle atteint K.repairLoss s et K.repairLossShare du
   -- tour dû, et si le peloton est stable (état qui n'a pas bougé de plus de K.repairFieldStable depuis son passage
   -- d'avant : les tours du peloton ont jusqu'à un tour d'âge, une averse qui arrive ferait une fausse perte) ;
   -- K.repairLaps tours de suite : appel, s'il se rembourse avant l'arrivée (M.repairWorth). La pluie, l'usure et le
   -- carburant, communs à tout le peloton, ne comptent donc ni pour ni contre elle. Sans peloton ou sans référence :
   -- jamais jugée. Mêmes gardes et même appel que les seuils (drapeaux, derniers tours, limite d'appels, un par épisode).
   -- Livré éteint (K.repairStop, décision du pilote du 14 décembre) : cas d'appel à tort encore trouvés au tour 6 de la
   -- relecture, à reprendre avant de l'allumer : voitures rentrées aux stands juste avant la référence (since = instant
   -- du dernier des trois tours, pas du plus ancien) ; nouveau meilleur tour flatté (rapports relatifs à l'ancien
   -- meilleur) ; rapports d'avant une neutralisation gardés dans la médiane ; peloton de toutes classes quand le
   -- multi-classe est coupé (pluie qui coûte des pourcentages différents) ; classe de trois voitures ou moins : jamais jugé.
   -- Vérifiés après la livraison éteinte (tests du câblage, tests/review210wb.lua) : nouveau meilleur tour flatté (le tour dû
   -- descend de l'écart) ; stratégies mélangées (des voitures du peloton déjà en pneus neufs avant la référence, les
   -- autres rentrent ensuite : la médiane bascule) ; classes reconnues après la référence. Piste : comparaison appariée
   -- (chaque voiture du peloton restée en piste rapportée à son propre tour au moment de la référence ; la voiture jugée
   -- en secondes, médiane de ses trois derniers tours intacts, sans c.best ; référence oubliée si sa classe change).
   if K.repairStop and race then
    if e.incidents.neutral or e.incidents.red or e.incidents.formation or a.pit or e.states[i].yellow then c.lapDirty=true end
    -- Tour 5 : passage aux stands daté (c.pitAt) ; le sien efface sa référence (pneus neufs : plus comparable).
    if a.pit then c.pitAt=now; c.refQ=nil; c.q1=nil; c.q2=nil; c.q3=nil; c.fieldIntact=nil end
    if c.lapSeen~=(a.lap or 0) then
     local first=c.lapSeen==nil; c.lapSeen=a.lap or 0
     local last=a.lastLap or 0
     local hurt=c.body>=K.repairLossBody or c.susp>=K.repairLossSuspension
     local flying=not first and not c.lapDirty and last>0 and c.lapSeen>=K.repairRefMinLap
     if flying and not hurt and (not c.best or last<c.best) then c.best=last end
     c.lapClean=flying and not hurt; c.lapAt=now
     if c.lapClean then c.lapTime=last; c.lapRatio=last/c.best end
     local cls=p.multiClass and e.states[i].class or nil
     local field=flying and M.fieldRatio(d,frame,e.states,i,cls,hurt and c.refAt or nil,now) or nil
     if not hurt then
      c.hurtSeen=false; c.slowLaps=0; c.fieldPrev=nil
      -- Tour 5 : référence prise seulement quand le peloton est stable d'un passage à l'autre (jamais pendant que la
      -- piste change), et sur la médiane de ses trois derniers tours intacts (un tour flatté par une aspiration ou deux
      -- voitures du peloton en difficulté ne la déplacent pas) ; moins de trois : pas de référence.
      if flying and field then
       if c.fieldIntact~=nil and math.abs(field-c.fieldIntact)<=K.repairFieldStable then
        c.q3=c.q2; c.q2=c.q1; c.q1=c.lapRatio/field
        if c.q3 then local x,y,z=c.q1,c.q2,c.q3; c.refQ=math.max(math.min(x,y),math.min(math.max(x,y),z)); c.refLap=last; c.refAt=now end
       end
       c.fieldIntact=field
      else c.fieldIntact=nil end
     elseif not c.hurtSeen then c.hurtSeen=true; c.slowLaps=0; c.fieldPrev=field -- premier passage de la ligne avec ces dégâts : tour de l'accident
     elseif not flying or not field or not c.refQ then c.slowLaps=0; c.fieldPrev=field
     else
      local steady=c.fieldPrev~=nil and math.abs(field-c.fieldPrev)<=K.repairFieldStable
      c.fieldPrev=field
      local due=c.best*c.refQ*field
      local loss=last-due
      if steady and loss>=math.max(K.repairLoss,K.repairLossShare*due) then c.slowLaps=c.slowLaps+1; c.slowLoss=loss else c.slowLaps=0 end
     end
     c.lapDirty=false
    end
   else c.slowLaps=0 end
   local lossy=c.slowLaps>=K.repairLaps and M.repairWorth(e,c,race)
   local damaged=c.body>=K.damagePitBody or c.susp>=K.damagePitSuspension or c.engine<=K.damagePitEngine or lossy
   if a.inPitBox and (c.asked or damaged) then c.asked=false; c.visited=true; c.overSince=nil end
   -- Sortie de la voie après l'appel : dégâts relevés à l'emplacement (après réparation) gardés comme référence.
   if c.visited and not a.pit then c.visited=false; c.base={body=c.body,susp=c.susp,gear=c.gear,engine=c.engine} end
   if race and c.visited and a.inPitBox then cmd.pitRepair=true end
   if not a.pit then
    local over=damaged
    local b=c.base
    if over and b then
     over=c.body-b.body>=K.damagePitRegrowBody or c.susp-b.susp>=K.damagePitRegrowSuspension or b.engine-c.engine>=K.damagePitRegrowEngine
    end
    if over then c.overSince=c.overSince or now else c.overSince=nil; c.waitLogged=false end
    local unsafe=c.susp>=K.damagePitUnsafe
    local lapsOk=not race or (e.race.lapsLeft or -1)<0 or e.race.lapsLeft>=K.damagePitMinLapsLeft
    local held=c.overSince~=nil and now-c.overSince>=K.damagePitConfirm
    local busy=cmd.rulePit or cmd.stratCalled or cmd.sanCalled or cmd.slowCalled or cmd.recover or cmd.penaltyPass
    if held and lapsOk and not c.asked and not red and not busy then
     local flagged=e.incidents.neutral or e.incidents.pitsClosed or e.states[i].yellow
     if flagged and not unsafe then
      if not c.waitLogged then c.waitLogged=true; U.log(e.log,now,'INFO',string.format('degats: %s attend la fin du drapeau pour rentrer',a.name),i) end
     elseif requested<K.pitConcurrent then
      c.asked=true; requested=requested+1
      if lossy then d.lossCalls=(d.lossCalls or 0)+1; U.log(e.log,now,'INFO',string.format('degats: %s perd %.1f s au tour depuis %d tours, arret de reparation',a.name,c.slowLoss,c.slowLaps),i) end
      U.log(e.log,now,'INFO',string.format('degats: %s appelee aux stands (carrosserie %.0f km/h, suspension %.2f, boite %.2f, moteur %.0f)',a.name,c.body,c.susp,c.gear,c.engine),i)
     end
    end
    if c.asked and not red and not (e.incidents.pitsClosed and not unsafe) then cmd.rulePit=true; cmd.slowCalled=true; cmd.damageCalled=true end
   end
  end
 end
 -- Lecture en roulant : une IA par image, chacune au plus toutes les K.damagePitScanPeriod s.
 local n=frame.count
 for step=0,n-1 do
  local j=(d.next-1+step)%n+1
  local a=frame.cars[j]; local c=d.cars[j]
  if c and a.valid and a.control and not a.player and not a.finished and not a.safetyCar and not a.pit and now-c.scanAt>=K.damagePitScanPeriod then
   a.damageScan=true; c.scanAt=now; d.next=j%n+1; break
  end
 end
end
-- Relecture 1.59 : horloge du moteur recalée (src/engine.lua, M.rebase).
-- 2.0.8-test2h12 : instants du diagnostic des moteurs recalés avec l'horloge.
function M.rebaseDiag(g,amount)
 if not g then return end
 for _,c in pairs(g.cars) do
  if c.at>-math.huge then c.at=c.at-amount end
  if c.peakAt>-math.huge then c.peakAt=c.peakAt-amount end
 end
end
function M.rebase(d,amount)
 if not d then return end
 for _,c in pairs(d.cars) do
  if c.scanAt>-math.huge then c.scanAt=c.scanAt-amount end
  if c.overSince then c.overSince=c.overSince-amount end
  if c.lapAt then c.lapAt=c.lapAt-amount end -- 2.1.0 : âge du dernier tour (peloton de l'arrêt de réparation)
  if c.refAt then c.refAt=c.refAt-amount end
  if c.pitAt then c.pitAt=c.pitAt-amount end
 end
end
return M
