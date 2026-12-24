-- Sanctions sous drapeau : joueur (temps delta, dépassement, reprise hors des stands, arrêt manqué) et IA (dépassement),
-- avec escalade jusqu'à la disqualification. Décisions pures ; les écritures (pénalité native, retour au stand) restent dans applier.
local C=require('src/config')
local K=C.K
local P=require('src/perception')
local Delta=require('src/delta')
local Incidents=require('src/incidents')
local abs,max=math.abs,math.max
local M={}
function M.new()
 return {lastAt=-math.huge,requestId=0,seconds=0,reason='',count=0,ahead={},regime=false,passedUnder=false,passMade=false,
  redBefore=false,redPending=false,stopPending=false,jumpPending=false,waiting={},regimeAt=-math.huge,whole=false,wholeAt=-math.huge,giveBack=0,giveBackUntil=0,deltaKind='',deltaValue=0,passed=0,kind='slow',disqualified=false,
  ai={count={},slowUntil={},slowKmh={},slowFrom={},slowAt={},dq={},ahead={},regime={},passed={},lastAt={},waiting={},giveBack={},giveFrom={},giveAt={},owe={},oweUntil={},oweLate={},notes={}},
  retake={},rel={index=0,long=0,lat=0,gap=0,sa=0,ttc=math.huge,same=false,alongside=false}}
end
local function clear(map) for k in pairs(map) do map[k]=nil end end
-- Place prise illégalement : la voiture doublée peut la reprendre sans sanction tant qu'elle reste sous le régime du
-- drapeau ; le droit tombe dès la place reprise.
local function grant(t,victim,passer) local m=t.retake[victim]; if not m then m={}; t.retake[victim]=m end; m[passer]=true end
local function entitled(t,x,y) local m=t.retake[x]; return m~=nil and m[y]==true end
function M.reset(t)
 t.count=0; t.disqualified=false; t.kind='slow'
 t.cancelled=t.requestId -- 2.2.0 (relecture) : coupure décidée mais pas encore écrite : jamais écrite dans la séance suivante
 for _,map in pairs(t.ai) do clear(map) end
 t.lastAt=-math.huge; t.regime=false; t.whole=false; t.passedUnder=false; t.passMade=false; clear(t.ahead); clear(t.waiting); t.giveBack=0; t.dirty=true
 t.redBefore=false; t.redPending=false; t.stopPending=false; t.jumpPending=false; clear(t.retake)
end
-- 2.0.6 z (passe 24b, décision du pilote du 28 novembre) : nouvelle course au même indice de session (src/engine.lua,
-- relance confirmée seulement) : escalade de la course d'avant oubliée : infractions du joueur et des IA, coupure des gaz
-- en cours, IA disqualifiées rendues à la course (notées dans out). La disqualification du joueur suit son drapeau noir
-- (AdvancedIA.lua, passe 23b). Places dues, dépassements en attente et pied levé en cours gardés (procédure de la
-- course). Renvoie le nombre d'infractions du joueur oubliées.
function M.newRace(t,out)
 local n=t.count
 t.count=0; t.lastAt=-math.huge; t.seconds=0; t.dirty=true
 t.cancelled=t.requestId
 for i in pairs(t.ai.dq) do out[i]=true end
 clear(t.ai.count); clear(t.ai.dq); clear(t.ai.lastAt)
 return n
end
function M.rebase(t,amount)
 if t.lastAt>-math.huge then t.lastAt=t.lastAt-amount end
 -- Relecture 1.52 : giveBackUntil n'est pas décalé, il est recalculé à chaque image (M.update).
 if t.regimeAt>-math.huge then t.regimeAt=t.regimeAt-amount end
 for j,v in pairs(t.waiting) do t.waiting[j]=v-amount end
 for _,pend in pairs(t.ai.waiting) do for j,v in pairs(pend) do pend[j]=v-amount end end
 if t.wholeAt>-math.huge then t.wholeAt=t.wholeAt-amount end
 for i,v in pairs(t.ai.giveAt) do t.ai.giveAt[i]=v-amount end
 for i,v in pairs(t.ai.slowUntil) do t.ai.slowUntil[i]=v-amount end
 for i,v in pairs(t.ai.lastAt) do t.ai.lastAt[i]=v-amount end
 for i,v in pairs(t.ai.slowAt) do t.ai.slowAt[i]=v-amount end
 for i,v in pairs(t.ai.oweUntil) do t.ai.oweUntil[i]=v-amount end
end
-- Voiture qu'il est permis de doubler sous drapeau jaune : accidentée (ou tout juste repartie, le temps du maintien
-- de la zone), arrêtée ou très lente, aux stands, hors piste.
-- Beta 1.59.1 (bedstyboi : pénalité pour avoir doublé des voitures accidentées) : aussi pendant K.passAfterIncident s
-- après son accident ou la fin de son incident (elle repart au ralenti, souvent abîmée, la zone d'une autre encore active).
-- Beta 1.60 : aussi une voiture nettement en difficulté sous drapeau (c.trouble, posé par src/director.lua).
local function passable(b,c,p,now) return not b.valid or b.pit or b.offtrack or c.incident or c.holding or c.trouble==true or c.scFree==true or now-c.clearedAt<math.max(p.yellowHold,K.passAfterIncident) or now-c.lastCrash<K.passAfterIncident or b.kmh<p.obstacleSpeedKmh end
M.passable=passable
-- Voiture qui purge une sanction (IA au pied levé, joueur aux gaz coupés ou disqualifié) : elle peut être doublée.
local function serving(t,j,now,player)
 return now<(t.ai.slowUntil[j] or 0) or j==player and (t.disqualified or t.kind=='slow' and now<t.lastAt+t.seconds)
end
-- Voiture j qu'il est permis de doubler pour la voiture i sous drapeau : elle doit lui rendre la place, purge une
-- sanction, ou i reprend la place qu'elle lui a prise (file d'attente du pilotage sous drapeau). Beta 1.50 : sous
-- neutralisation (neutral), une voiture qui purge une sanction reste dans la file : jamais doublée.
function M.mayPass(t,i,j,now,player,neutral)
 return (t.ai.waiting[j] and t.ai.waiting[j][i] or 0)>now or j==player and (t.waiting[i] or 0)>now or not neutral and serving(t,j,now,player) or entitled(t,i,j)
end
-- Escalade : coupure des gaz jusqu'au nombre d'infractions toléré, puis disqualification (drapeau noir).
local function decide(t,reason,seconds,now,p)
 t.requestId=t.requestId%K.counterMax+1; t.reason=reason; t.count=t.count+1; t.lastAt=now; t.dirty=true
 -- Beta 1.59.1 (bedstyboi : drapeau noir en essais libres) : disqualification en course seulement ; en essais et en
 -- qualifications, la coupure des gaz continue au-delà du nombre toléré.
 if t.race==false then t.kind='slow'; t.seconds=seconds; return reason end
 if t.count>p.penaltyDisqualify then t.kind='dq'; t.disqualified=true; t.seconds=0 else t.kind='slow'; t.seconds=seconds end
 return reason
end
-- Beta 1.56 (décision du pilote) : vos limites de piste gérées par l'app, option « coupure des gaz » : même canal que
-- les pénalités sous drapeau (écriture native par l'applicateur), sans compter vers la disqualification (t.count
-- inchangé). Refusée (nil) si une autre décision a moins de K.sanPlayerQueueGap s (peut-être pas encore écrite) : la
-- pénalité devient alors du temps (src/sanctions.lua). Raison 'limits' (8 caractères au plus pour le pont).
function M.requestTrackLimits(t,seconds,now)
 if t.disqualified or now-t.lastAt<K.sanPlayerQueueGap then return nil end
 t.requestId=t.requestId%K.counterMax+1; t.reason='limits'; t.kind='slow'; t.seconds=seconds; t.lastAt=now; t.dirty=true
 return t.requestId
end
-- Beta 1.60 (src/blame.lua, sanPlayerContact) : coupure des gaz pour un contact où vous êtes en tort : même canal et
-- mêmes refus que requestTrackLimits, raison 'contact' sur le pont ; ne compte pas vers la disqualification.
function M.requestContact(t,seconds,now)
 if now-t.lastAt<K.sanPlayerQueueGap or t.disqualified then return nil end
 t.requestId=t.requestId%K.counterMax+1; t.reason='contact'; t.kind='slow'; t.seconds=seconds; t.lastAt=now; t.dirty=true
 return t.requestId
end
-- Dépassement pendant la transition (freinage au déclenchement d'un drapeau) : en attente jusqu'à l'échéance, annulé
-- si la place est rendue.
local function deadline(regimeAt,now) return max(regimeAt+K.passGiveBack,now+K.giveBackMin) end
-- Retourne 'delta', 'pass', 'red' ou 'stop' quand une pénalité vient d'être décidée, sinon nil. Le dépassement sous
-- drapeau est suivi même sans pénalité (journée circuit, option décochée) : le panneau le signale en rouge.
-- d : temps delta du joueur (infraction au passage d'un mini-secteur ou à la sortie d'un double drapeau jaune).
function M.update(t,frame,p,profile,inc,now,_,d)
 local i=frame.player
 t.race=profile=='C'
 -- Dépassement interdit à 150 m d'une zone jaune et dedans (comme pour les IA), sous neutralisation et au rouge, et
 -- jusqu'à la ligne après une reprise derrière la voiture de sécurité. Un dépassement en attente survit à la fin du
 -- régime : il est pardonné si la place est rendue, sanctionné à l'échéance sinon.
 local regime=inc.playerNoPass or inc.neutral or inc.red or inc.playerRestart==true
 -- 2.0.4 (Racer63, 18 novembre : pénalisé en passant près d'un incident ; décision du pilote : rendre la place d'abord) :
 -- zone jaune locale seule (ni neutralisation, ni rouge, ni reprise) : un dépassement laisse toujours au moins
 -- K.giveBackMin s pour rendre la place avant la pénalité, même quand le régime dure depuis plus de K.passGiveBack s.
 local localZone=inc.playerNoPass==true and not inc.neutral and not inc.red and inc.playerRestart~=true
 -- Beta 1.64 (lot 5) : joueur autorisé à se dédoubler, ou arrivé pendant une arrivée neutralisée : rien de jugé.
 if i>0 and inc.cars and inc.cars[i] and inc.cars[i].scFree then regime=false end
 -- Beta 1.60 (fusion, doute de la tranche E) : tour de formation, les K.formationGrace premières secondes après le feu
 -- vert d'AC : un meilleur envol que la voiture voisine n'est pas un dépassement à rendre (rien de jugé, rien à rendre).
 if regime and inc.formation and not inc.red and not inc.playerNoPass and now-(inc.neutralSince or now)<K.formationGrace then regime=false end
 -- Correctif 1.63 (règlement du tour de formation) : aucune pénalité du joueur pendant tout le tour de formation
 -- (dépassement, delta) ; une zone jaune locale s'affiche, sans sanction.
 if inc.formation and not inc.red then regime=false end
 if not regime then t.passMade=false; if t.retake[i] then clear(t.retake[i]) end end
 -- Fin d'un drapeau rouge : le joueur devait attendre la reprise dans la voie des stands (pas s'il a été annulé).
 local redEnded=t.redBefore and not inc.red and not inc.redCancelled; t.redBefore=inc.red
 t.giveBack=0; t.giveBackUntil=0
 -- 2.2.0 (relecture de la nuit du 23 déc.) : aucun humain au volant (pilote automatique, voiture conduite par l'app) : tout est
 -- oublié, régime et voitures devant compris ; avant, le joueur qui reprenait le volant sous VSC payait un dépassement fait au vert.
 if i==0 or frame.length<=0 then clear(t.waiting); clear(t.ahead); t.regime=false; t.passMade=false; t.passedUnder=false; return nil end
 local a=frame.cars[i]
 if redEnded and a.valid and not a.pit and not a.finished and profile=='C' then t.redPending=true end
 -- Voie des stands : rien n'est jugé ; des places gagnées par un arrêt ne sont pas des dépassements.
 if not a.valid or a.pit or not a.splineValid then clear(t.ahead); clear(t.waiting); t.passedUnder=t.passMade; return nil end
 if not p.playerPenalties or C.solo(profile) then t.redPending=false; t.stopPending=false; t.jumpPending=false; t.jumpMult=nil end
 local ready=p.playerPenalties and not C.solo(profile) and not t.disqualified and now-t.lastAt>=K.penaltyCooldown
 -- Infractions en attente (reprise hors des stands, arrêt obligatoire manqué) : appliquées dès que possible.
 if ready and t.redPending then t.redPending=false; return decide(t,'red',p.penaltySeconds,now,p) end
 if ready and t.stopPending then t.stopPending=false; return decide(t,'stop',p.penaltySeconds,now,p) end
 -- Faux départ d'un départ arrêté (Beta 1.34).
 -- Beta 1.61 (tranche D) : faux départ flagrant, pénalité multipliée (t.jumpMult, posé par le moteur, lu une fois).
 if ready and t.jumpPending and t.jumpMult then local mult=t.jumpMult; t.jumpPending=false; t.jumpMult=nil; return decide(t,'jump',p.penaltySeconds*mult,now,p) end
 if ready and t.jumpPending then t.jumpPending=false; return decide(t,'jump',p.penaltySeconds,now,p) end
 -- Delta négatif au passage d'un mini-secteur ou à la sortie d'un double drapeau jaune : nouveau départ du delta.
 if ready and d and d.infraction and not (inc.formation and not inc.red) then
  t.deltaKind=d.infractionKind; t.deltaValue=d.infractionValue; Delta.penalized(d)
  return decide(t,'delta',p.penaltySeconds,now,p)
 end
 -- Dépassement : une voiture devant passe entièrement derrière le joueur pendant le régime de drapeau jaune.
 -- Dépassement déjà engagé (côte à côte) quand le drapeau s'impose : il peut s'achever.
 local starting=regime and not t.regime; t.regime=regime
 if starting then t.regimeAt=now end
 local result=nil
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=i then
   -- Une IA qui purge une sanction (pied levé) peut être doublée, comme une voiture lente ; une IA qui doit rendre la
   -- place au joueur aussi (il la reprend), comme celle qui la lui a prise sous drapeau.
   local retake=entitled(t,i,j)
   -- Beta 1.48 : le joueur reprend sa place de l'ordre figé au drapeau rouge (reprise) : dépassement permis.
   local restore=Incidents.restoring(inc,i,j)
   if restore then local r=P.relative(a,b,frame.length,t.rel); if r.same then Incidents.restored(inc,frame,i,j,r.long,(a.length+b.length)*0.5) end end
   local owed=(t.ai.waiting[j] and t.ai.waiting[j][i] or 0)>now or retake or restore
   if retake then local r=P.relative(a,b,frame.length,t.rel); if r.same and r.long<-(a.length+b.length)*0.5 then t.retake[i][j]=nil end end
   if passable(b,inc.cars[j],p,now) or serving(t,j,now,i) or owed then t.ahead[j]=nil; t.waiting[j]=nil
   else
    local r=P.relative(a,b,frame.length,t.rel)
    if not r.same or abs(r.long)>K.passWatch then t.ahead[j]=nil
    else
     local half=(a.length+b.length)*0.5
     if starting and abs(r.long)<=half then t.ahead[j]=nil
     -- Devant (de nouveau) : place rendue, le dépassement en attente est oublié. Une voiture qui passe devant le joueur
     -- sous drapeau (hors du délai de transition, sans droit de reprise ni place rendue, joueur sans sanction en cours)
     -- lui laisse le droit de reprendre sa place, que les sanctions des IA soient actives ou non.
     elseif r.long>half then
      if t.ahead[j]==false and regime and not t.waiting[j] and now-t.regimeAt>=K.passGiveBack and not entitled(t,j,i) and not Incidents.restoring(inc,j,i) and not serving(t,i,now,i) and not passable(a,inc.cars[i],p,now) then grant(t,i,j) end
      t.ahead[j]=true; t.waiting[j]=nil
     elseif r.long<-half then
      if t.ahead[j] and regime then
       if now-t.regimeAt<K.passGiveBack or localZone then t.waiting[j]=deadline(t.regimeAt,now); t.waitNew=j; t.waitLocal=localZone
       else t.passMade=true; grant(t,j,i); if ready and not result then t.passed=j; result=decide(t,'pass',p.penaltySeconds,now,p) end end
      end
      t.ahead[j]=false
     end
    end
   end
   local due=t.waiting[j]
   if due then
    if now>=due then
     t.waiting[j]=nil; t.passMade=true; grant(t,j,i)
     if ready and not result then t.passed=j; result=decide(t,'pass',p.penaltySeconds,now,p) end
    elseif t.giveBack==0 or due<t.giveBackUntil then t.giveBack=j; t.giveBackUntil=due end
   end
  end
 end
 -- Panneau : dépassement fait (ou en attente) ; une place rendue efface la pastille rouge.
 t.passedUnder=t.passMade or next(t.waiting)~=nil
 return result
end
-- Beta 1.42 : vitesse maximale d'une IA qui rend une place (sous l'allure de la voiture à laisser repasser, levée de
-- pied progressive depuis sa vitesse au début) : place à rendre sous drapeau (moteur) et après un dépassement hors piste
-- (sanctions des IA).
function M.giveBackLimit(fromKmh,at,now,otherKmh,decel) return max(max(K.trafficMinSpeed,otherKmh-K.giveBackDrop),fromKmh-decel*3.6*(now-at)) end
-- Sanction d'une IA : pied levé quelques secondes ; au-delà du nombre toléré, disqualification.
-- Beta 1.50 (neutralisation du 5 novembre 14:57 : IA passées devant le joueur en tête) : sous neutralisation ou au tour de
-- relance (owe), la place est aussi RENDUE : levée de pied sous l'allure de la voiture doublée jusqu'à ce qu'elle repasse,
-- au plus K.aiGiveBackMax s.
-- Place due (une à la fois : la première voiture doublée).
local function owe(s,i,j,now)
 if s.owe[i] or s.dq[i] then return end
 s.owe[i]=j; s.oweUntil[i]=now+K.aiGiveBackMax; s.notes[#s.notes+1]={kind='owe',i=i,j=j}
end
local function sanction(t,s,i,j,a,p,now,events,neutral)
 s.lastAt[i]=now; s.count[i]=(s.count[i] or 0)+1; s.passed[i]=j
 if s.count[i]>p.penaltyDisqualify then s.dq[i]=true
 else s.slowUntil[i]=now+p.penaltySeconds; s.slowKmh[i]=math.max(K.trafficMinSpeed,a.kmh*K.aiPenaltyFactor); s.slowFrom[i]=a.kmh; s.slowAt[i]=now
  if neutral then owe(s,i,j,now) end
 end
 events=events or {}; events[#events+1]=i; t.dirty=true
 return events
end
-- Beta 1.60 (Bakou, 11 novembre) : voiture de sécurité doublée, vue sur la position le long de la piste
-- (src/incidents.lua) : même sanction qu'un dépassement sous neutralisation (infraction, pied levé), une par délai
-- (K.penaltyCooldown : jamais deux fois pour le même dépassement vu aussi par M.ai) ; la place se rend sous la limite
-- posée par Incidents.cap. Vrai si la sanction est décidée.
function M.scPassed(t,i,j,a,p,profile,now)
 if not p.aiPenalties or C.solo(profile) then return false end
 local s=t.ai
 if s.dq[i] or now-(s.lastAt[i] or -math.huge)<K.penaltyCooldown then return false end
 sanction(t,s,i,j,a,p,now,nil,false)
 return true
end
-- Sanctions des IA : un dépassement sous drapeau jaune (zone jaune, neutralisation, drapeau rouge : son propre régime)
-- la fait lever le pied quelques secondes ; au-delà du nombre toléré, disqualification. Au déclenchement d'une
-- neutralisation ou d'un drapeau rouge (tout le peloton freine en même temps), un dépassement fait pendant la
-- transition attend : oublié si la place est rendue (giveBack : voiture à laisser repasser), sanctionné à l'échéance
-- sinon. Une zone jaune s'annonce, elle : dépassement sanctionné aussitôt. Renvoie les IA sanctionnées.
-- 2.2.0 (Monza, 23 décembre à 17 h 24 : ta voiture autorisée à doubler Alias, en difficulté à 25 km/h, puis sanctionnée 8 s plus tard :
-- il était reparti entre-temps ; deux autres IA le même tour) : dépassement permis par le pilotage sous jaune local : jamais sanctionné
-- dans les K.yellowOkHold s qui suivent la permission.
-- 2.2.0 (le pilote, même tour : « une fois que la voiture est repassée, il a attendu au moins trois secondes avant de reprendre les gaz ; dès que
-- le nez de l'autre voiture est passé devant lui, il peut commencer à réaccélérer ») : pied levé d'une IA sanctionnée fini dès que la voiture
-- doublée a le nez devant (K.aiLiftNose m), et au plus tard au bout de la durée réglée.
local function givenBack(t,s,frame,i,a,now)
 local j=s.passed[i]; local b=j and frame.cars[j]
 if not b or not b.valid or now>=(s.slowUntil[i] or 0) or now<=(s.slowAt[i] or now) then return end
 local r=P.relative(a,b,frame.length,t.rel)
 if r.same and r.long>=(b.length-a.length)*-0.5+K.aiLiftNose and r.long<K.passWatch then s.slowUntil[i]=now end
end
local function allowed(s,j,now,whole) return s~=nil and not whole and s.yellowOkFor==j and s.yellowOkAt~=nil and now>=s.yellowOkAt and now-s.yellowOkAt<=K.yellowOkHold end
function M.ai(t,frame,p,profile,inc,states,rows,now)
 if not p.aiPenalties or C.solo(profile) then clear(t.ai.giveBack); return nil end
 -- Correctif 1.63 (règlement du tour de formation) : aucune sanction d'IA ni place à rendre pendant le tour de formation.
 if inc.formation and not inc.red then clear(t.ai.giveBack); t.whole=false; return nil end
 -- 2.0.4 (pilote, Monza, 18 novembre 10:53 : « place a rendre IA » sur le chemin de la grille, juste avant un
 -- tête-à-queue) : formation de la grille et feux d'un départ arrêté : les places de la grille décident de l'ordre, aucun
 -- dépassement d'IA jugé, aucune place à rendre.
 if (inc.standing=='grid' or inc.standing=='lights') and not inc.red then
  -- 2.0.5 c (relecture) : places dues avant la grille abandonnées avec elle (avant : la place et son délai survivaient
  -- pendant la retenue, l'IA était sanctionnée « delai depasse » à l'extinction des feux, voiture doublée revenue devant).
  for i,j in pairs(t.ai.owe) do t.ai.notes[#t.ai.notes+1]={kind='dropped',i=i,j=j,why='depart arrete'} end
  clear(t.ai.giveBack); clear(t.ai.owe); clear(t.ai.oweUntil); clear(t.ai.oweLate); for _,w in pairs(t.ai.waiting) do clear(w) end
  t.whole=false; return nil
 end
 local s=t.ai; local events=nil
 local whole=inc.neutral or inc.red
 if whole and not t.whole then t.wholeAt=now end
 t.whole=whole
 local transition=whole and now-t.wholeAt<K.passGiveBack
 for i=1,frame.count do
  local a=frame.cars[i]
  local ahead=s.ahead[i]; if not ahead then ahead={}; s.ahead[i]=ahead end
  local waiting=s.waiting[i]; if not waiting then waiting={}; s.waiting[i]=waiting end
  s.giveBack[i]=0; givenBack(t,s,frame,i,a,now)
  if a.valid and a.control and not a.player and not a.pit and not a.safetyCar and not s.dq[i] then
   -- Régime de la voiture (zone jaune, reprise jusqu'à la ligne) ou de tout le peloton (neutralisation, drapeau rouge),
   -- même hors piste. Un dépassement en attente survit à la fin du régime (place rendue ou sanction à l'échéance).
   -- Hors piste, le drapeau jaune de l'IA est suspendu par le pilotage : le régime est gardé (couper la piste pour
   -- doubler reste un dépassement sous drapeau).
   local relaunch=inc.cars[i].restart==true and inc.standing~='grid' and inc.standing~='lights'
   local regime=states[i].yellow or whole or relaunch or a.offtrack and s.regime[i]==true
   -- Beta 1.64 (lot 5) : IA autorisée à se dédoubler, ou arrivée pendant une arrivée neutralisée : rien de jugé.
   if inc.cars[i] and inc.cars[i].scFree then regime=false end
   -- Beta 1.50 : neutralisation (VSC, FCY, voiture de sécurité) ou tour de relance : la place prise est à rendre.
   local neutral=inc.neutral and not inc.red or relaunch
   -- Place due après un dépassement interdit sous neutralisation : rendue dès que la voiture doublée est de nouveau
   -- devant ; abandonnée si elle sort de la course, rentre aux stands, est accidentée ou disqualifiée, ou au bout du délai
   -- (suivie même après la fin de la neutralisation).
   local owed=s.owe[i]
   if owed then
    local b=frame.cars[owed]
    -- 2.1.0 (décision du pilote du 15 décembre, Red Bull Ring : IA en tête-à-queue 2 s après avoir doublé, sanctionnée
    -- pendant ses essais de redémarrage) : accident de celle qui doit la place : place abandonnée, sans sanction.
    local why=(not b.valid or b.finished) and 'hors course' or b.pit and 'aux stands' or (inc.cars[owed] and inc.cars[owed].incident) and 'accidentee'
     or inc.cars[i] and inc.cars[i].incident and 'accidentee'
     or s.dq[owed] and 'disqualifiee' or now>=(s.oweUntil[i] or 0) and 'delai depasse'
    local back=P.relative(a,b,frame.length,t.rel)
    -- 2.0.5 c (relecture) : place rendue constatée même à l'échéance (jamais « delai depasse » voiture doublée devant).
    if (not why or why=='delai depasse') and back.same and back.long>(a.length+b.length)*0.5 then
     s.notes[#s.notes+1]={kind='given',i=i,j=owed}; s.owe[i]=nil; s.oweUntil[i]=nil; s.oweLate[i]=nil
    elseif why then
     s.notes[#s.notes+1]={kind='dropped',i=i,j=owed,why=why}; s.owe[i]=nil; s.oweUntil[i]=nil
     -- Correctif 1.63 : place à rendre d'abord (sans sanction) et jamais rendue à temps : sanction maintenant.
     if s.oweLate[i] and why=='delai depasse' then events=sanction(t,s,i,owed,a,p,now,events,false) end
     s.oweLate[i]=nil
    else s.giveBack[i]=owed end
   end
   local was=s.regime[i]; s.regime[i]=regime
   if not regime and t.retake[i] then clear(t.retake[i]) end
   -- Hors régime, déjà sortie du précédent et sans dépassement en attente : rien à suivre (la liste « devant » est
   -- vidée au prochain régime).
   if regime or was or next(waiting)~=nil then
    -- Début du régime : on repart des voitures devant ; un dépassement déjà côte à côte peut s'achever.
    if regime and not was then clear(ahead) end
    -- Voitures suivies devenues dépassables (hors piste, aux stands, accidentées, sanctionnées) : oubliées, même hors
    -- de la perception (une voiture hors piste n'y figure pas) ; doublées pendant ce temps, ce n'est pas une infraction.
    -- Beta 1.50 : sous neutralisation, une voiture qui purge une sanction n'est pas dépassable (file).
    local spare=not (whole and not inc.red)
    for j in pairs(ahead) do if passable(frame.cars[j],inc.cars[j],p,now) or spare and serving(t,j,now,frame.player) then ahead[j]=nil end end
    for j in pairs(waiting) do if passable(frame.cars[j],inc.cars[j],p,now) or allowed(states[i],j,now,whole) or spare and serving(t,j,now,frame.player) then waiting[j]=nil end end
    local row=rows[i]
    for k=1,row.count do
     local r=row.neighbors[k]; local j=r.index; local b=frame.cars[j]
     -- Voiture qui doit rendre la place à celle-ci (IA ou joueur) : la reprendre n'est pas un dépassement.
     local retake=entitled(t,i,j)
     -- Beta 1.48 : reprise de sa place de l'ordre figé au drapeau rouge : dépassement permis.
     local restore=Incidents.restoring(inc,i,j)
     if restore and r.same then Incidents.restored(inc,frame,i,j,r.long,(a.length+b.length)*0.5) end
     local owed=(s.waiting[j] and s.waiting[j][i] or 0)>now or j==frame.player and (t.waiting[i] or 0)>now or retake or restore
     if retake then local fresh=P.relative(a,b,frame.length,t.rel); if fresh.same and fresh.long<-(a.length+b.length)*0.5 then t.retake[i][j]=nil end end
     -- 2.1.0 (décision du pilote du 15 décembre, Red Bull Ring : IA devant la voiture de sécurité qui ne la repasse
     -- jamais, sanctionnée au bout de K.aiGiveBackMax s) : voiture de sécurité doublée : sa propre règle seulement
     -- (src/incidents.lua : place à rendre, laissée si elle reste retenue derrière, oubliée sur un accident).
     if passable(b,inc.cars[j],p,now) or owed or allowed(states[i],j,now,whole) or not r.same or abs(r.long)>K.passWatch or j==(inc.safety or 0) then ahead[j]=nil
     else
      local half=(a.length+b.length)*0.5
      -- Devant (de nouveau) : place rendue.
      if r.long>half then ahead[j]=true; waiting[j]=nil
      elseif r.long<-half then
       if ahead[j] and regime then
        -- Correctif 1.63 (grilles de 60, rapport public : une sanction à chaque petite permutation du peloton dense) :
        -- sous neutralisation (hors transition), la place se rend d'abord (owe, K.aiGiveBackMax s au plus), sanction
        -- seulement si elle n'est pas rendue à temps ; dans une zone jaune, au premier tour attentif ou en doublant une
        -- voiture qui évite ou lève fortement le pied (moins de K.passLenientRatio de la vitesse du doubleur) : place à
        -- rendre avant l'échéance K.passGiveBack, sinon sanction. Règle réelle : « rendre la place ».
        local lenient=not transition and not inc.red and (neutral or (states[i].flW or 0)>0 or states[j]~=nil and states[j].state=='AVOID' or (b.kmh or 0)<(a.kmh or 0)*K.passLenientRatio)
        if transition then waiting[j]=deadline(t.wholeAt,now)
        elseif lenient and neutral then grant(t,j,i); if not s.owe[i] then owe(s,i,j,now); s.oweLate[i]=true end
        elseif lenient then waiting[j]=deadline(now,now)
        -- Une infraction au plus par délai, comme pour le joueur : plusieurs voitures doublées d'un coup, une sanction ;
        -- la voiture doublée peut reprendre sa place dans tous les cas.
        else grant(t,j,i); if now-(s.lastAt[i] or -math.huge)>=K.penaltyCooldown then events=sanction(t,s,i,j,a,p,now,events,neutral) elseif neutral then owe(s,i,j,now) end end
       end
       ahead[j]=false
      end
     end
    end
    local earliest=math.huge
    for j,due in pairs(waiting) do
     if now>=due then
      waiting[j]=nil; grant(t,j,i)
      if now-(s.lastAt[i] or -math.huge)>=K.penaltyCooldown then events=sanction(t,s,i,j,a,p,now,events,neutral) elseif neutral then owe(s,i,j,now) end
     elseif due<earliest then earliest=due; s.giveBack[i]=j end
    end
   end
  -- Voie des stands : rien n'est suivi (places gagnées par un arrêt).
  elseif a.pit then clear(ahead); clear(waiting)
   if s.owe[i] then s.notes[#s.notes+1]={kind='dropped',i=i,j=s.owe[i],why='aux stands'}; s.owe[i]=nil; s.oweUntil[i]=nil; s.oweLate[i]=nil end
  end
 end
 return events
end
-- Infractions et disqualifications conservées à travers un rechargement de l'app au cours de la même session : joueur,
-- puis IA par index et identité.
function M.serialize(t,frame,session)
 local rows={tostring(session),string.format('P,%d,%d',t.count,t.disqualified and 1 or 0)}
 for i=1,frame.count do
  local n=t.ai.count[i]; local a=frame.cars[i]; local identity=a.identity or a.id
  if n and n>0 and type(identity)=='string' and identity:match('^[%w_%-]+$') then rows[#rows+1]=string.format('%d,%d,%d,%s',i,n,t.ai.dq[i] and 1 or 0,identity) end
 end
 return table.concat(rows,'\n')
end
-- Données mises en attente : rendues après la remise à zéro du premier pas du moteur (nouvelle session vue par l'app
-- rechargée).
function M.restore(t,text,session)
 t.pending=nil
 if type(text)~='string' or #text>K.maxZoneBytes then return end
 local pending={session=session,rows={}}; local first=true
 for line in text:gmatch('[^\n]+') do
  if first then first=false; if line~=tostring(session) then return end
  else
   local count,dq=line:match('^P,(%d+),([01])$')
   if count then pending.count=math.min(tonumber(count),K.counterMax); pending.dq=dq=='1'
   else
    local index,n,d,identity=line:match('^(%d+),(%d+),([01]),([%w_%-]+)$')
    if index and tonumber(index)>=1 and tonumber(index)<=K.maxCars then
     pending.rows[#pending.rows+1]={index=tonumber(index),count=math.min(tonumber(n),K.counterMax),dq=d=='1',identity=identity}
    end
   end
  end
 end
 if not first then t.pending=pending end
end
-- Rendues dans la même session seulement ; sanctions des IA à la voiture de même identité au même index.
function M.resume(t,frame)
 local pending=t.pending
 if not pending or frame.count==0 then return end
 t.pending=nil
 if frame.session~=pending.session then return end
 -- Joueur disqualifié : drapeau noir de nouveau imposé (l'instance précédente l'a levé en se déchargeant).
 if pending.count then t.count=pending.count; t.disqualified=pending.dq; if pending.dq then t.kind='dq'; t.requestId=t.requestId%K.counterMax+1 end end
 for _,row in ipairs(pending.rows) do
  local a=frame.cars[row.index]
  if a and a.valid and (a.identity or a.id)==row.identity then t.ai.count[row.index]=row.count; if row.dq then t.ai.dq[row.index]=true end end
 end
end
return M
