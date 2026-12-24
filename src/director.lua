local U=require('src/util')
local Progress=require('src/raceprogress')
local C=require('src/config')
local P=require('src/perception')
local Persona=require('src/persona')
local Classes=require('src/classes')
local Zones=require('src/zones')
local Incidents=require('src/incidents')
local RaceStats=require('src/racestats') -- 2.0.8-test2h23 : fins de tentative comptées par zone (journal seulement)
local Penalties=require('src/penalties')
local Flash=require('src/flash')
local Delta=require('src/delta')
local Strategy=require('src/strategy')
local FirstLap=require('src/firstlap')
local Quali=require('src/quali')
local Rear=require('src/rear')
local Priority=require('src/priority')
local Nuance=require('src/nuance')
local Snapshot=require('src/snapshot') -- Beta 1.64, lot 1 : sens du virage devant (duel au virage)
local K=C.K
local abs,min,max=math.abs,math.min,math.max
local M={}
local yieldStates={YIELD_IN=true,YIELD_HOLD=true,YIELD_OUT=true}
local passStates={OVT_ARM=true,OVT_IN=true,OVT_HOLD=true,OVT_OUT=true}
-- 2.0.9.1 : états où la place latérale est tenue (M.boundHeld) : cession engagée ou tenue, défense ; jamais le retour d'une
-- cession (YIELD_OUT : une nouvelle cession s'y décide avec la place du moment).
local heldStates={YIELD_IN=true,YIELD_HOLD=true,DEFEND=true}
-- 2.2.0 : IA anormalement lente mais saine et qui roule (src/engine.lua : s.abnormal) : au moins la vitesse où un
-- évitement prend fin (vitesse d'obstacle + K.avoidClearMargin), ni arrêtée, ni en glissade, ni accidentée, ni en
-- difficulté, ni abîmée au point d'appeler la dépanneuse (mêmes seuils que src/engine.lua).
-- Champ du module et non locale : director.M.step capture déjà M ; une locale de plus le portait à 56 variables
-- partagées (limite de LuaJIT 60, marge gardée à 55, LUAJIT_LIMITS_MARGIN_162Y).
function M.slowMover(e,p,o,j)
 local c=e.incidents.cars[j]
 return K.slowMoverPass and not Incidents.brokenReason(o) and o.kmh>=p.obstacleSpeedKmh+K.avoidClearMargin and (o.stopped or 0)<K.obstacleTime and (o.slip or 0)<=K.slipDegrees
  and not (c and (c.incident or c.trouble or (c.spin or 0)>=K.spinTime))
  and (o.damageSuspension or 0)<K.slowPitSuspension2 and (o.damageBody or 0)<K.slowPitBody2
end
-- 2.0.9 (relecture) : agressivité réglée (%) vers la valeur native : jusqu'à 100 % : pct/100 × K.maxAggression ; de 100 à
-- 105 % : linéaire jusqu'à K.aggrCeil (105 % = maximum d'AC).
local function aggrNative(pct)
 pct=tonumber(pct) or 0
 if pct<=100 then return pct/100*K.maxAggression end
 return K.maxAggression+(K.aggrCeil-K.maxAggression)*math.min(1,(pct-100)/5)
end
M.aggrNative=aggrNative
function M.newState()
 local s={state='IDLE',reason='init',since=0,target=0,targetSide=0,offset=0,velocity=0,filtered=0,base=0,
  persona={},zone={noYield=false,noOvertake=false,maxOffset=1},pace={},paceCount=0,paceMean=0,paceRatio=0,paceRatioCount=0,freePace=0,class=2,classified=false,classCandidate=0,classCycles=0,
  manualClass=false,stint=0,stintStart=0,pitBefore=false,pitExitUntil=0,pitCautionUntil=0,pitGuardUntil=0,
  confirm=0,confirmLost=0,pendingAt=0,pendingUntil=0,pendingTarget=0,pressure=0,pressureLost=0,pressureTarget=0,passConfirm=0,passCandidate=0,passLost=0,targetLost=0,
  holdUntil=0,postPass=false,yieldStart=0,linger=0,ignoreTarget=0,ignoreUntil=0,stuck=0,blocked=0,passBlocked=0,abortSlow=0,clear=0,restUntil=0,
  followers={},followerSlow={},multiLeader=false,yieldDetection=0,yieldMargin=0,blockedYield=0,obstacleSlow=0,obstacleIdentity='',newDirectionLimit=false,
  nextPerception=0,defendUntil=0,defendCooldown=0,defendAttacker=0,defendLap=-1,defendUsed=false,
  calmUntil=0,speedWindow=0,speedWindowStart=0,lastContact=0,
  lapseAt=0,lapseUntil=0,lapseCount=0,radarBrake=0,startCare=0,radarLogAt=-math.huge,blueWait=0,blueYieldLogged=false,blueWaitLogged=false,slipTime=0,errorCount=0,errorUntil=0,excluded=false,
  direction=0,lastDirectionAt=-math.huge,directions={},directionStates={},directionSides={},directionIntended={},limitState='',limitSide=0,directionCount=0,directionHead=0,driveUntil=0,returning=false,trafficLimit=K.unlimitedSpeed,trafficGap=math.huge,trafficTarget=0,
  playerGap=math.huge,playerSa=0,lappedByPlayer=false,bluePending=false,gap=math.huge,sa=0,ttc=math.huge,spinHold=false,trafficReference=0,trafficApplied=false,
  alongside=false,passAlongside=false,aborts=0,previousIdentity='',fatigue=1,yellow=false,aiFlashAt=-math.huge,overtakeArmed=false,overtakeSpline=-1,yieldClass=false,bop=0,
  hazardRel={index=0,long=0,lat=0,gap=0,sa=0,ttc=math.huge,same=false,alongside=false},
  scanRel={index=0,long=0,lat=0,gap=0,sa=0,ttc=math.huge,same=false,alongside=false},avoidClear=0,invited=0,avoidSide=0,passStall=0,holdStall=0,holdLong=math.huge,
  lane=0,laneActive=false,laneLatched=false,laneSeen=-math.huge,laneMeters=0,laneAt=0,laneLogged=false,passedByPlayerAt=-math.huge,playerBehind=false,inviteWait=0,inviteLogged=false,appBrake=0,baseCaution=1,baseAggression=0,maneuverAt=-math.huge,passStartAt=-math.huge,passMinGap=0,passName='',closeFront=0,closeMeters=0,lastPassTarget=0,lastPassAt=-math.huge,lastPassEndAt=-math.huge,frontWas=0}
 for j=1,K.paceBins do s.pace[j]=0 end
 -- Beta 1.41 : IA anormalement lente (moteur), dépassements ignorés après un échec, cession perdue, vitesse de pointe
 -- réduite pour laisser passer.
 s.abnormal=false; s.abnormalFor=0; s.abnormalCalm=0; s.slowPitSent=false; s.longRatio=1; s.longRatioTime=0
 s.passIgnore=0; s.passIgnoreUntil=0; s.passIgnoreCount=0; s.passReopened=nil; s.followerStall={}; s.yieldPassed=false; s.yieldOrdinary=false; s.yieldStalled=false; s.yieldCap=nil; s.yieldCapNow=nil
 -- Relecture : suiveur que l'IA n'attend plus (cession perdue, échec « cible plus rapide ») ; jamais un drapeau bleu ni
 -- une classe. Demande d'arrêt d'une IA lente et endommagée (course).
 s.yieldIgnore=0; s.yieldIgnoreUntil=0; s.slowPitAsked=false; s.slowPitDone=false
 -- Beta 1.55 : progrès d'une tentative, cession refusée, appels de phares suspendus (voir le bloc k155 de config.lua).
 s.passProgRef=0; s.passProgTime=0; s.noAdvFor=0; s.noAdvAt=0; s.yieldFlashBy=0
 s.flashFailTarget=0; s.flashFailCount=0; s.flashFailAt=0; s.flashMute=0; s.flashMuteUntil=0; s.flashHoldTarget=0; s.flashHoldUntil=0
 -- Beta 1.42 AERO : aspiration cassée (une manœuvre par ligne droite, attentes en secondes restantes : rien à recaler),
 -- air sale (0 à 1) et urgence des derniers tours (0 à 1).
 s.towing=false; s.towDone=false; s.towWait=0; s.towPair=0; s.towPairWait=0; s.dirty=0; s.dirtyBefore=false; s.dirtyLogWait=0; s.urgency=0
 for j=1,K.directionLimit do s.directions[j]=-math.huge; s.directionStates[j]=''; s.directionSides[j]=0 end
 for j=1,K.maxCars do s.followers[j]=false; s.followerSlow[j]=0; s.followerStall[j]=0 end
 return s
end
function M.reset(s,now,keepOffset,preserveErrors)
 if passStates[s.state] then s.lastPassEndAt=now end -- 2.0.8 (relecture) : tentative coupée par une remise à zéro, fin datée
 s.followClass=nil; s.classLane=nil; s.crawling=false; s.gearCrawlFor=0
 s.state='IDLE'; s.reason='reset'; s.since=now; s.target=0; s.targetSide=0; s.confirm=0; s.confirmLost=0
 s.straightFor=0 -- 2.0.8 (relecture de la test2h7, point 5) : ligne droite comptée de nouveau après une remise à zéro
 s.pendingAt=0; s.pendingUntil=0; s.pendingTarget=0; s.pressure=0; s.pressureLost=0; s.pressureTarget=0
 s.cornerGiveUntil=0; s.cornerEntryAt=0; s.cornerLift=1; s.cornerGiveTo=0; s.cornerGaveTo=0; s.cornerPhase=false; s.cornerOut=0; s.passBrakeFree=false; s.yieldQueueFor=0
 s.holdUntil=0; s.linger=0; s.stuck=0; s.blocked=0; s.passBlocked=0; s.invited=0; s.passStall=0; s.abortSlow=0; s.clear=0; s.passAlongside=false
 s.calmUntil=0; s.spinHold=false; s.postPass=false; s.alongside=false; s.velocity=0; s.filtered=keepOffset and s.offset or 0
 for j=1,K.maxCars do s.followers[j]=false; s.followerSlow[j]=0; s.followerStall[j]=0 end
 if not preserveErrors then s.errorUntil=0; s.excluded=false; s.errorCount=0 end
 s.direction=0; s.directionCount=0; s.directionHead=0; s.driveUntil=0; s.returning=keepOffset==true
 s.passConfirm=0; s.passCandidate=0; s.passLost=0; s.targetLost=0; s.holdStall=0; s.holdLong=math.huge
 s.lastDirectionAt=-math.huge; for j=1,K.directionLimit do s.directions[j]=-math.huge end
 s.defendUntil=0; s.defendCooldown=0; s.defendAttacker=0; s.defendLap=-1; s.defendUsed=false
 -- Beta 1.60 : engagement de l'aide au dépassement et conscience de l'arrière oubliés avec la manœuvre.
 s.committed=0; s.commitSide=0; s.aidLogged=0; s.rearLeftUntil=nil; s.rearRightUntil=nil; s.defendLate=false
 s.ignoreTarget=0; s.ignoreUntil=0; s.lapseUntil=0; s.bluePending=false; s.yieldBlue=false; s.yieldQuali=false; s.yieldLine=false; s.urgent=false; s.blueFull=false; s.edgeSide=0; s.edgePin=false
 s.passIgnore=0; s.passIgnoreUntil=0; s.passIgnoreCount=0; s.passReopened=nil; s.yieldPassed=false; s.yieldCap=nil; s.yieldCapNow=nil; s.yieldIgnore=0; s.yieldIgnoreUntil=0
 s.passProgRef=0; s.passProgTime=0; s.noAdvFor=0; s.noAdvAt=0; s.yieldFlashBy=0
 s.flashFailTarget=0; s.flashFailCount=0; s.flashFailAt=0; s.flashMute=0; s.flashMuteUntil=0; s.flashHoldTarget=0; s.flashHoldUntil=0
 s.blockedYield=0; s.radarBrake=0; s.speedWindowStart=now; s.speedWindow=0
 s.trafficReference=0; s.trafficApplied=false; s.yellow=false; s.paceLeader=nil; s.overtakeArmed=false; s.overtakeSpline=-1; s.yieldClass=false; s.boostUntil=nil
 if not keepOffset then s.offset=0 end
 s.lane=0; s.laneActive=false; s.laneLatched=false; s.laneMeters=0; s.laneLogged=false; s.filesOn=false; s.filesDone=false; s.filesArmed=false
 s.coldInside=false; s.coldInsideAt=nil; s.coldInsideLimit=nil; s.coldInsideSince=nil; s.coldInsideSpent=false -- 2.0.8.1 : lever avant au premier tour
 -- Beta 1.52 : refus comptés (tours lancés, premier tour attentif) oubliés.
 s.qualiHeldFor=nil; s.flPassHeldFor=nil; s.flAvoidSeen=nil
 -- 2.0.6 s (passe 16) : intérieur du virage relu après une remise à zéro (jamais un côté périmé).
 s.insideFor=nil; s.insideAt=nil; s.insideSide=0; s.insideAhead=nil; s.insideUsed=false
 -- 2.0.5 d (relecture) : lever de pied franc et son prolongement oubliés avec la manœuvre, ainsi que les relevés d'un
 -- dépassement ou d'une cession interrompus (téléportation, sortie des stands, changement de session).
 s.frankLift=false; s.frankBeside=0; s.frankStuck=0
 s.passStartAt=-math.huge; s.pWant=nil; s.pPeak=nil; s.pBound=nil; s.pPeakM=nil; s.frankFor=nil; s.frankAt=nil; s.yWant=nil; s.yPeak=nil; s.yBound=nil; s.yPeakM=nil
 s.towing=false; s.towDone=false; s.dirty=0; s.dirtyBefore=false; s.urgency=0
 -- Relecture du 14 décembre : états de la 2.0.9.1 oubliés avec la manœuvre (courbe rapide, côté tenu, place tenue, cible
 -- qui a cédé).
 s.passCornerOn=false; s.passCornerNew=false; s.passCornerOffAt=nil; s.passCornerSpot=nil; s.passCornerSpotD=nil; s.passCornerFast=nil; s.sideMemo=0; s.sideMemoUntil=nil; s.sideHeldAt=nil; s.sideHeldArm=nil
 s.wbHeldR=nil; s.wbSinceR=nil; s.wbAtR=nil; s.wbHeldL=nil; s.wbSinceL=nil; s.wbAtL=nil; s.passYielded=false; s.passIgnoreSlow=false
end
function M.configure(s,g,profile,p,now)
 Persona.refresh(s,g.seed,s.slot or 0,profile,p,now)
end
-- Beta 1.41 : toutes les raisons d'une fin de tentative en clair (« guard » et « yield » restaient en anglais).
local passEnd={clear='reussi',chain='reussi, enchaine',abort_slow='cible plus rapide',abort_blocked='cote ferme',abort_stall='sans rapprochement',abort_follower='suiveur rapide',
 target_lost='cible perdue',target_pit='cible aux stands',abort_yellow='drapeau jaune',hold_limit='cote a cote sans progres',direction_limit='plafond anti-zigzag',
 guard='rendue a AC (stands, hors piste ou hors commande)',yield='cede a son suiveur',obstacle='evitement d un obstacle',contact='contact, reprise au calme',spun='tete-a-queue',
 abort_noprogress='sans progres',abort_timeout='tentative trop longue',corner_priority='priorite au virage (nez derriere)',
 fl_half='moitie du decalage avant le freinage (premier tour)'} -- 2.0.6 q (étude 14)
-- Beta 1.60 : raisons de fin d'une cession dites au journal (ligne « cession finie »).
-- 2.0.6 (passe 25b) : test qui a perdu le suiveur, dit dans la ligne « cession finie » (s.lostWhy).
local lostWhyText={absent='suiveur perdu (absent de la perception)',far='suiveur perdu (au-dela de la detection)',slow='suiveur perdu (ne se rapproche plus)',stalled='suiveur perdu (bloque derriere)'}
local yieldEnd={passed='suiveur passe',lost='suiveur perdu',hold_limit='duree maximale',yellow='drapeau jaune',guard='rendue a AC (stands, hors piste ou hors commande)',
 obstacle='evitement d un obstacle',contact='contact, reprise au calme',spun='tete-a-queue',direction_limit='plafond anti-zigzag'}
-- Beta 1.55 : cession sur l'appel de phares de l'IA f finie sans passage : comptée pour f ; à K.flashFailLimit (compte
-- oublié après K.flashFailForget s), plus d'appel de f vers cette voiture pendant K.flashMuteTime s, noté une fois.
-- Beta 1.60 (lot 3) : tour de la voiture i pendant les tours lancés (journal des cessions) ; '' hors essais et
-- qualifications.
local function lapTag(e,i)
 local q=e.quali
 if not (q and q.active and i and i>0) then return '' end
 if q.push[i] then return 'tour lance' end
 local why=q.cars[i].why
 return why~='' and why or 'pas lance'
end
local function flashFailed(e,s,now)
 local f=e.states[s.yieldFlashBy]
 if not f then return end
 if f.flashFailTarget~=s.slot or now>f.flashFailAt+K.flashFailForget then f.flashFailTarget=s.slot; f.flashFailCount=0 end
 f.flashFailCount=f.flashFailCount+1; f.flashFailAt=now
 if f.flashFailCount>=K.flashFailLimit then
  local count=f.flashFailCount
  f.flashMute=s.slot; f.flashMuteUntil=now+K.flashMuteTime; f.flashFailCount=0
  if e.stats then e.stats.flashMuted=(e.stats.flashMuted or 0)+1 end
  local cars=e.frame and e.frame.cars
  U.log(e.log,now,'INFO',string.format('appels de phares suspendus: %s -> %s apres %d cessions sans passage, plus d appel pendant %.0f s',
   cars and cars[f.slot] and cars[f.slot].name or '?',cars and cars[s.slot] and cars[s.slot].name or '?',count,K.flashMuteTime),f.slot)
 end
end
-- Fin d'une tentative de dépassement au journal, avec sa raison (Beta 1.52 : aussi à l'enchaînement sur la voiture
-- suivante, qui ne quitte pas les états de passage).
-- Beta 1.62 (relecture 162v, point 5) : raisons de fin de tentative déjà comptées dans le résumé (réussies ou annulées) ;
-- toute autre fin (cession, obstacle, contact, garde, plafond anti-zigzag, départ, remise à zéro) va dans pass_other,
-- pour que tentés = réussis + annulés sur la minute (hors tentatives à cheval sur deux minutes).
local passCounted={clear=true,chain=true,abort_blocked=true,abort_slow=true,abort_stall=true,abort_follower=true,target_lost=true,target_pit=true,abort_yellow=true,abort_noprogress=true,abort_timeout=true,corner_priority=true,hold_limit=true}
local function passFinished(e,s,reason,now)
 if U.finite(s.passStartAt) then
  if not passCounted[reason] and e.stats then e.stats.pass_other=(e.stats.pass_other or 0)+1 end
  if reason=='clear' or reason=='chain' then e.passDone=s.slot end -- Beta 1.61 : lu puis effacé par le moteur (src/zonelearn.lua)
  local car=e.frame and e.frame.cars[s.slot]
  if e.raceStats then RaceStats.attempt(e.raceStats,car and car.spline or 0,reason) end
  -- Beta 1.60 : décalage voulu, atteint et permis par la largeur de piste pendant la tentative (preuve en jeu de la
  -- borne par côté de M.reachable), quand la tentative a demandé un décalage.
  -- Journal du Hungaroring (11 novembre) : « permis » était la plus petite borne de toute la tentative, relevée à un
  -- autre instant que « atteint », avec les largeurs de cet instant-là : illisible. La ligne dit maintenant le plus
  -- grand décalage atteint, en mètres, son côté, et à part la borne la plus basse rencontrée.
  local detail=s.pWant and string.format(' ; decalage voulu %.2f, atteint %.2f soit %.1f m vers la %s, borne la plus basse %.2f',s.pWant,s.pPeak or 0,s.pPeakM or 0,s.pPeakRight and 'droite' or 'gauche',s.pBound or 0) or ''
  U.log(e.log,now,'INFO',string.format('depassement fini: %s -> %s : %s apres %.1f s (ecart mini %.0f m%s)',car and car.name or '?',s.passName,passEnd[reason] or reason,now-s.passStartAt,s.passMinGap,detail),s.slot)
 end
 s.pWant=nil; s.pPeak=nil; s.pBound=nil; s.pPeakM=nil
 s.frankFor=nil; s.frankAt=nil
 s.passStartAt=-math.huge
end
local function transition(e,s,state,reason,now)
 if s.state==state then return end
 -- Affinage 1.62 : recherche de l'aspiration seulement en conduite libre et en attente de déboîtement.
 if state~='DRIVE' and state~='OVT_ARM' then s.seekFront=0; s.seekAt=nil end
 -- Beta 1.31 : fin d'une tentative de dépassement de l'app (sortie des états de passage), avec sa raison.
 if passStates[s.state] and s.state~='OVT_OUT' and not passStates[state] or state=='OVT_OUT' and passStates[s.state] and s.state~='OVT_OUT' then
  passFinished(e,s,reason,now)
 end
 -- Beta 1.52 : fin d'une cession à une voiture lancée (sortie de YIELD_IN ou YIELD_HOLD, quelle qu'en soit la raison :
 -- passage, suiveur perdu, durée maximale, drapeau jaune, évitement, reprise au calme, garde) comptée une fois : passées
 -- et perdues font le total des cessions en tour lancé.
 if (s.state=='YIELD_IN' or s.state=='YIELD_HOLD') and state~='YIELD_IN' and state~='YIELD_HOLD' and s.yieldQuali and e.stats then
  local key=s.yieldPassed and 'qualiPassed' or 'qualiLost'; e.stats[key]=(e.stats[key] or 0)+1
 end
 -- Beta 1.52 : cession prioritaire (drapeau bleu, classe, tour lancé) oubliée à la sortie des états de cession : restée
 -- vraie, elle coupait l'urgence des derniers tours et l'aspiration cassée, annulait une place à rendre et bloquait
 -- l'attente réciproque jusqu'à la remise à zéro suivante.
 if yieldStates[s.state] and not yieldStates[state] then s.yieldBlue=false; s.yieldQuali=false; s.yieldClass=false end
 -- Beta 1.55 : fin d'une cession comptée par raison (résumé de la minute) ; cession sur l'appel de phares d'une IA finie
 -- sans passage : comptée pour elle (hors course).
 if (s.state=='YIELD_IN' or s.state=='YIELD_HOLD') and state~='YIELD_IN' and state~='YIELD_HOLD' then
  if e.stats then local key='yieldEnd_'..reason; e.stats.yieldEnd=(e.stats.yieldEnd or 0)+1; e.stats[key]=(e.stats[key] or 0)+1 end
  -- Beta 1.60 (qualifications à Silverstone du 11 novembre : le pilote voit les IA lever le pied sans quitter la
  -- trajectoire) : fin de chaque cession au journal, avec le décalage voulu, le plus grand décalage atteint, la plus
  -- petite borne permise par la largeur de piste pendant la cession et les largeurs à cet instant (preuve en jeu).
  if s.yieldLine then
   local cars=e.frame and e.frame.cars; local car=cars and cars[s.slot]; local other=cars and cars[s.target]
   U.log(e.log,now,'INFO',string.format('cession finie: %s -> %s : %s apres %.1f s (trajectoire tenue)',
    car and car.name or '?',other and other.name or '?',reason=='lost' and lostWhyText[s.lostWhy or ''] or yieldEnd[reason] or reason,now-(s.yieldStart or now)),s.slot)
   s.yWant=nil; s.yPeak=nil; s.yBound=nil; s.yPeakM=nil
  elseif s.yWant then
   local cars=e.frame and e.frame.cars; local car=cars and cars[s.slot]; local other=cars and cars[s.target]
   -- Largeurs et côté relevés à l'instant du plus grand décalage atteint ; borne la plus basse de la cession à part.
   U.log(e.log,now,'INFO',string.format('cession finie: %s -> %s : %s apres %.1f s (decalage voulu %.2f, atteint %.2f soit %.1f m vers la %s, piste alors %.1f m a gauche, %.1f m a droite ; borne la plus basse %.2f%s)',
    car and car.name or '?',other and other.name or '?',reason=='lost' and lostWhyText[s.lostWhy or ''] or yieldEnd[reason] or reason,now-(s.yieldStart or now),s.yWant,s.yPeak or 0,s.yPeakM or 0,s.yRightSide and 'droite' or 'gauche',s.yLeft or 0,s.yRight or 0,s.yBound or 0,
    s.yieldSwapped and ' ; cote regle sans place, autre cote pris' or ''),s.slot)
   s.yWant=nil; s.yPeak=nil; s.yBound=nil; s.yPeakM=nil
   -- Beta 1.60 (lot 3) : essais et qualifications, tours des deux voitures (qui était lancée, qui chauffait ses pneus).
   local tag=lapTag(e,s.slot)
   if tag~='' then U.log(e.log,now,'INFO',string.format('tours de la cession: %s (%s), suiveur %s (%s)',car and car.name or '?',tag,other and other.name or '?',lapTag(e,s.target)),s.slot) end
  end
  if s.yieldFlashBy>0 and not s.yieldPassed and e.profile~='C' then flashFailed(e,s,now) end
  s.yieldFlashBy=0
 end
 -- Beta 1.55 : hors course, tentative finie « suiveur rapide » ou « cède à son suiveur » : pas d'appel de phares vers
 -- sa cible pendant K.flashAfterAbort s (avant : l'IA, toujours retenue, rappelait au bout de 8 s).
 if passStates[s.state] and s.state~='OVT_OUT' and (reason=='abort_follower' or reason=='yield') and e.profile~='C' and s.lastPassTarget>0 then
  s.flashHoldTarget=s.lastPassTarget; s.flashHoldUntil=max(s.flashHoldUntil,now+K.flashAfterAbort)
  if e.stats then e.stats.flashHeld=(e.stats.flashHeld or 0)+1 end
 end
 -- 2.0.8 : fin d'une tentative de dépassement (vrai dépassement compté pour l'app jusqu'à K.realPassWindow s après).
 if passStates[s.state] and not passStates[state] then s.lastPassEndAt=now end
 -- Beta 1.54 : état quitté gardé pour le contexte d'un tête-à-queue (ce que faisait l'IA juste avant).
 s.prevState=s.state; s.prevReason=s.reason
 s.state=state; s.reason=reason; s.since=now
 local stats=e.stats; if stats then stats[reason]=(stats[reason] or 0)+1
  -- Relecture d'ensemble 1.62 : fins de dépassement par priorité au virage ou maintien trop long, comptées à part (les
  -- mêmes raisons servent aussi aux cessions et à la défense) pour que tentés = réussis + annulés dans le résumé.
  if state=='OVT_OUT' and passStates[s.prevState] and (reason=='hold_limit' or reason=='corner_priority') then stats['pass_'..reason]=(stats['pass_'..reason] or 0)+1 end
 end
 if e.runtimeG.debugLog then U.log(e.log,now,'DEBUG',state..':'..reason,s.slot) end
end
-- Classe plus rapide (numéro plus petit) : seulement entre deux voitures déjà classées.
M.transitionTest=transition -- relecture d'ensemble 1.62 : tests du décompte des fins de dépassement
local function faster(p,a,b) return p.multiClass and a.classified and b.classified and a.class<b.class end
-- 2.2.0 (cas Tastakrad, Daytona du 19 déc. 2026 : Hypercars retenues derrière les GT3 par la nuance, 153 attentes au
-- freinage, 280 lignes tenues, 76 retours sur la ligne avant une courbe rapide) : classe nettement plus rapide
-- (K.classBigGapPct d'allure, src/classes.lua) que la voiture devant elle ; une ligne de journal par paire et par
-- K.nuanceLogGap s.
local function classClear(e,p,fast,slow,a,other,i,now,yielder)
 if not faster(p,fast,slow) or not Classes.bigGap(e.classes,fast.class,slow.class) then return false end
 local key=yielder and 'classFreeYieldAt' or 'classFreeAt'
 local who=yielder and 'classFreeYieldFor' or 'classFreeFor'
 local s=yielder and slow or fast
 if s[who]~=other.slot or now>(s[key] or -math.huge)+K.nuanceLogGap then
  s[who]=other.slot; s[key]=now; e.stats.classFree=(e.stats.classFree or 0)+1
  local pct=Classes.gap(e.classes,fast.class,slow.class)
  U.log(e.log,now,'INFO',yielder and string.format('classe: %s s ecarte pour %s sans tenir sa ligne (classe plus rapide de %.0f %%)',a.name,other.name,pct)
   or string.format('classe: %s passe %s sans retenue (classe plus lente de %.0f %%)',a.name,other.name,pct),i)
 end
 return true
end
local function sideFree(row,side) return side<0 and not row.left or side>0 and not row.right end
-- 2.0.2 f : compteurs de la défense anticipée, créés au premier usage (bilan au journal).
local function coverDiag(e)
 local cd=e.coverDiag
 if not cd then cd={cand=0,band=0,turn0=0,roll=0,side=0,done=0,at=-math.huge}; e.coverDiag=cd end
 return cd
end
-- Allure libre apprise d'une voiture à l'endroit b (m/s) : la sienne, sinon celle de sa classe corrigée de son rythme
-- relatif (comme s.freePace) ; 0 inconnue. Jamais le maximum des deux (Delta.pace), qui rendrait deux voitures égales.
local function freeAt(e,s,b,p)
 local v=s.pace[b] or 0
 if v>0 then return v end
 local fleet=e.delta.fleet[p.multiClass and s.class or 1]
 if fleet and s.paceRatioCount>=K.paceRatioMin and (fleet[b] or 0)>0 then return fleet[b]*s.paceRatio end
 -- Beta 1.61 (bus des modificateurs, src/pacemap.lua) : allure gardée des sessions précédentes, dernier repli ; champ absent : neutre.
 if s.prior and (s.prior[b] or 0)>0 then return s.prior[b]*(s.priorRatio or 1) end
 return 0
end
M.freeAt=freeAt -- Beta 1.61 : allure libre connue à une place (tests, src/pacemap.lua)
-- Beta 1.41 (journées circuit du 3 novembre : 72 à 100 % des dépassements finis sur « cible plus rapide », la même paire
-- jusqu'à 16 fois de suite) : vraie avance de la voiture s sur la voiture o à l'endroit de a, allure libre plus rapide
-- d'au moins K.passFreeMargin ; nil si l'une des deux allures y est inconnue.
local function realAdvantage(e,s,o,a,p)
 local b=Delta.bin(a.spline,e.delta.bins)
 local mine,theirs=freeAt(e,s,b,p),freeAt(e,o,b,p)
 if mine<=0 or theirs<=0 then return nil end
 return mine>=theirs*(1+K.passFreeMargin)
end
-- Beta 1.59 (journées circuit du 10 novembre : 393 et 685 cessions refusées, des files derrière des voitures au même
-- rythme) : hors course, refus de céder seulement à un suiveur f nettement plus lent ici que la voiture s (allure libre
-- de plus de K.yieldRefuseKmh km/h sous la sienne) ; inconnue ou voisine : cession. En course, règle de la Beta 1.55.
local function yieldRefused(e,f,s,a,p,profile)
 if profile=='C' then return realAdvantage(e,f,s,a,p)==false end
 local b=Delta.bin(a.spline,e.delta.bins)
 local mine,theirs=freeAt(e,f,b,p),freeAt(e,s,b,p)
 if mine<=0 or theirs<=0 then return false end
 -- Beta 1.60 (même séance : 32 refus en 9 minutes entre voitures identiques, dont la plus rapide de la séance refusée
 -- par une voiture 1,5 s plus lente au tour) : l'allure apprise à un endroit est bruitée (trafic, trajectoire) ; un
 -- suiveur au rythme d'ensemble meilleur que le sien de K.yieldOverallMargin (rythme relatif à la classe, connu des deux) n'est
 -- jamais refusé tant qu'il n'est pas plus lent ici de plus de K.yieldRefuseOverallKmh km/h.
 if f.paceRatioCount>=K.paceRatioMin and s.paceRatioCount>=K.paceRatioMin and f.paceRatio>s.paceRatio*(1+K.yieldOverallMargin) and (theirs-mine)*3.6<=K.yieldRefuseOverallKmh then return false end
 return (theirs-mine)*3.6>K.yieldRefuseKmh
end
-- Beta 1.59 (journées circuit du 10 novembre : files derrière une voiture lente, les voitures 2 à n jamais en
-- dépassement) : voiture devant elle-même anormalement lente, ou dans la file d'une tête anormalement lente : chaîne
-- remontée sur au plus K.slowQueueLinks voitures, chacune à moins de K.slowFollowGap m de la suivante et pas plus lente
-- qu'elle de plus de K.slowLeadMargin km/h (file serrée qui roule à l'allure de sa tête).
local function queueSlow(e,frame,front)
 if not front then return false end
 local index=front.index
 for _=1,(e.run and e.run.tourist and max(K.slowQueueLinks,8) or K.slowQueueLinks) do
  if e.states[index].abnormal==true or e.states[index].crawling then return true end
  local r=e.perception.rows[index]; local ahead=r and r.front>0 and r.neighbors[r.front]
  if not ahead or ahead.long<=0 or ahead.gap>=K.slowFollowGap or frame.cars[ahead.index].kmh>frame.cars[index].kmh+K.slowLeadMargin then return false end
  index=ahead.index
 end
 return e.states[index].abnormal==true or e.states[index].crawling==true
end
-- Beta 1.44 : joueur nettement plus lent que l'allure libre de l'IA s ici (moins de K.playerSlowRatio fois elle ;
-- inconnue : seulement sous K.speedMinPass*K.playerCrawlRatio km/h, au pas). Jamais son allure apprise à lui : apprise à
-- chaque image en conduite libre, elle suit sa vitesse du moment quand il ralentit.
-- 2.0.2 h : sous jaune de zone seule, la voiture j est celle qu'il est permis de doubler (accidentee, hors piste, tout
-- juste repartie, en difficulte, aux stands) : le jaune ne retient pas son depassement (regle de course, aucune sanction).
local function yellowZoneOf(inc,i,yellow) return yellow==true and not inc.neutral and not inc.red and not (inc.restart and inc.cars[i] and inc.cars[i].restart) end
M.yellowZoneTest=yellowZoneOf
local function yellowPassOk(e,s,frame,j,p,now)
 return K.yellowPassIncident==true and s.yellowZone==true and j~=nil and j>0 and j<=frame.count and e.incidents.cars[j]~=nil
  and Penalties.passable(frame.cars[j],e.incidents.cars[j],p,now)
end
-- 2.0.2 h : voiture accidentee qui est repartie : roule au-dessus de la vitesse d'obstacle (plus la marge), sans glisser ni
-- tourner sur elle-meme, jamais immobile, jamais une IA anormalement lente.
local function rejoining(e,frame,j,p)
 local o=frame.cars[j]; local c=e.incidents.cars[j]
 return o~=nil and c~=nil and not (e.states[j] and e.states[j].abnormal) and o.kmh>=p.obstacleSpeedKmh+K.avoidClearMargin
  and (o.slip or 0)<=K.slipDegrees and (c.spin or 0)<K.spinTime and (o.stopped or 0)<K.obstacleTime
end
local function playerSlow(e,s,b,a,p)
 local mine=freeAt(e,s,Delta.bin(a.spline,e.delta.bins),p)
 if mine>0 then return b.speed<mine*K.playerSlowRatio end
 return b.kmh<K.speedMinPass*K.playerCrawlRatio
end
-- Beta 1.51 (qualifications) : IA i pas lancée (tour de sortie, refroidissement) derrière la voiture j lancée.
-- Beta 1.52 : garde commune au déclenchement du dépassement, à son enchaînement et à l'appel de phares.
local function qualiGuard(e,i,j) return e.quali and e.quali.active and not e.quali.push[i] and e.quali.push[j] end
-- Beta 1.60 (lot 3, passage franc) : la voiture j cède à la voiture i (hors course, ou drapeau bleu, classe, tour lancé)
-- et a vraiment quitté la trajectoire : décalage d'au moins K.frankOffM m (dans l'échelle du côté pris), ou, largeurs
-- inconnues, K.frankClear m de jeu latéral entre les deux voitures (rel : voisin j vu de i).
local function frankYield(e,frame,i,j,profile,g,rel)
 local ts=e.states[j]
 if not ts or not (ts.state=='YIELD_IN' or ts.state=='YIELD_HOLD') or not (ts.followers and ts.followers[i]) then return false end
 if profile=='C' and not ts.yieldBlue then return false end
 local a,b=frame.cars[i],frame.cars[j]
 if ts.yieldLine then
  -- Beta 1.62 (journée circuit, décision 1) : la cible garde sa ligne et lève le pied : franc dès qu'elle cède, si
  -- l'attaquant a la place de passer à côté d'elle (bord à K.reachEdgeMargin m), marge K.jPassMargin m en plus en
  -- journée circuit ; largeurs inconnues : franc.
  -- Relecture 1.62 (M2) : la place se juge au-delà de la cible (elle garde sa ligne : ses largeurs de part et d'autre),
  -- sur le côté qu'elle laisse le plus large, celui que passSide choisit.
  local room=max(b.leftWidth or 0,b.rightWidth or 0)
  if room<=0 then return true end
  return room-b.width*0.5-K.reachEdgeMargin>=a.width+K.frankClear+(profile=='J' and K.jPassMargin or 0)
 end
 local w=ts.offset*g.offsetSign>0 and (b.rightWidth or 0) or (b.leftWidth or 0)
 if w>0 then
  -- Relecture du lot 3 (S9) : franc seulement si le passage existe : décalage de la cible (m) plus la place de
  -- l'attaquant de l'autre côté (bord à K.reachEdgeMargin m) au moins égaux aux deux demi-largeurs plus K.frankClear m ;
  -- sinon les règles ordinaires (abandons permis). Largeurs de l'attaquant inconnues : comme avant.
  local off=abs(ts.offset-(ts.base or 0))*w
  if off<K.frankOffM then return false end
  local mine=ts.offset*g.offsetSign>0 and (a.leftWidth or 0) or (a.rightWidth or 0)
  if mine>0 and off+max(0,mine-a.width*0.5-K.reachEdgeMargin)<(a.width+b.width)*0.5+K.frankClear then return false end
  return true
 end
 return rel~=nil and abs(rel.lat)>=(a.width+b.width)*0.5+K.frankClear
end
-- Beta 1.62 (règles par session, audit du 11 novembre) : « ligne droite » jugée sur la rotation ET sur l'accélération
-- latérale |lacet|·v (K.cornerLatRef m/s² pour 1) : une courbe rapide (0,7 g à 250 km/h) n'est plus une ligne droite.
-- Toutes les gardes « en ligne droite / pas en virage » lisent a.corner, calculé ici une fois par image.
function M.cornerness(yaw,speed,ref)
 local y=abs(yaw or 0)
 return U.clamp(min(1-y/ref,1-y*max(speed or 0,0)/K.cornerLatRef),0,1)
end
-- Beta 1.62 : journée circuit (décision 1 du pilote) : avec yieldSide « line », la voiture qui cède garde sa ligne et
-- lève le pied ; c'est le plus rapide qui se décale. Gardes de dépassement de la course en journée circuit aussi
-- (dépasser seulement en ligne droite).
local function straightRules(profile) return profile=='C' or profile=='J' end
-- 2.1.0 (garde LuaJIT, 60 upvalues au plus) : appelée par M.step comme champ de M.
M.straightRulesOf=straightRules
M.frankYieldTest=function(e,frame,i,j,profile,g,rel) return frankYield(e,frame,i,j,profile,g,rel) end -- Beta 1.62 : tests
-- Beta 1.47 : premier tour attentif : dépassement retenu hors vraie ligne droite, au freinage (le sien, celui de la
-- cible, ou un point de freinage proche) ou sans vraie avance. Beta 1.52 : commun au déclenchement et à l'enchaînement.
local function firstLapHeld(_s,a,_other,_otherState,_ownBrake,potential,advantage)
 -- Premier tour 1.63 : plus de retenue propre au premier tour au freinage ni à l'approche d'un point de freinage (« s'il y
 -- a de la place, ils doivent se doubler, même au premier virage ») : les règles ordinaires du dépassement décident.
 return a.corner<K.firstLapPassCorner or potential<advantage*K.firstLapPassMargin
end
-- Invitation : en course, les deux voitures en ligne droite (rayon K.inviteCurve), comme avant ; hors course
-- (Beta 1.44), courbe douce permise (au plus K.inviteLatAccel m/s² de part et d'autre), l'écart latéral moins celui que
-- la courbure seule donne à cette distance (k·d²/2) devant valoir K.inviteLat.
local function inviteGeometry(profile,a,b,rel)
 if straightRules(profile) then return abs(a.yawRate)<=K.inviteCurve*a.speed and abs(b.yawRate)<=K.inviteCurve*b.speed end
 if abs(a.yawRate)*a.speed>K.inviteLatAccel or abs(b.yawRate)*b.speed>K.inviteLatAccel then return false end
 local k=abs(a.yawRate)/max(a.speed,1)
 return abs(rel.lat)-k*rel.long*rel.long*0.5>=K.inviteLat
end
-- Côté de l'interface, convention SDK (+1 = droite), converti dans le repère latéral interne calibré.
local function userSide(side,g) return g.offsetSign<0 and -side or side end
local function fixedSide(value,fallback,g) return userSide(value=='left' and -1 or value=='right' and 1 or fallback,g) end
-- Beta 1.60 (relecture de la borne par côté) : le côté réglé est une préférence. Place (m) vers le côté interne
-- side : gauche ou droite réelles selon le signe écrit (side × offsetSign), src M.room plus bas ; largeurs inconnues :
-- nil (rien ne change). Cession : côté réglé sans K.sideMinRoom m de décalage permis alors que l'autre en a et est
-- libre : l'autre côté (une cession qui ne peut pas bouger est pire) ; « auto » : côté qui a de la place d'abord.
local sideRoom
-- Relecture du lot 3 (S7) : jamais d'échange de côté vers un suiveur déjà décalé de ce côté-là (au moins
-- K.sideFollowerLat m ; « auto » s'écarte du suiveur : côté -1 pour un suiveur à lat<0).
local function towards(rel,side) return rel~=nil and abs(rel.lat)>=K.sideFollowerLat and side==(rel.lat<0 and 1 or -1) end
-- 2.0.6 (passe 25b, course du 28 novembre : retour vers la trajectoire en travers d'une voiture 24 m derrière qui arrivait à
-- 70-90 km/h de plus) : voiture derrière qui se rapproche (au moins K.rearMinSa km/h) et sera là dans K.yieldPathTime s,
-- du côté où va la voiture (même repère que towards) et à moins de la distance à parcourir (décalage, largeur de ce côté
-- comme M.room) plus K.yieldPathMargin m : rend cette voisine, sinon nil.
local function yieldPathBlocked(s,a,row,g,desired)
 local move=desired-s.offset
 if abs(move)<K.centerEpsilon then return nil end
 local side=move>0 and 1 or -1
 local travel=abs(move)*((side*(g.offsetSign or 1)>0) and (a.rightWidth or 0) or (a.leftWidth or 0))
 for j=1,row.count do
  local r=row.neighbors[j]
  if r.long<0 and r.gap>=0 and r.sa>=K.rearMinSa and r.gap/(r.sa/3.6)<=K.yieldPathTime and (r.lat<0 and 1 or -1)==side and abs(r.lat)<=travel+K.yieldPathMargin then return r end
 end
 return nil
end
local function yieldSide(p,rel,ordinary,row,g,s,a)
 local value=ordinary and p.yieldSide or p.blueFlagSide
 -- 2.0.5 d (relecture) : « line » n'est pas un côté : une cession qui quitte la trajectoire avec ce réglage (classe plus
 -- rapide en journée circuit) prend le côté du drapeau bleu, au lieu du repli « droite ».
 if value=='line' then value=p.blueFlagSide end
 local room=s and a and sideRoom(s,a,p,g,1)~=nil
 if value~='auto' then
  local side=fixedSide(value,1,g)
  if room and sideRoom(s,a,p,g,side)<K.sideMinRoom and sideRoom(s,a,p,g,-side)>=K.sideMinRoom and sideFree(row,-side) and not towards(rel,-side) then return -side,true end
  return side
 end
 local preferred=rel and rel.lat<0 and -1 or 1
 if room and sideFree(row,preferred) and sideFree(row,-preferred) and sideRoom(s,a,p,g,preferred)<K.sideMinRoom and sideRoom(s,a,p,g,-preferred)>=K.sideMinRoom and not towards(rel,-preferred) then return -preferred,true end
 if sideFree(row,preferred) then return preferred end
 return -preferred
end
-- 2.0.9.1 (même journal : une IA à droite, au milieu, à gauche, puis cession à droite en 30 s devant le joueur ; décision
-- du pilote : « côté tenu 6 s ») : le côté de la dernière manœuvre (cession ou dépassement, M.noteSide) est gardé
-- K.sideHoldTime s : une nouvelle manœuvre qui choisirait l'autre côté garde le premier s'il est libre, s'il a la place
-- (K.sideMinRoom m, inconnue : gardé) et ne va pas vers la voiture qui arrive (rel). Jamais pour l'évitement ni la
-- récupération (pas appelés ici).
-- Relecture du 14 décembre : jamais vers une voiture devant déjà écartée de ce côté d'au moins K.nearLine m (front) ; le
-- côté tenu passe avant le côté réglé (cession, dépassement, drapeau bleu) : dit au journal, une ligne et un compte par
-- manœuvre, au départ réel de la manœuvre avec ce côté (M.sideKeptNote : la fonction est relue à chaque image d'une
-- décision, et la décision peut encore être refusée ou prendre un autre côté).
function M.heldSide(s,a,row,p,g,side,rel,now,front)
 local memo=s.sideMemo or 0
 if not K.sideHold or side==0 or memo==0 or side~=-memo or now>=(s.sideMemoUntil or -math.huge) or not sideFree(row,memo) or towards(rel,memo) then return side end
 if front~=nil and abs(front.lat)>=K.nearLine and memo==(front.lat<0 and 1 or -1) then return side end
 local room=sideRoom(s,a,p,g,memo)
 if room~=nil and room<K.sideMinRoom then return side end
 s.sideHeldAt=now; s.sideHeldSide=memo
 return memo
end
-- Manœuvre qui part (cession ou dépassement) du côté tenu à cette image : une ligne, un compte.
function M.sideKeptNote(e,s,a,now,side)
 if s.sideHeldAt~=now or side~=s.sideHeldSide then return end
 s.sideHeldAt=nil; s.sideKept=(s.sideKept or 0)+1
 U.log(e.log,now,'INFO',string.format('cote tenu: %s garde le cote de sa manoeuvre precedente',a.name or '?'),a.index and a.index+1 or -1)
end
-- Côté de la manœuvre en cours retenu (cession ou dépassement engagés), jusqu'à K.sideHoldTime s après sa fin.
-- 2.1.0 (coéquipiers, src/engine.lua M.teamsUpdate) : j est le coéquipier de i.
function M.isMate(e,i,j)
 return K.teams and (j or 0)>0 and e.teamMate~=nil and e.teamMate[i]==j
end
function M.noteSide(s,now)
 if K.sideHold and (yieldStates[s.state] or passStates[s.state] and s.state~='OVT_OUT') and (s.targetSide or 0)~=0 then s.sideMemo=s.targetSide; s.sideMemoUntil=now+K.sideHoldTime end
end
local function passSide(p,profile,s,front,row,other,g,a,inside)
 if p.tourist then return fixedSide('left',1,g) end
 -- Relecture d'ensemble 1.62 : « opposé » n'a de sens qu'avec un côté de cession fixe ; avec « auto » ou « line » (le
 -- côté de cession n'est pas connu d'avance), le dépassement suit la règle automatique au lieu de toujours passer à gauche.
 -- Affinage 1.62 (12 novembre : « si le joueur ralentit beaucoup sur le côté, l'IA reste derrière ») : voiture devant
 -- déjà écartée de la trajectoire d'au moins K.inviteLat m : le côté qu'elle a libéré, s'il est libre, avant le côté
 -- réglé (le côté réglé est alors pris par elle : règle de sécurité de la décision 6 du pilote) ; au banc, l'IA visait
 -- la gauche réglée où le joueur s'était rangé et le radar la freinait derrière lui.
 if abs(front.lat)>=K.inviteLat then local freed=front.lat>0 and 1 or -1; if sideFree(row,freed) then return freed end end
 if p.overtakeSide=='opposite' and (p.yieldSide=='left' or p.yieldSide=='right') then return -fixedSide(p.yieldSide,1,g) end
 if p.overtakeSide=='left' or p.overtakeSide=='right' then return fixedSide(p.overtakeSide,1,g) end
 local preferred=front.lat>0 and 1 or front.lat<0 and -1 or (other.yawRate~=0 and U.sign(other.yawRate) or s.persona.personalSide)
 -- 2.0.6 s (passe 16, lignes calculées par l'app) : en course, virage proche, cible presque sur la même ligne : l'intérieur
 -- du virage (director insideSide), pas le côté d'un écart de quelques centimètres ; côté occupé : l'autre, comme avant.
 -- 2.0.6 t (passe 17, relecture du tour 12) : cible déjà penchée vers l'intérieur d'au moins K.nearLine m : règle
 -- d'avant (jamais vers elle).
 if (inside or 0)*front.lat<=-K.nearLine then inside=0 end
 s.insideUsed=false
 if (inside or 0)~=0 and profile=='C' and abs(front.lat)<K.insideLatMax then preferred=inside; s.insideUsed=true end
 if profile~='C' and p.yieldSide=='line' then
  -- Beta 1.62 (journée circuit, décision 1) : « line » : la voiture lente garde sa ligne ; le plus rapide passe du côté
  -- qui a le plus de place (largeurs inconnues : comme en course).
  -- Relecture 1.62 (M2) : côté jugé au-delà de la cible (ses largeurs : elle garde sa ligne) ; inconnues : celles de
  -- l'attaquant.
  local w1=other and (1*g.offsetSign>0 and other.rightWidth or other.leftWidth) or 0
  local w2=other and (-1*g.offsetSign>0 and other.rightWidth or other.leftWidth) or 0
  if g.offsetSign~=0 and (w1 or 0)>0 and (w2 or 0)>0 then preferred=w1>=w2 and 1 or -1
  else
   local rl,rr=a and sideRoom(s,a,p,g,-1),a and sideRoom(s,a,p,g,1)
   if rl and rr then preferred=rr>=rl and 1 or -1 end
  end
 elseif profile~='C' and (p.yieldSide=='left' or p.yieldSide=='right') then preferred=-fixedSide(p.yieldSide,1,g) end
 if sideFree(row,preferred) then return preferred end
 if sideFree(row,-preferred) then return -preferred end
 return s.persona.assertiveness>K.passSideAssert and 1 or -1
end
M.passSideTest=passSide -- relecture 1.62 (M2) : tests
-- 2.2.0 (le pilote, 23 décembre : « quand dans l'interface on règle une IA ou toutes les IA sur 110, il faut vraiment qu'elles soient au top :
-- très agressive, aucune erreur, les meilleures trajectoires, les meilleurs points de freinage ») : part « au sommet » de l'IA, de 0 à
-- K.topFrom % de niveau à 1 à K.topFull %. Rend s.top, lu aussi par src/mistakes.lua et src/mood.lua.
-- 2.2.0 (le pilote, 23 décembre : « deux lignes en quinconce, pare-chocs quasiment collés, entre 20 cm et 2 mètres grand maximum ») : écart
-- voulu avec la voiture de sa file : K.rollRowGap m, resserré à K.rollRowTight m sur les K.rollTightFrom derniers mètres, en ligne droite seulement (18 h 44 : 500 m, derniers virages compris :
-- douze touchettes et un tête-à-queue dans la minute d'avant le vert).
function M.greenRoll(e,i) local inc=e.incidents; local c=inc.cars[i]; return c~=nil and c.restart==true and not inc.neutral and not inc.red and e.fl~=nil and e.fl.kind=='depart lance' end
-- Voiture de sa file : K.greenSlack km/h de plus qu'elle, et K.greenRate km/h par mètre d'écart ; voiture de l'autre file mieux classée, à moins de
-- K.greenBeside m devant son nez : son allure (jamais doublée avant la ligne).
function M.greenCap(a,row,frame)
 local cap=K.unlimitedSpeed
 for k=1,row.count do
  local r=row.neighbors[k]; local b=frame.cars[r.index]
  if r.same~=false and (r.long or 0)>0 then
   local ahead=abs(r.lat or 0)<((a.width or 2)+(b.width or 2))*0.5
   -- Écart qui s'ouvre avec la vitesse (K.greenTime s au-delà de K.greenFrom m/s) : sans lui, le peloton arrivait collé au premier virage.
   if ahead then cap=min(cap,b.kmh+K.greenSlack+((r.gap or 0)-1-K.greenTime*max(0,(a.speed or 0)-K.greenFrom))*K.greenRate)
   -- Voisine mieux classée : seulement quand son nez est presque à la hauteur (19 h 23 : à 3 m, +4 km/h, le retard s'additionnait d'une rangée
   -- à l'autre, une seconde par rangée).
   elseif (b.position or 99)<(a.position or 0) and r.long<=K.greenBeside then cap=min(cap,b.kmh+K.greenSlack*0.5) end
  end
 end
 return max(K.trafficMinSpeed,cap)
end
-- Décision du pilote (20 h 25) : quinconce, une par une : la suivante dans l'autre file, le nez K.rollStagger longueur derrière le centre de la
-- voisine (0,2 à 2 m derrière son pare-chocs arrière) ; dans la même file, il y a donc la place d'une voiture (écarts donnés pour 5 m de long).
function M.rowTightOn(inc,a) return (inc.relaunchToLine or math.huge)<=K.rollTightFrom and (a==nil or (a.corner or 1)>=K.rollTightCorner) end
function M.rowGap(inc,a) return (M.rowTightOn(inc,a) and K.rollRowTight or K.rollRowGap)+(a and a.length and a.length-5 or 0) end
function M.topShare(s,p)
 local lv=s.manual and s.manual.lv or p.section_general and p.levelPct or 0
 return U.clamp((lv-K.topFrom)/(K.topFull-K.topFrom),0,1)
end
-- Traits du pilote (assurance, patience, marge au freinage) amenés à leur meilleure valeur ; refaits quand la part ou le pilote change.
function M.topTraits(o,top)
 if (o.topSeen or 0)==top then return end
 if not o.topRaw then o.topRaw={o.assertiveness,o.patience,o.brakeMargin} end
 local r=o.topRaw; o.assertiveness=U.lerp(r[1],1,top); o.patience=U.lerp(r[2],min(r[2],K.personaPatienceMin),top); o.brakeMargin=U.lerp(r[3],min(r[3],K.personaBrakeMin),top); o.topSeen=top
end
local function baseModifiers(s,p,now,a)
 local persona=s.persona
 local top=M.topShare(s,p); s.top=top; M.topTraits(persona,top)
 local drift=p.paceDriftPct/100*(math.sin(now/persona.period*math.pi*2+persona.phase)+math.sin(now/persona.period2*math.pi*2-persona.phase))*0.5
 -- 2.0.6 q (étude 14, décision du pilote du 25 novembre : « +2 % tout de suite ») : niveau réglé relevé de
 -- K.levelLift ; onglet Général décoché : niveau natif de chaque IA, inchangé.
 -- 2.1.0 (décisions du pilote du 9 décembre, src/drivers.lua) : IA réglée à la main (s.manual, posé par src/engine.lua) :
 -- ses valeurs au lieu de celles du profil, sans dispersion ni Pro-Am ; BoP émulée et variations de course gardées.
 local m=s.manual
 -- 2.0.9 (relecture) : agressivité réglée au-delà de 100 % : 105 % = maximum d'AC (avant : 105 × 0,95 = 0,9975).
 local level=(m and m.lv/100*C.levelFactor(p) or p.section_general and p.levelPct/100*C.levelFactor(p) or a.baseLevel or a.aiLevel)*(1+(m and 0 or persona.levelSpread*(persona.levelSpread<0 and 1-top or 1))+drift*(1-top))
 local aggression=(m and aggrNative(m.ag) or p.section_general and aggrNative(p.aggressionPct) or a.baseAggression or a.aiAggression)*(1+(m and 0 or persona.aggrSpread))
 local caution=(m and m.ca or p.section_general and p.caution or K.defaultCaution)*(1+(m and 0 or persona.cautSpread))
 if top>0 then aggression=max(aggression,U.lerp(aggression,K.aggrCeil,top)); caution=min(caution,U.lerp(caution,K.topCaution,top)) end
 -- Grades Pro-Am et BoP émulée : multiplicateurs neutres lorsque les règles correspondantes sont inactives.
 local grade=p.proAmEnabled and s.crewGrade
 level=level*(m and 1 or grade and K.gradeLevel[grade] or persona.gradeLevel or 1)*(1+(p.bopEnabled and s.bop or 0))
 caution=caution*(m and 1 or grade and K.gradeCaution[grade] or persona.gradeCaution or 1)
 if p.enduranceOverlay then
  level=level*(1+persona.stintSwing)*(1-(p.realisticPace and p.wearPace and a.wearKnown and 0 or p.stintDegradationPct)/100*U.clamp((now-s.stintStart)/K.stintDuration,0,1))
  if now<s.pitCautionUntil then caution=caution*K.stintExitCaution end
 end
 if p.weatherAdaptation then level=level*(1-K.wetLevel*a.wet); caution=caution*(1+K.wetCaution*a.wet); aggression=aggression*(1-K.wetAggression*a.wet) end
 return level,aggression,caution
end
M.baseModifiersTest=baseModifiers -- 2.1.0 : tests (tests/review210a.lua)
-- Changement de direction (PDR §7.5) = changement du côté visé : gauche, ligne, droite. Suivre un but qui varie du
-- même côté (écart réduit en virage, demande urgente) n'en est pas un : ni compté, ni retenu par le délai.
-- Changements de côté retenus dans la fenêtre du plafond (K.directionWindow s).
local function activeDirections(s,now)
 local active=0
 for j=1,K.directionLimit do if now-s.directions[j]<K.directionWindow then active=active+1 end end
 return active
end
local function directionAllowed(s,desired,now,p,emergency,intended,frozen)
 -- Beta 1.41 (journées circuit du 3 novembre : 16 cibles figées sur 156 changements notés, 41 retours à la ligne notés
 -- du côté opposé) : une cible figée sur le décalage du moment (freinage, voiture à côté) n'est ni un changement ni un
 -- côté visé, le côté gardé reste celui de la dernière vraie manœuvre ; la ligne est la ligne personnelle de l'IA (sa
 -- variation va jusqu'à K.baseMax d'un côté, et le retour vise exactement s.base), pas seulement le centre.
 if frozen and not emergency then return true end
 -- Affinage 1.62 : position de recherche de l'aspiration (s.seekAt) tenue comme la ligne personnelle.
 local line=desired==s.base or s.seekAt~=nil and (intended or desired)==s.seekAt or abs(desired)<=K.sideDeadband
 local direction=line and 0 or desired>0 and 1 or -1
 if direction==s.direction then return true end
 -- Évitement, récupération et relâchement d'urgence : jamais retenus ni comptés par le plafond (PDR §7.5).
 if emergency then s.direction=direction; s.lastDirectionAt=now; return true end
 if now-s.lastDirectionAt<p.lateralCooldown then return false end
 local active=activeDirections(s,now)
 -- Avertissement une fois par déclenchement, pas à chaque refus pendant le repos.
 if active>=K.directionLimit then if now>=s.driveUntil then s.newDirectionLimit=true; s.limitState=s.state; s.limitSide=direction end; s.limitIntended=intended or desired; s.driveUntil=now+K.directionRest; return false end
 s.directionHead=s.directionHead%K.directionLimit+1; s.directions[s.directionHead]=now; s.directionStates[s.directionHead]=s.state; s.directionSides[s.directionHead]=direction; s.directionCount=active+1
 s.directionIntended[s.directionHead]=intended or desired
 s.direction=direction; s.lastDirectionAt=now
 return true
end
-- Changement de côté encore permis par le plafond (repos et délai écoulés, moins de six dans la minute) : une cession ou
-- un dépassement ne commence pas s'il serait aussitôt refusé.
-- Plafond anti-zigzag : au moins n changements de côté encore permis dans la minute.
local function directionRoom(s,now,p,n)
 if now<s.driveUntil or now-s.lastDirectionAt<p.lateralCooldown then return false end
 return activeDirections(s,now)<=K.directionLimit-n
end
local function directionBudget(s,now,p) return directionRoom(s,now,p,1) end
-- Avertissement du plafond : changements de côté retenus dans la fenêtre (état, côté visé, âge), du plus ancien au plus
-- récent, puis le changement refusé ; la cause d'un déclenchement se lit dans le journal.
-- Cible voulue avant la borne de largeur, et cible figée sur le décalage du moment (freinage, voiture à côté) : un vrai
-- changement de côté se distingue d'une borne qui s'effondre dans un virage (diagnostic).
local function wanted(value) return value and string.format(' (voulu %+.2f)',value) or '' end
local function limitText(s,now)
 local parts={}
 for k=1,K.directionLimit do
  local j=(s.directionHead+k-1)%K.directionLimit+1
  if now-s.directions[j]<K.directionWindow then parts[#parts+1]=string.format('%s>%+d -%.0fs',s.directionStates[j],s.directionSides[j],now-s.directions[j])..wanted(s.directionIntended[j]) end
 end
 return string.format('direction_limit: %s ; refuse %s>%+d',table.concat(parts,', '),s.limitState,s.limitSide)..wanted(s.limitIntended)
end
M.limitText=limitText
-- Borne de décalage par la largeur de piste. Le décalage de CSP va de -1 (bord gauche) à +1 (bord droit) : sa valeur en
-- mètres dépend du côté visé. Borne d'origine, des deux côtés : (petit côté - demi-voiture) / grand côté, sûre quelle
-- que soit l'échelle, mais presque nulle quand la trajectoire longe un bord (1,5 m d'un côté, 10,5 m de l'autre :
-- 0,05, soit un demi-mètre vers le grand côté).
-- Beta 1.60 (qualifications à Silverstone du 11 novembre : les IA lèvent le pied sans quitter la trajectoire) : vers le
-- GRAND côté seulement, la borne est la place réelle de ce côté : au plus K.reachWideMeters m hors de la trajectoire,
-- K.reachWideShare du côté, et jamais à moins d'une demi-voiture plus K.reachEdgeMargin m du bord ; elle doit tenir
-- ici ET aux deux points lus plus loin (a.leftAhead…, src/snapshot.lua), où ce côté doit encore être le grand côté
-- (sinon la borne d'origine de ce point s'applique : la voiture revient avant que la trajectoire ne traverse la piste).
-- Vers le petit côté : borne d'origine, inchangée. Côté visé : droite quand le décalage écrit (desired × offsetSign,
-- src/applier.lua) est positif, comme pour le maintien de ligne. Largeurs lues plus loin absentes : borne d'origine.
local function sideBound(left,right,half,toRight)
 local narrow,wide=min(left,right),max(left,right)
 local bound=max(0,narrow-half)/wide
 local width=toRight and right or left
 -- Affinage 1.62 (Monaco, 12 novembre : cession à 3,6 m d'un côté de 5,6 m, montée sur le vibreur puis le mur) : bord
 -- réel gardé à K.reachWideEdge m de la carrosserie ; côté annoncé plus large que K.reachSideMax m : compté comme avant
 -- (K.reachEdgeMargin, plafond de K.reachWideMeters m : grands côtés inchangés).
 if width>=wide and wide>narrow then bound=max(bound,min(K.reachWideShare,K.reachWideMeters/width,max(0,min(width-half-K.reachWideEdge,K.reachSideMax-half-K.reachEdgeMargin))/width)) end
 return bound
end
-- 2.0.9.1 (journal d'un joueur, 13 décembre : 86 manœuvres sur 91 où la place du côté se refermait dans chaque virage
-- puis se rouvrait en ligne droite, d'où des allers-retours latéraux ; décision du pilote : « place latérale stable ») :
-- pendant une cession ou une défense (M.reachable), la borne d'un côté descend tout de suite (sécurité) mais ne remonte
-- qu'après K.boundRiseHold s continues au-dessus ; mesure plus vieille que K.boundStale s : reprise telle quelle. M.clock : heure de l'image.
function M.boundHeld(s,toRight,bound,free)
 local now=M.clock
 -- Seulement pour la voiture dont c'est l'image (M.clockState) : jamais pour un calcul fait hors d'une image.
 if free or not now or s~=M.clockState or (K.boundRiseHold or 0)<=0 then return bound end
 local held,since,at
 if toRight then held,since,at=s.wbHeldR,s.wbSinceR,s.wbAtR else held,since,at=s.wbHeldL,s.wbSinceL,s.wbAtL end
 if held==nil or at==nil or now<at or now-at>K.boundStale or bound<=held then held=bound; since=nil
 elseif since==nil or now<since then since=now
 elseif now-since>=K.boundRiseHold then held=bound; since=nil end
 if toRight then s.wbHeldR,s.wbSinceR,s.wbAtR=held,since,now else s.wbHeldL,s.wbSinceL,s.wbAtL=held,since,now end
 return held
end
local function widthBound(s,a,p,toRight,free)
 local half=a.width*0.5
 local usable=max(0,min(a.leftWidth,a.rightWidth)-half)
 local bound=usable/max(a.leftWidth,a.rightWidth)
 -- Relecture : conduite libre (DRIVE, IDLE : variation de ligne, biais de journée circuit) : borne d'origine ; la place
 -- du grand côté ne sert qu'aux manœuvres (cession, dépassement, défense, évitement). N6 : côté annoncé plus large
 -- que K.reachSideMax m (dégagement compté dans la largeur de certains circuits) : compté pour K.reachSideMax m.
 if not free and a.leftWidth~=a.rightWidth and K.reachWideShare>0 and (a.leftAhead or 0)>0 and (a.rightAhead or 0)>0 and (a.leftAhead2 or 0)>0 and (a.rightAhead2 or 0)>0 then
  local wide=min(sideBound(a.leftWidth,a.rightWidth,half,toRight),sideBound(a.leftAhead,a.rightAhead,half,toRight),sideBound(a.leftAhead2,a.rightAhead2,half,toRight))
  if wide>bound then bound=wide end
 end
 return min(p.maxSideOffset,s.zone.maxOffset,bound)
end
-- Correctif 1.61 (tour de formation, décision du pilote du 11 novembre : zigzag d'un bord à l'autre) : borne du zigzag,
-- vers chaque côté sa place réelle moins une demi-voiture et K.formWeaveEdge m, ici et aux deux points lus plus loin
-- (jamais une roue dehors là où la piste se resserre), au plus K.formWeaveMax ; largeurs lues plus loin absentes :
-- borne d'origine.
-- 2.0.6 k (relecture, tour 5, O) : fonction de côté hors de weaveBound (une fermeture créée à chaque appel, plusieurs
-- fois par voiture et par image pendant le tour de formation) ; calcul inchangé.
local function weaveSide(l,r,toRight,half) local w=toRight and r or l; return w>0 and max(0,w-half-K.formWeaveEdge)/w or 0 end
local function weaveBound(a,toRight)
 local half=a.width*0.5
 if not ((a.leftAhead or 0)>0 and (a.rightAhead or 0)>0 and (a.leftAhead2 or 0)>0 and (a.rightAhead2 or 0)>0) then return nil end
 return min(K.formWeaveMax,weaveSide(a.leftWidth,a.rightWidth,toRight,half),weaveSide(a.leftAhead,a.rightAhead,toRight,half),weaveSide(a.leftAhead2,a.rightAhead2,toRight,half))
end
M.weaveBound=weaveBound
-- 2.1.0s : borne d'un dépassement jusqu'au bord (K.passToEdge) : place réelle du côté, ici et plus loin (côté annoncé
-- compté au plus K.reachSideMax m), moins une demi-voiture et K.passEdge m, dans l'échelle de ce côté.
local function passEdgeBound(a,toRight)
 local own=toRight and a.rightWidth or a.leftWidth
 if not own or own<=0 then return 0 end
 local w=min(own,K.reachSideMax)
 local w1,w2=toRight and a.rightAhead or a.leftAhead,toRight and a.rightAhead2 or a.leftAhead2
 if (w1 or 0)>0 then w=min(w,w1) end
 if (w2 or 0)>0 then w=min(w,w2) end
 return U.clamp((w-a.width*0.5-K.passEdge)/own,0,1)
end
M.passEdgeBound=passEdgeBound
-- 2.1.0s (K.raceNoLift) : un côté libre (aucune voisine à côté) avec au moins une voiture et K.passClear m de place
-- jusqu'au bord utilisable (côté du décalage +1 : droite réelle quand g.offsetSign > 0). 2.0.9 (relecture) : place
-- comptée depuis la position de l'IA (s.offset, déjà décalée d'un côté), bornée par le décalage de la zone.
function M.sideOpen(row,a,g,s)
 if not g or g.offsetSign==0 or not ((a.leftWidth or 0)>0 and (a.rightWidth or 0)>0) then return false end
 local off=s and s.offset or 0
 local zone=s and s.zone and s.zone.maxOffset or 1
 for k=1,2 do
  local d=k==1 and 1 or -1
  if sideFree(row,d) then
   local toRight=d*g.offsetSign>0
   local wd=toRight and a.rightWidth or a.leftWidth
   local pos=off*d>=0 and abs(off)*wd or -abs(off)*(toRight and a.leftWidth or a.rightWidth)
   local room=min(passEdgeBound(a,toRight),zone)*wd-pos
   if room>=a.width+K.passClear then return true end
  end
 end
 return false
end
function M.reachable(s,a,p,g,desired)
 if g.offsetSign==0 or not a.splineValid or not (a.leftWidth>0 and a.rightWidth>0) then return 0 end
 local toRight=desired*g.offsetSign>0
 local bound=widthBound(s,a,p,toRight,(s.state=='DRIVE' or s.state=='IDLE') and not s.edgePin)
 -- 2.0.9.1 (place latérale stable, M.boundHeld). Relecture du 14 décembre : ici (le mouvement) et dans M.room (la place
 -- lue par la décision), seulement pendant une cession ou une défense : jamais en évitement ni en
 -- reprise (la place rouverte sert tout de suite), jamais en dépassement (sortie de virage : toute la piste, K.passToEdge).
 if heldStates[s.state] then bound=M.boundHeld(s,toRight,bound) end
 if K.passToEdge and passStates[s.state] then bound=max(bound,min(passEdgeBound(a,toRight),s.zone and s.zone.maxOffset or 1)) end
 -- Affinage 2.0.4 : zigzag et files du tour de formation bornés par le bord (weaveBound), jamais par le décalage maximal
 -- des manœuvres (0,8 en course : le zigzag centré sur le milieu de la piste était coupé du côté large).
 if (s.formWeave or s.formFiles) and (s.state=='DRIVE' or s.state=='IDLE') then local w=weaveBound(a,toRight); if w and w>bound then bound=min(w,s.zone.maxOffset) end end
 return U.clamp(desired,-bound,bound)
end
-- Place (m) que la borne laisse vers un côté de la piste (gauche ou droite réelles), dans l'échelle de ce côté ; ne
-- dépend pas du sens latéral mesuré (comme la règle de place d'avant).
-- Tour 2 de la relecture : pendant une cession ou une défense, même borne tenue que le mouvement (M.reachable) : la
-- décision et le mouvement lisent la même place (jamais « lever sans s'écarter ») ; dans tout autre état (décision d'un
-- dépassement comprise) : la place du moment, comme en 2.0.9.
function M.room(s,a,p,toRight)
 if not (a.leftWidth>0 and a.rightWidth>0) then return 0 end
 local bound=widthBound(s,a,p,toRight)
 if heldStates[s.state] then bound=M.boundHeld(s,toRight,bound) end
 return bound*(toRight and a.rightWidth or a.leftWidth)
end
-- Beta 1.60 (lot 5, course à Zandvoort du 11 novembre sur le lot 4 : 18 tentatives en 17 minutes, 45 départs refusés
-- « sans place ») : place (m) qu'un côté aura 2 s plus loin, là où la trajectoire traverse la piste. Sur un circuit
-- étroit et sinueux, le côté large se referme dans les 2 s (la borne du décalage le prévoit : M.reachable) pendant que
-- l'autre s'ouvre : aucun côté n'avait K.passMinRoom m et aucune tentative ne partait. Le côté qui s'ouvre accueille
-- la tentative : le décalage, fraction de la largeur du côté, grandit avec elle (la borne reste celle de M.reachable à
-- chaque image : roues en piste comme avant). Largeurs lues plus loin inconnues : 0 (rien ne change).
function M.roomSoon(s,a,p,toRight)
 if not ((a.leftAhead or 0)>0 and (a.rightAhead or 0)>0 and (a.leftAhead2 or 0)>0 and (a.rightAhead2 or 0)>0) then return 0 end
 -- Jamais un côté qui se referme entre-temps (enchaînement de virages) : la plus petite borne à 1 s et à 2 s.
 local half=a.width*0.5
 local near=sideBound(a.leftAhead,a.rightAhead,half,toRight); local far=sideBound(a.leftAhead2,a.rightAhead2,half,toRight)
 return min(p.maxSideOffset,s.zone.maxOffset,near,far)*(toRight and a.rightAhead2 or a.leftAhead2)
end
-- Départ de dépassement refusé : compté une fois par raison, par cible et par épisode (jusqu'à la prochaine tentative
-- ou une autre cible) ; résumé de la minute (src/journal.lua). Aucune chaîne construite par image.
local refuseStat={room='refRoom',short='refShort',suspended='refSusp',firstlap='refFirst',zone='refZone',flag='refFlag',start='refStart',corner='refCorner',
 budget='refBudget',side='refSide',corridor='refCorridor',closing='refClosing',advantage='refAdv',other='refOther',targetBrake='refTargetBrake'}
-- Beta 1.62 (relecture 162v, point 4) : retenue par la nuance des classes et changement de côté vers la place comptés
-- une fois par voiture et par cible, comme les départs refusés (ils l'étaient à chaque image).
refuseStat.nuanceHold='nuanceHold'; refuseStat.sideRoom='passSideRoom'
local function refused(e,s,index,key)
 s.refLast=key; s.refLastAt=e.time -- 2.2.0 : raison du moment (src/heldwatch.lua)
 local seen=s.refSeen; if not seen then seen={}; s.refSeen=seen end
 if seen[key]==index then return end
 seen[key]=index
 local stat=refuseStat[key]; e.stats[stat]=(e.stats[stat] or 0)+1
end
M.refused=refused
-- Affinage 1.61 (courses de Zandvoort et de Spa du 11 novembre : départs en fin de ligne droite, au freinage, perdus à
-- la sortie du virage) : en course, l'attaquant en attente derrière sa cible ne déboîte que si la ligne droite qui
-- reste (prochain point de freinage appris) laisse le temps d'arriver à hauteur au rapprochement du moment, ou s'il est
-- déjà dans son aspiration (K.pullOutCloseGap m). Aucun point connu : comme avant.
-- Affinage 1.63 (Monza, session 2 du 13 novembre) : s donné (attaquant) : dans le sillage en course, hors premier tour, le
-- rapprochement compte au moins K.slingGainKmh km/h (comme la fronde de seekLate) ; sans quoi, de K.pullOutCloseGap
-- à K.wakeStallGap m, la ligne droite « trop courte » et la fronde ne se recouvraient jamais (aucun déboîtement).
-- 2.2.0 : IA retenues derrière une autre avec la place de passer (src/heldwatch.lua).
local Held=require('src/heldwatch'); local heldEnv={room=M.room,pass=passStates,point=FirstLap.nextPoint}
-- 2.2.0 : appel sorti de M.step (LUAJIT_LIMITS_MARGIN_162Y : 55 variables capturées au plus, limite de LuaJIT 60). Observation seule.
function M.watchHeld(e,s,a,row,p,frame,cmd,now,dt,i) Held.step(e,s,a,row,p,frame,cmd,now,dt,i,heldEnv); Held.lift(e,s,a,row,frame,cmd,now,i,M.gate); if i==frame.view and e.runtimeG and e.runtimeG.debugLog then Held.trail(e,s,a,row,frame,cmd,now,i,M.gate) end end
-- 2.2.0 (décision du pilote du 22 décembre, questionnaire « Oui, l'ouvrir largement » ; mesuré au replay : poussée ouverte 6 % du temps
-- passé dans le sillage en GT3) : fin de la poussée en temps et non plus en mètres : K.towPushEndTime s avant le freinage, au moins
-- K.towPushEndMin m, au plus K.towBoostEndAhead m (décision du 7 décembre, 9 contacts au freinage en F1 : même marge qu'alors
-- à la vitesse des F1).
-- 2.2.0 (course du 22 décembre à 16 h : au premier tour, prochain freinage annoncé à 1 100 m alors que les IA freinaient 60 m plus
-- loin, virage pas encore appris) : distance (m) du prochain freinage pour les règles qui laissent l'IA à fond derrière une autre
-- (aspiration, prudence, déboîtement). Au premier tour, tant que les points de la course ne sont pas prêts : virage lu sur le tracé (cap qui change
-- de K.gateTurnMin rad au moins), moins la distance pour ralentir jusqu'à K.gateTurnKmh km/h ; tracé illisible : 0 (rien d'ouvert).
function M.gate(e,s,a,frame,now,i)
 local np=FirstLap.nextGate(e.fl,a,frame.length)
 if (a.lap or 0)>=1+(e.lapBase and e.lapBase[i] or 0) or e.fl.sess and e.fl.sess.ready then return np end -- premier tour de l'IA seulement
 if not s.gateAt or now-s.gateAt>=K.gatePeriod or now<s.gateAt then
  s.gateAt=now; s.gateSpline=a.spline
  -- Relecture de la nuit du 23 déc. : un léger pli devant une épingle ne la cache plus : la lecture reprend après lui.
  local from=0; s.gateDist=math.huge
  for _=1,4 do
   local turn,dist,total,start,bend=Snapshot.turnInfo((a.spline+from/max(frame.length,1))%1,frame.length,K.gateLook-from)
   if bend==nil then s.gateDist=0; break end
   if turn==0 then break end
   if (total or 0)>=K.gateTurnMin then local v,c=a.speed or 0,K.gateTurnKmh/3.6; s.gateDist=max(0,from+(start or dist or 0)-max(0,v*v-c*c)/(2*K.gateDecel)); break end
   from=from+(dist or 0)+2*K.duelTurnStep; if K.gateLook-from<3*K.duelTurnStep then break end
  end
 end
 local left=s.gateDist; if left<math.huge and left>0 then left=max(0,left-U.spline(a.spline-(s.gateSpline or a.spline))*frame.length) end
 return min(np,left)
end
-- 2.2.0 (demande du pilote du 23 décembre, départs en jeu : « à 1,50 m ou 2 m de la voiture, il freinait ; tant qu'il n'est pas à 10 cm,
-- on accélère tout le temps à fond, encore trop d'anticipation » ; journal : pied à 0,1-0,3, aucune limite de l'app, mais une prudence de
-- 1,15 à 1,38 envoyée à AC) : départ arrêté en course, normal ou agressif, jusqu'à K.startOpenLead s du premier freinage : prudence au
-- plus bas (K.rushCaution), sauf choc imminent (K.startOpenTTC s). Fini une fois pour toutes au premier virage.
function M.startOpen(e,s,a,row,frame,now,i,ok)
 local on=false; local key=(e.startedAt or 0)+(e.launchAt or 0)
 if K.startOpenEnabled and e.profile=='C' and frame.started and e.launchStanding==true and e.fl and not s.softStyle and (a.lap or 0)<1+(e.lapBase and e.lapBase[i] or 0) and s.startOpenKey~=key then
  if M.gate(e,s,a,frame,now,i)<max(a.speed,1)*K.startOpenLead then s.startOpenKey=key; s.startOpenOffAt=now
  else local f=row.front>0 and row.neighbors[row.front] or nil; on=ok and not (f and f.ttc<K.startOpenTTC and abs(f.lat or 0)<(a.width or 2)) end
 end
 s.startOpen=on; if on then e.stats.startOpen=(e.stats.startOpen or 0)+(frame.dt or 0) end
 return on
end
-- 2.2.0 (départ du 23 décembre à 11 h 55, ta voiture entre deux autres ; le pilote : « j'ai vraiment cru qu'il allait s'introduire entre
-- les deux voitures, et au dernier moment il a ralenti alors qu'il avait la place » ; journal : radar avant, frein à 3 m, 15 km/h de plus,
-- pendant le déboîtement) : une IA qui contourne une voiture (déboîtement du départ, sortie de file) n'est pas freinée par le radar
-- pour elle, sauf choc imminent (K.startOpenTTC s) avec une voiture encore dans son axe.
-- GT au Red Bull Ring, 23 décembre à 16 h 25 (le pilote : « il y a trop d'accidents, il faudrait qu'on arrive à les corriger ») : Lopez, à
-- 5 m sur le côté, se rabat devant Haulle à la sortie du premier virage ; jugé « à côté », le radar n'a pas freiné : choc à 14 km/h, tête-à-
-- queue, dix voitures arrêtées. Écart en travers jugé là où il sera au moment du choc (vitesse latérale lissée, K.roundAhead s au plus).
-- 2.2.0 (le pilote, 23 décembre : « il y a trop d'accidents ») : 13 chocs appuyés par l'arrière en quatre courses : 5 fois le radar freine à moins de
-- 0,4 s du choc, 4 fois à temps mais à 45 % au plus, atteints en 0,3 s. Replay : Beels à 2,5 m de Calì, à fond ; elle pile, il ne freine que
-- 0,4 s après : choc à 32 km/h.
-- (1) Feux stop : voiture juste devant dans l'axe (K.stopHead s d'écart plus 1 m) qui freine (K.stopBrake) alors que l'IA ne freine pas encore :
-- elle freine aussitôt, à K.stopShare de sa force (K.stopMax au plus). Jamais dans la ligne droite du départ, ni quand elle passe à côté.
-- Rend le frein voulu (0 : rien).
function M.stopLights(s,a,row,frame)
 if a.kmh<K.stopKmh or s.startOpen or a.pit then return 0 end
 local best=0
 for j=1,row.count do
  local r=row.neighbors[j]; local b=frame.cars[r.index]
  if (r.long or 0)>0 and (r.gap or 99)<=a.speed*K.stopHead+1 and (b.brake or 0)>=K.stopBrake and (a.brake or 0)<(b.brake or 0)*0.6 and (r.sa or 0)>=-2 then
   local half=((b.width or 2)+(a.width or 2))*0.5
   if abs(r.lat or 0)+max(0,s.grFor==r.index and s.grRate or 0)*0.5<half then best=max(best,min(K.stopMax,b.brake*K.stopShare)) end
  end
 end
 return best
end
-- 2.2.0 (Monza, 23 décembre à 21 h 34, voiture à 110 % : freine 0,5 s après celle de devant, à 265 km/h et 20 m : chocs à 29 et 44 km/h ; puis
-- sort seule à chaque tour, 142 à 151 km/h dans la chicane contre 125 pour la même voiture intacte). Niveau au-dessus de 100 % seulement (s.top) :
-- (a) voiture devant dans son couloir : freinage retardé suspendu (s.topBusy, lu par src/applier.lua, K.topBusyHold s après) ;
-- (b) elle freine au plus tard là où l'autre a commencé (temps qui les sépare, moins K.topLead s et un peu plus si elle va plus vite), de toute la force qu'il faut (K.topStopMax).
-- Rend le frein voulu (0 : rien).
-- all (K.followAll, avec les feux stop, en course) : aussi à 100 % et moins, sauf au premier tour (LOCK_FIRST_CORNER_CONCERTINA_163) et pendant
-- une attaque, et jamais quand un côté est libre (elle y va : règle du pilote) (M.followSkip : LOCK_BRAKING_DIVE_163, LOCK_ATTACKER_MOVES_WHILE_BRAKING_220W). Quinze courses du 23 décembre, 189 contacts : 82 par l'arrière au freinage, dont 30 des 52
-- appuyés.
M.followSkip={OVT_ARM=true,OVT_OUT=true,OVT_IN=true,OVT_HOLD=true}
-- back : elle vient de renoncer à une place à côté de la file et se rabat (K.qsBackTime s ; dix courses : 9 des 46 chocs appuyés, 40 à 50 km/h
-- plus vite que la voiture derrière laquelle elle revient) : côté libre ou non, et voiture comptée jusqu'à K.qsBackSide m de son couloir.
function M.topFollow(s,a,row,frame,now,all,back)
 if (s.top or 0)<=0 and not all or a.pit or not frame.started then s.topBusy=false; s.topLeadFor=0; return 0 end
 local pick,lead=nil,nil
 for j=1,row.count do
  local r=row.neighbors[j]; local b=frame.cars[r.index]
  -- Pas une voiture déjà à côté (écart négatif) : elle cachait celle qui freine dans le couloir (relecture du 24 décembre).
  if (r.long or 0)>0 and (r.gap or 99)>=0 and (r.gap or 99)<=a.speed*K.topClear+K.topClearBase and abs(r.lat or 0)<((b.width or 2)+(a.width or 2))*0.5+(back and K.qsBackSide or K.topSide) and (not pick or r.gap<pick.gap) then pick,lead=r,b end
 end
 if pick then s.topBusyAt=now end
 s.topBusy=K.topBusyHold>now-(s.topBusyAt or -math.huge) -- oui ou non, pas une horloge
 if not pick then s.topLeadFor=0; return 0 end
 local v=max(0,pick.sa or 0)/3.6
 -- Course de 22 h 06 : à la première chicane, Calì, frein déjà relâché à 47 km/h dans la file, percuté à 28 km/h : encore dans l'axe et bien plus
 -- lente (freinage nécessaire d'au moins K.topNeedMin) : elle freine, que l'autre freine ou non. Jamais dans la ligne droite du départ.
 local hard=v*v/(2*max((pick.gap or 0)-1,0.5))/K.radarNeed
 local side=abs(pick.lat or 0)+max(0,s.grFor==pick.index and s.grRate or 0)*0.4
 if hard>=K.topNeedMin and a.kmh>=K.stopKmh and not (s.startOpen and not s.sdPast) and side<((lead.width or 2)+(a.width or 2))*0.5+(back and K.qsBackSide or K.topSide) then return min(K.topStopMax,hard+(lead.brake or 0)) end
 -- Frein de l'autre relâché une image ou deux (K.topLeadDip s) : même freinage.
 local pedal=lead.brake or 0
 if pedal>=K.stopBrake then s.topLeadSeen=now; s.topLeadPedal=pedal
 elseif s.topLeadFor==pick.index and now-(s.topLeadSeen or -math.huge)<=K.topLeadDip then pedal=s.topLeadPedal or 0
 else s.topLeadFor=0; return 0 end
 if s.topLeadFor~=pick.index then s.topLeadFor=pick.index; s.topLeadAt=now; s.topLeadV=max(0,pick.sa or 0)/3.6 end
 -- Plus tôt quand elle arrivait plus vite (K.topLeadSa s par m/s au moment où l'autre a commencé : sa distance de freinage en plus, à 13 m/s²).
 if a.kmh<K.stopKmh or s.startOpen and not s.sdPast or (pick.sa or 0)<-2 or now-(s.topLeadAt or now)<(pick.long or 0)/max(a.speed,1)-K.topLead-(s.topLeadV or 0)*K.topLeadSa then return 0 end
 -- Freinage modéré (moins de K.topFirm) : seulement si l'écart se réduit déjà (K.topFirmSa km/h) ; un coup de frein bref faisait freiner neuf voitures
 -- à la suite, pour rien (relecture du 24 décembre).
 if pedal<K.topFirm and (pick.sa or 0)<K.topFirmSa then return 0 end
 return min(K.topStopMax,pedal+v*v/(2*max((pick.gap or 0)-0.5,0.5))/K.radarNeed)
end
-- 2.2.0 (qualifications F1 au Red Bull Ring, quatre replays : 16 tours perdus sur 16 au premier virage avec une voiture qui freine 58 à 129 m devant :
-- l'IA d'AC s'écarte de 4 à 5 m dès la ligne droite, freine trop tard et part à l'extérieur ; 15 pertes sur 93 tours dans ce cas, aucune sur 42 sans l'app
-- ni sur 41 avec une prudence de 1) : la prudence des essais et qualifications (2,2) fait esquiver à l'IA d'AC des voitures trop lointaines. Voiture devant à
-- plus de K.farCautionGap m, ou dont elle se rapproche vite, qui roule normalement : prudence d'origine d'AC (K.farCaution) au plus. Suivie de près : réglage.
function M.farAhead(e,s,a,row,frame)
 if e.profile~='Q' and e.profile~='P' or a.pit or a.kmh<K.farCautionKmh or s.state~='DRIVE' and s.state~='IDLE' and not M.followSkip[s.state] then return false end
 local f=nil; for j=1,row.count do local r=row.neighbors[j]; if (r.long or 0)>0 and (r.gap or 999)>=0 and (not f or r.gap<f.gap) then f=r end end
 if not f or f.gap<=K.farCautionGap and (f.sa or 0)<K.farCautionSa then return false end
 local b,c=frame.cars[f.index],e.incidents and e.incidents.cars[f.index]
 return b.kmh>=K.farCautionKmh and not (c and (c.incident or c.trouble))
end
-- Confiance dans les consignes du 110 % (adhérence et freinage annoncés à l'IA, src/applier.lua) : perdue après un accident ou un contact d'au
-- moins K.topHitKmh km/h (voiture peut-être abîmée), réduite à chaque sortie de piste, rendue à son emplacement et à chaque départ.
function M.topTrust(e,s,a,c,frame)
 if s.topGen~=(e.raceGen or 0) or s.topSession~=frame.session or a.inPitBox then s.topGen=e.raceGen or 0; s.topSession=frame.session; s.topTrust=1; s.topHit=0; s.topOut=a.offtrack==true end
 if (s.top or 0)<=0 or not frame.started then return end
 if c and c.incident or (s.topHit or 0)>=K.topHitKmh then s.topTrust=0
 elseif a.offtrack and not s.topOut and not a.pit then s.topTrust=s.topTrust>K.topTrustCut and K.topTrustCut or 0 end
 s.topOut=a.offtrack==true
end
-- (2) Freinage nécessaire pour ne pas toucher (K.radarNeed m/s² à fond), K.radarNeedMax au plus.
function M.neededBrake(close) local v=max(0,close.sa or 0)/3.6; return min(K.radarNeedMax,v*v/(2*max((close.gap or 0)-0.5,0.5))/K.radarNeed) end
-- Attaque à K.roundSa km/h de plus au moins, encore dans l'axe et sans déplacement qui la dégage à temps : aucun seuil de radar réduit.
function M.wontClear(s,a,frame,close,ttc)
 if (close.sa or 0)<K.roundSa then return false end
 local b=frame.cars[close.index]; local half=((b and b.width) or a.width)*0.5+a.width*0.5
 return abs(close.lat)+max(0,s.grFor==close.index and s.grRate or 0)*max(ttc,0)<half
end
function M.goingRound(s,a,frame,close,ttc)
 local b=frame.cars[close.index]; local half=((b and b.width) or a.width)*0.5+a.width*0.5
 local lat,now,rate=abs(close.lat),M.clock,0
 if now then
  local dt=now-(s.grAt or -math.huge)
  if s.grFor==close.index and dt>0 and dt<0.5 then s.grRate=U.ema(s.grRate or 0,(lat-s.grLat)/dt,dt,K.roundTau) elseif s.grFor~=close.index or dt~=0 then s.grRate=0 end
  if dt~=0 then s.grFor=close.index; s.grAt=now; s.grLat=lat end; rate=s.grRate or 0
 end
 lat=lat+min(0,rate)*min(max(ttc,0),K.roundAhead)
 -- Déjà décalée d'une largeur de voiture (départ de 11 h 58 : pied levé à 4 m d'une voiture qu'elle ne pouvait pas toucher) : à fond.
 if (s.startOpen or s.flatOn) and lat>=half+0.1 then return true end
 if not (s.sdOn or s.qsOn) then return false end
 if lat>=half then return true end
 -- Trois courses du 23 décembre après-midi (le pilote : « il y a trop d'accidents ») : 35 contacts sur 48 par l'arrière ; IA décidée à passer à
 -- côté mais encore dans l'axe, radar tenu jusqu'à 0,35 s du choc : freinée à 2 m, 28 à 45 km/h de trop. À K.roundSa km/h de plus au
 -- moins : laissée aller seulement s'il reste K.roundFree s, ou si son déplacement la dégage à temps.
 if (close.sa or 0)>=K.roundSa then return ttc>=K.roundFree or abs(close.lat)+max(0,rate)*ttc>=half end
 return ttc>=K.startOpenTTC
end
-- 2.2.0 (règle de référence du pilote du 23 décembre : « les IA sont toujours accélérées à fond, sauf pour les virages, et sauf si elles
-- sont à moins de dix centimètres d'une autre voiture ; le but est toujours de doubler les autres un maximum ») : toute la course, à
-- K.flatLead s au moins du prochain freinage : prudence au plus bas (en virage, le plancher de src/config.lua, cornerCautionMin, reste).
-- Inchangés : drapeaux, voiture du joueur devant, sortie des stands, cession, évitement, calme après un choc, piste mouillée, son propre
-- freinage (verrous des chocs au freinage de la 1.63 et de la 2.0.8), deuxième voiture devant au frein, et voiture dans l'axe rattrapée
-- à moins de K.flatTTC s (banc du départ lancé : 8 coups de frein du radar en ligne droite à 0,35 s, 4 à 0,8 s, comme sans la règle).
-- MX-5 au Red Bull Ring, 23 décembre à 15 h 14 (le pilote : « il est resté à la queue leu leu derrière une voiture alors qu'il aurait pu la
-- doubler à l'intérieur » ; replay : 164 -> 144 km/h avant le point de freinage, la voiture de devant restant à 163) : une fois le premier
-- virage du départ passé (il reste tel que validé), la prudence n'est plus rendue 2 s avant le freinage : personne dans l'axe sur
-- K.flatLook m : à fond jusqu'à son propre freinage ; voiture dans l'axe : jusqu'à K.flatLeadAxis s.
-- Attaque lancée, mais encore dans l'axe de sa cible (jamais le joueur).
function M.stillBehind(s,row,a,frame)
 local f=row.front>0 and row.neighbors[row.front] or nil
 return f~=nil and f.index==s.target and f.index~=frame.player and f.gap>=0 and abs(f.lat or 0)<(a.width or 2)
end
function M.flatLateOn(e,s,a,i,now)
 if not K.flatLate then return false end
 if (a.lap or 0)>=1+(e.lapBase and e.lapBase[i] or 0) then return true end
 return e.launchStanding==true and s.startOpenKey==(e.startedAt or 0)+(e.launchAt or 0) and now-(s.startOpenOffAt or now)>K.qsTime
end
-- Sortie de virage : la voiture a repris K.exitGain m/s depuis son point le plus lent et la courbure a baissé (K.exitBend de sa plus forte).
-- La valeur a.corner ne suffit pas : elle reste à 0 dans tout virage lent (lacet au-dessus de cornerYawRef).
-- Personne dans l'axe à moins de K.exitClear m (choc de 16 h 25 : plein gaz en sortie, dans la voiture juste devant).
function M.clearAhead(row,a)
 for j=1,row.count do local r=row.neighbors[j]; if (r.long or 0)>0 and (r.gap or 0)<=K.exitClear and abs(r.lat or 0)<(a.width or 2)+0.3 then return false end end
 return true
end
function M.cornerExit(s,a,dt)
 if (a.corner or 1)>=K.passCornerC then s.exMin=nil; s.exBend=nil; s.exPeak=nil; return false end
 local bend=abs(a.yawRate or 0)/max(a.speed or 0,3)
 s.exMin=min(s.exMin or a.speed,a.speed); s.exBend=s.exBend and U.ema(s.exBend,bend,dt,K.exitTau) or bend; s.exPeak=max(s.exPeak or 0,s.exBend)
 return a.speed>=s.exMin+K.exitGain and s.exBend<=s.exPeak*K.exitBend
end
function M.flatOut(e,s,a,row,frame,now,i,ok,ownBrake)
 local on=false
 if K.flatEnabled and ok and e.profile=='C' and frame.started and e.fl and not a.pit and ownBrake<=K.ruleBrake and (frame.wet or 0)<K.openFreeWet and s.intentAt~=now then
  local f=row.front>0 and row.neighbors[row.front] or nil
  local axis=f and abs(f.lat or 0)<(a.width or 2) -- voiture dans l'axe : au frein, la marge reste (verrous 163w3 et 208e) ; décalée : non
  if f and f.index~=frame.player and M.flatLateOn(e,s,a,i,now) then
   -- GT au Red Bull Ring, 23 décembre à 16 h 11 : trois chocs en chaîne (35, 23 et 40 km/h) : à 230 km/h, K.flatLook m durent une
   -- demi-seconde ; file déjà ralentie devant, atteinte à 90 km/h de plus. Freinage nécessaire pour ne pas la toucher (plus loin que
   -- K.flatLook m, toutes files confondues) au-dessus de K.flatDecel m/s² : la marge revient.
   local w=(a.width or 2)+0.1; local near,jam=nil,false
   for j=1,row.count do
    local r=row.neighbors[j]; local gap=r.gap or 0
    if (r.long or gap)>0 then
     local inLine=abs(r.lat or 0)<w; local closing=(r.sa or 0)/3.6
     if gap<=K.flatLook and inLine and (not near or gap<near.gap) then near=r end
     if closing>0 and (gap>K.flatLook or inLine) and closing*closing>2*K.flatDecel*max(gap,1) then jam=true end
    end
   end
   on=not jam and (not near or near.index~=frame.player and near.ttc>=K.flatTTC and (frame.cars[near.index].brake or 0)<=K.ruleBrake and M.gate(e,s,a,frame,now,i)>=max(a.speed,1)*K.flatLeadAxis)
  else on=not (f and (axis and (f.ttc<K.flatTTC or (frame.cars[f.index].brake or 0)>K.ruleBrake) or f.index==frame.player)) and M.gate(e,s,a,frame,now,i)>=max(a.speed,1)*K.flatLead end
 end
 if s.flatOn and not on then s.startOpenOffTau=now end
 s.flatOn=on; if on then e.stats.flat=(e.stats.flat or 0)+(frame.dt or 0) end
 return on
end
-- 2.2.0 (demande du pilote du 23 décembre : « dès qu'une IA voit devant elle un accident ou une erreur de pilotage, il ne faut pas
-- qu'elle se mette en mode prudence, à l'inverse : en mode attaque, pour aller le chercher et le doubler » ; décision par questionnaire :
-- « Attaquer la fautive » : elles gardent leur rythme, lèvent seulement si la piste est gênée, doubler les autres reste interdit sous jaune).
-- Voiture j en difficulté : incident en cours, hors piste, roues dehors, en glisse, ou inattention.
function M.troubled(e,frame,j,now)
 local b=frame.cars[j]; local c=e.incidents.cars[j]; local o=e.states[j]
 if not b or not b.valid or b.pit then return false end
 return b.offtrack==true or c~=nil and (c.incident or c.trouble==true) or (b.wheelsOut or 0)>=K.mistakeWheels or (b.slip or 0)>=K.mistakeSlip or o~=nil and (o.lapseUntil or 0)>now or false
end
-- Zones jaunes locales devant l'IA : vrai si chaque voiture en cause laisse sa trajectoire libre (K.huntRoom m de flanc à flanc),
-- position connue ; faux sous neutralisation ou drapeau rouge, ou sans zone devant. Rend aussi la voiture en cause.
function M.culpritClear(e,a,frame,i,p)
 local inc=e.incidents; local who=0
 if inc.neutral or inc.red or inc.formation or not (frame.length>0) or not a.splineValid then return false,0 end
 for z=1,inc.zoneCount do
  local zone=inc.zones[z]
  if zone.slot~=i then
   local at=U.spline(zone.spline-a.spline)*frame.length
   if at>=-p.yellowAfter and at<=p.yellowBefore+K.yellowApproach then
    for j=1,frame.count do
     local b=frame.cars[j]
     if j~=i and b.valid and not b.pit and b.splineValid and (j==zone.slot or inc.cars[j] and inc.cars[j].incident) then
      local d=U.spline(b.spline-a.spline)*frame.length
      if d>-b.length and d<=at+p.yellowAfter then
       local lat=b.lineLatValid and b.lineLat or b.splineLatValid and b.splineLat or nil
       local need=((a.width or 2)+(b.width or 2))*0.5+K.huntRoom
       if not lat or abs(lat)<need or d<K.huntNear and a.splineLatValid and abs(lat-a.splineLat)<need then return false,j end
       who=j
      end
     end
    end
   end
  end
 end
 return who>0,who
end
-- Aspiration dès K.towPushSpeed km/h sur le sec ; sous la pluie, comme avant la 2.2.0.
function M.pushFrom(frame) return (frame.wet or 0)>=K.openFreeWet and K.towBoostSpeed or K.towPushSpeed end
function M.pushEnd(a) return U.clamp((a.speed or 0)*K.towPushEndTime,K.towPushEndMin,K.towBoostEndAhead) end
function M.pullOutTime(e,a,target,frame,s)
 if target.gap<=K.pullOutCloseGap then return true end
 local np=FirstLap.nextPoint(e.fl,a,frame.length)
 if not (np<math.huge) then return true end
 local closing=target.sa/3.6
 if s and K.slingMinGap and K.slingGainKmh and e.profile=='C' and (s.flW or 0)<=0 and target.index~=frame.player and abs(target.lat or 99)<=K.towLat and target.gap<=K.seekRange then closing=max(closing,K.slingGainKmh/3.6) end
 local need=(target.gap+a.length)/max(closing,K.pullOutClosingMin)
 return np/max(a.speed,1)>=need*K.passSoonShare
end
-- Place vers le côté interne side (-1 ou 1 : celui des cibles de décalage) ; largeurs ou sens inconnus : nil.
sideRoom=function(s,a,p,g,side)
 if g.offsetSign==0 or not (a.leftWidth>0 and a.rightWidth>0) then return nil end
 return M.room(s,a,p,side*g.offsetSign>0)
end
M.sideRoom=sideRoom
-- Maintien de ligne au départ (course) : sur la grille, l'écart à la trajectoire est relevé une fois (première mesure
-- valide) et commandé tel quel, la voiture étant arrêtée, décalé de 0,3 m à l'opposé d'un voisin (jamais vers lui) ;
-- après le feu vert, il est tenu tant qu'une voiture roule à côté et pendant un freinage, puis rendu à la trajectoire
-- par la rampe ordinaire, qui ne va jamais vers un côté occupé (D14). Une voiture proche de la trajectoire ou sans
-- mesure ne retient rien.
local function laneTarget(s,a,row,g)
 local meters=s.laneMeters+(row.right and not row.left and -K.laneBias or row.left and not row.right and K.laneBias or 0)
 local width=meters*g.offsetSign>0 and a.rightWidth or a.leftWidth
 if width<=0 then return 0 end
 -- Borne du côté de la voiture : elle y est déjà ; la borne symétrique la ramènerait vers la trajectoire.
 -- Beta 1.25 : au plus K.laneMaxOffset du demi-côté (échelle mètres-décalage encore jamais vérifiée en jeu).
 local bound=min(s.zone and s.zone.maxOffset or K.laneMaxOffset,K.laneMaxOffset,max(0,width-a.width*0.5)/width)
 return U.clamp(meters/width,-bound,bound)
end
-- 2.0.4 (retours de joueurs : départ lancé, les deux files tombaient toutes au drapeau vert) : files relevées de nouveau à
-- chaque départ donné par l'app (drapeau vert du départ lancé, extinction de la grille après le tour de formation) :
-- écart réel à la trajectoire à cet instant (file du tour de formation, place de la grille), tenu comme au départ arrêté.
function M.relatchLanes(e,frame,now)
 local g=e.runtimeG or e.g
 if not K.startRelatch or not g or g.offsetSign==0 then return end
 for i=1,frame.count do
  local a,s=frame.cars[i],e.states[i]
  if s and a.valid and a.control and not a.player and not a.safetyCar and not a.pit then
   s.laneLatched=true; s.laneLogged=false; s.filesDone=false; s.filesArmed=false; s.laneSeen=now
   s.laneMeters=a.splineLatValid and abs(a.splineLat or 0)>=K.laneMin and a.splineLat or 0
   s.lane=s.laneMeters~=0 and (a.leftWidth or 0)>0 and (a.rightWidth or 0)>0 and laneTarget(s,a,{},g) or 0
   if s.lane==0 then s.laneMeters=0 end
  end
 end
end
local function laneHold(e,s,a,row,g,frame,now,i)
 if not frame.started then
  if not s.laneLatched and a.splineLatValid then
   s.laneLatched=true; s.laneLogged=false
   s.laneMeters=g.offsetSign~=0 and abs(a.splineLat)>=K.laneMin and a.splineLat or 0
  end
  s.lane=s.laneMeters~=0 and laneTarget(s,a,row,g) or 0; s.laneSeen=now; s.laneActive=s.lane~=0
  if s.laneActive then s.offset=s.lane; s.filtered=s.lane; s.velocity=0 end
  return s.lane
 end
 if s.lane==0 then return 0 end
 s.laneActive=true
 if not s.laneLogged then
  s.laneLogged=true; s.laneAt=now
  -- Relecture 2.0.4 (H1) : au plus K.laneLogMax lignes par départ (toutes les voitures tenues à la même image : la rafale
  -- remplissait la limite de K.logRate lignes par seconde et chassait les autres lignes de la seconde du départ) ; le
  -- total reste dans la ligne « depart: maintien de ligne ... maintenues ».
  local key=(e.startedAt or 0)+(e.launchAt or 0)
  if e.laneLogKey~=key then e.laneLogKey=key; e.laneLogCount=0 end
  if not K.laneLogMax or e.laneLogCount<K.laneLogMax then
   e.laneLogCount=e.laneLogCount+1
   U.log(e.log,now,'INFO',string.format('maintien de ligne: %s a %+.1f m de la trajectoire (decalage %+.2f)',a.name,s.laneMeters,s.lane),i)
  end
 end
 if s.alongside then s.laneSeen=now end
 -- Affinage 2.0.2 (départ en deux files) : place de la grille tenue jusqu'au premier freinage de la voiture elle-même
 -- (pédale au-delà de K.ruleBrake, hors freinage de l'app) ; ensuite le maintien ordinaire, relâché K.laneRelease s
 -- après la fin du freinage ou de la voiture à côté.
 if s.filesOn and not s.filesDone then
  -- Rapprochement du premier point de freinage (relevé au premier tour ou gardé pour le circuit), à K.startFilesMerge s :
  -- rendue à la trajectoire seulement dans un trou de la file de la trajectoire (aucune voiture sur la trajectoire de
  -- K.startFilesGapBack m derrière, ou K.startFilesGapTime s de rapprochement d'une voiture plus rapide, à K.startFilesGapAhead
  -- m devant) ; sinon tenue jusqu'au freinage. (Toutes rendues au
  -- même moment, essayé : les deux files se resserrent ensemble, 9 contacts au lieu de 1 sur le banc des départs.)
  local np=e.fl and FirstLap.nextPoint(e.fl,a,frame.length) or math.huge
  if np<=max(a.speed,K.firstLapSpeedMin)*K.startFilesMerge and frame.length>0 then
   local hole=true
   for j=1,frame.count do
    local c=frame.cars[j]
    if j~=i and c.valid and c.splineValid and (not c.splineLatValid or abs(c.splineLat)<K.laneMin+K.startFilesLineWidth) then
     local d=(((c.spline-a.spline)+0.5)%1-0.5)*frame.length
     if d>-max(K.startFilesGapBack,(c.speed-a.speed)*K.startFilesGapTime) and d<K.startFilesGapAhead then hole=false; break end
    end
   end
   if hole then s.filesDone=true; s.laneSeen=now-K.laneRelease end
  end
  -- 2.0.4 : pédale encore enfoncée sur la grille au feu vert : le premier freinage ne compte qu'après un lâcher du frein
  -- depuis le vert, ou au-delà de K.startFilesBrakeKmh (avant : files rendues au bout de K.laneRelease s, 1 s).
  if a.brake<=K.ruleBrake or a.kmh>=K.startFilesBrakeKmh then s.filesArmed=true end
  if s.filesDone then
  elseif s.filesArmed and a.brake>K.ruleBrake and a.brake>(s.appBrake or 0)+K.brakeEcho then s.filesDone=true; s.laneSeen=now
  else local target=laneTarget(s,a,row,g); if target~=0 then s.lane=target end; return s.lane end
 end
 if now-s.laneSeen<K.laneRelease or a.brake>K.ruleBrake then
  local target=laneTarget(s,a,row,g); if target~=0 then s.lane=target end
  return s.lane
 end
 s.laneActive=false
 U.log(e.log,now,'INFO',string.format('maintien de ligne: %s rendu apres %.1f s, ecart mesure %+.1f m',a.name,now-s.laneAt,(a.splineLat or 0)-s.laneMeters),i)
 s.lane=0
 return 0
end
-- 2.1.0s (demande du pilote du 10 décembre) : déboîtement au départ arrêté (course), voir src/config.lua (sd…). Positions
-- en mètres dans le sens du décalage (comme laneTarget : décalage = mètres / largeur du côté) ; voisine à y = -lat
-- (sideFree : côté +1 = lat < 0). Rend le décalage voulu (s.lane, s.laneActive : chemin du maintien de ligne, qui passe
-- l'attente sur la grille et la remise à zéro du départ, sans la borne ordinaire) ou nil.
local function dodgeWidth(a,m,g,which)
 local right=m*g.offsetSign>0
 if which==1 then return right and a.rightAhead or a.leftAhead end
 if which==2 then return right and a.rightAhead2 or a.leftAhead2 end
 return right and a.rightWidth or a.leftWidth
end
M.dodgeWidth=dodgeWidth -- 2.0.9 : par M dans la boucle de pilotage (limite des upvalues)
-- MX-5 au Red Bull Ring, 23 décembre à 15 h 24 (le pilote : « elles sont côte à côte, il n'y a que deux lignes, mais on peut mettre au
-- moins trois voitures côte à côte largement » ; replay : deux files à 0 et +4 m, 7 m libres à droite) : un côté était compté pour
-- K.reachSideMax m au plus, à cause des circuits qui comptent leurs dégagements. Sortie de file : toute la route, jusqu'à K.roadMax m
-- de large en tout (206 tracés mesurés : 11 m en médiane, 32 au-dessus de 14 m), jamais moins que K.reachSideMax m du côté.
-- Bouchon dans un virage : lent, et de l'adhérence de reste.
function M.jammed(a) return a.kmh<=K.qsJamKmh and abs(a.yawRate or 0)*(a.speed or 0)<=K.qsLatMax end
function M.sideCap(a,m,g) return max(K.reachSideMax,K.roadMax-(dodgeWidth(a,-m,g,0) or 0)) end
local function dodgeEdge(a,m,g,wide)
 local w=min(dodgeWidth(a,m,g,0) or 0,wide and M.sideCap(a,m,g) or K.reachSideMax)
 local w1,w2=dodgeWidth(a,m,g,1),dodgeWidth(a,m,g,2)
 if (w1 or 0)>0 then w=min(w,w1) end
 if (w2 or 0)>0 then w=min(w,w2) end
 return w-a.width*0.5-K.sdEdge,dodgeWidth(a,m,g,0) or 0
end
-- 2.0.9 (relecture) : seules les voisines du côté visé, au-delà du flanc de l'IA, ferment le trajet (avant : la
-- suiveuse de la même file et la voiture devant la cible bloquaient presque tout déboîtement).
local function dodgeClear(frame,row,a,dy,skip)
 local lo,hi=min(0,dy),max(0,dy)
 local sg=dy>=0 and 1 or -1
 for j=1,row.count do
  local n=row.neighbors[j]
  if n.index~=skip and -n.lat*sg>a.width*0.5 then
   local b=frame.cars[n.index]
   local back=a.length+K.sdBack+max(0,n.long<0 and n.sa or 0)/3.6*K.sdBackTime
   if n.long>=-back and n.long<=K.sdAhead then
    local y=-n.lat; local half=((b and b.width) or a.width)*0.5+a.width*0.5+K.sdMargin
    if y+half>lo and y-half<hi then return false end
   end
  end
 end
 return true
end
-- 2.2.0 (départ du 23 décembre au Red Bull Ring : deux files à 6-7 m l'une de l'autre, 7 déboîtements sur 7 abandonnés en 0,1 à 0,7 s ;
-- le côté est dit occupé dès qu'une voiture y roule à moins de 5,5 m) : vraie place. Chaque voiture à hauteur de ce côté doit garder
-- K.sdThree m de flanc à flanc une fois le déplacement dy fait ; côté dit occupé sans voiture vue à hauteur : occupé.
local function dodgeSide(frame,row,a,d,dy,margin)
 if not margin and sideFree(row,d) then return true end
 local seen=false
 for j=1,row.count do
  local n=row.neighbors[j]
  -- Le côté est aussi dit occupé par une voiture en diagonale (jusqu'à une quinzaine de mètres) : vue, mais pas à hauteur.
  if abs(n.long)<=K.sdSeen and -n.lat*d>a.width*0.5 then
   local b=frame.cars[n.index]; seen=true
   if abs(n.long)<=a.length+1 and (-n.lat-dy)*d<((b and b.width) or a.width)*0.5+a.width*0.5+(margin or K.sdThree) then return false end
  end
 end
 return seen or margin~=nil and sideFree(row,d)
end
-- 2.2.0 (remarque du pilote du même jour : « les deux voitures de devant ont ralenti, il aurait dû passer au milieu ») : couloir libre
-- entre toutes les voitures devant, à K.sdLook m au plus, et non plus à côté de la seule voiture suivie (celles d'une file sont
-- décalées de 1 à 2 m entre elles : le point visé tombait sur la suivante). Bornes : bords de la piste, voitures à hauteur (K.sdThree m
-- de flanc à flanc) et voitures qui arrivent de l'arrière. Rend la position visée (m) : le milieu du couloir s'il est étroit,
-- sinon juste assez à côté ; nil si aucun couloir. aim : position visée à l'image d'avant (le même couloir est gardé).
local dodgeBusy={}
local function dodgeLane(frame,row,a,g,yMe,aim,near,wide,open)
 local margin=aim and K.sdHold or K.sdThree -- engagée : marge réduite, elle va au bout
 local lo,hi=-dodgeEdge(a,-1,g,wide),dodgeEdge(a,1,g,wide)
 local n1,seenL,seenR=0,false,false
 for j=1,row.count do
  local n=row.neighbors[j]; local b=frame.cars[n.index]; local y=yMe-n.lat; local half=((b and b.width) or a.width)*0.5+a.width*0.5+margin
  local back=a.length+(wide and K.qsBack or K.sdBack)+max(0,n.sa or 0)/3.6*K.sdBackTime
  if abs(n.long)<=K.sdSeen and abs(n.lat)>a.width*0.5 then if y>yMe then seenR=true else seenL=true end end
  -- Voiture juste devant dans l'axe, pare-chocs à moins d'un mètre : toujours un obstacle à contourner (départ de 11 h 50 : à 2 m d'elle, abandon).
  if (abs(n.long)<=a.length+1 or n.long<0 and n.long>=-back) and not (n.long>0 and abs(n.lat)<=a.width*0.5) then
   if abs(n.lat)>a.width*0.5 then
    if y>yMe then hi=min(hi,y-half) else lo=max(lo,y+half) end
   end
  elseif n.long>0 and n.gap<=K.sdLook and (n.sa or 0)>=-K.sdHeldSa then dodgeBusy[2*n1+1]=y-half; dodgeBusy[2*n1+2]=y+half; n1=n1+1 end
 end
 if not sideFree(row,1) and not seenR then hi=min(hi,yMe) end
 if not sideFree(row,-1) and not seenL then lo=max(lo,yMe) end
 -- open : personne à moins de K.sdLook m devant, mais une voiture qu'on va rattraper : la place visée, entre les bords.
 if n1==0 and open and (aim or near) and hi-lo>2*K.sdSpare then return U.clamp(aim or near,lo+K.sdSpare,hi-K.sdSpare) end
 if n1==0 or hi<=lo then return nil end
 local ref=aim or near or yMe; local best,cost=nil,math.huge
 for k=0,2*n1+1 do
  -- Départs possibles : chaque bord d'une voiture devant, et les deux bornes.
  local from=k<2*n1 and dodgeBusy[k+1] or k==2*n1 and lo or hi
  if from>=lo-1e-6 and from<=hi+1e-6 then
   local bottom,top=lo,hi; local ok=true
   for q=0,n1-1 do
    local p1,p2=dodgeBusy[2*q+1],dodgeBusy[2*q+2]
    if from>p1+1e-6 and from<p2-1e-6 then ok=false; break end
    if p2<=from+1e-6 then bottom=max(bottom,p2) elseif p1>=from-1e-6 then top=min(top,p1) end
   end
   if ok and top>=bottom then
    local y=top-bottom<=2*K.sdSpare and (top+bottom)*0.5 or U.clamp(ref,bottom+K.sdSpare,top-K.sdSpare)
    local c=abs(y-ref); if c<cost then best,cost=y,c end
   end
  end
 end
 return best
end
M.dodgeLane=dodgeLane
-- Couloir perdu un instant : la position visée est gardée K.sdPatience s, tant qu'aucune voiture à hauteur ne la ferme.
function M.keepLane(frame,row,a,dy,s,now)
 s.sdLostAt=s.sdLostAt or now
 return now-s.sdLostAt<=K.sdPatience and dodgeSide(frame,row,a,dy>=0 and 1 or -1,dy,K.sdHold)
end
local function dodgeLog(e,now,text,i)
 local key=(e.startedAt or 0)+(e.launchAt or 0)
 if e.sdLogKey~=key then e.sdLogKey=key; e.sdLogCount=0 end
 if e.sdLogCount<K.sdLogMax then e.sdLogCount=e.sdLogCount+1; U.log(e.log,now,'INFO',text,i) end
end
-- 2.0.9 (relecture, coût) : distance au prochain point de freinage appris, une fois par image et par IA ; proche =
-- à moins de lead s à la vitesse actuelle.
local function nextPointNear(e,s,a,frame,now,lead)
 if not e.fl then return false end
 if s.npAt~=now then s.npAt=now; s.np=FirstLap.nextPoint(e.fl,a,frame.length) end
 return s.np<math.huge and s.np<=max(a.speed,1)*lead
end
M.nextPointNear=nextPointNear
-- 2.0.9 (relecture, coût) : fin d'un déboîtement hors de startDodge (pas de fermeture créée à chaque appel).
local function dodgeStop(e,s,a,now,i,yMe,reason)
 s.sdOn=false; s.lane=0; s.laneActive=false
 e.stats.startDodgeEnd=(e.stats.startDodgeEnd or 0)+1
 dodgeLog(e,now,string.format('depart: deboitement de %s fini (%s) apres %.1f s, a %+.1f m de la trajectoire',a.name or '?',reason,now-(s.sdAt or now),yMe),i)
 return nil
end
local SIDES={1,-1}
-- Spa, 23 décembre à 17 h 32 (le pilote : « il aurait pu se mettre à droite et doubler pas mal de voitures ») : longueur libre devant
-- la place visée y, K.sdRunMax m au plus : entre deux côtés possibles, celui où l'on double le plus de voitures passe d'abord.
function M.laneRun(frame,row,a,yMe,y,skip)
 local run=K.sdRunMax
 for j=1,row.count do
  local n=row.neighbors[j]; local b=frame.cars[n.index]
  if n.index~=skip and n.long>0 and n.gap<run and abs((yMe-n.lat)-y)<((b and b.width) or a.width)*0.5+a.width*0.5 then run=max(0,n.gap) end
 end
 return run
end
local function dodgeStep(e,s,a,row,g,frame,now,i,elapsed,ownBrake)
 local key=(e.startedAt or 0)+(e.launchAt or 0)
 if s.sdKey~=key then s.sdKey=key; s.sdStayAt=nil; s.sdOn=false; s.sdCount=0; s.sdArmAt=nil; s.sdPast=nil; s.sdNoted=nil end
 if g.offsetSign==0 or (a.leftWidth or 0)<=0 or (a.rightWidth or 0)<=0 then s.sdOn=false; return nil end
 local yMe=a.splineLatValid and a.splineLat or s.offset*dodgeWidth(a,s.offset,g,0)
 -- 2.0.9 (relecture) : jamais sous drapeau jaune, neutralisation ou drapeau rouge.
 local flag=s.yellow or e.incidents.neutral or e.incidents.red
 -- 2.2.0 (journaux de cinq départs du 23 décembre : 6 déboîtements sur 7 finis « freinage » en 0,0 à 0,4 s, et l'IA n'en cherchait plus) :
 -- coup de frein derrière une voiture, premier freinage encore à K.sdHeldLead s au moins : ni fin du déboîtement, ni fin de la recherche.
 local far=e.fl and M.gate(e,s,a,frame,now,i)>=max(a.speed,1)*K.sdHeldLead or false
 local corner=a.kmh>=K.launchBrakeKmh and ownBrake>K.ruleBrake and not far
 if s.sdOn then
  if flag then return dodgeStop(e,s,a,now,i,yMe,'drapeau') end
  if elapsed>=K.sdMax then return dodgeStop(e,s,a,now,i,yMe,'duree') end
  if corner then s.sdPast=true; return dodgeStop(e,s,a,now,i,yMe,'freinage') end
  local n=nil
  for j=1,row.count do if row.neighbors[j].index==s.sdFront then n=row.neighbors[j] end end
  if not n or n.long<-(a.length) then return dodgeStop(e,s,a,now,i,yMe,'passee') end
  local b=frame.cars[s.sdFront]
  local target=(yMe-n.lat)+s.sdSide*(((b and b.width) or a.width)*0.5+a.width*0.5+K.sdClear)
  local edge=dodgeEdge(a,target,g,true)
  if target*s.sdSide>0 and abs(target)>edge then target=s.sdSide*max(0,edge) end
  -- Déboîtement engagé dans un couloir (dodgeLane) : suivi image par image ; sinon point à côté de la voiture suivie, puis couloir.
  local shut=s.sdAim~=nil or abs(target-yMe)>0.3 and not dodgeSide(frame,row,a,s.sdSide,target-yMe) or not dodgeClear(frame,row,a,target-yMe,s.sdFront)
  if shut and far then
   local lane=dodgeLane(frame,row,a,g,yMe,s.sdAim or target,nil,true)
   if lane then s.sdAim=lane; s.sdLostAt=nil; target=lane; shut=false
   elseif s.sdAim and M.keepLane(frame,row,a,s.sdAim-yMe,s,now) then target=s.sdAim; shut=false end
  end
  if shut then
   -- Trajet fermé : ligne tenue là où elle est, épisode fini (jamais de retour à travers une voisine : M.lateral).
   e.stats.startDodgeAbort=(e.stats.startDodgeAbort or 0)+1
   s.sdOn=false; s.laneActive=false; s.lane=0; s.sdStayAt=now; s.sdStayOff=s.offset
   dodgeLog(e,now,string.format('depart: deboitement de %s abandonne (trajet ferme) a %+.1f m',a.name or '?',yMe),i)
   return s.offset
  end
  local w=dodgeWidth(a,target,g,0)
  local off=w>0 and U.clamp(target/w,-1,1) or 0
  if s.zone and s.zone.maxOffset then off=U.clamp(off,-s.zone.maxOffset,s.zone.maxOffset) end
  s.lane=off; s.laneActive=true; s.sdWay=now
  return off
 end
 -- Déclencheur. 2.0.9 (relecture) : fini pour le départ au premier freinage lancé ou près du premier point de freinage,
 -- quel que soit le trafic (avant : seulement si une voiture à rattraper était là au même moment).
 if elapsed>=K.sdArm and (corner or e.fl and nextPointNear(e,s,a,frame,now,K.sdBrakeLead)) then s.sdPast=true end
 if s.sdPast or flag or s.softStyle then s.sdArmAt=nil; return nil end -- 2.1.0v : départ doux, aucun déboîtement
 local f=row.front>0 and row.neighbors[row.front] or nil
 -- 2.2.0 (demande du pilote du 23 décembre : « une voiture qui est derrière une autre est trop prudente si ça ralentit devant, alors
 -- qu'elle devrait passer sur le côté […] dès qu'il a de la place, il doit toujours passer » ; mesuré à Monza : 12 IA à 8 m derrière une
 -- autre, à la même vitesse, pied levé, 4 m libres à côté, aucun déboîtement) : une IA retenue (pied levé ou frein derrière l'autre,
 -- même vitesse) déboîte sans exiger d'élan, tant que le premier freinage est à K.sdHeldLead s au moins ; côté libre exigé comme avant.
 local near=f and f.gap>=K.sdGapMin and f.gap<=K.sdGap and abs(f.lat)<a.width; local fc=near and frame.cars[f.index] or nil
 -- MX-5, 23 décembre à 16 h 08 (le pilote : « il a ralenti plein de fois alors qu'il a eu beaucoup d'opportunités de passer devant ») :
 -- IA d'AC à demi-gaz à 7 m derrière une autre, qui s'éloigne donc de 6 à 8 km/h : retenue quand même, à K.sdNear m au plus.
 local held=fc and f.sa<K.sdSa and f.sa>=-(f.gap<=K.sdNear and K.sdNearSa or K.sdHeldSa) and a.kmh>=K.sdHeldKmh and (a.gas or 1)<=K.sdHeldGas and far or false
 if held then s.sdHeldAt=s.sdHeldAt or now else s.sdHeldAt=nil end
 local ok=near and frame.started and (s.sdCount or 0)<K.sdEpisodes and elapsed>=0 and elapsed<K.sdMax and a.kmh>=K.sdKmh and (ownBrake<=K.ruleBrake or far)
  and (f.sa>=K.sdSa or held and now-s.sdHeldAt>=K.sdHeldTime)
 if not ok then s.sdArmAt=nil; return nil end
 s.sdArmAt=s.sdArmAt or now
 if now-s.sdArmAt<K.sdArm then return nil end
 local b=frame.cars[f.index]
 local yFront=yMe-f.lat
 local half=((b and b.width) or a.width)*0.5+a.width*0.5+K.sdClear
 local best,bestRoom,bestTarget,bestRun=nil,-math.huge,0,0
 for _,d in ipairs(SIDES) do
  local target=yFront+d*half
  local edge=dodgeEdge(a,target,g,true) -- 2.2.0 : Spa, 23 décembre à 17 h 32 : 12 m libres à droite, jamais vus (6 m au plus de la trajectoire)
  local room=target*d>0 and edge-abs(target) or edge
  if room>=0 and dodgeSide(frame,row,a,d,target-yMe) and dodgeClear(frame,row,a,target-yMe,f.index) then
   local run=M.laneRun(frame,row,a,yMe,target,f.index)
   if not best or run>bestRun+K.sdRunStep or run>=bestRun-K.sdRunStep and room>bestRoom then best,bestRoom,bestTarget,bestRun=d,room,target,run end
  end
 end
 s.sdAim=nil; s.sdLostAt=nil
 if not best then
  local lane=far and dodgeLane(frame,row,a,g,yMe,nil,nil,true) or nil -- 23 décembre, 16 h 25 : toute la largeur de la route aussi au départ
  if lane and abs(lane-yMe)>K.sdSpare then s.sdAim=lane; best=lane>yMe and 1 or -1; bestTarget=lane; bestRoom=0 end
 end
 if not best then
  if not s.sdNoted then
   s.sdNoted=true; e.stats.startDodgeNone=(e.stats.startDodgeNone or 0)+1
   dodgeLog(e,now,string.format('depart: %s reste derriere %s a %.0f m, aucun cote libre (bords %.1f / %.1f m)',a.name or '?',b and b.name or '?',f.gap,a.leftWidth or 0,a.rightWidth or 0),i)
  end
  return nil
 end
 s.sdOn=true; s.sdSide=best; s.sdFront=f.index; s.sdAt=now; s.sdCount=(s.sdCount or 0)+1; s.sdArmAt=nil; s.sdNoted=nil
 e.stats.startDodge=(e.stats.startDodge or 0)+1
 dodgeLog(e,now,string.format('depart: %s deboite (%s) pour passer %s, %.0f km/h de plus a %.0f m, vers %+.1f m (place %.1f m)',a.name or '?',best>0 and 'droite' or 'gauche',b and b.name or '?',f.sa,f.gap,bestTarget,bestRoom),i)
 local w=dodgeWidth(a,bestTarget,g,0)
 local off=w>0 and U.clamp(bestTarget/w,-1,1) or 0
 if s.zone and s.zone.maxOffset then off=U.clamp(off,-s.zone.maxOffset,s.zone.maxOffset) end
 s.lane=off; s.laneActive=true; s.sdWay=now
 return off
end
-- Départ du 23 décembre à 16 h 30 (le pilote : « il a hésité gauche-droite ») : déboîtement à droite, trajet fermé, puis retour sur la ligne,
-- à gauche. Trajet fermé : sa place gardée K.sdStay s, un nouveau déboîtement cherché de là ; jamais au freinage ni sous drapeau.
local function startDodge(e,s,a,row,g,frame,now,i,elapsed,ownBrake)
 local off=dodgeStep(e,s,a,row,g,frame,now,i,elapsed,ownBrake)
 if off then return off end
 if s.sdStayAt and now-s.sdStayAt<K.sdStay and now>=s.sdStayAt and not s.sdPast and not (s.yellow or e.incidents.neutral or e.incidents.red) then
  s.lane=s.sdStayOff; s.laneActive=true; return s.sdStayOff
 end
 s.sdStayAt=nil; return nil
end
M.startDodge=startDodge
-- 2.2.0 (remarque du pilote du 23 décembre, départ de 11 h 46 : « au premier virage ça ralentissait, elle restait derrière les autres
-- voitures alors qu'elle avait la possibilité de passer sur le côté et de doubler » ; journal : dix IA retenues 2 à 5 s dans la file, 2,4 à
-- 3,7 m libres à droite) : le couloir du départ (dodgeLane) cherché aussi au freinage du premier virage et dans la file qui suit,
-- pendant K.qsTime s : une IA bloquée derrière une autre se met dans l'espace libre à côté, et y reste tant qu'il est ouvert.
-- Jamais commencé en plein braquage (K.qsCorner), ni sous drapeau. Rend le décalage voulu, ou nil.
-- Étendu le même jour à toute la course (« dans tous les virages, il voit les autres ralentir devant, il a trop de prudence, il attend
-- derrière alors qu'il pourrait se faufiler sur le côté ; tant qu'il est sur la piste, il faut qu'il passe ») : hors de la fenêtre du
-- départ, seulement derrière une voiture plus lente que sa propre allure à cet endroit (K.qsPace km/h, pendant K.qsRaceTime s) ou, allure
-- encore inconnue, dont il se rapproche ; au plus K.qsMax s de suite, puis K.qsRest s de repos.
-- Et (départ de 11 h 58 : « une grande file à gauche, toutes les IA alignées, alors qu'elles auraient pu se déboîter à droite pour faire
-- l'intérieur ») : à l'approche d'un virage (freinage dans K.diveLate à K.diveEarly s), une IA dans une file prend l'intérieur s'il est
-- libre, même si celle de devant n'est pas plus lente ; la suivante voit la place prise et garde l'autre file.
function M.sideLog(e,now,text,i)
 if e.qsSession~=e.startedAt then e.qsSession=e.startedAt; e.qsLines=0 end
 if (e.qsLines or 0)<K.heldLines then e.qsLines=(e.qsLines or 0)+1; U.log(e.log,now,'INFO',text,i) end
end
function M.queueSide(e,s,a,row,g,frame,now,i,p)
 local key=(e.startedAt or 0)+(e.launchAt or 0)
 if s.qsKey~=key then s.qsKey=key; s.qsOn=false; s.qsCount=0; s.qsArmAt=nil end
 local yMe=a.splineLatValid and a.splineLat or s.offset*dodgeWidth(a,s.offset,g,0)
 local f=row.front>0 and row.neighbors[row.front] or nil
 local shut=s.yellow or e.incidents.neutral or e.incidents.red or g.offsetSign==0 or (a.leftWidth or 0)<=0 or (a.rightWidth or 0)<=0 or a.kmh<K.qsKmh
 local early=now-(s.startOpenOffAt or -math.huge)<=K.qsTime and e.launchStanding==true
 local lane=nil
 if s.qsOn then
  if not shut and (early or now-(s.qsAt or now)<=K.qsMax) then
   local chase=false; if s.qsDive then for j=1,row.count do local n=row.neighbors[j]; if n.index==s.qsDive and n.long>-a.length then chase=true end end end
   lane=dodgeLane(frame,row,a,g,yMe,s.qsAim,nil,true,chase)
   if lane then s.sdLostAt=nil elseif s.qsAim and M.keepLane(frame,row,a,s.qsAim-yMe,s,now) then lane=s.qsAim end
  end
  if not lane then
   s.qsOn=false; s.lane=0; s.laneActive=false; s.qsAim=nil; s.qsNext=now+(early and K.sdArm or K.qsRest); s.qsBackAt=now
   M.sideLog(e,now,string.format('virage: %s reprend sa ligne apres %.1f s a cote de la file',a.name or '?',now-(s.qsAt or now)),i)
   return s.offset
  end
 else
  -- Même jour (« s'il y a un trou de libre quelque part sur la piste, il faut toujours qu'il le prenne ; si ça commence à bouchonner devant,
  -- il faut toujours prendre un espace libre sur les côtés ») : 15 IA sur 20 en file à l'approche du premier virage, pied levé, 3 à 4 m
  -- libres. Le frein pas encore touché, l'approche n'est pas finie (point estimé trop tôt au premier tour) ; intérieur pris : n'importe
  -- quelle place libre ; en virage aussi dans un bouchon (K.qsJamKmh km/h au plus, K.qsLatMax m/s² en travers au plus).
  -- Virage 3 du Red Bull Ring, 23 décembre à 16 h 31 (le pilote : « il aurait pu se positionner à l'intérieur, il s'est gardé à l'extérieur, du
  -- coup il a perdu du temps ») : 60 km/h plus vite, encore à 30 m, puis freinage : portée allongée de K.diveCatch s de rapprochement.
  local reach=K.qsGap+max(0,f and f.sa or 0)/3.6*K.diveCatch
  local close=not shut and f and f.gap>=0 and f.gap<=reach and abs(f.lat)<a.width and f.sa>=-K.sdHeldSa and now>=(s.qsNext or 0)
  local straight=(a.corner or 1)>=K.qsCorner; local held=close and (straight or M.jammed(a))
  local free=(s.freePace or 0)*3.6; local fc=held and frame.cars[f.index] or nil
  if held then
   if fc.player or fc.pit or f.gap>K.qsGap then held=false
   elseif early or free<=0 then held=(a.gas or 1)<=K.sdHeldGas
   else held=fc.kmh<=free-K.qsPace and a.kmh<=free-K.qsPace*0.5 end
  end
  local dive,any=0,false
  if not held and p and close and straight and f.index~=frame.player then
   local t=M.gate(e,s,a,frame,now,i)/max(a.speed,1)
   if (t>=K.diveLate or (a.brake or 0)<=K.ruleBrake) and t<=K.diveEarly then dive=M.insideSideTest(e,s,a,f,frame,p,'C',g,now) or 0; any=dive==0 and f.sa>=0 and f.gap<=K.qsGap and (a.brake or 0)<=K.ruleBrake end
  end
  if not held and dive==0 and not any then s.qsArmAt=nil; s.qsWhy=shut and 'fermee' or not close and 'pas dans la file' or not straight and 'virage' or 'pas gene'; return nil end
  s.qsArmAt=s.qsArmAt or now; if now-s.qsArmAt<(early and K.sdArm or K.qsRaceTime) then return nil end
  lane=dodgeLane(frame,row,a,g,yMe,nil,dive~=0 and yMe+dive*K.diveMove or nil,true,dive~=0)
  if dive~=0 and (not lane or (lane-yMe)*dive<K.qsMove) then lane=dodgeLane(frame,row,a,g,yMe,nil,nil,true); dive=0 end -- intérieur pris : une autre place libre sur la largeur
  if not lane or abs(lane-yMe)<K.qsMove or abs(lane-yMe)>K.qsReach then s.qsWhy=not lane and 'aucun couloir' or 'couloir trop loin'; return nil end
  s.qsWhy=nil
  local b=frame.cars[f.index]; s.qsOn=true; s.qsAt=now; s.qsDive=dive~=0 and f.index or nil; s.sdLostAt=nil; s.qsCount=(s.qsCount or 0)+1; e.stats.queueSide=(e.stats.queueSide or 0)+1
  M.sideLog(e,now,string.format(dive~=0 and 'virage: %s prend l interieur derriere %s (%.0f m, %+.1f m, %.0f km/h)' or 'virage: %s sort de la file derriere %s (%.0f m), passe a cote (%+.1f m, %.0f km/h)',a.name or '?',b and b.name or '?',f.gap,lane-yMe,a.kmh),i)
 end
 s.qsAim=lane
 local w=dodgeWidth(a,lane,g,0); local off=w>0 and U.clamp(lane/w,-1,1) or 0
 if s.zone and s.zone.maxOffset then off=U.clamp(off,-s.zone.maxOffset,s.zone.maxOffset) end
 s.lane=off; s.laneActive=true; s.sdWay=now
 return off
end
function M.lateral(s,desired,row,a,p,g,dt,now)
 local intended,frozen=desired,desired==s.offset
 if not s.laneActive then desired=M.reachable(s,a,p,g,desired) end
 local delta=desired-s.offset
 local way=(s.sdOn or s.qsOn) and s.sdWay==now -- déboîtement au départ : place mesurée cette image (dodgeSide, dodgeClear)
 local blocked=not way and (delta<0 and row.left or delta>0 and row.right)
 local factor=1; local emergency=false
 if blocked then
  s.blocked=s.blocked+dt; s.velocity=0; s.filtered=s.offset; s.holdWhy='cote occupe'
  if s.blocked<K.blockedRelease then return s.offset end
  -- Recule seulement dans le côté libre, sans traverser la ligne centrale.
  local retreat=s.offset<0 and not row.right or s.offset>0 and not row.left
  if not retreat then return s.offset end
  desired=0; delta=desired-s.offset; factor=p.emergencyReleaseFactor; emergency=true
 else s.blocked=0 end
 if delta==0 then s.velocity=0; return s.offset end
 -- Correctif 1.61 : zigzag du tour de formation, rampe plus vive (K.formWeaveRampMult).
 if s.formWeave and not s.laneActive then factor=K.formWeaveRampMult end
 -- Affinage 1.63 (Sepang) : cession au drapeau bleu en course (s.blueFull) : rampe plus vive.
 if s.blueFull and (s.state=='YIELD_IN' or s.state=='YIELD_HOLD') then factor=factor*K.blueRampMult end
 -- Affinage 1.63 (courses du 13 novembre : attaquants à 0,44 du décalage voulu 0,60 au plus, aspiration perdue en
 -- déboîtant lentement) : en course, attaquant qui déboîte ou tient le côté, ligne droite et côté libre : rampe plus vive.
 if K.attackRampMult and s.attackRamp and (s.state=='OVT_IN' or s.state=='OVT_HOLD') then factor=factor*K.attackRampMult end
 -- Plafond anti-zigzag (PDR §7.5) : seules les manœuvres comptent. La variation lente de la ligne en conduite libre
 -- et le retour à la ligne pendant le repos imposé ne sont pas des changements de direction.
 local maneuver=s.state~='DRIVE' and s.state~='IDLE'
 -- Beta 1.29 (bilan des journaux du 2 novembre : 1225 des 3780 changements notés, 38 %, venaient de la borne) : le côté
 -- compté est celui que vise la manœuvre, pas la cible bornée par la largeur ; dans un virage, la borne retombe presque
 -- à zéro et passait pour un retour à la ligne, puis un nouveau départ du même côté. Le repos de 20 s qui suivait
 -- coupait cessions et dépassements.
 -- Beta 1.47 : cession au drapeau bleu ni retenue ni comptée (céder au plus rapide passe avant le plafond).
 if maneuver and not directionAllowed(s,emergency and desired or intended,now,p,emergency or s.state=='CALM' or s.state=='AVOID' or s.yieldBlue and yieldStates[s.state],intended,frozen) then s.velocity=0; s.filtered=s.offset; return s.offset end
 local rate=p.rampSpeed*U.clamp(K.lateralSpeedBase/max(a.kmh,K.lateralSpeedFloor),K.lateralRateMin,K.lateralRateMax)*factor
 -- Affinage 2.0.4 (pilote, 17 novembre : « plein de petits coups de volant », un droite franc puis un gauche franc) :
 -- zigzag du tour de formation : vitesse, montée et lissage propres (K.formWeaveSpeed, K.formWeaveAccel,
 -- K.formWeaveTau), jamais les réglages latéraux du profil (0,45 et 2 en course : le zigzag n'atteignait jamais sa cible).
 local accel,tau=p.rampAccel,p.lowPassTau
 if s.formWeave and not s.laneActive and K.formWeaveSpeed then rate=max(rate,K.formWeaveSpeed); accel=max(accel,K.formWeaveAccel); tau=min(tau,K.formWeaveTau) end
 local velocity=U.sign(delta)*rate
 s.velocity=U.approach(s.velocity,velocity,accel*dt)
 s.filtered=U.ema(s.filtered,desired,dt,tau)
 local candidate=U.approach(s.offset,s.filtered,abs(s.velocity)*dt)
 local nextOffset=U.clamp(candidate,min(s.offset,desired),max(s.offset,desired))
 -- Dernière barrière, valable aussi pour les retours au centre et les dépassements annulés.
 if not way and (nextOffset<s.offset and row.left or nextOffset>s.offset and row.right) then return s.offset end
 s.offset=nextOffset
 return s.offset
end
-- Joueur à la hauteur d'une autre voiture, ou qui en rattrape une dans sa file : son écart n'invite pas à passer
-- (une IA déjà passée qui s'éloigne ou roule à son allure n'empêche pas l'invitation de la suivante).
local busyRel={}
local function busy(frame,player,i)
 local a=frame.cars[player]
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=player and j~=i and b.valid and not b.pit then
   local r=P.relative(a,b,frame.length,busyRel)
   if r.same and (abs(r.long)<=(a.length+b.length)*0.5 or r.long>0 and r.gap<K.inviteClear and abs(r.lat)<=K.latPass and r.sa>=K.inviteSa) then return true end
  end
 end
 return false
end
M.busyOf=busy -- 2.1.0 (garde LuaJIT) : appelée par M.step comme champ de M.
-- fleet : allure médiane de la classe à chaque endroit (module delta), pour estimer l'allure libre là où l'IA n'a jamais
-- roulé seule (rythme relatif appris ailleurs, au moins K.paceRatioMin endroits).
local function pace(s,a,row,dt,p,fleet,bins)
 local bin=Delta.bin(a.spline,bins)
 -- Allure habituelle apprise seulement en conduite libre : jamais sous drapeau jaune, neutralisation ou espacement.
 -- Beta 1.52 : ni hors d'un tour lancé en essais et qualifications (tour de sortie, refroidissement, tour de rentrée :
 -- s.qualiNoLearn, posé par src/quali.lua pour les IA seulement) ; l'allure dérivait vers le bas.
 -- 2.0.6 (passe 32, r1130) : ni après le point d'une zone gardée dans son étendue (s.dangerKeptIn), ni dans l'étendue
 -- d'une zone gardée hors de la fenêtre du départ (s.dangerKeptOut) ; image d'avant.
 local keptTail=s.dangerKeptOut or s.dangerKeptIn and U.spline(a.spline-(s.dangerKeptPoint or 0))>=0
 -- 2.0.6 (passe 33, Q3 b) : conduite libre de cette image (règle de l'allure apprise, hors étendue d'une zone gardée) :
 -- passages comptés pour la vitesse de repli des zones gardées (src/engine.lua) ; mêmes conditions, autre ordre.
 s.paceFree=not s.dangerCapped and not s.trafficApplied and not s.yellow and not s.qualiNoLearn and not a.offtrack and not a.pit and a.splineValid and s.lapseUntil<=0 and row.free and s.state=='DRIVE'
 if not keptTail and s.state=='DRIVE' and row.free and s.lapseUntil<=0 and a.splineValid and not a.pit and not a.offtrack and not s.qualiNoLearn and not s.yellow and not s.trafficApplied and not s.dangerCapped then
  local old=s.pace[bin]
  if old==0 then s.paceCount=s.paceCount+1; s.paceMean=(s.paceMean*(s.paceCount-1)+a.speed)/s.paceCount; s.pace[bin]=a.speed
  else local v=old+(a.speed-old)*K.paceAlpha; s.pace[bin]=v; s.paceMean=s.paceMean+(v-old)/max(1,s.paceCount) end
  local median=fleet and fleet[bin] or 0
  if median>0 then
   local ratio=a.speed/median
   s.paceRatio=s.paceRatioCount>0 and s.paceRatio+(ratio-s.paceRatio)*K.paceRatioAlpha or ratio; s.paceRatioCount=s.paceRatioCount+1
   -- Fusion 1.42 : rythme de longue durée (IA anormalement lente) borné, une flotte encore apprise au départ arrêté
   -- (voitures à l'accélération) ne gonfle plus l'allure habituelle d'une IA.
   ratio=U.clamp(ratio,K.paceRatioLow,K.paceRatioHigh)
   -- Beta 1.41 : rythme relatif de longue durée, figé dès que l'IA roule anormalement lente (moteur) : la référence d'une
   -- IA endommagée reste son allure d'avant les dégâts.
   if s.abnormalFor==0 then s.longRatio=s.longRatioTime>0 and U.ema(s.longRatio,ratio,dt,K.longRatioTau) or ratio; s.longRatioTime=s.longRatioTime+dt end
  end
 end
 local free=s.pace[bin]
 if free==0 and fleet and s.paceRatioCount>=K.paceRatioMin and (fleet[bin] or 0)>0 then free=fleet[bin]*s.paceRatio end
 if free==0 and s.prior and (s.prior[bin] or 0)>0 then free=s.prior[bin]*(s.priorRatio or 1) end -- Beta 1.61 : src/pacemap.lua
 s.freePace=free
 if free>0 and a.speed<free*p.stuckPaceRatio then s.stuck=s.stuck+dt else s.stuck=0 end
end
local function lapOrClass(e,s,a,other,rel,p,profile)
 local laps=not C.solo(profile) and p.blueFlagEnabled and Classes.laps(a,other,rel,e.frame.length) or 0
 local upper=faster(p,e.states[other.slot],s)
 return laps,upper
end

-- A driver preparing a lap should never follow a faster car across the
-- track. In particular a nominal left-side pass can already be committed
-- to the right if the racing line runs next to the left-hand barrier.
function M.qualiSide(e,s,a,row,p,back,side)
 local state=e.states[back.index]
 local b=e.frame.cars[back.index]
 if not state or not b or back.gap<0 then return side,false end
 local committed=(state.state=='OVT_IN' or state.state=='OVT_HOLD') and state.target==a.slot and state.targetSide or 0
 if committed==0 and back.gap<45 and abs(a.yawRate or 0)*a.speed<K.inviteLatAccel
  and abs(b.yawRate or 0)*b.speed<K.inviteLatAccel and abs(back.lat)>=K.sideFollowerLat then
  committed=back.lat<0 and 1 or -1
 end
 if committed==0 or committed~=side then return side,false end
 -- With no usable space on the other side, leave the original line to the
 -- slower car. A predictable car is safer than a last-second change of side.
 if sideFree(row,-side) and not towards(back,-side) then
  local spare=sideRoom(s,a,p,e.runtimeG,-side)
  if spare and spare>=K.sideMinRoom then return -side,false end
 end
 return side,true
end

-- After holding the racing line for a committed passer, only open space
-- AWAY from it, and only once the road actually widens. Never switch
-- sides during an existing move or move towards another car.
function M.qualiWiden(e,s,a,row,_p,g,frame)
 if s.state=='YIELD_OUT' or s.yellow or e.incidents.neutral or e.incidents.red or a.brake>K.ruleBrake
   or a.pit or a.offtrack or g.offsetSign==0 or abs(s.offset-s.base)>0.08 then return end
 local other=e.states[s.target]
 if not other or other.target~=a.slot or (other.state~='OVT_IN' and other.state~='OVT_HOLD')
   or s.targetSide==0 or s.targetSide~=other.targetSide then return end
 local b=frame.cars[s.target]
 if not b or not b.valid or b.pit or b.offtrack or not e.quali.push[s.target] then return end
 local side=-s.targetSide
 if not sideFree(row,side) then return end
 local rel=P.find(row,s.target)
 if not rel or not rel.same or rel.long < -16 or rel.long>4 or rel.lat*side<1.6 then return end
 local right=side*g.offsetSign>0
 local w=right and a.rightWidth or a.leftWidth
 local near=right and a.rightAhead or a.leftAhead
 local far=right and a.rightAhead2 or a.leftAhead2
 if min(w or 0,near or 0,far or 0)<a.width*0.5+K.reachEdgeMargin+0.5 then return end
 s.qualiStay=false; s.yieldLine=false; s.targetSide=side; s.yieldSwapped=true
 s.qualiRoom=side
end

function M.spaceBeside(e,s,a,row,g)
 local side=s.qualiRoom
 if not side or not s.yieldQuali or s.targetSide~=side or s.state=='YIELD_OUT' or s.yellow
  or a.brake>K.ruleBrake or a.offtrack or e.incidents.neutral or e.incidents.red or not sideFree(row,side) then return s.offset end
 local rel=P.find(row,s.target)
 if not rel or not rel.same or rel.lat*side<1.6 or abs(rel.long)>10 or not e.quali.push[s.target] then return s.offset end
 -- Ask for at most 85 cm of extra space, still subject to the usual
 -- speed, edge, zone, overlap, rear traffic and direction guards.
 local width=side*g.offsetSign>0 and a.rightWidth or a.leftWidth
 if not width or width<=0 then return s.offset end
 return side*max(s.offset*side,min(0.85/width,0.22))
end
-- rest (Beta 1.52) : repos anti-zigzag en cours : seules les cessions prioritaires (drapeau bleu, classe, tour lancé)
-- sont jugées.
local function yieldTrigger(e,s,a,row,p,profile,now,dt,rest)
 local back=row.back>0 and row.neighbors[row.back] or nil
 -- Le voisin lent le plus proche ne doit pas masquer un leader ou un joueur rapide.
 local approaching
 for j=1,row.count do
  local r=row.neighbors[j]
  if r.long<0 and r.gap>=0 and abs(r.lat)<=K.latYield and not yieldStates[e.states[r.index].state] and r.sa>=p.yieldBehindMargin*K.nearYieldMargin
   and (not approaching or r.gap<approaching.gap) then approaching=r end
 end
 if approaching then back=approaching end
 -- Correctif 1.63 (grilles de 60, rapport public : train d'attardées, le deuxième coincé au milieu) : en course, voiture
 -- juste derrière qui s'écarte déjà (cession) : la voiture qui prend un tour à celle-ci, plus loin derrière dans la
 -- portée du drapeau bleu, compte aussi ; le train s'ouvre ensemble au lieu d'une attardée à la fois.
 if profile=='C' and p.blueFlagEnabled and back and back.gap>=0 and (yieldStates[e.states[back.index].state] or p.realisticPace and p.predictableSlowClass and s.classified and not faster(p,e.states[back.index],s)) then
  local lapper
  for j=1,row.count do
   local r=row.neighbors[j]
   if r.long<0 and r.gap>back.gap and r.gap<=p.blueFlagRange*K.lapRangeMult and not yieldStates[e.states[r.index].state]
    and (not lapper or r.gap<lapper.gap) then
    local laps,upper=lapOrClass(e,s,a,e.frame.cars[r.index],r,p,profile)
    local class=upper and p.realisticPace and p.predictableSlowClass and r.sa>=p.classYieldMargin and r.gap<=max(20,a.speed*1.6)
    if class or laps>0 and r.index~=e.frame.player and yieldStates[e.states[back.index].state] then lapper=r end
   end
  end
  if lapper then back=lapper end
 end
 -- Beta 1.51 (qualifications) : IA pas lancée (tour de sortie, refroidissement) : la voiture lancée la plus proche
 -- derrière (à quelques secondes) passe avant tout le reste ; une voiture lente plus proche ne la masque pas.
 -- Beta 1.52 : sauf l'appel de phares du joueur (le joueur est servi) ; l'appel d'une autre IA ne la remplace jamais.
 local qualiCar=e.quali and Quali.follower(e.quali,e,a.slot,row) or nil
 if qualiCar then back=qualiCar end
 local flash=e.flash.requests[a.slot]
 local activeFlash=flash.untilTime>now and now>=flash.readyAt
 if activeFlash and a.corner<p.cornerMin and not flash.extended then flash.untilTime=flash.cornerUntil; flash.extended=true end
 if activeFlash then
  local player=P.find(row,e.frame.player)
  if player and player.long<0 and player.gap<=p.flashRange then back=player end
 end
 local ai=e.flash.ai[a.slot]
 local aiFlash=not activeFlash and ai.untilTime>now and now>=ai.readyAt
 if aiFlash then
  local source=P.find(row,ai.source)
  if source and source.long<0 and source.gap>=0 and source.gap<=p.flashRange and (not qualiCar or source.index==qualiCar.index) then back=source else aiFlash=false end
 end
 if not back or back.gap<0 then s.confirm=0; s.pendingAt=0; s.pendingTarget=0; s.bluePending=false; return nil end
 local other=e.frame.cars[back.index]
 local laps,upper=lapOrClass(e,s,a,other,back,p,profile)
 local quali=qualiCar~=nil and back.index==qualiCar.index
 if yieldStates[e.states[other.slot].state] then s.pendingAt=0; return nil end
 if faster(p,s,e.states[other.slot]) and laps==0 and not quali then s.pendingAt=0; return nil end
 local blueRange=p.blueFlagRange*((laps>=2 or upper) and K.lapRangeMult or 1)
 -- Beta 1.24 : en course, voiture qui prend un tour collée derrière, à la même allure (retenue) : drapeau bleu aussi.
 -- En essais et qualifications, l'écart de tours ne dit que le temps passé en piste : il faut s'approcher.
 local blue=laps>0 and back.gap<=blueRange and (back.sa>=K.lapSpeed or profile=='C' and back.gap<=K.blueCloseGap and back.sa>=-K.blueSlack)
 -- Beta 1.60 (lot 5) : en course, une voiture lente à contourner s'écarte pour celle qui arrive comme sous drapeau bleu
 -- (côté, tenue de la cession, passage franc du suiveur) ; son niveau n'est pas abaissé davantage (plus bas).
 -- Beta 1.61 (réglage classNuance, course) : la distance seule ne lève plus le drapeau bleu : la voiture qui prend un
 -- tour doit être sur le point d'arriver (K.blueCatchTime s au rythme du rapprochement) ou déjà collée.
 local vetoed=false
 if p.classNuance and blue and profile=='C' and not Nuance.catch(back.gap,back.sa) then blue=false; vetoed=true; s.blueVetoAt=now end
 -- Affinage 1.63 (Suzuka, 12 novembre : « en attente » 15 à 20 s, le meneur à 12 m mais 14 km/h plus lent au freinage) :
 -- en course, voiture qui prend un tour à moins de K.blueHoldTime s derrière : drapeau bleu tenu malgré un écart de
 -- vitesse passager (au plus K.blueHoldSlack km/h).
 -- Relecture 1.63 (S7) : jamais contre le veto de l'option classNuance ; levé par cette règle seulement pour un écart
 -- de vitesse passager faible (au plus la moitié de K.blueHoldSlack), toute la marge pour un drapeau déjà levé.
 if not blue and not vetoed and (s.bluePending or s.yieldBlue or back.sa>=-K.blueHoldSlack*0.5) and profile=='C' and laps>0 and back.gap<=blueRange and back.gap<=max(K.blueCloseGap,a.speed*K.blueHoldTime) and back.sa>=-K.blueHoldSlack then blue=true end
 -- Beta 1.62 (fusion, règles par session) : hors course aussi (essais, qualifications, journée circuit) : une voiture
 -- anormalement lente (dégâts) quitte la trajectoire ; en journée circuit « line » ne s'applique pas à elle (cession bleue).
 local slowSelf=not blue and s.abnormal==true and back.gap<=p.blueFlagRange and back.sa>=K.lapSpeed
 -- Affinage 1.63 (Sepang, 13 novembre : voiture endommagée à 40 km/h, suiveur collé à 4 m à la même allure, jamais
 -- laissé passer) : voiture collée derrière une IA anormalement lente : cession quand même.
 if not blue and not slowSelf and s.abnormal==true and back.gap<=K.slowGlueGap and back.sa>=-K.blueSlack then slowSelf=true end
 if slowSelf then blue=true end
 local classYield=upper and back.sa>=p.classYieldMargin and (back.sa>=K.classFightSpeed or row.front==0 or row.neighbors[row.front].gap>K.followRange)
 -- 2.0.4 (iwouldsayhello, 18 novembre : classe rapide collée derrière une classe lente, à la même allure, jamais
 -- passée, en qualifications) : comme le drapeau bleu à vitesse égale, une voiture d'une classe plus rapide collée
 -- derrière (K.classGlueGap m, pas plus lente de K.blueSlack km/h) est laissée passer, quel que soit le profil et même
 -- avec une voiture devant ; jamais par une IA en tour lancé pour une voiture qui ne l'est pas.
 if not classYield and upper and back.gap<=K.classGlueGap and back.sa>=-K.blueSlack
  and not (e.quali and e.quali.active and e.quali.push[a.slot] and not e.quali.push[back.index]) then classYield=true end
 -- Beta 1.61 (classNuance) : classe lente : la voiture rapide est déjà décalée (K.classSideLat m), elle a choisi son
 -- côté : la ligne est tenue. Une ligne au plus toutes les K.nuanceLogGap s.
 if p.classNuance and classYield and not blue and Nuance.classHold(back.lat) and not classClear(e,p,e.states[other.slot],s,a,other,a.slot,now,true) then
  classYield=false
  if now>=(s.classHoldLogAt or -math.huge) or (s.classHoldLogAt or 0)-now>K.nuanceLogGap then
   s.classHoldLogAt=now+K.nuanceLogGap; e.stats.classHold=(e.stats.classHold or 0)+1
   U.log(e.log,now,'INFO',string.format('classe: %s tient sa ligne, %s deja decale',a.name,other.name),a.slot)
  end
 end
 -- Beta 1.52 : pendant le repos anti-zigzag, rien d'autre n'est jugé (attentes de la cession ordinaire gelées, comme
 -- avant).
 if rest and not blue and not classYield and not quali then s.bluePending=false; return nil end
 -- Beta 1.29 : appel du joueur jugé tant que la demande vit (plus rapide, ou retenu juste derrière) : appelé de loin un
 -- peu trop lentement, il est compris dès que le joueur se rapproche.
 local currentAdvantage=Flash.advantage(p,back.gap,back.sa)
 local acceptedFlash=activeFlash and back.index==e.frame.player and currentAdvantage
 local permittedFlash=acceptedFlash and not rest and (profile~='C' or p.flashMode=='always' or blue or classYield)
 -- Appel d'une IA : en course, admis pour un tour ou une classe supérieure, même à vitesse égale (voiture bloquée).
 -- Dans une file (Beta 1.21) : collée à une voiture, une IA qui s'écarte et ralentit pour une voiture à peine plus rapide
 -- ne laisse passer personne et ralentit toute la file (train de voitures identiques en journée circuit). Cession
 -- ordinaire et appel de phares d'une IA comme la cession entre classes : piste libre devant, ou suiveur nettement plus
 -- rapide. L'appel de phares du joueur reste honoré.
 local clear=row.front==0 or row.neighbors[row.front].gap>K.followRange or back.sa>=K.classFightSpeed
 -- Beta 1.52 : IA en tour lancé : jamais de cession sur l'appel d'une voiture qui ne l'est pas (garde de la 1.51 que
 -- l'appel de phares contournait : la cession invitait la voiture pas lancée à l'attaquer).
 local aiAccepted=aiFlash and not rest and back.index==ai.source and (profile~='C' and clear or laps>0 or upper)
  and not qualiGuard(e,back.index,a.slot)
 if profile=='C' and not blue and not classYield and not permittedFlash and not aiAccepted then s.confirm=0; s.pendingAt=0; s.pendingTarget=0; s.bluePending=false; return nil end
 -- Beta 1.51 : IA en tour lancé : pas de cession ordinaire à une voiture qui ne l'est pas (appel de phares compris à part).
 local ordinary=p.yieldEnabled and profile~='C' and clear and not (e.quali and e.quali.active and e.quali.push[a.slot] and not e.quali.push[back.index]) and not rest
 if not ordinary and not blue and not classYield and not permittedFlash and not aiAccepted and not quali then return nil end
 if s.ignoreTarget==back.index and now<s.ignoreUntil then return nil end
 if s.yieldIgnore==back.index and now<s.yieldIgnoreUntil and not blue and not classYield and not quali then return nil end
 local margin=p.yieldBehindMargin*U.lerp(K.courtesyMin,K.courtesyMax,s.persona.courtesy)*U.lerp(K.gapMarginMin,1,back.gap/K.yieldMarginRange)
 local horizon=p.yieldHorizon
 if acceptedFlash then margin=margin*K.flashMargin; horizon=horizon*K.flashHorizon end
 local detection=max(p.yieldDetectBehind,min(K.detectMax,max(0,back.sa/3.6)*horizon))*(1+(p.weatherAdaptation and K.wetDetect*(s.wxWet or e.frame.wet) or 0))
 if acceptedFlash then detection=max(detection,p.flashRange) end
 local c1=ordinary and back.gap<=detection and back.sa>=margin and back.ttc<=horizon
 local c2=ordinary and back.gap<=K.nearYield and back.sa>=K.nearYieldMargin*margin
 -- Affinage 2.0.1 (essais et qualifications de Monza : 358 cessions, 73 abouties, 140 « suiveur perdu ») : hors course,
 -- cession « proche » (suiveur à K.nearYield m, petit écart de vitesse) seulement pour un suiveur qui arrive vraiment
 -- (contact prévu à K.yieldClosingTTC s au plus) ; le rapprochement de la PDR (horizon) et le joueur gardent leur règle.
 if K.yieldClosingTTC and profile~='C' and back.index~=e.frame.player and not (back.ttc<=K.yieldClosingTTC) then
  if c2 and not c1 then e.stats.yieldNotClosing=(e.stats.yieldNotClosing or 0)+1 end
  c2=false
 end
 -- Beta 1.60 (réglage rearAwareness, hors course) : voiture beaucoup plus rapide qui arrive (K.rearFastSa km/h, contact à
 -- K.rearYieldTtc s) : cession ordinaire dès K.rearFastRange m, confirmée plus vite ; trop tard (à hauteur dans
 -- l'horizon sans cession commencée) : aucune cession, l'IA garde sa ligne et la voiture rapide la contourne.
 local early=false
 if p.rearAwareness and profile~='C' and ordinary and back.sa>=K.rearFastSa then
  if back.gap/(back.sa/3.6)<=Rear.horizon(s,p) then
   if not (blue or classYield or quali or permittedFlash or aiAccepted) then s.confirm=0; s.pendingAt=0; s.pendingTarget=0; return nil end
  elseif back.ttc<=K.rearYieldTtc and back.gap<=K.rearFastRange then early=true; c1=true end
 end
 if p.pressureEnabled and back.gap<=p.pressureGap and abs(back.sa)<=K.pressureSa then
  if s.pressureTarget~=back.index then s.pressure=0; s.pressureTarget=back.index end
  s.pressure=s.pressure+dt; s.pressureLost=0
 elseif back.gap>p.pressureGap*K.pressureResetRange then
  s.pressureLost=s.pressureLost+dt; if s.pressureLost>K.pressureResetTime then s.pressure=0 end
 end
 -- Beta 1.41 : pression (suiveur collé à la même allure) refusée à une IA dont l'allure libre ici n'est pas plus rapide
 -- (connue) : avant, l'IA cédait à une IA aussi rapide qu'elle, qui ne passait jamais, puis recommençait. Allure inconnue
 -- et joueur : cession comme avant (PDR T05).
 local c3=ordinary and p.pressureEnabled and s.pressure>=p.pressureTime and (back.index==e.frame.player or not yieldRefused(e,e.states[back.index],s,a,p,profile))
 local c4=permittedFlash
 local c5=aiAccepted
 -- Beta 1.55 (Nordschleife, 9 novembre : 36 cessions en 10 min, 4 suivies d'un passage) : cession ordinaire sur simple
 -- rapprochement seulement à un suiveur vraiment plus rapide ici (allure libre apprise ; inconnue : permise), comme la
 -- pression ; jamais le joueur, jamais un drapeau bleu, une classe, un tour lancé ni un appel de phares. Refus noté une
 -- fois par suiveur et par épisode.
 if (c1 or c2) and K.yieldNeedAdvantage and not (c4 or c5 or blue or classYield or quali) and back.index~=e.frame.player
  and yieldRefused(e,e.states[back.index],s,a,p,profile) then
  c1=false; c2=false
  if s.noAdvFor~=back.index or now>s.noAdvAt+K.yieldNoAdvForget then
   s.noAdvFor=back.index; e.stats.yieldNoAdv=(e.stats.yieldNoAdv or 0)+1
   U.log(e.log,now,'INFO',string.format('cession refusee: %s ne cede pas a %s (pas plus rapide ici)',a.name,other.name),a.slot)
   local tag=lapTag(e,a.slot)
   if tag~='' then U.log(e.log,now,'INFO',string.format('tours de la cession: %s (%s), suiveur %s (%s)',a.name,tag,other.name,lapTag(e,back.index)),a.slot) end
  end
  s.noAdvAt=now
 end
 -- Beta 1.59 (deuxième journée circuit en 1.59 : 19 dépassements quittés « cede a son suiveur », dont sur une cible qui
 -- lui cédait) : hors course, une IA en plein dépassement ne commence pas de cession ordinaire (rapprochement, pression,
 -- appel de phares d'une IA) : elle finit son dépassement, le suiveur passe derrière elle ; appel de phares du joueur
 -- (PDR F09), drapeau bleu, classe et tour lancé gardent leurs règles.
 if profile~='C' and passStates[s.state] and s.state~='OVT_OUT' then c1=false; c2=false; c3=false; c5=false end
 -- Beta 1.62 (essais, relais long, décision 2 du pilote) : aucune des deux voitures lancée : cession ordinaire seulement
 -- à un suiveur nettement plus rapide au tour (rythme relatif à la classe meilleur de K.practiceLapMargin, connu des
 -- deux) ; rythmes inconnus : règles d'avant. Joueur, appels de phares, drapeau bleu et classe inchangés.
 if profile=='P' and (c1 or c2 or c3) and not (c4 or c5 or blue or classYield or quali) and back.index~=e.frame.player
  and not (e.quali and e.quali.active and (e.quali.push[back.index] or e.quali.push[a.slot])) then
  local fs=e.states[back.index]
  if fs.paceRatioCount>=K.paceRatioMin and s.paceRatioCount>=K.paceRatioMin and fs.paceRatio<s.paceRatio*(1+K.practiceLapMargin) then c1=false; c2=false; c3=false end
 end
 local trigger=c1 or c2 or c3 or c4 or c5 or blue or classYield or quali
 local needed=(blue or quali) and K.lapConfirm or classYield and p.confirmTime*K.classConfirm or (c4 or c5) and K.flashConfirm or p.confirmTime
 if activeFlash and not c4 then needed=needed*K.flashMargin end
 if early and c1 and not (blue or quali or classYield or c4 or c5) then needed=needed*K.rearFastConfirm end
 if trigger then
  s.confirmLost=0
  if s.pendingTarget~=back.index then s.confirm=0; s.pendingAt=0; s.pendingTarget=back.index end
  s.confirm=s.confirm+dt
  if s.confirm>=needed and s.pendingAt==0 then
   local reaction=s.persona.reaction+s.persona.awareness*U.unit(e.runtimeG.seed,a.slot,other.index+e.eventSalt)
   if c4 or c5 then reaction=U.clamp(s.persona.reaction*K.flashReact,K.flashReactionMin,K.flashReactionMax) elseif blue or quali then reaction=reaction*K.lapReaction elseif classYield then reaction=reaction*K.classReaction end
   s.pendingAt=now+reaction; s.pendingUntil=now+K.pendingTTL
  end
 else
  s.confirmLost=s.confirmLost+dt
  if s.confirmLost>K.confirmReset then s.confirm=0; s.pendingAt=0; s.pendingTarget=0; s.bluePending=false end
 end
 if now>s.pendingUntil and s.pendingAt>0 then s.pendingAt=0; s.confirm=0 end
 if not trigger or s.pendingAt==0 or now<s.pendingAt then return nil end
 local corner=(blue or quali) and K.lapCorner or classYield and K.classCorner or p.cornerMin
 -- Beta 1.62 (qualifications : « sacrifier son virage ») : voiture lancée à moins de K.qualiSacrificeTime s derrière :
 -- la cession commence dès le seuil ordinaire (la règle du freinage reste : aucune cession au freinage).
 if quali and profile=='Q' and back.gap<=max(other.speed,1)*K.qualiSacrificeTime then corner=min(corner,p.cornerMin) end
 if a.corner<corner then s.bluePending=blue; if blue then s.blueReason='virage'; s.blueVetoAt=now end; return nil end
 -- Beta 1.61 (classNuance) : jamais de cession à K.blueBrakeTime s d'un point de freinage connu (zone du circuit ou
 -- point appris) : elle attend la sortie, au niveau d'attente du virage ; une ligne par épisode. Zone d'attaque à
 -- moins de K.blueZoneTime s devant, voiture pas encore collée : la cession l'attend (Zones.nextAttack, tranche A).
 if p.classNuance and not quali and (blue and not slowSelf and profile=='C' or classYield) then
  local soon,d=Nuance.brakeSoon(e,a,e.frame.length,K.blueBrakeTime)
  if soon then
   s.bluePending=blue; if blue then s.blueReason='freinage proche'; s.blueVetoAt=now end
   if s.brakeWaitFor~=back.index or now>(s.brakeWaitAt or -math.huge)+K.nuanceLogGap then
    s.brakeWaitFor=back.index; s.brakeWaitAt=now; e.stats.blueBrakeWait=(e.stats.blueBrakeWait or 0)+1
    U.log(e.log,now,'INFO',string.format('drapeau bleu: %s attend la sortie pour %s (freinage proche, %.0f m)',a.name,other.name,d),a.slot)
   end
   return nil
  end
  local zone=blue and back.gap>K.blueCloseGap and not s.zone.passMargin and Zones.nextAttack and a.splineValid and Zones.nextAttack(e.zones,a.spline) or nil
  if zone and ((zone-a.spline)%1)*e.frame.length<=max(a.speed,K.firstLapSpeedMin)*K.blueZoneTime then s.bluePending=true; s.blueReason='zone d attaque proche'; s.blueVetoAt=now; return nil end
 end
 local side,swapped=yieldSide(p,back,profile~='C' and not blue,row,e.runtimeG,s,a) -- Beta 1.62 : voiture lancée : côté réglé (yieldSide)
 -- 2.0.6 (passe 33) : voiture lancée qui arrive du côté réglé (conscience de l'arrière, voiture à côté) : l'autre côté,
 -- s'il est libre et ne va pas vers elle ; jamais de ligne gardée devant elle.
 if K.qualiOutYield and quali and profile~='C' and not sideFree(row,side) and sideFree(row,-side) and not towards(back,-side) then side=-side; swapped=true end
 s.yieldSwapped=swapped==true
 side=p.tourist and fixedSide('right',1,e.runtimeG) or M.heldSide(s,a,row,p,e.runtimeG,side,back,now) -- 2.0.9.1 : côté tenu
 -- Affinage 1.63 (Sepang, 13 novembre : « complètement hors trajectoire ») : en course, drapeau bleu ou classe avec le
 -- côté « auto » : le côté qui laisse le plus de place (le plus loin de la trajectoire), s'il est libre ; IA
 -- anormalement lente : le bord où elle est tenue (src plus bas, s.edgeSide).
 if K.blueFullSide and profile=='C' and (blue or classYield) then
  if s.abnormal==true and (s.edgeSide or 0)~=0 and sideFree(row,s.edgeSide) then side=s.edgeSide
  elseif p.blueFlagSide=='auto' then
   local rl,rr=sideRoom(s,a,p,e.runtimeG,-1),sideRoom(s,a,p,e.runtimeG,1)
   -- 2.0.5 d (relecture) : jamais vers le côté où la voiture qui double est déjà décalée (même garde que l'échange de
   -- côté de la cession, « towards »).
   if rl and rr then local wide=rr>=rl and 1 or -1; if wide~=side and sideFree(row,wide) and not towards(back,wide) and abs((rr>=rl and rr or rl)-(rr>=rl and rl or rr))>=K.sideMinRoom then side=wide end end
  end
 end
 local line=p.realisticPace and p.predictableSlowClass and upper and not slowSelf or p.yieldSide=='line' and not (blue or classYield)
 if quali and p.realisticPace and not line and not (blue or classYield) then
  local initial=side
  side,line=M.qualiSide(e,s,a,row,p,back,side)
  if initial~=side then s.yieldSwapped=true end
 end
 if p.tourist and (e.runtimeG.offsetSign==0 or not sideFree(row,side) or towards(back,side)) then return nil end
 if not sideFree(row,side) and not line then s.blockedYield=s.blockedYield+dt else s.blockedYield=0 end
 -- Beta 1.52 : cession à une classe plus rapide comme le drapeau bleu et le tour lancé : jamais refusée par le plafond
 -- (s.yieldBlue la couvre, le plafond ne la retient ni ne la compte).
 local blocked=s.zone.noYield and 'zone sans cession' or a.kmh<K.speedMinYield and 'trop lent' or not line and not sideFree(row,side) and 'cote occupe' or not blue and not classYield and not quali and not directionBudget(s,now,p) and 'trop de changements de trajectoire' or nil
 if blocked then if blue then s.blueReason=blocked; s.blueVetoAt=now end; return nil end
 s.target=back.index; s.targetSide=side; s.gap=back.gap; s.sa=back.sa; s.ttc=back.ttc
 -- 2.0.9.1 : cession qui part du côté tenu ; jamais une cession qui garde sa ligne (côté « ligne », classe lente prévisible).
 if not line and not (p.predictableSlowClass and (classYield or c5 and upper) and not blue) then M.sideKeptNote(e,s,a,now,side) end
 s.yieldDetection=max(detection,blue and blueRange or 0,quali and other.speed*max(K.qualiYieldTime,K.qualiYieldLead)*K.qualiYieldRange or 0); s.yieldMargin=margin
 for j=1,K.maxCars do s.followers[j]=false; s.followerSlow[j]=0; s.followerStall[j]=0 end
 -- 2.0.6 (passe 25b) : absences du suiveur, test qui l'a perdu, retour retenu noté : remis à zéro à chaque cession.
 local fm=s.followerMissing or {}; s.followerMissing=fm; for j=1,K.maxCars do fm[j]=0 end
 s.lostWhy=nil; s.pathNoted=nil
 s.followers[back.index]=true; s.multiLeader=false; s.bluePassedBy=nil; s.blueCornerHold=false; s.yieldPassed=false
 s.confirm=0; s.pendingAt=0; s.pendingTarget=0; s.bluePending=false; s.holdUntil=now+p.yieldHoldMin; s.brakeWaitFor=0
 s.linger=0; s.postPass=false; s.qualiHoldNoted=false; s.yieldStart=now; s.yieldBlue=blue or classYield or quali; s.urgent=c4 and flash.urgent
 s.yieldOrdinary=not (blue or classYield or c4 or c5 or quali); s.yieldStalled=false
 -- Beta 1.62 (journée circuit, décision 1) : « line » : la voiture qui cède garde sa ligne et lève le pied (cession
 -- ordinaire, appels de phares et, depuis la 1.62, tour lancé ; drapeau bleu et classe gardent leur côté).
 s.yieldLine=line
 s.qualiStay=line and quali and p.yieldSide~='line' and not upper or false
 s.qualiRoom=nil
 -- Beta 1.55 : cession sur l'appel de phares d'une IA : son auteur, pour compter les cessions sans passage.
 s.yieldFlashBy=c5 and back.index or 0
 -- Beta 1.51 : cession à une voiture lancée (journal et compteurs à part, comme un drapeau bleu pour le reste).
 s.yieldQuali=quali and not blue and not classYield and not c4 and not c5
 if s.yieldQuali then
  e.stats.qualiYield=(e.stats.qualiYield or 0)+1
  -- Beta 1.52 : raison relevée par src/quali.lua (sortie, refroidissement, rentrée, endommagée, trop lente).
  if now>=(s.qualiLogAt or -math.huge) then s.qualiLogAt=now+K.qualiLogGap; U.log(e.log,now,'INFO',string.format('cede a %s en tour lance (%s, %.0f m, %+.0f km/h)',other.name,e.quali.cars[a.slot].why~='' and e.quali.cars[a.slot].why or 'pas lance',back.gap,back.sa),a.slot) end
 end
 s.yieldClass=p.realisticPace and upper and p.predictableSlowClass and not slowSelf or (classYield or c5 and upper) and not blue
 if slowSelf then
  e.stats.slowYield=(e.stats.slowYield or 0)+1
  U.log(e.log,now,'INFO',string.format('IA lente: %s s ecarte pour %s (%.0f m, %+.0f km/h)',a.name,other.name,back.gap,back.sa),a.slot)
 end
 if early and s.yieldOrdinary then
  e.stats.rearYield=(e.stats.rearYield or 0)+1
  U.log(e.log,now,'INFO',string.format('cession anticipee: %s -> %s (%.0f m, %+.0f km/h)',a.name,other.name,back.gap,back.sa),a.slot)
 end
 if c5 then U.log(e.log,now,'INFO','cede sur appel de phares de '..other.name,a.slot) end
 if c4 then U.log(e.log,now,'INFO',string.format('cede sur appel de phares du joueur (%.0f m, %+.0f km/h)',back.gap,back.sa),a.slot) end
 return back
end
-- Réduction progressive depuis la vitesse actuelle, jamais sous la limite cible : après un freinage ou un virage,
-- l'IA réaccélère librement jusqu'à cette limite au lieu d'être retenue à sa vitesse du moment.
function M.trafficCap(cmd,s,a,p,profile,dt)
 -- Relecture 1.63 (S6) : plafond de la zone dangereuse de l'image précédente retiré avant de reprendre le plafond de trafic.
 if s.dangerLowered then cmd.speedLimit=s.dangerSaved; s.dangerLowered=false end
 local applied=profile=='J' and p.section_traffic and s.state=='DRIVE'
 local limit=applied and not s.alongside and a.corner>=p.cornerMin and s.trafficLimit or K.unlimitedSpeed
 if limit<K.unlimitedSpeed then
  local start=cmd.speedLimit<K.unlimitedSpeed and cmd.speedLimit or a.kmh
  cmd.speedLimit=U.approach(max(start,limit),limit,K.trafficDecelKmh*dt)
 elseif applied and cmd.speedLimit<a.kmh then cmd.speedLimit=U.approach(cmd.speedLimit,a.kmh,K.trafficAccelKmh*dt)
 else cmd.speedLimit=K.unlimitedSpeed end
 s.trafficApplied=cmd.speedLimit<K.unlimitedSpeed
end
-- Beta 1.42 AERO : carte des lignes droites du circuit, apprise des IA pilotées (part de passages en ligne droite par
-- endroit de l'allure apprise), et longueur des lignes droites recalculée toutes les K.towMapPeriod s : longueur de la
-- ligne droite de chaque endroit et longueur restante devant. Oubliée au changement de circuit ou de découpage.
local function aeroMap(e,frame)
 local m=e.aero; local bins=e.delta.bins
 if not m or m.bins~=bins or m.length~=frame.length then
  m={bins=bins,length=frame.length,st={},seen={},run={},len={},at=-math.huge,session=m and m.session,finalLogged=m and m.finalLogged or false}
  for b=1,bins do m.st[b]=0; m.seen[b]=0; m.run[b]=0; m.len[b]=0 end
  e.aero=m
 end
 if m.session~=frame.session then
  m.session=frame.session; m.finalLogged=false
  -- Relecture 1.42 : carte réapprise à chaque session (celle des essais ne vaut pas pour le premier tour de la course).
  for b=1,m.bins do m.st[b]=0; m.seen[b]=0; m.run[b]=0; m.len[b]=0 end
  m.at=-math.huge
 end
 return m
end
local function straightBin(m,b) return m.seen[b]>=K.towMapSeen and m.st[b]>=K.towStraightShare end
local function aeroRuns(m,now)
 if now<m.at and now>=m.at-K.towMapPeriod then return end
 m.at=now+K.towMapPeriod
 local bins=m.bins; local run,len=m.run,m.len
 local z=0
 for b=1,bins do if not straightBin(m,b) then z=b; break end end
 if z==0 then for b=1,bins do run[b]=bins; len[b]=bins end; return end
 run[z]=0
 for k=1,bins-1 do local b=(z-1-k)%bins+1; run[b]=straightBin(m,b) and run[b%bins+1]+1 or 0 end
 local current,previous=0,false
 for k=1,bins do
  local b=(z-1+k)%bins+1; local straight=run[b]>0
  if straight and not previous then current=run[b] end
  len[b]=straight and current or 0; previous=straight
 end
end
-- 2.0.6 t (passe 17, décision du pilote du 25 novembre) : carte des lignes droites encore vide au feu vert (aucune case
-- en ligne droite : carte réapprise à chaque session, rien appris avant le premier départ arrêté) ; jugé une fois par
-- lancement (clé du départ), à la première image du lancement, avant tout apprentissage du lancement lui-même.
-- 2.0.8 (décision du pilote du 5 décembre au soir) : plus lu par le coup de pouce ni par la poussée (le point de freinage
-- connu décide toujours) ; les deux mutations 206d qui le gardaient sont retirées de tests/mutate.py.
local function launchMapFresh(e,key)
 if e.towFreshKey~=key then
  e.towFreshKey=key; local m=e.aero; local fresh=true
  if m and (m.bins or 0)>0 then for b=1,m.bins do if straightBin(m,b) then fresh=false; break end end end
  e.towFresh=fresh
 end
 return e.towFresh
end
-- 2.0.6 (passe 28, course du pilote du 29 novembre : frein léger d'une IA libre 3 s après le feu vert, 80 -> 67 km/h puis
-- réaccélération ; il posait le premier freinage du peloton en pleine ligne droite, les voitures à moins de
-- K.startAnticipate s y perdaient leur lancement libre ; décision du pilote du 29 novembre) : premier freinage du peloton
-- d'un départ arrêté en attente (e.startPackPend) : l'IA qui l'a posé freine encore, vrai freinage atteint
-- (FirstLap.realBrake, mêmes marges que la passe 27) : gardé ; frein relâché avant : retiré, les voitures qui ne
-- l'avaient pris que de lui (s.startPackFrom) reprennent leur lancement (la sienne garde sa prudence), une ligne par IA
-- et par lancement. 2.0.6 (passe 29) : relâché compté seulement après K.firstLapReleaseHold s (FirstLap.brakeHeld, même
-- règle que la passe 27) ; creux de pédale plus court : le même freinage continue.
local function startPackJudge(e,s,a,ownBrake,frame,now,i,dt)
 local held; held,e.startPackOff=FirstLap.brakeHeld(ownBrake>K.ruleBrake,e.startPackOff,dt)
 if held then
  if a.kmh<e.startPackMin then e.startPackMin=a.kmh end
  if FirstLap.realBrake(e.startPackKmh,a.kmh) then e.startPackPend=false end
  return
 end
 local gen=e.startPackGen; local at=e.startPackSpline*frame.length; local kept=0
 e.startPackPend=false; e.startPackKey=nil; e.startPackSpline=nil
 for j=1,frame.count do
  local t=e.states[j]
  if t.startPackFrom==gen then
   t.startPackFrom=nil; t.startAhead=false
   if not t.startOwn then t.startBraked=false; kept=kept+1 end
  end
 end
 if not s.startLightNoted then
  s.startLightNoted=true
  U.log(e.log,now,'INFO',string.format('depart: freinage leger de %s a %.0f m (%.0f -> %.0f km/h, frein relache) : pas le premier freinage du peloton, %d IA derriere gardent leur lancement',a.name,at,e.startPackKmh,e.startPackMin,kept),i)
 end
end
-- Tours d'avance de a sur b (symétrique de Classes.laps).
local function lapsAhead(a,b,rel,length)
 if length<=0 or not a.lapValid or not b.lapValid or not a.splineValid or not b.splineValid or Progress.completed(a)<1 then return 0 end
 return max(0,math.floor(Progress.distance(a)-Progress.distance(b)+rel.long/length+K.lapTolerance))
end
-- Beta 1.60 (lot 5) : tours d'avance de a sur b sans voisin de perception (cible d'un dépassement en cours).
local function leadLaps(a,b)
 if not a or not b or not a.lapValid or not b.lapValid or not a.splineValid or not b.splineValid or Progress.completed(a)<1 then return 0 end
 return max(0,math.floor(Progress.distance(a)-Progress.distance(b)+K.lapTolerance))
end
-- Adversaire direct : même tour (ni attardée, ni voiture qui prend un tour), même classe, ni voiture de sécurité ni
-- voiture aux stands.
-- 2.1.0 (décision du pilote du 15 décembre, Mugello : « defense au freinage » croisée, Klien contre Fisichella puis,
-- 0,5 s après, Fisichella, qui venait de lui céder le virage, contre Klien ; environ une défense sur deux dans toutes
-- les courses de la journée) : une seule défend. Jamais contre une voiture qui défend déjà contre elle depuis moins de
-- K.duelDefLogGap s (la première garde la défense), ni contre celle à qui elle vient de céder le virage.
local function crossedDefence(e,s,i,j,now)
 local os=e.states[j]
 if os and os.duelDefVs==i and now-(os.duelDefAt or -math.huge)<K.duelDefLogGap then return true end
 return s.cornerLogTo==j and now-(s.cornerLogAt or -math.huge)<K.duelDefLogGap
end
local function rival(e,s,a,n,p,frame)
 local other=frame.cars[n.index]; local os=e.states[n.index]
 if other.safetyCar or other.pit then return false end
 if Classes.laps(a,other,n,frame.length)>0 or lapsAhead(a,other,n,frame.length)>0 then return false end
 return not faster(p,s,os) and not faster(p,os,s)
end
-- Beta 1.61 (classNuance) : trêve entre deux voitures du même tour rattrapées par la voiture à qui i cède : la voiture
-- juste devant (à K.nuanceBattleTime s au plus, adversaire direct) et i ne s'attaquent plus tant que la voiture qui
-- arrive ne les a pas passées toutes les deux (src/nuance.lua) ; bornée par la durée maximale de cession.
function M.nuanceTruce(e,s,a,row,p,frame,now,i)
 local n=row.front>0 and row.neighbors[row.front] or nil
 if not n or n.gap<0 or n.index==frame.player or n.gap>K.nuanceBattleTime*max(a.speed,1) or not rival(e,s,a,n,p,frame) then return end
 if Nuance.truce(e.nuance,i,n.index,s.target,now,p.yieldMaxHold) then
  e.stats.blueTruce=(e.stats.blueTruce or 0)+1
  U.log(e.log,now,'INFO',string.format('drapeau bleu: treve %s / %s, %s passe d abord',a.name,frame.cars[n.index].name,frame.cars[s.target].name),i)
 end
end
-- Beta 1.61 (classNuance) : dépassement retenu par les règles des retardataires et des classes. Renvoie la raison :
-- trêve en cours avec la cible ; voiture qui vient de prendre un tour à l'IA (K.relapHold s, sauf K.relapSa km/h de
-- plus) ; dédoublement hors ligne droite ; classe rapide à K.classNoDiveTime s d'un point de freinage derrière une
-- classe lente, sans recouvrement (elle attend la sortie, une ligne par cible toutes les K.nuanceLogGap s).
function M.nuanceGate(e,s,a,front,p,profile,frame,now,i)
 if Nuance.truced(e.nuance,i,front.index,now) then return 'treve' end
 local other=frame.cars[front.index]
 if profile=='C' and not C.solo(profile) then
  if Nuance.relapHeld(s,front.index,front.sa,now) then return 'tour tout juste pris' end
  if a.corner<K.lapCorner and Classes.laps(a,other,front,frame.length)>0 then return 'dedoublement hors ligne droite' end
 end
 if faster(p,s,e.states[front.index]) and front.gap>0 and Nuance.brakeSoon(e,a,frame.length,K.classNoDiveTime) and not classClear(e,p,s,e.states[front.index],a,other,i,now,false) then
  if s.classWaitFor~=front.index or now>(s.classWaitAt or -math.huge)+K.nuanceLogGap then
   s.classWaitFor=front.index; s.classWaitAt=now; e.stats.classWait=(e.stats.classWait or 0)+1
   U.log(e.log,now,'INFO',string.format('classe: %s attend la sortie pour passer %s (classe lente au freinage)',a.name,other.name),i)
  end
  return 'classe lente au freinage'
 end
 return nil
end
-- Air sale (0 à 1) : dans le sillage d'une voiture à moins de dirtyAirGap m, en virage, à vive allure ; jamais sous
-- drapeau, au départ, à côté d'une voiture, ni en évitement, reprise au calme ou attente.
local function dirtyAir(e,s,a,front,p,startPhase)
 if not p.dirtyAirEnabled or startPhase or s.yellow or e.incidents.neutral or e.incidents.red or s.alongside or not front or front.long<=0 or front.gap<0
  or front.gap>p.dirtyAirGap or abs(front.lat)>K.dirtyAirLat or a.kmh<K.dirtyAirSpeed or a.corner>=p.cornerMin
  or s.state=='AVOID' or s.state=='CALM' or s.state=='IDLE' then return 0 end
 return U.clamp(1-(front.gap-K.dirtyAirFull)/max(1,p.dirtyAirGap-K.dirtyAirFull),0,1)
end
-- Beta 1.59 (course de 10 tours du 10 novembre) : derniers tours concernés au plus K.finalLapsShare de la course
-- (au moins 1) quand le nombre de tours est connu ; course chronométrée : finalLaps tel quel.
local function finalLapsFor(p,frame,race)
 local total=frame.sessionLaps>0 and not frame.timedRace and frame.sessionLaps or race and race.known and (race.leaderLaps or frame.leaderLaps or 0)+race.lapsLeft or 0
 if total>0 then return min(p.finalLaps,max(1,math.floor(K.finalLapsShare*total+0.5))) end
 return p.finalLaps
end
M.finalLapsFor=finalLapsFor
-- Urgence des derniers tours (0 à 1) : course commencée, finalLaps derniers tours du leader, drapeau vert, un adversaire
-- direct à moins de K.finalRange m devant ou derrière ; montée d'un cran par tour jusqu'au dernier.
local function urgency(e,s,a,row,p,profile,frame,startPhase)
 if profile~='C' or not p.finalLapsEnabled or not frame.started or a.finished or startPhase or s.yellow
  or e.incidents.neutral or e.incidents.red or s.bluePending or s.yieldBlue then return 0 end
 -- Relecture 1.42 : tours restants de la voiture elle-même (le leader arrivé, les autres finissent leur dernier tour ;
 -- course chronométrée : tour qui suit la fin du temps compris), jamais face au joueur.
 local left=Strategy.lapsLeft(e,frame,a)
 local laps=finalLapsFor(p,frame,e.race)
 if left<1 or left>laps then return 0 end
 for j=1,row.count do
  local n=row.neighbors[j]
  if n.gap>=0 and n.gap<=K.finalRange and n.index~=frame.player and rival(e,s,a,n,p,frame) then return (laps-left+1)/laps end
 end
 return 0
end
-- Aspiration cassée : en tête d'une paire en ligne droite (longue d'au moins towBreakStraight m, au moins
-- K.towMinAheadTime s encore devant), suivie dans son sillage à moins de towBreakRange m par un adversaire direct :
-- une seule manœuvre, du côté opposé à la file du suiveur, tenue jusqu'à K.towReturnTime s de la fin de la ligne
-- droite. Jamais sous drapeau, au freinage, à côté d'une voiture, devant une voiture qui prend un tour (drapeau bleu)
-- ou d'une autre classe, ni sans deux changements de côté encore permis par le plafond anti-zigzag ; une évaluation par
-- ligne droite, attente par voiture et par paire.
local function towStart(e,s,a,back,row,p,profile,frame,now,startPhase,braking,m,i,g)
 if profile~='C' or not p.towBreakEnabled or s.towDone or s.towWait>0 or not back or m.bins<=0 or s.returning or startPhase or s.yellow or e.incidents.neutral
  or e.incidents.red or braking or a.brake>K.ruleBrake or s.alongside or s.bluePending or s.yieldBlue or s.lapseUntil>now or a.corner<K.towCorner
  or a.kmh<K.towSpeed or back.long>=0 or back.gap>p.towBreakRange or abs(back.lat)>K.towLat or back.sa<K.towSaMin
  or e.flash.requests[i].untilTime>now or not directionRoom(s,now,p,2) or M.isMate(e,i,back.index) then return false end
 -- Relecture 1.42 : jamais après une défense sur cette ligne droite (un seul mouvement), au premier tour, face au joueur,
 -- à un suiveur qui arrive vite (plus de K.towSaMax km/h) ou déjà en dépassement, ni près de la sortie des stands (zone
 -- des stands, ou K.towMergeBefore m avant à K.towMergeAfter m après la jonction apprise).
 -- 2.0.8 (décision du pilote du 6 décembre ; même faille que la poussée et la défense, relecture B) : après le tour de
 -- formation de l'app, qu'AC compte comme tour 1, le premier tour de course est aussi exclu (e.lapBase).
 if s.defendUsed or (a.lap or 0)<1 or e.lapBase and (a.lap or 0)<1+(e.lapBase[i] or 0) or back.index==frame.player or back.sa>K.towSaMax or passStates[e.states[back.index].state] then return false end
 if a.pitDistance and a.pitDistance<K.pitZone then return false end
 local junction=e.merge and e.merge.spline or -1
 if junction>=0 and frame.length>0 then
  local after=U.spline(a.spline-junction)*frame.length
  if after>=-K.towMergeBefore and after<=K.towMergeAfter then return false end
 end
 if s.towPair==back.index and s.towPairWait>0 then return false end
 if not rival(e,s,a,back,p,frame) then return false end
 local b=Delta.bin(a.spline,m.bins); local binLength=frame.length/m.bins
 local straight=m.len[b]*binLength
 if straight<p.towBreakStraight or m.run[b]*binLength<K.towMinAheadTime*a.speed then return false end
 s.towDone=true
 if U.unit(g.seed,i,(a.lap+back.index)*3+K.towSalt)>=K.towChance+K.towAssert*s.persona.assertiveness then return false end
 -- Relecture 1.42 : jamais vers le côté de dépassement imposé par le réglage (le suiveur y déboîte) ; sinon s'éloigner du
 -- suiveur (lat>0 : suiveur du côté gauche, repère interne où -1 est la gauche). Suiveur déjà nettement du côté visé, ou
 -- côté occupé : pas de manœuvre (jamais vers le suiveur).
 local away=back.lat>0 and 1 or -1
 local forced=(p.overtakeSide=='left' or p.overtakeSide=='right') and fixedSide(p.overtakeSide,1,g) or p.overtakeSide=='opposite' and (p.yieldSide=='left' or p.yieldSide=='right') and -fixedSide(p.yieldSide,1,g) or 0 -- Beta 1.62 (relecture 162v, point 6) : même garde que passSide
 local side=forced~=0 and -forced or away
 if side~=away and abs(back.lat)>K.towLatSide or not sideFree(row,side) then return false end
 s.targetSide=side; s.towing=true; s.defendUntil=now+K.towHoldMax; s.towPair=back.index; s.towPairWait=K.towPairCooldown; s.towWait=K.towCooldown
 -- Un seul mouvement par ligne droite : la défense ne suit pas la cassure (même attaquant, même tour).
 s.defendUsed=true; s.defendAttacker=back.index; s.defendLap=a.lap
 transition(e,s,'DEFEND','tow',now)
 U.log(e.log,now,'INFO',string.format('aspiration: %s casse l aspiration de %s (%.0f m, ligne droite %.0f m)',a.name,frame.cars[back.index].name,back.gap,straight),i)
 return true
end
-- Beta 1.60 (lot 4, coût par image) : ces deux fonctions étaient créées dans M.step à chaque passage. Une fonction
-- imbriquée qui capture des variables de M.step oblige le compilateur JIT à abandonner au retour de M.step (opération
-- UCLO non compilée) : la boucle des voitures restait interprétée. Mêmes calculs, variables passées en paramètres.
local function straightHoldCount(e,s,now,push)
 if now>=(s.straightHoldAt or -math.huge) or s.straightHoldAt-now>1 then
  s.straightHoldAt=now+1; e.startHold=(e.startHold or 0)+1; e.stats.flHold=(e.stats.flHold or 0)+1
  if push then e.stats.flPushed=(e.stats.flPushed or 0)+1 end
 end
end
local function capText(v) return v and v<K.unlimitedSpeed and string.format('%.0f',v) or 'aucune' end
-- Affinage 1.62 (sessions du 12 novembre : prudence de l'attaquant médiane 1,64 sur 2 741 lignes de suivi, cible
-- écartée de 3 à 5 m) : attaquant décalé de sa cible, cherchée parmi tous les voisins (à sa hauteur, elle n'est plus
-- « devant » dans la perception) ; jamais avec une autre voiture proche devant lui dans sa file.
local function passFreeOf(s,row,front)
 if s.state~='OVT_IN' and s.state~='OVT_HOLD' then return false end
 local r=P.find(row,s.target)
 if not r or abs(r.lat)<K.passFreeLat then return false end
 return not (front and front.index~=s.target and front.long>0 and front.gap<K.followRange)
end
-- Affinage 1.62 (départ de Zandvoort du 12 novembre : 20 contacts en 30 s, les deux premiers chocs par l'arrière sur
-- deux envols manqués, aucun lever de pied derrière eux) : voiture j encore dans son envol manqué (src/antics.lua), ou
-- depuis moins de K.anticBogGrace s.
local function bogging(e,j,now)
 local t=e.antics
 if not t or not t.poor or not t.poor[j] or (t.kind~='ac' and t.kind~='grid') then return false end
 local since=now-t.at
 return since>=0 and since<(t.react[j] or 0)+(t.bog[j] or 0)+K.anticBogGrace
end
M.passFreeTest=passFreeOf; M.boggingTest=bogging -- affinage 1.62 : tests
-- Affinage 1.62 (demande de la communauté, décision du pilote du 12 novembre) : recherche de l'aspiration en ligne droite.
-- Derrière une voiture (IA ou joueur) écartée d'au moins K.seekLat m de sa file, à moins de K.seekTime s (au plus
-- K.seekRange m), en vraie ligne droite (K.slipCorner, plus de K.slipSpeed km/h) avec encore K.seekAheadTime s de ligne
-- droite devant (point de freinage appris ou carte des lignes droites ; rien de connu : aucune recherche), l'IA se recale
-- derrière elle (rampe ordinaire, bornes de largeur, Monaco compris). Jamais vers un côté occupé ou un couloir pris, sous
-- drapeau, en neutralisation, au départ ou au premier tour attentif, pendant une cession ou une inattention, au freinage,
-- à côté d'une voiture, en zone interdite ou difficile, derrière une voiture qui cède, en difficulté ou qu'on rattrape
-- trop vite (plus de K.seekSaMax km/h, contact à moins de K.seekTTC s). Course, essais et qualifications (ni journée
-- circuit, ni hotlap) ; en qualifications, seulement en tour lancé et jamais avec une voiture lancée juste derrière.
-- Retour à la ligne quand il reste moins de K.seekReturnTime s de ligne droite. Un épisode par voiture de devant (journal
-- une fois, compteur de la minute). Renvoie le décalage voulu (repère de desired), ou nil.
local function slipSeek(e,s,a,row,p,profile,frame,now,rel,braking,ownBrake,early,i,g,m)
 local ok=rel~=nil and p.slipstreamEnabled and (profile=='C' or profile=='P' or profile=='Q') and g.offsetSign~=0 and frame.length>0 and a.splineValid
  and a.leftWidth>0 and a.rightWidth>0 and not early and not braking and ownBrake<K.passBrakeMax and a.brake<=K.ruleBrake
  and (a.cornerYaw or a.corner)>=K.slipCorner and a.corner>=K.slipCorner and a.kmh>K.slipSpeed
  and not s.yellow and not e.incidents.neutral and not e.incidents.red and not s.alongside and not s.bluePending and not s.yieldBlue
  and s.lapseUntil<=now and not s.returning and not s.zone.noOvertake and not s.hotspot
  and rel.long>0 and not rel.alongside and rel.gap<=min(K.seekRange,a.speed*K.seekTime) and abs(rel.lat)<=K.seekLatMax
  and rel.sa<=K.seekSaMax and rel.ttc>=K.seekTTC
 local seeking=(s.seekFront or 0)~=0
 if ok and seeking and s.seekFront~=rel.index then ok=false end
 -- Affinage 1.63 w2 (pilote, Monza : « dès qu'elles sont à la bonne distance, toutes les IA se mettent dans l'aspiration de
 -- celle de devant et y restent le plus longtemps possible ») : en course hors premier tour, recalage dès K.wakeAlignLat m.
 if ok and not seeking and abs(rel.lat)<(profile=='C' and K.wakeAlignLat or K.seekLat) then ok=false end
 if ok then
  local o=e.states[rel.index]; local ic=e.incidents.cars[rel.index]
  if yieldStates[o.state] or o.abnormal==true or ic and (ic.incident or ic.trouble) then ok=false end
 end
 if ok and profile=='Q' then
  local q=e.quali
  ok=q~=nil and q.active and q.push[i] and not (q.cars[i] and q.cars[i].cool)
  if ok then for j=1,row.count do local r=row.neighbors[j]; if r.long<0 and r.gap<=a.speed*K.seekTime and q.push[r.index] then ok=false; break end end end
 end
 if ok then
  local ahead=FirstLap.nextPoint(e.fl,a,frame.length)
  -- Aucun point de freinage connu : carte des lignes droites, là où elle est apprise (endroit vu assez souvent).
  if not (ahead<math.huge) and m.bins>0 and m.at>-math.huge then local b=Delta.bin(a.spline,m.bins); if m.seen[b]>=K.towMapSeen then ahead=m.run[b]*frame.length/m.bins end end
  if not (ahead<math.huge) or ahead<a.speed*(seeking and K.seekReturnTime or K.seekAheadTime) then ok=false end
 end
 if ok and abs(rel.lat)>=K.seekSettleLat then
  local side=rel.lat>0 and -1 or 1
  if not sideFree(row,side) or not P.corridor(frame.cars,frame.count,i,side,K.corridorMin,rel.index,g.occLatMax) then ok=false end
 end
 if not ok then s.seekFront=0; s.seekAt=nil; return nil end
 if not seeking then
  local cur=s.offset
  s.seekFront=rel.index; s.seekM=cur*(cur*g.offsetSign>0 and a.rightWidth or a.leftWidth)-rel.lat; s.seekLatch=now
  -- Une ligne et un compte par paire au plus toutes les K.seekLogGap s : un épisode coupé une image (courbe, frein) puis
  -- repris n'est pas un nouvel épisode pour le journal (course du 12 novembre : 479 lignes en 6 tours).
  if not (s.seekLogFront==rel.index and s.seekLogAt and now>=s.seekLogAt and now-s.seekLogAt<K.seekLogGap) then
   s.seekLogFront=rel.index; s.seekLogAt=now
   e.stats.slipSeek=(e.stats.slipSeek or 0)+1
   U.log(e.log,now,'INFO',string.format('aspiration recherchee: %s derriere %s (%.0f m, ecart lateral %.1f m)',a.name,frame.cars[rel.index].name,rel.gap,abs(rel.lat)),i)
  end
 elseif abs(rel.lat)>=K.seekSettleLat and now-s.seekLatch>=K.seekSettle then
  s.seekM=s.seekM-rel.lat; s.seekLatch=now
 end
 local d=U.clamp(s.seekM/(s.seekM*g.offsetSign>0 and a.rightWidth or a.leftWidth),-p.maxSideOffset,p.maxSideOffset)
 s.seekAt=d
 return d
end
-- Attaquant en attente qui a cherché l'aspiration de sa cible : déboîtement retenu tant que la ligne droite laisse plus
-- de K.seekPullMargin s au-delà du temps qu'il faut pour arriver à hauteur (M.pullOutTime), sauf déjà dans le sillage.
-- Affinage 1.63 (sessions F1 du 12 novembre : « il doit rester dans le sillage jusqu'au dernier moment, se décaler à
-- 30 cm ou 1 m ») : aussi pour tout attaquant dans le sillage direct de sa cible (au plus K.towLat m de côté, moins de
-- K.seekRange m) ; déboîtement à K.wakePullGap m, ou rapprochement arrêté depuis K.wakeStallTime s à moins de
-- K.wakeStallGap m (AC garde sa distance : rien de plus à gagner), ou ligne droite juste suffisante.
-- Affinage 2.0.2 (le pilote : « des IA déboîtent trop tôt, côte à côte en plein milieu de la ligne droite, l'aspiration est
-- perdue et le dépassement échoue » ; replays de Monza : 20 à 38 % des déboîtements dans le sillage à plus de 6 s du
-- freinage, aucun n'arrive à hauteur) : en course, hors premier tour, attaquant aligné dans le sillage d'une IA (au plus
-- K.towLat m de côté), point de freinage connu : déboîtement trop tôt s'il reste plus de K.pullOutSlackMax s de ligne droite
-- au-delà du temps qu'il faut pour arriver à hauteur (rapprochement mesuré, au moins le gain de l'aspiration K.slingGainKmh).
-- Il attend alors la fronde (seekLate) au lieu de déboîter à la sortie du virage.
local function towTooEarly(e,s,a,target,frame,profile)
 if not K.pullOutSlackMax or profile~='C' or (s.flW or 0)>0 or target.index==frame.player then return false end
 -- Attaquant pas tout à fait aligné (jusqu'à K.towTooEarlyLat m) aussi : il se recale (wakeAlign) au lieu de déboîter ; un
 -- vrai avantage de vitesse (K.towTooEarlySa km/h ou plus) n'a pas besoin de l'aspiration : déboîtement libre.
 if abs(target.lat)>K.towTooEarlyLat or target.sa>=K.towTooEarlySa or (target.long or 1)<=0 or target.gap<=K.wakePullGap or s.slowPlayerFor==target.index then return false end
 local np=FirstLap.nextPoint(e.fl,a,frame.length)
 if not (np<math.huge) then return false end
 local need=(target.gap+(a.length or 4.5))/max(target.sa/3.6,(K.slingGainKmh or 0)/3.6,K.pullOutClosingMin)
 return np/max(a.speed,1)>need+K.pullOutSlackMax
end
M.towTooEarlyTest=towTooEarly
local function seekLate(e,s,a,target,frame)
 -- Relecture 1.63 (S5) : sillage tardif entre IA seulement, jamais derrière le joueur (freinage imprévisible).
 local tow=target.index~=frame.player and abs(target.lat)<=K.towLat and target.gap<=K.seekRange
 -- Affinage 1.64 (Monza, session 12 du 13 novembre : « une voiture derrière une autre se décale trop tôt, elle doit se
 -- décaler au dernier moment, à 30 cm de celle qui la précède » ; 97 déboîtements sur 117 jamais plus près que 4 m, 69 à
 -- 7 m ou plus) : en course, hors premier tour, derrière une IA, point de freinage connu, en ligne droite : un attaquant
 -- encore à moins de K.lastPullLat m de côté reste dans le sillage au lieu de déboîter aussitôt ; il ne déboîte qu'à
 -- K.wakePullGap m (validé en jeu), au point de fronde (arriver à hauteur juste avant le freinage, M.pullOutTime), ou
 -- s'il fonce sur sa cible (contact à moins de K.lastPullTTC s).
 local late=K.lastPullEnabled and e.profile=='C' and (s.flW or 0)<=0 and target.index~=frame.player and (target.long or 1)>0
  and target.gap<=K.seekRange and abs(target.lat)<=K.lastPullLat and (a.corner or 1)>=K.passCornerC
 if late then
  local npL=FirstLap.nextPoint(e.fl,a,frame.length)
  if npL<math.huge then
   s.wakeStallAt=nil
   -- Décision du pilote (13 novembre, questionnaire) : déboîtement à K.lastPullGap m (1 m) au lieu de K.wakePullGap m.
   -- Sécurité : de devant qui lève le pied (plus de K.closeInFrontDecel m/s², mesuré d'une image à l'autre) ou freine
   -- alors que l'attaquant est à K.wakePullGap m ou moins : déboîtement aussitôt (la rampe ne va jamais vers un côté
   -- occupé ; AC freine derrière sinon).
   local fc=frame.cars and frame.cars[target.index]
   local decel=0
   if fc then
    if s.lpFront==target.index and s.lpT and e.time>s.lpT then decel=(s.lpV-fc.speed)/(e.time-s.lpT) end
    s.lpFront=target.index; s.lpV=fc.speed; s.lpT=e.time
   end
   if target.gap<=K.wakePullGap and (decel>K.closeInFrontDecel or fc and (fc.brake or 0)>K.ruleBrake) then s.lastPullWhy='lift'; return true end
   if target.gap<=K.lastPullGap then s.lastPullWhy='gap'; return true end
   if target.sa>0 and target.gap/(target.sa/3.6)<=K.lastPullTTC then s.lastPullWhy='ttc'; return true end
   local closing=max(target.sa/3.6,K.slingGainKmh/3.6)
   local need=(target.gap+a.length)/max(closing,K.pullOutClosingMin)
   -- Fenêtre de la fronde (comme avant : M.pullOutTime exige encore la place d'arriver à hauteur).
   local go=npL/max(a.speed,1)<=need*K.passSoonShare+K.seekPullMargin
   -- Affinage 1.64 x1 (session 13 : frondes Ã  14-21 m, perdues) : pas de fronde au-delÃ  de K.slingMaxGap m.
   if go and K.slingMaxGap and target.gap>K.slingMaxGap then go=false end
   s.slingNp=go and closing>target.sa/3.6 and npL or nil
   if go then s.lastPullWhy='sling' end
   return go
  end
 end
 if (s.seekFront or 0)~=target.index and not tow then s.wakeStallAt=nil; return true end
 if target.gap<=(tow and K.wakePullGap or K.pullOutCloseGap) then return true end
 -- Compte repris si la règle n'a pas été jugée à l'image précédente (ou horloge recalée).
 if s.wakeSeen==nil or e.time<s.wakeSeen or e.time-s.wakeSeen>0.25 then s.wakeStallAt=nil end
 s.wakeSeen=e.time
 if target.sa<K.wakeStallSa and target.gap<=K.wakeStallGap then
  s.wakeStallAt=s.wakeStallAt or e.time
  -- Affinage 1.63 (courses du 13 novembre : 111 fins « cible plus rapide » et 91 « sans rapprochement » à 9-12 m au plus
  -- près, déboîtés dès que le rapprochement s'arrêtait, aspiration perdue, AC garde sa distance) : en course, hors premier
  -- tour, plus loin que K.wakeStallGapRace m et point de freinage connu : pas de déboîtement sur le seul arrêt du
  -- rapprochement ; il reste dans le sillage et déboîte au moment de la fronde (plus bas).
  -- Affinage 1.63 (Monza, session 2 du 13 novembre : 44 fins « cible plus rapide » à 4-7 m au plus près, la fronde ne
  -- jouait qu'au-delà de 6 m) : fronde dès K.slingMinGap m (déboîtement immédiat seulement à K.wakePullGap m ou moins).
  local sling=tow and K.slingGainKmh and e.profile=='C' and (s.flW or 0)<=0 and target.gap>(K.slingMinGap or K.wakeStallGapRace)
  local np=FirstLap.nextPoint(e.fl,a,frame.length)
  if not (sling and np<math.huge) and e.time-s.wakeStallAt>=K.wakeStallTime then return true end
 else s.wakeStallAt=nil end
 local np=FirstLap.nextPoint(e.fl,a,frame.length)
 if not (np<math.huge) then return true end
 -- Affinage 1.63 : fronde : dans le sillage en course, l'aspiration donne au moins K.slingGainKmh km/h au déboîtement ;
 -- sans rapprochement mesuré, le temps voulu paraissait toujours long et l'attaquant déboîtait aussitôt.
 local closing=target.sa/3.6
 if tow and K.slingGainKmh and e.profile=='C' and (s.flW or 0)<=0 then closing=max(closing,K.slingGainKmh/3.6) end
 local need=(target.gap+a.length)/max(closing,K.pullOutClosingMin)
 local go=np/max(a.speed,1)<=need*K.passSoonShare+K.seekPullMargin
 -- Décision du pilote 2026-11-14 (retour au déboîtement de S12, attaque vivante gardée) : pas de fronde au-delà de
 -- K.slingMaxGap m sur ce chemin non plus (x1 : frondes de 14 à 21 m perdues en S13).
 if go and tow and K.slingMaxGap and e.profile=='C' and (s.flW or 0)<=0 and target.gap>K.slingMaxGap then go=false end
 -- Journal : déboîtement à la fronde (dans le sillage, sans rapprochement mesuré), noté au déboîtement.
 s.slingNp=go and closing>target.sa/3.6 and np or nil
 return go
end
M.slipSeekTest=slipSeek; M.seekLateTest=seekLate
-- Affinage 1.64 (Monza, session 12 : à 676 s, Grøndal abandonne son attaque « côté fermé », revient vers la ligne et
-- Greensmith, collé derrière en diagonale, le percute à 28 km/h) : en course, l'abandon (OVT_OUT) ne revient vers la ligne
-- que si aucune voiture n'est à moins de K.exitRearGap m derrière en diagonale (de K.exitRearLatMin à K.exitRearLatMax m
-- de côté) ; sinon le décalage est tenu, au plus K.exitHoldMax s après le début de l'abandon.
local function exitHold(e,s,row,now,profile)
 if not K.exitRearGap or profile~='C' then return false end
 local diag=false
 for j=1,row.count do local r=row.neighbors[j]; if r.long<0 and r.gap<K.exitRearGap and abs(r.lat)>=K.exitRearLatMin and abs(r.lat)<=K.exitRearLatMax then diag=true; break end end
 if diag and now-(s.since or now)<K.exitHoldMax then
  if not s.exitHoldLogged then s.exitHoldLogged=true; e.stats.exitHold=(e.stats.exitHold or 0)+1 end
  return true
 end
 s.exitHoldLogged=nil
 return false
end
M.exitHoldTest=exitHold
-- 2.0.6 s (passe 16, étude 14, décision du pilote du 25 novembre : lignes calculées par l'app) : intérieur du prochain
-- virage pour l'attaque, lu sur la trajectoire IA (Snapshot.turnInfo : sens, distance du braquage, changement de cap)
-- depuis le prochain point de freinage connu ou appris (au plus K.insideAheadMax m ; sinon depuis la voiture), et la
-- largeur de la piste au braquage (Snapshot.sidesAhead) ; relu au plus toutes les K.insidePeriod s par attaquant (et
-- pour chaque nouvelle cible), jamais à chaque image. Course, côté de dépassement « auto » seulement ; 0 : règle d'avant.
local function insideSide(e,s,a,front,frame,p,profile,g,now)
 if not K.insideEnabled or profile~='C' or p.overtakeSide~='auto' or g.offsetSign==0 or not a.splineValid or frame.length<=0 then return 0 end
 if s.insideFor~=front.index or now>=(s.insideAt or -math.huge) or s.insideAt-now>K.insidePeriod then
  s.insideFor=front.index; s.insideAt=now+K.insidePeriod; s.insideSide=0
  local np=FirstLap.nextPoint(e.fl,a,frame.length)
  local known=np<K.insideAheadMax
  local turn,dist,total=Snapshot.turnInfo(known and (a.spline+np/frame.length)%1 or a.spline,frame.length)
  local ahead=(known and np or 0)+(dist or 0)
  if turn~=0 and total>=K.insideTurnMin and ahead>=K.insideAheadMin and ahead<=max(K.insideAheadMin,a.speed*K.insideAheadTime) then
   local side=(turn>0) and -1 or 1 -- même conversion que la défense anticipée (côté du centre du virage)
   local l,r=Snapshot.sidesAhead(a.spline,ahead,frame.length)
   local w=l and (side*g.offsetSign>0 and r or l)
   if w and w>=K.insideRoomMin then s.insideSide=side; s.insideAhead=ahead end
  end
 end
 return s.insideSide or 0
end
M.insideSideTest=insideSide
-- 2.0.8.1 (départs du pilote du 9 décembre, sonde latérale : au premier tour, les IA qui arrivaient à l'intérieur d'une
-- courbe rapide, sur le vibreur (position sur la largeur de la piste +0,6 à +0,84 côté intérieur, 210-225 km/h), partaient
-- en tête-à-queue sur pneus froids ; celles du milieu de la piste passaient ; décision du pilote : « lever avant ») :
-- en course, au premier tour seulement, une IA qui va entrer dans une courbe rapide (Snapshot.turnInfo : virage à moins de
-- K.coldInsideTime s, changement de cap d'au moins K.coldInsideTurnMin rad) du côté intérieur de la piste (position
-- ac.worldCoordinateToTrack d'au moins K.coldInsideShare de la demi-largeur, côté du centre du virage) lève le pied en ligne
-- droite : vitesse plafonnée à K.coldInsideKmh, atteinte à K.coldInsideDecel km/h par seconde au plus (jamais de gros
-- freinage), gardée tant qu'elle reste à l'intérieur (au moins K.coldInsideRelease) dans le virage, au plus
-- K.coldInsideMax s ; jamais de déplacement latéral. Relu toutes les K.coldInsidePeriod s par voiture. Retourne le plafond
-- (km/h) ou nil.
-- 2.1.0 (Silverstone, 16 déc.) : place pour un Boost : prochain point de freinage appris (src/firstlap.lua) à au moins
-- K.boostBrakeLead s à la vitesse actuelle, ou inconnu. Champ de M (upvalues de la fonction appelante).
function M.boostRoom(e,s,a,now)
 if not e.fl or not e.frame then return true end
 if s.npAt~=now then s.npAt=now; s.np=FirstLap.nextPoint(e.fl,a,e.frame.length) end
 local np=s.np or math.huge
 return np==math.huge or np>=a.speed*K.boostBrakeLead
end
function M.coldInsideCap(e,i,s,now,dt)
 local frame=e.frame; local a=frame.cars[i]; local g=e.runtimeG or e.g
 -- 2.1.0 (décision du pilote du 10 décembre) : levée selon l'agressivité du départ, aucune au plus agressif.
 local bold=C.startBoldness(e.run)
 local lapOne=K.coldInside and bold<1 and e.profile=='C' and frame.started and frame.length>0 and a.valid and a.control and not a.player and not a.pit
  and a.splineValid and (a.lap or 0)<1+(e.lapBase and e.lapBase[i] or 0) and g and g.offsetSign~=0
 if not lapOne then
  if s.coldInside then s.coldInside=false; U.log(e.log,now,'INFO',string.format('premier tour: %s rendu apres %.1f s (fin du tour ou voiture rendue)',a.name,now-(s.coldInsideSince or now)),i) end
  s.coldInsideLimit=nil; s.coldInsideSpent=false; return nil
 end
 if now>=(s.coldInsideAt or -math.huge) then
  s.coldInsideAt=now+K.coldInsidePeriod
  local turn,dist,total=Snapshot.turnInfo(a.spline,frame.length)
  local share
  if turn~=0 then
   -- Côté du centre du virage (même conversion que insideSide) : à droite quand side*offsetSign>0 ; x de -1 (gauche) à +1.
   local side=(turn>0) and -1 or 1
   local across=Snapshot.trackAcross(a)
   if across then share=(side*g.offsetSign>0 and 1 or -1)*across end
  end
  -- Rendue au bout de K.coldInsideMax s : pas reprise avant d'avoir quitté l'intérieur (ou la fin du virage).
  if s.coldInsideSpent and not (share and share>=K.coldInsideRelease) then s.coldInsideSpent=false end
  if not s.coldInside then
   -- 2.1.0 (Imola, 16 déc., décision du pilote) : jamais posé au freinage, ni avant une chicane (Snapshot.reverseAfter :
   -- l'intérieur y change de côté et l'IA y freine de toute façon sous le plafond ; à Imola, plafond levé puis remis en
   -- plein freinage de Villeneuve, trois tête-à-queue).
   if not s.coldInsideSpent and share and share>=K.coldInsideShare and total>=K.coldInsideTurnMin and (dist or 0)<=max(K.coldInsideAheadMin,a.speed*K.coldInsideTime) and a.kmh>=K.coldInsideFromKmh
    and (a.brake or 0)<K.drsAiBrake and Snapshot.reverseAfter(a.spline,frame.length,dist,turn,K.coldChicaneGap)<K.coldChicaneBack then
    local limitKmh=K.coldInsideKmh+(K.coldInsideBoldKmh-K.coldInsideKmh)*bold
    -- 2.2.0 (remarque du pilote du 23 décembre : « la voiture ralentit dans des virages, on ne sait pas pourquoi » ; grande courbe de
    -- Monza : plafond de 180 km/h pendant 5,6 s là où une GT passe à fond) : plafond selon le rayon de la courbe (K.coldInsideLat m/s²),
    -- jamais sous les K.coldInsideKmh d'avant ; virage lent (sous K.coldInsideSlowKmh), où l'IA freine d'elle-même : pas de plafond.
    local bend=Snapshot.bendRadius(a.spline,frame.length,dist or 0); local own=bend and 3.6*math.sqrt(K.coldInsideLat*bend) or nil
    -- F1 à Monza, 23 décembre à 15 h 07 (le pilote : « la voiture s'est mise à ralentir et a laissé passer celle de derrière, alors qu'il n'y
    -- avait aucun obstacle devant ») : 7 F1 tenues à 234 km/h dans la grande courbe, les autres à 270-290 : courbe douce (rayon de plus de
    -- K.coldInsideRadius m) : jamais de plafond, quelle que soit la voiture.
    if own and (own<K.coldInsideSlowKmh or bend>K.coldInsideRadius) then s.coldInsideSpent=true; return nil end
    s.coldInsideTop=own and max(limitKmh,own) or nil; limitKmh=s.coldInsideTop or limitKmh
    s.coldInside=true; s.coldInsideSince=now; s.coldInsideLimit=max(a.kmh,limitKmh)
    e.stats.coldInside=(e.stats.coldInside or 0)+1
    U.log(e.log,now,'INFO',string.format('premier tour: %s a l interieur d un virage rapide (%+.2f), leve le pied (%.0f -> %.0f km/h, virage a %.0f m)',a.name,share,a.kmh,limitKmh,dist or 0),i)
   end
  -- 2.1.0 (Imola, 16 déc., décision du pilote) : jamais rendu pendant un freinage : tenu jusqu'à la fin du freinage.
  elseif (not (share and share>=K.coldInsideRelease) or now-s.coldInsideSince>=K.coldInsideMax) and (a.brake or 0)<K.drsAiBrake then
   s.coldInside=false; s.coldInsideLimit=nil; s.coldInsideSpent=share~=nil and share>=K.coldInsideRelease
   U.log(e.log,now,'INFO',string.format(share and share>=K.coldInsideRelease and 'premier tour: %s rendu apres %.1f s (duree, %.0f km/h)' or 'premier tour: %s rendu apres %.1f s (plus a l interieur, %.0f km/h)',a.name,now-s.coldInsideSince,a.kmh),i)
  end
 end
 if not s.coldInside then return nil end
 local target=max(K.coldInsideKmh+(K.coldInsideBoldKmh-K.coldInsideKmh)*bold,s.coldInsideTop or 0) -- 2.1.0 : selon l'audace du départ ; 2.2.0 : et le rayon
 s.coldInsideLimit=U.approach(max(s.coldInsideLimit or a.kmh,target),target,K.coldInsideDecel*(dt or 0))
 return s.coldInsideLimit
end
-- Beta 1.62 : fonctions rarement appelées par M.step, regroupées pour rester loin de la limite de 60 upvalues de LuaJIT.
-- Affinage 1.63 w3 (Monza, session 3 du 13 novembre : 56 fins « sans rapprochement » et 65 « cible plus rapide » à
-- 10-12 m au plus près ; prudence de suivi ×1,3 et radar à 1,2 s gardaient le suiveur à une dizaine de mètres : ni
-- fronde ni attaque au freinage) : en course, hors premier tour, suiveur aligné dans le sillage d'une IA (au plus
-- K.towLat m de côté, de K.closeInMin à K.closeInGap m), en ligne droite au-delà de K.closeInKmh km/h, sans freinage
-- d'aucun des deux, à plus de K.closeInBrakeLead s du prochain point de freinage (connu), contact à plus de K.closeInTTC s :
-- rapprochement d'au plus K.closeInMaxSa km/h (jamais un vrai obstacle), hors lancement du départ : il se rapproche
-- (prudence K.closeInCaution, radar limité au garde-fou K.closeInRadarTTC s sur cette voiture).
local function closeInOf(e,s,a,front,frame,p,profile,firstLap,ownBrake,starting)
 if not K.closeInEnabled or profile~='C' or firstLap or starting or not frame.started or not front or front.long<=0 or front.index==frame.player then return false end
 if s.yellow or s.bluePending or s.yieldBlue or e.incidents.neutral or e.incidents.red or s.state=='AVOID' or s.state=='CALM' or yieldStates[s.state] then return false end
 if front.gap<K.closeInMin or front.gap>K.closeInGap or abs(front.lat)>K.towLat or (front.sa or 0)>K.closeInMaxSa then return false end
 if a.kmh<K.closeInKmh or a.corner<p.cornerMin or (a.cornerYaw or a.corner)<K.slipCorner or ownBrake>K.ruleBrake then return false end
 local fc=frame.cars[front.index]
 if not fc or not fc.valid or fc.pit then return false end
 -- Affinage 1.63 w3 (Monza, session 4 : 33 contacts, « touche l arriere » au freinage de la Prima Variante et de la
 -- Parabolica, suiveur à 3-6 m qui ne freinait pas à temps) : décélération de la voiture de devant mesurée d'une image à
 -- l'autre ; levée de pied ou freinage devant, rapprochement de plus de K.closeInNearSa km/h à moins de K.closeInNearGap m
 -- ou point de freinage inconnu ou à moins de K.closeInBrakeLead s : fin aussitôt, et pas de reprise avant
 -- K.closeInHoldOff s.
 local now=e.time
 local decel=0
 if s.ciFront==front.index and s.ciT and now>s.ciT then decel=(s.ciV-fc.speed)/(now-s.ciT) end
 s.ciFront=front.index; s.ciV=fc.speed; s.ciT=now
 local np=FirstLap.nextPoint(e.fl,a,frame.length)
 local stop=(fc.brake or 0)>K.ruleBrake or decel>K.closeInFrontDecel or front.gap<K.closeInNearGap and (front.sa or 0)>K.closeInNearSa
  or not (np<math.huge) or np<a.speed*K.closeInBrakeLead
 if stop then if s.closeIn then s.closeInBlockUntil=now+K.closeInHoldOff end; return false end
 if now<(s.closeInBlockUntil or -math.huge) then return false end
 if (front.ttc or math.huge)<K.closeInTTC then return false end
 return true
end
M.closeInTest=closeInOf
-- Affinage 1.64 q1 (Monza : retour à la référence propre S8 ; décision du pilote : des dépassements sans rapprocher les
-- voitures au freinage) : voiture attaquée en ligne droite, attaquant engagé sur elle (côte à côte, OVT_HOLD) dont le
-- nez arrive au moins à sa hauteur à K.overlapYieldShare de sa longueur, de côté (au moins K.passFreeLat m), au moins
-- K.overlapYieldBrakeLead s avant son point de freinage connu (jamais près d'un freinage ni point inconnu : le duel au
-- virage décide là) : elle lève légèrement le pied (accélérateur au plus 1-K.overlapYieldThrottle), au plus
-- K.overlapYieldMax s par épisode puis K.overlapYieldHoldOff s sans ; course seulement, jamais au premier tour, au
-- départ, sous drapeau, en cession ou pour une voiture déjà lente. Renvoie l'index de l'attaquant ou nil.
local function overlapYieldOf(e,s,a,row,frame,p,profile,firstLap,ownBrake,starting,i)
 if not K.overlapYieldEnabled or profile~='C' or firstLap or starting or not frame.started or not row then return nil end
 if s.yellow or s.bluePending or s.yieldBlue or s.abnormal or e.incidents.neutral or e.incidents.red or s.state=='AVOID' or s.state=='CALM' or yieldStates[s.state] then return nil end
 if a.kmh<K.overlapYieldKmh or a.corner<p.cornerMin or ownBrake>K.ruleBrake then return nil end
 local now=e.time
 if now<(s.ovyBlockUntil or -math.huge) then return nil end
 local np=FirstLap.nextPoint(e.fl,a,frame.length)
 if not (np<math.huge) or np<a.speed*K.overlapYieldBrakeLead then return nil end
 local half=(a.length or K.length)*K.overlapYieldShare
 for j=1,row.count do
  local r=row.neighbors[j]; local os=e.states[r.index]
  if os and os.target==i and os.state=='OVT_HOLD' and r.index~=frame.player and r.long<=0 and r.long>=-half and abs(r.lat)>=K.passFreeLat then
   return r.index
  end
 end
 return nil
end
M.overlapYieldTest=overlapYieldOf
-- Beta 1.64 (lot 5, décision du pilote du 13 novembre) : IA autorisée à se dédoubler : ni file sous drapeau ni file
-- stricte ; au plus Incidents.SK.rel km/h plus vite que la voiture de la file ou la voiture de sécurité la plus proche
-- devant elle ou à sa hauteur (enveloppe de freinage jusqu'à K.queueKeep m d'elle).
local function unlapCap(e,frame,i,a,cap,p)
 local inc=e.incidents; local best,bj=K.scWatch,0
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=i and b.valid and not b.pit and b.splineValid and (j==inc.safety or inc.cars[j] and inc.cars[j].inTrain) then
   local both=(a.length or K.length)+(b.length or K.length)
   local d=U.spline(b.spline-a.spline)*frame.length-both*0.5
   if d>-both and d<best then best=d; bj=j end
  end
 end
 if bj==0 then return cap end
 local vt=(frame.cars[bj].kmh+Incidents.SK.rel)/3.6
 return min(cap,max(K.trafficMinSpeed,math.sqrt(vt*vt+2*p.yellowDecel*max(0,best-K.queueKeep))*3.6))
end
-- 2.0.6 w (passe 21, course du 26 novembre : voiture arrêtée à 10,8 m de la trajectoire, à l'extérieur d'un virage, dans
-- l'axe de la ligne droite d'approche : évitée dès 150 m, niveau coupé) : obstacle loin de l'IA dans le repère de la piste
-- (écarts à la trajectoire des IA, plus de K.latPass + 1 m entre les deux) : jamais évité, même s'il paraît droit devant
-- dans le repère du cap. Écart de l'IA : celui du jugement des collisions (a.trackLat), sinon (jugement coupé) son
-- décalage commandé fois la demi-largeur de son côté (repère du SDK : décalage*offsetSign>0 -> largeur droite, comme
-- src/incidents.lua sideEdge) ; écart inconnu de l'une ou de l'autre : évitée comme avant.
local function ownLineLat(a,s,g)
 local la=a.trackLatValid and a.trackLat or a.lineLatValid and a.lineLat or nil
 if la==nil and s and g and (g.offsetSign or 0)~=0 and (a.leftWidth or 0)>0 and (a.rightWidth or 0)>0 then
  local o=s.offset or 0; la=o*(o*g.offsetSign>0 and a.rightWidth or a.leftWidth)
 end
 return la
end
local function otherLineLat(b) return b.lineLatValid and b.lineLat or b.trackLatValid and b.trackLat or nil end
-- 2.0.8.1 b (B, course du pilote du 8 décembre à Silverstone, 33 IA : IA sortie large à l'Abbey, à 13 m de la
-- trajectoire, revenue à 68 km/h en coupant la file devant une IA à 186 km/h, choc à 91 km/h d'écart ; trop rapide pour
-- un obstacle, trop loin sur le côté pour le radar avant jusqu'au dernier moment) : voiture hors piste (plus de deux roues
-- dehors), jamais le joueur ni une voiture dans la voie des stands ou qui en sort, devant, au plus K.rejoinThreatRatio de
-- la vitesse de l'IA et au moins K.rejoinThreatSa km/h plus lente, au moins K.rejoinThreatMinKmh km/h, contact à moins de
-- K.rejoinThreatTime s au rapprochement actuel : obstacle à contourner si elle revient vers la file de l'IA.
-- 2.0.8.1 d (relecture du 8 décembre au soir : écart et vitesse latérale lus dans le repère du cap de l'IA ; en courbe, une
-- voiture qui longe la piste dehors, ou qui s'en éloigne, paraissait revenir : la plupart des 20 cas d'Imola ; décision
-- du pilote : repère de la piste) : écart à la trajectoire des deux dans le repère de la PISTE (a.trackLat, relu toutes
-- les K.blameLatPeriod s, aussi pour toute voiture hors piste, src/snapshot.lua) : au plus K.rejoinThreatLat m entre
-- les deux, et cet écart qui diminue d'au moins K.rejoinThreatRate m/s (a.trackLatRate, deux lectures successives) ;
-- écart ou vitesse inconnus : jamais une menace.
local function rejoinThreat(e,a,r,o,now,s,g)
 if not K.rejoinThreat or o==nil or o.player or o.pit or o.offtrack~=true or r.long<=0 then return false end
 local so=e.states[r.index]
 if so and (now<(so.pitExitUntil or 0) or now<(so.pitGuardUntil or 0)) then return false end
 if o.kmh>K.rejoinThreatRatio*a.kmh or a.kmh-o.kmh<K.rejoinThreatSa then return false end
 -- Course de Spa du 8 décembre (essai de la correction) : voiture sortie large qui s'arrêtait hors piste, évitée à 100 m et
 -- à 6 km/h : au moins K.rejoinThreatMinKmh km/h (une voiture presque arrêtée ne coupe pas la file à temps ; arrêtée :
 -- obstacle ordinaire) et contact à moins de K.rejoinThreatTime s au rapprochement actuel.
 if o.kmh<K.rejoinThreatMinKmh or r.gap>(a.kmh-o.kmh)/3.6*K.rejoinThreatTime then return false end
 local la=ownLineLat(a,s,g)
 if la==nil or o.trackLatValid~=true or o.trackLatRateValid~=true then return false end
 local apart=o.trackLat-la
 if abs(apart)>K.rejoinThreatLat then return false end
 return apart*o.trackLatRate<0 and abs(o.trackLatRate)>=K.rejoinThreatRate
end
-- 2.0.8.1 d (relecture du 8 décembre au soir : une seule image sous un seuil faisait sortir de l'évitement, côté et part
-- repartis de zéro au retour) : voiture j retenue comme menace par l'IA (s.rejoinFor) il y a moins de K.rejoinThreatHold s.
-- Champ de M (pas une locale) : M.step est à la limite des upvalues de LuaJIT (tests/review162y.lua).
function M.rejoinHeld(s,j,now) return s.rejoinFor==j and now<(s.rejoinUntil or 0) end
local function lineApart(a,b,s,g)
 local la,lb=ownLineLat(a,s,g),otherLineLat(b)
 return la~=nil and lb~=nil and abs(la-lb)>K.latPass+1
end
local H={craft=require('src/racecraft'),lineApart=lineApart,launchMapFresh=launchMapFresh,towTooEarly=towTooEarly,closeInOf=closeInOf,overlapYieldOf=overlapYieldOf,capText=capText,limitText=limitText,aeroMap=aeroMap,aeroRuns=aeroRuns,finalLapsFor=finalLapsFor,urgency=urgency,towStart=towStart,playerSlow=playerSlow,yellowPassOk=yellowPassOk,rejoining=rejoining,straightHoldCount=straightHoldCount,laneHold=laneHold,passFinished=passFinished,passEnd=passEnd,lapsAhead=lapsAhead,yieldRefused=yieldRefused,firstLapHeld=firstLapHeld,inviteGeometry=inviteGeometry,passFreeOf=passFreeOf,bogging=bogging,slipSeek=slipSeek,seekLate=seekLate,exitHold=exitHold,insideSide=insideSide,startPackJudge=startPackJudge}
-- 2.0.9.1 (course du pilote du 11 décembre : trois IA sorties en doublant, décalées de 1 à 4 m, dans une courbe prise vers
-- 290 km/h ; décision du pilote du même jour : « dépassement rendu avant ») : à chaque tour, toute séance, IA en
-- dépassement au-delà de K.passCornerKmh km/h devant une courbe rapide (Snapshot.turnInfo : changement de cap d'au moins
-- K.passCornerTurnMin rad, braquage à moins de max(K.passCornerAheadMin m, K.passCornerTime s)) : vrai jusqu'à ce qu'il
-- n'y ait plus de courbe devant (jamais rendu à mi-courbe sur un autre critère). Relu toutes les K.passCornerPeriod s.
-- 2.1.0 (cahier des charges, axe 1) : demi-largeur du cône de sillage à gap m derrière la voiture de tête : étroite au
-- contact, plus large au loin, jamais au-delà de K.towLat (la largeur d'avant, partagée par d'autres règles).
-- 2.2.0 (relecture du 22 déc. 2026) : prudence baissée du passage franc hors course (K.frankCaution) seulement si l'écart
-- latéral avec la cible dépasse déjà les deux demi-largeurs plus K.frankClear m, sans freinage du pilote et pas à moins de
-- K.closeInBrakeLead s d'un point de freinage connu. Avant : aussi à 1,2 m d'écart (recouvrement) derrière une cible qui
-- freine, avec un vrai risque de la toucher.
function H.frankOpen(e,s,a,row,frame,ownBrake)
 local r=P.find(row,s.target); local b=r and frame.cars[s.target]
 if not b or ownBrake>K.ruleBrake or math.abs(r.lat)<((a.width or 0)+(b.width or 0))*0.5+K.frankClear then return false end
 local np=FirstLap.nextPoint(e.fl,a,frame.length)
 return not (np<a.speed*K.closeInBrakeLead)
end
-- Voiture retenue derrière un attaquant décalé : tout voisin derrière à K.frankHeldGap m au plus. row.back ne va qu'à
-- K.latYield m de côté : l'attaquant décalé de 3 à 5 m n'y voyait pas la file restée sur la trajectoire.
function H.heldBehind(row)
 for j=1,row.count do local r=row.neighbors[j]; if r.long<0 and r.gap>=0 and r.gap<=K.frankHeldGap then return true end end
 return false
end
-- Plafond de prudence de l'attaquant décalé ; dès que la prudence baissée ne s'applique plus, la prudence normale revient
-- aussitôt (s.closeInOffAt, comme le rapprochement en course), sans le lissage habituel.
function H.frankCare(e,s,a,row,frame,profile,passFree,ownBrake,now)
 local open=passFree and profile~='C' and s.frankNowAt==now and H.frankOpen(e,s,a,row,frame,ownBrake)
 if s.frankLow and not open then s.closeInOffAt=now end
 s.frankLow=open or false
 return open and U.lerp(K.frankCaution,K.frankCautionWet,U.clamp(a.wet or 0,0,1)) or K.passFreeCaution
end
function H.towCone(gap)
 if not K.towCone then return K.towLat end
 return math.min(K.towLat,K.towConeBase+K.towConeSlope*math.max(0,gap or 0))
end
-- Relecture du 14 décembre : la courbe qui commence dist m devant est rapide quand l'allure libre apprise de la voiture
-- (freeAt : la sienne, sinon celle de sa classe) au braquage (la plus basse sur K.passCornerPaceSpan m) est d'au moins
-- K.passCornerPaceKmh km/h ; allure inconnue partout (premier tour) : rapide, comme avant. Tour 2 : jamais comparée à la
-- vitesse du moment (le verdict basculait pendant le freinage) : le verdict ne dépend que de l'endroit.
-- 2.2.0 (courses du 23 décembre : 24 attaques sur 58 à Monza et 14 sur 28 en Formule 1 à Spa rendues « avant une courbe rapide », presque
-- toutes devant un gros freinage, 250 -> 50 km/h : allure pas encore apprise = jugée rapide ; Haulle, rabattu derrière Matthews à 309 km/h,
-- l'a percuté au freinage) : allure inconnue, mais un point de freinage appris juste avant le virage : pas une courbe rapide.
function H.brakingAhead(e,a,length,dist)
 local fl=e.fl; if not fl or not a.splineValid or length<=0 then return false end
 for j=1,fl.count or 0 do local d=U.spline(fl.points[j]-a.spline)*length; if d>=-K.passCornerBrakeBack and d<=dist+K.passCornerPaceSpan then return true end end
 return FirstLap.nextPoint(fl,a,length)<=dist+K.passCornerPaceSpan
end
function H.fastCorner(e,s,a,frame,dist)
 if (K.passCornerPaceKmh or 0)<=0 or not e.delta or (e.delta.bins or 0)<=0 or frame.length<=0 then return true end
 local bins,len,p=e.delta.bins,frame.length,e.run
 local low=math.huge
 for d=0,K.passCornerPaceSpan,K.passCornerPaceStep do
  local v=freeAt(e,s,Delta.bin((a.spline+(dist+d)/len)%1,bins),p)
  if v>0 and v<low then low=v end
 end
 if low==math.huge then return not H.brakingAhead(e,a,len,dist) end
 if low*3.6<K.passCornerPaceKmh then return false end
 -- Tour 3 de la relecture : et pas un virage pris après un gros freinage : allure au braquage d'au moins
 -- K.passCornerPaceShare de la plus haute allure apprise des K.passCornerApproach m d'avant (les deux lues sur la carte
 -- d'allure : jamais la vitesse du moment) ; approche inconnue : le seuil absolu seul.
 local top=0
 for d=K.passCornerPaceStep,K.passCornerApproach,K.passCornerPaceStep do
  local v=freeAt(e,s,Delta.bin((a.spline+(dist-d)/len)%1,bins),p)
  if v>top then top=v end
 end
 return top<=0 or low>=K.passCornerPaceShare*top
end
M.fastCornerTest=H.fastCorner -- 2.2.0 : tests
-- 2.2.0 (nuit du 23 au 24 décembre, sept courses à Monza : aux deux Lesmo, quatre roues dehors 8 fois sur 57 à moins de 6 m de la voiture de
-- devant, 9 fois sur 1 088 plus loin ; la moitié finit en tête-à-queue) : l'air perturbé lui enlève de l'appui, elle visait la même vitesse.
-- Virage pris vite (allure libre apprise de K.wakeSlow à K.wakeFast km/h) à K.wakeLook m au plus, voiture dans l'axe à moins de K.wakeGap m :
-- niveau baissé de K.wakeLevel au plus (à K.wakeFull m). Jamais en sortie de virage. Rend le facteur de niveau.
-- Niveau au-dessus de 100 % (course du 24 décembre à 4 h 42, toutes à 110 % : 10 tête-à-queue, la plupart seules, Lesmo et Ascari vers 100 à
-- 125 km/h) : K.topFastEase de moins dans ces virages, voiture devant ou non, jusqu'à la fin du virage.
function M.wakeLift(e,s,a,row,frame,now,p)
 local top=(s.top or 0)*K.topFastEase
 if e.profile~='C' and top<=0 or not frame.started or a.pit or s.startOpen or s.leavingCorner and top<=0 or a.kmh<K.wakeSlow or not e.delta or (e.delta.bins or 0)<=0 or frame.length<=0 then return 1 end
 local f=row.front>0 and row.neighbors[row.front] or nil
 local near=e.profile=='C' and not s.leavingCorner and f~=nil and (f.long or 0)>0 and (f.gap or 99)<K.wakeGap and abs(f.lat or 0)<=K.wakeLat
 if not near and top<=0 then return 1 end
 if now>=(s.wakeAt or -math.huge) then
  s.wakeAt=now+K.passCornerPeriod; local low,at,top=math.huge,0,0; local step=K.passCornerPaceStep
  local function pace(d) return freeAt(e,s,Delta.bin((a.spline+d/frame.length)%1,e.delta.bins),p) end
  for d=0,K.wakeLook,step do local v=pace(d); if v>0 and v<low then low=v; at=d end end
  -- Un vrai virage : bien plus lent que son approche (K.wakeShare), et pas encore passé (allure qui remonte déjà ici : sortie). Relecture du
  -- 24 décembre : sans cela, 4 % de moins aussi en ligne droite pour une voiture qui reste sous K.wakeFast, et en sortie de virage.
  s.wakeFast=false
  if low*3.6>=K.wakeSlow and low*3.6<=K.wakeFast and not (at==0 and pace(step)>low*1.02) then
   for d=at-K.passCornerApproach,at-step,step do top=max(top,pace(d)) end
   s.wakeFast=low<=K.wakeShare*top
  end
 end
 if not s.wakeFast and not (top>0 and s.wakeIn and (a.corner or 1)<K.passCornerC) then s.wakeIn=false; return 1 end
 s.wakeIn=true -- à 110 % : tenu jusqu'au bout du virage, sortie comprise
 return (1-top)*(near and s.wakeFast and 1-K.wakeLevel*U.clamp((K.wakeGap-f.gap)/(K.wakeGap-K.wakeFull),0,1) or 1)
end
function H.passCorner(e,s,a,frame,now)
 if now>=(s.passCornerAt or -math.huge) then
  s.passCornerAt=now+K.passCornerPeriod
  local turn,dist,total,start,bend=0,nil,0,nil,0
  local reach=max(K.passCornerAheadMin,a.speed*K.passCornerTime)
  -- Sonde portée jusqu'à K.passCornerLook m après la fenêtre d'allumage ; fenêtre comptée jusqu'au braquage lui-même
  -- (start) ; bend : la voiture tourne déjà (changement de cap au premier segment).
  if a.splineValid and frame.length>0 then turn,dist,total,start,bend=Snapshot.turnInfo(a.spline,frame.length,reach+K.passCornerLook) end
  local near=turn~=0 and (start or dist or 0)<=reach
  local ahead=near and total>=K.passCornerTurnMin
  -- Relecture du 14 décembre, tour 6 (une seule règle pour les constats des tours 3 à 6) : le virage n'est jugé que
  -- voiture en ligne droite (bend sous K.passCornerTurning) : dans un virage, la sonde mesure depuis le cap du moment et
  -- tout verdict tiré d'elle glisse. Un virage = son point de braquage sur la piste (s.passCornerSpot, à
  -- K.passCornerSame m près) : jugé une fois (H.fastCorner, carte d'allure), verdict gardé pour lui (s.passCornerFast),
  -- jugé de nouveau seulement quand la voiture, revenue en ligne droite, en voit un autre. Allumée seulement en ligne
  -- droite devant un virage jugé rapide ; une fois allumée, tenue tant qu'un virage reste visible et que la voiture
  -- tourne ; éteinte (toujours avec le maintien K.passCornerAfter) quand plus rien n'est visible, ou qu'en ligne droite
  -- le virage visible est un autre, pas rapide.
  -- Tour 7 : une courbe douce de l'autre côté (|bend| sous K.passCornerTurningOpp, virage visible de sens contraire) ne
  -- retarde plus le jugement ni l'allumage : le virage suivant est repéré par son point des 0,2 rad (le braquage mesuré
  -- depuis le cap du moment tombe dans la courbe en cours).
  local b=bend or 0
  local opposite=turn~=0 and b*turn<0 and math.abs(b)<K.passCornerTurningOpp
  local straight=math.abs(b)<K.passCornerTurning or opposite
  local anchor=opposite and (dist or 0) or (start or dist or 0)
  if not near then s.passCornerSpot=nil; s.passCornerSpotD=nil; s.passCornerFast=nil
  elseif straight then
   -- Tour 8 : le virage est repéré par ses deux points (braquage et point des 0,2 rad), gardés tous deux : passer d'une
   -- courbe douce de l'autre côté à la ligne droite change le point utilisé, jamais le virage (sinon un virage limite
   -- était rejugé, et son verdict pouvait basculer devant lui).
   local len=frame.length
   local spotS,spotD=(a.spline+(start or dist or 0)/len)%1,(a.spline+(dist or 0)/len)%1
   -- Dans une courbe douce de l'autre côté (opposite), le braquage mesuré tombe dans la courbe en cours : seul le point des
   -- 0,2 rad compte (sinon le verdict d'une petite courbe rapide restait collé à l'épingle de sens contraire qui la suit).
   local same=s.passCornerSpot~=nil and (not opposite and math.abs(U.spline(spotS-s.passCornerSpot))*len<=K.passCornerSame or math.abs(U.spline(spotD-s.passCornerSpotD))*len<=K.passCornerSame)
   if not same then
    s.passCornerSpot=spotS; s.passCornerSpotD=spotD; s.passCornerFast=H.fastCorner(e,s,a,frame,dist or 0)
   end
  end
  -- Tour 7 : allumage seulement si le changement de cap qui fait « ahead » appartient au virage jugé (point des 0,2 rad
  -- à moins de K.passCornerOneSpan m de son braquage : une courbe à fond de grand rayon ne s'allume plus sur l'épingle
  -- qui la suit). Extinction : plus de virage visible : avec le maintien K.passCornerAfter ; en ligne droite après la
  -- courbe, autre virage jugé pas rapide (zone de freinage) : maintien court K.passCornerAfterNext (la ligne droite est
  -- lue un peu avant la sortie : la fin de la courbe reste couverte), le dépassement reprend au freinage.
  local one=(dist or 0)-anchor<=K.passCornerOneSpan
  if not s.passCornerOn then
   if ahead and straight and one and s.passCornerFast==true and a.kmh>=K.passCornerKmh then s.passCornerOn=true; s.passCornerNew=true; s.passCornerDist=dist or 0 end
  elseif not near then s.passCornerOn=false; s.passCornerOffAt=now
  -- Tour 8 : extinction pour un autre virage pas rapide seulement en vraie ligne droite (jamais dans la fin d'une courbe
  -- rapide parce que le virage suivant tourne de l'autre côté).
  elseif math.abs(b)<K.passCornerTurning and s.passCornerFast==false then s.passCornerOn=false; s.passCornerOffAt=now-K.passCornerAfter+K.passCornerAfterNext end
 end
 -- 2.0.9.1 (zigzags) : encore K.passCornerAfter s après la courbe : jamais de redéploiement entre deux courbes proches.
 return s.passCornerOn==true or now<(s.passCornerOffAt or -math.huge)+K.passCornerAfter
end
-- 2.1.0 (décision du pilote du 16 décembre ; replays d'Imola, de Melbourne et de Laguna Seca : l'IA d'AC, décalage de
-- l'app nul, roulait 4 à 6 m hors de sa trajectoire dans la ligne droite, derrière une voiture à la même vitesse qu'elle
-- n'attaquait pas, puis retraversait la piste en plein freinage : tête-à-queue) : en course, une IA sans manœuvre de
-- l'app, à K.lineOffMin m au moins de sa trajectoire, en ligne droite au-dessus de K.lineKmh km/h, entre K.lineLeadMin et
-- K.lineLead s de son prochain point de freinage appris, personne à moins de K.lineSideGap m devant ou derrière, est
-- ramenée vers sa trajectoire par une consigne stricte (évitement natif ignoré : cmd.lineStrict) qui part de l'endroit
-- où elle est et revient à zéro à K.lineRate m/s, puis reste nulle jusqu'au freinage. Vraie attaque (elle arrive à
-- K.lineAttackGap m de la voiture de devant avant le point de freinage) : rien. Fin au freinage, voiture proche, manœuvre,
-- drapeau, point de freinage passé ou après K.lineMax s : consigne ordinaire ensuite.
-- 2.1.0 (décision du pilote du 16 décembre ; Laguna Seca, replay : au freinage côte à côte, la défense faisait freiner
-- plus tôt la voiture de devant pendant que l'autre lui cédait, les deux restaient à la même hauteur et la première
-- tassait la seconde jusqu'au tête-à-queue) : pas de défense au freinage contre une voiture qui cède à cette IA
-- (priorité au virage, cession en cours ou tenue) ; épisode en cours levé dès qu'elle cède (ordre des voitures : au
-- plus une image plus tard).
function M.cedesTo(e,j,i,now)
 local os=e.states[j]
 return os~=nil and (os.cornerGiveTo==i or os.cornerGaveTo==i and now<(os.cornerGiveUntil or 0))
end
function M.duelDefLift(e,s,a,i,now)
 if now<(s.duelDefUntil or 0) and (s.duelDefVs or 0)>0 and M.cedesTo(e,s.duelDefVs,i,now) then
  s.duelDefUntil=now
  e.stats.duelDefLift=(e.stats.duelDefLift or 0)+1
  local other=e.frame.cars[s.duelDefVs]
  U.log(e.log,now,'INFO',string.format('defense au freinage levee: %s, %s lui cede',a.name,other and other.name or '?'),i)
 end
end
-- 2.1.0 (décision du pilote du 16 décembre ; Laguna Seca : décalage de -0,35 tenu 6 s après un évitement, contact puis
-- tête-à-queue, sans dire pourquoi) : ce qui a tenu le décalage en dernier (s.offsetWhy, noté à chaque image où une
-- règle le fige ou l'impose), pour la ligne du tête-à-queue et celle des contacts.
function M.offsetNote(s,now)
 if s.offsetWhy and now-(s.offsetWhyAt or -math.huge)<=K.offsetWhyKeep then return s.offsetWhy,now-s.offsetWhyAt end
 return 'rampe ordinaire',nil
end
-- Points de freinage où le retour à la ligne s'est montré sans effet (repère : position du point, par K.lineDeadBin m),
-- oubliés à chaque nouvelle session ou nouveau départ.
function M.lineDead(e,frame)
 local key=tostring(frame.session)..':'..tostring(e.startedAt)
 if e.lineDeadFor~=key or not e.lineDead then e.lineDead={}; e.lineDeadFor=key end
 return e.lineDead
end
function M.lineReturn(e,s,a,row,frame,g,profile,now,dt,ownBrake,i,cmd)
 if not K.lineReturn then return end
 local inc=e.incidents
 local why=nil
 if profile~='C' or frame.length<=0 or not a.splineValid or g.offsetSign==0 or not ((a.leftWidth or 0)>0 and (a.rightWidth or 0)>0) then why='sortie'
 elseif s.state~='DRIVE' or s.laneActive or s.sdOn or s.edgePin or s.abnormal==true then why='manoeuvre'
 elseif s.yellow or inc.neutral or inc.red or inc.formation then why='drapeau'
 elseif row.left or row.right then why='voiture a cote'
 else
  for j=1,row.count do local r=row.neighbors[j]; if abs(r.long)<K.lineSideGap then why='voiture proche'; break end end
 end
 local np=not why and FirstLap.nextPoint(e.fl,a,frame.length) or math.huge
 if not why and ownBrake>K.ruleBrake then why='freinage' end
 if s.lineOn then
  if not why and now-s.lineAt>=K.lineMax then why='temps' end
  if not why and np>a.speed*(K.lineLead+1) then why='point de freinage passe' end
  -- 2.1.0 (décision du pilote du 16 décembre ; Barcelone : à un endroit d'une ligne droite, toutes les IA roulent à
  -- 7 m de la ligne IA à chaque tour, trajectoire d'AC elle-même, et la consigne stricte n'y change rien) : écart relu
  -- après K.lineCheck s ; moins de K.lineGainMin m gagnés : retour arrêté (« sans effet ») et ce point de freinage
  -- oublié pour le reste de la course, pour toutes les IA (M.lineDead).
  if not why and not s.lineChecked and now-s.lineAt>=K.lineCheck then
   s.lineChecked=true
   local lat=Snapshot.lineLat(a,frame.length)
   if lat and abs(lat)>s.lineFrom-K.lineGainMin then
    why='sans effet'
    local dead=M.lineDead(e,frame)
    if not dead[s.lineKey] then
     dead[s.lineKey]=true; e.stats.lineDead=(e.stats.lineDead or 0)+1
     U.log(e.log,now,'INFO',string.format('retour a la ligne oublie pour la course au point de freinage de %.0f m : sans effet (%s, %.1f m puis %.1f m)',s.lineKey*K.lineDeadBin,a.name,s.lineFrom,abs(lat)),i)
    end
   end
  end
  if why then
   s.lineOn=false; s.lineCool=now+K.lineCool
   local lat=Snapshot.lineLat(a,frame.length)
   U.log(e.log,now,'INFO',string.format('retour a la ligne fini: %s a %.1f m de sa trajectoire (%s, %.1f s)',a.name,abs(lat or s.lineM or 0),why,now-s.lineAt),i)
   return
  end
 else
  if why or now<(s.lineCool or -math.huge) or a.kmh<K.lineKmh or (a.cornerYaw or a.corner or 1)<K.drsAiCorner
   or np==math.huge or np>a.speed*K.lineLead or np<a.speed*K.lineLeadMin or now<(s.lineLatAt or -math.huge) then return end
  -- Écart à la trajectoire lu seulement ici (deux appels), au plus toutes les K.lineLatPeriod s par voiture.
  s.lineLatAt=now+K.lineLatPeriod
  local lat=Snapshot.lineLat(a,frame.length)
  if not lat or abs(lat)<K.lineOffMin then return end
  local key=math.floor(((a.spline*frame.length+np)%frame.length)/K.lineDeadBin+0.5)
  local dead=M.lineDead(e,frame)
  if dead[key] or dead[key-1] or dead[key+1] then return end
  -- Voiture de devant la plus proche, dans sa file ou non (l'IA d'AC s'écarte justement de sa file).
  local front=nil
  for j=1,row.count do local r=row.neighbors[j]; if r.long>0 and (not front or r.long<front.long) then front=r end end
  if front and (front.sa or 0)>0 and front.gap-front.sa/3.6*np/math.max(a.speed,1)<=K.lineAttackGap then return end
  s.lineOn=true; s.lineAt=now; s.lineM=lat; s.lineFrom=abs(lat); s.lineKey=key; s.lineChecked=false
  e.stats.lineReturn=(e.stats.lineReturn or 0)+1
  local lead=front and frame.cars[front.index]
  U.log(e.log,now,'INFO',string.format('retour a la ligne: %s ramenee vers sa trajectoire avant le freinage (a %.1f m, freinage dans %.0f m, %.0f km/h%s)',
   a.name,abs(lat),np,a.kmh,lead and string.format(', %s devant a %.0f m',lead.name,front.gap) or ''),i)
 end
 s.lineM=U.approach(s.lineM,0,K.lineRate*dt)
 local width=s.lineM*g.offsetSign>0 and a.rightWidth or a.leftWidth
 local off=s.lineM~=0 and U.clamp(s.lineM/width,-1,1) or 0
 cmd.offset=off; s.offset=off; s.filtered=off; s.velocity=0; cmd.lineStrict=true
end
-- Hold the observed order through a brief side-by-side overlap. A centre
-- crossing alone cannot swap the queue. An actual pass is handled by the
-- existing return-of-position logic once the vehicles separate.
function M.paceAhead(e,i,j,a,b,s,now,long)
 if b.teleport or b.finished or b.offtrack or b.inPitBox then return false end
 local c=e.incidents.cars[j]
 if c and (c.holding or c.scFree or c.trouble) then return false end
 if long>0 then
  local other=e.states[j]
  if long<6 and other and other.paceLeader==i and other.paceIdentity==(a.identity or a.id)
   and other.paceSince==e.incidents.neutralSince and now>=other.paceSeen and now-other.paceSeen<2.5 then return false end
  return true
 end
 return long>-6 and s.paceLeader==j and s.paceIdentity==(b.identity or b.id)
  and s.paceSince==e.incidents.neutralSince and now>=s.paceSeen and now-s.paceSeen<2.5
end

function M.step(e,i,dt,now)
 local frame=e.frame; local a=frame.cars[i]; local s=e.states[i]; local cmd=e.commands[i]
 M.clock=now; M.clockState=s; M.noteSide(s,now) -- 2.0.9.1 : heure de l'image (M.boundHeld), côté de la manœuvre en cours (M.heldSide)
 -- Tour 4 de la relecture : dépassement armé du côté tenu : dit quand il déboîte de ce côté ; oublié s'il change de côté
 -- ou s'arrête. Retour d'une cession (YIELD_OUT) : place tenue oubliée (une cession décidée là repart de la place du moment).
 if s.sideHeldArm then
  if s.state=='OVT_IN' or s.state=='OVT_HOLD' then
   if s.targetSide==s.sideHeldArm then s.sideHeldAt=now; s.sideHeldSide=s.sideHeldArm; M.sideKeptNote(e,s,a,now,s.sideHeldArm) end
   s.sideHeldArm=nil
  elseif s.state~='OVT_ARM' then s.sideHeldArm=nil end
 end
 if s.state=='YIELD_OUT' then s.wbAtR=nil; s.wbAtL=nil end
 local p,g,profile=e.run,e.runtimeG,e.profile; local row=e.perception.rows[i]
 cmd.active=false; cmd.towPush=0; cmd.launchGrip=1; cmd.ersMode=nil; cmd.lineStrict=nil; s.holdWhy=nil; a.wet=s.wxWet or frame.wet -- Beta 1.61 : s.wxWet (src/wx.lua), champ absent : humidité de la piste
 if a.player then return end -- État du joueur tenu par le moteur pour sa carte d'allure.
 if not a.valid or not a.control or a.pit or a.offtrack or a.finished or a.safetyCar or s.excluded or s.disqualified or s.retired or now<s.errorUntil then
  if a.pit and (profile~='C' or frame.started) then s.pitBefore=true end -- course : avant le feu vert, placement sur la grille, pas une sortie des stands
  cmd.yellowLimit=K.unlimitedSpeed; s.yellow=false; s.bluePending=false; s.paceLeader=nil; s.neutralQueue=0
  local gone=e.incidents.cars[i]; if gone then gone.trouble=false end; s.troubleFor=0
  s.straightFor=0 -- 2.0.8 (relecture de la test2h7, point 5) : hors gestion, ligne droite comptée de nouveau au retour
  -- 2.2.0 (c.edge, src/incidents.lua) : dehors, tenue au bord : le retour part de ce bord, jamais de la trajectoire.
  if a.offtrack and cmd.edgeOffset then s.offset=cmd.edgeOffset; s.filtered=cmd.edgeOffset; s.velocity=0 end
  transition(e,s,'IDLE','guard',now); return
 end
 local identity=a.identity or a.id
 if a.teleport or s.previousIdentity~=identity then
  -- Beta 1.41 : le rythme relatif de longue durée ne dépend pas de l'endroit : gardé après un déplacement (dépannage,
  -- placement), oublié au changement de voiture.
  if s.previousIdentity~=identity then s.longRatio=1; s.longRatioTime=0 end
  M.reset(s,now,false); s.previousIdentity=identity; s.bop=0
  s.lastPassTarget=0 -- 2.0.8 (relecture t2) : tentative coupée par un déplacement d'un coup : jamais créditée à l'app ensuite
  for j=1,#s.pace do s.pace[j]=0 end
  s.paceCount=0; s.paceMean=0; s.paceRatio=0; s.paceRatioCount=0; s.freePace=0
 end
 if s.pitBefore then
  s.pitBefore=false; s.stint=s.stint+1; s.stintStart=now
  -- Realistic pace: driver key kept and lapse timer restarted (Codex). Off: as in 2.1.0, the lapse timer keeps running.
  if p.realisticPace then Persona.refresh(s,g.seed,i,profile,p,now) else Persona.fill(s.persona,g.seed,i,profile,p,s.stint) end
  s.pitExitUntil=now+(p.enduranceOverlay and K.stintExitDelay or K.pitExitDelay)
  -- Beta 1.47 : décalage remis à zéro (rendu à AC dans la voie des stands) ; aucun retour depuis une valeur périmée.
  s.pitCautionUntil=now+K.stintExitCautionTime; s.pitGuardUntil=now+K.pitGuardTime; M.reset(s,now,false)
 end
 a.corner=M.cornerness(a.yawRate,a.speed,p.cornerYawRef)
 -- 2.0.8-test2h7 : temps passé en ligne droite sans interruption (lancement des défenses, K.defenseStraightMin).
 if a.corner>=K.passCornerC then s.straightFor=(s.straightFor or 0)+min(dt,K.defenseStraightStep) else s.straightFor=0 end
 -- Relecture 1.62 (S5) : mesure d'avant (rotation seule) gardée pour l'étalonnage, l'apprentissage des points de
 -- freinage, l'aspiration et le DRS ; a.corner (avec l'accélération latérale) pour les règles de ligne droite.
 a.cornerYaw=U.clamp(1-abs(a.yawRate or 0)/p.cornerYawRef,0,1)
 -- Beta 1.42 AERO : attentes de l'aspiration cassée, carte des lignes droites (seulement quand elle sert).
 s.towWait=max(0,s.towWait-dt); s.towPairWait=max(0,s.towPairWait-dt); s.dirtyLogWait=max(0,s.dirtyLogWait-dt)
 local m=H.aeroMap(e,frame)
 -- Affinage 1.62 : carte apprise aussi pour la recherche de l'aspiration (course, essais, qualifications).
 if (p.towBreakEnabled or p.slipstreamEnabled and (profile=='C' or profile=='P' or profile=='Q')) and m.bins>0 then
  -- 2.0.6 u (passe 18, relecture du tour 13) : jamais pendant le tour de formation : le zigzag y fait passer les lignes
  -- droites pour des virages ; carte vide au feu vert, repli sur le point de freinage (lancement).
  if a.splineValid and a.kmh>=K.towMapSpeed and not e.incidents.formation then
   -- Relecture 1.42 : une zone de freinage n'est pas de la ligne droite (retour à la ligne avant le point de freinage).
   local b=Delta.bin(a.spline,m.bins); m.st[b]=m.st[b]+((a.corner>=K.towCorner and a.brake<=K.ruleBrake and 1 or 0)-m.st[b])*K.towMapAlpha
   if m.seen[b]<K.towMapSeen then m.seen[b]=m.seen[b]+1 end
  end
  H.aeroRuns(m,now)
 end
 if s.returning and abs(s.offset-M.reachable(s,a,p,g,s.base))<K.centerEpsilon then s.returning=false end
 Zones.at(e.zones,a.spline,s.zone)
 -- Beta 1.59 : point difficile appris (src/incidents.lua) : prudence accrue, aucun dépassement commencé.
 s.hotspot=Incidents.nearHotspot(e.incidents,a.spline,frame.length,now,e.incidents.classes==2 and s.class or nil)
 if s.zone.caution then s.hotspot=true end -- Beta 1.61 : point difficile gardé par circuit (src/zones.lua), champ absent : neutre
 if a.pitDistance and a.pitDistance<K.pitZone then s.zone.maxOffset=min(s.zone.maxOffset,K.pitOffsetMax) end
 if now>=s.nextPerception then P.refresh(e.perception,frame.cars,frame.count,i,frame.length,e.frames); s.nextPerception=now+K.perceptionPeriod; Rear.scan(e,i,row,p,g,now) end
 P.occupancy(frame.cars,frame.count,i,g,row,e.perception)
 -- Beta 1.60 (réglage rearAwareness) : côté où une voiture plus rapide sera à hauteur dans l'horizon (src/rear.lua) :
 -- compté comme occupé, donc aucun mouvement vers lui (cession, retour à la ligne, défense, dernière barrière).
 local rearLeft,rearRight=false,false
 if p.rearAwareness then
  rearLeft=not row.left and Rear.side(s,-1,now); rearRight=not row.right and Rear.side(s,1,now)
  if rearLeft then row.left=true end
  if rearRight then row.right=true end
 end
 -- Beta 1.60 (réglage passAid) : attaquant engagé à sa hauteur ou presque : l'IA tient sa ligne, aucun mouvement vers
 -- le côté de l'attaquant (s'écarter reste permis) ; joueur attaquant engagé : même règle (jugée ici, l'app n'écrit
 -- rien sur sa voiture).
 local heldBy=0
 if p.passAid then
  local pr=P.find(row,frame.player); local ps=e.states[frame.player]
  if ps then
   local pc=frame.cars[frame.player]
   local engaged=pr~=nil and a.corner>=K.passCornerC and pr.same and abs(pr.lat)>=K.commitLat and abs(pr.lat)<=g.occLatMax and (pr.alongside and pr.long<=0 or pr.long<0 and pr.gap<=K.commitGap and pr.sa>0)
   -- Relecture : joueur engagé sur deux IA à la fois : chaque IA tient sa ligne, avec sa propre ligne de journal et
   -- son propre compte (s.aidPlayer) ; l'engagement du joueur (une seule cible) n'est pas repris à une autre IA
   -- encore engagée (vue à cette image ou à la précédente : ps.commitSeen), sinon les deux se le reprenaient à
   -- chaque image, avec une ligne et un compte à chaque fois.
   if engaged then
    local other=ps.committed or 0
    if other==i or other==0 or now-(ps.commitSeen or -math.huge)>K.perceptionPeriod*2 then
     Priority.commit(e,frame.player,i,pr.lat>0 and -1 or 1,now); ps.commitSeen=now
    end
    Priority.hold(e,i,frame.player,now+K.holdLineTime)
    if not s.aidPlayer then
     s.aidPlayer=true; e.stats.passCommit=(e.stats.passCommit or 0)+1
     U.log(e.log,now,'INFO',string.format('aide au depassement: %s engage sur %s (cote %s, %.0f m), %s tient sa ligne',pc.name,a.name,pr.lat*g.offsetSign>0 and 'gauche' or 'droit',max(0,pr.gap),a.name),i)
    end
   else
    if s.aidPlayer and not (pr and pr.alongside) then s.aidPlayer=false end
    if ps.committed==i and not (pr and pr.alongside) then Priority.release(e,frame.player); ps.aidLogged=0 end
   end
  end
  heldBy=Priority.held(s,now)
  if heldBy>0 then
   local side=e.states[heldBy].commitSide or 0
   if side<0 then row.left=true elseif side>0 then row.right=true end
   if s.heldCounted~=heldBy then s.heldCounted=heldBy; e.stats.lineHeld=(e.stats.lineHeld or 0)+1 end
  else s.heldCounted=0 end
 end
 -- Drapeau jaune ou neutralisation : limite propre, composée avec l'espacement par l'applicateur, descente bornée.
 local cap,yellow=Incidents.cap(e.incidents,frame,i,p,e.delta,e.states,s.persona.deltaMargin)
 s.yellow=yellow
 -- 2.0.2 h (pilote, 16 novembre : « dans l'herbe, je reviens sur la piste, l'IA reste derriere et freine ») : drapeau
 -- jaune venu seulement d'une zone locale (ni neutralisation, ni drapeau rouge, ni tour de relance) : la voiture en cause,
 -- accidentee, hors piste ou tout juste repartie (src/penalties.lua, passable), peut etre doublee (H.yellowPassOk).
 s.yellowZone=yellowZoneOf(e.incidents,i,yellow)
 if K.huntEnabled and e.profile=='C' and frame.started and cap<K.unlimitedSpeed and not a.player then
  local open,who=M.culpritClear(e,a,frame,i,p)
  if open then
   cap=K.unlimitedSpeed; e.stats.huntFree=(e.stats.huntFree or 0)+dt
   if s.huntFor~=who or now-(s.huntLogAt or -math.huge)>=K.huntLogGap then s.huntFor=who; s.huntLogAt=now; U.log(e.log,now,'INFO',string.format('jaune: %s garde son rythme, %s laisse la trajectoire libre',a.name or '?',frame.cars[who].name or '?'),i) end
  end
 end
 local regimeCap=cap

 -- VSC/FCY pace line (Codex: order held through a brief overlap, follower capped on its pace leader): realistic pace only;
 -- off, the 2.1.0 queue (same fingerprints as 2.1.0, tests/golden.lua).
 local paceLine=p.realisticPace and e.incidents.neutral and not e.incidents.red and not e.incidents.formation
  and (e.incidents.neutralMode=='vsc' or e.incidents.neutralMode=='fcy')
 if not paceLine then s.paceLeader=nil end
 -- Sous drapeau (zone jaune et son approche, neutralisation, drapeau rouge) : en file derrière la voiture de devant,
 -- sans la rattraper au-delà d'un léger rapprochement ; jamais derrière une voiture accidentée, arrêtée ou très lente,
 -- qu'il est permis de doubler. Évite qu'une IA rattrape et double celle qui freine la première pour la zone.
 -- Affinage 2.0.4 (banc du départ lancé : les places impaires tenues à 17 m derrière la voiture de l'autre file, prise pour
 -- « la voiture de devant ») : appel des deux files (paires du directeur, plus bas) : cette file ordinaire n'est pas jouée.
 local pairCall=K.rollPairs and e.incidents.formation and e.incidents.rollCall and s.formLat~=nil and (s.rollPlace or 0)>=2
 if not pairCall and (yellow or e.incidents.neutral or e.incidents.red) and row.front>0 and row.neighbors[row.front].gap<K.scQueueGap then
  local front=row.neighbors[row.front]; local j=front.index
  -- Voiture qui doit rendre la place à celle-ci (IA ou joueur), qui purge une sanction, ou dont celle-ci reprend la
  -- place : jamais de file derrière elle.
  local owes=Penalties.mayPass(e.penalties,i,j,now,frame.player,e.incidents.neutral and not e.incidents.red)
  if not owes and not Penalties.passable(frame.cars[j],e.incidents.cars[j],p,now)
    and (not paceLine or M.paceAhead(e,i,j,a,frame.cars[j],s,now,front.long)) then
   -- 2.2.0 (le pilote, départ lancé du 23 décembre à 18 h 44 : « à partir du drapeau vert, il y a eu un petit flottement d'hésitation de la
   -- part de toutes les IA » ; trace : 50 à 60 km/h pendant 4 à 8 s, chacune tenue à l'allure de la précédente jusqu'à la ligne) : au vert d'un
   -- départ lancé, tout le monde accélère ensemble ; seulement interdit de passer.
   cap=min(cap,M.greenRoll(e,i) and M.greenCap(a,row,frame) or max(K.trafficMinSpeed,frame.cars[j].kmh+max(0,front.gap-K.queueKeep)*K.queueClose))
  end
 end
 -- Beta 1.50 (première voiture de sécurité réelle, 5 novembre 14:57 : les IA ont doublé le joueur en tête, puis la
 -- voiture de sécurité) : sous neutralisation (VSC, FCY, voiture de sécurité, tour de relance), file derrière la voiture
 -- la plus proche devant sur la piste, QUELLE QUE SOIT SA FILE (une IA qui se décalait n'avait plus de voiture « devant »)
 -- : joueur, IA ou voiture de sécurité ; seule une voiture accidentée (incident) se double, jamais une voiture qui roule
 -- à l'allure de la neutralisation (le joueur lent ou la voiture de sécurité passaient pour « lents »). Limite posée
 -- aussitôt à moins de 2 x K.queueKeep m.
 local hardQueue=false
 if e.incidents.neutral and not e.incidents.red and a.splineValid and frame.length>0 and not a.pit then
  local best,bj=K.scWatch,0
  -- Beta 2.0.4 (décision du pilote, 17 novembre : départ lancé « les unes à côté des autres, en quinconce ») : aux deux
  -- files du tour de formation, une place paire se cale sur sa voisine de rangée (place d'avant, autre file) avec
  -- K.rollStagger longueur de retard, dès que les deux files sont écartées (largeurs et K.rollPairLatMin m, écarts réels
  -- mesurés : s.formLat, src/antics.lua) ; une place impaire suit la voiture de sa file (deux places devant). Sinon (files
  -- pas encore écartées, voisine accidentée ou absente) : file d'avant, derrière la voiture la plus proche.
  local paired=false
  -- Affinage 2.0.4 : places comptées parmi les voitures en piste (s.rollPlace, src/antics.lua), sinon le classement.
  local pos=s.rollPlace or a.position or 0
  if K.rollPairs and e.incidents.formation and e.incidents.rollCall and pos>=2 and s.formLat~=nil then
   local even=pos%2==0; local want=even and pos-1 or pos-2
   for j=1,frame.count do
    local b=frame.cars[j]
    if j~=i and (s.rollPlace and e.states[j].rollPlace or not s.rollPlace and b.position)==want then
     if b.valid and not b.pit and b.splineValid and not (e.incidents.cars[j] and e.incidents.cars[j].incident) then
      local c=U.spline(b.spline-a.spline)*frame.length
      if even then
       local lj=e.states[j] and e.states[j].formLat
       -- Affinage 2.0.4 (pilote, 17 novembre : « beaucoup trop d'espace entre elles ») : écart compté depuis la place
       -- voulue (K.queueKeep ajouté : la file d'avant gardait 15 m de plus que la place).
       if lj~=nil and abs(s.formLat-lj)>=((a.width or K.width)+(b.width or K.width))*0.5+K.rollPairLatMin then best=K.queueKeep+c-K.rollStagger*(b.length or K.length); bj=j; paired=true
       -- 2.2.0 (départ lancé du 23 décembre à 17 h 42 : la 2e place, passée 10 m devant la tête avant que les files s'écartent, n'avait plus
       -- personne devant : 130 km/h, et 300 m d'avance au drapeau vert) : passée devant celle qu'elle doit suivre, elle se laisse reprendre.
       elseif c<0 then best=K.queueKeep+c-K.rollStagger*(b.length or K.length); bj=j; paired=true end
      else best=K.queueKeep+c-((a.length or K.length)+(b.length or K.length))*0.5-M.rowGap(e.incidents,a); bj=j; paired=true end
     end
     break
    end
   end
  end
  s.rollPaired=paired or nil
  for j=1,paired and 0 or frame.count do
   local b=frame.cars[j]
   if j~=i and b.valid and not b.pit and b.splineValid and not (e.incidents.cars[j] and e.incidents.cars[j].incident) then
    local long=U.spline(b.spline-a.spline)*frame.length
    local d=long-((a.length or K.length)+(b.length or K.length))*0.5
    -- Beta 1.60 (course à Bakou du 11 novembre : le leader a doublé la voiture de sécurité) : la voiture de devant
    -- reste la cible de la file tant que celle-ci n'est pas entièrement passée (avant : dès 1 m de recouvrement, plus
    -- de cible, et la limite repartait à l'allure de rattrapage). Jamais derrière une voiture en difficulté (plus bas).
    local jc=e.incidents.cars[j]
    -- Relecture du lot 3 (M1) : seule la voiture dont le centre est derrière est limitée (borne d'une demi-longueur
    -- cumulée : avec une longueur entière, deux voitures côte à côte se limitaient l'une l'autre jusqu'à 30 km/h).
    if d<best and (paceLine and long>-6 and M.paceAhead(e,i,j,a,b,s,now,long) or not paceLine and long>0) and not (jc and jc.trouble) and not Penalties.mayPass(e.penalties,i,j,now,frame.player,true) and not (d<=0 and Incidents.unlapping(e.incidents,j))
     -- Relecture 164e (A9) : voiture de sécurité ni en tête de la file ni en train de rentrer (sortie, rappelée, garée) :
     -- jamais la cible de la file.
     and not (j==e.incidents.safety and jc and jc.scFree) then best=d; bj=j end
   end
  end
  -- 2.2.0 (18 h 44 : la 4e place, encore dans la mauvaise file, à 30 m de la 3e) : appel des deux files, voiture pas encore dans la sienne :
  -- elle suit de près la voiture de devant (K.rollRowGap m), au lieu de K.queueKeep m.
  if not paired and pairCall and bj>0 and best>=0 then best=best+K.queueKeep-K.rollRowGap end

  if paceLine and bj>0 and best<K.scQueueGap then
   local b=frame.cars[bj]
   if best>=0 or s.paceLeader~=bj then
    s.paceLeader=bj; s.paceIdentity=b.identity or b.id; s.paceSince=e.incidents.neutralSince; s.paceSeen=now
   end
  else s.paceLeader=nil end
  -- Relecture du lot 3 (S6) : voiture de devant entre K.scQueueGap et K.scWatch m : enveloppe de freinage (vitesse d'où
  -- la descente à p.yellowDecel ramène à son allure à K.queueKeep m d'elle) ; avant, la limite ne commençait qu'à
  -- K.scQueueGap m et une voiture arrivant 100 km/h plus vite finissait à sa hauteur.
  if bj>0 and best>=K.scQueueGap then
   local vt=frame.cars[bj].kmh/3.6
   cap=min(cap,max(K.trafficMinSpeed,math.sqrt(vt*vt+2*p.yellowDecel*max(0,best-K.queueKeep))*3.6))
   bj=0
  end
  if bj>0 then
   -- Affinage 2.0.4 (Monza, 17 h 06 : paires formées mais 20 à 30 m entre les rangées, +8 km/h pour recoller) : paire du
   -- départ lancé, rapprochement K.rollCloseRate km/h par mètre de trop (au plus K.rollCatchMax km/h).
   if paired then cap=min(cap,max(K.trafficMinSpeed,frame.cars[bj].kmh+min(K.rollCatchMax,max(0,best-K.queueKeep)*K.rollCloseRate)))
   else cap=min(cap,max(K.trafficMinSpeed,frame.cars[bj].kmh+max(0,best-K.queueKeep)*K.queueClose)) end
   -- À sa hauteur (recouvrement) : K.scOverlapDrop km/h de moins qu'elle, pour revenir derrière.
   -- Beta 2.0.4 : paire du départ lancé un peu trop avancée : recul en proportion de l'avance (jamais le saut de
   -- K.scOverlapDrop km/h pour quelques centimètres).
   if paired then local err=best-K.queueKeep; if err<0 then cap=min(cap,max(K.trafficMinSpeed,frame.cars[bj].kmh-min(K.scOverlapDrop+max(0,-err-K.rollAheadFrom)*K.rollAheadRate,-err*K.rollCloseRate))) end
   elseif best<0 then cap=min(cap,max(K.trafficMinSpeed,frame.cars[bj].kmh-K.scOverlapDrop)) end
   if paceLine then
    local lead=frame.cars[bj].kmh
    -- Start easing off while the gap still covers the response delay.
    local closing=max(0,(a.kmh-lead)/3.6)
    local room=max(0,best-K.queueKeep-closing*0.45)
    cap=min(cap,max(K.trafficMinSpeed,lead+room*K.queueClose))
    if best>=0 and best<8 then cap=min(cap,max(K.trafficMinSpeed,lead-(8-best)*0.75)) end
   end
   hardQueue=best<2*K.queueKeep; s.neutralQueue=bj
  else s.neutralQueue=0 end
 else s.neutralQueue=0 end
 -- Beta 1.64 (lot 5) : autorisée à se dédoubler : sa propre limite (unlapCap), jamais la file.
 if Incidents.unlapping(e.incidents,i) then cap=unlapCap(e,frame,i,a,regimeCap,p); hardQueue=false; s.neutralQueue=0 end
 -- Affinage 2.0.1 (décision du pilote, course de Monza du 14 novembre : double jaune dans la zone de freinage de la
 -- première chicane, voitures proches ralenties aussitôt, suivantes 92 à 192 km/h plus vite, chocs par l'arrière en
 -- chaîne) : sous drapeau jaune (zone ou son approche, hors neutralisation et drapeau rouge), (1) une voiture qui a une
 -- voiture plus rapide juste derrière ralentit en douceur (K.yellowRearDecel au lieu de la décélération d'approche) ;
 -- (2) la voiture qui suit anticipe : enveloppe de freinage derrière la voiture plus lente devant, dès
 -- K.yellowFollowWatch m, jamais retardée par la descente bornée de la limite (avant : la file sous jaune ne jouait qu'à
 -- moins de K.scQueueGap m et passait par cette descente, 18 km/h par seconde).
 local rampDecel=p.yellowDecel; local followCap=K.unlimitedSpeed
 local zoneNear=K.yellowRamp and regimeCap<K.unlimitedSpeed and not e.incidents.neutral and not e.incidents.red and not Incidents.unlapping(e.incidents,i)
 if zoneNear then
  local back=row.back>0 and row.neighbors[row.back] or nil
  if back and back.gap>=0 and back.gap<K.yellowRearWatch and back.sa>=K.yellowRearSa and not frame.cars[back.index].player then
   rampDecel=min(rampDecel,K.yellowRearDecel)
   if now>=(s.yellowEaseLogAt or -math.huge) then
    s.yellowEaseLogAt=now+K.yellowRampLogPeriod
    U.log(e.log,now,'INFO',string.format('jaune progressif: %s ralentit en douceur, %s arrive derriere (%.0f m, %+.0f km/h)',a.name,frame.cars[back.index].name,back.gap,back.sa),i)
   end
  end
  if row.front>0 then
   local front=row.neighbors[row.front]; local j=front.index
   if front.gap>=0 and front.gap<K.yellowFollowWatch and front.sa>=K.yellowFollowSa
    and not Penalties.mayPass(e.penalties,i,j,now,frame.player,false) and not Penalties.passable(frame.cars[j],e.incidents.cars[j],p,now) then
    local vf=frame.cars[j].kmh/3.6
    followCap=max(K.trafficMinSpeed,math.sqrt(vf*vf+2*K.yellowFollowDecel*max(0,front.gap-K.queueKeep))*3.6)
    if followCap<a.kmh and now>=(s.yellowFollowLogAt or -math.huge) then
     s.yellowFollowLogAt=now+K.yellowRampLogPeriod; e.stats.yellowFollow=(e.stats.yellowFollow or 0)+1
     U.log(e.log,now,'INFO',string.format('jaune anticipe: %s freine tot derriere %s (%.0f m, %+.0f km/h)',a.name,frame.cars[j].name,front.gap,front.sa),i)
    end
   end
  end
 end
 if cap<K.unlimitedSpeed then
  local start=cmd.yellowLimit<K.unlimitedSpeed and cmd.yellowLimit or a.kmh
  cmd.yellowLimit=U.approach(max(start,cap),cap,rampDecel*3.6*dt)
  if hardQueue then cmd.yellowLimit=min(cmd.yellowLimit,cap) end
 else cmd.yellowLimit=K.unlimitedSpeed end
 if followCap<K.unlimitedSpeed then cmd.yellowLimit=min(cmd.yellowLimit,followCap) end
 -- Beta 1.60 (décision du pilote d'après la course à Bakou : cinq IA sanctionnées pour avoir doublé une voiture
 -- endommagée qui roulait à plus de 25 km/h ; pratique de la FIA) : sous drapeau jaune ou neutralisation, une voiture
 -- nettement en difficulté peut être doublée sans sanction, par les IA et par le joueur (src/penalties.lua, passable) et
 -- la file ne se forme pas derrière elle. En difficulté : déjà « lente à contourner » avant le drapeau (s.abnormal), ou
 -- depuis K.troubleTime s sous K.troubleRatio fois l'allure qu'elle pourrait tenir (la limite du drapeau, bornée par son
 -- allure habituelle ici : un virage lent n'est pas une difficulté ; allure inconnue : jamais jugée), sans voiture
 -- devant qui la retienne (limite de la file). Jamais sous drapeau rouge ni pendant un tour de relance ou de formation
 -- (peloton qui s'élance). Une ligne au journal par épisode.
 -- 2.0.6 w (passe 21, course du 26 novembre : IA sanctionnées sous drapeau rouge pour avoir doublé des voitures
 -- endommagées qui se traînaient ; décision du pilote du 26 novembre) : sous drapeau rouge aussi, hors de la zone de
 -- l'entrée des stands (e.pitEntry, de K.pitEntryBefore m avant à K.pitEntryAfter m après, comme src/antics.lua
 -- nearPitEntry : toutes les voitures y ralentissent pour rentrer ; dans la voie des stands, rien n'est jugé) ; entrée
 -- inconnue : jamais sous drapeau rouge, comme avant ; jamais pendant un tour de relance ou de formation, comme avant.
 local ic=e.incidents.cars[i]
 if ic then
  local trouble=false
  local redOk=not e.incidents.red
  if not redOk then
   local entry=e.pitEntry or -1
   local d=entry>=0 and (frame.length or 0)>0 and a.splineValid and U.spline(a.spline-entry)*frame.length or nil
   redOk=d~=nil and (d<-K.pitEntryBefore or d>K.pitEntryAfter)
  end
  if (yellow or e.incidents.neutral) and redOk and not e.incidents.relaunch and a.splineValid then
   local own=(s.freePace or 0)*3.6
   local ref=own>0 and regimeCap<K.unlimitedSpeed and min(regimeCap,own) or 0
   -- Relecture du lot 3 (N2) : jamais une voiture retenue par celle de devant (à moins de K.troubleAheadGap m) : seule
   -- la tête d'un train lent est en difficulté, pas chaque voiture du bouchon tour à tour.
   if ref>0 and cap>=regimeCap and a.kmh<ref*K.troubleRatio and not (row.front>0 and row.neighbors[row.front].gap<K.troubleAheadGap) then s.troubleFor=(s.troubleFor or 0)+dt else s.troubleFor=0 end
   trouble=s.troubleFor>=K.troubleTime or s.abnormal==true
   if trouble and not ic.trouble then
    e.stats.troubleCar=(e.stats.troubleCar or 0)+1
    U.log(e.log,now,'INFO',string.format('voiture en difficulte: %s (%.0f km/h, %.0f km/h permis), depassement permis sous drapeau',a.name,a.kmh,ref>0 and ref or regimeCap),i)
   end
  else s.troubleFor=0 end
  ic.trouble=trouble
 end
 local front=row.front>0 and row.neighbors[row.front] or nil
 local back=row.back>0 and row.neighbors[row.back] or nil
 local target=P.find(row,s.target)
 -- Voiture accidentée hors du voisinage de même sens (tête-à-queue, contresens) : position relative directe.
 -- 2.0.8.1 d : aussi une voiture qui revient en piste encore retenue (rejoinHeld) : hors piste, jamais dans le voisinage.
 if not target and s.state=='AVOID' and s.target>0 and s.target<=frame.count and (e.incidents.cars[s.target].incident or M.rejoinHeld(s,s.target,now)) then
  target=P.relative(a,frame.cars[s.target],frame.length,s.hazardRel)
 end
 local player=P.find(row,frame.player)
 local request=e.flash.requests[i]
 if request.untilTime>now and (not player or player.long>(a.length+frame.cars[frame.player].length)*0.5+K.passBuffer or player.gap>p.flashRange*K.lostRange) then request.untilTime=0 end
 local ai=e.flash.ai[i]
 if ai.untilTime>now then
  local source=P.find(row,ai.source)
  if not source or source.long>(a.length+frame.cars[ai.source].length)*0.5+K.passBuffer or source.gap>p.flashRange*K.lostRange then ai.untilTime=0 end
 end
 s.playerGap=player and player.gap or math.huge; s.playerSa=player and player.sa or 0
 -- Beta 1.29 (demande du pilote) : hors course, pas de bagarre avec le joueur. Juste doublée par lui (il passe de
 -- derrière à devant, tout près), l'IA ne cherche pas à le repasser pendant K.courtesyTime s ; tant qu'il est collé
 -- derrière, à côté, ou juste devant après l'avoir doublée, elle lâche de l'agressivité : l'IA native ne force plus.
 if player and player.long>0 and s.playerBehind and player.gap<=K.courtesyRange then s.passedByPlayerAt=now end
 s.playerBehind=player~=nil and player.long<=0
 local passedByPlayer=profile~='C' and player~=nil and player.long>0 and now-s.passedByPlayerAt<K.courtesyTime
 local courtesy=profile~='C' and player~=nil and player.gap<=K.courtesyRange and (player.long<=0 or passedByPlayer)
 s.lappedByPlayer=player and Classes.laps(a,frame.cars[frame.player],player,frame.length)>0 or false
 s.alongside=false
 for j=1,row.count do local r=row.neighbors[j]; if r.alongside and abs(r.lat)>=K.nearLine and abs(r.lat)<=g.occLatMax then s.alongside=true; break end end
 local level,aggression,caution=baseModifiers(s,p,now,a)
 s.baseCaution=caution; s.baseAggression=aggression
 -- 2.1.0 (demande du pilote du 15 décembre) : grip propre à une IA réglée à la main (src/drivers.lua), appliqué par
 -- src/applier.lua par-dessus le reste ; 1 = adhérence normale.
 cmd.driverGrip=s.manual and (s.manual.gr or 100)/100 or 1
 -- 2.2.0 (Monza, 23 décembre à 18 h 15 : voiture à 110 % 4 s au tour plus lente que le plateau à 97 %, sortie seule à Lesmo : aucune
 -- adhérence en plus au-dessus de 100 %, l'option historique étant coupée) : K.topGrip d'adhérence en plus à 110 %, en proportion dès 100 %.
 -- Jamais en rythme réaliste (« aucune aide cachée »).
 if (s.top or 0)>0 and not p.realisticPace then cmd.driverGrip=min(K.driverGripMax/100,cmd.driverGrip*(1+K.topGrip*s.top)) end
 -- 2.1.0u (décision du pilote du 10 décembre : « peloton au niveau du meilleur ») : niveau de base le plus haut du
 -- plateau, relevé image par image (image précédente), pour le départ agressif (s.rushFree, plus bas).
 if profile=='C' then
  if e.rushTopAt~=now then e.rushTop=e.rushTopAcc or 0; e.rushTopAcc=0; e.rushTopAt=now end
  e.rushTopAcc=max(e.rushTopAcc,level); s.rushBase=level
 end
 -- Beta 1.60 (bus des modificateurs) : humeur de l'IA (src/mood.lua), après la base : les protections existantes la
 -- bornent toujours. Champ absent : neutre (x*1 est exact).
 aggression=aggression*(s.moodAggr or 1); caution=caution*(s.moodCaution or 1)
 if courtesy then aggression=aggression*K.courtesyAggression end
 local desired=0; local elapsed=now-math.max(e.startedAt,e.launchAt or -math.huge)
 -- Beta 1.52 : cession jugée à cette image (yieldTrigger appelé) ; sinon, plus de drapeau bleu en attente.
 local yieldEvaluated=false
 cmd.active=true; cmd.brake=0; cmd.brakeHard=nil; cmd.brakeLead=nil; cmd.brakeGive=nil
 -- Premier tour 1.63 (Spa du 13 novembre, « prudents mais très rapides, aucun ralentissement ») : la phase de départ
 -- (dépassements, défense, prudence de départ) ne dure que le lancement, K.startWindowMax s au plus après l'attente.
 -- 2.1.0 : départ rapide : fenêtre sans dépassement raccourcie (src/config.lua M.startRush).
 local rush=profile=='C' and C.startRush(p) or 0
 local startWin=p.startDelay+min(p.startRelax,K.startWindowMax*(1-K.rushWindowCut*rush))
 -- 2.0.4 (pilote, Monza, 18 novembre 09:45 : sur le chemin de la grille après le tour de formation, dépassements,
 -- défenses et « voiture lente devant » : une IA arrêtée 2 m à côté de sa place, encore décalée par son dépassement) :
 -- formation de la grille et feux d'un départ arrêté comptés dans la phase de départ (rien de tout cela avant l'extinction).
 local gridPhase=e.incidents.standing=='grid' or e.incidents.standing=='lights'
 -- 2.1.0 (décisions du pilote du 10 décembre) : départ agressif, arrêté : adhérence en plus de la ligne jusqu'à
 -- K.launchEndKmh km/h, au premier freinage ou au plus K.launchGripMax s, rendue en K.launchGripFade s (src/applier.lua).
 -- 2.1.0r : adresse de l'IA (s.launchSkill, tirée par src/antics.lua ; sans « Départs réalistes » : pleine en agressif,
 -- moyenne en doux) ; freinage compté seulement lancé (frein tenu sur la grille : avant, adhérence rendue à 0 km/h).
 local soft=profile=='C' and C.startSoft(p) or 0
 s.softStyle=soft>0
 -- 2.0.9 (relecture) : départ arrêté seulement (feu vert sans tour de formation, ou extinction des feux après lui) ;
 -- avant, le tour de formation et un départ lancé de repli recevaient l'adhérence, le niveau et le déboîtement.
 local standing=frame.started and e.launchStanding==true
 -- Realistic pace: no launch grip bonus or cut. Off: the 2.1.0 rule, word for word.
 if p.realisticPace then s.lgEnd=nil; s.lgLogged=nil
 elseif (rush>0 or soft>0) and standing and elapsed>=0 and elapsed<K.launchGripMax+K.launchGripFade then
  -- 2.1.0s (essai du pilote : adhérence rendue à 55 km/h, freinage dans le trafic) : rendue à 100 km/h, près du premier
  -- point de freinage (K.rushBrakeLead s) ou à K.launchGripMax s ; jamais pour un freinage dans le trafic.
  if not s.lgEnd and (a.kmh>=K.launchEndKmh or M.nextPointNear(e,s,a,frame,now,K.rushBrakeLead) or elapsed>=K.launchGripMax) then s.lgEnd=elapsed; s.lgKmh=a.kmh end
  local lg=s.lgEnd and U.clamp(1-(elapsed-s.lgEnd)/K.launchGripFade,0,1) or 1
  local skill=s.launchSkill or (rush>0 and 1 or 0.5)
  local grip=rush>0 and K.launchGripPct*(K.launchGripMinShare+(1-K.launchGripMinShare)*skill) or -K.softGripCut*(1-skill)
  cmd.launchGrip=1+grip*lg
  if not s.lgLogged and s.lgEnd then s.lgLogged=true; U.log(e.log,now,'INFO',string.format('depart %s: %s, adresse %.2f, adherence %+.0f %% rendue a %.0f km/h apres %.1f s',rush>0 and 'agressif' or 'doux',a.name or '?',skill,grip*100,s.lgKmh or a.kmh,s.lgEnd),i) end
 else s.lgEnd=nil; s.lgLogged=nil end
 -- 2.1.0r (audit du départ) : premier freinage gardé pour tout le départ (s.launchBraked) ; avant, s.startBraked remis à
 -- false à la fin de la fenêtre raccourcie rouvrait l'interdiction jusqu'à la fenêtre entière.
 -- 2.1.0s : départ agressif, pleine accélération jusqu'au premier virage (s.rushFree ; voir src/config.lua rushCaution).
 -- 2.0.9 (relecture) : remis à zéro aussi à chaque nouveau départ (clé), même si aucune image ne tombe sous 0,05 s.
 local startKey=(e.startedAt or 0)+(e.launchAt or 0)
 if not frame.started or elapsed<0.05 or s.startKey~=startKey then s.startKey=startKey; s.launchBraked=nil; s.rushDone=nil; s.rushSawFl=nil end
 -- 2.1.0v : même fenêtre pour les trois départs : s.startFree (agressif et normal : radar sans lever côté libre),
 -- s.rushFree (agressif : niveau, prudence, agressivité), s.softFree (doux : prudence, radar plus tôt, sans déboîtement).
 s.rushFree=false; s.startFree=false; s.softFree=false
 local normal=profile=='C' and C.startNormal(p) or 0
 if (rush>0 or normal>0 or soft>0) and standing and not s.rushDone and elapsed>=0 then
  if (s.flW or 0)>0 then s.rushSawFl=true end
  if elapsed>=K.sdMax or M.nextPointNear(e,s,a,frame,now,K.rushBrakeLead) or s.rushSawFl and (s.flW or 0)==0 then s.rushDone=true
  else s.startFree=soft==0; s.rushFree=rush>0; s.softFree=soft>0 end
 end
 local startPhase=profile=='C' and (elapsed<startWin or gridPhase or rush>0 and frame.started and not s.launchBraked and elapsed<p.startDelay+min(p.startRelax,K.startWindowMax))
 -- Beta 1.42 AERO : air sale (sillage en virage) et urgence des derniers tours (agressivité, défense).
 -- Beta 1.47 : premier tour attentif (src/firstlap.lua, poids s.flW) : ni air sale, ni urgence, ni aspiration cassée,
 -- ni défense ; dépassement en vraie ligne droite seulement, évitement d'une voiture arrêtée ou très lente seulement.
 local firstLap=(s.flW or 0)>0
 -- Beta 1.52 : refus du premier tour attentif oublié hors du mode (une relance recompte).
 if not firstLap then s.flPassHeldFor=nil; s.flAvoidSeen=nil end
 s.dirty=dirtyAir(e,s,a,front,p,startPhase or firstLap)
 s.urgency=H.urgency(e,s,a,row,p,profile,frame,startPhase or firstLap)
 if s.urgency>0 then
  -- Relecture 1.42 : jamais d'agressivité en plus avec une attardée, une autre classe ou le joueur juste devant.
  local blocked=front and front.long>0 and front.gap<=K.finalRange and (front.index==frame.player or not rival(e,s,a,front,p,frame))
  if not blocked then aggression=aggression*(1+p.finalAggressionPct/100*s.urgency) end
  if not m.finalLogged then
   m.finalLogged=true
   U.log(e.log,now,'INFO',string.format('fin de course: %d derniers tours, agressivite +%.0f %%, defense +%.0f %%',H.finalLapsFor(p,frame,e.race),p.finalAggressionPct,p.finalDefensePct),-1)
  end
 end
 -- Règle sportive : aucun changement de trajectoire ne commence au freinage.
 -- Beta 1.30 (essais du pilote : une IA arrivée vite derrière lui, qu'il laissait passer en s'écartant, a ralenti
 -- jusqu'à l'arrêt) : le léger freinage ajouté par l'app (radar avant) n'est pas un freinage du pilote. Compté comme tel,
 -- il interdisait de déboîter (règle du freinage) et de dépasser : l'IA restait derrière, freinée, jusqu'à son allure.
 -- La pédale lue est le maximum du freinage natif et du freinage imposé (API CSP) : au-dessus de celui-ci seulement,
 -- c'est le pilote qui freine.
 local ownBrake=a.brake>s.appBrake+K.brakeEcho and a.brake or 0
 local braking=p.noMoveBraking and ownBrake>K.ruleBrake
 if s.spinHold and a.kmh>=K.calmExitSpeed then s.spinHold=false end
 if profile=='C' and (not frame.started or elapsed<p.startDelay) or now<s.pitExitUntil or s.spinHold then
  transition(e,s,'IDLE','start',now); s.confirm=0; s.pendingAt=0
 else
  if s.state=='IDLE' then transition(e,s,'DRIVE','ready',now) end
  if now-s.speedWindowStart>=K.contactWindow then
   local drop=s.speedWindow-a.kmh
   if p.contactRecovery and drop>=K.contactDrop and row.nearest<K.contactRange and (not K.calmNotBraking or a.collided or (a.brake or 0)<=K.ruleBrake) then
    s.calmUntil=now+K.calmTime; s.lastContact=now; transition(e,s,'CALM','contact',now)
   end
   s.speedWindow=a.kmh; s.speedWindowStart=now
  end
  if s.state=='CALM' then
   if now>=s.calmUntil then
    if a.kmh>=K.calmExitSpeed then transition(e,s,'DRIVE','calm_end',now) else transition(e,s,'IDLE','spun',now); s.spinHold=true end
   end
   level=level*K.calmLevel; aggression=aggression*K.calmAggression; caution=caution*K.calmCaution
  else
   local obstacle
   if p.obstacleEnabled and (profile~='C' or elapsed>=p.startDelay) then
    local jam=false
    -- Beta 1.47 : premier tour attentif : seule une voiture arrêtée ou très lente (sous K.firstLapAvoidPct de l'allure de
    -- l'IA, ou sous la vitesse d'obstacle) est contournée : une vague de freinage ou une épingle n'est jamais un
    -- obstacle ; refus comptés pour le résumé.
    local slowRef=firstLap and max(p.obstacleSpeedKmh,K.firstLapAvoidPct*a.kmh) or math.huge
    -- 2.0.6 q (étude 14) : voiture refusée retenue (la première de l'image) pour la ligne du journal plus bas.
    local refused,refusedBy=false,nil
    for j=1,row.count do
     local r=row.neighbors[j]; local other=frame.cars[r.index]
     -- 2.0.6 q (étude 14, course du pilote du 25 novembre : voiture partie en tête-à-queue à 40 km/h dans une épingle,
     -- pas évitée, touchée par celle de derrière) : jamais de refus pour une voiture en incident (tête-à-queue avec perte
     -- de vitesse, arrêt, contresens) : évitée comme dans les autres tours ; une glissade à l'allure du peloton reste
     -- refusée.
     if firstLap and other.kmh>=slowRef and not e.incidents.cars[r.index].incident and r.long>0 and r.gap<p.obstacleDetect and abs(r.lat)<=K.latPass then
      if not refused and other.slip>K.slipDegrees then refused=true; refusedBy=r.index end
     -- 2.0.6 w (passe 21) : jamais une voiture loin de l'IA dans le repère de la piste (lineApart) ; l'évitement en cours
     -- garde sa cible (P.find de s.target, plus haut) : l'IA qui s'en écarte ne la perd pas.
     -- 2.0.9.1 (même journal : le joueur en tête-à-queue percuté à 118 km/h d'écart, l'IA ne l'évitait pas) : voiture du
     -- joueur en tête-à-queue (glissade tenue K.spinTime s) : un obstacle comme une IA, quelle que soit sa vitesse.
     elseif r.long>0 and r.gap<p.obstacleDetect and abs(r.lat)<=K.latPass and (not other.player or other.kmh<=p.obstacleSpeedKmh or K.avoidSpinPlayer and e.incidents.cars[r.index].spin>=K.spinTime) and not lineApart(a,other,s,g) then
      -- Beta 1.41 : une IA anormalement lente en tête de file (dégâts : 30 km/h là où sa classe roule à 200) est un
      -- obstacle, même suivie à sa vitesse ; avant, elle était trop rapide pour un obstacle et trop lente pour un
      -- dépassement (zone morte).
      local abnormal=e.states[r.index].abnormal==true
      -- 2.2.0 (MaxFrames, journée circuit du 20 décembre 2026, 283-430 s) : une IA saine anormalement lente qui roule
      -- encore n'est plus un obstacle pour la voiture qui la rattrape (au moins K.obstacleClosing de plus) : dépassement
      -- normal (cible lente). Avant : évitement dès 75-112 m, côté souvent bloqué, niveau réduit, file de 4-5 voitures
      -- derrière elle et dépassements en cours coupés. L'évitement reste pour la voiture retenue derrière elle, qui ne la
      -- rattrape plus (Beta 1.41, file de la 1.59).
      if abnormal and r.sa>=K.obstacleClosing and M.slowMover(e,p,other,r.index) and not e.states[r.index].dropLogged
       and p.overtakeEnabled and not s.yellow and (a.corner>=K.passCornerC or r.ttc>=K.slowMoverRoom) then abnormal=false end -- évitée comme en 2.1.0 quand elle ne peut pas être doublée (décision du pilote du 21 déc., soir) ; dropLogged : moteur cassé, chute brutale d'allure (LOCK_SUDDEN_DROP_207), toujours évitée
      local slow=other.kmh<p.obstacleSpeedKmh and other.stopped>=K.obstacleTime or other.stopped>=K.stoppedTime or abnormal
      -- Bouchon : une voiture lente que l'on suit déjà au pas n'est pas un obstacle à contourner, sauf incident ;
      -- une voiture en travers l'est toujours.
      local approach=r.sa>=K.obstacleClosing or e.incidents.cars[r.index].incident or abnormal
      -- Beta 1.59 (MJFox) : voiture en travers = glissade tenue (K.spinTime s), plus une seule image de glissade (une
      -- voiture à peine dans l'herbe faisait éviter et ralentir celles de derrière).
      local sliding=e.incidents.cars[r.index].spin>=K.spinTime
      if slow and not approach and not sliding then jam=true end
      if (sliding or slow and approach) and (not obstacle or r.gap<obstacle.gap) then obstacle=r end
     end
    end
    -- Journal : bouchon suivi sans évitement, compté une fois par épisode.
    if jam and not obstacle and not s.jamNoted then s.jamNoted=true; e.stats.jam=(e.stats.jam or 0)+1 elseif not jam then s.jamNoted=false end
    -- 2.0.8-test2h22 (relecture, coût par image) : boucle sautée quand aucun incident n'est en cours.
    if not obstacle and (e.incidents.activeCount or 0)>0 then
     local nearest,distance=0,math.huge
     for j=1,frame.count do
      local c=e.incidents.cars[j]
      if j~=i and c.incident and c.onTrack and not (K.avoidRejoinEnds and H.rejoining(e,frame,j,p)) then
       local r=P.relative(a,frame.cars[j],frame.length,s.scanRel)
       if r.coherent and r.long>0 and r.gap<p.obstacleDetect and abs(r.lat)<=K.latPass and r.gap<distance and not lineApart(a,frame.cars[j],s,g) then
        -- 2.0.6 q (étude 14) : voitures en incident seulement ici : jamais refusées au premier tour (plus haut).
        nearest=j; distance=r.gap
       end
      end
     end
     if nearest>0 then obstacle=P.relative(a,frame.cars[nearest],frame.length,s.hazardRel) end
    end
    -- 2.0.8.1 b (B) : voiture qui revient en piste lentement en coupant la file (rejoinThreat, plus haut) : la plus proche.
    -- Toutes les voitures : une voiture hors piste n'est jamais dans le voisinage de la perception (src/perception.lua).
    if not obstacle and K.rejoinThreat then
     local best,bestGap=0,math.huge
     s.rejoinRel=s.rejoinRel or {}
     for j=1,frame.count do
      local o=frame.cars[j]
      if j~=i and o.offtrack==true and o.valid then
       local r=P.relative(a,o,frame.length,s.rejoinRel)
       if r.coherent and r.long>0 and r.gap<p.obstacleDetect and r.gap<bestGap and rejoinThreat(e,a,r,o,now,s,g) then best=j; bestGap=r.gap end
      end
     end
     if best>0 then s.rejoinFor=best; s.rejoinUntil=now+K.rejoinThreatHold
     elseif M.rejoinHeld(s,s.rejoinFor,now) then
      -- 2.0.8.1 d : menace retenue, encore devant, dans la portée de détection, valide, hors des stands.
      local o=frame.cars[s.rejoinFor]
      if o and o.valid and not o.pit then
       local r=P.relative(a,o,frame.length,s.rejoinRel)
       if r.coherent and r.long>0 and r.gap<p.obstacleDetect then best=s.rejoinFor end
      end
     end
     if best>0 then obstacle=P.relative(a,frame.cars[best],frame.length,s.hazardRel); if s.state~='AVOID' or s.target~=best then s.rejoinNote=best end end
    end
    if refused and not obstacle then
     if not s.flAvoidNoted then s.flAvoidNoted=true; e.stats.flAvoid=(e.stats.flAvoid or 0)+1 end
     -- 2.0.6 q (étude 14, course du pilote du 25 novembre : refus comptés, sans dire lesquels) : une ligne par voiture
     -- refusée et par suiveur pendant le mode attentif, avec sa vitesse.
     -- 2.0.6 t (passe 17, relecture du tour 12) : voitures refusées retenues pour tout l'épisode (avant : la dernière
     -- seulement, A, B puis A donnait trois lignes) ; table créée à la première ligne du suiveur.
     if refusedBy and not (s.flAvoidSeen and s.flAvoidSeen[refusedBy]) then
      s.flAvoidSeen=s.flAvoidSeen or {}; s.flAvoidSeen[refusedBy]=true; local o=frame.cars[refusedBy]
      U.log(e.log,now,'INFO',string.format('premier tour: evitement refuse, %s (%.0f km/h) devant %s',o.name,o.kmh,a.name),i)
     end
    else s.flAvoidNoted=false
    end
   end
   if obstacle then
    if s.state~='AVOID' or s.target~=obstacle.index then s.avoidClear=0; s.avoidSide=0; s.avoidShareFor=nil; s.avoidKeepFor=nil end
    s.target=obstacle.index; target=obstacle; transition(e,s,'AVOID','obstacle',now)
   end
   if s.state=='AVOID' then
    s.blueVetoAt=now -- Beta 1.62 : évitement d un obstacle, excuse pour un drapeau bleu
    -- Affinage 1.63 : part de l'effet selon le chevauchement réel de l'obstacle avec la trajectoire de l'IA.
    local share=1
    if target then
     local ob=frame.cars[target.index]
     -- 2.0.8-test2g (course du pilote du 6 décembre à Spa : voiture endommagée au pas collée au bord, à 3,9-4,0 m de la
     -- trajectoire ; suiveurs sur leur trajectoire, à 80-150 m dans une courbe : 1,4 à 1,6 m d'écart dans le repère de
     -- leur cap, chevauchement lu à tort, niveau coupé jusqu'à 46 %) : écart lu aussi dans le repère de la piste (écarts à
     -- la trajectoire des deux, comme lineApart) quand les deux sont mesurés (celui de l'IA : jugement des contacts ou
     -- voiture lente, jamais estimé de son décalage commandé), et le plus grand des deux retenu : jamais plus d'évitement
     -- qu'avant (repère du cap seul), seulement les faux chevauchements en moins.
     local la,lb=nil,nil
     if K.avoidTrackLat then la=a.trackLatValid and a.trackLat or a.lineLatValid and a.lineLat or nil; lb=otherLineLat(ob) end
     local sep=abs(target.lat)
     if la~=nil and lb~=nil then sep=max(sep,abs(la-lb)) end
     local overlap=((a.width or 2)+(ob.width or 2))*0.5+K.avoidLatMargin-sep
     share=overlap<=0 and 0 or U.clamp(overlap/max(a.width or 2,1),K.avoidShareMin,1)
     -- Voiture qui glisse encore (tête-à-queue en cours) : imprévisible, évitement entier comme avant.
     if e.incidents.cars[target.index].spin>=K.spinTime then share=1 end
     -- 2.0.8.1 b (B) : voiture qui revient en piste en coupant la file : encore sur le côté, déjà dans la file au contact.
     if rejoinThreat(e,a,target,ob,now,s,g) or M.rejoinHeld(s,target.index,now) then share=1 end
     -- Relecture 1.63 (M2) : part figée au début de l'épisode et jamais baissée ensuite (sinon l'IA, en s'écartant,
     -- réduisait le chevauchement mesuré et s'arrêtait avant d'avoir dégagé l'obstacle, ou oscillait près de zéro).
     if s.avoidShareFor~=target.index then s.avoidShareFor=target.index; s.avoidShare=share; s.avoidNote=true
     else share=max(share,s.avoidShare or 0); s.avoidShare=share end
    end
    -- 2.0.8.1 b (A, course du pilote du 8 décembre à Silverstone, 33 IA : deux IA qui évitaient une voiture en tête-à-queue
    -- en plein freinage de l'Abbey, à 140-200 km/h, coupées d'un coup à 47 et 75 % de niveau, parties en tête-à-queue à
    -- leur tour ; les voitures voisines qui n'évitaient pas ont ralenti autant sans partir) : IA qui freine déjà, à au
    -- moins K.avoidKeepLevelKmh km/h, devant un obstacle qui roule encore (vitesse d'obstacle, jamais arrêté, jamais une
    -- voiture qui revient en piste) : niveau gardé (aucune des deux baisses), AC freine déjà ; décalage, prudence et
    -- agressivité de l'évitement inchangés. Obstacle arrêté ou IA qui ne freine pas : comme avant.
    -- 2.0.8.1 d (relecture du 8 décembre au soir : maintien jugé à chaque image ; vitesse passée sous K.avoidKeepLevelKmh
    -- en plein freinage, frein relâché en virage, ou frein de l'app relu comme celui d'AC : niveau recoupé en 0,3 s ;
    -- décision du pilote : tout l'épisode, fin douce) : maintien retenu pour l'épisode (s.avoidKeepFor) dès qu'il est
    -- accordé, tant que l'obstacle roule encore ; fin du maintien dans l'épisode : niveau baissé en douceur (plus bas).
    local keepLevel=false
    if K.avoidKeepLevelKmh and target then
     local kb=frame.cars[target.index]
     local rolling=kb.kmh>=p.obstacleSpeedKmh and (kb.stopped or 0)<K.obstacleTime and not rejoinThreat(e,a,target,kb,now,s,g) and not M.rejoinHeld(s,target.index,now)
     if rolling and (s.avoidKeepFor==target.index or ownBrake>K.ruleBrake and a.kmh>=K.avoidKeepLevelKmh) then keepLevel=true; s.avoidKeepFor=target.index end
    end
    s.avoidKeepNow=keepLevel
    if not keepLevel then level=level*(1-share*p.obstacleLevelDrop/100) end; aggression=aggression*K.avoidAggression; caution=caution*(share>0 and p.obstacleCautionMult or U.lerp(1,p.obstacleCautionMult,0.5))
    if target then
     local side=s.avoidSide~=0 and s.avoidSide or target.lat>0 and 1 or target.lat<0 and -1 or (a.leftWidth>a.rightWidth and userSide(-1,g) or a.rightWidth>a.leftWidth and userSide(1,g) or fixedSide(p.yieldSide,1,g))
     -- Obstacle qui glisse vers le côté retenu (tête-à-queue qui traverse la piste) : côté réévalué, jamais vers lui.
     if s.avoidSide~=0 and target.lat*side<-K.nearLine then side=-side; s.avoidSide=0 end
     -- Obstacle au milieu : l'un ou l'autre côté ; décalé : jamais vers lui.
     if s.avoidSide==0 and not sideFree(row,side) and abs(target.lat)<K.nearLine then side=-side end
     if sideFree(row,side) then s.avoidSide=side end
     local sideBlocked=false
     if sideFree(row,side) and not s.zone.noOvertake and P.corridor(frame.cars,frame.count,i,side,target.gap,target.index,g.occLatMax) then desired=side*min(p.avoidOffset*share,p.maxSideOffset)
     -- 2.0.6 x (passe 22, course du 27 novembre : niveau coupé de 40 % devant la file en évitant une voiture lente sans
     -- aucun chevauchement ; décision du pilote du 27 novembre) : côté bloqué, niveau coupé seulement s'il y a un
     -- chevauchement (part > 0) ; sans chevauchement, la trajectoire est tenue sans lever le pied (prudence seule).
     else if share>0 and not keepLevel then level=level*K.obstacleBlockedLevel end; desired=s.offset; sideBlocked=true end
     -- Aucun chevauchement : la trajectoire est tenue (jamais d'écart vers le bord dans un virage rapide).
     if share==0 then desired=s.base end
     -- 2.0.6 w (passe 21, course du 26 novembre : niveaux coupés à 45 % au premier tour sans dire quelle voiture était
     -- évitée) : une ligne par épisode d'évitement (au plus une toutes les K.avoidLogGap s par IA) : suiveur, cible, écart,
     -- écart latéral dans le repère du cap, écarts à la trajectoire des deux, part de l'effet, côté libre ou bloqué ; au plus
 -- K.avoidLogRate lignes par seconde pour tout le peloton.
     if s.avoidNote then
      s.avoidNote=false
      local sec=math.floor(now)
      if e.avoidLogSec~=sec then e.avoidLogSec=sec; e.avoidLogN=0 end
      if now>=(s.avoidLogAt or -math.huge) and e.avoidLogN<K.avoidLogRate then
       s.avoidLogAt=now+K.avoidLogGap; e.avoidLogN=e.avoidLogN+1
       local ob=frame.cars[target.index]; local la,lb=ownLineLat(a,s,g),otherLineLat(ob)
       U.log(e.log,now,'INFO',string.format('evitement: %s evite %s (%.0f m, %.1f m de cote dans son cap, a %s / %s m de la trajectoire, part %.2f, %s)',a.name,ob.name,target.gap,target.lat,
        la and string.format('%.1f',la) or '?',lb and string.format('%.1f',lb) or '?',share,(sideBlocked and 'cote bloque' or 'cote libre')..(keepLevel and ', niveau garde' or '')),i)
      end
     end
     -- 2.0.8.1 b (B) : une ligne par voiture qui revient en piste et par IA qui l'évite.
     if s.rejoinNote==target.index then
      s.rejoinNote=nil; local rb=frame.cars[target.index]; e.stats.rejoinThreat=(e.stats.rejoinThreat or 0)+1
      if (e.avoidLogN or 0)<K.avoidLogRate then
       e.avoidLogN=(e.avoidLogN or 0)+1
       -- 2.0.8.1 d : écart sur le côté dans le repère de la piste (celui que juge rejoinThreat).
       local la=ownLineLat(a,s,g); local side=la and rb.trackLatValid and rb.trackLat-la or target.lat
       U.log(e.log,now,'INFO',string.format('retour en piste: %s revient lentement devant %s (%.0f km/h contre %.0f, %.0f m devant, %.1f m de cote)',rb.name,a.name,rb.kmh,a.kmh,target.gap,side),i)
      end
     end
     -- Cible repartie à vive allure, sans glisser ni être un incident, pendant une seconde : l'évitement s'achève.
     local other=frame.cars[target.index]
     local moving=not e.incidents.cars[target.index].incident and not e.states[target.index].abnormal and other.kmh>=p.obstacleSpeedKmh+K.avoidClearMargin and other.slip<=K.slipDegrees and other.stopped<K.obstacleTime
     -- 2.0.2 h (pilote : « je reviens sur la piste, l'IA reste derriere, freine et ne me double pas ») : voiture repartie,
     -- qui roule sans glisser, sa zone encore ouverte : plus un obstacle a contourner au ralenti, une voiture lente a doubler.
     if K.avoidRejoinEnds and not moving then moving=H.rejoining(e,frame,target.index,p) end
     -- 2.0.8.1 b (B) : voiture qui revient en piste en coupant la file : évitée tant qu'elle la coupe.
     if moving and (rejoinThreat(e,a,target,other,now,s,g) or M.rejoinHeld(s,target.index,now)) then moving=false end
     s.avoidClear=moving and s.avoidClear+dt or 0
     if target.long<-K.obstacleClear or s.avoidClear>=K.avoidRecheck then transition(e,s,'DRIVE','obstacle_clear',now) end
    else transition(e,s,'DRIVE','obstacle_lost',now) end
   else
    -- Beta 1.52 : pendant le repos anti-zigzag, une cession prioritaire (drapeau bleu, classe, tour lancé) peut encore
    -- commencer et n'est pas interrompue (céder au plus rapide passe avant le plafond, comme plus bas) ; seules les
    -- cessions ordinaires et les appels de phares attendent la fin du repos.
    local rest=now<s.driveUntil
    if rest and not (s.yieldBlue and yieldStates[s.state]) then transition(e,s,'DRIVE','direction_limit',now) end
    local canYield=not s.returning and not startPhase and not s.yellow and not braking and s.lapseUntil<=now and not s.alongside and (not yieldStates[s.state] or s.state=='YIELD_OUT')
    if canYield then yieldEvaluated=true
    -- Beta 1.62 (relecture 162v, point 2) : retour, départ, jaune, freinage, inattention imposée, voiture à côté ou cession
    -- déjà en cours : la cession est impossible, donc pas de temps compté pour un drapeau bleu ignoré.
    else s.blueVetoAt=now end
    if canYield and yieldTrigger(e,s,a,row,p,profile,now,dt,rest) then
     transition(e,s,'YIELD_IN','yield',now)
     if p.classNuance and s.yieldBlue and not s.yieldQuali and not s.abnormal then M.nuanceTruce(e,s,a,row,p,frame,now,i) end
    -- Retour après dépassement : jamais de nouveau maintien (PDR §10.2.4) ; l'occupation retient le rabattement.
    -- En attente derrière la cible (OVT_ARM), une voiture à côté retient le déboîtement mais ne le saute pas.
    elseif s.alongside and passStates[s.state] and s.state~='OVT_OUT' and s.state~='OVT_ARM' then transition(e,s,'OVT_HOLD','alongside',now) end
    s.blueFull=false
    if yieldStates[s.state] then
     -- Sous drapeau jaune, laisser passer revient à se faire dépasser : la cession s'achève.
     if s.yellow and s.state~='YIELD_OUT' then transition(e,s,'YIELD_OUT','yellow',now) end

     if s.qualiStay and s.yieldQuali and s.yieldLine and p.realisticPace then M.qualiWiden(e,s,a,row,p,g,frame) end
     -- Beta 1.62 (qualifications : « sacrifier son virage ») : cession à une voiture lancée en qualifications : décalage
     -- tenu dans le virage (bornes par côté inchangées) au lieu de revenir vers la corde.
     local amp=(s.yieldQuali and profile=='Q') and 1 or K.cornerAmpMin+(1-K.cornerAmpMin)*a.corner
     -- 2.0.6 (passe 33) : en essais aussi (voiture lancée qui arrive : jamais de retour vers la ligne dans le virage).
     if K.qualiOutYield and s.yieldQuali and profile=='P' then amp=1 end
     desired=s.targetSide*min(p.maxSideOffset,p.yieldOffset*amp*(s.urgent and K.urgentAmp or 1))
     -- Affinage 1.63 (Sepang, 13 novembre : retardataires écartés de moitié, le leader bloqué derrière) : en course,
     -- drapeau bleu, classe plus rapide ou IA lente : décalage maximal permis (bord de piste, borne de largeur inchangée).
     s.blueFull=K.blueFullSide and profile=='C' and s.yieldBlue==true and not s.yieldQuali and not s.yieldLine
     if s.blueFull then desired=s.targetSide*p.maxSideOffset*amp end
     if p.predictableSlowClass and s.yieldClass or s.yieldLine then desired=s.base end
     -- Beta 1.62 (essais, qualifications, journée circuit : « jamais ralentir sur la ligne en virage rapide ni au
     -- freinage ») : hors course, la voiture qui cède ne lève le pied qu'en ligne droite hors freinage ; en virage elle
     -- tient son allure et se décale seulement.
     local liftOk=profile=='C' or a.corner>=p.cornerMin and ownBrake<=K.ruleBrake
     if p.realisticPace and s.yieldClass and p.predictableSlowClass then
      liftOk=target and target.gap<max(12,a.speed*0.35) and a.corner>=0.85 and ownBrake<K.ruleBrake and not s.rearClose
     end
     -- 2.0.9.1 (journée circuit à la Nordschleife du 11 décembre : 63 cessions, 13 passages ; côte à côte 10 à 14 s en
     -- virage sans que le suiveur passe, puis 3 min sans nouvel essai : bouchons ; décision du pilote du même jour) : hors
     -- course, voiture déjà écartée (passage franc, image d'avant) et attaquant engagé à sa hauteur, décalé d'elle
     -- (s.frankNowKmh) : elle lève aussi le pied en virage et au freinage. La règle de la 1.62 (« jamais ralentir sur la
     -- ligne en virage ») reste entière tant qu'il est derrière ; cession « line » (sur la ligne) : jamais.
     if not liftOk and K.yieldBesideLift and s.frankLift and s.frankNowKmh~=nil and not s.yieldLine and not s.abnormal then
      liftOk=true; e.stats.yieldBesideLift=(e.stats.yieldBesideLift or 0)+dt
      if now>=(s.besideLogAt or -math.huge) then
       s.besideLogAt=now+K.yieldBesideLog
       local by=(s.frankByIdx or 0)>0 and frame.cars[s.frankByIdx] or nil
       U.log(e.log,now,'INFO',string.format('cession: %s leve aussi le pied en virage, %s a sa hauteur',a.name,by and by.name or '?'),i)
      end
     end
     if s.state=='YIELD_IN' and abs(s.offset-M.reachable(s,a,p,g,desired))<K.yieldReachedEpsilon then transition(e,s,'YIELD_HOLD','yield_position',now) end
     if s.state~='YIELD_OUT' then
      -- Beta 1.41 : IA déjà anormalement lente (dégâts) : pas de ralentissement de plus pour céder.
      -- Beta 1.61 (classNuance, drapeau bleu en course) : de K.blueSlowdown (voiture retenue) à K.blueSlowMin (voiture
      -- bien plus rapide : seule la trajectoire est donnée), selon la vitesse de rapprochement du moment.
      if not s.abnormal and liftOk then level=level*(1-(p.realisticPace and s.yieldClass and p.predictableSlowClass and 0.012 or s.yieldBlue and K.blueSlowdown or p.yieldSlowdownPct/100)) end; aggression=aggression*K.yieldAggression
      if p.classNuance and profile=='C' and s.yieldBlue and not s.abnormal and not s.yieldQuali and not s.yieldClass then level=level*(1-Nuance.slowdown(target and target.long<0 and target.sa or K.blueFastSa))/(1-K.blueSlowdown) end
      -- Beta 1.60 (lot 3, passage franc) : attaquant engagé à sa hauteur ou juste derrière (s.frankLift, image d'avant) :
      -- K.frankYieldLevel de niveau en moins, virages compris (la limite de vitesse ne joue qu'en ligne droite).
      if s.frankLift and not s.abnormal and not (p.realisticPace and s.yieldClass and p.predictableSlowClass) and liftOk then level=level*(1-K.frankYieldLevel) end

      -- 2.0.5 a : passage franc qui n'aboutit pas (attaquant à sa hauteur depuis K.frankStuckAfter s, voiture écartée) :
      -- s.frankStuck de niveau en moins (image d'avant), virages compris.
      -- 2.0.5 d (relecture) : seulement tant que le lever de pied franc tient (s.frankLift) : une voiture collée derrière ou
      -- une nouvelle cession sur la trajectoire ne gardent pas le reste d'un épisode fini.
      if s.frankLift and (s.frankStuck or 0)>0 and not s.abnormal and not (p.realisticPace and s.yieldClass and p.predictableSlowClass) then level=level*(1-s.frankStuck) end
      -- Affinage 1.63 (Sepang) : « ralentir beaucoup pour laisser passer à pleine vitesse » : une fois écartée (la moitié
      -- du décalage voulu), en ligne droite hors freinage, tant que la voiture qui la double est à moins de
      -- K.blueHoldGap m derrière : K.blueHoldLift de niveau en moins (jamais un freinage) ; IA lente : déjà lente.
      if s.blueFull and not s.abnormal and a.corner>=p.cornerMin and ownBrake<=K.ruleBrake and target and target.long<0 and target.gap<=K.blueHoldGap and desired~=0 and abs(s.offset)>=0.5*abs(desired) then level=level*(1-K.blueHoldLift); s.blueLifted=true end
      -- 2.1.0 (qualifications à Spa du 17 décembre : 18 cessions à des voitures lancées, un seul passage ; la voiture qui
      -- cède, en tour de sortie ou de rentrée, ne levait le pied que de K.blueSlowdown en ligne droite et la voiture lancée
      -- reperdait dans les virages ce qu'elle reprenait ; décision du pilote du même jour) : hors course, cession à une voiture
      -- lancée, écartée (la moitié du décalage voulu), en ligne droite hors freinage, voiture lancée à moins de K.blueHoldGap m
      -- derrière : K.qualiHoldLift de niveau en moins (laisser passer à pleine vitesse, comme le drapeau bleu en course).
      -- Jamais en virage ni sur la ligne (règle de la 1.62 entière).
      if (K.qualiHoldLift or 0)>0 and s.yieldQuali and profile~='C' and not s.yieldLine and not s.abnormal and a.corner>=p.cornerMin and ownBrake<=K.ruleBrake and target and target.long<0 and target.gap<=K.blueHoldGap and desired~=0 and abs(s.offset)>=0.5*abs(desired) then
       level=level*(1-K.qualiHoldLift); e.stats.qualiHoldLift=(e.stats.qualiHoldLift or 0)+dt
       if not s.qualiHoldNoted then s.qualiHoldNoted=true; U.log(e.log,now,'INFO',string.format('cession: %s leve vraiment le pied en ligne droite, %s a %.0f m',a.name,frame.cars[target.index] and frame.cars[target.index].name or '?',target.gap),i) end
      end
      if s.state=='YIELD_HOLD' then caution=caution*K.yieldHoldCaution end
      -- Affinage 1.64 o1 (Monza, dernière session : le retardataire réaccélère au braquage alors que la voiture qui prend le tour
      -- est encore à sa hauteur) : drapeau bleu en course, voiture plus rapide à sa hauteur ou juste devant (au plus
      -- K.blueCornerClear m) en virage ou au freinage : levée de pied (K.blueHoldLift) et prudence × K.blueCornerCaution
      -- (freine plus tôt), côté gardé ; la cession ne finit qu'une fois la voiture rapide à plus de K.blueCornerClear m.
      s.blueCornerHold=false
      if s.blueFull and not s.abnormal and profile=='C' and (a.corner<p.cornerMin or ownBrake>K.ruleBrake) then
       local lapper=s.bluePassedBy or s.target
       local r=lapper and lapper>0 and P.find(row,lapper)
       if r and r.long>-(a.length or K.length) and r.long<=K.blueCornerClear then
        level=level*(1-K.blueHoldLift); caution=caution*K.blueCornerCaution; s.blueCornerHold=true; e.stats.blueCornerHold=(e.stats.blueCornerHold or 0)+dt
       end
      end
     end
     if target and target.long<0 and target.gap<K.invitationGap then
      s.linger=s.linger+dt
      if (s.linger>K.invitationTime or s.urgent) and not s.abnormal and liftOk then level=level*(1-p.inviteSlowdownPct/100*U.clamp((s.linger-K.invitationTime)/K.invitationRamp+(s.urgent and 1 or 0),0,1)) end
     end
     local remaining=0
     for j=1,row.count do
      local r=row.neighbors[j]; local other=frame.cars[r.index]
      if r.long<0 and r.gap>=0 and r.gap<=s.yieldDetection and abs(r.lat)<=K.latYield and not yieldStates[e.states[r.index].state] then
       local laps,upper=lapOrClass(e,s,a,other,r,p,profile)
       local qualifies=profile~='C' and p.yieldEnabled and r.sa>=p.yieldBehindMargin or laps>0 and r.sa>=K.lapSpeed or upper and r.sa>=p.classYieldMargin
        or s.yieldQuali and e.quali.push[r.index] and r.sa>=-K.blueSlack
        or p.classNuance and upper and r.sa>=-K.blueSlack and Nuance.train(row,r,s.followers,frame) -- Beta 1.61 : groupe de la classe rapide
       if qualifies and not s.followers[r.index] then s.followers[r.index]=true; s.holdUntil=max(s.holdUntil,now+p.yieldHoldMin); s.postPass=false end
      end
     end
     for j=1,frame.count do
      if s.followers[j] then
       local r=P.find(row,j)
       if r and r.long<0 and r.sa<K.lostSaRatio*s.yieldMargin and r.gap>K.slowLostGap then s.followerSlow[j]=s.followerSlow[j]+dt else s.followerSlow[j]=0 end
       -- Beta 1.41 : cession ordinaire (ni drapeau bleu, ni classe, ni appel de phares), suiveur qui ne se rapproche plus en
       -- ligne droite, même collé (à moins de K.slowLostGap m) : perdu au bout de K.followerStallTime s (avant, l'IA restait
       -- écartée et ralentie jusqu'à la durée maximale de cession) ; en virage, le compte attend la ligne droite.
       -- Relecture : jamais le joueur (une cession à son appel ou à sa pression n'est jamais perdue ainsi).
       if j==frame.player or not (r and r.long<0 and r.sa<K.followerStallSa and r.gap>K.followerStallGap) or not s.yieldOrdinary then s.followerStall[j]=0
       elseif a.corner>=p.cornerMin or K.yieldStallCorners and profile~='C' then s.followerStall[j]=s.followerStall[j]+dt end
       local passed=r and r.long>(a.length+frame.cars[j].length)*0.5+K.passBuffer
       -- Beta 1.47 (essais du 4 novembre : 69 à 79 % des cessions sans passage) : hors course, oubliée plus tôt.
       local stalled=s.followerStall[j]>(profile=='C' and K.followerStallTime or K.followerStallTimeOff)
       -- 2.0.6 (passe 25b, décision du pilote du 28 novembre) : test qui perd le suiveur noté (ligne « cession finie ») ; en
       -- course, cession au drapeau bleu ou à une classe : suiveur absent de la perception perdu seulement après
       -- K.targetLostGrace s (une absence d'une perception ne finit plus la cession). Les autres tests excluent déjà un
       -- suiveur qui se rapproche encore (dans la portée, plus vite que le seuil).
       local fm=s.followerMissing or {}; s.followerMissing=fm
       if r then fm[j]=0 else fm[j]=(fm[j] or 0)+dt end
       local why=not r and 'absent' or r.gap>s.yieldDetection*K.lostRange and 'far' or s.followerSlow[j]>K.slowLostTime and 'slow' or stalled and 'stalled' or nil
       if why=='absent' and K.yieldLostGrace and profile=='C' and s.yieldBlue and not s.yieldQuali and fm[j]<K.targetLostGrace then why=nil end
       -- 2.0.6 (passe 33, essais et qualifications du 30 novembre : « suiveur perdu (ne se rapproche plus) » au freinage du
       -- pilote lancé) : cession à une voiture lancée, suiveur encore en tour lancé : perdu seulement s'il est vraiment parti
       -- (absent de la perception plus de K.targetLostGrace s, ou au-delà de la portée de la cession) ; jamais « ne se
       -- rapproche plus » ni « bloqué derrière ».
       if K.qualiOutYield and s.yieldQuali and profile~='C' and e.quali.push[j] and (why=='slow' or why=='stalled' or why=='absent' and fm[j]<K.targetLostGrace) then why=nil end
       local lost=why~=nil
       if lost and (j==s.target or not s.lostWhy) then s.lostWhy=why end
       if passed then s.yieldPassed=true elseif stalled and j==s.target then s.yieldStalled=true end
       -- Affinage 1.64 o1 : drapeau bleu : la voiture qui vient de passer n'est pas attaquée pendant K.blueNoAttack s.
       if passed and s.yieldBlue and profile=='C' and K.blueCornerClear then s.bluePassedBy=j; s.passIgnore=j; s.passIgnoreUntil=max(s.passIgnoreUntil or 0,now+K.blueNoAttack) end
       -- Beta 1.61 (classNuance) : la voiture est passée : sa part de la trêve finit ; en course, celle qui vient de
       -- prendre un tour à l'IA n'est pas attaquée en retour pendant K.relapHold s.
       if passed and p.classNuance and s.yieldBlue and not s.yieldQuali then
        Nuance.passed(e.nuance,i,j,now)
        if profile=='C' and leadLaps(frame.cars[j],a)>0 then s.relapBy=j; s.relapUntil=now+K.relapHold end
       end
       if passed or lost then s.followers[j]=false else remaining=remaining+1 end
      end
     end
     if remaining>=2 and s.yieldBlue then s.multiLeader=true end
     if remaining==0 and s.state~='YIELD_OUT' and not s.blueCornerHold then
      if not s.postPass then s.holdUntil=max(s.holdUntil,now+s.persona.holdAfter+(s.multiLeader and K.blueTrainHold or 0)); s.postPass=true end
      if now-s.yieldStart>=max(K.holdFloor,p.yieldHoldMin) and now>=s.holdUntil then
       -- Beta 1.41 : « passed » (abouties) seulement si un suiveur est vraiment passé ; suiveurs perdus : « lost » ; perdu
       -- faute de se rapprocher (cession ordinaire), le suiveur principal n'est plus attendu pendant K.passIgnore s.
       -- Beta 1.52 : cessions en tour lancé comptées par transition() (toutes les sorties).
       if s.yieldPassed then transition(e,s,'YIELD_OUT','passed',now)
       else
        if s.yieldStalled then s.yieldIgnore=s.target; s.yieldIgnoreUntil=max(s.yieldIgnoreUntil,now+K.passIgnore) end
        transition(e,s,'YIELD_OUT','lost',now)
       end
      end
     end
     -- Beta 1.52 : durée maximale atteinte : suiveur ignoré une fois, à l'entrée en YIELD_OUT (réécrit à chaque image de
     -- la sortie, l'oubli était sans cesse repoussé).
     -- Affinage 1.63 : cession au drapeau bleu en course : pas de fin par la durée maximale tant que la voiture qui prend
     -- le tour reste à moins de K.blueHoldTime s derrière (au plus deux fois la durée).
     local blueKeep=false
     if profile=='C' and s.yieldBlue and now-s.yieldStart<=2*p.yieldMaxHold then local r=P.find(row,s.target); blueKeep=r~=nil and r.long<0 and r.gap>=0 and r.gap<=max(a.speed,1)*K.blueHoldTime end
     -- 2.0.6 (passe 33, qualifications du 30 novembre : « duree maximale apres 25.0 s », la voiture revenue sur la ligne
     -- devant le pilote lancé, contact) : cession à une voiture lancée : pas de fin par la durée maximale tant qu'elle est
     -- derrière, dans la portée de la cession, encore lancée (au plus deux fois la durée).
     if not blueKeep and K.qualiOutYield and profile~='C' and s.yieldQuali and e.quali.push[s.target] and now-s.yieldStart<=2*p.yieldMaxHold then local r=P.find(row,s.target); blueKeep=r~=nil and r.long<0 and r.gap>=0 and r.gap<=s.yieldDetection end
     if not blueKeep and now-s.yieldStart>p.yieldMaxHold+(s.frankLift and K.frankYieldExtra or 0) and s.state~='YIELD_OUT' then s.ignoreTarget=s.target; s.ignoreUntil=now+K.ignoreFollower; transition(e,s,'YIELD_OUT','hold_limit',now) end
     if s.state=='YIELD_OUT' then desired=s.base; if abs(s.offset-M.reachable(s,a,p,g,s.base))<K.centerEpsilon then transition(e,s,'DRIVE','yield_end',now); s.target=0 end end
     -- 2.0.6 (passe 25b, course du 28 novembre, décision du pilote) : en course, cession tenue ou finie qui ramène la voiture
     -- vers sa ligne : aucun mouvement vers une voiture qui arrive derrière dans le chemin du retour (décalage gardé), au
     -- plus 2 fois la durée maximale de cession depuis son début ; la borne de largeur de piste reste une limite dure.
     if K.yieldPathGuard and profile=='C' and yieldStates[s.state] and now-(s.yieldStart or now)<=2*p.yieldMaxHold and abs(desired-s.base)<abs(s.offset-s.base) then
      local r=yieldPathBlocked(s,a,row,g,desired)
      if r then
       desired=s.offset; e.stats.yieldPathHeld=(e.stats.yieldPathHeld or 0)+dt
       if not s.pathNoted then s.pathNoted=true; U.log(e.log,now,'INFO',string.format('cession: %s garde son ecart, %s arrive derriere (%.0f m, +%.0f km/h)',a.name,frame.cars[r.index].name,r.gap,r.sa),a.slot) end
      end
     end
     -- 2.0.6 (passe 33, qualifications du 30 novembre : retour sur la ligne devant le pilote lancé, contact) : hors course,
     -- cession à une voiture lancée : même garde du chemin du retour qu'en course (aucun mouvement vers une voiture qui
     -- arrive derrière, au plus deux fois la durée maximale), même ligne une fois par cession.
     if K.qualiOutYield and K.yieldPathGuard and s.yieldQuali and profile~='C' and yieldStates[s.state] and now-s.yieldStart<=2*p.yieldMaxHold and abs(desired-s.base)<abs(s.offset-s.base) then
      local r=yieldPathBlocked(s,a,row,g,desired)
      if r then
       desired=s.offset; e.stats.yieldPathHeld=(e.stats.yieldPathHeld or 0)+dt
       if s.pathNoted~=true then s.pathNoted=true; U.log(e.log,now,'INFO',string.format('cession: %s garde son ecart, %s arrive derriere (%.0f m, +%.0f km/h)',a.name,frame.cars[r.index].name,r.gap,r.sa),a.slot) end
      end
     end
    elseif passStates[s.state] then
     if s.yellow and not s.alongside and s.state~='OVT_OUT' and not yellowPassOk(e,s,frame,s.target,p,now) then transition(e,s,'OVT_OUT','abort_yellow',now) end
     desired=s.targetSide*p.overtakeOffset*(K.cornerAmpMin+(1-K.cornerAmpMin)*a.corner)
     -- 2.1.0s (K.passToEdge) : au moins à côté de la voiture visée (sa place mesurée + largeurs / 2 + K.passClear m),
     -- jusqu'au bord (M.reachable) ; jamais moins qu'avant.
     if K.passToEdge and target and s.targetSide~=0 and (a.leftWidth or 0)>0 and (a.rightWidth or 0)>0 and g.offsetSign~=0 then
      local yMe=a.splineLatValid and a.splineLat or s.offset*M.dodgeWidth(a,s.offset,g,0)
      local b=frame.cars[s.target]
      local need=(yMe-target.lat)+s.targetSide*(((b and b.width) or a.width)*0.5+a.width*0.5+K.passClear)
      if need*s.targetSide>0 then
       local w=M.dodgeWidth(a,need,g,0)
       if w and w>0 and abs(need/w)>abs(desired) then desired=U.clamp(need/w,-1,1) end
      end
     end
     -- Affinage 1.63 w2 (Monza, session 2 : un « reussi » compté alors que la cible entrait dans la voie des stands) : cible
     -- entrée aux stands : fin « cible aux stands », jamais une réussite.
     if target and s.state~='OVT_OUT' and frame.cars[s.target] and frame.cars[s.target].pit then transition(e,s,'OVT_OUT','target_pit',now) end
     if not target then
      -- Beta 1.26 : cible perdue de vue un instant (roues hors piste, choix des voisins) : manœuvre tenue sur son
      -- décalage K.targetLostGrace s avant l'abandon ; en préparation, retour à la ligne pendant K.abortSlowTime s.
      s.targetLost=s.targetLost+dt
      local arm=s.state=='OVT_ARM'
      local grace=arm and K.abortSlowTime or s.state~='OVT_OUT' and K.targetLostGrace or 0
      if s.targetLost>=grace then transition(e,s,'OVT_OUT','target_lost',now) else desired=arm and s.base or s.offset end
     else
      s.targetLost=0; s.passMinGap=min(s.passMinGap,target.gap)
      local alongside=target.alongside and s.state~='OVT_ARM'
      -- 2.0.8-test2h26 (décision du pilote du 7 décembre, « Seulement si décalée de côté ») : pare-chocs à moins de
      -- K.alongsideBuffer m mais encore dans l'axe de la cible : pas côte à côte, le déboîtement continue.
      if alongside and K.alongsideLateral and target.gap>=0 then
       local tw=frame.cars[s.target]
       if abs(target.lat)<(a.width+(tw and tw.width or a.width))*0.5 then alongside=false end
      end
      -- Beta 1.60 (réglage passAid) : engagement de l'attaquant (en ligne droite, décalé d'au moins K.commitLat m de la
      -- cible, à K.commitGap m de son pare-chocs ou à sa hauteur, couloir libre) : gardé pour la tentative. Tant qu'il
      -- dure hors virage, la cible tient sa ligne (src/priority.lua) ; entre deux IA, léger gain de niveau borné
      -- (K.passAidLevel pendant K.passAidMax s, puis K.passAidPairCooldown s sans gain sur la même paire), sans la
      -- levée de l'air sale. Au virage, la priorité au virage décide (plus de ligne tenue ni de gain).
      if p.passAid and (s.state=='OVT_IN' or s.state=='OVT_HOLD') then
       if s.committed~=s.target and a.corner>=K.passCornerC and target.lat*s.targetSide>=K.commitLat and target.long>-(a.length+frame.cars[s.target].length)*0.5
        and (target.alongside or target.gap<=K.commitGap) and P.corridor(frame.cars,frame.count,i,s.targetSide,K.corridorMin,s.target,g.occLatMax) then
        Priority.commit(e,i,s.target,s.targetSide,now); e.stats.passCommit=(e.stats.passCommit or 0)+1
        s.aidBonus=not p.realisticPace and s.target~=frame.player and not (s.aidPair==s.target and now<(s.aidPairUntil or 0) and s.aidPairUntil-now<=K.passAidPairCooldown)
        if s.aidLogged~=s.target then
         s.aidLogged=s.target
         U.log(e.log,now,'INFO',string.format('aide au depassement: %s engage sur %s (cote %s, %.0f m), %s tient sa ligne',a.name,frame.cars[s.target].name,s.targetSide*g.offsetSign<0 and 'gauche' or 'droit',max(0,target.gap),frame.cars[s.target].name),i)
        end
       end
       if s.committed==s.target and not Priority.cornerContext(a,p,ownBrake) then
        Priority.hold(e,s.target,i,now+K.holdLineTime)
        if s.aidBonus and now-s.commitAt<=K.passAidMax then
         level=level*(1+K.passAidLevel); s.dirty=0
         s.aidPair=s.target; s.aidPairUntil=now+K.passAidPairCooldown
        end
       end
      end
      -- Affinage 1.63 (courses F1 du 12 novembre : 17 tentatives, 0 réussie, voitures identiques) : attaque poussée en
      -- course entre IA. Cible à moins de K.pushTime s (ou K.pushGapMin m), en ligne droite ou au freinage avant le
      -- braquage : niveau ×(1+K.pushLevel) et prudence au plus K.pushCaution, au plus K.pushMax s par tentative, une fois
      -- par paire toutes les K.pushPairCooldown s. Jamais au premier tour attentif, sous drapeau ni contre le joueur.
      -- Relecture 1.63 (S3) : jamais sur piste mouillée ni pendant l'abandon (OVT_OUT) ; au freinage, prudence seule
      -- (pas de niveau en plus).
      if profile=='C' and s.target~=frame.player and target.long>0 and not s.yellow and not firstLap and a.corner>=K.passCornerC
       and s.state~='OVT_OUT' and (a.wet or 0)<K.pushWetMax
       and target.gap<=max(K.pushGapMin,a.speed*K.pushTime) then
       if s.pushFor~=s.passStartAt and not (s.pushPair==s.target and now<(s.pushPairUntil or 0)) then
        s.pushFor=s.passStartAt; s.pushAt=now; s.pushPair=s.target; s.pushPairUntil=now+K.pushPairCooldown; e.stats.attackPush=(e.stats.attackPush or 0)+1
        -- Affinage 1.63 (lot 3, Hungaroring : aucune trace de l'attaque poussée) : une ligne par tentative.
        U.log(e.log,now,'INFO',string.format('attaque poussee: %s -> %s (%.0f m, %+.0f km/h)',a.name,frame.cars[s.target].name,target.gap,target.sa),i)
       end
       -- Affinage 1.63 (13 novembre) : encore dans le sillage (au plus K.pushTowGap m) ou à côté : jusqu'à K.pushMaxRace s.
       local pushFor=K.pushMax
       if K.pushMaxRace and (s.passAlongside or abs(target.lat)<=K.towLat and target.gap<=(K.pushTowGap or 0)) then pushFor=K.pushMaxRace end
       if s.pushFor==s.passStartAt and now-s.pushAt<=pushFor then
        -- 2.0.8-test2h16 (décision du pilote du 7 décembre) : plus de niveau en plus à moins de K.towBoostEndAhead m du
        -- prochain point de freinage connu (aucun point connu : comme avant).
        local pushNp=K.pushLevelGate and FirstLap.nextGate(e.fl,a,frame.length) or math.huge
        if not p.realisticPace and ownBrake<=K.ruleBrake and not (pushNp<K.towBoostEndAhead) then level=level*(1+K.pushLevel) end
        -- 2.0.8-test2h11 (course de Monaco du 7 décembre, premier tour : attaque poussée lancée au freinage, attaquant
        -- encore dans l'axe de sa cible et sans place pour déboîter ; prudence ramenée de 1,3 à 1, il freine plus tard que
        -- la cible et la percute à 30 km/h : suspension cassée, VSC) : en zone de freinage (elle ou sa cible freine), la
        -- prudence n'est abaissée que si l'attaquant est sorti de la file de sa cible (écart latéral au-delà de la
        -- demi-largeur des deux voitures et de K.radarLatMargin, comme le radar avant) ; hors freinage, comme avant.
        local tb=frame.cars[s.target]
        if not K.pushBrakeFile or ownBrake<=K.ruleBrake and (tb.brake or 0)<=K.ruleBrake or abs(target.lat)>(a.width+tb.width)*0.5+K.radarLatMargin then caution=min(caution,K.pushCaution) end
        s.dirty=0
       end
      end
      -- Affinage 1.63 w2 : attaque au freinage en course (hors premier tour) : attaquant déboîté, à K.diveGapRace m au plus ou déjà
      -- à côté, au freinage avant le braquage : prudence au plus K.diveCautionRace (il freine plus tard que la cible).
      if profile=='C' and not firstLap and K.diveCautionRace and K.diveGapRace and (s.state=='OVT_IN' or s.state=='OVT_HOLD') and s.target~=frame.player and not s.yellow
       and ownBrake>K.ruleBrake and a.corner>=K.diveCorner and target.long>0 and (target.gap<=K.diveGapRace or s.passAlongside) then
       -- 2.0.8-test2h22 (relecture adversariale du 7 décembre, constat A1 ; décision du pilote du même jour, « Seulement une
       -- fois décalée ») : prudence abaissée seulement si l'attaquant est sorti de la file de sa cible (même condition
       -- latérale que l'attaque poussée, K.pushBrakeFile) ; dans l'axe, il freine comme un suiveur.
       local dv=frame.cars[s.target]
       if not K.diveInFile or abs(target.lat)>(a.width+dv.width)*0.5+K.radarLatMargin then caution=min(caution,K.diveCautionRace) end
       s.diveNow=now; e.stats.diveBrake=(e.stats.diveBrake or 0)+1
      end
      -- Beta 1.60 (lot 3, demande du pilote : dès que la voiture de devant commence à se décaler, celle de derrière
      -- accélère et dépasse rapidement) : cible qui lui cède et vraiment sortie de la trajectoire : passage franc.
      -- Léger gain de niveau borné (K.frankLevel pendant K.frankMax s, sans le réglage passAid : une cession accordée
      -- est le cas le plus sûr), prudence et agressivité au moins à leur base ; les prudences de sécurité (radar,
      -- premier tour, drapeaux, freinage et virage) s'appliquent toujours ensuite.
      if (s.state=='OVT_IN' or s.state=='OVT_HOLD') and frankYield(e,frame,i,s.target,profile,g,target) then
       if s.frankFor~=s.target then
        s.frankFor=s.target; s.frankAt=now; e.stats.frankPass=(e.stats.frankPass or 0)+1
        U.log(e.log,now,'INFO',string.format('passage franc: %s -> %s (%.0f m, cible ecartee)',a.name,frame.cars[s.target].name,max(0,target.gap)),i)
       end
       if not p.realisticPace and now-s.frankAt<=K.frankMax then level=level*(1+K.frankLevel); s.dirty=0 end
       caution=min(caution,s.baseCaution); aggression=max(aggression,s.baseAggression); s.frankNowAt=now
      end
      -- Beta 1.60 (lot 3) : suivi d'un dépassement sur une cession accordée (preuve en jeu de ce qui retient
      -- l'attaquant) : toutes les K.frankTracePeriod s, cible à moins de K.frankTraceGap m : vitesses, niveau, prudence,
      -- limites de vitesse et d'accélérateur et frein de l'app des deux voitures (commandes de l'image d'avant).
      local yts=e.states[s.target]
      if s.state~='OVT_OUT' and yts and yts.followers and yts.followers[i] and (yts.state=='YIELD_IN' or yts.state=='YIELD_HOLD') and target.gap<K.frankTraceGap
       and (now>=(s.frankTraceAt or -math.huge) or s.frankTraceAt-now>K.frankTracePeriod) then
       s.frankTraceAt=now+K.frankTracePeriod
       local tc=e.commands[s.target]; local b=frame.cars[s.target]
       U.log(e.log,now,'INFO',string.format('suivi du depassement: %s -> %s | ecart %.0f m, lateral %.1f m, %s | lui %.0f km/h, niveau %.2f, prudence %.2f, limite %s, gaz %.2f, frein %.2f | cible %.0f km/h, niveau %.2f, limite %s, gaz %.2f',
        a.name,b.name,target.gap,abs(target.lat),s.state=='OVT_HOLD' and 'cote a cote ou en position' or 'en deboitement',a.kmh,cmd.level or 0,cmd.caution or 0,H.capText(cmd.speedLimit),cmd.throttleLimit or 1,s.appBrake or 0,
        b.kmh,tc.level or 0,H.capText(tc.speedLimit),tc.throttleLimit or 1),i)
      end
      if alongside then s.passAlongside=true; s.holdStall=0; s.holdLong=math.huge; if s.state~='OVT_OUT' then transition(e,s,'OVT_HOLD','alongside',now) end; desired=s.offset end
      if s.state=='OVT_IN' and abs(s.offset-M.reachable(s,a,p,g,desired))<K.yieldReachedEpsilon then transition(e,s,'OVT_HOLD','pass_position',now) end
      if not alongside and s.state~='OVT_OUT' then
       -- Affinage 1.61 (courses de Zandvoort et de Spa du 11 novembre : 78 et 7 fins « cote ferme », attaquant encore
       -- derrière sa cible, en virage ou dans la file de 40 voitures) : une voiture plus loin devant qui roule
       -- au moins aussi vite ne ferme pas le couloir (elle s'éloigne, comme au départ de la tentative) ; en course,
       -- l'attaquant pas encore déboîté (OVT_ARM) ne juge le couloir qu'en ligne droite hors freinage (en virage, les voitures
       -- devant paraissent sur le côté).
       local race=profile=='C'
       local straight=a.corner>=K.passCornerC and ownBrake<K.passBrakeMax and not braking
       -- Affinage 1.64 o1 : dernier passage en virage (fenêtre de la sortie de virage, plus bas).
       if a.corner<K.passCornerC then s.exitCornerAt=now end
       local clear=P.corridor(frame.cars,frame.count,i,s.targetSide,K.corridorMin,s.target,g.occLatMax,a.speed-K.corridorLeadMargin)
       if race and s.state=='OVT_ARM' and not straight then clear=true end
       s.attackRamp=race and not firstLap and straight and clear and (s.state=='OVT_IN' or s.state=='OVT_HOLD')
       -- Abandon avant le côte à côte seulement (PDR §10.2.4) : ensuite l'IA termine, sauf si la cible repasse devant
       -- et s'éloigne. « La cible s'échappe » ne vaut que pour une cible encore devant.
       -- Beta 1.60 (lot 4, Nürburgring GP et Red Bull Ring du 11 novembre : 22 et 27 fins « cible plus rapide » après
       -- 5 s environ, à 9–21 m, cible qui réaccélère en sortie de virage) : « elle s'échappe » se juge sur l'écart en
       -- temps, pas sur la vitesse seule : il doit avoir grandi de K.abortTgGrow s depuis le plus petit de la tentative
       -- (deux voitures qui accélèrent ensemble gardent le même écart en temps alors que les mètres grandissent).
       -- L'écart en temps est suivi par sa dérive (vitesse relative mesurée, moins l'effet de l'accélération propre),
       -- sans dépendre de la position : le compte des K.abortSlowTime s reste celui d'avant, il attend seulement.
       local v=max(a.kmh/3.6,K.abortTgSpeed)
       local dv=s.passPrevV and v-s.passPrevV or 0; s.passPrevV=v
       s.passTg=(s.passTg or 0)-dt*target.sa/3.6/v-target.gap*dv/(v*v)
       if s.passMinTg==nil or s.passTg<s.passMinTg then s.passMinTg=s.passTg end
       s.abortSlow=target.long>0 and target.sa<0 and target.gap>K.abortGap and s.abortSlow+dt or 0
       -- Affinage 1.61 (mêmes courses : 79 et 31 fins « cible plus rapide » 6 à 8 s après un départ en fin de ligne
       -- droite, à 7–12 m au plus près ; la cible ressortait du virage plus vite) : en course, l'écart ne se juge qu'en
       -- ligne droite hors freinage, et il doit avoir grandi de K.abortTgGrowRace s (au lieu de K.abortTgGrow).
       if race and not straight then s.abortSlow=min(s.abortSlow,K.abortSlowTime) end
       -- Affinage 2.0.2 (attaque plus décidée : ≈70 fins « cible plus rapide » par course) : en course, la cible doit
       -- s'échapper K.abortSlowTimeRace s (au lieu de K.abortSlowTime) avant l'abandon (les plafonds à K.abortSlowTime
       -- hors ligne droite ou sans écart en temps grandi gardent leur effet : il faut une seconde et demie de plus).
       local slowLimit=race and K.abortSlowTimeRace or K.abortSlowTime
       if s.passTg-s.passMinTg<(race and K.abortTgGrowRace or K.abortTgGrow) then s.abortSlow=min(s.abortSlow,K.abortSlowTime) end
       s.passStall=s.state~='OVT_ARM' and target.long>0 and not s.passAlongside and target.sa<K.passStallSa and s.passStall+dt or 0
       -- Affinage 1.63 (lot 3) : en course, « sans rapprochement » seulement si l'écart a vraiment grandi (K.raceStallGrow m au-dessus
       -- du plus petit de la tentative) ; à égalité, l'attaque continue, bornée à K.raceAttemptMax s hors côte à côte.
       if race and target.gap<(s.passMinGap or target.gap)+K.raceStallGrow then s.passStall=min(s.passStall,K.passStallTime) end
       if s.state=='OVT_ARM' and now-s.since>K.passArmMax then s.passStall=K.passStallTime+dt end
       s.passBlocked=not clear and not s.passAlongside and s.passBlocked+dt or 0
       -- Beta 1.60 (réglage passAid) : attaquant engagé, cible qui ne s'éloigne pas de plus de K.passAidSaMax km/h :
       -- « cible plus rapide » et « sans rapprochement » ne comptent pas, au plus K.passAidHold s après l'engagement.
       if p.passAid and s.committed==s.target and target.sa>=-K.passAidSaMax and now-s.commitAt<=K.passAidHold then s.abortSlow=0; s.passStall=0 end
       -- Affinage 1.64 x1 (Monza, session 13 : 75 fins « cible plus rapide », toutes encore alignées dans le sillage à 4-12 m,
       -- avant le point de fronde) : en course hors premier tour, attaquant qui attend dans l'aspiration d'une IA en ligne
       -- droite (aligné, au plus K.wakeHoldGap m, point de freinage connu) : l'attaque continue (ni « cible plus rapide »,
       -- ni « sans rapprochement », ni « tentative trop longue ») jusqu'à la fronde, au déboîtement ou à la fin de la ligne
       -- droite ; plus loin que K.wakeHoldGap m ou hors ligne droite, les règles d'avant reprennent.
       local wakeHold=K.wakeHoldEnabled and race and not firstLap and straight and not s.passAlongside and target.long>0
        and s.target~=frame.player and target.gap<=K.wakeHoldGap and abs(target.lat)<=K.lastPullLat
        and FirstLap.nextPoint(e.fl,a,frame.length)<math.huge and not (now<(s.exitPassUntil or -math.huge)) and s.slowPlayerFor~=s.target
       if wakeHold then
        s.abortSlow=min(s.abortSlow,K.abortSlowTime*0.5); s.passStall=min(s.passStall,K.passStallTime*0.5)
        e.stats.wakeHold=(e.stats.wakeHold or 0)+dt
        if now-(s.wakeHoldLog or -math.huge)>=K.wakeHoldLogPeriod then
         s.wakeHoldLog=now
         U.log(e.log,now,'INFO',string.format('attente aspiration: %s attend dans l aspiration de %s (%.0f m)',a.name,frame.cars[s.target].name,target.gap),i)
        end
       end
       -- Beta 1.55 (Nordschleife, 9 novembre : tentatives de 9 s en moyenne, jusqu'à 62 s, 27 sur 43 finies « cible plus
       -- rapide ») : hors course, pas encore côte à côte, cible devant (jamais le joueur) : abandon sans K.passProgressGain m
       -- gagnés en K.passProgressTime s, et au bout de K.passAttemptMax s sauf terrain gagné dans les K.passCapGrace
       -- dernières secondes (un dépassement lent qui progresse n'est jamais coupé).
       local judged=profile~='C' and s.target~=frame.player and target.long>0 and not s.passAlongside
       if judged and target.gap<=s.passProgRef-K.passProgressGain then s.passProgRef=target.gap; s.passProgTime=0
       elseif judged then s.passProgTime=s.passProgTime+dt else s.passProgRef=target.gap; s.passProgTime=0 end
       if s.passHeldFor~=s.passStartAt then s.passHeldFor=s.passStartAt; s.passHeld=0 end
       s.passHeld=judged and H.heldBehind(row) and (s.passHeld or 0)+dt or 0
       local noProgress=judged and s.passProgTime>K.passProgressTime
       local tooLong=judged and U.finite(s.passStartAt) and now-s.passStartAt>K.passAttemptMax and s.passProgTime>K.passCapGrace
        or race and s.state~='OVT_ARM' and not s.passAlongside and U.finite(s.passStartAt) and now-s.passStartAt>K.raceAttemptMax
       if wakeHold then tooLong=false end
       -- Côte à côte achevé sans marge atteinte (cible repassée devant, ou juste derrière à la même allure) : retour au
       -- bout de quelques secondes sans progrès vers la marge ; un dépassement lent qui progresse n'est jamais coupé.
       if s.passAlongside then
        if target.long<s.holdLong-K.holdProgress then s.holdLong=target.long; s.holdStall=0 else s.holdStall=s.holdStall+dt end
       else s.holdStall=0; s.holdLong=math.huge end
       -- Suiveur beaucoup plus rapide : en course, seulement s'il prend un tour ou vient d'une classe plus rapide (on ne
       -- renonce pas à une attaque pour une voiture du même tour qui freine plus tard).
       local fastBack=not s.passAlongside and back and back.sa>=K.abortFollowerSpeed and back.gap<K.abortFollowerGap
        and (profile~='C' or Classes.laps(a,frame.cars[back.index],back,frame.length)>0 or faster(p,e.states[back.index],s))
       -- Beta 1.59 (journées circuit du 10 novembre : 47 abandons « cible plus rapide », 32 « sans progrès » sur 159
       -- tentatives) : hors course, cible qui cède à cette IA : l'attaque s'engage, plus d'abandon « cible plus rapide »,
       -- « sans rapprochement », « sans progrès » ni « trop longue » tant que la cession dure (elle a sa propre durée
       -- maximale) ; côté fermé, suiveur rapide et côte à côte sans progrès restent.
       local ts=e.states[s.target]
       -- Beta 1.60 (lot 3) : en course aussi pour une cession prioritaire (drapeau bleu, classe). Le compte « sans
       -- progrès » court toujours pendant la cession (essayé : le remettre à zéro relançait la boucle de dépassements
       -- de la 1.54, 14 tentatives en 6 min sur une cible qui repart plus vite).
       local yielded=ts and ts.followers and ts.followers[i] and (ts.state=='YIELD_IN' or ts.state=='YIELD_HOLD') and (profile~='C' or ts.yieldBlue==true) or false
       if yielded then s.passYielded=true end -- 2.0.9.1 : la cible lui a cédé pendant cette tentative
       if yielded then
        -- Voiture retenue derrière un attaquant qui ne gagne plus rien : il renonce, même si la cible cède encore.
        noProgress=noProgress and profile~='C' and (s.passHeld or 0)>K.passProgressTime
        s.abortSlow=0; s.passStall=0; tooLong=false
        -- Beta 1.60 (lot 3, Nürburgring GP du 11 novembre : cession et dépassement tous deux « vers la droite », 25 s
        -- l'un derrière l'autre) : la cible s'écarte du côté que l'attaquant avait pris : il change de côté (la voiture
        -- qui cède va où elle a la place ; la trajectoire qu'elle libère est à lui), l'autre côté libre.
        -- Relecture (S8) : seulement si la cible a vraiment bougé (passage franc) et si le plafond anti-zigzag le permet.
        if not p.tourist and not ts.yieldLine and ts.targetSide==s.targetSide and target.long>0 and sideFree(row,-ts.targetSide) and frankYield(e,frame,i,s.target,profile,g,target)
         and directionAllowed(s,-ts.targetSide*0.5,now,p,false,-ts.targetSide*0.5) then
         s.targetSide=-ts.targetSide; e.stats.passAwaySide=(e.stats.passAwaySide or 0)+1
        end
        if profile=='C' then fastBack=false end
       end
       -- Beta 1.60 (réglage passAid) : attaquant engagé : « sans progrès » et « trop longue » attendent aussi, le temps
       -- du gain de niveau (K.passAidMax s après l'engagement).
       if p.passAid and s.committed==s.target and now-s.commitAt<=K.passAidMax then noProgress=false; tooLong=false end
       -- 2.2.0 (cas Tastakrad, décision du pilote du 21 déc. 2026) : classe nettement plus rapide (K.classBigGapPct) que sa
       -- cible : ni renoncement « sans progrès » ni tentative trop longue, et après un autre renoncement une courte
       -- pause (K.classBigRetry) au lieu de la suspension (45 s à 600 s hors course, 20 à 45 s en course).
       s.classTry=ts~=nil and faster(p,s,ts) and Classes.bigGap(e.classes,s.class,ts.class)
       if s.classTry then noProgress=false; tooLong=false end
       -- Beta 1.59 (première journée circuit en 1.59, 10 novembre : 42 abandons « suiveur rapide » sur 113 tentatives, la
       -- file derrière le joueur rangé renonçait voiture après voiture) : hors course, dans les trois cas où l'attaque
       -- s'engage (cible qui lui cède, joueur rangé, voiture lente ou file derrière elle), la voiture qui arrive derrière
       -- passe par le même couloir : plus d'abandon « suiveur rapide ». Joueur rangé et plus lent que l'allure libre de
       -- l'IA ici : plus d'abandon « cible plus rapide » ni « sans rapprochement » non plus. Sécurité inchangée.
       if profile~='C' then
        local aside=s.target==frame.player and abs(target.lat)>=K.inviteLat
        local slow=ts and ts.abnormal==true or queueSlow(e,frame,target)
        if yielded or aside or slow then fastBack=false end
        if aside and s.freePace>0 and frame.cars[s.target].speed<s.freePace then s.abortSlow=0; s.passStall=0 end
       end
       if s.passBlocked>K.abortBlocked or s.abortSlow>slowLimit or s.passStall>K.passStallTime or fastBack or s.holdStall>K.passHoldMax or noProgress or tooLong then
        s.aborts=s.aborts+1
        local why=s.passBlocked>K.abortBlocked and 'abort_blocked' or s.abortSlow>slowLimit and 'abort_slow' or s.passStall>K.passStallTime and 'abort_stall' or fastBack and 'abort_follower'
         or s.holdStall>K.passHoldMax and 'hold_limit' or noProgress and 'abort_noprogress' or tooLong and 'abort_timeout' or 'hold_limit'
        transition(e,s,'OVT_OUT',why,now)
        -- Beta 1.41 : cible repartie plus vite : plus de dépassement sur cession ni sur retenue de cette cible pendant
        -- K.passIgnore s, multiplié par K.passIgnoreGrowth à chaque nouvel échec sur elle (au plus K.passIgnoreMax s,
        -- compte oublié K.passIgnoreForget s après la fin de la dernière attente) ; hors course, elle ne lui cède plus
        -- pendant ce temps (jamais un drapeau bleu ni une classe : en course, rien n'est ignoré par elle).
        -- Beta 1.44 : jamais contre le joueur hors course (il ralentit et repart à sa guise pour se faire doubler).
        -- Beta 1.55 : abandons « sans progrès » et « tentative trop longue » (hors course) dans la même attente.
        -- Beta 1.60 (lot 5, course du 11 novembre : attardées « attaquées puis abandonnées ») : en course, aucun échec
        -- compté contre une voiture à qui l'on prend un tour (jamais d'attente : elle doit s'écarter au drapeau bleu).
        -- Finition 1.61 (relecture) : contre une attardée en course, pas d'attente qui grandit, mais une courte attente
        -- fixe (K.passLappedHold s) : sans elle, rien ne bornait les reprises (boucles des 1.47 et 1.54).
        if (why=='abort_slow' or why=='abort_noprogress' or why=='abort_timeout') and profile=='C' and leadLaps(a,frame.cars[s.target])>0 then
         s.lappedHold=s.target; s.lappedHoldUntil=now+K.passLappedHold
        end
        if (why=='abort_slow' or why=='abort_noprogress' or why=='abort_timeout') and (profile=='C' or s.target~=frame.player) and not (profile=='C' and leadLaps(a,frame.cars[s.target])>0) then
         if s.passIgnore~=s.target or now>s.passIgnoreUntil+K.passIgnoreForget then s.passIgnore=s.target; s.passIgnoreCount=0; s.passReopened=nil; s.passIgnoreSlow=false end
         if why=='abort_slow' then s.passIgnoreSlow=true end -- 2.0.9.1 : cible déjà repartie plus vite sur cette paire
         s.passIgnoreCount=s.passIgnoreCount+1
         -- Beta 1.60 (essais à Monza du 11 novembre : la voiture la plus rapide écartée 180 s d'une voiture qu'elle
         -- rattrapait à +31 km/h six secondes plus tard) : hors course, « cible plus rapide » après un vrai rapprochement
         -- (K.passProgressGain m gagnés pendant la tentative : la cible est repartie, aspiration perdue en déboîtant ou
         -- sortie de virage) : l'échec ne compte pas vers l'attente stricte.
         if why=='abort_slow' and (s.passGap0 or 0)-s.passMinGap>=K.passProgressGain then s.passIgnoreCount=min(s.passIgnoreCount,K.passIgnoreStrict-1) end
         s.passIgnoreAt=now
         -- Lot 5 : en course, jamais plus de K.passIgnoreMaxRace s (deux paires écartées 600 s le 11 novembre).
         local hold=min(profile=='C' and K.passIgnoreMaxRace or K.passIgnoreMax,(profile=='C' and K.passIgnoreRace or K.passIgnore)*K.passIgnoreGrowth^(s.passIgnoreCount-1))
         -- 2.0.9.1 (bouchons de la journée circuit du 11 décembre) : hors course, échec sur une voiture qui lui a cédé pendant
         -- la tentative (côte à côte, puis sans progrès ou trop long) : au plus K.passIgnoreMaxStall s ; « cible plus rapide »
         -- une fois sur cette paire, ou cible qui ne cède pas (boucle de la 1.54) : attente de la 1.54 inchangée.
         if profile~='C' and why~='abort_slow' and s.passYielded and not s.passIgnoreSlow then hold=min(hold,K.passIgnoreMaxStall) end
         -- 2.2.0 (décision du pilote du 21 déc., soir) : pas de courte pause quand la cible repart plus vite que l'attaquant dès
         -- qu'elle est attaquée (abort_slow) : attente normale, la boucle de la Nordschleife du 9 novembre reste corrigée.
         if s.classTry and why~='abort_slow' then hold=min(hold,K.classBigRetry) end
         s.passIgnoreUntil=now+hold
         -- Beta 1.54 : attente stricte (plus de rapprochement accepté, plus d'appel de phares hors course) notée au journal.
         if s.passIgnoreCount>=K.passIgnoreStrict then
          U.log(e.log,now,'INFO',string.format('depassement suspendu: %s -> %s apres %d echecs (%s), plus de tentative pendant %.0f s',a.name,s.passName,s.passIgnoreCount,H.passEnd[why],hold),i)
         end
         local o=e.states[s.target]
         if profile~='C' and not o.yieldBlue then o.yieldIgnore=i; o.yieldIgnoreUntil=max(o.yieldIgnoreUntil,now+hold) end
        end
       end
       -- 2.0.6 q (étude 14, course du pilote du 25 novembre, contact à 80 s : attaque tenue à 0,23 de 0,57, borne la plus
       -- basse 0,00, dans le freinage d'un virage lent du premier tour, à cheval sur la voie de la voiture de derrière) :
       -- au premier tour, attaque (déboîtement ou position) restée sous K.flHalfShare de son décalage voulu, borne de
       -- largeur du côté visé sous le décalage atteint (côté fermé), cible encore devant, point de freinage à moins de
       -- K.firstLapAnticipate s : abandon avant le freinage (l'attaquant revient derrière sa cible) ; jamais sous
       -- freinage (la ligne y est figée), ni avec des largeurs ou un sens latéral inconnus (la borne vaut alors 0).
       -- 2.0.6 t (passe 17, relecture du tour 12) : borne du côté visé pour le décalage voulu entier (s.pWant), jamais pour
       -- celui réduit en virage (desired) : un côté libre dans une courbe rapide n'est pas « fermé ».
       if firstLap and (s.state=='OVT_IN' or s.state=='OVT_HOLD') and not braking and ownBrake<=K.ruleBrake and s.pWant
        and target.long>K.flHalfOverlap and g.offsetSign~=0 and a.splineValid and a.leftWidth>0 and a.rightWidth>0
        and abs(s.offset)<K.flHalfShare*s.pWant and abs(M.reachable(s,a,p,g,s.targetSide*s.pWant))<abs(s.offset)+K.sideDeadband
        and FirstLap.nextPoint(e.fl,a,frame.length)<=max(a.speed,K.firstLapSpeedMin)*K.firstLapAnticipate then
        transition(e,s,'OVT_OUT','fl_half',now)
       end
      end
      if s.state=='OVT_ARM' then
       desired=s.base
       -- Affinage 1.62 (12 novembre : « si le joueur ralentit beaucoup sur le côté, l'IA reste derrière » ; au banc, attente
       -- du déboîtement de 38 m à −7 m sans bouger) : cible déjà écartée de la trajectoire d'au moins K.inviteLat m, plus
       -- lente, ligne droite hors freinage : côté qu'elle a libéré pris aussitôt (comme une invitation), couloir libre.
       -- Affinage 2.0.1 b : en course, joueur nettement plus lent que l'allure libre de l'IA, loin d'un point de freinage appris :
       -- le freinage d'AC pour garder l'écart derrière lui ne retient plus le déboîtement (replay : la file entière à sa vitesse).
       local followBrake=K.raceSlowPlayer==true and profile=='C' and (s.target==frame.player or K.raceSlowAny==true and s.slowPlayerFor==s.target) and H.playerSlow(e,s,frame.cars[s.target],a,p)
        and FirstLap.nextPoint(e.fl,a,frame.length)>max(a.speed,K.firstLapSpeedMin)*K.firstLapAnticipate
       if abs(target.lat)>=K.inviteLat and target.long>0 and target.sa>=0 and a.corner>=K.passCornerC and not s.alongside and (ownBrake<K.passBrakeMax and not braking or followBrake) then
        local side=target.lat>0 and 1 or -1
        if sideFree(row,side) and P.corridor(frame.cars,frame.count,i,side,K.corridorMin,s.target,g.occLatMax) then
         s.targetSide=side; e.stats.armOpen=(e.stats.armOpen or 0)+1; transition(e,s,'OVT_IN','opened',now)
        end
       end
       -- Affinage 1.64 o1 (Monza, session 19 : Leclerc ressort mieux de la chicane, 10 m derrière, +31 km/h, reste dans
       -- l'aspiration et lève le pied ; « en sortie de virage, s'il ressort mieux, il en profite pour doubler ») : en course,
       -- hors premier tour, dans les K.exitPassWindow s après un virage, à K.exitPassGap m au plus d'une IA qu'il rattrape
       -- d'au moins K.exitPassSa km/h, hors freinage : déboîtement aussitôt du côté opposé à la cible (l'autre côté s'il est
       -- occupé), côté et couloir libres ; l'attente dans l'aspiration et le radar (sauf contact à moins de
       -- K.exitPassRadarTTC s) ne le retiennent plus pendant K.exitPassHold s.
       -- Affinage 1.64 o1 (demande du pilote : « une IA qui fait une petite erreur, sortie large, perte de vitesse : celle de
       -- derrière ralentit aussi au lieu d'en profiter ») : cible en erreur (hors piste, ou inattention en cours) rattrapée
       -- d'au moins K.mistakePassSa km/h (K.mistakeWheels roues dehors ou K.mistakeSlip ° de glisse ; plus de deux roues
       -- dehors, elle sort déjà de la perception) : même déboîtement, du côté opposé à celui où elle va (premier tour compris si le
       -- côté est libre) ; jamais vers le côté par lequel elle revient.
       local mistakeAhead=false
       if s.state=='OVT_ARM' and K.mistakePassEnabled and profile=='C' and s.target~=frame.player and target.long>0 then
        local tc=frame.cars[s.target]; local ts=e.states[s.target]
        mistakeAhead=(tc and ((tc.wheelsOut or 0)>=K.mistakeWheels or (tc.slip or 0)>=K.mistakeSlip) or ts and (ts.lapseUntil or 0)>now) and target.sa>=K.mistakePassSa and target.gap<=K.exitPassGap
       end
       -- Affinage 2.0.1 (essais et qualifications de Monza : refus « virage ou freinage » dominants) : essais et
       -- qualifications, voiture lancée qui rattrape une voiture pas lancée : même déboîtement en sortie de virage.
       local pqExit=K.pqExitPass and (profile=='P' or profile=='Q') and e.quali and e.quali.active and e.quali.push[i] and not e.quali.push[s.target]
       if s.state=='OVT_ARM' and K.exitPassEnabled and (profile=='C' or pqExit) and (not firstLap or mistakeAhead) and s.target~=frame.player and not s.yellow
        and target.long>0 and target.gap<=K.exitPassGap and (target.sa>=K.exitPassSa or mistakeAhead) and not s.alongside and ownBrake<K.ruleBrake and not braking
        and (mistakeAhead or now-(s.exitCornerAt or -math.huge)<=K.exitPassWindow)
        and (mistakeAhead or not H.towTooEarly(e,s,a,target,frame,profile)) then
        -- 2.0.5 g (relecture, tour 5, O) : premier côté essayé opposé à la cible (lat>0 : côté interne -1, donc +1), comme
        -- passSide, towStart et l'évitement ; avant : vers la cible quand elle était décalée de 0,3 à 1 m et hors de portée
        -- de l'occupation.
        local first=abs(target.lat)>=K.exitPassLatMin and (target.lat>0 and 1 or -1) or s.targetSide
        for k=1,2 do local side=k==1 and first or -first -- 2.0.5 d (relecture) : sans table fabriquée à chaque image
         if s.state=='OVT_ARM' and -target.lat*side<K.pullOutTargetLat and sideFree(row,side) and P.corridor(frame.cars,frame.count,i,side,K.corridorMin,s.target,g.occLatMax) then
          s.targetSide=side; s.exitPassUntil=now+K.exitPassHold; transition(e,s,'OVT_IN','pull_out',now)
          e.stats.exitPass=(e.stats.exitPass or 0)+1
          if now-(s.exitPassLog or -math.huge)>=K.exitPassLogPeriod then
           s.exitPassLog=now
           if mistakeAhead then U.log(e.log,now,'INFO',string.format('erreur devant: %s passe %s (sortie large)',a.name,frame.cars[s.target].name),i); e.stats.mistakePass=(e.stats.mistakePass or 0)+1
           else U.log(e.log,now,'INFO',string.format('sortie de virage: %s deboite pour doubler %s (+%.0f km/h)',a.name,frame.cars[s.target].name,target.sa),i) end
          end
         end
        end
       end
       -- Déboîtement en ligne droite seulement (PDR §10.2.4).
       -- 2.0.8-test2h5 (journal d'un joueur du 6 décembre, course multi-classe : Hypercars 13 s au tour plus rapides que les
       -- GT3, 58 « attente aspiration » et 91 « radar avant » derrière des GT3, une Hypercar à +45 km/h gardée dans le sillage
       -- jusqu'à 6 m puis « cote ferme », passée 70 s plus tard ; décision du pilote du 6 décembre au soir) : course
       -- multi-classe, cible d'une classe plus lente (les deux classées) : ni attente dans le sillage ni fronde (seekLate,
       -- towTooEarly) ; déboîtement dès la distance de déboîtement, s'il reste assez de ligne droite pour arriver à hauteur
       -- (M.pullOutTime) ; jamais de plongée au freinage sur une classe lente (nuanceGate, inchangé). Même classe : comme avant.
       local classPull=K.classPullOut and faster(p,s,e.states[s.target])
       if s.state=='OVT_ARM' and target.gap<=U.clamp(p.pullOutGapBase+p.pullOutGapPerMps*a.speed,p.pullOutGapBase,K.pullOutMax) and a.corner>=K.passCornerC and not s.alongside and ownBrake<K.passBrakeMax and not braking
        and -target.lat*s.targetSide<K.pullOutTargetLat and M.pullOutTime(e,a,target,frame,s) and (classPull or H.seekLate(e,s,a,target,frame))
        and (classPull or not H.towTooEarly(e,s,a,target,frame,profile)) then
        transition(e,s,'OVT_IN','pull_out',now)
        -- 2.0.8 (relecture de la test2h7, point 4) : déboîtement de classe, H.seekLate pas appelé : ses marques (fronde,
        -- raison du dernier déboîtement) d'une image ou d'une cible d'avant ne sont pas les siennes.
        if classPull then s.slingNp=nil; s.lastPullWhy=nil end
        if classPull and abs(target.lat)<=K.towLat and target.gap>K.wakePullGap then
         e.stats.classPull=(e.stats.classPull or 0)+1
         if s.classPullFor~=s.target or now-(s.classPullAt or -math.huge)>=K.nuanceLogGap then
          s.classPullFor=s.target; s.classPullAt=now
          U.log(e.log,now,'INFO',string.format('classe: %s deboite aussitot derriere %s (classe plus lente, %.0f m, %+.0f km/h)',a.name,frame.cars[s.target].name,target.gap,target.sa),i)
         end
        end
        if s.slingNp then e.stats.slingPull=(e.stats.slingPull or 0)+1; U.log(e.log,now,'INFO',string.format('fronde: %s deboite derriere %s a %.0f m, %.0f m avant le freinage',a.name,frame.cars[s.target].name,target.gap,s.slingNp),i) end
        -- Affinage 1.64 (session 12) : écart au déboîtement (au plus une ligne par voiture toutes les K.lastPullLogPeriod s).
        e.stats.pullGapN=(e.stats.pullGapN or 0)+1; e.stats.pullGapSum=(e.stats.pullGapSum or 0)+target.gap
        if s.lastPullWhy and now-(s.lastPullLog or -math.huge)>=K.lastPullLogPeriod then s.lastPullLog=now; U.log(e.log,now,'INFO',string.format('deboitement: %s deboite a %.1f m de %s (%s)',a.name,target.gap,frame.cars[s.target].name,s.lastPullWhy),i) end
        s.lastPullWhy=nil
       end
       -- Affinage 1.63 w2 (Monza : « on double en entrée de virage, surtout au freinage ») : en course hors premier tour, au
       -- freinage avant le braquage, à K.diveGapRace m au plus d'une cible qui ne s'éloigne pas : déboîtement du côté choisi s'il
       -- est libre et le couloir aussi (jamais vers le joueur) ; la priorité au virage décide au braquage.
       if s.state=='OVT_ARM' and profile=='C' and not firstLap and K.diveGapRace and (braking or ownBrake>K.ruleBrake) and s.target~=frame.player and not s.yellow
        and target.long>0 and target.gap<=K.diveGapRace and target.sa>=K.diveSaRace and a.corner>=K.diveCorner and not s.alongside
        and sideFree(row,s.targetSide) and P.corridor(frame.cars,frame.count,i,s.targetSide,K.corridorMin,s.target,g.occLatMax) then
        transition(e,s,'OVT_IN','pull_out',now); e.stats.divePull=(e.stats.divePull or 0)+1
       end
       -- Affinage 1.62 : en attente, dans l'aspiration de la cible écartée de la trajectoire.
       if s.state=='OVT_ARM' then local sd=H.slipSeek(e,s,a,row,p,profile,frame,now,target,braking,ownBrake,startPhase or firstLap,i,g,m); if sd then desired=sd end end
      end
      if target.long<-(a.length+frame.cars[target.index].length)*0.5-p.overtakeClearMargin then s.clear=s.clear+dt else s.clear=0 end
      if s.clear>=K.clearConfirm and s.state~='OVT_OUT' then

       local front=H.craft.nextInTrain(e,s,a,row,front)
       -- Beta 1.52 : enchaînement sur la voiture suivante soumis aux gardes du déclenchement (plafond anti-zigzag,
       -- inattention, tours lancés, premier tour attentif, paire ignorée sans vraie avance, cible qui cède du même côté),
       -- tentative au journal comme une autre (fin de la précédente, nouvelle cible, écart mini, instant du début).
       local chained=p.overtakeChain and front and front.index~=s.target and front.gap<p.overtakeDetectAhead
       if chained then
        local nextCar=frame.cars[front.index]; local nextState=e.states[front.index]
        local slowNext=nextState.abnormal==true
        local potential=max(front.sa,slowNext and (s.freePace-a.speed)*3.6 or 0)
        local advantage=profile=='C' and K.passAdvantageC or K.passAdvantageJ
        local ignoredNext=front.index==s.passIgnore and now<s.passIgnoreUntil and not slowNext
        -- Plafond anti-zigzag : ni pendant le repos ni plafond atteint ; le délai entre deux changements de côté ne compte
        -- pas (l'enchaînement garde son côté).
        if not H.craft.chain(e,s,a,front,nextCar,nextState,braking) or now<s.driveUntil or activeDirections(s,now)>=K.directionLimit or s.lapseUntil>now
         -- 2.0.5 d (relecture) : une cible qui tient sa trajectoire (cession « line ») ne s'écarte d'aucun côté : son côté
         -- nominal n'interdit rien (même garde aux trois autres comparaisons de côté plus bas).
         or yieldStates[nextState.state] and not nextState.yieldLine and nextState.targetSide==s.targetSide
         or ignoredNext and realAdvantage(e,s,nextState,a,p)~=true then chained=false
        elseif qualiGuard(e,i,front.index) and not slowNext then
         chained=false
         if potential>=advantage and s.qualiHeldFor~=front.index then s.qualiHeldFor=front.index; e.stats.qualiNoPass=(e.stats.qualiNoPass or 0)+1 end
        elseif firstLap and H.firstLapHeld(s,a,nextCar,nextState,ownBrake,potential,advantage) then
         chained=false
         if s.flPassHeldFor~=front.index then s.flPassHeldFor=front.index; e.stats.flPass=(e.stats.flPass or 0)+1 end
        end
        chained=chained and P.corridor(frame.cars,frame.count,i,s.targetSide,K.corridorMin,front.index,g.occLatMax)
        if chained then
         H.passFinished(e,s,'chain',now)
         s.target=front.index; s.clear=0; s.passStall=0; s.passAlongside=false; s.passYielded=false; s.passCornerOn=false; s.passCornerNew=false; s.passCornerSpot=nil; s.passCornerSpotD=nil; s.passCornerFast=nil
         U.log(e.log,now,'INFO',string.format('depassement: %s -> %s (enchainement, %.0f m, %+.0f km/h)',a.name,nextCar.name,front.gap,front.sa),i)
         s.pqLineNoted=false; s.passStartAt=now; s.passGap0=front.gap; s.passMinGap=front.gap; s.passMinTg=nil; s.passTg=0; s.passPrevV=nil; s.passName=nextCar.name; s.lastPassTarget=front.index; s.lastPassAt=now
         s.passProgRef=front.gap; s.passProgTime=0
         -- Affinage 1.64 (session 12) : enchaînement en course, hors premier tour, sur une voiture en ligne devant : attente
         -- dans son sillage (déboîtement au dernier moment, seekLate) au lieu de déboîter aussitôt.
         transition(e,s,K.lastPullEnabled and profile=='C' and not firstLap and abs(front.lat)<=K.lastPullLat and front.gap>K.wakePullGap and a.corner>=K.passCornerC and 'OVT_ARM' or 'OVT_IN','chain',now)
        end
       end
       -- Affinage 1.63 w2 : cible appelée aux stands et bien plus lente (elle ralentit pour l'entrée) ou déjà dans la voie : fin
       -- « cible aux stands », jamais une réussite.
       local tc=e.commands[s.target]; local tcar=frame.cars[s.target]
       local toPit=tcar~=nil and (tcar.pit or tc~=nil and (tc.rulePit or tc.stratCalled or tc.slowCalled or tc.sanCalled) and (a.kmh-(tcar.kmh or a.kmh))>=K.pitPassSa)
       if not chained then transition(e,s,'OVT_OUT',toPit and 'target_pit' or 'clear',now) end
      end
     end
     -- Affinage 1.64 (Monza, session 12 : à 676 s, Grøndal abandonne son attaque « côté fermé », revient vers la ligne et
     -- Greensmith, collé derrière en diagonale, le percute à 28 km/h) : en course, l'abandon ne revient vers la ligne que si
     -- aucune voiture n'est à moins de K.exitRearGap m derrière en diagonale (entre K.exitRearLatMin et K.exitRearLatMax m de
     -- côté) ; sinon le décalage est tenu, au plus K.exitHoldMax s.
     local exitHeld=s.state=='OVT_OUT' and H.exitHold(e,s,row,now,profile)
     if exitHeld then desired=s.offset end
     if s.state=='OVT_OUT' and not exitHeld then desired=s.base; if abs(s.offset-M.reachable(s,a,p,g,s.base))<K.centerEpsilon then s.restUntil=now+p.overtakeRestTime; s.target=0; transition(e,s,'DRIVE','pass_end',now) end end
     if s.state=='OVT_IN' or s.state=='OVT_HOLD' then aggression=aggression*K.passAggression; caution=min(caution,max(K.slipCautionMin,caution*K.passCaution)) end
     if M.isMate(e,i,s.target) then aggression=aggression*K.mateAggression end -- 2.1.0 : attaque de son coéquipier, plus douce
     -- 2.0.9.1 : courbe rapide devant (H.passCorner) : jamais à côté d'elle, retour vers sa ligne (le dépassement reprend
     -- après la courbe) ; à côté d'elle : jamais de déplacement latéral, côté gardé, K.passCornerLift de niveau en moins.
     -- 2.1.0 (essais et qualifications à Spa du 17 décembre au soir, replay : attaquant déboîté dès 66 à 135 m derrière la
     -- voiture qui lui cède, décalé de 3 à 4 m dans tous les virages, jusqu'à 40 km/h plus lent qu'elle, l'écart remonté
     -- à 100 m ; décision du pilote du même jour) : hors course, voiture qui lui cède (elle s'écarte, sa trajectoire est
     -- libre) à plus de K.pqPassLineGap m devant : l'attaquant reste sur sa ligne ; il ne déboîte qu'en s'approchant.
     if (K.pqPassLineGap or 0)>0 and profile~='C' and s.state~='OVT_OUT' and target and target.long>0 and target.gap>K.pqPassLineGap and not s.alongside then
      local ts=e.states[s.target]
      -- 2.2.0 (cas Tastakrad, qualifications : GT3 qui cède en gardant sa ligne, classe lente prévisible, et Hypercar
      -- qui garde aussi la sienne : l'une derrière l'autre) : pas quand la voiture qui cède tient sa ligne de classe.
      if ts and ts.followers and ts.followers[i] and (ts.state=='YIELD_IN' or ts.state=='YIELD_HOLD') and not (p.predictableSlowClass and ts.yieldClass) then
       desired=s.base; e.stats.pqPassLine=(e.stats.pqPassLine or 0)+dt
       if not s.pqLineNoted then s.pqLineNoted=true; U.log(e.log,now,'INFO',string.format('depassement: %s reste sur sa ligne, %s lui cede a %.0f m',a.name,frame.cars[s.target].name,target.gap),i) end
      end
     end
     -- 2.2.0 (cas Tastakrad : retours sur la ligne avant le banking derrière une GT3) : cible d'une classe nettement plus
     -- lente, pas de retour sur la ligne avant une courbe rapide.
     local ts=K.passCorner and s.state~='OVT_OUT' and (s.target or 0)>0 and e.states[s.target] or nil
     local clearTarget=ts~=nil and faster(p,s,ts) and Classes.bigGap(e.classes,s.class,ts.class)
     if clearTarget then s.passCornerOn=false; e.stats.classFreeCorner=(e.stats.classFreeCorner or 0)+dt end
     if K.passCorner and s.state~='OVT_OUT' and not clearTarget and H.passCorner(e,s,a,frame,now) then
      -- Relecture du 14 décembre : « à côté » = une voiture vraiment à sa hauteur (s.alongside), jamais le seul état
      -- OVT_HOLD (décalage atteint, encore derrière sa cible : c'était l'incident du 11 décembre, jamais rendu) ; voiture
      -- déjà sur sa ligne (attente dans le sillage) : ni ligne au journal ni compte.
      local beside=s.alongside==true
      local moved=beside or abs(s.offset-M.reachable(s,a,p,g,s.base))>=K.centerEpsilon
      if beside then level=level*(1-K.passCornerLift) else desired=s.base end
      if s.passCornerNew then
       s.passCornerNew=false
       if moved then e.stats.passCorner=(e.stats.passCorner or 0)+1 end
       if moved and now>=(s.passCornerLogAt or -math.huge) then
        s.passCornerLogAt=now+K.passCornerLog
        U.log(e.log,now,'INFO',string.format(beside and 'depassement: %s leve le pied a cote de sa cible avant une courbe rapide (%.0f km/h, virage a %.0f m)' or 'depassement: %s revient sur sa ligne avant une courbe rapide (%.0f km/h, virage a %.0f m)',a.name,a.kmh,s.passCornerDist),i)
       end
      end
     elseif s.state=='OVT_OUT' then s.passCornerOn=false end
    elseif s.state=='DEFEND' and s.towing then
     -- Beta 1.42 AERO : aspiration cassée, côté tenu jusqu'à la fin de la ligne droite ; retour à la ligne (conduite libre,
     -- jamais compté par le plafond) avant le freinage.
     desired=s.targetSide*min(K.towOffset,p.maxSideOffset)
     local ahead=m.bins>0 and m.run[Delta.bin(a.spline,m.bins)]*frame.length/m.bins or 0
     local req=e.flash.requests[i]
     if now>=s.defendUntil or s.alongside or s.yellow or e.incidents.neutral or e.incidents.red or a.brake>K.ruleBrake or req.untilTime>now or not back
      or not sideFree(row,s.targetSide) or a.corner<p.cornerMin or ahead<K.towReturnTime*a.speed
      or s.towPair>0 and (e.states[s.towPair].state=='OVT_IN' or e.states[s.towPair].state=='OVT_HOLD') then s.towing=false; transition(e,s,'DRIVE','tow_end',now) end
    elseif s.state=='DEFEND' then
     desired=s.targetSide*min(p.defenseMaxOffset,p.maxSideOffset); aggression=aggression*K.defenseAggression; caution=caution*K.defenseCaution
     -- Beta 1.60 (réglage passAid) : attaquant engagé : la défense s'arrête, la voiture tient sa ligne (ni levée ni frein).
     if heldBy>0 then transition(e,s,'DRIVE','held_line',now); desired=s.offset end
     -- 2.0.8-test2h7 (course du pilote du 6 décembre au soir) : vrai virage (rectitude sous K.defenseEndCorner) : défense
     -- rendue, décalage tenu à sa valeur puis ramené à la ligne (jamais tenu vers l'extérieur d'un virage rapide).
     if s.state=='DEFEND' and a.corner<K.defenseEndCorner then
      e.stats.defenceCornerEnd=(e.stats.defenceCornerEnd or 0)+1
      if now>=(s.defCornerLogAt or -math.huge) or (s.defCornerLogAt or 0)-now>K.coverLogGap then
       s.defCornerLogAt=now+K.coverLogGap
       U.log(e.log,now,'INFO',string.format('defense rendue en virage: %s reprend sa ligne (%s)',a.name,s.reason=='cover' and 'defense anticipee' or 'defense'),i)
      end
      transition(e,s,'DRIVE','defense_corner',now); desired=s.offset
     end
     local req=e.flash.requests[i]
     if now>=s.defendUntil or s.alongside or s.yellow or a.brake>K.ruleBrake or req.untilTime>now or not back or not sideFree(row,s.targetSide) then transition(e,s,'DRIVE','defense_end',now) end
    else
     s.base=userSide(s.persona.laneBias*(1-(s.top or 0)),g)
     if row.nearest>K.jitterRange and heldBy==0 then s.base=s.base+(math.sin(now/s.persona.jitterPeriod*math.pi*2+s.persona.phase)+0.5*math.sin(now/s.persona.jitterPeriod2*math.pi*2-s.persona.phase))/1.5*p.personalLineJitter*(1-(s.top or 0)) end
     -- Beta 1.42 AERO : dans l'air sale, la variation de ligne de l'IA (mêmes ondes, plus rapides) devient des
     -- micro-corrections ; jamais vers un côté occupé, bornée comme la ligne, jamais comptée comme changement de côté.
     if s.dirty>0 and not row.left and not row.right then
      local t=now*K.dirtyJitterRate
      s.base=s.base+(math.sin(t/s.persona.jitterPeriod*math.pi*2+s.persona.phase)+0.5*math.sin(t/s.persona.jitterPeriod2*math.pi*2-s.persona.phase))/1.5*s.dirty*max(K.dirtyJitterAmp,p.personalLineJitter*K.dirtyJitterGain)*(1-(s.top or 0))
     end
     s.base=s.base+(s.zone.lineOffset or 0)+(s.formOffset or 0) -- Beta 1.61 : ligne de la zone (src/zones.lua), file du tour de formation (src/antics.lua)
     local baseMax=(s.formWeave or s.formFiles) and K.formWeaveMax or K.baseMax -- Correctif 1.61 : zigzag du tour de formation (2.0.4 : et les deux files du départ lancé)
     s.base=U.clamp(s.base,-baseMax,baseMax); desired=s.base
     local defend=false
     -- Défense : jamais au freinage, quel que soit l'onglet Règles.
     local boost=s.urgency>0 and back and back.index~=frame.player and rival(e,s,a,back,p,frame) and 1+p.finalDefensePct/100*s.urgency or 1
     -- Beta 1.47 (Monza, 4 novembre : déport vers le joueur arrivé à gauche, +51 km/h, dans un virage à droite, sur un tour
     -- de sortie) : défense seulement contre un suiveur nettement d'un côté (au moins K.defenseLatMin m), pas beaucoup plus
     -- rapide (au plus K.defenseSaMax km/h, ou contact à K.defenseTTCMin s au moins), en vraie ligne droite avec de la
     -- ligne droite devant (carte des lignes droites, si apprise), jamais à hauteur, sur un tour de sortie, pendant la garde
     -- après les stands ni près de la jonction des stands.
     -- Beta 1.52 : jugée seulement en course, défense permise (avant, calculée dans tous les profils).
     -- 2.0.8-test2h7 : jamais au point d'inflexion d'un enchaînement (voiture droite une image) : au moins
     -- K.defenseStraightMin s de ligne droite (s.straightFor).
     local defendOk=heldBy==0 and profile=='C' and p.defenseEnabled and not firstLap and back~=nil and abs(back.lat)>=K.defenseLatMin and (back.sa<=K.defenseSaMax or back.ttc>=K.defenseTTCMin) and a.corner>=K.defenseCorner and (s.straightFor or 0)>=K.defenseStraightMin
      and not back.alongside and now>=(s.pitGuardUntil or 0) and not (e.strategy and e.strategy.cars[i] and e.strategy.cars[i].outLap)
      and not (a.pitDistance and a.pitDistance<K.pitZone)
     -- Affinage 1.64 q1 (Monza, 13-14 novembre : aucune « defense: » en douze courses ; demande d'un joueur : couvrir
     -- l'intérieur avant d'être rejoint) : défense anticipée, mêmes gardes que la défense sans l'écart latéral : suiveur
     -- aligné ou presque (K.coverLatMax m au plus), dans l'aspiration (K.coverGap m), plus rapide (K.coverSaMin km/h).
     local coverOk=K.coverEnabled and heldBy==0 and profile=='C' and p.defenseEnabled and not firstLap and back~=nil and abs(back.lat)<=K.coverLatMax
      and back.gap<=K.coverGap and back.sa>=K.coverSaMin and a.corner>=K.defenseCorner and (s.straightFor or 0)>=K.defenseStraightMin and not back.alongside and now>=(s.pitGuardUntil or 0)
      and not (e.strategy and e.strategy.cars[i] and e.strategy.cars[i].outLap) and not (a.pitDistance and a.pitDistance<K.pitZone)
     if defendOk and m.bins>0 and a.splineValid and frame.length>0 then
      -- Carte apprise devant (endroit suivant vu, carte calculée) : sinon, rien à juger.
      local b=Delta.bin(a.spline,m.bins); local nb=b%m.bins+1
      if p.towBreakEnabled and m.at>-math.huge and m.seen[nb]>=K.towMapSeen and m.run[b]*frame.length/m.bins<K.defenseRunTime*a.speed then defendOk=false end
     end
     local junction=e.merge and e.merge.spline or -1
     if defendOk and junction>=0 and frame.length>0 then local after=U.spline(a.spline-junction)*frame.length; if after>=-K.towMergeBefore and after<=K.towMergeAfter then defendOk=false; coverOk=false end end
     -- Beta 1.60 (lot 5, course du 11 novembre : « defense: Freddie Slater couvre … » alors qu'elle roulait à 81 km/h
     -- pour 171) : une voiture lente à contourner, en difficulté ou sous K.troubleRatio fois son allure ne défend jamais.
     if defendOk and (s.abnormal==true or e.incidents.cars[i] and e.incidents.cars[i].trouble or (s.freePace or 0)>0 and a.speed<s.freePace*K.troubleRatio) then defendOk=false; coverOk=false end
     if defendOk and not s.returning and not startPhase and not s.yellow and a.brake<=K.ruleBrake and s.lapseUntil<=now and profile=='C' and p.defenseEnabled and back and back.gap<p.defenseTriggerGap*boost and back.sa>0 and a.corner>=K.passCornerC and not s.alongside and now>=s.defendCooldown and directionBudget(s,now,p) and not s.defendUsed and e.flash.requests[i].untilTime<=now then
      local laps,upper=lapOrClass(e,s,a,frame.cars[back.index],back,p,profile)
      -- Beta 1.60 (réglage rearAwareness) : défense en un seul mouvement, tôt : jamais quand l'attaquant sera à hauteur
      -- dans l'horizon, est déjà décalé de K.defensePulledLat m ou a déjà déboîté (IA en dépassement). Une ligne par
      -- ligne droite.
      local late=false
      if p.rearAwareness then
       local os=e.states[back.index]
       late=max(0,back.gap)/(back.sa/3.6)<=Rear.horizon(s,p) or abs(back.lat)>=K.defensePulledLat or back.index~=frame.player and (os.state=='OVT_IN' or os.state=='OVT_HOLD')
       if late and laps==0 and not upper and not s.defendLate then
        s.defendLate=true; e.stats.defenceLate=(e.stats.defenceLate or 0)+1
        U.log(e.log,now,'INFO',string.format('defense non lancee: %s, %s deja decale ou trop pres',a.name,frame.cars[back.index].name),i)
       end
      end
      -- Beta 1.61 (classNuance) : voiture à un tour, plus rapide, qui se dédouble : ce n'est pas une lutte pour la
      -- place, aucune défense ; une ligne au plus toutes les K.nuanceLogGap s.
      local unlap=p.classNuance and laps==0 and H.lapsAhead(a,frame.cars[back.index],back,frame.length)>0
      if unlap and (now>=(s.unlapLogAt or -math.huge) or (s.unlapLogAt or 0)-now>K.nuanceLogGap) then
       s.unlapLogAt=now+K.nuanceLogGap; e.stats.unlap=(e.stats.unlap or 0)+1
       U.log(e.log,now,'INFO',string.format('retardataire: %s se dedouble de %s (%+.0f km/h), sans defense',frame.cars[back.index].name,a.name,back.sa),i)
      end
      -- 2.1.0 (coéquipiers) : jamais de défense contre son coéquipier ; une ligne par paire et par tour. Relecture du
      -- 14 décembre : comptée seulement là où une défense aurait été jugée (ni retardataire, ni tour d'écart, ni trop tard).
      local mate=M.isMate(e,i,back.index)
      local judged=not late and not unlap and laps==0 and not upper and (s.defendAttacker~=back.index or s.defendLap~=a.lap)
      if judged and mate then
       s.defendAttacker=back.index; s.defendLap=a.lap; e.stats.mateNoDefence=(e.stats.mateNoDefence or 0)+1
       U.log(e.log,now,'INFO',string.format('coequipiers: %s ne se defend pas contre %s',a.name,frame.cars[back.index].name),i)
      end
      if judged and not mate then
       s.defendAttacker=back.index; s.defendLap=a.lap
       local probability=min(1,(K.defenseChance+K.defenseAssert*s.persona.assertiveness)*boost)
       local side=back.lat>0 and -1 or 1
       if U.unit(g.seed,i,a.lap+back.index)<probability and sideFree(row,side) then
        s.targetSide=side; s.defendUntil=now+K.defenseTime; s.defendCooldown=now+p.defenseCooldown/boost; s.defendUsed=true; s.towing=false
        transition(e,s,'DEFEND','attacker',now); defend=true
        if now>=(s.defendLogAt or -math.huge) or (s.defendLogAt or 0)-now>K.defenseLogGap then
         s.defendLogAt=now+K.defenseLogGap
         U.log(e.log,now,'INFO',string.format('defense: %s couvre %s cote %s (%.0f m, ecart lateral %.1f m, %+.0f km/h, lacet %.3f rad/s)',a.name,frame.cars[back.index].name,side*g.offsetSign<0 and 'gauche' or 'droit',back.gap,abs(back.lat),back.sa,abs(a.yawRate or 0)),i) -- 2.0.5 d (relecture) : côté dit dans le repère du jeu
        end
       end
      end
     end
     -- Affinage 1.64 q1 : défense anticipée, un seul mouvement vers l'intérieur du virage au bout de la ligne droite, entre
     -- K.coverAheadMin et K.coverAheadMax m avant le freinage (carte des lignes droites apprise), tenu jusqu'au freinage
     -- (au plus K.coverTimeMax s) ; une décision par attaquant et par tour ; jamais contre une voiture qui se dédouble ou
     -- d'une autre classe, jamais au freinage, à hauteur, sous jaune ou neutralisation, ni vers un côté occupé.
     if not defend and coverOk and not s.returning and not startPhase and not s.yellow and not e.incidents.neutral and not e.incidents.red
      and a.brake<=K.ruleBrake and s.lapseUntil<=now and a.corner>=K.passCornerC and not s.alongside and now>=s.defendCooldown and directionBudget(s,now,p)
      and not s.defendUsed and e.flash.requests[i].untilTime<=now and (s.coverAttacker~=back.index or s.coverLap~=a.lap)
      and m.bins>0 and m.at>-math.huge and a.splineValid and frame.length>0 then
      local b=Delta.bin(a.spline,m.bins)
      -- 2.0.2 g (course du 15 novembre : « dans la bande 0 » sur 39 candidats) : distance au prochain point de freinage
      -- appris (FirstLap.nextPoint, comme le déboîtement et la recherche de l'aspiration), la carte des lignes droites
      -- (morcelée par les levers de pied en file) seulement à défaut.
      local ahead=FirstLap.nextPoint(e.fl,a,frame.length) -- cover
      if not (ahead<math.huge) then ahead=m.seen[b]>=K.towMapSeen and m.run[b]*frame.length/m.bins or -1 end
      -- 2.0.2 f : compteurs de la défense anticipée (bilan au journal toutes les K.coverDiagPeriod s), pour voir en jeu ce
      -- qui l'empêche (aucune « defense anticipee » dans les courses 2.0.2 du 15 novembre).
      local cd=coverDiag(e); cd.cand=cd.cand+1; if cd.at==-math.huge then cd.at=now+K.coverDiagPeriod end
      local inBand=ahead>=K.coverAheadMin and ahead<=K.coverAheadMax; if inBand then cd.band=cd.band+1 end
      if ahead>=K.coverAheadMin and ahead<=K.coverAheadMax then
       local laps,upper=lapOrClass(e,s,a,frame.cars[back.index],back,p,profile)
       local turn=laps==0 and not upper and not M.isMate(e,i,back.index) and H.lapsAhead(a,frame.cars[back.index],back,frame.length)<=0 and Snapshot.turnAhead((a.spline+ahead/frame.length)%1,frame.length) or 0
       if turn==0 then cd.turn0=cd.turn0+1 end
       if turn~=0 then
        s.coverAttacker=back.index; s.coverLap=a.lap
        local side=turn>0 and -1 or 1
        local probability=min(1,(K.coverChance+K.coverAssert*s.persona.assertiveness)*boost)
        local rolled=U.unit(g.seed,i,a.lap*K.coverSeed+back.index)<probability
        if not rolled then cd.roll=cd.roll+1 elseif not sideFree(row,side) then cd.side=cd.side+1 else cd.done=cd.done+1 end
        if rolled and sideFree(row,side) then
         s.targetSide=side; s.defendUntil=now+min(K.coverTimeMax,ahead/max(a.speed,1)); s.defendCooldown=now+p.defenseCooldown/boost; s.defendUsed=true; s.towing=false
         transition(e,s,'DEFEND','cover',now); defend=true
         e.stats.defenceCover=(e.stats.defenceCover or 0)+1
         if now>=(s.coverLogAt or -math.huge) or (s.coverLogAt or 0)-now>K.coverLogGap then
          s.coverLogAt=now+K.coverLogGap
          U.log(e.log,now,'INFO',string.format('defense anticipee: %s couvre l interieur devant %s (%.0f m avant le freinage)',a.name,frame.cars[back.index].name,ahead),i)
         end
        end
       end
      end
     end
     do local cd=coverDiag(e)
      if cd.cand>0 and cd.at>-math.huge and now>=cd.at then
       cd.at=now+K.coverDiagPeriod
       U.log(e.log,now,'INFO',string.format('defense anticipee, bilan: candidats %d, dans la bande %d, sens du virage inconnu %d, tirage refuse %d, cote occupe %d, couvertures %d',cd.cand,cd.band,cd.turn0,cd.roll,cd.side,cd.done),-1)
       cd.cand,cd.band,cd.turn0,cd.roll,cd.side,cd.done=0,0,0,0,0,0
      end
     end
     if not defend and H.towStart(e,s,a,back,row,p,profile,frame,now,startPhase or firstLap,braking,m,i,g) then defend=true end
     -- Affinage 1.62 : recherche de l'aspiration en ligne droite (H.slipSeek).
     if not defend and s.state=='DRIVE' then local sd=H.slipSeek(e,s,a,row,p,profile,frame,now,front,braking,ownBrake,startPhase or firstLap,i,g,m); if sd then desired=sd end
     elseif (s.seekFront or 0)~=0 then s.seekFront=0; s.seekAt=nil end
     -- Joueur écarté au-delà de la file de l'IA (il n'est alors pas « la voiture devant ») : cible de l'invitation.
     local front=front
     if frame.player>0 and (not front or front.index~=frame.player) then
      local invitee=P.find(row,frame.player)
      if invitee and invitee.long>0 and invitee.gap<=K.inviteGap and abs(invitee.lat)>=K.inviteLat and abs(invitee.lat)<=K.inviteLatMax
       and (not front or invitee.gap<front.gap) then front=invitee end
     end
     -- 2.0.2 h : voiture devant qu'il est permis de doubler sous jaune de zone (accidentee, hors piste, repartie).
     local yellowPass=front~=nil and yellowPassOk(e,s,frame,front.index,p,now)
     local yellowHeld=s.yellow and not yellowPass
     if s.yellow and yellowPass and front.gap<=K.raceSlowGap then
      s.yellowOkFor=front.index; s.yellowOkAt=now -- permission relue par src/penalties.lua (M.ai)
      if s.yellowPassFor~=front.index then
       s.yellowPassFor=front.index; e.stats.yellowPassIncident=(e.stats.yellowPassIncident or 0)+1
       U.log(e.log,now,'INFO',string.format('jaune: %s peut doubler %s, voiture en cause (%.0f m, %.0f km/h)',a.name,frame.cars[front.index].name,front.gap,frame.cars[front.index].kmh),i)
      end
     elseif s.yellowPassFor~=nil and (not front or front.index~=s.yellowPassFor) then s.yellowPassFor=nil end
     -- Beta 1.31 : terrain gagné sur la voiture de devant (mètres, mémoire de K.closeMemory s), suivi à chaque image,
     -- virages compris : une suite de virages ne le remet pas à zéro.
     if front and front.index==s.closeFront then s.closeMeters=s.closeMeters+(front.sa/3.6-s.closeMeters/K.closeMemory)*dt
     else s.closeFront=front and front.index or 0; s.closeMeters=0 end
     -- 2.0.7 (courses du pilote du 3 décembre, décision du pilote du 3 décembre) : en course, temps gagné sur la voiture de
     -- devant (même mémoire) : vitesse de l'IA contre celle de la voiture de devant quand elle est passée ici (src/perception.lua
     -- M.timeGap), soit la baisse de l'écart en temps vrai, au plus K.tgRateMax par seconde ; inconnu depuis le début de la
     -- paire : règle d'avant (terrain gagné seul) ; inconnu un instant : gain gardé.
     if K.raceTimeClose and profile=='C' then
      local b=front and frame.cars[front.index]
      local tg,vb=nil,nil
      if b and a.splineValid and b.splineValid and frame.length>0 then tg,vb=P.timeGap(e.perception,front.index,U.spline(b.spline-a.spline)*frame.length,now) end
      if not (front and front.index==s.closeTgFor) then s.closeTime=tg and 0 or nil
      elseif tg and vb>K.tgSpeedMin then s.closeTime=(s.closeTime or 0)+(U.clamp(a.speed/vb-1,-K.tgRateMax,K.tgRateMax)-(s.closeTime or 0)/K.closeMemory)*dt
      elseif tg and s.closeTime==nil then s.closeTime=0 end
      s.closeTgFor=front and front.index or 0
     end
     -- Beta 1.41 : derrière une IA anormalement lente, dépassement permis dès K.slowPassRatio fois sa vitesse (à 30 km/h
     -- derrière elle, K.speedMinPass n'était jamais atteinte).
     -- Beta 1.44 (essais du 4 novembre, Nordschleife) : hors course, joueur nettement plus lent que l'IA ici (il ralentit
     -- pour se faire doubler) : dépassement permis au pas (zone morte sous K.speedMinPass) et courtoisie levée.
     local slowPlayer=front~=nil and profile~='C' and front.index==frame.player and H.playerSlow(e,s,frame.cars[front.index],a,p)
     -- Affinage 2.0.1 (week-end de Monza : le pilote en tête ralentit et s'écarte pour se faire doubler, aucune IA ne passe,
     -- elles finissent dans lui) : en course aussi, premier tour compris (hors départ), joueur juste devant nettement plus lent
     -- que l'allure libre de l'IA ici (H.playerSlow) et écarté d'au moins K.inviteLat m ou plus lent de K.raceSlowPlayerSa
     -- km/h : voiture lente à doubler à la première occasion sûre (pas au freinage), du côté qu'il libère.
     -- Affinage 2.0.2 (le pilote : « en course, dès qu'un pilote peut en doubler un autre, il doit le faire » ; une voiture qui
     -- ralentit et s'écarte, IA comprise) : K.raceSlowAny : même règle pour toute voiture juste devant (jamais la voiture de
     -- sécurité), nettement plus lente que l'allure libre de l'IA ici et écartée ou plus lente de K.raceSlowPlayerSa km/h.
     local raceSlowPlayer=K.raceSlowPlayer==true and profile=='C' and not startPhase and front~=nil
      and (front.index==frame.player or K.raceSlowAny==true and not frame.cars[front.index].safetyCar and not frame.cars[front.index].pit
       and (not firstLap or abs(front.lat)>=K.inviteLat)
       -- 2.0.2 g (course du 15 novembre, 15 h 17 : Vilenius, un tour de retard, redouble Koch qui vient de le prendre d'un tour,
       -- puis lui cède sous drapeau bleu, six fois de suite) : jamais contre une IA qui a un tour d'avance ou plus.
       and not (K.raceSlowNoUnlap and leadLaps(frame.cars[front.index],a)>=1)
       -- 2.0.8-test2h5 : jamais contre une IA rejointe en moins de K.raceSlowMinTtc s (choc déjà en cours).
       and not (front.ttc<K.raceSlowMinTtc)) and front.gap>=0
      and front.gap<=K.raceSlowGap and not yellowHeld and H.playerSlow(e,s,frame.cars[front.index],a,p) and (abs(front.lat)>=K.inviteLat or front.sa>=K.raceSlowPlayerSa)
     if raceSlowPlayer then slowPlayer=true end
     -- Beta 1.59 : hors course, la file derrière une voiture lente compte aussi (voitures 2 à n de la file) ; derrière
     -- elle, le freinage d'AC pour garder l'écart ne retient plus le dépassement en ligne droite (radar inchangé).
     local slowAhead=front and (e.states[front.index].abnormal==true or slowPlayer or profile~='C' and queueSlow(e,frame,front))
     -- Beta 1.59 (journée circuit du 10 novembre : le pilote se range à gauche, l'IA derrière freine derrière lui au lieu
     -- de passer, aucune invitation notée) : hors course, joueur juste devant nettement écarté de la trajectoire en ligne
     -- droite (géométrie de l'invitation) : le freinage d'AC pour garder l'écart ne retient plus le dépassement.
     local playerAside=profile~='C' and front~=nil and front.index==frame.player and front.gap>=0 and front.gap<=K.inviteGap
      and abs(front.lat)>=K.inviteLat and H.inviteGeometry(profile,a,frame.cars[front.index],front)
     -- Relecture 1.59 : seulement si la voiture de devant cause ce freinage (proche, pas en train de s'éloigner) et loin
     -- d'un point de freinage appris.
     local passCorner=M.straightRulesOf(profile) and K.passCornerC or p.cornerMin
     -- Affinage 1.63 (lot 3) : en course, sortie de virage (pas de frein, pied dedans, ce n'est pas le premier tour) :
     -- l'attaque peut s'armer dès K.passCornerExitC ; jamais au freinage ni en entrée de virage.
     -- Relecture 1.63 (S4) : vraie sortie de virage seulement, courbure qui diminue (a.corner en hausse sur K.passExitWindow s),
     -- jamais en pleine courbe rapide prise à fond.
     if now-(s.exitCAt or -1e9)>=K.passExitWindow or now<(s.exitCAt or 0) then s.exitRise=s.exitC~=nil and a.corner>s.exitC+K.passExitRise; s.exitC=a.corner; s.exitCAt=now end
     if profile=='C' and (s.flW or 0)==0 and not braking and ownBrake<=K.ruleBrake and (a.gas or 0)>=K.passExitGas and a.corner>=K.passCornerExitC and s.exitRise then passCorner=min(passCorner,K.passCornerExitC) end
     local slowFree=(slowAhead or playerAside) and (profile~='C' or raceSlowPlayer) and a.corner>=passCorner and front.gap<K.followRange and front.sa>=0
      and FirstLap.nextPoint(e.fl,a,frame.length)>max(a.speed,K.firstLapSpeedMin)*K.firstLapAnticipate
     -- Premier tour 1.63 (« s'il y a de la place, ils doivent se doubler, même au premier virage ; une voiture ralentit,
     -- celle de derrière doit déboîter au lieu de ralentir ») : en course entre IA, (1) attaque au freinage (intérieur ou
     -- extérieur) sur une cible à moins de K.diveGap m, avant le braquage (virage au-dessus de K.diveCorner), plus rapide
     -- d'au moins K.diveSa km/h ; (2) voiture devant qui ralentit (K.raceSlowSa km/h de rapprochement, à moins de
     -- K.raceSlowGap m) : le freinage d'AC pour la suivre ne retient plus le dépassement. Côté libre et couloir vérifiés
     -- ensuite comme toujours ; la priorité au virage (nez devant) décide toujours au braquage.
     local raceAttack=profile=='C' and front~=nil and front.index~=frame.player and front.gap>=0 and not yellowHeld
     -- Affinage 1.63 w2 (Monza, pilote : « très souvent on double en entrée de virage, surtout au freinage » ; 243 refus
     -- « virage ou freinage ») : en course hors premier tour, attaque au freinage dès que l'attaquant est à K.diveGapRace m
     -- au plus et que la cible ne s'éloigne pas (K.diveSaRace km/h) ; côté libre, couloir et priorité au virage décident ensuite.
     local dive=raceAttack and front.gap<=K.diveGap and a.corner>=K.diveCorner and front.sa>=K.diveSa
      or raceAttack and not firstLap and K.diveGapRace~=nil and (braking or ownBrake>K.ruleBrake) and front.gap<=K.diveGapRace and a.corner>=K.diveCorner and front.sa>=K.diveSaRace
     local raceSlow=raceAttack and front.gap<=K.raceSlowGap and front.sa>=K.raceSlowSa and a.corner>=passCorner
     if dive or raceSlow then slowFree=true end
     s.heldJudged=now
     local minPass=slowAhead and min(K.speedMinPass,K.slowPassRatio*frame.cars[front.index].kmh) or K.speedMinPass
     local canPass=not s.returning and not startPhase and not yellowHeld and (not braking or slowFree) and now>=(s.cornerGiveUntil or 0) and s.lapseUntil<=now and p.overtakeEnabled and front and front.gap>=0 and now>=s.restUntil and directionBudget(s,now,p) and not s.zone.noOvertake and not s.zone.passWait and not s.hotspot and not s.alongside
      and a.kmh>=minPass and (a.corner>=passCorner or dive) and (ownBrake<K.passBrakeMax or dive or raceSlow or raceSlowPlayer and slowFree)
     -- Beta 1.62 (qualifications, accord tacite de fin de tour) : deux voitures qui préparent leur tour (aucune lancée)
     -- ne se doublent pas dans les K.lapEndMeters derniers mètres avant la ligne ; un épisode compté une fois.
     -- Relecture 1.62 (S7) : seulement entre deux voitures en tour de sortie ; jamais derrière une voiture qui refroidit,
     -- rentre, est lente ou anormale.
     local qc=e.quali and e.quali.cars
     local lapEnd=canPass and profile=='Q' and e.quali and e.quali.active and not e.quali.push[i] and not e.quali.push[front.index]
      and qc and qc[i] and qc[i].out and qc[front.index] and qc[front.index].out and not qc[front.index].cool and not slowAhead
      and a.splineValid and (1-a.spline)*frame.length<K.lapEndMeters
     if lapEnd then canPass=false; if not s.lapEndHeld then s.lapEndHeld=true; e.stats.lapEndHold=(e.stats.lapEndHold or 0)+1 end else s.lapEndHeld=false end
     -- Beta 1.61 (classNuance) : trêve, tour tout juste pris, dédoublement hors ligne droite, classe lente au freinage.
     if canPass and p.classNuance and not passStates[s.state] and M.nuanceGate(e,s,a,front,p,profile,frame,now,i) then canPass=false; refused(e,s,front.index,'nuanceHold') end
     -- Lot 5 : voiture rattrapée à portée et dépassement interdit par l'état de la voiture : raison comptée.
     if not canPass and p.overtakeEnabled and front and front.gap>=0 and front.gap<=p.overtakeDetectAhead and front.sa>=p.overtakeAheadMargin and not passStates[s.state] and not defend and not s.returning then
      refused(e,s,front.index,yellowHeld and 'flag' or startPhase and 'start' or (s.zone.noOvertake or s.hotspot) and 'zone' or not directionBudget(s,now,p) and 'budget'
       or (braking and not slowFree or ownBrake>=K.passBrakeMax or a.corner<passCorner) and 'corner' or 'other')
     end
     if not canPass then s.heldSub=(braking and not slowFree or ownBrake>=K.passBrakeMax or a.corner<passCorner) and 'corner' or now<s.restUntil and 'rest' or 'other'; s.heldSubAt=now end -- src/heldwatch.lua
     -- Beta 1.30 : joueur écarté juste devant (invitation) sans dépassement engagé au bout de K.inviteReport s : la raison
     -- au journal, une fois par épisode.
     local inviting=front and front.index==frame.player and front.long>0 and front.gap<=K.inviteGap and abs(front.lat)>=K.inviteLat and abs(front.lat)<=K.inviteLatMax
     if inviting and not passStates[s.state] and not defend then
      s.inviteWait=s.inviteWait+dt
      if s.inviteWait>=K.inviteReport and not s.inviteLogged then
       s.inviteLogged=true
       local why=yellowHeld and 'drapeau jaune' or startPhase and 'depart' or s.returning and 'retour a la ligne' or (braking or ownBrake>=K.passBrakeMax) and 'freinage'
        or a.corner<passCorner and 'virage' or now<s.restUntil and 'repos apres manoeuvre' or not directionBudget(s,now,p) and 'plafond anti-zigzag'
        or s.alongside and 'voiture a cote' or a.kmh<minPass and 'trop lent' or not p.overtakeEnabled and 'depassements coupes' or s.zone.noOvertake and 'zone sans depassement' or s.zone.passWait and 'zone d attaque attendue' or s.hotspot and 'point difficile'
        or s.lapseUntil>now and 'inattention' or front.sa<=-K.inviteSa and 'joueur plus rapide'
        or not M.straightRulesOf(profile) and abs(a.yawRate)*a.speed>K.inviteLatAccel and 'virage' or 'conditions de passage'
       U.log(e.log,now,'INFO',string.format('invitation du joueur non suivie: %s derriere a %.0f m (ecart lateral %.1f m, %+.0f km/h, lacet IA %.3f, joueur %.3f rad/s) : %s',
        a.name,front.gap,abs(front.lat),front.sa,abs(a.yawRate),abs(frame.cars[front.index].yawRate),why),i)
      end
     else s.inviteWait=0; s.inviteLogged=false end
     -- Premier tour 1.63 : attaques ouvertes par les deux nouvelles règles, comptées une fois par cible (résumé de la minute).
     if canPass and (dive or raceSlow) and s.viaFor~=front.index then s.viaFor=front.index; local key=dive and 'diveOpen' or 'slowOpen'; e.stats[key]=(e.stats[key] or 0)+1 end
     if canPass and not defend then
      local other=frame.cars[front.index]; local margin=p.overtakeAheadMargin*U.lerp(K.assertMin,K.assertMax,s.persona.assertiveness)*U.lerp(K.gapMarginMin,1,front.gap/K.passMarginRange)
      if faster(p,s,e.states[front.index]) then margin=margin*K.classMargin end
      margin=margin*(s.zone.passMargin or 1) -- Beta 1.61 : zone d'attaque (src/zones.lua), champ absent : neutre
      local slowClass=faster(p,e.states[front.index],s)
      local lapped=not C.solo(profile) and Classes.laps(a,other,front,frame.length)>0
      if p.classNuance and lapped and profile=='C' then margin=margin*K.unlapMargin end -- Beta 1.61 : dédoublement, marge plus large
      local leaderRow=e.perception.rows[front.index]; local ahead=leaderRow and leaderRow.front>0 and leaderRow.neighbors[leaderRow.front]
      local fight=lapped and ahead and other.speed>0 and ahead.gap/other.speed<K.fightTime and abs(ahead.sa)<K.fightSpeed or false
      local advantage=profile=='C' and K.passAdvantageC or K.passAdvantageJ
      local closing=front.gap<=p.overtakeDetectAhead and front.sa>=margin and front.ttc<=p.overtakeHorizon
      -- 2.0.7 (K.raceTimeStart, décision du pilote du 3 décembre : attaques lancées quand la cible freinait déjà, 30 m
      -- derrière, l'attaquant freinant dans les 3 s) : en course, hors premier tour, départ en ligne droite sur le seul gain
      -- en temps (K.raceTimeCloseMin m à sa vitesse), sans recul en ce moment, cible qui ne freine pas ; compté comme un
      -- rapprochement (mêmes exigences ensuite : avance, place, couloir, terrain gagné, plus loin la ligne droite restante).
      if not closing and K.raceTimeStart and profile=='C' and not firstLap and s.closeTime~=nil and front.gap<=p.overtakeDetectAhead
       and s.closeTime*a.speed>=K.raceTimeCloseMin and front.sa>=K.raceStartSaMin and (other.brake or 0)<K.ruleBrake then closing=true end
      local trigger=closing
      local stuck=s.stuck>=p.stuckTime*s.persona.patience
      local otherState=e.states[front.index]
      -- Beta 1.41 : cible anormalement lente (dégâts) : dépassement sans rapprochement exigé (suivie à sa vitesse, l'IA
      -- ne gagnait jamais de terrain), avance et couloir jugés sur l'allure libre ; jamais ignorée.
      local slowTarget=(otherState.abnormal==true or profile~='C' and queueSlow(e,frame,front)) and front.gap<=p.overtakeDetectAhead
      -- 2.2.0 (consigne du pilote du 22 décembre : « quand elles ont possibilité de passer, elles doivent toujours passer […] sauf la
      -- sécurité entre coéquipiers » ; mesuré au replay : 5 à 9 s collées derrière une voiture plus lente, 5 à 9 m libres à côté,
      -- AC tenant les deux à la même vitesse) : en course, IA retenue sous son allure libre depuis K.heldPassTime s, voiture de
      -- devant plus lente que cette allure de K.heldPassSa km/h, à K.heldPassGap m au plus, prochain freinage à K.heldPassLead s au
      -- moins : cible lente (aucun élan exigé), déboîtement direct ; place, côté, couloir et priorité au virage jugés comme avant.
      -- Coupé (K.heldPass=false) dans la nuit du 23 décembre : cinq emplois en cinq courses, aucun dépassement réussi (sortie sans élan,
      -- la cible repart) ; K.followOpenFree suffit (Monza : 3 s bloquées en ligne droite avec la place, sur toute la course).
      local heldUp=K.heldPass and (K.heldPass~='half' or i%2==0) and profile=='C' and not startPhase and front.gap<=K.heldPassGap and (s.freePace-other.speed)*3.6>=K.heldPassSa and s.stuck>=K.heldPassTime
       and not other.safetyCar and not other.pit and (other.brake or 0)<K.ruleBrake and ownBrake<=K.ruleBrake and not M.isMate(e,i,front.index)
       and M.gate(e,s,a,frame,now,i)>=max(a.speed,K.firstLapSpeedMin)*K.heldPassLead or false
      if heldUp then slowTarget=true end
      -- 2.2.0 (consigne du pilote du même jour : « à chaque opportunité, dans l'aspiration de la voiture de devant, et déboîter au dernier
      -- moment ») : en vraie ligne droite, l'attaque se prépare dans le sillage (OVT_ARM, déboîtement tardif, comme les autres) ;
      -- déboîtement direct seulement là où l'aspiration n'agit pas : sortie de virage, trop lent, freinage trop proche.
      local heldDirect=heldUp and not (a.corner>=K.slipCorner and a.kmh>K.towPushSpeed and front.gap>=K.towPushMin and M.gate(e,s,a,frame,now,i)>=M.pushEnd(a)+K.heldWakeRoom*max(a.speed,1))
      -- Beta 1.41 : paire ignorée après un échec « cible plus rapide » ; vraie avance ici (allure libre).
      local ignored=front.index==s.passIgnore and now<s.passIgnoreUntil and not slowTarget and not (profile=='C' and leadLaps(a,other)>0)
       or front.index==s.lappedHold and now<(s.lappedHoldUntil or 0) and not slowTarget
      -- Beta 1.60 (même séance) : hors course, l'attente ne tient plus quand la cible est de nouveau nettement rattrapée
      -- (K.passReopenSa km/h de plus qu'elle, K.passReopenWait s au moins après l'échec) : la tentative est rejugée
      -- comme une autre (avance, couloir, plafonds) ; une ligne au plus toutes les K.passReopenWait s.
      -- Relecture : une seule réouverture par attente (s.passReopened, remis à zéro avec le compte des échecs) : la
      -- réouverture tient K.passReopenHold s (le temps de juger et d'engager la tentative), puis l'attente reprend ;
      -- la cible oublie aussi son refus de céder à cette voiture (sinon elle ne s'écarte pas pour la tentative).
      -- Beta 1.60 (lot 4, course du Red Bull Ring : cinq attentes de 180 s) : en course aussi, K.passReopenWaitRace s
      -- au moins après l'échec (les boucles des 1.47 et 1.54 tournaient à moins de 15 s d'intervalle).
      if ignored and s.passIgnoreAt~=nil and now-s.passIgnoreAt>=(profile=='C' and K.passReopenWaitRace or K.passReopenWait)
       and (s.passReopened==nil and front.sa>=K.passReopenSa or s.passReopened~=nil and now-s.passReopened<=K.passReopenHold) then
       ignored=false
       if s.passReopened==nil then
        s.passReopened=now; e.stats.passReopen=(e.stats.passReopen or 0)+1
        if otherState.yieldIgnore==i then otherState.yieldIgnore=0; otherState.yieldIgnoreUntil=0 end
        U.log(e.log,now,'INFO',string.format('depassement rejuge: %s -> %s (cible de nouveau rattrapee, %.0f m, %+.0f km/h)',a.name,frame.cars[front.index].name,front.gap,front.sa),i)
       end
      end
      local adv=realAdvantage(e,s,otherState,a,p)
      -- Beta 1.41 : retenue seulement derrière une cible qui ne s'éloigne pas (au plus K.cessionSaMin km/h, K.retainLossMax m
      -- perdus) et pas plus rapide ici en allure libre (inconnue : permise).
      local stuckTrigger=front.gap<=max(K.stuckGapMin,K.stuckGapTime*a.speed) and stuck and not ignored and front.sa>=-K.cessionSaMin
       and s.closeMeters>-K.retainLossMax and adv~=false
      trigger=trigger or stuckTrigger
      -- Raison pour laquelle une IA retenue n'attaque pas (src/heldwatch.lua, journal seulement).
      s.heldSub=stuckTrigger and 'wait' or not stuck and 'stuckwait' or ignored and 'suspended' or adv==false and 'notfaster' or s.closeMeters<=-K.retainLossMax and 'losing' or front.sa<-K.cessionSaMin and 'leaving' or 'far'; s.heldSubAt=now
      local free=s.freePace
      trigger=trigger or slowTarget
      if raceSlowPlayer and s.slowPlayerFor~=front.index then s.slowPlayerFor=front.index; e.stats.slowPlayerPass=(e.stats.slowPlayerPass or 0)+1
       if front.index==frame.player then
        U.log(e.log,now,'INFO',string.format('joueur lent devant: %s va le doubler (%.0f m, %+.0f km/h, ecart lateral %.1f m)',a.name,front.gap,front.sa,abs(front.lat)),i)
       else
        e.stats.slowCarPass=(e.stats.slowCarPass or 0)+1
        U.log(e.log,now,'INFO',string.format('voiture lente devant: %s va doubler %s (%.0f m, %+.0f km/h, ecart lateral %.1f m)',a.name,frame.cars[front.index].name,front.gap,front.sa,abs(front.lat)),i)
       end
      elseif not raceSlowPlayer and s.slowPlayerFor~=nil and (not front or s.slowPlayerFor~=front.index) then s.slowPlayerFor=nil end
      -- Affinage 1.63 w2 : attaque au freinage en course (hors premier tour) : à K.diveGapRace m au plus, cible qui ne s'éloigne
      -- pas : déclenchée sans rapprochement exigé (au freinage, deux voitures égales freinent pareil).
      local diveGo=dive and profile=='C' and not firstLap and K.diveGapRace~=nil and front.gap<=K.diveGapRace and front.sa>=K.diveSaRace and not ignored or false
      s.classLane=H.craft.opening(e,s,a,front,other,otherState,now,firstLap)
      if s.classLane and Nuance.brakeSoon(e,a,frame.length,K.classNoDiveTime) then s.classLane=false end
      trigger=trigger or diveGo or s.classLane
      local potential=max(front.sa,(stuck or slowTarget) and (free-a.speed)*3.6 or 0)
      if s.classLane or slowTarget and p.tourist and front.sa>=0 and (a.brake or 0)<K.ruleBrake then potential=max(potential,advantage) end
      -- Invitation à passer, course comprise : le joueur juste devant, les deux voitures en ligne droite, s'écarte nettement
      -- de la trajectoire de l'IA qui le suit sans doubler lui-même, ou l'IA de devant lui cède la place. Aucune avance de
      -- vitesse exigée (l'IA native se cale sur la voiture de devant), dépassement direct du côté libéré.
      -- Beta 1.41 : une cession lance le dépassement si l'IA qui cède ne s'éloigne pas (au plus K.cessionSaMin km/h) et, cession
      -- ordinaire, si l'IA est vraiment plus rapide ici (allure libre ; inconnue : avance du moment) ; drapeau bleu et
      -- classe : l'écart de vitesse seul. L'invitation du joueur reste sans condition de vitesse.
      -- Beta 1.59 (journée circuit du 10 novembre : 70 cessions, 2 abouties, les suiveurs au même rythme n'attaquaient pas) :
      -- hors course, toute cession qui aurait été accordée à cette IA (H.yieldRefused) est attaquée.
      -- Relecture 1.62 (boucle 1.54 rouverte en journée circuit multi-classes) : une paire en attente n'est plus rouverte par
      -- une cession de classe (classes déduites de l'allure) : seulement par un vrai drapeau bleu (tour) ou un tour lancé.
      local yieldingToMe=(otherState.state=='YIELD_IN' or otherState.state=='YIELD_HOLD') and otherState.target==i and (not ignored or otherState.yieldBlue and not otherState.yieldClass) and front.sa>=-K.cessionSaMin
       and (otherState.yieldBlue or profile~='C' and not H.yieldRefused(e,s,otherState,a,p,profile) or adv==true or adv==nil and front.sa>=advantage)
      local invited=yieldingToMe or front.index==frame.player and abs(front.lat)>=K.inviteLat and front.gap<=K.inviteGap and front.sa>-K.inviteSa
       and H.inviteGeometry(profile,a,other,front) and not M.busyOf(frame,front.index,i)
      s.invited=invited and s.invited+dt or 0
      -- Beta 1.60 (lot 3, passage franc) : cible qui lui cède et déjà sortie de la trajectoire : aucun délai.
      local frank=yieldingToMe and frankYield(e,frame,i,front.index,profile,g,front)
      if frank then s.invited=max(s.invited,K.inviteTime) end
      invited=s.invited>=K.inviteTime
      trigger=trigger or invited
      if trigger and p.tourist and not H.craft.touristLane(e,s,a,front,other,otherState) then
       trigger=false; s.passConfirm=0
      end
      -- Beta 1.47 (boucles : jusqu'à 13 tentatives par paire en 10 min) : paire ignorée après un échec « cible plus rapide »,
      -- plus de dépassement sur simple rapprochement sans vraie avance ici (la retenue et la cession l'étaient déjà).
      -- Beta 1.54 : dès K.passIgnoreStrict échecs sur cette cible, l'avance apprise ne suffit plus (elle s'était trompée).
      if ignored and (adv~=true or s.passIgnoreCount>=K.passIgnoreStrict) and not (stuckTrigger or slowTarget or invited) then if trigger then refused(e,s,front.index,'suspended') end; trigger=false end
      -- Beta 1.51 (qualifications) : IA pas lancée (tour de sortie, refroidissement) : jamais à l'attaque d'une voiture
      -- lancée devant elle, sauf invitation ou voiture anormalement lente.
      -- Beta 1.52 : refus compté une fois par cible, seulement quand un dépassement aurait été tenté (avance suffisante,
      -- ni classe plus lente ni bagarre devant) ; oublié dès que la garde ne s'applique plus.
      local qualiHold=qualiGuard(e,i,front.index) and not slowTarget and not invited
      if not qualiHold then s.qualiHeldFor=nil end
      if trigger and qualiHold then
       trigger=false
       if potential>=advantage and not slowClass and not fight and s.qualiHeldFor~=front.index then s.qualiHeldFor=front.index; e.stats.qualiNoPass=(e.stats.qualiNoPass or 0)+1 end
      end
      -- Beta 1.29 : hors course, pas de riposte sur le joueur qui vient de la doubler, sauf s'il ralentit nettement.
      if passedByPlayer and front.index==frame.player and not invited and front.sa<K.courtesyPassSa and not slowPlayer then trigger=false end
      if trigger and not (potential>=advantage or invited or diveGo) then refused(e,s,front.index,'advantage') end
      if trigger and (potential>=advantage or invited or diveGo) and not slowClass and not fight then
       if s.passCandidate~=front.index then s.passCandidate=front.index; s.passConfirm=0 end
       -- Beta 1.31 (journaux du 2 novembre : 12 tentatives sur 14 abandonnées, la cible repartant plus vite) : engagé sur
       -- un seul rapprochement, le dépassement attend que l'IA ait vraiment gagné K.passCloseMin m sur la cible (terrain
       -- gagné suivi en continu) ; un écart de vitesse passager (sortie de virage, freinage plus tôt) ne suffit plus.
       local closingOnly=closing and not stuckTrigger and not invited and not slowTarget and not s.classLane
       s.passConfirm=s.passConfirm+dt; s.passLost=0
       -- Relecture 1.62 (M2) : cible qui garde sa ligne (« line ») : son décalage ne dit rien du côté ; côté choisi par
       -- passSide (place au-delà d'elle) et contrôle de place maintenu.
       local lineTarget=yieldingToMe and otherState.yieldLine==true
       local side=invited and not lineTarget and (front.lat>0 and 1 or -1) or passSide(p,profile,s,front,row,other,g,a,H.insideSide(e,s,a,front,frame,p,profile,g,now))
       -- Beta 1.41 : cible anormalement lente (zone morte) : écart de vitesse du dépassement = allure libre moins la
       -- vitesse de la cible (suivie à sa vitesse, l'écart du moment, nul, exigeait le couloir le plus long) ; ailleurs,
       -- l'écart du moment, comme avant (relecture).
       local closingSpeed=max(a.speed-other.speed,slowTarget and free-other.speed or 0,K.corridorSpeedMin)
       local req=U.clamp((front.gap+a.length+other.length+2*p.overtakeClearMargin)*a.speed/closingSpeed,K.corridorMin,K.corridorMax)
       -- Beta 1.61 (classNuance) : classe rapide derrière un amateur (style, Beta 1.60) : couloir libre exigé plus long.
       if p.classNuance and faster(p,s,otherState) and (otherState.persona.style or 0)>=K.classAmStyle then req=min(K.corridorMax*K.classAmCorridor,req*K.classAmCorridor) end
       if p.overtakeSide=='auto' and yieldStates[otherState.state] and not otherState.yieldLine and sideFree(row,-otherState.targetSide) then side=-otherState.targetSide end
       -- Beta 1.60 (lot 3) : cible qui lui cède : toujours du côté opposé à celui où elle s'écarte (avant : chacune
       -- choisissait « le côté qui a de la place », parfois le même).
       -- Le côté de dépassement réglé est une préférence (comme le côté de cession) : jamais du côté où la cible s'écarte.
       if (frank or yieldingToMe) and not otherState.yieldLine and sideFree(row,-otherState.targetSide) then side=-otherState.targetSide end
       -- 2.0.9.1 : côté tenu (M.heldSide), jamais contre le côté libéré par la cible ni contre une cible qui lui cède.
       if not invited and not frank and not yieldingToMe and abs(front.lat)<K.inviteLat then side=M.heldSide(s,a,row,p,g,side,nil,now,front) end

       if p.tourist then side=fixedSide('left',1,g) end
       -- Beta 1.60 (relecture) : la place se juge sur le côté réellement pris (avant : sur le meilleur côté, alors que
       -- hors course le côté est l'opposé du côté de cession réglé, souvent le bord de la piste). Côté sans
       -- K.passMinRoom m alors que l'autre en a et est libre : l'autre côté ; aucun côté : pas de tentative. Jamais
       -- pour l'invitation du joueur (son côté libéré) ni une voiture lente ; largeurs inconnues : rien ne change.
       local roomOk=true
       if not invited or lineTarget or p.tourist then
        local here,there=sideRoom(s,a,p,g,side),sideRoom(s,a,p,g,-side)
        if here~=nil then
         local need=K.passMinRoom/(yieldingToMe and 2 or 1)
         -- Lot 5 : aucun côté n'a la place maintenant : le côté qui l'aura 2 s plus loin (la trajectoire traverse la
         -- piste), s'il est libre et si la ligne droite laisse le temps d'arriver à hauteur (prochain point de freinage
         -- appris ; Monaco : jamais de tentative sans issue). Sinon la règle d'avant.
         if here<need and there<need then
          local sh,st=M.roomSoon(s,a,p,side*g.offsetSign>0),M.roomSoon(s,a,p,-side*g.offsetSign>0)
          local pick=sh>=need and side or st>=need and sideFree(row,-side) and not (yieldStates[otherState.state] and not otherState.yieldLine and otherState.targetSide==-side) and -side or 0
          -- Finition 1.61 (relecture) : aucun point de freinage connu : la garde de ligne droite ne peut pas juger ;
          -- règle d'avant (pas de départ du côté qui s'ouvre).
          local np=FirstLap.nextPoint(e.fl,a,frame.length)
          if pick~=0 and np<math.huge then
           if np/max(a.speed,1)>=(front.gap+a.length)/closingSpeed*K.passSoonShare then
            side=pick; here=need; there=0
            if s.soonRoomFor~=front.index then s.soonRoomFor=front.index; e.stats.passSoonRoom=(e.stats.passSoonRoom or 0)+1 end
           else refused(e,s,front.index,'short') end
          end
         end
         if here<need and there>=need and sideFree(row,-side) and not (yieldStates[otherState.state] and not otherState.yieldLine and otherState.targetSide==-side) then side=-side; here=there; refused(e,s,front.index,'sideRoom') end
         if here<need and (not slowTarget or heldUp or p.tourist) then
          roomOk=false; refused(e,s,front.index,'room')
          if s.noRoomFor~=front.index then s.noRoomFor=front.index; e.stats.passNoRoom=(e.stats.passNoRoom or 0)+1 end
         end
        end
       end
       -- Passage franc : la cible a libéré la trajectoire, aucun décalage n'est exigé de l'attaquant.
       if not p.tourist and not lineTarget and (frank or yieldingToMe and side==-otherState.targetSide) then roomOk=true end
       if p.tourist and (side*g.offsetSign>=0 or front.lat*side< -K.nearLine or (sideRoom(s,a,p,g,side) or 0)<K.passMinRoom) then roomOk=false end
       -- 2.0.5 d (relecture) : cession « line » : la cible reste sur la trajectoire, le passage est permis des deux côtés.
       local yieldingSame=yieldStates[otherState.state] and not otherState.yieldLine and otherState.targetSide==side
       -- Beta 1.47 : premier tour attentif : dépassement seulement en vraie ligne droite, hors freinage (le sien, celui de
       -- la cible, ou un point de freinage proche), avec une vraie avance et un couloir plus long ; invitation permise.
       local flHeld=firstLap and not invited and not raceSlowPlayer and H.firstLapHeld(s,a,other,otherState,ownBrake,potential,advantage)
       if firstLap then req=req*K.firstLapCorridor end
       if flHeld and s.passConfirm>=p.confirmTime then refused(e,s,front.index,'firstlap') end
       if flHeld and s.passConfirm>=p.confirmTime and s.flPassHeldFor~=front.index then s.flPassHeldFor=front.index; e.stats.flPass=(e.stats.flPass or 0)+1 end
       -- Lot 5 : mêmes conditions qu'avant, dans le même ordre ; celle qui retient un départ confirmé est comptée.
       -- Affinage 1.63 (lot 3, « il ne faut pas qu'il hésite ») : en course, hors premier tour, cible à moins de K.pushTime s :
       -- confirmation courte (K.raceConfirmTime s) et terrain gagné exigé réduit (K.raceCloseShare).
       local eager=profile=='C' and front.index~=frame.player and front.gap<=max(a.speed,K.firstLapSpeedMin)*K.pushTime
       s.passGo=not flHeld and (frank or s.passConfirm>=(eager and min(p.confirmTime,K.raceConfirmTime) or p.confirmTime)) and roomOk
       if s.passGo and not (not closingOnly or s.closeMeters>=(ignored and K.passCloseMin*K.passIgnoreCloseMult or K.passCloseMin)*(eager and not ignored and K.raceCloseShare or 1)) then s.passGo=false; refused(e,s,front.index,'closing') end
       -- 2.0.7 : en course, l'attaque sur simple rapprochement exige aussi un vrai gain en temps (K.raceTimeCloseMin m à sa
       -- vitesse ; paire en attente : K.passIgnoreCloseMult fois plus) : l'écart en mètres qui fond au freinage ne suffit plus.
       if s.passGo and closingOnly and K.raceTimeClose and profile=='C' and s.closeTime~=nil and s.closeTime*a.speed<K.raceTimeCloseMin*(ignored and K.passIgnoreCloseMult or 1) then s.passGo=false; refused(e,s,front.index,'closing') end
       -- 2.0.7 (K.raceTimeStart) : en course, hors premier tour, une attaque sur rapprochement n'est plus lancée quand la cible
       -- freine, ni à moins de K.raceStartLead s du prochain point de freinage appris de l'IA (inconnu : permise) ;
       -- attaques au freinage jamais concernées.
       if s.passGo and closingOnly and not diveGo and K.raceTimeStart and profile=='C' and not firstLap then
        if (other.brake or 0)>=K.ruleBrake then s.passGo=false; refused(e,s,front.index,'targetBrake')
        else local np=FirstLap.nextPoint(e.fl,a,frame.length); if np<math.huge and np<K.raceStartLead*max(a.speed,1) then s.passGo=false; refused(e,s,front.index,'short') end end
       end
       -- 2.0.7-test5 (K.raceReach, courses du 4 décembre : à Spa, départs à 37 m avec 3 à 4 s de ligne droite et 8 à
       -- 10 km/h de plus, 35 tentatives sur 56 tenues 30 s à travers les virages ; décision du pilote du 4 décembre) : en
       -- course, hors premier tour, une attaque sur rapprochement exige aussi que la ligne droite jusqu'au prochain point de
       -- freinage appris laisse le temps d'arriver à hauteur (même garde que le côté qui s'ouvre) ; point inconnu : permise.
       if s.passGo and closingOnly and not diveGo and K.raceReach and profile=='C' and not firstLap then
        local np=FirstLap.nextPoint(e.fl,a,frame.length)
        if np<math.huge and np/max(a.speed,1)<(front.gap+a.length)/closingSpeed*K.passSoonShare then s.passGo=false; refused(e,s,front.index,'short') end
       end
       if s.passGo and not (sideFree(row,side) and not yieldingSame) then s.passGo=false; refused(e,s,front.index,'side') end
       if s.passGo and not P.corridor(frame.cars,frame.count,i,side,req,front.index,g.occLatMax,profile~='C' and (invited or slowTarget or playerAside) and a.speed-K.corridorLeadMargin or nil) then s.passGo=false; refused(e,s,front.index,'corridor') end
       if s.passGo then
        if s.classLane then e.stats.classPass=(e.stats.classPass or 0)+1 end
        if s.refSeen then for key in pairs(s.refSeen) do s.refSeen[key]=nil end end
        s.target=front.index; s.targetSide=side; s.clear=0; s.abortSlow=0; s.passBlocked=0; s.passStall=0; s.passAlongside=false; s.passYielded=false; s.passCornerOn=false; s.passCornerNew=false; s.passCornerSpot=nil; s.passCornerSpotD=nil; s.passCornerFast=nil
        s.passConfirm=0; s.passCandidate=0
        if invited then s.ignoreTarget=front.index; s.ignoreUntil=now+K.inviteRespite end
        -- Beta 1.31 : chaque tentative au journal (déclencheur, écart, avance), et sa fin à la sortie des états de passage.
        U.log(e.log,now,'INFO',string.format('depassement: %s -> %s (%s, %.0f m, %+.0f km/h)',a.name,other.name,yieldingToMe and 'cession' or invited and 'invitation' or heldUp and 'retenue franche' or slowTarget and 'cible lente' or closingOnly and 'rapprochement' or 'retenue',front.gap,front.sa),i)
        -- 2.0.6 s (passe 16) : côté choisi par l'intérieur du virage (lignes calculées), dit une fois par tentative.
        if s.insideUsed and (s.insideSide or 0)~=0 and side==s.insideSide and not invited then
         e.stats.passInside=(e.stats.passInside or 0)+1
         U.log(e.log,now,'INFO',string.format('depassement: %s prend l interieur du virage (%.0f m avant le braquage)',a.name,s.insideAhead or 0),i)
        end
        s.pqLineNoted=false; s.passStartAt=now; s.passGap0=front.gap; s.passMinGap=front.gap; s.passMinTg=nil; s.passTg=0; s.passPrevV=nil; s.passName=other.name; s.lastPassTarget=front.index; s.lastPassAt=now
        s.passProgRef=front.gap; s.passProgTime=0
        s.passBrakeFree=slowFree
        if heldUp then e.stats.heldPass=(e.stats.heldPass or 0)+1 end
        if slowTarget then e.stats.slowPass=(e.stats.slowPass or 0)+1; if not otherState.abnormal then e.stats.queuePass=(e.stats.queuePass or 0)+1 end end
        transition(e,s,profile=='C' and (not invited or a.corner<K.passCornerC) and not heldDirect and 'OVT_ARM' or 'OVT_IN',yieldingToMe and 'yielded' or invited and 'invited' or 'pass',now)
        -- 2.0.9.1 : dépassement qui part du côté tenu : dit tout de suite, ou, armé dans le sillage (en course), au
        -- déboîtement s'il garde ce côté (s.sideHeldArm, M.step).
        if s.state=='OVT_IN' then M.sideKeptNote(e,s,a,now,side) elseif s.sideHeldAt==now and side==s.sideHeldSide then s.sideHeldArm=side end
       end
      else
       s.passLost=s.passLost+dt; if s.passLost>K.confirmReset then s.passConfirm=0; s.passCandidate=0 end
      end
     elseif not canPass then s.invited=0; s.passLost=s.passLost+dt; if s.passLost>K.confirmReset then s.passConfirm=0; s.passCandidate=0 end
     end
    end
   end
  end
 end
 -- Beta 1.52 : cession pas jugée à cette image (jaune, neutralisation, freinage, inattention, voiture à côté, évitement,
 -- reprise au calme, attente du départ, cession en cours) : le drapeau bleu en attente (virage) ne tient plus le niveau
 -- abaissé ni ne coupe l'urgence et l'aspiration cassée.
 if not yieldEvaluated then s.bluePending=false end
 if a.corner<K.passCornerC then s.defendUsed=false; s.defendLate=false end
 if a.corner<p.cornerMin then s.towDone=false end
 -- Départ de course (Beta 1.25) : à fond en ligne droite derrière la voiture de devant ; la prudence de départ ne vient
 -- qu'au freinage et en virage (premier virage), vite, et repart lentement (sortie du virage). Lancement : ligne droite
 -- pendant le départ, sans prudence de suivi ; seul un contact vraiment imminent fait freiner le radar.
 local starting=profile=='C' and frame.started and elapsed<startWin
 if starting then
  -- Beta 1.47 (départs du 4 novembre, Monza et Spa : vagues de freinages radar puis chaînes de chocs par l'arrière au
  -- premier freinage) : le lancement ne tombe plus sur un écart de rotation passager en ligne droite (rotation tenue
  -- K.startYawHold s au-dessus de K.startYaw rad/s), ni sur le frein que l'app impose elle-même (freinage du pilote
  -- seulement) ; il s'arrête K.startAnticipate s avant le premier point de freinage du peloton (le premier qui freine
  -- vraiment), et ne revient plus ensuite (premier freinage, le sien ou celui du peloton juste devant).
  if abs(a.yawRate or 0)>K.startYaw then s.startYawTime=(s.startYawTime or 0)+dt else s.startYawTime=0 end
  local key=e.startedAt+(e.launchAt or 0)
  H.launchMapFresh(e,key) -- 2.0.6 t (passe 17) : carte vide au feu vert ?
  -- Beta 1.50 (départ réel du 5 novembre, 13:09) : seul un freinage libre (aucune voiture devant à moins de
  -- K.firstLapPointFree s) est le premier freinage du peloton ; un freinage de suivi dans le peloton, dès le lancement,
  -- n'en est pas un (il plaçait le « premier freinage » en pleine ligne droite : anticipation pour tout le peloton,
  -- fin du lancement, frein du départ non plafonné).
  local freeAhead=not front or front.long<=0 or FirstLap.headway(front.gap,a.speed)>=K.firstLapPointFree
  local freeBrake=ownBrake>K.ruleBrake and freeAhead
  -- 2.0.6 (passe 28) : départ arrêté (e.launchStanding) : premier freinage du peloton posé tout de suite comme avant,
  -- en attente d'un vrai freinage de l'IA qui l'a posé (H.startPackJudge) ; s.startOwn : freinage libre de la voiture
  -- elle-même ; s.startPackFrom : lancement fini par ce seul premier freinage du peloton (numéro e.startPackGen).
  if freeBrake and a.kmh>=K.startBrakeKmh then
   s.startBraked=true; s.startOwn=true; s.launchBraked=true
   if e.startPackKey~=key and a.splineValid then
    e.startPackKey=key; e.startPackSpline=a.spline; e.startPackGen=(e.startPackGen or 0)+1
    e.startPackPend=K.startPackReal==true and e.launchStanding==true; e.startPackOwner=i; e.startPackKmh=a.kmh; e.startPackMin=a.kmh; e.startPackOff=0
   end
  end
  if e.startPackPend and e.startPackOwner==i and e.startPackKey==key then H.startPackJudge(e,s,a,ownBrake,frame,now,i,dt) end
  local ahead=e.startPackKey==key and e.startPackSpline~=nil and a.splineValid and frame.length>0
   and ((e.startPackSpline-a.spline)%1)*frame.length<=a.speed*K.startAnticipate
  if ahead then s.startBraked=true; s.launchBraked=true end
  if ahead and not s.startOwn then s.startPackFrom=e.startPackGen end
  s.startAhead=ahead
  local wanted=(s.startBraked or freeBrake or s.startYawTime>=K.startYawHold) and 1 or 0
  s.startCare=U.approach(s.startCare,wanted,(wanted>s.startCare and K.startCareRise or K.startCareFall)*dt)
 else s.startCare=0; s.startYawTime=0; s.startBraked=false; s.startAhead=false; s.startOwn=false; s.startPackFrom=nil; s.startLightNoted=false end
 local launch=starting and s.startCare<K.launchCare
 -- 2.0.6 s (passe 16, décision du pilote du 25 novembre, « à fond jusqu'au premier freinage ») : lancement libre, du
 -- feu vert au premier freinage (le sien ou celui du peloton juste devant, s.startBraked / s.startAhead) : aspiration
 -- relevée (towBoost) et aucune anticipation du premier tour attentif ; chaque IA garde sa file (règles des files et
 -- interdiction de dépasser du départ inchangées).
 local launchFree=starting and not s.startBraked and not s.startAhead
 -- Beta 1.50 (course du 5 novembre, Monza, 25 voitures : « il y en a toujours un devant qui freine, on ne sait pas
 -- pourquoi ») : ligne droite du départ et du premier tour : pilote qui ne freine pas, voiture droite, hors de
 -- l'anticipation d'un freinage (premier freinage du peloton au départ, point de freinage appris au premier tour).
 -- Pied tenu en aspiration : ni écart en temps, ni prudence du radar ; levée de pied seulement au contact imminent.
 -- Course du 5 novembre, 13:09 (interim 2 en jeu) : l'IA d'AC freine elle-même pour suivre dans le peloton ; ce
 -- freinage de suivi n'est pas une approche de virage : la ligne droite se juge sur la géométrie seule (voiture droite,
 -- hors anticipation du premier freinage du peloton ou d'un point de freinage appris), jamais sur la pédale (sinon la
 -- règle ne s'appliquait presque jamais et la prudence ajoutée faisait freiner davantage).
 local npNear=firstLap and FirstLap.nextPoint(e.fl,a,frame.length)<=max(a.speed,K.firstLapSpeedMin)*K.firstLapAnticipate
 local straightGeom=(starting or firstLap) and a.corner>=K.slipCorner and not (starting and s.startAhead) and not npNear
 local straightRun=straightGeom
 local following=front and front.gap<K.followRange and not s.alongside and (p.section_general or p.section_overtake or s.state~='DRIVE')
 if not following or not p.slipstreamEnabled or (a.cornerYaw or a.corner)<K.slipCorner or a.kmh<=K.slipSpeed then s.slipTime=0 end
 -- Affinage 1.61 (essais à Spa du 11 novembre, lignes « suivi du depassement » : attaquant sans aucune limite de l'app
 -- mais prudence 2,0 à 3,5, collé à 7–14 m derrière une cible déjà écartée de 1,4 à 2,7 m pendant 25 s) : la prudence
 -- de suivi et la zone de freinage émulée du rapprochement visaient la cible comme une voiture dans sa trajectoire.
 -- Attaquant décalé d'au moins K.passFreeLat m de sa cible : prudence plafonnée après toutes les règles de la ligne
 -- droite (plus bas) ; le radar et la sécurité au freinage et en virage restent.
 local passFree=H.passFreeOf(s,row,front)
 if passFree then e.stats.passFree=(e.stats.passFree or 0)+dt end
 local openFree=false; s.hunt=false
 -- Premier virage du premier tour passé (aspiration de l'app) : vu tourner depuis le départ.
 if startPhase or not frame.started then s.towCornered=false elseif a.corner<K.towPushCornered then s.towCornered=true end
 local towPush=0
 local towClose=false -- 2.0.8-test2h16 : collée dans l'axe (moins de K.towPushMin m) : ni poussée ni poussée gardée
 if following then
  if K.towPushMin and abs(front.lat)<=K.towLat and (front.long or 1)>0 and front.gap<K.towPushMin then towClose=true end
  -- 2.0.6 z (passe 24, audit des lignes droites du 27 novembre ; décision du pilote du 27 novembre, gardée le 28 novembre,
  -- K.followStraightFree) : en course, après le départ et hors du premier tour attentif (déjà libres en ligne
  -- droite), hors drapeau jaune, neutralisation et drapeau rouge : ligne droite (voiture droite, pas de freinage du
  -- pilote, point de freinage connu à au moins K.overlapYieldBrakeLead s) derrière une voiture qui ne se rapproche pas
  -- (temps avant contact d'au moins K.followTTC s) : pas de prudence de suivi. Radar et prudence d'alerte inchangés.
  local straightFree=false
  if K.followStraightFree and profile=='C' and not starting and not firstLap and not s.yellow and not e.incidents.neutral and not e.incidents.red and a.corner>=K.slipCorner and ownBrake<=K.ruleBrake and front.ttc>=K.followTTC then
   local np=FirstLap.nextPoint(e.fl,a,frame.length); straightFree=np<math.huge and np>=max(a.speed,K.firstLapSpeedMin)*K.overlapYieldBrakeLead
  end
  -- Beta 1.50 : en ligne droite du départ et du premier tour, ni prudence de suivi (aspiration, voiture collée).
  -- 2.1.0s (K.raceNoLift) : un côté libre jusqu'au bord : pas de prudence de suivi (l'IA garde 100 % et déboîte).
  -- 2.0.9 (tests complets : verrous LOCK_BRAKING_DIVE_163 et LOCK_PUSH_BRAKE_IN_FILE_208, tirés de vrais contacts) : jamais
  -- en freinage ni à moins de K.overlapYieldBrakeLead s du point de freinage (garder le pied concerne l'accélérateur ; en
  -- freinage, la prudence règle la distance de freinage derrière la voiture de devant).
  local sideOpen=K.raceNoLift and profile=='C' and frame.started and not s.yellow and not e.incidents.neutral and not e.incidents.red
   and ownBrake<=K.ruleBrake and not M.nextPointNear(e,s,a,frame,now,K.overlapYieldBrakeLead) and M.sideOpen(row,a,g,s)
  -- 2.2.0 (demande du pilote du 22 décembre : « une voiture arrive derrière une autre en étant plus rapide, elle ralentit et ne
  -- double pas alors qu'il y a largement la place » ; mesuré en jeu le même jour : en sortie de virage, personne ne freinant,
  -- prudence écrite de 1,4 à 1,9 et pied à moitié levé, 129 au lieu de 157 km/h) : en course, ni elle ni la voiture de devant
  -- au frein, pas de choc proche (K.followTTC s), point de freinage connu à K.openFreeLead s au moins, virage compris : prudence
  -- ramenée à celle d'AC (K.openFreeCaution), appliquée plus bas. Radar, freinage, drapeaux et points difficiles : inchangés.
  openFree=false
  if K.followOpenFree and (K.followOpenFree~='half' or i%2==0) and profile=='C' and frame.started and not starting and not s.yellow and not e.incidents.neutral and not e.incidents.red and not s.hotspot and (frame.wet or 0)<K.openFreeWet
   and ownBrake<=K.ruleBrake and (frame.cars[front.index].brake or 0)<=K.ruleBrake and front.ttc>=K.followTTC and not passFree then
   local np=M.gate(e,s,a,frame,now,i); openFree=np<math.huge and np>=max(a.speed,K.firstLapSpeedMin)*K.openFreeLead
  end
  -- Voiture de devant en difficulté (M.troubled) : ni marge de suivi ni prudence, attaque plus franche ; sous jaune, seulement celle
  -- qu'il est permis de doubler. Radar et freinage du virage (K.huntLead s) inchangés.
  if K.huntEnabled and profile=='C' and frame.started and not starting and front.index~=frame.player and front.gap<=K.huntRange and front.sa>0 and not e.incidents.neutral and not e.incidents.red
   and (not s.yellow or yellowPassOk(e,s,frame,front.index,p,now)) and M.troubled(e,frame,front.index,now) then
   s.hunt=true; e.stats.hunt=(e.stats.hunt or 0)+dt
   if not openFree and ownBrake<=K.ruleBrake and front.ttc>=K.followTTC then local np=M.gate(e,s,a,frame,now,i); openFree=np<math.huge and np>=max(a.speed,K.firstLapSpeedMin)*K.huntLead end
   if s.huntOn~=front.index then s.huntOn=front.index; U.log(e.log,now,'INFO',string.format('opportunite: %s attaque %s, en difficulte (%.0f m, %+.0f km/h)',a.name or '?',frame.cars[front.index].name or '?',front.gap,front.sa),i) end
  elseif s.huntOn~=nil and s.huntOn~=front.index then s.huntOn=nil end
  if openFree then e.stats.openFree=(e.stats.openFree or 0)+dt end
  if not launch and not straightRun and not passFree and not straightFree and not sideOpen then
   -- 2.1.0 : départ rapide : au tour 1, premier virage imposé passé, part de la prudence de suivi retirée.
   local keep=1
   if rush>0 and not firstLap and (a.lap or 0)<1+(e.lapBase and e.lapBase[i] or 0) then keep=1-K.rushFollowCut*rush end
   local fc=U.lerp(K.followCaution,1,(front.gap-K.followMinGap)/K.followGapRange)*s.persona.brakeMargin
   caution=caution*(1+(fc-1)*keep)
   if front.ttc<K.followTTC then caution=caution*(1+(K.followTTCMult-1)*keep) end
  end
  if p.slipstreamEnabled and (a.cornerYaw or a.corner)>=K.slipCorner and a.kmh>K.slipSpeed then s.slipTime=s.slipTime+dt; if s.slipTime>K.slipTime then caution=min(caution,max(K.slipCautionMin,caution*K.slipCaution)) end else s.slipTime=0 end
  if profile=='C' and front.index==frame.player and front.gap<K.playerFollowGap then caution=caution*K.playerCaution end
  -- Affinage 2.0.2 (le pilote : « l'aspiration est faible ou absente » ; replays de Monza, AC à x1 : vitesse maxi avant le
  -- freinage dans le sillage 5-30 m, aligné : de -1 à +10 km/h par rapport à seule, médiane ≈ +2 km/h ; 4 à 12 déboîtements
  -- par course, aucun côte à côte atteint) : en course, hors premier tour, en ligne droite, dans le sillage d'une voiture
  -- (K.towBoostMin à K.towBoostRange m, au plus K.towLat m de côté, plus de K.towBoostSpeed km/h) : niveau ×(1+K.towBoost),
  -- dégressif avec l'écart ; jamais en virage (plafond de la 2.0.0 en virage gardé), jamais sous jaune, jamais en attaque
  -- poussée (son propre bonus). Imite une aspiration plus forte que celle d'AC à x1.
  -- 2.0.2 f : jamais au freinage, et fini K.towBoostEndAhead m avant le bout de la ligne droite : le niveau relevé ne
  -- doit pas retarder le freinage de l'entrée de chicane.
  -- 2.0.8 (essai du 5 décembre au soir à Spa, décision du pilote du même soir) : la carte des lignes droites (cases à
  -- moins de 1 m/s² latéral) se morcelle sur les longues lignes droites, où les petites corrections de volant à 300 km/h
  -- dépassent ce seuil (replay : 42 à 51 % des passages seulement sous 1 m/s² sur certaines tranches de 50 m) ; elle ne
  -- laissait presque jamais K.towBoostEndAhead m devant (poussée demandée 12,4 s sur toute la course). Le prochain point
  -- de freinage connu (fichier de zones, zones apprises, points du premier tour) décide toujours, comme au lancement
  -- libre depuis la 2.0.6 t : au moins K.towBoostEndAhead m devant ; aucun point connu : ni coup de pouce ni poussée.
  -- 2.0.8 (décision du pilote du 6 décembre, B1) : points de freinage appris pendant toute la course compris
  -- (FirstLap.nextGate, dès qu'une IA a fait un tour complet pendant leur apprentissage) : la porte s'ouvre aussi quand
  -- le premier tour n'a rien appris (joueur en tête, app allumée après le feu vert) et se ferme devant un freinage qu'il
  -- n'a pas appris (plus de K.firstLapPoints freinages).
  local np=FirstLap.nextGate(e.fl,a,frame.length)
  local tbAhead=np<math.huge and np>=K.towBoostEndAhead
  if not p.realisticPace and K.towBoost and profile=='C' and (not firstLap or launchFree) and not s.yellow and a.corner>=K.passCornerC and a.kmh>K.towBoostSpeed
   and tbAhead and ownBrake<=K.ruleBrake and a.brake<=K.ruleBrake
   and front.gap>=K.towBoostMin and front.gap<=K.towBoostRange and abs(front.lat)<=H.towCone(front.gap) and (front.long or 1)>0
   and not (s.pushFor and s.pushFor==s.passStartAt and now-(s.pushAt or -math.huge)<=(K.pushMaxRace or K.pushMax)) then
   level=level*(1+K.towBoost*U.clamp((K.towBoostRange-front.gap)/(K.towBoostRange-K.towBoostMin),0,1))
   e.stats.towBoost=(e.stats.towBoost or 0)+dt
   -- 2.0.6 t (passe 17) : part du lancement, écrite au résumé de la minute (src/journal.lua).
   if launchFree then e.stats.towLaunch=(e.stats.towLaunch or 0)+dt end
  end
  -- 2.0.8 (chantier des attaques ; l'aide « aspiration » de CSP, x3 global puis x2 par voiture, ne change rien pour
  -- les IA ; décision du pilote du 5 décembre : aspiration faite par l'app, entre IA seulement, modérée) : mêmes
  -- conditions que le coup de pouce ci-dessus, attaque poussée comprise, derrière une IA (ni le joueur ni la voiture
  -- de sécurité) qui ne freine pas : poussée de K.towPushAccel m/s² vers l'avant (src/towpush.lua), pleine jusqu'à
  -- K.towPushFull m, nulle à K.towBoostRange m. Jamais au premier tour, premier tour attentif coché ou non : au moins un
  -- tour bouclé (compteur d'AC des tours terminés).
  if not p.realisticPace and K.towPushAccel and K.towPushAccel>0 and profile=='C' and not starting and not firstLap and not s.yellow and not e.incidents.neutral and not e.incidents.red
   and not yieldStates[s.state] and s.state~='AVOID' and s.state~='CALM' -- 2.0.8 (relecture G)
   -- 2.1.0 : départ rapide : aussi au tour 1, premier virage imposé passé (poussée à proportion).
   -- 2.2.0 (même décision) : aussi au premier tour, une fois le premier virage passé (s.towCornered).
   and (rush>0 and not firstLap or K.towPushFirstLap and s.towCornered and not firstLap and not e.incidents.formation or a.lapValid and (a.lap or 0)>=1
   and (e.lapBase==nil or (a.lap or 0)>=1+(e.lapBase[i] or 0))) -- 2.0.8 (relecture B) : tour de formation de l'app compté par AC
   and a.corner>=K.passCornerC and a.kmh>M.pushFrom(frame) and np<math.huge and M.gate(e,s,a,frame,now,i)>=M.pushEnd(a) and ownBrake<=K.ruleBrake and a.brake<=K.ruleBrake
   and front.gap>=(K.towPushMin or K.towBoostMin) and front.gap<=(K.towPushRange or K.towBoostRange) and abs(front.lat)<=H.towCone(front.gap) and (front.long or 1)>0 then
   local fc=frame.cars[front.index]
   if fc and fc.valid and not fc.player and not fc.safetyCar and not fc.pit and not fc.finished and (fc.brake or 0)<=K.ruleBrake then
    -- 2.0.8-test2h15 (décision du pilote du 7 décembre) : portée propre K.towPushRange m (avant : K.towBoostRange).
    local range=K.towPushRange or K.towBoostRange
    towPush=K.towPushAccel*U.clamp((range-front.gap)/(range-K.towPushFull),0,1)
    if rush>0 and (a.lap or 0)<1+(e.lapBase and e.lapBase[i] or 0) then towPush=towPush*rush end
    if towPush>0 then s.towPushAt=now; s.towPushLast=towPush; s.towPushFront=front.index end
   end
  end
 end
 -- 2.0.8 : poussée gardée K.towPushHold s au déboîtement (sortie du sillage), coupée au premier freinage (le sien ou
 -- celui de la voiture qu'il suivait), en virage, sous drapeau ou sous K.towBoostSpeed km/h.
 if not p.realisticPace and towPush==0 and not towClose and K.towPushHold and now-(s.towPushAt or -math.huge)<=K.towPushHold and profile=='C' and not s.yellow and not e.incidents.neutral and not e.incidents.red
  and not yieldStates[s.state] and s.state~='AVOID' and s.state~='CALM' -- 2.0.8 (relecture G)
  and a.corner>=K.passCornerC and a.kmh>M.pushFrom(frame) and ownBrake<=K.ruleBrake and a.brake<=K.ruleBrake then
  local fc=s.towPushFront and frame.cars[s.towPushFront]
  -- 2.0.8 (relecture) : la poussée gardée au déboîtement respecte aussi la marge de K.towBoostEndAhead m avant le
  -- prochain point de freinage connu (avant : gardée 1 s jusqu'à 70-80 m du freinage).
  if fc then local np=M.gate(e,s,a,frame,now,i); if not (np<math.huge and np>=M.pushEnd(a)) then fc=nil end end
  -- 2.0.8 (relecture G) : voiture suivie encore en piste (ni invalide, ni aux stands, ni arrivée). La géométrie de la
  -- poussée gardée (collée derrière, restée dans l'axe) reste celle de test2d : décision du pilote en attente (relecture,
  -- tours 2 à 4 : couper sous K.towBoostMin m faisait perdre presque toute la poussée au déboîtement rapproché).
  if fc and (not fc.valid or fc.pit or fc.finished) then fc=nil end
  if fc and (fc.brake or 0)<=K.ruleBrake then towPush=s.towPushLast or 0 end
 end
 cmd.towPush=towPush
 -- Relecture 1.62 (S1) : plafond de l'attaquant décalé appliqué ici, avant les règles de sécurité (radar, intention de la
 -- file, départ, côte à côte, sortie des stands, freinage, usure) : elles ne sont plus annulées.
 -- Affinage 1.62 (12 novembre) : hors du sillage de sa cible, ni air sale (accélérateur entier).
 s.frankCap=H.frankCare(e,s,a,row,frame,profile,passFree,ownBrake,now)
 if passFree then caution=min(caution,s.frankCap); s.dirty=0 end
 local closeIn=H.closeInOf(e,s,a,front,frame,p,profile,firstLap,ownBrake,starting)
 if closeIn and not s.closeIn then
  e.stats.closeIn=(e.stats.closeIn or 0)+1
  if (s.closeInLogPair~=front.index or now-(s.closeInLogAt or -math.huge)>=K.closeInLogPeriod) then
   s.closeInLogPair=front.index; s.closeInLogAt=now
   U.log(e.log,now,'INFO',string.format('sillage: %s se rapproche de %s (%.0f m, %.0f km/h)',a.name,frame.cars[front.index].name,front.gap,a.kmh),i)
  end
 end
 if s.closeIn and not closeIn then s.closeInOffAt=now end
 s.closeIn=closeIn
 -- Beta 1.47 : premier tour attentif : écart en temps (même effet en F1, en GT ou en voiture de route) hors lancement,
 -- et anticipation de chaque freinage du tour (points appris en direct, freinage de la voiture de devant) avec une
 -- voiture à moins de K.firstLapGapTime s devant ; prudence seulement, jamais de frein ni de limite de vitesse.
 -- Beta 1.59 (MJFox : IA presque arrêtées dans les virages lents) : freinage de la voiture de devant compté seulement s'il
 -- est libre (elle-même sans voiture à moins de K.firstLapPointFree s devant) ; un freinage de suivi d'AC dans le peloton
 -- n'est plus une anticipation (258 en 37 s le 10 novembre).
 s.flFree=not front or front.long<=0 or front.gap<0 or FirstLap.headway(front.gap,a.speed)>=K.firstLapPointFree
 if firstLap then
  local close=front~=nil and front.long>0 and front.gap>=0 and FirstLap.headway(front.gap,a.speed)<K.firstLapGapTime
  local approach=false
  -- 2.0.6 s (passe 16) : lancement libre : aucune anticipation (ni prudence ×K.firstLapBrakeCaution ni compte).
  if close and not launchFree then
   local fb=frame.cars[front.index].brake; local fs=e.states[front.index]
   approach=FirstLap.nextPoint(e.fl,a,frame.length)<=max(a.speed,K.firstLapSpeedMin)*K.firstLapAnticipate or fs.flFree~=false and fb>(fs.appBrake or 0)+K.brakeEcho and fb>K.ruleBrake
  end
  if approach and not s.flApproach then e.stats.flCare=(e.stats.flCare or 0)+1 end
  s.flApproach=approach
  s.flCare=U.approach(s.flCare or 0,approach and 1 or 0,(approach and K.firstLapCareRise or K.firstLapCareFall)*dt)
  -- Montée douce (K.firstLapCareRise par seconde) : jamais un saut de prudence qui ferait freiner tout le peloton.
  -- 2.1.0 (décision du pilote du 10 décembre) : prudences de suivi et d'anticipation selon l'agressivité du départ
  -- (valeurs d'avant au départ prudent et par défaut).
  local bold=C.startBoldness(e.run)
  local followCaution=K.firstLapFollowCaution+(K.firstLapFollowCautionBold-K.firstLapFollowCaution)*bold
  local brakeCaution=K.firstLapBrakeCaution+(K.firstLapBrakeCautionBold-K.firstLapBrakeCaution)*bold
  -- Départ rapide : de là vers ×1,00 (premier virage imposé et radar gardés).
  followCaution=followCaution+(1-followCaution)*rush; brakeCaution=brakeCaution+(1-brakeCaution)*rush
  local timeFactor=1
  if close and not launch and not straightRun then timeFactor=U.lerp(followCaution,1,U.clamp((FirstLap.headway(front.gap,a.speed)-K.firstLapGapMin)/(K.firstLapGapTime-K.firstLapGapMin),0,1)) end
  local wantedFactor=max(timeFactor,U.lerp(1,brakeCaution,s.flCare))
  s.flFactor=U.approach(s.flFactor or 1,wantedFactor,(wantedFactor>(s.flFactor or 1) and K.firstLapCareRise or K.firstLapCareFall)*dt)
  caution=caution*U.lerp(1,s.flFactor,s.flW)
 end
 -- Radar avant (Beta 1.24) : dès la grille et en toute session, une IA qui va heurter une voiture devant elle dans sa
 -- file (joueur ou IA, la plus proche du contact) lève d'abord le pied (prudence accrue à moins de K.radarWarnTTC s du
 -- contact), puis, contact imminent (moins de K.radarTTC s), ajoute un léger freinage dosé, monté et relâché
 -- progressivement, comme un pilote : jamais de coup de frein, jamais d'écart latéral ; le frein ne fait que s'ajouter.
 -- Une aspiration ou une approche lente n'est pas un contact imminent : rien n'y change.
 local radarTarget=0
 -- Beta 1.60 (relecture) : cible du radar gardée pour le régulateur (src/rear.lua) : temps avant contact, écart de
 -- vitesse et voiture visée (la cible du radar, pas la voiture « devant » de la perception).
 s.radarTTC=math.huge; s.radarSa=0; s.radarIndex=0; s.radarLift=false
 if g.useBrakeAssist then
  local close,closeTTC=nil,math.huge
  -- Beta 1.59 (journée circuit du 10 novembre : le pilote se range à gauche, l'IA derrière freine fort au lieu de
  -- passer) : hors course, voiture devant qui s'écarte latéralement et sera hors de la file au moment du contact
  -- (écart latéral de l'image précédente, K.radarClearMargin m de marge) : pas de freinage ; recouvrement réel inchangé.
  -- Relecture 1.59 : seulement en ligne droite, dans le même sens, pour une voiture qui ne tourne pas (entrée de virage,
  -- tête-à-queue : K.inviteLatAccel) ni en incident, avec une vraie vitesse latérale (K.radarOpenRate m/s, lissée sur
  -- K.radarLatTau s : jamais sur une seule image).
  local latPrev,latAt,latRate,latOpen=s.radarLatPrev,s.radarLatAt,s.radarLatRate,s.radarLatOpen
  if not latPrev then latPrev={}; latAt={}; latRate={}; latOpen={}; s.radarLatPrev=latPrev; s.radarLatAt=latAt; s.radarLatRate=latRate; s.radarLatOpen=latOpen end
  -- Lot 5 (coût par image) : facteur du lissage calculé une fois par voiture (avant : une exponentielle par voisin et
  -- par image) ; même arithmétique que U.ema, résultats identiques au bit près.
  local trackLat=profile~='C' -- Beta 1.61 : une seule garde (hors course) pour le suivi latéral et l'exemption.
  local latK=trackLat and dt>0 and 1-math.exp(-dt/max(0.001,K.radarLatTau)) or 0
  for j=1,row.count do
   local r=row.neighbors[j]; local other=frame.cars[r.index]
   -- Écart latéral de l'image (la perception n'est rafraîchie que toutes les K.perceptionPeriod s).
   -- Beta 1.60 (coût par image) : écart latéral suivi hors course seulement ; en course, l'exemption ci-dessous ne
   -- sert jamais (profile~='C') et le suivi était calculé pour rien, pour chaque voisin, à chaque image.
   local lat,before,rate,held=0,nil,0,0
   if trackLat then
    lat=abs((other.x-a.x)*(-a.lz)+(other.z-a.z)*a.lx); before=latAt[r.index]==s.radarLatFrame and latPrev[r.index] or nil
    if before~=nil and dt>0 then local was=latRate[r.index] or 0; rate=was+((lat-before)/dt-was)*latK end
    -- Écartement tenu K.radarOpenHold s d'affilée (une image de bruit ne suffit pas).
    held=rate>=K.radarOpenRate and (latOpen[r.index] or 0)+dt or 0
    latPrev[r.index]=lat; latAt[r.index]=now; latRate[r.index]=rate; latOpen[r.index]=held
   end
   local reach=(a.width+other.width)*0.5+K.radarLatMargin
   -- Affinage 1.63 (lot 3, Red Bull Ring : chocs par l'arrière à 1-3 km/h au premier virage) : au premier tour attentif,
   -- hors ligne droite, une voiture collée devant (moins de K.flTouchGap m) compte dès K.flTouchClosing m/s de rapprochement.
   if p.realisticPace then r=H.craft.radar(r,a,other,frame.length,now) end
   if r and r.long>0 and (r.sa/3.6>K.brakeClosing or firstLap and not straightGeom and r.gap<K.flTouchGap and r.sa/3.6>K.flTouchClosing) and abs(r.lat)<=reach then
    local ttc=max(0,r.gap)/(r.sa/3.6)
    local oi=e.incidents.cars[r.index]
    local opening=before~=nil and r.same and a.corner>=p.cornerMin and held>=K.radarOpenHold
     and abs(other.yawRate or 0)*other.speed<=K.inviteLatAccel and not (oi and oi.incident) and lat+rate*ttc>reach+K.radarClearMargin
    if not opening and ttc<closeTTC then close=r; closeTTC=ttc end
   end
  end
  s.radarLatFrame=now
  if close and s.softFree then closeTTC=closeTTC/(1+K.softRadarLead) end -- 2.1.0v : départ doux, radar plus tôt
  if close then s.radarTTC=closeTTC; s.radarSa=close.sa; s.radarIndex=close.index end
  if close then
   -- Relecture 1.62 (S1) : avertissement visant la cible déjà écartée de l'attaquant : couvert par son plafond ; toute
   -- autre voiture garde l'avertissement.
 -- Premier tour 1.63 : au départ et au premier tour, jamais de prudence d'avertissement (l'IA d'AC freine déjà pour la
   -- voiture devant ; ajoutée à tout le peloton, elle créait l'accordéon du premier virage).
   local noLift=K.raceNoLift and profile=='C' and not s.yellow and not e.incidents.neutral and not e.incidents.red
    and ownBrake<=K.ruleBrake and not M.nextPointNear(e,s,a,frame,now,K.overlapYieldBrakeLead) -- 2.0.9 : jamais en freinage
   local warnTTC=noLift and K.raceWarnTTC or K.radarWarnTTC
   -- 2.0.9 (relecture) : côté libre jusqu'au bord : aucune prudence d'alerte (avant : appliquée à 1,5 s même côté libre).
   if closeTTC<warnTTC and not M.goingRound(s,a,frame,close,closeTTC) and not (noLift and M.sideOpen(row,a,g,s)) and not launch and not straightRun and not starting and not firstLap and not (passFree and close.index==s.target) and not (s.closeIn and front and close.index==front.index) and not (now<(s.exitPassUntil or -math.huge) and close.index==s.target) then caution=caution*U.lerp(K.radarCaution,1,closeTTC/warnTTC); openFree=false end
   -- Affinage 1.62 : envol manqué devant : réaction au seuil ordinaire (K.radarTTC), pas à celui du lancement.
   -- Premier tour 1.63 : au départ et au premier tour, le radar n'agit qu'en vrai garde-fou (contact à moins de
   -- K.flGuardTTC s), sauf voiture collée devant (moins de K.flZoneGap m : frein dosé de la zone de freinage, lot 3) et
   -- envol manqué devant (seuil ordinaire, affinage 1.62) ; vrai obstacle (rapprochement d'au moins
   -- K.radarStraightObstacleKmh km/h) : seuil ordinaire.
   local radarThr=launch and not H.bogging(e,close.index,now) and K.radarLaunchTTC or K.radarTTC
   -- Affinage 1.64 (Monza S16 : fin de peloton à 40+ km/h de plus sur une file ralentie au premier freinage, garde à
   -- 0,8 s puis levée seule avec une voiture collée derrière : chocs à 24 et 13 km/h) : au premier tour, hors ligne
   -- droite, en zone de freinage (elle ou la voiture devant freine), rapprochement d'au moins K.flTailSa km/h : seuil
   -- ordinaire (réaction plus tôt, mêmes gestes qu'avant : levée dosée, frein léger). Jamais dans un virage pris sans
   -- freiner (verrou 163h4 du premier virage).
   local flTail=firstLap and not starting and not straightGeom and close.sa>=K.flTailSa and close.sa<K.radarStraightObstacleKmh
    and (ownBrake>K.ruleBrake or (frame.cars[close.index].brake or 0)>K.ruleBrake)
   if flTail and closeTTC<K.radarTTC and closeTTC>=K.flGuardTTC and s.radarBrake==0 then e.stats.flTail=(e.stats.flTail or 0)+1 end
   if (starting or firstLap) and not flTail and close.gap>=K.flZoneGap and close.sa<K.radarStraightObstacleKmh and not (starting and H.bogging(e,close.index,now)) then radarThr=min(radarThr,K.flGuardTTC) end
   local wont=M.wontClear(s,a,frame,close,closeTTC)
   if s.closeIn and front and close.index==front.index and not wont then radarThr=min(radarThr,K.closeInRadarTTC) end
   -- 2.0.8.1 b (C, course du pilote du 8 décembre à Silverstone : IA qui freine 25 m avant les voitures voisines à Copse,
   -- à 250 km/h, celle de derrière, dans son aspiration, freinée par le radar à 9 m seulement : choc à 38 km/h) : hors
   -- départ et premier tour, voiture devant qui freine fort (K.radarAheadBrake) alors que l'IA, lancée (K.radarAheadKmh)
   -- et sans freiner, est encore à au moins K.radarAheadEarly m de son prochain point de freinage connu (jamais un
   -- freinage attendu, jamais un circuit sans point connu) : radar dès K.radarAheadTTC s du contact, frein jusqu'à
   -- K.radarAheadBrakeMax (au lieu de K.radarBrakeMax).
   local aheadEarly=false
   if K.radarAheadBrake and not launch and not starting and not firstLap and ownBrake<=K.ruleBrake and a.kmh>=K.radarAheadKmh
    and (frame.cars[close.index].brake or 0)>=K.radarAheadBrake then
    local gate=FirstLap.nextGate(e.fl,a,frame.length)
    -- Course de Spa du 8 décembre (essai de la correction : 35 déclenchements sur 36 dans des freinages ordinaires, l'IA
    -- déjà dans la zone, frein relâché un instant, le point suivant loin) : la voiture devant freine aussi entre
    -- K.radarAheadLead et K.radarAheadWindow m avant un point connu (Tramnitz à Copse : 77 m avant).
    local lead=gate<math.huge and gate>=K.radarAheadEarly and FirstLap.nextGate(e.fl,frame.cars[close.index],frame.length) or math.huge
    if lead>=K.radarAheadLead and lead<=K.radarAheadWindow then aheadEarly=true; radarThr=max(radarThr,K.radarAheadTTC) end
   end
   -- Affinage 1.64 o1 : sortie de virage pour doubler : radar limité au garde-fou K.exitPassRadarTTC s sur la cible.
   if now<(s.exitPassUntil or -math.huge) and close.index==s.target and not wont then radarThr=min(radarThr,K.exitPassRadarTTC) end
   if closeTTC<radarThr and not M.goingRound(s,a,frame,close,closeTTC) then
    radarTarget=U.clamp(close.sa/3.6/K.brakeGain,K.radarMinBrake,aheadEarly and K.radarAheadBrakeMax or K.radarBrakeMax)
    local rushThrottle=cmd.throttleLimit -- 2.1.0u : rendu si le départ agressif garde le pied (plus bas)
    -- Beta 1.47 : départ, avant le premier freinage : freinage plafonné à K.radarStartBrakeMax ; voiture collée derrière
    -- (voir K.radarStartFollowTime et K.radarStartFollowMin ci-dessous) : lever de pied seulement, sans frein (un coup de frein en pleine ligne droite
    -- lançait la chaîne de chocs par l'arrière : 51 freinages radar dans les 10 premières secondes à Monza).
    local lift=false
    -- Beta 1.47 : voiture collée derrière en temps (K.radarStartFollowTime s, au moins K.radarStartFollowMin m).
    local followed=back~=nil and back.long<0 and back.gap<max(K.radarStartFollowMin,frame.cars[back.index].speed*K.radarStartFollowTime)
    -- Beta 1.50 : ligne droite du départ et du premier tour, approche modérée (moins de K.radarStraightObstacleKmh km/h :
    -- jamais une voiture arrêtée). Voiture de derrière plus près de son contact que soi du sien : ni levée ni frein, même
    -- quand l'IA d'AC freine elle-même pour suivre (le choc passait à l'arrière : joueur à fond à 6 m derrière une IA qui
    -- levait le pied). Sinon, sans freinage du pilote : pied tenu ; levée dosée seulement à moins de K.radarStraightTTC s
    -- du contact et sans couloir libre à côté ; à moins de K.firstLapLastTTC s : dernier recours, comme avant.
    local straightHold=false
    -- Affinage 1.62 : derrière un envol manqué, jamais de pied tenu (levée dosée, plus bas).
    local pushed=back~=nil and back.long<0 and back.ttc<closeTTC and not (starting and H.bogging(e,close.index,now))
    if straightGeom and pushed and close.sa<K.radarStraightObstacleKmh then straightHold=true; radarTarget=0; H.straightHoldCount(e,s,now,true)
    elseif straightRun and close.sa<K.radarStraightObstacleKmh and closeTTC>=K.firstLapLastTTC and not (starting and H.bogging(e,close.index,now)) then
     local lane=(not row.left or not row.right) and (a.leftWidth or 0)+(a.rightWidth or 0)>=K.radarLaneWidth
     if closeTTC>=K.radarStraightTTC or lane then straightHold=true; radarTarget=0; H.straightHoldCount(e,s,now,false)
     else
      radarTarget=0; lift=true; cmd.throttleLimit=min(cmd.throttleLimit or 1,U.lerp(K.radarStartLift,1,closeTTC/K.radarStraightTTC))
     end
    end
    if not straightHold and not lift and starting and not s.startBraked then
     radarTarget=min(radarTarget,K.radarStartBrakeMax)
     if followed then radarTarget=0; lift=true; cmd.throttleLimit=min(cmd.throttleLimit or 1,K.radarStartLift) end
    end
    -- Beta 1.47 : premier tour attentif : levée de pied d'abord ; frein seulement à moins de K.firstLapBrakeTTC s du
    -- contact, au freinage du pilote, léger (K.radarStartBrakeMax) et jamais avec une voiture collée derrière ; en ligne
    -- droite (pilote qui ne freine pas), levée de pied seule ; plein freinage du radar en dernier recours seulement
    -- (contact à moins de K.firstLapLastTTC s : vrai obstacle).
    if firstLap and not lift and not straightHold then
     -- Beta 1.59 : dans le peloton (rapprochement sous K.radarStraightObstacleKmh km/h), levée dosée selon le temps au
     -- contact, comme en ligne droite (30 % d'accélérateur d'un coup en virage : accordéon de 9 voitures le 10 novembre) ;
     -- vrai obstacle (rapprochement plus rapide) : levée franche, comme avant.
     local liftTo=close.sa<K.radarStraightObstacleKmh and U.lerp(K.radarStartLift,1,U.clamp(closeTTC/K.radarTTC,0,1)) or K.radarStartLift
     -- Affinage 1.63 (lot 3) : zone de freinage (pas une ligne droite) et pilote qui freine déjà : lever le pied n'y fait rien
     -- (Red Bull Ring : levers de pied à 0-8 m puis chocs par l'arrière) ; frein dosé au plus K.flZoneBrakeMax, voiture devant à moins de K.flZoneGap m, dès
     -- K.radarTTC s du contact, même avec une voiture collée derrière (elle freine aussi : pas de chaîne comme au lancement).
     if not straightGeom and ownBrake>K.ruleBrake and closeTTC<K.radarTTC and close.gap<K.flZoneGap then radarTarget=min(radarTarget,K.flZoneBrakeMax); e.stats.flZoneBrake=(e.stats.flZoneBrake or 0)+(s.radarBrake==0 and 1 or 0)
     elseif closeTTC>=K.firstLapBrakeTTC or (followed or ownBrake<=K.ruleBrake) and closeTTC>=K.firstLapLastTTC then radarTarget=0; lift=true; cmd.throttleLimit=min(cmd.throttleLimit or 1,liftTo)
     elseif closeTTC>=K.firstLapLastTTC then radarTarget=min(radarTarget,K.radarStartBrakeMax) end
     -- 2.2.0 (banc du départ lancé : arrivée 133 km/h plus vite sur une file presque arrêtée, à 36 m, pied levé seulement) : vraie urgence, au
     -- moins K.flObstacleKmh km/h d'écart et un freinage d'au moins K.flObstacleNeed nécessaire : elle freine, autant qu'il le faut.
     if lift and close.sa>=K.flObstacleKmh then
      local need=M.neededBrake(close)
      if need>=K.flObstacleNeed then lift=false; radarTarget=need; s.radarQuickAt=now; e.stats.flObstacle=(e.stats.flObstacle or 0)+1 end
     end
     if not lift and s.radarBrake==0 then e.stats.flBrake=(e.stats.flBrake or 0)+1 end
    end

    if p.realisticPace and radarTarget>0 and not starting and not firstLap and not s.yellow and not aheadEarly
      and not e.incidents.neutral and not e.incidents.red then
     local gentle=H.craft.squeeze(a,frame.cars[close.index],closeTTC,close)
     if gentle then
      radarTarget=0; lift=true; cmd.throttleLimit=min(cmd.throttleLimit or 1,gentle)
      s.radarLift=true
     end
    end
    -- 2.1.0u (pilote : « ils ne relâchent que s'ils ne peuvent pas se décaler ou s'ils risquent un accident ») : départ
    -- agressif (s.rushFree) : un côté libre jusqu'au bord et contact à plus de K.flGuardTTC s : ni levée ni frein du
    -- radar, l'IA garde 100 % et déboîte (startDodge).
    -- 2.0.9 (relecture) : jamais derrière un envol manqué, devant un vrai obstacle (rapprochement d'au moins
    -- K.radarStraightObstacleKmh km/h) ni derrière une voiture à moins de K.flZoneGap m ; jamais sous drapeau ni en évitement.
    local rushKeep=s.startFree and (lift or radarTarget>0) and closeTTC>=K.flGuardTTC and close.sa<K.radarStraightObstacleKmh and close.gap>=K.flZoneGap
     and not H.bogging(e,close.index,now) and not s.yellow and not e.incidents.neutral and not e.incidents.red and s.state~='AVOID' and M.sideOpen(row,a,g,s)
    if rushKeep then lift=false; radarTarget=0; cmd.throttleLimit=rushThrottle; e.stats.rushKeep=(e.stats.rushKeep or 0)+dt end
    if radarTarget>0 and not lift and not starting and wont and (frame.cars[close.index].brake or 0)>=K.stopBrake then
     -- Freinage de celle de devant compris ; plafond de l'app levé (cmd.brakeHard : 60 % au plus avant, quoi que demande la règle).
     local need=min(K.radarNeedMax,M.neededBrake(close)+(frame.cars[close.index].brake or 0)*K.leadBrakeShare); if need>radarTarget then radarTarget=need; s.radarQuickAt=now end; cmd.brakeHard=true
    end
    if launch and s.radarBrake==0 and not lift and not straightHold and not rushKeep then e.startRadar=(e.startRadar or 0)+1 end
    -- Levers de pied du départ comptés (au plus un par voiture et par seconde) pour le bilan du journal.
    if lift and (now>=(s.startLiftAt or -math.huge) or s.startLiftAt-now>1) then s.startLiftAt=now+1; e.startLift=(e.startLift or 0)+1; if firstLap then e.stats.flLift=(e.stats.flLift or 0)+1 end end
    if not straightHold and not rushKeep and s.radarBrake==0 and (now>=s.radarLogAt or s.radarLogAt-now>K.radarLogPeriod) then
     s.radarLogAt=now+K.radarLogPeriod
     -- Raison d'une levée de pied ou d'un frein du départ et du premier tour, dite au journal (audit des départs réels).
     -- Beta 1.52 : calculée seulement quand la ligne est écrite.
     local why150=aheadEarly and 'freinage tot devant' or not (starting or firstLap) and '' or not straightGeom and ((starting and s.startAhead or npNear) and 'anticipation du freinage' or 'courbe')
      or close.sa>=K.radarStraightObstacleKmh and 'approche rapide' or closeTTC<K.firstLapLastTTC and string.format('contact %.1f s, dernier recours',closeTTC)
      or string.format('contact %.1f s, aucun couloir libre',closeTTC)
     U.log(e.log,now,'INFO',string.format('radar avant: %s %s derriere %s (%.0f m, %.0f km/h plus vite)%s',a.name,lift and 'leve le pied' or 'freine',frame.cars[close.index].name,close.gap,close.sa,
      (back and back.long<0 and string.format(', suiveur a %.0f m',back.gap) or '')..(why150~='' and ' ('..why150..')' or '')),i)
    end
   end
  end
 end
 M.topTrust(e,s,a,e.incidents.cars[i],frame)
 -- Course du 23 décembre à 22 h (toutes les IA à 110 %, 14 chocs appuyés) : pédale amenée à fond en 0,2 s, soit 15 m de trop à 250 km/h :
 -- K.topQuick par seconde. Aussi pendant un évitement (carambolage de la première chicane) et au premier virage.
 do local back=not s.qsOn and now-(s.qsBackAt or -math.huge)<=K.qsBackTime
  -- Neutralisation, drapeau rouge, tour de formation : l'app tient déjà les écarts. « Radar avant » décoché : rien.
  local held=e.incidents.neutral or e.incidents.red or e.incidents.formation or g.useBrakeAssist==false
  -- Départ, avant son premier freinage (premier tour attentif décoché) : jamais, comme le radar (START_LAUNCH_HELD_147 : file freinée à fond en ligne droite).
  local need=held and 0 or M.topFollow(s,a,row,frame,now,K.followAll and K.stopEnabled and profile=='C' and not firstLap and not (starting and not s.startBraked) and not M.followSkip[s.state] and (back or not M.sideOpen(row,a,g,s)),back)
  if need>0 and (a.slip or 0)>=K.mistakeSlip*0.5 then need=min(need,K.topSlipMax) end -- voiture qui glisse déjà
  -- Besoin fini : pédale relâchée aussi vite qu'elle a été prise (0,8 par seconde : 1,15 s de frein en trop, 20 km/h perdus, accordéon).
  if need<=0 and s.topHeld then s.radarBrake=max(radarTarget,s.radarBrake-K.topQuick*dt); if s.radarBrake<=radarTarget then s.topHeld=false end elseif need>0 then s.topHeld=true end
  if need>0 then cmd.brakeHard=true; cmd.brakeLead=true; e.stats.topFollow=(e.stats.topFollow or 0)+dt; s.radarBrake=max(s.radarBrake,min(need,s.radarBrake+K.topQuick*dt)); if need>radarTarget then radarTarget=need; s.radarQuickAt=now end end
 end
 if profile=='C' and K.stopEnabled and frame.started and s.state~='AVOID' then -- sous jaune aussi (17 h 16 : Martí tape Bottoms à 38 km/h derrière un tête-à-queue)
  local stop=M.stopLights(s,a,row,frame)
  if stop>0 then cmd.brakeHard=true end
  if stop>radarTarget then radarTarget=stop; s.radarQuickAt=now; e.stats.stopLights=(e.stats.stopLights or 0)+dt end
 end
 s.radarBrake=U.approach(s.radarBrake,radarTarget,(radarTarget>s.radarBrake and (s.radarQuickAt==now and K.radarQuick or K.radarApply) or K.radarRelease)*dt)
 if s.radarBrake>0 then cmd.brake=max(cmd.brake,s.radarBrake) end
 -- Freinage imposé par l'app à cette image : relu dans la pédale à l'image suivante.
 s.appBrake=g.useBrakeAssist~=false and cmd.brake or 0
 -- Départ (course) : prudence et agressivité de départ dès la grille, pleines jusqu'à la fin de l'attente (premier virage
 -- compris), puis ramenées à la normale pendant la détente ; aucun déplacement commandé d'ici là.
 if profile=='C' and (not frame.started or elapsed<startWin) then
  local relax=frame.started and (elapsed-p.startDelay)/max(0.1,startWin-p.startDelay) or 0
  local care=frame.started and s.startCare or 1
  caution=caution*U.lerp(U.lerp(1,p.startCautionMult,care),1,relax); aggression=aggression*U.lerp(U.lerp(1,p.startAggrMult,care),1,relax)
  s.laneActive=false
  -- Keep the rolling columns until the first safe merge. The default
  -- protects T1 without extending first-lap restrictions to the whole lap.
  s.filesOn=K.startFiles and (p.firstLapCare==true or
   p.startLaneHold and p.realisticPace and (e.incidents.formation and e.incidents.formationKind~='formation'
    or e.fl and e.fl.forced and e.fl.kind=='depart lance'))
   and (not frame.started or elapsed<K.startFilesMax)
  if s.state~='AVOID' then desired=(p.startLaneHold or s.filesOn) and H.laneHold(e,s,a,row,g,frame,now,i) or 0 end
  -- 2.1.0s : déboîtement au départ arrêté (startDodge), par-dessus le maintien de ligne.
  if s.state~='AVOID' and frame.started and e.launchStanding==true then local dodge=M.startDodge(e,s,a,row,g,frame,now,i,elapsed,ownBrake); if dodge then desired=dodge
   -- 2.2.0 (Spa, 23 décembre à 17 h 32 : deux files de 21 voitures, 8 m libres à l'intérieur de la Source, personne n'y va) : dernières
   -- secondes avant le premier freinage (déboîtement du départ fini, s.sdPast) : la prise d'intérieur et le couloir libre sont permis.
   elseif s.sdPast and K.qsEnabled and row.front>0 then desired=M.queueSide(e,s,a,row,g,frame,now,i,p) or desired end end
 -- Affinage 2.0.2 : deux files tenues au-delà de la fenêtre de départ, jusqu'au premier freinage (au plus
 -- K.startFilesMax s), seulement en conduite ordinaire (jamais pendant un dépassement, une cession ou un évitement).
 elseif profile=='C' and K.startFiles and s.laneActive and s.filesOn and not s.sdOn and elapsed<K.startFilesMax and (s.state=='DRIVE' or s.state=='IDLE' or s.state=='CALM') then
  desired=H.laneHold(e,s,a,row,g,frame,now,i)
 elseif profile=='C' and s.sdOn and s.state~='AVOID' then
  local dodge=M.startDodge(e,s,a,row,g,frame,now,i,elapsed,ownBrake); desired=dodge or (s.laneActive and s.lane) or desired
 -- 2.1.0u (journal du pilote : aucun déboîtement, cherché seulement dans la fenêtre de départ) : cherché aussi après,
 -- jusqu'au premier point de freinage (s.sdPast) ou K.sdMax s, en conduite ordinaire seulement.
 elseif profile=='C' and frame.started and e.launchStanding==true and elapsed<K.sdMax and not s.sdPast and (s.state=='DRIVE' or s.state=='IDLE' or s.state=='CALM') then
  local dodge=M.startDodge(e,s,a,row,g,frame,now,i,elapsed,ownBrake)
  if dodge then desired=dodge elseif not s.sdOn and (s.lane~=0 or s.laneActive) then s.lane=0; s.laneActive=false end
 -- Voiture du pilote réglée à 84 %, en tête, 23 décembre à 16 h 39 (« l'IA qui est derrière a hésité plusieurs fois à doubler […] il aurait pu
 -- doubler avant, il y a une grande file de bouchons derrière ») : dépassement lancé, 30 s dans l'aspiration sans se décaler, alors que la
 -- place à l'intérieur était libre à chaque freinage : la prise d'intérieur vaut aussi pendant une attaque encore dans la file.
 elseif profile=='C' and K.qsEnabled and frame.started and (not s.startOpen or s.sdPast) and elapsed>=K.sdArm and (s.qsOn or row.front>0) and (s.state=='DRIVE' or s.state=='IDLE' or (s.state=='OVT_IN' or s.state=='OVT_HOLD') and not s.passCornerOn and (s.qsOn or abs(s.offset)<K.qsAttackOff and (s.state=='OVT_HOLD' or now-(s.since or now)>=K.qsAttackWait) and M.stillBehind(s,row,a,frame))) then
  local side=M.queueSide(e,s,a,row,g,frame,now,i,p)
  -- Attaque encore dans l'axe de sa cible : elle freine comme un suiveur (LOCK_BRAKING_DIVE_163) ; sortie de la file : plus tard.
  if side then desired=side; if s.qsOn and not ((s.state=='OVT_IN' or s.state=='OVT_HOLD') and M.stillBehind(s,row,a,frame)) then caution=min(caution,K.openFreeCaution) end elseif s.lane~=0 or s.laneActive then s.lane=0; s.laneActive=false end
 elseif s.lane~=0 or s.laneActive then s.lane=0; s.laneActive=false
 end
 -- Beta 1.47 : premier tour attentif : agressivité au plus K.firstLapAggr de la base.
 if firstLap then aggression=min(aggression,U.lerp(aggression,s.baseAggression*K.firstLapAggr,s.flW)) end
 local allowLapse=p.lapseEnabled and (s.top or 0)<1 and not s.alongside and s.state~='DEFEND' and s.state~='YIELD_IN' and s.state~='IDLE' and s.state~='CALM'
 s.fatigue=p.enduranceOverlay and now-s.lastContact>K.fatigueTime and K.fatigueGain or 1
 -- Beta 1.60 (bus des modificateurs) : fatigue de l'humeur (src/mood.lua), jamais sous la fatigue existante.
 s.fatigue=max(s.fatigue,s.moodFatigue or 1)
 -- Beta 1.60 (pour tous, sans réglage) : aucune inattention ne commence avec une voiture collée derrière (src/rear.lua).
 -- Beta 1.62 (décision 8 du pilote) : aucune inattention ne commence en virage, au freinage, ni devant une voiture
 -- lancée qui arrive (essais, qualifications).
 -- Beta 1.62 (fusion, décision 8 complétée) : ni à K.lapseBrakeTime s d'un point de freinage connu, ni devant une
 -- voiture nettement plus rapide (K.lapseFastKmh) à moins de K.lapseRearTime s derrière. Relecture 1.62 (S10) : jugés
 -- seulement quand une inattention pourrait commencer (aucun coût à chaque image sinon).
 if now>=s.lapseAt and allowLapse and not p.measureQuiet and not s.rearClose and a.corner>=p.cornerMin and ownBrake<=K.ruleBrake
  and not (back~=nil and e.quali and e.quali.active and e.quali.push[back.index] and back.long<0 and back.gap<=max(frame.cars[back.index].speed,1)*K.qualiYieldLead)
  and not (FirstLap.nextPoint(e.fl,a,frame.length)<=max(a.speed,K.firstLapSpeedMin)*K.lapseBrakeTime)
  and not (back~=nil and back.long<0 and back.sa>=K.lapseFastKmh and back.gap<=max(frame.cars[back.index].speed,1)*K.lapseRearTime) then
  s.lapseCount=(s.lapseCount+1)%K.counterMax; Persona.nextLapse(s.persona,g.seed,i,s.lapseCount,p)
  s.lapseUntil=now+s.persona.lapseDuration; s.lapseAt=now+s.persona.lapseInterval/min(K.fatigueMax,s.fatigue)/max(0.1,1-(s.top or 0))
 end
 if s.lapseUntil>now and allowLapse then
  local ramp=min((s.persona.lapseDuration-(s.lapseUntil-now))/K.lapseRamp,(s.lapseUntil-now)/K.lapseRamp,1)
  if a.corner>=p.cornerMin and ownBrake<=K.ruleBrake then level=level*(1-s.persona.lapseDrop*max(0,ramp)) end -- Beta 1.62 : jamais en virage ni au freinage
 elseif s.lapseUntil<=now then s.lapseUntil=0 end
 -- Beta 1.62 (« sans freiner sur la trajectoire ») : drapeau bleu en attente : léger lever de pied en ligne droite
 -- seulement, jamais dans le virage ni au freinage.
 if s.bluePending and a.corner>=p.cornerMin and ownBrake<=K.ruleBrake then level=level*K.lapCornerLevel end
 -- 2.1.0s : déboîtement au départ : une voisine à hauteur ne fige pas la ligne si le côté visé est libre.
 if s.alongside and s.state~='AVOID' and not (s.sdOn and sideFree(row,s.sdSide)) then aggression=s.manual and M.aggrNative(s.manual.ag) or p.section_general and M.aggrNative(p.aggressionPct) or a.baseAggression or a.aiAggression; desired=s.qualiRoom and M.spaceBeside(e,s,a,row,g) or s.offset; if passStates[s.state] then caution=caution*K.alongsideCaution end end
 -- Beta 1.62 (journée circuit : « ne jamais coller ») : IA qui ne double pas, à moins de K.jFollowTime s derrière la
 -- voiture de devant : prudence × K.jFollowCaution, l'écart se rouvre au lieu de rester au pare-chocs.
 if profile=='J' and front and front.long>0 and front.gap>=0 and not passStates[s.state] and front.gap<max(a.speed,1)*K.jFollowTime then caution=caution*K.jFollowCaution end
 -- Sortie des stands : prudence accrue derrière une voiture proche (joueur compris).
 local pitGuard=now<s.pitGuardUntil and front and front.gap<K.pitGuardGap
 if pitGuard then caution=caution*K.pitGuardCaution; openFree=false end
 if a.brake>K.brakeEmulationPedal or not passFree and front and front.gap<K.brakeEmulationRange and front.sa/3.6>K.brakeEmulationClosing then
  -- Beta 1.60 (bus des modificateurs) : freinages plus prudents sur pneus usés (src/wear.lua), ici seulement.
  caution=caution*(1+K.brakeEmulationGain*(p.brakeZonePct-100)/100)*s.persona.brakeMargin*(s.wearBrake or 1)*(e.strategy.cars[i] and e.strategy.cars[i].outLap and K.outLapBrake or 1) -- 2.1.0 : tour de sortie, pneus froids
 end
 -- Beta 1.60 (réglage rearAwareness) : intention de la file : la voiture devant celle de devant freine, en ligne droite
 -- (hors premier tour attentif, qui a sa règle) : prudence relevée tôt.
 if p.rearAwareness and front and not firstLap and a.corner>=p.cornerMin and front.gap<K.followRange then
  local fr=e.perception.rows[front.index]; local second=fr.front>0 and fr.neighbors[fr.front] or nil
  local c2=second and second.gap<K.followRange and frame.cars[second.index] or nil
  if c2 and c2.valid and (c2.brake or 0)>K.ruleBrake and c2.speed<a.speed then caution=caution*K.intentCaution; openFree=false; s.intentAt=now end
 end
 -- Beta 1.60 (réglage passAid) : fin de l'engagement avec la tentative (ou changement de cible) ; la voiture qui tient
 -- sa ligne ne répond pas à l'accélérateur (agressivité au plus de base).
 if (s.committed or 0)>0 and not ((s.state=='OVT_IN' or s.state=='OVT_HOLD') and s.committed==s.target) then Priority.release(e,i); s.aidLogged=0 end
 if heldBy>0 then aggression=min(aggression,s.baseAggression) end
 if s.state~='DRIVE' then s.blockedYield=0 end
 if s.blockedYield>K.blockedYieldTime and back and back.gap<K.blockedYieldGap and not s.abnormal then level=level*(1-p.yieldSlowdownPct/100) end
 -- Appel de phares d'une IA réellement retenue sous son allure derrière la voiture de devant (en course : tour ou
 -- classe). Une classe rapide qui s'approche sans être gênée n'appelle pas : la lutte de la classe lente continue.
 if p.aiFlashEnabled and front and front.gap>=0 and not s.yellow and not startPhase and now-s.aiFlashAt>=K.aiFlashCooldown
  and a.kmh>K.flashSpeed and a.corner>=p.cornerMin and s.state~='IDLE' and s.state~='CALM' and s.state~='AVOID' then
  local other=frame.cars[front.index]; local otherState=e.states[front.index]
  local free=s.freePace
  local held=front.gap<K.aiFlashGap and s.stuck>=p.stuckTime and (free-other.speed)*3.6>=p.flashMinAdvantage
  local allowed=held and profile~='C'
  if held and profile=='C' then
   allowed=faster(p,s,otherState) or Classes.laps(other,a,P.relative(other,a,frame.length,s.scanRel),frame.length)>0
  end
  -- Beta 1.52 : IA pas lancée : jamais d'appel de phares à une voiture lancée devant elle (essais et qualifications).
  if allowed and qualiGuard(e,i,front.index) then allowed=false end
  -- Beta 1.54 : hors course, jamais d'appel de phares vers une cible ignorée après un échec « cible plus rapide » (elle
  -- ne lui cède plus pendant ce temps : 33 appels en 6 min à la Nordschleife le 9 novembre).
  if allowed and profile~='C' and front.index==s.passIgnore and now<s.passIgnoreUntil then allowed=false end
  -- Beta 1.55 : hors course, pas d'appel vers une voiture qui a cédé K.flashFailLimit fois sans passage, ni juste après
  -- un abandon « suiveur rapide » ou « cède à son suiveur » sur elle.
  if allowed and profile~='C' and (front.index==s.flashMute and now<s.flashMuteUntil or front.index==s.flashHoldTarget and now<s.flashHoldUntil) then allowed=false end
  if allowed and other.control and not other.player and not yieldStates[otherState.state] then
   local request=e.flash.ai[front.index]
   s.aiFlashAt=now; cmd.flashEvent=(cmd.flashEvent%K.counterMax)+1; e.stats.flash=(e.stats.flash or 0)+1
   U.log(e.log,now,'INFO',string.format('appel de phares: %s -> %s',a.name,other.name),i)
   request.source=i; request.untilTime=now+p.flashRequestTTL
   request.readyAt=now+U.clamp(otherState.persona.reaction or K.neutralReaction,K.flashReactionMin,K.flashReactionMax)
  end
 end
 -- Overtake Mode (F1 2026) : à moins de l'écart choisi derrière la voiture de devant au point de détection (fin du
 -- tour), gain de niveau dans les lignes droites du tour suivant. 2.1.0 (décision du pilote du 15 décembre : « vrai mode 3
 -- + sonde ») : voiture à plusieurs modes de déploiement MGU-K (a.mgukCount, src/snapshot.lua) : son mode le plus haut
 -- (mode « Overtake » du pack F1 2026, que le script de la voiture ne donne qu'au joueur) pendant le tour armé, écrit et
 -- rendu par src/applier.lua (cmd.ersMode) ; pas de gain de niveau pour elle. Sans modes : gain de niveau, comme avant. Coupé sous drapeau, sous la pluie, et après le départ
 -- ou une reprise tant que le leader n'a pas atteint le point de détection.
 -- F1 rules: src/f1timing.lua arms the car at the FIA detection and activation points (s.overtakeArmed, written by
 -- Power.deploy after this step, every frame). The MGU-K mode, the level fallback and their guards (local yellow, start,
 -- rain) stay those of 2.1.0; only the leader-at-detection condition belongs to the other rule sets.
 if profile=='C' and p.overtakeMode and not s.yellow and not startPhase and not e.weather.wet and (p.series=='F1' or e.drsRule.leader>=K.overtakeDetect) then
  if p.series~='F1' and s.overtakeSpline>=0 and s.overtakeSpline<K.overtakeDetect and a.spline>=K.overtakeDetect and a.spline-s.overtakeSpline<0.5 then
   s.overtakeArmed=front~=nil and a.speed>0 and front.gap/a.speed<=p.overtakeModeGap
   -- 2.1.0 (pilote, 15 déc., pack F1 2026 : « bien analyser l'overtake ») : une ligne par armement (au plus une par tour
   -- et par IA, au point de détection) et un total au bilan de course ; aucun effet sur la conduite.
   if s.overtakeArmed then
    local o=frame.cars[front.index]
    U.log(e.log,now,'INFO',string.format('overtake mode: %s arme derriere %s (%.2f s)',a.name,o and o.name or '?',front.gap/a.speed),i)
    if e.raceStats then RaceStats.overtake(e.raceStats,i) end
   end
  end
  -- Melbourne (16 déc., RSS) : voiture qui refuse le mode (src/applier.lua, cmd.ersRefused) : gain de niveau, comme sans modes.
  local ers=s.overtakeArmed and (a.mgukCount or 0)>=2 and not cmd.ersRefused
  cmd.ersMode=ers and (p.realisticPace and a.attackProgram or not p.realisticPace and a.mgukCount-1) or nil
  if s.overtakeArmed and not ers and a.corner>=p.cornerMin then level=level*(1+p.overtakeModeBoostPct/100) end
 else s.overtakeArmed=false; cmd.ersMode=nil end
 s.overtakeSpline=a.splineValid and a.spline or -1
 -- 2.1.0 (règles F1 2026, décision du pilote du 15 décembre : « Boost, attaque + défense ») : bouton Boost des IA, voiture
 -- à plusieurs modes de déploiement MGU-K, en course, hors drapeau, pluie et départ. En ligne droite, pied au plancher,
 -- pendant une attaque de l'app (états de dépassement, voiture visée devant) ou en défense (joueur, ou IA qui l'attaque,
 -- à moins de K.boostDefGap s derrière et qui se rapproche) : son mode le plus haut au plus K.boostTime s, batterie au moins
 -- K.boostCharge. Coupé au freinage, au lever de pied, batterie sous K.boostStop ; K.boostGap s entre deux. Pas pendant
 -- le tour armé de l'Overtake (même mode). Journal : une ligne au début, une à la fin (raison, batterie), total au bilan.
 if profile=='C' and not p.realisticPace and (a.mgukCount or 0)>=2 and (a.kers or -1)>=0 and not cmd.ersRefused then
  local ok=not s.yellow and not startPhase and not e.weather.wet and not e.incidents.neutral and not e.incidents.red
  -- Silverstone (16 déc., décision du pilote) : 25 Boosts sur 28 finis en moins d'une seconde (lever, freinage) : vraie
  -- ligne droite seulement (K.boostHold s pied au plancher, volant droit), assez loin du prochain freinage appris.
  if a.brake<K.drsAiBrake and a.gas>=K.boostGas and (a.cornerYaw or a.corner or 1)>=K.drsAiCorner then s.boostFlat=s.boostFlat or now else s.boostFlat=nil end
  if s.boostUntil then
   local why=now-(s.boostSeen or now)>K.boostSeenGap and 'interrompu' or not ok and 'drapeau' or a.brake>=K.drsAiBrake and 'freinage' or a.gas<K.boostLift and 'lever'
    or a.kers<K.boostStop and 'batterie' or now>=s.boostUntil and 'temps' or nil
   if why then
    U.log(e.log,now,'INFO',string.format('boost: %s fin (%s) apres %.1f s, batterie %.0f%% -> %.0f%%',a.name,why,now-(s.boostAt or now),(s.boostKers or 0)*100,a.kers*100),i)
    s.boostUntil=nil; s.boostNext=now+K.boostGap
   end
  elseif ok and not s.overtakeArmed and now>=(s.boostNext or 0) and a.kers>=K.boostCharge and a.brake<K.drsAiBrake and a.gas>=K.boostGas and a.corner>=p.cornerMin
   and s.boostFlat and now-s.boostFlat>=K.boostHold and M.boostRoom(e,s,a,now) then
   local o=nil; local kind=nil
   if passStates[s.state] and s.state~='OVT_OUT' and s.target>0 then o=frame.cars[s.target]; kind='attaque' end
   if not kind and back and a.speed>0 and back.gap/a.speed<=K.boostDefGap and back.ttc<=K.boostDefTtc then
    local bs=e.states[back.index]
    -- Décision du pilote du 16 déc. (règles F1 2026) : pas de Boost de défense contre une voiture qui a son DRS (ouvert ou disponible) quand
    -- la voiture attaquée n'a pas le sien (aéro active par le script de la voiture : les deux l'ont, rien ne change).
    local bc=frame.cars[back.index]
    if (back.index==frame.player or bs and bs.target==i and passStates[bs.state]) and not (p.overtakeMode and bc and (bc.drsActive or bc.drsAvailable) and not a.drsActive) then o=bc; kind='defense' end
   end
   if kind then
    s.boostUntil=now+K.boostTime; s.boostAt=now; s.boostKers=a.kers
    U.log(e.log,now,'INFO',string.format('boost: %s %s %s, batterie %.0f%%',a.name,kind,o and o.name or '?',a.kers*100),i)
    if e.raceStats then RaceStats.boost(e.raceStats,i,kind=='attaque') end
   end
  end
  if s.boostUntil then s.boostSeen=now; cmd.ersMode=a.mgukCount-1 end
 elseif s.boostUntil then s.boostUntil=nil; s.boostNext=now+K.boostGap end
 cmd.ersTag=cmd.ersMode and not s.overtakeArmed and 'boost' or nil
 -- Affinage 1.64 q1 : voiture attaquée et chevauchée en ligne droite : léger lever de pied, borné (H.overlapYieldOf).
 do
  local by=H.overlapYieldOf(e,s,a,row,frame,p,profile,firstLap,ownBrake,starting,i)
  if by then
   s.ovyStart=s.ovyStart or now
   if now-s.ovyStart>K.overlapYieldMax then s.ovyBlockUntil=now+K.overlapYieldHoldOff; s.ovyStart=nil
   else
    cmd.throttleLimit=min(cmd.throttleLimit or 1,1-K.overlapYieldThrottle); cmd.towPush=0 -- 2.0.8 (relecture H) : pas d'aspiration de l'app pendant la cession du chevauchement
    if not s.ovyOn then
     e.stats.overlapYield=(e.stats.overlapYield or 0)+1
     if now-(s.ovyLogAt or -math.huge)>=K.overlapYieldLogPeriod then
      s.ovyLogAt=now
      U.log(e.log,now,'INFO',string.format('chevauchement: %s laisse passer %s en ligne droite (%.0f km/h)',a.name,frame.cars[by].name,a.kmh),i)
     end
    end
   end
  else s.ovyStart=nil end
  s.ovyOn=by~=nil and s.ovyStart~=nil
 end
 -- Beta 1.59 (19i, règle de course du pilote, tous profils) : à l'entrée d'un virage (freinage ou virage), côte à côte
 -- avec une voiture (joueur compris) dont le nez est devant le sien de plus de K.cornerNoseMargin m : pas de priorité.
 -- L'IA lève le pied (K.cornerGiveLift), quitte son dépassement ou sa défense, garde son écart latéral (jamais vers
 -- l'autre, règle existante) et ne relance pas d'attaque pendant K.cornerGiveHold s ; une ligne par épisode. Nez devant
 -- ou à égalité : elle garde sa ligne. Jamais au lancement ; l'engagement sur une cession (1.59) ne passe jamais avant.
 -- Décidé à l'entrée seulement (K.cornerEntryWindow s après le début du freinage ou du virage) puis tenu tant que les
 -- deux voitures restent côte à côte : un dépassement déjà engagé dans un long virage n'est pas coupé en son milieu.
 -- Relecture 1.59 : virage ou vrai freinage seulement (K.passBrakeMax : le freinage d'AC pour garder l'écart en ligne
 -- droite n'ouvre pas d'épisode) ; épisode clos après K.cornerPhaseGap s sans virage ; une ligne et un compte par épisode.
 -- Beta 1.60 (course à Bakou : deux voitures se cédaient à tour de rôle, et la règle tournait en file derrière la
 -- voiture de sécurité) : jamais sous drapeau jaune, neutralisation ou drapeau rouge ; jamais envers une voiture qui
 -- cède déjà à celle-ci (plus bas).
 -- 2.0.6 z (passe 24, audit des lignes droites du 27 novembre : une IA à 256 km/h levait le pied dans une courbe prise à
 -- fond, 920 m avant le freinage suivant ; décision du pilote du 27 novembre) : courbe prise à fond (ni frein du pilote,
 -- point de freinage connu à au moins K.cornerFlatLead s) : pas une entrée de virage ; les deux voitures gardent leur
 -- ligne (le chevauchement en ligne droite et le duel au freinage gardent leurs règles). Point inconnu ou freinage : inchangé.
 local flatBend=false
 if K.cornerFlatLead and a.corner<p.cornerMin and ownBrake<=K.ruleBrake then
  local np=FirstLap.nextPoint(e.fl,a,frame.length); flatBend=np<math.huge and np>=max(a.speed,K.firstLapSpeedMin)*K.cornerFlatLead
 end
 -- 2.0.8-test2h26 (décision du pilote du 7 décembre, « Au braquage ») : IA engagée dans un dépassement : le freinage en
 -- ligne droite n'ouvre plus l'entrée de virage (elle a tout le freinage pour gagner sa place) ; au braquage : inchangé.
 local attacking=K.cornerAtTurnIn and profile=='C' and (s.state=='OVT_IN' or s.state=='OVT_HOLD')
 local entering=not launch and s.state~='CALM' and not s.yellow and not e.incidents.neutral and not e.incidents.red and (a.corner<p.cornerMin and not flatBend or ownBrake>=K.passBrakeMax and not attacking)
 s.cornerOut=entering and 0 or (s.cornerOut or 0)+dt
 -- Seulement entre voitures arrivées côte à côte : déjà à la hauteur l'une de l'autre au début du virage.
 if entering and not s.cornerPhase then
  s.cornerPhase=true; s.cornerCounted=false; s.cornerEntryAt=now; s.cornerPair=s.cornerPair or {}
  for k in pairs(s.cornerPair) do s.cornerPair[k]=nil end
  for j=1,row.count do local r=row.neighbors[j]; if r.alongside then s.cornerPair[r.index]=true end end
 elseif not entering and s.cornerOut>K.cornerPhaseGap then s.cornerPhase=false end
 local giveTo=0
 -- 2.0.4 (pilote, Monza, 18 novembre 11:47 : « priorite au virage » entre voitures qui rejoignent leur place) : jamais
 -- pendant la formation de la grille ni les feux d'un départ arrêté (les places décident).
 if entering and not (e.incidents.standing=='grid' or e.incidents.standing=='lights') then
  -- Beta 1.64, lot 1 (référentiel des comportements pilotes ; décision du pilote du 13 novembre) : la priorité suit le
  -- duel partagé (src/priority.lua, M.duel : repères F1, essieu avant et rétroviseur ; règle du nez quand la géométrie
  -- ou le sens du virage sont inconnus). Sens du virage lu une fois par épisode sur la piste devant ; duel enregistré
  -- pendant la fenêtre d'entrée (avant la corde) pour le jugement des contacts (src/blame.lua).
  local duel=s.duelOut; if not duel then duel={mode='nez',inside=0,a='incertain',b='incertain'}; s.duelOut=duel end
  local window=now-s.cornerEntryAt<=K.cornerEntryWindow
  for j=1,row.count do
   local r=row.neighbors[j]; local other=frame.cars[r.index]
   local held=s.cornerGiveTo==r.index or s.cornerPair[r.index] and now-s.cornerEntryAt<=K.cornerEntryWindow
   -- Vraiment côte à côte : décalées d'au moins K.nearLine m (une voiture juste devant, pare-chocs contre pare-chocs,
   -- n'est pas à côté).
   -- Affinage 1.63 (Suzuka : le meneur cédait le virage à une attardée sous drapeau bleu) : en course, jamais envers une
   -- voiture à qui l'on prend un tour (c'est elle qui cède).
   -- Relecture 1.63 (M3) : jamais envers le joueur attardé (il n'est pas piloté par l'app). (S8) Une IA à qui l'autre
   -- prend un tour lui laisse le virage même nez devant : elle lève le pied et tient sa ligne (drapeau bleu).
   local lapped=profile=='C' and leadLaps(other,a)>0
   -- 2.0.8.1 e (course du pilote du 9 décembre à Monza, Parabolica : une IA 29 km/h plus vite cédait, nez derrière, puis
   -- son nez passait devant et elle ne cédait plus ; 0,4 s après, l'autre lui cédait à son tour au gros freinage ; les deux
   -- levaient le pied, contact à 29 km/h et double tête-à-queue ; décision du pilote du même jour) : jamais envers une
   -- voiture qui vient de céder à celle-ci dans ce virage (tant que dure sa cession, s.cornerGiveUntil), pas seulement
   -- envers celle qui cède encore.
   local os=e.states[r.index]
   if held and not (profile=='C' and not other.player and leadLaps(a,other)>0) and os.cornerGiveTo~=i and not (os.cornerGaveTo==i and now<(os.cornerGiveUntil or 0)) and r.same and r.alongside and abs(r.lat)>=K.nearLine and abs(r.lat)<=g.occLatMax then
    local turn=0
    if K.duelAxles and a.axleKnown and other.axleKnown then
     if s.cornerTurnAt~=s.cornerEntryAt then s.cornerTurnAt=s.cornerEntryAt; s.cornerTurn=a.splineValid and Snapshot.turnAhead(a.spline,frame.length) or 0 end
     turn=s.cornerTurn or 0
    end
    Priority.duel(a,other,r.long,r.lat,turn,duel)
    if window and s.cornerPair[r.index] then Priority.record(s,r.index,other.identity or other.id,duel,now) end
    local gives,why=Priority.gives(duel,a,other,r.long)
    -- Affinage 1.64 n1 (Monza S18 : duels côte à côte finis en tête-à-queue à l'entrée d'Ascari et de la première chicane) :
    -- en course hors premier tour, au gros freinage (chicane, virage lent), la voiture sans droit à l'espace cède aussi à
    -- l'extérieur (les deux trajectoires s'y croisent) ; en courbe rapide, elle garde sa ligne comme avant.
    if not gives and K.duelConcede and profile=='C' and not firstLap and ownBrake>=K.duelHeavyBrake and Priority.yields(duel) then gives=true; why='chicane' end
    if lapped or gives then
     giveTo=r.index; s.cornerGiveBlue=lapped; s.cornerGiveMode=why or 'nez'
     break
    end
   end
  end
 end
 if giveTo>0 then
  -- Le dépassement n'est quitté que si la voiture prioritaire est sa cible (une autre voiture à côté : lever de pied et
  -- écart tenu seulement ; la cible, plus loin devant, n'est pas en cause).
  if passStates[s.state] and s.state~='OVT_OUT' and giveTo==s.target then transition(e,s,'OVT_OUT','corner_priority',now); desired=s.offset
  elseif passStates[s.state] and s.state~='OVT_OUT' then desired=s.offset
  elseif s.state=='DEFEND' then transition(e,s,'DRIVE','corner_priority',now); desired=s.offset end
  -- Lever de pied seulement sans voiture à moins de K.cornerGiveBackGap m derrière (jamais de coupure devant elle).
  -- Affinage 1.64 n1 : cession au gros freinage : lever de pied plus franc, prudence relevée (freine plus tôt, se range
  -- derrière) pendant K.duelConcedeTime s, pas de nouvelle attaque pendant K.duelConcedeHold s.
  local concede=K.duelConcede and profile=='C' and not firstLap and not s.cornerGiveBlue and (s.cornerGiveMode=='chicane' or ownBrake>=K.duelHeavyBrake)
  s.cornerGiveUntil=now+(concede and K.duelConcedeHold or K.cornerGiveHold); s.cornerGaveTo=giveTo
  if concede then s.duelConcedeUntil=now+K.duelConcedeTime end
  if s.cornerGiveTo~=giveTo then
   s.cornerGiveTo=giveTo
   if not s.cornerCounted then
    s.cornerCounted=true; e.stats.cornerGive=(e.stats.cornerGive or 0)+1
    -- Beta 1.64, lot 1 : repères F1 (essieux) ou règle du nez (géométrie ou sens du virage inconnus).
    local axes=not s.cornerGiveBlue and s.cornerGiveMode=='interieur'
    if concede then e.stats.duelConcede=(e.stats.duelConcede or 0)+1 end
    if axes then e.stats.duelAxes=(e.stats.duelAxes or 0)+1 end
    -- 2.0.6 z (passe 24, même audit : 52 lignes en 100 s, les mêmes paires toutes les 1 à 6 s dans un bouchon à 30 km/h) :
    -- même paire revue moins de K.cornerLogGap s après sa dernière cession (fenêtre glissante) : pas de nouvelle ligne ;
    -- au plus une ligne toutes les K.cornerLogMin s par IA. Les comptes (cornerGive, duelConcede, duelAxes) inchangés.
    local again=s.cornerLogTo==giveTo and now-(s.cornerLogAt or -math.huge)<K.cornerLogGap
    s.cornerLogTo=giveTo; s.cornerLogAt=now
    if not again and now-(s.cornerLineAt or -math.huge)>=K.cornerLogMin then s.cornerLineAt=now
    U.log(e.log,now,'INFO',string.format(s.cornerGiveBlue and 'priorite au virage: %s cede a %s (drapeau bleu)' or s.cornerGiveMode=='chicane' and 'priorite au virage: %s cede a %s (freinage, sans droit a l espace)' or axes and 'priorite au virage: %s cede a %s (interieur sans droit a l espace)' or 'priorite au virage: %s cede a %s (nez derriere)',a.name,frame.cars[giveTo].name),i)
    end
   end
  end
 else s.cornerGiveTo=0 end
 -- Affinage 1.64 n1 : la voiture qui a le droit ne tasse jamais l'autre : écart latéral tenu tant qu'une voiture lui cède
 -- à côté (jusqu'à la sortie de l'épisode).
 if K.duelConcede and profile=='C' and entering and giveTo==0 then for j=1,row.count do local r=row.neighbors[j]; local os=e.states[r.index]; if r.alongside and os and os.cornerGiveTo==i then desired=s.offset; s.holdWhy='duel'; s.duelKeepRoom=now; break end end end
 -- Lever de pied progressif (K.cornerLiftRate par seconde, à l'aller comme au retour), jamais avec une voiture à moins
 -- de K.cornerGiveBackGap m derrière (jamais de coupure devant elle).
 local liftTo=giveTo>0 and not (back and back.gap<K.cornerGiveBackGap) and (now<(s.duelConcedeUntil or 0) and K.duelConcedeLift or K.cornerGiveLift) or 1
 s.cornerLift=U.approach(s.cornerLift or 1,liftTo,K.cornerLiftRate*dt)
 if s.cornerLift<1 then cmd.throttleLimit=min(cmd.throttleLimit or 1,s.cornerLift) end
 -- 2.2.0 (Formule 1 à Spa, 23 et 24 décembre : cinq tête-à-queue à deux de front dans la chicane des Combes, 2 s après « priorité au virage ») :
 -- lever le pied ne change rien quand il l'est déjà, au freinage : celle qui cède freine un peu (K.cornerGiveBrake) tant qu'elle est encore à
 -- côté et ne perd pas au moins K.cornerGiveDrop km/h sur l'autre. Jamais avec une voiture à moins de K.giveBrakeBack m derrière elle : la
 -- limite du lever de pied (20 m) l'annulait presque toujours en peloton. Quatorze courses à Monza, Lesmo et Ascari : entrées de front, 14 %
 -- d'accidents ou de sorties (31 % à 110 %), contre 3 % seule. Virage rapide à venir : frein plus franc (K.giveBrakeFast).
 if giveTo>0 and profile=='C' and frame.started and not (back and back.gap<(firstLap and K.cornerGiveBackGap or K.giveBrakeBack)) and a.kmh>K.cornerGiveBrakeKmh then -- premier tour : comme avant (START_SCENES_147, vague de freinage)
  for j=1,row.count do
   local r=row.neighbors[j]
   if r.index==giveTo then
    local b=frame.cars[giveTo]
    -- Reprise à la moitié de l'écart seulement (sinon frein et relâché à chaque image autour du seuil).
    s.giveOn=g.useBrakeAssist~=false and abs(r.long or 0)<((a.length or K.length)+(b.length or K.length))*0.5+0.5 and a.kmh>b.kmh-(s.giveOn and K.cornerGiveDrop or K.cornerGiveDrop*0.5)
    cmd.brakeGive=s.giveOn or nil
    if s.giveOn then cmd.brake=max(cmd.brake,K.cornerGiveBrake*(a.kmh>=K.giveBrakeFastKmh and K.giveBrakeFast or 1)); s.appBrake=max(s.appBrake or 0,cmd.brake); e.stats.giveBrake=(e.stats.giveBrake or 0)+dt end
    break
   end
  end
 end
 -- 2.2.0 (MX-5 au Red Bull Ring, 23 décembre à 15 h 55 : IA qui sort de la file vers les 7 m libres, à 4 m de sa trajectoire avant
 -- comme après : décalage figé dès le freinage, là où les bouchons se forment) : voiture sortie d'une file : elle va au bout tant que
 -- son freinage n'est pas à fond (K.qsBrakeMax) et qu'elle ne glisse pas ; en virage, dans un bouchon seulement (M.jammed). Dépassement
 -- engagé : pareil (16 h 32 : Lopez « prend l'intérieur » du leader, figé dans son axe par son freinage : choc à 20 km/h, tête-à-queue).
 local spread=profile=='C' and (s.qsOn==true or (s.state=='OVT_IN' or s.state=='OVT_HOLD') and (M.jammed(a) or a.corner>=K.returnCornerMin)) and ownBrake<K.qsBrakeMax and (a.slip or 0)<K.mistakeSlip*0.5 and (frame.wet or 0)<K.openFreeWet -- piste mouillée : ligne tenue au freinage, comme avant
 -- Beta 1.59 : hors course, dépassement d'une voiture lente ou du joueur rangé lancé malgré le freinage d'AC pour garder
 -- l'écart : écart latéral permis en ligne droite (sinon la tentative restait figée derrière).
 if braking and not spread and s.state~='AVOID' and s.state~='CALM' and not (s.passBrakeFree and passStates[s.state] and profile~='C' and a.corner>=p.cornerMin and ownBrake<K.passBrakeMax) then desired=s.offset; s.holdWhy='freinage' end
 if s.zone.noYield and yieldStates[s.state] or s.zone.noOvertake and passStates[s.state] then desired=s.base end
 if a.corner<K.returnCornerMin and not (spread and M.jammed(a)) and (s.state=='YIELD_OUT' or s.state=='OVT_OUT' or s.state=='DRIVE') then desired=s.offset; s.holdWhy='virage' end
 if s.state=='IDLE' then desired=s.laneActive and s.lane or 0; s.confirm=0; s.pendingAt=0 end
 if frame.length<=0 or not a.splineValid then desired=0 end
 -- Repos anti-zigzag : jamais au détriment d'un évitement ou d'une récupération en cours.
 -- Beta 1.47 : jamais au détriment d'un drapeau bleu (céder au plus rapide passe avant le plafond).
 if now<s.driveUntil and s.state~='AVOID' and s.state~='CALM' and not (s.yieldBlue and yieldStates[s.state]) then desired=0; if s.state~='IDLE' then transition(e,s,'DRIVE','direction_limit',now) end end
 if rearLeft or rearRight then
  local move=(s.laneActive and desired or M.reachable(s,a,p,g,desired))-s.offset
  if (move<-K.rearLogMove and rearLeft or move>K.rearLogMove and rearRight) and (now>=(s.rearLogAt or -math.huge) or s.rearLogAt-now>K.defenseLogGap) then
   s.rearLogAt=now+K.defenseLogGap; e.stats.rearSide=(e.stats.rearSide or 0)+1
   local by=frame.cars[s.rearSideBy or 0]
   -- 2.0.6 (passe 33) : cession à une voiture lancée (essais, qualifications) : l'IA tient son écart de cession, aucun
   -- mouvement vers la voiture qui arrive ; elle ne garde pas sa ligne : ligne de la cession.
   if K.qualiOutYield and s.yieldQuali and yieldStates[s.state] and profile~='C' then
    U.log(e.log,now,'INFO',string.format('cession: %s garde son ecart, %s arrive derriere (%.0f m, +%.0f km/h)',a.name,by and by.name or '?',(s.rearSideIn or 0)*(s.rearSideSa or 0)/3.6,s.rearSideSa or 0),i)
   else
   U.log(e.log,now,'INFO',string.format('conscience arriere: %s garde sa ligne, %s arrive cote %s (dans %.1f s, +%.0f km/h)',a.name,by and by.name or '?',move*g.offsetSign<0 and 'gauche' or 'droit',s.rearSideIn or 0,s.rearSideSa or 0),i)
   end
  end
 end
 -- Beta 1.60 : décalage de la cession relevé pour la ligne « cession finie » (voulu, permis par la largeur, atteint).
 local yielding=s.state=='YIELD_IN' or s.state=='YIELD_HOLD'
 if yielding and desired~=0 then
  local allowed=abs(M.reachable(s,a,p,g,desired))
  s.yWant=max(s.yWant or 0,abs(desired))
  if not s.yBound or allowed<s.yBound then s.yBound=allowed end
 end
 local passing=s.state=='OVT_IN' or s.state=='OVT_HOLD'
 if passing and desired~=0 then
  local allowed=abs(M.reachable(s,a,p,g,desired))
  s.pWant=max(s.pWant or 0,abs(desired)); if not s.pBound or allowed<s.pBound then s.pBound=allowed end
 end
 -- Affinage 1.63 (Sepang, 13 novembre : voitures endommagées à 30-60 km/h sur la trajectoire, le trafic rapide freiné
 -- derrière elles ; consigne du pilote : « toujours sur le bas-côté, hors trajectoire, ne jamais gêner ») : IA
 -- anormalement lente tenue au bord (décalage maximal permis, borne des manœuvres) tant qu'elle reste lente, en
 -- conduite comme en cession ; côté choisi une fois par épisode (celui qui laisse le plus de place : le plus loin de la
 -- trajectoire) ; jamais vers un côté occupé (décalage tenu), jamais pendant un freinage.
 s.edgePin=false
 if K.slowEdgePin and s.abnormal==true and frame.length>0 and a.splineValid and g.offsetSign~=0 and not a.pit and (s.state=='DRIVE' or yieldStates[s.state]) then
  if (s.edgeSide or 0)==0 then
   local rl,rr=sideRoom(s,a,p,g,-1),sideRoom(s,a,p,g,1)
   if rl and rr then
    s.edgeSide=rr>=rl and 1 or -1
    e.stats.slowEdge=(e.stats.slowEdge or 0)+1
    U.log(e.log,now,'INFO',string.format('IA lente: %s se range au bord (%.0f km/h, cote %s, %.1f m de place)',a.name,a.kmh,s.edgeSide*g.offsetSign>0 and 'droit' or 'gauche',max(rl,rr)),i)
   end
  end
  if (s.edgeSide or 0)~=0 then
   s.edgePin=true
   if not braking then
    local pin=s.edgeSide*p.maxSideOffset
    if sideFree(row,s.edgeSide) then desired=pin else desired=s.offset; s.holdWhy='bord' end
   end
  end
 elseif s.abnormal~=true then s.edgeSide=0 end
 if cmd.edgeOffset then desired=cmd.edgeOffset; s.holdWhy='retour en piste' end
 cmd.offset=M.lateral(s,desired,row,a,p,g,dt,now)
 M.lineReturn(e,s,a,row,frame,g,profile,now,dt,ownBrake,i,cmd)
 if cmd.lineStrict then s.holdWhy='retour a la ligne' end
 if s.holdWhy and abs(cmd.offset)>=K.offsetWhyMin then s.offsetWhy=s.holdWhy; s.offsetWhyAt=now end
 -- Plus grand décalage atteint : côté réel (signe écrit : décalage × offsetSign, positif à droite), mètres dans l'échelle
 -- de ce côté, largeurs de piste à cet instant.
 if yielding and s.yWant and abs(s.offset)>(s.yPeak or 0) then
  local right=s.offset*g.offsetSign>0
  s.yPeak=abs(s.offset); s.yRightSide=right; s.yLeft=a.leftWidth or 0; s.yRight=a.rightWidth or 0; s.yPeakM=s.yPeak*(right and s.yRight or s.yLeft)
 end
 if passing and s.pWant and abs(s.offset)>(s.pPeak or 0) then
  local right=s.offset*g.offsetSign>0
  s.pPeak=abs(s.offset); s.pPeakRight=right; s.pPeakM=s.pPeak*(right and (a.rightWidth or 0) or (a.leftWidth or 0))
 end
 if s.newDirectionLimit then s.newDirectionLimit=false; e.stats.limit=(e.stats.limit or 0)+1; U.log(e.log,now,'WARN',H.limitText(s,now),i) end
 -- Beta 1.31 (têtes-à-queue répétés aux mêmes freinages en descente, Acque Minerali et Rivazza) : en freinage ou en
 -- virage, jamais moins prudente ni plus agressive que sa base. L'aspiration, le dépassement et la poursuite
 -- abaissaient la prudence, lissée sur 0,4 s, jusque dans le freinage. Remontée rapide de la prudence.
 -- Même affinage (séance de Spa à 20 h 47, aide au dépassement engagée : prudence 1,5 à 3,1 à 5–6 m d'une cible écartée
 -- de 3 à 4,5 m, « sans progrès » au bout de 10 à 24 s) : cible décalée, prudence au plus K.passFreeCaution (1 = native) après toutes
 -- les autres règles de la ligne droite ; au freinage et en virage elle remonte à sa base (règle de la Beta 1.31, juste après).
 local protect=ownBrake>K.ruleBrake or a.corner<p.cornerMin
 -- Affinage 1.62 (12 novembre, « à fond du côté libre ») : attaquant décalé de sa cible, en courbe sans freiner : la
 -- prudence ne remonte plus à la base du profil (1,6 à 2,2 hors course : AC gardait ses distances à côté de la cible),
 -- seulement à K.passFreeCornerCaution au plus ; au freinage, la règle de la Beta 1.31 reste entière.
 -- Affinage 1.63 w2 : attaque au freinage en ligne droite (avant le braquage) : plancher abaissé à K.diveCautionShare de la base
 -- (il freine un peu plus tard que la cible) ; en virage et partout ailleurs, la règle de la Beta 1.31 reste entière.
 local floorCaution=K.diveCautionShare and s.diveNow==now and a.corner>=K.diveCorner and s.baseCaution*K.diveCautionShare or s.baseCaution
 if protect then caution=max(caution,passFree and ownBrake<=K.ruleBrake and min(floorCaution,K.passFreeCornerCaution) or floorCaution); aggression=min(aggression,s.baseAggression) end
 -- Relecture de la nuit du 23 décembre : seule la prudence de suivi est retirée. Sortie des stands, deuxième voiture au frein, voiture
 -- qui se rapproche vite, évitement, calme après un contact, cession et joueur devant : leur prudence reste entière.
 if openFree and front.index~=frame.player and not yieldStates[s.state] and s.state~='AVOID' and s.state~='CALM' then caution=min(caution,K.openFreeCaution) end
 if s.hunt and s.state~='AVOID' and s.state~='CALM' and not yieldStates[s.state] then aggression=aggression*K.huntAggression end -- plafonnée plus bas (aggrMax)
 if passStates[s.state] or yieldStates[s.state] or s.state=='DEFEND' then s.maneuverAt=now end
 -- Beta 1.42 AERO : air sale, accélérateur limité (au plus dirtyAirLiftPct % de moins) ; épisodes comptés.
 if s.dirty>0 then
  cmd.throttleLimit=min(cmd.throttleLimit or 1,1-p.dirtyAirLiftPct/100*s.dirty)
  if not s.dirtyBefore then e.stats.dirtyAir=(e.stats.dirtyAir or 0)+1 end
  if e.runtimeG.debugLog and s.dirtyLogWait<=0 and front then
   s.dirtyLogWait=K.dirtyLogPeriod
   U.log(e.log,now,'DEBUG',string.format('air sale: %s derriere %s (%.0f m)',a.name,frame.cars[front.index].name,front.gap),i)
  end
 end
 s.dirtyBefore=s.dirty>0
 -- Beta 1.47 : premier tour attentif : prudence d'ensemble plafonnée à K.firstLapCautionMax fois la prudence de base
 -- (départ, suivi, radar et freinage cumulés montaient à 3 ou 4 : peloton au pas à l'entrée du premier virage), hors
 -- drapeau jaune, neutralisation et drapeau rouge.
 if s.hotspot then caution=caution*K.hotspotCaution end
 -- Beta 1.59 : plafond gardé sous un drapeau jaune local (la limite de la zone suffit) ; levé seulement sous neutralisation
 -- et drapeau rouge. Sous K.firstLapFloorPct de l'allure apprise à cet endroit (hors évitement et retour au calme) : plus
 -- de prudence ajoutée à une voiture déjà très lente.
 if firstLap and not e.incidents.neutral and not e.incidents.red then
  caution=min(caution,U.lerp(caution,s.baseCaution*K.firstLapCautionMax,s.flW))
  if not s.yellow and s.state~='AVOID' and s.state~='CALM' then
   local pace=Delta.pace(e.delta,e.states,i,Delta.bin(a.spline,e.delta.bins),p.multiClass)
   -- Beta 1.59 (relecture) : allure inconnue (premier tour) : K.yellowUnknownPct de la vitesse maximale vue.
   if pace<=0 then pace=K.yellowUnknownPct*(s.topKmh or 0)/3.6 end
   if pace>K.firstLapFloorMinKmh/3.6 and a.speed<K.firstLapFloorPct*pace then caution=min(caution,U.lerp(caution,s.baseCaution,s.flW)) end
  end
 end
 if s.closeIn then caution=min(caution,K.closeInCaution); aggression=max(aggression,s.baseAggression or aggression) end
 -- Affinage 2.0.4 (pilote : rangées à 2 ou 3 m au départ lancé ; l'IA d'AC garde d'elle-même un écart de suivi qui
 -- grandit avec la prudence) : paire formée pendant l'appel des files : prudence K.rollCaution au plus, agressivité
 -- K.rollAggression au moins (allure toujours bornée par la file de l'app).
 if s.rollPaired and e.incidents.rollCall and K.rollCaution then caution=min(caution,K.rollCaution); aggression=max(aggression,K.rollAggression) end
 -- Affinage 1.64 n1 : cession au gros freinage : prudence relevée (freine plus tôt et se range derrière).
 if now<(s.duelConcedeUntil or 0) then caution=max(caution,(s.baseCaution or caution)*K.duelConcedeCaution) end
 -- 2.0.8 (Spa, 5 décembre au soir, replay : aux Combes, l'IA d'AC sur la trajectoire, avec une voiture à côté au
 -- freinage, freinait trop peu : 178 km/h à 2 390 m contre 143 à 172 à ses autres tours, sortie à plus de 8 m de la
 -- trajectoire puis tête-à-queue ; 8 tête-à-queue à cet endroit dans la journée, toujours avec une voiture à côté ;
 -- décision du pilote du 5 décembre au soir) : en course, tour bouclé, au-dessus de K.duelDefSpeed km/h, une IA qui
 -- aborde un freinage (point connu à moins de K.duelDefLead s, ou freinage d'elle-même au-delà de K.duelHeavyBrake)
 -- avec une voiture à côté, à son niveau ou derrière (jusqu'à K.duelDefBehind m), décalée de K.duelDefLat à
 -- g.occLatMax m : prudence ×K.duelDefCaution jusqu'à la fin du freinage (K.duelDefHold s après la dernière image où la
 -- voiture est encore à côté). Seule : rien ne change.
 -- 2.0.8 (relecture B) : premier tour de course après le tour de formation exclu (e.lapBase) ; épisode commencé au-dessus
 -- de K.duelDefSpeed km/h, tenu jusqu'à la fin du freinage même plus lent (avant : coupé à 120 km/h en plein freinage).
 -- 2.1.0 (décision du pilote du 15 décembre, course de Spa à 07:25 : « defense au freinage » de Button et Karthikeyan
 -- dans la file de la voiture de sécurité, au dernier tour) : jamais sous neutralisation ni drapeau rouge.
 if K.duelDefend and profile=='C' and not firstLap and not e.incidents.formation and not e.incidents.neutral and not e.incidents.red and a.lapValid and (a.lap or 0)>=1 and (e.lapBase==nil or (a.lap or 0)>=1+(e.lapBase[i] or 0)) and (a.kmh>K.duelDefSpeed or now<(s.duelDefUntil or 0)) then
  local into=ownBrake>=K.duelHeavyBrake or now<(s.duelDefUntil or 0) and ownBrake>K.ruleBrake
  if not into and a.kmh>K.duelDefSpeed then local np=FirstLap.nextPoint(e.fl,a,frame.length); into=np<math.huge and np<=a.speed*K.duelDefLead end
  if into then
   for j=1,row.count do
    local r=row.neighbors[j]; local oc=frame.cars[r.index]
    -- 2.0.8 (décision du pilote du 6 décembre, B2 ; Spa test2e : prudence donnée à une voiture qui prenait un tour à
    -- Laivola, qui cédait sur drapeau bleu, puis tête-à-queue aux Combes) : adversaire direct seulement (même tour, même
    -- classe, ni voiture de sécurité ni voiture aux stands : rival) ; le joueur compte (décision du pilote, G10).
    -- 2.1.0 (décision du pilote du 15 décembre, Imola : Ralf Schumacher défend au freinage contre Trulli) : jamais contre
    -- son coéquipier (M.isMate), comme les autres défenses.
    if r.same and oc and oc.valid and not oc.pit and (oc.kmh or 0)>=a.kmh*0.5 and abs(r.lat)>=K.duelDefLat and abs(r.lat)<=g.occLatMax and r.long<=0 and r.long>=-K.duelDefBehind and rival(e,s,a,r,p,frame) and not M.isMate(e,i,r.index) and not M.cedesTo(e,r.index,i,now) and not crossedDefence(e,s,i,r.index,now) then
     if now>=(s.duelDefUntil or 0) and now-(s.duelDefAt or -math.huge)>=K.duelDefLogGap then -- 2.0.8 (relecture G) : un épisode par freinage
      e.stats.duelDefend=(e.stats.duelDefend or 0)+1
      U.log(e.log,now,'INFO',string.format('defense au freinage: %s freine plus tot, %s a cote (%.1f m de cote, %.0f m derriere)',a.name,oc.name,abs(r.lat),-r.long),i)
     end
     -- 2.0.8 (relecture t3) : écart compté depuis la dernière image à côté (avant : depuis le début de l'épisode ; un long
     -- freinage, voiture à côté autour de K.duelDefBehind m, comptait deux épisodes).
     s.duelDefAt=now; s.duelDefUntil=now+K.duelDefHold; s.duelDefVs=r.index; break
    end
   end
  end
 end
 M.duelDefLift(e,s,a,i,now)
 if now<(s.duelDefUntil or 0) then caution=max(caution,(s.baseCaution or caution)*K.duelDefCaution) end
 local tau=s.state=='CALM' or s.state=='AVOID'
 tau=tau and K.fastModulatorTau or s.state=='YIELD_OUT' and K.yieldRecoveryTau or s.yieldBlue and yieldStates[s.state] and K.blueRecoveryTau or K.modulatorTau
 -- 2.0.6 w (passe 21, course du 26 novembre : carambolage du premier tour, voitures coupées à 45 % en moins d'une demi-
 -- seconde devant des voitures plus rapides, chocs par l'arrière ; décision du pilote du 26 novembre) : premier tour
 -- attentif, évitement d'un vrai obstacle, voiture plus rapide juste derrière (même règle que le « jaune progressif » :
 -- à moins de K.yellowRearWatch m, au moins K.yellowRearSa km/h plus vite, jamais le joueur) : niveau coupé en douceur
 -- (K.modulatorTau au lieu de K.fastModulatorTau) ; agressivité, prudence et radar inchangés.
 local levelTau=tau
 -- 2.0.8.1 d (A) : maintien du niveau fini dans l'épisode d'évitement : baisse en douceur (K.modulatorTau).
 if s.state=='AVOID' and s.avoidKeepFor~=nil and not s.avoidKeepNow then levelTau=max(levelTau,K.modulatorTau) end
 if s.state=='AVOID' and firstLap then
  local rb=row.back>0 and row.neighbors[row.back] or nil
  if rb and rb.gap>=0 and rb.gap<K.yellowRearWatch and rb.sa>=K.yellowRearSa and not frame.cars[rb.index].player then levelTau=K.modulatorTau end
 end
 -- 2.1.0u : départ agressif : peloton au niveau du meilleur (rapport niveau le plus haut / niveau de base de l'IA).
 -- 2.0.9 (relecture) : départs agressif et normal jamais sous drapeau jaune, neutralisation, drapeau rouge ni évitement.
 local startOk=not s.yellow and not e.incidents.neutral and not e.incidents.red and s.state~='AVOID'
 -- Realistic pace: no field-level bonus at the aggressive start. Off: the 2.1.0 rule, word for word.
 if not p.realisticPace then
 if s.rushFree and startOk and (s.rushBase or 0)>0 and (e.rushTop or 0)>0 then level=level*max(1,e.rushTop/s.rushBase)*(1+K.rushLevelAdd) end
 end
 if s.rushFree then e.rushTopMax=max(e.rushTopMax or 0,e.rushTop or 0) end
 if K.wakeLevel>0 then local w=M.wakeLift(e,s,a,row,frame,now,p); s.wakeNear=w/(1-(w<1 and s.top or 0)*K.topFastEase)<=1-K.wakeLevel*(K.wakeGap-K.wakeCareGap)/(K.wakeGap-K.wakeFull)+1e-9; if w<1 then level=level*w; e.stats.wakeLift=(e.stats.wakeLift or 0)+dt end end
 cmd.level=U.ema(cmd.level,U.clamp(level,K.minNativeLevel,K.nativeLevelMax),dt,levelTau)
 -- 2.1.0 : réglage au-delà de 100 % (jusqu'à 105 %) : plafond relevé jusqu'à K.aggrCeil ; 100 % et moins : inchangé.
 -- Départ agressif : borne relevée à K.rushAggrMax au tour 1 (2.0.9 : jamais plus bas que celle du réglage).
 local pct=s.manual and s.manual.ag or p.section_general and p.aggressionPct or 0
 local aggrMax=max(K.maxAggression,M.aggrNative(pct))
 if (s.top or 0)>0 then aggrMax=max(aggrMax,U.lerp(K.maxAggression,K.aggrCeil,s.top)) end -- 2.2.0 : niveau au-delà de 100 %
 if rush>0 and (frame.cars[i].lap or 0)<1+(e.lapBase and e.lapBase[i] or 0) then aggrMax=max(aggrMax,K.rushAggrMax) end
 if s.softFree then caution=caution*(1+K.softCautionAdd) end
 -- 2.1.0w : départ normal, un peu plus franc dans la même fenêtre (sauf danger au radar, comme l'agressif). 2.0.9 (tests
 -- complets, FIRST_LAP_LAP2_UNCHANGED_147) : jamais pendant le premier tour attentif (réglage coché : son plafond gagne).
 if s.startFree and startOk and not s.rushFree and not ((s.radarBrake or 0)>0) and not firstLap then caution=caution*(1-K.normalCautionCut); aggression=aggression*(1+K.normalAggrAdd) end
 if s.rushFree and startOk then
  local front=row.front>0 and row.neighbors[row.front] or nil
  local danger=(s.radarBrake or 0)>0 or front and front.ttc<K.flGuardTTC
  if not danger then caution=min(caution,K.rushCaution); aggression=max(aggression,aggrMax) end
 end
 if M.startOpen(e,s,a,row,frame,now,i,startOk and s.state~='CALM') then caution=min(caution,K.rushCaution); cmd.caution=min(cmd.caution,K.rushCaution)
 elseif M.flatOut(e,s,a,row,frame,now,i,startOk and s.state~='CALM' and not yieldStates[s.state] and not pitGuard,ownBrake) then caution=min(caution,K.rushCaution) end
 -- 2.2.0 (Monza, 24 décembre à 3 h 45 : trois tête-à-queue sur quatre après une touchette de 1 à 24 km/h au second Lesmo et à Ascari, voitures nez
 -- à la file) : collée à moins de K.wakeCareGap m dans un virage rapide (M.wakeLift) : prudence de suivi relevée, donc un peu plus d'écart.
 if s.wakeNear and not s.startOpen then caution=max(caution,(s.baseCaution or 1)*K.wakeCaution) end
 -- En dépassement, dès que l'IA freine elle-même ou tourne : prudence de base gardée (CAUTION_BRAKING_131, série complète du 24 décembre).
 if not (protect and M.followSkip[s.state]) and M.farAhead(e,s,a,row,frame) then caution=min(caution,K.farCaution); e.stats.farCaution=(e.stats.farCaution or 0)+dt end
 cmd.aggression=U.ema(cmd.aggression,U.clamp(aggression,0,aggrMax),dt,aggression<cmd.aggression and protect and K.fastModulatorTau or tau)
 cmd.caution=U.ema(cmd.caution,U.clamp(caution,K.minCaution,K.maxCaution),dt,caution>cmd.caution and (protect or now-(s.closeInOffAt or -math.huge)<=K.closeInReleaseTime or now-max(s.startOpenOffAt or -math.huge,s.startOpenOffTau or -math.huge)<=K.startOpenLead) and K.fastModulatorTau or tau)
 -- Affinage 1.63 w3 (session 4) : fin du rapprochement : prudence de suivi rendue d'un coup (pas de remontée lissée).
 if (s.closeInOffAt==now or s.startOpenOffTau==now) and caution>cmd.caution then -- 2.2.0 : fin de la règle « à fond » : prudence rendue aussitôt aussi
  cmd.caution=U.clamp(caution,K.minCaution,K.maxCaution) end
 -- Affinage 1.64 o1 (Monza, session 19 : glissades en courbe, aussi en attaque ; suivis à niveau 1,04-1,06 et prudence
 -- 0,65-0,77 à 78-217 km/h) : en virage (a.corner sous K.passCornerC), jamais moins de K.cornerCautionMin de prudence (au
 -- plus sa prudence de base) ; la prudence basse du rapprochement reste en ligne droite.
 -- 2.0.6 (passe 34, essai du pilote du 30 novembre : réglage à 110 %, 103 % dans chaque virage ; décision « supprimer le
 -- plafond ») : plus de plafond de NIVEAU en virage (K.cornerLevelMax retiré) : le niveau réglé s'applique sur tout le
 -- tour, poussées comprises, jusqu'à la borne de l'écriture (K.nativeLevelMax). Le plancher de prudence reste.
 local leaving=M.cornerExit(s,a,dt); s.leavingCorner=leaving
 if K.cornerGuardEnabled and (a.corner or 1)<K.passCornerC and not a.player and not s.startOpen then -- 2.2.0 : jamais dans la ligne droite du départ
  local floorC=min(K.cornerCautionMin,s.baseCaution or K.cornerCautionMin)
  -- 2.2.0 (le pilote, 23 décembre : « c'est souvent en sortie de virage qu'il ralentit et qu'il hésite. Sortie de virage, c'est plein gaz ») :
  -- MX-5, 15 h 14 : freinée de 60 à 48 km/h pour une voiture 8 m devant mais 3 m sur le côté. Voiture qui ressort du virage (M.cornerExit),
  -- règle « à fond » active, sans glisse : plus de plancher.
  if s.flatOn and leaving and (a.slip or 0)<K.mistakeSlip*0.5 and M.clearAhead(row,a) then floorC=K.minCaution end -- jamais derrière une voiture dans l'axe
  if cmd.caution<floorC then cmd.caution=floorC; e.stats.cornerCautionFloor=(e.stats.cornerCautionFloor or 0)+dt end -- 2.0.6 (passe 34) : temps (s), résumé de la minute
 end
 -- 2.2.0 (départ lancé du 23 décembre à 18 h 35 : rangées à 4 à 6 m, limite de l'app 58 à 62 km/h derrière une voiture à 52 : l'IA d'AC garde sa
 -- propre distance, qui grandit avec la prudence) : dernière ligne droite des deux files : prudence K.rollCautionTight ; l'allure reste
 -- bornée par la file de l'app (place voulue à K.rollRowTight m).
 -- Marque lue par src/applier.lua (la commande elle-même garde ses bornes).
 cmd.rollTight=s.rollPaired==true and e.incidents.rollCall==true and M.rowTightOn(e.incidents,a)
 cmd.levelOwned=p.section_general or abs(cmd.level-(a.baseLevel or a.aiLevel))>=K.levelEpsilon
 cmd.aggressionOwned=p.section_general or abs(cmd.aggression-(a.baseAggression or a.aiAggression))>=K.aggrEpsilon
 cmd.cautionOwned=p.section_general or abs(cmd.caution-K.defaultCaution)>=K.cautionEpsilon
 if p.realisticPace and not p.section_general then
  cmd.level=a.baseLevel or a.aiLevel; cmd.levelOwned=false
  cmd.aggression=a.baseAggression or a.aiAggression; cmd.aggressionOwned=false
 end
 M.trafficCap(cmd,s,a,p,profile,dt)
 -- Beta 1.41 (journées circuit du 3 novembre : cessions sans fin en ligne droite, le niveau ne change pas la vitesse de
 -- pointe) : en cession (pas en sortie), un suiveur à moins de K.yieldCapGap m derrière ou à sa hauteur, en ligne droite
 -- au-delà de K.yieldCapMinKmh km/h : vitesse de pointe réduite de K.yieldTopCut km/h sous l'allure libre apprise à
 -- chaque endroit (inconnue : sous la vitesse du début de la réduction), atteinte en douceur, montant librement avec
 -- elle, rendue dès que la cession s'achève, au virage ou sans suiveur proche.
 -- Beta 1.59 (journées circuit du 10 novembre : 5 cessions abouties sur 139, 59 au bout de la durée maximale) : hors
 -- course, suiveur suivi jusqu'à K.yieldCapGapOff m, vitesse de pointe aussi sous la sienne (K.yieldPassDeltaKmh km/h
 -- de moins, au moins K.trafficMinSpeed), atteinte à K.yieldCapDecelOff km/h par seconde : l'IA lève vraiment le pied.
 local close=false
 local followKmh=math.huge
 local capGap=profile~='C' and K.yieldCapGapOff or K.yieldCapGap
 if s.state=='YIELD_IN' or s.state=='YIELD_HOLD' then
  for j=1,row.count do local r=row.neighbors[j]; if s.followers[r.index] and (r.alongside or r.long<0 and r.gap<capGap) then close=true; followKmh=min(followKmh,frame.cars[r.index].kmh) end end
  -- Beta 1.59 : référence du suiveur la plus haute vue pendant l'épisode : le freinage d'AC du suiveur pour garder son
  -- écart ne fait pas descendre la limite (sinon elle se resserrait jusqu'à K.trafficMinSpeed).
  -- Relecture 1.59 : référence remise à zéro à chaque nouvelle cession seulement (pas à chaque virage, où la limite est
  -- levée : à la sortie, la paire descendait jusqu'au plancher).
  if s.yieldRefStart~=s.yieldStart then s.yieldRefStart=s.yieldStart; s.yieldFollowRef=0 end
  -- Affinage 2.0.1 (essais de Monza, Delon à la sortie de la Roggia) : hors course, référence du suiveur jamais prise en
  -- virage (vitesse basse du virage) ; dernier virage de la cession noté (limite remise à sa sortie : sans décélération).
  local refOk=not K.yieldExitNoDecel or profile=='C' or a.corner>=p.cornerMin
  if a.corner<p.cornerMin then s.yieldCornerAt=now end
  if close and followKmh<math.huge and refOk then s.yieldFollowRef=max(s.yieldFollowRef or 0,followKmh); followKmh=s.yieldFollowRef
  elseif close and followKmh<math.huge and (s.yieldFollowRef or 0)>0 then followKmh=s.yieldFollowRef end
 end

 -- Les pilotes de la classe lente gardent leur allure et leur ligne.
 -- Une légère levée déjà calculée suffit. Cumuler un plafond de vitesse
 -- et la baisse de niveau créait un coup de frein dans la file suivante.
 if p.realisticPace and s.yieldClass and p.predictableSlowClass then
  close=false; s.yieldCap=nil; s.yieldCapNow=nil
 end
 -- Beta 1.59 : hors course, deux suiveurs ou plus en file derrière (pas à sa hauteur) depuis K.yieldQueueTime s :
 -- limite levée pour cet épisode (une voiture tenue sous sa vitesse ferait un bouchon) ; comptée pour le résumé.
 if close and profile~='C' then
  local queued=0
  for j=1,row.count do local r=row.neighbors[j]; if s.followers[r.index] and not r.alongside and r.long<0 and r.gap<K.slowFollowGap then queued=queued+1 end end
  s.yieldQueueFor=queued>=2 and (s.yieldQueueFor or 0)+dt or 0
  if s.yieldQueueFor>K.yieldQueueTime then
   if s.yieldQueueStart~=s.yieldStart then s.yieldQueueStart=s.yieldStart; e.stats.yieldCapQueue=(e.stats.yieldCapQueue or 0)+1 end
   close=false
  end
 end
 -- Beta 1.59 (audit CSP du 10 novembre, point 5) : hors course, jamais de limite pour une IA déjà lente (anormale, ou
 -- sous K.slowRatio fois son allure libre, à défaut celle de sa classe) : la limite la tenait sous son allure, faisait
 -- le bouchon et l'empêchait d'être reconnue comme obstacle (limite de l'app).
 if close and profile~='C' then
  local fleet=e.delta.fleet[p.multiClass and s.class or 1]
  local ref=s.freePace>0 and s.freePace or fleet and fleet[Delta.bin(a.spline,e.delta.bins)] or 0
  if s.abnormal==true or ref>0 and a.speed<ref*K.slowRatio then close=false end
 end
 -- Beta 1.60 (relecture) : jamais de lever de pied pour une cession qui ne peut pas s'écarter (moins de
 -- K.sideMinRoom m de décalage permis du côté de la cession) : ralentir sur la trajectoire ne libère rien.
 if close then local room=sideRoom(s,a,p,g,s.targetSide~=0 and s.targetSide or 1); if room~=nil and s.targetSide~=0 and room<K.sideMinRoom then close=false end end
 -- Beta 1.60 (lot 3, passage franc) : attaquant engagé sur cette voiture (états de passage, cible = elle), à sa hauteur
 -- ou à moins de K.frankLiftGap m, elle-même sortie de la trajectoire d'au moins K.frankOffM m : lever de pied franc
 -- (K.frankDeltaKmh km/h sous lui, à la rampe ordinaire de la cession) ; jamais avec une autre voiture dans sa file à moins
 -- de K.frankThirdGap m derrière elle (règle « pas de coup de frein avec une voiture collée derrière »), jamais une
 -- voiture déjà lente. Hors course et cessions prioritaires de la course.
 local frankLift=false
 local frankBy=0
 s.frankNowKmh=nil
 if close and (profile~='C' or s.yieldBlue) and not s.abnormal then
  local w=s.offset*g.offsetSign>0 and (a.rightWidth or 0) or (a.leftWidth or 0)
  local passer,third=false,false
  for j=1,row.count do
   local r=row.neighbors[j]; local os=e.states[r.index]
   local committed=s.followers[r.index] and os.target==i and (os.state=='OVT_IN' or os.state=='OVT_HOLD')
   -- Affinage 1.62 (Zandvoort, 12 novembre : cible à 157 km/h, limite 157) : attaquant décalé d'elle et à sa hauteur
   -- (AC ne garde aucun écart avec une voiture à côté : pas de spirale) : sa vitesse du moment sert de référence au
   -- lever de pied franc ; derrière elle, la référence reste sa vitesse la plus haute (Beta 1.59).
   if committed and abs(r.lat)>=K.passFreeLat and r.alongside then s.frankNowKmh=min(s.frankNowKmh or math.huge,frame.cars[r.index].kmh); frankBy=r.index end
   if committed and (r.alongside or r.long<0 and r.gap<K.frankLiftGap) then passer=true
   elseif not committed and r.long<0 and r.gap>=0 and r.gap<K.frankThirdGap and abs(r.lat)<=(a.width+frame.cars[r.index].width)*0.5+K.radarLatMargin then third=true end
  end
  frankLift=passer and not third and (s.yieldLine or w>0 and abs(s.offset-s.base)*w>=K.frankOffM) -- Beta 1.62 : « line », sans décalage
 end
 if frankLift and not s.frankLift then e.stats.frankLift=(e.stats.frankLift or 0)+1 end
 s.frankLift=frankLift; s.frankByIdx=frankBy
 -- 2.0.5 a (journal d'un joueur, qualifications à deux classes sur un circuit court et sinueux : l'attaquant reste à
 -- la hauteur de la voiture qui cède avec 3 km/h d'avance, 25 tentatives pour 1 passage) : passage franc qui n'aboutit
 -- pas. Attaquant engagé à sa hauteur (décalé d'elle) depuis K.frankStuckAfter s, elle-même vraiment sortie de la
 -- trajectoire (jamais la cession « line », qui reste sur la ligne : règle « jamais ralentir sur la ligne en virage ») :
 -- K.frankStuckRate de niveau en moins par seconde de plus, K.frankStuckMax au plus, virages compris (src : niveau de
 -- la cession, image suivante) ; jamais un freinage ni une limite de vitesse. Le temps à sa hauteur redescend dès qu'il
 -- n'y est plus (une ligne au journal par épisode).
 -- 2.0.5 c (relecture) : temps à sa hauteur borné à ce qui donne K.frankStuckMax (sans borne, le niveau n'était rendu
 -- qu'après un temps égal à celui passé à sa hauteur) : rendu en moins de 2 s quel que soit ce temps.
 local beside=frankLift and s.frankNowKmh~=nil and not s.yieldLine and not s.abnormal
 s.frankBeside=beside and min((s.frankBeside or 0)+dt,K.frankStuckAfter+K.frankStuckMax/K.frankStuckRate) or max(0,(s.frankBeside or 0)-K.frankStuckDecay*dt)
 local stuck=U.clamp((s.frankBeside-K.frankStuckAfter)*K.frankStuckRate,0,K.frankStuckMax)
 if stuck>0 and (s.frankStuck or 0)==0 then
  e.stats.frankStuck=(e.stats.frankStuck or 0)+1
  U.log(e.log,now,'INFO',string.format('cession: %s leve davantage le pied, %s a sa hauteur depuis %.0f s',a.name,frankBy>0 and frame.cars[frankBy].name or '?',K.frankStuckAfter),i)
 end
 s.frankStuck=stuck
 -- Beta 1.60 (lot 4, Nürburgring GP du 11 novembre en lot 3 : 316 lignes de suivi, l'attaquant n'a aucune limite de
 -- l'app (ni vitesse, ni gaz, ni frein) mais roule à la vitesse de la cible ou moins, décalé hors trajectoire en
 -- virage ; la cible n'était ralentie qu'en ligne droite au-dessus de 80 km/h) : hors course, le lever de pied franc
 -- vaut dès K.frankCapMinKmh km/h. Beta 1.62 (règles par session : « jamais ralentir sur la ligne en virage rapide ») :
 -- la limite ne joue qu'en ligne droite (a.corner tient compte de l'accélération latérale) ; en virage la voiture qui
 -- cède tient son allure et se décale (la descente en virage du lot 4 est retirée).
 if close and a.corner>=p.cornerMin and a.kmh>=(frankLift and profile~='C' and K.frankCapMinKmh or K.yieldCapMinKmh) then
  if not s.yieldCap then
   s.yieldCap=a.kmh-K.yieldTopCut; s.yieldCapNow=a.kmh
   -- Relecture 1.59 : au début d'une limite, référence au moins à la vitesse de l'IA (suiveur collé qui a freiné).
   if profile~='C' and followKmh<math.huge then s.yieldFollowRef=max(s.yieldFollowRef or 0,followKmh,a.kmh); followKmh=s.yieldFollowRef end
  end
  local target=max(K.trafficMinSpeed,s.freePace>0 and s.freePace*3.6-K.yieldTopCut or s.yieldCap)
  if profile~='C' and followKmh<math.huge then target=min(target,max(K.trafficMinSpeed,followKmh-K.yieldPassDeltaKmh)) end
  -- Affinage 1.63 : cession au drapeau bleu en course : nettement sous la vitesse de la voiture qui prend le tour.
  if profile=='C' and s.yieldBlue and followKmh<math.huge then target=min(target,max(K.trafficMinSpeed,followKmh-K.blueYieldDeltaKmh)) end
  -- Beta 1.60 (lot 3) : lever de pied franc. La référence du suiveur est sa vitesse la plus haute de la cession : hors
  -- du point le plus rapide, « 15 km/h sous lui » restait au-dessus de la vitesse des deux voitures et rien ne se
  -- passait (Nürburgring GP du 11 novembre : 5 m derrière pendant 25 s, 6 m d'écart latéral). Passage franc : aussi
  -- K.frankDeltaKmh km/h sous l'allure libre de la voiture qui cède à cet endroit (inconnue : sous sa vitesse du
  -- début de la limite).
  if frankLift then
   local own=s.freePace>0 and s.freePace*3.6 or s.yieldCap+K.yieldTopCut
   target=min(target,max(K.trafficMinSpeed,own-K.frankDeltaKmh))
   if followKmh<math.huge then target=min(target,max(K.trafficMinSpeed,followKmh-K.frankDeltaKmh)) end
   if s.frankNowKmh then target=min(target,max(K.trafficMinSpeed,s.frankNowKmh-K.frankDeltaKmh)) end
  end
  s.yieldCapNow=target>=s.yieldCapNow and target or U.approach(s.yieldCapNow,target,(profile~='C' and K.yieldCapDecelOff or K.trafficDecelKmh)*dt)
  -- Affinage 2.0.1 (Delon, essais de Monza : 102 -> 84 km/h à la sortie de la Roggia, le pilote à 11 m qui réaccélère,
  -- contact à 13 km/h) : pendant K.slowLapExitTime s après un virage, avec un suiveur à moins de K.yieldExitGap m derrière :
  -- jamais sous la vitesse du moment (elle borne seulement l'accélération) ; le lever de pied reprend ensuite.
  if K.yieldExitNoDecel and profile~='C' and now-(s.yieldCornerAt or -math.huge)<=K.slowLapExitTime and back and back.long<0 and back.gap>=0 and back.gap<K.yieldExitGap then
   if s.yieldCapNow<a.kmh then s.yieldCapNow=a.kmh; e.stats.yieldExitNoDecel=(e.stats.yieldExitNoDecel or 0)+1 end
  end
  cmd.speedLimit=min(cmd.speedLimit,s.yieldCapNow)
 -- Beta 1.59 (règle du pilote : jamais de coup de frein ni de coup d'accélérateur devant une voiture collée) : hors
 -- course, limite rendue en douceur : jamais sous la vitesse du moment, remontée de K.yieldCapReleaseKmh km/h par
 -- seconde, levée une fois K.yieldCapReleaseMargin km/h au-dessus. En course : levée d'un coup, comme avant.
 -- Relecture 1.59 : hors cession et sans voiture proche derrière, levée d'un coup (rien à protéger).
 elseif profile~='C' and s.yieldCapNow and (s.state=='YIELD_IN' or s.state=='YIELD_HOLD' or back and back.gap<capGap) then
  s.yieldCap=nil; s.yieldCapNow=max(s.yieldCapNow,a.kmh)+K.yieldCapReleaseKmh*dt
  if s.yieldCapNow>=a.kmh+K.yieldCapReleaseMargin then s.yieldCapNow=nil else cmd.speedLimit=min(cmd.speedLimit,s.yieldCapNow) end
 else s.yieldCap=nil; s.yieldCapNow=nil end
 -- Sortie des stands : une fois le limiteur levé, jamais de rattrapage brutal de la voiture de devant. Écart de
 -- vitesse permis de 7,5 à 15 km/h selon l'assurance, réduit avec la distance, négatif si elle est trop près.
 -- 2.0.5 e (relecture) : voiture de devant arrêtée ou au pas depuis K.obstacleTime s (obstacle, même règle que l'évitement) : laissée
 -- à l'évitement et au radar, comme pour toute autre IA ; la borne tombait à 0 km/h (arrêt complet en piste à côté de
 -- l'obstacle jusqu'à la fin de la garde).
 if pitGuard and not (p.obstacleEnabled and (frame.cars[front.index].stopped or 0)>=K.obstacleTime) then
  local ahead=frame.cars[front.index].kmh
  local margin=K.pitGuardAllowance*U.lerp(0.5,1,s.persona.assertiveness)*U.clamp((front.gap-K.pitGuardMin)/(K.pitGuardGap-K.pitGuardMin),0,1)
  local cap=front.gap<K.pitGuardMin and ahead-K.pitGuardBack or ahead+margin
  cmd.speedLimit=math.min(cmd.speedLimit,math.max(math.min(K.trafficMinSpeed,ahead),cap))
 end
 -- Journal des drapeaux bleus (Beta 1.24) : IA en retard d'un tour ou plus devant le joueur, à portée : une ligne quand
 -- elle le laisse passer, une autre si elle tarde (plus de K.blueLogTime s), avec la raison. Sous drapeau jaune,
 -- neutralisation ou drapeau rouge, céder est interdit : l'attente est suspendue, rien n'est noté.
 local flagged=s.yellow or e.incidents.neutral or e.incidents.red
 if flagged then
 elseif profile=='C' and p.blueFlagEnabled and s.lappedByPlayer and s.playerGap<=p.blueFlagRange and (s.playerSa>0 or s.playerGap<=K.blueCloseGap) then
  s.blueWait=s.blueWait+dt
  s.blueClear=0
  if yieldStates[s.state] and s.target==frame.player then
   if not s.blueYieldLogged then s.blueYieldLogged=true; U.log(e.log,now,'INFO',string.format('drapeau bleu: %s laisse passer le joueur apres %.1f s',a.name,s.blueWait),i) end
  elseif s.blueWait>=K.blueLogTime and not s.blueWaitLogged then
   s.blueWaitLogged=true
   U.log(e.log,now,'INFO',string.format('drapeau bleu: %s devant le joueur depuis %.0f s sans le laisser passer (%s, %.0f m, %+.0f km/h)',a.name,s.blueWait,s.blueReason or 'en attente',s.playerGap,s.playerSa),i)
  end
 elseif s.playerGap>p.blueFlagRange*K.blueForgetMult or not s.lappedByPlayer then
  -- Beta 1.47 : oubli après K.blueClearTime s seulement (« laisse passer » écrit deux fois en 6 s quand le tour d'écart
  -- vacillait au passage de la ligne).
  s.blueClear=(s.blueClear or 0)+dt
  if s.blueClear>=K.blueClearTime then s.blueWait=0; s.blueYieldLogged=false; s.blueWaitLogged=false; s.blueReason=nil end
 end
 -- Beta 1.60 (lot 5, course du 11 novembre : attardées en piste et pas une ligne de drapeau bleu) : journal des drapeaux
 -- bleus entre IA, en course : IA derrière celle-ci avec un tour d'avance ou plus, à portée ; une ligne quand celle-ci
 -- la laisse passer, une autre si elle tarde plus de K.blueLogTime s, avec la raison ; compteurs de la minute.
 do
  local bn=row.back>0 and row.neighbors[row.back] or nil
  local lapsB=0
  if not flagged and profile=='C' and frame.started and p.blueFlagEnabled and bn and bn.index~=frame.player and bn.gap>=0 and bn.gap<=p.blueFlagRange and (bn.sa>0 or bn.gap<=K.blueCloseGap) then
   lapsB=Classes.laps(a,frame.cars[bn.index],bn,frame.length)
  end
  if flagged then
  elseif lapsB>0 then
   if s.blueAiBy~=bn.index then s.blueAiBy=bn.index; s.blueAiWait=0; s.blueAiFree=0; s.blueAiYield=false; s.blueAiLate=false end
   -- Affinage 1.64 (Monza S12 : 7 « sans la laisser passer » dont 6 pendant l'approche, 13 a 92 m, la voiture qui prend
   -- un tour encore loin) : attente comptee seulement voiture proche (au plus K.blueCloseGap m) et pas plus lente
   -- (au moins -K.blueSlack km/h) : le journal ne dit plus « sans la laisser passer » pendant l'approche.
   if bn.gap<=K.blueCloseGap and bn.sa>=-K.blueSlack then s.blueAiWait=(s.blueAiWait or 0)+dt end; s.blueAiClear=0
   -- Beta 1.62 (relecture M1) : temps sans excuse : aucun veto du directeur (virage, freinage proche, zone d attaque, zone
   -- sans cession, cote occupe, trop lent, voiture pas encore sur le point d arriver) depuis K.blueVetoGrace s.
   if now-(s.blueVetoAt or -math.huge)>K.blueVetoGrace then s.blueAiFree=(s.blueAiFree or 0)+dt end
   if yieldStates[s.state] and s.target==bn.index then
    if not s.blueAiYield then
     s.blueAiYield=true; e.stats.blueAiYield=(e.stats.blueAiYield or 0)+1
     U.log(e.log,now,'INFO',string.format('drapeau bleu IA: %s laisse passer %s (%d tour(s) d avance) apres %.1f s',a.name,frame.cars[bn.index].name,lapsB,s.blueAiWait),i)
    end
   elseif s.blueAiWait>=K.blueLogTime and not s.blueAiLate and not s.blueAiYield then
    s.blueAiLate=true; e.stats.blueAiLate=(e.stats.blueAiLate or 0)+1
    U.log(e.log,now,'INFO',string.format('drapeau bleu IA: %s devant %s depuis %.0f s sans la laisser passer (%s, %.0f m, %+.0f km/h)',a.name,frame.cars[bn.index].name,s.blueAiWait,s.blueReason or 'en attente',bn.gap,bn.sa),i)
   end
  elseif (s.blueAiBy or 0)>0 then
   s.blueAiClear=(s.blueAiClear or 0)+dt
   if s.blueAiClear>=K.blueClearTime then s.blueAiBy=0; s.blueAiWait=0; s.blueAiFree=0; s.blueAiYield=false; s.blueAiLate=false end
  end
 end
 pace(s,a,row,dt,p,e.delta.fleet[p.multiClass and s.class or 1],e.delta.bins)
 if front then s.gap=front.gap; s.sa=front.sa; s.ttc=front.ttc end
 M.watchHeld(e,s,a,row,p,frame,cmd,now,dt,i) -- 2.2.0 : observation seule
end
M.pace=pace
-- Relecture 2.0.4 (A1) : horloges du directeur absentes de C.timerFields / C.optionalTimerFields (fenêtres « jusqu'à » et
-- dernières heures), recalées aussi au retour de l'horloge du moteur (K.timeWrap, 24 h de temps du moteur : course de
-- 24 heures). Avant : une fenêtre restait ouverte ou fermée 24 h (exitCornerAt : sortie de virage toujours « récente »).
local extraTimers={'aidPairUntil','brakeWaitAt','ciT','classHoldLogAt','classWaitAt','closeInBlockUntil','closeInLogAt','closeInOffAt',
 'coverLogAt','duelConcedeUntil','duelKeepRoom','exitCAt','exitCornerAt','exitPassLog','exitPassUntil','frankAt','frankNowAt','frankTraceAt','passHeldFor','govLogAt',
 'lappedHoldUntil','lastPullLog','lastPassEndAt','ovyBlockUntil','ovyLogAt','passIgnoreAt','passReopened','pushAt','pushPairUntil','radarLatFrame',
 'rearLeftUntil','rearLogAt','rearRightUntil','relapUntil','seekLatch','seekLogAt','unlapLogAt','wakeHoldLog','yellowEaseLogAt','yellowFollowLogAt','rejoinUntil',
 -- 2.0.6 h (relecture, tour 2) : copies d'une horloge recalée, comparées à elle (passStartAt, cornerEntryAt, yieldStart) :
 -- recalées avec elle (avant : poussée d'attaque relancée, virage remesuré, plafond de file compté deux fois).
 'pushFor','cornerTurnAt','yieldQueueStart',
 -- 2.0.6 w (passe 21) : ligne « evitement: » (au plus une toutes les K.avoidLogGap s par IA).
 'avoidLogAt',
 -- 2.0.6 z (passe 24) : ligne « priorite au virage » (dernière cession de la paire, dernière ligne de l'IA).
 'cornerLogAt','cornerLineAt',
 -- 2.0.8 : prudence du défenseur au freinage.
 'duelDefUntil','duelDefAt',
 -- 2.0.8-test2h5 : ligne « deboite aussitot derriere » (classe plus lente).
 'classPullAt',
 -- 2.0.8-test2h7 : ligne « defense rendue en virage ».
 'defCornerLogAt'}
-- 2.0.6 i (relecture, tour 3) : yieldRefStart, autre copie de yieldStart (référence du suiveur de la cession).
extraTimers[#extraTimers+1]='yieldRefStart'
extraTimers[#extraTimers+1]='besideLogAt' -- 2.0.9.1
extraTimers[#extraTimers+1]='sideHeldAt' -- relecture du 14 décembre
extraTimers[#extraTimers+1]='passCornerAt'; extraTimers[#extraTimers+1]='passCornerLogAt' -- 2.0.9.1
for _,k in ipairs({'passCornerOffAt','sideMemoUntil','wbSinceR','wbSinceL','wbAtR','wbAtL'}) do extraTimers[#extraTimers+1]=k end -- 2.0.9.1
-- 2.0.6 k (relecture, tour 5, O) : début d'un épisode de chevauchement (overlapYieldOf, borne K.overlapYieldMax),
-- dernière vitesse lue de la voiture de devant et attente dans le sillage (seekLate) : posés par « or now » ou depuis
-- e.time ; avant : épisode de chevauchement sans borne pendant le recalage de 24 h.
for _,key in ipairs({'ovyStart','lpT','wakeSeen','wakeStallAt'}) do extraTimers[#extraTimers+1]=key end
extraTimers[#extraTimers+1]='gateAt'; extraTimers[#extraTimers+1]='trailAt'; extraTimers[#extraTimers+1]='yellowOkAt'; extraTimers[#extraTimers+1]='radarQuickAt'; extraTimers[#extraTimers+1]='topBusyAt'; extraTimers[#extraTimers+1]='topLeadAt'; extraTimers[#extraTimers+1]='qsBackAt'; extraTimers[#extraTimers+1]='wakeAt'; extraTimers[#extraTimers+1]='topLeadSeen'; extraTimers[#extraTimers+1]='sdStayAt'; extraTimers[#extraTimers+1]='grAt'; extraTimers[#extraTimers+1]='refLastAt'; extraTimers[#extraTimers+1]='heldJudged'; extraTimers[#extraTimers+1]='heldSubAt' -- 2.2.0 : src/heldwatch.lua
extraTimers[#extraTimers+1]='towPushAt' -- 2.0.8 : dernière poussée de l'aspiration faite par l'app
extraTimers[#extraTimers+1]='passCredited' -- 2.0.8 (relecture) : début de la tentative déjà créditée à l'app (copie de lastPassAt)
-- 2.0.6 s (passe 16) : prochaine relecture de l'intérieur du virage (insideSide).
extraTimers[#extraTimers+1]='insideAt'
for _,key in ipairs({'boostUntil','boostAt','boostNext','boostSeen'}) do extraTimers[#extraTimers+1]=key end -- 2.1.0 : bouton Boost
-- 2.1.0 (16 déc.) : Boost en vraie ligne droite, retour à la ligne avant le freinage, raison du décalage, mode ligne
-- droite et sa retenue (src/engine.lua, mêmes états).
for _,key in ipairs({'boostFlat','lineCool','lineLatAt','lineAt','offsetWhyAt','airSince','airAt','aeroHeldAt','paceSeen','paceSince'}) do extraTimers[#extraTimers+1]=key end
M.extraTimers=extraTimers
function M.rebase(e,amount)
 for i=1,K.maxCars do
  local s=e.states[i]
  if s then for _,key in ipairs(extraTimers) do local v=s[key]; if type(v)=='number' and U.finite(v) then s[key]=v-amount end end
   -- 2.0.6 h (relecture, tour 2) : date de l'écart latéral de chaque voisin (comparée à radarLatFrame, recalé ci-dessus).
   local la=s.radarLatAt; if la then for j,v in pairs(la) do if U.finite(v) then la[j]=v-amount end end end end
 end
 local cd=e.coverDiag; if cd and U.finite(cd.at) then cd.at=cd.at-amount end
end
-- 2.0.8 : états d'une tentative de dépassement, pour le compteur des vrais dépassements (src/engine.lua).
M.passStates=passStates
return M
