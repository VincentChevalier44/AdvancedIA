-- 2.0.6 x (passe 22, course du 27 novembre sur un circuit urbain, décisions du pilote du 27 novembre) : évitement sans
-- chevauchement sans coupure du niveau, IA anormalement lente (voiture à sa hauteur, accélération franche), retraite CSP
-- dans la ligne de diagnostic, zone jaune redevenue simple, contacts répétés d'une paire coincée, lignes du début de
-- session, voiture de sécurité placée sur la grille, drapeau jaune resté affiché. Chargé par tests/extended.lua.
-- Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local J=require('src/journal')
local U=require('src/util')
local A=require('src/applier')
local K=C.K
local tests={}
-- Constantes de la passe 22 (repli : valeurs du verrou, pour qu'il échoue proprement sur un arbre plus ancien).
local SWITCH,START_TIME,START_LINES=K.zoneSwitchGap or 3,K.logStartTime or 2,K.logStartLines or 80
tests.K_206G=function()
 assert(K.slowAccelMin==2 and K.slowAccelTau==0.5 and K.slowAccelMax==15 and K.zoneSwitchGap==3 and K.contactStillKmh==3 and K.contactLiveGap==1 and K.logStartTime==2 and K.logStartLines==80,'pass 22 constants')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function lineOf(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message,r.level end end end

-- ---------------------------------------------------------------------------------------------------------------
-- (1) B5 : suiveur 2 à 100 km/h, voiture 3 arrêtée à 200 m, xo m de côté dans son cap ; voiture 4 à la hauteur du
-- suiveur à x4 m (ou absente). Rend le niveau de départ, le plus bas avant l'obstacle, la part et la ligne « evitement: ».
local function avoid(xo,x4)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); E.changed(e)
 for i=1,4 do local a=f.cars[i]; a.leftWidth=6; a.rightWidth=6; a.aiLevel=1.0 end
 F.tick(e,f,1/60)
 local s2=e.states[2]
 local z2,zo=0,200
 local minLevel,base,share=9,nil,nil
 for k=1,60*7 do
  F.place(f,1,-20000,150)
  local a3=F.place(f,3,zo,0,xo); a3.stopped=30
  F.place(f,2,z2,100,0)
  if x4 then F.place(f,4,z2+1,100,x4) else F.place(f,4,-30000,100) end
  F.tick(e,f,1/60)
  z2=z2+100/3.6/60
  local lv=e.commands[2].level
  if k<5 then base=lv end
  if s2.state=='AVOID' then share=s2.avoidShare end
  if zo-z2>10 and lv<minLevel then minLevel=lv end
  if zo-z2<6 then break end
 end
 return {e=e,share=share,min=minLevel,base=base,line=lineOf(e,'evitement: Driver_2 evite Driver_3')}
end
-- LOCK (B5) : aucun chevauchement (part 0), côté d'évitement bloqué par une voiture à sa hauteur : niveau jamais coupé
-- (avant : x K.obstacleBlockedLevel, 0,6) ; les deux sens ; côté libre ou voiture de l'autre côté : inchangé. Avec un
-- chevauchement (obstacle à 0,8 m), côté bloqué : coupé comme avant (part et K.obstacleBlockedLevel).
tests.LOCK_AVOID_NO_OVERLAP_NO_CUT_206=function()
 for _,xo in ipairs({2.9,-2.9}) do
  for _,x4 in ipairs({false,2.6,-2.6}) do
   local r=avoid(xo,x4)
   assert(r.share==0 and r.line and r.line:find('part 0.00, cote ',1,true),string.format('scene %+.1f/%s: avoidance with no overlap (%s)',xo,tostring(x4),tostring(r.line)))
   assert(r.min>=r.base-0.01,string.format('no overlap, obstacle %+.1f, car alongside %s: level kept (base %.3f, min %.3f)',xo,tostring(x4),r.base,r.min))
  end
  local blocked=avoid(xo,xo>0 and -2.6 or 2.6)
  assert(blocked.line:find('part 0.00, cote bloque',1,true),'side blocked branch reached: '..blocked.line)
  local o=avoid(xo>0 and 0.8 or -0.8,xo>0 and -2.6 or 2.6)
  local p=o.e.profiles.C
  local want=o.base*(1-o.share*p.obstacleLevelDrop/100)*K.obstacleBlockedLevel
  assert(o.share>0 and o.line:find('cote bloque',1,true) and o.min<=want+0.02,string.format('overlap %.2f, side blocked: cut as before (min %.3f, expected %.3f)',o.share or -1,o.min,want))
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (2) C1 : allure habituelle apprise (kmh à cet endroit) pour les voitures 2 à n.
local function learned(e,i,kmh) local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=kmh/3.6 end; s.paceMean=kmh/3.6 end
local function keep(e,n,kmh) for i=2,n do learned(e,i,kmh); e.states[i].longRatio=1; e.states[i].longRatioTime=K.longRatioMin+1 end end
local function slowRun(n,layout)
 local e,f=F.scene('C',n); e.profiles.C.personalLineJitter=0; E.changed(e)
 F.tick(e,f,1/60)
 keep(e,n,165)
 for _=1,12*60 do keep(e,n,165); F.place(f,1,-20000,0); layout(f); F.tick(e,f,1/60) end
 local out={}
 for i=2,n do out[i]=e.states[i].abnormal==true end
 return out
end
-- LOCK (C1a) : (a) IA à 30 km/h (classe à 165), une voiture saine à sa hauteur 1 m devant à la même vitesse, une voiture
-- 30 m derrière : l'IA lente est jugée anormale (avant : jamais, la voiture à sa hauteur était « la voiture de devant ») ;
-- (b) témoin : voiture lente en tête, deux voitures de front 20 m derrière elle : seule la voiture lente l'est.
tests.LOCK_SLOW_ALONGSIDE_LEAD_206=function()
 local a=slowRun(4,function(f) F.place(f,2,1000,30,0); F.place(f,3,1001,30,2.2); F.place(f,4,1000-30-4.4,30,0) end)
 assert(a[2],'(a) crawler with a car alongside 1 m ahead: abnormal')
 local b=slowRun(5,function(f) F.place(f,2,1000,30,0); F.place(f,3,1000-20-4.4,30,1.1); F.place(f,4,1000-20-4.4,30,-1.1); F.place(f,5,1000-50-4.4,30,0) end)
 assert(b[2] and not b[3] and not b[4],'(b) slow leader abnormal, the two cars abreast behind it never')
end

-- (3) C1b : vitesse de la voiture 2 donnée par speed(t) (km/h), voiture 3 à 30 m derrière à la même vitesse, allure
-- habituelle pace km/h ; vitesse lissée comme la lit src/snapshot.lua (U.ema, K.speedTau). Rend le premier instant
-- où elle est anormale (nil : jamais) et la vitesse alors.
local function accelRun(pace,duration,speed)
 local e,f=F.scene('C',3); e.profiles.C.personalLineJitter=0; E.changed(e)
 F.tick(e,f,1/60)
 keep(e,3,pace)
 local z,t,v=1000,0,speed(0)/3.6
 local a2=f.cars[2]; a2.speed=v
 for _=1,math.floor(duration*60+0.5) do
  keep(e,3,pace)
  local kmh=speed(t)
  F.place(f,1,-20000,0); F.place(f,2,z,kmh,0); a2.speed=U.ema(v,kmh/3.6,1/60,K.speedTau); v=a2.speed
  F.place(f,3,z-30-4.4,kmh,0); f.cars[3].speed=v
  F.tick(e,f,1/60)
  if e.states[2].abnormal then return t,kmh end
  z=z+v/60; t=t+1/60
 end
 return nil
end
-- Course du 27 novembre : vitesse de la voiture saine toutes les 0,5 s (replay), de la sortie du bouchon à 30 km/h
-- jusqu'à 196 km/h (allure habituelle 318 km/h, 0,6 fois : 191 km/h).
local race={30.1,30.5,30.1,32.4,37,42.4,47.6,52.8,57.7,62.7,67.7,72.5,79.7,88.3,96.5,104.9,112.2,117.2,121,123.8,127.6,130.7,132.5,135.2,137.8,142.8,151.7,159.2,169.7,184,195.7}
local function trace(list) return function(t) local x=t/0.5+1; local k=math.min(#list-1,math.floor(x)); local w=math.min(1,x-k); return list[k]+(list[k+1]-list[k])*w end end
-- LOCK (C1b) : la voiture qui repart du bouchon (relevé de la course, 2 à 5 m/s²) n'est jamais anormale (avant : au bout de
-- 5 s, rangée au bord et appelée aux stands) ; voiture à 30 km/h régulière : anormale au bout de K.slowObstacleTime s ;
-- 4 m/s² constants depuis 30 km/h là où sa classe roule à 300 : jamais ; voiture lente qui accélère 1,5 s puis roule de
-- nouveau régulièrement : son temps déjà compté reste (anormale bien avant 5 s après l'accélération).
tests.LOCK_SLOW_ACCEL_NOT_ABNORMAL_206=function()
 local at,kmh=accelRun(318,(#race-1)*0.5,trace(race))
 assert(at==nil,'race trace (30 -> 196 km/h): never abnormal'..(at and string.format(' (at %.1f s, %.0f km/h)',at,kmh) or ''))
 local crawl=accelRun(318,10,function() return 30 end)
 assert(crawl and crawl>=K.slowObstacleTime-0.1 and crawl<=K.slowObstacleTime+0.5,'steady 30 km/h: abnormal after the usual time ('..tostring(crawl)..')')
 local steady=accelRun(300,15,function(t) return math.min(180,30+4*3.6*t) end)
 assert(steady==nil,'4 m/s2 from 30 km/h: never abnormal')
 local pause=accelRun(318,12,function(t) if t<3 then return 30 elseif t<4.5 then return 30+4*3.6*(t-3) end return 51.6 end)
 assert(pause and pause<4.5+K.slowObstacleTime-1,'time already counted kept through a short acceleration ('..tostring(pause)..')')
end

-- (4) A6a : ligne « IA anormalement lente » (tests/extended.lua SLOW_CAR_DIAGNOSTIC) avec la retraite CSP de la voiture.
local function slowWarn(retired)
 local e,f=F.scene('J',6); E.select(e,'J'); e.profiles.J.section_traffic=true; E.changed(e)
 f.length=20000
 for i=2,6 do local s=e.states[i]; s.paceCount=K.paceBins; for b=1,K.paceBins do s.pace[b]=50 end; s.longRatio=1; s.longRatioTime=K.longRatioMin end
 F.place(f,1,-9000,0); F.place(f,2,0,100); F.place(f,3,-30,100)
 F.place(f,4,5000,180); F.place(f,5,9000,180); F.place(f,6,13000,180)
 f.cars[2].cspRetired=retired
 F.tick(e,f,K.slowLogTime+3)
 return lineOf(e,'IA anormalement lente: Driver_2 (car_2) a 100 km/h')
end
-- LOCK (A6a, diagnostic seulement) : banc de l'hôte (tests/host.lua) : retraite d'AC/CSP (isRetired) lue pour une IA
-- surveillée (lente), jamais pour les autres ; la ligne de diagnostic dit « retraite CSP oui » ou « non », règle anglaise.
tests.LOCK_CSP_RETIRED_LOG_206=function()
 local host=require('tests/host').create(true)
 local Snapshot=require('src/snapshot'); local s=Snapshot.new()
 host.cars[2].isRetired=true
 Snapshot.read(s,1/60,1); assert(not s.cars[3].cspRetired,'not watched: not read')
 s.cars[3].watchDamage=true; Snapshot.read(s,1/60,1.1); assert(s.cars[3].cspRetired==true,'watched and retired by CSP: read')
 host.cars[2].isRetired=false; Snapshot.read(s,1/60,1.2); assert(s.cars[3].cspRetired==false,'watched, not retired')
 local yes=slowWarn(true); local no=slowWarn(false); local unk=slowWarn(nil)
 assert(unk and unk:find(', retraite CSP indisponible$'),'diagnostic line: CSP retirement unreadable says so ('..tostring(unk)..')')
 assert(yes and yes:find(', demande de stands app non, retraite CSP oui$'),'diagnostic line: CSP retirement yes ('..tostring(yes)..')')
 assert(no and no:find(', retraite CSP non$'),'diagnostic line: CSP retirement no')
 local en=J.english(yes); assert(en:find('app pit request no, CSP retirement yes$'),tostring(en))
end

-- ---------------------------------------------------------------------------------------------------------------
-- (5) B.2 : course aux jaunes locaux (comme tests/review206f.lua), voiture 3 arrêtée en piste à x m de la trajectoire
-- (côté large de 11 m).
local function race4()
 local e,f=F.scene('C',4); local p=e.profiles.C
 p.neutralization='local'; p.redFlagEnabled=false
 E.changed(e); e.startedAt=-1000
 F.place(f,1,-6000,150); F.place(f,2,-4000,150)
 for i=3,f.count do F.place(f,i,1000*(i-2),150) end
 F.tick(e,f,1)
 return e,f,e.incidents
end
-- LOCK (B.2) : arrêtée à 3 m (double), poussée à 8 m (simple) 1 s après l'ouverture de la zone : une ligne « redevient
-- simple », pas avant K.zoneSwitchGap s de double ; ramenée à 3 m : une ligne
-- « passe en double » ; poussée d'un côté à l'autre toutes les secondes pendant 12 s : au plus une ligne toutes les
-- K.zoneSwitchGap s ; règle anglaise. Les deux sens latéraux.
tests.LOCK_ZONE_SINGLE_AGAIN_LOG_206=function()
 for _,sign in ipairs({1,-1}) do
  local e,f,t=race4(); e.g.offsetSign=sign
  local a=F.place(f,3,1000,0,sign*3); a.engineLife=0; a.offtrack=false; a.leftWidth=1; a.rightWidth=11
  for _=1,8*60 do F.tick(e,f,1/60); if t.cars[3].zoneOpen then break end end
  assert(t.cars[3].incident and t.cars[3].double and count(e,'zone jaune ouverte: Driver_3 a 1000 m (double)')==1,'stopped 3 m off the line: double')
  F.tick(e,f,1); F.place(f,3,1000,0,sign*8); F.tick(e,f,1)
  assert(not t.cars[3].double and count(e,'zone jaune: Driver_3 redevient simple')==0,'pushed to 8 m 1 s after the opening: no line before '..SWITCH..' s of double')
  F.tick(e,f,2)
  assert(count(e,'zone jaune: Driver_3 redevient simple')==1 and count(e,'zone jaune: Driver_3 passe en double')==0,'then one line, single again')
  F.place(f,3,1000,0,sign*3); F.tick(e,f,4)
  assert(t.cars[3].double and count(e,'zone jaune: Driver_3 passe en double')==1 and count(e,'zone jaune: Driver_3 redevient simple')==1,'back to 3 m: one line, double')
  local before=count(e,'zone jaune: Driver_3 ')
  for k=1,12 do F.place(f,3,1000,0,sign*(k%2==0 and 3 or 8)); F.tick(e,f,1) end
  local lines=count(e,'zone jaune: Driver_3 ')-before
  assert(lines>=2 and lines<=math.floor(12/SWITCH)+1,'flapping: at most one line every '..SWITCH..' s ('..lines..')')
  local en=J.english('zone jaune: Driver_3 redevient simple'); assert(en=='yellow zone: Driver_3 single again',tostring(en))
 end
end

-- (6) C.0 : voitures 2 et 3 en contact (CSP : collidedWith) image par image.
-- LOCK (C.0) : paire encore en contact à moins de K.contactStillKmh km/h d'écart pendant 25 s : une seule ligne (avant :
-- une toutes les 10 s) ; compte de la minute (contactEvent), dernier contact et responsabilité inchangés ; séparées 2 s
-- puis nouveau contact à 20 km/h d'écart : noté ; contact tenu à 20 km/h d'écart : de nouveau noté au bout de 10 s.
tests.LOCK_CONTACT_STILL_NO_REPEAT_206=function()
 local e,f=F.scene('J',3); F.place(f,2,0,100); F.place(f,3,6,100)
 for _=1,25*60 do f.cars[2].collidedWith=3; F.tick(e,f,1/60) end
 assert(count(e,'contact: Driver_2 touche l arriere de Driver_3 (0 km/h d ecart)')==1,'pair still touching at 0 km/h: one line in 25 s ('..count(e,'contact:')..')')
 assert(e.stats.contactEvent==3,'contacts of the minute counted as before ('..tostring(e.stats.contactEvent)..')')
 assert(e.lastContactAt[2]==e.time and e.lastContactAt[3]==e.time,'last contact kept up to date')
 f.cars[2].collidedWith=-1; F.tick(e,f,2)
 F.place(f,3,6,80); f.cars[2].collidedWith=3; F.tick(e,f,1/60)
 assert(count(e,'contact:')==2 and count(e,'(20 km/h d ecart)')==1,'new contact at speed: logged')
 for _=1,11*60 do f.cars[2].collidedWith=3; F.tick(e,f,1/60) end
 assert(count(e,'(20 km/h d ecart)')==2,'held contact at 20 km/h: logged again after 10 s, as before')
end

-- (7) E.1 journal : nouvelle session sur le banc (23 voitures), puis lignes écrites au même instant.
-- Lignes du journal réelles (règle anglaise connue, tests/journal_coverage.py), un nom par ligne.
local function paceLine(name) return string.format('rythme: %s +1.5 %% (pneus 3 %%, gomme SS, carburant 5 %%)',name) end
local function newSession()
 local e,f=F.scene('C',23); F.tick(e,f,1)
 f.session=(f.session or 0)+1; F.tick(e,f,1/60)
 return e,f
end
-- LOCK (E.1 journal) : à la première seconde d'une session, les lignes du 27 novembre (20 lignes de la seconde, puis les
-- 12 lignes « rythme » des voitures 11 à 22 et la retenue de la voiture de sécurité) sont toutes écrites (avant : les 13
-- dernières perdues) ; la réserve est bornée (K.logStartLines lignes de plus) ; après K.logStartTime s, la limite seule ;
-- les lignes WARN gardent leur propre limite ; décalage de l'horloge : réserve décalée.
tests.LOCK_LOG_SESSION_START_206=function()
 local e=newSession(); local t0=e.time
 local used=e.log.rateCount
 for k=1,20-used do U.log(e.log,t0,'INFO',paceLine('Fill_'..k),-1) end
 for car=11,22 do U.log(e.log,t0,'INFO',string.format('rythme: Driver_%d +1.5 %% (pneus 3 %%, gomme SS, carburant 5 %%)',car),car) end
 U.log(e.log,t0,'INFO','voiture de securite: retenue a son emplacement (attente d AC), prete a sortir par la voie des stands',23)
 for car=11,22 do assert(count(e,string.format('rythme: Driver_%d +1.5',car))==1,'pace line of car '..car..' written') end
 assert(count(e,'voiture de securite: retenue a son emplacement')==1,'Safety Car hold line written')
 local e2=newSession(); local t2=e2.time; local used2=e2.log.rateCount
 for k=1,150 do U.log(e2.log,t2,'INFO',paceLine('Burst_'..k),-1) end
 assert(count(e2,'rythme: Burst_')==K.logRate-used2+START_LINES,'reserve used, then bounded ('..count(e2,'rythme: Burst_')..')')
 -- Réserve pas épuisée (13 lignes prises sur K.logStartLines) : après K.logStartTime s, la limite seule quand même.
 local later=t0+START_TIME+1
 for k=1,30 do U.log(e.log,later,'INFO',paceLine('Late_'..k),-1) end
 assert(count(e,'rythme: Late_')==K.logRate,'after the start: the limit alone ('..count(e,'rythme: Late_')..')')
 for k=1,30 do U.log(e2.log,t2,'WARN',string.format('image lente: %d ms (lecture 1, moteur 1, fichiers 0, commandes 0, mise a jour 0, options CSP 0, pont 0)',100+k),-1) end
 assert(count(e2,'image lente: ')==K.logRate,'WARN lines: their own limit, no reserve')
 local e3=newSession(); local until3=e3.log.burstUntil-e3.time
 E.rebase(e3,1000); assert(math.abs((e3.log.burstUntil-e3.time)-until3)<1e-6,'reserve end rebased with the clock')
end

-- (8) E.1 voiture de sécurité : banc de l'applicateur sur l'hôte (comme tests/start150.lua SC_HOLD_150).
-- LOCK (E.1 SC) : voiture de sécurité retenue à son emplacement ; avant le départ, le jeu la place sur la grille (hors de
-- son emplacement, hors de la voie des stands) : ramenée à son stand sans sortie comptée ni avertissement ; sortie par la
-- voie des stands avant le départ, ou hors de son emplacement après le départ : comptée comme avant.
tests.LOCK_SC_GRID_PLACE_NOT_ESCAPE_206=function()
 local host=require('tests/host').create(true); local e,f=F.scene('C'); local a=A.new(); assert(A.access(a))
 local notes={}; a.note=function(level,text) notes[#notes+1]=level..' '..text end
 local function warned() local n=0; for _,v in ipairs(notes) do if v:find('WARN voiture de securite: a quitte son emplacement',1,true) then n=n+1 end end return n end
 for _,cmd in ipairs(e.commands) do cmd.active=false end
 local cmd=e.commands[3]; cmd.scPark=true; cmd.scSpeed=K.unlimitedSpeed; cmd.parkReason='sc'
 local car=f.cars[3]; f.started=false
 car.pit=true; car.inPitBox=true; A.apply(a,f,e.commands,e.g,1); assert(a.cars[3].scHeld,'held in its box')
 local teleports=host.teleports or 0
 car.pit=false; car.inPitBox=false; A.apply(a,f,e.commands,e.g,20)
 assert((host.teleports or 0)==teleports+1,'grid placement: brought back to its pit')
 assert((a.cars[3].scEscapes or 0)==0 and warned()==0,'grid placement before the start: no escape counted')
 car.pit=true; car.inPitBox=true; A.apply(a,f,e.commands,e.g,31); assert(a.cars[3].scHeld,'held again')
 car.pit=true; car.inPitBox=false; A.apply(a,f,e.commands,e.g,32)
 assert(a.cars[3].scEscapes==1 and warned()==1,'left through the pit lane before the start: escape counted')
 car.pit=true; car.inPitBox=true; A.apply(a,f,e.commands,e.g,43); assert(a.cars[3].scHeld,'held again (2)')
 f.started=true; car.pit=false; car.inPitBox=false; A.apply(a,f,e.commands,e.g,44)
 assert(a.cars[3].scEscapes==2 and warned()==2,'out of its box after the start: escape counted as before')
end

-- (9) D : drapeau de l'app resté affiché après les restitutions (tests/review152c.lua REVIEW152C_FLAG_LEFTOVER_SECONDS).
local function leftover(flag)
 require('tests/host').create(true)
 physics.overrideRacingFlag=function() return true end; physics.allowed=function() return true end
 local a=A.new(); assert(A.access(a)); local notes={}; a.note=function(level,text) notes[#notes+1]={level,text} end
 a.flagLast=flag; A.flagReleased(a)
 local frame={count=0,online=false,replay=false,paused=false,session=0,cars={},flag=flag}
 for k=1,(K.flagLeftoverTries+1)*K.flagLeftoverDelay*10+10 do A.flag(a,frame,false,nil,nil,nil,k/10) end
 for _,n in ipairs(notes) do if n[2]:find('toujours affiche apres',1,true) then return n[1],n[2] end end
end
-- LOCK (D) : jaune de l'app resté affiché après K.flagLeftoverTries restitutions : remplacé par le drapeau de départ d'AC
-- comme avant, ligne INFO ; rouge (5, le noir d'AC) : ligne WARN, comme avant.
tests.LOCK_FLAG_LEFTOVER_YELLOW_INFO_206=function()
 local level,text=leftover(K.flagCaution)
 assert(level=='INFO' and text:find('drapeau 2 toujours affiche apres 3 restitutions, remplace par le drapeau de depart d AC',1,true),'yellow left shown: INFO ('..tostring(level)..')')
 local level5=leftover(K.flagStop)
 assert(level5=='WARN','red left shown: WARN as before ('..tostring(level5)..')')
end

return tests
