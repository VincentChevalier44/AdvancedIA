local U=require('src/util')
local Progress=require('src/raceprogress')
local C=require('src/config')
local Director=require('src/director')
local Perception=require('src/perception')
local Flash=require('src/flash')
local Classes=require('src/classes')
local Traffic=require('src/traffic')
local Weather=require('src/weather')
local Incidents=require('src/incidents')
local Dangerfile=require('src/dangerfile')
local Pits=require('src/pits')
local Pitplan=require('src/pitplan')
local Panel=require('src/panel')
local Penalties=require('src/penalties')
-- Beta 1.42 : stratégie et sanctions des IA (modules remplis par les fourches de comportement).
local Strategy=require('src/strategy')
local Sanctions=require('src/sanctions')
local Delta=require('src/delta')
local Mistakes=require('src/mistakes')
local HudInfo=require('src/hudinfo')
local Flood=require('src/flood')
local Lights=require('src/lights')
local Grid=require('src/grid')
local Merge=require('src/merge')
-- Beta 1.59 : stratégies de départ variées et arrêt aux stands pour dégâts (réglages coupés par défaut).
local StartVar=require('src/startvar')
local Slide=require('src/slide') -- 2.0.8.1 : anti-glissade des IA
local Drivers=require('src/drivers') -- 2.1.0 : réglages pilote par pilote
local DamagePit=require('src/damagepit')
-- Beta 1.60 (étape de base) : modules des tranches A à E, vides tant que leur tranche n'est pas livrée.
local Priority=require('src/priority')
local Rear=require('src/rear')
local Blame=require('src/blame')
local RaceStats=require('src/racestats') -- 2.0.8-test2h23 : bilan chiffré de la course (journal seulement)
local Snapshot=require('src/snapshot') -- 2.1.0 : écart à la trajectoire au moment d'une secousse (M.bumpStep)
local Mood=require('src/mood')
local Wear=require('src/wear')
local Pitloss=require('src/pitloss')
local Formation=require('src/formation')
local Convoy=require('src/convoy') -- 2.0.4 : tour de formation en file stricte
-- Beta 1.61 (étape de base) : modules des tranches A à E (vides tant que leur tranche manque).
local ZoneLearn=require('src/zonelearn')
local Pacemap=require('src/pacemap')
local Nuance=require('src/nuance')
local Antics=require('src/antics')
local Wx=require('src/wx')
-- Beta 1.47 : premier tour attentif (départ et relances, course).
local FirstLap=require('src/firstlap')
local Quali=require('src/quali')
-- Beta 1.59 : vrais passages en piste des IA (essais et qualifications), audit des entrées aux stands (course).
local Runs=require('src/runs')
-- Beta 1.56 : annonce des pénalités d'AC actives (vos limites de piste gérées par l'app).
local L=require('src/lang')
local K=C.K
local M={power=require('src/f1timing'),crews=require('src/crews'),craft=require('src/racecraft'),surface=require('src/surface'),signals=require('src/signals')}
-- Beta 1.59 : plan d'arrêt du joueur publié par SpotterEnginer (contrat v1 convenu avec sa session :
-- « v=1;lap=N;compound=-;state=planned|boxnow|done|none;window=a-b;boxcalls=0|1;stamp=s »). Lecture seule, champs inconnus
-- ignorés ; nil si absent, trop long, d'une autre version ou illisible.
local sePlanStates={planned=true,boxnow=true,done=true,none=true}
function M.parsePitPlan(text)
 if type(text)~='string' or #text>K.sePlanBytes or text:sub(1,4)~='v=1;' then return nil end
 local fields={}
 for key,value in text:gmatch('(%w+)=([^;]*)') do fields[key]=value end
 local lap,stamp=tonumber(fields.lap),tonumber(fields.stamp)
 if not sePlanStates[fields.state] or not stamp or stamp~=stamp or stamp<0 then return nil end
 if fields.state~='none' and not (lap and lap==math.floor(lap) and lap>=1 and lap<=K.sePlanLapMax) then return nil end
 return {state=fields.state,lap=lap or 0,stamp=stamp}
end

-- Mode mesure demandé par WHK Auto Diag (2.2.0, décision du pilote du 21 déc. 2026 ; interrupteur éteint par défaut
-- côté Auto Diag). Clé lue une fois par seconde : v=1;state=…;quiet=<0|1>;…;stamp=<s>, 160 octets au plus, clés
-- inconnues ignorées. La demande tient tant que quiet=1 et que stamp a avancé depuis moins de 6 s ; sinon retour
-- immédiat à la normale. Effet (e.run.measureQuiet) : aucune nouvelle erreur de pilotage, perte de concentration ni
-- panne ; les réglages enregistrés ne changent jamais ; ce qui est en cours va à son terme.
function M.parseMeasure(text)
 if type(text)~='string' or #text>K.measureBytes or text:sub(1,4)~='v=1;' then return nil end
 local fields={}
 for key,value in text:gmatch('(%w+)=([^;]*)') do fields[key]=value end
 local stamp=tonumber(fields.stamp)
 if (fields.quiet~='0' and fields.quiet~='1') or not stamp or stamp~=stamp or stamp<0 then return nil end
 return {quiet=fields.quiet=='1',stamp=stamp}
end
-- clock : horloge de l'app (s depuis son chargement) ; allowed : app active, solo hors ligne, pas de relecture.
-- Renvoie le texte de l'accusé à écrire (AdvancedIA.measure) ou nil ; quiet=0 écrit une fois quand la demande tombe.
function M.measureStep(e,text,clock,allowed)
 local s=e.measure; if not s then s={stampAt=-math.huge,acked=false,clock=0}; e.measure=s end
 s.clock=math.max(s.clock,clock or 0)
 local d=M.parseMeasure(text)
 if d and d.stamp~=s.stamp then s.stamp=d.stamp; s.stampAt=s.clock end
 local quiet=allowed==true and d~=nil and d.quiet and s.clock-s.stampAt<K.measureStale
 local was=e.measureQuiet==true
 e.measureQuiet=quiet
 if quiet~=was then U.log(e.log,e.time or 0,'INFO',quiet and 'mode mesure de WHK Auto Diag: debut (erreurs volontaires, pertes de concentration et pannes suspendues)' or 'mode mesure de WHK Auto Diag: fin',-1) end
 if quiet or s.acked then s.acked=quiet; return string.format('v=1;quiet=%d;stamp=%.1f',quiet and 1 or 0,s.clock) end
 return nil
end
-- Au déchargement de l'app : accusé quiet=0 si un accusé quiet=1 avait été écrit.
function M.measureRelease(e)
 local s=e.measure
 if not (s and s.acked) then return nil end
 if e.measureQuiet then U.log(e.log,e.time or 0,'INFO','mode mesure de WHK Auto Diag: fin',-1) end
 s.acked=false; e.measureQuiet=false; s.clock=s.clock+0.1
 return string.format('v=1;quiet=0;stamp=%.1f',s.clock)
end
-- Mode du rappel d'arrêt du joueur d'après ce plan : nil (rappels de l'app), 'quiet' (le plan est suivi : rien avant son
-- tour) ou 'box' (son tour : rappel autorisé). Nos règles restent la référence : plan absent, figé, sans plan, arrêt
-- donné pour fait alors qu'il est encore dû, tour hors de notre fenêtre ou « rentrez » fenêtre fermée : nil.
function M.pitPlanMode(e,frame,player,due,now)
 local s=e.sePlan
 if not due or e.profile~='C' or not s then return nil end
 if s.raw~=s.parsedFor then s.parsedFor=s.raw; s.plan=M.parsePitPlan(s.raw) end
 local plan=s.plan
 if not plan then return nil end
 -- Horodatage figé (plus de K.sePlanStale s du temps du moteur, qui ne passe pas en pause) : plan oublié ; horodatage qui
 -- recule (nouvelle session, rechargement) : repris de zéro.
 if plan.stamp~=s.stamp then s.stamp=plan.stamp; s.stampAt=now end
 if not s.stampAt or now-s.stampAt>K.sePlanStale then return nil end
 if plan.state=='none' or plan.state=='done' then return nil end
 if plan.state=='boxnow' then
  if e.pits.state~='open' then return nil end
  -- Stands fermés par nos règles : jamais « rentrez » (l'overlay montre déjà STANDS FERMÉS).
  return e.incidents.pitsClosed and 'quiet' or 'box'
 end
 local current=(player and player.lap or 0)+1
 if plan.lap<current then return nil end
 -- Beta 1.59 (relecture) : fin de fenêtre proche (course chronométrée, fenêtre de CSP comprises) : nos rappels.
 local w=e.pits
 if w.close>w.open and w.position>=w.close-(w.close-w.open)*K.pitRemindLate then return nil end
 if not e.pits.csp and frame.sessionLaps>0 and not frame.timedRace and e.pits.close>0 and (plan.lap-1)/frame.sessionLaps>e.pits.close then return nil end
 return 'quiet'
end
-- Beta 1.60 : conseil d'undercut ou d'overcut du joueur publié par SpotterEnginer, contrat v1 convenu avec sa session :
-- « v=1;mode=undercut|overcut|cover|none;rival=<indice AC|-1>;gain=<s, une décimale|-1.0>;lap=<tour d'arrêt|0>;
-- stamp=<s entières du simulateur> », K.seStrategyBytes octets au plus, écrit au changement, périmé après
-- K.seStrategyStale s sans que stamp avance (même règle que le plan d'arrêt). Lecture seule ; champs inconnus ignorés,
-- autre version ignorée. AFFICHAGE ET JOURNAL SEULEMENT : jamais lu par les IA, nos règles restent la référence. Rend
-- le conseil, ou nil et la cause du refus.
local seStratModes={none=true,undercut=true,overcut=true,cover=true}
function M.parseStrategy(text)
 if type(text)~='string' then return nil,'illisible' end
 if #text>K.seStrategyBytes then return nil,'trop longue' end
 if text:sub(1,4)~='v=1;' then return nil,'version' end
 local fields={}
 for key,value in text:gmatch('(%w+)=([^;]*)') do fields[key]=value end
 local stamp=tonumber(fields.stamp)
 if not seStratModes[fields.mode] or not stamp or stamp~=stamp or stamp<0 or stamp==math.huge then return nil,'illisible' end
 local rival,lap,gain=tonumber(fields.rival) or -1,tonumber(fields.lap) or 0,tonumber(fields.gain) or -1
 if rival~=rival or lap~=lap or gain~=gain then return nil,'illisible' end
 return {mode=fields.mode,rival=math.floor(U.clamp(rival,-1,K.maxCars)),lap=math.floor(U.clamp(lap,0,K.sePlanLapMax)),
  gain=U.clamp(gain,-K.seStrategyMax,K.seStrategyMax),stamp=math.floor(stamp)}
end
local function seStrategyIgnored(e,s,why,now)
 s.ignored=s.ignored or {}
 if s.ignored[why] then return end
 s.ignored[why]=true
 U.log(e.log,now,'INFO','SpotterEngineer strategie: ignoree ('..why..')',-1)
end
-- À chaque image (course) : conseil valable montré sur le rappel d'arrêt du joueur (e.incidents.seStrategyMode et
-- seStrategyTarget, src/panel.lua) et journalisé à chaque changement, avec notre propre temps perdu appris à côté du
-- sien. Figé plus de K.seStrategyStale s du temps du moteur : oublié ; horodatage qui recule : repris de zéro.
function M.seStrategy(e,frame,player,now)
 local s=e.seStrategy; local inc=e.incidents
 inc.seStrategyMode=''; inc.seStrategyTarget=''
 if not s or e.profile~='C' or type(s.raw)~='string' or s.raw=='' then return end
 if s.raw~=s.parsedFor then
  local why
  s.parsedFor=s.raw; s.plan,why=M.parseStrategy(s.raw)
  if not s.plan then seStrategyIgnored(e,s,why,now) end
 end
 local plan=s.plan
 if not plan then return end
 if plan.stamp~=s.stamp then s.stamp=plan.stamp; s.stampAt=now end
 if not s.stampAt or now-s.stampAt>K.seStrategyStale then seStrategyIgnored(e,s,'figee',now); return end
 local target=''
 local b=plan.rival>=0 and frame.cars[plan.rival+1]
 if b and b.valid and b.index==plan.rival and not b.player then target=b.name or '' end
 if plan.mode~=s.logMode or plan.rival~=s.logTarget or plan.lap~=s.logLap then
  s.logMode=plan.mode; s.logTarget=plan.rival; s.logLap=plan.lap
  local pc=player and e.pits.cars[frame.player]
  U.log(e.log,now,'INFO',string.format('SpotterEngineer strategie: %s (rival %s, tour %d, gain %.1f s ; notre temps perdu aux stands %.1f s)',plan.mode,target~='' and target or '-',plan.lap,plan.gain,
   Pitloss.loss(e.pitloss,pc and pc.lapTime or 0)),-1)
 end
 if plan.mode~='none' then inc.seStrategyMode=plan.mode; inc.seStrategyTarget=target end
end
-- Journal du départ (Beta 1.24) : maintien de ligne (IA mesurées, décalées de la trajectoire) et pneus de chaque IA,
-- pour vérifier en jeu le premier virage et les gommes montées.
local function startReport(e,frame,now)
 local n,measured,offset,held,sides=0,0,0,0,0; local tyres,order={},{}
 e.startRadar=0; e.startLift=0; e.startHold=0; e.startSpeedLogged=false
 -- 2.1.0u : bilan des déboîtements et du pied gardé au départ (après K.sdMax s).
 e.startDodgeLogged=false; e.stats.startDodge=0; e.stats.startDodgeAbort=0; e.stats.startDodgeEnd=0; e.stats.startDodgeNone=0; e.stats.rushKeep=0; e.rushTopMax=0
 for i=1,frame.count do
  local a=frame.cars[i]
  if a.valid and a.control and not a.player and not a.safetyCar then
   n=n+1
   if a.splineLatValid then measured=measured+1 end
   if (e.states[i].laneMeters or 0)~=0 then offset=offset+1 end
   if (e.states[i].lane or 0)~=0 then held=held+1 end
   if (a.leftWidth or 0)>0 and (a.rightWidth or 0)>0 then sides=sides+1 end
   local index=a.compoundIndex or -1
   local key=index..' '..((a.tyreNames and a.tyreNames[index] or '?')..' '..(a.tyreLongNames and a.tyreLongNames[index] or ''))
   if not tyres[key] then tyres[key]=0; order[#order+1]=key end
   tyres[key]=tyres[key]+1
  end
 end
 U.log(e.log,now,'INFO',string.format('depart: maintien de ligne %s, %d IA, trajectoire mesuree %d, decalees %d, maintenues %d, largeur connue %d, signe %d ; prudence x%.2f, agressivite x%.2f (depart rapide %.2f) ; drapeaux bleus %s (%.0f m) ; radar avant %s',
  e.run.startLaneHold and 'actif' or K.startFiles and e.run.firstLapCare and 'deux files' or 'coupe',n,measured,offset,held,sides,e.runtimeG.offsetSign or 0,e.run.startCautionMult,e.run.startAggrMult,C.startRush(e.run),e.run.blueFlagEnabled and 'actifs' or 'coupes',e.run.blueFlagRange,e.runtimeG.useBrakeAssist and 'actif' or 'coupe'),-1)
 local parts={}; for _,key in ipairs(order) do parts[#parts+1]=tyres[key]..' x '..key end
 U.log(e.log,now,'INFO','pneus au depart: '..(#parts>0 and table.concat(parts,', ') or 'inconnus'),-1)
end
-- Beta 1.55 (essais du 9 novembre à Imola : IA vues en pneus pluie, toutes comptées en gommes sèches) : gommes de chaque
-- modèle de voiture des IA (noms courts et longs, classe retenue par l'app), une fois par session.
local function tyreModels(e,frame,now)
 if now<e.tyreModelsAt then return end
 e.tyreModelsAt=now+K.tyreModelsPeriod
 for i=1,frame.count do
  local a=frame.cars[i]
  if a.valid and a.tyresKnown and not a.player and a.id and a.tyreClass and not e.tyreModels[a.id] then
   e.tyreModels[a.id]=true
   local parts={}
   for index=0,K.maxTyreCompounds-1 do
    local short=a.tyreNames[index]; if not short then break end
    parts[#parts+1]=string.format('%s (%s) %s',short,a.tyreLongNames[index] or '',a.tyreClass[index] or '?')
   end
   U.log(e.log,now,'INFO',string.format('gommes du modele %s: %s',a.id,table.concat(parts,', ')),i)
  end
 end
end
-- Délai laissé à la direction de course avant l'évacuation d'une IA immobile en pleine piste (Beta 1.24), pour ne
-- jamais court-circuiter les règles : incident majeur puis neutralisation choisie (VSC, FCY, voiture de sécurité),
-- escalade en voiture de sécurité ou drapeau rouge (plusieurs voitures en cause en piste), neutralisation en cours.
-- 0 : aucune règle ne peut découler de cette voiture (seule en piste sous drapeau jaune local), évacuation rapide.
local function decisionTime(e,neutral)
 local p,t=e.run,e.incidents
 local race=e.profile=='C'
 local escalation=race and p.safetyCarEscalation and t.safety>0 and not t.safetyFailed
 local red=(race or e.profile=='P' or e.profile=='Q') and p.redFlagEnabled
 local several=t.onTrack>=2
 local delay=0
 -- Délais de la Beta 1.23 : fenêtre du drapeau rouge (K.redIncidentStill s d'arrêt simultané) et de l'escalade.
 if neutral or several and (red or escalation) then delay=K.neutralRecoverTime end
 -- Incident majeur déclaré à majorIncidentTime s : la neutralisation (ou l'escalade) a le temps d'être décidée.
 if race and p.neutralization~='local' or (neutral or several) and escalation then delay=math.max(delay,p.majorIncidentTime+K.ruleDecision) end
 return delay
end
-- Journal des contacts entre voitures (Beta 1.24) : qui touche qui et comment, une fois par paire toutes les
-- K.contactLogPeriod s, pour régler le radar sur des faits. Au plus K.contactLogBudget lignes par seconde entre IA
-- (un carambolage ne noie pas les lignes d'incident) ; un contact avec le joueur est toujours noté.
-- 2.1.0 (décision du pilote du 16 décembre) : contact entre IA dont l'une tenait un décalage : décalage de chacune et
-- règle qui le tenait (src/director.lua M.offsetNote), une ligne avec celle du contact.
function M.contactOffsets(e,frame,i,j,now)
 local a,b=frame.cars[i],frame.cars[j]
 local oa,ob=e.commands[i].offset or 0,e.commands[j].offset or 0
 if a.player or b.player or math.abs(oa)<K.offsetWhyMin and math.abs(ob)<K.offsetWhyMin then return end
 U.log(e.log,now,'INFO',string.format('contact, decalages: %s %+.2f (%s) ; %s %+.2f (%s)',a.name,oa,(Director.offsetNote(e.states[i],now)),b.name,ob,(Director.offsetNote(e.states[j],now))),i)
 -- 2.2.0 : ligne alternative suivie par chacune au moment du choc (src/lineuse.lua), seulement si l'une des deux en suit une.
 local la,lb=e.states[i].lineKind,e.states[j].lineKind
 if la or lb then U.log(e.log,now,'INFO',string.format('contact, lignes: %s %s ; %s %s',a.name,la or 'circuit',b.name,lb or 'circuit'),i) end
end
local function contacts(e,frame,now)
 local second=math.floor(now)
 if e.contactSecond~=second then e.contactSecond=second; e.contactCount=0 end
 for i=1,frame.count do
  local a=frame.cars[i]; local j=a.collidedWith or -1
  if a.valid and j>=1 and j<=frame.count and j~=i and frame.cars[j].valid then
   local key=i<j and i*K.maxCars+j or j*K.maxCars+i
   local next=e.contacts[key]
   local b=frame.cars[j]
   -- Beta 1.60 : responsabilité des collisions (src/blame.lua), à chaque image où CSP signale le contact.
   Blame.contact(e.blame,e,frame,i,j,now)
   -- Beta 1.47 : dernier contact de chaque voiture (limites de piste : pas d'avertissement pour une voiture poussée).
   if e.lastContactAt then e.lastContactAt[i]=now; e.lastContactAt[j]=now end
   local hit=math.abs(a.kmh-b.kmh); local si,sj=e.states[i],e.states[j]; if si and (si.top or 0)>0 then si.topHit=math.max(si.topHit or 0,hit) end; if sj and (sj.top or 0)>0 then sj.topHit=math.max(sj.topHit or 0,hit) end -- 2.2.0 : src/director.lua, M.topTrust
   -- Beta 1.41 : chaque contact compté sur la minute (une fois par paire et par K.contactLogPeriod s), même au-delà du
   -- budget de lignes du journal ; avant, le résumé comptait les reprises au calme, pas les contacts.
   local seen=e.contactSeen[key]
   if not seen or now>=seen or seen-now>K.contactLogPeriod then e.contactSeen[key]=now+K.contactLogPeriod; e.stats.contactEvent=(e.stats.contactEvent or 0)+1; RaceStats.contact(e.raceStats,e,frame,i,j,now) end
   -- 2.0.6 x (passe 22, course du 27 novembre : 27 lignes sur 58 étaient les mêmes paires coincées, notées de nouveau
   -- toutes les 10 s à 0-2 km/h ; décision du pilote du 27 novembre) : paire encore en contact (vue en contact il y a
   -- moins de K.contactLiveGap s) à moins de K.contactStillKmh km/h d'écart : pas de nouvelle ligne. Journal seulement :
   -- responsabilité, dernier contact, compte de la minute et budget sont inchangés.
   local live=e.contactLive[key]; e.contactLive[key]=now
   local still=live~=nil and live<=now and now-live<=K.contactLiveGap and math.abs(a.kmh-b.kmh)<K.contactStillKmh
   if not still and (not next or now>=next or next-now>K.contactLogPeriod) and (a.player or b.player or e.contactCount<K.contactLogBudget) then
    e.contacts[key]=now+K.contactLogPeriod
    if not a.player and not b.player then e.contactCount=e.contactCount+1 end
    local rel=Perception.relative(a,b,frame.length,e.contactRel)
    local text
    if math.abs(rel.lat)>=(a.width+b.width)*0.5 then text=string.format('contact: %s et %s se touchent sur le cote',a.name,b.name)
    elseif rel.long>0 then text=string.format('contact: %s touche l arriere de %s',a.name,b.name)
    else text=string.format('contact: %s touche l arriere de %s',b.name,a.name) end
    U.log(e.log,now,'INFO',string.format('%s (%.0f km/h d ecart)',text,math.abs(a.kmh-b.kmh)),i)
    M.contactOffsets(e,frame,i,j,now)
   end
  end
 end
end
-- Message à l'écran de chaque pénalité du joueur.
local penaltyMessages={delta='penaltyDelta',pass='penaltyPass',red='penaltyRed',stop='penaltyStop',jump='penaltyJump'}
function M.new(g,profiles,drivers)
 local initial=g.autoProfile and 'J' or g.manualProfile
 local e={g=g,profiles=profiles,drivers=drivers or Drivers.new(''),profile=initial,p=profiles[initial],states={},commands={},perception=Perception.new(),
  flash=Flash.new(),classes=Classes.new(),traffic=Traffic.new(),weather=Weather.new(),slide=Slide.new(),incidents=Incidents.new(),pits=Pits.new(),pitplan=Pitplan.new(),panel=Panel.new(),penalties=Penalties.new(),delta=Delta.new(),mistakes=Mistakes.new(),deltaBeep={beepId=0,volume=1,nextAt=0},drsRule={restart=false,started=false,seen=false,travel={},last={},leader=0,reason=''},drs={was=false,beepId=0,volume=1},run={},runtimeG={},zones={},frame=nil,time=0,startedAt=0,session=-1,sessionType=-1,
  configured='',seed=-1,revision=0,configuredRevision=-1,eventSalt=0,wasStarted=false,
  log=U.newLog(K.logLines,K.logRate,K.logDedup),errors=0,frames=0,activeCount=0,maxFrame=0,meanFrame=0,
  guard='init',guardKind=nil,onlineLogKind=nil,onlineLogAt=-math.huge,onlineWas=false,panic=false,returning=false,pitSpline=-1,pitEntry=-1,zoneStart=-1,
  flood={user='',system=nil,writable=false,loaded=false,minLength=K.floodMinLength,at=0},probeSeen=false}
 e.announce=function(kind,value,extra,text) Incidents.message(e.incidents,kind,value,extra,text) end
 -- Événements des modules purs vers le journal circulaire (et le journal de session sur disque).
 -- Beta 1.59 (relecture) : lignes DEBUG seulement avec le journal détaillé (règle des autres lignes DEBUG).
 e.note=function(level,message,index) if level=='DEBUG' and not (e.runtimeG and e.runtimeG.debugLog) then return end U.log(e.log,e.time,level,message,index) end
 -- Compteurs d'événements de la minute écoulée, relevés et remis à zéro par le résumé du journal.
 e.stats={}
 -- 2.0.6 (passe 34) : meilleurs tours réels des IA (bestLaps), remis à zéro à chaque session et course relancée.
 e.bestLap={cars={},field=0,fieldName='',fieldText=''}
 -- Informations de l'overlay (Beta 1.25), lues par le panneau.
 e.hud=HudInfo.new(); e.panel.info=e.hud
 -- Panneaux lumineux du circuit et signaux FIA du joueur (Beta 1.32) ; dernier véhicule lent annoncé au journal.
 e.lights=Lights.new(); e.slowLogged=0; e.tyreModels={}; e.tyreModelsAt=0
 -- Départ arrêté après un drapeau rouge (Beta 1.34) : places de grille, formation, feux ; capacités vues par le
 -- script principal (retenue, allure, décalage).
 e.grid=Grid.new(); e.gridCaps=false
 -- Contacts déjà notés (Beta 1.24) : prochaine ligne permise par paire de voitures.
 e.contacts={}; e.contactRel={}; e.contactSecond=-1; e.contactCount=0
 e.contactSeen={}; e.lastContactAt={}; e.contactLive={}
 e.incidents.note=e.note; e.pits.note=e.note
 -- Beta 1.41 : sortie des stands (jonction, retenue au bout de la voie).
 e.merge=Merge.new()
 e.fl=FirstLap.new()
 -- Beta 1.51 : session (circuit#indice) dont le préréglage intégré est appliqué ; tampon des réglages gardés.
 e.presetSession=''; e.presetSessionDirty=false; e.presetKept={}
 -- Beta 1.51 : tours lancés en essais et qualifications.
 e.quali=Quali.new()
 -- Beta 1.42 : stratégie et sanctions des IA ; avancement de la course (tours restants, -1 inconnu).
 e.strategy=Strategy.new(); e.sanctions=Sanctions.new(); e.race={progress=-1,lapsLeft=-1,known=false}
 -- Beta 1.60 : états des modules des tranches A à E.
 e.raceStats=RaceStats.new()
 e.rear=Rear.new(); e.blame=Blame.new(); e.mood=Mood.new(); e.wear=Wear.new(); e.pitloss=Pitloss.new(); e.formation=Formation.new()
 -- Beta 1.61 : états des modules des tranches A à E ; textes des clés annexes publiées pour SpotterEnginer (clé → texte,
 -- écrits par l'hôte quand ils changent).
 e.zonelearn=ZoneLearn.new(); e.pacemap=Pacemap.new(); e.danger=Dangerfile.new(); e.nuance=Nuance.new(); e.antics=Antics.new(); e.wx=Wx.new(); e.sideText={}
 for i=1,K.maxCars do
  local s=Director.newState(); s.slot=i; e.states[i]=s
  -- Relecture 1.52 : dernier saut de position (IA anormalement lente), décalé par M.rebase (C.optionalTimerFields).
  s.slowTeleportAt=-math.huge
  e.commands[i]={active=false,offset=0,level=1,aggression=0.5,caution=1,brake=0,speedLimit=K.unlimitedSpeed,yellowLimit=K.unlimitedSpeed,crawlKmh=K.unlimitedSpeed,stopHold=false,recover=false,towWake=false,towReplace=false,penaltyPass=false,flashEvent=0,rulePit=false,pitHold=false,pitCompound=-1,pitVisit=0,scPark=false,scSpeed=K.unlimitedSpeed,mistakeId=0,mistakeKind='',mistakeCause='',mistakeTime=0,mistakeSeverity=1,fuelTarget=-1,fuelLaps=0,fuelSet=-1,pitRepair=false,startDelay=-1,startDelayFor='',levelScale=1,throttleLimit=1,wearId=0,wearWheel=0,wearKm=0}
 end
 return e
end
function M.changed(e) e.revision=(e.revision+1)%K.counterMax end
function M.select(e,profile)
 if e.profiles[profile] then e.profile=profile; e.p=e.profiles[profile]; e.g.manualProfile=profile; e.g.autoProfile=false; M.changed(e) end
end
function M.sessionStarted(e)
 -- AC reuses the race index on restart, including a restart before the finish.
 if e.session>=0 and e.wasStarted then
  e.callbackSession=e.session
  e.callbackType=e.sessionType
 end
 e.loggedSession=nil
 M.reset(e,e.time,true)
 e.session=-1
end
function M.reset(e,now,keepOffset)
 for i=1,K.maxCars do Director.reset(e.states[i],now,keepOffset,true); e.commands[i].active=false end
 e.pitSpline=-1; e.eventSalt=(e.eventSalt+1)%K.counterMax; e.returning=keepOffset
end
function M.rebase(e,amount)
 e.time=e.time-amount; e.startedAt=e.startedAt-amount; if e.launchAt then e.launchAt=e.launchAt-amount end; if e.jumpGoAt then e.jumpGoAt=e.jumpGoAt-amount end; if e.jumpJudgeAt then e.jumpJudgeAt=e.jumpJudgeAt-amount end; e.panel.at=e.panel.at-amount; Penalties.rebase(e.penalties,amount); Delta.rebase(e.delta,amount); Mistakes.rebase(e.mistakes,amount); Slide.rebase(e.slide,amount); e.deltaBeep.nextAt=e.deltaBeep.nextAt-amount
 if e.panel.noticeUntil>-math.huge then e.panel.noticeUntil=e.panel.noticeUntil-amount end
 if e.panel.warnUntil>-math.huge then e.panel.warnUntil=e.panel.warnUntil-amount end
 Lights.rebase(e.lights,amount); Grid.rebase(e.grid,amount); Merge.rebase(e.merge,amount); Perception.rebaseTrack(e.perception,amount)
 if e.slowLoggedAt then e.slowLoggedAt=e.slowLoggedAt-amount end
 if e.tyreModelsAt>0 then e.tyreModelsAt=e.tyreModelsAt-amount end
 if e.panel.changedAt>-math.huge then e.panel.changedAt=e.panel.changedAt-amount end
 -- Relecture 2.0.4 (E2) : début du drapeau vert affiché décalé aussi.
 if e.panel.startSeen then e.panel.startSeen=e.panel.startSeen-amount end
 e.classes.nextAt=e.classes.nextAt-amount; e.classes.bopAt=e.classes.bopAt-amount
 e.traffic.nextAt=e.traffic.nextAt-amount
 e.weather.pendingAt=e.weather.pendingAt-amount
 Incidents.rebase(e.incidents,amount); Pits.rebase(e.pits,amount); Pitplan.rebase(e.pitplan,amount); Strategy.rebase(e.strategy,amount); Sanctions.rebase(e.sanctions,amount); Quali.rebase(e.quali,amount)
 -- Relecture 1.52 : informations de l'overlay, premier tour attentif, prochaine décision de l'AI flood et sorties
 -- étalées des stands (sinon IA retenue près de 24 h si le décalage tombe pendant les sorties) décalées aussi.
 HudInfo.rebase(e.hud,amount)
 if e.raceClock and e.raceClock.since then e.raceClock.since=e.raceClock.since-amount end
 -- Relecture 1.59 : passages en piste et arrêts pour dégâts recalés aussi.
 Runs.rebase(e.runs,amount); DamagePit.rebase(e.damagePit,amount); DamagePit.rebaseDiag(e.engineDiag,amount) -- 2.0.8-test2h12
 -- Beta 1.60 : modules des tranches A à E et champs de priorité partagés (src/priority.lua).
 RaceStats.rebase(e.raceStats,amount)
 Rear.rebase(e.rear,amount); Blame.rebase(e.blame,amount); Mood.rebase(e.mood,amount); Wear.rebase(e.wear,amount); Pitloss.rebase(e.pitloss,amount); Formation.rebase(e.formation,amount)
 ZoneLearn.rebase(e.zonelearn,amount); Pacemap.rebase(e.pacemap,amount); Nuance.rebase(e.nuance,amount); Antics.rebase(e.antics,amount); Wx.rebase(e.wx,amount)
 for i=1,K.maxCars do Priority.rebase(e.states[i],amount) end; Director.rebase(e,amount)
 if e.sePlan and e.sePlan.stampAt then e.sePlan.stampAt=e.sePlan.stampAt-amount end
 if e.seStrategy and e.seStrategy.stampAt then e.seStrategy.stampAt=e.seStrategy.stampAt-amount end
 if FirstLap.rebase then FirstLap.rebase(e.fl,amount) end
 if e.enabledAt then e.enabledAt=e.enabledAt-amount end -- 2.0.6 (passe 34)
 for _,c in pairs(e.bestLap.cars) do c.seen=c.seen-amount; if c.at then c.at=c.at-amount end; if c.wait then c.wait.till=c.wait.till-amount end end
 e.flood.at=e.flood.at-amount
 local x=e.traffic.exits
 if x then
  x.at=x.at-amount
  for i=1,K.maxCars do
   if U.finite(x.releaseAt[i]) then x.releaseAt[i]=x.releaseAt[i]-amount end
   if U.finite(x.checkAt[i]) then x.checkAt[i]=x.checkAt[i]-amount end
  end
 end
 for i=1,K.maxCars do
  local s=e.states[i]
  for _,key in ipairs(C.timerFields) do if U.finite(s[key]) then s[key]=s[key]-amount end end
  -- Relecture 1.52 : champ facultatif absent (nil) : rien à décaler.
  for _,key in ipairs(C.optionalTimerFields) do local v=s[key]; if v and v>0 then s[key]=v-amount end end
  for j=1,K.directionLimit do if U.finite(s.directions[j]) then s.directions[j]=s.directions[j]-amount end end
  local r=e.flash.requests[i]; r.untilTime=r.untilTime-amount; r.readyAt=r.readyAt-amount; r.cornerUntil=r.cornerUntil-amount
  local q=e.flash.ai[i]; q.untilTime=q.untilTime-amount; q.readyAt=q.readyAt-amount
  if U.finite(r.lastSeen) then r.lastSeen=r.lastSeen-amount end
 end
 local f=e.flash
 f.onAt=f.onAt-amount
 if f.learnUntil>0 then f.learnUntil=f.learnUntil-amount end
 if U.finite(f.lastEdge) then f.lastEdge=f.lastEdge-amount end
 if U.finite(f.lastPulse) then f.lastPulse=f.lastPulse-amount end
 if U.finite(f.lastEvent) then f.lastEvent=f.lastEvent-amount end
 if U.finite(f.eventTime) then f.eventTime=f.eventTime-amount end
 for i=1,K.logLines do if U.finite(e.log[i].time) then e.log[i].time=e.log[i].time-amount end end
 e.log.second=-1; e.rebaseDelta=amount
 if e.log.burstUntil then e.log.burstUntil=e.log.burstUntil-amount end
end
-- 2.1.0 (règle du pilote du 10 décembre : journaux complets pour analyser chaque circuit et chaque voiture ; bonus de grip
-- activé sans aucune trace) : relevé complet des réglages effectifs (profil et réglages globaux) au premier réglage et à
-- chaque changement de profil, puis une ligne par réglage modifié (au plus K.settingsLogMax par changement).
local function settingText(v)
 if type(v)=='number' then return string.format('%.4g',v) elseif type(v)=='boolean' or type(v)=='string' then return tostring(v) end
end
local function settingsLog(e)
 if not e.log then return end
 local cur,keys={},{}
 for k,v in pairs(e.run or {}) do local t=settingText(v); if t then cur['p.'..k]=t end end
 -- Liste des retouches (2.1.0) : notée à part (preset_session), jamais comme un réglage.
 for k,v in pairs(e.runtimeG or {}) do local t=k~='retouched' and settingText(v); if t then cur['g.'..k]=t end end
 for k in pairs(cur) do keys[#keys+1]=k end
 local seen=e.settingsSeen
 if seen then for k in pairs(seen) do if cur[k]==nil then keys[#keys+1]=k end end end
 table.sort(keys)
 local changed={}
 if seen then for _,k in ipairs(keys) do if seen[k]~=cur[k] then changed[#changed+1]=k end end end
 -- Relevé complet : premier réglage, changement de profil, nouvelle session, ou changement d'ensemble (préréglage chargé,
 -- plus de K.settingsLogMax réglages) ; sinon une ligne par réglage modifié.
 if not seen or e.settingsProfile~=e.profile or #changed>K.settingsLogMax then
  local parts,part,n={},{},0
  for _,k in ipairs(keys) do
   if cur[k]~=nil then
    local item=k..'='..cur[k]
    if n+#item>K.settingsLogChunk and #part>0 then parts[#parts+1]=table.concat(part,' '); part={}; n=0 end
    part[#part+1]=item; n=n+#item+1
   end
  end
  if #part>0 then parts[#parts+1]=table.concat(part,' ') end
  for k,text in ipairs(parts) do U.logAlways(e.log,e.time,'INFO',string.format('reglages effectifs (profil %s) %d/%d: %s',e.profile,k,#parts,text),-1) end
 else
  for _,k in ipairs(changed) do U.logAlways(e.log,e.time,'INFO',string.format('reglage modifie (profil %s): %s %s -> %s',e.profile,k,seen[k] or '-',cur[k] or '-'),-1) end
 end
 e.settingsSeen=cur; e.settingsProfile=e.profile; e.settingsLogAt=e.time; e.settingsPending=nil
end
-- 2.0.9 (relecture : curseur glissé = une ligne par image) : même profil, moins d'une seconde après le dernier relevé :
-- relevé remis à plus tard (M.step), une seule ligne avec la valeur finale.
local function settingsLogSoon(e)
 if e.settingsSeen and e.settingsProfile==e.profile and e.settingsLogAt and e.time-e.settingsLogAt>=0 and e.time-e.settingsLogAt<1 then e.settingsPending=true; return end
 settingsLog(e)
end
M.settingsLog=settingsLog -- aussi par M (limite des 60 upvalues de la boucle de pilotage)
function M.configure(e)
 e.p=e.profiles[e.profile]
 C.effective(e.profile,e.p,e.run); C.distanceDefault(e.profile,e.p,e.g,e.run,e.frame); C.effectiveGlobals(e.g,e.p,e.runtimeG)
 for i=1,K.maxCars do
  Director.configure(e.states[i],e.runtimeG,e.profile,e.run,e.time); e.states[i].nextPerception=e.time+(i%10)*K.perceptionPeriod/10
  local car=e.frame and e.frame.cars[i]
  if car and not e.p.section_general then e.commands[i].level=car.baseLevel or car.aiLevel; e.commands[i].aggression=car.baseAggression or car.aiAggression; e.commands[i].caution=K.defaultCaution end
 end
 settingsLogSoon(e)
 local previous=e.flash; e.flash=Flash.new()
 -- Un apprentissage des phares en cours survit à un changement de réglage.
 if previous.learnUntil>0 then e.flash.learnUntil=previous.learnUntil; e.flash.scores=previous.scores; e.flash.last=previous.last end
 Classes.configure(e.classes,e.run); e.classes.nextAt=0; e.traffic.nextAt=0
 e.configured=e.profile; e.seed=e.g.seed; e.configuredRevision=e.revision
end
-- Pilotage des voitures first à last, chacune protégée par l'appel de l'appelant : carAt désigne la voiture fautive.
local carAt=0
-- DRS du joueur : bip au moment où il devient disponible (écriture sonore par l'applicateur) ; jamais sous drapeau.
local function drsBeep(e,frame,flagged,assist,volume)
 local driver=frame.player>0 and frame.cars[frame.player] or nil
 local available=assist and driver and driver.valid and driver.drsPresent and driver.drsAvailable and Panel.drsCall(e.profile,frame,driver) and not flagged or false
 if available and not e.drs.was then e.drs.beepId=e.drs.beepId%K.counterMax+1; e.drs.volume=volume/100 end
 e.drs.was=available
end
-- Beta 1.60 (lot 3) : nom affiché des pilotes dont le nom porte le suffixe de Content Manager : niveau et agressivité
-- que l'app applique (colonnes NIV. et AGR. du tableau des IA), refaits au plus toutes les K.nameRefresh s et seulement
-- quand les valeurs arrondies changent ; joueur et voiture que l'app ne pilote pas : nom seul.
local function names(e,frame,now)
 if now<(e.namesAt or -math.huge) and e.namesAt-now<=K.nameRefresh then return end
 e.namesAt=now+K.nameRefresh
 for i=1,frame.count do
  local a=frame.cars[i]
  if a.cmSuffix then
   local cmd=e.commands[i]
   if a.valid and a.control and not a.player and cmd.active then
    -- Relecture (N3) : niveau réellement écrit (facteur des modules compris : un tour de chauffe montre son niveau).
    -- 2.0.6 t (passe 17, relecture du tour 12) : plafond de l'écriture (src/applier.lua : 1 hors mode natif, connu de
    -- AdvancedIA.lua par e.levelNative ; inconnu : aucun plafond, comme avant).
    local cap=e.levelNative==true and K.nativeLevelMax or e.levelNative==false and 1 or math.huge
    local lv,ag=math.floor(math.min(cmd.level*math.max(K.levelScaleMin,cmd.levelScale or 1),cap)*100+0.5),math.floor(cmd.aggression*100+0.5)
    if lv~=a.nameLv or ag~=a.nameAg then a.nameLv=lv; a.nameAg=ag; a.name=string.format('%s (%d%%, %d%%)',a.baseName,lv,ag) end
   elseif a.nameLv~=nil then a.nameLv=nil; a.nameAg=nil; a.name=a.baseName end
  end
 end
end
M.names=names
-- 2.0.6 (passe 34, essais du pilote du 30 novembre : niveau réglé à 110 %, tableau des résultats rempli par AC de tours
-- fictifs quand le joueur quitte la session ; décision 4 du pilote) : meilleur tour de chaque IA, seulement un tour
-- vraiment roulé sous les yeux de l'app (K.bestLapLog) : passage de la ligne vu au début (l'app tournait déjà) et à la
-- fin (compteur de tours +1 exactement), voiture vue à chaque image (aucun trou de plus de K.bestLapGap s), jamais aux
-- stands, déplacée ni invalidée par AC en cours de tour, temps d'AC (dernier tour) nouveau et égal à K.bestLapTol s près
-- à la durée mesurée par l'horloge de l'app (attendu au plus K.bestLapWait s). En virage (a.corner sous K.passCornerC) :
-- niveau, grip et prudence écrits (e.written : l'applicateur, posé par AdvancedIA.lua ; sinon les commandes, plafond de
-- l'écriture compris), moyennés sur le temps. Essais, qualifications et course ; une ligne à chaque nouveau meilleur tour
-- personnel ; meilleur tour réel du plateau (e.bestLap.field) pour le résumé de la minute.
local function lapText(t) local m=math.floor(t/60); return string.format('%d:%06.3f',m,t-m*60) end
local function bestLaps(e,frame,now,dt)
 if not K.bestLapLog or (e.profile~='P' and e.profile~='Q' and e.profile~='C') then return end
 local b=e.bestLap
 local cap=e.levelNative==true and K.nativeLevelMax or e.levelNative==false and 1 or math.huge
 for i=1,frame.count do
  local a=frame.cars[i]
  if a.valid and a.control and not a.player and not a.safetyCar then
   local id=a.identity or a.id
   local c=b.cars[i]
   if not c or c.id~=id then c={id=id,lap=-1,seen=now,at=nil,clean=false,lv=0,gr=0,cu=0,t=0,old=-1,best=0}; b.cars[i]=c end
   if now-c.seen>K.bestLapGap then c.at=nil end
   c.seen=now
   local lap=a.lapValid and a.lap or -1
   if lap~=c.lap then
    local crossed=lap>=0 and c.lap>=0 and lap==c.lap+1
    if crossed and c.at and c.clean and c.old>=0 then
     local t=c.t>0 and c.t or 1
     c.wait={dur=now-c.at,till=now+K.bestLapWait,old=c.old,lv=c.lv/t,gr=c.gr/t,cu=c.cu/t}
    else c.wait=nil end
    c.lap=lap; c.at=crossed and now or nil; c.clean=crossed; c.lv=0; c.gr=0; c.cu=0; c.t=0; c.old=-1
   end
   local last=a.lastLap or 0
   if c.at then
    if a.pit or a.teleport or a.lapNowValid==false then c.clean=false end
    -- Temps d'AC du tour d'avant, relu pendant ce tour : le temps du tour qui finit devra en différer.
    if now-c.at>K.bestLapWait then c.old=last end
    if (a.corner or 1)<K.passCornerC and dt>0 then
     local w=e.written and e.written[i]; local cmd=e.commands[i]
     local lv,gr,cu
     if w then lv=w.level or a.aiLevel or 1; gr=w.grip or K.gripBase; cu=w.caution or K.defaultCaution
     else lv=math.min(cmd.level*math.max(K.levelScaleMin,cmd.levelScale or 1),cap); gr=K.gripBase; cu=cmd.caution end
     c.lv=c.lv+lv*dt; c.gr=c.gr+gr*dt; c.cu=c.cu+cu*dt; c.t=c.t+dt
    end
   end
   local wt=c.wait
   if wt then
    if last>0 and last~=wt.old and math.abs(last-wt.dur)<=K.bestLapTol then
     c.wait=nil
     if c.best<=0 or last<c.best-1e-4 then
      c.best=last
      U.log(e.log,now,'INFO',string.format('meilleur tour: %s %s (niveau moyen en virage %.2f, grip %.2f, prudence moyenne en virage %.2f)',a.name,lapText(last),wt.lv,wt.gr,wt.cu),i)
      if b.field<=0 or last<b.field then b.field=last; b.fieldName=a.baseName or a.name; b.fieldText=lapText(last) end
     end
    elseif now>wt.till then c.wait=nil end
   end
  end
 end
end
M.bestLaps=bestLaps
-- Beta 1.63 (coût par image) : pilotage étalé sur les grandes grilles. Une IA en conduite simple, loin de toutes les
-- autres (aucun voisin à moins de STAGGER.gapTime s ni à moins de STAGGER.gapMin m, aucun à hauteur), hors stands,
-- drapeaux, incident, premier tour, tour de formation, départ et neutralisation, n'est pilotée qu'une image sur
-- STAGGER.stride2 (à partir de STAGGER.min2 voitures) ou STAGGER.stride3 (à partir de STAGGER.min3), à tour de rôle ;
-- entre-temps elle garde ses commandes (l'applicateur les écrit à chaque image) et le temps écoulé est rendu au pas
-- suivant (s.lagDt). La part du directeur dans le plafond d'accélérateur (remis à 1 à chaque image) est reprise.
-- Coupé (enabled=false) : même limité aux voitures isolées, il fait diverger la course de ±1 à 2 événements dans les
-- scènes de référence (une voiture pilotée à 30 Hz suit une trajectoire très légèrement différente) ; le pilote veut un
-- comportement inchangé. Gardé, testé, pour une décision en jeu.
local STAGGER={enabled=false,min2=25,min3=45,stride2=2,stride3=3,gapTime=3,gapMin=60,startGuard=30}
M.STAGGER=STAGGER
local function staggerStride(e,frame,now)
 local count=frame.count
 if not STAGGER.enabled or count<STAGGER.min2 then return 1 end
 local inc=e.incidents
 -- Prudence (demande du pilote) : rien d'étalé dès qu'une zone d'incident, un drapeau ou une phase particulière existe.
 if inc.neutral or inc.red or inc.zoneCount>0 or inc.activeCount>0 or inc.holdCount>0 or e.fl.on or (e.formation.phase or 'none')~='none' then return 1 end
 if e.launchAt and now-e.launchAt<STAGGER.startGuard then return 1 end
 return count>=STAGGER.min3 and STAGGER.stride3 or STAGGER.stride2
end
local function farFromAll(e,i,s,now)
 local a=e.frame.cars[i]
 if s.state~='DRIVE' or a.player or a.pit or a.merging or a.finished or a.offtrack or a.teleport or (a.pitDistance and a.pitDistance<K.pitZone) or s.yellow or s.returning or s.bluePending or s.yieldBlue
  or (s.seekFront or 0)~=0 or now<(s.lapseUntil or 0) or now<(s.pitExitUntil or 0) or (s.flW or 0)>0 then return false end
 local ic=e.incidents.cars[i]
 if ic and (ic.incident or ic.trouble or ic.holding) then return false end
 local row=e.perception.rows[i]
 local lim=math.max(STAGGER.gapMin,(a.speed or 0)*STAGGER.gapTime)
 for j=1,row.count do local r=row.neighbors[j]; if r.alongside or r.gap<lim then return false end end
 return true
end
M.farFromAllTest=farFromAll; M.staggerStrideTest=staggerStride
-- Beta 1.63 (course du pilote à Suzuka : 70 incidents au même virage malgré le point difficile) : zone dangereuse.
-- Près d'un point difficile armé (ou d'une zone « prudence » gardée par circuit), vitesse d'une IA plafonnée à
-- (1 - part) fois son allure apprise à cet endroit (src/incidents.lua, dangerCut) ; jamais le joueur, ni dans les
-- stands, ni allure inconnue, ni section Accidents coupée. Après le directeur : seulement un plafond plus bas.
local function dangerCap(e,i,s,now)
 local t=e.incidents; local zone=s.zone and s.zone.caution==true
 s.dangerLowered=false; s.dangerKeptIn=false; s.dangerKeptOut=false
 -- Relecture 1.63 (S6) : jamais en hotlap ni pendant un tour lancé de qualifications.
 local q=e.quali
 if e.profile=='H' or e.profile=='Q' and q and q.push and q.push[i] then s.dangerCapped=false; return end
 local kept=e.danger and e.danger.n or 0
 if not e.run.section_accidents or (t.hotspotN==0 and not zone and kept==0) then s.dangerCapped=false; return end
 local frame=e.frame; local a=frame.cars[i]
 local cut,fallback=0,0
 if not a.player and not a.pit and a.valid and a.splineValid and frame.length>0 then
  cut=Incidents.dangerCut(t,a.spline,frame.length,now,zone,t.classes==2 and s.class or nil)
  -- Correctif 1.63 : zones gardées par circuit (src/dangerfile.lua), dès le premier tour ; allure de la flotte gardée
  -- en repli tant que l'allure de la voiture est inconnue (départ, premier tour).
  if kept>0 then
   local DK=Incidents.DK
   -- Affinage 1.64 s1 (Monza S21, pilote : « toutes les voitures, à chaque tour, restent 2 à 3 s à 76 km/h en sortie
   -- de la première chicane ») : zone gardée à 943 m (vitesse de la flotte 72,9 km/h, allure jamais apprise sous
   -- plafond) : plafond seulement jusqu'à K.dangerKeptAfter m après la zone, et la vitesse de repli (vitesse au point
   -- le plus lent) jamais au-delà de la zone : une voiture qui en ressort réaccélère librement.
   local k,kmh,at=Dangerfile.cut(e.danger,a.spline,frame.length,DK.dangerBefore,K.dangerKeptAfter,DK.dangerPct)
   -- 2.0.6 (passe 32, course du 30 novembre : IA ralenties au même endroit à chaque tour ; décision du pilote du 30
   -- novembre) : zones gardées seulement au départ, au premier tour et aux relances (t.hotspotPause : fenêtre où elles
   -- naissent) ; ensuite ni plafond ni repli ; dans l'étendue d'une zone qui a son allure gardée (z.kmh), ou là où
   -- l'allure est connue, toujours aucune allure apprise (s.dangerKeptOut) : une étendue apprise sans plafond (sortie
   -- de virage qui réaccélère) ferait juger la zone « à fond » et l'ignorer ; jugement des zones gardées comme avant.
   -- Points difficiles armés en course : inchangés.
   if K.dangerKeptStartOnly and t.hotspotPause~=true then
    if k>0 and ((kmh or 0)>0 or Delta.pace(e.delta,e.states,i,Delta.bin(a.spline,e.delta.bins),e.run.multiClass==true)>0) then s.dangerKeptOut=true end
    k=0
   end
   -- 2.0.8.1 (course du pilote du 9 décembre : 17 tête-à-queue au premier virage, zone gardée posée en pleine courbe
   -- rapide, plafond à 200 km/h atteint en virage ; décision du pilote : « plafond seulement avant le virage ») : le
   -- plafond d'une zone gardée ne s'applique qu'en ligne droite, avant le virage. Une fois la voiture en virage dans
   -- l'étendue de la zone (a.corner sous le seuil de ligne droite), aucun plafond de cette zone jusqu'à sa sortie de
   -- l'étendue (s.dangerKeptCurve, remis à zéro hors de l'étendue). Points difficiles en direct inchangés.
   local keptK=k
   if K.dangerKeptStraightOnly then
    if k<=0 then s.dangerKeptCurve=false
    elseif not s.dangerKeptCurve and (a.corner or 1)<(e.run.cornerMin or 0.35) then
     s.dangerKeptCurve=true
     U.log(e.log,now,'INFO',string.format('zone dangereuse gardee: plafond leve en virage, %s (%.0f km/h, %.0f m)',a.name,a.kmh or 0,a.spline*frame.length),i)
    end
    if s.dangerKeptCurve then k=0 end
   end
   if k>cut then cut=k; fallback=at>=0 and kmh or 0 end
   k=keptK
   -- 2.0.6 (passe 32, r1130) : dans l'étendue d'une zone gardée, point retenu : aucune allure apprise après lui
   -- (src/director.lua) : plus de queue apprise sous le plafond, rabotée de 4 % d'un endroit à l'autre.
   if k>0 and K.dangerKeptTailNoLearn then s.dangerKeptIn=true; s.dangerKeptPoint=(a.spline+at/frame.length)%1 end
  end
 end
 local pace=cut>0 and Delta.pace(e.delta,e.states,i,Delta.bin(a.spline,e.delta.bins),e.run.multiClass==true) or 0
 if pace<=0 and cut>0 and fallback>0 then pace=fallback/3.6 end
 if pace<=0 then s.dangerCapped=false; return end
 local cmd=e.commands[i]
 local cap=pace*3.6*(1-cut)
 -- Relecture 1.63 (S6) : plafond d'avant gardé, rendu au plafond de trafic de la journée circuit à l'image suivante.
 if cap<cmd.speedLimit then s.dangerSaved=cmd.speedLimit; s.dangerLowered=true; cmd.speedLimit=cap end
 -- Compteur : une fois par passage dans la zone.
 if not s.dangerCapped then s.dangerCapped=true; e.stats.dangerCap=(e.stats.dangerCap or 0)+1 end
end
M.dangerCapTest=dangerCap
-- 2.0.6 (passe 33, Q3 b) : passages au point des zones gardées sans vitesse (voir l'appel dans M.step) ; position de
-- chaque voiture gardée d'une image à l'autre (s.dangerFillPrev), aucune table créée hors d'un passage compté.
-- (fonction du module : M.step a déjà 60 valeurs externes.)
function M.dangerFill(e,frame,now,measure)
 local L=frame.length; local multi=e.run.multiClass==true
 for i=1,frame.count do
  local a=frame.cars[i]; local s=e.states[i]
  local prev=s.dangerFillPrev
  s.dangerFillPrev=a.valid and a.splineValid and not a.pit and a.spline or nil
  local step=prev and s.dangerFillPrev and not a.player and ((a.spline-prev)%1)*L or 0
  if step>0 and step<=K.dangerFillStep then
   local free=measure and s.paceFree and (not multi or s.class==1)
   for k=1,e.danger.n do
    local z=e.danger.zones[k]
    local d=((z.spline-prev)%1)*L
    -- Premier passage de chaque voiture au point dans ce lancement (premier tour, tour de sortie) : jamais compté.
    if (z.kmh or 0)<=0 and d>0 and d<=step then
     local seen=z.fillSeen; if not seen then seen={}; z.fillSeen=seen end
     if free and seen[i] then
      local v=z.fillV; if not v then v={}; z.fillV=v end
      v[#v+1]=a.speed*3.6
      if #v>=K.dangerFillPasses then
       table.sort(v); z.kmh=v[math.floor((#v+1)/2)]; z.fillV=nil; z.fillSeen=nil; e.dangerSaveAsk=true
       U.log(e.log,now,'INFO',string.format('zone dangereuse gardee: %.0f m, vitesse de repli %.0f km/h (mediane de %d passages libres)',z.spline*L,z.kmh,#v),-1)
      end
     end
     seen[i]=true
    end
   end
  end
 end
end
local function drive(e,first,last,dt,now)
 carAt=first
 if e.staggerFrame~=e.frames then
  e.staggerFrame=e.frames; e.staggerStride=staggerStride(e,e.frame,now); e.staggerSkipped=0

  Perception.index(e.perception,e.frame.cars,e.frame.count)
  -- 2.0.7 : avancement de chaque voiture gardé pour l'écart en temps (course seulement, src/perception.lua M.track).
  if K.raceTimeClose and e.profile=='C' then Perception.track(e.perception,e.frame.cars,e.frame.count,now,e.frame.length) end
 end
 local stride=e.staggerStride
 for i=first,last do
  carAt=i
  local s=e.states[i]
  -- 2.1.0 : réglage à la main de ce pilote (src/drivers.lua) ; relecture (F) : table vide, section Général décochée :
  -- aucune recherche ; sinon recherche seulement quand le nom ou la table change.
  local d=e.drivers
  if not d or d.count==0 or not e.p.section_general then s.manual=nil; s.manualFor=nil
  -- 2.2.0 (course du 23 décembre à 16 h 24, voiture du pilote réglée à 110 % : 13 km/h de moins que les autres) : cherché aussi quand la
  -- voiture du joueur passe au pilote automatique ou en revient (avant : jamais appliqué, le premier passage la trouvait « au joueur »).
  elseif s.manualFor~=Drivers.nameOf(e.frame.cars[i]) or s.manualStamp~=d.stamp or s.manualPlayer~=e.frame.cars[i].player then s.manualFor=Drivers.nameOf(e.frame.cars[i]); s.manualStamp=d.stamp; s.manualPlayer=e.frame.cars[i].player; s.manual=Drivers.find(d,e.frame.cars[i],e.p) end
   -- 2.1.0 : réglage pilote par pilote noté à chaque changement (journaux complets, règle du pilote du 10 décembre).
   -- 2.0.9 (relecture) : texte fait seulement quand la ligne ou la table change (avant : à chaque image).
   local m=s.manual
   if (m or s.manualLogged) and (m~=s.manualSeen or m and s.manualSeenStamp~=s.manualStamp) then
   s.manualSeen=m; s.manualSeenStamp=s.manualStamp
   local note=m and string.format('%g/%g/%g/%g',m.lv,m.ag,m.ca,m.gr or 100) or nil
   if note~=s.manualLogged and (note or s.manualLogged) then
    if m then U.log(e.log,e.time,'INFO',string.format('pilote a la main: %s niveau %g %%, agressivite %g %%, prudence %g, grip %g %%',s.manualFor or '?',m.lv,m.ag,m.ca,m.gr or 100),i)
    else U.log(e.log,e.time,'INFO','pilote en automatique: '..tostring(s.manualFor or Drivers.nameOf(e.frame.cars[i]) or '?'),i) end
    s.manualLogged=note
   end
   end
  if s.excluded or now<s.errorUntil then e.commands[i].active=false; s.lagDt=0
  else
   local cmd=e.commands[i]
   if stride>1 and (e.frames+i)%stride~=0 and farFromAll(e,i,s,now) then
    s.lagDt=(s.lagDt or 0)+dt; e.staggerSkipped=e.staggerSkipped+1; e.stats.stagger=(e.stats.stagger or 0)+1
    -- Champs de virage posés par le directeur et lus par d'autres modules (erreurs de pilotage, DRS) : tenus à jour.
    local a=e.frame.cars[i]; a.corner=Director.cornerness(a.yawRate,a.speed,e.run.cornerYawRef); a.cornerYaw=U.clamp(1-math.abs(a.yawRate or 0)/e.run.cornerYawRef,0,1)
    if (s.dirThrottle or 1)<1 then cmd.throttleLimit=math.min(cmd.throttleLimit or 1,s.dirThrottle) end
   else
    local t0=cmd.throttleLimit or 1
    if e.profile=='J' or s.crawling then M.craft.crawl(e,e.frame,e.frame.cars[i],s,e.perception.rows[i],dt+(s.lagDt or 0)) end
    Director.step(e,i,dt+(s.lagDt or 0),now)
    Director.clockState=nil -- 2.1.0 : place latérale stable seulement pendant l'image de la voiture (src/director.lua M.boundHeld)
    s.lagDt=0
    local t1=cmd.throttleLimit or 1
    s.dirThrottle=t1<t0 and t1 or 1
   end
   dangerCap(e,i,s,now)
   -- 2.0.8.1 : premier tour, intérieur d'une courbe rapide : lever avant (src/director.lua M.coldInsideCap) ; plafond
   -- rendu comme celui de la zone dangereuse (s.dangerSaved, src/director.lua trafficCap).
   local coldCap=Director.coldInsideCap(e,i,s,now,dt)
   if coldCap and coldCap<cmd.speedLimit then if not s.dangerLowered then s.dangerSaved=cmd.speedLimit; s.dangerLowered=true end; cmd.speedLimit=coldCap end
   s.errorCount=0
   if cmd.active then e.activeCount=e.activeCount+1 end
  end
 end
end
-- 2.1.0 (règle du pilote du 10 décembre : journaux complets ; analyse des départs) : place du joueur au départ, puis à la
-- fin de chaque tour de course, avec les places gagnées depuis le départ. Tours comptés depuis le feu vert comme
-- M.raceLapBase (voiture avant la ligne dans la seconde moitié du tour : elle la franchit juste après) ; refait à chaque
-- relance de la course.
function M.playerPlaces(e,frame,now)
 local pp=e.playerPlace
 if e.profile~='C' or frame.replay or not frame.started or frame.player<=0 then if pp and not frame.started then e.playerPlace=nil end return end
 local a=frame.cars[frame.player]
 if not a or not a.valid or (a.position or 0)<=0 then return end
 if pp and pp.gen~=e.raceGen then pp=nil end
 if not pp then
  pp={gen=e.raceGen,start=a.position,lap=(a.lap or 0)+((a.splineValid and a.spline>0.5) and 1 or 0)}; e.playerPlace=pp
  U.log(e.log,now,'INFO',string.format('joueur: place %d au depart (%d voitures)',pp.start,frame.count),frame.player)
  return
 end
 local done=(a.lap or 0)-pp.lap
 if done>(pp.done or 0) then
  pp.done=done
  U.log(e.log,now,'INFO',string.format('joueur: tour %d termine, place %d (%+d places depuis le depart)',done,a.position,pp.start-a.position),frame.player)
 end
end
-- 2.0.8 (relecture B) : départ de la course après le tour de formation de l'app (AC compte ce tour comme le tour 1) :
-- compteur de tours de chaque voiture au début du premier tour de course (une voiture encore avant la ligne, dans la
-- seconde moitié du tour, la franchira juste après : +1). Lu par src/director.lua (poussée de l'aspiration, prudence
-- du défenseur au freinage) : « jamais au premier tour » vaut alors pour le premier tour de course.
M.raceLapBase=Progress.begin
M.raceProgress=Progress.update
-- 2.0.8 (relecture t2) : image sans relevé des vrais dépassements (garde dt, pause, replay, app coupée...) : voiture
-- suivie oubliée, et tentative d'une voiture déplacée d'un coup sur cette image jamais créditée ensuite (le drapeau
-- a.teleport ne vit qu'une image : ni ce relevé ni le directeur ne le verraient).
-- 2.0.8 (relecture t3) : image trop longue (garde dt : lue avec K.dtMax par AdvancedIA.lua), une voiture rapide y passe le
-- seuil de K.teleport m sans être déplacée d'un coup (250 km/h, 0,8 s : 56 m) : saut relu avec la vraie durée (dt).
-- 2.0.8 (relecture J) : image trop longue sans déplacement d'un coup (ni la voiture ni celle qu'elle suivait) : voiture
-- suivie gardée, un dépassement fini pendant l'image est compté à l'image suivante (avant : jamais compté).
local function jumped(c,dt) return c.teleport and not (dt and dt>K.dtMax and U.finite(dt) and c.moved2 and c.moved2<=math.max(K.teleport,K.teleportPath*(c.kmh or 0)/3.6*dt)^2) end
function M.skipPasses(e,frame,dt)
 local n=frame.count or 0; local long=dt and dt>K.dtMax and U.finite(dt)
 for i=1,K.maxCars do local s=e.states[i]; local c=i<=n and frame.cars[i]; local w=s.frontWas
  if c and jumped(c,dt) then s.lastPassTarget=0 end
  if not (long and c and not jumped(c,dt) and w>0 and w<=n and not jumped(frame.cars[w],dt)) then s.frontWas=0 end end
end
-- Beta 1.41 : bandeau qu'AC dessine lui-même (coupe, pénalité : CSP ne permet pas de le masquer).
function M.drawnByAC(title,description)
 for _,text in ipairs({type(title)=='string' and title:upper() or '',type(description)=='string' and description:upper() or ''}) do
  for _,pattern in ipairs(C.acDrawnMessages) do if text:find(pattern) then return true end end
 end
 return false
end
-- Message d'AC (ac.onMessage, Beta 1.25) : repris sur la ligne de session de l'overlay ; chaque titre noté une fois par
-- session au journal (pour savoir lesquels masquer ensuite).
function M.message(e,title,description,kind,time)
 -- Message témoin du masquage (Beta 1.26) : seulement noté, jamais affiché.
 if title==K.messageProbe then e.probeSeen=true; return end
 if not e.g.overlayMessages then return end
 -- Beta 1.41 (sessions de la Beta 1.40 : CUT DETECTED et PENALTY, SLOW DOWN… vus deux fois, par AC et par l'overlay) :
 -- bandeaux de coupe et de pénalité qu'AC dessine lui-même, notés au journal comme les autres, jamais repris.
 -- Annonce de l'app elle-même (ac.setMessage, « Penalty » en anglais) : reprise comme avant.
 local own=title==e.ownTitle and description==e.ownText
 -- Beta 1.43 : annonce de sanction d'une IA (panneau dédié, src/hudinfo) : notée au journal comme avant, jamais reprise
 -- en double sur la ligne de session.
 if own and e.ownAi then
  local seen=e.hud.seen
  local key=type(title)=='string' and title~='' and title or tostring(description or '')
  if not seen[key] then
   seen[key]=true
   U.log(e.log,e.time or 0,'INFO',string.format('message d AC: %s%s%s',tostring(title or ''),(description or '')~='' and ' : ' or '',tostring(description or '')),-1)
  end
  return
 end
 if not own and M.drawnByAC(title,description) then
  local h=e.hud
  if e.acDrawnSession~=e.session then e.acDrawnSession=e.session; U.log(e.log,e.time or 0,'INFO','messages d AC: penalites et coupes laissees a l affichage d AC (CSP ne permet pas de les masquer)',-1) end
  -- Beta 1.56 : AC sanctionne encore vos coupes alors que l'app gère vos limites de piste : noté une fois par session.
  if not e.acCutSeen and e.run and e.run.sanPlayerTrackLimits and (e.profile=='P' or e.profile=='Q' or e.profile=='C') then
   e.acCutSeen=true; e.acPenaltyWarned=true
   U.log(e.log,e.time or 0,'WARN',string.format('limites de piste joueur: AC sanctionne encore les coupes (%s)',tostring(title or description or '')),-1)
  end
  local key=type(title)=='string' and title~='' and title or tostring(description or '')
  if not h.seen[key] then
   h.seen[key]=true
   U.log(e.log,e.time or 0,'INFO',string.format('message d AC: %s%s%s',tostring(title or ''),(description or '')~='' and ' : ' or '',tostring(description or '')),-1)
  end
  return
 end
 if HudInfo.message(e.hud,title,description,kind,time,e.time or 0) then
  U.log(e.log,e.time or 0,'INFO',string.format('message d AC: %s%s%s',tostring(title or ''),(description or '')~='' and ' : ' or '',tostring(description or '')),-1)
 end
end
-- AI flood de CSP (Beta 1.26) : état lu au lancement (CSP le charge alors), puis réglage géré en journée circuit.
function M.floodInit(e,user,system,writable)
 local f=e.flood
 f.user=type(user)=='string' and user or ''; f.system=system; f.writable=writable==true; f.at=0; f.decision=nil; f.range=nil
 f.loaded,f.minLength=Flood.state(f.user,system)
 U.log(e.log,0,'INFO',string.format('AI flood de CSP au lancement: %s (circuits d au moins %.1f km)%s',f.loaded and 'actif' or 'inactif',f.minLength/1000,f.writable and '' or ', reglage non modifiable par l app'),-1)
end
-- Beta 1.64, lot 1 (duel au virage, src/priority.lua) : une ligne par modèle et par lancement. Essieux connus : mesures ;
-- longueur inconnue (4,4 m par défaut) ou essieux toujours inconnus K.duelGeomWait s après la première lecture : règle du
-- nez pour ce modèle. Table des modèles déjà annoncés créée une fois par lancement.
local function geometry(e,a,state,now)
 local model=a.id or ''
 if model=='' then return end
 local seen=e.geomSeen; if not seen then seen={}; e.geomSeen=seen end
 if seen[model] then return end
 if a.axleKnown then
  seen[model]=true
  U.log(e.log,now,'INFO',string.format('geometrie: %s, longueur %.2f m, essieu avant %+.2f m, empattement %.2f m, retroviseur %+.2f m (%s)',model,a.length,a.axleFront,a.axleFront-a.axleRear,a.mirror,a.mirrorEstimated and 'estime sur l empattement' or 'devant les yeux du pilote'),-1)
  return
 end
 if a.lengthKnown==false then
  seen[model]=true
  U.log(e.log,now,'INFO',string.format('geometrie: %s, longueur inconnue (%.1f m par defaut), duel au virage a la regle du nez',model,K.length),-1)
  return
 end
 if state.geomSince==nil or state.geomModel~=model then state.geomSince=now; state.geomModel=model end
 if now-state.geomSince>=K.duelGeomWait then
  seen[model]=true
  U.log(e.log,now,'INFO',string.format('geometrie: %s, essieux inconnus, duel au virage a la regle du nez',model),-1)
 end
end

local function writeFlood(e,now,decision,count,force)
 local f=e.flood
 if decision=='restore' and e.g.floodBackup=='' then return end
 if not force and f.decision==decision and f.range==e.run.floodRangeKm then return end
 if e.floodRead then
  local current,_,writable=e.floodRead()
  if not writable or type(current)~='string' then
   f.writable=false; U.log(e.log,now,'WARN','AI flood de CSP: lecture impossible, fichier intact',-1); return
  end
  f.user=current
 end
 local values
 if decision~='restore' then values=Flood.values(decision=='on',e.run.floodRangeKm) end
 local text,backup,written,foreign=Flood.prepare(f.user,e.g,values)
 if foreign then U.log(e.log,now,'INFO','AI flood de CSP: reglage change hors de l app, garde comme valeur d origine',-1) end
 f.decision=decision; f.range=e.run.floodRangeKm
 if text==f.user then
  if decision=='restore' then e.g.floodBackup=''; e.g.floodWritten=''; e.settingsChanged=true end
  return
 end
 if not (text and e.floodWrite and e.floodWrite(text,f.user,backup,written)) then
  f.writable=false
  U.log(e.log,now,'WARN','AI flood de CSP: ecriture du reglage impossible (cfg/extension/new_behaviour.ini)',-1)
  return
 end
 f.user=text
 e.g.floodBackup=backup; e.g.floodWritten=written
 e.settingsChanged=true
 U.log(e.log,now,'INFO',string.format('AI flood de CSP: %s (%d IA, seuil %d, portee %.1f km), effet au prochain lancement',decision=='off' and 'desactive' or decision=='on' and 'active' or 'reglage d origine rendu',count,e.run.spawnMinCars or 0,e.run.floodRangeKm or 1),-1)
 HudInfo.flood(e.hud,decision,count,e.run.floodRangeKm or 1,now)
end
function M.restoreFlood(e)
 if e.g.floodBackup~='' then writeFlood(e,e.time or 0,'restore',0,true) end
 return e.g.floodBackup==''
end
-- Journée circuit : réglage écrit selon la répartition choisie et le nombre d'IA (Flood.decide). CSP le lit au
-- lancement : la session en cours garde l'état chargé (e.flood.loaded) ; chaque écriture est annoncée sur l'overlay
-- et au journal. Réglage d'origine sauvegardé avant la première écriture (g.floodBackup), rendu en mode natif.
local function flood(e,frame,now)
 local f=e.flood
 if e.profile~='J' or not f.writable or frame.online or now<f.at then return end
 f.at=now+K.floodPeriod
 local count=0
 for i=1,frame.count do local a=frame.cars[i]; if a.valid and a.control and not a.player and not a.safetyCar then count=count+1 end end
 local decision=Flood.decide(e.run,count)
 if count>0 or decision=='restore' then writeFlood(e,now,decision,count) end
end
-- IA anormalement lente (Beta 1.28, diagnostic) : en piste, hors stands et zone jaune, en conduite, en cession ou en
-- dépassement (jamais en évitement ni au calme après un incident), plus lente que K.slowRatio fois l'allure de sa
-- classe à cet endroit (allure apprise), avec une voiture derrière à moins de K.slowFollowGap m, pendant K.slowLogTime
-- s : une ligne au journal, puis une à la fin de l'épisode, avec sa raison.
-- Beta 1.41 (journée circuit du 3 novembre, île de Man : deux IA endommagées à 30 km/h pendant plus de quatre minutes,
-- une file derrière elles) : seule la tête de la file compte (une voiture à peine plus rapide juste devant : même
-- file, jamais une cascade d'obstacles), et l'état sert au pilotage : au bout de K.slowObstacleTime s, obstacle à
-- contourner pour les voitures derrière (s.abnormal), sans ralentissement de cession de plus ; endommagée et lente
-- K.slowPitTime s, rentrée aux stands (voir plus bas).
local slowStates={DRIVE=true,YIELD_IN=true,YIELD_HOLD=true,YIELD_OUT=true,OVT_ARM=true,OVT_IN=true,OVT_HOLD=true,OVT_OUT=true,DEFEND=true}
local function slowReset(s) s.abnormalFor=0; s.abnormalCalm=0; s.abnormal=false; s.slowPitSent=false; s.dropLogged=false end
-- 2.0.7 (K.dropFast) : états où une IA roule d'elle-même (ni cession ni défense : elle ne ralentit pas exprès).
local dropStates={DRIVE=true,OVT_ARM=true,OVT_IN=true,OVT_HOLD=true,OVT_OUT=true}
-- Raisons de fin d'épisode : textes construits une fois (jamais une chaîne par image).
local stateWhy=setmetatable({},{__index=function(t,k) local v='etat '..tostring(k); t[k]=v; return v end})
local crawlWhy='roule au pas (moins de '..K.slowMinKmh..' km/h)'
-- 2.0.8-test2g : endommagée aux seuils abaissés de l'arrêt des IA lentes (K.slowPitSuspension2, K.slowPitBody2 ; mêmes
-- seuils, écrits en clair, au dépannage plus bas : limite des 60 valeurs externes d'une fonction de LuaJIT).
local function crawlHurt(a) return (a.damageSuspension or 0)>=K.slowPitSuspension2 or (a.damageBody or 0)>=K.slowPitBody2 end
local function slowCars(e,frame,now,dt)
 local multi=e.run.multiClass==true
 for i=1,frame.count do
  local a=frame.cars[i]; local s=e.states[i]; local cmd=e.commands[i]
  if a.teleport then s.slowTeleportAt=now end
  -- 2.0.7-test5 (K.dropPitGrace, K.dropBrakeFree) : dernier instant dans la voie des stands, dernier freinage (pédale ou
  -- frein de l'app).
  if a.pit or a.inPitBox then s.dropPitAt=now end
  if (a.brake or 0)>=K.ruleBrake or (cmd.brake or 0)>0 then s.dropBrakeAt=now end
  -- 2.0.6 x (passe 22, C1b) : accélération lissée (K.slowAccelTau s), chaque mesure bornée à K.slowAccelMax m/s² ;
  -- remise à zéro au déplacement et pour une voiture absente.
  local prevSpeed=s.slowSpeedPrev
  if prevSpeed and a.valid and not a.teleport then
   local acc=U.clamp(((a.speed or 0)-prevSpeed)/dt,-K.slowAccelMax,K.slowAccelMax)
   s.slowAccel=(s.slowAccel or 0)+(acc-(s.slowAccel or 0))*math.min(1,dt/K.slowAccelTau)
  else s.slowAccel=0 end
  s.slowSpeedPrev=a.valid and (a.speed or 0) or nil
  local behind,expected,lead=0,0,false
  -- 2.0.8-test2g : en tête de file (jamais derrière une autre voiture lente), sous K.slowCrawlRatio fois l'allure de sa
  -- classe ici (mode dégradé d'AC : environ 30 km/h).
  local crawl=false
  -- Raison de la fin d'un épisode (journal) : la première cause relevée quand la voiture ne retient plus le trafic.
  local why
  local eligible=a.valid and a.control and not a.player and not a.safetyCar and not a.pit and not a.inPitBox and now-(s.slowTeleportAt or -math.huge)>=K.slowSettle
  if not eligible then
   why=(a.pit or a.inPitBox) and 'rentree aux stands' or not a.valid and 'absente' or not a.control and 'hors commande' or 'deplacee (depannage)'
   slowReset(s)
  elseif a.offtrack or not a.splineValid or s.yellow or not slowStates[s.state] then
   why=a.offtrack and 'hors piste' or s.yellow and 'drapeau jaune' or stateWhy[s.state]
  else
   local fleet=e.delta.fleet[multi and s.class or 1]
   expected=fleet and fleet[Delta.bin(a.spline,e.delta.bins)] or 0
   -- Beta 1.41 : allure de la classe ici corrigée du rythme relatif habituel de l'IA (une voiture de route parmi des GT
   -- roule à son allure, pas « anormalement lente »). Relecture : rythme encore inconnu, diagnostic de la Beta 1.39 sur
   -- l'allure de la classe (journal seulement : ni obstacle ni stands).
   local own=(s.longRatioTime or 0)>=K.longRatioMin and expected*s.longRatio or 0
   if expected*3.6<K.slowMinPaceKmh then why='allure de reference inconnue ici'
   elseif a.kmh<K.slowMinKmh then why=crawlWhy
   elseif a.speed<(own>0 and own or expected)*K.slowRatio then
    local row=e.perception.rows[i]
    local ahead=row.front>0 and row.neighbors[row.front]
    -- 2.0.6 x (passe 22, course du 27 novembre : une IA à 30 km/h jamais jugée lente, une voiture saine à sa hauteur
    -- prise pour « la voiture de devant », et la voiture saine jugée lente à sa place ; décision du pilote du 27 novembre) :
    -- voiture de devant à sa hauteur : la voiture de devant est la plus proche devant elle hors de sa hauteur, dans le même
    -- couloir (deux voitures de front derrière une voiture lente : chacune garde la voiture lente devant elle).
    if ahead and ahead.alongside then
     ahead=nil
     for j=1,row.count do local r=row.neighbors[j]; if r.long>=0 and not r.alongside and math.abs(r.lat)<=K.latPass and (ahead==nil or r.gap<ahead.gap) then ahead=r end end
    end
    lead=not (ahead and ahead.gap<K.slowFollowGap and frame.cars[ahead.index].kmh<=a.kmh+K.slowLeadMargin)
    if lead then
     for j=1,row.count do local r=row.neighbors[j]; if r.long<0 and r.gap<K.slowFollowGap then behind=behind+1 end end
     -- Beta 1.59 (journées circuit du 10 novembre : 80 km/h là où sa classe roule à 165, quatre voitures derrière, rien
     -- de fait) : hors course, rythme habituel encore inconnu (dans le trafic, jamais K.longRatioMin s de conduite
     -- libre) : obstacle quand même sous K.slowUnknownRatio fois l'allure de sa classe ici (plus strict que slowRatio).
     local judged=own>0 or e.profile~='C' and a.speed<expected*K.slowUnknownRatio
     -- 2.0.8-test2g (course du pilote du 6 décembre à Spa : voiture endommagée, suspension 0,24, au pas à 30 km/h dans le
     -- mode dégradé d'AC, une file derrière elle ; jugée lente seulement 46 s plus tard, son rythme habituel encore inconnu
     -- en course) : en course aussi, rythme habituel inconnu : obstacle quand même si elle roule au pas (crawl) et qu'elle
     -- est endommagée (crawlHurt ; dégâts lus pendant qu'elle roule au pas, a.watchDamage plus bas).
     crawl=a.speed<expected*K.slowCrawlRatio; s.crawlPace=expected*3.6
     if not judged and K.slowCrawlTow and e.profile=='C' and crawl and crawlHurt(a) then judged=true end -- (dépannage : vraie course seulement, plus bas)
     -- 2.0.6 x (passe 22, même course : voiture saine qui repartait de 96 à 138 km/h derrière deux voitures lentes, jugée
     -- lente, rangée au bord et appelée aux stands ; décision du pilote du 27 novembre) : aucun temps compté tant qu'elle
     -- accélère de plus de K.slowAccelMin m/s² (le temps déjà compté reste : une voiture lente qui accélère un instant
     -- reprend son décompte).
     -- 2.2.0 (relecture du 22 déc.) : plafond d'un point difficile (s.dangerSaved : limite d'avant) mis à part : une IA lente
     -- rangée au bord y était oubliée, revenait sur la trajectoire et n'était plus évitée, là où doubler est interdit.
     if not judged or (s.dangerLowered and not s.coldInside and s.dangerSaved or cmd.speedLimit)<K.unlimitedSpeed then slowReset(s) else if (s.slowAccel or 0)<=K.slowAccelMin then s.abnormalFor=(s.abnormalFor or 0)+dt end; s.abnormalCalm=0 end
     -- 2.0.7 (K.dropFast, décision du pilote du 3 décembre : moteur cassé en pleine ligne droite, roue libre 4 s avant
     -- d'être percutée, prise en charge seulement à son tête-à-queue) : IA qui roule d'elle-même, sous K.dropRatio fois son
     -- allure ici, décélérant d'au moins K.dropDecel m/s² sans freiner, sans limite de l'app ni arrêt aux stands demandé :
     -- obstacle aussitôt (dégâts relus : src/snapshot.lua, a.watchDamage) ; une ligne par épisode.
     if K.dropFast and judged and dropStates[s.state] and a.speed<(own>0 and own or expected)*K.dropRatio and (s.slowAccel or 0)<=-K.dropDecel and (a.brake or 0)<K.ruleBrake
      and cmd.speedLimit>=K.unlimitedSpeed and (cmd.yellowLimit or K.unlimitedSpeed)>=K.unlimitedSpeed and (cmd.scSpeed or K.unlimitedSpeed)>=K.unlimitedSpeed and (cmd.throttleLimit or 1)>=1
      and not cmd.rulePit and not cmd.pitHold and not (cmd.weatherManaged and cmd.weatherPit) and not a.requestingPit
      -- 2.0.7-test5 (courses du 4 décembre ; décision du pilote du 4 décembre) : jamais dans les K.dropPitGrace s après la
      -- voie des stands (route de sortie : 12 fausses alertes sur 12 à Spa), ni avant K.dropBrakeFree s sans pédale de
      -- frein ni frein de l'app (juste après un gros freinage : 49 IA saines à Singapour).
      and now-(s.dropPitAt or -math.huge)>=K.dropPitGrace and now-(s.dropBrakeAt or -math.huge)>=K.dropBrakeFree then
      if (s.abnormalFor or 0)<K.slowObstacleTime then s.abnormalFor=K.slowObstacleTime end
      if not s.dropLogged then
       s.dropLogged=true; e.stats.dropFast=(e.stats.dropFast or 0)+1
       U.log(e.log,now,'INFO',string.format('IA qui ralentit d un coup: %s (%.0f km/h, allure ici %.0f km/h, %.1f m/s2 sans freiner), obstacle aussitot',a.name,a.kmh,(own>0 and own or expected)*3.6,-(s.slowAccel or 0)),i)
      end
     end
     if behind==0 then why='plus aucune voiture derriere' end
    else
     why='derriere une voiture lente'
     slowReset(s)
    end
   else
    why='allure retrouvee'
    -- Relecture : lenteur passagère, jamais cumulée avant l'état anormal (seul un épisode continu compte).
    if not s.abnormal then s.abnormalFor=0 end
    s.abnormalCalm=(s.abnormalCalm or 0)+dt
    if s.abnormalCalm>=K.slowEnd then slowReset(s) end
   end
  end
  -- 2.0.8-test2g : temps passé au pas en tête de file (gardé pendant une brève accélération, remis à zéro sinon).
  if crawl then if (s.slowAccel or 0)<=K.slowAccelMin then s.crawlFor=(s.crawlFor or 0)+dt end else s.crawlFor=0 end
  local was=s.abnormal
  s.abnormal=(s.abnormalFor or 0)>=K.slowObstacleTime
  if s.abnormal and not was then
   U.log(e.log,now,'INFO',string.format('IA lente a contourner: %s, obstacle pour les voitures derriere (%.0f km/h, habituelle de l IA %.0f km/h, %d voiture(s) derriere)',
    a.name,a.kmh,expected*s.longRatio*3.6,behind),i)
  end
  if behind>0 then
   s.slowFor=(s.slowFor or 0)+dt; s.slowCalm=0; s.slowWhy=nil
   if not s.slowLogged and s.slowFor>=K.slowLogTime then
    s.slowLogged=true
    local cap=math.min(cmd.speedLimit or K.unlimitedSpeed,cmd.yellowLimit or K.unlimitedSpeed,cmd.scSpeed or K.unlimitedSpeed)
    local capText=cap<K.unlimitedSpeed and string.format('%.0f km/h',cap) or 'aucune'
    -- 2.0.8-test2g (course du pilote du 6 décembre : file à 30 km/h derrière une IA lente) : plafond d'accélérateur de
    -- l'app (cmd.throttleLimit, 1 = aucun) écrit aussi.
    local usual=(s.longRatioTime or 0)>=K.longRatioMin and string.format('%.0f km/h',expected*s.longRatio*3.6) or e.profile~='C' and 'inconnue, allure de la classe' or 'inconnue, diagnostic seulement'
    U.log(e.log,now,'WARN',string.format('IA anormalement lente: %s (%s) a %.0f km/h depuis %.0f s, allure de sa classe ici %.0f km/h (habituelle de l IA %s), %d voiture(s) derriere a moins de %.0f m | etat %s, commande app %s, limite de vitesse app %s, limite d accelerateur app %.2f, niveau %.2f, degats carrosserie %.0f, suspension %.2f, moteur %.0f, boite %.2f | a %.0f m, pedales gaz %.2f frein %.2f, frein app %.2f, demande de stands app %s, retraite CSP %s',
     a.name,a.id,a.kmh,s.slowFor,expected*3.6,usual,behind,K.slowFollowGap,s.state,cmd.active and 'oui' or 'non',capText,cmd.throttleLimit or 1,cmd.level or 0,a.damageBody or 0,a.damageSuspension or 0,a.engineLife or 0,a.damageGearbox or 0,
     a.spline*frame.length,a.gas or 0,a.brake or 0,cmd.brake or 0,cmd.rulePit and 'oui' or 'non',a.cspRetired==true and 'oui' or a.cspRetired==false and 'non' or 'indisponible'),i)
   end
  elseif (s.slowFor or 0)>0 then
   if not s.slowWhy then s.slowWhy=why=='allure retrouvee' and string.format('allure retrouvee, %.0f km/h',a.kmh) or why or 'aucune voiture derriere' end
   s.slowCalm=(s.slowCalm or 0)+dt
   if s.slowCalm>=K.slowEnd then
    if s.slowLogged then
     local text=s.slowWhy:find('^allure retrouvee') and string.format('IA anormalement lente: %s roule de nouveau normalement apres %.0f s (%s)',a.name,s.slowFor,s.slowWhy)
      or string.format('IA anormalement lente: %s ne retient plus le trafic apres %.0f s (%s)',a.name,s.slowFor,s.slowWhy)
     U.log(e.log,now,'INFO',text,i)
    end
    s.slowFor=0; s.slowCalm=0; s.slowLogged=false; s.slowWhy=nil
   end
  end
  -- Dégâts lus à chaque image pendant l'épisode (sinon seulement à basse vitesse).
  a.watchDamage=(s.abnormalFor or 0)>0 or (s.slowFor or 0)>=K.slowLogTime*0.5 or (s.crawlFor or 0)>0
 end
end
-- Beta 1.42 : avancement de la course (0 à 1) et tours restants du leader, en course commencée ; -1 inconnu.
local function raceInfo(e,frame)
 local r=e.race; local racing=e.profile=='C' and frame.started==true
 r.progress=racing and Pits.progress(frame) or -1
 local left=-1; r.leaderLaps=nil
 if racing then
  -- Relecture 2.0.4 (G1) : tours du meneur avec le repli de la 2.0.3 (compteur du jeu resté à 0 : tours des voitures),
  -- comme la fenêtre d'arrêt et la fin de course ; sinon tours restants figés au total (stratégie, pont, derniers tours).
  local lead=Pits.leaderLaps(frame); r.leaderLaps=lead
  if frame.sessionLaps>0 and not frame.timedRace then left=math.max(0,frame.sessionLaps-lead)
  elseif r.progress>0 and lead>0 then left=math.max(0,math.ceil(lead*(1-r.progress)/r.progress)) end
 end
 r.lapsLeft=left; r.known=left>=0
end
M.raceInfo=raceInfo
-- 2.0.6 y (passe 23, joueur en ligne du 27 novembre : « RACE OVER » resté affiché pendant la course suivante, deux
-- courses de suite au même indice de session) : nouvelle course au même indice reconnue à l'horloge de la session
-- (currentSessionTime, remise à zéro par AC au début de chaque séance, synchronisée en ligne), revenue en arrière d'au
-- moins K.raceClockBack s et restée en arrière K.raceClockConfirm s (jamais une lecture isolée) ; seulement course finie
-- pour l'overlay (une horloge mal lue n'efface jamais une course en cours), jamais en replay. Avant : seul le départ
-- retombé relançait ; en ligne il peut rester vrai, et ac.onSessionStart (même indice) remet e.wasStarted au départ du
-- moment (bloc de session) : rien ne relançait, le récapitulatif de la course finie restait. Le nombre de tours du joueur
-- n'est pas pris : lu 0 quand la lecture échoue (src/snapshot.lua), et 0 aussi pour un joueur arrivé sans tour bouclé.
-- Renvoie l'horloge d'avant (s) une fois par course, sinon nil.
local function clockRestart(e,frame,now)
 local c=e.raceClock
 if not c then c={session=frame.session,type=frame.type,last=frame.time,since=nil}; e.raceClock=c; return nil end
 if frame.replay then return nil end
 if c.session~=frame.session or c.type~=frame.type then c.session=frame.session; c.type=frame.type; c.last=frame.time; c.since=nil; return nil end
 if frame.time>c.last-K.raceClockBack or not e.hud.finished then c.last=frame.time; c.since=nil; return nil end
 if not c.since then c.since=now; return nil end
 if now-c.since<K.raceClockConfirm then return nil end
 local from=c.last; c.last=frame.time; c.since=nil
 return from
end
-- 2.0.6 y (passe 23b, décision du pilote du 27 novembre) : course relancée au même indice : rapport de la course
-- d'avant écrit d'abord s'il ne l'était pas encore (partiel, comme à un changement de session), puis ses arrivées et son
-- classement corrigé oubliés (Sanctions.newRace). Disqualification du joueur : AdvancedIA.lua (drapeau noir levé d'abord).
local function raceRules(e,frame)
 if not e.sanctions then return end
 e.reportLines=Sanctions.flushReport(e.sanctions,e,frame) or e.reportLines
 Sanctions.newRace(e.sanctions)
 -- 2.0.6 z (passe 24b, décision du pilote du 28 novembre) : escalade de la course d'avant oubliée (vos infractions, celles
 -- des IA) et IA disqualifiées rendues à la course (plus garées : src/applier.lua les libère comme à une nouvelle
 -- session) ; avertissement « prochaine infraction » effacé ; une ligne quand il y avait quelque chose à oublier.
 local released={}
 local offences=Penalties.newRace(e.penalties,released)
 Sanctions.newRaceFlags(e.sanctions,released)
 local n=0
 for i in pairs(released) do n=n+1; e.states[i].disqualified=false end
 e.panel.warnPending=false; e.panel.warnUntil=-math.huge
 if offences>0 or n>0 then U.log(e.log,e.time,'INFO',string.format('sanctions remises a zero: %d infraction(s) du joueur oubliee(s), %d IA disqualifiee(s) rendue(s) a la course',offences,n),-1) end
 -- 2.0.6 z (passe 24b, point 4, décision du pilote du 28 novembre) : IA abandonnées de la course d'avant (dépannée à son
 -- stand, garée « IA abandonnee ») rendues à la course, dépannage pour abandon en cours oublié aussi ; jamais une voiture
 -- absente (retirée par AC, déconnectée), la voiture de sécurité ni une IA que CSP a retirée. Une ligne s'il y en a.
 local back=0
 for i=1,frame.count do
  local st=e.states[i]; local a=frame.cars[i]
  if (st.retired or st.retirePending) and a.valid and not a.safetyCar and not a.cspRetired then
   if st.retired then back=back+1 end
   st.retired=false; st.retiredId=nil; st.retirePending=nil
  end
 end
 if back>0 then U.log(e.log,e.time,'INFO',string.format('abandons oublies: %d IA abandonnee(s) rendue(s) a la course',back),-1) end
end
-- Affinage 1.64 k1 : raisons de dépannage qui valent abandon en course (jamais le rouge ni le délai maximal).
local retireReasons={cassee=true,bloquee=true,['en piste']=true,neutralisation=true}
-- 2.0.8-test2g (décision du pilote du 6 décembre, questionnaire 5) : IA lente et endommagée dépannée en course : abandon
-- seulement si elle est vraiment cassée (K.retireBrokenOnly) ; sinon réparée, elle repart.
retireReasons['lente et endommagee']=true
-- 2.0.6 (passe 31) : neutralisation en cours dite au journal du dépannage d'une IA hors d'état de rouler.
local neutralLabel={vsc='VSC',fcy='FCY',sc='SC'}
-- 2.0.6 (passe 35, course multiclasse d'un joueur, 36 à 38 IA : six IA dépannées par l'app jamais reparties, dont quatre
-- « emplacement de nouveau sans sortie de la voie des stands » 14 à 72 s après le dépannage, puis vues rouler dans la
-- voie sans jamais en sortir ; la protection contre le renvoi d'AC (K.rejoinNoRetire) cesse au plus tard au dépannage, et
-- CSP retire une IA restée immobile « quelque temps après » le dernier appel ; décision du pilote du 1er décembre) : IA
-- arrivée à son emplacement après un dépannage de l'app, ou revenue à son emplacement sans sortir de la voie des stands
-- (src/pits.lua, c.backAt) : protégée du renvoi d'AC à chaque image (cmd.noRetire, même appel que la grille) tant
-- qu'elle est dans la voie des stands. Fin : sortie de la voie (IA dépannée, ou déjà signalée : une ligne) ; IA que
-- l'app garde exprès (abandon d'une IA cassée de la passe 31, disqualifiée, garée) ; arrivée ; hors commande ; autre
-- voiture ou nouvelle session (src/pits.lua, clear). Encore dans la voie K.towBackLog s après la dernière retenue de
-- l'app (attente d'un passage, réparation, arrêt minimal, retenue à l'emplacement ou au bout de la voie, attente de
-- sortie) : une ligne de diagnostic, une fois, avec ce qui est vu (demande et impulsion d'arrêt de l'app, demande
-- d'arrêt et réparation d'AC, retraite de CSP lue pour elle : src/snapshot.lua, a.towRetired).
-- 2.0.6 (passe 35b, décision du pilote du 2 décembre, Q1 b : deux des six IA restées à leur stand n'étaient plus protégées
-- 13 à 14 s avant leur dépannage, incident « ecarte ») : IA INTACTE (aucune panne, Incidents.brokenReason) immobilisée
-- qui attend un dépannage de l'app (incident, voiture écartée garée hors piste, ou jugée hors d'état de rouler), hors
-- des stands, l'app pouvant dépanner (déplacement de CSP en service, onglet Accidents) : protégée du renvoi d'AC à chaque
-- image jusqu'au dépannage, au plus K.rejoinNoRetireMax s d'immobilité (mesurée comme le dépannage : immobile ou sans
-- s'éloigner) ; ensuite, à son emplacement, le suivi de la passe 35 prend le relais ; dépannage tout juste fait et
-- emplacement pas encore signalé par AC (K.towWindow s) : protégée aussi. Jamais une IA cassée (abandon de la passe 31
-- en course), garée, disqualifiée ou abandonnée par l'app, le joueur, la voiture de sécurité, une IA arrivée.
local function yesNo(v) return v==true and 'oui' or v==false and 'non' or 'indisponible' end
-- 2.0.8-test2g (décision du pilote du 6 décembre, questionnaire 4) : IA dépannée restée aux stands : d'où elle a été
-- dépannée (position, écart à la trajectoire, entrée des stands apprise plus loin) et ce qu'elle fait (pédales, rapport,
-- réveils) ; « ? » : inconnu. Une ligne par épisode suivi : au replacement, ou à la ligne de K.towBackLog s.
local function towDiag(e,frame,c,a,i,now)
 if c.diagFor==c.backAt then return end
 c.diagFor=c.backAt
 local from=c.backTow and c.towFrom or nil
 local entry=e.pits.entrySpline
 U.log(e.log,now,'INFO',string.format('IA restee aux stands, diagnostic: %s, depannee depuis %s m (ecart a la trajectoire %s m, entree des stands %s m plus loin), gaz %.2f frein %.2f rapport %s, %d reveil(s)',
  a.name,from and string.format('%.0f',from*frame.length) or '?',from and c.towLat and string.format('%.1f',c.towLat) or '?',from and entry>=0 and string.format('%.0f',((entry-from)%1)*frame.length) or '?',
  a.gas or 0,a.brake or 0,a.gear and string.format('%d',a.gear) or '?',c.wakeKicks or 0),i)
end
-- 2.0.8-test2h17 (courses du pilote du 7 décembre à Monza : six IA « ne repart pas apres 3 essai(s) », moteur au ralenti,
-- première enclenchée, certaines dans l'axe de la piste ; décision du pilote du 7 décembre : étudier d'abord) : diagnostic
-- seulement, aucun changement de comportement : une ligne à chaque demande de redémarrage et une K.rejoinDiagAfter s plus
-- tard : ce que fait la voiture (AC), ce que l'app lui a écrit (src/applier.lua) et ce que le moteur lui commande.
local function yn(x) return x and 'oui' or 'non' end
-- 2.0.8-test2h23 : course interrompue (déchargement) : bilan de ce qui a été roulé.
function M.statsFlush(e,why) if e.raceStats and e.frame then RaceStats.flush(e.raceStats,e,e.frame,e.time or 0,why) end end
function M.statsUpdate(e,frame,now) RaceStats.update(e.raceStats,e,frame,now) end
function M.rejoinDiag(e,frame,now)
 if not K.rejoinDiag then return end
 e.rejoinSeen=e.rejoinSeen or {}; e.rejoinDue=e.rejoinDue or {}
 local written=e.written
 for i=1,frame.count do
  local c=e.incidents.cars[i]; local a=frame.cars[i]
  local id=c and c.rejoinId or 0
  local first=id~=(e.rejoinSeen[i] or 0)
  if first then e.rejoinSeen[i]=id; e.rejoinDue[i]=now+K.rejoinDiagAfter end
  local again=not first and e.rejoinDue[i] and now>=e.rejoinDue[i]
  if again then e.rejoinDue[i]=nil end
  if (first or again) and c and a.valid and a.control and not a.player and (c.rejoinTries or 0)>0 then
   local cmd=e.commands[i]; local w=written and written[i] or nil; local st=e.states[i]
   U.log(e.log,now,'INFO',string.format('redemarrage, diagnostic: %s essai %d (%s) | AC: %.0f km/h, gaz %.2f, frein %.2f, rapport %s, hors piste %s, aux stands %s | ecrit par l app: arret %s, garee %s, vitesse %s, frein %.2f, accelerateur %s, demande d arret %s | moteur: etat %s, limite %.0f, jaune %.0f, retenues %d/%d/%d, recuperation %s, garee %s',
    a.name,c.rejoinTries,first and 'a la demande' or 'apres',a.kmh or 0,a.gas or 0,a.brake or 0,a.gear and string.format('%d',a.gear) or '?',yn(a.offtrack),yn(a.pit),
    yn(w and w.stop==true),yn(w and w.parked==true),w and w.speed and string.format('%.0f',w.speed) or '-',w and w.brake or 0,w and w.throttle and string.format('%.2f',w.throttle) or '-',yn(w and w.pitRequest==true),
    tostring(st and st.state or '?'),math.min(cmd.speedLimit or 999,999),math.min(cmd.yellowLimit or 999,999),cmd.stopHold and 1 or 0,cmd.pitHold and 1 or 0,cmd.mergeHold and 1 or 0,yn(cmd.recover),yn(cmd.scPark)),i)
  end
 end
end
-- 2.1.0 (cahier des charges du pilote, axe 7 ; pack F1 2005 de The Race Project : un dossier de voiture par écurie,
-- deux skins, un par pilote ; champ team du skin pas fiable seul) : coéquipiers relus toutes les K.teamPeriod s. Écurie =
-- dossier de voiture utilisé par exactement deux voitures de la séance, si au moins deux dossiers sont dans ce cas (une
-- série monomarque n'a pas d'écuries) ; sinon, en secours, champ team du skin non vide partagé par exactement deux
-- voitures (au moins deux écuries aussi). e.teamMate[i] : index du coéquipier, 0 sans. Une ligne à chaque changement.
-- Relecture du 14 décembre : les paires doivent couvrir au moins K.teamShare des voitures de la séance (sur une grille
-- mélangée, deux modèles pris chacun par deux voitures ne font pas des écuries) ; listes des groupes réutilisées (aucune
-- table créée à chaque relecture) ; le joueur compte : son coéquipier ne se défend pas contre lui et l'attaque plus
-- doucement (voulu : esprit d'équipe).
local function pairs2(e,frame,key,mate)
 local groups=e.teamGroups or {}; e.teamGroups=groups
 for _,l in pairs(groups) do for k=#l,1,-1 do l[k]=nil end end
 local total=0
 for i=1,frame.count do
  local a=frame.cars[i]; local ok=a.valid and not a.safetyCar
  if ok then total=total+1 end
  local v=ok and a[key]
  if type(v)=='string' and v~='' then local l=groups[v]; if not l then l={}; groups[v]=l end; l[#l+1]=i end
 end
 local n=0
 for _,l in pairs(groups) do if #l==2 then n=n+1 end end
 if n<2 or 2*n<K.teamShare*total then return 0 end
 for _,l in pairs(groups) do if #l==2 then mate[l[1]]=l[2]; mate[l[2]]=l[1] end end
 return n
end
function M.teamsUpdate(e,frame,now)
 -- Nouvelle séance : relu tout de suite, ligne écrite de nouveau.
 if e.teamsSession~=frame.session then e.teamsSession=frame.session; e.teamsAt=nil; e.teamsSig=nil end
 if now<(e.teamsAt or -math.huge) and now>=(e.teamsAt or 0)-K.teamPeriod then return end
 e.teamsAt=now+K.teamPeriod
 local mate=e.teamMate or {}; e.teamMate=mate
 for i=1,K.maxCars do mate[i]=0 end
 if not K.teams then return end
 local how='dossier de voiture'
 local n=pairs2(e,frame,'id',mate)
 if n==0 then how='ecurie du skin'; n=pairs2(e,frame,'team',mate) end
 local sig=n>0 and (how..n) or ''
 if sig~=(e.teamsSig or '') then
  e.teamsSig=sig
  if n>0 then U.log(e.log,now,'INFO',string.format('coequipiers: %d ecuries reconnues (%s)',n,how),-1) end
 end
end
-- 2.1.0 (cahier des charges, axe 6 : trajectoire séchante ; décision prise en l'absence du pilote : sonde d'abord) : sous
-- la pluie (piste mouillée ou pluie au-dessus des seuils d'humidité), toutes les K.waterProbePeriod s, une ligne : eau
-- sous les roues des IA (snapshot a.wheelWater, la plus forte des quatre roues), plus faible et plus forte, en mm. Sert à
-- savoir si CSP donne une eau propre à chaque voiture (trajectoire séchante) avant d'en faire quoi que ce soit.
function M.waterProbe(e,frame,now)
 if not K.waterProbe or now<(e.waterProbeAt or -math.huge) and now>=(e.waterProbeAt or 0)-K.waterProbePeriod then return end
 if (frame.wet or 0)<K.weatherWetOn and (frame.rain or 0)<K.weatherRainOn then return end
 local lo,hi,n,track=math.huge,-1,0,0
 for i=1,frame.count do
  local a=frame.cars[i]
  if a.valid and a.control and not a.player and not a.pit then
   track=track+1
   if (a.wheelWater or -1)>=0 then n=n+1; if a.wheelWater<lo then lo=a.wheelWater end; if a.wheelWater>hi then hi=a.wheelWater end end
  end
 end
 -- Relecture du 14 décembre : aucune IA en piste : rien (relu à l'image suivante) ; eau illisible : dit une seule fois.
 if track==0 then return end
 e.waterProbeAt=now+K.waterProbePeriod
 if n==0 then
  if not e.waterUnreadable then e.waterUnreadable=true; U.log(e.log,now,'INFO','meteo: eau sous les roues des IA illisible (CSP ne la donne pas)',-1) end
 else U.log(e.log,now,'INFO',string.format('meteo: eau sous les roues des IA de %.2f a %.2f mm (%d voitures), humidite %.2f',lo*1000,hi*1000,n,frame.wet or 0),-1) end
end
-- 2.2.0 (essais du 22 décembre : voiture du joueur conduite par le pilote automatique, déclarée « Retired » par AC à son stand
-- pendant un drapeau rouge, jamais repartie ; neuf commandes essayées en jeu, seule la remise au stand la réveille, en une
-- seconde ; deuxième essai : une demande d'arrêt de l'app restée ouverte bloquait le dépannage ordinaire) : cette voiture
-- seulement (frame.view), arrêtée à son emplacement K.viewReplaceAfter s sans retenue, réparation ni demande d'arrêt d'AC :
-- remise à son stand, deux fois au plus par passage.
function M.viewWake(e,frame,a,cmd,i,now)
 local v=e.viewBox; if not v then v={}; e.viewBox=v end
 if not (a.pit or a.inPitBox) then v.freeAt=nil; v.tries=nil; if v.guard then v.guard=nil; cmd.noRetire=false end; return end
 -- AC met en abandon une voiture conduite par son IA qui reste à l'arrêt, sauf si on l'en empêche sans arrêt (SDK) : c'est ce qui
 -- la bloquait au drapeau rouge. Protégée pendant tout son passage aux stands, en course.
 if a.autopilot and not a.player and a.valid and a.control and frame.started and not a.finished and C.realRace(e,frame) then cmd.noRetire=true; v.guard=true elseif v.guard then v.guard=nil; cmd.noRetire=false end
 if not v.freeAt or not a.inPitBox or (a.kmh or 0)>=K.towStillKmh or cmd.rulePit or cmd.pitHold or cmd.stopHold or cmd.mergeHold or (cmd.startDelay or -1)>0
  or a.repairingNative or a.servingNative or a.requestingPit or e.incidents.red or Incidents.rescuing(e.incidents,i) then v.freeAt=now end
 local st=e.states[i]; local out=st and (st.retired or st.retirePending) or e.penalties.ai.dq[i] or cmd.scPark -- garée par l'app : elle le reste
 if out then if v.guard then v.guard=nil; cmd.noRetire=false end return end
 if (v.tries or 0)>=2 or a.player or not a.autopilot or not a.valid or not a.control or a.finished or not frame.started or e.teleportCap~=true or not C.realRace(e,frame) or now-v.freeAt<K.viewReplaceAfter*(1+(v.tries or 0)) then return end
 v.tries=(v.tries or 0)+1; v.freeAt=now; cmd.towReplace=true
 U.log(e.log,now,'INFO',string.format('voiture conduite par l app: arretee a son stand %.0f s sans retenue, remise en route, %s',K.viewReplaceAfter,a.name),i)
end
function M.towBack(e,frame,now)
 -- 2.1.0 (journal) : profil Course hors d'une vraie course : une ligne par séance (gestes de course coupés, C.realRace).
 if e.profile=='C' and not C.realRace(e,frame) and e.realRaceNoted~=e.session then
  e.realRaceNoted=e.session
  U.log(e.log,now,'INFO','profil Course hors course (essais ou qualifications) : remplacements, retraits et sanctions de course coupes',-1)
 end
 local dq=e.penalties.ai.dq; local written=e.written
 local gap=K.rejoinNoRetire and K.towGapNoRetire and e.teleportCap==true and e.run.section_accidents and true or false
 for i=1,frame.count do
  local a=frame.cars[i]; local c=e.pits.cars[i]
  a.towWatch=false; e.commands[i].towWake=false; e.commands[i].towReplace=false
  if (frame.view or 0)==0 then e.viewBox=nil elseif i==frame.view then M.viewWake(e,frame,a,e.commands[i],i,now) end
  if c and c.backAt then
   local cmd=e.commands[i]; local st=e.states[i]
   if not (a.valid and a.control) or a.player or a.safetyCar or a.finished or st.retired or st.retirePending or dq[i] or cmd.scPark then c.backAt=nil
   elseif not a.pit and not a.inPitBox then
    if (c.backTow or c.backNoted) and not a.teleport then U.log(e.log,now,'INFO',string.format('IA de nouveau en piste %.0f s apres %s, %s',now-c.backAt,c.backTow and 'son depannage' or 'son retour a l emplacement',a.name),i) end
    if (c.wakeKicks or 0)>0 and not a.teleport then U.log(e.log,now,'INFO',string.format('IA reveillee: sortie de son stand apres %d reveil(s), %s',c.wakeKicks,a.name),i) end
    c.wakeKicks=0; c.wakeAt=nil
    c.backAt=nil
   else
    cmd.noRetire=true; a.towWatch=true
    if cmd.pitHold or cmd.stopHold or cmd.mergeHold or (cmd.startDelay or -1)>0 then c.backFree=now end
    -- 2.0.7 (course du pilote du 3 décembre, décision du pilote du 3 décembre) : en course, restée à son emplacement
    -- K.towWakeAfter s sans retenue de l'app, sans demande ni impulsion d'arrêt de l'app, sans demande d'arrêt ni réparation
    -- d'AC : réveillée (src/applier.lua) toutes les K.scKickPeriod s tant qu'elle y reste ; une ligne au premier réveil, une
    -- à sa sortie. Le diagnostic de la passe 35 reste dû si elle ne part toujours pas.
    local w=written and written[i]
    -- 2.0.7-test6 (K.towReplace ; courses du pilote du 4 décembre : IA intacte dépannée, partie de son emplacement puis
    -- arrêtée dans la voie rapide des stands jusqu'à la fin, rien de l'app ne la retenant ; le réveil dans la voie de la
    -- test5 ne l'a pas libérée, un nouveau placement d'AC à son emplacement l'a fait repartir ; décision du pilote du
    -- 4 décembre) : arrêtée dans la voie hors de son emplacement (sous K.towStillKmh km/h) K.towReplaceAfter s, sans
    -- retenue de l'app, sans demande d'arrêt ni réparation d'AC, hors drapeau rouge : replacée une seule fois à son
    -- emplacement (src/applier.lua, déplacement de CSP comme le dépannage), une ligne ; encore arrêtée K.towReplaceRetire s
    -- après (emplacement compris), mêmes conditions : abandon, garée à son stand jusqu'à la fin (comme une IA cassée).
    -- Après le replacement, plus aucun réveil à son emplacement : l'abandon est la dernière étape.
    -- 2.0.8 : IA surveillée par le secours de la sortie après un drapeau rouge (Incidents.rescue) : retenue ici (aucun
    -- réveil, replacement ni abandon de ce chemin pendant ce temps).
    local rescued=Incidents.rescuing(e.incidents,i)
    if rescued then c.backFree=now end
    -- 2.2.0 (course du 22 déc. à Spa ; même cas le 16 déc.) : IA renvoyée à son emplacement par AC avec une demande d'arrêt
    -- encore ouverte, jamais servie ni éteinte : ni réveillée, ni replacée, ni abandonnée, arrêtée toute la course. Arrêtée
    -- à son emplacement K.pitAskStale s sans réparation d'AC : demande périmée, le secours ci-dessous reprend.
    if not (a.requestingPit and a.inPitBox) or a.repairingNative or (a.kmh or 0)>=K.towStillKmh or c.askFor~=c.backAt then c.askAt=now; c.askFor=c.backAt; c.askNoted=false end
    local asking=a.requestingPit and now-c.askAt<K.pitAskStale
    if a.requestingPit and not asking and not c.askNoted then
     c.askNoted=true; U.log(e.log,now,'INFO',string.format('demande d arret d AC jamais servie: ignoree apres %.0f s a son emplacement, %s',now-c.askAt,a.name),i)
    end
    local held=cmd.rulePit or asking or a.repairingNative or (w and (w.pitRequest==true or w.stop==true)) or e.incidents.red or rescued
    local moving=(a.kmh or 0)>=K.towStillKmh
    -- 2.0.8-test2g (course du pilote du 6 décembre à Spa, test2e : quatre IA dépannées restées à leur emplacement jusqu'à la
    -- fin malgré les réveils ; décision du pilote du 6 décembre, questionnaire 4) : K.towReplaceBox : arrêtée à son
    -- emplacement aussi (le décompte n'y repart plus) : replacée une fois K.towReplaceAfter s après la dernière retenue,
    -- puis abandon K.towReplaceRetire s plus tard si elle est toujours arrêtée ; false : comme la 2.0.7.1 (réveils seuls).
    if c.laneFor~=c.backAt or a.inPitBox and not K.towReplaceBox or moving or held then c.laneMoveAt=now; c.laneFor=c.backAt end
    if c.replacedFor~=c.backAt then c.replacedAt=nil; c.replacedFor=nil end
    if moving or held or not c.stillAt then c.stillAt=now end
    if K.towReplace and C.realRace(e,frame) and not c.replacedAt and e.teleportCap==true and now-math.max(c.laneMoveAt,c.backFree)>=K.towReplaceAfter then
     c.replacedAt=now; c.replacedFor=c.backAt; c.stillAt=now; cmd.towReplace=true
     if a.inPitBox then U.log(e.log,now,'INFO',string.format('IA bloquee a son emplacement replacee %.0f s apres %s (arretee depuis %.0f s, %.0f s sans retenue de l app, %d reveil(s)), %s',now-c.backAt,c.backTow and 'son depannage' or 'son retour a l emplacement',now-c.laneMoveAt,now-c.backFree,c.wakeKicks or 0,a.name),i)
     else U.log(e.log,now,'INFO',string.format('IA bloquee dans la voie des stands replacee a son emplacement %.0f s apres %s (arretee depuis %.0f s, %.0f s sans retenue de l app), %s',now-c.backAt,c.backTow and 'son depannage' or 'son retour a l emplacement',now-c.laneMoveAt,now-c.backFree,a.name),i) end
     if K.towDiag then towDiag(e,frame,c,a,i,now) end
    elseif K.towReplace and c.replacedAt and C.realRace(e,frame) and now-math.max(c.replacedAt,c.stillAt,c.backFree)>=K.towReplaceRetire then
     st.retirePending='toujours bloquee'
    end
    if K.towWake and C.realRace(e,frame) and a.inPitBox and not c.replacedAt and not cmd.rulePit and not asking and not a.repairingNative and not (w and (w.pitRequest==true or w.stop==true))
     and now-c.backFree>=K.towWakeAfter and now>=(c.wakeAt or -math.huge) then
     c.wakeAt=now+K.scKickPeriod; c.wakeKicks=(c.wakeKicks or 0)+1; cmd.towWake=true
     if c.wakeKicks==1 then U.log(e.log,now,'INFO',string.format('IA reveillee a son stand %.0f s apres %s (%.0f s sans retenue de l app, reveil toutes les %.0f s), %s',now-c.backAt,c.backTow and 'son depannage' or 'son retour a l emplacement',now-c.backFree,K.scKickPeriod,a.name),i) end
    end
    if not c.backNoted and now-c.backFree>=K.towBackLog then
     c.backNoted=true
     U.log(e.log,now,'INFO',string.format('IA encore aux stands %.0f s apres %s (%s, %.0f s sans retenue de l app, %.0f km/h ; demande d arret de l app: %s ; impulsion d arret de l app: %s ; demande d arret AC: %s ; reparation AC: %s ; retraite CSP: %s), %s',
      now-c.backAt,c.backTow and 'son depannage' or 'son retour a l emplacement',a.inPitBox and 'a son emplacement' or 'dans la voie des stands',now-c.backFree,a.kmh or 0,
      yesNo(w and w.pitRequest==true),yesNo(w and w.stop==true),yesNo(a.requestingPit==true),yesNo(a.repairingNative==true),yesNo(a.towRetired),a.name),i)
     if K.towDiag then towDiag(e,frame,c,a,i,now) end
    end
   end
  elseif c and a.valid and a.control and not a.player and not a.safetyCar and not a.finished then
   local cmd=e.commands[i]; local st=e.states[i]
   if not (st.retired or st.retirePending or dq[i] or cmd.scPark) then
    -- 2.0.8-test2g (course du pilote du 6 décembre à Spa, test2e : une IA entrée d'elle-même dans la voie des stands, jamais
    -- ressortie, aucune ligne ; décision du pilote du 6 décembre, questionnaire 4) : en course lancée, encore aux stands
    -- K.towBackLog s après son entrée et la dernière retenue (de l'app, réparation d'AC, drapeau rouge) : une ligne de
    -- diagnostic par passage ; aucun changement de comportement.
    if K.towDiag and e.profile=='C' and frame.started and (a.pit or a.inPitBox) then
     if not c.selfLaneAt then c.selfLaneAt=now; c.selfFree=now; c.selfNoted=false end
     if cmd.pitHold or cmd.stopHold or cmd.mergeHold or (cmd.startDelay or -1)>0 or a.repairingNative or e.incidents.red then c.selfFree=now end
     local free=now-math.max(c.selfLaneAt,c.selfFree)
     if free>=K.towBackLog*0.5 then a.towWatch=true end
     if not c.selfNoted and free>=K.towBackLog then
      c.selfNoted=true
      U.log(e.log,now,'INFO',string.format('IA restee aux stands %.0f s apres son entree dans la voie (%s, %.0f s sans retenue, %.0f km/h, gaz %.2f frein %.2f rapport %s ; demande d arret AC: %s ; reparation AC: %s ; retraite CSP: %s), %s',
       now-c.selfLaneAt,a.inPitBox and 'a son emplacement' or 'dans la voie des stands',free,a.kmh or 0,a.gas or 0,a.brake or 0,a.gear and string.format('%d',a.gear) or '?',
       yesNo(a.requestingPit==true),yesNo(a.repairingNative==true),yesNo(a.towRetired),a.name),i)
     end
    elseif not (a.pit or a.inPitBox) then c.selfLaneAt=nil; c.selfNoted=false end
    if a.pit or a.inPitBox then
     if c.appTowAt and now>=c.appTowAt and now-c.appTowAt<=K.towWindow then cmd.noRetire=true end
    elseif gap then
     local ic=e.incidents.cars[i]
     if ic and (ic.incident or ic.parked==true or ic.unfit) and math.max(ic.still or 0,ic.stuckFor or 0)<K.rejoinNoRetireMax and not Incidents.brokenReason(a) then cmd.noRetire=true end
    end
   end
  end
 end
end
-- 2.0.8.1 : anti-glissade des IA (src/slide.lua) ; champs de M (M.step est à la limite de 60 upvalues de LuaJIT).
function M.slideReset(e) Slide.reset(e.slide) end
function M.slideStep(e,frame,now,dt)
 Slide.step(e.slide,frame,e.commands,now,dt,e.runtimeG.useSlideAssist~=false,e.log,e.lastContactAt)
 if e.run.realisticPace then M.surface.resolve(e,frame,now,dt) end
end
-- 2.1.0 (règles F1 2026) : mode ligne droite simulé d'une IA (appelé par M.step : champ de M, limite des upvalues).
function M.aeroStep(e,frame,a,cmd,s,i,now)
 local air=false
 if not e.run.realisticPace and e.run.overtakeMode and frame.started and not a.player and a.valid and a.control and not a.pit and a.drsPresent and not cmd.drsBlock
  and not e.weather.wet and not e.incidents.neutral and not e.incidents.red and not (s and s.yellow) then
  local straight=(a.cornerYaw or a.corner or 1)>=K.drsAiCorner and a.kmh>=K.drsAiKmh and a.brake<K.drsAiBrake and not a.drsActive and not a.drsAvailable
  if s.airOn then air=straight and a.gas>=K.aeroLift
  else
   if straight and a.gas>=K.boostGas then s.airSince=s.airSince or now else s.airSince=nil end
   air=s.airSince~=nil and now-s.airSince>=K.aeroHold
  end
 elseif s then s.airSince=nil end
 -- 2.1.0 (décision du pilote du 16 déc.) : voiture attaquée par une voiture qui a son DRS (ouvert ou disponible) à moins
 -- de l'écart de détection : pas de mode ligne droite (le DRS garde son effet).
 local by=air and M.drsBehind(e,frame,a,i) or nil
 if by then
  air=false; e.stats.aeroHeld=(e.stats.aeroHeld or 0)+1
  if s and now-(s.aeroHeldAt or -math.huge)>=K.aeroHeldLog then
   s.aeroHeldAt=now
   U.log(e.log,now,'INFO',string.format('aero ligne droite retenue: %s, %s derriere avec le DRS',a.name,frame.cars[by].name),i)
  end
 end
 -- Overtake Mode sans mode MGU-K utilisable (voiture qui le refuse, ou sans modes) : densité de l'air plus basse.
 local over=air and s and s.overtakeArmed and not cmd.ersMode
 if s then
  if over and not s.overAirLogged then
   s.overAirLogged=true; e.stats.overtakeAir=(e.stats.overtakeAir or 0)+1
   U.log(e.log,now,'INFO',string.format('overtake mode: %s par l air (densite %.0f%%, %.0f km/h)',a.name,K.overtakeAirDensity*100,a.kmh or 0),i)
  elseif not s.overtakeArmed then s.overAirLogged=false end
 end
 if s then
  if air and not s.airOn then
   s.airAt=now; s.airTop=a.kmh or 0
   if not s.airLogged then s.airLogged=true; U.log(e.log,now,'INFO',string.format('aero ligne droite: %s simulee (densite de l air %.0f%%, %.0f km/h)',a.name,K.aeroDensity*100,a.kmh or 0),i) end
  elseif s.airOn then
   s.airTop=math.max(s.airTop or 0,a.kmh or 0)
   if not air and e.raceStats then RaceStats.aero(e.raceStats,i,now-(s.airAt or now),s.airTop) end
  end
  s.airOn=air
 end
 cmd.airDensity=air and (over and K.overtakeAirDensity or K.aeroDensity) or nil
end
-- Voiture derrière a (à moins de l'écart de détection de l'Overtake Mode) qui a son DRS ouvert ou disponible, ou nil.
function M.drsBehind(e,frame,a,i)
 if not a.splineValid then return nil end
 local reach=(e.run.overtakeModeGap or 1)*math.max(a.speed or 0,1)
 for j=1,frame.count do
  local b=frame.cars[j]
  if j~=i and (b.drsActive or b.drsAvailable) and b.valid and b.splineValid and not b.pit then
   local d=((a.spline-b.spline)%1)*frame.length
   if d>0 and d<=reach then return j end
  end
 end
 return nil
end
-- 2.1.0 (Melbourne, 16 déc., décision du pilote : « journal seulement ») : moteurs cassés et dégâts au 1er tour sans
-- voiture à moins de 3 m, sur des IA passées à 4-6 m de la trajectoire (secousses 13-104 m/s² au replay, 3-4 sur la
-- trajectoire). Grosse secousse verticale d'une IA (hauteur relue à chaque image) : endroit, écart à la trajectoire, bords
-- de la piste, décalage demandé par l'app, voiture à côté. Aucun effet sur la conduite.
function M.bumpStep(e,frame,a,cmd,s,i,now,dt)
 if a.player or not a.valid or a.pit or not U.finite(a.y) or dt<=0 then s.bumpY=nil; s.bumpVy=nil; s.bumpX=nil; return end
 -- Silverstone (16 déc. : 900 à 2 500 m/s² à 80 km/h, aux instants exacts où l'app reposait la voiture en piste) : saut
 -- de position (repose, téléportation) : mesure reprise de zéro, jamais comptée comme une secousse.
 local jump=s.bumpX and U.finite(a.x) and U.finite(a.z) and math.sqrt((a.x-s.bumpX)^2+(a.z-s.bumpZ)^2)>math.max(5,(a.speed or 0)*dt*3)
 s.bumpX=a.x; s.bumpZ=a.z
 if jump then s.bumpY=nil; s.bumpVy=nil end
 local vy=s.bumpY and (a.y-s.bumpY)/dt or nil
 local ay=(vy and s.bumpVy) and math.abs(vy-s.bumpVy)/dt or 0
 s.bumpY=a.y; s.bumpVy=vy
 if e.run and e.run.realisticPace then M.surface.observe(e,frame,a,s,ay,now,dt) end
 if ay<K.bumpAy or (a.kmh or 0)<K.bumpKmh or now-(s.bumpAt or -math.huge)<K.bumpGap then return end
 s.bumpAt=now
 local row=e.perception and e.perception.rows and e.perception.rows[i]
 local side='personne'
 -- Écart à la trajectoire IA (m, positif à droite) lu au moment de la secousse seulement (src/snapshot.lua M.bendLat).
 local _,lat=Snapshot.bendLat(a,frame.length)
 if row then for j=1,row.count do local r=row.neighbors[j]; if r.alongside then local o=frame.cars[r.index]; side=string.format('%s (%+.1f m)',o and o.name or '?',r.lat or 0); break end end end
 U.log(e.log,now,'INFO',string.format('secousse: %s %.0f m/s2 a %.0f m (%.0f km/h, tour %d), ecart a la trajectoire %s, bords %.1f / %.1f m, decalage de l app %+.2f (%s), a cote %s',
  a.name,ay,(a.spline or 0)*(frame.length or 0),a.kmh or 0,a.lap or 0,lat and string.format('%+.1f m',lat) or '?',a.leftWidth or 0,a.rightWidth or 0,s.offset or 0,cmd and cmd.active and (s.state or '?') or 'AC',side),i)
end
function M.step(e,frame,dt)
 e.frame=frame
 e.rebaseDelta=0
 if frame.count==0 then
  -- Keep the previous session intact through loading gaps. Never invent a driver.
  e.activeCount=0; e.guard=frame.online and 'online' or 'spline'; e.guardKind=frame.onlineKind
  for i=1,K.maxCars do e.commands[i].active=false; e.commands[i].signal=0; e.states[i].frontWas=0 end
  if not e.waitingForCars then U.log(e.log,e.time,'WARN','attente de telemetrie: '..(frame.readError and frame.readError~='' and frame.readError or 'aucune voiture'),-1) end
  e.waitingForCars=true
  return false
 end
 if e.waitingForCars then e.waitingForCars=false; U.log(e.log,e.time,'INFO','telemetrie retablie',-1) end
 if not U.finite(dt) or dt<=0 or dt>K.dtMax then
  e.guard='dt'; for i=1,K.maxCars do local s=e.states[i]; s.velocity=0; s.filtered=s.offset; e.commands[i].active=false; e.commands[i].signal=0 end
  M.skipPasses(e,frame,dt) -- 2.0.8 (relecture t2)
  return false
 end
 if not frame.paused and not frame.replay then e.time=e.time+dt end
 if e.time>K.timeWrap then M.rebase(e,K.timeWrap) end
 local now=e.time
 -- DRS du joueur : disponibilité décidée par AC (zones et points de détection), notée à chaque changement.
 local me=frame.player>0 and frame.cars[frame.player] or nil
 local drsNow=me and me.valid and me.drsPresent and (me.drsAvailable and 1 or 0) or -1
 if drsNow~=e.playerDrs then
  if drsNow>=0 then U.log(e.log,now,'INFO',drsNow==1 and 'DRS joueur: disponible (AC)' or 'DRS joueur: indisponible (AC)',frame.player) end
  e.playerDrs=drsNow
 end
 -- Beta 1.63 (Random776, Overtake : « course finie » au retour d'un replay) : jamais de changement de session lu pendant
 -- un replay (valeurs du moment rejoué) ; la session réelle est relue au retour.
 if (e.session~=frame.session or e.sessionType~=frame.type) and not frame.replay then

  -- Retain the timing sheet only for the race following this qualifying.
  local last=e.lastQualifying
  if last and (frame.type~=3 or e.profile~='Q' and e.sessionType~=3 or frame.track~=last.track or frame.layout~=last.layout) then e.lastQualifying=nil end
  Classes.session(e.classes,frame,e.states,e.profile)
  -- Beta 1.61 (tranche B) : mémoire du circuit fusionnée avant l'oubli de l'allure apprise (réglage trackMemory).
  Pacemap.sessionEnd(e.pacemap,e,now)
  e.session=frame.session; e.sessionType=frame.type
  -- 2.0.6 x (passe 22, sessions du 26 et du 27 novembre) : lignes du début de session (session, gommes, rythme de chaque
  -- voiture, voiture de sécurité retenue) au-delà de la limite du journal, K.logStartLines au plus pendant K.logStartTime s.
  U.logBurst(e.log,now,K.logStartTime,K.logStartLines)
  M.reset(e,now,true); e.wasStarted=frame.started; e.startedAt=frame.started and now-frame.time or now; e.launchAt=nil; e.launchStanding=false; e.jumpDue=false; e.jumpJudgeAt=nil; e.jumpGrade=nil
  e.classes.nextAt=0; e.flash=Flash.new(); e.tyreModels={}; e.tyreModelsAt=0
  e.lapBase=nil -- 2.0.8 (relecture B) : nouvelle session
  -- 2.0.5 c (relecture) : file stricte du tour de formation oubliée avec la session (avant : session relancée pendant le
  -- tour de formation, la ligne « file stricte » de la session précédente était écrite au début de la nouvelle).
  e.convoy=Convoy.new()
  -- Beta 1.60 : nouvelle session, modules des tranches A à E remis à zéro.
  Rear.reset(e.rear,now); Blame.reset(e.blame,now); Mood.reset(e.mood,now); Wear.reset(e.wear,now); Pitloss.reset(e.pitloss,now); Formation.reset(e.formation,now)
  ZoneLearn.reset(e.zonelearn,now); Pacemap.reset(e.pacemap,now); Nuance.reset(e.nuance,now); Antics.reset(e.antics,now); Wx.reset(e.wx,now)
  e.weather=Weather.new(); Incidents.reset(e.incidents); Pits.reset(e.pits,now); Pitplan.reset(e.pitplan); Penalties.reset(e.penalties); Delta.reset(e.delta); Mistakes.reset(e.mistakes); M.slideReset(e); Lights.reset(e.lights); Grid.reset(e.grid); e.grid.pose=nil; Grid.guardVoid=false; e.slowLogged=0; e.panel.warnPending=false; e.panel.warnUntil=-math.huge; e.drsRule={restart=false,started=false,seen=false,travel={},last={},leader=0,reason=''}
  -- Beta 1.56 : course commencée sans rapport (option) : rapport partiel avant l'oubli des sanctions ; pénalités d'AC
  -- relues pour la nouvelle session.
  e.reportLines=Sanctions.flushReport(e.sanctions,e,frame) or e.reportLines; e.acPenaltyWarned=false; e.acCutSeen=false; e.acPenaltyChecked=false
  e.configuredRevision=-1; Merge.reset(e.merge); Strategy.reset(e.strategy,now); Sanctions.reset(e.sanctions,now); Quali.reset(e.quali)
  FirstLap.reset(e.fl); e.fl.restartSerial=e.incidents.restartSerial or 0
  FirstLap.sessionReset(e.fl) -- 2.0.8 (B1) : points de freinage de la session oubliés avec elle
  e.bestLap={cars={},field=0,fieldName='',fieldText=''} -- 2.0.6 (passe 34)
  -- 2.0.6 g (relecture) : passages des essais et qualifications oubliés avec la session (avant : session relancée au
  -- même indice, horloge du moteur continue : une IA gardée à son stand à la fin de la session précédente y restait toute
  -- la nouvelle session).
  if e.runs then Runs.reset(e.runs) end
  for i=1,K.maxCars do local s=e.states[i]; s.flOn=false; s.flW=0; s.flCare=0; s.flApproach=false end
  for i=1,K.maxCars do local s=e.states[i]; s.flQ=false; s.flQW=0 end -- 2.0.6 (passe 32) : apprentissage seul
  for i=1,K.maxCars do
   local s=e.states[i]; s.topKmh=0; s.stint=0; s.stintStart=now; s.crew=nil; s.crewGrade=nil; s.driverName=nil; s.driverKey=nil; s.class=2; s.classified=false; s.classCandidate=0; s.classCycles=0
   s.paceCount=0; s.paceMean=0; s.paceRatio=0; s.paceRatioCount=0; s.freePace=0; s.longRatio=1; s.longRatioTime=0; s.lastContact=now
   s.excluded=false; s.disqualified=false; s.retired=false; s.retirePending=nil; s.retiredId=nil; s.errorUntil=0; s.errorCount=0; s.pitBefore=false; s.pitExitUntil=0; s.pitCautionUntil=0; s.pitGuardUntil=0; s.obstacleSlow=0
   -- Relecture de la Beta 1.41 : état « anormalement lente » et demande d'arrêt oubliés avec la session.
   slowReset(s); s.slowPitAsked=false; s.slowPitDone=false
   s.slowSpeedPrev=nil; s.slowAccel=0
   -- Relecture 1.52 : épisode « anormalement lente » du journal oublié aussi (sinon sa fin notée dans la session suivante).
   s.slowFor=0; s.slowLogged=false; s.slowCalm=0; s.slowWhy=nil
   for j=1,#s.pace do s.pace[j]=0 end
   -- Beta 1.61 (tranche B) : a priori de la mémoire du circuit reposé par src/pacemap.lua dans la nouvelle session.
   s.prior=nil; s.priorMap=nil; s.priorMean=nil; s.priorRatio=nil; s.priorN=0
   -- 2.0.5 c (relecture) : humidité effective de la voiture (météo en direct, src/wx.lua) oubliée avec la session (avant :
   -- une session sèche après une session mouillée commençait avec l'ancienne humidité, lissée sur 20 s).
   s.wxWet=nil
  end
 end
 if e.g.autoProfile then e.profile=C.autoProfile(frame)
 else e.profile=e.g.manualProfile end
 local newProfile=e.loggedSession~=e.session or e.loggedProfile~=e.profile
 if newProfile then
  if e.loggedSession~=e.session then
   U.log(e.log,now,'INFO',string.format('session: indice %d, type CSP %d, type race.ini %d%s, circuit %s, voitures %d, longueur %.0f m',
    frame.session,frame.type,frame.configType,frame.configTrackDay and ' (Track Day)' or '',frame.track,frame.count,frame.length),-1)
   -- Affinage 2.0.2 (le pilote : aspiration faible) : réglage « aspiration » d'AC lu une fois par séance (ac.getAssists, CSP
   -- 0.3.0-preview247 ou plus, lu par src/snapshot.lua) ; absent : rien.
   if type(frame.towAssist)=='number' then U.log(e.log,now,'INFO',string.format('aspiration d AC: x%.1f',frame.towAssist),-1) end
   -- 2.0.2 f : réglage de Content Manager (assists.ini) quand il diffère : aide du joueur seulement, pas des IA.
   if type(frame.towAssistFile)=='number' and frame.towAssistFile~=frame.towAssist then
    U.log(e.log,now,'INFO',string.format('aspiration d AC: x%.1f dans assists.ini (aide de la voiture du joueur, pas des IA)',frame.towAssistFile),-1)
   end
   -- Relecture 2.0.4 (E5) : plus de voitures que l'app n'en suit (K.maxCars) : les autres sont ignorées, dit une fois.
   if (frame.countAll or 0)>K.maxCars then U.log(e.log,now,'WARN',string.format('voitures au-dela de %d ignorees par l app: %d sur %d',K.maxCars,frame.countAll-K.maxCars,frame.countAll),-1) end
  end
  U.log(e.log,now,'INFO','profil: '..e.profile..(e.g.autoProfile and ' (automatique)' or ' (manuel)'),-1)
  e.loggedSession=e.session; e.loggedProfile=e.profile
 end
 tyreModels(e,frame,now)
 local selected=e.profiles[e.profile]
 -- Beta 1.51 (demande du pilote) : profil automatique, préréglage intégré de la session appliqué et allumé dès qu'une
 -- nouvelle session est détectée (circuit et indice de session), une seule fois par session : un rechargement de l'app
 -- dans le même lancement (repère e.presetSession, gardé par ac.store) ne refait rien, les retouches du pilote restent.
 -- Règles de championnat du profil gardées. Hotlap et préréglage personnel : rien (C.sessionPreset).
 -- Profils déjà servis compris dans la clé : une détection qui arrive après la première image (journée circuit d'abord,
 -- puis qualifications) donne encore son préréglage au bon profil.
 -- Relecture 1.52 : clé « circuit#indice#profils servis » (ancienne clé circuit#indice#profil lue de même) : une bascule
 -- A -> B -> A dans la même session ne réapplique rien (retouches gardées) ; bornée à K.presetSessionKeyMax octets (nom du
 -- circuit tronqué) ; base refaite seulement quand le circuit ou l'indice change, jamais une chaîne par image. App
 -- coupée : rien (appliqué à son retour).
 if e.presetTrack~=frame.track or e.presetIndex~=frame.session or e.presetLayout~=frame.layout then
  e.presetTrack=frame.track; e.presetIndex=frame.session; e.presetLayout=frame.layout
  local index='#'..tostring(frame.session)
  local course=frame.trackKey and frame.trackKey~='' and frame.trackKey or tostring(frame.track)
  e.presetBase=course:sub(1,K.presetSessionKeyMax-#index-K.presetSessionProfilesMax-1)..index
 end
 -- Profils servis relus seulement quand la clé ou la base change (clé rechargée par AdvancedIA.lua comprise).
 if e.presetParsed~=e.presetSession or e.presetParsedBase~=e.presetBase then
  local base,text=e.presetBase,e.presetSession
  e.presetParsed=text; e.presetParsedBase=base
  local served=#text>#base and text:sub(1,#base+1)==base..'#' and text:sub(#base+2) or ''
  e.presetServed=served:find('#',1,true) and '' or served
 end
 local bySession=e.g.autoProfile and e.g.presetBySession
 if bySession and e.g.enabled and selected and not frame.replay and not frame.online then
  local served=e.presetServed or ''
  if not served:find(e.profile,1,true) and #served<K.presetSessionProfilesMax then
   e.presetSession=e.presetBase..'#'..served..e.profile; e.presetSessionDirty=true
   local name=C.sessionPreset(e.g,e.profile,frame.track,frame.length,frame.layout)
   if name then
    -- 2.1.0 (décision du pilote du 10 décembre) : retouches du pilote dans ce profil gardées par-dessus le préréglage.
    local p=e.profiles[e.profile]; local keep,keys={},{}
    for key in pairs(C.retouches(e.g,e.profile)) do if p[key]~=nil then keep[key]=p[key]; keys[#keys+1]=key end end
    C.applyBuiltin(e.g,e.profiles,name,e.profile,true,e.presetKept,frame.track,frame.length)
    if #keys>0 then
     for key,value in pairs(keep) do p[key]=value end
     C.validate(e.profile,p,p); table.sort(keys)
     local parts={}; for _,key in ipairs(keys) do parts[#parts+1]=key..'='..tostring(p[key]) end
     U.logAlways(e.log,now,'INFO',string.format('preset_session: retouches du pilote gardees (profil %s): %s',e.profile,table.concat(parts,' ')),-1)
    end
    e.settingsChanged=true; M.changed(e)
    U.log(e.log,now,'INFO',string.format('preset_session: %s (profil %s%s)',name,e.profile,C.isNordschleife(frame.track,frame.length) and ', circuit Nordschleife' or ''),-1)
   else U.log(e.log,now,'INFO','preset_session: aucun (profil '..e.profile..(C.mark(e.g,e.profile)==C.personalMark and ', preset personnel garde)' or ')'),-1) end
  end
 -- Profil Hotlap : aucun préréglage recommandé (sessions sans IA), il reste neutre. Relecture 1.52 : jamais avec le
 -- préréglage par session coché (relecture, en ligne, app coupée compris), ni en relecture ou en ligne.
 elseif not bySession and not frame.replay and not frame.online and e.g.presetsUsed and selected and not selected.configured and not C.anySection(selected) and C.recommended[e.profile] then
  -- Profil jamais réglé : son préréglage intégré recommandé, une seule fois. Un profil déjà réglé n'est jamais modifié.
  local name=e.profile=='J' and C.trackDayPreset(frame.track,frame.length,frame.layout) or C.recommended[e.profile]
  -- Beta 1.29 : règles de championnat du week-end gardées (copiées par le préréglage d'une autre session).
  local rules=e.keptWeekendRules or {}; e.keptWeekendRules=rules
  local weekend=not C.solo(e.profile)
  rules.raceStart=nil; if weekend then C.keepWeekend(e.g,e.profile,selected,rules) end
  -- Beta 1.29 (demande du pilote) : appliqué tout seul, il n'est pas noté comme chargé par le pilote.
  C.preset(name,e.profile,selected)
  if weekend then for _,s in ipairs(C.ruleSchema) do selected[s.key]=rules[s.key] end; if rules.raceStart then selected.raceStart=rules.raceStart end; C.validate(e.profile,selected,selected) end
  e.settingsChanged=true; M.changed(e); U.log(e.log,now,'INFO','preset_auto:'..name,-1)
 end
 -- Réglages réels de la session dans le journal : onglets cochés du profil et jeu de règles.
 if newProfile and selected then
  local tabs={}; for _,group in ipairs(C.sections) do if C.on(selected,group) then tabs[#tabs+1]=group end end
  -- Beta 1.59 : jeu de règles mémorisé, pour noter ensuite chacun de ses changements (onglet Règles ou accueil).
  e.rulesLogged=C.on(selected,'rules') and (C.ruleCategory(e.profile,selected,C.switchKeys) or 'personnalisees') or 'decochees'
  U.log(e.log,now,'INFO','onglets: '..(#tabs>0 and table.concat(tabs,',') or 'aucun')..' ; regles: '..e.rulesLogged,-1)
  -- 2.1.0 : relevé complet des réglages effectifs à chaque nouvelle session (journaux complets, règle du pilote).
  e.settingsSeen=nil; M.settingsLog(e)
  -- Sens latéral (Beta 1.25) : sans lui, aucun déplacement latéral n'est écrit (cession, dépassement, évitement).
  U.log(e.log,now,'INFO',string.format('sens lateral: %d / %d%s',e.g.offsetSign,e.g.sideSign,e.g.offsetSign==0 and ' (en attente de mesure, aucun deplacement lateral)' or e.g.signProvisional and ' provisoire (convention d AC, pas encore confirme par la mesure)' or ''),-1)
 end
 if e.settingsPending and now-(e.settingsLogAt or now)>=1 then M.settingsLog(e) end
 if e.configured~=e.profile or e.seed~=e.g.seed or e.configuredRevision~=e.revision then
  M.reset(e,now,true); M.configure(e)
  -- Beta 1.59 : changement du jeu de règles en cours de session (onglet Règles de course ou accueil) noté une fois ;
  -- calculé seulement quand les réglages changent, jamais à chaque image.
  if selected and e.rulesLogged then
   local rules=C.on(selected,'rules') and (C.ruleCategory(e.profile,selected,C.switchKeys) or 'personnalisees') or 'decochees'
   if rules~=e.rulesLogged then e.rulesLogged=rules; U.log(e.log,now,'INFO','regles de course: '..rules..' (changement)',-1) end
  end
 end
 C.effective(e.profile,e.p,e.run); C.distanceDefault(e.profile,e.p,e.g,e.run,e.frame); C.effectiveGlobals(e.g,e.p,e.runtimeG)
 e.run.measureQuiet=e.measureQuiet==true
 if e.returning then
  local settled=true
  for i=1,frame.count do if math.abs(e.states[i].offset-e.states[i].base)>K.offsetEpsilon then settled=false; break end end
  e.returning=not settled
 end
 if frame.started and not e.wasStarted and not frame.replay then
  -- 2.0.6 (passe 28) : e.launchStanding, lancement d'un départ arrêté (feu vert d'AC, extinction des feux de la grille) ;
  -- tour de formation : non, ni le départ lancé qui le suit (lu par src/director.lua, premier freinage du peloton).
  e.startedAt=now; e.launchAt=nil; e.launchStanding=false
  e.lapBase=nil
  for i=1,frame.count do e.states[i].obstacleSlow=0; frame.cars[i].stopped=0 end
  -- With a formation lap, the race only starts at the subsequent green signal.
  if not Formation.begin(e.formation,e,frame,now) then
   if e.profile=='C' then
    startReport(e,frame,now)
    FirstLap.arm(e,frame,now,'depart',K.startT1Care==true and e.run.section_start~=false)
   end
   e.launchStanding=true
  end
 end
 -- Mesure du départ (Beta 1.25) : vitesse moyenne du peloton à la fin de l'attente de départ et freinages du radar
 -- pendant le lancement, pour comparer les départs d'une version à l'autre.
 -- 2.1.0u : attente de départ à 0 s : mesure à 2 s au moins (« 0 km/h après 0 s » au journal du pilote).
 if e.startSpeedLogged==false and frame.started and now-e.startedAt>=math.max(e.run.startDelay,2) then
  e.startSpeedLogged=true
  local sum,n=0,0
  for i=1,frame.count do local a=frame.cars[i]; if a.valid and a.control and not a.player and not a.safetyCar and not a.pit then sum=sum+a.kmh; n=n+1 end end
  -- Relecture 1.52 : pieds tenus en ligne droite (director.lua, e.startHold) notés aussi.
  U.log(e.log,now,'INFO',string.format('depart: peloton a %.0f km/h en moyenne apres %.0f s, %d freinage(s) du radar au lancement, %d lever(s) de pied, %d pied(s) tenu(s) en ligne droite',n>0 and sum/n or 0,math.max(e.run.startDelay,2),e.startRadar or 0,e.startLift or 0,e.startHold or 0),-1)
 end
 -- 2.0.9 (relecture) : départ arrêté seulement, compté depuis le vrai départ (extinction des feux après un tour de
 -- formation) ; niveau du peloton seulement en départ agressif ; style en mots du journal (traduits).
 if e.startDodgeLogged==false and frame.started and e.launchStanding==true and now-math.max(e.startedAt,e.launchAt or -math.huge)>=K.sdMax then
  e.startDodgeLogged=true
  local style=e.run.section_start==false and 'normal' or e.run.startStyle or 'normal'
  local word=style=='aggressive' and 'agressif' or style=='soft' and 'doux' or 'normal'
  local text=string.format('depart: bilan apres %.0f s, %d deboitement(s) (%d fini(s), %d abandonne(s), %d sans place), pied garde %.1f s (cote libre), depart %s',
   K.sdMax,e.stats.startDodge or 0,e.stats.startDodgeEnd or 0,e.stats.startDodgeAbort or 0,e.stats.startDodgeNone or 0,e.stats.rushKeep or 0,word)
  if style=='aggressive' then text=text..string.format(', niveau du peloton %.0f %%',(e.rushTopMax or 0)*100/C.levelFactor(e.run)) end
  U.log(e.log,now,'INFO',text,-1)
 end
 -- Beta 1.59 : même session relancée par AC (départ retombé, même indice) : récapitulatif et place de départ de
 -- l'overlay (et du pont) remis à zéro ; le reste du moteur est remis à zéro au changement de session, comme avant.
 -- 2.0.6 y (passe 23) : aussi quand l'horloge de la session repart, course finie (clockRestart) ; l'horloge d'avant et
 -- celle d'après au journal.
 local back=clockRestart(e,frame,now)
 if not frame.replay then
  local callback=e.callbackSession==frame.session and e.callbackType==frame.type
  e.callbackSession=nil; e.callbackType=nil
  if e.wasStarted and not frame.started or back or callback then
   e.bestLap={cars={},field=0,fieldName='',fieldText=''}
   e.lapBase=nil; e.raceGen=((e.raceGen or 0)+1)%K.counterMax
   HudInfo.restart(e.hud); raceRules(e,frame)
   U.log(e.log,now,'INFO','course relancee: recapitulatif et place de depart remis a zero'..(back and string.format(' (horloge de session revenue de %.0f s a %.0f s)',back,frame.time) or ''),-1)
  end
  e.wasStarted=frame.started
 end
 M.raceProgress(e,frame)
 M.playerPlaces(e,frame,now)
 -- Maintien de ligne au départ : écart à la trajectoire lu dans l'instantané suivant, pendant le départ seulement.
 -- 2.1.0s : aussi pour le déboîtement au départ (src/director.lua startDodge), pendant K.sdMax s.
 -- 2.0.9 (relecture) : déboîtement en départ arrêté seulement (lecture inutile après un départ lancé).
 -- Relever la place de grille, puis la voie de lancement. En rejoignant
 -- une course déjà en marche, aucune file n'a été armée par l'application.
 local launchAge=now-math.max(e.startedAt,e.launchAt or -math.huge)
 local latch=e.run.startLaneHold or K.startFiles and e.run.firstLapCare
 frame.laneWanted=e.profile=='C' and (
  frame.started and e.launchStanding==true and launchAge<K.sdMax
  or latch and (not frame.started or K.startRelatch and (e.incidents.rollCall or e.formation and e.formation.phase=='grid')
   or (e.launchStanding or e.launchAt~=nil) and (
    e.run.startLaneHold and launchAge<e.run.startDelay+math.min(e.run.startRelax,K.startWindowMax)
    or K.startFiles and (e.run.firstLapCare or e.run.realisticPace and e.run.startLaneHold and e.fl.forced and e.fl.kind=='depart lance') and launchAge<K.startFilesMax))) or false
 -- Beta 1.60 : jugement des collisions en service : écart latéral à la piste lu pour toutes les voitures (src/snapshot.lua).
 frame.blameWanted=Blame.active(e)
 -- Informations de l'overlay (Beta 1.25) : à chaque image, même app à l'arrêt ou session finie ; récapitulatif de
 -- course noté une fois au journal.
 local driver=frame.player; if driver==0 and (frame.view or 0)>0 then frame.player=frame.view end; HudInfo.update(e.hud,frame,e,now); frame.player=driver
 -- 2.0.8-test2h24 : bilan chiffré écrit dès la fin de la session (le reste du pas ne tourne plus une fois la course finie).
 if frame.finished and not frame.online and not frame.replay and e.profile=='Q' then Runs.finish(e.runs,e,frame,now) end
 if frame.finished and not frame.online and not frame.replay and e.raceStats.started and not e.raceStats.done then M.statsFlush(e,'arrivee') end
 if e.hud.recapNew then
  e.hud.recapNew=false
  U.log(e.log,now,'INFO','fin de course: '..table.concat(e.hud.recap,' | '),frame.player)
 end
 local reason=not e.g.enabled and 'disabled' or frame.online and 'online' or frame.replay and 'replay' or frame.paused and 'paused'
  or frame.finished and not e.incidents.scFinal and 'finished' or frame.length<=0 and 'spline' or e.panic and 'panic' or not C.any(e.p) and 'nosections' or 'ready'
 -- 2.0.6 (passe 34, qualification du 30 novembre, app activée à 15 h 18 : lignes « rythme » des voitures 16 à 22 et ligne
 -- de la sonde du niveau perdues à la limite du journal, K.logRate lignes par seconde) : app activée ou onglet coché en
 -- cours de session (garde « disabled » ou « nosections », puis « ready », même après une pause entre les deux) : même
 -- réserve qu'au début d'une session ; app elle-même allumée : instant noté (e.enabledAt) pour la ligne du mode de
 -- niveau (AdvancedIA.lua).
 if reason=='disabled' then e.enablePending='disabled' elseif reason=='nosections' and not e.enablePending then e.enablePending='nosections'
 elseif reason=='ready' and e.enablePending then U.logBurst(e.log,now,K.logStartTime,K.logStartLines); if e.enablePending=='disabled' then e.enabledAt=now end; e.enablePending=nil end
 e.guard=reason
 -- Beta 1.57 (CSP 0.3.0-preview212 chez un joueur) : champs de CSP absents de cette version, lus comme absents (valeurs
 -- neutres) ; une ligne à chaque nouvelle liste.
 if frame.fieldsSerial and frame.fieldsSerial~=e.fieldsLogged then
  e.fieldsLogged=frame.fieldsSerial
  if (frame.missingSim or '')~='' or (frame.missingCar or '')~='' then
   U.log(e.log,now,'INFO','champs de CSP absents (version plus ancienne, lus comme absents): session '..(frame.missingSim~='' and frame.missingSim or '-')..' | voitures '..(frame.missingCar~='' and frame.missingCar or '-'),-1)
  end
 end
 -- Beta 1.57 (Ved, Overtake : « en ligne » hors connexion) : genre d'une garde « online » (vraie session en ligne, mode
 -- alt-online d'un script New Modes de CSP, lecture impossible), pour la fenêtre et le journal ; la garde elle-même (et le
 -- pont) ne change pas. Une ligne au début de la suspension ou à un changement de genre ; une suspension du même genre
 -- qui revient, au plus toutes les K.onlineLogGap s.
 if reason=='online' then
  local kind=frame.onlineKind=='alt' and 'alt' or frame.onlineKind=='read' and 'read' or 'online'
  e.guardKind=kind
  if kind~=e.onlineLogKind or not e.onlineWas and now-e.onlineLogAt>=K.onlineLogGap then
   e.onlineLogKind=kind; e.onlineLogAt=now
   U.log(e.log,now,'INFO',kind=='alt' and 'suspension: mode alt-online de CSP (script New Modes, annonce meme hors connexion), aucune commande ; lancer une session hors ligne depuis Content Manager'
    or kind=='read' and 'suspension: lecture de l etat du jeu impossible ('..(frame.readError~='' and frame.readError or 'erreur inconnue')..'), aucune commande'
    or 'suspension: session en ligne, aucune commande',-1)
  end
  e.onlineWas=true
 else e.guardKind=nil; e.onlineWas=false end
 if reason~='ready' then
  Merge.idle(e.merge,e.commands)
  M.skipPasses(e,frame) -- 2.0.8 (relecture t2)
  for i=1,K.maxCars do local cmd=e.commands[i]; cmd.signal=0; cmd.active=false; cmd.stopHold=false; cmd.rulePit=false; cmd.pitHold=false; cmd.penaltyPass=false; cmd.pitCompound=-1; cmd.fuelTarget=-1; cmd.fuelSet=-1; cmd.scPark=false; cmd.scSpeed=K.unlimitedSpeed; cmd.recover=false; cmd.drsBlock=false; cmd.startDelay=-1; cmd.slowCalled=false end
  -- App à l'arrêt : le panneau reprend encore les drapeaux d'AC (leur affichage d'origine est masqué dans CSP).
  e.incidents.playerFlag=false; e.incidents.playerYellow=false; e.incidents.playerWarn=false; e.incidents.playerWarnSlot=0
  -- Pause : valeur des panneaux gardée (l'applicateur n'écrit rien en pause) ; sinon rendue à AC et recalculée dès la
  -- reprise (jamais un quart de seconde rendu à AC à chaque sortie de pause, Beta 1.35).
  if reason~='paused' then e.lights.value=K.flagNone; e.lights.reason=''; e.lights.at=-math.huge end; Panel.native(e.panel,frame,now,e.p,e.profile)
  -- Relecture 1.52 : rappels et avis des stands du joueur vidés (lus par le pont), sauf en pause (aucune annonce
  -- refaite à chaque reprise).
  if reason~='paused' then Incidents.clearPlayerPit(e.incidents) end
  -- 2.0.6 g (relecture) : delta à respecter de la neutralisation effacé aussi (lu par l'overlay et le pont), sauf en
  -- pause ; les cumuls restent (une neutralisation encore en cours à la reprise continue comme avant). Avant : course
  -- finie sous VSC/FCY, app coupée ou onglets décochés : le dernier delta restait affiché à côté du damier.
  if reason~='paused' then e.delta.value=nil; e.delta.kind=''; e.delta.infraction=false end
  -- Aucun onglet coché (hotlap, journée circuit sans commande) : le bip du DRS du joueur reste actif ; app coupée,
  -- panique, pause : aucun bip.
  if reason=='nosections' then drsBeep(e,frame,frame.flag==K.flagCaution and not frame.flagOwned,e.p.drsAssist~=false,e.p.drsBeepVolume or 100) else e.drs.was=false end
  return false
 end
 e.frames=(e.frames+1)%K.counterMax; e.activeCount=0
 -- Beta 1.41 (journée circuit du 3 novembre : voiture de sécurité posée en piste puis renvoyée aux stands) : identifiée
 -- avant la répartition des IA, qui l'écarte dès la première image.
 -- Voiture de sécurité : modèle choisi, présent sur la grille et piloté par l'IA ; garée aux stands dans toutes les
 -- sessions, déployée seulement en course quand les règles la prévoient.
 local model=e.g.safetyCarModel; local safety,matches,preferred,ais=0,0,0,0
 -- Toutes les IA de ce modèle sont mises de côté (grille « Manuel » de Content Manager : adversaires tirés au sort
 -- parmi les candidats) : celle à la livrée de voiture de sécurité (sinon la première, habillée de cette livrée) sert
 -- de voiture de sécurité, les autres restent garées aux stands dans toutes les sessions et ne courent jamais.
 for i=1,frame.count do
  local a=frame.cars[i]
  if a.valid and a.control and not a.player then ais=ais+1 end
  local reserved=model~='' and a.valid and a.control and not a.player and a.id==model
  if reserved then matches=matches+1; if safety==0 then safety=i end; if preferred==0 and a.skinSafety then preferred=i end end
  a.safetyCar=reserved
 end
 if preferred>0 then safety=preferred end
 -- Course monotype (le joueur roule ce modèle, ou toutes les IA) : aucune concurrente retirée ; seule une voiture à la
 -- livrée de voiture de sécurité le devient, sinon aucune (repli FCY).
 local player=frame.player>0 and frame.cars[frame.player] or nil
 -- Modèle par défaut jamais choisi par le pilote (Ferrari 458 Italia Stage 3, Beta 1.19), courant comme IA : porté par
 -- plusieurs voitures, ce sont des concurrentes ; seule une voiture à la livrée de voiture de sécurité le devient.
 local shared=model~='' and matches>=2 and not e.g.safetyCarPicked
 local oneMake=model~='' and (player~=nil and player.id==model or matches>=2 and matches>=ais or shared)
 if oneMake then
  safety=preferred
  for i=1,frame.count do frame.cars[i].safetyCar=i==safety end
 end
 -- Relecture 1.52 : état comparé champ par champ (jamais une chaîne par image).
 if matches~=e.safetyMatches or oneMake~=e.safetyOneMake or safety~=e.safetySlot then
  e.safetyMatches=matches; e.safetySlot=safety; e.safetyAmbiguous=matches>1 and not oneMake; e.safetyOneMake=oneMake
  if oneMake then U.log(e.log,now,'WARN',string.format('voiture de securite: modele %s = modele de la grille (%s), %s',model,shared and string.format('modele par defaut porte par %d voitures',matches) or 'monotype',safety>0 and 'seule la voiture a livree de securite est retiree' or 'aucune voiture retiree (repli FCY)'),-1)
  elseif matches>1 then U.log(e.log,now,'WARN',string.format('voiture de securite: modele %s porte par %d voitures, %s deployee, %d garees',model,matches,preferred>0 and 'celle a livree de securite' or 'la premiere',matches-1),-1) end
 end
 e.incidents.safety=safety
 flood(e,frame,now)
 Traffic.update(e.traffic,frame,e.states,e.run,e.runtimeG,e.profile,now,e.log)
 Traffic.exits(e.traffic,frame,e.run,e.runtimeG,e.profile,now,e.commands,e.log,e.flood.loaded and frame.length>=e.flood.minLength)
 contacts(e,frame,now)
 for i=1,frame.count do
  local a=frame.cars[i]; local state=e.states[i]
  if state.obstacleIdentity~=(a.identity or a.id) then state.obstacleSlow=0; a.stopped=0; state.obstacleIdentity=a.identity or a.id; state.topKmh=0 end
  -- Beta 1.64, lot 1 (duel au virage) : géométrie de chaque modèle, une ligne par modèle et par lancement : essieux et
  -- rétroviseur mesurés, ou repli (longueur par défaut, essieux inconnus après K.duelGeomWait s) sur la règle du nez.
  if a.geomRead and a.valid then geometry(e,a,state,now) end
  -- Beta 1.47 : vitesse maximale vue de chaque voiture (repli relatif du double jaune quand l'allure est inconnue).
  if a.valid and not a.pit and a.kmh<K.topKmhMax and a.kmh>(state.topKmh or 0) then state.topKmh=a.kmh end
  if a.valid and not a.pit and a.kmh<e.run.obstacleSpeedKmh then state.obstacleSlow=math.min(K.stoppedTime+K.dtMax,math.max(state.obstacleSlow,a.stopped)+dt)
  else state.obstacleSlow=0 end
  a.stopped=state.obstacleSlow
  if a.pit and a.splineValid then e.pitSpline=a.spline end
  a.pitDistance=e.pitSpline>=0 and math.abs(U.spline(a.spline-e.pitSpline))*frame.length or math.huge
 end
 -- Incidents dès l'envol du départ : une grille arrêtée n'est pas une zone jaune, un accrochage au premier virage oui.
 local ready=frame.started and not (e.profile=='C' and now-e.startedAt<K.gridGrace)
 e.incidents.playerExcluded=e.penalties.disqualified
 -- Départ arrêté (Beta 1.34) : retenue, plafond d'allure et décalage disponibles, sens latéral mesuré, longueur de piste
 -- connue ; sinon la relance reste un départ lancé (raison au journal).
 e.incidents.gridReady=e.gridCaps==true and e.g.offsetSign~=0 and frame.length>0
 e.incidents.offsetSign=e.g.offsetSign -- 2.0.6 t (passe 17) : côté de la piste d'une voiture arrêtée (double jaune)
 e.incidents.gridWhy=e.gridCaps~=true and 'capacites' or e.g.offsetSign==0 and 'sens lateral non mesure' or frame.length<=0 and 'circuit' or ''
 -- Beta 1.48 : IA disqualifiées (exclues de l'ordre figé au drapeau rouge), jonction des stands (pose de la voiture de
 -- sécurité en piste).
 -- Affinage 1.64 k1 (décision du pilote, 14 novembre) : IA abandonnées (dépannées en course, garées jusqu'à la fin) :
 -- hors course comme une IA disqualifiée pour l'ordre figé, les stands et la grille (table commune, refaite par image).
 local out=e.outRace or {}; e.outRace=out
 for i=1,K.maxCars do out[i]=(e.penalties.ai.dq[i] or e.states[i].retired) and true or nil end
 e.incidents.dq=out; e.incidents.junction=e.merge.spline
 -- Correctif 1.63 : jonction gardée par circuit (src/dangerfile.lua) tant qu'elle n'est pas relevée dans ce lancement.
 if e.merge.spline<0 and (e.danger.junction or -1)>=0 then e.incidents.junction=e.danger.junction
 elseif e.merge.spline>=0 and Dangerfile.junctionSeen(e.danger,e.merge.spline,frame.length) then e.dangerSaveAsk=true end
 -- Beta 1.59 (relecture) : aucun point difficile armé au départ, à une relance ou pendant le premier tour attentif.
 -- 2.0.6 (passe 32) : premier tour attentif coupé : fenêtre de l'apprentissage seul des points de freinage (fl.learn),
 -- la même (premier tour, tour de relance) ; aussi la fenêtre des zones gardées (dangerCap).
 e.incidents.hotspotPause=not frame.started or e.fl.on==true or e.fl.learn==true or e.incidents.restart==true or e.incidents.relaunch==true or e.profile=='C' and now-e.startedAt<K.hotspotStartGrace
 -- Correctif 1.64 : dépannage possible au délai maximal du drapeau rouge (src/incidents.lua). Absent (nil : bancs du
 -- moteur seul, hôte sans capacité) = impossible : jamais la convention « ~=false » de stopCap (sinon chaque banc
 -- attendrait K.redClearWait s au délai maximal).
 e.incidents.teleportCap=e.teleportCap==true
 -- 2.0.8 : pose en piste possible (déplacement de CSP) pour le secours de la sortie après un drapeau rouge ; absent : réveil seul.
 e.incidents.positionCap=e.positionCap==true
 -- Beta 1.64 (lot 5) : course réellement multi-classe (réglage coché et au moins deux classes reconnues) : aucun
 -- dédoublement derrière la voiture de sécurité (src/incidents.lua). Aucune table.
 -- Relecture 164e (A5) : classes de toutes les voitures classées, joueur compris, voiture de sécurité exclue : deux
 -- classes différentes (plus faible et plus forte), ou une classe au-delà de la première reconnue d'après l'allure (le
 -- classement automatique la donne seulement derrière une classe plus rapide) ; avant, l'indice le plus haut des IA
 -- seules (toutes les IA en classe 2 par motif : multi-classe ; joueur seul dans sa classe : non). 2 : multi-classe.
 local lo,hi,auto=math.huge,0,false
 if e.run.multiClass then for i=1,frame.count do local a=frame.cars[i]; local s=e.states[i]; if a.valid and not a.safetyCar and s.classified then local c=s.class or 1; if c<lo then lo=c end; if c>hi then hi=c end; if c>1 and not s.manualClass then auto=true end end end end
 e.incidents.classes=(hi>lo or auto) and 2 or 1
 e.incidents.classStates=e.states -- 2.0.9.1 : classe de chaque voiture (zones dangereuses par classe), référence
 -- 2.0.6 (passe 25) : allure libre de la flotte (par classe) lue pour refuser une zone dangereuse là où les IA sont à fond
 -- (src/incidents.lua M.flatOut) ; références, aucune table.
 e.incidents.flatFleet=e.delta.fleet; e.incidents.flatBins=e.delta.bins; e.incidents.flatClasses=e.run.multiClass==true and K.classMax or 1
 -- 2.0.6 (passe 26) : zones gardées du circuit (leurs étendues plafonnées, jamais apprises, ne sont pas des trous).
 e.incidents.flatZones=e.danger
 Incidents.update(e.incidents,frame,e.run,e.profile,now,dt,ready,e.runtimeG.seed)
 -- Correctif 1.63 : zones dangereuses gardées par circuit (src/dangerfile.lua) : points armés ou relevés repris,
 -- allure de la flotte à cet endroit gardée en repli ; enregistrement demandé à l'hôte (AdvancedIA.lua).
 local dev=e.incidents.dangerEvents
 if dev and #dev>0 and frame.length>0 then
  for k=1,#dev do
   local ev=dev[k]
   local fleet=e.delta.fleet and e.delta.fleet[1]
   local kmh=(fleet and fleet[Delta.bin(ev.spline,e.delta.bins)] or 0)*3.6
   -- 2.0.6 (passe 33, Q3 b) : jamais la vitesse de la flotte à l'armement (zone nouvelle : 0, zone retrouvée : la sienne).
   local birth=kmh
   if K.dangerKmhFromFleet then kmh=0 end
   local bz=Dangerfile.armed(e.danger,ev.spline,frame.length,ev.level,kmh>0 and kmh or nil,e.dangerDate or '')
   -- 2.0.6 (passe 34, suite de la passe 33, Q4 a) : zone née dans la fenêtre d'un départ (nouvelle : premier comptage) :
   -- allure de la flotte à l'armement en repli pendant ce lancement seulement (z.birthKmh, jamais enregistrée).
   if K.dangerBirthFallback and K.dangerKmhFromFleet and bz and bz.count==1 and (bz.kmh or 0)<=0 and e.incidents.hotspotPause==true then
    bz.birth=true; bz.birthKmh=birth>0 and birth or nil; e.dangerBirth=true
   end
   dev[k]=nil
  end
  e.dangerSaveAsk=true
 end
 -- Relecture : zone gardée née au premier tour (allure de la flotte encore inconnue, repli 0) : allure de la flotte
 -- relevée dès qu'elle est connue à cet endroit, une fois, puis enregistrée (le repli sert au premier tour suivant).
 -- 2.0.6 (passe 33, Q3 b ; r1130 : Lesmo 148,5 km/h prise au premier tour, voitures libres à ~185) : vitesse de repli
 -- d'une zone sans vitesse prise aux passages mesurés de voitures libres (s.paceFree, image d'avant ; classe 1 en
 -- multi-classes, comme la flotte d'avant) au point de la zone, hors de la fenêtre du départ : médiane de
 -- K.dangerFillPasses passages, une ligne, enregistrement demandé. Allure apprise de l'étendue inchangée (jamais lue).
 if K.dangerKmhFromFleet then
  if e.danger.n>0 and frame.length>0 then M.dangerFill(e,frame,now,e.incidents.hotspotPause~=true) end
  -- 2.0.6 (passe 34, Q4 a) : zones nées dans ce lancement : repli de naissance pris dès que l'allure de la flotte est
  -- connue à leur point (comme la passe 32, sans enregistrement), oublié à la fin de la fenêtre du départ.
  if e.dangerBirth then
   local open=e.incidents.hotspotPause==true; local fleet=e.delta.fleet and e.delta.fleet[1]
   for k=1,e.danger.n do
    local z=e.danger.zones[k]
    if z.birth then
     if not open then z.birth=nil; z.birthKmh=nil
     elseif (z.birthKmh or 0)<=0 and fleet then local v=(fleet[Delta.bin(z.spline,e.delta.bins)] or 0)*3.6; if v>0 then z.birthKmh=v end end
    end
   end
   if not open then e.dangerBirth=nil end
  end
 elseif e.danger.n>0 and frame.length>0 and e.delta.fleet and e.delta.fleet[1] then
  local fleet=e.delta.fleet[1]
  for k=1,e.danger.n do
   local z=e.danger.zones[k]
   if (z.kmh or 0)<=0 then local v=(fleet[Delta.bin(z.spline,e.delta.bins)] or 0)*3.6; if v>0 then z.kmh=v; e.dangerSaveAsk=true end end
  end
 end
 -- 2.0.6 (passe 25, course du 28 novembre : zone gardée dans la ligne droite des stands, appliquée à chaque tour de chaque
 -- course ; décision du pilote du 28 novembre) : zone gardée là où les IA sont à fond sur toute son étendue
 -- (DK.dangerBefore m avant, K.dangerKeptAfter m après), jugée d'après l'allure de la flotte (une zone par image, à tour de
 -- rôle) : ignorée pour le reste du lancement (z.flat : ni plafond ni incident compté, src/dangerfile.lua), une ligne.
 -- Allure encore inconnue (premier tour) : appliquée comme avant. Le fichier n'est ni réécrit ni changé pour autant.
 -- 2.0.6 (passe 26, course du 29 novembre : jamais ignorée en jeu, l'étendue plafonnée n'étant jamais apprise) : étendues
 -- des zones gardées jugées sur les endroits connus autour et l'allure gardée au point de la zone (src/incidents.lua).
 if e.danger.n>0 and frame.length>0 then
  local k=(e.dangerFlatNext or 0)%e.danger.n+1; e.dangerFlatNext=k
  local z=e.danger.zones[k]; local DK=Incidents.DK
  if not z.flat and Incidents.flatOut(e.delta.fleet,e.incidents.flatClasses,e.delta.bins,z.spline,frame.length,DK.dangerBefore,K.dangerKeptAfter,e.danger) then
   z.flat=true
   U.log(e.log,now,'INFO',string.format('zone dangereuse gardee ignoree: %.0f m, IA a fond a cet endroit (ni virage ni freinage de %.0f m avant a %.0f m apres)',z.spline*frame.length,DK.dangerBefore,K.dangerKeptAfter),-1)
  end
 end
 -- Beta 1.47 : relance lancée (drapeau vert derrière la voiture de sécurité, fin du tour de relance) : premier tour
 -- attentif de nouveau.
 if (e.incidents.restartSerial or 0)~=e.fl.restartSerial then e.fl.restartSerial=e.incidents.restartSerial or 0; FirstLap.arm(e,frame,now,'relance') end
 -- Allure de référence de la flotte (temps delta), quelques endroits par image ; Beta 1.41 : nombre d'endroits selon la
 -- longueur de la piste (changé : allure apprise de chaque voiture oubliée, ses rythmes relatifs gardés).
 if Delta.size(e.delta,frame.length) then
  local n=e.delta.bins
  for i=1,K.maxCars do
   local s=e.states[i]
   for j=#s.pace,n+1,-1 do s.pace[j]=nil end
   for j=1,n do s.pace[j]=0 end
   s.paceCount=0; s.paceMean=0; s.freePace=0
   -- Beta 1.61 (tranche B) : l'a priori gardé avait l'ancien nombre d'endroits (relu par src/pacemap.lua).
   s.prior=nil; s.priorMap=nil; s.priorMean=nil; s.priorRatio=nil; s.priorN=0
  end
 end
 Delta.refresh(e.delta,frame,e.states,e.run.multiClass==true)
 slowCars(e,frame,now,dt)
 -- Beta 1.31 : contexte d'un tête-à-queue d'IA (ce que l'app lui commandait juste avant) et vrais dépassements (deux
 -- voitures à moins de K.realPassGap m qui échangent leur place), avec ou sans manœuvre de l'app, et IA passées devant
 -- le joueur : ce que l'app change se mesure en jeu.
 local stats=e.stats
 for i=1,frame.count do
  local a=frame.cars[i]; local s=e.states[i]; local c=e.incidents.cars[i]
  if c.incident and c.since==now and not a.player and c.spun then
   local cmd=e.commands[i]
   U.log(e.log,now,'INFO',string.format('tete-a-queue, contexte: %s | etat %s depuis %.1f s, derniere manoeuvre %s, decalage %+.2f, prudence %.2f (base %.2f), agressivite %.2f (base %.2f), niveau %.2f, aspiration %s, frein app %.2f, limite %s, inattention %s, etat precedent %s (%s)',
    a.name,s.state,now-s.since,U.finite(s.maneuverAt) and string.format('il y a %.1f s',now-s.maneuverAt) or 'aucune',cmd.offset or 0,cmd.caution or 0,s.baseCaution or 0,cmd.aggression or 0,s.baseAggression or 0,cmd.level or 0,
    (s.slipTime or 0)>K.slipTime and 'oui' or 'non',s.appBrake or 0,
    -- Beta 1.54 : limite de vitesse de l'app (espacement, drapeau jaune), perte de concentration et état quitté juste avant.
    math.min(cmd.speedLimit or K.unlimitedSpeed,cmd.yellowLimit or K.unlimitedSpeed)<K.unlimitedSpeed and string.format('%.0f km/h',math.min(cmd.speedLimit or K.unlimitedSpeed,cmd.yellowLimit or K.unlimitedSpeed)) or 'aucune',
    (s.lapseUntil or 0)>now and 'oui' or 'non',s.prevState or 'aucun',s.prevReason or 'aucune'),i)
   -- Beta 1.60 : humeur de l'IA au moment du tête-à-queue (src/mood.lua), seulement avec les personnalités dynamiques.
   local mood=e.run and e.run.dynamicPersona and e.mood and e.mood.cars and e.mood.cars[i]
   if mood then U.log(e.log,now,'INFO',string.format('tete-a-queue, humeur: %s | stress %.0f %%, fatigue %.0f %%',a.name,(mood.stress or 0)*100,(mood.fatigue or 0)*100),i) end
   -- 2.1.0 (décision du pilote du 16 décembre) : règle qui tenait le décalage (src/director.lua M.offsetNote).
   local why,ago=Director.offsetNote(s,now)
   U.log(e.log,now,'INFO',ago and string.format('tete-a-queue, decalage: %s %+.2f (%s, il y a %.1f s)',a.name,cmd.offset or 0,why,ago) or string.format('tete-a-queue, decalage: %s %+.2f (%s)',a.name,cmd.offset or 0,why),i)
  end
  if a.valid and not a.player and not a.pit and not a.teleport then
   local row=e.perception.rows[i]
   -- 2.0.8 (relecture) : voiture déplacée d'un coup (course relancée, grille, dépannage) : jamais un vrai dépassement.
   if s.frontWas>0 and frame.cars[s.frontWas] and frame.cars[s.frontWas].teleport then s.frontWas=0 end
   if s.frontWas>0 then
    -- Position relative directe (abscisse sur la piste), sans parcourir les voisins à chaque image.
    local other=frame.cars[s.frontWas]
    local ahead=other and other.valid and other.splineValid and a.splineValid and U.spline(other.spline-a.spline)*frame.length or nil
    -- 2.0.8 (décision du pilote du 6 décembre, relecture C) : compté seulement une fois dégagé d'une demi-longueur de
    -- chaque voiture (avant : dès que les nez s'inversaient, et chaque échange de nez d'un côte à côte comptait, dans les
    -- deux sens).
    if ahead and ahead<=-((a.length or K.length)+(other.length or K.length))*0.5 and -ahead<=K.realPassGap and not other.pit then
     if other.player then stats.passedPlayer=(stats.passedPlayer or 0)+1
     else
      stats.realPass=(stats.realPass or 0)+1
      -- 2.0.8 (replays de Spa du 5 décembre : 0 compté, même pour l'attaque réussie, commencée à 25-30 m et menée plus de
      -- 20 s) : compté pendant la tentative sur cette cible ou dans les K.realPassWindow s après sa fin (avant : seulement
      -- dans les K.realPassWindow s après son début).
      if s.lastPassTarget==s.frontWas and (now-s.lastPassAt<K.realPassWindow or Director.passStates[s.state] or now-(s.lastPassEndAt or -math.huge)<K.realPassWindow) then
       -- 2.0.8 (relecture) : au plus une fois par tentative (nez à nez répétés dans un long côte à côte : avant, chaque
       -- échange de nez était crédité à l'app).
       if s.passCredited~=s.lastPassAt then s.passCredited=s.lastPassAt; stats.realPassApp=(stats.realPassApp or 0)+1 end
      end
     end
     s.frontWas=0
    elseif not ahead or math.abs(ahead)>K.realPassGap*2 then s.frontWas=0 end
   end
   local front=row.front>0 and row.neighbors[row.front] or nil
   if front and front.gap<=K.realPassGap then
    -- Voisins relevés par intermittence : la voiture n'est retenue que si elle est encore devant (position directe).
    local o=frame.cars[front.index]
    -- 2.0.8 (décision du pilote du 6 décembre) : retenue seulement nettement devant (demi-longueur de chaque voiture).
    if o and o.splineValid and a.splineValid and U.spline(o.spline-a.spline)*frame.length>((a.length or K.length)+(o.length or K.length))*0.5 then s.frontWas=front.index end
   end
  else s.frontWas=0 end
 end
 local player=frame.player>0 and frame.cars[frame.player] or nil
 if player then
  local learned=Flash.sampleLearn(e.flash,player,now)
  if learned~=nil then e.g.flashField=learned; e.settingsChanged=true end
  local state=e.states[frame.player]
  if now>=state.nextPerception then Perception.refresh(e.perception,frame.cars,frame.count,frame.player,frame.length,e.frames); state.nextPerception=now+K.perceptionPeriod end
  local row=e.perception.rows[frame.player]
  state.state='DRIVE'
  if not (e.incidents.neutral or e.incidents.red or e.incidents.playerZone) then Director.pace(state,player,row,dt,e.run,nil,e.delta.bins) end
 end
 -- Une voiture par appel protégé, ou toutes en un seul (cache JIT agrandi : le compilateur trace alors Director.step) ;
 -- une erreur isole la voiture fautive et le pilotage reprend à la suivante, dans le même ordre.
 -- Beta 1.42 : facteurs des modules (niveau, accélérateur) remis au neutre avant le pilotage ; avancement de la course.
 for i=1,frame.count do local cmd=e.commands[i]; cmd.levelScale=1; cmd.throttleLimit=1 end
 raceInfo(e,frame)
 FirstLap.update(e,frame,now,dt)
 FirstLap.sessionLearn(e,frame,dt) -- 2.0.8 (décision du pilote du 6 décembre, B1) : points de freinage appris toute la course
 -- 2.0.6 (passe 33, qualifications du 30 novembre : « tour de chauffe (niveau -12 %) » puis 95 à 102 % affichés) : essais
 -- et qualifications : niveau affiché après la baisse du tour de chauffe ou de refroidissement (src/quali.lua) ; avant,
 -- lu juste après la remise au neutre des facteurs (toujours sans elle). Autres profils : comme avant.
 local namesLate=K.qualiOutYield and (e.profile=='P' or e.profile=='Q')
 if not namesLate then names(e,frame,now) end
 Quali.update(e.quali,e,frame,now,dt)
 if namesLate then names(e,frame,now) end
 -- Beta 1.60 : avant le pilotage. Départ de la course (tour de formation, départ lancé), humeur des IA, conscience de
 -- l'arrière : champs par voiture lus par src/director.lua (champ absent : neutre).
 -- Tranche E : 'roll' au drapeau vert du départ lancé (ou grille annulée) : protections du départ rejouées, journal
 -- du départ, premier virage attentif imposé.
 if Formation.step(e.formation,e,frame,now,dt)=='roll' then e.launchAt=now; Director.relatchLanes(e,frame,now); startReport(e,frame,now); FirstLap.arm(e,frame,now,'depart lance',true); M.raceLapBase(e,frame) end
 M.crews.update(e,frame,now,dt)
 Mood.update(e.mood,e,frame,now,dt)
 Rear.update(e.rear,e,frame,now,dt)
 -- Beta 1.61 : avant le pilotage. Météo en direct (s.wxWet), tirages du départ et file du tour de formation
 -- (s.formOffset) : champs par voiture lus par src/director.lua (champ absent : neutre). e.passDone : voiture qui
 -- vient de réussir un dépassement dans cette image (posé par le directeur, lu par ZoneLearn.step).
 e.passDone=nil
 Wx.update(e.wx,e,frame,now,dt)
 Antics.draw(e.antics,e,frame,now)
 Antics.weave(e.antics,e,frame,now,dt)
 local first=1
 while first<=frame.count do
  local last=e.batchCars and frame.count or first
  local ok,err=pcall(drive,e,first,last,dt,now)
  if ok then first=last+1
  else
   local i=carAt; first=i+1; Director.clockState=nil
   local s=e.states[i]
   e.errors=math.min(K.counterMax,e.errors+1); s.errorCount=math.min(K.carErrorMax,s.errorCount+1); s.errorUntil=now+K.carErrorTime; s.excluded=s.errorCount>=K.carErrorMax
   if Director.passStates[s.state] then s.lastPassEndAt=now end -- 2.0.8 (relecture) : tentative coupée, fin datée
   s.state='IDLE'; s.velocity=0; s.filtered=s.offset
   local row=e.perception.rows[i]; pcall(Perception.occupancy,frame.cars,frame.count,i,e.runtimeG,row)
   local reset=(s.offset>0 and not row.left) or (s.offset<0 and not row.right) or s.offset==0
   if reset then s.offset=0; s.filtered=0 end
   local cmd=e.commands[i]; local car=frame.cars[i]
   cmd.active=true; cmd.offset=s.offset; cmd.level=car.baseLevel or car.aiLevel; cmd.aggression=car.baseAggression or car.aiAggression; cmd.caution=K.defaultCaution; cmd.brake=0; cmd.brakeHard=nil; cmd.brakeLead=nil; cmd.brakeGive=nil; cmd.speedLimit=K.unlimitedSpeed; cmd.yellowLimit=K.unlimitedSpeed
   cmd.towPush=0 -- 2.0.8 (relecture) : jamais de poussée de l'aspiration sur une voiture en erreur
   U.log(e.log,now,'ERROR',tostring(err):sub(1,256),i)
  end
 end
 for i=frame.count+1,K.maxCars do e.commands[i].active=false; e.states[i].state='IDLE' end
 for i=1,K.maxCars do local c=e.incidents.cars[i]; e.commands[i].stopHold=i<=frame.count and c.holding; e.commands[i].crawlKmh=i<=frame.count and c.crawl and K.slowRejoinCrawlKmh or K.unlimitedSpeed; e.commands[i].edgeOffset=i<=frame.count and c.edge and c.edgeSide*K.edgeShare or nil end
 M.bestLaps(e,frame,now,dt) -- 2.0.6 (passe 34) : meilleurs tours réels des IA, après le pilotage de l'image (par M : limite des 60 upvalues de LuaJIT)
 -- Erreurs de pilotage des IA (blocage des roues, patinage) : décision, journal ; écriture par l'applicateur.
 local slips=Mistakes.update(e.mistakes,e,frame,e.run,e.profile,now)
 if slips then
  for _,i in ipairs(slips) do
   local cmd=e.commands[i]
   U.log(e.log,now,'INFO',string.format('erreur de pilotage: %s (%.1f s, %s), %s',cmd.mistakeKind=='brake' and 'blocage des roues au freinage' or 'patinage en sortie de virage',cmd.mistakeTime,cmd.mistakeCause,frame.cars[i].name),i)
  end
 end
 Incidents.player(e.incidents,frame,e.run,now)
 Incidents.warn(e.incidents,frame,e.run,e.states)
 -- Temps delta du joueur (neutralisation, drapeau rouge, double drapeau jaune) ; file derrière la voiture de sécurité.
 local queued=false
 if player then local row=e.perception.rows[frame.player]; queued=row.front>0 and row.neighbors[row.front].gap<K.scQueueGap end
 Delta.update(e.delta,frame,e.run,e.incidents,e.states,now,dt,queued)
 -- Bips du temps delta : de plus en plus rapprochés près de zéro, très rapides en négatif.
 local dv=e.delta.value; local beep=e.deltaBeep; local interval=nil
 if dv and e.run.deltaBeeps then
  interval=dv<0 and K.deltaBeepNegative or dv<K.deltaBeepNear and K.deltaBeepFast or dv<K.deltaBeepMid and K.deltaBeepMedium or dv<K.deltaBeepFar and K.deltaBeepSlow or nil
 end
 if not interval then beep.nextAt=now
 elseif now>=beep.nextAt then beep.beepId=beep.beepId%K.counterMax+1; beep.volume=e.run.drsBeepVolume/100; beep.nextAt=now+interval
 elseif beep.nextAt>now+interval then beep.nextAt=now+interval end
 -- DRS (règles de course, comme la direction de course en F1) : coupé pour toutes les voitures sous la pluie, sous
 -- drapeau (neutralisation, drapeau rouge, zone jaune de la voiture) et, en course, pendant les premiers tours du leader
 -- après le départ, une voiture de sécurité ou un drapeau rouge (jamais après une VSC ou une FCY). Jamais en journée
 -- circuit.
 local dr=e.drsRule
 local rules=e.run.rulesDrs and not C.solo(e.profile)
 -- Tours mesurés par l'app (déplacement réel sur la piste, sauts écartés) depuis le départ et depuis chaque reprise :
 -- le compteur de tours du jeu n'est pas utilisé (grille avant la ligne de départ). App chargée en pleine course déjà
 -- lancée : pas d'attente.
 local restart=false
 local inc=e.incidents
 if inc.red or inc.neutral and (inc.neutralMode=='sc' or inc.relaunch) then dr.restart=true
 elseif dr.restart and not inc.neutral then dr.restart=false; restart=true end
 if frame.started and not dr.started or restart then
  local late=not restart and not dr.seen and frame.time>=K.drsLateLoad
  for i=1,K.maxCars do dr.travel[i]=late and K.drsLapsMax or 0; dr.last[i]=-1 end
 end
 dr.started=frame.started; dr.seen=true
 local leader=0
 for i=1,frame.count do
  local a=frame.cars[i]
  if frame.started and a.valid and a.splineValid and not a.pit then
   local last=dr.last[i] or -1
   if last>=0 then local ds=U.spline(a.spline-last); if ds>=0 and ds*frame.length<=K.deltaJump then dr.travel[i]=(dr.travel[i] or 0)+ds end end
   dr.last[i]=a.spline
   if (dr.travel[i] or 0)>leader then leader=dr.travel[i] end
  else dr.last[i]=-1 end
 end
 dr.leader=leader
 local laps=e.profile=='C' and math.max(0,math.ceil(e.run.rulesDrsLaps-leader-1e-9)) or 0
 local drsReason=not rules and '' or e.weather.wet and 'wet' or (e.incidents.neutral or e.incidents.red) and 'flag' or laps>0 and 'laps' or ''
 local timing=M.power.update(e,frame,now,restart)
 for i=1,frame.count do
  local a=frame.cars[i]
  -- Drapeau jaune de la voiture : zone de l'app, ou drapeau jaune natif d'AC montré au joueur.
  local own=rules and (a.player and (e.incidents.playerZone or frame.flag==K.flagCaution and not frame.flagOwned) or not a.player and e.states[i].yellow)
  local cmd=e.commands[i]
  cmd.drsBlock=rules and a.valid and a.drsPresent and (drsReason~='' or own or timing and timing.cars[i].block) or false
  -- DRS des IA : ouvert quand il est disponible (coupé par les règles, il ne l'est jamais), en ligne droite et hors
  -- freinage ; refermé au freinage. Ouvertures comptées (toutes, et celles demandées par l'app).
  local s=e.states[i]; local want=nil
  if not a.player and a.valid and a.control and a.drsPresent then
   if a.drsActive and not s.drsWas then e.stats.drsOpen=(e.stats.drsOpen or 0)+1 end
   s.drsWas=a.drsActive
   if e.run.aiDrs and not cmd.drsBlock then
    if a.drsActive then if a.brake>=K.drsAiBrake then want=false end
    elseif a.drsAvailable and a.brake<K.drsAiBrake and (a.cornerYaw or a.corner or 1)>=K.drsAiCorner and a.kmh>=K.drsAiKmh then want=true end
   end
   if want and not s.drsAsked then s.drsAsked=true; e.stats.drsAsk=(e.stats.drsAsk or 0)+1 end
   if not a.drsAvailable then s.drsAsked=false end
  end
  cmd.drsWant=want

  if e.run.series=='F1' and e.run.overtakeMode then M.power.deploy(e,a,s,cmd,timing and timing.cars[i],drsReason~='' or own) end
  -- 2.1.0 (règles F1 2026, décision du pilote du 16 décembre : « IA seulement ») : aéro active pour tous, à chaque tour,
  -- dans toutes les lignes droites. Voiture à DRS classique (zones du circuit, RSS 2026) : hors de la zone où AC le rend
  -- disponible, mode ligne droite simulé par la densité de l'air (moins de traînée et d'appui, src/applier.lua) après
  -- K.aeroHold s pied au plancher, volant droit ; rendu au lever, au freinage, en virage. Voiture à aéro active (script de
  -- la voiture, DRS sans zones) : ouverte par elle (drsActive ou drsAvailable), rien de plus. Jamais sous la pluie, sous
  -- drapeau ni dans la zone jaune de la voiture ; jamais le joueur.
  M.aeroStep(e,frame,a,cmd,s,i,now)
  if s then M.bumpStep(e,frame,a,cmd,s,i,now,dt) end
 end
 e.incidents.drsReason=drsReason=='' and rules and player and e.incidents.playerZone and 'flag' or drsReason
 e.incidents.drsLapsLeft=laps
 if dr.reason=='laps' and drsReason=='' then
  U.log(e.log,now,'INFO',string.format('DRS autorise: %.2f tour(s) mesure(s) du leader (compteur du jeu : %d)',leader,frame.leaderLaps),-1)
 end
 dr.reason=drsReason
 if player and player.drsPresent and e.run.drsAssist and rules and e.profile=='C' and drsReason~=dr.announced and not Panel.drsLap(e.profile,frame,player) then
  if drsReason=='laps' or drsReason=='flag' then dr.announced=drsReason end -- 2.2.0 (consigne du pilote) : ni message de DRS sur la grille ni au premier tour ; retenu, pour l'annonce d'ouverture
 elseif player and player.drsPresent and e.run.drsAssist and rules and e.profile=='C' and drsReason~=dr.announced then
  local kind=drsReason=='laps' and 'drsLaps' or drsReason=='wet' and 'drsWet' or drsReason=='' and dr.announced~=nil and 'drsOn' or nil
  if kind then Incidents.message(e.incidents,kind,laps) end
  -- Annonce retenue seulement si le message a été affiché (un drapeau vert de la même image l'emporte) ; sinon retentée.
  local t=e.incidents
  if not kind or t.messageKind==kind and t.messageFrame==t.frameId then dr.announced=drsReason end
 end
 -- Beta 1.32 : véhicule lent devant le joueur (drapeau blanc), dégâts du joueur (drapeau noir à disque orange), valeur
 -- des panneaux lumineux du circuit ; place à rendre (avertissement).
 local l=e.lights
 local penaltyType=frame.player>0 and (frame.cars[frame.player].penaltyType or 0) or 0
 l.playerDisqualified=e.penalties.disqualified==true or penaltyType==K.penaltyBlackFlag
 l.playerPenalty=penaltyType>0
 if Lights.update(l,e.incidents,frame,e.run,e.profile,e.delta,e.states,e.run.multiClass==true,now) then
  U.log(e.log,now,'INFO',string.format('voiture du joueur endommagee: suspension %.2f, moteur %.0f, boite %.2f, carrosserie %.0f km/h, pneu eclate %s',
   frame.playerSuspension,frame.playerEngine,frame.playerGearbox,frame.playerBody,frame.playerBlown and 'oui' or 'non'),frame.player)
 end
 -- Une ligne par véhicule lent, pas plus d'une toutes les K.slowLogGap s (journée circuit chargée).
 if l.slowSlot>0 and l.slowSlot~=e.slowLogged and (e.slowLogged==0 or now-(e.slowLoggedAt or -math.huge)>=K.slowLogGap) then
  e.slowLoggedAt=now
  U.log(e.log,now,'INFO',string.format('vehicule lent devant le joueur: %s a %.0f km/h, %.0f m devant',frame.cars[l.slowSlot].name,l.slowKmh,l.slowGap),l.slowSlot)
 end
 e.slowLogged=l.slowSlot
 -- Pénalités du joueur sous drapeau jaune : journal, message à l'écran et ligne du panneau ; écriture par l'applicateur.
 Penalties.resume(e.penalties,frame)
 local penalty=Penalties.update(e.penalties,frame,e.run,e.profile,e.incidents,now,dt,e.delta)
 -- 2.0.4 (Racer63) : dépassement sous drapeau à rendre : une ligne par dépassement (voiture, vitesses, délai).
 local waitNew=e.penalties.waitNew; e.penalties.waitNew=nil
 if waitNew and frame.player>0 and frame.cars[waitNew] then
  local b=frame.cars[waitNew]; local due=e.penalties.waiting[waitNew] or now
  U.log(e.log,now,'INFO',string.format('place a rendre: le joueur a double %s sous drapeau jaune (%s), %.0f s pour la rendre (%.0f km/h, elle %.0f km/h)',b.name,
   e.penalties.waitLocal and (e.incidents.playerZoneDouble and 'double jaune' or 'jaune simple') or 'debut du drapeau',math.max(0,due-now),frame.cars[frame.player].kmh or 0,b.kmh or 0),frame.player)
 end
 e.panel.passed=e.penalties.passedUnder
 Panel.infractions(e.panel,e.penalties.count,e.run.penaltyDisqualify)
 if penalty then
  local seconds=e.penalties.seconds
  local t=e.penalties; local detail
  if penalty=='delta' then detail=string.format('delta negatif (%s, %.2f s au mini-secteur)',t.deltaKind,t.deltaValue)
  elseif penalty=='pass' then detail=string.format('depassement sous drapeau jaune (%s)',t.passed>0 and frame.cars[t.passed].name or '?')
  elseif penalty=='red' then detail='pas dans la voie des stands a la reprise apres drapeau rouge'
  elseif penalty=='jump' then detail='faux depart (depart arrete)'
  else detail='arret obligatoire non effectue dans la fenetre' end
  if t.kind=='dq' then
   U.log(e.log,now,'WARN',string.format('disqualification du joueur: drapeau noir apres %d infractions, derniere : %s',t.count,detail),frame.player)
   if e.run.yellowMessage then Incidents.message(e.incidents,'penaltyDq',t.count) end; Panel.notice(e.panel,'dq',t.count,now)
   -- Beta 1.32 : disqualifié, l'avertissement n'a plus lieu d'être.
   e.panel.warnPending=false; e.panel.warnUntil=-math.huge
  else
   U.log(e.log,now,'WARN',string.format('penalite du joueur: %s, coupure des gaz %.0f s (infraction %d / %d)',detail,seconds,t.count,e.run.penaltyDisqualify),frame.player)
   if e.run.yellowMessage then Incidents.message(e.incidents,penaltyMessages[penalty],seconds) end
   Panel.notice(e.panel,penalty,seconds,now)
   -- Beta 1.32 : dernière infraction tolérée, la suivante disqualifie : avertissement (drapeau noir et blanc).
   -- Beta 1.59.1 : en course seulement (pas de drapeau noir en essais ni en qualifications).
   if e.profile=='C' then
   if t.count>=e.run.penaltyDisqualify then Panel.warn(e.panel); U.log(e.log,now,'INFO','avertissement du joueur: prochaine infraction, disqualification',frame.player) end
   end
  end
 end
 -- Sanctions des IA sous drapeau jaune : journal, message à l'écran pour une disqualification.
 local sanctioned=Penalties.ai(e.penalties,frame,e.run,e.profile,e.incidents,e.states,e.perception.rows,now)
 if sanctioned then
  local ai=e.penalties.ai
  for _,i in ipairs(sanctioned) do
   local other=frame.cars[ai.passed[i]]
   Sanctions.mark(e.sanctions,i,'flag')
   -- 2.0.6 w (passe 21, course du 26 novembre : « sous drapeau jaune » écrit sous drapeau rouge) : drapeau du moment.
   local red=e.incidents.red
   if ai.dq[i] then
    e.states[i].disqualified=true
    if red then U.log(e.log,now,'WARN',string.format('IA disqualifiee: %s, %d depassements sous drapeau (dernier sous drapeau rouge : %s)',frame.cars[i].name,ai.count[i],other.name),i)
    else U.log(e.log,now,'WARN',string.format('IA disqualifiee: %s, %d depassements sous drapeau jaune (dernier : %s)',frame.cars[i].name,ai.count[i],other.name),i) end
    if e.run.yellowMessage then Incidents.message(e.incidents,'aiDq',0,0,frame.cars[i].name) end
   else
    U.log(e.log,now,'WARN',string.format('sanction IA: %s a double %s sous drapeau %s (infraction %d / %d), pied leve %.0f s',frame.cars[i].name,other.name,red and 'rouge' or 'jaune',ai.count[i],e.run.penaltyDisqualify,e.run.penaltySeconds),i)
   end
  end
 end
 -- Beta 1.60 : voiture de sécurité doublée par une IA (src/incidents.lua) : même sanction, même ligne de journal.
 -- 2.0.6 w (passe 21) : seulement quand la place n'a pas été rendue dans le délai (src/incidents.lua).
 -- 2.1.0 (décision du pilote du 15 décembre, Nürburgring) : coupure de la file à la rentrée de la voiture de sécurité :
 -- vitesse de la voiture coupée, limite de l'app, cible de la neutralisation, état, vitesse de la voiture devant.
 local qc=e.incidents.queueCut
 if qc then
  e.incidents.queueCut=nil
  local a=frame.cars[qc.cut]; local b=frame.cars[qc.front]; local cmd=e.commands[qc.cut]; local st=e.states[qc.cut]
  if a and b and cmd and st then
   local ok,target=pcall(Incidents.cap,e.incidents,frame,qc.cut,e.run,e.delta,e.states,st.persona and st.persona.deltaMargin or 0)
   local function kmh(v) return v and v<K.unlimitedSpeed and string.format('%.0f km/h',v) or 'aucune' end
   U.log(e.log,now,'INFO',string.format('voiture de securite: coupure, %s a %.0f km/h (limite de l app %s, cible de la neutralisation %s, etat %s), %s devant a %.0f km/h',
    a.name,a.kmh or 0,kmh(math.min(cmd.speedLimit or K.unlimitedSpeed,cmd.yellowLimit or K.unlimitedSpeed)),ok and kmh(target) or '?',tostring(st.state or '?'),b.name,b.kmh or 0),qc.cut)
  end
 end
 local passes=e.incidents.scPasses
 if passes and #passes>0 then
  for k=1,#passes do
   local i=passes[k]; local a=frame.cars[i]; local sc=frame.cars[e.incidents.safety]
   if sc and a.valid and a.control and not a.player and Penalties.scPassed(e.penalties,i,e.incidents.safety,a,e.run,e.profile,now) then
    local ai=e.penalties.ai; Sanctions.mark(e.sanctions,i,'flag')
    if ai.dq[i] then
     e.states[i].disqualified=true
     U.log(e.log,now,'WARN',string.format('IA disqualifiee: %s, %d depassements sous drapeau jaune (dernier : %s)',a.name,ai.count[i],sc.name),i)
     if e.run.yellowMessage then Incidents.message(e.incidents,'aiDq',0,0,a.name) end
    else
     U.log(e.log,now,'WARN',string.format('sanction IA: %s a double %s sous drapeau jaune (infraction %d / %d), pied leve %.0f s',a.name,sc.name,ai.count[i],e.run.penaltyDisqualify,e.run.penaltySeconds),i)
    end
   end
  end
  for k=#passes,1,-1 do passes[k]=nil end
 end
 -- Beta 1.50 : place rendue après un dépassement interdit sous neutralisation ou au tour de relance.
 local notes=e.penalties.ai.notes
 if notes and #notes>0 then
  for k=1,#notes do
   local n=notes[k]; local a,b=frame.cars[n.i],frame.cars[n.j]
   if n.kind=='owe' then U.log(e.log,now,'WARN',string.format('sanction IA: %s rend la place a %s (au plus %.0f s)',a.name,b.name,K.aiGiveBackMax),n.i)
   elseif n.kind=='given' then U.log(e.log,now,'INFO',string.format('place rendue IA: %s a %s (neutralisation)',a.name,b.name),n.i)
   else U.log(e.log,now,'INFO',string.format('place a rendre IA: %s a %s, abandonnee (%s)',a.name,b.name,n.why or ''),n.i) end
  end
  for k=#notes,1,-1 do notes[k]=nil end
 end
 -- Bip du DRS : jamais sous drapeau (le DRS y est interdit) ; il retentit à la fin du drapeau si la zone est encore active.
 local flagged=e.incidents.red or e.incidents.neutral or e.incidents.playerZone or frame.flag==K.flagCaution and not frame.flagOwned
 drsBeep(e,frame,flagged or (e.incidents.drsReason or '')~='',e.run.drsAssist,e.run.drsBeepVolume)
 if player and e.p.section_flash and (e.g.flashField~='' or e.run.hornEnabled) then
  local signal=player[e.g.flashField]==true or e.run.hornEnabled and player.hornActive
  if Flash.step(e.flash,signal,now) then
   local reacted=Flash.dispatch(e.flash,frame.cars,frame.count,frame.player,e.perception,e.states,e.run,e.runtimeG,e.profile,now)
   -- Beta 1.29 : chaque appel du joueur au journal (IA visées, la plus proche, appel vu et compris).
   local f=e.flash
   U.log(e.log,now,'INFO',f.ranked>0 and string.format('appel de phares du joueur: %d IA visee(s) a moins de %.0f m, la plus proche a %.0f m (%+.0f km/h), vu par %d, compris par %d',f.ranked,e.run.flashRange,f.nearestGap,f.nearestSa,reacted,f.heard)
    or string.format('appel de phares du joueur: aucune IA visee devant a moins de %.0f m',e.run.flashRange),frame.player)
  end
 end
 -- 2.2.0 : bords de la ligne des IA du circuit (src/snapshot.lua, M.sideCheck), une ligne par circuit et par constat.
 local sideCheck=frame.sideCheck or ''
 if sideCheck~='' then
  if e.sideLogged~=sideCheck or e.sideTrack~=frame.track or e.sideLayout~=frame.layout then -- aucun texte refait à chaque image
   e.sideLogged=sideCheck; e.sideTrack=frame.track; e.sideLayout=frame.layout
   U.log(e.log,now,'WARN',sideCheck=='default' and string.format('ligne des IA du circuit: bords a %.1f m de chaque cote sur %.0f %% du tour (fichier sans bords), decalages des IA tres limites',K.sideDefaultWidth,100*(frame.sideShare or 0))
    or string.format('ligne des IA du circuit: bords tres larges (%.0f m de bord a bord en mediane), les IA peuvent se decaler hors de la piste',frame.sideTotal or 0),-1)
  end
 end
 -- Classes recognised after the drive step, as in 2.1.0 (the director reads the previous frame's classes).
 -- 2.2.0 (cas Tastakrad) : meilleur tour utilisé pour classer hors course seulement (src/classes.lua).
 e.classes.lapLength=frame.length; e.classes.lapUse=e.profile~='C'
 if e.run.multiClass and Classes.update(e.classes,frame.cars,e.states,frame.count,e.run,now,frame.roster) then
  -- 2.0.4 : une ligne à chaque changement de la carte des classes reconnues (motifs ou allure).
  local sig,text=Classes.summary(frame.cars,e.states,frame.count)
  if sig and sig~=e.classes.logged then e.classes.logged=sig; U.log(e.log,now,'INFO','classes reconnues: '..text,-1) end
 end
 Classes.balance(e.classes,frame.cars,e.states,frame.count,e.run,now)
 e.weather.log=e.log -- 2.1.0 : journal de la météo (pneus secs gardés en fin de course)
 Weather.step(e.weather,frame,e.commands,e.run,now,e.states,e.runtimeG.seed)
 M.waterProbe(e,frame,now) -- 2.1.0 : sonde de l'eau sous les roues (par M : limite des 60 upvalues)
 -- 2.0.8.1 (demande du pilote du 9 décembre) : anti-glissade des IA (src/slide.lua, case useSlideAssist).
 M.slideStep(e,frame,now,dt)
 -- Beta 1.59 : gomme de départ variée (course, avant le départ, réglage strategyStartVariety).
 StartVar.step(e.weather,frame,e.commands,e.run,e.runtimeG.seed,e.profile=='C',e.log,now)
 -- Journal : météo lue au lancement de chaque session et à chaque changement de profil, avec la gestion des pneus
 -- du profil en cours (diagnostic des pneus pluie au sec).
 -- Relecture 1.52 : clé refaite seulement quand la session ou le profil change (jamais une chaîne par image).
 if e.reportSession~=frame.session or e.reportProfile~=e.profile then e.reportSession=frame.session; e.reportProfile=e.profile; e.reportKey=frame.session..e.profile end
 local reported=e.reportKey
 if e.weather.reported~=reported then
  e.weather.reported=reported
  local managed=e.run.weatherTyresEnabled and 'oui' or not C.on(e.p,'weather') and 'non (onglet Meteo decoche)' or 'non (option pneus decochee)'
  U.log(e.log,now,'INFO',string.format('meteo au lancement: %s (humidite %.2f, pluie %.2f, eau %.2f), profil %s, pneus geres par l app: %s',
   e.weather.wet and 'pluie' or 'sec',frame.wet or 0,frame.rain or 0,frame.water or 0,e.profile,managed),-1)
 end
 if e.weather.changedAt==now then
  U.log(e.log,now,'INFO',e.weather.wet and 'meteo: piste humide' or 'meteo: piste seche',-1)
  if e.run.weatherMessage then Incidents.message(e.incidents,e.weather.wet and 'wet' or 'dry') end
  -- Piste glissante (drapeau à bandes jaunes et rouges) au passage du sec à la pluie, jamais au lancement (ni dans les
  -- premières secondes de la session, le temps que la météo lue se stabilise).
  if e.weather.wet and frame.time>=K.slipperyGrace then e.incidents.slipperyUntil=now+K.slipperyShow end
 end
 local red=e.incidents.red
 -- Course devenue mouillée : la règle des deux composés secs (F1) ne s'applique plus.
 if e.weather.wet and e.profile=='C' and frame.started then e.pits.wetRace=true end

 e.pits.neutral=e.incidents.neutral==true or e.incidents.red==true or e.incidents.formation==true
 -- Beta 1.63 (règle réelle de la F1, demande du pilote) : neutralisation en course (VSC, FCY, voiture de sécurité, tour de
 -- relance), jamais le tour de formation : un arrêt y compte comme arrêt obligatoire même avant l'ouverture de la fenêtre.
 e.pits.neutralCount=e.incidents.neutral==true and not e.incidents.red and not e.incidents.formation and not e.incidents.formationAborted and frame.started==true
 -- Relecture 164d : message de la course sprint retenu pendant les annonces du départ (tour de formation, grille, feux),
 -- une neutralisation, et K.sprintQuiet s après tout autre message (jamais il n'écrase le départ à l'écran ni au pont).
 local sprintBusy=e.incidents.formation==true or e.incidents.formationAborted==true or e.incidents.standing~='none' or e.incidents.neutral==true or e.incidents.red==true or now-(e.incidents.messageAt or -math.huge)<K.sprintQuiet
 e.pits.realRace=C.realRace(e,frame) -- 2.1.0 : aléas aux stands en vraie course seulement
 Pits.update(e.pits,frame,e.commands,e.run,e.profile,now,e.runtimeG.seed,e.announce,red,e.outRace,e.incidents.pitsClosed,sprintBusy)
 -- Beta 1.41 : sortie des stands, IA retenue au bout de la voie tant qu'une voiture en piste arrive à la jonction.
 Merge.update(e.merge,frame,e.commands,now,dt,e.log,red,e.profile,e.stopCap~=false,e.quali.active and e.quali.push or nil)
 -- Beta 1.42 : stratégie individuelle des IA (arrêts, carburant, pneus, pannes, tour de sortie).
 Strategy.update(e.strategy,e,frame,now,dt)
 -- Beta 1.60 : après le pilotage. Remise des gaz en sortie de virage, usure et carburant sur le rythme, temps perdu
 -- aux stands (cmd.levelScale par produit, cmd.throttleLimit par minimum, comme la stratégie).
 Mood.exit(e.mood,e,frame,now,dt)
 Wear.update(e.wear,e,frame,now,dt)
 Pitloss.update(e.pitloss,e,frame,now,dt)
 -- Beta 1.61 : après le pilotage. Envol et faux départs, zones apprises, allure gardée par circuit.
 Antics.launch(e.antics,e,frame,now,dt)
 ZoneLearn.step(e.zonelearn,e,frame,now,dt)
 Pacemap.observe(e.pacemap,e,frame,now,dt)
 -- Beta 1.59 : passages en piste (après les arrêts des règles et de la stratégie, qui remettent les demandes à zéro).
 Runs.update(e,frame,now)
 -- Arrêts obligatoires du joueur : rappel sur le panneau à l'ouverture et vers la fin de la fenêtre ; arrêt manqué
 -- à la fermeture : pénalité, dès que possible (une fenêtre réglée à 100 % de la course se ferme avant le dernier tour :
 -- src/pits.lua, M.effective ; 2.0.5 c (relecture) : commentaire corrigé).
 -- Relecture 1.52 : un seul arrêt obligatoire (0 ou 1 depuis la 1.51) : dû ou non ; l'entier 0/1 reste publié au pont.
 local pc=player and e.pits.cars[frame.player] or nil
 local ripe=e.pits.csp==true or (e.pits.open or 0)>0 or (e.pits.position or 0)>=K.stopEarliest
 local due=pc~=nil and e.pits.state=='open' and pc.windowStops<e.run.mandatoryStops
  -- 2.2.0 (relecture du 21 déc., soir) : rappel seulement à partir de K.stopEarliest quand la règle court sur toute la
  -- course (comme la fenêtre de la 2.1.0), et plus du tout une fois les deux gommes utilisées.
  and ripe
  and not (e.pits.tyreRule and not e.run.monacoSets and not Pits.compoundDue(e,pc))
 e.incidents.playerPitDue=due and 1 or 0
 e.incidents.playerPitRemind=due and (now-e.pits.openedAt<K.pitRemindTime or e.pits.position>=e.pits.close-(e.pits.close-e.pits.open)*K.pitRemindLate)
 -- Beta 1.59 (demande du pilote : « Arrêt obligatoire » répété sans cesse) : l'overlay ne montre plus le rappel en
 -- continu vers la fin de la fenêtre ; il le montre à l'ouverture, puis au plus une fois par tour (dernier tiers du
 -- tour, K.pitHintShow s ; en F1, le rappel d'avant l'entrée des stands le remplace). L'état publié au pont
 -- (playerPitRemind) ne change pas. Plan de SpotterEnginer valable : rien avant son tour.
 local sePlanMode=M.pitPlanMode(e,frame,player,due,now)
 local p0=e.pits
 local lap=player and player.lap or 0
 local f1Remind=Pits.compoundDue(e,pc)
 -- Beta 1.59 (relecture) : entrée des stands connue : juste avant elle (K.pitHintTime + K.pitHintShow s) ; sinon dernier tiers.
 local entryD=player and p0.entrySpline>=0 and frame.length>0 and player.splineValid and U.spline(p0.entrySpline-player.spline)*frame.length or -1
 local remindHere=entryD>=0 and entryD/math.max(player.speed or 0,K.pitHintMinSpeed)<=K.pitHintTime+K.pitHintShow or entryD<0 and player and player.splineValid and player.spline>=K.pitHintSector
 if due and sePlanMode~='quiet' and not f1Remind and remindHere and p0.remindLap~=lap then p0.remindLap=lap; p0.remindAt=now end
 if not due then p0.remindLap=nil end
 e.incidents.playerPitShowRemind=due and (now-e.pits.openedAt<K.pitRemindTime or p0.remindLap==lap and now-(p0.remindAt or -math.huge)<K.pitHintShow)
 -- Beta 1.60 (tranche D) : conseil de stratégie de SpotterEnginer (affichage et journal seulement).
 M.seStrategy(e,frame,player,now)
 -- Relecture 1.52 : fenêtre fermée pendant que le composé du joueur est attendu (F1, arrivé dans la fenêtre) : pénalité
 -- différée jusqu'à la décision (src/pits.lua), seulement si l'arrêt n'est finalement pas compté (même composé à la fin
 -- du délai) ; oubliée si la voiture du joueur change ou si l'arrêt obligatoire est levé (course mouillée).
 -- Beta 2.0.4 (décision du pilote) : fenêtre fermée pendant que les stands sont fermés (neutralisation) : le joueur ne
 -- pouvait plus s’arrêter, aucune pénalité (ligne au journal).
 if e.pits.justClosed and not e.pits.tyreRule and pc and pc.windowStops<e.run.mandatoryStops then
  if e.incidents.pitsClosed and pc.pendingCompound==nil then U.log(e.log,now,'INFO','arret obligatoire non effectue: stands fermes a la fermeture de la fenetre, pas de penalite',frame.player)
  elseif pc.pendingCompound~=nil or pc.entryOnTime then e.pits.stopAwait=pc.identity else e.penalties.stopPending=true end
 end
 if e.pits.stopAwait then
  if not pc or pc.identity~=e.pits.stopAwait or e.pits.waived then e.pits.stopAwait=false
  elseif pc.pendingCompound==nil and not pc.entryOnTime then
   e.pits.stopAwait=false
   if pc.windowStops<e.run.mandatoryStops then e.penalties.stopPending=true end
  end
 end
 -- Beta 1.49 : F1 (changement de composé exigé), arrêt obligatoire encore dû : stratégie des stands du joueur relue
 -- (src/pitplan.lua, lecture fournie par l'hôte) ; rappel « changez de composé » avant l'entrée des stands (environ
 -- K.pitHintTime s, entrée relevée sur les autres voitures, sinon dernier tiers du tour), dans la voie et à
 -- l'emplacement ; avis du joueur après l'arrêt (src/pits.lua). Rien ne change pour les IA.
 local f1=Pits.compoundDue(e,pc)
 local owed=f1 and pc~=nil and pc.windowStops<e.run.mandatoryStops and (e.pits.state=='pending' or e.pits.state=='open')
 e.incidents.playerPitCompound=f1
 if e.pitSpinners then Pitplan.update(e.pitplan,frame,now,owed,f1,frame.started and e.incidents.standing~='grid' and e.incidents.standing~='lights',e.pitSpinners,e.note) end
 local hint=false
 -- Beta 1.50 (course du 5 novembre, 11:22 : « pitCompound » annoncé deux fois à 10 s d'écart) : rappel verrouillé dès
 -- qu'il apparaît, jusqu'au point d'entrée des stands (un freinage dans la fenêtre faisait baisser le temps restant
 -- sous le seuil, puis remonter) ; jamais après le point (distance négative) ; point passé sans entrer : fini pour ce
 -- tour ; dans la voie des stands, il continue ; à la sortie, levé.
 -- Beta 1.59 : au plus une fois par tour (p0.hintLap), jamais avant le tour du plan de SpotterEnginer ; dans la voie et
 -- à l'emplacement, toujours (consigne du composé). Sans entrée connue : K.pitHintShow s dans le dernier tiers du tour.
 local allowHint=sePlanMode~='quiet'
 if owed and ripe and e.pits.state=='open' and player.valid then
  if player.pit or player.inPitBox then hint=true; p0.hintLatch=true
  elseif player.splineValid then
   local entry=e.pits.entrySpline
   if entry>=0 and frame.length>0 then
    local d=U.spline(entry-player.spline)*frame.length
    -- Verrou levé aussi si la voiture s'éloigne de l'entrée de plus de K.pitHintLatchSlack m (déplacée, demi-tour).
    if p0.hintLatch and (d<0 or d>(p0.hintLatchD or d)+K.pitHintLatchSlack) then p0.hintLatch=false end
    if not p0.hintLatch and allowHint and p0.hintLap~=lap and d>=0 and d/math.max(player.speed or 0,K.pitHintMinSpeed)<=K.pitHintTime then p0.hintLatch=true; p0.hintLatchD=d; p0.hintLap=lap end
    if p0.hintLatch then p0.hintLatchD=math.min(p0.hintLatchD or d,d) end
    hint=p0.hintLatch==true
   else
    p0.hintLatch=false
    if allowHint and p0.hintLap~=lap and player.spline>=K.pitHintSector then p0.hintLap=lap; p0.hintAt=now end
    hint=p0.hintLap==lap and now-(p0.hintAt or -math.huge)<K.pitHintShow
   end
  end
 else p0.hintLatch=false end
 if owed and (player.compoundIndex~=e.pits.hintFor or e.pits.hintChoices~=player.raceChoices) then
  p0.hintChoices=player.raceChoices
  p0.hintFor=player.compoundIndex; p0.hintTyre=player.compoundIndex~=nil and player.tyreNames and player.tyreNames[player.compoundIndex] or ''
  local others={}
  local options=e.pits.tyreRule and player.raceChoices
  local current=options and Pits.tyreSpec(player,player.compoundIndex) or player.compoundIndex
  for _,index in ipairs(options or player.dryList or {}) do if index~=current and player.tyreNames and player.tyreNames[index] then others[#others+1]=player.tyreNames[index] end end
  p0.hintOthers=others
 end
 -- Annonces du pont (SpotterEnginer) : au début du rappel d'avant l'entrée (une fois par approche) et de l'avis de
 -- stratégie au départ ; stratégie au même composé : celle-ci à la place du rappel.
 local planNotice=owed and e.pitplan.state=='same' and now<e.pitplan.noticeUntil
 local fitted=player and player.compoundIndex or -1
 -- Beta 1.50 : stratégie corrigée (même composé, puis un autre) : annoncée une fois au pont (SpotterEnginer).
 if e.pitplan.fixed then e.pitplan.fixed=false; if owed then e.announce('pitPlanOk',fitted,e.pitplan.plannedIndex or -1) end end
 if hint and not e.incidents.playerPitHint then
  if owed and e.pitplan.state=='same' then e.announce('pitPlanSame',fitted,e.pitplan.plannedIndex or fitted) else e.announce('pitCompound',fitted,-1) end
 elseif planNotice and not e.incidents.playerPlanNotice then e.announce('pitPlanSame',fitted,e.pitplan.plannedIndex or fitted) end
 e.incidents.playerPitHint=hint
 e.incidents.playerTyre=e.pits.hintTyre; e.incidents.playerTyreOthers=e.pits.hintOthers
 e.incidents.playerPlan=owed and e.pitplan.state or ''; e.incidents.playerPlanned=e.pitplan.planned
 e.incidents.playerPlanNotice=planNotice
 e.incidents.playerPitNotice=now<e.pits.playerNoticeUntil and e.pits.playerNotice or ''
 e.incidents.playerPitFrom=e.pits.playerNoticeFrom; e.incidents.playerPitTo=e.pits.playerNoticeTo
 -- Relecture 1.52 : panneau du joueur décidé après ses pénalités et ses rappels des stands de cette image (avant, ceux de
 -- l'image précédente).
 e.panel.giveBackDue=e.penalties.giveBack>0 and not e.penalties.disqualified
 -- Beta 1.59 : panneau de l'app coupé par le pilote lui-même (pas seulement par des onglets décochés).
 -- Overlay coupé alors que CSP masque encore les drapeaux d'AC : le bandeau les reprend seuls (src/ui.lua).
 e.panel.ownOnly=e.p.flagPanel==false or e.g.overlayEnabled==false and e.cspHidingFlags==true
 -- 2.2.0 : voiture du joueur conduite par l'app (frame.view) : son panneau reste affiché.
 local driver=frame.player; if driver==0 and (frame.view or 0)>0 then frame.player=frame.view end
 Panel.update(e.panel,e.incidents,frame,e.run,e.profile,now,l,e)
 frame.player=driver
 -- Drapeau rouge : toutes les IA rentrent aux stands et y restent. Dépannage d'une IA immobile en piste jusqu'à son
 -- stand : sous drapeau rouge, sous neutralisation, ou bloquée longtemps (commissaires), jamais le joueur.
 local neutral=e.incidents.neutral
 local decide=decisionTime(e,neutral)
 for i=1,frame.count do
  local a=frame.cars[i]; local cmd=e.commands[i]
  cmd.recover=false; cmd.slowCalled=false
  if a.valid and a.control and not a.player and not a.finished and not a.safetyCar then
   if red then cmd.rulePit=not a.inPitBox; cmd.pitHold=a.inPitBox==true
   -- Reprise : chaque IA attend son tour pour quitter son emplacement (ordre du classement).
   -- Sortie des stands échelonnée après un drapeau rouge (relance de course, reprise d'essais ou de qualifications).
   -- Beta 1.48 : sortie conditionnée par la voiture précédente dans l'ordre figé (Incidents.gates).
   elseif e.incidents.gate[i] then cmd.pitHold=a.inPitBox==true end
   local c=e.incidents.cars[i]; local still=c.still
   -- Beta 1.29 : incident hors piste, temps passé sans avancer (une voiture qui patine dans un bac à sable n'est jamais
   -- à l'arrêt assez longtemps) ; drapeau rouge, neutralisation et pleine piste gardent l'immobilisation.
   -- 2.0.4 (Lincoln Silva, 18 novembre : IA arrêtées longtemps au bord, jamais ramenées) : voiture arrêtée hors piste
   -- « écartée » (zone jaune fermée, src/incidents.lua) : toujours dépannée comme bloquée (K.stuckRecoverTime s).
   local held=c.incident or c.parked==true
   local stalled=held and not c.onTrack and math.max(still,c.stuckFor or 0) or still
   -- Beta 1.24 : en pleine piste, jamais avant la décision de la direction de course (decisionTime) ; sinon après
   -- K.trackRecoverTime s (20 avant). Hors piste (aucune règle n'en découle) après K.stuckRecoverTime s (90 avant),
   -- jamais pendant sa retenue. Cassée (suspension, moteur ou boîte hors d'usage) : dès K.brokenRecoverTime s, en
   -- piste au plus tôt à la décision de la direction de course.
   local wait=c.onTrack and decide or 0
   local neutralStuck=c.incident and neutral and still>=math.max(K.neutralRecoverTime,wait)
   local trackStuck=c.incident and c.onTrack and not c.holding and e.run.section_accidents and still>=math.max(K.trackRecoverTime,wait)
   local stuck=held and not c.holding and e.run.section_accidents and stalled>=math.max(K.stuckRecoverTime,wait)
   -- Beta 1.59.1 : en piste, voiture en incident qui remue sans avancer (contre un mur, derrière un rail : jamais à
   -- l'arrêt assez longtemps) : dépannée après K.trackWedgedTime s sans s'éloigner de K.stuckRadius m.
   local wedged=c.incident and c.onTrack and not c.holding and e.run.section_accidents and (c.stuckFor or 0)>=math.max(K.trackWedgedTime,wait)
   local broken=c.incident and e.run.section_accidents and stalled>=math.max(K.brokenRecoverTime,wait) and ((a.damageSuspension or 0)>=K.brokenSuspension or (a.engineLife or K.engineLifeNew)<=K.brokenEngine or (a.damageGearbox or 0)>=K.brokenGearbox)
   cmd.recover=not a.pit and (red and still>=K.redRecoverTime or neutralStuck or trackStuck or broken or stuck)
   if wedged and not a.pit then cmd.recover=true end
   cmd.recoverReason=red and 'drapeau rouge' or neutralStuck and 'neutralisation' or broken and 'cassee' or trackStuck and 'en piste' or 'bloquee'
   cmd.recoverStill=(red or neutralStuck or trackStuck) and still or wedged and not stuck and not broken and c.stuckFor or stalled
   -- Correctif 1.64 (décision du pilote, 13 novembre) : délai maximal du drapeau rouge, piste non dégagée (t.redClear,
   -- src/incidents.lua) : toute IA encore en incident en piste (au pas, arrêtée depuis peu) est dépannée jusqu'à son stand ;
   -- une IA déjà dépannée par la règle du rouge garde sa raison (un seul déplacement par série, applicateur).
   if red and e.incidents.redClear==true and c.incident and c.onTrack and not a.pit and not cmd.recover then cmd.recover=true; cmd.recoverReason='delai maximal'; cmd.recoverStill=now-c.since end
   -- 2.0.6 (passe 31, décision du pilote du 30 novembre) : IA jugée hors d'état de rouler (src/incidents.lua, c.unfit) :
   -- dépannée jusqu'à son stand dès que la piste le permet (c.unfitTow), arrêtée ou roulant au pas, en incident ou non ;
   -- jamais sous drapeau rouge (règle du rouge) ; une ligne au journal par dépannage (src/applier.lua, cmd.recoverUnfit,
   -- avec la neutralisation en cours). Raison de dépannage d'avant (cassée ; intacte : en piste, ou bloquée hors piste) :
   -- en course, abandon d'une IA cassée seulement (plus bas, K.retireBrokenOnly) ; une IA intacte est réparée et repart
   -- (décision du pilote du 30 novembre, Q2) ; hors course, réparée à son stand comme tout dépannage.
   cmd.recoverNeutral=nil; cmd.recoverUnfit=false
   if c.unfitTow and not red and not a.pit then
    cmd.recover=true; cmd.recoverUnfit=true; cmd.recoverReason=Incidents.brokenReason(a) and 'cassee' or c.onTrack and 'en piste' or 'bloquee'; cmd.recoverStill=now-c.unfitAt
    cmd.recoverNeutral=e.incidents.neutral and neutralLabel[e.incidents.neutralMode] or nil
   end
   -- 2.0.8-test2g (course du pilote du 6 décembre à Spa : voiture endommagée au pas à 30 km/h pendant plus de deux
   -- minutes, appelée aux stands à 4 km de leur entrée, une file bloquée derrière elle ; décision du pilote du 6 décembre,
   -- questionnaire 5) : en course, IA lente à contourner, endommagée (crawlHurt) et au pas en tête de file depuis
   -- K.slowTowTime s : dépannée à son stand (réparée, elle repart ; abandon seulement si elle est vraiment cassée,
   -- retireReasons plus bas), sauf si l'entrée des stands apprise est à moins de K.slowTowEntryTime s à son allure
   -- (elle y rentre elle-même) ; jamais sous drapeau rouge. Une ligne au journal par épisode.
   do
    local sl=e.states[i]
    if (sl.crawlFor or 0)<=0 then sl.crawlTowLogged=false; sl.crawlNearLogged=false end
    if K.slowCrawlTow and C.realRace(e,frame) and not red and not a.pit and not a.inPitBox and not cmd.recover and e.run.section_accidents
     and sl.abnormal==true and (sl.crawlFor or 0)>=K.slowTowTime and ((a.damageSuspension or 0)>=K.slowPitSuspension2 or (a.damageBody or 0)>=K.slowPitBody2) then
     local entry=e.pits.entrySpline
     local d=entry>=0 and frame.length>0 and a.splineValid and ((entry-a.spline)%1)*frame.length or nil
     local pace=sl.crawlPace or 0
     if d and d/math.max(a.speed or 0,1)<=K.slowTowEntryTime then
      if not sl.crawlNearLogged then
       sl.crawlNearLogged=true
       U.log(e.log,now,'INFO',string.format('IA lente et endommagee au pas: %s a %.0f m de l entree des stands (%.0f s a son allure), y rentre elle-meme',a.name,d,d/math.max(a.speed or 0,1)),i)
      end
     else
      cmd.recover=true; cmd.recoverReason='lente et endommagee'; cmd.recoverStill=sl.crawlFor
      if not sl.crawlTowLogged then
       sl.crawlTowLogged=true; e.stats.slowTow=(e.stats.slowTow or 0)+1
       U.log(e.log,now,'INFO',d and string.format('IA lente et endommagee au pas: %s (%.0f km/h, allure de sa classe ici %.0f km/h, suspension %.2f, carrosserie %.0f, entree des stands a %.0f m), depannee a son stand apres %.0f s',a.name,a.kmh or 0,pace,a.damageSuspension or 0,a.damageBody or 0,d,sl.crawlFor)
        or string.format('IA lente et endommagee au pas: %s (%.0f km/h, allure de sa classe ici %.0f km/h, suspension %.2f, carrosserie %.0f, entree des stands inconnue), depannee a son stand apres %.0f s',a.name,a.kmh or 0,pace,a.damageSuspension or 0,a.damageBody or 0,sl.crawlFor),i)
      end
     end
    end
   end
   -- Affinage 1.64 k1 (décision du pilote, 14 novembre) : en course, une IA dépannée hors drapeau rouge (cassée, bloquée,
   -- immobile en piste, sous neutralisation) abandonne comme une voiture enlevée par la grue : garée à son stand jusqu'à
   -- la fin (marquée à son arrivée aux stands, plus bas). Rouge et délai maximal : toutes rentrent et repartent.
   local st=e.states[i]
   -- 2.0.2 i (retours des joueurs : arrêts sans accident, voitures jamais revenues) : seule une IA vraiment cassée (moteur,
   -- suspension ou boîte hors d'usage, Incidents.brokenReason) abandonne ; une IA intacte dépannée (bloquée, immobile en
   -- piste, sous neutralisation, jamais repartie) rentre, est réparée et repart comme avant la 2.0.0.
   if K.recoverRetire and C.realRace(e,frame) and cmd.recover and not red and retireReasons[cmd.recoverReason] and (not K.retireBrokenOnly or Incidents.brokenReason(a)~=nil) then st.retirePending=cmd.recoverReason
   -- 2.0.7 (course du pilote du 3 décembre : deux IA au moteur cassé dépannées sous VSC, jamais abandonnées, de retour en
   -- piste 13 et 19 s après ; décision du pilote du 3 décembre) : AC peut signaler la voiture aux stands quelques images
   -- après le saut de position (verdict et demande de dépannage effacés à l'image du saut, src/incidents.lua) : abandon
   -- gardé en attente pendant le dépannage de l'app (Pits.towHeld), oublié comme avant si elle n'arrive jamais aux stands.
   elseif st.retirePending and not cmd.recover and not a.pit and not (K.retireTowHold and Pits.towHeld(e.pits,i,now)) then st.retirePending=nil end
   -- Beta 1.41 : IA anormalement lente en tête de file depuis K.slowPitTime s et endommagée (suspension, carrosserie) :
   -- hors course, dépannée à son stand (puis réparée, plus bas) ; en course, arrêt demandé (réparée selon les règles),
   -- jamais stands fermés ni sous drapeau rouge.
   local s=e.states[i]
   local damaged=(a.damageSuspension or 0)>=K.slowPitSuspension or (a.damageBody or 0)>=K.slowPitBody
   -- Relecture : en course sans l'onglet Règles (aucune réparation réglementaire), un seul appel par session ; passée
   -- aux stands après l'appel, elle n'est plus appelée.
   if a.pit and s.slowPitAsked then s.slowPitAsked=false; s.slowPitDone=not e.run.section_rules end
   -- Affinage 1.63 (Sepang, 13 novembre : carrosserie 140, suspension 0.12, 40 km/h, arrêt demandé au bout de 109 s
   -- seulement) : IA lente à contourner (obstacle) déjà endommagée aux seuils abaissés : arrêt demandé dès
   -- K.slowPitTime2 s.
   local hurt=s.abnormal==true and ((a.damageSuspension or 0)>=K.slowPitSuspension2 or (a.damageBody or 0)>=K.slowPitBody2)
   if (damaged and (s.abnormalFor or 0)>=K.slowPitTime or hurt and (s.abnormalFor or 0)>=K.slowPitTime2) and not a.pit and e.run.section_accidents then
    local call=false
    if e.profile=='C' then
     -- Relecture 1.52 : appel marqué (cmd.slowCalled), compté par pits.lua et strategy.lua dans la limite d'appels.
     if not red and not e.incidents.pitsClosed and not s.slowPitDone then cmd.rulePit=true; cmd.slowCalled=not a.pit; s.slowPitAsked=true; call=true end
    elseif not cmd.recover then cmd.recover=true; cmd.recoverReason='lente et endommagee'; cmd.recoverStill=s.abnormalFor end
    if not s.slowPitSent then
     s.slowPitSent=true
     U.log(e.log,now,'INFO',string.format('IA anormalement lente: %s endommagee (suspension %.2f, carrosserie %.0f), %s apres %.0f s',a.name,a.damageSuspension or 0,a.damageBody or 0,
      e.profile~='C' and 'ramenee a son stand (le deplacement la repare)' or call and 'arret aux stands demande' or s.slowPitDone and 'deja appelee aux stands cette session, plus de demande' or 'arret aux stands impossible pour l instant',s.abnormalFor),i)
    end
   end
  end
 end
 -- Beta 1.59 : arrêt aux stands pour dégâts (course, essais, qualifications ; réglage damagePit).
 DamagePit.step(e,frame,now,red)
 DamagePit.engineDiag(e,frame,now) -- 2.0.8-test2h12 : diagnostic des moteurs d'IA (journal seulement)
 -- Beta 1.41 : hors course, une IA endommagée à son emplacement (dépannage de l'app ou arrêt natif) est réparée une
 -- fois par passage : elle ne repart plus avec ses dégâts, lente, en tête d'une nouvelle file.
 if e.profile~='C' and e.run.section_accidents then
  for i=1,frame.count do
   local a=frame.cars[i]
   if a.inPitBox and a.valid and a.control and not a.player and not a.safetyCar and Pits.repairTime(a)>0 then e.commands[i].pitRepair=true end
  end
 end
 -- Départ arrêté (Beta 1.34) : formation, feux, départ, après les commandes des stands (retenues à l'emplacement
 -- gardées) ; un faux départ du joueur est une infraction comme une autre (sanction à l'image suivante).
 e.grid.pitEntry=e.pitEntry -- Beta 2.0.4 : entrée des stands (départ maintenu pour un incident qui s'y produit)
 local launched=Grid.step(e.grid,e.incidents,frame,now,e.commands,e.g.offsetSign,e.runtimeG.seed,e.log,e.states,e.outRace)
 if e.incidents.startAbortPending then Formation.rearm(e.formation,e,frame,now) end -- Beta 1.64 : départ avorté (même image)
 -- 2.0.4 : file stricte du tour de formation et du chemin de la grille (après toutes les limites d'allure de l'image).
 Convoy.step(e,frame,now)
 -- Affinage 1.64 (Monza S16 : deux IA accidentées ramenées aux stands par AC entre deux essais de redémarrage, puis
 -- abandonnées à leur emplacement) : IA en incident, pas encore jugée incapable de rouler, hors stands : protégée du
 -- renvoi d'AC (même appel que la grille) au plus K.rejoinNoRetireMax s d'immobilité ; une ligne par incident.
 if K.rejoinNoRetire then
  for i=1,frame.count do
   local c=e.incidents.cars[i]; local a=frame.cars[i]
   if c and c.incident and not c.cannot and a.valid and a.control and not a.player and not a.pit and not a.finished and not a.safetyCar and (c.still or 0)<K.rejoinNoRetireMax then
    e.commands[i].noRetire=true
    if not c.noRetireNoted and (c.still or 0)>0 then c.noRetireNoted=true; U.log(e.log,now,'INFO','IA accidentee: protegee du renvoi aux stands pendant ses essais de redemarrage, '..a.name,i) end
   end
  end
 end
 if launched then
  -- Beta 1.35 : protections et prudence de départ de la course aussi à l'extinction d'un départ arrêté.
  e.launchAt=now; Director.relatchLanes(e,frame,now)
  e.launchStanding=true
  for i=1,frame.count do e.states[i].obstacleSlow=0; frame.cars[i].stopped=0 end
  FirstLap.arm(e,frame,now,'depart arrete',K.startT1Care==true and e.run.section_start~=false)
  if e.formation.report then M.raceLapBase(e,frame) end -- 2.0.8 (relecture B) : départ de la course après le tour de formation
  -- Beta 1.60 (tranche E) : départ arrêté après le tour de formation : c'est le départ de la course (journal du départ).
  if e.formation.report then e.formation.report=false; startReport(e,frame,now) end
  -- Beta 1.36 : départ arrêté, dépassement permis dès l'extinction (la règle « jusqu'à la ligne » reste aux départs lancés).
  Incidents.lightsOut(e.incidents)
  if launched=='jump' then
   local a=frame.player>0 and frame.cars[frame.player] or nil
   if e.run.playerPenalties and not C.solo(e.profile) and a then e.incidents.jumpUntil=now+K.jumpShow; e.jumpDue=true; e.jumpGoAt=now; e.jumpLap=a.lap or 0
   else U.log(e.log,now,'INFO','faux depart du joueur: sans sanction (penalites du joueur desactivees)',frame.player) end
  end
  -- Beta 1.61 (tranche D, réglage startRealism) : faux départs gradués. Mouvement sur la grille : averti, sans
  -- pénalité ; faux départ : la pénalité d'avant ; flagrant : pénalité x K.jumpFlagrantMult. Jugé un cran plus bas
  -- K.jumpJudgeTime s après l'extinction si le joueur n'est pas devant la place d'où il est parti.
  e.jumpGrade=nil; e.jumpJudgeAt=nil; e.penalties.jumpMult=nil
  if e.run.startRealism and e.grid.jumpGrade then
   local g=e.grid; local grade=g.jumpGrade; local a=frame.player>0 and frame.cars[frame.player] or nil
   if a then
    U.log(e.log,now,'WARN',string.format('faux depart du joueur: %s (%.1f m, %.0f km/h, %.1f s avant l extinction)',grade=='creep' and 'mouvement sur la grille, averti' or grade=='flagrant' and 'faux depart flagrant' or 'faux depart',g.jumpMoved,g.jumpKmh,g.jumpLead),frame.player)
    if e.run.playerPenalties and not C.solo(e.profile) then
     if grade=='creep' then Incidents.message(e.incidents,'jumpWarn',g.jumpMoved,-1)
     else
      e.jumpGrade=grade; e.jumpJudgeAt=now+K.jumpJudgeTime; e.jumpPlace=g.jumpSlot or 0
      if grade=='flagrant' then e.penalties.jumpMult=K.jumpFlagrantMult; Incidents.message(e.incidents,'jumpFlagrant',e.run.penaltySeconds*K.jumpFlagrantMult,-1) end
     end
    end
   end
  end
 end
 -- Faux départ : sanction servie une fois le joueur passé la ligne et à K.jumpServeDistance m (jamais à l'arrêt sur la
 -- grille au milieu des voitures qui partent) ; au plus tard K.jumpServeMax s après l'extinction, mais seulement en roulant
-- ou la ligne passée (Beta 1.36 : jamais à l'arrêt sur la grille, même après un calage).
 if e.jumpDue then
  local a=frame.player>0 and frame.cars[frame.player] or nil
  -- Beta 1.61 (tranche D) : avantage rendu : un cran plus bas, une fois. Finition (relecture) : au moins une place
  -- derrière celle du départ (la pole qui reste en tête n'a rien rendu).
  if e.jumpJudgeAt and a and a.valid and now>=e.jumpJudgeAt then
   e.jumpJudgeAt=nil
   local pos=a.position or 0
   if (e.jumpPlace or 0)>0 and pos>e.jumpPlace then
    e.jumpGrade=Antics.lower(e.jumpGrade)
    U.log(e.log,now,'INFO',string.format('faux depart: %s juge un cran plus bas (avantage rendu, place %d pour %d)',a.name,pos,e.jumpPlace),frame.player)
    if e.jumpGrade=='jump' then e.penalties.jumpMult=nil
    else e.jumpDue=false; e.penalties.jumpMult=nil; e.incidents.jumpUntil=now; Incidents.message(e.incidents,'jumpWarn',e.grid.jumpMoved,-1) end
   end
  end
  if not e.jumpDue then e.jumpJudgeAt=nil
  elseif not a or not a.valid then e.jumpDue=false
  elseif e.jumpJudgeAt then -- Beta 1.61 : servie seulement une fois rejugée (K.jumpJudgeTime s après l'extinction)
  elseif (a.lap or 0)>e.jumpLap and a.spline*frame.length>=K.jumpServeDistance or now-e.jumpGoAt>=K.jumpServeMax and ((a.lap or 0)>e.jumpLap or a.kmh>K.gridStillKmh) then e.jumpDue=false; e.penalties.jumpPending=true end
 end
 -- Formation de la grille et feux : aucun arrêt aux stands demandé (la voie des stands longe la grille).
 if e.incidents.standing=='grid' or e.incidents.standing=='lights' then
  for i=1,frame.count do local cmd=e.commands[i]; if not frame.cars[i].pit then cmd.rulePit=false; cmd.weatherPit=false; cmd.slowCalled=false end end
 end
 -- Beta 2.0.4 : demande d'arrêt tenue plusieurs tours sans entrée aux stands : ignorée par le jeu, abandonnée.
 Pits.ignored(e.pits,frame,e.commands,red)
 -- Carburant des arrêts forcés, une fois toutes les demandes d'arrêt connues (règles, météo, drapeau rouge).
 Pits.fuel(e.pits,frame,e.commands,e.run,e.profile,now,red)
 for i=1,K.maxCars do local cmd=e.commands[i]; cmd.scPark=false; cmd.scSpeed=K.unlimitedSpeed; cmd.parkReason='sc'; cmd.scRelease=false end
 Incidents.safety(e.incidents,e.commands,e.run,frame,e.delta,e.states)
 -- Voitures de réserve du modèle de la voiture de sécurité : garées aux stands dans toutes les sessions.
 for i=1,frame.count do if frame.cars[i].safetyCar and i~=e.incidents.safety then local cmd=e.commands[i]; cmd.scPark=true; cmd.parkReason='spare' end end
 for i=1,K.maxCars do e.commands[i].scSkin=false end
 local sc=e.incidents.safety>0 and frame.cars[e.incidents.safety]
 if sc and sc.skinKnown and not sc.skinSafety then e.commands[e.incidents.safety].scSkin=true end
 -- IA sanctionnées : pied levé quelques secondes ; disqualifiée, ramenée à son stand et garée jusqu'à la fin.
 local ai=e.penalties.ai
 for i=1,frame.count do
  local cmd=e.commands[i]
  local st=e.states[i]; local car=frame.cars[i]
  if st.retired and st.retiredId~=(car.identity or car.id) then st.retired=false; st.retiredId=nil end
  if st.retirePending and not st.retired and car.valid and (car.pit or car.inPitBox) then
   st.retired=true; st.retiredId=car.identity or car.id
   U.log(e.log,now,'INFO',string.format('IA abandonnee: %s depannee a son stand (%s), hors course',car.name,st.retirePending),i)
   st.retirePending=nil
  end
  if ai.dq[i] then cmd.scPark=true; cmd.parkReason='dq'; e.states[i].disqualified=true
  elseif st.retired then cmd.scPark=true; cmd.parkReason='retired'
  -- Pied levé progressif : jamais de freinage brusque devant la voiture tout juste doublée.
  elseif now<(ai.slowUntil[i] or 0) then cmd.yellowLimit=math.min(cmd.yellowLimit,math.max(ai.slowKmh[i],ai.slowFrom[i]-K.aiPenaltyDecel*3.6*(now-ai.slowAt[i]))) end
  -- Place à rendre (dépassement pendant la transition) : levée de pied franche (décélération d'approche) sous l'allure
  -- de la voiture doublée, pour la laisser repasser avant l'échéance.
  local back=ai.giveBack[i] or 0
  if back>0 and not ai.dq[i] then
   if not ai.giveFrom[i] then ai.giveFrom[i]=frame.cars[i].kmh; ai.giveAt[i]=now end
   local target=math.max(K.trafficMinSpeed,frame.cars[back].kmh-K.giveBackDrop)
   cmd.yellowLimit=math.min(cmd.yellowLimit,math.max(target,ai.giveFrom[i]-e.run.yellowDecel*3.6*(now-ai.giveAt[i])))
  else ai.giveFrom[i]=nil; ai.giveAt[i]=nil end
 end
 -- Beta 1.42 : sanctions des IA (limites de piste, virage coupé, procédure, contresens, purge, place à rendre).
 Sanctions.update(e.sanctions,e,frame,now,dt)
 -- Beta 1.62 : priorité dans la voie des stands (dernier à écrire cmd.pitHold).
 if not e.incidents.red then Pits.releaseGuard(e.pits,frame,e.commands,now,e.log) end
 -- 2.0.6 w (passe 21, course du 26 novembre : cinq IA libérées après le drapeau rouge restées à leur emplacement, cause
 -- invisible au journal) : IA encore à son emplacement K.redBoxStuckLog s après l'ouverture de sa sortie : une ligne par
 -- voiture et par sortie (seulement entre K.redBoxStuckLog et deux fois K.redBoxStuckLog s : jamais un arrêt ordinaire
 -- plus tard dans la course), avec ce qui la retient (commandes de l'app écrites à cette image, après la priorité dans la voie
 -- des stands ; arrêt minimal, réparation, demande d'arrêt et réparation d'AC).
 local rx=e.incidents
 if rx.releaseTotal>0 and not rx.red then
  for k=1,rx.releaseTotal do
   local i=rx.releaseList[k]; local a=i and frame.cars[i]
   if a and not rx.boxNoted[i] and not rx.gate[i] and U.finite(rx.openedAt[i]) and now-rx.openedAt[i]>=K.redBoxStuckLog and now-rx.openedAt[i]<2*K.redBoxStuckLog and a.valid and a.control and not a.player and a.inPitBox then
    rx.boxNoted[i]=true
    local cmd=e.commands[i]; local pc=e.pits.cars[i]; local r=e.pits.release and e.pits.release[i]
    local why={}
    if cmd.pitHold then why[#why+1]='pitHold' end
    if cmd.rulePit then why[#why+1]='rulePit' end
    if cmd.stopHold then why[#why+1]='stopHold' end
    if cmd.scPark then why[#why+1]='scPark' end
    if cmd.pitRepair then why[#why+1]='pitRepair' end
    if pc and e.run.minPitTime>0 and now-(pc.boxSince or now)<e.run.minPitTime then why[#why+1]='minPitTime' end
    if r and (r.since or -1)>=0 and now-r.since<K.boxReleaseMax then why[#why+1]='laneGuard' end
    U.log(e.log,now,'INFO',string.format('sortie des stands: %s encore a son emplacement %.0f s apres l ouverture de sa sortie (%.0f km/h ; commandes de l app: %s ; demande d arret AC: %s ; reparation AC: %s)',
     a.name,now-rx.openedAt[i],a.kmh or 0,#why>0 and table.concat(why,', ') or 'aucune',a.requestingPit and 'oui' or 'non',a.repairingNative and 'oui' or 'non'),i)
   end
  end
 end
 -- 2.0.8 (décision du pilote du 7 décembre, « Réveil puis pose en piste ») : IA libérée après un drapeau rouge restée
 -- immobile aux stands : réveillée, puis posée en piste (après toutes les retenues de l'image, avant M.towBack qui lui
 -- laisse la main).
 Incidents.rescue(e.incidents,frame,e.commands,e.states,e.penalties.ai.dq,e.written,now,C.realRace(e,frame)) -- 2.1.0 : vraie course seulement
 Incidents.rejoinPlace(e.incidents,frame,e.commands,e.run,now)
 M.rejoinDiag(e,frame,now)
 -- 2.0.8-test2h23 : bilan chiffré de la course, après toutes les décisions de l'image (lecture seule).
 M.statsUpdate(e,frame,now) -- par M : limite des 60 upvalues de LuaJIT
 M.teamsUpdate(e,frame,now) -- 2.1.0 : coéquipiers (par M : limite des 60 upvalues)
 -- 2.0.6 (passe 35) : IA dépannée ou revenue à son emplacement, protégée jusqu'à sa sortie de la voie des stands (après
 -- toutes les retenues de l'image ; par M : limite des 60 upvalues de LuaJIT).
 M.towBack(e,frame,now)
 -- Beta 1.56 : vos limites de piste gérées par l'app alors que les pénalités d'AC sont actives (lues une fois par
 -- session) : prévenu une fois (journal, accueil, overlay), la règle de l'app continue (décision du pilote).
 if not e.acPenaltyChecked and e.run.sanPlayerTrackLimits and C.on(e.p,'sanctions') and (e.profile=='P' or e.profile=='Q' or e.profile=='C') then
  e.acPenaltyChecked=true
  if frame.penaltiesEnabled==true then
   e.acPenaltyWarned=true
   U.log(e.log,now,'WARN',string.format('limites de piste joueur: penalites d AC actives (roues dehors autorisees %s), coupez-les dans Content Manager pour eviter une double sanction',
    frame.allowedTyresOut~=nil and tostring(frame.allowedTyresOut) or '?'),-1)
   Incidents.message(e.incidents,'playerSanction',0,0,L.acPenaltiesOnShort)
  end
 end
 -- Beta 1.49 : annonce de l'arrêt F1 écartée dans une image déjà prise : publiée ici, à l'image suivante libre.
 -- Relecture 164d : message de la course sprint de cette image écarté par un plus important : redemandé.
 Pits.confirmSprint(e.pits,e.incidents)
 Incidents.flushHeld(e.incidents,now)
 -- Beta 1.60 : fin de l'image. Positions et verdicts des collisions, puis régulateur sans coup de frein, en dernier :
 -- il borne les ralentissements que l'app vient d'écrire devant une voiture collée.
 Blame.sample(e.blame,e,frame,now,dt)
 Blame.settle(e.blame,e,frame,now)
 Rear.govern(e.rear,e,frame,now,dt)
 -- Beta 1.64 : clignotants des IA (src/signals.lua), une fois les décalages de l'image connus.
 M.signals.decide(e,frame)
 return true
end
return M
