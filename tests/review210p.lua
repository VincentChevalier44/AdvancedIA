-- 2.1.0 (contrat Plan.v1 avec SpotterEngineer, accepté par le pilote le 15 décembre) : plan des arrêts publié
-- (src/plan.lua, src/plan_layout.lua). Journal réel du 15 décembre, 15:31:50 (règles F1 2026, course de 10 tours,
-- « fenetre d arret ajustee a la longueur de la course: 20 a 85 % (reglee 20 a 95 %) ») : « strategie: Pierre Gasly
-- (102%, 67%) plan 0 arret(s), aucun arret prevu, risque 59 % » alors que src/pits.lua lui devait l'arrêt obligatoire.
-- Chargé par tests/extended.lua.
local F=require('tests/fixture')
local C=require('src/config')
local K=C.K
local U=require('src/util')
local Pits=require('src/pits')
local Plan=require('src/plan')
local Strategy=require('src/strategy')
local Layout=require('src/plan_layout')
local tests={}
-- Disposition exacte envoyée par SpotterEngineer le 15 décembre (son lecteur est codé dessus) : même texte une fois les
-- commentaires retirés.
local REFERENCE=[[
local L={}
L.version=1
L.key='ACAdvancedIA.Bridge.Plan.v1'
L.maxCars=61
L.fields={
 {'planVersion','int'},{'serial','uint'},{'mandatoryStops','int'},
 {'totalLaps','int'},
}
L.car={
 {'valid','bool'},
 {'windowStops','int'},{'mandatoryOwed','int'},{'mandatoryLap','int'},
 {'windowFromLap','int'},{'windowToLap','int'},
 {'stopLap','int'},{'totalStops','int'},
 {'compound','string',8},{'nextCompound','string',8},
 {'wear','float'},{'wearRate','float'},{'wearLimit','float'},{'risk','float'},{'stintLaps','int'},
}
return L
]]
-- Lecture du vrai fichier de l'arbre testé (racine en tête de package.path) : io.open capturé au chargement, avant que
-- le banc ne le remplace.
local openFile=io.open
local function source(path)
 local root=package.path:match('^([^;]+)/%?%.lua')
 local f=assert(openFile(root..'/'..path,'rb')); local s=f:read('*a'); f:close(); return s
end
-- Structure partagée simulée (valeurs nulles, comme ac.connect).
local function struct()
 local o={}
 for _,f in ipairs(Layout.fields) do o[f[1]]=f[2]=='string' and '' or f[2]=='bool' and false or 0 end
 o.cars={}
 for i=0,Layout.maxCars-1 do local c={}; for _,f in ipairs(Layout.car) do c[f[1]]=f[2]=='string' and '' or f[2]=='bool' and false or 0 end; o.cars[i]=c end
 return o
end
-- Course de 10 tours aux règles F1 2026 (un arrêt obligatoire, fenêtre 20-95 %, changement de composé), trois voitures :
-- joueur (1), IA 2 et 3 (3 = « Pierre Gasly »). Meneur : voiture 2 ; la 3 est à 0,3 tour derrière.
local GAP=0.3
local function scene()
 local e,f=F.scene('C',3); local p=e.run
 p.mandatoryStops=1; p.pitWindowOpenPct=20; p.pitWindowClosePct=95; p.pitCompoundChange=true; p.pitTyres=true; p.pitMessage=false
 f.sessionLaps=10; f.timedRace=false; f.sessionMinutes=0; f.pitWindowStart=0; f.pitWindowEnd=0; f.started=true; f.length=10000
 e.pits=Pits.new()
 for i=1,f.count do f.cars[i].bestLap=0; e.commands[i].stratPlanAt=-1; e.commands[i].stratLaps=0 end
 return e,f,p
end
-- Meneur juste après avoir bouclé lead tours ; voiture 3 à GAP tour derrière, joueur à 0,6.
local function at(f,lead)
 f.leaderLaps=lead
 local function put(i,d) local a=f.cars[i]; a.lap=math.floor(d); a.spline=d-math.floor(d); a.splineValid=true end
 put(2,lead+0.01); put(3,lead+0.01-GAP); put(1,lead+0.01-0.6)
end
local function step(e,f,p,now) Pits.update(e.pits,f,e.commands,p,'C',now,1,nil,false) end
local function gasly(e,f)
 local a=f.cars[3]
 a.tyresKnown=true; a.compoundIndex=1; a.dryCompounds={[0]=true,[1]=true}; a.dryList={0,1}; a.tyreNames={[0]='C4',[1]='C5'}
 a.wearKnown=true; a.tyreWear={0.05,0.06,0.04,0.05}
 local st=e.strategy.cars[3]; st.planned=true; st.stops=0; st.nextLap=-1; st.wearRate=0.012; st.wearLaps=2; st.wearLimitNow=0.33
 e.strategy.wearTrust='trusted'; e.states[3].persona.strategyRisk=0.59
 return a
end

tests.LOCK_PLAN_LAYOUT_210=function()
 local text=source('src/plan_layout.lua')
 local kept={}
 for line in (text:gsub('\r\n','\n')..''):gmatch('([^\n]*)\n') do if not line:match('^%s*%-%-') then kept[#kept+1]=line end end
 local code=table.concat(kept,'\n')
 assert(not code:find('require',1,true) and not code:find('ac.',1,true),'standalone: no require, no CSP call')
 assert(table.concat(kept,'\n')..'\n'==REFERENCE,'same fields, order and types as the SpotterEngineer reader')
 -- Module chargé (celui de l'arbre testé) : mêmes champs, même ordre, mêmes types que la référence.
 local ref=assert(loadstring(REFERENCE))()
 local function same(x,y) if #x~=#y then return false end for k=1,#x do local a,b=x[k],y[k]; if a[1]~=b[1] or a[2]~=b[2] or a[3]~=b[3] then return false end end return true end
 assert(same(Layout.fields,ref.fields) and same(Layout.car,ref.car),'loaded layout: same order and types')
 assert(Layout.version==1 and Layout.key=='ACAdvancedIA.Bridge.Plan.v1' and Layout.maxCars==61,'key, version, cars')
 local bridge=require('src/bridge_layout')
 assert(bridge.version==2 and bridge.dataKey=='ACAdvancedIA.Bridge.Data.v2' and Layout.maxCars==bridge.maxCars,'bridge v2 untouched, same car indices')
 for _,f in ipairs(Layout.car) do assert(f[1]~='' and (f[2]~='string' or f[3]==8),'string8 fields') end
end

-- Journal de 15:31 : plan de la stratégie à 0 arrêt, arrêt obligatoire dû : publié (dû, tour d'appel, prochain arrêt,
-- total), composés, usure, risque, fenêtre en tours de la voiture.
tests.LOCK_PLAN_MANDATORY_PUBLISHED_210=function()
 local e,f,p=scene(); gasly(e,f)
 at(f,1); step(e,f,p,100)
 assert(e.pits.state=='pending' and math.abs(e.pits.open-0.2)<1e-9 and math.abs(e.pits.close-0.85)<1e-9,'window 20 to 85 % as in the journal')
 local b,out=Plan.new(),struct()
 assert(Plan.publish(b,out,e,f),'written')
 assert(out.planVersion==1 and out.serial==1 and out.mandatoryStops==1 and out.totalLaps==10,'header')
 local c=out.cars[2]
 assert(c.valid and c.windowStops==0 and c.mandatoryOwed==1,'stop owed')
 assert(c.mandatoryLap>=2 and c.stopLap==c.mandatoryLap and c.totalStops==1,'owed stop published although the strategy plans 0 stops ('..c.mandatoryLap..','..c.stopLap..','..c.totalStops..')')
 assert(c.compound=='C5' and c.nextCompound=='C4','compounds: fitted and the other dry one (F1)')
 assert(math.abs(c.wear-6)<1e-6 and math.abs(c.wearRate-1.2)<1e-6 and math.abs(c.wearLimit-33)<1e-6 and math.abs(c.risk-59)<1e-6,'percent values')
 -- Fenêtre : le meneur boucle 2 tours à l'ouverture (20 % de 10), 8 au dernier pas ouvert (85 %) ; voiture 3 à 0,3 tour.
 local lead=out.cars[1]
 assert(lead.windowFromLap==3 and lead.windowToLap==9,'leader: laps 3 to 9 ('..lead.windowFromLap..'-'..lead.windowToLap..')')
 assert(c.windowFromLap==2 and c.windowToLap==8,'car 0.3 lap behind: laps 2 to 8 ('..c.windowFromLap..'-'..c.windowToLap..')')
 -- Joueur : dû et fenêtre publiés, rien de la stratégie des IA.
 local me=out.cars[0]
 assert(me.mandatoryOwed==1 and me.mandatoryLap==-1 and me.stopLap==-1 and me.totalStops==1 and me.nextCompound=='' and me.risk==-1 and me.wearLimit==-1,'player')
 -- Le tour publié avant l'ouverture est celui de l'appel réel (même graine) : la voiture est appelée pendant ce tour.
 local published=c.mandatoryLap
 local u=U.unit(1,3,K.pitSalt)
 local target=math.min(0.2+(0.85-0.2)*K.pitSpread*u,e.pits.callBy)
 local called=nil
 for lead2=2,9 do
  at(f,lead2); step(e,f,p,100+lead2)
  if e.pits.state=='open' and called==nil then assert(math.abs(e.pits.cars[3].mandAt-target)<1e-9,'open: same call point as estimated') end
  if e.commands[3].rulePit and called==nil then called=f.cars[3].lap+1 end
 end
 assert(called==published,'called during the published lap ('..tostring(called)..' / '..published..')')
end

-- Course au temps (60 min, tours de 110 s) : fenêtre et tour d'appel estimés au temps au tour de la voiture ; le tour
-- publié avant l'ouverture est celui de l'appel réel ; tours prévus du meneur jusqu'à la ligne après la fin du temps.
tests.LOCK_PLAN_TIMED_RACE_210=function()
 local e,f,p=scene()
 f.sessionLaps=0; f.timedRace=true; f.sessionMinutes=60; f.length=50000
 local LAP=110
 local function clock(T)
  f.left=3600-T; at(f,T/LAP-0.01); f.leaderLaps=math.floor(T/LAP)
  for i=1,f.count do f.cars[i].bestLap=LAP; e.pits.cars[i].lapTime=LAP end
 end
 clock(330); step(e,f,p,100); clock(330)
 require('src/engine').raceInfo(e,f)
 assert(e.pits.state=='pending' and math.abs(e.pits.open-0.2)<1e-9 and math.abs(e.pits.close-0.95)<1e-9,'window 20 to 95 % ('..e.pits.state..')')
 local b,out=Plan.new(),struct(); Plan.publish(b,out,e,f)
 assert(out.mandatoryStops==1 and out.totalLaps==33,'leader: 32 laps in the hour, then the line after the time: 33 ('..out.totalLaps..')')
 local lead,c=out.cars[1],out.cars[2]
 assert(lead.windowFromLap==7 and lead.windowToLap==31,'leader: laps 7 to 31 ('..lead.windowFromLap..'-'..lead.windowToLap..')')
 assert(c.windowFromLap==7 and c.windowToLap==30,'car 0.3 lap behind: laps 7 to 30 ('..c.windowFromLap..'-'..c.windowToLap..')')
 local published=c.mandatoryLap
 assert(published>=7 and published<=31 and c.stopLap==published,'call lap inside the window ('..published..')')
 local called=nil
 for T=335,3400,5 do
  clock(T); step(e,f,p,100+T)
  if e.commands[3].rulePit and called==nil then called=f.cars[3].lap+1 end
 end
 assert(called==published,'called during the published lap ('..tostring(called)..' / '..published..')')
 -- Temps au tour inconnu : -1, jamais un tour inventé.
 local e2,f2,p2=scene(); f2.sessionLaps=0; f2.timedRace=true; f2.sessionMinutes=60; f2.left=3270; at(f2,3); step(e2,f2,p2,100)
 for i=1,f2.count do e2.pits.cars[i].lapTime=0 end
 local b2,out2=Plan.new(),struct(); Plan.publish(b2,out2,e2,f2)
 assert(out2.cars[2].windowFromLap==-1 and out2.cars[2].windowToLap==-1 and out2.cars[2].mandatoryLap==-1,'unknown lap time: -1')
end

-- Seuil d'usure en vigueur : gardé par le vrai plan de la stratégie (src/strategy.lua), publié en pourcentage.
tests.LOCK_PLAN_WEAR_LIMIT_210=function()
 local e,f,p=scene(); gasly(e,f)
 at(f,1); step(e,f,p,100)
 local st=e.strategy.cars[3]; st.wearLimitNow=-1; st.lap=-1; st.replan=true
 Strategy.update(e.strategy,e,f,100,1/60)
 local base=st.wearBaseNow
 local want=U.clamp(base*(1+(0.59-0.5)*K.strategyRiskWear),K.strategyWearMin,K.strategyWearMax)
 assert(base>0 and math.abs(st.wearLimitNow-want)<1e-9,'threshold kept by the plan ('..tostring(st.wearLimitNow)..' / '..want..')')
 local b,out=Plan.new(),struct(); Plan.publish(b,out,e,f)
 assert(math.abs(out.cars[2].wearLimit-want*100)<1e-6,'published in percent')
end

-- Arrêt prévu par la stratégie et arrêt obligatoire : jamais comptés deux fois ; prochain arrêt = le plus tôt ; arrêt
-- prévu appelé au tour qui suit nextLap tours bouclés.
tests.LOCK_PLAN_TOTAL_NOT_DOUBLE_210=function()
 local e,f,p=scene(); gasly(e,f)
 at(f,1); step(e,f,p,100)
 local st=e.strategy.cars[3]; st.stops=1; st.nextLap=1
 e.pits.cars[3].stops=1
 local b,out=Plan.new(),struct(); Plan.publish(b,out,e,f)
 local c=out.cars[2]
 assert(c.totalStops==2,'one made + max(1 planned, 1 owed) ('..c.totalStops..')')
 assert(c.stopLap==math.min(2,c.mandatoryLap),'earliest: planned stop called on lap nextLap+1')
 st.stops=2; st.nextLap=5; e.pits.cars[3].stops=0
 b.checkAt=-math.huge; Plan.publish(b,out,e,f)
 assert(out.cars[2].totalStops==2,'two planned, one owed: two')
 e.commands[3].stratLaps=4; b.checkAt=-math.huge; Plan.publish(b,out,e,f); assert(out.cars[2].stintLaps==4,'stint laps')
 e.commands[3].stratLaps=0; b.checkAt=-math.huge; Plan.publish(b,out,e,f); assert(out.cars[2].stintLaps==-1,'0 means none: -1')
 -- Appel en cours : tour en cours.
 e.pits.cars[3].wanted=true; b.checkAt=-math.huge; Plan.publish(b,out,e,f)
 assert(out.cars[2].stopLap==f.cars[3].lap+1,'pending call: current lap')
end

-- Règle sans objet (aucun arrêt obligatoire, course sprint levée, hors course) : 0 dans l'en-tête, -1 par voiture.
tests.LOCK_PLAN_RULE_OFF_210=function()
 local e,f,p=scene(); gasly(e,f); p.mandatoryStops=0
 at(f,1); step(e,f,p,100)
 local b,out=Plan.new(),struct(); Plan.publish(b,out,e,f)
 local c=out.cars[2]
 assert(out.mandatoryStops==0 and c.mandatoryOwed==-1 and c.mandatoryLap==-1 and c.windowFromLap==-1 and c.windowToLap==-1,'no rule')
 assert(c.totalStops==0 and c.stopLap==-1,'strategy plan of 0 stops still published')
 local e2,f2,p2=scene(); gasly(e2,f2); at(f2,1); step(e2,f2,p2,100); e2.pits.waived=true
 local b2,out2=Plan.new(),struct(); Plan.publish(b2,out2,e2,f2)
 assert(out2.mandatoryStops==0 and out2.cars[2].mandatoryOwed==-1,'waived (sprint, short or wet race)')
 local e3,f3,p3=scene(); gasly(e3,f3); at(f3,1); step(e3,f3,p3,100); e3.profile='P'
 local b3,out3=Plan.new(),struct(); Plan.publish(b3,out3,e3,f3)
 assert(out3.mandatoryStops==0 and out3.totalLaps==-1 and out3.cars[2].stopLap==-1 and out3.cars[2].risk==-1,'not a race')
end

-- Cadence : au plus une écriture par seconde sans changement, aussitôt (au contrôle suivant) au changement ; valeurs
-- continues jamais écrites seules ; horloge recalée ; fermeture.
tests.LOCK_PLAN_CADENCE_210=function()
 local e,f,p=scene(); local a=gasly(e,f)
 at(f,1); step(e,f,p,100)
 local b,out=Plan.new(),struct()
 e.time=100; assert(Plan.publish(b,out,e,f) and out.serial==1,'first write')
 e.time=100.1; assert(not Plan.publish(b,out,e,f),'not checked again before 0.25 s')
 a.tyreWear={0.2,0.2,0.2,0.2}
 e.time=100.5; assert(not Plan.publish(b,out,e,f) and math.abs(out.cars[2].wear-6)<1e-6,'wear alone: no write')
 e.time=101.05; assert(Plan.publish(b,out,e,f) and out.serial==2 and math.abs(out.cars[2].wear-20)<1e-6,'one write per second')
 e.pits.cars[3].windowStops=1
 e.time=101.4; assert(Plan.publish(b,out,e,f) and out.serial==3 and out.cars[2].mandatoryOwed==0,'change: written at once')
 e.commands[3].stratLaps=5
 e.time=101.7; assert(Plan.publish(b,out,e,f) and out.serial==4 and out.cars[2].stintLaps==5,'stint laps change alone: written at once')
 e.time=50; assert(Plan.publish(b,out,e,f) and out.serial==5,'clock rebased: written again')
 Plan.close(out); assert(out.planVersion==0,'closed: nothing published')
end

-- Lecture seule : commandes, arrêts et stratégie identiques après la publication.
tests.LOCK_PLAN_READ_ONLY_210=function()
 local e,f,p=scene(); gasly(e,f); at(f,3); step(e,f,p,100)
 local function dump(t,seen,depth)
  if type(t)~='table' then return tostring(t) end
  if depth>3 or seen[t] then return '<>' end
  seen[t]=true
  local keys={}; for k in pairs(t) do keys[#keys+1]=tostring(k) end; table.sort(keys)
  local out={}
  for _,k in ipairs(keys) do local v=t[k]; if v==nil then v=t[tonumber(k)] end; out[#out+1]=k..'='..dump(v,seen,depth+1) end
  return '{'..table.concat(out,',')..'}'
 end
 local before=dump({e.commands,e.pits,e.strategy,f.cars},{},0)
 local b,out=Plan.new(),struct()
 for k=0,8 do e.time=100+k*0.3; Plan.publish(b,out,e,f) end
 assert(dump({e.commands,e.pits,e.strategy,f.cars},{},0)==before,'nothing written in the engine')
end
return tests
