-- Beta 1.59 (décision du pilote, 10 novembre) : vrais passages en piste des IA, en essais et en qualifications
-- (réglage qualiRuns, coupé par défaut). Décisions pures : demande d'arrêt (cmd.rulePit), pneus (cmd.pitCompound),
-- carburant à l'emplacement (cmd.runFuelSet) et attente à l'emplacement (cmd.pitHold), écrits par applier.
--   Qualifications : « on sort, on fait chauffer les pneus, on fait notre tour rapide, on re-rentre et on recommence » :
--     tour de sortie, un tour lancé (un second, rarement, quand le premier a été gâché), tour de rentrée, attente à
--     l'emplacement ; composé sec le plus tendre et peu de carburant ; aucun passage qui ne tiendrait plus avant le drapeau.
--   Essais : « on peut tout essayer » : pour chaque IA et chaque passage, un programme tiré au sort (simulation de
--     qualification, long relais, essai de pneus, essai de carburant, essai de réglages : rythme sorties-arrêts seulement,
--     aucune allure inventée) ; chaque passage finit aux stands, aucun ne déborde la fin de la session.
-- Un seul service par passage dans la voie des stands (règle de la 1.58, src/pits.lua : visit, laneVisit).
-- Aussi : course, entrée aux stands d'une IA sans demande de l'app (journal détaillé seulement).
local U=require('src/util')
local K=require('src/config').K
-- Relecture 1.59 : rangs des gommes partagés avec les stratégies de départ (C1 à C6, extra tendre…).
local StartVar=require('src/startvar')
local Format=require('src/qualifyingformat')
local Pits=require('src/pits')
local max,min,floor=math.max,math.min,math.floor
local M={}
local programs={'quali','long','tyre','fuel','setup'}
local programNames={quali='simulation de qualification',long='long relais',tyre='essai de pneus',fuel='essai de carburant',setup='essai de reglages',flying='tour rapide'}
local function car() return {phase='',program='',planned=0,lapStart=-1,exitAt=-math.huge,waitUntil=-math.huge,visit=-1,run=0,spoiled=false,second=false,
 stay=false,stayLogged=false,compound=-1,fuel=-1,wasBox=false,wasPit=false,identity='',lanePlanned=false,called=false} end
function M.new()
 local t={cars={},session=-1,last=-math.huge,unranked={}}
 for i=1,K.maxCars do t.cars[i]=car() end
 return t
end
function M.reset(t)
 for i=1,K.maxCars do t.cars[i]=car() end
 t.unranked={}; t.schedule=nil
 t.leftSeen=false
end
-- Tendreté d'un composé sec d'après ses noms (CSP ne la donne pas) : 0 le plus tendre ; nil inconnue.
function M.rank(a,index)
 -- Relecture 1.59 : même classement que les stratégies de départ (src/startvar.lua), Pirelli C1 à C6 compris.
 local short=a.tyreNames and a.tyreNames[index]
 if type(short)=='string' and short:upper()=='HYS' then return 0 end
 return StartVar.hardness(a,index)
end
-- Composé sec le plus tendre ; autre composé sec classé (essai de pneus, tiré au sort) ; -1 sans classement.
local function softest(a)
 if not (a.tyresKnown and a.dryCompounds) then return -1 end
 local best,bestRank=-1,math.huge
 for index=0,K.maxTyreCompounds-1 do
  if a.dryCompounds[index] then local r=M.rank(a,index); if r and r<bestRank then best,bestRank=index,r end end
 end
 return best
end
function M.sprintCompound(a,round)
 if not (a.tyresKnown and a.dryCompounds) then return -1 end
 local rank=round<3 and 4 or 3
 for index=0,K.maxTyreCompounds-1 do
  if a.dryCompounds[index] and M.rank(a,index)==rank then return index end
 end
 -- No guessed FIA sidewall colour when the mod only offers C1...C6.
 return -1
end
local function other(a,u)
 if not (a.tyresKnown and a.dryCompounds) then return -1 end
 local list={}
 for index=0,K.maxTyreCompounds-1 do if a.dryCompounds[index] and index~=a.compoundIndex and M.rank(a,index) then list[#list+1]=index end end
 if #list==0 then return -1 end
 return list[min(#list,1+floor(u*#list))]
end
local function draw(u)
 local total=0
 for _,name in ipairs(programs) do total=total+K.runsWeights[name] end
 local x=u*total
 for _,name in ipairs(programs) do x=x-K.runsWeights[name]; if x<0 then return name end end
 return programs[#programs]
end
local function between(lo,hi,u) return lo+floor(u*(hi-lo+1)) end

-- A practice run has a purpose. Give drivers different priorities within the
-- same session, keep an installation run early and leave space for a late push.
function M.practice(frame,run,previous,u,lap,risk,wet)
 local left=max(0,frame.left or 0)
 local elapsed=max(0,frame.time or 0)
 local timed=left>0 and left+elapsed>0
 local done=timed and elapsed/(left+elapsed) or min(0.95,(run-1)*0.22)
 local room=timed and left/max(lap,1) or 20
 if wet then
  if run==1 or room<4 then return 'setup' end
  return u<0.6 and 'tyre' or 'fuel'
 end
 if room<4 or done>=0.76+0.07*(risk or 0.5) then return 'quali' end
 if run==1 and done<0.22 then return u<0.72 and 'setup' or 'tyre' end
 if room>=11 and done<0.65 and previous~='long' and (u<0.48 or previous=='fuel') then return 'long' end
 if done>0.48 and previous~='quali' and u>0.63 then return 'quali' end
 if previous~='tyre' and u<0.55 then return 'tyre' end
 return previous=='fuel' and 'setup' or 'fuel'
end
function M.finish(t,e,f,now)
 if t and t.schedule and t.schedule.active and e.profile=='Q' then Format.update(t,e,f,now) end
end
-- Durée estimée d'un tour (meilleur ou dernier tour, au moins K.qualiCoolLapMin s).
-- 2.0.6 (passe 35, essais et qualifications d'un joueur du 28 novembre : « reste aux stands » à plus de 10 min de la fin,
-- le dernier tour d'AC comptant l'attente à l'emplacement ou l'arrêt d'un dépannage : plus de 377 s pour un tour de
-- 100 s ; décision du pilote du 1er décembre) : meilleur tour réel de l'IA d'abord (src/engine.lua, passe 34 : vraiment
-- roulé sous les yeux de l'app, jamais par la voie des stands), au moins K.qualiCoolLapMin s ; inconnu : comme avant.
-- 2.0.6 (passe 35b, décision du pilote du 2 décembre, Q4 « meilleur de sa classe » : IA sans tour propre de la session,
-- chaque tour lancé fini dans un tête-à-queue, restée aux stands à 14 min de la fin) : sinon le meilleur tour réel de sa
-- classe dans la session (plateau vu en plusieurs classes, e.incidents.classes, src/engine.lua), sinon celui du plateau
-- (e.bestLap.field) ; tours réels seulement (jamais par la voie des stands) ; aucun : comme avant.
local function lapTime(e,frame,a,i)
 local b=e.bestLap
 local r=b and b.cars[i]
 if r and r.id==(a.identity or a.id) and (r.best or 0)>0 then return max(K.qualiCoolLapMin,r.best) end
 if b then
  local s=e.states and e.states[i]
  if e.incidents and e.incidents.classes==2 and s and s.classified then
   local best=0
   for j=1,frame.count do
    local o=b.cars[j]; local q=e.states[j]; local c=frame.cars[j]
    if j~=i and o and (o.best or 0)>0 and q and q.classified and q.class==s.class and c and c.valid and o.id==(c.identity or c.id) and (best<=0 or o.best<best) then best=o.best end
   end
   if best>0 then return max(K.qualiCoolLapMin,best) end
  end
  if (b.field or 0)>0 then return max(K.qualiCoolLapMin,b.field) end
 end
 return max(K.qualiCoolLapMin,a.lastLap or 0,a.bestLap or 0)
end
local function name(a) return a and a.name or '?' end

local function fuelLoad(e,frame,a,i,c,real)
 local pc=e.pits and e.pits.cars[i]
 local perLap=real and Pits.consumption(e.pits,pc,frame,a,a.inPitBox) or max(pc and pc.perLap or 0,a.fuelPerLap or 0)
 c.fuel=-1
 if perLap>0 and (frame.fuelRate or 1)>0 and (a.maxFuel or 0)>0 then
  local need=(c.planned+2+K.runsFuelReserveLaps)*perLap
  if c.heavy then need=need+K.runsHeavyLaps*perLap end
  if c.program=='long' then need=need*K.runsLongFuelMargin end
  c.fuel=min(need,a.maxFuel); c.perLap=perLap
 end
end
-- Prochain passage d'une IA à son emplacement : programme, tours lancés prévus, pneus, carburant, attente. Renvoie faux
-- si plus aucun passage ne tient avant la fin de la session (l'IA reste à son stand).
local function plan(t,e,frame,a,i,c,profile,now,first)
 local seed=e.runtimeG.seed or 0
 c.run=c.run+1
 local s=e.states[i]
 local key=s.driverKey or i
 local u1,u2,u3,u4=U.unit(seed,key,K.runsSalt+c.run),U.unit(seed,key,K.runsSalt+97+c.run),U.unit(seed,key,K.runsSalt+193+c.run),U.unit(seed,key,K.runsSalt+389+c.run)
 local lap=lapTime(e,frame,a,i)
 local real=e.run.realisticPace -- 2.2.0 (correction) : option du joueur seulement, jamais allumée par un jeu de règles
 if real and lap<=K.qualiCoolLapMin then lap=max(lap,(frame.length or 0)/(e.run.series=='F1' and 51 or 42)) end
 local program=profile=='Q' and 'flying' or real and M.practice(frame,c.run,c.program,u1,lap,s.persona.strategyRisk,e.weather and e.weather.wet) or draw(u1)
 local laps=program=='flying' and 1 or program=='quali' and 1 or program=='long' and between(K.runsLongMin,K.runsLongMax,u2)
  or program=='tyre' and between(K.runsTyreMin,K.runsTyreMax,u2) or program=='fuel' and between(K.runsFuelMin,K.runsFuelMax,u2) or between(K.runsSetupMin,K.runsSetupMax,u2)
 local q=profile=='Q' and t.schedule and t.schedule.active and t.schedule or nil
 local member=q and q.rows[i]
 if member then
  local remaining=member.remaining or 0
  local budget=math.floor(remaining/(max(q.lap,lap)*1.08))-1
  if q.format=='macau' and q.heat.round==2 then laps=2
  elseif q.format=='wec' or q.format=='lemans' or q.format=='sroEndurance' or q.format=='sq' then
   laps=max(1,min(2,budget))
  end
 end
 -- Temps restant : le tour de sortie et les tours prévus doivent tenir avant le drapeau (qualifications : le dernier
 -- essai compte) ; en essais, le programme est raccourci, au moins un tour, sinon l'IA reste à son stand.
 -- 2.0.8.1 (cas turconik05 du forum, qualifications : IA ressorties après le drapeau, tour de sortie puis rentrée sans
 -- chrono ; journal 2.0.8 : « reste aux stands » à 633,8 s puis « attente 140 s » à 666,3 s) : temps restant lu à 0
 -- après un temps positif dans la même session = séance finie, plus aucun passage ; une session sans temps connu
 -- (0 dès le début) garde la règle d'avant.
 if t.leftSeen and not (frame.left and frame.left>0) then return false end
 if frame.left and frame.left>0 then
  local fit=floor(frame.left/(lap*K.runsTimeMargin))-1
  if profile=='Q' and real and not member then fit=floor(frame.left/(lap*1.08)) end
  if member then
   -- The final push lap can finish after the chequered flag if it was
   -- started before it. Budget one out lap and the preceding timed laps.
   fit=floor(min(frame.left,member.remaining)/(max(q.lap,lap)*1.08))
  end
  if fit<1 then return false end
  if laps>fit then if profile=='Q' and not member then return false end; laps=fit end
 end
 c.program=program; c.planned=laps; c.spoiled=false; c.second=false; c.redone=0
 -- Pneus : le plus tendre (qualification, simulation, carburant, réglages), un autre composé classé (essai de pneus),
 -- celui monté (long relais) ; sans classement des gommes, celui monté (une ligne par modèle).
 local compound=-1
 if member and q.format=='sq' then compound=M.sprintCompound(a,q.heat.round)
 elseif program=='tyre' then compound=other(a,u3)
 elseif program=='quali' or program=='flying' or not real and program~='long' then compound=softest(a) end
 if compound<0 and (program=='tyre' or program=='quali' or program=='flying') and a.tyresKnown and a.dryCompounds and not t.unranked[a.id or ''] then
  t.unranked[a.id or '']=true
  if e.note then e.note('INFO',string.format('passages en piste: gommes non classees pour le modele %s, pneu laisse tel quel',a.id or '?'),i) end
 end
 c.compound=compound
 -- Carburant (consommation connue seulement) : juste assez pour le passage (sortie, tours prévus, rentrée, réserve) ;
 -- essai de carburant : lourd ou léger, tiré au sort ; long relais : celui d'une course.
 -- Relecture 1.59 : consommation apprise d'abord (src/pits.lua), jamais moins que celle annoncée par CSP.
 c.heavy=program=='fuel' and u4<0.5
 fuelLoad(e,frame,a,i,c,real)
 -- Attente à l'emplacement : jamais au premier passage de la session (les sorties étalées s'en chargent).
 local wait=0
 if not first then
  if profile=='Q' then wait=K.runsBoxQMin+u3*(K.runsBoxQMax-K.runsBoxQMin) else wait=K.runsBoxPMin+u3*(K.runsBoxPMax-K.runsBoxPMin) end
  if frame.left and frame.left>0 then
   local reserve=(laps+1)*lap*K.runsTimeMargin
   if real and profile=='P' and program~='quali' then reserve=reserve+2.5*lap end
   wait=min(wait,max(0,frame.left-reserve))
  end
 end

 if member then wait=min(wait,max(0,member.remaining-max(q.lap,lap)*(laps+1)*1.08)) end
 -- Relecture 1.59 : passage prévu sous drapeau rouge ou pendant la sortie conditionnée : aucune attente ajoutée.
 local inc=e.incidents
 if inc and (inc.red or inc.gate and inc.gate[i]) then wait=0 end
 c.waitUntil=now+wait
 -- 2.0.6 (passe 35) : demande d'arrêt de l'app levée K.runsLiftLead s avant la fin de l'attente, voiture encore retenue
 -- (M.update, cmd.laneServed) ; sans attente : comme avant (levée à la sortie de l'emplacement).
 c.liftAt=wait>0 and c.waitUntil-K.runsLiftLead or nil
 if e.note then
  e.note('INFO',string.format('passage en piste: %s, %s, %d tour(s) prevu(s), pneu %s, carburant %s, attente %.0f s',name(a),programNames[program],laps,
   compound>=0 and ((a.tyreNames and a.tyreNames[compound]) or tostring(compound)) or '-',c.fuel>=0 and string.format('%.0f L',c.fuel) or '-',wait),i)
 end
 return true
end
-- Une fois par image, après src/pits.lua et la stratégie (qui remettent les demandes d'arrêt à zéro).
function M.update(e,frame,now)
 local t=e.runs; if not t then t=M.new(); e.runs=t end
 local profile=e.profile; local p=e.run
 if t.session~=frame.session or now<t.last then M.reset(t); t.session=frame.session end
 t.last=now
 -- 2.0.8.1 (cas turconik05 du forum) : un temps restant positif a été lu dans cette session (le drapeau viendra).
 if frame.left and frame.left>0 then t.leftSeen=true end
 -- Carburant d'un passage : demandé à nouveau à chaque image (jamais une valeur d'une autre session ou d'un autre profil).
 local q=Format.update(t,e,frame,now)
 for i=1,K.maxCars do
  e.commands[i].runFuelSet=-1
  if i<=frame.count then
   local r=q and q.rows[i]
   e.states[i].crewGrade=e.states[i].crew and e.states[i].crew.grade or r and r.role or Format.grade(p,e.states[i])
  end
 end
 if profile=='C' then
  -- Course : entrée aux stands d'une IA sans demande de l'app (règles, météo, stratégie, sanction, appel d'une IA lente,
  -- passage de pénalité, dépannage), au journal détaillé seulement.
  for i=1,frame.count do
   local a=frame.cars[i]; local c=t.cars[i]; local cmd=e.commands[i]
   local entered=a.pit and not c.wasPit
   c.wasPit=a.pit==true
   if entered and e.runtimeG.debugLog and frame.started and a.valid and a.control and not a.player and not a.safetyCar and not a.finished
    and not (cmd.rulePit or cmd.weatherPit or cmd.stratCalled or cmd.sanCalled or cmd.slowCalled or cmd.penaltyPass or cmd.recover) then
    U.log(e.log,now,'DEBUG',string.format('entree aux stands sans demande de l app: %s, demande d arret AC %s',name(a),a.requestingPit and 'oui' or 'non'),i)
   end
  end
  return
 end
 local inc=e.incidents
 local active=(profile=='P' or profile=='Q') and p.qualiRuns==true and not frame.online and not frame.replay
 -- Pendant les derniers tours lancés (q.finishing), les voitures éliminées ou au stand restent retenues : avant, toutes
 -- étaient relâchées à 0:00 (LOCK_RUNS_NO_RUN_AFTER_FLAG_2081).
 if profile=='Q' and frame.finished then return end
 if not active then
  for i=1,frame.count do local c=t.cars[i]; c.phase=''; c.wasBox=frame.cars[i].inPitBox==true; c.wasPit=frame.cars[i].pit==true end
  return
 end
 local calm=not inc.red and not inc.neutral
 -- Appels simultanés limités (comme en course) : les IA déjà appelées gardent leur place.
 -- Relecture 1.59 : place d'appel tenue (c.called) jusqu'à la voie des stands ; src/pits.lua remet cmd.rulePit à zéro
 -- avant ce module, donc les appels des autres modules encore en cours (IA lente, sanctions) sont comptés à part.
 local requested=0
 for i=1,frame.count do
  local a=frame.cars[i]; local c=t.cars[i]; local cmd=e.commands[i]
  if a.pit then c.called=false end
  if not a.pit and (c.called or cmd.slowCalled or cmd.sanCalled) then requested=requested+1 end
 end
 for i=1,frame.count do
  local a=frame.cars[i]; local c=t.cars[i]; local cmd=e.commands[i]
  local identity=a.identity or a.id or ''
  if c.identity~=identity then t.cars[i]=car(); c=t.cars[i]; c.identity=identity end
  if a.valid and a.control and not a.player and not a.safetyCar and not a.finished then
   local pc=e.pits.cars[i]
   local lap=a.lap or 0
   -- Un seul passage prévu par passage dans la voie des stands (même une voiture déjà à son emplacement à la première vue).
   if not a.pit then c.lanePlanned=false end
   local member=q and q.rows[i]
   if Format.gate(q,member,e,a,i,c,cmd) then
    -- Waiting at the box, or returning to it. Never hold a car in the lane.
   elseif a.inPitBox and cmd.penaltyPass then
    -- Relecture 1.59 : passage de pénalité à l'emplacement : aucun passage prévu, aucun carburant écrit.
    c.phase='box'
   elseif a.inPitBox then
    -- Arrivée à l'emplacement (un seul service par passage dans la voie des stands) : prochain passage prévu.
    local first=pc.laneVisit==nil or pc.laneVisit==pc.visit
    if not c.lanePlanned and first then
     local opening=c.phase=='' or c.formatHold==true
     c.formatHold=nil
     c.visit=pc.visit; c.lanePlanned=true
     c.stay=not plan(t,e,frame,a,i,c,profile,now,opening)
     if c.stay and not c.stayLogged then c.stayLogged=true; if e.note then e.note('INFO',string.format('passage en piste: %s reste aux stands (plus assez de temps avant la fin)',name(a)),i) end end
    end
    c.phase='box'
    if first and c.visit==pc.visit and not c.stay then
     -- Relecture 1.59 : piste mouillée ou pneus choisis par la météo : aucun composé sec imposé.
     local weatherTyres=(e.weather and e.weather.wet) or (cmd.weatherManaged and (cmd.weatherCompound or -1)>=0)
     if c.compound>=0 and c.compound~=a.compoundIndex and not weatherTyres then cmd.pitCompound=c.compound end
     if c.fuel<0 and p.realisticPace and c.planned>0 then fuelLoad(e,frame,a,i,c,true) end
     if c.fuel>=0 then cmd.runFuelSet=c.fuel; cmd.runFuelVisit=pc.visit end
    end
    if (c.stay or now<c.waitUntil) and not (q and q.scoringOnly) then cmd.pitHold=true end
    -- 2.0.6 (passe 35, mêmes essais : « emplacement de nouveau sans sortie de la voie des stands » 1 à 11 s après la fin de
    -- l'attente, sortie plus tardive) : la demande d'arrêt du tour de rentrée restait posée toute l'attente et n'était
    -- levée qu'une fois la voiture sortie de son emplacement (jusqu'à 1 s plus tard, onglet Météo coché) : AC pouvait
    -- l'arrêter de nouveau à son emplacement et la servir encore. Levée pendant les K.runsLiftLead dernières secondes de
    -- l'attente, voiture arrêtée à son emplacement et encore retenue (src/applier.lua, cmd.laneServed).
    -- 2.0.6 (passe 35b, décision du pilote du 2 décembre) : seulement une fois le service d'AC fini (réparation, plein,
    -- pneus : a.repairingNative, a.servingNative, src/snapshot.lua) ; AC encore au travail : comme avant la passe 35
    -- (levée à la sortie de l'emplacement).
    if c.liftAt and now>=c.liftAt and not c.stay and pc.laneStopped then cmd.laneServed=true end
    if a.repairingNative or a.servingNative then cmd.laneServed=false end
   elseif a.pit then
    -- Voie des stands : rien à demander (la demande d'arrêt est levée par applier une fois servie).
    if c.phase=='in' then c.phase='lane' end
   else
    -- Début de séance, voiture pas encore replacée par AC (tours de la séance d'avant) : aucun passage prévu en piste.
    if c.phase=='' and lap>0 and (frame.time or 0)<K.sessionSettle then
    elseif c.wasBox or c.wasPit or c.phase=='' then
     c.formatHold=nil

     -- Sortie des stands, ou première vue en piste : tour de sortie jusqu'à la ligne.
     if (c.phase=='' and not c.wasPit) or c.planned<1 or c.stay then
      c.visit=pc.visit
      if not plan(t,e,frame,a,i,c,profile,now,true) then
       -- AC may launch a car without ever showing it stationary in its box.
       -- Never convert a missed plan into a zero-lap qualifying run.
       c.program=profile=='Q' and 'flying' or 'setup'; c.planned=1
       c.spoiled=false; c.redone=0; c.second=false; c.perLap=nil
      end
     end
     c.stay=false; c.called=false; c.phase='out'; c.lapStart=lap; c.exitAt=now
    end
    -- Ligne passée juste après la sortie (ligne placée après la sortie des stands) : le tour de sortie continue.
    if c.phase=='out' and lap>c.lapStart and now-c.exitAt<K.qualiOutGrace then c.lapStart=lap end
    local done=c.lapStart>=0 and lap-c.lapStart or 0
    -- 2.2.0 (relecture du 22 déc.) : reposée en piste (saut) : seul le tour de sortie recommence ; un tour lancé est gâché,
    -- un tour de rentrée continue. Avant : tout le programme repartait à zéro avec le plein d'un seul passage (panne sèche).
    if a.lapValid==false then done=0
    elseif lap<c.lapStart or a.teleport and c.phase=='out' then c.lapStart=lap; c.exitAt=now; c.phase='out'; done=0
    elseif a.teleport and c.phase=='run' then c.spoiled=true end
    if c.phase=='out' and done>=1 then c.phase='run' end
    -- Tour lancé gâché (qualifications) : la voiture n'était plus lancée en piste pendant ce tour.
    if c.phase=='run' and e.quali and e.quali.active and not e.quali.push[i] then c.spoiled=true end
    if c.phase=='run' and done>=1+c.planned then
     -- Beta 1.62 (décision 3 du pilote) : dernier tour lancé fautif (src/quali.lua : limites de piste ou drapeau jaune) :
     -- toujours refait (au plus K.runsRedoMax fois par passage), sans tirage ; le temps reste au classement d'AC.
     local qc=e.quali and e.quali.cars[i]
     local faulty=profile=='Q' and (qc and (qc.faultyLap or -1)>=0 and qc.faultyLap==lap-1 or p.realisticPace and a.lastLapValid==false)
     local low=p.realisticPace and (c.perLap or 0)>0 and (a.fuel or -1)>=0 and a.fuel<c.perLap*2.15
     if low or member and (q.interval or member.remaining<max(30,q.lap*0.25) or q.format=='macau' and q.heat.round==2) then
      c.phase='in'
     elseif faulty and (c.redone or 0)<K.runsRedoMax then
      c.redone=(c.redone or 0)+1; c.planned=c.planned+1; c.spoiled=false
      if e.note then e.note('INFO',string.format('passage en piste: %s, tour rapide refait (tour fautif)',name(a)),i) end
     elseif profile=='Q' and c.spoiled and not c.second and U.unit(e.runtimeG.seed or 0,i,K.runsSalt+701+c.run)<K.runsSecondChance then
      c.second=true; c.planned=c.planned+1; c.spoiled=false
      if e.note then e.note('INFO',string.format('passage en piste: %s, second tour rapide (premier tour gache)',name(a)),i) end
     else c.phase='in' end
    end
    -- Tour de rentrée : arrêt demandé jusqu'à la voie des stands (jamais sous drapeau rouge ni neutralisation).
    if c.phase=='in' and calm then
     if c.called then cmd.rulePit=true
     elseif not cmd.rulePit and requested<K.runsConcurrent then requested=requested+1; c.called=true; cmd.rulePit=true end
    elseif c.called and not calm then c.called=false end
   end
  else c.phase='' end
  c.wasBox=a.inPitBox==true; c.wasPit=a.pit==true
 end
end
-- Relecture 1.59 : horloge du moteur recalée (src/engine.lua, M.rebase).
function M.rebase(t,amount)
 if not t then return end
 Format.rebase(t.schedule,amount)
 if t.last>-math.huge then t.last=t.last-amount end
 for _,c in ipairs(t.cars) do
  if c.exitAt>-math.huge then c.exitAt=c.exitAt-amount end
  if c.waitUntil>-math.huge then c.waitUntil=c.waitUntil-amount end
  if c.liftAt then c.liftAt=c.liftAt-amount end -- 2.0.6 (passe 35)
 end
end
return M
