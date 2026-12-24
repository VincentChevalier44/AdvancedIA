-- Incidents de piste, drapeaux jaunes et neutralisations : décisions pures. Lecture dans snapshot, écritures dans applier.
local U=require('src/util')
local Progress=require('src/raceprogress')
local K=require('src/config').K
local Delta=require('src/delta')
local Grid=require('src/grid')
-- Relecture 2.0.4 (B2) : tours du meneur avec le repli de la 2.0.3 (src/pits.lua) : même compteur partout.
local Pits=require('src/pits')
local min,max=math.min,math.max
local M={}
-- Beta 1.63 (course du pilote à Suzuka : 70 incidents au même virage, point difficile armé mais IA toujours trop
-- rapides ; carnage sans drapeau rouge, « piste encore passable »). Zone dangereuse : un point difficile armé plafonne
-- la vitesse des IA de dangerBefore m avant à K.hotspotMeters m après lui, à (1 - dangerPct[niveau]) fois leur allure
-- apprise à chaque endroit ; niveau relevé après dangerRaise nouveaux incidents tout près. Drapeau rouge sur carnage :
-- au moins carnageCars voitures accidentées ou arrêtées dans les mêmes carnageSpan m en moins de carnageWindow s.
-- Correctif 1.63 (relance après drapeau rouge, Suzuka du 13 novembre) : releaseDist / releaseMax : IA retenues aux stands
-- jusqu'à ce que la voiture de sécurité ait roulé releaseDist m en piste (au plus releaseMax s).
-- leaveStill : tour de relance : encore immobile à son emplacement ce délai (s) après sa libération : posée (Imola, 13
-- novembre : 10 s à 0 km/h pendant que les IA sortaient avant elle).
-- calm : voie des stands calme ce délai (s) avant la reprise.
local RK={releaseDist=150,releaseMax=30,leaveStill=4,calm=3}
local DK={dangerBefore=150,dangerPct={0.04,0.07},dangerRaise=2,carnageCars=5,carnageSpan=200,carnageWindow=60,carnageStill=10}
M.DK=DK
-- Beta 1.64, lot 5 (décisions du pilote du 13 novembre : procédures de la voiture de sécurité). Dédoublement : settle
-- s entre la file formée et la première autorisation (zigzags éteints avant) ; une attardée a un tour de voiture de
-- sécurité à K.scNominalKmh (borné à passMin..passMax s) pour la doubler ; budget s au plus depuis la file formée ; au
-- moins minLaps tours restants ; la voiture de sécurité attend son passage de la ligne au plus doneLaps tours ;
-- l'autorisée roule au plus rel km/h plus vite que la voiture qu'elle double. Arrivée neutralisée : damier attendu
-- finalCross s au passage du meneur ; borne lointaine finalMax tours mesurés ; tenue après le damier du meneur au plus
-- holdLaps tour à K.scNominalKmh.
local SK={settle=2,passMin=60,passMax=180,budget=600,minLaps=3,doneLaps=1.5,rel=30,finalCross=3,finalMax=3,holdLaps=1}
M.SK=SK
-- Beta 1.60 (correctif, pont) : une voiture roule à contresens quand elle avance nez en premier contre le sens de la
-- piste : son déplacement depuis l'image précédente (lastX, lastZ) va dans le sens de son cap. Une voiture qui recule
-- (quitte un mur en marche arrière) est dans le bon sens. Utilisé ici et par src/sanctions.lua (drapeau noir).
function M.noseFirst(a,lastX,lastZ) return (a.x-lastX)*a.lx+(a.z-lastZ)*a.lz>0 end
-- 2.0.8 (course du pilote du 7 décembre, test2h12 : après la reprise du drapeau rouge, une IA arrêtée dans la voie des
-- stands, puis quatre IA intactes restées à leur emplacement jusqu'à la fin, rien de l'app ne les retenant ; décision
-- du pilote du 7 décembre, « Réveil puis pose en piste ») : état du secours de chaque voiture de la liste de sortie.
-- phase : '' surveillée, 'place' pose en piste demandée, 'done' fini (sortie, posée, abandonnée ou hors du secours).
local rescueTimes={'moved','held','kick','placeSince','seenAt'}
local function rescueClear(r)
 r.phase=''; r.active=false; r.wrote=false; r.moved=-math.huge; r.held=-math.huge; r.kick=-math.huge; r.kicks=0
 r.placeSince=-math.huge; r.seenAt=-math.huge; r.target=-1; r.serial=(r.serial or 0)%K.counterMax+1; r.laps=-1
end
local function clearCar(c)
 c.onsetAt=nil; c.onsetOn=false -- 2.0.9.1 : début de dérive oublié avec l'incident
 c.incident=false; c.dismissed=false; c.parked=false; c.since=0; c.spline=0; c.onTrack=false; c.clearedAt=-math.huge; c.wrong=0; c.spin=0; c.contact=false; c.lastSpline=-1; c.calm=0
 c.still=0; c.halt=0; c.moved=false; c.fresh=true; c.slow=0; c.counted=false; c.lastCrash=-math.huge; c.window=0; c.windowStart=-math.huge; c.crashAt=-math.huge; c.holding=false; c.crawl=false; c.edge=false; c.holdUntil=0; c.holdMax=0; c.announced=false
 c.restart=false; c.restartLast=0; c.stuckFor=0; c.anchorX=math.huge; c.anchorZ=math.huge
 -- Beta 1.63 : redémarrage d'une IA accidentée qui peut encore rouler (rejoin).
 c.zoneOpen=false; c.zoneOpenAt=0; c.zoneDouble=false; c.zoneDoubleAt=-math.huge; c.zoneSingleAt=-math.huge
 c.rejoining=false; c.rejoinTries=0; c.rejoinId=c.rejoinId or 0; c.rejoinNext=-math.huge; c.rejoinSince=nil; c.rejoinX=0; c.rejoinZ=0; c.cannot=nil; c.noRetireNoted=false
 -- Beta 1.60 : surveillance de la voiture de sécurité (derrière elle, l'a doublée, vue devant elle).
 c.scBehind=false; c.scPassed=false; c.scPassedAt=-math.huge; c.scAhead=false; c.scLift=false
 -- Beta 1.60 : voiture en difficulté sous drapeau (src/director.lua) : dépassement permis.
 c.trouble=false
 -- Beta 1.59 : vitesse au début de la glissade, tête-à-queue confirmé (perte de vitesse), zone double (arrêtée ou au pas).
 c.spinFrom=0; c.spun=false; c.double=false; c.backOn=0; c.hotspotFed=false; c.dangerFed=false
 -- 2.0.6 r (passe 15) : voiture seule hors de la trajectoire au délai d'incident majeur (jaune local) : écart lu, ligne
 -- du journal déjà écrite pour cet incident.
 c.offPending=false; c.offLat=0; c.offNoted=false
 -- Beta 1.63 : début du dernier accident (tête-à-queue ou arrêt) et endroit, pour le drapeau rouge sur carnage.
 c.wreckAt=-math.huge; c.wreckSpline=0
 -- Beta 1.64 (lot 2) : départ avorté : voiture à l'origine (marque), place de la grille avortée, retenue sur place.
 c.abortMark=false; c.abortSlot=0; c.abortHold=false; c.abortHoldAt=0
 -- Beta 1.64 (lot 5) : autorisée ou dédoublée pendant le dédoublement ; exemptée des règles à cette image (recalculé).
 c.unlapOut=false; c.scFree=false
 -- 2.0.8-test2h5 : attardée entre la voiture de sécurité et le meneur, autorisée à la doubler (voir M.watchSafety) ;
 -- ligne du journal déjà écrite.
 c.scWave=false; c.waveNoted=false
 -- 2.0.5 e (relecture) : voiture immobile que la file du tour de formation n'attend plus (publié par src/convoy.lua).
 c.formStuck=nil
 -- 2.0.6 (passe 25) : chaîne d'incidents de la voiture (rendue par M.hotspotNote), nil : aucune.
 c.chainId=nil
 -- 2.0.6 (passe 31) : IA jugée hors d'état de rouler (verdict « ne peut plus rouler » gardé jusqu'à son dépannage),
 -- heure du verdict, dépannage permis à cette image, neutralisation qu'elle demande à cette image.
 c.unfit=nil; c.unfitAt=-math.huge; c.unfitTow=false; c.unfitMajor=false
end
-- Beta 1.64 (lot 5) : dédoublement remis à zéro (aucune autorisée, aucune exemptée).
local function unlapClear(t)
 t.unlapState='none'; t.unlapCar=0; t.unlapN=0; t.unlapK=0; t.unlapRelease=false
 t.unlapTail=0; t.waved=false
 for i=1,K.maxCars do t.cars[i].unlapOut=false; t.cars[i].scFree=false; t.cars[i].scWave=false; t.cars[i].waveNoted=false end
end
function M.new()
 local t={cars={},zones={},zoneCount=0,activeCount=0,holdCount=0,neutral=false,neutralMode='local',neutralSince=0,neutralUntil=0,
  safety=0,safetyPhase='none',safetySince=0,safetyStill=0,safetyFailed=false,safetyLeft=false,started=0,held=0,onTrack=0,red=false,redSince=0,redCancelled=false,reds=0,redTotal=0,redInPits=0,
  greenUntil=-math.huge,playerZone=false,playerInside=false,playerToZone=0,playerLead=0,playerNoPass=false,playerZoneSlot=0,suppressed={queue=0,spawn=0,crawl=0},playerDistance=0,redEnd=-math.huge,redMax=0,neutralEnd=-math.huge,frameId=0,messagePriority=0,messageFrame=-1,
  playerFlag=false,playerYellow=false,focusYellow=false,playerWarn=false,playerWarnDistance=0,playerWarnSlot=0,playerZoneDouble=false,slipperyUntil=-math.huge,messageId=0,messageKind='',messageValue=0,messageExtra=0,messageText='',
  standing='none',gridReady=false,gridWhy='',gridLit=0,gridSlot=0,gridGap=0,gridPit=false,gridPlaced=false,gridPassed=false,jumpUntil=-math.huge,
  relaunchLeader=0,relaunchSpline=0,relaunchTravel=0,relaunchSpanUntil=-math.huge,
  formation=false,formationKind='',formationAborted=false,formationExtra=0,formationKmh=0,rollGo=false,rollCall=false,relaunchToLine=math.huge,
  relaunch=false,escalated=false,ending=false,endingUntil=0,restart=false,restartSince=0,playerRestart=false,pitsClosed=false,releaseAt={},
  gate={},gateSince={},openedAt={},exitMoved={},boxNoted={},rescue={},positionCap=false,releaseTotal=0,releaseDoneAt=-math.huge,releaseList={},releaseN=0,redOrder={},redRank={},redOrderN=0,restored={},junction=-1,
  safetyPlaceSince=-math.huge,safetyTarget=-1,safetyRef=0,safetyFrom='',safetySlow=false,safetyLastSpline=-1,parkingSince=-math.huge,firstOut=0,firstOutSpline=0,
  restartRank=0,restartAhead=0,restartState='',restartTarget=0,
  -- Beta 1.59 : incidents récents (point difficile) et points difficiles armés.
  recent={},recentN=0,hotspots={},hotspotN=0,hotspotSeen={},hotspotPause=false,hotspotForget=K.hotspotForget}
 -- Beta 1.64 (lot 2) : départs avortés de suite, tour en plus à armer, départ lancé imposé, marques et retenues.
 t.startAborts=0; t.startAbortPending=false; t.startAbortRoll=false; t.abortMarks=0; t.abortHolds=0
 -- Beta 1.64 (lot 5) : dédoublement (liste figée préallouée) et arrivée neutralisée.
 t.unlapList={}; t.unlapTried=false; t.unlapDone=0; t.unlapAt=-math.huge; t.unlapNext=-math.huge; t.unlapUntil=-math.huge; t.unlapDoneAt=-math.huge; t.unlapLast=-1
 t.scFinal=false; t.scFinalOff=false; t.scFinalAt=-math.huge; t.scFinalLaps=0; t.scCrossAt=-math.huge; t.scCrossLeft=0; t.scExtra=false; t.scFlagAt=-math.huge; t.leadLaps=-1; t.leadLapAt=-math.huge; t.leadLapDur=0
 -- Relecture 164e : tours du meneur au temps écoulé (course au temps, -1 : du temps reste), dernière voiture de la file.
 t.zeroLaps=-1; t.unlapTail=0
 for i=1,K.maxCars do
  t.unlapList[i]=0
  t.releaseAt[i]=-math.huge; t.gate[i]=false; t.gateSince[i]=-math.huge; t.openedAt[i]=-math.huge; t.exitMoved[i]=-math.huge; t.boxNoted[i]=false
  t.rescue[i]={}; rescueClear(t.rescue[i])
  local c={identity=''}; clearCar(c); c.crashes=0; t.cars[i]=c
  t.zones[i]={slot=0,spline=0,onTrack=false}
 end
 for k=1,K.hotspotRecent do t.recent[k]={spline=0,at=-math.huge} end
 unlapClear(t)
 return t
end
-- Beta 1.48 : ordre figé au drapeau rouge (sortie des stands, grille, overlay, dépassements permis pour reprendre sa
-- place) : effacé quand toutes les voitures ont franchi la ligne, à l'extinction des feux ou au drapeau rouge suivant.
local function clearOrder(t)
 t.redOrderN=0; for i=1,K.maxCars do t.redRank[i]=nil end
 for key in pairs(t.restored) do t.restored[key]=nil end
 if t.restoreBehind then for key in pairs(t.restoreBehind) do t.restoreBehind[key]=nil end end
 t.restartRank=0; t.restartAhead=0; t.restartState=''; t.restartTarget=0
end
M.clearOrder=clearOrder
-- Relecture 1.52 : rappels et avis des stands du joueur (écrits par engine.lua, lus par le panneau et le pont) vidés au
-- changement de session et app à l'arrêt (jamais ceux de la session précédente).
local noTyres={}
function M.clearPlayerPit(t)
 t.playerPitDue=0; t.playerPitRemind=false; t.playerPitShowRemind=false; t.playerPitCompound=false; t.playerPitHint=false; t.playerTyre=''; t.playerTyreOthers=noTyres
 t.playerPlan=''; t.playerPlanned=''; t.playerPlanNotice=false; t.playerPitNotice=''; t.playerPitFrom=''; t.playerPitTo=''
end
function M.reset(t)
 t.heldKind=nil
 M.clearPlayerPit(t)
 for i=1,K.maxCars do clearCar(t.cars[i]) end
 t.zoneCount=0; t.activeCount=0; t.holdCount=0; t.neutral=false; t.neutralUntil=0; t.playerFlag=false; t.playerYellow=false; t.playerWarn=false; t.playerWarnSlot=0; t.playerWarnDistance=0; t.safetyPhase='none'; t.red=false; t.onTrack=0; t.playerZone=false; t.playerInside=false; t.slipperyUntil=-math.huge
 t.scPitLap=nil; t.previousMode=nil
 t.safetyStill=0; t.safetyFailed=false; t.safetyLeft=false; t.exitLeftAt=-math.huge; t.safetyReturnAt=-math.huge; t.safetyHide=false; t.scLeadAnnounced=false; t.restartWas=''; t.restartTargetWas=0; t.escalated=false; t.relaunch=false; t.ending=false; t.restart=false; t.playerRestart=false; t.pitsClosed=false
 for i=1,K.maxCars do t.releaseAt[i]=-math.huge; t.gate[i]=false; t.gateSince[i]=-math.huge; t.openedAt[i]=-math.huge; t.exitMoved[i]=-math.huge; t.boxNoted[i]=false; rescueClear(t.rescue[i]) end
 -- 2.0.8-test2h19 (relecture, constat 5) : repose en piste en cours oubliée à la remise à zéro (nouvelle session).
 for i=1,K.maxCars do local c=t.cars[i]; c.placeAsked=nil; c.placeTarget=nil; c.placeId=nil; c.placeDone=nil end
 t.releaseTotal=0; t.releaseDoneAt=-math.huge
 t.releaseN=0; clearOrder(t); t.safetyPlaceSince=-math.huge; t.safetyTarget=-1; t.safetySlow=false; t.safetyLastSpline=-1; t.parkingSince=-math.huge; t.firstOut=0
 t.standing='none'; t.gridLit=0; t.jumpUntil=-math.huge; t.gridPlaced=false; t.gridPassed=false
 t.relaunchLeader=0; t.relaunchTravel=0; t.relaunchSpanUntil=-math.huge
 t.formation=false; t.formationKind=''; t.formationAborted=false; t.formationExtra=0; t.rollGo=false; t.rollCall=false; t.relaunchToLine=math.huge
 t.recentN=0; for k=1,K.hotspotRecent do t.recent[k].at=-math.huge end; t.hotspotN=0; t.pausedRecent=nil
 t.startAborts=0; t.startAbortFrom=nil; t.startAbortPending=false; t.startAbortRoll=false; t.abortMarks=0; t.abortHolds=0
 -- Beta 1.64 (lot 5) : dédoublement et arrivée neutralisée oubliés.
 unlapClear(t); t.unlapTried=false; t.scFinal=false; t.scFinalOff=false; t.scFlagAt=-math.huge; t.scCrossAt=-math.huge; t.scExtra=false; t.leadLaps=-1; t.leadLapAt=-math.huge; t.leadLapDur=0
 t.zeroLaps=-1
end
function M.rebase(t,amount)
 t.neutralSince=t.neutralSince-amount; t.neutralUntil=t.neutralUntil-amount; t.safetySince=t.safetySince-amount; t.redSince=t.redSince-amount
 if U.finite(t.redEnd) then t.redEnd=t.redEnd-amount end
 for k=1,K.hotspotRecent do local r=t.recent[k]; if U.finite(r.at) then r.at=r.at-amount end end
 for k=1,t.hotspotN do local h=t.hotspots[k]; h.at=h.at-amount end
 if U.finite(t.neutralEnd) then t.neutralEnd=t.neutralEnd-amount end
 if U.finite(t.greenUntil) then t.greenUntil=t.greenUntil-amount end
 if U.finite(t.slipperyUntil) then t.slipperyUntil=t.slipperyUntil-amount end
 t.endingUntil=t.endingUntil-amount; t.restartSince=t.restartSince-amount
 if U.finite(t.jumpUntil) then t.jumpUntil=t.jumpUntil-amount end
 if U.finite(t.relaunchSpanUntil) then t.relaunchSpanUntil=t.relaunchSpanUntil-amount end
 if U.finite(t.safetyPlaceSince) then t.safetyPlaceSince=t.safetyPlaceSince-amount end
 if U.finite(t.exitLeftAt) then t.exitLeftAt=t.exitLeftAt-amount end
 if U.finite(t.safetyReturnAt) then t.safetyReturnAt=t.safetyReturnAt-amount end
 if U.finite(t.parkingSince) then t.parkingSince=t.parkingSince-amount end
 -- Relecture 1.52 : annonce de l'arrêt F1 en attente (M.flushHeld) décalée aussi.
 if U.finite(t.heldAt) then t.heldAt=t.heldAt-amount end
 -- Relecture 164d : heure du dernier message (attente du message de la course sprint, engine.lua) décalée aussi.
 if U.finite(t.messageAt) then t.messageAt=t.messageAt-amount end
 -- Beta 1.64 (lot 5) : heures du dédoublement et de l'arrivée neutralisée décalées aussi.
 if U.finite(t.unlapAt) then t.unlapAt=t.unlapAt-amount end
 if U.finite(t.unlapNext) then t.unlapNext=t.unlapNext-amount end
 if U.finite(t.unlapUntil) then t.unlapUntil=t.unlapUntil-amount end
 if U.finite(t.unlapDoneAt) then t.unlapDoneAt=t.unlapDoneAt-amount end
 if U.finite(t.scFinalAt) then t.scFinalAt=t.scFinalAt-amount end
 if U.finite(t.scCrossAt) then t.scCrossAt=t.scCrossAt-amount end
 if U.finite(t.scFlagAt) then t.scFlagAt=t.scFlagAt-amount end
 if U.finite(t.leadLapAt) then t.leadLapAt=t.leadLapAt-amount end
 -- Relecture 2.0.4 (E3) : classement du tour de formation (comparé aux heures since des voitures, décalées) aussi.
 if U.finite(t.formationAt) then t.formationAt=t.formationAt-amount end
 -- Relecture 2.0.4 (B1) : sortie de la voiture de sécurité et journal de sa sortie décalés aussi (24 h de course).
 if U.finite(t.scOutAt) then t.scOutAt=t.scOutAt-amount end
 if U.finite(t.exitLogAt) then t.exitLogAt=t.exitLogAt-amount end
 -- 2.0.6 k (relecture, tour 5, P) : début du calme de la voie des stands (drapeau rouge) et incidents du départ, du
 -- premier tour et de la relance (zones dangereuses gardées) recalés aussi ; avant : reprise au délai maximal au lieu
 -- de redFlagHold, incidents d'avant le recalage toujours « récents ».
 if t.redCalmSince then t.redCalmSince=t.redCalmSince-amount end
 if t.pausedRecent then for _,q in ipairs(t.pausedRecent) do q.at=q.at-amount end end
 for i=1,K.maxCars do
  local c=t.cars[i]
  -- Relecture 2.0.4 (B1) : reprise d'une IA accidentée (prochain essai, début), place derrière la voiture de sécurité et
  -- ouverture de la zone jaune décalées aussi : sans cela, après K.timeWrap s, une IA en cours de reprise attendait 24 h.
  -- 2.0.5 c (relecture) : fin du burnout en cours (burnUntil, 2.0.4) décalée aussi.
  for _,key in ipairs({'since','clearedAt','windowStart','crashAt','wreckAt','holdUntil','holdMax','lastCrash','holdStart','abortHoldAt','edgeAt','edgeSeen','rejoinNext','rejoinSince','scPassedAt','zoneOpenAt','burnUntil','onsetAt'}) do if U.finite(c[key]) then c[key]=c[key]-amount end end
  if U.finite(c.zoneDoubleAt) then c.zoneDoubleAt=c.zoneDoubleAt-amount end; if U.finite(c.zoneSingleAt) then c.zoneSingleAt=c.zoneSingleAt-amount end
  -- 2.0.6 (passe 31) : heure du verdict d'une IA hors d'état de rouler décalée aussi (borne du dépannage).
  if U.finite(c.unfitAt) then c.unfitAt=c.unfitAt-amount end
  if U.finite(t.releaseAt[i]) then t.releaseAt[i]=t.releaseAt[i]-amount end
  if U.finite(t.gateSince[i]) then t.gateSince[i]=t.gateSince[i]-amount end
  if U.finite(t.openedAt[i]) then t.openedAt[i]=t.openedAt[i]-amount end
  if U.finite(t.exitMoved[i]) then t.exitMoved[i]=t.exitMoved[i]-amount end
  -- 2.0.8 (IA bloquée après la reprise) : heures du réveil et de la pose décalées aussi.
  local r=t.rescue[i]; for _,key in ipairs(rescueTimes) do if U.finite(r[key]) then r[key]=r[key]-amount end end
  if c.placeAsked then c.placeAsked=c.placeAsked-amount end
 end
 if U.finite(t.releaseDoneAt) then t.releaseDoneAt=t.releaseDoneAt-amount end
end
-- Un seul message affiché par image : le plus important l'emporte (rouge, neutralisation, vert, jaune, stands, météo).
local priorities={penaltyDq=5,aiDq=4,aiBlackFlag=4,aiSanction=2,playerSanction=3,penaltyDelta=5,penaltyPass=5,penaltyRed=5,penaltyStop=5,red=5,redSession=5,sessionResume=3,redRestartSc=4,standing=4,penaltyJump=5,redRestartVsc=4,redRestartFcy=4,sc=4,fcy=4,vsc=4,vscEnd=4,scIn=3,green=3,restart=3,yellow=2,pitOpen=1,pitOpenCsp=1,pitCompound=1,pitPlanSame=1,pitPlanOk=1,fastCar=1,pitNotCounted=2,pitValidated=1,wet=1,dry=1,drsLaps=1,drsOn=1,drsWet=1,scOut=3,scLeading=2,restartPlace=2,restartRetake=2,formation=4,rollStart=2,rollGreen=3}
priorities.jumpWarn=3; priorities.jumpFlagrant=5 -- Beta 1.61 : faux départs gradués (startRealism)
priorities.playerContact=3 -- Beta 1.60 : vos contacts en tort (sanPlayerContact), comme vos limites de piste
priorities.pitSprint=1 -- Beta 1.64, lot 4 : course sprint, aucun arrêt obligatoire (dit au départ)
priorities.startDelayed=4 -- Beta 1.64 : départ avorté (comme formation)
priorities.scUnlap=3; priorities.scFinish=4 -- Beta 1.64, lot 5 : attardée autorisée à se dédoubler, arrivée neutralisée
-- Beta 1.49 : annonces de l'arrêt F1 du joueur (lues par SpotterEnginer) : jamais perdues. Écartées par une annonce plus
-- importante de la même image, ou remplacées par elle, elles attendent (une seule place, la dernière l'emporte) la
-- première image suivante sans annonce (M.flushHeld, en fin d'image), au plus K.heldMessageMax s.
local held={pitCompound=true,pitPlanSame=true,pitPlanOk=true,pitNotCounted=true,pitValidated=true,scOut=true,scLeading=true,restartPlace=true,restartRetake=true,rollStart=true}
held.scUnlap=true; held.scFinish=true -- Beta 1.64, lot 5 : jamais perdues (overlay, SpotterEnginer)
-- Beta 1.64, lot 4 (relecture 164d) : la course sprint n'attend pas ici (message affiché à l'écran) : elle est émise hors
-- des annonces du départ et redemandée si elle est écartée (src/pits.lua, M.confirmSprint).
-- Ordre d'émission (seq) : la place d'attente garde la dernière émise.
local function hold(t,kind,value,extra,text,seq)
 if t.heldKind and (t.heldSeq or 0)>seq then return end
 t.heldKind=kind; t.heldValue=value or 0; t.heldExtra=extra or 0; t.heldText=text or ''; t.heldFrame=t.frameId; t.heldAt=t.now or 0; t.heldSeq=seq
end
local function message(t,kind,value,extra,text)
 local priority=priorities[kind] or 0
 t.messageSeq=(t.messageSeq or 0)+1
 if t.messageFrame==t.frameId and priority<t.messagePriority then
  if held[kind] then hold(t,kind,value,extra,text,t.messageSeq) end
  return
 end
 if t.messageFrame==t.frameId and held[t.messageKind] then hold(t,t.messageKind,t.messageValue,t.messageExtra,t.messageText,t.messageSeqShown or 0) end
 t.messageId=t.messageId%K.counterMax+1; t.messageKind=kind; t.messageValue=value or 0; t.messageExtra=extra or 0; t.messageText=text or ''
 t.messageFrame=t.frameId; t.messagePriority=priority; t.messageSeqShown=t.messageSeq
 -- Relecture 164d : heure du dernier message publié (t.now de l'image, nil avant la première).
 t.messageAt=t.now
end
-- Annonce de l'arrêt F1 en attente : publiée à la première image suivante qui n'en a aucune ; oubliée après
-- K.heldMessageMax s.
function M.flushHeld(t,now)
 if not t.heldKind then return end
 if now-(t.heldAt or now)>K.heldMessageMax then t.heldKind=nil; return end
 if t.heldFrame==t.frameId or t.messageFrame==t.frameId then return end
 local kind,value,extra,text=t.heldKind,t.heldValue,t.heldExtra,t.heldText
 t.heldKind=nil
 message(t,kind,value,extra,text~='' and text or nil)
end
local function note(t,level,text,index) if t.note then t.note(level,text,index) end end
-- 2.0.6 (passe 25) : chaîne d'un incident (définie avec le point difficile, plus bas).
local chainOf
-- Voiture de sécurité indisponible (immobilisée en piste, ou jamais sortie de la voie des stands) : ramenée à son stand,
-- la neutralisation continue en FCY.
local function unavailable(t,text)
 t.safetyStill=0; t.safetyPhase='parked'; note(t,'WARN',text,t.safety)
 if t.neutral and t.neutralMode=='sc' then t.safetyFailed=true; t.neutralMode='fcy'; note(t,'INFO','neutralisation: fcy (voiture de securite indisponible)',-1) end
end
M.message=message
-- Reprise derrière la voiture de sécurité (et après le tour de relance d'un drapeau rouge) : dépassement interdit pour
-- chaque voiture en piste jusqu'à son passage de la ligne.
local function restart(t,frame,now,p)
 t.restart=false; t.restartSince=now
 for i=1,frame.count do
  local a=frame.cars[i]; local c=t.cars[i]
  c.restart=a.valid and not a.pit and not a.finished and a.splineValid; c.restartLast=a.spline
  t.restart=t.restart or c.restart
 end
 if p.yellowMessage then message(t,'restart') end
end
-- Extinction des feux d'un départ arrêté (Beta 1.36) : dépassement permis aussitôt pour toutes les voitures, joueur
-- compris, comme à un vrai départ arrêté ; la règle « jusqu'à la ligne » ne vaut que pour un départ lancé.
-- Beta 1.64 (lot 2) : fin de tout départ avorté (compteur, origine, marques, retenues) ; rien à faire le plus souvent.
function M.clearStartAbort(t)
 if (t.startAborts or 0)==0 and (t.abortMarks or 0)==0 and (t.abortHolds or 0)==0 and not t.startAbortFrom and not t.startAbortPending and not t.startAbortRoll then return end
 t.startAborts=0; t.startAbortFrom=nil; t.startAbortPending=false; t.startAbortRoll=false; t.abortMarks=0; t.abortHolds=0
 if t.cars then for i=1,#t.cars do local c=t.cars[i]; c.abortMark=false; c.abortSlot=0; c.abortHold=false end end
end
function M.lightsOut(t)
 M.clearStartAbort(t)
 if t.redOrderN>0 then clearOrder(t); note(t,'INFO','reprise: ordre du drapeau rouge leve (extinction des feux)',-1) end
 if not t.restart then return end
 for i=1,#t.cars do t.cars[i].restart=false end
 t.restart=false; t.playerRestart=false
 note(t,'INFO','reprise: depassement permis a l extinction des feux',-1)
end
-- Fin du tour de relance d'un drapeau rouge en course (Beta 1.34) : départ arrêté si les règles le demandent et que
-- tout est prêt (t.gridReady, décidé par le moteur : capacités, sens latéral, piste), sinon départ lancé (raison au
-- journal). Dépassement interdit jusqu'à la ligne, juste devant la grille.
-- Beta 1.60 (tranche E) : force (fin du tour de formation du départ de la course) : true = départ arrêté quelles que
-- soient les règles de relance ; false = jamais (départ lancé choisi, ou tour de formation abandonné) ; nil = relance
-- d'un drapeau rouge, comme avant.
local function standing(t,frame,now,p,profile,force)
 if force==false then return false end
 if force~=true then
 if profile~='C' or p.redRestart~='standing' then return false end
 -- Beta 1.64 (lot 2) : au-delà de K.startAbortMax départs avortés après un drapeau rouge : départ lancé à la fin du tour.
 if t.startAbortRoll then note(t,'INFO',string.format('relance: depart lance apres %d departs avortes',t.startAborts or 0),-1); return false end
 -- Correctif 1.64 (décision du pilote, 13 novembre) : reprise forcée au délai maximal, obstacle encore en piste à la fin du
 -- tour de relance : départ lancé (jamais une grille devant une voiture arrêtée) ; parti entre-temps : départ arrêté.
 local obstacle=t.redObstacle==true and t.onTrack>0; t.redObstacle=false
 if obstacle then note(t,'INFO','relance arretee indisponible (piste non degagee): depart lance',-1); return false end
 end
 if not t.gridReady then note(t,'INFO','relance arretee indisponible ('..(t.gridWhy~='' and t.gridWhy or '?')..'): depart lance',-1); return false end
 t.standing='grid'; t.gridLit=0; note(t,'INFO',force and 'depart: depart arrete (SS) apres le tour de formation' or 'relance: depart arrete (SS)',-1)
 -- Beta 1.64 (lot 2) : origine de la grille (lue une fois par src/grid.lua) : un départ avorté y refait un tour.
 t.startAbortFrom=force==true and 'start' or 'red'
 restart(t,frame,now,p)
 if p.yellowMessage then message(t,'standing') end
 return true
end
-- Dépassement après une relance (Beta 1.34) : à la ligne de contrôle (défaut), ou dès le drapeau vert.
local function restartRule(t,frame,now,p) if p.restartOvertake=='scIn' then if p.yellowMessage then message(t,'green') end else restart(t,frame,now,p) end end
-- Meneur du tour de relance (Beta 1.35) : la mieux classée des voitures en piste, suivie une fois toutes les IA
-- sorties des stands ; distance parcourue vers l'avant cumulée. Vrai quand elle a bouclé son tour.
local function leaderLap(t,frame,now)
 if now<t.relaunchSpanUntil or frame.length<=0 then return false end
 local i=t.relaunchLeader; local a=i>0 and frame.cars[i] or nil
 -- 2.0.5 c (relecture) : meneur en incident, retenu ou écarté (arrêté en piste, jamais dépanné) : le tour ne l'attend
 -- plus, il est jugé sur la voiture suivante (avant : tour levé seulement à K.neutralMax s, vert n'importe où).
 -- 2.0.5 e (relecture) : de même pour une voiture immobile que la file n'attend plus (formStuck, src/convoy.lua : IA en
 -- pole jamais partie de sa place) : ni gardée ni choisie comme meneur (avant : le peloton la doublait, mais le tour de
 -- formation ne finissait qu'à K.neutralMax s).
 local lc=i>0 and t.cars[i] or nil
 if not a or not a.valid or a.pit or a.finished or not a.splineValid or lc and (lc.incident or lc.holding or lc.dismissed or lc.formStuck) then
  i=0; local best=math.huge
  for j=1,frame.count do
   local b=frame.cars[j]
   -- Beta 1.60 (tranche E) : tour de formation du départ : la meilleure IA (le joueur en pole qui s'échappe ne donne
   -- ni la grille ni le drapeau vert : ils viennent avec le peloton).
   if b.valid and not b.pit and not b.finished and not b.safetyCar and b.splineValid and (b.control or b.player) and not (t.cars[j] and (t.cars[j].abortMark or t.cars[j].incident or t.cars[j].holding or t.cars[j].dismissed or t.cars[j].formStuck)) and not (b.player and (t.formation or t.formationAborted)) then
    local pos=(b.position or 0)>=1 and b.position or math.huge
    if i==0 or pos<best then best=pos; i=j end
   end
  end
  -- 2.0.6 g (relecture) : meneur remplacé en cours de tour (incident, voiture immobile) : distance à la ligne de la
  -- nouvelle tête aussitôt (avant : inconnue une image, l'appel des files du départ lancé retombait une image : file
  -- stricte réarmée et sa ligne écrite une seconde fois) ; au début du tour (rien parcouru) : inconnue, comme avant.
  t.relaunchLeader=i; t.relaunchToLine=i>0 and t.relaunchTravel>0 and ((-frame.cars[i].spline)%1)*frame.length or math.huge
  if i>0 then t.relaunchSpline=frame.cars[i].spline end
  return false
 end
 local step=U.spline(a.spline-t.relaunchSpline); t.relaunchSpline=a.spline
 if step>0 then t.relaunchTravel=t.relaunchTravel+step end
 -- Beta 1.60 (tranche E) : distance de la tête à la ligne (appel du départ lancé) ; vert du départ lancé à
 -- K.rollGreenBefore m de la ligne, grille formée à K.gridFormFrom m comme avant.
 t.relaunchToLine=((-a.spline)%1)*frame.length
 local toLine=((-a.spline)%1)*frame.length
 -- Affinage 2.0.4 (pilote, 17 h 40 : « tout le monde rassemblé avant de lancer le drapeau vert ») : départ lancé, vert
 -- seulement peloton groupé (t.rollCompact), au plus tard à K.rollGreenLast m de la ligne.
 if t.formation and t.formationKind~='formation' and t.rollCompact==false and toLine>K.rollGreenLast then
  if t.relaunchTravel>=K.relaunchTravel and toLine<=(t.rollGreenAt or K.rollGreenBefore) and not t.rollWaitLogged then t.rollWaitLogged=true; note(t,'INFO',string.format('depart lance: vert retenu, peloton pas encore groupe (%.0f m entre deux voitures)',t.rollSpread or 0),-1) end
  return false
 end
 return t.relaunchTravel>=K.relaunchTravel and toLine<=(t.formation and t.formationKind~='formation' and (t.rollGreenAt or K.rollGreenBefore) or K.gridFormFrom)
end
-- Sortie des stands après un drapeau rouge : ordre figé au drapeau rouge (Beta 1.48, joueur compris ; sinon ordre du
-- classement), une IA toutes les deux secondes après un court délai, chacune seulement quand la voiture qui la précède
-- dans l'ordre a quitté son emplacement et dépassé le sien (au plus K.redExitWait s, K.redExitWaitPlayer s derrière le
-- joueur). Renvoie la durée de la sortie.
local order={}
local function rankOf(t,frame,i)
 local r=t.redRank[i]
 if r then return r end
 local pos=frame.cars[i].position or 0
 return K.maxCars+(pos>=1 and pos or K.maxCars)
end
local rankFrame,rankT
local function byRank(x,y)
 local rx,ry=rankOf(rankT,rankFrame,x),rankOf(rankT,rankFrame,y)
 if rx~=ry then return rx<ry end
 return x<y
end
local function release(t,frame,now,race)
 local n=0
 for i=1,frame.count do
  local a=frame.cars[i]; t.releaseAt[i]=now; t.gate[i]=false; t.gateSince[i]=-math.huge; t.openedAt[i]=-math.huge; t.exitMoved[i]=-math.huge; t.boxNoted[i]=false; rescueClear(t.rescue[i])
  -- Joueur compris en course seulement (en essais et qualifications, il peut rester au garage).
  if a.valid and not a.finished and not a.safetyCar and (a.control and not a.player or a.player and race) then n=n+1; order[n]=i end
 end
 for k=#order,n+1,-1 do order[k]=nil end
 rankT=t; rankFrame=frame; table.sort(order,byRank); rankT=nil; rankFrame=nil
 local list=t.releaseList
 for k=#list,n+1,-1 do list[k]=nil end
 for rank=1,n do
  local i=order[rank]; list[rank]=i
  t.releaseAt[i]=now+K.redReleaseFirst+(rank-1)*K.redReleaseGap
  t.gate[i]=not frame.cars[i].player
 end
 t.releaseN=n; t.releaseTotal=n; t.releaseDoneAt=now
 return K.redReleaseFirst+n*K.redReleaseGap
end
-- 2.0.6 w (passe 21, course du 26 novembre : cinq IA libérées restées à leur emplacement, chaque suivante retenue 20 s ou
-- 45 s derrière elles) : voiture j, sortie ouverte (ou heure de sortie du joueur passée : from), encore à son emplacement
-- et immobile (sous K.boxReleaseStill km/h) depuis K.redExitStill s : elle ne part pas. Dernier mouvement noté ici.
local function exitStill(t,frame,j,from,now)
 local b=frame.cars[j]
 if not (b.valid and b.inPitBox) then return false end
 if (b.kmh or 0)>=K.boxReleaseStill then t.exitMoved[j]=now end
 return now-max(from,t.exitMoved[j] or -math.huge)>=K.redExitStill
end
-- 2.0.6 w (passe 21) : sortie des stands finie (relance) : chaque voiture libérée a quitté la voie des stands, n'est plus
-- en course, ou reste immobile à son emplacement depuis K.redExitStill s après l'ouverture de sa sortie (ou son heure de
-- sortie, joueur). Sinon : t.releaseDoneAt avance (la voiture de sécurité rentre un tour après, src/incidents.lua).
local function releaseDone(t,frame,now)
 for k=1,t.releaseTotal do
  local i=t.releaseList[k]; local a=i and frame.cars[i]
  if a and a.valid and not a.finished and a.pit then
   if t.gate[i] or not a.inPitBox then return false end
   local from=a.player and t.releaseAt[i] or t.openedAt[i]
   if not U.finite(from) or not exitStill(t,frame,i,from,now) then return false end
  end
 end
 return true
end
-- Voiture j (la précédente dans l'ordre) partie de son emplacement et passée devant celui de la voiture i : i peut sortir.
local function ahead(frame,j,i)
 local b=frame.cars[j]
 if not b.valid or b.finished or not b.pit then return true end
 if b.inPitBox or not b.splineValid or frame.length<=0 then return false end
 return U.spline(b.spline-frame.cars[i].spline)*frame.length>K.redExitClear
end
-- Sortie conditionnée (chaque image tant qu'une IA attend) ; hold : voiture de sécurité pas encore posée (jonction
-- connue), personne ne sort.
local function gates(t,frame,now,hold)
 local waiting=0
 for k=1,t.releaseN do
  local i=t.releaseList[k]
  if t.gate[i] then
   local a=frame.cars[i]; local open=false
   if not a.valid or not a.inPitBox then open=true
   elseif now>=t.releaseAt[i] and not hold then
    local j=k>1 and t.releaseList[k-1] or 0
    if j==0 or ahead(frame,j,i) then open=true
    elseif not t.gate[j] then
     local from=max(t.releaseAt[i],frame.cars[j].player and t.releaseAt[j] or t.openedAt[j])
     if not U.finite(t.gateSince[i]) then t.gateSince[i]=from; note(t,'INFO','sortie des stands: '..a.name..' attend '..frame.cars[j].name,i) end
     -- 2.0.6 w (passe 21, décision du pilote du 26 novembre) : la précédente ne part pas (immobile à son emplacement
     -- K.redExitStill s après l'ouverture de sa sortie, joueur compris) : celle-ci sort aussitôt.
     local from2=frame.cars[j].player and t.releaseAt[j] or t.openedAt[j]
     if U.finite(from2) and exitStill(t,frame,j,from2,now) then open=true; note(t,'INFO','sortie des stands: '..frame.cars[j].name..' ne part pas, '..a.name..' sort',i)
     elseif now-from>=(frame.cars[j].player and K.redExitWaitPlayer or K.redExitWait) then open=true; note(t,'INFO','sortie des stands: '..a.name..' attente maximale ('..frame.cars[j].name..')',i) end
    end
   end
   if open then t.gate[i]=false; t.openedAt[i]=now else waiting=waiting+1 end
  end
 end
 if waiting==0 then t.releaseN=0 end
end
-- Ordre figé au drapeau rouge : joueur compris ; voiture de sécurité, voitures arrivées et IA disqualifiées exclues.
local function freeze(t,frame)
 clearOrder(t)
 local n=0
 for i=1,frame.count do
  local a=frame.cars[i]
  if a.valid and not a.finished and not a.safetyCar and (a.control or a.player) and not (t.dq and t.dq[i]) then n=n+1; order[n]=i end
 end
 for k=#order,n+1,-1 do order[k]=nil end
 Grid.sortByPosition(order,n,frame.cars)
 for k=1,n do t.redOrder[k]=order[k]; t.redRank[order[k]]=k end
 for k=#t.redOrder,n+1,-1 do t.redOrder[k]=nil end
 t.redOrderN=n
 local r=frame.player>0 and t.redRank[frame.player] or nil
 local who=''
 if r then who=string.format(', joueur P%d %s',r,r>1 and 'derriere '..frame.cars[t.redOrder[r-1]].name or t.safety>0 and 'derriere la voiture de securite' or 'en tete') end
 note(t,'INFO',string.format('drapeau rouge: ordre fige (%d voitures)%s',n,who),-1)
end
-- Beta 1.48 : la voiture i reprend sa place sur j (mieux classée que j dans l'ordre figé au drapeau rouge), pendant la
-- sortie des stands, le tour de relance et jusqu'à la ligne : dépassement permis. Jamais la voiture de sécurité.
function M.restoring(t,i,j)
 -- Beta 1.64 (lot 2) : voiture à l'origine d'un départ avorté : jamais « reprend sa place » de l'ordre du drapeau rouge.
 local ci=t.cars and t.cars[i]; if ci and ci.abortMark then return false end
 if (t.redOrderN or 0)==0 or not (t.relaunch or t.restart or (t.releaseN or 0)>0 or t.standing~='none') then return false end
 local ri,rj=t.redRank[i],t.redRank[j]
 return ri~=nil and rj~=nil and ri<rj
end
-- Dépassement permis noté une fois par paire.
-- Correctif 1.63 (Suzuka, 13 novembre : des dizaines de lignes « reprend sa place » pour des voitures déjà dans l'ordre) :
-- noté seulement quand i, vue derrière j (long > 0 : j devant), passe ensuite devant elle (long < 0) ; long et half
-- viennent de l'appelant (src/penalties.lua, position de j vue de i). Sans long : comme avant.
function M.restored(t,frame,i,j,long,half)
 local key=i*(K.maxCars+1)+j
 if t.restored[key] then return end
 if long then
  t.restoreBehind=t.restoreBehind or {}
  if long>(half or 0) then t.restoreBehind[key]=true; return end
  if not t.restoreBehind[key] or long>=-(half or 0) then return end
 end
 t.restored[key]=true
 note(t,'INFO',string.format('reprise: %s reprend sa place sur %s (ordre du drapeau rouge), depassement permis',frame.cars[i].name,frame.cars[j].name),i)
end
-- Une voiture lancée arrive derrière : l'IA arrêtée attend avant de repartir.
-- Beta 1.64 (Monza S11 : IA accidentées relancées au milieu du peloton du premier tour à la Prima Variante, puis
-- percutées ou percutant 3 voitures) : wide (départ, premier tour, relance) : toute voiture qui roule (au moins
-- K.rejoinLap1Speed km/h) à moins de K.rejoinLap1Gap m derrière, ou à sa hauteur (moins de K.rejoinSideGap m devant).
-- 2.2.0 : une voiture en piste arrive derrière au moins K.edgeSa km/h plus vite et la rejoint en moins de K.edgeTime s, ou est à sa hauteur et plus rapide.
function M.fastBehind(frame,i)
 local a,length=frame.cars[i],frame.length
 if length<=0 or not a.splineValid then return false end
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=i and b.valid and not b.pit and not b.offtrack and b.splineValid then
   local d,sa=U.spline(a.spline-b.spline)*length,(b.kmh or 0)-(a.kmh or 0)
   if d>-K.edgeBeside and d<=K.edgeBeside and sa>=0 or d>0 and d<=K.edgeReach and sa>=K.edgeSa and d<=sa/3.6*K.edgeTime then return true end
  end
 end
 return false
end
local function traffic(frame,i,p,wide,t)
 local a=frame.cars[i]; local length=frame.length
 if length<=0 or not a.splineValid then return false end
 local speed=wide and K.rejoinLap1Speed or K.rejoinSpeed
 local lap1=wide and not K.rejoinLap1Timed -- 2.0.8-test2h15 : premier tour jugé en temps comme la course (décision du pilote du 7 décembre)
 local reach=lap1 and math.max(p.rejoinGap,K.rejoinLap1Gap) or p.rejoinGap
 for j=1,frame.count do
  local b=frame.cars[j]
  -- 2.0.2 g (Monza, 15 novembre, 90 à 125 s : IA accidentées reparties dans une file arrêtée sous double jaune, contacts
  -- à 0-28 km/h) : une voiture en course toute proche (K.rejoinNearBehind m derrière, ou à hauteur à K.rejoinSideGap m
  -- devant) compte comme trafic quelle que soit sa vitesse, sauf une autre voiture accidentée (t.cars[j].incident) ;
  -- seulement pour la reprise et la retenue d'une IA accidentée (t donné), jamais pour la grille du départ retardé.
  -- 2.0.8-test2h14 (course du pilote du 7 décembre à Monza, 415-442 s : deux IA intactes arrêtées dans l'échappatoire de la
  -- première chicane à 3 m l'une de l'autre, la seconde jamais en incident (file derrière la première) : chacune tenait
  -- l'autre pour une voiture en course toute proche, aucun redémarrage demandé, l'une dépannée à 30 s, l'autre renvoyée
  -- aux stands par AC) : K.rejoinNearOffStill : une voiture arrêtée hors piste (sous K.redStopSpeed km/h) n'est pas une
  -- voiture en course toute proche.
  if t and K.rejoinNear and j~=i and b.valid and not b.pit and b.splineValid and not (t.cars[j] and t.cars[j].incident)
   and not (K.rejoinNearOffStill and b.offtrack and (b.kmh or 0)<K.redStopSpeed) then
   local d=U.spline(a.spline-b.spline)*length
   if d>0 and d<K.rejoinNearBehind or d<=0 and d>-K.rejoinSideGap then return true end
  end
  -- 2.0.8-test2h5 (course du pilote du 6 décembre, premier tour, journal AdvancedIA.log 83,6 s : trois IA arrêtées sur la
  -- trajectoire « attend le passage du peloton » derrière deux autres IA accidentées qui rampaient à 8 km/h ; 4,8 s
  -- d'attente, puis VSC et voiture de sécurité ; décision du pilote) : une autre voiture accidentée plus lente que la
  -- vitesse d'obstacle n'est pas un peloton qui arrive (comme pour la voiture toute proche, plus haut).
  if j~=i and b.valid and not b.pit and b.splineValid and b.kmh>=speed and not (t and t.cars[j] and t.cars[j].incident and b.kmh<p.obstacleSpeedKmh) then
   local behind=U.spline(a.spline-b.spline)*length
   -- Affinage 1.64 (Monza S12) : hors départ, portée en temps : une voiture lancée qui la rejoindrait en moins de
   -- K.rejoinRaceTime s (au plus K.rejoinRaceReachMax m).
   local far=lap1 and reach or math.max(reach,math.min(K.rejoinRaceReachMax,b.kmh/3.6*K.rejoinRaceTime))
   if behind>0 and behind<far or wide and behind<=0 and behind>-K.rejoinSideGap then return true end
  end
 end
 return false
end
-- Beta 1.63 (demande du pilote) : IA accidentée qui peut encore rouler. Arrêtée en incident (K.rejoinStill s, ou K.rejoinWedged
-- s sans s'éloigner, contre un mur), ni cassée (moteur, suspension, boîte : mêmes seuils que le dépannage « cassee »), ni
-- sous drapeau rouge (affinage 1.63, lot 3 : neutralisation permise) : redémarrage demandé (attente d'AC levée, voiture réveillée, src/applier.lua
-- M.rejoin) quand la piste est libre derrière (règle de reprise), K.rejoinTries fois au plus, toutes les K.rejoinGap s, en
-- K.rejoinMaxTime s au plus. Tant qu'elle essaie (c.rejoining), elle n'est pas dépannée ; repartie (à plus de
-- K.stuckRadius m du point d'essai), elle continue de tourner (l'arrêt pour dégâts la fait rentrer si besoin). Cassée ou
-- sans réussite : « ne peut plus rouler », dépannée comme avant.
local function brokenReason(a)
 if (a.engineLife or K.engineLifeNew)<=K.brokenEngine then return 'moteur casse' end
 if (a.damageSuspension or 0)>=K.brokenSuspension then return 'suspension cassee' end
 if (a.damageGearbox or 0)>=K.brokenGearbox then return 'boite cassee' end
 return nil
end
M.brokenReason=brokenReason
M.trafficTest=traffic -- 2.0.2 g : banc (tests/review202g.lua)
-- Affinage 1.63 (lot 3, Red Bull Ring : trois IA intactes dépannées sous la voiture de sécurité) : aussi sous VSC, FCY et
-- voiture de sécurité (elle repart prudemment et suit les règles de la neutralisation) ; jamais sous drapeau rouge.
local function rejoin(t,frame,p,c,a,i,now,ready)
 -- 2.0.8-test2h14 (décision du pilote du 7 décembre, questionnaire « Elle essaie toujours de repartir ») : IA intacte
 -- arrêtée hors piste dont l'incident est écarté (zone jaune fermée après K.offClearTime s, c.dismissed) : les essais de
 -- redémarrage continuent (K.rejoinTries essais, K.rejoinMaxTime s au plus sans créneau), le dépannage attend leur verdict
 -- (c.rejoining, src/applier.lua) ; avant : plus aucun essai, dépannée à K.stuckRecoverTime s.
 -- 2.0.8-test2h19 (relecture, constat 4) : lecture « hors piste » qui saute une image : tolérée comme pour c.dismissed
 -- (K.offClearBack s), sinon les essais repartaient de zéro et le verdict n'arrivait jamais.
 local parked=K.rejoinDismissed and c.dismissed and c.parked==true and (a.offtrack or (c.backOn or 0)<=K.offClearBack)
 local eligible=ready and a.valid and a.control and not a.player and not a.pit and not a.finished and not a.safetyCar and a.splineValid
  and (c.incident or parked) and not c.holding and not t.red and p.section_accidents
 -- Beta 1.64 (lot 2) : voiture retenue sur place après un départ avorté : aucun redémarrage demandé.
 if c.abortHold then eligible=false end
 if not eligible then
  if not c.incident and not (c.dismissed and c.parked==true) then c.cannot=nil end
  c.rejoining=false; c.rejoinTries=0; c.rejoinSince=nil; c.rejoinMoved=false; c.rejoinWaitNoted=nil; return
 end
 -- Affinage 1.63 (lot 3, Hungaroring : « ne peut plus rouler » puis « repart » 1 s plus tard) : une voiture déjà jugée
 -- incapable n'est plus dite repartie (verdict gardé jusqu'à la fin de l'incident) ; le dernier essai a K.rejoinLastWait s
 -- de plus avant le verdict.
 -- Relecture 1.63 (S2) : essais comptés par incident (jamais remis à zéro tant que l'incident dure) ; une voiture qui
 -- s'arrête de nouveau reprend le compte là où il en était, puis est dépannée.
 if c.rejoinTries>0 and not c.cannot and not c.rejoinMoved and (a.x-c.rejoinX)^2+(a.z-c.rejoinZ)^2>K.stuckRadius^2 then
  note(t,'INFO',string.format('IA accidentee repart (redemarree, %d essai(s)), %s',c.rejoinTries,a.name),i)
  c.rejoining=false; c.rejoinMoved=true; return
 end
 if c.rejoinMoved and c.still<K.rejoinStill then c.rejoining=false; return end
 local reason=brokenReason(a)
 if reason and c.cannot~=reason then c.cannot=reason; note(t,'INFO',string.format('IA accidentee ne peut plus rouler: %s, %s',reason,a.name),i) end
 if c.cannot then c.rejoining=false; return end
 local stopped=c.still>=K.rejoinStill or (c.stuckFor or 0)>=K.rejoinWedged
 if not stopped and c.rejoinTries==0 then c.rejoining=false; c.rejoinSince=nil; return end
 c.rejoining=true; c.rejoinSince=c.rejoinSince or now
 if now<c.rejoinNext then return end
 -- 2.0.8-test2h22 (audit du 7 décembre : bouchons de 8 à 11 contacts derrière une IA en tête-à-queue restée 20 à 35 s sur
 -- la trajectoire ; décision du pilote, « Dégager en 6 s ») : sur la trajectoire, hors départ et premier tour : un seul
 -- essai, verdict K.trackClearVerdict s après (la repose en piste a sa fenêtre entre les deux, M.rejoinPlace).
 local lineLat=a.lineLatValid and math.abs(a.lineLat) or a.splineLatValid and math.abs(a.splineLat) or a.trackLatValid and math.abs(a.trackLat) or 0
 local onLine=K.trackClear and t.raceNow==true and c.onTrack and lineLat<K.rejoinPlaceLat and t.hotspotPause~=true
 -- 2.0.8 (série de publication du 8 décembre : IA accidentée qui roule au pas, 6 km/h, jugée « ne repart pas » 4 s après son
 -- essai) : seulement une voiture vraiment à l'arrêt (sous K.redStopSpeed km/h) ; au pas : essais et délais d'avant.
 if onLine and c.rejoinTries>=1 and (a.kmh or 0)<K.redStopSpeed then
  if now>=c.rejoinNext-K.rejoinGap+K.trackClearVerdict then
   c.cannot=string.format('ne repart pas apres %d essai(s)',c.rejoinTries)
   note(t,'INFO',string.format('IA accidentee ne peut plus rouler: %s, %s',c.cannot,a.name),i)
   c.rejoining=false
  end
  return
 end
 if c.rejoinTries>=K.rejoinTries and now<c.rejoinNext+K.rejoinLastWait and now-c.rejoinSince<K.rejoinMaxTime then return end
 if c.rejoinTries>=K.rejoinTries or now-c.rejoinSince>=K.rejoinMaxTime then
  c.cannot=string.format('ne repart pas apres %d essai(s)',c.rejoinTries)
  note(t,'INFO',string.format('IA accidentee ne peut plus rouler: %s, %s',c.cannot,a.name),i)
  c.rejoining=false; return
 end
 local wide=t.hotspotPause==true
 if traffic(frame,i,p,wide,t) then
  -- Beta 1.64 (Monza S11) : départ, premier tour, relance : attente du passage du peloton, une ligne par incident.
  if wide and not c.rejoinWaitNoted then c.rejoinWaitNoted=true; note(t,'INFO',string.format('IA accidentee: attend le passage du peloton avant de repartir (premier tour), %s',a.name),i) end
  -- Relecture 1.63 (S2) : en piste, trafic continu sans aucun essai possible : dépannage au délai d'avant (K.trackRecoverTime s ;
  -- K.rejoinLap1Wait s au départ, au premier tour et à la relance).
  if c.onTrack and c.rejoinTries==0 and now-c.rejoinSince>=(wide and K.rejoinLap1Wait or onLine and K.trackClearWait or math.max(K.trackRecoverTime,K.rejoinRaceWait)) then
   c.cannot='piste jamais libre'; note(t,'INFO',string.format('IA accidentee ne peut plus rouler: %s, %s',c.cannot,a.name),i); c.rejoining=false
  end
  return
 end
 c.rejoinMoved=false; c.rejoinTries=c.rejoinTries+1; c.rejoinId=(c.rejoinId+1)%K.counterMax; c.rejoinNext=now+K.rejoinGap; c.rejoinX=a.x; c.rejoinZ=a.z
 note(t,'INFO',string.format('IA accidentee: redemarrage demande (essai %d), %s',c.rejoinTries,a.name),i)
end
-- File d'attente : une voiture lente juste devant (même sens de piste) ; la voiture de derrière attend, ce n'est pas
-- un incident. Seule la voiture de tête de file l'est.
local function queued(frame,i,p)
 local a=frame.cars[i]; local length=frame.length
 if length<=0 then return false end
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=i and b.valid and not b.pit and b.splineValid and b.kmh<p.obstacleSpeedKmh+K.queueSpeedMargin and a.lx*b.lx+a.lz*b.lz>K.sameDirection then
   local ahead=U.spline(b.spline-a.spline)*length
   if ahead>0 and ahead<K.queueGap then return true end
  end
 end
 return false
end
-- Beta 1.47 (décision du pilote : drapeau rouge seulement si la piste est vraiment bloquée) : la piste est bloquée quand,
-- à l'endroit d'une voiture accidentée immobilisée en piste, les voitures accidentées immobilisées à moins de
-- K.redBlockSpan m (gabarit plus K.redBlockMargin m de chaque côté) ne laissent aucun passage de K.redPassWidth m sur la
-- largeur de la piste. Le côté de l'écart à la trajectoire n'est pas connu ici : bloquée seulement si elle l'est dans
-- les deux sens ; largeur inconnue : K.redTrackHalf m de chaque côté.
local function passable(frame,list,count,lo,hi,sign)
 local iv={}
 for k=1,count do
  -- Beta 1.59.1 : écart selon le sens de la piste (lu pour toute voiture lente, dans toutes les sessions) ; l'écart du
  -- départ n'existait que pendant le départ d'une course : ailleurs, toutes les voitures étaient comptées sur la trajectoire.
  local a=frame.cars[list[k]]; local lat=(a.lineLatValid and a.lineLat or a.splineLatValid and a.splineLat or 0)*sign; local half=a.width*0.5+K.redBlockMargin
  iv[#iv+1]={lat-half,lat+half}
 end
 table.sort(iv,function(x,y) return x[1]<y[1] end)
 local edge=lo
 for k=1,#iv do if iv[k][1]-edge>=K.redPassWidth then return true end; edge=max(edge,iv[k][2]) end
 return hi-edge>=K.redPassWidth
end
local function blocked(t,frame)
 local length=frame.length
 for n=1,t.redCount do
  local a=frame.cars[t.redCars[n]]
  if not a.offtrack and a.splineValid and length>0 then
   local near,count={},0
   for m=1,t.redCount do
    local b=frame.cars[t.redCars[m]]
    if not b.offtrack and b.splineValid and math.abs(U.spline(b.spline-a.spline))*length<=K.redBlockSpan then count=count+1; near[count]=t.redCars[m] end
   end
   local left=a.leftWidth>0 and a.leftWidth or K.redTrackHalf; local right=a.rightWidth>0 and a.rightWidth or K.redTrackHalf
   -- 2.2.0 (essai en jeu du 22 décembre : dix voitures accidentées sur toute la largeur, trajectoire à 1,5 m du bord : « encore
   -- passable » ; décision du pilote, questionnaire « Oui, l'intégrer ») : côté connu (t.offsetSign) : seul ce sens est jugé.
   local sign=t.offsetSign or 0
   if sign~=0 then if not passable(frame,near,count,-left,right,sign) then return true end
   elseif not passable(frame,near,count,-left,right,1) and not passable(frame,near,count,-left,right,-1) then return true end
  end
 end
 return false
end
-- Beta 1.63 (décision du pilote, carnage de Suzuka) : plus grand nombre de voitures (joueur exclu) dont l'accident a
-- commencé depuis moins de DK.carnageWindow s, après le dernier drapeau rouge, groupées dans DK.carnageSpan m de piste
-- (de la plus en arrière à la plus en avant).
-- Relecture 1.63 (S1) : seulement une voiture encore à terre au moment du verdict (en incident, arrêtée ou immobilisée) ;
-- un tête-à-queue qui repart ne compte plus.
-- Correctif 1.63 (décision du pilote, 13 novembre : drapeaux rouges trop fréquents en course courte) : seulement une
-- voiture encore immobilisée depuis DK.carnageStill s au moins (une voiture qui repart ou rejoint ne compte plus).
-- Correctif 1.64 : reprise forcée au délai maximal du drapeau rouge, piste non dégagée : première IA en cause et
-- endroit au journal (aucune table) ; t.redObstacle : obstacle laissé en piste (relance arrêtée, standing).
local function obstacleNote(t,frame,elapsed)
 local first=0
 for i=1,frame.count do local c=t.cars[i]; if c.incident and c.onTrack and not frame.cars[i].player then first=i; break end end
 local a=first>0 and frame.cars[first] or nil
 local name=a and a.name or '?'; local m=first>0 and t.cars[first].spline*math.max(frame.length,0) or 0
 t.redObstacle=true
 if t.teleportCap==true then note(t,'INFO',string.format('drapeau rouge: piste non degagee %.0f s apres le delai maximal, %d IA en piste (%s a %.0f m), depannage sans effet, reprise forcee',elapsed-t.redMax,t.onTrack,name,m),first>0 and first or -1)
 else note(t,'INFO',string.format('drapeau rouge: piste non degagee au delai maximal, %d IA en piste (%s a %.0f m), depannage impossible, reprise forcee',t.onTrack,name,m),first>0 and first or -1) end
end
local function down(c,now) return now-c.wreckAt<=DK.carnageWindow and c.incident and (c.still or 0)>=DK.carnageStill end
local function carnage(t,frame,now)
 local length=frame.length
 if length<=0 then return 0 end
 -- Peu d'accidents récents (cas courant) : pas de recherche par paires.
 local recent=0
 for i=1,frame.count do local c=t.cars[i]; if down(c,now) and c.wreckAt>t.redEnd and not frame.cars[i].player then recent=recent+1 end end
 if recent<DK.carnageCars then return recent end
 local best=0
 for i=1,frame.count do
  local c=t.cars[i]
  if not frame.cars[i].player and down(c,now) and c.wreckAt>t.redEnd then
   local n=0
   for j=1,frame.count do
    local d=t.cars[j]
    if not frame.cars[j].player and down(d,now) and d.wreckAt>t.redEnd then
     local ahead=U.spline(d.wreckSpline-c.wreckSpline)*length
     if ahead>=0 and ahead<=DK.carnageSpan then n=n+1 end
    end
   end
   if n>best then best=n end
  end
 end
 return best
end
M.carnageTest=carnage
-- Beta 1.48 : voiture de sécurité posée en piste par l'applicateur (comme la répartition des IA, Beta 1.26) : elle ne
-- sortait jamais seule de son emplacement. Point libre (aucune voiture à moins de K.scPlaceFree m le long de la piste)
-- à partir de spline, par pas de K.scPlaceStep m ; -1 si aucun.
local function free(t,frame,spline)
 local length=frame.length
 for step=0,K.scPlaceSteps do
  local s=(spline+step*K.scPlaceStep/length)%1; local ok=true
  for j=1,frame.count do
   local b=frame.cars[j]
   if j~=t.safety and b.valid and not b.pit and b.splineValid and math.abs(U.spline(b.spline-s))*length<K.scPlaceFree then ok=false; break end
  end
  if ok then return s end
 end
 return -1
end
local function toPlace(t,now)
 t.scLeadAnnounced=false; t.scLeadAt=nil
 t.safetyPhase='place'; t.safetySince=now; t.safetyLeft=false; t.safetyPlaceSince=-math.huge; t.safetyTarget=-1; t.firstOut=0
 t.unlapTried=false -- Beta 1.64 (lot 5) : un dédoublement au plus par déploiement
 t.placeSerial=(t.placeSerial or 0)%K.counterMax+1; t.placeToken='sc'..t.placeSerial
end
-- Beta 1.50 : voiture de sécurité libérée à son emplacement (attente native d'AC levée ; jamais garée sans pilote) :
-- elle sort d'elle-même par la voie des stands et entre en piste, vue du joueur ; repli sur la pose en piste (hors de
-- sa vue) si elle ne quitte pas son emplacement en K.scLeaveMax s, ou la voie des stands en K.scLaneMax s.
local function toExit(t,now)
 t.safetyPhase='exit'; t.safetySince=now; t.safetyLeft=false; t.exitLeftAt=-math.huge; t.safetyPlaceSince=-math.huge
 t.safetyTarget=-1; t.firstOut=0; t.scLeadAnnounced=false; t.scLeadAt=nil; t.exitLogAt=-math.huge
 t.unlapTried=false -- Beta 1.64 (lot 5) : un dédoublement au plus par déploiement
end
-- Point de la piste (spline) en vue du joueur : moins de K.scHideAhead m devant lui ou K.scHideBehind m derrière, joueur
-- en piste (jamais dans la voie des stands).
local function seen(frame,spline,length)
 local pl=frame.player>0 and frame.cars[frame.player] or nil
 if not pl or not pl.valid or pl.pit or not pl.splineValid or length<=0 then return false end
 local d=U.spline(spline-pl.spline)*length
 return d>=0 and d<K.scHideAhead or d<0 and -d<K.scHideBehind
end
-- Meneur en piste (le mieux classé, hors voie des stands) ; 0 si aucun.
local function leaderOf(t,frame)
 local best,ref=math.huge,0
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=t.safety and b.valid and not b.pit and not b.finished and b.splineValid and (b.control or b.player) then
   local pos=(b.position or 0)>=1 and b.position or math.huge
   if ref==0 or pos<best then best=pos; ref=j end
  end
 end
 return ref
end
-- Première voiture en piste derrière la voiture de sécurité (indice, distance en m) ; 0 si aucune.
local function queueHead(t,frame,sc,length)
 local near,who=math.huge,0
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=t.safety and b.valid and not b.pit and b.splineValid then local d=U.spline(sc.spline-b.spline)*length; if d>0 and d<near then near=d; who=j end end
 end
 return who,near
end
-- Beta 1.60 (Bakou, 11 novembre : rentrée après 60 s, peloton coupé en deux, puis un tour entier sans dépassement ni
-- drapeau bleu pour les voitures loin de la ligne) : file derrière le point ref (spline de la voiture de sécurité) :
-- de proche en proche, chaque voiture à K.scBunchGap m au plus de la précédente (lead m d'avance tolérés pour la
-- première : au vert, la voiture de sécurité ralentit dans l'entrée des stands). Voitures comptées : en piste, en
-- course, hors incident. Marque c.inTrain ; renvoie le nombre de voitures dans la file et le total.
local function train(t,frame,ref,length,lead,p)
 local total=0
 for j=1,frame.count do
  local b=frame.cars[j]; local c=t.cars[j]
  c.inTrain=false; c.trainD=nil
  -- Relecture du lot 3 (S4) : jamais comptée une voiture qui ne peut pas rejoindre la file (incident écarté, retenue,
  -- en difficulté, hors piste, presque arrêtée) : le regroupement n'aboutissait jamais.
  -- Beta 1.64 (lot 5) : autorisées et dédoublées (c.unlapOut) jamais comptées : elles ne retiennent pas la rentrée.
  if j~=t.safety and b.valid and not b.pit and not b.finished and b.splineValid and (b.control or b.player) and not c.incident and not c.unlapOut
   and not c.dismissed and not c.holding and not c.trouble and not b.offtrack and not (p and b.kmh<p.obstacleSpeedKmh) then
   total=total+1; c.trainD=((ref-b.spline)*length+lead)%length-lead
  end
 end
 local edge,count,last=0,0,0
 while true do
  local best,bj=math.huge,0
  for j=1,frame.count do local c=t.cars[j]; if c.trainD and not c.inTrain and c.trainD<best then best=c.trainD; bj=j end end
  -- 2.1.0 (décision du pilote du 15 décembre, Melbourne : file étirée, coupure inconnue) : voiture juste après la
  -- coupure (cut), son écart à la voiture devant (gap) et la dernière voiture de la file (last ; 0 : la voiture de
  -- sécurité), pour le journal seulement.
  if bj==0 or best-edge>K.scBunchGap then return count,total,bj,bj>0 and best-edge or 0,last end
  t.cars[bj].inTrain=true; edge=max(edge,best); count=count+1; last=bj
 end
end
-- Annonce « voiture de sécurité en piste » (pont des apps compagnes) : valeur = indice AC (0) de la voiture juste
-- derrière elle (-1 si aucune), extra = écart en m (-1 si aucune).
local function scOut(t,frame,sc,length,p)
 local who,near=queueHead(t,frame,sc,length)
 if p.yellowMessage then message(t,'scOut',who>0 and who-1 or -1,who>0 and near or -1) end
 return who,near
end
-- Pose impossible dans le délai : neutralisation (ou tour de relance) sous VSC ou FCY, voiture de sécurité gardée à
-- son emplacement.
local function placeFailed(t,frame,now,p)
 local mode=t.relaunch and p.neutralization=='vsc' and 'vsc' or 'fcy'
 note(t,'WARN',string.format('voiture de securite: pose en piste impossible (%s), %s sous %s',U.finite(t.safetyPlaceSince) and 'aucun point libre' or 'aucune reference',t.relaunch and 'tour de relance' or 'neutralisation',mode),t.safety)
 t.safetyPhase='parked'; t.safetyTarget=-1; t.safetyPlaceSince=-math.huge
 if t.neutral and t.neutralMode=='sc' then
  t.safetyFailed=true; t.neutralMode=mode
  if t.relaunch then
   t.neutralUntil=max(t.neutralUntil,now+frame.length/(p.fcySpeedKmh/3.6))
   if p.yellowMessage then message(t,mode=='vsc' and 'redRestartVsc' or 'redRestartFcy') end
  elseif p.yellowMessage then message(t,'fcy',p.fcyDeltaPct) end
 end
end
-- Beta 1.64, lot 5 (décision du pilote du 13 novembre) : tours de retard de b sur le meneur L : écart des tours moins
-- l'écart physique sur le cercle du tour (exact partout) ; une voiture du même tour est derrière le meneur au
-- classement, donc toute voiture physiquement devant lui dans la file a un tour de moins. Donnée invalide : 0.
-- Relecture 164e (A8) : phys (part de tour, positive derrière le meneur), écart pris le long de la file quand il est
-- connu : une voiture du même tour à plus d'un demi-tour derrière le meneur n'est plus comptée attardée (le repli sur
-- un demi-tour la comptait). Inconnu : écart sur le cercle du tour, comme avant.
function M.lapsDown(L,b,phys)
 if not (L.lapValid and b.lapValid and L.splineValid and b.splineValid) then return 0 end
 if phys then return math.floor(Progress.distance(L)-Progress.distance(b)-phys+0.5) end
 return math.floor(Progress.distance(L)-Progress.distance(b)-U.spline(L.spline-b.spline)+0.5)
end
-- Voiture i autorisée à se dédoubler à cette image (une seule à la fois).
-- 2.0.8-test2h5 : ou attardée entre elle et le meneur (c.scWave), mêmes exemptions.
function M.unlapping(t,i)
 return i>0 and (i==t.unlapCar and t.unlapState=='run' or t.cars[i]~=nil and t.cars[i].scWave==true) and t.neutral and t.neutralMode=='sc' and t.safetyPhase=='out' and not t.red and not t.safetyFailed and not t.relaunch and not t.scFinal
end
local function zoneOnTrack(t) for k=1,t.zoneCount do if t.zones[k].onTrack then return true end end return false end
-- Relecture 164e (A1, A10) : tours restants du meneur ; course au temps : temps restant en tours de voiture de sécurité,
-- plus le tour supplémentaire de la session ; format inconnu : nil.
local function lapsLeft(frame)
 if (frame.sessionLaps or 0)>0 and not frame.timedRace then return frame.sessionLaps-Pits.leaderLaps(frame) end
 if frame.timedRace==true and frame.length>0 then return (frame.left or 0)/(frame.length/(K.scNominalKmh/3.6))+(frame.extraLap==true and 1 or 0) end
 return nil
end
-- Relecture 164e (A10) : assez de tours pour n attardées (au lancement et avant chaque autorisation) : au moins
-- SK.minLaps, et plus que n délais par voiture (un tour de voiture de sécurité borné) plus 2 tours de voiture de sécurité
-- (attente de la ligne, tour de rentrée), comptés en tours de voiture de sécurité, plus 1 : jamais une course finie
-- sous voiture de sécurité à cause du dédoublement.
local function unlapRoom(laps,n,scLap)
 return laps>=SK.minLaps and laps>(n*U.clamp(scLap,SK.passMin,SK.passMax)+2*scLap)/scLap+1
end
-- Beta 1.64, lot 5 : dédoublement comme en F1. File formée derrière la voiture de sécurité (format de course connu,
-- une classe, au moins SK.minLaps tours restants, aucun incident en piste) : les attardées de la file (liste figée,
-- de l'avant vers l'arrière) doublent une par une la file et la voiture de sécurité ; elle rentre ensuite à la fin du
-- tour suivant. Vrai : la voiture de sécurité reste en piste.
local function unlapHold(t,frame,now,p,profile,car,inTrain,total,late)
 if t.unlapState=='run' then return true end
 if t.unlapState=='done' then
  if not t.unlapRelease then return true end
  unlapClear(t); return false
 end
 if t.unlapTried or inTrain<total or late or not (car.valid and not car.pit and car.splineValid and frame.length>0) then return false end
 t.unlapTried=true
 if p.noUnlap or profile~='C' or t.relaunch or t.formation or t.scFinal then return false end
 local laps=lapsLeft(frame)
 if not laps then return false end
 local lead=leaderOf(t,frame); if lead==0 then return false end
 local L=frame.cars[lead]; local nLapped=0
 -- Relecture 164e (A8) : meneur dans la file : écart de chaque voiture pris le long de la file (trainD).
 local lt=t.cars[lead].inTrain and t.cars[lead].trainD or nil
 local scLap=frame.length/(K.scNominalKmh/3.6)
 for j=1,frame.count do
  local b=frame.cars[j]; local c=t.cars[j]
  if j~=lead and c.inTrain and not (t.dq and t.dq[j]) and M.lapsDown(L,b,lt and c.trainD and (c.trainD-lt)/frame.length)>=1 then
   local k=nLapped
   while k>0 and t.cars[t.unlapList[k]].trainD>c.trainD do t.unlapList[k+1]=t.unlapList[k]; k=k-1 end
   t.unlapList[k+1]=j; nLapped=nLapped+1
  end
 end
 if nLapped==0 then return false end
 local why=p.multiClass==true and (t.classes or 0)>1 and 'course multi-classe' or not unlapRoom(laps,nLapped,scLap) and 'fin de course proche' or zoneOnTrack(t) and 'incident en piste'
 if why then note(t,'INFO',string.format('voiture de securite: dedoublement non lance (%s, %d attardee(s))',why,nLapped),t.safety); return false end
 t.unlapState='run'; t.unlapN=nLapped; t.unlapK=0; t.unlapCar=0; t.unlapDone=0; t.unlapRelease=false
 t.unlapNext=now+SK.settle; t.unlapUntil=now+SK.budget
 note(t,'INFO',string.format('voiture de securite: file formee, %d attardee(s) autorisee(s) a se dedoubler une par une',nLapped),t.safety)
 return true
end
-- Beta 1.64, lot 5 : dédoublement à chaque image : interrompu (drapeau rouge, fin de neutralisation, voiture de
-- sécurité indisponible ou plus en piste, dernier tour), autorisation suivante quand la précédente a doublé la voiture
-- de sécurité (ou n'a pas pu), libération mémorisée au passage de la ligne de la voiture de sécurité ; exemptées (scFree)
-- recalculées : l'autorisée, et les voitures arrivées pendant une arrivée neutralisée.
local function unlapStep(t,frame,now,p,length)
 local sc=t.safety>0 and frame.cars[t.safety] or nil
 -- 2.0.8-test2h5 : attardées autorisées ou rejoignant la fin de la file hors dédoublement : oubliées à la fin de la
 -- neutralisation par la voiture de sécurité.
 -- Relecture de la test2h7 (point 2) : aussi dès que la voiture de sécurité quitte la phase « out » (tour de rentrée),
 -- comme les dédoublées 1.64 : une attardée revenue en fin de file y est comptée, et au vert elle ne double pas la file
 -- avant la ligne (avant : jamais dans la file, « depassement permis aussitot »).
 if t.waved and t.unlapState=='none' and not (t.neutral and t.neutralMode=='sc' and not t.red and t.safetyPhase=='out') then unlapClear(t) end
 local scLap=length>0 and length/(K.scNominalKmh/3.6) or 0
 if t.unlapState~='none' then
  local why=t.red and 'drapeau rouge' or not t.neutral and 'fin de neutralisation' or (t.neutralMode~='sc' or t.safetyFailed) and 'voiture de securite indisponible' or t.scFinal and 'dernier tour'
   or (t.relaunch or t.safetyPhase~='out' or not sc or not sc.valid or sc.pit or not sc.splineValid or length<=0) and 'voiture de securite plus en piste'
  if why then note(t,'INFO','voiture de securite: dedoublement interrompu ('..why..')',-1); unlapClear(t) end
 end
 if t.unlapState=='run' then
  local i=t.unlapCar
  if i>0 then
   local b=frame.cars[i]; local c=t.cars[i]
   local half=((b.length or K.length)+(sc.length or K.length))*0.5
   local d=b.splineValid and U.spline(sc.spline-b.spline)*length or 0
   local why=(not b.valid or b.finished) and 'hors course' or b.pit and 'aux stands' or (c.incident or c.holding) and 'accidentee' or now-t.unlapAt>=U.clamp(scLap,SK.passMin,SK.passMax) and 'delai depasse'
   if not why and d<-2*half then
    t.unlapDone=t.unlapDone+1; t.unlapCar=0; c.scBehind=false; c.scPassed=false; c.scLift=false; c.scAhead=true
    note(t,'INFO',string.format('voiture de securite: %s s est dedoublee (%d / %d)',b.name,t.unlapDone,t.unlapN),i)
   elseif why then
    t.unlapCar=0; c.unlapOut=false
    note(t,'INFO',string.format('voiture de securite: %s ne se dedouble pas (%s), reste dans la file',b.name,why),i)
   end
  end
  if t.unlapCar==0 then
   -- Relecture 164e (A10) : avant chaque autorisation, assez de tours pour les attardées restantes, sinon arrêté (la
   -- voiture de sécurité rentre ensuite comme d'habitude).
   local stop=zoneOnTrack(t) and 'incident en piste' or now>=t.unlapUntil and 'delai maximal'
    or t.unlapK<t.unlapN and not unlapRoom(lapsLeft(frame) or math.huge,t.unlapN-t.unlapK,scLap) and 'fin de course proche'
   if stop and t.unlapK<t.unlapN then note(t,'INFO',string.format('voiture de securite: dedoublement arrete (%s), %d attardee(s) restent dans la file',stop,t.unlapN-t.unlapK),t.safety); t.unlapK=t.unlapN end
   while t.unlapCar==0 and t.unlapK<t.unlapN and now>=t.unlapNext do
    t.unlapK=t.unlapK+1
    local j=t.unlapList[t.unlapK]; local b=frame.cars[j]; local c=t.cars[j]
    local why=(not b.valid or b.finished) and 'hors course' or b.pit and 'aux stands' or (c.incident or c.holding or c.trouble or b.offtrack) and 'accidentee'
    if why then note(t,'INFO',string.format('voiture de securite: %s ne se dedouble pas (%s), reste dans la file',b.name,why),j)
    else
     t.unlapCar=j; t.unlapAt=now; c.unlapOut=true
     note(t,'INFO',string.format('voiture de securite: %s autorisee a se dedoubler (%d / %d)',b.name,t.unlapK,t.unlapN),j)
     if p.yellowMessage then message(t,'scUnlap',j-1,t.unlapN-t.unlapK,b.name) end
    end
   end
   if t.unlapCar==0 and t.unlapK>=t.unlapN then
    t.unlapState='done'; t.unlapDoneAt=now; t.unlapRelease=t.unlapDone==0
    note(t,'INFO',string.format('voiture de securite: dedoublement termine (%d / %d), %s',t.unlapDone,t.unlapN,t.unlapDone>0 and 'rentre au prochain passage de la ligne' or 'rentre ce tour'),t.safety)
   end
  end
 end
 if t.unlapState=='done' and not t.unlapRelease and sc and sc.splineValid then
  if t.unlapLast>0.5 and sc.spline<0.5 and U.spline(sc.spline-t.unlapLast)>=0 or now-t.unlapDoneAt>=SK.doneLaps*scLap then t.unlapRelease=true end
 end
 t.unlapLast=sc and sc.splineValid and sc.spline or -1
 -- Relecture 164e (A11) : dernière voiture de la file derrière la voiture de sécurité (dédoublées comprises hors file),
 -- seulement une fois une voiture dédoublée (allure des dédoublées, M.cap).
 t.unlapTail=0
 if (t.unlapState~='none' and t.unlapDone>0 or t.waved) and sc and sc.valid and not sc.pit and sc.splineValid and length>0 then
  train(t,frame,sc.spline,length,0,p)
  local far=-1
  for j=1,frame.count do local c=t.cars[j]; if c.inTrain and c.trainD>far then far=c.trainD; t.unlapTail=j end end
 end
 for j=1,frame.count do t.cars[j].scFree=M.unlapping(t,j) or t.scFinal and frame.finished and frame.cars[j].finished==true end
 -- Relecture 164e (A9) : sous neutralisation par la voiture de sécurité, elle ni en tête de la file ni en train de
 -- rentrer (appelée, sortie, pose, rappelée ou garée, arrivée neutralisée) : jamais une cible de la file, la doubler
 -- n'est pas une faute.
 if t.safety>0 then local c=t.cars[t.safety]; c.scFree=c.scFree or t.neutral and t.neutralMode=='sc' and not t.safetyFailed and t.safetyPhase~='out' and t.safetyPhase~='in' end
end
-- Beta 1.64, lot 5 : dernier tour du meneur (même formule que le drapeau blanc de src/panel.lua) ; format inconnu : jamais.
-- Relecture 164e (A1) : course au temps avec un tour supplémentaire (frame.extraLap) : le dernier tour est celui qui suit
-- le passage du meneur après le temps écoulé (t.zeroLaps : ses tours au temps écoulé), jamais le tour où le temps
-- s'écoule (la voiture de sécurité rentrait un tour trop tôt).
local function lastLap(t,frame)
 if (frame.sessionLaps or 0)>0 and not frame.timedRace then return Pits.leaderLaps(frame)+1>=frame.sessionLaps end
 return frame.timedRace==true and (frame.left or 1)<=0 and (frame.extraLap~=true or Pits.leaderLaps(frame)>t.zeroLaps)
end
-- Beta 1.64, lot 5 : arrivée neutralisée. Dernier tour sous voiture de sécurité (course) : elle rentre sans relance
-- (appelée, elle ne sort pas), la file franchit le damier dans l'ordre, sans dépassement. Durée du tour du meneur
-- mesurée à chaque image (borne lointaine). Levée par un drapeau rouge ou la fin de la neutralisation.
local function finalLatch(t,frame,now,p,profile)
 local laps=Pits.leaderLaps(frame)
 if laps~=t.leadLaps then
  if t.leadLaps>=0 and U.finite(t.leadLapAt) then t.leadLapDur=now-t.leadLapAt end
  t.leadLaps=laps; t.leadLapAt=now
 end
 -- Relecture 164e (A1) : noté à chaque image, neutralisation ou non (voiture de sécurité appelée pendant le tour
 -- supplémentaire, temps écoulé sous drapeau vert).
 if frame.timedRace~=true or (frame.left or 1)>0 then t.zeroLaps=-1 elseif t.zeroLaps<0 then t.zeroLaps=laps end
 if t.scFinal then if t.red or not t.neutral or t.safety==0 then t.scFinal=false end; return end
 -- Annulée (preuve) : jamais réaccrochée pendant la même neutralisation (sinon le vert ne venait jamais).
 if t.scFinalOff then if not t.neutral then t.scFinalOff=false end; return end
 -- 2.0.6 w (passe 21, course du 26 novembre : arrivée derrière la voiture de sécurité du tour de relance) : tour de
 -- relance sous voiture de sécurité compris, une fois toutes les sorties des stands ouvertes (t.releaseN nul) ; avant,
 -- jamais : la voiture de sécurité rentrait au dernier tour (point 4 de la passe 21) et donnait le vert.
 if profile~='C' or not frame.started or not t.neutral or t.neutralMode~='sc' or t.safety==0 or t.safetyFailed or t.relaunch and t.releaseN>0 or t.formation or t.red or not lastLap(t,frame) then return end
 -- Relecture 164e (A1) : accrochée au tour supplémentaire : il est déjà compté (jamais un second tour de plus).
 -- 2.0.6 w (passe 21) : accrochée pendant un tour de relance (sorties des stands toutes ouvertes) : la relance est finie,
 -- c'est une neutralisation ordinaire (une annulation ne laisse jamais t.relaunch vrai sans neutralisation).
 if t.relaunch then t.relaunch=false end
 t.scFinal=true; t.scFinalAt=now; t.scFinalLaps=laps; t.scCrossAt=-math.huge; t.scExtra=frame.extraLap==true; t.scFlagAt=-math.huge
 local ph=t.safetyPhase
 if ph=='out' or ph=='in' then
  if ph=='out' then t.safetySince=now end
  t.safetyPhase='in'; note(t,'INFO','voiture de securite: dernier tour, rentre sans relance (arrivee neutralisee)',t.safety)
 else
  -- Relecture 164e (A9) : en sortie aussi, ramenée à son stand (jamais « rentrée » par la piste devant des voitures
  -- lancées).
  t.safetyPhase='parked'; note(t,'INFO','voiture de securite: dernier tour, reste aux stands (arrivee neutralisee)',t.safety)
 end
 if p.yellowMessage then message(t,'scFinish') end
end
-- Beta 1.64, lot 5 : arrivée neutralisée tenue (aucun nouvel incident, aucun vert, aucune levée au délai). Annulée sur
-- preuve : le meneur franchit la ligne sans damier (SK.finalCross s ; course au temps : une fois, le tour de plus
-- d'AC), ou borne lointaine. Après le damier : tenue jusqu'au passage de toutes les voitures (au plus SK.holdLaps tour).
local function finalStep(t,frame,now,p)
 local car=frame.cars[t.safety]; local scLap=frame.length/(K.scNominalKmh/3.6)
 if t.safetyPhase=='in' then
  local crossed=car.valid and not car.pit and car.splineValid and t.safetyLastSpline>0.5 and car.spline<0.5 and U.spline(car.spline-t.safetyLastSpline)>=0
  if car.pit then t.safetyPhase='parking'; note(t,'INFO','arrivee neutralisee: voiture de securite aux stands, file jusqu au damier',t.safety)
  elseif crossed or now-t.safetySince>=K.scInMax then t.safetyPhase='parked'; t.safetyReturnAt=now; note(t,'INFO','arrivee neutralisee: voiture de securite rappelee a son stand, file jusqu au damier',t.safety) end
 end
 if not frame.finished then
  local why=nil
  if Pits.leaderLaps(frame)>t.scFinalLaps then
   if not U.finite(t.scCrossAt) then t.scCrossAt=now; t.scCrossLeft=frame.left or 0 end
   if now-t.scCrossAt>=SK.finalCross then
    if frame.timedRace==true and t.scCrossLeft<=0 and not t.scExtra then
     t.scExtra=true; t.scFinalLaps=Pits.leaderLaps(frame); t.scCrossAt=-math.huge
     note(t,'INFO','arrivee neutralisee: tour de plus apres la fin du temps, neutralisation tenue',-1)
    else why='pas de drapeau a damier au passage du meneur' end
   end
  end
  if not why and now-t.scFinalAt>=SK.finalMax*math.max(scLap,t.leadLapDur) then why='delai depasse' end
  if why then
   t.scFinal=false; t.scFinalOff=true
   if car.pit and t.safetyPhase~='in' then t.safetyPhase='in'; t.safetySince=now end
   note(t,'WARN','arrivee neutralisee annulee ('..why..'), relance normale',-1)
   -- Relecture 164e (A6) : voiture de sécurité déjà rappelée ou garée hors de la voie des stands (jamais de retour par
   -- le chemin vert ordinaire) : drapeau vert aussitôt, avec la règle de reprise (jamais un vert sans « pas de
   -- dépassement jusqu'à la ligne », ni une file sans voiture de sécurité jusqu'au délai).
   if t.safetyPhase~='in' then
    t.neutral=false; t.ending=false; t.restartSerial=(t.restartSerial or 0)+1; t.greenUntil=now+K.greenShow
    note(t,'INFO','drapeau vert: arrivee neutralisee annulee, voiture de securite rappelee a son stand'..(p.restartOvertake=='scIn' and ', depassement permis' or ''),t.safety)
    restartRule(t,frame,now,p)
   end
  end
  return
 end
 local left=0
 for j=1,frame.count do local b=frame.cars[j]; if j~=t.safety and b.valid and not b.pit and not b.finished and b.splineValid and (b.control or b.player) and not b.safetyCar and not t.cars[j].incident then left=left+1 end end
 if not U.finite(t.scFlagAt) then t.scFlagAt=now; note(t,'INFO',string.format('arrivee neutralisee: drapeau a damier, %d voiture(s) encore en piste',left),-1) end
 if left==0 or now-t.scFlagAt>=SK.holdLaps*scLap then
  t.neutral=false; t.scFinal=false; t.ending=false
  note(t,'INFO',left==0 and 'arrivee neutralisee: toutes les voitures ont franchi la ligne' or string.format('arrivee neutralisee: levee apres %.0f s (%d voiture(s) encore en piste)',now-t.scFlagAt,left),-1)
 end
end
-- 2.0.6 r (passe 15, décision du pilote du 25 novembre) : écart à la trajectoire des IA (m, valeur absolue), une seule
-- lecture pour la ligne « incident: » et pour l'incident majeur : celle du drapeau rouge (passable : lineLat, voiture
-- lente, puis splineLat), puis celle du jugement des collisions (a.trackLat) ; nil s'il est inconnu.
local function lineOffset(a)
 return a.lineLatValid and math.abs(a.lineLat) or a.splineLatValid and math.abs(a.splineLat) or a.trackLatValid and math.abs(a.trackLat) or nil
end
-- 2.0.6 t (passe 17, relecture du tour 12) : demi-largeur de la piste du côté de la voiture (même lecture que lineOffset,
-- signée ; repère du SDK comme src/grid.lua : écart*offsetSign>0 -> largeur droite) ; sens latéral (t.offsetSign, mis
-- par src/engine.lua) ou largeur de ce côté inconnus : edge (côté le plus large), comme avant.
local function sideEdge(t,a,edge)
 local lat=a.lineLatValid and a.lineLat or a.splineLatValid and a.splineLat or a.trackLatValid and a.trackLat or nil
 local sign=t.offsetSign or 0
 if lat==nil or lat==0 or sign==0 then return edge end
 local w=lat*sign>0 and (a.rightWidth or 0) or (a.leftWidth or 0)
 return w>0 and w or edge
end
-- 2.0.6 w (passe 21, course du 26 novembre : « neutralisation: vsc » sans dire pour quelle voiture) : règle et voitures à
-- l'origine d'une neutralisation, pour sa ligne du journal (écrite seulement quand elle commence) : voitures immobilisées
-- sur la trajectoire, sinon immobilisées longtemps hors d'elle, sinon plusieurs voitures immobilisées en piste.
local causeNames={}
local function majorCause(t,frame,majors,held)
 local want=majors>0 and 'line' or nil
 -- 2.0.6 (passe 31) : IA hors d'état de rouler (en incident ou non) : sa propre raison.
 if not want then for i=1,frame.count do if t.cars[i].unfitMajor then want='unfit'; break end end end
 if not want then for i=1,frame.count do local c=t.cars[i]; if c.incident and c.majorWhy=='long' then want='long'; break end end end
 local n=0
 for i=1,frame.count do
  local c=t.cars[i]
  if want=='unfit' and c.unfitMajor or c.incident and c.majorWhy and (c.majorWhy==want or not want and held>=2) then n=n+1; causeNames[n]=frame.cars[i].name end
 end
 for k=#causeNames,n+1,-1 do causeNames[k]=nil end
 if n==0 then return '' end
 return string.format(' (%s : %s)',want=='line' and 'sur la trajectoire' or want=='unfit' and 'IA hors d etat de rouler' or want=='long' and 'arretee longtemps hors de la trajectoire' or 'plusieurs voitures immobilisees en piste',table.concat(causeNames,', '))
end

-- FIA WEC 2026, art. 14.5.2, 14.6.5 et 14.5.4 : entrée des stands fermée sous FCY, puis trois tours sous voiture de
-- sécurité, deux si elle suit un FCY d'au moins un tour.
function M.pitAccess(t,frame,p,profile,now)
 -- The 2.1.0 rule (GT and Endurance rules): pit entry closed under FCY, and during the first K.scClosedLaps nominal
 -- Safety Car laps with 'pitFcySc', counted in time (the lap-count variant was not agreed).
 local closure=profile=='C' and t.neutral and p.pitsClosed or 'open'
 local scLap=frame.length/(K.scNominalKmh/3.6)
 return closure~='open' and (t.neutralMode=='fcy' or closure=='pitFcySc' and t.neutralMode=='sc' and now-t.neutralSince<(K.scClosedLaps-((t.fcyBefore or 0)>=frame.length/(80/3.6) and 1 or 0))*scLap)
end

-- Au vert, un arrêt franc sur la trajectoire suffit. Le délai plus long
-- des drapeaux locaux ne doit pas laisser passer un départ entre deux mesures.
function M.rollObstacle(t,frame)
 local near=math.huge
 -- 2.0.5 c (relecture) : incident entre la tête et la ligne (abscisse proche de 1, donc presque un tour « après la
 -- ligne ») : il est devant elle aussi, compté à 0 m (avant : ignoré, vert donné avec la voiture arrêtée devant la tête).
 local head=(t.relaunchLeader or 0)>0 and frame.cars[t.relaunchLeader] or nil
 local function distance(slot,spline)
  if head and head.splineValid and slot~=t.relaunchLeader and ((spline-head.spline)%1)*frame.length<=(t.relaunchToLine or 0) then return 0 end
  return spline*frame.length
 end
 for k=1,t.zoneCount do
  local z=t.zones[k]
  near=min(near,distance(z.slot,z.spline))
 end
 for i=1,frame.count do
  local c,a=t.cars[i],frame.cars[i]
  -- halt écarte déjà les voitures en file, les apparitions et les stands.
  if c.halt>=0.5 and c.still>=0.5 and not c.incident and not c.dismissed and not c.parked and a.valid
   and a.splineValid and not a.pit and not a.finished and not a.offtrack and not a.teleport and not a.safetyCar then
   local lat=lineOffset(a)
   if not lat or lat<=K.doubleOnTrackLat then near=min(near,distance(i,a.spline)) end
  end
 end
 return near
end
-- ready : session lancée, hors grille de départ. Une voiture arrêtée, en tête-à-queue ou à contresens est un incident ;
-- hors piste depuis longtemps, elle est considérée comme dégagée par les commissaires.
function M.update(t,frame,p,profile,now,dt,ready,seed)
 -- Beta 1.59 (relecture) : point difficile oublié plus vite en course (2 x K.hotspotWindow s).
 t.hotspotForget=profile=='C' and K.hotspotForgetRace or K.hotspotForget
 t.frameId=(t.frameId+1)%K.counterMax; t.now=now
 t.zoneCount=0; t.activeCount=0; t.holdCount=0; t.onTrack=0
 t.redCount=0; t.redStopped=0; t.redQueued=0; t.redCars=t.redCars or {}
 local major=false
 -- Escalade vers la voiture de sécurité : incidents majeurs en même temps, immobilisation la plus longue.
 local majors,longest=0,0
 -- 2.0.6 r (passe 15) : voitures immobilisées en piste au délai d'incident majeur (hors grâce de redémarrage) et la plus
 -- longue ; voitures seules hors de la trajectoire à dire au journal (« pas de neutralisation »).
 local held,heldLongest,offPending=0,0,0
 local stoppedOn=0 -- 2.0.8 : IA arrêtées en piste (incident en cours, même avant le délai d'incident majeur)
 -- 2.0.6 (passe 31) : IA cassées hors d'état de rouler qui demandent une neutralisation (course, règles qui neutralisent).
 local unfit=0
 -- Départ arrêté en cours (Beta 1.34) : une voiture qui s'arrête à sa place n'est pas un incident.
 local gridStop=t.standing~='none'
 for i=1,frame.count do
  local a=frame.cars[i]; local c=t.cars[i]
  local identity=a.identity or a.id
  if c.identity~=identity or a.teleport then clearCar(c); c.identity=identity end
  if a.valid and a.splineValid and not a.pit then
   if c.lastSpline>=0 and a.kmh>=K.wrongWaySpeed and U.spline(a.spline-c.lastSpline)<0 and M.noseFirst(a,c.lastX,c.lastZ) then c.wrong=min(K.wrongWayTime*2,c.wrong+dt) else c.wrong=max(0,c.wrong-dt) end
   c.lastSpline=a.spline; c.lastX=a.x; c.lastZ=a.z
  else c.lastSpline=-1; c.wrong=0 end
  if a.valid and a.slip>K.slipDegrees and a.kmh>=K.spinSpeed then
   -- Beta 1.59 : vitesse la plus haute de la glissade, pour juger la perte de vitesse d'un vrai tête-à-queue.
   c.spinFrom=c.spin>0 and max(c.spinFrom,a.kmh) or a.kmh
   c.spin=min(K.spinTime*2,c.spin+dt)
  else c.spin=max(0,c.spin-dt) end
  -- Beta 1.59 (course de 10 tours du 10 novembre ; MJFox : peloton freiné pour une voiture à peine dans l'herbe) : une
  -- glissade de plus de K.slipDegrees degrés n'est un tête-à-queue que si la voiture perd au moins K.contactDrop km/h,
  -- ou roule déjà au pas ; une glissade rattrapée en gardant sa vitesse n'est pas un incident.
  c.spun=c.spin>=K.spinTime and (c.spinFrom-a.kmh>=K.contactDrop or a.kmh<p.obstacleSpeedKmh)
  local eligible=ready and a.valid and not a.pit and not a.finished and a.splineValid and not a.safetyCar
  -- Voiture réellement arrêtée (drapeau rouge, incident majeur) : un tête-à-queue qui roule encore n'en est pas une.
  if eligible and a.kmh<K.redStopSpeed then c.still=c.still+dt else c.still=0 end
  -- Beta 1.29 (séance d'essais du pilote) : voiture qui n'avance plus (bac à sable : elle patine, avance et recule sur
  -- place, au-delà du seuil d'arrêt par moments) : temps passé sans s'éloigner de plus de K.stuckRadius m.
  if ready and a.valid and not a.pit and not a.finished and not a.safetyCar then
   if (a.x-c.anchorX)^2+(a.z-c.anchorZ)^2>K.stuckRadius^2 then c.anchorX=a.x; c.anchorZ=a.z; c.stuckFor=0 else c.stuckFor=c.stuckFor+dt end
  else c.stuckFor=0; c.anchorX=math.huge; c.anchorZ=math.huge end
  -- Relecture 1.64 (lot 2) : fautive d'un départ avorté retenue : voiture lancée qui arrive derrière (src/grid.lua).
  c.abortTraffic=c.abortHold==true and traffic(frame,i,p)
  -- Arrêt : voiture presque arrêtée (moins de 10 km/h, pas un bouchon qui avance au pas) qui roulait déjà (pas un départ
  -- arrêté en début de session ni une sortie des stands) et qui n'attend pas simplement derrière une autre voiture
  -- lente, sauf si elle vient de heurter quelque chose. Une voiture découverte plus tard dans la session (rechargement de
  -- l'app) est supposée avoir roulé.
  if c.fresh then c.fresh=false; c.moved=frame.time>=K.spawnWindow end
  if a.pit or not a.valid then c.moved=false elseif a.kmh>=K.rejoinSpeed then c.moved=true end
  if eligible and c.moved and a.kmh<K.incidentStopSpeed and (now-c.lastCrash<=K.crashWindow or not gridStop and not queued(frame,i,p)) then c.halt=c.halt+dt else c.halt=0 end
  -- Journal : voitures lentes que les règles d'arrêt écartent (départ ou sortie des stands, voiture au pas, file).
  if eligible and a.kmh<p.obstacleSpeedKmh then c.slow=c.slow+dt else c.slow=0; c.counted=false end
  if c.slow>=K.obstacleTime and c.halt==0 and not c.counted then
   c.counted=true; local reason=not c.moved and 'spawn' or a.kmh>=K.incidentStopSpeed and 'crawl' or 'queue'
   t.suppressed[reason]=t.suppressed[reason]+1
  end
  local raw=eligible and (c.halt>=K.obstacleTime or c.spun or c.wrong>=K.wrongWayTime)
  -- Affinage 2.0.4 (Monza, 17 h 36 : une IA renvoyée à l'arrière de la grille après ses burnouts, les suivantes changeant
  -- de colonne) : burnout ou gros freinage voulu par l'app (c.burnUntil, src/antics.lua) : jamais un incident.
  if raw and c.burnUntil and now<c.burnUntil and not c.spun then raw=false end
  if raw then c.calm=0 else c.calm=c.calm+dt end
  -- Fin confirmée après quelques secondes de conduite normale : une glissade qui se stabilise reste un seul incident,
  -- et le délai d'incident majeur n'est pas remis à zéro.
  -- Une voiture encore lente après un tête-à-queue reste le même incident jusqu'à ce qu'elle reparte.
  local incident=raw or eligible and c.incident and (c.calm<K.incidentClear or a.kmh<p.obstacleSpeedKmh)
  -- Beta 1.59 (relecture) : dégagement tenu tant que la voiture reste arrêtée (pas d'incident neuf à chaque sautillement
  -- de la lecture hors piste) ; levé quand elle repart ou revient en piste plus de K.offClearBack s.
  if a.offtrack then c.backOn=0 else c.backOn=(c.backOn or 0)+dt end
  if not incident or c.still==0 or (c.backOn or 0)>K.offClearBack then c.dismissed=false end
  -- 2.0.4 (Lincoln Silva, 18 novembre) : voiture écartée garée hors piste (c.parked) : dépannée comme bloquée
  -- (src/engine.lua) tant qu'elle ne s'éloigne pas de K.stuckRadius m (patiner sur place dans le bac à sable ne compte
  -- pas), ne revient pas en piste et ne rentre pas aux stands.
  if c.stuckFor==0 or (c.backOn or 0)>K.offClearBack or a.pit or not a.valid then c.parked=false end
  if c.still==0 then c.hotspotFed=false; c.dangerFed=false end
  -- 2.0.9.1 (course du pilote du 11 décembre : zone posée là où la voiture s'arrête, 70 à 200 m après l'endroit où elle a
  -- perdu l'arrière, plafond en plein virage) : début de la dérive (glissement d'au moins K.onsetDeg degrés au-delà de
  -- K.onsetKmh km/h, une fois par épisode), relu pour placer le point difficile (M.onsetSpot).
  local slipping=a.valid and not a.pit and (a.kmh or 0)>=K.onsetKmh and U.number(a.slip,0,180,0)>=K.onsetDeg
  if slipping and not c.onsetOn and not c.incident then c.onsetSpline=a.spline; c.onsetAt=now end
  c.onsetOn=slipping
  if incident and not c.incident then
   c.since=now; c.announced=false; c.offNoted=false
   if not c.dismissed then
    t.started=t.started+1
    -- 2.0.6 q (étude 14, course du pilote du 25 novembre : rien ne disait si la voiture arrêtée bloquait la trajectoire) :
    -- écart à la trajectoire des IA (même lecture que le drapeau rouge, passable ; au-dessus de K.offLineKmh km/h,
    -- celle du jugement des collisions, a.trackLat, quand il est en service), « ? » s'il est inconnu.
    local lat=lineOffset(a)
    note(t,'INFO',string.format('incident: %s, %s, %.0f m, %.0f km/h, %s, a %s m de la trajectoire',c.halt>=K.obstacleTime and 'arret' or c.spun and 'tete-a-queue' or 'contresens',
     a.offtrack and 'hors piste' or 'en piste',a.spline*frame.length,a.kmh,a.name,lat and string.format('%.1f',lat) or '?'),i)
    -- Correctif 1.63 (Suzuka, 13 novembre : carnage du premier tour au même virage) : départ, premier tour et relance
    -- comptés aussi, seulement pour les zones dangereuses gardées par circuit (aucun point difficile armé là).
    -- 2.0.9.1 : lieu retenu pour les zones dangereuses : début de la dérive s'il est récent et derrière (M.onsetSpot).
    -- Relecture du 14 décembre : seulement pour un tête-à-queue ou un incident isolé : une voiture qui fait un écart puis
    -- s'arrête derrière un accident encore en cours (M.behindIncident : chaîne comptée ou non, départ compris) garde
    -- l'endroit où elle est.
    local chain=chainOf(t,frame,i,a.spline,now)
    local spot=(c.spun or not M.behindIncident(t,frame,i,a.spline,now)) and M.onsetSpot(t,c,a,frame.length,now,i) or a.spline
    local cls=t.classes==2 and t.classStates and t.classStates[i] and t.classStates[i].class or nil
    if t.hotspotPause then if not c.dangerFed then c.dangerFed=true; M.hotspotNote(t,spot,frame.length,now,i,true) end
    -- 2.0.6 (passe 25) : voiture arrêtée ou en tête-à-queue derrière un accident encore en cours : même chaîne.
    elseif not c.hotspotFed then c.hotspotFed=true; c.chainId=M.hotspotNote(t,spot,frame.length,now,i,false,chain,cls) end
    -- Beta 1.63 : accident pour le carnage : tête-à-queue, arrêt hors piste ou avec des dégâts ; jamais une voiture
    -- intacte arrêtée en piste dans la file derrière un accident (un freinage brusque dans la file y ressemble à un choc).
    local hurt=(a.damageSuspension or 0)>=K.slowPitSuspension or (a.damageBody or 0)>=K.slowPitBody
    if c.spun or c.halt>=K.obstacleTime and (a.offtrack or hurt) then c.wreckAt=now; c.wreckSpline=a.spline end
   end
  end
  -- Beta 1.59 : voiture arrêtée hors piste, loin de la trajectoire (plus de K.offClearLat m) depuis K.offClearTime s :
  -- dégagée comme par les commissaires (sinon au bout de K.incidentMaxAge s hors piste, comme avant).
  local edge=math.max(a.leftWidth or 0,a.rightWidth or 0)
  -- Beta 1.59.1 : hors du départ d'une course, l'écart latéral n'est pas lu : distance à la trajectoire (instantané).
  local lat=a.splineLatValid and math.abs(a.splineLat) or a.lineDistValid and a.lineDist or nil
  local beyond=(a.wheelsOut or 0)>=4 or edge>0 and lat~=nil and lat>edge+K.offClearEdge
  local clear=incident and not c.dismissed and a.offtrack and beyond and c.still>=K.offClearTime and lat~=nil and lat>K.offClearLat
  if incident and (c.dismissed or clear or a.offtrack and now-c.since>K.incidentMaxAge) then
   if not c.dismissed then note(t,'INFO',clear and 'incident ecarte: arretee hors piste, loin de la trajectoire depuis '..K.offClearTime..' s' or 'incident ecarte: hors piste depuis plus de '..K.incidentMaxAge..' s',i) end
   c.dismissed=true; c.parked=true; incident=false
  end
  if incident then
   c.spline=a.spline; c.onTrack=not a.offtrack; t.activeCount=t.activeCount+1
   -- Beta 1.59 : double jaune pour une voiture en piste arrêtée, lente (moins de obstacleSpeedKmh km/h, jamais moins de
   -- K.doubleFloorKmh) ou à contresens ; une voiture qui roule encore à bonne allure en piste : jaune simple. Jugé en
   -- direct, gardé pendant la tenue de la zone.
   -- 2.0.6 r (passe 15, décision du pilote du 25 novembre) : aussi hors piste juste au-delà du bord (centre à
   -- K.doubleNearEdge m au plus au-delà de la largeur de piste lue depuis la trajectoire des IA, côté le plus large :
   -- jamais moins de double) ; écart ou largeur inconnus : jaune simple, comme avant.
   -- 2.0.6 t (passe 17, relecture du tour 12) : largeur du côté de la voiture (sideEdge) ; avant, toujours le côté le plus
   -- large (double jusqu'à 11 + 1,5 m du côté étroit d'une piste dissymétrique).
   local edge=sideEdge(t,a,edge)
   local off=a.offtrack and edge>0 and lineOffset(a) or nil
   local near=off~=nil and off<=edge+K.doubleNearEdge
   -- 2.0.6 w (passe 21, course du 26 novembre : voitures arrêtées à 9 et 10 m de la trajectoire, contre le mur à la sortie
   -- d'un virage large, en double jaune ; décision du pilote du 26 novembre) : en piste, double seulement à
   -- K.doubleOnTrackLat m au plus de la trajectoire des IA (écart inconnu : double, comme avant) ; hors piste, inchangé.
   local lat=c.onTrack and lineOffset(a) or nil
   local onLine=c.onTrack and (lat==nil or lat<=K.doubleOnTrackLat)
   c.double=(onLine or near) and (a.kmh<math.max(p.obstacleSpeedKmh,K.doubleFloorKmh) or c.halt>0 or c.wrong>=K.wrongWayTime)
   if c.onTrack and not a.player then t.onTrack=t.onTrack+1; if c.still>0 then stoppedOn=stoppedOn+1 end end
   if c.spun then c.spunIncident=true end
   -- Incident majeur : voiture immobile en piste (pas une voiture qui roule au pas), apparue depuis la dernière
   -- neutralisation levée au délai maximal.
   -- 2.0.6 r (passe 15, décision du pilote du 25 novembre, « moins de neutralisations partout ») : seulement si elle
   -- bloque la trajectoire des IA (centre à K.majorLineLat m au plus ; écart inconnu : bloquante, comme avant) ou si
   -- plusieurs voitures sont immobilisées en piste (après la boucle) ; seule hors de la trajectoire : jaune local, incident
   -- majeur K.majorOffLineExtra s plus tard. Hors de la trajectoire, tant que l'app essaie de la faire repartir (au plus
   -- K.rejoinMaxTime s depuis le premier essai) : jamais comptée.
   c.offPending=false; c.majorWhy=false
   if c.onTrack and c.still>=p.majorIncidentTime and c.since>t.neutralEnd then
    local off=lineOffset(a); local onLine=off==nil or off<=K.majorLineLat; local counted=false
    if onLine or not (c.rejoining and not c.cannot and c.rejoinSince~=nil and now-c.rejoinSince<K.rejoinMaxTime) then
     held=held+1; heldLongest=max(heldLongest,c.still); c.majorWhy='held'
     -- 2.0.6 t (passe 17, décision du pilote du 25 novembre) : voiture de sécurité comptée seulement sur la trajectoire
     -- (majors) ; hors d'elle, incident majeur (VSC ou FCY) et immobilisation longue seulement.
     if onLine or c.still>=p.majorIncidentTime+K.majorOffLineExtra then counted=true; major=true; c.majorWhy=onLine and 'line' or 'long'; if onLine then majors=majors+1 end; longest=max(longest,c.still) end
    end
    if not counted then c.offPending=true; c.offLat=off; offPending=offPending+1 end
   end
  -- 2.0.6 (passe 32, course du 30 novembre, décision du pilote du 30 novembre) : incident écarté par l'app (arrêtée hors
  -- piste, loin de la trajectoire, clear) : aucune tenue p.yellowHold après lui ; toute autre fin : tenue comme avant.
  elseif c.incident then
   c.clearedAt=K.yellowDismissedNoHold and clear and -math.huge or now
   -- Keep the local warning, but do not hold a double yellow or its
   -- emergency speed target for an obstacle confirmed clear.
   if p.realisticPace and a.valid and (a.pit or a.finished or clear or a.splineValid and not a.teleport and a.kmh>=p.obstacleSpeedKmh and c.calm>=K.incidentClear) then
    c.double=false; c.onTrack=false
   end
   note(t,'INFO',string.format('incident termine apres %.1f s',now-c.since),i)
  end
  if not incident then c.spunIncident=false end
  -- Beta 1.47 (décision du pilote) : voiture arrêtée depuis K.redIncidentStill s. Comptée pour le drapeau rouge si elle
  -- l'est à cause d'un incident (dégâts, tête-à-queue, arrêt hors de la trajectoire ou hors piste, arrêt seule en
  -- pleine piste) ; une voiture intacte, sur la trajectoire, qui attend derrière une voiture arrêtée est dans la file :
  -- jamais comptée.
  -- 2.0.5 c (relecture) : jamais les IA tenues sur la grille de l'app (gridStop) : une grille qui attend le joueur plus de
  -- K.redIncidentStill s les comptait « voitures arretees » (ligne « pas de drapeau rouge » pendant un départ normal).
  if eligible and not gridStop and not a.player and c.still>=K.redIncidentStill and now-c.still>t.redEnd then
   t.redStopped=t.redStopped+1
   local damaged=(a.damageSuspension or 0)>=K.slowPitSuspension or (a.damageBody or 0)>=K.slowPitBody
   local offLine=a.offtrack or a.lineLatValid and math.abs(a.lineLat)>K.redOffLine or not a.lineLatValid and a.splineLatValid and math.abs(a.splineLat)>K.redOffLine
   if queued(frame,i,p) and not damaged and not c.spunIncident and not offLine then t.redQueued=t.redQueued+1
   elseif incident or damaged or c.spunIncident or offLine then t.redCount=t.redCount+1; t.redCars[t.redCount]=i end
  end
  c.incident=incident
  if incident or now-c.clearedAt<p.yellowHold then
   t.zoneCount=t.zoneCount+1; local z=t.zones[t.zoneCount]; z.slot=i; z.spline=c.spline; z.onTrack=c.double
  end
  -- Beta 1.63 (demande du pilote : jaunes de secteur invisibles en course d'IA seules) : ouverture et fermeture d'une
  -- zone jaune notées au journal (voiture, endroit, simple ou double), seulement drapeaux jaunes en service.
  local zone=p.yellowEnabled and (incident or now-c.clearedAt<p.yellowHold)
  if zone and not c.zoneOpen then
   c.zoneOpen=true; c.zoneOpenAt=now; c.zoneDouble=c.double==true; c.zoneDoubleAt=c.zoneDouble and now or -math.huge; c.zoneSingleAt=-math.huge
   note(t,'INFO',string.format('zone jaune ouverte: %s a %.0f m (%s)',a.name,c.spline*math.max(frame.length,0),c.double and 'double' or 'simple'),i)
  -- 2.0.6 x (passe 22, course du 27 novembre : voitures arrêtées d'abord près de la trajectoire puis poussées loin d'elle,
  -- le journal ne disait jamais la zone redevenue simple ; décision du pilote du 27 novembre) : retour au jaune simple noté
  -- aussi ; chaque état tenu K.zoneSwitchGap s au moins avant la ligne suivante (une voiture à la limite ne remplit pas
  -- le journal). Ligne « passe en double » inchangée tant que la zone n'est jamais redevenue simple.
  elseif zone and c.double and not c.zoneDouble and now>=c.zoneSingleAt+K.zoneSwitchGap then
   c.zoneDouble=true; c.zoneDoubleAt=now; note(t,'INFO',string.format('zone jaune: %s passe en double',a.name),i)
  elseif zone and c.zoneDouble and not c.double and now>=c.zoneDoubleAt+K.zoneSwitchGap then
   c.zoneDouble=false; c.zoneSingleAt=now; note(t,'INFO',string.format('zone jaune: %s redevient simple',a.name),i)
  elseif not zone and c.zoneOpen then
   c.zoneOpen=false; note(t,'INFO',string.format('zone jaune fermee: %s apres %.0f s',a.name,now-c.zoneOpenAt),i)
  end
  -- Accident d'une IA : forte décélération avec contact, sortie de piste ou tête-à-queue, puis quasi-arrêt.
  c.contact=c.contact or a.collided or a.offtrack or a.slip>K.slipDegrees
  if now-c.windowStart>=K.contactWindow then
   if c.window-a.kmh>=K.contactDrop and c.contact then c.crashAt=now; c.lastCrash=now end
   c.window=a.kmh; c.windowStart=now; c.contact=false
  end
  local candidate=p.incidentStop and ready and a.valid and a.control and not a.player and not a.pit and not a.finished and not a.safetyCar
  -- Retenue hors piste seulement : en piste, l'IA repart aussitôt, jamais immobilisée sur la trajectoire.
  if candidate and not c.holding and a.offtrack and now-c.crashAt<=K.crashSettle and a.kmh<p.obstacleSpeedKmh then
   c.slowHeld=true -- 2.0.8.1 : déjà retenue pour cette sortie, la règle du retour lent ne la retient pas une 2e fois
   c.crashes=(c.crashes+1)%K.counterMax; c.holding=true; c.crashAt=-math.huge
   c.holdUntil=now+U.lerp(p.incidentStopMin,p.incidentStopMax,U.unit(seed,i,K.crashSalt+c.crashes)); c.holdMax=c.holdUntil+(profile=='J' and K.rejoinWaitMaxJ or K.rejoinWaitMax)
   c.holdStart=now; t.held=t.held+1; note(t,'INFO',string.format('IA accidentee arretee %.1f s, %s',c.holdUntil-now,a.name),i)
  end
  -- 2.0.8.1 (audit de la course de Spa app coupée du 9 décembre : deux IA revenues en piste en roulant à 17 et 35 km/h
  -- juste devant le trafic, percutées à 180-220 km/h ; décision du pilote « retour lent retenu ») : IA hors piste qui roule
  -- lentement (de K.slowRejoinMinKmh à K.slowRejoinKmh km/h) pendant un vrai incident (tête-à-queue, arrêt : c.incident
  -- ou c.spun ; jamais une simple coupure par l'échappatoire), avec une voiture lancée qui arrive (règle de reprise,
  -- traffic) : tenue au pas (K.slowRejoinCrawlKmh km/h, c.crawl, src/applier.lua) jusqu'à la piste libre derrière, son
  -- retour sur la piste ou l'attente maximale ; une fois par sortie (c.slowHeld, levé de retour en piste à
  -- K.slowRejoinKmh km/h). Course de Spa du 9 décembre (2.0.8.1k, réglages extrêmes) : retenue à l'arrêt, AC serrait le
  -- frein hors piste et l'IA ne repartait plus seule (reposée 25 à 40 s plus tard) ; décision du pilote : au pas, sans arrêt.
  if not a.offtrack and a.kmh>=K.slowRejoinKmh then c.slowHeld=false end
  if K.slowRejoinHold and candidate and not c.holding and not c.crawl and not c.slowHeld and a.offtrack and a.kmh>=K.slowRejoinMinKmh and a.kmh<K.slowRejoinKmh
   and (c.incident or c.spun) and traffic(frame,i,p,false,t) then
   c.slowHeld=true; c.crawl=true; c.crawlStart=now; c.crawlMax=now+(profile~='J' and K.rejoinWaitMax or K.rejoinWaitMaxJ)
   note(t,'INFO',string.format('IA hors piste tenue au pas avant son retour en piste (%.0f km/h, trafic qui arrive), %s',a.kmh,a.name),i)
  end
  if c.crawl and (not candidate or c.holding or not a.offtrack or now>=c.crawlMax or not traffic(frame,i,p,false,t)) then
   c.crawl=false
   note(t,'INFO',string.format('IA hors piste repart apres %.1f s au pas (%s)',now-(c.crawlStart or now),not candidate and 'annule' or c.holding and 'arretee' or not a.offtrack and 'en piste' or now>=c.crawlMax and 'attente maximale' or 'piste libre'),i)
  end
  -- 2.2.0 (six courses du 24 décembre : 16 des 26 chocs appuyés suivent un premier incident ; Röjsel à Monza : 3 s dehors, revenue sur la trajectoire à
  -- 38 km/h devant une voiture à 124, choc à 64 km/h ; décision du pilote du 24 décembre, questionnaire : « Oui, elle attend au bord ») : IA hors piste, à
  -- toute allure, avec une voiture qui arrive bien plus vite (M.fastBehind) : elle vise le bord de son côté (K.edgeShare de la largeur, c.edge) au lieu de la
  -- trajectoire, et y reste, revenue en piste comprise, jusqu'à ce que ces voitures soient passées ou K.edgeMax s. Jamais freinée. La règle « au pas » reste.
  if K.edgeHold then
   local come=candidate and not c.holding and (c.edge or a.offtrack and a.trackLatValid==true and (a.trackLat or 0)~=0) and M.fastBehind(frame,i)
   if come then
    c.edgeSeen=now
    if not c.edge and not c.edgeDone then
     c.edge=true; c.edgeSide=a.trackLat>0 and 1 or -1; c.edgeAt=now
     note(t,'INFO',string.format('IA hors piste reste au bord (%.0f km/h, voitures plus rapides derriere), %s',a.kmh,a.name),i)
    end
   end
   if c.edge and (not candidate or c.holding or now-c.edgeSeen>=K.edgeClear or now-c.edgeAt>=K.edgeMax) then
    c.edge=false; c.edgeDone=now-c.edgeAt>=K.edgeMax
    note(t,'INFO',string.format('IA au bord reprend sa ligne apres %.1f s (%s), %s',now-c.edgeAt,not candidate and 'annule' or c.holding and 'arretee' or c.edgeDone and 'attente maximale' or 'voie libre',a.name),i)
   end
   if not a.offtrack then c.edgeDone=false end
  end
  -- Beta 1.62 (règles de la journée circuit) : en journée circuit, elle attend la piste libre derrière plus longtemps
  -- (K.rejoinWaitMaxJ s au plus) avant de repartir.
  -- Libérée : un choc relevé pendant la retenue (fin de glissade) appartient au même accident, jamais une nouvelle
  -- retenue aussitôt.
  if c.holding and (not candidate or now>=c.holdMax or now>=c.holdUntil and not traffic(frame,i,p,t.hotspotPause==true,t)) then
   c.holding=false; c.crashAt=-math.huge
   note(t,'INFO',string.format('IA accidentee repart apres %.1f s (%s)',now-(c.holdStart or now),not candidate and 'retenue annulee' or now>=c.holdMax and 'attente maximale' or 'piste libre'),i)
  end
  if c.holding then t.holdCount=t.holdCount+1 end
  t.raceNow=profile=='C' -- 2.0.8-test2h28 : dégagement rapide de la trajectoire en course seulement (décision du pilote : bouchons en course)
  rejoin(t,frame,p,c,a,i,now,ready)
  -- 2.0.6 (passe 31, course du pilote du 30 novembre : IA « ne peut plus rouler » (suspension cassée), repartie seule 5 s
  -- plus tard, incident terminé et verdict oublié, puis 20 s au pas devant 7 voitures, jamais dépannée ; décision du
  -- pilote du 30 novembre) : verdict gardé (c.unfit) jusqu'au dépannage, qu'elle reparte, se traîne ou que l'incident
  -- finisse ; IA seulement, déplacement de CSP en service (sinon comme avant) ; dans la voie des stands : plus en piste,
  -- levé. Dépannage (src/engine.lua) dès que la piste le permet (règle de reprise : aucune voiture lancée qui arrive
  -- derrière ou à sa hauteur, traffic ; départ, premier tour et relance : règle large), au plus K.unfitTowMax s après le
  -- verdict. Neutralisation (course, règles qui neutralisent, plus bas), où qu'elle soit par rapport à la trajectoire,
  -- seulement pour une IA cassée (brokenReason ; décision du pilote du 30 novembre, Q2 : une IA intacte qui ne repart pas
  -- est dépannée sans neutralisation, réparée, et repart) ; jamais une deuxième après une neutralisation levée au délai
  -- maximal (comme un incident majeur).
  c.unfitTow=false; c.unfitMajor=false
  if K.unfitTow and t.teleportCap==true then
   if c.cannot and not c.unfit and not a.player then c.unfit=c.cannot; c.unfitAt=now end
   if c.unfit and (a.pit or not a.valid) then c.unfit=nil end
   if c.unfit and a.control and not a.player and not a.finished and not a.safetyCar then
    c.unfitTow=now-c.unfitAt>=K.unfitTowMax or not traffic(frame,i,p,t.hotspotPause==true,t)
    -- 2.0.8-test2h5 (courses du pilote du 6 décembre : VSC de 42 s pour une IA cassée à 3,4 m de la trajectoire, dépannée
    -- 3 s plus tard ; décision du pilote du 6 décembre, qui remplace la Q2 du 30 novembre pour ce cas) : neutralisation
    -- seulement pour une IA cassée sur la trajectoire (K.majorLineLat m au plus, écart inconnu : sur la trajectoire) ;
    -- hors d'elle : jaune local, dépannage au plus K.unfitTowMax s après le verdict (immobilisation longue : règle d'avant).
    local off=lineOffset(a)
    if c.unfitAt>t.neutralEnd and brokenReason(a) and (off==nil or off<=K.majorLineLat) then c.unfitMajor=true; unfit=unfit+1 end
   end
  end
 end
 for i=frame.count+1,K.maxCars do local c=t.cars[i]; c.incident=false; c.holding=false; c.crawl=false end
 -- 2.0.6 r (passe 15) : plusieurs voitures immobilisées en piste au délai d'incident majeur (hors grâce de redémarrage) :
 -- incident majeur, qu'elles bloquent la trajectoire ou non.
 -- 2.0.6 t (passe 17, décision du pilote du 25 novembre) : la voiture de sécurité ne compte que les voitures sur la
 -- trajectoire (majors, plus haut) ; celles hors d'elle donnent la VSC ou la FCY (et l'immobilisation longue).
 if held>=2 then major=true; longest=heldLongest end
 -- Voiture de sécurité immobilisée en piste pendant son intervention : ramenée à son stand ; la neutralisation se
 -- poursuit en FCY (jamais un peloton bloqué derrière elle).
 if not t.neutral then t.safetyFailed=false; t.escalated=false end
 local sc=t.safety>0 and frame.cars[t.safety] or nil
 if sc and (t.safetyPhase=='out' or t.safetyPhase=='in' or t.safetyPhase=='parking') and sc.valid and not sc.pit and sc.kmh<K.redStopSpeed then t.safetyStill=t.safetyStill+dt else t.safetyStill=0 end
 if t.safetyStill>=K.scStuckTime then unavailable(t,'voiture de securite immobilisee en piste: ramenee a son stand') end
 -- Libérée, elle n'est annoncée « rentre ce tour » qu'une fois sortie de la voie des stands ; encore dedans longtemps
 -- après, elle est indisponible.
 if sc and t.safetyPhase=='out' and not t.safetyLeft then
  if sc.valid and not sc.pit then t.safetyLeft=true; note(t,'INFO',string.format('voiture de securite: en piste apres %.0f s',now-t.safetySince),t.safety)
  elseif now-t.safetySince>=K.scExitMax then unavailable(t,'voiture de securite restee dans la voie des stands: ramenee a son stand') end
 end
 local mode=profile=='C' and p.neutralization or 'local'
 -- Voiture de sécurité absente de la grille (ou indisponible pendant cette neutralisation) : Full Course Yellow.
 if mode=='sc' and (t.safety==0 or t.safetyFailed) then mode='fcy' end
 -- Correctif 1.63 (tour de formation, règlement) : un incident pendant le tour de formation donne des jaunes locaux,
 -- jamais de VSC, FCY ou voiture de sécurité, et le tour de formation continue.
 if t.formation then mode='local' end
 -- 2.0.6 (passe 31) : IA cassée hors d'état de rouler en course, règles qui neutralisent (jamais pendant le tour de formation) :
 -- incident majeur aussitôt (neutralisation des règles : VSC en F1), jamais compté pour l'escalade ; fin par la règle
 -- d'avant (piste dégagée, tenue).
 if unfit>0 and mode~='local' then major=true end
 -- 2.0.6 w (passe 21, course du 26 novembre : VSC, drapeau vert, VSC de nouveau 5 s plus tard pour les mêmes voitures
 -- arrêtées hors de la trajectoire) : pendant une neutralisation (ni relance, ni tour de formation, ni arrivée
 -- neutralisée), une voiture hors de la trajectoire encore en attente (délai K.majorOffLineExtra pas atteint, ou essais
 -- de redémarrage de l'app) la tient comme un incident majeur : aucun vert juste avant qu'elle redevienne majeure ; fin
 -- de VSC déjà annoncée annulée.
 local keep=offPending>0 and not major and t.neutral and not t.relaunch and not t.formation and not t.scFinal and not t.red and mode~='local'
 if keep then
  t.neutralUntil=max(t.neutralUntil,now+K.neutralClearHold)
  if t.ending then t.ending=false; note(t,'INFO','fin de VSC annulee: nouvel incident',-1) end
 end
 -- 2.0.8 (VSC raccourcie, décision du pilote du 7 décembre) : VSC sans durée minimale : piste dégagée = aucune IA arrêtée
 -- en piste, même avant le délai d'incident majeur (avant : couvert par la durée minimale) ; fin K.neutralClearHold s
 -- après la dernière (une fin de VSC déjà annoncée suit la règle d'avant).
 if stoppedOn>0 and not major and not keep and t.neutral and t.neutralMode=='vsc' and not t.relaunch and not t.formation and not t.scFinal and not t.red and mode~='local' then
  t.neutralUntil=max(t.neutralUntil,now+K.neutralClearHold)
 end
 -- 2.0.6 r (passe 15) : voiture seule hors de la trajectoire au délai d'incident majeur, règles qui neutralisent : dit une
 -- fois par incident au journal (jaune local seulement).
 -- 2.0.6 w (passe 21) : jamais pendant une neutralisation qu'elle tient (keep).
 if offPending>0 and not major and mode~='local' and not t.red and not keep then
  for i=1,frame.count do
   local c=t.cars[i]
   if c.offPending and c.incident and not c.offNoted then c.offNoted=true; note(t,'INFO',string.format('pas de neutralisation: %s arretee hors de la trajectoire (%.1f m), jaune local',frame.cars[i].name,c.offLat),i) end
  end
 end
 -- Voiture de sécurité en escalade (Beta 1.18) : une VSC ou une FCY en cours devient une intervention de la voiture de
 -- sécurité quand l'incident s'aggrave (plusieurs voitures immobilisées en piste, ou dépannage long), comme le décide
 -- la direction de course ; elle le reste tant que les règles le permettent (FCY si elle devient indisponible). Zone
 -- jaune locale seule (règles de base, Beta 1.19) : la voiture de sécurité sort directement.
 -- 2.0.6 r (passe 15, décision du pilote du 25 novembre) : depuis la zone jaune locale, seulement sur le nombre de voitures
 -- immobilisées (K.scEscalateCars) ; l'immobilisation longue ne compte que sous VSC ou FCY.
 if t.neutral and t.escalated then
  if profile=='C' and p.safetyCarEscalation then mode=t.safetyFailed and 'fcy' or 'sc' else t.escalated=false end
 elseif (t.neutral and not t.relaunch and mode==t.neutralMode and (mode=='vsc' or mode=='fcy') or not t.neutral and mode=='local' and profile=='C') and not t.red and p.safetyCarEscalation
  and t.safety>0 and not t.safetyFailed and (majors>=K.scEscalateCars or t.neutral and longest>=p.majorIncidentTime+K.scEscalateTime) then
  local from=t.neutral and mode or 'local'
  t.fcyBefore=t.neutral and t.neutralMode=='fcy' and now-t.neutralSince or 0
  t.escalated=true; t.neutral=true; t.relaunch=false; t.neutralMode='sc'; mode='sc'; t.ending=false; t.neutralSince=now; t.neutralUntil=max(t.neutralUntil,now+p.neutralizationHold)
  t.safetyPhase='call'; t.safetySince=now; t.safetyLeft=false
  note(t,'INFO',string.format('neutralisation: sc (escalade apres %s, %d voiture(s) immobilisee(s) en piste, %.0f s au plus)',from,max(held,majors),longest),-1)
  if p.yellowMessage then message(t,'sc') end
 end
 -- Tour de relance d'un drapeau rouge : neutralisation propre, quelles que soient les règles du profil.
 local relaunch=t.neutral and t.relaunch
 -- Beta 1.35 (relecture) : sous VSC ou FCY, le tour de relance d'un départ arrêté finit quand le meneur boucle son tour
 -- (à K.gridFormFrom m de la ligne, au moins K.relaunchTravel tour parcouru depuis la sortie des stands), jamais sur un
 -- délai : la grille se serait formée n'importe où sur le circuit, des voitures retenues en pleine piste.
 -- Beta 1.60 (tranche E) : le tour de formation du départ de la course finit de la même façon, quelles que soient les
 -- règles de relance ; abandonné (incident), il finit au délai comme une neutralisation ordinaire.
 local formLap=relaunch and t.neutralMode~='sc' and not t.formationAborted and (t.formation or profile=='C' and p.redRestart=='standing')
 local lapDone=formLap and leaderLap(t,frame,now)
 if t.formation then
  local roll=t.formationKind~='formation'
  -- Beta 2.0.4 (décision du pilote, 17 novembre : deux files dès le regroupement) : appel à K.rollPairFrom m de la ligne.
  t.rollCall=roll and t.relaunchTravel>=K.relaunchTravel and t.relaunchToLine<=(K.rollPairs and K.rollPairFrom or K.rollCallDistance)
  -- Départ lancé : aucun vert avec un incident juste après la ligne ; un tour de plus (K.formationExtraLaps au plus).
  -- 2.2.0 (le pilote, 23 décembre, départ lancé donné avec un peloton en trois morceaux) : pas groupé à la ligne (plus de K.rollFarGap m entre
  -- deux voitures) : un tour de formation de plus, comme en vraie course ; au plus K.formationExtraLaps.
  if lapDone and roll and t.formationExtra<K.formationExtraLaps and t.rollCompact==false and (t.rollHole or t.rollSpread or 0)>K.rollFarGap then
   note(t,'INFO',string.format('depart lance: un tour de plus (peloton pas groupe, %.0f m entre deux voitures)',t.rollHole or t.rollSpread),-1)
   t.formationExtra=t.formationExtra+1; t.relaunchTravel=0; t.rollCall=false; t.rollWaitLogged=false; lapDone=false
  end
  if lapDone and roll and t.formationExtra<K.formationExtraLaps then
   local near=M.rollObstacle(t,frame)
   if near<=K.rollClearAhead then
    t.formationExtra=t.formationExtra+1; t.relaunchTravel=0; t.rollCall=false; lapDone=false
    note(t,'INFO',string.format('depart lance: un tour de plus (incident a %.0f m apres la ligne)',near),-1)
   end
  end
 end
 -- Beta 1.64 (lot 5) : arrivée neutralisée : accrochée au dernier tour, puis tenue seule (aucun nouvel incident, aucun
 -- vert, aucune levée au délai) jusqu'au passage de la file.
 finalLatch(t,frame,now,p,profile)
 -- 2.1.0 (décision du pilote du 14 décembre, course de Spa : voiture de sécurité appelée au premier tour, IA dépannée
 -- en 3 s, neutralisation levée 30 s plus tard sans qu'elle soit sortie) : appelée et présente, elle sort toujours ; la
 -- neutralisation tient pendant l'appel (au plus K.scCallMaxWait s), puis son minimum en piste (K.scMinOut) ; levée
 -- avant sa sortie seulement si les règles changent ou au délai maximal.
 local scWait=K.scAlwaysOut and t.neutral and t.neutralMode=='sc' and t.safetyPhase=='call' and (t.safety or 0)>0
 if t.scFinal and t.neutral then finalStep(t,frame,now,p)
 elseif mode~='local' and major and not t.red and not (t.neutral and now-t.neutralSince>=K.neutralMax) then
  if not t.neutral then
   t.neutral=true; t.neutralMode=mode; t.neutralSince=now; t.relaunch=false; t.ending=false; t.fcyBefore=0
   -- Voiture de sécurité appelée : peloton d'abord sous FCY, elle reste garée le temps qu'il ralentisse.
   if mode=='sc' then t.safetyPhase='call'; t.safetySince=now end
   -- 2.0.6 w (passe 21) : règle et voitures à l'origine de la neutralisation.
   note(t,'INFO','neutralisation: '..mode..majorCause(t,frame,majors,held),-1)
   if p.yellowMessage then message(t,mode,mode=='vsc' and p.vscDeltaPct or p.fcyDeltaPct) end
  elseif t.ending then
   -- Nouvel incident pendant la fin de VSC : la VSC continue.
   t.ending=false; note(t,'INFO','fin de VSC annulee: nouvel incident',-1)
  end
  -- Beta 1.60 (tranche E) : incident pendant le tour de formation : formation abandonnée, neutralisation ordinaire
  -- (FCY, delta jugé), puis départ lancé au drapeau vert, dépassement interdit jusqu'à la ligne.
  if t.formation then
   t.formation=false; t.formationAborted=true; t.rollCall=false; t.neutralSince=now
   note(t,'INFO','depart: tour de formation abandonne (incident), neutralisation '..t.neutralMode,-1)
   if p.yellowMessage then message(t,'fcy',p.fcyDeltaPct) end
  end
  -- Nouvel incident pendant le tour de rentrée : la voiture de sécurité reste en piste.
  if t.neutral and t.safetyPhase=='in' then
   t.safetyPhase='out'; t.safetySince=now; note(t,'INFO','voiture de securite: reste en piste',t.safety)
   if p.yellowMessage then message(t,'sc') end
  end
  -- 2.0.6 r (passe 15, décision du pilote du 25 novembre) : fin K.neutralClearHold s après le dernier incident majeur (30 s
  -- avant, durée minimale réglée), au moins la durée minimale réglée depuis le début de la neutralisation ; jamais plus tôt
  -- que ce qu'une escalade ou une relance a fixé (t.neutralUntil gardé).
  -- 2.0.8 (décision du pilote du 7 décembre, course de Madrid : trois VSC de 42 s pour des IA déjà dépannées) : VSC
  -- (hors tour de relance) : fin K.neutralClearHold s après la piste dégagée, sans la durée minimale réglée ; FCY et
  -- voiture de sécurité : inchangés.
  local vscShort=t.neutralMode=='vsc' and not relaunch
  t.neutralUntil=max(t.neutralUntil,vscShort and now or t.neutralSince+p.neutralizationHold,now+K.neutralClearHold)
 elseif t.neutral and t.neutralMode=='sc' and t.safety>0 and (mode=='sc' or relaunch) and (t.safetyPhase=='exit' or t.safetyPhase=='place' or t.safetyPhase=='out' or t.safetyPhase=='in') and (now-t.neutralSince<K.neutralMax or t.safetyPhase=='in' or t.safetyPhase=='out' and t.safetyLeft and frame.cars[t.safety].valid and not frame.cars[t.safety].pit) then
  -- Incident dégagé : la voiture de sécurité rentre ce tour ; drapeau vert quand elle entre dans la voie des stands,
  -- dépassement interdit jusqu'à la ligne.
  local car=frame.cars[t.safety]
  -- Relecture du lot 3 (S4) : délai maximal de la neutralisation atteint, voiture de sécurité en piste : elle rentre
  -- d'abord (vert à son entrée dans la voie des stands), jamais de vert avec elle en piste parmi des voitures lancées.
  if t.safetyPhase=='out' and t.safetyLeft and (now>=t.neutralUntil and now-t.safetySince>=K.scMinOut or now-t.neutralSince>=K.neutralMax) then
   -- Beta 1.60 : elle ne rentre qu'une fois le peloton regroupé derrière elle (au plus K.scBunchLaps tour(s) à
   -- K.scNominalKmh d'attente : une voiture qui se traîne ne la retient pas indéfiniment).
   local inTrain,total,cut,cutGap,last=0,0,0,0,0
   local known=car.valid and not car.pit and car.splineValid and frame.length>0
   if known then inTrain,total,cut,cutGap,last=train(t,frame,car.spline,frame.length,0,p) end
   local late=now-t.safetySince>=K.scMinOut+min(K.scBunchMax,K.scBunchLaps*frame.length/(K.scNominalKmh/3.6)) or now-t.neutralSince>=K.neutralMax
   -- 2.1.0 (décision du pilote du 15 décembre) : toujours sortie, elle rentre au plus un tour (à K.scNominalKmh) après
   -- avoir la file derrière elle, peloton regroupé ou non.
   -- Tour de relance d'un drapeau rouge : sa propre règle (plus bas, LOCK_RELAUNCH_SC_IN_206), jamais celle-ci.
   if K.scAlwaysOut and not relaunch and t.scLeadAt and frame.length>0 and now-t.scLeadAt>=frame.length/(K.scNominalKmh/3.6) then late=true end
   -- 2.0.6 w (passe 21, course du 26 novembre : relance sous voiture de sécurité, file jamais regroupée, arrivée derrière
   -- elle ; décision du pilote du 26 novembre) : tour de relance d'un drapeau rouge : elle rentre un tour (à
   -- K.scNominalKmh) après la fin de la sortie des stands (t.releaseDoneAt, releaseDone), file formée ou non.
   if relaunch and t.releaseTotal>0 and t.releaseN==0 and frame.length>0 and now-t.releaseDoneAt>=frame.length/(K.scNominalKmh/3.6) then late=true end
   if not known or inTrain>=total or late then
    -- Beta 1.64 (lot 5) : file formée, attardées dans la file : dédoublement d'abord, rentrée à la fin du tour suivant.
    if not unlapHold(t,frame,now,p,profile,car,inTrain,total,late) then
    if known and inTrain<total then note(t,'INFO',string.format('voiture de securite: peloton non regroupe (%d / %d dans la file), rentre apres %.0f s',inTrain,total,now-t.safetySince),t.safety)
     -- 2.1.0 (décision du pilote du 15 décembre) : diagnostic de la coupure, journal seulement.
     if cut>0 and last>0 then note(t,'INFO',string.format('voiture de securite: file coupee devant %s, a %.0f m de %s (voiture de securite a %.0f km/h)',frame.cars[cut].name,cutGap,frame.cars[last].name,car.kmh or 0),cut)
     elseif cut>0 then note(t,'INFO',string.format('voiture de securite: file coupee juste derriere elle, %s a %.0f m (voiture de securite a %.0f km/h)',frame.cars[cut].name,cutGap,car.kmh or 0),cut) end
     -- 2.1.0 (décision du pilote du 15 décembre, Nürburgring : coupure à 297 m inexpliquée) : vitesses et limite de l'app
     -- de la voiture coupée, notées par le moteur (src/engine.lua) après cette mise à jour.
     if cut>0 then t.queueCut={cut=cut,front=last>0 and last or t.safety} end
    end
    t.safetyPhase='in'; t.safetySince=now; note(t,'INFO','voiture de securite: rentre ce tour',t.safety); if p.yellowMessage then message(t,'scIn') end
    end
   end
  end
  -- Beta 1.48 : ligne franchie sans rentrer (entrée des stands manquée) : drapeau vert, rappel à son stand.
  local crossed=t.safetyPhase=='in' and car.valid and not car.pit and car.splineValid and t.safetyLastSpline>0.5 and car.spline<0.5 and U.spline(car.spline-t.safetyLastSpline)>=0
  if t.safetyPhase=='in' and (car.pit or crossed or now-t.safetySince>=K.scInMax) then
   local relaunched=t.relaunch
   if now-t.neutralSince>=K.neutralMax then t.neutralEnd=now end
   t.neutral=false; t.relaunch=false; t.safetyPhase=car.pit and 'parking' or 'parked'
   if not car.pit then t.safetyReturnAt=now end
   if not car.pit then note(t,'INFO',crossed and 'voiture de securite: ligne franchie sans rentrer, rappel a son stand apres le vert' or 'voiture de securite: rappel a son stand apres le vert',t.safety) end
   if relaunched and standing(t,frame,now,p,profile) then
    note(t,'INFO',car.pit and 'voiture de securite aux stands: formation de la grille' or 'voiture de securite non rentree, delai depasse: formation de la grille',t.safety)
   else
    -- Beta 1.47 : relance derrière la voiture de sécurité : premier tour attentif (moteur).
    t.restartSerial=(t.restartSerial or 0)+1
    t.greenUntil=now+K.greenShow; note(t,'INFO',(car.pit and 'drapeau vert: voiture de securite aux stands' or 'drapeau vert: voiture de securite non rentree, delai depasse')..(p.restartOvertake=='scIn' and ', depassement permis' or ''),t.safety)
    restartRule(t,frame,now,p)
    -- Beta 1.60 : « dépassement interdit jusqu'à la ligne » pour la file derrière la voiture de sécurité seulement ;
    -- une voiture ailleurs sur le circuit court aussitôt (avant : jusqu'à un tour entier sans dépassement ni drapeau
    -- bleu, le meneur bloqué derrière une attardée).
    local ref=car.valid and car.splineValid and car.spline or t.safetyLastSpline
    -- 2.1.0 (décision du pilote du 15 décembre, Melbourne : entrée des stands manquée à 222 km/h, loin devant la file,
    -- les 16 voitures libres de doubler aussitôt) : elle n'est pas aux stands : file comptée depuis la première voiture
    -- derrière elle (tête de la file), jamais depuis elle.
    local head=0
    if not car.pit and car.valid and car.splineValid and frame.length>0 then
     local who,near=queueHead(t,frame,car,frame.length)
     if who>0 then head=who; ref=frame.cars[who].spline; note(t,'INFO',string.format('reprise: file comptee depuis %s, voiture de securite a %.0f m devant',frame.cars[who].name,near),who) end
    end
    if t.restart and ref and ref>=0 and frame.length>0 then
     train(t,frame,ref,frame.length,head>0 and 0 or K.scBunchGap,p)
     local freed,any=0,false
     for j=1,frame.count do local c=t.cars[j]; if c.restart and not c.inTrain then c.restart=false; freed=freed+1 end; any=any or c.restart end
     t.restart=any
     if freed>0 then note(t,'INFO',string.format('reprise: %d voiture(s) hors de la file, depassement permis aussitot',freed),-1) end
    end
   end
  end
 elseif t.neutral and (not relaunch and (mode=='local' or mode~=t.neutralMode) or not scWait and (formLap and lapDone or not formLap and now>=t.neutralUntil) or now-t.neutralSince>=K.neutralMax) then
  local forced=now-t.neutralSince>=K.neutralMax or not relaunch and (mode=='local' or mode~=t.neutralMode)
  -- Fin de VSC (F1) : « VSC ENDING », drapeau vert quelques secondes plus tard, delta toujours jugé ; levée immédiate
  -- si les règles changent ou au délai maximal.
  if t.neutralMode=='vsc' and not forced and not t.ending and not formLap then
   t.ending=true; t.endingUntil=now+K.vscEnding; note(t,'INFO','fin de VSC annoncee',-1)
   if p.yellowMessage then message(t,'vscEnd') end
  elseif forced or not t.ending or now>=t.endingUntil then
   -- Délai maximal : les incidents encore en piste ne relancent pas de neutralisation sans fin.
   if now-t.neutralSince>=K.neutralMax then t.neutralEnd=now; note(t,'INFO','neutralisation levee: delai maximal',-1) end
   -- Lot 5 (course du 11 novembre : appelée à 1460 s, « rentrée à son stand » 35 s plus tard sans autre ligne) :
   -- neutralisation levée avant sa sortie : dit au journal.
   if t.neutralMode=='sc' and (t.safetyPhase=='call' or t.safetyPhase=='exit' or t.safetyPhase=='place') then note(t,'INFO','voiture de securite: rappelee avant sa sortie (neutralisation levee)',t.safety) end
   t.neutral=false; t.ending=false; if t.safetyPhase=='call' or t.safetyPhase=='exit' or t.safetyPhase=='place' or t.safetyPhase=='out' or t.safetyPhase=='in' then t.safetyPhase='parking' end
   -- Beta 1.60 (tranche E) : fin du tour de formation du départ : grille (départ arrêté), sinon départ lancé.
   local start=t.formation or t.formationAborted
   local force=nil; if start then force=t.formation and t.formationKind=='formation' end
   if relaunch and not forced and standing(t,frame,now,p,profile,force) then t.relaunch=false; t.formation=false; note(t,'INFO',start and 'fin du tour de formation: formation de la grille' or 'fin du tour de relance: formation de la grille',-1)
   else
    -- Beta 1.64 (lot 2) : départ lancé après des départs avortés (ou fin de neutralisation) : compteur remis à zéro.
    M.clearStartAbort(t)
    t.greenUntil=now+K.greenShow; note(t,'INFO','drapeau vert: fin de neutralisation',-1)
    -- Tour de relance terminé : dépassement interdit jusqu'à la ligne (ou dès le vert, Beta 1.34) ; fin de FCY ou de
    -- VSC : on court aussitôt.
    -- Beta 1.60 (tranche E) : départ lancé de la course : règle « jusqu'à la ligne » imposée (quel que soit
    -- restartOvertake) ; le moteur lance le départ (t.rollGo : journal du départ, premier virage attentif).
    if relaunch and start then
     t.relaunch=false; t.formation=false; t.formationAborted=false; t.rollCall=false; t.rollGo=true
     restart(t,frame,now,p); message(t,'rollGreen',0,-1)
     note(t,'INFO','depart lance: drapeau vert a la ligne, depassement interdit jusqu a la ligne, premier virage attentif',-1)
    elseif relaunch then t.relaunch=false; t.restartSerial=(t.restartSerial or 0)+1; restartRule(t,frame,now,p) elseif p.yellowMessage then message(t,'green') end
   end
  end
 end
 -- Reprise : une voiture qui franchit la ligne retrouve le droit de dépasser (délai maximal de sécurité).
 if t.restart then
  local any=false
  for i=1,frame.count do
   local a=frame.cars[i]; local c=t.cars[i]
   if c.restart then
    if not a.valid or a.pit or a.finished or not a.splineValid or now-t.restartSince>=K.restartMax then c.restart=false
    else
     if c.restartLast>0.5 and a.spline<0.5 and U.spline(a.spline-c.restartLast)>=0 then c.restart=false end
     c.restartLast=a.spline
    end
   end
   any=any or c.restart
  end
  t.restart=any
  if not any then note(t,'INFO','reprise: toutes les voitures ont franchi la ligne',-1) end
 end
 -- Entrée des stands fermée (règles GT et Endurance) : sous FCY, et pendant les premiers tours de voiture de sécurité.
 local closed=M.pitAccess(t,frame,p,profile,now)
 if closed~=t.pitsClosed then t.pitsClosed=closed; note(t,'INFO',closed and 'stands fermes: neutralisation' or 'stands rouverts',-1) end
 -- Drapeau rouge (essais, qualifications, course) : accident grave, plusieurs voitures immobilisées en piste en même
 -- temps, joueur exclu.
 -- Course suspendue : neutralisation levée, toutes les IA rentrent aux stands et y restent ; drapeau vert une fois
 -- toutes les IA rentrées, la piste dégagée et l'interruption minimale écoulée. Délai maximal tiré du circuit : un
 -- tour et quart à la vitesse de retour, la voie des stands et l'interruption minimale (5 à 30 minutes).
 -- Beta 1.47 (décision du pilote) : au moins redFlagCars voitures immobilisées à cause d'un incident et la piste
 -- vraiment bloquée ; sinon, jaunes, VSC ou voiture de sécurité comme avant (escalade selon la gravité), et le refus est
 -- noté une fois par épisode.
 local redAllowed=(profile=='C' or profile=='P' or profile=='Q') and p.redFlagEnabled
 -- Beta 1.64 (lot 5) : jamais de drapeau rouge après le damier (tenue de l'arrivée neutralisée).
 if frame.finished then redAllowed=false end
 -- Correctif 1.63 : pas de drapeau rouge décidé pendant le tour de formation.
 local redWanted=redAllowed and not t.red and not t.formation and t.redCount>=p.redFlagCars and blocked(t,frame)
 -- Beta 1.63 : drapeau rouge aussi sur carnage (DK.carnageCars voitures accidentées dans DK.carnageSpan m en moins de
 -- DK.carnageWindow s), même piste encore passable ; premier tour compris, jamais pendant le tour de formation.
 local wreck=0
 if redAllowed and not t.red and not t.formation and not redWanted then
  wreck=carnage(t,frame,now)
  if wreck>=DK.carnageCars then redWanted=true end
 end
 if redAllowed and not t.red and not redWanted and t.redStopped>=p.redFlagCars then
  if not t.redRefused then
   t.redRefused=true
   note(t,'INFO',string.format('pas de drapeau rouge: %d voitures arretees dont %d dans la file%s',t.redStopped,t.redQueued,t.redCount>=p.redFlagCars and ', piste encore passable' or ''),-1)
  end
 elseif t.redStopped<p.redFlagCars then t.redRefused=false end
 if redWanted then
  t.red=true; t.redSince=now; t.reds=(t.reds+1)%K.counterMax; t.redCancelled=false; t.standing='none'; t.gridLit=0; t.redRefused=false
  M.clearStartAbort(t)
  t.releaseN=0; for i=1,K.maxCars do t.gate[i]=false end
  t.redClearNoted=false; t.redObstacle=false
  freeze(t,frame)
  t.redMax=U.clamp(p.redFlagHold+K.redLapFactor*frame.length/(p.redFlagSpeedKmh/3.6)+K.redPitMargin,K.redFlagMax,K.redFlagMaxCap)
  if wreck>=DK.carnageCars then note(t,'INFO',string.format('drapeau rouge: carnage, %d voitures accidentees en %.0f m en moins de %.0f s',wreck,DK.carnageSpan,DK.carnageWindow),-1)
  else note(t,'INFO',string.format('drapeau rouge: %d voitures accidentees immobilisees %.0f s, piste bloquee',t.redCount,K.redIncidentStill),-1) end
  if t.neutral then t.neutral=false; if t.safetyPhase=='call' or t.safetyPhase=='exit' or t.safetyPhase=='place' or t.safetyPhase=='out' or t.safetyPhase=='in' then t.safetyPhase='parking' end end
  if p.yellowMessage then message(t,profile=='C' and 'red' or 'redSession') end
 end
 if t.red then
  local total,inPits=0,0
  local calm=true
  for i=1,frame.count do
   local a=frame.cars[i]
   if a.valid and a.control and not a.player and not a.finished and not a.safetyCar then
    total=total+1; if a.inPitBox then inPits=inPits+1 end
    if not a.inPitBox or (a.kmh or 0)>=K.redStopSpeed then calm=false end
   end
  end
  -- Correctif 1.63 (Imola, 13 novembre : voiture de sécurité retenue par AC à son emplacement, une IA arrivait encore à
  -- son stand) : reprise seulement après RK.calm s de voie des stands calme (toutes les IA arrêtées à leur emplacement).
  if calm then t.redCalmSince=t.redCalmSince or now else t.redCalmSince=nil end
  local settled=t.redCalmSince~=nil and now-t.redCalmSince>=RK.calm
  t.redTotal=total; t.redInPits=inPits
  -- Joueur aussi dans la voie des stands, sauf arrivé ou disqualifié ; au plus jusqu'au délai maximal.
  local player=frame.player>0 and frame.cars[frame.player] or nil
  t.redPlayerIn=not player or not player.valid or player.pit or player.finished or t.playerExcluded==true
  local elapsed=now-t.redSince
  -- Correctif 1.64 (décision du pilote, 13 novembre ; situations 03-10, 06-10, 06-11) : délai maximal atteint avec des IA
  -- encore en incident en piste : dépannées jusqu'à leur stand (src/engine.lua, t.redClear), reprise dès la piste vide,
  -- au plus K.redClearWait s de plus. Dépannage impossible (capacité absente ou coupée) ou sans effet : reprise forcée
  -- notée au journal (course : tour de relance sous SC, sinon VSC ou FCY ; essais, qualifications : session relancée).
  -- IA pas à leur emplacement, voie des stands agitée, joueur dehors : reprise au délai maximal, comme avant.
  local late=redAllowed and elapsed>=t.redMax and t.onTrack>0
  local hold=late and t.teleportCap==true and elapsed<t.redMax+K.redClearWait
  t.redClear=hold
  if hold and not t.redClearNoted then t.redClearNoted=true; note(t,'INFO',string.format('drapeau rouge: delai maximal atteint, piste non degagee, %d IA en piste depannees vers leur stand (attente au plus %.0f s)',t.onTrack,K.redClearWait),-1) end
  if not redAllowed or inPits>=total and settled and t.onTrack==0 and t.redPlayerIn and elapsed>=p.redFlagHold or elapsed>=t.redMax and not hold then
   t.redCalmSince=nil
   t.red=false; t.redEnd=now; t.redCancelled=not redAllowed
   if late then obstacleNote(t,frame,elapsed) end
   if not redAllowed then
    -- Annulé (règles décochées) : personne n'avait à attendre dans la voie des stands.
    t.greenUntil=now+K.greenShow; note(t,'INFO','drapeau rouge leve: regles inactives',-1)
    if p.yellowMessage then message(t,'green') end
   elseif profile~='C' then
    -- Essais et qualifications : session reprise au drapeau vert, sans tour de relance ; les IA quittent les stands
    -- l'une après l'autre (pas de bouchon à la sortie).
    release(t,frame,now,false); t.greenUntil=now+K.greenShow
    note(t,'INFO',string.format('reprise apres drapeau rouge%s: session relancee',elapsed>=t.redMax and ' (delai maximal)' or ''),-1)
    if p.yellowMessage then message(t,'sessionResume') end
   else
    -- Reprise réelle (F1, WEC, GT) : IA libérées des stands dans l'ordre du classement, tour de relance derrière la
    -- voiture de sécurité (sans elle : sous VSC ou FCY), dépassement interdit, puis jusqu'à la ligne.
    local relaunchMode=t.safety>0 and not t.safetyFailed and 'sc' or p.neutralization=='vsc' and 'vsc' or 'fcy'
    local span=release(t,frame,now,true); t.playerPit=frame.player>0 and frame.cars[frame.player].pit==true
    t.relaunchSpanUntil=now+span; t.relaunchLeader=0; t.relaunchTravel=0
    t.neutral=true; t.relaunch=true; t.ending=false; t.neutralMode=relaunchMode; t.neutralSince=now; t.fcyBefore=0 -- reprise : le FCY d'avant ne compte plus (entrée des stands)
    -- Correctif 1.64 (décision du pilote, 13 novembre) : reprise forcée, obstacle encore en piste : tour de relance de durée
    -- normale, l'obstacle sous jaune ne prolonge plus la neutralisation (comme après une neutralisation levée au délai maximal).
    if late then t.neutralEnd=now end
    t.neutralUntil=now+span+(relaunchMode=='sc' and p.neutralizationHold or frame.length/(p.fcySpeedKmh/3.6))
    if relaunchMode=='sc' then toExit(t,now); note(t,'INFO','voiture de securite: liberee pour le tour de relance, sort par la voie des stands',t.safety) end
    note(t,'INFO',string.format('reprise apres drapeau rouge%s: tour de relance sous %s',elapsed>=t.redMax and ' (delai maximal)' or '',relaunchMode),-1)
    if p.yellowMessage then message(t,relaunchMode=='sc' and 'redRestartSc' or relaunchMode=='vsc' and 'redRestartVsc' or 'redRestartFcy') end
   end
  end
 end
 -- Sortie après le temps d'appel, que l'incident soit encore en piste ou non.
 -- Beta 1.50 : libérée pour sortir juste devant le meneur : jonction des stands connue, quand le meneur en est à moins
 -- de K.scExitLead s (au plus K.scCallMaxWait s d'appel) ; jonction inconnue, après le temps d'appel.
 local length=frame.length
 if t.neutral and t.safetyPhase=='call' and now-t.safetySince>=K.scCallTime then
  -- 2.1.0 (décision du pilote du 15 décembre, course de Spa : 90 s d'attente, sortie 2,6 km devant le meneur, 12 min de
  -- neutralisation) : toujours sortie, elle sort après le temps d'appel sans attendre le meneur.
  local go=K.scAlwaysOut or t.junction<0 or length<=0 or now-t.safetySince>=K.scCallMaxWait
  if not go then
   local ref=leaderOf(t,frame)
   if ref==0 then go=true
   else local b=frame.cars[ref]; go=((t.junction-b.spline)%1)*length/math.max(b.speed or 0,K.scLeaderMinSpeed)<=K.scExitLead end
  end
  if go then toExit(t,now); note(t,'INFO','voiture de securite: liberee, sort par la voie des stands',t.safety) end
 end
 if t.safety>0 and t.safetyPhase=='exit' then
  local sc=frame.cars[t.safety]
  -- Beta 1.60 (Bakou : 40 s à 0 km/h à son emplacement, peloton sous FCY) : toujours immobile à son emplacement
  -- K.scLeaveStill s après sa libération : posée en piste sans attendre K.scLeaveMax s.
  local still=t.relaunch and RK.leaveStill or K.scLeaveStill
  local stuck=not U.finite(t.exitLeftAt) and (now-t.safetySince>=K.scLeaveMax or now-t.safetySince>=still and sc.valid and sc.inPitBox and (sc.kmh or 0)<K.redStopSpeed)
  if sc.valid and not sc.inPitBox and not U.finite(t.exitLeftAt) then t.exitLeftAt=now; note(t,'INFO',string.format('voiture de securite: sortie de son stand apres %.1f s',now-t.safetySince),t.safety) end
  if sc.valid and not sc.pit and not sc.inPitBox and sc.splineValid and length>0 then
   t.safetyPhase='out'; t.safetySince=now; t.safetyLeft=true; t.scOutAt=now; t.scOutSpline=sc.spline; t.scReleaseNoted=false
   local who,near=scOut(t,frame,sc,length,p)
   note(t,'INFO',string.format('voiture de securite: sortie en piste%s',who>0 and string.format(' devant %s (%.0f m)',frame.cars[who].name,near) or ''),t.safety)
  elseif sc.valid and now>=(t.exitLogAt or -math.huge) and not (stuck or U.finite(t.exitLeftAt) and now-t.exitLeftAt>=K.scLaneMax) then
   -- Beta 1.50 : état de la voiture de sécurité libérée, toutes les K.scExitLogPeriod s (audit de la sortie en jeu).
   t.exitLogAt=now+K.scExitLogPeriod
   note(t,'INFO',string.format('voiture de securite: sortie en cours %.0f s (%.0f km/h, emplacement %s, voie des stands %s)',now-t.safetySince,sc.kmh or 0,sc.inPitBox and 'oui' or 'non',sc.pit and 'oui' or 'non'),t.safety)
  elseif stuck or U.finite(t.exitLeftAt) and now-t.exitLeftAt>=K.scLaneMax then
   note(t,'WARN',string.format('voiture de securite: %s, posee en piste hors de la vue du joueur',U.finite(t.exitLeftAt) and 'restee dans la voie des stands' or 'ne quitte pas son emplacement'),t.safety)
   toPlace(t,now)
  end
 end
 -- Beta 1.48 : pose de la voiture de sécurité en piste : jonction des stands connue, K.scPlaceJunction m après elle (IA
 -- retenues à leur emplacement jusqu'à la pose) ; inconnue, K.scPlaceFirstOut m devant la première voiture sortie de
 -- la voie des stands, une fois à K.scPlaceOnTrack m en piste ; neutralisation, K.scPlaceLeader m devant le meneur.
 -- Pose vue (voiture hors de la voie des stands) : en piste ; au plus K.scPlaceMax s une fois le point connu
 -- (K.scExitMax s en tout), sinon VSC ou FCY.
 local hold=false
 if t.safety>0 and t.safetyPhase=='place' then
  local sc=frame.cars[t.safety]
  -- Pose vue seulement près du point commandé à l'image précédente (jamais là où elle se trouvait déjà).
  if sc.valid and not sc.pit and not sc.inPitBox and sc.splineValid and t.safetyTarget>=0 and math.abs(U.spline(sc.spline-t.safetyTarget))*length<=K.scPlaceReach then
   local ref=t.safetyRef>0 and frame.cars[t.safetyRef] or nil
   t.safetyPhase='out'; t.safetySince=now; t.safetyLeft=true; t.safetyTarget=-1; t.scOutAt=now; t.scReleaseNoted=false
   -- Posée près de la sortie des stands (jonction, hauteur de son emplacement) : IA retenues jusqu'à RK.releaseDist m.
   t.scOutSpline=(t.safetyFrom:sub(1,8)=='jonction' or t.safetyFrom:sub(1,5)=='stand') and sc.spline or -1
   note(t,'INFO',string.format('voiture de securite: posee en piste a %.0f m%s (%s)',sc.spline*length,ref and string.format(', %.0f m devant %s',U.spline(sc.spline-ref.spline)*length,ref.name) or '',t.safetyFrom),t.safety)
   scOut(t,frame,sc,length,p)
  elseif length>0 then
   local base,ref,from=nil,0,''
   if t.relaunch and t.junction>=0 then base=t.junction+K.scPlaceJunction/length; from='jonction'; hold=true
   elseif t.relaunch then
    if t.firstOut>0 then local b=frame.cars[t.firstOut]; if not b.valid or b.pit or not b.splineValid then t.firstOut=0 end end
    -- Correctif 1.63 (Imola, 13 novembre : jonction inconnue, IA sorties avant elle) : personne encore sorti : posée
    -- K.scPlaceJunction m devant la hauteur de son emplacement (près de la sortie des stands), IA retenues.
    local own=frame.cars[t.safety]
    if t.firstOut==0 and own.valid and own.splineValid then base=own.spline+K.scPlaceJunction/length; from='stand'; hold=true end
    if t.firstOut==0 then
     for j=1,frame.count do
      local b=frame.cars[j]
      if t.firstOut==0 and j~=t.safety and b.valid and not b.pit and b.splineValid and (U.finite(t.openedAt[j]) and not b.player or b.player and t.playerPit) then t.firstOut=j; t.firstOutSpline=b.spline end
     end
    end
    if not base and t.firstOut>0 then
     local b=frame.cars[t.firstOut]
     if U.spline(b.spline-t.firstOutSpline)*length>=K.scPlaceOnTrack then base=b.spline+K.scPlaceFirstOut/length; ref=t.firstOut; from='premiere sortie' end
    end
   else
    local best=math.huge
    for j=1,frame.count do
     local b=frame.cars[j]
     if j~=t.safety and b.valid and not b.pit and not b.finished and b.splineValid and (b.control or b.player) then
      local pos=(b.position or 0)>=1 and b.position or math.huge
      if ref==0 or pos<best then best=pos; ref=j end
     end
    end
    if ref>0 then base=frame.cars[ref].spline+K.scPlaceLeader/length; from='meneur' end
   end
   -- Beta 1.50 : jamais en vue du joueur : point repoussé K.scHideAhead m devant lui.
   if base and seen(frame,base%1,length) then base=frame.cars[frame.player].spline+K.scHideAhead/length; from=from..', hors de vue du joueur' end
   if base then
    if not U.finite(t.safetyPlaceSince) then t.safetyPlaceSince=now end
    t.safetyTarget=free(t,frame,base%1); t.safetyRef=ref; t.safetyFrom=from
   else t.safetyTarget=-1 end
   if U.finite(t.safetyPlaceSince) and now-t.safetyPlaceSince>=K.scPlaceMax or now-t.safetySince>=K.scExitMax then placeFailed(t,frame,now,p); hold=false end
  end
 end
 -- Beta 1.50 : tour de relance : IA retenues à leur emplacement après la sortie de la voiture de sécurité de son
 -- emplacement (elle mène la file dans la voie des stands ; depuis la 1.63 : RK.releaseDist m, RK.releaseMax s au plus).
 -- Correctif 1.63 (Suzuka, 13 novembre : IA sorties des stands avant la voiture de sécurité, encore dans la voie des
 -- stands 14 s après sa sortie d'emplacement) : tour de relance : IA retenues tant que la voiture de sécurité n'est pas
 -- en piste et à RK.releaseDist m de son entrée en piste (au plus RK.releaseMax s après), comme la procédure réelle.
 if t.relaunch and t.safety>0 and not t.safetyFailed and t.releaseN>0 then
  if t.safetyPhase=='exit' then hold=true
  elseif t.safetyPhase=='out' and U.finite(t.scOutAt) and now-t.scOutAt<RK.releaseMax then
   local sc=frame.cars[t.safety]
   if sc.valid and not sc.pit and sc.splineValid and length>0 and (t.scOutSpline or -1)>=0 then
    local run=U.spline(sc.spline-t.scOutSpline)*length
    if run<RK.releaseDist then hold=true elseif not t.scReleaseNoted then t.scReleaseNoted=true; note(t,'INFO',string.format('reprise: voiture de securite en piste a %.0f m, IA liberees dans l ordre',run),-1) end
   end
  end
 end
 -- Relecture : retenue levée : départs de nouveau espacés de K.redReleaseGap s à partir de maintenant (après une longue
 -- retenue, toutes les heures de départ étaient passées).
 if t.holdAll and not hold and t.releaseN>0 and not t.red then
  for k=1,t.releaseN do local i=t.releaseList[k]; if t.gate[i] then t.releaseAt[i]=max(t.releaseAt[i],now+(k-1)*K.redReleaseGap) end end
 end
 t.holdAll=hold
 -- Sortie des stands dans l'ordre figé (Beta 1.48).
 if t.releaseN>0 and not t.red then gates(t,frame,now,hold) end
 -- 2.0.6 w (passe 21) : tour de relance : instant de la fin de la sortie des stands (rentrée de la voiture de sécurité).
 if t.relaunch and not t.red and t.releaseTotal>0 and not releaseDone(t,frame,now) then t.releaseDoneAt=now end
 -- Rentrée aux stands trop longue (entrée manquée, IA d'AC qui ne rentre pas) : rappel à son stand.
 if t.safetyPhase=='parking' then
  if not U.finite(t.parkingSince) then t.parkingSince=now end
  if now-t.parkingSince>=K.scParkingMax and t.safety>0 and not frame.cars[t.safety].inPitBox then t.safetyPhase='parked'; note(t,'INFO','voiture de securite: rappel a son stand (non rentree)',t.safety) end
 else t.parkingSince=-math.huge end
 -- Allure de la voiture de sécurité : K.scLeadKmh km/h tant que la première voiture derrière elle est à plus de
 -- K.scLeadGap m, puis son allure réglée.
 t.scWasSlow=t.safetySlow; t.safetySlow=false; t.safetyLastSpline=-1; t.scHead=0
 local scar=t.safety>0 and frame.cars[t.safety] or nil
 if scar and scar.valid and not scar.pit and scar.splineValid and length>0 then
  t.safetyLastSpline=scar.spline
  if t.safetyPhase=='out' or t.safetyPhase=='in' then
   local who,near=queueHead(t,frame,scar,length)
   -- Relecture du lot 3 (S2) : hystérésis (lente au-delà de K.scLeadGap m, libre en deçà de K.scFreeGap m) : sans
   -- elle, la limite et la main de l'applicateur basculaient à chaque passage des 120 m.
   t.safetySlow=near>(t.scWasSlow and K.scFreeGap or K.scLeadGap); t.scHead=who
   -- Beta 1.50 : file formée derrière elle (première voiture à moins de K.scLeadGap m) : notée et annoncée une fois.
   if not t.safetySlow and who>0 and not t.scLeadAnnounced then
    t.scLeadAnnounced=true; t.scLeadAt=now; note(t,'INFO',string.format('voiture de securite: en tete de la file (%s a %.0f m)',frame.cars[who].name,near),t.safety)
    if p.yellowMessage then message(t,'scLeading',who-1,near) end
   end
  end
 end
 -- Beta 1.60 (Bakou, 11 novembre : le meneur a doublé la voiture de sécurité avant sa rentrée, sans une ligne au
 -- journal) : surveillance sur la position le long de la piste (jamais sur le cap des voitures : dans un virage serré
 -- la perception oublie la voiture de devant). Voiture vue derrière elle à moins de K.scWatch m, puis entièrement
 -- devant : doublée (journal, sanction des IA par le moteur, place à rendre : limite de vitesse dans M.cap, au plus
 -- K.scPassedMax s). Voiture devant elle sans l'avoir doublée (pose en piste derrière elle) : notée une fois.
 -- 2.0.6 w (passe 21, course du 26 novembre ; décision du pilote du 26 novembre) : comme tout dépassement sous
 -- neutralisation, la place se rend d'abord ; IA sanctionnée (t.scPasses, moteur) seulement si elle ne l'a pas rendue
 -- dans le délai (K.scPassedMax s) ; rendue, ou laissée (voiture de sécurité retenue derrière elle) : aucune sanction.
 -- Beta 1.64 (lot 5) : dédoublement, exemptées.
 unlapStep(t,frame,now,p,length)
 local watching=scar~=nil and scar.valid and not scar.pit and scar.splineValid and length>0 and (t.safetyPhase=='out' or t.safetyPhase=='in')
 -- Relecture du lot 3 (S1) : voiture de sécurité arrêtée, en tête-à-queue ou hors piste : la doubler n'est pas une
 -- faute (ni ligne, ni sanction, voitures « vues derrière » oubliées).
 if watching and (scar.kmh<K.scDownKmh or scar.offtrack or t.safetyStill>0) then watching=false end
 t.scPasses=t.scPasses or {}
 -- 2.0.8-test2h5 (course du pilote du 6 décembre, journal et replay AC_061226-180229 : deux IA accidentées au premier tour,
 -- presque un tour de retard, devant la voiture de sécurité posée devant le meneur ; retenues pour qu'elle les rattrape,
 -- puis « doublee par … place a rendre » sept fois au freinage des épingles, file jamais formée, voiture de sécurité en
 -- piste 586 s ; décision du pilote) : comme en F1, une IA attardée (un tour de retard sur le meneur) entre la voiture de
 -- sécurité et le meneur est autorisée à la doubler (c.scWave : mêmes exemptions que le dédoublement, M.unlapping) ;
 -- devant elle, elle rejoint la fin de la file (c.unlapOut : ni retenue, ni place à rendre, jamais comptée dans la file,
 -- allure de la course jusqu'à la dernière voiture de la file). Le joueur n'est pas concerné (règles d'avant).
 -- Aussi en course multi-classe (décision du pilote du 6 décembre au soir, questionnaire : comme le « wave-by » de
 -- l'IMSA) : attardée sur le meneur général, aucun garde de classe, contrairement au dédoublement (unlapStep).
 -- Voiture de sécurité en piste seulement (phase « out », comme l'exemption de M.unlapping) : au tour de sa rentrée,
 -- une attardée déjà dédoublée devant elle n'est plus reprise (LOCK_SC_UNLAP_164).
 local lead=watching and leaderOf(t,frame) or 0
 local L=lead>0 and frame.cars[lead] or nil
 local dLead=L and L.splineValid and U.spline(scar.spline-L.spline)*length or nil
 for j=1,frame.count do
  local c=t.cars[j]; local b=frame.cars[j]
  -- Relecture de la test2h7 (point 6) : mêmes gardes que M.unlapping et que le dédoublement 1.64 (jamais au tour de
  -- relance, à l'arrivée neutralisée, voiture de sécurité défaillante ; jamais retenue, en difficulté ou hors piste).
  local wave=watching and t.safetyPhase=='out' and L~=nil and j~=lead and j~=t.safety and b.valid and not b.pit and not b.finished and b.splineValid and not c.incident
   and b.control and not b.player and M.lapsDown(L,b)>=1 and not t.red and not t.relaunch and not t.scFinal and not t.safetyFailed
   and not c.holding and not c.trouble and not b.offtrack
  -- Relecture de la test2h7 (point 1) : autorisation retirée comme le dédoublement 1.64 (hors course, aux stands,
  -- accidentée ou retenue), ou une fois derrière le meneur : avant, gardée aux stands, elle ressortait derrière la file
  -- avec le droit de la doubler sous voiture de sécurité.
  if c.scWave then
   local why=(not b.valid or b.finished or not b.splineValid) and 'hors course' or b.pit and 'aux stands' or (c.incident or c.holding) and 'accidentee'
    or dLead~=nil and U.spline(scar.spline-b.spline)*length>=dLead and 'derriere le meneur'
   -- Relecture de la test2h8 : ré-autorisée plus tard (ressortie des stands entre elle et le meneur) : notée de nouveau ;
   -- jamais pour « derriere le meneur » (une attardée à la hauteur du meneur basculerait d'une image à l'autre).
   if why then c.scWave=false; if why~='derriere le meneur' then c.waveNoted=false end; note(t,'INFO',string.format('voiture de securite: %s attardee, autorisation retiree (%s)',b.name,why),j) end
  end
  local wd=wave and U.spline(scar.spline-b.spline)*length or 0
  local wh=wave and ((b.length or K.length)+(scar.length or K.length))*0.5 or 0
  if not watching or j==t.safety then c.scBehind=false; c.scPassed=false; c.scAhead=false; c.scLift=false
  elseif not b.valid or b.pit or b.finished or not b.splineValid or c.incident then c.scBehind=false; c.scPassed=false; c.scLift=false
  -- Beta 1.64 (lot 5) : l'autorisée qui la double, une dédoublée devant elle : ni « doublée par », ni place à rendre.
  elseif M.unlapping(t,j) or c.unlapOut and U.spline(scar.spline-b.spline)*length<0 then
   -- 2.0.8-test2h5 : attardée autorisée entièrement devant elle : rejoint la fin de la file.
   if c.scWave and U.spline(scar.spline-b.spline)*length<-((b.length or K.length)+(scar.length or K.length)) then
    c.scWave=false; c.unlapOut=true
    note(t,'INFO',string.format('voiture de securite: %s attardee l a doublee, rejoint la fin de la file',b.name),j)
   end
   c.scBehind=false; c.scPassed=false; c.scLift=false; c.scAhead=U.spline(scar.spline-b.spline)*length<0
  elseif wave and wd>wh and dLead~=nil and wd<dLead then
   c.scWave=true; t.waved=true; c.scBehind=false; c.scPassed=false; c.scLift=false; c.scAhead=false; c.scStuck=0
   if not c.waveNoted then c.waveNoted=true; note(t,'INFO',string.format('voiture de securite: %s attardee entre elle et le meneur, autorisee a la doubler',b.name),j) end
  elseif wave and wd<-wh and wd>=-K.scWatch then
   c.unlapOut=true; t.waved=true; c.scWave=false; c.scBehind=false; c.scPassed=false; c.scLift=false; c.scAhead=true; c.scStuck=0
   note(t,'INFO',string.format('voiture de securite: %s attardee devant elle, rejoint la fin de la file',b.name),j)
  else
   local half=((b.length or K.length)+(scar.length or K.length))*0.5
   local d=U.spline(scar.spline-b.spline)*length
   if d>half and d<=K.scWatch then
    if c.scPassed then c.scPassed=false; note(t,'INFO','voiture de securite: place rendue par '..b.name,j) end
    c.scAhead=false; c.scLift=false
    c.scBehind=true
   elseif d<-half and d>=-K.scWatch then
    if c.scBehind then
     c.scBehind=false; c.scPassed=true; c.scPassedAt=now; c.scAhead=true
     note(t,'WARN',string.format('voiture de securite: doublee par %s a %.0f m, place a rendre',b.name,scar.spline*length),j)
    elseif not c.scPassed and not c.scAhead then
     c.scAhead=true; c.scLift=true; c.scPassedAt=now; note(t,'INFO',string.format('voiture de securite: %s roule devant elle (%.0f m) sans l avoir doublee',b.name,-d),j)
    end
   elseif d>K.scWatch or d<-K.scWatch then c.scBehind=false end
   -- Relecture du lot 3 (N1) : voiture de sécurité retenue juste derrière celle qui l'a doublée (piste étroite, elle ne
   -- peut pas repasser) : après K.scGiveStuck s, la place est laissée, plus de limite (les deux tombaient à 30 km/h).
   -- Correctif 1.63 : de même pour une voiture devant elle sans l'avoir doublée (c.scLift : elle lève le pied).
   if (c.scPassed or c.scLift) and d<-half and d>-half-K.scGiveNear and scar.kmh<K.scLeadKmh then c.scStuck=(c.scStuck or 0)+dt else c.scStuck=0 end
   if c.scLift and not c.scPassed and (c.scStuck>=K.scGiveStuck or now-c.scPassedAt>=K.scPassedMax) then c.scLift=false; c.scStuck=0 end
   if c.scPassed and c.scStuck>=K.scGiveStuck then c.scPassed=false; c.scLift=false; c.scStuck=0; note(t,'INFO','voiture de securite: retenue derriere '..b.name..' qui l a doublee, place laissee',j) end
   if c.scPassed and now-c.scPassedAt>=K.scPassedMax then
    c.scPassed=false; note(t,'INFO','voiture de securite: place non rendue par '..b.name..' (delai depasse)',j)
    if b.control and not b.player then t.scPasses[#t.scPasses+1]=j end
   end
  end
 end
 -- Ordre figé levé : reprise finie (ligne franchie par tous, vert sans règle jusqu'à la ligne, séance reprise).
 if t.redOrderN>0 and not t.red and not t.relaunch and not t.restart and t.releaseN==0 and t.standing=='none' then clearOrder(t); note(t,'INFO','reprise: ordre du drapeau rouge leve',-1) end
 -- Indicateur de reprise du joueur (overlay, Beta 1.48) : place, voiture à suivre, état (pit, wait, go, ok, retake).
 local pl=frame.player
 t.restartRank=0; t.restartAhead=0; t.restartState=''; t.restartTarget=0
 -- Course seulement : en essais et qualifications, la séance reprend sans place à tenir.
 local r=profile=='C' and t.redOrderN>0 and pl>0 and t.redRank[pl] or nil
 if r then
  local a=frame.cars[pl]
  t.restartRank=r; t.restartAhead=r>1 and t.redOrder[r-1] or 0
  if t.red then t.restartState='pit'
  elseif a.pit then
   local j=t.restartAhead
   -- Beta 1.50 : la voiture de sécurité sort d'abord (tour de relance) : le joueur attend aussi.
   t.restartState=a.inPitBox and (t.holdAll or now<t.releaseAt[pl] or j>0 and (t.gate[j] or not ahead(frame,j,pl))) and 'wait' or 'go'
  else
   local best=math.huge
   if a.splineValid and length>0 then
    for j=1,frame.count do
     local b=frame.cars[j]; local rj=t.redRank[j]
     if j~=pl and rj and rj>r and b.valid and not b.pit and b.splineValid then
      local d=U.spline(b.spline-a.spline)*length
      if d>0 and d<K.restartRetakeRange and d<best then best=d; t.restartTarget=j end
     end
    end
   end
   t.restartState=t.restartTarget>0 and 'retake' or 'ok'
   -- Relecture 1.64 (lot 2) : joueur à l'origine d'un départ avorté : jamais « place à reprendre » pendant le tour en plus.
   if t.restartState=='retake' and t.cars[pl] and t.cars[pl].abortMark then t.restartState='ok'; t.restartTarget=0 end
  end
 end
 -- Beta 1.50 : annonces de reprise du joueur (pont) : sa place au drapeau rouge et à la sortie de la voie des stands
 -- (valeur = place, extra = indice AC (0) de la voiture à suivre, -1 en tête), une place à reprendre (valeur = indice AC
 -- de la voiture à doubler, extra = place).
 local was=t.restartWas or ''
 if t.restartState~=was then
  if t.restartState=='pit' or (was=='go' or was=='wait') and (t.restartState=='ok' or t.restartState=='retake') then
   message(t,'restartPlace',t.restartRank,t.restartAhead>0 and t.restartAhead-1 or -1)
  end
 end
 if t.restartState=='retake' and t.restartTarget>0 and (was~='retake' or t.restartTarget~=(t.restartTargetWas or 0)) then message(t,'restartRetake',t.restartTarget-1,t.restartRank) end
 t.restartWas=t.restartState; t.restartTargetWas=t.restartTarget
 if t.safety>0 and t.safetyPhase=='parking' and frame.cars[t.safety].inPitBox then note(t,'INFO','voiture de securite: rentree a son stand',t.safety) end
 -- Beta 1.50 : rappelée à son stand après le vert (ligne franchie sans rentrer, délai) : ramenée seulement hors de la
 -- vue du joueur (au plus K.scHideMax s), jamais immobilisée ni à son stand déjà.
 t.safetyHide=false
 if t.safety>0 and t.safetyPhase=='parked' and U.finite(t.safetyReturnAt or -math.huge) and now-t.safetyReturnAt<K.scHideMax then
  local sc=frame.cars[t.safety]
  if sc.valid and not sc.pit and not sc.inPitBox and sc.splineValid and sc.kmh>K.redStopSpeed and seen(frame,sc.spline,length) then t.safetyHide=true end
  if sc.inPitBox then t.safetyReturnAt=-math.huge end
 elseif t.safetyPhase~='parked' then t.safetyReturnAt=-math.huge end
 if t.safety>0 and (t.safetyPhase=='none' or t.safetyPhase=='parking' and frame.cars[t.safety].inPitBox) then t.safetyPhase='parked' end
 if t.safety==0 then t.safetyPhase='none' end
end
-- Commandes de la voiture de sécurité : garée sans pilote, libérée à vitesse limitée, rappelée aux stands.
function M.safety(t,commands,p,frame,d,states)
 if t.safety==0 then return end
 local cmd=commands[t.safety]
 -- Beta 1.48 : garée (à son emplacement, ramenée d'abord si elle est en piste) tant que son point n'est pas connu ;
 -- ensuite rendue et posée par la commande de position, d'où qu'elle soit (jamais ramenée à son stand pendant que la
 -- pose s'applique : un indicateur de stands relu avant sa position la renverrait au stand).
 cmd.scPark=t.safetyPhase=='parked' or t.safetyPhase=='call' or t.safetyPhase=='place' and not U.finite(t.safetyPlaceSince)
 -- Beta 1.48 : allure réduite tant que le peloton est loin derrière elle.
 -- Beta 1.60 (décision du pilote, 11 novembre : « elle essaye toujours d'aller le plus vite possible ») : en tête de
 -- la file, son allure libre (plus de vitesse réglée) ; jamais plus vite que le peloton ne peut la suivre : allure
 -- de référence de la voiture juste derrière elle, plus lente de K.scPacePct % (inconnue : libre). Retour au stand
 -- après le vert : allure nominale.
 local out=t.safetyPhase=='out' or t.safetyPhase=='in'
 local free=K.unlimitedSpeed
 if out and frame and d and states and (t.scHead or 0)>0 then
  local sc=frame.cars[t.safety]
  if sc.valid and sc.splineValid then
   local v=Delta.reference(d,states,t.scHead,Delta.bin(sc.spline,d.bins),p.multiClass==true,K.scPacePct,0)
   -- Relecture du lot 3 (S2) : allure du suiveur inconnue (premiers tours) : nombre fini, sous le rattrapage du
   -- peloton (K.scNominalKmh+K.scCatchUp), jamais « sans limite ».
   -- Correctif 1.63 (le pilote, 13 novembre : « elle plafonne à 160–180 km/h en ligne droite, elle doit tourner le plus
   -- vite possible ») : allure du suiveur connue : elle au plus ; inconnue : sans limite (la voiture de sécurité, plus
   -- lente qu'une voiture de course, regroupe d'elle-même la file).
   if v>0 then free=max(K.scLeadKmh,v*3.6) end
  end
 end
 -- Relecture du lot 3 (S3) : dans une zone d'incident en piste ou à son approche : allure nominale au plus (le
 -- directeur ne la pilote pas, la limite de zone ne lui était jamais appliquée).
 if out and frame and p.yellowEnabled and frame.length>0 and frame.cars[t.safety].valid and frame.cars[t.safety].splineValid then
  local sc=frame.cars[t.safety]
  for z=1,t.zoneCount do
   local zone=t.zones[z]
   if zone.onTrack and zone.slot~=t.safety then
    local at=U.spline(sc.spline-zone.spline)*frame.length+p.yellowBefore
    if at>=-K.yellowApproach and at<=p.yellowBefore+p.yellowAfter then free=min(free,K.scNominalKmh); break end
   end
  end
 end
 -- Correctif 1.63 : plus d'allure réduite fixe quand la file est loin derrière elle : la file la rattrape (rattrapage
 -- borné), et sa rentrée attend le regroupement (K.scBunchLaps tours au plus).
 cmd.scSpeed=out and free or (t.safetyPhase=='parking' or t.safetyHide) and K.scNominalKmh or K.unlimitedSpeed
 cmd.rulePit=t.safetyPhase=='in' or t.safetyPhase=='parking' or t.safetyHide==true
 -- Beta 1.50 : rappel à son stand différé tant qu'elle est en vue du joueur (elle roule vers l'entrée des stands).
 cmd.scHideWait=t.safetyHide==true
 -- Libérée (Beta 1.25) : l'applicateur la fait sortir de son emplacement.
 cmd.scRelease=t.safetyPhase=='out' or t.safetyPhase=='exit'
 -- Beta 1.48 : posée en piste au point libre (applicateur : position, puis élan de K.scLeadKmh km/h).
 if t.safetyPhase=='place' and t.safetyTarget>=0 then cmd.place=t.safetyTarget; cmd.placeFor=t.placeToken; cmd.placeKmh=K.scLeadKmh else cmd.placeKmh=nil end
end
-- Position de la voiture depuis le début de la zone jaune de l'incident (négative avant la zone).
local function position(a,zone,length,p) return U.spline(a.spline-zone.spline)*length+p.yellowBefore end
-- Beta 1.60 (Bakou, 11 novembre) : voiture de sécurité en piste : jamais doublée. Derrière elle ou à sa hauteur (pas
-- encore entièrement devant) : rattrapage borné puis son allure (à sa hauteur : K.scOverlapDrop km/h de moins, elle
-- repasse devant ; la file du directeur lâchait une voiture dès 1 m de recouvrement). Voiture qui l'a doublée : sous son
-- allure jusqu'à ce qu'elle soit de nouveau devant (c.scPassed, src/incidents.lua, M.update).
local function scGuard(t,frame,i,a,target,p)
 local sc=t.safety>0 and i~=t.safety and (t.safetyPhase=='out' or t.safetyPhase=='in') and frame.cars[t.safety] or nil
 if not sc or not sc.valid or sc.pit or not sc.splineValid then return target end
 if t.cars[i].scPassed then return min(target,max(K.scGiveFloor,sc.kmh-K.giveBackDrop)) end
 local half=((a.length or K.length)+(sc.length or K.length))*0.5
 local gap=U.spline(sc.spline-a.spline)*frame.length-half
 -- Correctif 1.63 (Suzuka, 13 novembre) : voiture devant elle sans l'avoir doublée (sortie des stands avant elle) :
 -- comme une voiture qui l'a doublée, elle lève le pied jusqu'à ce que la voiture de sécurité repasse devant, puis
 -- prend la file ; jamais elle ne s'échappe.
 if t.cars[i].scLift and gap<-2*half and gap>-K.scWatch then return min(target,max(K.scGiveFloor,sc.kmh-K.giveBackDrop)) end
 if gap>-2*half and gap<K.scQueueGap then
  if gap<0 then return min(target,max(K.trafficMinSpeed,sc.kmh-K.scOverlapDrop)) end
  return min(target,max(K.trafficMinSpeed,sc.kmh+max(0,gap-K.queueKeep)*K.queueClose))
 end
 -- Relecture du lot 3 (S6) : enveloppe de freinage du rattrapage, de K.scQueueGap à K.scWatch m derrière elle.
 if p and gap>=K.scQueueGap and gap<K.scWatch then
  local v=sc.kmh/3.6
  return min(target,max(K.trafficMinSpeed,math.sqrt(v*v+2*p.yellowDecel*(gap-K.queueKeep))*3.6))
 end
 return target
end
-- 2.0.6 z (passe 24, audit des lignes droites ; course du 27 novembre : douze voitures freinaient de 268 à 228 km/h dans
-- la ligne droite d'avant un virage, 700 m avant un double jaune, alors qu'elles freinent de toute façon pour ce virage ;
-- décision du pilote du 27 novembre) : un virage entre la voiture et le début de la zone (dist m), pour lequel elle freine
-- de toute façon : allure libre de référence sous K.yellowCornerDip fois sa vitesse (speed m/s) ET sous l'enveloppe
-- d'approche à cet endroit (zone à v m/s, décélération dec) ? Allure inconnue : pas un virage ; une ligne droite où
-- l'enveloppe passe au-dessus de l'allure n'en est pas un. Une limite qui ralentit la voiture rend le critère plus
-- difficile à remplir (la limite ne se lève pas d'elle-même). Au plus K.yellowApproach m d'endroits parcourus, premier
-- trouvé : arrêt.
local function cornerBefore(d,states,i,multi,spline,speed,length,dist,v,dec)
 local bins=d.bins; local step=length/bins; local dip=speed*K.yellowCornerDip
 local b=Delta.bin(spline,bins)
 local x=((b-0.5)/bins-spline%1)*length
 local vv=v*v+2*dec*dist
 for k=0,math.ceil(dist/step)+1 do
  if x>=dist then return false end
  local w=Delta.pace(d,states,i,(b-1+k)%bins+1,multi)
  if w>0 and w<dip and w*w<vv-2*dec*max(0,x) then return true end
  x=x+step
 end
 return false
end
-- Limite de vitesse (km/h) et régime de drapeau jaune de la voiture i (IA) : la même référence que le temps delta du
-- joueur (son allure libre, sinon celle de sa classe, plus lente du pourcentage du régime ; vitesse de repli si
-- aucune n'est connue), moins une petite marge propre au pilote : les IA restent dans le vert.
-- Double jaune (incident en piste) : delta de zone ; simple jaune (hors piste) : allure un peu réduite.
function M.cap(t,frame,i,p,d,states,margin)
 local a=frame.cars[i]; local cap=K.unlimitedSpeed; local yellow=false; local length=frame.length
 local multi=p.multiClass==true
 local slow=(1-(margin or 0))*3.6
 local b=Delta.bin(a.spline,d.bins)
 if p.yellowEnabled and length>0 and a.splineValid then
  for z=1,t.zoneCount do
   local zone=t.zones[z]
   if zone.slot~=i then
    local at=position(a,zone,length,p)
    if at>=-K.yellowApproach and at<=p.yellowBefore+p.yellowAfter then
     -- Double jaune : delta de zone (ou Slow Zone à vitesse fixe) ; simple jaune : allure un peu réduite. Approche :
     -- référence au début de la zone.
     local rb=at>=0 and b or Delta.bin(zone.spline-p.yellowBefore/length,d.bins)
     local v
     -- Beta 1.47 (départs de Monza : peloton entier à 50 km/h derrière un carambolage au premier tour) : allure inconnue,
     -- repli relatif à la voiture (K.yellowUnknownPct de sa vitesse maximale vue), jamais sous yellowSpeedKmh : le même
     -- ralentissement pour une F1, une GT ou une voiture de route.
     if zone.onTrack then v=Delta.zoneReference(d,states,i,rb,multi,p,max(p.yellowSpeedKmh,K.yellowUnknownPct*(states[i].topKmh or 0))) else v=Delta.reference(d,states,i,rb,multi,K.singleYellowPct,t.cars[zone.slot].onTrack and max(p.yellowSpeedKmh,(states[i].topKmh or 0)*K.yellowUnknownPct) or 0) end
     if at>=0 then
      if v>0 then cap=min(cap,v*slow) end
      yellow=true
     else
      -- Approche : freinage jusqu'à la référence au début de la zone, à la décélération d'approche.
      -- 2.0.6 z (passe 24) : jamais avant le dernier virage pour lequel la voiture freine de toute façon (son allure libre
      -- y est sous l'enveloppe) : l'enveloppe commence après lui et l'amène toujours à l'allure de la zone à son début.
      if v>0 and not (K.yellowAfterCorner and cornerBefore(d,states,i,multi,a.spline,a.speed or 0,length,-at,v,p.yellowDecel)) then cap=min(cap,math.sqrt(v*v+2*p.yellowDecel*(-at))*slow) end
      if -at<K.yellowNoPass then yellow=true end
     end
    end
   end
  end
 end
 local zoneYellow=yellow
 if t.neutral then
  yellow=true
  -- Voiture de sécurité appelée ou encore dans la voie des stands : delta FCY, jamais plus vite qu'elle moins une
  -- marge (elle rejoint un peloton déjà ralenti) ; en piste : son allure plus un rattrapage, puis la file (directeur).
  local merging=t.neutralMode=='sc' and (t.safetyPhase=='call' or t.safetyPhase=='exit' or t.safetyPhase=='place' or t.safety>0 and frame.cars[t.safety].pit)
  -- Beta 1.64 (lot 5) : arrivée neutralisée : jamais l'allure de la sortie (90 km/h) au dernier tour.
  if t.scFinal then merging=false end
  local target
  if t.neutralMode=='sc' and not merging then
   -- Beta 1.60 : voiture de sécurité à son allure libre : rattrapage à l'allure propre de la voiture, plus lente de
   -- K.scCatchPct % (inconnue : l'ancienne limite fixe) ; derrière elle, garde propre (scGuard), puis la file (directeur).
   -- Correctif 1.63 (voiture de sécurité sans plafond fixe) : allure propre inconnue (relance après un drapeau rouge du
   -- premier tour) : rattrapage borné (l'ancienne limite fixe) loin d'elle seulement ; à moins de K.scWatch m, son
   -- allure à elle (file, enveloppe de freinage), sinon la file plafonnée à 160 km/h la perdait.
   local known=Delta.pace(d,states,i,b,multi)>0
   -- Relecture : rattrapage inconnu relatif à elle (son allure plus K.scCatchUp), jamais sous l'ancienne limite fixe.
   local scKmh=t.safety>0 and frame.cars[t.safety].valid and frame.cars[t.safety].kmh or 0
   local catch=known and Delta.reference(d,states,i,b,multi,K.scCatchPct,0)*slow or max(K.scNominalKmh,scKmh)+K.scCatchUp
   -- 2.1.0 (décision du pilote du 15 décembre, Imola : voiture de sécurité au premier tour, allures encore inconnues,
   -- Ralf Schumacher à 602 m de la file tenu à 160 km/h pendant qu'elle roule sans limite) : allure inconnue et aucune
   -- voiture à moins de K.scWatch m devant : aucune limite (son allure de course) ; plus près, la file (directeur) et la
   -- garde derrière elle, comme avant ; les zones jaunes restent limitées.
   if not known and a.splineValid and length>0 then
    local near=math.huge
    for j=1,frame.count do
     local o=frame.cars[j]
     if j~=i and o.valid and not o.pit and o.splineValid then local dd=U.spline(o.spline-a.spline)*length; if dd>0 and dd<near then near=dd end end
    end
    if near>K.scWatch then catch=K.unlimitedSpeed end
   end
   local g=scGuard(t,frame,i,a,K.unlimitedSpeed,p)
   target=g<K.unlimitedSpeed and (known and min(g,catch) or g) or catch
   -- Beta 1.64 (lot 5) : autorisée à se dédoubler : son allure de rattrapage, sans garde de la voiture de sécurité.
   if M.unlapping(t,i) then target=catch end
   -- Relecture 164e (A11) : dédoublée encore loin de la dernière voiture de la file : allure proche de la course (plus
   -- lente de K.unlapRacePct %) jusqu'à K.unlapTailGap m d'elle, puis la file (directeur) ; allure inconnue : le
   -- rattrapage, comme avant. Le moment de la rentrée de la voiture de sécurité ne change pas.
   local tail=t.unlapTail or 0
   if known and tail>0 and tail~=i and t.cars[i].unlapOut and not M.unlapping(t,i) and a.splineValid and frame.cars[tail].splineValid and ((frame.cars[tail].spline-a.spline)%1)*length>K.unlapTailGap then target=Delta.reference(d,states,i,b,multi,K.unlapRacePct,0)*slow end
   -- Beta 1.64 (lot 5) : arrivée neutralisée, voiture de sécurité aux stands : allure de la file derrière elle.
   if t.scFinal and t.safetyPhase~='out' and t.safetyPhase~='in' then target=Delta.reference(d,states,i,b,multi,K.scPacePct,K.scNominalKmh)*slow end
  else
   if t.neutralMode=='fcy' and p.fcyLimit then
    target=p.fcyLimit*(1-math.min(0.012,math.max(0,margin or 0)))
   else target=Delta.reference(d,states,i,b,multi,t.neutralMode=='vsc' and p.vscDeltaPct or p.fcyDeltaPct,p.fcySpeedKmh)*slow end
   -- Beta 1.60 (tranche E) : tour de formation : allure fixe de la tête (aucune allure apprise au départ).
   if t.formation then
    -- Relecture 1.62 (S2) : file étirée : seules les voitures devant le plus grand écart ralentissent.
    local kmh=t.formationKmh
    -- Correctif 1.63 (src/formation.lua) : voitures de devant repérées sur le cercle du tour (abscisse de la voiture
    -- devant l'écart, part de tour jusqu'à la tête), jamais par tours + abscisse (ligne franchie ou non).
    if t.formationSlowFrom and ((a.spline or 0)-t.formationSlowFrom)%1<=(t.formationSlowSpan or 0)+1e-6 then kmh=t.formationSlowKmh or kmh end
    target=kmh*(1-(margin or 0))
    -- Affinage 2.0.4 (pilote, 17 novembre : file trop espacée avant le départ) : regroupement de fin de tour
    -- (K.formCatchFrom m de la ligne au plus) : toute voiture sauf la tête peut rouler K.formCatchPct % plus vite pour
    -- recoller ; la file du directeur (enveloppe derrière la voiture de devant, paires du départ lancé) l'arrête à sa place.
    if (t.relaunchTravel or 0)>=K.relaunchTravel and (t.relaunchToLine or math.huge)<=K.formCatchFrom and i~=(t.relaunchLeader or 0) and not (t.rollCall and i==(t.rollFirst or 0)) then
     -- Affinage 2.0.4 (Monza, 17 h 06 : toutes les voitures tenues à l'allure de la tête ralentie, 20 à 30 m entre les
     -- rangées jusqu'au drapeau vert) : rattrapage sur l'allure du tour, jamais sur l'allure abaissée de la tête.
     -- 2.2.0 : l'allure du tour, jamais celle, abaissée, des 800 derniers mètres (retardataires à 97 km/h, encore 500 m derrière au vert).
     target=max(kmh,t.formationKmh or kmh,t.formationShowKmh or 0)*(1+K.formCatchPct/100)
    end
    -- 2.2.0 (départs lancés du 23 décembre : deux fois, une IA passée devant la tête a pris 300 puis 600 m d'avance, plus personne devant elle) :
    -- voiture devant la tête, à K.formAheadMax m au plus (au-delà : une retardataire de presque un tour) : K.formAheadPct % de l'allure de la tête.
    local first=frame.cars[t.relaunchLeader or 0]
    if first and i~=(t.relaunchLeader or 0) and not (t.rollCall and i==(t.rollFirst or 0)) and first.splineValid and a.splineValid and length>0 then
     local d=U.spline(a.spline-first.spline)*length
     -- Seulement une voiture vue derrière la tête pendant ce tour, donc vraiment passée devant elle.
     local c=t.cars[i]
     if d<-1 and d>=-K.formAheadMax then c.formBehind=t.neutralSince or 0 end
     if d>K.formAheadFrom and d<=K.formAheadMax and c.formBehind==(t.neutralSince or 0) then target=min(target,max(K.trafficMinSpeed,(first.kmh or 0)*K.formAheadPct/100)) end
    end
    -- Affinage 2.0.4 (pilote, 17 h 40 : « le premier était beaucoup trop loin devant ») : appel des deux files, peloton
    -- pas encore groupé (t.rollCompact faux, src/antics.lua) : la tête (meneur du tour, ou première place des files)
    -- attend à K.rollWaitPct % de l'allure du tour, jamais sous K.rollWaitMinKmh km/h.
    if t.rollCall and t.rollCompact==false and (i==(t.relaunchLeader or 0) or i==(t.rollFirst or 0)) then
     target=min(target,max(K.rollWaitMinKmh,(t.formationKmh or kmh)*K.rollWaitPct/100))
     -- 2.2.0 : peloton encore coupé (plus de K.rollWaitFrom m entre deux places) : la tête attend plus bas, à K.rollWaitFarKmh km/h.
     if (t.rollHole or t.rollSpread or 0)>K.rollWaitFrom and (t.relaunchToLine or 0)>K.rollWaitUntil then target=min(target,K.rollWaitFarKmh) end
    end
   end
   if merging then target=min(target,K.scNominalKmh-K.scMergeMargin) end
  end
  cap=min(cap,max(K.trafficMinSpeed,target))
 end
 if t.red then yellow=true; cap=min(cap,max(K.trafficMinSpeed,Delta.reference(d,states,i,b,multi,p.redDeltaPct,p.redFlagSpeedKmh)*slow)) end
 -- Reprise : dépassement interdit jusqu'à la ligne (file derrière la voiture de devant), sans limite de vitesse.
 if t.restart and t.cars[i].restart then yellow=true end
 -- Beta 1.64 (lot 5) : autorisée à se dédoubler : dépassement permis (une zone jaune locale reste respectée).
 if M.unlapping(t,i) then yellow=zoneYellow end
 return cap,yellow
end
-- Beta 1.59 (idée d'Artood2s, décision du pilote) : point difficile appris en direct. K.hotspotCount incidents à moins de
-- K.hotspotMeters m les uns des autres en K.hotspotWindow s : armé, noté une fois ; oublié après K.hotspotForget s sans
-- nouvel incident tout près. Les IA y sont plus prudentes et n'y commencent aucun dépassement (src/director.lua).
-- U.spline ramène déjà l'écart dans [-0,5 ; 0,5[ (tour bouclé).
local function gapMeters(s1,s2,length) return math.abs(U.spline(s1-s2))*length end
-- Correctif 1.63 : chaque point difficile armé ou relevé est aussi poussé dans t.dangerEvents (zones dangereuses gardées
-- par circuit, src/dangerfile.lua, lues par le moteur) ; paused : départ, premier tour ou relance : seulement cela.
local function dangerEvent(t,spline,level)
 t.dangerEvents=t.dangerEvents or {}
 local ev=t.dangerEvents; ev[#ev+1]={spline=spline,level=level}
end
-- 2.0.6 (passe 25, course du 28 novembre : zone dangereuse armée puis gardée dans la ligne droite des stands, -14 km/h à
-- chaque tour ; décision du pilote du 28 novembre) : IA à fond sur toute l'étendue qu'une zone plafonnerait (before m
-- avant la position, after m après), d'après l'allure libre de la flotte apprise à chaque endroit (f[endroit], m/s ;
-- bins endroits). À fond : aucun endroit inconnu ; ni virage ni freinage, c'est-à-dire jamais une allure sous
-- K.yellowCornerDip fois la plus haute déjà vue en avançant (la définition du virage de la passe 24), et cela jusqu'à
-- K.cornerFlatLead s après l'étendue (l'horizon de la courbe prise à fond, passe 24) ; pas une sortie de virage :
-- sur l'étendue, la plus basse au moins K.yellowCornerDip fois la plus haute (la voiture ne remonte pas d'un virage plus
-- lent). Rend nil si la classe n'a encore rien appris là.
-- 2.0.6 (passe 26, course du pilote du 29 novembre : zone gardée de 272 m appliquée à chaque tour, jamais ignorée ;
-- décision du pilote du 29 novembre) : étendues plafonnées par les zones gardées du circuit (holes : DK.dangerBefore m
-- avant à K.dangerKeptAfter m après chaque zone, celles de src/dangerfile.lua M.cut) : aucune IA n'y apprend son allure
-- sous le plafond (src/director.lua, s.dangerCapped, gardé), un endroit inconnu n'y est donc pas un trou. Jugé alors sur
-- les endroits connus autour (le premier avant l'étendue, tous ceux d'après jusqu'à l'horizon, ceux de l'étendue appris
-- sans plafond) et, au point de la zone resté inconnu, sur l'allure de la flotte gardée à l'armement (z.kmh, classe 1,
-- useV) : un virage si elle est sous K.yellowCornerDip fois la plus haute déjà vue (elle ne compte que pour cela : une
-- allure gardée d'autres voitures plus rapides ne fait pas un freinage). Étendue sautée sans allure au point (z.kmh 0,
-- autre classe) : rien ne distinguerait un virage d'une ligne droite : classe 1 pas à fond (appliquée comme avant),
-- autre classe non jugée. Tables du module, aucune allocation.
local HB,HE,HP,HV,HS,HU={},{},{},{},{},{}
local holeN=0
local function holeAt(b,bins)
 for h=1,holeN do if (b-HB[h])%bins<=(HE[h]-HB[h])%bins then return h end end
 return nil
end
local function flatClass(f,bins,spline,length,before,after,holes,useV)
 local step=length/bins
 local b0=Delta.bin(spline-before/length,bins)
 local span=before+after
 local n=math.ceil((span+max(f[Delta.bin(spline,bins)] or 0,K.firstLapSpeedMin)*K.cornerFlatLead)/step)
 local lead,ext,tailK=0,0,-1
 if holes then
  for h=1,holeN do HS[h]=false; HU[h]=false end
  -- Début dans une étendue plafonnée : jugé depuis le premier endroit avant elle ; fin dedans : jusqu'au premier après,
  -- l'horizon compté de là ; point inconnu : l'allure gardée au point pour l'horizon.
  -- Seulement sur des endroits inconnus : une étendue apprise est jugée comme avant.
  while lead<bins do local b=(b0-1-lead)%bins+1; if (f[b] or 0)>0 or not holeAt(b,bins) then break end; lead=lead+1 end
  local kS=math.floor(span/step)
  while ext<bins do local b=(b0-1+kS+ext)%bins+1; if (f[b] or 0)>0 or not holeAt(b,bins) then break end; ext=ext+1 end
  if ext>0 then tailK=kS+ext end
  local pb=Delta.bin(spline,bins); local h=holeAt(pb,bins)
  if h and useV and (f[pb] or 0)<=0 then n=math.ceil((span+max(HV[h],K.firstLapSpeedMin)*K.cornerFlatLead)/step) end
  n=n+ext
 end
 local run,lo,hi,seen,gap,drop=0,math.huge,0,false,false,false
 for k=-lead,n do
  local b=(b0-1+k)%bins+1
  local w=f[b] or 0
  if w>0 then
   seen=true
   if w<K.yellowCornerDip*run then drop=true end
   if w>run then run=w end
   if k*step<=span or k<=tailK then if w<lo then lo=w end; if w>hi then hi=w end end
   if holes then local h=holeAt(b,bins); if h and HP[h]==b then HU[h]=true end end
  else
   local h=holes and holeAt(b,bins)
   if h then
    HS[h]=true
    if HP[h]==b and useV and HV[h]>0 then HU[h]=true; if HV[h]<K.yellowCornerDip*run then drop=true end end
   else gap=true end
  end
 end
 if not seen then return nil end
 if holes and not gap and not drop then for h=1,holeN do if HS[h] and not HU[h] then if useV then return false end return nil end end end
 return not gap and not drop and lo>=K.yellowCornerDip*hi
end
-- Endroit à fond pour toutes les classes connues (fleet[classe], classes : nombre de classes de la flotte) ; aucune
-- classe jugée, allure inconnue, règle coupée : faux (la zone est armée ou appliquée comme avant).
-- 2.0.6 (passe 26) : zones, zones gardées du circuit (src/dangerfile.lua ; nil : aucune) : leurs étendues plafonnées
-- jugées comme dit plus haut.
function M.flatOut(fleet,classes,bins,spline,length,before,after,zones)
 if not K.dangerFlatOut or not fleet or (bins or 0)<=0 or (length or 0)<=0 then return false end
 local holes=false
 if zones and K.dangerKeptHoles and (zones.n or 0)>0 then
  holes=true; holeN=0
  for k=1,zones.n do
   local z=zones.zones[k]
   holeN=k; HB[k]=Delta.bin(z.spline-DK.dangerBefore/length,bins); HE[k]=Delta.bin(z.spline+K.dangerKeptAfter/length,bins)
   HP[k]=Delta.bin(z.spline,bins); HV[k]=((z.kmh or 0)>0 and z.kmh or z.birthKmh or 0)/3.6 -- 2.0.6 (passe 34) : repli de naissance compris
  end
 end
 local judged=false
 for c=1,classes or 1 do
  local f=fleet[c]
  if f then local r=flatClass(f,bins,spline,length,before,after,holes,c==1); if r==false then return false elseif r then judged=true end end
 end
 return judged
end
-- Zone refusée à cet endroit (allure de la flotte posée par le moteur : t.flatFleet, t.flatClasses, t.flatBins) ; une
-- ligne par endroit (à K.hotspotMeters m près) et par lancement, au plus 12 endroits notés.
-- 2.0.6 (passe 26) : près d'une zone gardée (t.flatZones, posé par le moteur), son étendue plafonnée jugée comme dans
-- M.flatOut (sinon une nouvelle chaîne là y relevait la zone gardée au niveau 2).
local function flatSpot(t,spline,length,after)
 if not M.flatOut(t.flatFleet,t.flatClasses,t.flatBins,spline,length,DK.dangerBefore,after,t.flatZones) then return false end
 local list=t.flatNoted or {}; t.flatNoted=list
 for k=1,#list do if gapMeters(list[k],spline,length)<=K.hotspotMeters then return true end end
 if #list<12 then
  list[#list+1]=spline
  note(t,'INFO',string.format('zone dangereuse refusee: %.0f m, IA a fond a cet endroit (ni virage ni freinage de %.0f m avant a %.0f m apres), aucun point difficile',spline*length,DK.dangerBefore,after),-1)
 end
 return true
end
-- 2.0.6 (passe 25, même course : un tête-à-queue à 176 m, puis deux voitures arrêtées derrière l'épave 8 et 13 s plus
-- tard, comptés trois incidents) : chaîne de l'incident qui commence pour la voiture i à spline : celle d'une autre voiture
-- encore dans un incident commencé depuis au plus K.hotspotChainTime s et à moins de K.hotspotMeters m de là ; nil : aucune.
chainOf=function(t,frame,i,spline,now)
 if (K.hotspotChainTime or 0)<=0 then return nil end
 for j=1,frame.count do
  local c=t.cars[j]
  if j~=i and c.incident and c.chainId and now-c.since<=K.hotspotChainTime and gapMeters(c.spline,spline,frame.length)<=K.hotspotMeters then return c.chainId end
 end
 return nil
end
M.chainOfTest=chainOf
-- Relecture du 14 décembre : une autre voiture est encore dans un incident commencé depuis au plus K.hotspotChainTime s à
-- moins de K.hotspotMeters m de là (comme chainOf, que sa chaîne soit comptée ou non : départ, premier tour, relance).
function M.behindIncident(t,frame,i,spline,now)
 for j=1,frame.count do
  local c=t.cars[j]
  if j~=i and c.incident and now-c.since<=math.max(K.hotspotChainTime or 0,0) and gapMeters(c.spline,spline,frame.length)<=K.hotspotMeters then return true end
 end
 return false
end
-- 2.0.9.1 : endroit d'un incident retenu pour les zones dangereuses : le début de la dérive de la voiture (c.onsetSpline)
-- s'il date d'au plus K.onsetRecent s et se trouve de K.onsetMinBack à K.onsetMaxBack m derrière elle ; sinon l'endroit
-- où elle est. Une ligne au journal quand le début de la dérive est retenu.
function M.onsetSpot(t,c,a,length,now,i)
 if not K.onsetZones or length<=0 or not c.onsetAt or now-c.onsetAt>K.onsetRecent then return a.spline end
 local back=U.spline(a.spline-c.onsetSpline)*length
 if back<K.onsetMinBack or back>K.onsetMaxBack then return a.spline end
 note(t,'INFO',string.format('incident: lieu retenu pour les zones %.0f m (debut de la derive, %.0f m avant)',c.onsetSpline*length,back),i)
 return c.onsetSpline
end
-- 2.0.6 (passe 25) : chain, chaîne de l'incident (nil : une chaîne à lui) ; rend la chaîne notée (nil en pause).
-- 2.0.9.1 (décision du pilote du 11 décembre) : cls, classe de la voiture en course multi-classe (nil sinon) : en plus de
-- la règle de toujours (K.hotspotCount voitures, toutes classes), K.hotspotClassCount voitures d'une même classe arment un
-- point difficile pour cette classe seule (spot.class), relevé d'un niveau (K.classDangerPct) à chaque nouvel incident de
-- cette classe ; jamais gardé pour le circuit. Sans classe : exactement la règle d'avant.
-- Relecture du 14 décembre : une fois ce point armé, les incidents de cette classe au même endroit ne comptent plus que
-- pour lui (décision du pilote : les autres classes ne sont pas ralenties) ; niveau relevé seulement par un incident
-- d'une autre chaîne (jamais par les voitures arrêtées derrière le même accident) ; points par classe comptés à part
-- des points de toutes classes (K.hotspotMax et part du tour pour chacun).
function M.hotspotNote(t,spline,length,now,index,paused,chain,cls)
 if length<=0 then return end
 -- Départ, premier tour, relance : liste à part (le comptage des points difficiles reste celui d'avant) ; au moins
 -- K.hotspotCount voitures distinctes à moins de K.hotspotMeters m en K.hotspotWindow s : zone gardée pour le circuit
 -- (appliquée dès maintenant par le moteur), aucun point difficile armé ; liste vidée à cet endroit (une fois).
 if paused then
  local list=t.pausedRecent or {}; t.pausedRecent=list
  list[#list+1]={spline=spline,at=now,index=index}
  if #list>K.hotspotRecent then table.remove(list,1) end
  local count=0; local seen=t.hotspotSeen; for key in pairs(seen) do seen[key]=nil end
  for _,q in ipairs(list) do if now-q.at<=K.hotspotWindow and gapMeters(q.spline,spline,length)<=K.hotspotMeters and not seen[q.index] then seen[q.index]=true; count=count+1 end end
  if count>=K.hotspotCount then
   for k=#list,1,-1 do if gapMeters(list[k].spline,spline,length)<=K.hotspotMeters then table.remove(list,k) end end
   -- 2.0.6 (passe 25) : jamais gardée là où les IA sont à fond (étendue d'une zone gardée).
   if flatSpot(t,spline,length,K.dangerKeptAfter) then return end
   dangerEvent(t,spline,1); note(t,'INFO',string.format('zone dangereuse gardee: %.0f m (%d incidents au depart, au premier tour ou a la relance)',spline*length,count),-1)
  end
  return
 end
 local k=t.recentN%K.hotspotRecent+1; t.recentN=t.recentN+1
 local r=t.recent[k]; r.spline=spline; r.at=now; r.index=index or -k; r.chain=chain or t.recentN; r.class=cls; r.absorbed=false
 for h=1,t.hotspotN do
  local spot=t.hotspots[h]
  if spot.class and gapMeters(spot.spline,spline,length)<=K.hotspotMeters then
   -- Point d'une classe : seuls les incidents de cette classe le relèvent ; ceux d'une autre classe sont jugés plus bas.
   if spot.class==cls then
    spot.at=now; r.absorbed=true -- tour 2 : pris par le point de sa classe, jamais compté par la règle de toutes classes
    if r.chain~=spot.lastChain and spot.level<#K.classDangerPct then
     spot.lastChain=r.chain
     spot.level=spot.level+1
     note(t,'INFO',string.format('zone dangereuse relevee pour la classe %d: %.0f m, vitesse plafonnee a -%.0f %% de son allure',cls,spot.spline*length,K.classDangerPct[spot.level]*100),-1)
    end
    return r.chain
   end
  elseif not spot.class and gapMeters(spot.spline,spline,length)<=K.hotspotMeters then
   spot.at=now
   -- Beta 1.63 : zone dangereuse relevée d'un cran après DK.dangerRaise nouveaux incidents tout près (une ligne).
   spot.hits=(spot.hits or 0)+1
   if (spot.level or 1)<#DK.dangerPct and spot.hits>=DK.dangerRaise and not flatSpot(t,spot.spline,length,K.hotspotMeters) then
    spot.level=#DK.dangerPct; spot.hits=0
    note(t,'INFO',string.format('zone dangereuse relevee: %.0f m, vitesse des IA plafonnee a -%.0f %% de leur allure',spot.spline*length,DK.dangerPct[spot.level]*100),-1)
    dangerEvent(t,spot.spline,spot.level)
   end
   return r.chain
  end
 end
 -- Voitures distinctes (une voiture qui s'arrête deux fois au même endroit compte une fois).
 -- 2.0.6 (passe 25) : et chaînes distinctes (les voitures arrêtées derrière un même accident comptent une fois).
 local count=0; local seen=t.hotspotSeen; for key in pairs(seen) do seen[key]=nil end
 local chains=t.hotspotChains or {}; t.hotspotChains=chains; for key in pairs(chains) do chains[key]=nil end
 for j=1,K.hotspotRecent do local q=t.recent[j]; if not q.absorbed and now-q.at<=K.hotspotWindow and gapMeters(q.spline,spline,length)<=K.hotspotMeters and not seen[q.index] then seen[q.index]=true; local ch=q.chain or -j; if not chains[ch] then chains[ch]=true; count=count+1 end end end
 if count<K.hotspotCount then return M.classSpot(t,spline,length,now,cls,r.chain) end
 local plain=M.spotCount(t,false)
 if plain>=K.hotspotMax or (plain+1)*2*K.hotspotMeters>K.hotspotLengthShare*length then return r.chain end
 -- 2.0.6 (passe 25) : ni point difficile ni zone dangereuse là où les IA sont à fond.
 if flatSpot(t,spline,length,K.hotspotMeters) then return r.chain end
 t.hotspotN=t.hotspotN+1
 local spot=t.hotspots[t.hotspotN]; if not spot then spot={}; t.hotspots[t.hotspotN]=spot end
 spot.spline=spline; spot.at=now; spot.level=1; spot.hits=0; spot.class=nil; spot.lastChain=nil
 t.hotspotArmedN=(t.hotspotArmedN or 0)+1; t.hotspotArmedAt=spline -- Beta 1.61 : lu par src/zonelearn.lua
 note(t,'INFO',string.format('point difficile: %.0f m (%d incidents en %.0f s au plus), prudence accrue pour les IA, aucun depassement commence',spline*length,count,K.hotspotWindow),-1)
 note(t,'INFO',string.format('zone dangereuse: %.0f m, vitesse des IA plafonnee a -%.0f %% de leur allure de %.0f m avant a %.0f m apres',spline*length,DK.dangerPct[1]*100,DK.dangerBefore,K.hotspotMeters),-1)
 dangerEvent(t,spline,1)
 return r.chain
end
-- 2.0.9.1 : point difficile d'une classe (voir M.hotspotNote) : K.hotspotClassCount voitures (chaînes) distinctes de la
-- classe cls à moins de K.hotspotMeters m en K.hotspotWindow s. Rend la chaîne.
-- Points armés : par classe (classOnly) ou de toutes classes.
function M.spotCount(t,classOnly)
 local n=0
 for h=1,t.hotspotN do if (t.hotspots[h].class~=nil)==classOnly then n=n+1 end end
 return n
end
function M.classSpot(t,spline,length,now,cls,chain)
 if not cls or (K.hotspotClassCount or 0)<=0 then return chain end
 for h=1,t.hotspotN do local spot=t.hotspots[h]; if spot.class==cls and gapMeters(spot.spline,spline,length)<=K.hotspotMeters then return chain end end
 local count=0; local seen=t.hotspotSeen; for key in pairs(seen) do seen[key]=nil end
 local chains=t.hotspotChains; for key in pairs(chains) do chains[key]=nil end
 for j=1,K.hotspotRecent do local q=t.recent[j]; if q.class==cls and now-q.at<=K.hotspotWindow and gapMeters(q.spline,spline,length)<=K.hotspotMeters and not seen[q.index] then seen[q.index]=true; local cq=q.chain or -j; if not chains[cq] then chains[cq]=true; count=count+1 end end end
 local own=M.spotCount(t,true)
 if count<K.hotspotClassCount or own>=K.hotspotMax or (own+1)*2*K.hotspotMeters>K.hotspotLengthShare*length then return chain end
 if flatSpot(t,spline,length,K.hotspotMeters) then return chain end
 t.hotspotN=t.hotspotN+1
 local spot=t.hotspots[t.hotspotN]; if not spot then spot={}; t.hotspots[t.hotspotN]=spot end
 spot.spline=spline; spot.at=now; spot.level=1; spot.hits=0; spot.class=cls; spot.lastChain=chain
 -- Tour 3 : les incidents de cette classe qui l'arment sont pris par lui : jamais comptés ensuite par la règle de toutes classes.
 for j=1,K.hotspotRecent do local q=t.recent[j]; if q.class==cls and gapMeters(q.spline,spline,length)<=K.hotspotMeters then q.absorbed=true end end
 note(t,'INFO',string.format('point difficile pour la classe %d: %.0f m (%d incidents en %.0f s au plus), prudence accrue pour cette classe, aucun depassement commence',cls,spline*length,count,K.hotspotWindow),-1)
 note(t,'INFO',string.format('zone dangereuse pour la classe %d: %.0f m, vitesse plafonnee a -%.0f %% de son allure de %.0f m avant a %.0f m apres',cls,spline*length,K.classDangerPct[1]*100,DK.dangerBefore,K.hotspotMeters),-1)
 return chain
end
-- Beta 1.63 : part de vitesse retirée à l'endroit spline (0 : hors de toute zone dangereuse). Zone d'un point difficile
-- encore armé : de DK.dangerBefore m avant lui (dans le sens de la piste) à K.hotspotMeters m après ; un point gardé
-- par circuit (zone « prudence », src/zones.lua) vaut le premier niveau. Les points oubliés sont retirés par nearHotspot.
-- 2.0.9.1 : cls, classe de la voiture (course multi-classe ; nil sinon) : les points d'une classe ne valent que pour elle.
function M.dangerCut(t,spline,length,now,keptZone,cls)
 local cut=keptZone and DK.dangerPct[1] or 0
 if t.hotspotN==0 or length<=0 then return cut end
 local forget=t.hotspotForget or K.hotspotForget
 for h=1,t.hotspotN do
  local spot=t.hotspots[h]
  if now-spot.at<=forget then
   local ahead=U.spline(spot.spline-spline)*length -- positif : le point est devant
   if ahead<=DK.dangerBefore and ahead>=-K.hotspotMeters then
    if not spot.class then cut=max(cut,DK.dangerPct[spot.level or 1])
    elseif spot.class==cls then cut=max(cut,K.classDangerPct[spot.level or 1]) end
   end
  end
 end
 return cut
end
-- Point difficile armé à moins de K.hotspotMeters m (devant ou derrière) ; les points oubliés sont retirés ici.
function M.nearHotspot(t,spline,length,now,cls)
 if t.hotspotN==0 or length<=0 then return false end
 local h=1
 while h<=t.hotspotN do
  local spot=t.hotspots[h]
  if now-spot.at>(t.hotspotForget or K.hotspotForget) then
   t.hotspots[h]=t.hotspots[t.hotspotN]; t.hotspots[t.hotspotN]=spot; t.hotspotN=t.hotspotN-1
  else
   if (not spot.class or spot.class==cls) and gapMeters(spot.spline,spline,length)<=K.hotspotMeters then return true end
   h=h+1
  end
 end
 return false
end
-- Drapeau jaune affiché au joueur dans une zone, à son approche ou sous neutralisation ; annonce unique par incident.
function M.player(t,frame,p,now)
 local i=frame.player
 t.focusYellow=false
 if i==0 then t.playerFlag=false; t.playerYellow=false; t.playerZone=false; t.playerInside=false; t.playerRestart=false; return false end
 t.playerRestart=t.restart and t.cars[i].restart
 -- Correctif 1.63 (tour de formation, règlement : pas de neutralisation, panneaux sans FCY) : seule une zone jaune
 -- locale met le joueur sous drapeau jaune pendant le tour de formation.
 local a=frame.cars[i]; local flag=t.neutral and not t.formation or t.red
 -- Zone jaune devant le joueur (panneau) : distance à l'incident le plus proche ; vert bref à la sortie de zone.
 local inZone,distance,inside,toZone,noPass=false,math.huge,false,math.huge,false
 -- Double jaune (incident en piste) : zone où le joueur se trouve, sinon la plus proche devant lui.
 local insideDouble,nearDouble,nearest=false,false,math.huge
 t.playerZoneSlot=0
 -- Panneau d'approche avancé selon la vitesse du joueur : temps de réaction et freinage jusqu'à la limite à la
 -- décélération d'approche (150 à 800 m) ; jamais raccourci pendant l'approche d'une même zone (freinage).
 local v,vy=a.speed or 0,p.yellowSpeedKmh/3.6
 local lead=U.clamp(v*K.flagLeadTime+max(0,v*v-vy*vy)/(2*p.yellowDecel),K.playerFlagLead,K.playerFlagLeadMax)
 if t.playerZone then lead=max(lead,t.playerLead) end
 -- Voie des stands : pas de zone jaune pour le joueur (rien n'y est jugé).
 if p.yellowEnabled and frame.length>0 and a.splineValid and not a.pit then
  for z=1,t.zoneCount do
   local zone=t.zones[z]
   if zone.slot~=i then
    local at=position(a,zone,frame.length,p)
    if at>=-lead and at<=p.yellowBefore+p.yellowAfter then
     flag=true; inZone=true; distance=min(distance,max(0,p.yellowBefore-at)); toZone=min(toZone,max(0,-at))
     -- Dépassement interdit à l'approche, à la même distance que pour les IA.
     if at>=-K.yellowNoPass then noPass=true end
     -- Dans la zone elle-même (pas seulement à son approche) : vitesse limitée pour le joueur aussi.
     if at>=0 then inside=true; t.playerZoneSlot=zone.slot; insideDouble=insideDouble or zone.onTrack
     elseif -at<nearest then nearest=-at; nearDouble=zone.onTrack end
     local c=t.cars[zone.slot]
     if c.incident and not c.announced then
      c.announced=true
      -- Beta 1.59 : une seule annonce par groupe d'incidents : rien de plus quand une zone déjà annoncée, encore active
      -- ou tenue, est à moins de yellowBefore + yellowAfter m (zones, vitesses, delta et panneaux inchangés).
      local merged=false
      for k=1,t.zoneCount do
       local other=t.zones[k]
       if other.slot~=zone.slot and other.slot~=i and t.cars[other.slot].announced and (other.onTrack or not zone.onTrack) then
        local gap=gapMeters(other.spline,zone.spline,frame.length)
        if gap<=p.yellowBefore+p.yellowAfter then merged=true; break end
       end
      end
      if not merged then
       note(t,'INFO',string.format('drapeau jaune au joueur: incident a %.0f m',math.max(0,p.yellowBefore-at)),zone.slot)
       if p.yellowMessage then message(t,'yellow',math.max(0,p.yellowBefore-at)) end
      end
     end
    end
   end
  end
 end
 if t.playerZone and not inZone then t.greenUntil=max(t.greenUntil,now+K.greenZoneShow) end
 t.playerZone=inZone; t.playerInside=inside; t.playerDistance=inZone and distance or 0; t.playerToZone=inZone and toZone or 0
 t.playerLead=inZone and lead or 0; t.playerNoPass=noPass
 t.playerZoneDouble=inZone and (inside and insideDouble or not inside and nearDouble)
 -- Beta 1.32 : drapeau jaune du joueur pour les panneaux lumineux du circuit ; le HUD natif seulement sur demande.
 t.playerYellow=flag; t.playerFlag=flag and p.yellowHud
 -- Affinage 1.64 s1 (Monza S21, pilote : « une voiture part en tête-à-queue, d'autres passent, les panneaux du secteur
 -- ne passent pas au jaune ») : les panneaux du circuit ne connaissent qu'un drapeau, celui du joueur (FLAG_TYPE) ;
 -- joueur resté aux stands (il regarde la course), ils suivent la voiture que suit la caméra : jaune à l'approche
 -- d'une zone jaune et dedans, comme pour le joueur. Aucune règle, aucun delta, aucune pénalité : panneaux seulement.
 local fs=frame.focus or 0
 if not flag and fs>0 and fs~=i and fs<=frame.count and a.pit and p.yellowEnabled and frame.length>0 then
  local b=frame.cars[fs]
  if b.valid and b.splineValid and not b.pit then
   local bv=b.speed or 0
   local blead=U.clamp(bv*K.flagLeadTime+max(0,bv*bv-vy*vy)/(2*p.yellowDecel),K.playerFlagLead,K.playerFlagLeadMax)
   for z=1,t.zoneCount do
    local zone=t.zones[z]
    if zone.slot~=fs then
     local at=position(b,zone,frame.length,p)
     if at>=-blead and at<=p.yellowBefore+p.yellowAfter then t.focusYellow=true; break end
    end
   end
  end
 end
 return t.playerFlag
end
-- Affinage 1.63 (décision du pilote du 13 novembre : « jaune d'avertissement seul ») : IA anormalement lente tenue au
-- bord (s.edgePin, src/director.lua) devant le joueur, au plus K.slowWarnLead m devant ou K.slowWarnAfter m derrière :
-- drapeau jaune d'avertissement (panneau de l'overlay, panneaux lumineux du circuit, champ yellow du pont). Jamais de
-- limite de vitesse, de delta, d'interdiction de doubler ni de pénalité, pour personne ; aucune zone (ni zone
-- dangereuse, ni compte du drapeau rouge, du carnage ou de la neutralisation). Fin quand elle retrouve son allure,
-- rentre aux stands ou s'arrête (une voiture arrêtée garde la logique d'incident). Une ligne au journal par voiture.
function M.warn(t,frame,p,states)
 local was=t.playerWarnSlot or 0
 t.playerWarn=false; t.playerWarnDistance=0; t.playerWarnSlot=0
 local i=frame.player
 if i~=0 and p.yellowEnabled and frame.length>0 and not t.red and not t.neutral and not t.formation and not t.playerYellow and states then
  local a=frame.cars[i]
  if a.valid and a.splineValid and not a.pit then
   local best=math.huge
   for j=1,frame.count do
    local s=states[j]; local b=frame.cars[j]
    if j~=i and s and s.edgePin and s.abnormal and b.valid and b.splineValid and not b.pit and not b.offtrack and not b.safetyCar and not t.cars[j].incident and b.kmh>=K.incidentStopSpeed then
     local d=U.spline(b.spline-a.spline)*frame.length
     if d>=-K.slowWarnAfter and d<=K.slowWarnLead and math.abs(d)<best then best=math.abs(d); t.playerWarnSlot=j; t.playerWarnDistance=math.max(0,d) end
    end
   end
   t.playerWarn=t.playerWarnSlot>0
  end
 end
 if t.playerWarn and t.playerWarnSlot~=was then
  local b=frame.cars[t.playerWarnSlot]
  note(t,'INFO',string.format('jaune d avertissement: %s roule lentement au bord, %.0f m devant le joueur (%.0f km/h)',b.name,t.playerWarnDistance,b.kmh),t.playerWarnSlot)
 end
 return t.playerWarn
end
-- 2.0.8 (course du pilote du 7 décembre, test2h12 ; décision du pilote du 7 décembre, « Réveil puis pose en piste ») :
-- point libre pour poser une IA en piste : à K.scPlaceFree m au moins de chaque voiture en piste, et, pour celles qui
-- arrivent derrière, à K.redRescueGap s au moins à leur vitesse (une voiture lancée ne trouve jamais une voiture posée
-- lente juste devant elle) ; pas de K.scPlaceStep m vers l'avant, K.scPlaceSteps au plus ; -1 : aucun.
local function rescueFree(frame,spline,skip)
 local length=frame.length
 for step=0,K.scPlaceSteps do
  local s=(spline+step*K.scPlaceStep/length)%1; local ok=true
  for j=1,frame.count do
   local b=frame.cars[j]
   if j~=skip and b.valid and not b.pit and b.splineValid then
    local d=U.spline(s-b.spline)*length
    if math.abs(d)<K.scPlaceFree or d>0 and d<(b.speed or 0)*K.redRescueGap then ok=false; break end
    -- 2.1.0 (cahier des charges, axe 2) : en aval, voiture plus lente que le lancement de la repose : temps avant contact
    -- d'au moins K.placeAheadTTC s.
    local close=(K.rejoinPlaceKmh or 0)/3.6-(b.speed or 0)
    if K.placeAheadTTC and d<0 and close>0 and -d/close<K.placeAheadTTC then ok=false; break end
   end
  end
  if ok then return s end
 end
 return -1
end
M.rescueFreeTest=rescueFree -- 2.1.0 : tests
-- 2.0.8 (même décision) : IA de la liste de sortie après un drapeau rouge (course), sortie ouverte, encore à son
-- emplacement ou arrêtée dans la voie des stands : immobile (sous K.boxReleaseStill km/h) K.redRescueWake s après
-- l'ouverture de sa sortie, son dernier mouvement et la dernière retenue (de l'app, demande d'arrêt ou réparation d'AC),
-- réveillée toutes les K.scKickPeriod s (src/applier.lua : comme la voiture de sécurité libérée) ; toujours immobile
-- K.redRescuePlace s plus tard : posée en piste K.redRescueAhead m après la sortie des stands (jonction ; inconnue : après
-- la hauteur de son emplacement), à un point libre hors de la vue du joueur, élan de K.redRescueKmh km/h ; une ligne au
-- réveil, une à la pose (tours avant et après : la ligne est peut-être sautée), une à la sortie d'elle-même. Jamais une IA
-- abandonnée, disqualifiée, garée, cassée, arrivée, le joueur ou la voiture de sécurité. Sans déplacement de CSP : réveil
-- seul. Aucun point trouvé ou pose jamais vue en K.redRescueMax s : abandon (garée à son stand, comme une IA cassée).
-- Une seule fois par voiture et par sortie : posée puis arrêtée en piste, elle suit le chemin ordinaire des incidents.
-- r.active : surveillée à cette image (M.towBack lui laisse la main).
function M.rescue(t,frame,commands,states,dq,written,now,race)
 for i=1,K.maxCars do
  local r=t.rescue[i]; r.active=false
  if r.wrote then r.wrote=false; local cmd=commands[i]; cmd.place=-1; cmd.placeKmh=nil end
 end
 for i=1,frame.count do commands[i].redWake=false end
 t.placeGranted=t.safetyPhase=='place' -- 2.0.8-test2h19 (relecture, constat 2) : une seule pose accordée par image (voiture de sécurité, secours, repose)
 if not K.redRescue or t.red or t.releaseTotal<=0 then return end
 local length=frame.length
 for k=1,t.releaseTotal do
  local i=t.releaseList[k]; local a=i and frame.cars[i]; local r=i and t.rescue[i]
  if a and r and r.phase~='done' and not t.gate[i] and U.finite(t.openedAt[i]) then
   local cmd=commands[i]; local st=states[i]
   if not race or not a.valid or not a.control or a.player or a.safetyCar or a.finished or st.retired or st.retirePending or dq[i] or cmd.scPark or a.towRetired or brokenReason(a) then
    r.phase='done'
   elseif not a.pit and not a.inPitBox then
    if r.phase=='place' and r.target>=0 and a.splineValid and length>0 and math.abs(U.spline(a.spline-r.target))*length<=K.scPlaceReach then
     note(t,'INFO',string.format('sortie des stands: %s posee en piste a %.0f m apres %.0f s de recherche (tours %d avant, %d apres)',a.name,a.spline*length,now-r.placeSince,r.laps,a.lap or -1),i)
    elseif r.kicks>0 then note(t,'INFO',string.format('sortie des stands: %s repartie apres %d reveil(s)',a.name,r.kicks),i) end
    r.phase='done'
   else
    r.active=true
    local w=written and written[i]
    if cmd.pitHold or cmd.stopHold or cmd.mergeHold or (cmd.startDelay or -1)>0 or cmd.rulePit or a.requestingPit or a.repairingNative or a.servingNative
     or w and (w.pitRequest==true or w.stop==true) then r.held=now end
    if (a.kmh or 0)>=K.boxReleaseStill then r.moved=now end
    local still=now-math.max(t.openedAt[i],r.moved,r.held)
    if r.phase=='place' and still<K.redRescueWake+K.redRescuePlace then r.phase=''; r.target=-1 end
    if still>=K.redRescueWake and now>=r.kick then
     r.kick=now+K.scKickPeriod; r.kicks=r.kicks+1; cmd.redWake=true
     if r.kicks==1 then note(t,'INFO',string.format('sortie des stands: %s reveillee, immobile %s depuis %.0f s (sortie ouverte depuis %.0f s)',a.name,a.inPitBox and 'a son emplacement' or 'dans la voie des stands',still,now-t.openedAt[i]),i) end
    end
    if still>=K.redRescueWake+K.redRescuePlace and t.positionCap==true and length>0 then
     if r.phase~='place' then
      r.phase='place'; r.placeSince=now; r.target=-1; r.laps=a.lap or -1; r.serial=r.serial%K.counterMax+1
      note(t,'INFO',string.format('sortie des stands: %s toujours immobile apres %d reveil(s), pose en piste demandee',a.name,r.kicks),i)
     end
     local base=t.junction>=0 and t.junction or a.splineValid and a.spline or -1
     local target=base>=0 and rescueFree(frame,(base+K.redRescueAhead/length)%1,i) or -1
     if target>=0 and seen(frame,target,length) then target=-1 end
     if target>=0 and not t.placeGranted then
      t.placeGranted=true
      r.target=target; r.wrote=true
      cmd.place=target; cmd.placeFor='rescue'..i..'.'..r.serial; cmd.placeKmh=K.redRescueKmh
     end
     if now-r.placeSince>=K.redRescueMax then
      st.retirePending='toujours bloquee apres la reprise'; r.phase='done'
      note(t,'WARN',string.format('sortie des stands: %s jamais posee en piste en %.0f s (%s), abandon',a.name,now-r.placeSince,r.target>=0 and 'pose jamais vue' or 'aucun point libre hors de la vue du joueur'),i)
     end
    end
   end
  end
 end
end
-- Voiture i surveillée par le secours de la sortie après un drapeau rouge à cette image (src/engine.lua, M.towBack).
function M.rescuing(t,i) local r=t.rescue[i]; return r~=nil and r.active==true end
-- 2.0.8-test2h18 (décision du pilote du 7 décembre, « La reposer au bord de la piste ») : IA intacte arrêtée hors piste, en
-- essai de redémarrage (c.rejoining), toujours immobile K.rejoinPlaceWait s après son K.rejoinPlaceTries-ième essai :
-- reposée en piste K.rejoinPlaceAhead m plus loin que sa hauteur (src/applier.lua : alignée sur la trajectoire, élan de
-- K.rejoinPlaceKmh km/h), seulement quand personne n'arrive derrière (même règle que le redémarrage), à un point libre
-- (rescueFree) et hors de la vue du joueur ; une ligne à la demande, une quand elle est vue en piste. Jamais une IA
-- cassée, en piste, aux stands, sous drapeau rouge ; sans déplacement de CSP : rien (essais et dépannage comme avant).
function M.rejoinPlace(t,frame,commands,p,now)
 -- 2.0.8-test2h19 (relecture adversariale du 7 décembre) : jamais sous neutralisation (constat 3) ; une seule pose par
 -- image (constat 2) ; demande périmée oubliée (constat 5) ; jamais au-delà de la ligne (constat 8) ; pose vue : incident
 -- remis à zéro même sans saut vu par l'instantané (constat 1) ; jeton construit une fois (constat 9).
 if not K.rejoinPlace or t.positionCap~=true or t.red then return end
 local length=frame.length
 if length<=0 then return end
 for i=1,frame.count do
  local c=t.cars[i]; local a=frame.cars[i]
  if c.placeAsked and (not a.valid or a.pit or now-c.placeAsked>K.rejoinPlaceMax+K.rejoinGap) then c.placeAsked=nil; c.placeTarget=nil; c.placeToken=nil end
  -- Pose vue : voiture lue à plus de K.placeMoved m de l'endroit de la demande, près du point visé (jamais là où elle était).
  if c.placeAsked and a.valid and not a.pit and a.splineValid and c.placeTarget and c.placeX and (a.x-c.placeX)^2+(a.z-c.placeZ)^2>K.placeMoved*K.placeMoved
   and math.abs(U.spline(a.spline-c.placeTarget))*length<=K.rejoinPlaceAhead then
   note(t,'INFO',string.format('IA accidentee: %s reposee en piste a %.0f m, %.0f s apres la demande (tours %d avant, %d apres)',a.name,a.spline*length,now-c.placeAsked,c.placeLap or -1,a.lap or -1),i)
   local done=c.rejoinId
   clearCar(c); c.clearedAt=-math.huge
   c.placeAsked=nil; c.placeTarget=nil; c.placeToken=nil; c.placeDone=done
  elseif not t.neutral and not t.placeGranted and c.rejoining and c.placeDone~=c.rejoinId and (c.rejoinTries or 0)>=K.rejoinPlaceTries and a.valid and a.control and not a.player and not a.pit and not a.finished and not a.safetyCar
   -- 2.0.8-test2h21 (courses du pilote du 7 décembre, quatre circuits : huit IA arrêtées à 6-21 m de la trajectoire sur un
   -- dégagement lu « en piste » par AC, jamais reposées, dépannées après 3 essais) : aussi une IA lue en piste mais arrêtée
   -- à K.rejoinPlaceLat m ou plus de la trajectoire.
   -- 2.0.8-test2h22 : sur la trajectoire aussi (K.trackClear), fenêtre ouverte K.trackClearPlace s après l'essai ; jamais une
   -- IA assez abîmée pour être rappelée aux stands (K.placeNoDamage : reposée, elle se traînait 20 s avant son dépannage).
   and (a.offtrack or K.trackClear and t.raceNow==true or (lineOffset(a) or 0)>=K.rejoinPlaceLat) and a.splineValid and (a.kmh or 0)<K.redStopSpeed and not brokenReason(a)
   and not (K.placeNoDamage and ((a.damageSuspension or 0)>=K.slowPitSuspension*K.placeDamageShare or (a.damageBody or 0)>=K.slowPitBody*K.placeDamageShare))
   and now>=c.rejoinNext-K.rejoinGap+((a.offtrack or (lineOffset(a) or 0)>=K.rejoinPlaceLat) and K.rejoinPlaceWait or K.trackClearPlace)
   and (not c.placeAsked or now-c.placeAsked<K.rejoinPlaceMax) then
   if not traffic(frame,i,p,t.hotspotPause==true,t) then
    local target=rescueFree(frame,(a.spline+K.rejoinPlaceAhead/length)%1,i)
    if target>=0 and target>a.spline and not seen(frame,target,length) and not seen(frame,a.spline,length) then
     if not c.placeAsked then
      c.placeAsked=now; c.placeId=c.rejoinId; c.placeLap=a.lap or -1; c.placeToken='rejoin'..i..'.'..c.rejoinId; c.placeX=a.x; c.placeZ=a.z
      note(t,'INFO',string.format('IA accidentee: %s immobile hors piste apres %d essai(s), repose en piste demandee',a.name,c.rejoinTries),i)
     end
     c.placeTarget=target; t.placeGranted=true
     local cmd=commands[i]; cmd.place=target; cmd.placeFor=c.placeToken; cmd.placeKmh=K.rejoinPlaceKmh
    end
   end
  end
 end
end
return M
