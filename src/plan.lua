-- 2.1.0 (contrat Plan.v1 avec SpotterEngineer, accepté par le pilote le 15 décembre 2026) : plan des arrêts publié dans
-- une structure partagée à part du pont (ac.connect, ouverte par Applier.planOpen seulement si SpotterEngineer est
-- installé), décrite par src/plan_layout.lua, identique dans l'app lectrice. Journal du 15 décembre (règles F1 2026) :
-- « plan 0 arret(s), aucun arret prevu » alors que l'arrêt obligatoire était placé par src/pits.lua sans être publié.
-- Lecture seule du moteur : rien n'est écrit dans engine, frame, les commandes ou les réglages ; aucune décision ne change.
-- Appelé à chaque image depuis le travail du pont (AdvancedIA.lua) ; calcul au plus PK.check fois par seconde ; écriture
-- (serial avancé) au plus toutes les PK.period s, et dès qu'un nombre, un tour ou un composé change.
local Layout=require('src/plan_layout')
local Bridge=require('src/bridge')
local Pits=require('src/pits')
local Strategy=require('src/strategy')
local TyresKey=require('src/tyreskey')
local M={}
M.layout=Layout
local PK={period=1,check=0.25,nameCap=8}
M.K=PK
local maxCars=Layout.maxCars
local huge=math.huge
local floor,max,min=math.floor,math.max,math.min
local EMPTY={}
local function finite(x) return type(x)=='number' and x==x and x~=huge and x~=-huge end
function M.new() return {serial=0,at=-huge,checkAt=-huge,names={},nexts={}} end
-- Fermeture (déchargement, pont coupé) : les lecteurs voient « rien de publié ».
function M.close(out) if out then out.planVersion=0 end end
-- Distance parcourue en tours (tours bouclés + position sur la spline).
local function dist(a) return (a.lap or 0)+(a.splineValid and finite(a.spline) and a.spline or 0) end
-- Tour en cours de la voiture a quand le meneur (distance lead) aura bouclé laps tours.
local function lapAtLeader(laps,a,lead) return floor(laps-(lead-dist(a))+1e-9)+1 end
-- Tour en cours de la voiture a dans dt secondes (temps au tour lapTime) ; -1 inconnu.
local function lapAtTime(dt,a,lapTime) if not (finite(lapTime) and lapTime>0) then return -1 end return floor(dist(a)+dt/lapTime+1e-9)+1 end
-- Tour en cours de la voiture a quand l'avancement de la course (unité de pits.position) atteint target.
-- Course aux tours : avancement = tours du meneur / tours de la course (le meneur passe target au premier nombre entier
-- de tours L tel que L/laps >= target, comme l'état de la fenêtre) ; course au temps : part du temps ; fenêtre de CSP :
-- instants en millisecondes.
local function lapAt(target,a,ctx)
 if not finite(target) or target<0 then return -1 end
 if ctx.lapRace and not ctx.csp then return lapAtLeader(math.ceil(target*ctx.laps-1e-9),a,ctx.lead) end
 if ctx.csp then return lapAtTime((target-ctx.position)/1000,a,ctx.lapTime) end
 if ctx.duration>0 then return lapAtTime((target-ctx.position)*ctx.duration,a,ctx.lapTime) end
 return -1
end
-- Dernier tour de la voiture dont la fin tombe encore fenêtre ouverte (fermeture à target).
local function lastLapAt(target,a,ctx)
 if not finite(target) or target<0 then return -1 end
 -- Course aux tours : ouverte tant que L/laps <= target (dernier L entier) ; le tour en cours de la voiture quand le
 -- meneur boucle ce L-ième tour se termine avant que le meneur boucle le suivant.
 if ctx.lapRace and not ctx.csp then return lapAtLeader(floor(target*ctx.laps+1e-9),a,ctx.lead) end
 local n=lapAt(target,a,ctx)
 return n>0 and n-1 or -1
end
local function name(a,index)
 if index==nil or index<0 then return '' end
 return Bridge.fit(tostring((a.tyreNames or EMPTY)[index] or index),PK.nameCap)
end
local ctx={lapRace=false,laps=0,lead=0,csp=false,position=0,duration=0,lapTime=0}
-- Calcul et écriture ; e moteur, frame image lue ; out structure ouverte. Rend vrai si le plan a été écrit.
function M.publish(b,out,e,frame)
 if not out or not e or not frame then return false end
 local now=finite(e.time) and e.time or 0
 -- Horloge recalée (pause, K.timeWrap) : contrôle aussitôt.
 if now>=b.checkAt and now<b.checkAt+PK.check then return false end
 b.checkAt=now
 local p=e.run or EMPTY
 local pits=e.pits or EMPTY
 local race=e.profile=='C' and TyresKey.raceSession(frame)
 local applies=race and pits.state~=nil and pits.state~='off' and pits.waived~=true and (p.mandatoryStops or 0)>0
 local mand=applies and floor(p.mandatoryStops) or 0
 local changed=false
 if out.mandatoryStops~=mand then out.mandatoryStops=mand; changed=true end
 local total=-1
 if race and frame.sessionLaps>0 and not frame.timedRace then total=floor(frame.sessionLaps)
 elseif race and e.race and e.race.known and finite(e.race.lapsLeft) then total=floor(Pits.leaderLaps(frame)+e.race.lapsLeft+0.5) end
 if out.totalLaps~=total then out.totalLaps=total; changed=true end
 -- Contexte de la conversion en tours (une fois par calcul, aucune table créée).
 ctx.lapRace=frame.sessionLaps>0 and not frame.timedRace; ctx.laps=frame.sessionLaps or 0
 ctx.csp=pits.csp==true; ctx.position=finite(pits.position) and pits.position or 0
 ctx.duration=(frame.sessionMinutes or 0)*60
 local count=min(floor(frame.count or 0),maxCars)
 local fcars=frame.cars or EMPTY
 local lead=0
 for i=1,count do local a=fcars[i]; if a and a.valid and not a.safetyCar then local d=dist(a); if d>lead then lead=d end end end
 ctx.lead=lead
 local pcars=pits.cars or EMPTY
 local st=e.strategy or EMPTY
 local scars=st.cars or EMPTY
 local trust=st.wearTrust
 local commands=e.commands or EMPTY
 local states=e.states or EMPTY
 local list=out.cars
 local write=changed or now<b.at or now>=b.at+PK.period
 -- Deux passes au plus : nombres et textes (qui décident de l'écriture), puis les valeurs continues (usure, risque)
 -- seulement à l'écriture.
 for pass=1,2 do
  if pass==2 and not write then break end
  for i=1,maxCars do
   local c=list[i-1]
   local a=i<=count and fcars[i] or nil
   if not a or not a.valid or a.safetyCar then
    if pass==1 and c.valid then c.valid=false; write=true end
   else
    local pc=pcars[i] or EMPTY
    local sc=scars[i] or EMPTY
    local cmd=commands[i] or EMPTY
    local ai=not a.player and race
    ctx.lapTime=pc.lapTime or 0
    if pass==1 then
     local v1,v2,v3,v4,v5,v6,v7,v8=true,floor(pc.windowStops or 0),-1,-1,-1,-1,-1,-1
     if applies then v3=max(0,mand-v2) end
     local current=(a.lap or 0)+1
     -- Arrêt obligatoire encore dû : point d'appel retenu par src/pits.lua (jamais avant le tour en cours).
     if ai and v3>0 and finite(pc.mandAt) and pc.mandAt>=0 then local n=lapAt(pc.mandAt,a,ctx); if n>0 and (total<=0 or max(n,current)<=total) then v4=max(n,current) end end
     -- Prochain arrêt : appel en cours (tour en cours), arrêt prévu par la stratégie (appelé au tour qui suit nextLap
     -- tours bouclés), arrêt obligatoire.
     local stop=-1
     if ai then
      if pc.wanted or sc.wanted or cmd.stratCalled then stop=current end
      if sc.planned and (sc.stops or -1)>0 and (sc.nextLap or -1)>=0 then local n=max(sc.nextLap+1,current); if stop<0 or n<stop then stop=n end end
      if v4>0 and (stop<0 or v4<stop) then stop=v4 end
     end
     v5=stop
     -- Arrêts faits et à venir : l'arrêt obligatoire est aligné sur l'arrêt prévu (le plus grand des deux, pas la somme).
     local planned=ai and sc.planned and finite(sc.stops) and sc.stops>=0 and sc.stops or nil
     local owed=v3>0 and v3 or 0
     if planned or owed>0 then v6=floor(pc.stops or 0)+max(planned or 0,owed) end
     -- Tours du relais visé (src/strategy.lua, remis à 0 quand il n'y en a pas).
     if ai and (cmd.stratLaps or 0)>0 then v7=floor(cmd.stratLaps) end
     local from,to=-1,-1
     if applies then from=lapAt(pits.open,a,ctx); to=lastLapAt(pits.close,a,ctx); if from<1 and to>=1 then from=1 end; if from<1 or to<from or total>0 and from>total then from,to=-1,-1 elseif total>0 then to=min(to,total) end end
     v8=from
     if c.valid~=v1 then c.valid=v1; write=true end
     if c.windowStops~=v2 then c.windowStops=v2; write=true end
     if c.mandatoryOwed~=v3 then c.mandatoryOwed=v3; write=true end
     if c.mandatoryLap~=v4 then c.mandatoryLap=v4; write=true end
     if c.stopLap~=v5 then c.stopLap=v5; write=true end
     if c.totalStops~=v6 then c.totalStops=v6; write=true end
     if c.stintLaps~=v7 then c.stintLaps=v7; write=true end
     if c.windowFromLap~=v8 then c.windowFromLap=v8; write=true end
     if c.windowToLap~=to then c.windowToLap=to; write=true end
     -- Composés (textes écrits seulement quand ils changent).
     local own=a.tyresKnown and a.compoundIndex or -1
     local nxt=-1
     if ai and v5>0 and p.pitTyres and commands[i] then nxt=Pits.compound(a,cmd,p,pc.usedDry,pc.usedCount) or -1 end
     if b.names[i]~=own or b.nexts[i]~=nxt or c.compound=='' and own>=0 then
      local n1,n2=name(a,own),name(a,nxt)
      if c.compound~=n1 then c.compound=n1; write=true end
      if c.nextCompound~=n2 then c.nextCompound=n2; write=true end
      b.names[i]=own; b.nexts[i]=nxt
     end
    else
     -- Valeurs continues : écrites avec le reste, jamais une écriture à elles seules.
     local w=Strategy.wearOf(a)
     c.wear=(w>=0 and trust~='unreliable') and w*100 or -1
     c.wearRate=(ai and (sc.wearLaps or 0)>0 and (sc.wearRate or 0)>0) and sc.wearRate*100 or -1
     c.wearLimit=(ai and finite(sc.wearLimitNow) and sc.wearLimitNow>=0) and sc.wearLimitNow*100 or -1
     local persona=(states[i] or EMPTY).persona
     c.risk=(ai and persona and finite(persona.strategyRisk)) and persona.strategyRisk*100 or -1
    end
   end
  end
 end
 if not write then return false end
 b.at=now
 b.serial=b.serial%2147483647+1
 out.serial=b.serial
 out.planVersion=Layout.version
 return true
end
return M
