-- 2.0.8-test2h23 (demande du pilote du 7 décembre : « améliorer les logs pour mieux affiner les comportements et mieux
-- régler les paramètres pour tous les circuits », « exhaustif ») : bilan chiffré de chaque course, JOURNAL SEULEMENT (aucune
-- commande, aucun comportement modifié). Ce que l'audit du 7 décembre a dû recalculer à la main sur 17 replays :
--  - dépassements réels entre IA (changements de place en piste, par l'avance cumulée de chaque voiture), classés ligne
--    droite / freinage / virage ; ceux sur une voiture lente, accidentée ou hors piste comptés à part ;
--  - contacts classés : en roulant, au freinage, dans un bouchon (voiture lente ou accidentée), au départ et au premier
--    tour ; par l'arrière ou de côté ; forts (plus de K.statHardKmh km/h d'écart) ;
--  - tentatives de l'app et leurs fins ; incidents, reposes en piste, dépannages, abandons, moteurs cassés ;
--  - aspiration : temps de poussée de l'app, écart à la voiture de devant à l'arrivée au freinage ;
--  - le tout par zone du circuit (K.statZones parts égales du tour), pour voir où les choses se passent ;
--  - une ligne par course pour le fichier de bilan (src/applier.lua, logs/AdvancedIA-courses.csv).
--  - 2.1.0 (demande du pilote du 15 décembre : « bien étoffer les logs… pouvoir ensuite affiner avec précision ») : une
--    ligne par IA à l'arrivée (place au départ et à l'arrivée, meilleur tour, niveau et grip moyens écrits, allure seule
--    comparée au peloton, en virage aussi, dépassements faits et subis, contacts, incidents), puis une ligne qui relie le
--    niveau à l'allure (corrélation, pente) : ce que l'analyse des courses du 15 décembre a dû calculer à la main.
-- Coût : un passage sur les voitures toutes les K.statPeriod s (tri par insertion d'une liste presque triée), le reste sur
-- événement ; aucune table créée après M.new, sauf la table d'allure d'une voiture, une fois pour toute la vie de l'app.
-- Allure seule : voiture sans autre voiture à moins de K.statFreeGap m devant elle sur la piste (tours de retard compris),
-- vitesse rangée par tronçon de K.statPaceBin m ; à l'arrivée, chaque tronçon assez mesuré compare la vitesse moyenne de
-- l'IA à celle du peloton (moyenne des IA), pondérée par ses mesures.
-- Aucune commande, aucun comportement modifié.
local U=require('src/util')
local C=require('src/config')
local K=C.K
local M={}
M.header='date;version;circuit;ia;duree_s;depassements;ligne_droite;freinage;virage;sur_voiture_lente;tentatives;tentatives_reussies;contacts;en_roulant;au_freinage;bouchon;premier_tour;arriere;cote;forts;incidents;tete_a_queue;arrets;reposes;depannages;abandons;moteurs;poussee_s;ecart_freinage_m;mesures_ecart'
local function zoneNew() return {pass=0,att=0,ok=0,contact=0,incident=0,gapSum=0,gapN=0} end
-- Compteurs par voiture (tableaux plats, remis à zéro à chaque course).
local perCar={'grid','made','lost','cc','inc','lvS','lvN','grS','grN','kUse','kPrev','ot','bo','hurt'}
local function zero(t)
 t.started=nil; t.done=false; t.finishAt=nil; t.at=-math.huge; t.n=0; t.cars=0
 t.passLine=0; t.passBrake=0; t.passCorner=0; t.passSlow=0
 t.contacts=0; t.cRun=0; t.cBrake=0; t.cJam=0; t.cLap1=0; t.cRear=0; t.cSide=0; t.cHard=0
 t.att=0; t.attOk=0; t.incidents=0; t.spins=0; t.stops=0; t.placed=0; t.towed=0; t.retired=0; t.engines=0
 t.pushTime=0; t.gapSum=0; t.gapN=0
 t.otArm=0; t.otPass=0; t.boAtk=0; t.boDef=0; t.boPass=0; t.boHeld=0; t.aeN=0; t.aeTime=0; t.aeTopS=0
 for key in pairs(t.ends) do t.ends[key]=0 end
 for i=1,K.maxCars do
  t.order[i]=0; t.d[i]=0; t.last[i]=-1; t.ok[i]=false; t.settle[i]=-math.huge; t.pos[i]=0
  t.init[i]=false; t.wasIncident[i]=false; t.towSeen[i]=nil; t.wasRetired[i]=false; t.wasBrake[i]=false; t.placeSeen[i]=nil; t.life[i]=-1
  for _,key in ipairs(perCar) do t[key][i]=0 end
  t.kPrev[i]=-1
  local pc=t.pace[i]; if pc then for k=1,#pc do pc[k]=0 end end
 end
 t.bins=0
 for z=1,K.statZones do local q=t.zones[z]; q.pass=0; q.att=0; q.ok=0; q.contact=0; q.incident=0; q.gapSum=0; q.gapN=0 end
end
function M.new()
 local t={session=-1,gen=-1,init={},order={},d={},last={},ok={},settle={},pos={},wasIncident={},towSeen={},wasRetired={},wasBrake={},placeSeen={},life={},zones={},ends={},row=nil,pace={},bins=0}
 for _,key in ipairs(perCar) do t[key]={} end
 for z=1,K.statZones do t.zones[z]=zoneNew() end
 zero(t)
 return t
end
function M.reset(t) zero(t); t.row=nil end
-- Zone du circuit (1 à K.statZones) d'une progression sur le tour (0 à 1).
function M.zone(spline)
 local z=math.floor((spline or 0)%1*K.statZones)+1
 return z<1 and 1 or z>K.statZones and K.statZones or z
end
local function zoneOf(t,spline) return t.zones[M.zone(spline)] end
-- Horloges décalées (course de plus de 24 h).
function M.rebase(t,amount)
 if t.started then t.started=t.started-amount end
 if t.finishAt then t.finishAt=t.finishAt-amount end
 if U.finite(t.at) then t.at=t.at-amount end
 for i=1,K.maxCars do if U.finite(t.settle[i]) then t.settle[i]=t.settle[i]-amount end end
end
-- Fin d'une tentative de dépassement de l'app (src/director.lua) : comptée, avec sa raison et sa zone.
-- 2.1.0 (pilote, 15 déc., pack F1 2026) : Overtake Mode armé au point de détection (src/director.lua), journal seulement.
function M.overtake(t,i) if t.started and not t.done then t.otArm=t.otArm+1; if i and t.ot[i] then t.ot[i]=t.ot[i]+1 end end end
-- 2.1.0 (règles F1 2026, 15 déc.) : bouton Boost des IA (src/director.lua), en attaque ou en défense (journal seulement).
-- 2.1.0 (règles F1 2026, 16 déc.) : mode ligne droite simulé (src/engine.lua) : passages, durée, vitesse de pointe.
function M.aero(t,_,seconds,top)
 if not t.started or t.done then return end
 t.aeN=t.aeN+1; t.aeTime=t.aeTime+math.max(seconds or 0,0); t.aeTopS=t.aeTopS+(top or 0)
end
function M.boost(t,i,attack)
 if not t.started or t.done then return end
 if attack then t.boAtk=t.boAtk+1 else t.boDef=t.boDef+1 end
 if t.bo[i] then t.bo[i]=t.bo[i]+1 end
end
function M.attempt(t,spline,reason)
 if not t.started or t.done then return end
 t.att=t.att+1; t.ends[reason]=(t.ends[reason] or 0)+1
 local q=zoneOf(t,spline); q.att=q.att+1
 if reason=='clear' or reason=='chain' then t.attOk=t.attOk+1; q.ok=q.ok+1 end
end
-- Contact entre deux voitures (src/engine.lua, une fois par paire et par K.contactLogPeriod s).
function M.contact(t,e,frame,i,j,now)
 if not t.started or t.done then return end
 local a,b=frame.cars[i],frame.cars[j]
 local ia,ib=e.incidents.cars[i],e.incidents.cars[j]
 t.contacts=t.contacts+1
 t.cc[i]=t.cc[i]+1; t.cc[j]=t.cc[j]+1
 local q=zoneOf(t,a.spline); q.contact=q.contact+1
 local closing=math.abs((a.kmh or 0)-(b.kmh or 0))
 if closing>K.statHardKmh then t.cHard=t.cHard+1 end
 local lateral=math.abs((b.x-a.x)*(-a.lz)+(b.z-a.z)*a.lx)
 if lateral>=((a.width or 2)+(b.width or 2))*0.5 then t.cSide=t.cSide+1 else t.cRear=t.cRear+1 end
 if e.incidents.hotspotPause==true or now-t.started<K.statLap1 then t.cLap1=t.cLap1+1
 elseif (ia and ia.incident) or (ib and ib.incident) or math.min(a.kmh or 0,b.kmh or 0)<K.statJamKmh then t.cJam=t.cJam+1
 elseif (a.brake or 0)>K.ruleBrake or (b.brake or 0)>K.ruleBrake then t.cBrake=t.cBrake+1
 else t.cRun=t.cRun+1 end
end
-- Dépassement réel : x passe devant y dans l'ordre de l'avance cumulée.
local function passed(t,e,frame,x,y,now)
 if now<t.settle[x] or now<t.settle[y] then return end
 -- 2.1.0 (pilote, 15 déc., F1 2026) : dépassement fait avec l'Overtake Mode armé (journal seulement).
 if e.states[x] and e.states[x].overtakeArmed then t.otPass=t.otPass+1 end
 -- Boost : dépassement fait pendant un Boost (ou dans les K.boostPass s après), défense avec Boost tout de même perdue.
 if e.states[x] and now-(e.states[x].boostAt or -math.huge)<=K.boostTime+K.boostPass then t.boPass=t.boPass+1 end
 if e.states[y] and now-(e.states[y].boostAt or -math.huge)<=K.boostTime+K.boostPass then t.boHeld=t.boHeld+1 end
 local a,b=frame.cars[x],frame.cars[y]
 local iy=e.incidents.cars[y]
 -- Voiture doublée accidentée, hors piste, presque arrêtée, ou bien plus lente qu'une voiture lancée : comptée à part
 -- (jamais un duel à basse vitesse dans une chicane : première course en jeu, 35 « lentes » pour 47 dépassements).
 if (iy and iy.incident) or b.offtrack or a.offtrack or (b.kmh or 0)<K.statJamKmh or (a.kmh or 0)>=K.statSlowKmh and (b.kmh or 0)<(a.kmh or 0)*K.statSlowShare then t.passSlow=t.passSlow+1; return end
 t.made[x]=t.made[x]+1; t.lost[y]=t.lost[y]+1
 local q=zoneOf(t,a.spline); q.pass=q.pass+1
 if (a.brake or 0)>K.ruleBrake or (b.brake or 0)>K.ruleBrake then t.passBrake=t.passBrake+1
 elseif (a.corner or 1)<K.passCornerC then t.passCorner=t.passCorner+1
 else t.passLine=t.passLine+1 end
end
-- 2.1.0 : une ligne par IA, puis le lien niveau / allure (voir l'en-tête).
local function lapText(s) if not U.finite(s) or s<=0 then return '-' end local m=math.floor(s/60); return string.format('%d:%06.3f',m,s-m*60) end
local function placeText(p) return (p or 0)>0 and string.format('P%d',p) or '-' end
-- Indice d'allure seule de la voiture i (1 = allure du peloton) sur tous les tronçons, et sur les virages seulement ;
-- nil : pas assez mesuré.
local function paceOf(t,i,fs,fc,top)
 local pc=t.pace[i]; if not pc then return nil,nil,0 end
 local num,den,cn,cd=0,0,0,0
 for b=1,t.bins do
  local n=pc[2*b]
  if n>=K.statPaceMin and fc[b]>=K.statPaceCars then
   local f=fs[b]/fc[b]
   if f>0 then
    local r=pc[2*b-1]/n/f
    num=num+r*n; den=den+n
    if f<top*K.statCornerShare then cn=cn+r*n; cd=cd+n end
   end
  end
 end
 return den>0 and num/den or nil,cd>0 and cn/cd or nil,den
end
local function driverLines(t,e,frame,now)
 local log=e.log; local bins=t.bins
 local fs,fc=t.fieldS or {},t.fieldC or {}; t.fieldS=fs; t.fieldC=fc
 for b=1,bins do fs[b]=0; fc[b]=0 end
 local top=0
 for i=1,frame.count do
  local pc=t.pace[i]
  if pc and bins>0 then for b=1,bins do local n=pc[2*b]; if n>=K.statPaceMin then fs[b]=fs[b]+pc[2*b-1]/n; fc[b]=fc[b]+1 end end end
 end
 for b=1,bins do if fc[b]>=K.statPaceCars then top=math.max(top,fs[b]/fc[b]) end end
 local list=t.drvList or {}; t.drvList=list
 for k=#list,1,-1 do list[k]=nil end
 for i=1,frame.count do
  local a=frame.cars[i]
  if a and a.valid and not a.player and not a.safetyCar and t.init[i] then list[#list+1]=i end
 end
 table.sort(list,function(x,y)
  local px,py=frame.cars[x].position or 0,frame.cars[y].position or 0
  if (px>0)~=(py>0) then return px>0 end
  if px~=py then return px<py end
  return x<y
 end)
 local sx,sy,sxx,syy,sxy,m=0,0,0,0,0,0
 local lo,hi=math.huge,-math.huge
 for _,i in ipairs(list) do
  local a=frame.cars[i]
  local lv=t.lvN[i]>0 and t.lvS[i]/t.lvN[i]*100 or nil
  local gr=t.grN[i]>0 and t.grS[i]/t.grN[i]*100 or nil
  local pace,corner,count=paceOf(t,i,fs,fc,top)
  U.log(log,now,'INFO',string.format('bilan pilote: %s depart %s arrivee %s, meilleur tour %s, niveau ecrit %s, grip ecrit %s, allure seule %s (virages %s, %d mesures), depassements faits %d subis %d, contacts %d, incidents %d, batterie deployee %s, overtake arme %d, boost %d%s',
   a.baseName or a.name or '?',placeText(t.grid[i]),placeText(a.position),lapText(a.bestLap),lv and string.format('%.1f%%',lv) or '-',gr and string.format('%.1f%%',gr) or '-',
   pace and string.format('%+.2f%%',(pace-1)*100) or '-',corner and string.format('%+.2f%%',(corner-1)*100) or '-',count,t.made[i],t.lost[i],t.cc[i],t.inc[i],t.kPrev[i]>=0 and string.format('%.0f%%',t.kUse[i]*100) or '-',t.ot[i],t.bo[i],t.hurt[i]>0 and string.format(', abimee a %.0f s',t.hurt[i]) or ''),i)
  if lv and pace and t.hurt[i]==0 then
   local y=(pace-1)*100
   sx=sx+lv; sy=sy+y; sxx=sxx+lv*lv; syy=syy+y*y; sxy=sxy+lv*y; m=m+1; lo=math.min(lo,lv); hi=math.max(hi,lv)
  end
 end
 local vx=m>0 and sxx-sx*sx/m or 0; local vy=m>0 and syy-sy*sy/m or 0
 if m>=3 and vx>1e-6 and vy>1e-9 then
  local cov=sxy-sx*sy/m
  U.log(log,now,'INFO',string.format('bilan niveau et allure: correlation %.2f sur %d IA, pente %+.3f%% d allure par point de niveau, niveaux ecrits %.1f-%.1f%%',cov/math.sqrt(vx*vy),m,cov/vx,lo,hi),-1)
 else
  U.log(log,now,'INFO',string.format('bilan niveau et allure: non mesurable (%d IA mesurees, niveaux ecrits %s)',m,m>0 and string.format('%.1f-%.1f%%',lo,hi) or '-'),-1)
 end
end
-- Bilan écrit au journal et ligne du fichier de bilan (t.row, prise par AdvancedIA.lua).
local function finish(t,e,frame,now,why)
 if t.done or not t.started then return end
 t.done=true
 local log=e.log; local length=frame.length or 0
 -- Toutes les lignes du bilan dans la même seconde ; à un changement de session : trois lignes seulement, sans toucher à la
 -- réserve de lignes du début de session (LOCK_LOG_SESSION_START_206).
 local full=why~='session changee'
 if full then U.logBurst(log,now,2,K.statZones+14+frame.count) end
 local total=t.passLine+t.passBrake+t.passCorner
 -- Durée : jusqu'au dernier passage sur les voitures (le moteur ne passe plus ici une fois la session finie).
 local duration=math.max(0,(t.finishAt or (U.finite(t.at) and t.at) or now)-t.started)
 local gap=t.gapN>0 and t.gapSum/t.gapN or 0
 U.log(log,now,'INFO',string.format('bilan de course (%s): %s, %d IA, %.0f s | depassements reels %d (ligne droite %d, freinage %d, virage %d ; %d dans un bouchon ou sur voiture accidentee) | tentatives de l app %d (reussies %d)',
  why,tostring(frame.track or '?'),t.cars,duration,total,t.passLine,t.passBrake,t.passCorner,t.passSlow,t.att,t.attOk),-1)
 U.log(log,now,'INFO',string.format('bilan des contacts: %d (en roulant %d, au freinage %d, bouchon %d, depart et premier tour %d ; par l arriere %d, de cote %d, a plus de %d km/h %d)',
  t.contacts,t.cRun,t.cBrake,t.cJam,t.cLap1,t.cRear,t.cSide,K.statHardKmh,t.cHard),-1)
 U.log(log,now,'INFO',string.format('bilan des incidents: %d (tete-a-queue %d, arrets %d), reposes en piste %d, depannages %d, abandons %d, moteurs casses %d | aspiration de l app: poussee %.0f s, ecart a l arrivee au freinage %.1f m (%d mesures)',
  t.incidents,t.spins,t.stops,t.placed,t.towed,t.retired,t.engines,t.pushTime,gap,t.gapN),-1)
 if t.otArm>0 then U.log(log,now,'INFO',string.format('bilan overtake mode: arme %d fois, depassements faits arme %d',t.otArm,t.otPass),-1) end
 if t.aeN>0 then U.log(log,now,'INFO',string.format('bilan aero ligne droite: %d passages, %.0f s en mode ligne droite, vitesse de pointe moyenne %.0f km/h',t.aeN,t.aeTime,t.aeTopS/t.aeN),-1) end
 if t.boAtk+t.boDef>0 then U.log(log,now,'INFO',string.format('bilan boost: attaque %d, defense %d, depassements faits avec boost %d, subis malgre un boost %d',t.boAtk,t.boDef,t.boPass,t.boHeld),-1) end
 for z=1,full and K.statZones or 0 do
  local q=t.zones[z]
  if q.pass+q.att+q.contact+q.incident+q.gapN>0 then
   U.log(log,now,'INFO',string.format('bilan zone %d (%.0f-%.0f m): depassements %d, tentatives %d (reussies %d), contacts %d, incidents %d, ecart au freinage %.1f m (%d)',
    z,(z-1)/K.statZones*length,z/K.statZones*length,q.pass,q.att,q.ok,q.contact,q.incident,q.gapN>0 and q.gapSum/q.gapN or 0,q.gapN),-1)
  end
 end
 -- Une seule ligne, raisons triées (course du 7 décembre : une ligne par raison, une partie perdue par la limite de lignes
 -- par seconde du journal : 16 fins comptées sur 39 tentatives).
 local names={}
 for reason,n in pairs(t.ends) do if n>0 then names[#names+1]=reason end end
 table.sort(names)
 for k=1,#names do names[k]=names[k]..' '..t.ends[names[k]] end
 if full and #names>0 then U.log(log,now,'INFO','bilan des fins de tentative: '..table.concat(names,', '),-1) end
 if full then driverLines(t,e,frame,now) end
 t.row=string.format('{date};%s;%s;%d;%.0f;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%.0f;%.1f;%d',
  tostring(C.release or '?'),tostring(frame.track or '?'):gsub('[;\r\n]',' '),t.cars,duration,total,t.passLine,t.passBrake,t.passCorner,t.passSlow,t.att,t.attOk,
  t.contacts,t.cRun,t.cBrake,t.cJam,t.cLap1,t.cRear,t.cSide,t.cHard,t.incidents,t.spins,t.stops,t.placed,t.towed,t.retired,t.engines,t.pushTime,gap,t.gapN)
end
-- Course interrompue (déchargement de l'app, sortie du jeu) : bilan de ce qui a été roulé.
function M.flush(t,e,frame,now,why) if t.started and not t.done and frame then finish(t,e,frame,now,why or 'interrompue') end end
function M.update(t,e,frame,now)
 if not K.raceStats then return end
 local gen=e.raceGen or 0
 if frame.session~=t.session or gen~=t.gen then
  if t.started and not t.done then finish(t,e,frame,now,'session changee') end
  zero(t); t.session=frame.session; t.gen=gen
 end
 if e.profile~='C' or frame.online or frame.replay or frame.paused or not frame.started then return end
 if not t.started then t.started=now end
 if t.done then return end
 if now-t.at<K.statPeriod then return end
 local period=U.finite(t.at) and math.min(now-t.at,1) or 0
 t.at=now
 local length=frame.length or 0
 local order,d,last,ok=t.order,t.d,t.last,t.ok
 local running,finished=0,false
 for i=1,frame.count do
  local a=frame.cars[i]
  local racing=a.valid and a.control and not a.player and not a.safetyCar
  if racing and a.finished then finished=true end
  local on=racing and not a.pit and not a.finished and a.splineValid
  if on then
   running=running+1
   local step=last[i]>=0 and U.spline(a.spline-last[i]) or 0
   if not ok[i] or math.abs(step)>K.statJump then
    -- Entrée en piste, sortie des stands, repose ou dépannage : avance recalée, dépassements ignorés K.statSettle s.
    -- Jamais le compteur de tours d'AC (il ne change pas au même instant que la progression sur le tour) : au départ,
    -- la grille est autour de la ligne (une voiture juste avant la ligne est derrière) ; ensuite, l'avance la plus
    -- proche de celle d'avant sa sortie ; app allumée en cours de course : compteur d'AC, faute de mieux.
    if t.init[i] then d[i]=a.spline+math.floor(d[i]-a.spline+0.5)
    elseif now-t.started<K.statSettle then d[i]=a.spline>0.5 and a.spline-1 or a.spline
    else d[i]=(a.lap or 0)+a.spline end
    t.init[i]=true; t.settle[i]=now+K.statSettle
    if not ok[i] then t.n=t.n+1; order[t.n]=i end
   else d[i]=d[i]+step end
   last[i]=a.spline; ok[i]=true
   -- Événements de la voiture (fronts montants).
   local c=e.incidents.cars[i]; local cmd=e.commands[i]
   local inc=c~=nil and c.incident==true
   if inc and not t.wasIncident[i] then
    t.incidents=t.incidents+1; t.inc[i]=t.inc[i]+1; if c.spun then t.spins=t.spins+1 else t.stops=t.stops+1 end
    local q=zoneOf(t,a.spline); q.incident=q.incident+1
   end
   t.wasIncident[i]=inc
   if c and c.placeDone~=t.placeSeen[i] then if c.placeDone~=nil then t.placed=t.placed+1 end; t.placeSeen[i]=c.placeDone end
   local life=a.engineLeft or -1
   if life>=0 then if life<=K.brokenEngine and t.life[i]>K.brokenEngine then t.engines=t.engines+1 end; t.life[i]=life end
   if cmd and (cmd.towPush or 0)>0 then t.pushTime=t.pushTime+period end
  elseif ok[i] then ok[i]=false; last[i]=-1 end
  -- Dépannages et abandons : comptés pour toute IA en course, en piste ou déjà à son stand (course du 7 décembre, 19:47 :
  -- deux abandons, bilan à 0 : l'IA était lue à son stand à l'image suivante).
  if racing then
   local cmd=e.commands[i]; local st=e.states[i]
   -- 2.0.9.1 (course du pilote du 10 décembre : une IA dépannée à son stand, bilan à 0) : la demande de dépannage ne dure
   -- qu'une image et le bilan ne passe que toutes les K.statPeriod s ; compté sur le nombre de dépannages faits par
   -- l'applicateur (cmd.recoveries, src/applier.lua), jamais manqué. Premier passage : valeur de départ, rien de compté.
   local done=cmd and cmd.recoveries or 0
   if t.towSeen[i]~=nil and done>t.towSeen[i] then t.towed=t.towed+done-t.towSeen[i] end
   t.towSeen[i]=done
   local ret=st~=nil and (st.retired==true or st.retirePending~=nil)
   if ret and not t.wasRetired[i] then t.retired=t.retired+1 end
   t.wasRetired[i]=ret
  end
 end
 if running>t.cars then t.cars=running end
 -- Liste des voitures en piste compactée, puis triée par avance décroissante (insertion : presque triée d'une fois sur
 -- l'autre) ; chaque échange est un changement de place.
 local n=0
 for k=1,t.n do local i=order[k]; if ok[i] then n=n+1; order[n]=i end end
 for k=n+1,t.n do order[k]=0 end
 t.n=n
 for k=2,n do
  local x=order[k]; local j=k-1
  while j>=1 and d[order[j]]<d[x] do
   passed(t,e,frame,x,order[j],now)
   order[j+1]=order[j]; j=j-1
  end
  order[j+1]=x
 end
 -- Écart à la voiture de devant à l'arrivée au freinage (front montant de la pédale, à grande vitesse).
 for k=1,n do
  local i=order[k]; local a=frame.cars[i]
  local braking=(a.brake or 0)>=K.statBrakePedal
  if braking and not t.wasBrake[i] and (a.kmh or 0)>=K.statBrakeKmh and k>1 and length>0 then
   local gap=(d[order[k-1]]-d[i])*length
   if gap>0 and gap<=K.statGapMax then
    t.gapSum=t.gapSum+gap; t.gapN=t.gapN+1
    local q=zoneOf(t,a.spline); q.gapSum=q.gapSum+gap; q.gapN=q.gapN+1
   end
  end
  t.wasBrake[i]=braking
 end
 -- 2.1.0 : place au départ (première place lue), niveau et grip écrits par l'app, allure seule (voir l'en-tête) ; jamais
 -- hors piste, dans un incident ou sous une limite de vitesse (voiture de sécurité, drapeaux), ni pendant le premier tour.
 local bins=t.bins
 if bins==0 and length>0 then bins=math.min(K.statPaceBins,math.max(1,math.floor(length/K.statPaceBin+0.5))); t.bins=bins end
 local settled=now-t.started>=K.statLap1
 for k=1,n do
  local i=order[k]; local a=frame.cars[i]; local cmd=e.commands[i]
  if t.grid[i]==0 and (a.position or 0)>0 then t.grid[i]=a.position end
  -- Batterie (KERS/ERS) : baisses de charge additionnées (déploiement net entre deux lectures, src/snapshot.lua).
  local kc=a.kers or -1
  if kc>=0 then if t.kPrev[i]>=0 and kc<t.kPrev[i] then t.kUse[i]=t.kUse[i]+t.kPrev[i]-kc end; t.kPrev[i]=kc end
  if cmd and cmd.active and U.finite(cmd.levelOut) then
   t.lvS[i]=t.lvS[i]+cmd.levelOut; t.lvN[i]=t.lvN[i]+1
   t.grS[i]=t.grS[i]+(U.finite(cmd.gripOut) and cmd.gripOut or K.gripBase)/K.gripBase; t.grN[i]=t.grN[i]+1
  end
  local c=e.incidents.cars[i]
  -- Melbourne (16 déc., décision du pilote) : voiture abîmée (accident, dégâts au-delà du seuil, appel aux stands pour
  -- dégâts) : plus aucune mesure d'allure, hors du lien niveau / allure ; heure notée au bilan pilote.
  if t.hurt[i]==0 then
   local dc=e.damagePit and e.damagePit.cars and e.damagePit.cars[i]
   if (c and c.incident) or (dc and (dc.overSince or dc.asked)) or (cmd and cmd.damageCalled) then t.hurt[i]=math.max(now-(t.started or now),0.1) end
  end
  local limited=cmd and ((cmd.speedLimit or math.huge)<K.unlimitedSpeed or (cmd.yellowLimit or math.huge)<K.unlimitedSpeed)
  if settled and bins>0 and t.hurt[i]==0 and not a.offtrack and not (c and c.incident) and not limited then
   local sp=a.spline%1; local free=true
   for k2=1,n do
    local j=order[k2]
    if j~=i then local ahead=(frame.cars[j].spline-sp)%1*length; if ahead>0 and ahead<K.statFreeGap then free=false; break end end
   end
   if free then
    local pc=t.pace[i]
    if not pc then pc={}; for b=1,2*K.statPaceBins do pc[b]=0 end; t.pace[i]=pc end
    local b=math.min(bins,math.floor(sp*bins)+1)
    pc[2*b-1]=pc[2*b-1]+(a.kmh or 0); pc[2*b]=pc[2*b]+1
   end
  end
 end
 -- Fin : K.statFinishWait s après la première IA arrivée (le reste du peloton finit son tour), ou plus aucune IA en piste.
 if finished and not t.finishAt then t.finishAt=now end
 if t.finishAt and (now-t.finishAt>=K.statFinishWait or running==0) then finish(t,e,frame,now,'arrivee') end
end
return M
