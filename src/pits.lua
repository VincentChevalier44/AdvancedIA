-- Arrêts réglementaires en course : décisions pures. Demande et pneus écrits par applier, météo comprise.
local U=require('src/util')
local K=require('src/config').K
local StartVar=require('src/startvar')
local TyreRule=require('src/tyrepolicy')
local M={proven=TyreRule.proven,tyreSpec=TyreRule.spec}
local function clear(c)
 TyreRule.reset(c)
 c.stops=0; c.windowStops=0; c.boxed=false; c.boxSince=0; c.visit=0; c.wanted=false; c.redVisit=false; c.pendingCompound=nil; c.pendingUntil=nil; c.wasPit=nil
 c.fuelLap=-1; c.fuelAt=-1; c.lapAt=0; c.pitLap=false; c.perLap=0; c.lapTime=0; c.repairVisit=-1; c.repairTime=0; c.towedAt=nil
 -- Relecture 1.42 (après correctifs) : passage de pénalité en cours à l'emplacement, arrêt des règles retenu par la limite
 -- d'appels (lu par sanctions.lua : la pénalité attend cet arrêt).
 c.passBox=false; c.deferred=false; c.entryOnTime=nil; c.doneInWindow=nil
 -- 2.1.0 (relecture du 14 décembre) : aléas aux stands oubliés avec la session.
 c.extraSeen=nil; c.extraDrawn=nil; c.extraTime=0; c.extraRun=0; c.extraDone=0; c.extraAsked=false; c.extraLogged=false; c.askedTrack=false; c.repairAsked=false; c.repairHold=false
 -- Beta 1.58 (course du pilote, fn_imola, 10 novembre) : composés secs déjà roulés en course (règle F1 des deux composés),
 -- passages servis sans arrêt compté pendant une même demande d'arrêt obligatoire (borne : jamais redemandée en boucle),
 -- premier passage à l'emplacement de ce passage dans la voie des stands (un seul service par passage), dépannage de l'app.
 c.usedDry={}; c.usedCount=0; c.requestServices=0; c.requestAbandoned=false; c.laneVisit=nil; c.laneStopped=false; c.reboxLogged=false; c.appTowAt=nil
 -- 2.0.6 (passe 35) : retour en piste attendu après un dépannage de l'app ou un retour à l'emplacement sans sortie de la
 -- voie (src/engine.lua, M.towBack) : début, dernière retenue de l'app, diagnostic écrit, dépannage ou non.
 c.backAt=nil; c.backFree=nil; c.backNoted=false; c.backTow=false
 -- 2.1.0 (plan pour SpotterEngineer, src/plan.lua) : point d'appel de l'arrêt obligatoire encore dû (avancement de la
 -- course, unité de t.position), -1 sans objet. Lu seulement par le plan publié ; aucune décision ne le lit.
 c.mandAt=-1
 -- 2.0.8-test2g : origine du dépannage ; IA entrée d'elle-même dans la voie des stands en course (entrée, dernière retenue,
 -- diagnostic écrit) : src/engine.lua, M.towBack.
 c.towFrom=nil; c.towLat=nil; c.seenFrom=nil; c.seenLat=nil; c.selfLaneAt=nil; c.selfFree=nil; c.selfNoted=false; c.diagFor=nil
 c.wakeAt=nil; c.wakeKicks=0 -- 2.0.7 : prochain réveil à l'emplacement et réveils faits (src/engine.lua, M.towBack)
 c.laneMoveAt=nil; c.laneFor=nil -- 2.0.7-test5 : dernier mouvement dans la voie, épisode suivi (src/engine.lua, M.towBack)
 c.stillAt=nil; c.replacedAt=nil; c.replacedFor=nil -- 2.0.7-test6 : dernier mouvement (emplacement compris), replacement fait et son épisode (src/engine.lua, M.towBack)
 -- Beta 2.0.4 : tour de la demande d'arrêt en cours (nil : aucune) et demande ignorée par le jeu (abandonnée).
 c.askLap=nil; c.askLaps=0; c.requestIgnored=false
end
function M.new()
 local t={cars={},entrySpline=-1,playerNotice='',playerNoticeUntil=-math.huge,playerNoticeFrom='',playerNoticeTo='',hintFor=-2,hintTyre='',hintOthers={},opened=false,openedAt=-math.huge,justClosed=false,stopAwait=false,wasStarted=false,progress=-1,position=-1,open=-1,close=-1,csp=false,state='off',done=0,total=0,restored={},models={},restoredSession=-1,dirty=false,wetRace=false,waived=false,sprintKm=-1,sprintLap=0,sprintSaid=false,sprintShow=false,sprintEmitted=false,sprintSeen=false,ignoredCount=0}
 for i=1,K.maxCars do local c={identity='',lastStop=0}; clear(c); t.cars[i]=c end
 return t
end
function M.reset(t,now)
 for i=1,K.maxCars do local c=t.cars[i]; clear(c); c.identity=''; c.lastStop=now end
 t.opened=false; t.openedAt=-math.huge; t.justClosed=false; t.state='off'; t.dirty=true; t.wetRace=false; t.waived=false
 -- Relecture 164e (A4) : ouverture retardée par la décision oubliée avec la session.
 t.openedPos=-1; t.heldOpen=false
 t.tyreShort=nil; t.tyreUndecided=nil; t.shortWaived=false; t.effectiveKey=nil; t.callBy=nil; t.leaderFallbackSaid=false
 t.ignoredCount=0
 -- Beta 1.64, lot 4 : course sprint (décision, distance, annonce) oubliée avec la session.
 t.sprint=nil; t.sprintKm=-1; t.sprintLap=0; t.sprintSaid=false
 -- Relecture 164d : message de la course sprint en attente ou tout juste émis, première image de la session vue.
 t.sprintShow=false; t.sprintEmitted=false; t.sprintSeen=false
 -- Relecture 1.52 : pénalité du joueur en attente du composé (engine.lua) et départ vu, oubliés avec la session.
 t.stopAwait=false; t.wasStarted=false
 t.entrySpline=-1; t.playerNotice=''; t.playerNoticeUntil=-math.huge; t.hintFor=-2
 -- Beta 1.59 : rappel et avis par tour du joueur oubliés avec la session.
 t.remindLap=nil; t.remindAt=nil; t.hintLap=nil; t.hintAt=nil
 -- 2.0.5 c (relecture) : retenue à la sortie de l'emplacement (M.releaseGuard) oubliée avec la session.
 t.release=nil; t.gtWindow=false; t.tyreRule=false
end
function M.rebase(t,amount)
 -- Relecture 1.52 : dépannage récent (towedAt) décalé aussi.
 for i=1,K.maxCars do local c=t.cars[i]; c.boxSince=c.boxSince-amount; c.lastStop=c.lastStop-amount; c.lapAt=c.lapAt-amount; if c.pendingUntil then c.pendingUntil=c.pendingUntil-amount end; if c.towedAt then c.towedAt=c.towedAt-amount end; if c.appTowAt then c.appTowAt=c.appTowAt-amount end end
 for i=1,K.maxCars do local c=t.cars[i]; if c.backAt then c.backAt=c.backAt-amount end; if c.jumpAt then c.jumpAt=c.jumpAt-amount end; if c.askAt then c.askAt=c.askAt-amount; c.askFor=c.backAt end; if c.backFree then c.backFree=c.backFree-amount end; if c.wakeAt then c.wakeAt=c.wakeAt-amount end; if c.selfLaneAt then c.selfLaneAt=c.selfLaneAt-amount end; if c.selfFree then c.selfFree=c.selfFree-amount end; if c.diagFor then c.diagFor=c.diagFor-amount end end -- 2.0.6 (passe 35), 2.0.7 (réveil)
 for i=1,K.maxCars do local c=t.cars[i]; if c.laneMoveAt then c.laneMoveAt=c.laneMoveAt-amount end; if c.laneFor then c.laneFor=c.laneFor-amount end; if c.stillAt then c.stillAt=c.stillAt-amount end; if c.replacedAt then c.replacedAt=c.replacedAt-amount end; if c.replacedFor then c.replacedFor=c.replacedFor-amount end end -- 2.0.7-test5, 2.0.7-test6 (replacement dans la voie)
 if t.playerNoticeUntil>-math.huge then t.playerNoticeUntil=t.playerNoticeUntil-amount end
 if t.openedAt>-math.huge then t.openedAt=t.openedAt-amount end
 if t.remindAt then t.remindAt=t.remindAt-amount end; if t.hintAt then t.hintAt=t.hintAt-amount end
 -- Relecture 1.62 (S4) : retenue de sortie d'emplacement décalée aussi.
 if t.release then for _,r in pairs(t.release) do if r.since>=0 then r.since=r.since-amount end; if (r.readyAt or -1)>=0 then r.readyAt=r.readyAt-amount end end end
end

function M.compoundDue(e,pc)
 return e.profile=='C' and e.run.pitCompoundChange==true and not e.pits.waived and e.run.mandatoryStops>0
  and (not e.pits.tyreRule or pc==nil or not pc.wetUsed and not pc.noSecondDry and pc.usedCount<2)
end
-- 2.0.3 a (rapport d'un joueur : fenêtre « en attente » toute la course, 0 IA en règle) : course lancée, tours du leader
-- lus à 0 alors qu'une voiture valide a bouclé des tours : plus grand nombre de tours des voitures valides.
function M.leaderLaps(frame)
 local laps=frame.leaderLaps or 0
 if laps>0 or frame.started~=true or not frame.cars then return laps end
 local best=0
 for i=1,frame.count or 0 do local c=frame.cars[i]; if c and c.valid and not c.safetyCar and c.lapValid~=false and (c.lap or 0)>best then best=c.lap end end
 return best
end
-- Avancement de la course de 0 à 1 : tours du leader, sinon temps d'une course chronométrée ; -1 inconnu.
function M.progress(frame)
 if frame.sessionLaps>0 and not frame.timedRace then return M.leaderLaps(frame)/frame.sessionLaps end
 if frame.sessionMinutes>0 then return U.clamp(1-frame.left/(frame.sessionMinutes*60),0,1) end
 return -1
end
-- Affinage 1.63 (course courte) : durée de tour de référence (médiane des tours appris des IA), 0 inconnue.
function M.refLap(t,frame)
 local list={}
 for i=1,frame.count do local c=t.cars[i]; if c and (c.lapTime or 0)>0 then list[#list+1]=c.lapTime end end
 if #list==0 then return 0 end
 table.sort(list)
 return list[math.floor((#list+1)/2)]
end
-- Fenêtre effective des règles : (ouverture, fermeture, course trop courte, appel au plus tard). Course aux tours
-- (avancement = tours du leader / tours de la course, par pas entiers) : fermée avant le dernier tour, au moins un tour
-- ouvert après le premier ; course chronométrée : fermée K.pitCloseLaps tours de référence avant la fin (durée du tour
-- inconnue : pourcentages inchangés). Les pourcentages qui laissent déjà la marge sont rendus tels quels.
function M.effective(opening,closing,frame,refLap)
 if frame.sessionLaps>0 and not frame.timedRace then
  local laps=frame.sessionLaps
  local cap=(laps-K.pitCloseLaps)/laps
  if closing>cap then closing=cap end
  -- Dernier pas ouvert : plus grand nombre de tours du leader L tel que L/laps <= fermeture (même calcul que l'état).
  local last=math.min(laps,math.floor(closing*laps)+1)
  while last>=0 and last/laps>closing do last=last-1 end
  if last<1 then return opening,closing,true,nil end
  if last/laps<opening then opening=last/laps end
  local callBy=nil
  local lead=last-K.pitCallLeadLaps
  if lead>=1 and lead/laps>=opening then callBy=lead/laps else callBy=opening end
  return opening,closing,false,callBy
 end
 if frame.sessionMinutes>0 and refLap>0 then
  local duration=frame.sessionMinutes*60
  local lap=refLap/duration
  local cap=1-K.pitCloseLaps*lap
  if closing>cap then closing=cap end
  if closing<=lap then return opening,closing,true,nil end
  if opening>closing-lap then opening=math.max(0,closing-lap) end
  local callBy=closing-K.pitCallLeadLaps*lap
  if callBy<opening then callBy=opening end
  return opening,closing,false,callBy
 end
 return opening,closing,false,nil
end
-- Beta 1.64, lot 4 (décision du pilote du 13 novembre) : distance de la course en km (-1 inconnue) et tour retenu en s (0 :
-- course aux tours). Course aux tours : tours × longueur. Course au temps : (tours entiers au meilleur tour du plateau + 1,
-- la ligne après la fin du temps, + 1 si la session a un tour supplémentaire) × longueur, seulement des voitures ayant
-- bouclé K.sprintLapsSeen tours : le plus rapide l'emporte. Relecture 164d : estimation figée à la décision ; un rythme
-- qui s'améliore ensuite peut allonger la course réelle d'un tour (sous-estimée près du seuil). Aucune table créée.
function M.raceKm(frame)
 if frame.length<=0 then return -1,0 end
 if frame.sessionLaps>0 and not frame.timedRace then return frame.sessionLaps*frame.length/1000,0 end
 if frame.sessionMinutes<=0 then return -1,0 end
 local lap=math.huge
 for i=1,frame.count do
  local a=frame.cars[i]
  if a.valid and not a.safetyCar and (a.lap or 0)>=K.sprintLapsSeen and (a.bestLap or 0)>=K.fuelLapTimeMin and a.bestLap<lap then lap=a.bestLap end
 end
 if lap==math.huge then return -1,0 end
 -- Beta 1.64 (décision du pilote, constat 6) : marge de 3 % sur le tour de référence (K.sprintLapShare) ; le tour
 -- retenu (journal, sauvegarde) reste le meilleur tour brut.
 local laps=(math.floor(frame.sessionMinutes*60/(lap*K.sprintLapShare))+1)+(frame.extraLap==true and 1 or 0)
 return laps*frame.length/1000,lap
end
-- Pneus posés à l'arrêt : la météo prime si elle exige un autre pneu (pluie, retour au sec) ; sinon un autre
-- composé sec (F1), sinon un train neuf du même composé.
-- Beta 1.58 : used (composés secs déjà roulés en course), usedCount (leur nombre) : tant que moins de deux composés secs
-- différents ont été roulés, un composé pas encore roulé d'abord (jamais un retour au composé de départ après un
-- dépannage) ; ensuite, comme avant : un autre que celui monté.
function M.compound(a,cmd,p,used,usedCount)
 -- Relecture 1.42 (après correctifs) : météo non gérée par l'app et piste mouillée : aucun pneu imposé (choix d'AC).
 if not cmd.weatherManaged and cmd.weatherRain then return -1 end
 if cmd.weatherManaged and cmd.weatherCompound>=0 and (cmd.weatherRain or cmd.weatherCompound~=a.compoundIndex) then return cmd.weatherCompound end
 if not a.tyresKnown or a.compoundIndex==nil then return -1 end
 -- Beta 1.64, lot 4 : course sprint (cmd.sprintFree, posé par M.update) : aucun autre composé imposé, train neuf du même.
 if p.pitCompoundChange and a.dryCompounds and not cmd.sprintFree then
  if p.tyreRule and a.raceChoices then
   local current=TyreRule.spec(a,a.compoundIndex)
   for _,idx in ipairs(a.raceChoices) do
    if idx~=current and (not used or not used[idx]) then return idx end
   end
   if current~=nil then return a.compoundIndex end
   return a.raceChoices[1] or -1
  end
  -- 2.1.0 (K.qualTyreRace) : jamais une gomme de qualification s'il en existe une autre.
  if used and (usedCount or 0)<2 then for index=0,K.maxTyreCompounds-1 do if a.dryCompounds[index] and index~=a.compoundIndex and not used[index] and not StartVar.avoidQual(a,index) then return index end end end
  for index=0,K.maxTyreCompounds-1 do if a.dryCompounds[index] and index~=a.compoundIndex and not StartVar.avoidQual(a,index) then return index end end
 end
 -- 2.1.0 : montée en gomme de qualification : train de la gomme de course (src/startvar.lua M.raceDry).
 if StartVar.avoidQual(a,a.compoundIndex) then local swap=StartVar.raceDry(a); if swap>=0 then return swap end end
 return a.compoundIndex
end
-- 2.1.0 (plan pour SpotterEngineer, src/plan.lua) : point d'appel de l'arrêt obligatoire d'une voiture, fenêtre ouverte
-- depuis from : même calcul que l'appel de M.update (graine, appel au plus tard callBy, arrêt prévu par le stratège s'il
-- tombe plus tard dans la fenêtre moins la marge de la stratégie, jamais avec la fenêtre de CSP).
-- 2.2.0 (relecture du 22 déc.) : plusieurs arrêts obligatoires (GT Endurance : deux) : une part de la fenêtre pour chacun
-- et un tirage par arrêt. Avec le même tirage, le deuxième était dû dès le premier fait : deux arrêts en deux tours.
local function callPoint(seed,i,from,span,stops,done)
 if (stops or 1)<=1 then return from+span*K.pitSpread*U.unit(seed,i,K.pitSalt) end
 local first,last=from+span*done/stops,from+span*(done+1)/stops
 -- Fenêtre ouverte dès 0 % : pas avant K.stopEarliest (le stratège y retenait tout le monde : arrêts au même tour) ;
 -- fenêtre refermée tôt par le joueur : au moins la moitié de la part reste pour étaler les arrêts.
 if from<=0 then first=math.max(first,math.min(K.stopEarliest,(first+last)/2)) end
 return first+(last-first)*K.pitSpread*U.unit(seed,i,K.pitSalt+done*71)
end
function M.mandatoryAt(seed,i,from,closing,callBy,planAt,csp,stops,done)
 local span=closing-from
 local at=callPoint(seed,i,from,span,stops,done or 0)
 if callBy and at>callBy then at=callBy end
 if not csp and planAt>at and planAt<closing-span*K.strategyWindowMargin then return planAt end
 return at
end
-- Temps de réparation (Beta 1.20) : quelques secondes, puis selon la carrosserie, la suspension la plus touchée et
-- l'usure du moteur, au plus K.repairMax ; 0 sans dégât notable.
function M.repairTime(a)
 local body,suspension,engine=a.damageBody or 0,a.damageSuspension or 0,a.engineLife or K.engineLifeNew
 if body<K.repairBodyMin and suspension<K.repairSuspensionMin and engine>=K.repairEngineMin then return 0 end
 return math.min(K.repairMax,K.repairBase+body*K.repairBodyRate+suspension*K.repairSuspensionRate+(K.engineLifeNew-engine)/K.engineLifeNew*K.repairEngineTime)
end
-- Beta 1.49 : nom court d'un composé (journal, avis du joueur) ; son numéro sans nom connu.
local function tyreShort(a,index) return index~=nil and (a.tyreNames and a.tyreNames[index] or tostring(index)) or '?' end
local function notice(t,kind,from,to,untilAt,fromIndex,toIndex) t.playerNotice=kind; t.playerNoticeFrom=from; t.playerNoticeTo=to; t.playerNoticeUntil=untilAt; t.playerNoticeFromIndex=fromIndex or -1; t.playerNoticeToIndex=toIndex or -1 end
-- closed : entrée des stands fermée (neutralisation, règles GT et Endurance) : aucune IA appelée, un arrêt n'y compte pas.
-- Relecture 164d : busy (engine.lua) : annonce du départ en cours ou message récent : le message de la course sprint attend.
function M.update(t,frame,commands,p,profile,now,seed,announce,red,dq,closed,busy)

 t.dataReads=0
 -- 2.1.0 : durée de l'image pour les aléas aux stands (jamais négative ni au-delà de K.dtMax : horloge recalée, pause).
 local stepDt=math.max(0,math.min(now-(t.stepAt or now),K.dtMax)); t.stepAt=now
 local active=profile=='C' and (p.mandatoryStops>0 or p.maxStintMin>0 or p.minPitTime>0)
 local progress=M.progress(frame); t.progress=progress
 -- 2.0.3 a : repli sur les tours des voitures dit une fois par session.
 -- Relecture 2.0.4 (H2) : dit seulement quand une voiture a bouclé au moins K.leaderFallbackWarnLaps tours (un compteur du
 -- leader lu une image après celui des voitures, au passage de la ligne, ne fait plus écrire un faux avertissement).
 if not t.leaderFallbackSaid and (frame.leaderLaps or 0)==0 and frame.sessionLaps>0 and not frame.timedRace and M.leaderLaps(frame)>=(K.leaderFallbackWarnLaps or 1) then
  t.leaderFallbackSaid=true
  if t.note then t.note('WARN','tours du leader indisponibles, avancement d apres les voitures',-1) end
 end
 -- Fenêtre déclarée par CSP (serveur, mode de course) prioritaire ; sinon celle des règles, en part de course.
 local csp=frame.pitWindowStart>0 and frame.pitWindowEnd>frame.pitWindowStart
 local position,opening,closing
 if csp then position=frame.simTime; opening=frame.pitWindowStart; closing=frame.pitWindowEnd
 else position=progress; opening=p.pitWindowOpenPct/100; closing=p.pitWindowClosePct/100 end
 -- Affinage 1.63 (course courte) : fenêtre des règles fermée avant le dernier tour, au moins un tour ouvert, appel des
 -- IA au plus tard un tour avant la fermeture ; course trop courte : arrêt obligatoire levé (fenêtre de CSP inchangée).
 local short,callBy=false,nil
 -- 2.0.5 c (relecture) : durée de tour de référence (une table et un tri) calculée seulement quand M.effective la lit
 -- (session au temps de durée connue) ; course aux tours : jamais lue, plus de tri à chaque image.
 local lapRace=frame.sessionLaps>0 and not frame.timedRace
 -- 2.0.6 i (relecture, tour 3) : durée de référence gardée pour l'appel de l'arrêt obligatoire plus bas (un seul tri par
 -- image en course au temps).
 local refLap=(csp or lapRace or frame.sessionMinutes<=0) and 0 or M.refLap(t,frame)
 local raceTyres=p.tyreRule and not csp and p.pitWindowOpenPct==0 and p.pitWindowClosePct==100
 t.tyreRule=raceTyres==true
 if not csp then
  opening,closing,short,callBy=M.effective(opening,closing,frame,refLap)
  if raceTyres then
   closing=1
   -- Moins de K.tyreRuleMinLaps tours : règle levée (décision du pilote du 21 déc., soir), sinon tout le plateau s'arrête au
   -- même tour et le joueur sans arrêt est déclassé.
   -- 2.2.0 (relecture du 22 déc.) : décidé une seule fois par séance, dès que la durée d'un tour est connue. Rejugée à
   -- chaque image, une course au temps d'à peine 5 tours levait la règle puis l'exigeait de nouveau quelques secondes
   -- avant l'arrivée. Pas encore jugée (aucun tour bouclé) : aucun verdict (src/tyrepolicy.lua).
   if t.tyreShort==nil and t.restoredShort~=nil and frame.session==t.restoredSession then t.tyreShort=t.restoredShort end -- app rechargée en course
   if t.tyreShort==nil and (lapRace or refLap>0) then
    t.dirty=true; t.tyreShort=lapRace and frame.sessionLaps<K.tyreRuleMinLaps or not lapRace and frame.sessionMinutes*60<K.tyreRuleMinLaps*refLap
   end
   t.tyreUndecided=t.tyreShort==nil; if t.tyreShort then short=true end
  end
 end
 t.csp=csp; t.position=position; t.open=opening; t.close=closing; t.callBy=callBy
 -- Beta 1.64, lot 4 (décision du pilote du 13 novembre) : course de K.sprintMaxKm km ou moins = course sprint : arrêt
 -- obligatoire levé (aucun appel, aucun arrêt compté, aucun composé imposé, aucune pénalité du joueur), dit au départ.
 -- Décidée une fois par session (M.reset), seulement tant que la fenêtre ne s'est pas ouverte : ensuite, l'arrêt est
 -- maintenu (jamais de règle changée fenêtre ouverte). Distance inconnue, fenêtre de CSP, règles sans arrêt obligatoire :
 -- rien ne change.
 local timed=not (frame.sessionLaps>0 and not frame.timedRace)
 -- Relecture 164e (A2) : sauvegarde de la même session qui dit la course encore indécise : la règle de l'ancienne
 -- sauvegarde (« fenêtre atteinte au rechargement : maintenu ») ne vaut pas (fenêtre « en attente » avant la décision :
 -- la position seule ne dit plus que la fenêtre était ouverte).
 if t.restoredUndecided and frame.session==t.restoredSession then t.sprintSeen=true end
 -- 2.0.3 a : arrêt obligatoire par défaut (p.mandatoryByDistance, src/config.lua) : la distance décide comme la course sprint.
 local byDistance=K.sprintWaiver or p.mandatoryByDistance==true
 if byDistance and t.sprint==nil and active and p.mandatoryStops>0 and not csp then
  -- Relecture 164d : décision gardée avec la session (M.serialize) : relue après un rechargement de l'app, jamais reprise.
  if t.restoredSprint~=nil and frame.session==t.restoredSession then
   t.sprint=t.restoredSprint; t.sprintKm=t.restoredSprintKm; t.sprintLap=t.restoredSprintLap; t.sprintSaid=t.restoredSprintSaid
  elseif t.opened then t.sprint=false; t.sprintKm=-1; t.sprintLap=0; t.dirty=true
  -- Relecture 164d : app rechargée en pleine course au temps sans décision gardée, fenêtre déjà atteinte : maintenu.
  elseif not t.sprintSeen and frame.started==true and timed and position>=opening then t.sprint=false; t.sprintKm=-1; t.sprintLap=0; t.dirty=true
  else
   local km,lap=M.raceKm(frame)
   if km>=0 then t.sprint=km<=K.sprintMaxKm; t.sprintKm=km; t.sprintLap=lap; t.dirty=true end
   -- Relecture 164e (A3) : course au temps sans meilleur tour exploitable (ancien CSP, tour de moins de
   -- K.fuelLapTimeMin s) quand le meneur a bouclé K.sprintLapsSeen+1 tours : arrêt maintenu, distance inconnue (avant :
   -- fenêtre « en attente » jusqu'à sa fermeture, aucun appel, aucune pénalité, arrêts de stratégie retenus).
   if km<0 and timed and M.leaderLaps(frame)>=K.sprintLapsSeen+1 then t.sprint=false; t.sprintKm=-1; t.sprintLap=0; t.dirty=true end
  end
 end
 t.sprintSeen=true
 -- 2.0.5 c (relecture) : la décision selon la distance ne vaut que tant que la distance décide (byDistance) : le joueur
 -- qui allume lui-même l'arrêt obligatoire après elle (course de K.sprintMaxKm km ou moins, arrêt levé à la première
 -- image) retrouve son arrêt aussitôt (avant : levé jusqu'à la session suivante, interrupteur allumé).
 local sprint=byDistance and t.sprint==true and not csp
 -- Relecture 164d : course au temps encore indécise (estimation possible, fenêtre pas ouverte) : avis de la fenêtre
 -- ajustée et de la course trop courte attendus (jamais donnés avant la décision, jamais avec celui du sprint).
 local undecided=byDistance and t.sprint==nil and timed and active and p.mandatoryStops>0 and not csp and not t.opened and frame.length>0 and frame.sessionMinutes>0
 if not csp and not short and not sprint and active and p.mandatoryStops>0 and (opening~=p.pitWindowOpenPct/100 or closing~=p.pitWindowClosePct/100) and not undecided then
  -- 2.0.5 c (relecture) : clé numérique (au millième, comme avant) : plus de chaîne fabriquée à chaque image.
  local key=math.floor(opening*1000+0.5)*10000+math.floor(closing*1000+0.5)
  if t.effectiveKey~=key then
   t.effectiveKey=key
   if t.note then t.note('INFO',string.format('fenetre d arret ajustee a la longueur de la course: %.0f a %.0f %% (reglee %.0f a %.0f %%), fermee avant le dernier tour',opening*100,closing*100,p.pitWindowOpenPct,p.pitWindowClosePct),-1) end
  end
 end
 -- F1 : deux composés secs obligatoires, sauf course mouillée (pneus pluie ou intermédiaires montés).
 local waived=p.pitCompoundChange and t.wetRace and not raceTyres
 if waived and not t.waived and not sprint and active and p.mandatoryStops>0 then
  if t.note then t.note('INFO','arret obligatoire leve: course mouillee',-1) end
  if p.pitMessage and announce then announce('pitWaived') end
 end
 -- Beta 1.64, lot 4 : course sprint levée avant l'avis de la course trop courte (jamais les deux).
 if sprint then waived=true end
 if short and not waived and not t.shortWaived and not undecided and active and p.mandatoryStops>0 then
  if t.note then t.note('INFO','arret obligatoire leve: course trop courte (aucun tour ouvert avant le dernier)',-1) end
  if p.pitMessage and announce then announce('pitShort') end
 end
 t.shortWaived=short and not waived and not undecided
 waived=waived or short
 t.waived=waived
 -- Beta 1.64, lot 4 : décision dite une fois, course lancée (journal ; message si course sprint).
 if byDistance and t.sprint~=nil and not t.sprintSaid and frame.started==true and not csp then
  t.sprintSaid=true
  t.dirty=true
  if t.note and t.sprint and t.sprintLap>0 then t.note('INFO',string.format('arret obligatoire leve: course sprint estimee a %.1f km (%.0f min, meilleur tour %.1f s, %.0f km au plus)',t.sprintKm,frame.sessionMinutes,t.sprintLap,K.sprintMaxKm),-1) end
  if t.note and t.sprint and t.sprintLap==0 then t.note('INFO',string.format('arret obligatoire leve: course sprint de %.1f km (%d tours, %.0f km au plus)',t.sprintKm,frame.sessionLaps,K.sprintMaxKm),-1) end
  if t.note and not t.sprint and t.sprintKm>=0 then t.note('INFO',string.format('arret obligatoire maintenu: course de %.1f km (plus de %.0f km)',t.sprintKm,K.sprintMaxKm),-1) end
  if t.note and not t.sprint and t.sprintKm<0 then t.note('INFO','arret obligatoire maintenu: distance inconnue avant l ouverture de la fenetre',-1) end
  -- 2.0.3 a : origine de la décision (défaut selon la distance, pas un réglage du pilote).
  if t.note and p.mandatoryByDistance==true then t.note('INFO',string.format('arret obligatoire par defaut selon la distance: %s (%.0f km au plus sans arret)',t.sprint and 'desactive' or 'active',K.sprintMaxKm),-1) end
  -- Relecture 164d : message à l'écran dit à part (jamais pendant les annonces du départ, busy).
  t.sprintShow=t.sprint==true and K.sprintWaiver==true
 end
 t.sprintEmitted=false
 if t.sprintShow and not busy and not csp then
  t.sprintShow=false
  t.sprintEmitted=t.sprint==true and p.pitMessage==true and announce~=nil
  if t.sprint and p.pitMessage and announce then announce('pitSprint',t.sprintKm,K.sprintMaxKm) end
 end
 local mandatory=active and p.mandatoryStops>0 and position>=0 and not waived
 -- A Sprint race measured in minutes has one common clock. In AC's shortened
 -- lap variant give each car the same numbered lap, even across the line.
 local gt=mandatory and not csp and p.series=='GT' -- 2.2.0 : jeux GT ajoutés seulement (le jeu GT de la 2.1.0 n'a pas de série)
 t.gtWindow=gt
 local driverLap=gt and lapRace and (closing-opening)*frame.sessionLaps<2
 if driverLap then
  local a=frame.cars[frame.player]
  if a and a.valid and a.lapValid then position=a.lap/frame.sessionLaps; t.position=position end
 end
 local before=t.state
 -- Beta 1.64 (décision du pilote, constat 5) : course au temps indécise (estimation possible, fenêtre jamais ouverte) :
 -- fenêtre « en attente » jusqu'à la décision (une voiture à K.sprintLapsSeen tours), au plus jusqu'à sa fermeture ; la
 -- décision se prend ainsi avant l'ouverture.
 t.state=not mandatory and 'off' or raceTyres and (not frame.started or timed and refLap<=0) and 'pending' or raceTyres and frame.finished and 'closed' or position<opening and 'pending' or undecided and position<=closing and 'pending' or position<=closing and 'open' or 'closed'
 t.justClosed=before=='open' and t.state=='closed'
 -- Relecture 164e (A4) : ouverture retardée par la décision (fenêtre « en attente » au-delà de son ouverture à l'image
 -- précédente) : appels étalés depuis la position à l'ouverture réelle (t.openedPos, -1 sinon : depuis l'ouverture, comme
 -- avant), annonce seulement si l'arrêt obligatoire du joueur n'est pas déjà fait (compté pendant l'attente).
 if t.state=='open' and not t.opened then
  t.opened=true; t.openedAt=now; t.openedPos=t.heldOpen and position or -1
  local playerDone=t.heldOpen==true and frame.player>0 and t.cars[frame.player].windowStops>=p.mandatoryStops
  if t.note then t.note('INFO',csp and 'fenetre d arret ouverte (CSP)' or string.format('fenetre d arret ouverte: %.0f a %.0f %% de la course',opening*100,closing*100),-1) end
  if p.pitMessage and announce and not playerDone and not raceTyres then if csp then announce('pitOpenCsp') else announce('pitOpen',opening*100,closing*100) end end
 end
 t.heldOpen=t.state=='pending' and position>=opening
 -- 2.0.6 g (décision du pilote du 23 novembre : courses de 5 tours avec arrêt obligatoire, 9 IA sur 19 jamais arrêtées) :
 -- fenêtre ouverte, IA appelées en même temps pour l'arrêt obligatoire : assez pour que celles qui le doivent encore
 -- (comptées à l'image précédente) le fassent dans les tours qui restent avant la fermeture (au moins K.pitConcurrent, au
 -- plus K.pitConcurrentMax) ; fenêtre de CSP, durée du tour inconnue ou peu d'IA à appeler : K.pitConcurrent, comme avant.
 local owing=t.total-t.done
 local callLimit=K.pitConcurrent
 if owing>K.pitConcurrent and t.state=='open' and not csp then
  local laps=nil
  if lapRace then laps=(closing-position)*frame.sessionLaps
  elseif frame.sessionMinutes>0 then local ref=refLap; if ref>0 then laps=(closing-position)*frame.sessionMinutes*60/ref end end
  if laps then callLimit=math.min(K.pitConcurrentMax,math.max(K.pitConcurrent,math.ceil(owing/math.max(1,laps)))) end
 end
 t.done=0; t.total=0
 -- Relecture 1.52 : relais maximal compté depuis le départ (front montant de frame.started), jamais depuis l'attente sur
 -- la grille.
 -- 2.0.5 c (relecture) : durée du premier tour comptée depuis le départ elle aussi (c.lapAt ; avant : depuis le chargement
 -- de la session, attente sur la grille comprise : tours restants d'une course au temps et fenêtre sous-estimés).
 local started=frame.started==true
 local lastLap=lapRace and math.floor(closing*frame.sessionLaps+1e-7) or 0
 local rounds=lapRace and math.max(1,lastLap-math.ceil(opening*frame.sessionLaps-1e-7)+1) or 1
 local pressured=not csp and not raceTyres and mandatory and
  (gt or frame.count-1>rounds*K.pitConcurrentMax)
 local timedDeadline=pressured and not lapRace and refLap>0 and frame.sessionMinutes>0 and position>=closing-refLap/(frame.sessionMinutes*60)
 if started and not t.wasStarted then for i=1,K.maxCars do t.cars[i].lastStop=now; t.cars[i].lapAt=now end end
 t.wasStarted=started
 -- Appels simultanés limités : les IA déjà appelées gardent leur place, les nouvelles attendent.
 local requested=0
 -- Relecture 1.42 : la stratégie (image précédente, cmd.stratCalled) partage la même limite d'appels. Relecture 1.52 :
 -- l'appel d'une IA lente et endommagée (engine.lua, cmd.slowCalled) aussi.
 -- Beta 2.0.4 : demande ignorée par le jeu (M.ignored) : aucune place d'appel retenue.
 for i=1,frame.count do local a=frame.cars[i]; if (t.cars[i].wanted and t.cars[i].identity==(a.identity or a.id) or commands[i].stratCalled or commands[i].sanCalled or commands[i].slowCalled) and not a.pit and not t.cars[i].requestIgnored then requested=requested+1 end end
 for i=1,frame.count do
  local a=frame.cars[i]; local c=t.cars[i]; local cmd=commands[i]
  local identity=a.identity or a.id
  -- 2.1.0 (relecture du 14 décembre) : arrêt demandé tant que la voiture était en piste (règles ou stratégie, image
  -- d'avant : cmd.rulePit est remis à zéro plus bas, c.wanted est effacé à l'arrivée d'un arrêt obligatoire) ; gardé dans
  -- la voie des stands, pour les aléas aux stands.
  -- Tour 2 : jamais un appel pour dégâts ni pour une IA lente (cmd.damageCalled, cmd.slowCalled : arrêts de réparation).
  -- Tour 3 : mémorisé à part (c.repairAsked) : la demande d'AC lue à l'arrivée (a.requestingPit) est aussi celle d'un
  -- appel pour dégâts.
  if not a.pit then c.repairAsked=cmd.damageCalled==true or cmd.slowCalled==true; c.askedTrack=(cmd.rulePit==true or cmd.stratCalled==true) and not c.repairAsked end
  if c.identity~=identity then
   clear(c); c.identity=identity; c.lastStop=now; c.boxed=a.inPitBox==true; c.boxSince=now
   c.windowStops=frame.session==t.restoredSession and t.restored[identity] or 0
   if frame.session==t.restoredSession and raceTyres then TyreRule.restore(t,c) end
  end

  local here=driverLap and a.lapValid and a.lap/frame.sessionLaps or position
  local isOpen=t.state=='open'
  if driverLap then isOpen=here>=opening and here<=closing end
  -- Freeze window eligibility at pit entry. A qualifying entry still needs
  -- a box visit and a pass-through cannot count as service.
  if gt and (a.pit or a.inPitBox) then
   if c.entryOnTime==nil then c.entryOnTime=isOpen and not closed and not a.teleport and started end
  else c.entryOnTime=nil end
  -- Dépannage demandé par l'app (image précédente) ou saut de position : l'arrivée à l'emplacement dans les
  -- K.towWindow s suivantes n'est pas un arrêt (AC peut signaler l'emplacement une image après le saut).
  -- 2.0.8-test2h28 (journaux du 7 décembre : « depannee depuis ? m » à chaque diagnostic ; le dépannage est exécuté à
  -- l'image même où il est demandé, la voiture est déjà à son stand quand cette ligne le voit) : dernière position en
  -- piste gardée à chaque image, reprise quand la voiture a déjà été déplacée.
  local onTrackNow=not a.teleport and not a.pit and not a.inPitBox and a.valid
  if cmd.recover and not onTrackNow and c.seenFrom then c.towFrom=c.seenFrom; c.towLat=c.seenLat end
  if onTrackNow then c.seenFrom=a.splineValid and a.spline or nil; c.seenLat=a.lineLatValid and a.lineLat or a.trackLatValid and a.trackLat or nil end
  if cmd.recover or a.teleport then c.towedAt=now end
  -- Beta 1.58 : dépannage de l'app (jamais compté comme l'arrêt demandé, contrairement à un déplacement par AC ou CSP).
  if cmd.recover then c.appTowAt=now
   -- 2.0.8-test2g (décision du pilote du 6 décembre, questionnaire 4) : d'où l'IA est dépannée (position sur la boucle,
   -- écart à la trajectoire), pour le diagnostic d'une IA restée aux stands (src/engine.lua, M.towBack).
   if not a.teleport and not a.pit and not a.inPitBox then c.towFrom=a.splineValid and a.spline or nil; c.towLat=a.lineLatValid and a.lineLat or a.trackLatValid and a.trackLat or nil end
  end
  -- Beta 1.58 : composé sec roulé en piste, course lancée (règle F1 : un composé différent de ceux déjà roulés).
  if not raceTyres and frame.started and not a.pit and a.compoundIndex~=nil and a.dryCompounds and a.dryCompounds[a.compoundIndex] and not c.usedDry[a.compoundIndex] and a.valid and not a.inPitBox then
   c.usedDry[a.compoundIndex]=true; c.usedCount=c.usedCount+1
  end
  if raceTyres and not waived then TyreRule.inspect(t,c,a,p,frame,now) end
  -- Beta 1.58 : un passage dans la voie des stands finit à sa sortie (un nouveau service redevient possible).
  if not a.pit then c.laneVisit=nil; c.laneStopped=false end
  -- Beta 1.59 (relecture de la 1.58) : passage servi seulement une fois la voiture vraiment arrêtée à son emplacement.
  if a.pit and a.inPitBox and (a.kmh or 0)<=K.tyreStopSpeed and c.laneVisit~=nil then c.laneStopped=true end
  local towed=c.towedAt~=nil and now>=c.towedAt and now-c.towedAt<=K.towWindow
  -- 2.0.8.1 (audit de la course de Spa app coupée du 9 décembre : une IA renvoyée à son stand par AC, jamais ressortie) :
  -- déplacement dans la voie des stands (téléportation relue par le snapshot), pour le suivi du retour ci-dessous.
  if a.teleport and (a.pit or a.inPitBox) then c.jumpAt=now end
  -- Un passage à l'emplacement compte une fois, quelle qu'en soit la raison (météo comprise).
  -- Passage de pénalité d'une IA (drive-through, stop-and-go ; cmd.penaltyPass mis par sanctions.lua, Beta 1.42) : ni
  -- visite (la stratégie et les réparations la prendraient pour leur arrêt), ni arrêt compté, ni arrêt obligatoire.
  local pass=cmd.penaltyPass==true
  -- Beta 1.48 : passage aux stands commencé sous drapeau rouge (mémorisé jusqu'à la sortie de la voie des stands) :
  -- une voiture arrivée à son emplacement après la reprise reste sous la règle du drapeau rouge.
  if a.pit and red then c.redVisit=true elseif not a.pit then c.redVisit=false end
  local underRed=red or c.redVisit==true
  -- Beta 1.49 : entrée de la voie des stands relevée au premier passage d'une voiture venue de la piste (rappel du
  -- joueur avant l'entrée) ; une voiture déjà aux stands à la première image ne compte pas.
  if a.pit and c.wasPit==false and t.entrySpline<0 and a.splineValid and not a.safetyCar and (a.kmh or 0)>=K.pitEntryMinKmh then t.entrySpline=a.spline end
  c.wasPit=a.pit==true
  if a.inPitBox and not c.boxed and pass then
   c.boxed=true; c.boxSince=now; c.passBox=true
   if t.note and not a.player then t.note('INFO',string.format('passage de penalite a l emplacement: %s, non compte comme arret',a.name),i) end
  elseif a.inPitBox and not c.boxed then
   c.boxed=true; c.boxSince=now; c.visit=c.visit+1
   -- Beta 1.58 : deuxième arrivée à l'emplacement sans être sortie de la voie des stands (demande d'arrêt d'AC restée
   -- active, déplacement) : ni arrêt compté, ni nouveau service (pneus, réparations) ; une ligne par voiture.
   local rebox=c.laneVisit~=nil
   -- Beta 1.59 (relecture de la 1.58) : emplacement perdu un instant en y roulant encore (jamais arrêtée depuis l'entrée
   -- de la voie) : même arrivée, service encore permis, jamais un arrêt compté deux fois.
   local flicker=rebox and not c.laneStopped
   if flicker then c.laneVisit=c.visit end
   if not rebox then c.laneVisit=c.visit end
   if (a.kmh or 0)<=K.tyreStopSpeed then c.laneStopped=true end
   local appTowed=c.appTowAt~=nil and now>=c.appTowAt and now-c.appTowAt<=K.towWindow
   if t.note and active and not a.player then t.note('DEBUG',string.format('arrivee a l emplacement: %s, passage %d, demande d arret AC %s, demande de l app %s, deplacee %s',a.name,c.visit,a.requestingPit and 'oui' or 'non',c.wanted and 'oui' or 'non',towed and 'oui' or 'non'),i) end
   if rebox and not flicker and not c.reboxLogged and t.note and not a.player then c.reboxLogged=true; t.note('INFO',string.format('emplacement de nouveau sans sortie de la voie des stands: %s, aucun nouveau service',a.name),i) end
   -- 2.0.6 (passe 35) : arrivée après un dépannage de l'app, ou de nouveau à l'emplacement sans sortie de la voie : suivie
   -- jusqu'à sa sortie de la voie des stands (src/engine.lua, M.towBack) ; un suivi déjà en cours garde son début.
   -- 2.0.8.1 : renvoyée à son stand par AC (déplacée à son emplacement, en course lancée, sans dépannage de l'app) : même
   -- suivi (réveil, replacement, abandon : src/engine.lua, M.towBack) ; une ligne.
   local acBack=K.acBackTrack and profile=='C' and frame.started and not appTowed and c.jumpAt~=nil and now-c.jumpAt<=K.acBackWindow
   if acBack and c.backAt==nil and not a.player and not a.safetyCar and t.note then t.note('INFO',string.format('IA renvoyee a son stand par AC, suivie jusqu a sa sortie: %s',a.name),i) end
   if (appTowed or acBack or rebox and not flicker) and not a.player and not a.safetyCar and c.backAt==nil then c.backAt=now; c.backFree=now; c.backNoted=false; c.backTow=appTowed; c.wakeAt=nil; c.wakeKicks=0 end
   -- Voiture ramenée à son stand par l'app (dépannage, Beta 1.24) ou voiture de sécurité : aucun arrêt compté ; sous
   -- drapeau rouge, toutes les voitures rentrent aux stands : compté comme avant.
   -- Beta 1.58 (course du pilote, fn_imola) : une IA dont l'arrêt est demandé, ramenée à son emplacement (déplacée par
   -- AC ou CSP, dépannée), y est servie (pneus, carburant, réparations) : l'arrêt demandé compte. Avant, il n'était jamais
   -- compté, la demande restait et l'IA était servie en boucle jusqu'à l'arrivée. Sans demande, un dépannage ne compte pas.
   local countedNow=false
   if not rebox and not a.safetyCar and (not towed or red or c.wanted and not appTowed) then
    c.stops=c.stops+1
    -- Arrêt sous drapeau rouge : compté seulement si les règles y permettent un changement de pneus (F1), même avant
    -- l'ouverture de la fenêtre (Beta 1.48 : la F1 n'en a pas) ; jamais sinon. Joueur et changement de composé
    -- obligatoire : compté à la sortie de l'emplacement, seulement si le composé a changé. Relecture 1.52 : jamais après
    -- la fermeture de la fenêtre.
    -- Beta 1.63 (règle réelle de la F1 : aucune fenêtre ; arrêt sous VSC ou voiture de sécurité compté comme un autre) :
    -- changement de composé obligatoire (F1) et neutralisation en course (t.neutralCount, engine.lua) : compté aussi avant
    -- l'ouverture de la fenêtre ; ailleurs, la fenêtre comme avant.
    local early=not underRed and position<opening and p.pitCompoundChange and t.neutralCount==true
    local counts=mandatory and position<=closing and (underRed and p.redFlagWork or not underRed and (position>=opening or early)) and not closed and not (dq and dq[i])
    if gt and not underRed then counts=c.entryOnTime==true and not (dq and dq[i]) end
    if gt then c.doneInWindow=counts==true end
    c.pendingCompound=nil; c.pendingUntil=nil
    -- 2.2.0 (correction de la version de Codex) : avec la règle des deux gommes (raceTyres), src/tyrepolicy.lua ne relève
    -- que des preuves (pneus changés, composés) ; l'arrêt compte quand il est fait, comme en 2.1.0, même gomme illisible
    -- ou changement refusé par AC : jamais un appel à chaque tour. Joueur : compté au changement de composé (2.1.0) ;
    -- Monaco (deux arrêts) : compté aux jeux de pneus changés (src/tyrepolicy.lua).
    if counts and raceTyres then c.setPending=true; c.stopEvidence=false; c.nativeChange=a.changingTyres==true end
    if counts and raceTyres and a.player and p.monacoSets then t.dirty=true
    elseif counts and a.player and p.pitCompoundChange and a.compoundIndex~=nil then c.pendingCompound=raceTyres and c.lastCompound or a.compoundIndex
    elseif counts then c.windowStops=c.windowStops+1; t.dirty=true end
    countedNow=counts
    if counts and early and t.note and active then t.note('INFO',string.format('arret aux stands compte sous neutralisation, avant la fenetre: %s',a.name),i) end
    if t.note and active then t.note('INFO',string.format('arret aux stands%s: %d (dont %d dans la fenetre)%s, %s',a.player and ' du joueur' or '',c.stops,c.windowStops,c.pendingCompound and ', compte au changement de compose (arrivee en '..tyreShort(a,c.pendingCompound)..')' or '',a.name),i) end
   end
   -- Beta 1.58 : demande d'arrêt obligatoire servie sans compter (dépannage de l'app, règles fermées…) : comptée pour la
   -- borne, seulement si du travail y est fait (pneus ; jamais un garage sous drapeau rouge sans travail).
   if c.wanted and not rebox and not countedNow and not a.player and p.pitTyres and (not underRed or p.redFlagWork) then c.requestServices=c.requestServices+1 end
  end
  -- Relecture 1.42 (après correctifs) : un passage de pénalité ne remet pas le relais à zéro (relais maximal).
 if not a.inPitBox and c.boxed then
  c.boxed=false; if not c.passBox then c.lastStop=now end; c.passBox=false
 end
 -- Beta 1.49 (Monza, 5 novembre, 09:55) : composé du joueur suivi de l'arrivée à l'emplacement jusqu'à la sortie de la
 -- voie des stands plus K.pitCompoundGrace s (AC peut mettre le composé à jour après la sortie de l'emplacement) ;
 -- compté dès qu'il diffère du composé d'arrivée, refusé seulement à la fin de ce délai ; composés nommés au journal,
 -- avis du joueur sur l'overlay (arrêt validé, ou même composé).
 if c.pendingCompound~=nil then
  local changed=a.compoundIndex~=nil and a.compoundIndex~=c.pendingCompound
  if changed then
   -- 2.2.0 : compté dès que le composé change, comme en 2.1.0 ; deux gommes (raceTyres) : la règle est remplie, une fois.
   if raceTyres then c.windowStops=math.max(c.windowStops,1) else c.windowStops=c.windowStops+1 end
   t.dirty=true
   local from,to=tyreShort(a,c.pendingCompound),tyreShort(a,a.compoundIndex)
   if t.note and active then t.note('INFO',string.format('arret aux stands du joueur compte: compose change (%s -> %s, %d dans la fenetre)',from,to,c.windowStops),i) end
   notice(t,'counted',from,to,now+K.pitNoticeCounted,c.pendingCompound,a.compoundIndex)
   if announce then announce('pitValidated',c.pendingCompound,a.compoundIndex) end
   c.pendingCompound=nil; c.pendingUntil=nil
  elseif a.pit or a.inPitBox or c.boxed then c.pendingUntil=nil
  elseif not c.pendingUntil then c.pendingUntil=now+K.pitCompoundGrace
  elseif now>=c.pendingUntil then
   local from=tyreShort(a,c.pendingCompound)
   if t.note and active then t.note('INFO',string.format('arret aux stands du joueur non compte: compose inchange (%s -> %s)',from,from),i) end
   notice(t,'same',from,from,now+K.pitNoticeSame,c.pendingCompound,c.pendingCompound)
   if announce then announce('pitNotCounted',c.pendingCompound,c.pendingCompound) end
   c.pendingCompound=nil; c.pendingUntil=nil
  end
 end
  cmd.rulePit=false; cmd.pitHold=false; cmd.pitCompound=-1; cmd.pitVisit=c.visit; cmd.pitRepair=false
  -- Beta 1.64, lot 4 : course sprint, lue par M.compound ici et dans strategy.lua (même image, après).
  cmd.sprintFree=sprint
  -- Beta 1.58 : servie dans ce passage de la voie et sortie de l'emplacement (la demande d'arrêt d'AC peut y être levée).
  local served=c.laneVisit~=nil and c.laneStopped and a.pit and not a.inPitBox
  cmd.laneServed=served
  local first=c.laneVisit==nil or c.laneVisit==c.visit
  c.mandAt=-1
  -- IA disqualifiée (garée à son stand), arrivée ou hors course : ni comptée ni appelée, aucune place d'appel retenue.
  if active and a.valid and a.control and not a.player and not a.finished and not a.safetyCar and not (dq and dq[i]) then
   local want,priority=false,false
   if mandatory then
    t.total=t.total+1
    if c.windowStops>=p.mandatoryStops then t.done=t.done+1
    -- Relecture 1.52 : appel seulement fenêtre ouverte (jamais une fois fermée) ; un seul arrêt obligatoire depuis la
    -- 1.51, placé dans la fenêtre selon la graine.
    elseif isOpen then
     -- Relecture 164e (A4) : depuis l'ouverture réelle quand elle a été retardée par la décision.
     local from=math.max(opening,t.openedPos or -1)
     local span=closing-from
     -- Affinage 1.63 (course courte) : appel au plus tard t.callBy (un tour avant la fermeture effective).
     local at=callPoint(seed,i,from,span,p.mandatoryStops,c.windowStops)
     if callBy and at>callBy then at=callBy end
     want=here>=at
     -- Beta 1.42 (stratégie individuelle) : arrêt obligatoire aligné sur l'arrêt prévu par le stratège s'il tombe plus
     -- tard dans la fenêtre (avancement relu de l'image précédente) ; jamais au-delà de la fin de la fenêtre (moins la
     -- marge de la stratégie).
     local planAt=cmd.stratPlanAt or -1
     if want and not csp and not c.wanted and planAt>here and planAt<closing-span*K.strategyWindowMargin and (not callBy or planAt<=callBy) then want=false end
     -- 2.1.0 (plan pour SpotterEngineer) : point d'appel retenu (graine, ou arrêt prévu par le stratège s'il tombe plus tard).
     c.mandAt=(not csp and planAt>at and planAt<closing-span*K.strategyWindowMargin and (not callBy or planAt<=callBy)) and planAt or at
     if pressured and (timedDeadline or lapRace and here*frame.sessionLaps+1e-7>=lastLap) then
      -- A queue limited to eight *outstanding* requests cannot get a full
      -- field through a single eligible lap. Spread the radio calls early
      -- on that lap. Never defer a request which was already made.
      priority=true
      if lapRace and gt and not c.wanted and a.splineValid and not a.pit then
       local fraction=0.035+0.38*U.unit(seed,i,K.pitSalt)
       if t.entrySpline>0.15 then fraction=math.min(fraction,math.max(0,t.entrySpline-0.18)) end
       want=a.spline>=fraction
      else want=true end
     end
     if raceTyres then
      c.mandAt=TyreRule.call(c,p,opening,closing,callBy,U.unit(seed,i,K.pitSalt+c.windowStops*71),planAt)
      want=position>=c.mandAt and not c.setPending
     end
    -- 2.1.0 (plan pour SpotterEngineer) : fenêtre pas encore ouverte : même point d'appel estimé (même graine, depuis
    -- l'ouverture, ou depuis la position si l'ouverture attend la décision de la course sprint) ; publié seulement.
    elseif t.state=='pending' then
     c.mandAt=raceTyres and TyreRule.call(c,p,opening,closing,callBy,U.unit(seed,i,K.pitSalt+c.windowStops*71),cmd.stratPlanAt or -1)
      or M.mandatoryAt(seed,i,math.max(opening,t.heldOpen and position or -1),closing,callBy,cmd.stratPlanAt or -1,csp,p.mandatoryStops,c.windowStops)
    end
   end
   -- Beta 1.58 : borne propre à la demande d'arrêt obligatoire (jamais la fin de relais) : servie K.pitRequestServiceMax
   -- fois sans être comptée, elle est abandonnée pour la session (une ligne d'avertissement), avant la limite d'appels
   -- (aucune place d'appel retenue, aucune pénalité retardée).
   if want and c.requestServices>=K.pitRequestServiceMax and not a.inPitBox then
    if not c.requestAbandoned and t.note then t.note('WARN',string.format('arret demande abandonne: %s, servie %d fois sans arret compte',a.name,c.requestServices),i) end
    c.requestAbandoned=true
   end
   if c.requestAbandoned then want=false end
   if p.maxStintMin>0 and not c.boxed and now-c.lastStop>=p.maxStintMin*60 and (progress<0 or progress<K.pitLastStint) then want=true end
   if closed and not a.pit then want=false end
   -- Beta 1.58 : servie dans ce passage de la voie et sortie de l'emplacement : plus d'arrêt demandé avant la sortie de la
   -- voie (sinon AC la ramène à l'emplacement en boucle) ; redemandé en piste si l'arrêt n'a pas compté.
   if served then want=false end
   -- Au plus quelques IA appelées en même temps hors de la voie des stands : pas de bouchon à l'entrée.
   c.deferred=false
   -- 2.0.6 g : arrêt obligatoire encore dû : limite adaptée à la fenêtre (callLimit) ; autres appels : K.pitConcurrent.
   -- 2.2.0 (correction) : appel prioritaire de fin de fenêtre borné lui aussi : jamais plus de K.pitConcurrentMax IA appelées
   -- à la fois (LOCK_PIT_CALLS_SHORT_WINDOW_205, LOCK_PIT_PRIORITY_CAP_220A).
   if want and not a.pit and not c.wanted then if priority and requested<K.pitConcurrentMax or requested<K.pitConcurrent or mandatory and c.windowStops<p.mandatoryStops and requested<callLimit then requested=requested+1 else want=false; c.deferred=true end end
   if want and not c.wanted and t.note then t.note('INFO',string.format('arret demande: %s, %s',mandatory and c.windowStops<p.mandatoryStops and 'obligatoire' or 'fin de relais',a.name),i) end
   c.wanted=want
   if not want and not served then c.requestServices=0 end
   cmd.rulePit=want
   cmd.pitHold=a.inPitBox and p.minPitTime>0 and now-c.boxSince<p.minPitTime
   if a.inPitBox and first and p.pitTyres and (not underRed or p.redFlagWork) then cmd.pitCompound=M.compound(a,cmd,p,c.usedDry,c.usedCount) end
  else c.wanted=false; c.deferred=false end
  -- Réparations (Beta 1.20) : en course, à chaque passage d'une IA endommagée à son emplacement (arrêt des règles ou
  -- arrêt natif) ; elle y reste le temps de la réparation. Sous drapeau rouge, seulement si les règles y permettent le
  -- travail (F1), comme les pneus.
  if profile=='C' and p.pitRepair and not pass and first and a.inPitBox and a.valid and a.control and not a.player and not a.safetyCar and (not underRed or p.redFlagWork) and not (dq and dq[i]) then
   if c.repairVisit~=c.visit then c.repairVisit=c.visit; c.repairTime=M.repairTime(a) end
   if c.repairTime>0 then cmd.pitRepair=true; if now-c.boxSince<c.repairTime then cmd.pitHold=true end end
  end
  -- 2.1.0 (cahier des charges, axe 5 : « aléas aux stands ») : en course, à chaque arrêt demandé d'une IA (règles ou
  -- stratégie, c.askedTrack ; demande d'AC), un tirage : écrou lent (K.pitSlowShare des arrêts, K.pitSlowMin à
  -- K.pitSlowMax s) ou incident rare (K.pitRareShare, K.pitRareMin à K.pitRareMax s). Le temps tiré court une fois la
  -- voiture arrêtée, hors service d'AC, en même temps que l'arrêt minimal réglé ; c.extraDone : temps réellement ajouté
  -- (aucune autre retenue), seul retiré de la perte apprise (src/pitloss.lua). Tirage différent à chaque arrêt et à chaque
  -- course (seconde de l'arrivée). Jamais : voiture dépannée ou revenue (c.backAt), réparation, passage de pénalité,
  -- drapeau rouge, voiture arrivée ou disqualifiée, profil Course hors d'une vraie course (t.realRace, posé par le moteur).
  -- Une ligne par arrêt allongé.
  -- Relecture du 14 décembre : état remis à zéro à chaque nouveau passage à l'emplacement, quel qu'il soit.
  if a.inPitBox and c.extraSeen~=c.visit then c.extraSeen=c.visit; c.extraDrawn=nil; c.extraTime=0; c.extraRun=0; c.extraDone=0; c.extraLogged=false; c.repairHold=false end
  if K.pitVariance and profile=='C' and t.realRace~=false and first and not pass and not cmd.pitRepair and not c.backAt and not underRed and a.inPitBox and a.valid and a.control
   and not a.player and not a.safetyCar and not a.finished and not (dq and dq[i]) then
   if c.extraDrawn~=c.visit then
    c.extraDrawn=c.visit
    c.extraAsked=not c.repairAsked and (c.askedTrack==true or a.requestingPit==true)
    local salt=c.visit*31+K.pitSalt+math.floor(now)
    local u=U.unit(seed,i,salt+7); local v=U.unit(seed,i,salt+11)
    c.extraTime=u<K.pitRareShare and K.pitRareMin+(K.pitRareMax-K.pitRareMin)*v or u<K.pitRareShare+K.pitSlowShare and K.pitSlowMin+(K.pitSlowMax-K.pitSlowMin)*v or 0
   end
   -- Tour 2 de la relecture : réparation d'une panne par la stratégie (c.repairHold, posé à l'image d'avant) : aléa
   -- annulé ; le temps ne court pas non plus pendant une réparation d'AC ; ligne et compte à la fin, avec le temps
   -- réellement ajouté (rien si l'arrêt minimal ou une autre retenue l'a couvert : moins de K.pitExtraMin s).
   if c.repairHold then c.repairHold=false; c.extraTime=0; c.extraDone=0 end
   if c.extraAsked and c.extraTime>0 and c.extraRun<c.extraTime and not a.servingNative and not a.repairingNative and (a.kmh or 0)<=K.tyreStopSpeed then
    if not cmd.pitHold then c.extraDone=c.extraDone+stepDt end
    c.extraRun=c.extraRun+stepDt
    cmd.pitHold=true
    if c.extraRun>=c.extraTime and not c.extraLogged then
     c.extraLogged=true
     if c.extraDone>=K.pitExtraMin then
      t.extraCount=(t.extraCount or 0)+1; t.extraTotal=(t.extraTotal or 0)+c.extraDone
      if t.note then t.note('INFO',string.format('stands: arret de %s allonge de %.1f s (%s)',a.name,c.extraDone,c.extraTime>=K.pitRareMin and 'incident' or 'ecrou lent'),i) end
     else c.extraDone=0 end
    end
   end
  end
 end
end
-- Carburant (Beta 1.12). Consommation et durée du tour apprises sur chaque tour complet sans passage aux stands ;
-- gardées par modèle et par circuit pour les sessions suivantes (plein du départ) ; sinon l'estimation d'AC.
-- Relecture 1.52 : clé du modèle (circuit|voiture) gardée par voiture, refaite seulement quand l'un ou l'autre change
-- (jamais une chaîne par IA et par image).
local function modelKey(c,frame,a)
 local rate,layout=frame.fuelRate or 1,frame.layout or ''
 if c.keyTrack~=frame.track or c.keyId~=a.id or c.keyLayout~=layout or c.keyRate~=rate or c.keyLength~=frame.length then
  c.keyTrack,c.keyId,c.keyLayout,c.keyRate,c.keyLength=frame.track,a.id,layout,rate,frame.length
  c.key=(frame.track or '')..(layout~='' and ':'..layout or '')..'|'..(a.id or '')..(rate~=1 and '@'..rate or '')
 end
 return c.key
end

-- AC returns zero before a fuel estimate is available. Query each model
-- at most once and keep slow INI reads away from the driving loop.
local function estimate(t,frame,a)
 if not frame.readConsumption or not a.id or a.id=='' or (frame.length or 0)<=0 then return 0 end
 local entries=t.economy
 if not entries then entries={}; t.economy=entries end
 local km=entries[a.id]
 if km==nil then
  if (t.dataReads or 0)>=2 then return 0 end
  t.dataReads=(t.dataReads or 0)+1
  local ok,value=pcall(frame.readConsumption,a.index)
  km=ok and U.finite(value) and value>=0.15 and value<=60 and value or 0
  entries[a.id]=km
 end
 if km==0 then return 0 end
 local liters=frame.length*0.001/km*(frame.fuelRate or 1)*1.1
 return liters>0 and liters<(a.maxFuel or 0)*K.fuelLapShare and liters or 0
end
function M.consumption(t,c,frame,a,canRead)
 if (frame.fuelRate or 1)<=0 then return 0 end
 if c and (c.perLap or 0)>0 then return c.perLap end
 local model=c and t and t.models and t.models[modelKey(c,frame,a)]
 if model and model.perLap>0 and (not model.length or model.length==frame.length) then return model.perLap end
 if (a.fuelPerLap or 0)>0 then return a.fuelPerLap end
 return canRead and t and estimate(t,frame,a) or 0
end
-- Relecture 1.52 : durée du tour apprise quel que soit le réglage du carburant (fuel faux : carburant laissé à AC,
-- consommation coupée ou inconnue) ; la consommation seulement avec fuel.
local function learn(t,c,a,frame,now,fuel)
 if a.lap~=c.fuelLap then
  if c.fuelLap>=0 and a.lap==c.fuelLap+1 and not c.pitLap and not a.pit then
   if fuel and c.fuelAt>0 then
    local used=c.fuelAt-a.fuel
    if used>0 and used<a.maxFuel*K.fuelLapShare then c.perLap=c.perLap>0 and c.perLap+(used-c.perLap)*K.fuelAlpha or used end
   end
   local lap=now-c.lapAt
   if lap>=K.fuelLapTimeMin then c.lapTime=c.lapTime>0 and c.lapTime+(lap-c.lapTime)*K.fuelAlpha or lap end
   if fuel and c.perLap>0 and c.lapTime>0 then
    local key=modelKey(c,frame,a); local model=t.models[key]
    if not model then model={}; t.models[key]=model end
    model.perLap=c.perLap; model.lapTime=c.lapTime; model.length=frame.length
   end
  end
  -- Relecture 1.42 : un tour neutralisé (voiture de sécurité, VSC, FCY, drapeau rouge ; t.neutral mis par strategy.lua)
  -- n'apprend rien : sa consommation ferait arriver l'arrêt trop tard ensuite.
  c.fuelLap=a.lap; c.fuelAt=fuel and a.fuel or -1; c.lapAt=now; c.pitLap=a.pit==true or t.neutral==true
 elseif a.pit or t.neutral then c.pitLap=true end
end
-- Tours restants de la voiture : course aux tours, sinon temps restant au rythme appris (+1 tour : la ligne après la
-- fin du temps) ; -1 inconnu.
local function lapsLeft(frame,a,lapTime)
 if frame.sessionLaps>0 and not frame.timedRace then return math.max(0,frame.sessionLaps-a.lap) end
 if frame.sessionMinutes>0 and lapTime>0 then return math.ceil(frame.left/lapTime)+1 end
 return -1
end
M.lapsLeft=lapsLeft
-- Ravitaillement : tours jusqu'au prochain arrêt prévu (relais maximal), sinon jusqu'à l'arrivée. Relecture 1.52 : un
-- seul arrêt obligatoire depuis la 1.51, aucune tranche suivante à viser.
local function stintLaps(p,lapTime,left)
 local laps=left
 if p.maxStintMin>0 and lapTime>0 then laps=math.min(laps,math.max(1,math.floor(p.maxStintMin*60/lapTime))) end
 return laps
end
-- Décisions : cmd.fuelSet (plein de course avant le départ, sans ravitaillement prévu), cmd.fuelTarget (carburant
-- demandé à un arrêt forcé : règles, météo, drapeau rouge) et cmd.fuelLaps (tours avant un arrêt natif de secours).
-- Sous drapeau rouge, rien n'est ajouté sauf pour finir (ravitaillement interdit en F1 et en WEC).
-- Beta 2.0.4 (décision du pilote ; journaux d'un joueur : douze IA appelées pendant toute la course, aucune entrée aux
-- stands) : demande d'arrêt finale de l'image (règles, stratégie, dégâts, sanctions) tenue K.pitIgnoredLaps tours par une
-- IA restée en piste : le jeu l'ignore. Une ligne d'avertissement par voiture, compteur pour l'accueil, demande abandonnée
-- pour la session (sans pénalité : l'arrêt obligatoire ne lui est plus demandé). Jamais sous drapeau rouge (retour aux
-- stands de la procédure).
function M.ignored(t,frame,commands,red)
 for i=1,frame.count do
  local a=frame.cars[i]; local c=t.cars[i]; local cmd=commands[i]
  if not (a.valid and a.control and not a.player and not a.finished) or a.pit or red then c.askLap=nil
  elseif cmd.rulePit and c.identity==(a.identity or a.id) then
   -- Tours comptés un par un (passage de la ligne) : un saut du compteur (dépannage, rechargement) ne compte pas.
   local lap=a.lap or 0
   if c.askLap==nil then c.askLap=lap; c.askLaps=0 elseif lap==c.askLap+1 then c.askLap=lap; c.askLaps=c.askLaps+1 elseif lap~=c.askLap then c.askLap=lap end
   if not c.requestIgnored and c.askLaps>=K.pitIgnoredLaps then
    c.requestIgnored=true; t.ignoredCount=(t.ignoredCount or 0)+1
    c.requestAbandoned=true
    if t.note then t.note('WARN',string.format('arret demande ignore par le jeu: %s, %d tours sans entrer aux stands, demande abandonnee',a.name,K.pitIgnoredLaps),i) end
   end
   if c.requestIgnored then cmd.rulePit=false; cmd.slowCalled=false end
  else c.askLap=nil end
 end
end
function M.fuel(t,frame,commands,p,profile,now,red)
 local mode=p.pitFuel
 local running=(profile=='Q' or profile=='P') and p.qualiRuns and p.realisticPace
 local learning=(profile=='C' or running) and not frame.online and not frame.replay
 local on=learning and (running or mode~='ac') and (frame.fuelRate or 1)>0
 for i=1,frame.count do
  local a=frame.cars[i]; local c=t.cars[i]; local cmd=commands[i]
  cmd.fuelTarget=-1; cmd.fuelLaps=0; cmd.fuelSet=-1
  local eligible=learning and a.valid and a.control and not a.player and not a.safetyCar and not a.finished
  local fuel=eligible and (a.fuel or -1)>=0 and (a.maxFuel or -1)>0
  -- Relecture 1.52 : durée du tour apprise pour toute IA en course (tours restants d'une course chronométrée, ici et
  -- dans strategy.lua), même carburant laissé à AC ou consommation coupée.
  if eligible and not (on and fuel) then learn(t,c,a,frame,now,false) end
  if on and fuel then
   -- Keep fractional opening laps, pit visits and caution laps out of the model.
   local first=c.fuelLap<0
   local bad=p.realisticPace and (a.teleport or a.offtrack or a.lapValid==false or t.neutral)
   if bad then c.pitLap=true end
   learn(t,c,a,frame,now,true)
   if bad or p.realisticPace and first and (a.spline or 0)>0.08 then c.pitLap=true end
  end
  if on and fuel and profile=='C' then
   local model=t.models[modelKey(c,frame,a)]
   local perLap=M.consumption(t,c,frame,a,p.realisticPace and not frame.started)
   local lapTime=c.lapTime>0 and c.lapTime or model and model.lapTime or 0
   local left=lapsLeft(frame,a,lapTime)
   -- 2.2.0 (relecture du 22 déc.) : avant le départ, la course entière. Au changement de séance, AC laisse 1 à 5 s le compteur
   -- de tours de la séance d'avant : après des qualifications, le plein (écrit une seule fois) était calculé pour la course
   -- moins ces tours (Spa, 17 décembre : 11 IA sur 21 parties avec 14 à 19 L, à sec après quelques tours).
   if not frame.started then
    left=frame.sessionLaps>0 and not frame.timedRace and frame.sessionLaps or frame.sessionMinutes>0 and lapTime>0 and math.ceil(frame.sessionMinutes*60/lapTime)+1 or -1
   end
   if perLap>0 and left>=0 then
    local reserve=perLap*K.fuelReserveLaps
    if not frame.started then
     if mode=='plan' then
      local full=math.min(a.maxFuel,left*perLap*K.fuelMargin+reserve)
      if full>a.fuel+K.fuelStep then cmd.fuelSet=full end
     end
    -- 2.2.0 (correction de la version de Codex) : pas de coupure « sans ravitaillement » (noRefuel) ici. En mode « plan »,
    -- la cible est déjà bornée au carburant à bord : rien d'ajouté quand le plein tient jusqu'à l'arrivée, seulement le
    -- manque sinon (réservoir trop court) ; jamais une panne sèche provoquée par l'app (LOCK_NO_REFUEL_NEVER_DRY_220A).
    elseif cmd.rulePit or cmd.weatherManaged and cmd.weatherPit then
     local laps=left
     if mode=='refuel' and not red then laps=stintLaps(p,lapTime,left) end
     -- Beta 1.42 : arrêt du stratège, carburant pour son relais suivant (marge réglée comprise), au plus jusqu'à l'arrivée.
     if mode=='refuel' and not red and (cmd.stratLaps or 0)>0 then laps=math.min(left,cmd.stratLaps+math.ceil(p.strategyFuelMarginLaps or 0)) end
     local target=U.clamp(laps*perLap*K.fuelMargin+reserve,a.fuel,a.maxFuel)
     cmd.fuelTarget=target; cmd.fuelLaps=math.max(1,math.floor((target-reserve)/perLap))
    end
   end
  end
 end
end
-- Arrêts obligatoires déjà faits, conservés à travers un rechargement de l'app au cours de la même session.
function M.serialize(t,session)
 local rows={tostring(session)}
 for i=1,K.maxCars do
  local c=t.cars[i]
  if c.identity~='' and c.identity:match('^[%w_%-]+$') then
   if c.windowStops>0 then rows[#rows+1]=c.identity..','..c.windowStops end
   if t.tyreRule then TyreRule.append(rows,c) end
  end
 end
 -- Relecture 164d : décision de la course sprint (levée 0|1, km, tour retenu, dite 0|1) ; « * » : jamais pris pour une voiture.
 if t.sprint~=nil then rows[#rows+1]=string.format('*sprint,%d,%.3f,%.3f,%d',t.sprint and 1 or 0,t.sprintKm,t.sprintLap,t.sprintSaid and 1 or 0) end
 -- Relecture 164e (A2) : course encore indécise : « u » (jamais lu par le motif de la décision ni par celui des voitures).
 if t.sprint==nil then rows[#rows+1]='*sprint,u' end
 if t.tyreShort~=nil then rows[#rows+1]='*short,'..(t.tyreShort and 1 or 0) end
 return table.concat(rows,'\n')
end
-- Redémarrage de la session : les arrêts mémorisés avant le rechargement ne valent plus.
function M.forget(t) t.restored={}; t.tyreHistory=nil; t.restoredUndecided=false; t.restoredSession=-1; t.restoredSprint=nil; t.restoredShort=nil end
function M.restore(t,text,session)
 if type(text)~='string' or #text>K.maxZoneBytes or tonumber(text:match('^(%d+)'))~=session then return end
 t.restoredSession=session
 -- Relecture 1.52 : un seul arrêt obligatoire depuis la 1.51.
 for identity,stops in text:gmatch('\n([%w_%-]+),(%d+)') do t.restored[identity]=math.min(2,tonumber(stops)) end
 TyreRule.load(t,text)
 -- Relecture 164d : décision de la course sprint de la même session, appliquée par M.update (après M.reset).
 local lifted,km,lap,said=text:match('\n%*sprint,([01]),(%-?[%d%.]+),([%d%.]+),([01])')
 t.restoredSprint=nil
 if lifted then t.restoredSprint=lifted=='1'; t.restoredSprintKm=tonumber(km) or -1; t.restoredSprintLap=tonumber(lap) or 0; t.restoredSprintSaid=said=='1' end
 -- Relecture 164e (A2) : course encore indécise à la sauvegarde (même session) : la règle de l'ancienne sauvegarde
 -- (« fenêtre atteinte : maintenu ») ne vaut pas.
 t.restoredUndecided=text:find('\n*sprint,u',1,true)~=nil
 local short=text:match('\n%*short,([01])'); t.restoredShort=nil; if short then t.restoredShort=short=='1' end
end
-- Relecture 164d : message de la course sprint émis dans cette image puis écarté par un plus important (engine.lua, avant
-- Incidents.flushHeld) : redemandé, dit dès que le départ et les messages se sont tus.
function M.confirmSprint(t,m)
 if not t.sprintEmitted then return end
 t.sprintEmitted=false
 if not (m.messageKind=='pitSprint' and m.messageFrame==m.frameId) then t.sprintShow=true end
end
-- Beta 1.62 (règles de la course : priorité dans la voie des stands) : une IA arrêtée à son emplacement attend
-- (cmd.pitHold) qu'une voiture déjà lancée dans la voie (plus de K.boxLaneKmh km/h, hors emplacement) et à moins de
-- K.boxReleaseGap m derrière l'emplacement soit passée ; au plus K.boxReleaseMax s par passage à l'emplacement. Appelé
-- après les autres modules (dernier à écrire cmd.pitHold) ; tous les profils.
function M.releaseGuard(t,frame,cmds,now,log)
 if frame.length<=0 then return end
 local rel=t.release; if not rel then rel={}; t.release=rel end
 for i=1,frame.count do
  local a=frame.cars[i]; local cmd=cmds[i]
  local r=rel[i]; if not r then r={since=-1,readyAt=-1,logged=false}; rel[i]=r end
  if not (a.valid and a.inPitBox) then r.since=-1; r.readyAt=-1; r.logged=false
  elseif a.control and not a.player and not a.safetyCar and a.splineValid and not cmd.pitHold then
   -- Beta 1.62 (relecture 162v, point 3) : la voiture est prête à partir dès qu'elle bouge à son emplacement (fin du
   -- service d'AC) ; pendant le service, immobile, aucune retenue et aucun temps compté. La retenue la reprend jusqu'à
   -- K.boxReleaseCatch km/h, au plus K.boxReleaseMax s à partir de la première voiture vue dans la voie.
   if r.readyAt<0 and a.kmh>K.boxReleaseStill then r.readyAt=now end
   if r.readyAt>=0 and a.kmh<=K.boxReleaseCatch then
   local who=0
   for j=1,frame.count do
    local b=frame.cars[j]
    if j~=i and b.valid and b.pit and not b.inPitBox and b.splineValid and b.kmh>=K.boxLaneKmh then
     local d=U.spline(a.spline-b.spline)*frame.length
     if d>0 and d<=K.boxReleaseGap then who=j; break end
    end
   end
   if who>0 then
    if r.since<0 then r.since=now end
    if now-r.since<K.boxReleaseMax then
     cmd.pitHold=true
     if not r.logged then r.logged=true; U.log(log,now,'INFO',string.format('voie des stands: %s attend que %s passe avant de quitter son emplacement',a.name,frame.cars[who].name),i) end
    end
   else r.since=-1 -- Relecture 1.62 (S4) : personne dans la voie : la retenue suivante repart de zéro
   end
   end
  end
 end
end
-- 2.0.7 (course du pilote du 3 décembre, décision du pilote du 3 décembre) : dépannage de l'app en cours pour la voiture i
-- (K.towWindow s depuis la dernière demande, c.appTowAt) : src/engine.lua y garde l'abandon en attente.
function M.towHeld(t,i,now) local c=t and t.cars[i]; return c~=nil and c.appTowAt~=nil and now>=c.appTowAt and now-c.appTowAt<=K.towWindow end
return M
