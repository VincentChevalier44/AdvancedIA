-- Journal de session : lignes nouvelles du journal circulaire, horodatées ; l'écriture sur disque est faite par applier.
local M={}
function M.new() return {serial=0,lines={},count=0,flushAt=0,summaryAt=0} end
-- Lignes ajoutées depuis le dernier prélèvement, de la plus ancienne à la plus récente.
function M.collect(j,log,stamp)
 for n=log.count-1,0,-1 do
  local r=log[(log.head-n-1)%log.limit+1]
  if r.serial>j.serial then
   j.serial=r.serial; j.count=j.count+1
   j.lines[j.count]=string.format('%s %9.1f %-5s %3d %s',stamp,r.time,r.level,r.index,r.message)
  end
 end
end
function M.take(j)
 if j.count==0 then return nil end
 local text=table.concat(j.lines,'\n',1,j.count)..'\n'
 for i=1,j.count do j.lines[i]=nil end
 j.count=0
 return text
end
-- Résumé périodique : IA gérées par état, incidents et neutralisation, coût mesuré.
-- Relecture du 14 décembre : écart d'un compteur tenu ailleurs depuis le résumé d'avant (compteur reparti de zéro : sa
-- valeur).
function M.since(t,key,value)
 local seen=t.sinceSeen; if not seen then seen={}; t.sinceSeen=seen end
 local before=seen[key] or 0; seen[key]=value
 return value>=before and value-before or value
end
function M.summary(e)
 local frame=e.frame; local ai,managed,drive,yield,pass,avoid,calm,yellow=0,0,0,0,0,0,0,0
 local unmanaged={}
 if frame then
  for i=1,frame.count do
   local a=frame.cars[i]
   if a.valid and a.control and not a.player then
    ai=ai+1
    local s=e.states[i]; local state=s.state
    if e.commands[i].active then managed=managed+1
    -- IA non gérée et sa raison (voiture de sécurité exclue).
    elseif not a.safetyCar then
     unmanaged[#unmanaged+1]=i..' '..(a.pit and 'stands' or a.offtrack and 'hors piste' or a.finished and 'arrivee' or s.disqualified and 'disqualifiee' or s.retired and 'abandonnee' or s.excluded and 'ecartee' or e.time<s.errorUntil and 'erreur' or 'attente')
    end
    if state=='DRIVE' then drive=drive+1 elseif state:sub(1,5)=='YIELD' then yield=yield+1
    elseif state:sub(1,3)=='OVT' then pass=pass+1 elseif state=='AVOID' then avoid=avoid+1 elseif state=='CALM' then calm=calm+1 end
    if s.yellow then yellow=yellow+1 end
   end
  end
 end
 local t=e.incidents
 -- Événements de la minute écoulée : transitions des IA (par raison), appels, blocages, incidents ; puis remise à zéro.
 local n=e.stats or {}
 local function c(key) return n[key] or 0 end
 local minute=string.format(' | sur la minute : depassements tentes %d, reussis %d, annules %d (cote ferme %d, cible plus rapide %d, sans rapprochement %d, suiveur rapide %d, cible perdue %d, jaune %d, autres %d), invitations du joueur %d, passages sur cession %d, cessions %d, abouties %d, cessions sans passage %d, defenses %d, evitements %d, contacts %d, reprises au calme %d, appels de phares %d, blocages %d, manoeuvres interrompues par blocage %d, incidents %d, IA arretees %d',
  c('pass')+c('chain')+c('invited')+c('yielded'),c('clear')+c('chain'),c('abort_blocked')+c('abort_slow')+c('abort_stall')+c('abort_follower')+c('target_lost')+c('abort_yellow')+c('abort_noprogress')+c('abort_timeout')+c('pass_corner_priority')+c('pass_hold_limit')+c('pass_other'),c('abort_blocked'),c('abort_slow'),c('abort_stall'),c('abort_follower'),c('target_lost'),c('abort_yellow'),c('pass_other'),c('invited'),c('yielded'),c('yield'),c('passed'),c('lost'),c('attacker'),c('obstacle'),c('contactEvent'),c('contact'),c('flash'),c('limit'),c('direction_limit'),t.started,t.held)
 -- Règles d'arrêt de la 1.6.0 : voitures lentes écartées des incidents et bouchons suivis sans évitement.
 minute=minute..string.format(' | arrets ecartes : file %d, depart ou stands %d, au pas %d | bouchons suivis sans evitement %d',
  t.suppressed.queue,t.suppressed.spawn,t.suppressed.crawl,c('jam'))
 -- Beta 1.31 : vrais dépassements entre IA (échange de places à moins de 20 m), dont ceux menés par une manœuvre de
 -- l'app, et IA passées devant le joueur.
 minute=minute..string.format(' | depassements reels %d (manoeuvre de l app %d), IA passees devant le joueur %d',c('realPass'),c('realPassApp'),c('passedPlayer'))
 t.suppressed.queue=0; t.suppressed.spawn=0; t.suppressed.crawl=0
 local drsOpen,drsAsk=c('drsOpen'),c('drsAsk')
 -- Beta 1.42 (relecture) : aspiration cassée et air sale de la minute, écrits seulement s'il y en a eu.
 local tows,towEnds,dirtyAirs=c('tow'),c('tow_end'),c('dirtyAir')
 -- Beta 1.47 : premier tour attentif (src/firstlap.lua), écrit seulement s'il a agi.
 local flCare,flLift,flBrake,flAvoid,flPass=c('flCare'),c('flLift'),c('flBrake'),c('flAvoid'),c('flPass')
 -- Beta 1.50 : pied tenu en ligne droite (dont voiture de derrière plus près de son contact).
 local flHold,flPushed=c('flHold'),c('flPushed')
 -- Beta 1.51 : essais et qualifications, tours lancés (src/quali.lua), écrits seulement s'il y en a eu.
 local qY,qP,qL,qN,qW,qC=c('qualiYield'),c('qualiPassed'),c('qualiLost'),c('qualiNoPass'),c('qualiWarn'),c('qualiCool')
 local qH=e.merge and e.merge.qualiHolds or 0; if e.merge then e.merge.qualiHolds=0 end
 -- Beta 1.55 : abandons sans progrès et trop longs (hors course), fins de cession par raison, cessions refusées et
 -- appels de phares suspendus, écrits seulement s'il y en a eu (ajoutés en fin de ligne).
 local noProg,tooLong,pCorner,pHold=c('abort_noprogress'),c('abort_timeout'),c('pass_corner_priority'),c('pass_hold_limit')
 local yEnd,yHold,yYellow=c('yieldEnd'),c('yieldEnd_hold_limit'),c('yieldEnd_yellow')
 local yOther=yEnd-c('yieldEnd_passed')-c('yieldEnd_lost')-yHold-yYellow
 local yNoAdv,fMuted,fHeld=c('yieldNoAdv'),c('flashMuted'),c('flashHeld')
 local tSlow,tQueue,tCapQ,tCorner=c('slowPass'),c('queuePass'),c('yieldCapQueue'),c('cornerGive')
 -- Beta 1.60 : contacts jugés (src/blame.lua), pilotage fin et humeur (src/mood.lua, src/mistakes.lua), rythme selon les
 -- pneus et le carburant (src/wear.lua) : écrits seulement s'il y en a eu (réglages coupés : ligne inchangée).
 local bJudged,bFault,bInc=c('blameJudged'),c('blameFault'),c('blameIncident')
 local fRamp,fLimit,mStress,mTired=c('exitRamp'),c('limitMistake'),c('moodStress'),c('moodTired')
 local fFlat=c('exitFlat') -- 2.0.8-test2g : sorties de courbe prises à fond, sans rampe (src/mood.lua)
 local fLate=c('exitLate') -- 2.0.8-test2g : rampes évitées, IA déjà à fond à la fin du virage (src/mood.lua)
 local wear=e.run and e.run.wearPace and e.wear and (e.wear.count or 0)>0 and e.wear or nil
 -- Beta 1.60 (tranche A) : ralentissements adoucis par le régulateur (pour tous), conscience de l'arrière, aide au
 -- dépassement, tentatives rejugées ou refusées faute de place : écrits seulement s'il y en a eu.
 local gov,rSide,rYield,dLate=c('rearGoverned'),c('rearSide'),c('rearYield'),c('defenceLate')
 local gB,gT,gC,gL,gP=c('rearGovBrake'),c('rearGovThrottle'),c('rearGovCap'),c('rearGovLevel'),c('rearGovCaution')
 local sAway,sRoom,nHold,bPlayer=c('passAwaySide'),c('passSideRoom'),c('nuanceHold'),c('bluePlayer')
 local pCommit,lHeld,pReopen,pNoRoom=c('passCommit'),c('lineHeld'),c('passReopen'),c('passNoRoom')
 local c160t=c('troubleCar')
 local c160f,c160fl,c160o=c('frankPass'),c('frankLift'),c('qualiOut')
 local c205s=c('frankStuck') -- 2.0.5 d (relecture) : levers de pied prolongés (2.0.5 a), comptés mais jamais écrits
 local cFloor=c('cornerCautionFloor') -- 2.0.6 (passe 34) : temps cumulé des IA tenues au plancher de prudence en virage (s), compté mais jamais écrit
 local c160by,c160bl,c160sy=c('blueAiYield'),c('blueAiLate'),c('slowYield')
 -- Relecture 1.62 (S11) : compteurs des règles par session (1.62), écrits seulement s'il y en a eu.
 local r162v={c('passFree'),c('lapEndHold'),c('qualiRedo'),c('qualiGap'),c('trackDayOut'),c('trackDayCool'),c('formationStrung'),c('blueIgnored')}
 local r162=0; for k=1,#r162v do r162=r162+r162v[k] end

 -- 2.2.0 (relecture du 21 déc.) : corrections multi-classe (grand écart), IA lente doublée, voitures en première et
 -- vibreurs appris, comptés mais jamais écrits : illisibles dans les journaux de course.
 local r220=''
 if c('classFree')+c('classFreeCorner')+c('classPass')>0 then r220=string.format(' | grand ecart de classe : priorites %d, virages liberes %.1f s, attaques par la ligne de classe %d',c('classFree'),c('classFreeCorner'),c('classPass')) end
 if c('slowCarPass')>0 then r220=r220..string.format(' | IA lentes doublees sans jaune : %d',c('slowCarPass')) end
 if c('crawling')+c('roughLearned')+c('roughLifts')>0 then r220=r220..string.format(' | IA en premiere %d, vibreurs appris %d, levers sur vibreur %d',c('crawling'),c('roughLearned'),c('roughLifts')) end
 -- Beta 1.61 (tranche C, réglage classNuance) : écrit seulement s'il y en a eu.
 local c161w,c161t,c161u,c161c,c161h=c('blueBrakeWait'),c('blueTruce'),c('unlap'),c('classWait'),c('classHold')
 local rRoom,rShort,rSusp,rFirst,rZone,rFlag,rStart=c('refRoom'),c('refShort'),c('refSusp'),c('refFirst'),c('refZone'),c('refFlag'),c('refStart')
 local rCorner,rBudget,rfSide,rCorr,rClose,rAdv,rOther,soonRoom=c('refCorner'),c('refBudget'),c('refSide'),c('refCorridor'),c('refClosing'),c('refAdv'),c('refOther'),c('passSoonRoom')
 local rAll=rRoom+rShort+rSusp+rFirst+rZone+rFlag+rStart+rCorner+rBudget+rfSide+rCorr+rClose+rAdv+rOther
 local seekN=c('slipSeek') -- Affinage 1.62 : recherche de l'aspiration en ligne droite
 local towPushT,towPushCars,towPushSteps,towPushImp,towPushExp=c('towPush'),c('towPushCars'),c('towPushSteps'),c('towPushImpulse'),c('towPushExpect') -- 2.0.8 : aspiration faite par l'app
 local towLaunch=c('towLaunch') -- 2.0.6 t (passe 17) : aspiration relevée au lancement (temps cumulé des IA, s)
 local pushN=c('attackPush') -- Affinage 1.63 (lot 3) : attaques poussées
 -- 2.0.8 (relecture) : lu avant la remise à zéro (2.0.7 : lu après, la mention ne sortait jamais au journal).
 local tbRefN=c('refTargetBrake')
 local defN=c('duelDefend') -- 2.0.8 (relecture) : prudence du défenseur au freinage, lue avant la remise à zéro
 local slN=e.fl and e.fl.sess and e.fl.sess.count or 0 -- 2.0.8 (B1) : points de freinage appris en course (état, pas compteur)
 local slReady=e.fl and e.fl.sess and e.fl.sess.ready
 local diveN,slowN=c('diveOpen'),c('slowOpen') -- Premier tour 1.63 : attaques au freinage, voiture devant qui ralentit
 -- Relecture du 14 décembre : compteurs des nouveautés lus avant la remise à zéro (lus après : toujours 0).
 local pcN,ybN,mdN=c('passCorner'),c('yieldBesideLift'),c('mateNoDefence')
 for key in pairs(n) do n[key]=0 end
 t.started=0; t.held=0
 -- Pneus des IA à l'instant du résumé, et météo retenue par l'app.
 local dry,inter,wet,unknown,rainFlag=0,0,0,0,0
 if frame then
  for i=1,frame.count do
   local a=frame.cars[i]
   if a.valid and a.control and not a.player then
    if not a.tyresKnown or a.compoundIndex==nil then unknown=unknown+1
    elseif a.currentTyreIsDry then dry=dry+1
    elseif a.compoundIndex==a.interCompound then inter=inter+1
    elseif a.compoundIndex==a.wetCompound then wet=wet+1
    else unknown=unknown+1 end
    -- Beta 1.55 : drapeau pluie de CSP (pneus pluie de l'IA), indépendant de la gomme montée.
    if a.nativeRainTyres then rainFlag=rainFlag+1 end
   end
  end
 end
 minute=minute..string.format(' | pneus IA : secs %d, intermediaires %d, pluie %d, inconnus %d (meteo %s), drapeau pluie de CSP %d',dry,inter,wet,unknown,e.weather and e.weather.wet and 'pluie' or 'sec',rainFlag)
  ..string.format(' | DRS des IA : ouvertures %d, dont demandees par l app %d',drsOpen,drsAsk)
  ..(tows+towEnds+dirtyAirs>0 and string.format(' | aspiration cassee %d (finies %d), air sale %d',tows,towEnds,dirtyAirs) or '')
  ..(flCare+flLift+flBrake+flAvoid+flPass>0 and string.format(' | premier tour attentif : anticipations %d, levers de pied du radar %d, freinages du radar %d, evitements refuses (voiture pas assez lente) %d, depassements retenus %d',flCare,flLift,flBrake,flAvoid,flPass) or '')
  ..(flHold>0 and string.format(' | ligne droite : pied tenu %d fois (dont voiture de derriere plus pres %d)',flHold,flPushed) or '')
  ..(qY+qP+qL+qN+qW+qH+qC>0 and string.format(' | tours lances : cessions %d (abouties %d, perdues %d), attaques retenues %d, retenues a la jonction %d, avis au joueur %d, refroidissements des IA %d',qY,qP,qL,qN,qH,qW,qC) or '')
  ..(noProg+tooLong+pCorner+pHold>0 and string.format(' | abandons : sans progres %d, tentative trop longue %d, priorite au virage %d, maintien trop long %d',noProg,tooLong,pCorner,pHold) or '')
  ..(yEnd>0 and string.format(' | fins de cession : duree max %d, jaune %d, autres %d',yHold,yYellow,yOther) or '')
  ..(yNoAdv>0 and string.format(' | cessions refusees (suiveur pas plus rapide) %d',yNoAdv) or '')
  ..(fMuted+fHeld>0 and string.format(' | appels de phares suspendus %d, retenus apres abandon %d',fMuted,fHeld) or '')
  ..(tSlow+tCapQ>0 and string.format(' | trafic : depassements de voiture lente %d (dont de file %d), limites de cession levees pour la file %d',tSlow,tQueue,tCapQ) or '')
  ..(tCorner>0 and string.format(' | priorites au virage cedees %d',tCorner) or '')
  ..(bJudged>0 and string.format(' | contacts juges %d (en tort %d, incidents de course %d)',bJudged,bFault,bInc) or '')
  ..(fRamp+fLimit+fFlat+fLate>0 and string.format(' | pilotage fin : sorties progressives %d, erreurs a la limite %d%s%s',fRamp,fLimit,fFlat>0 and string.format(', courbes prises a fond sans rampe %d',fFlat) or '',fLate>0 and string.format(', rampes evitees deja a fond %d',fLate) or '') or '')
  ..(mStress+mTired>0 and string.format(' | humeur : sous pression %d, fatiguees %d',mStress,mTired) or '')
  ..(wear and string.format(' | rythme pneus et carburant : moyenne %+.1f %%, plus forte baisse %.1f %%',(wear.avg-1)*100,(wear.worst-1)*100) or '')
  ..(gov>0 and string.format(' | ralentissements adoucis %d (voiture collee derriere ; frein radar %d, lever de pied %d, limite de vitesse %d, niveau %d, prudence %d)',gov,gB,gT,gC,gL,gP) or '')
  ..(rSide+rYield+dLate>0 and string.format(' | conscience arriere : lignes gardees %d, cessions anticipees %d, defenses non lancees %d',rSide,rYield,dLate) or '')
  ..(pCommit+lHeld>0 and string.format(' | depassements engages %d, lignes tenues %d',pCommit,lHeld) or '')
  ..(pReopen+pNoRoom>0 and string.format(' | depassements rejuges %d, tentatives sans place %d',pReopen,pNoRoom) or '')
  ..(sAway+sRoom>0 and string.format(' | changements de cote : a l oppose de la cession %d, vers la place %d',sAway,sRoom) or '')
  ..(c160t>0 and string.format(' | voitures en difficulte sous drapeau %d',c160t) or '')
  ..(c160f+c160fl+c205s>0 and string.format(' | passages francs %d, levers de pied francs %d, levers prolonges %d',c160f,c160fl,c205s) or '')
  ..(c160o>0 and string.format(' | tours de chauffe %d',c160o) or '')
  ..(c160by+c160bl>0 and string.format(' | drapeaux bleus entre IA : cedes %d, sans cession %d',c160by,c160bl) or '')
  ..(c161w+c161t+c161u+c161c+c161h+nHold+bPlayer>0 and string.format(' | retardataires : cessions reportees %d, treves %d, dedoublements %d, attaques retenues par la nuance %d ; classes : attentes %d, lignes tenues %d ; drapeaux bleus au joueur %d',c161w,c161t,c161u,nHold,c161c,c161h,bPlayer) or '')
  ..(c160sy>0 and string.format(' | voitures lentes ecartees %d',c160sy) or '')
  ..(rAll>0 and string.format(' | departs de depassement refuses : pas de place %d, ligne droite trop courte %d, paire suspendue %d, premier tour attentif %d, zone interdite %d, sous drapeau %d, phase de depart %d, virage ou freinage %d, budget de direction %d, cote occupe %d, couloir occupe %d, rapprochement insuffisant %d, avance insuffisante %d, autre raison %d',rRoom,rShort,rSusp,rFirst,rZone,rFlag,rStart,rCorner,rBudget,rfSide,rCorr,rClose,rAdv,rOther) or '')
  ..(soonRoom>0 and string.format(' | departs du cote qui s ouvre %d',soonRoom) or '')
  -- 2.0.7 (K.raceTimeStart) : attaques sur rapprochement non lancées parce que la cible freinait.
  ..(tbRefN>0 and string.format(' | departs refuses sur cible au freinage %d',tbRefN) or '')
  ..(seekN>0 and string.format(' | aspirations recherchees %d',seekN) or '')
  ..(towLaunch>0 and string.format(' | aspiration relevee au lancement %.1f s (cumul des IA)',towLaunch) or '')
  -- 2.0.8 : poussée demandée (temps cumulé des IA, IA poussées, impulsion demandée) et preuve de la tâche physique (pas
  -- de la physique où une force a été appliquée, impulsion appliquée).
  ..((towPushT>0 or towPushSteps>0) and string.format(' | aspiration de l app : poussee %.1f s (%d IA), pas appliques %d, impulsion appliquee %.0f N.s sur %.0f demandes',towPushT,towPushCars,towPushSteps,towPushImp,towPushExp) or '')
  -- 2.0.8 (relecture) : prudence du défenseur au freinage (une ligne « defense au freinage » par épisode).
  ..(defN>0 and string.format(' | defenses au freinage %d',defN) or '')
  ..(slN>0 and string.format(' | points de freinage appris en course %d%s',slN,slReady and '' or ' (en attente d un tour complet)') or '')
  ..(pushN>0 and string.format(' | attaques poussees %d',pushN) or '')
  ..((diveN>0 or slowN>0) and string.format(' | attaques au freinage %d, voiture lente devant %d',diveN,slowN) or '')
  ..(cFloor>0 and string.format(' | plancher de prudence en virage %.1f s (cumul des IA)',cFloor) or '')
  ..r220
  -- 2.0.6 (passe 34) : meilleur tour vraiment roulé du plateau dans cette session (src/engine.lua bestLaps), dès qu'il existe.
  ..(e.bestLap and e.bestLap.field>0 and string.format(' | meilleur tour reel : %s, %s',e.bestLap.fieldText,e.bestLap.fieldName) or '')
  ..(r162>0 and string.format(' | regles des sessions : attaquant libre %.1f s, fin de tour gardee %d, tours refaits %d, ecart de sortie %d, chauffes en journee circuit %d, refroidissements en journee circuit %d, file de formation etiree %d, penalites drapeaux bleus %d',r162v[1],r162v[2],r162v[3],r162v[4],r162v[5],r162v[6],r162v[7],r162v[8]) or '')
 -- Fusion 1.61 : zones (tranche A), mémoire du circuit (tranche B), météo en direct (tranche E) ; compteurs de la minute
 -- remis à zéro après l'écriture (attaques attendues, lignes alternatives, anticipations, paris).
 local zl=e.zonelearn
 if zl and ((zl.held or 0)+(zl.lines or 0)>0 or (zl.learntCount or 0)+(zl.forgotten or 0)~=(zl.summed or 0)) then
  minute=minute..string.format(' | zones : attaques attendues %d, lignes alternatives %d, zones apprises %d, oubliees %d',zl.held or 0,zl.lines or 0,zl.learntCount or 0,zl.forgotten or 0)
  zl.summed=(zl.learntCount or 0)+(zl.forgotten or 0); zl.held=0; zl.lines=0
 end
 if e.pacemap and (e.pacemap.used or 0)>0 then minute=minute..string.format(' | memoire : allure d avant utilisee par %d voiture(s)',e.pacemap.used) end
 -- 2.0.8.1 : anti-glissade des IA (src/slide.lua), dérives aidées depuis le résumé précédent.
 if e.slide and (e.slide.count or 0)>0 then minute=minute..string.format(' | anti-glissade : derives aidees %d',e.slide.count); e.slide.count=0 end
local wxs=e.wx and e.wx.live and e.run and e.run.weatherLive and e.wx.stats or nil
 -- 2.0.9.1 et 2.1.0 (demande du pilote du 14 décembre : chaque nouveauté visible au journal) : écrit seulement si l'une
 -- d'elles a joué depuis le résumé d'avant. Relecture du 14 décembre : tout est compté sur la minute (M.since : écart au
 -- résumé d'avant pour les compteurs tenus ailleurs), sauf « coequipiers » (voitures en écurie à l'instant du résumé),
 -- qui ne fait plus écrire le bloc à lui seul.
 local kept,mates=0,0
 for i=1,(e.frame and e.frame.count or 0) do local s=e.states[i]; kept=kept+(s and s.sideKept or 0); if e.teamMate and (e.teamMate[i] or 0)>0 then mates=mates+1 end end
 local pits,strat=e.pits or {},e.strategy or {}
 local held=0; if e.weather and e.weather.endHeld then for _ in pairs(e.weather.endHeld) do held=held+1 end end
 kept=M.since(e,'kept',kept); held=M.since(e,'held',held)
 -- Round the cumulative duration before subtraction. Reports on Windows
 -- and Linux then agree and the minute totals still add up to the race.
 local extraN,extraT=M.since(e,'extraN',pits.extraCount or 0),M.since(e,'extraT',math.floor((pits.extraTotal or 0)+0.5))
 local stuckN,repairN=M.since(e,'stuck',strat.stuckCount or 0),M.since(e,'repair',e.damagePit and e.damagePit.lossCalls or 0)
 if pcN+ybN+kept+mdN+extraN+stuckN+repairN+held>0 then
  minute=minute..string.format(' | nouveautes : depassements rendus avant une courbe %d, cessions levees en virage %.0f s, cotes tenus %d, coequipiers %d, defenses entre coequipiers evitees %d, arrets allonges %d (%.0f s), undercuts d IA bloquees %d, arrets de reparation %d, pneus secs gardes en fin de course %d',
   pcN,ybN,kept,mates,mdN,extraN,extraT,stuckN,repairN,held)
 end
 if wxs and (wxs.count or 0)>0 then
  minute=minute..string.format(' | meteo en direct : adherence moyenne %.0f %%, arrets anticipes %d, paris %d, en mauvais pneus %d',(wxs.grip or 0)/wxs.count*100,wxs.early or 0,wxs.gamble or 0,wxs.wrong or 0)
  wxs.early=0; wxs.gamble=0
 end
 return string.format('resume: profil %s, garde %s, IA %d, gerees %d | conduite %d, cession %d, depassement %d, evitement %d, recuperation %d | sous jaune %d, incidents %d, zones %d, IA arretees %d, neutralisation %s | cout moyen %.3f ms, max %.3f ms, erreurs %d',
  e.profile,e.guard,ai,managed,drive,yield,pass,avoid,calm,yellow,t.activeCount,t.zoneCount,t.holdCount,t.neutral and t.neutralMode or 'aucune',e.meanFrame,e.maxFrame,e.errors)
  ..(e.maxFrame==0 and ' (cout non mesure : aucun chronometre disponible)' or '')..(#unmanaged>0 and ' | hors gestion : '..table.concat(unmanaged,', ') or '')..minute
  -- Beta 1.57 (CSP 0.3.0-preview212 chez un joueur : lecture refusée à chaque image, sans trace au journal) : lectures de
  -- l'état du jeu en échec depuis le lancement, écrites seulement s'il y en a eu (ajoutées en fin de ligne).
  ..((e.frame and e.frame.errors or 0)>0 and string.format(' | lectures de l etat du jeu en echec %d',e.frame.errors) or '')
end
-- Beta 1.53 : ligne du journal en anglais pour la fenêtre (le fichier reste en français). Table src/journal_en.lua
-- compilée au premier appel ; appelée une fois par ligne et par langue (texte gardé par la fenêtre), jamais par image.
local compiled=nil
local function escape(s) return (s:gsub('[%^%$%(%)%%%.%[%]%*%+%-%?]','%%%0')) end
local function compile()
 local data=require('src/journal_en')
 compiled={rules={},generic={},exact=data.exact}
 for _,r in ipairs(data.rules) do
  local kinds={}
  -- Noms ({n}) pris au plus long : un nom de pilote peut contenir des parenthèses (« Nom (100%, 100%) » de Content
  -- Manager), la suite du modèle fixe la coupure.
  local pattern=escape(r[1]):gsub('{(%a?)}',function(k) kinds[#kinds+1]=k; return k=='n' and '(.*)' or '(.-)' end)
  compiled.rules[#compiled.rules+1]={pattern='^'..pattern..'$',prefix=r[1]:match('^(.-){') or r[1],kinds=kinds,en=r[2]}
 end
 local plain={}
 local k=1; local list=data.generic
 while k<=#list do
  local item=list[k]
  if type(item)=='table' then compiled.generic[#compiled.generic+1]={item[1],item[2]}; k=k+1
  else plain[#plain+1]={item,list[k+1]}; k=k+2 end
 end
 table.sort(plain,function(x,y) return #x[1]>#y[1] or #x[1]==#y[1] and x[1]<y[1] end)
 for _,p in ipairs(plain) do
  local fr=p[1]
  local pattern=(fr:find('^%w') and '%f[%w]' or '')..escape(fr)..(fr:find('%w$') and '%f[%W]' or '')
  compiled.generic[#compiled.generic+1]={pattern,(p[2]:gsub('%%','%%%%'))}
 end
end
local function generic(text)
 for _,g in ipairs(compiled.generic) do text=text:gsub(g[1],g[2]) end
 return text
end
local function phrase(text) return compiled.exact[text] or generic(text) end
-- mark : noms remplacés par <name> et valeurs recopiées par <v> (contrôle des tests : aucun mot français hors des
-- données recopiées).
function M.english(message,mark)
 if not compiled then compile() end
 message=tostring(message or '')
 for _,r in ipairs(compiled.rules) do
  if r.prefix=='' or message:find(r.prefix,1,true)==1 then
   local parts={message:match(r.pattern)}
   if parts[1]~=nil then
    return (r.en:gsub('{(%d+)}',function(n)
     local i=tonumber(n); local v=parts[i] or ''
     if r.kinds[i]=='p' then return phrase(v) end
     if mark then return r.kinds[i]=='n' and '<name>' or '<v>' end
     return v
    end)),r
   end
  end
 end
 return generic(message),nil
end
return M
