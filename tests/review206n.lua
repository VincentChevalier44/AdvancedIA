-- 2.0.6 (passe 32, décisions du pilote du 30 novembre) : premier tour attentif coupé par défaut, points de freinage du
-- premier tour appris quand même sans effet de pilotage ; zones dangereuses gardées seulement au départ, au premier tour
-- et aux relances ; aucune allure apprise dans la queue d'une zone gardée ; jaune non tenu après un incident écarté loin
-- de la trajectoire. Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local FirstLap=require('src/firstlap')
local Dangerfile=require('src/dangerfile')
local Delta=require('src/delta')
local Presets=require('src/presets')
local J=require('src/journal')
local K=C.K
local tests={}
tests.K_206N=function()
 assert(K.firstLapLearnQuiet==true and K.dangerKeptStartOnly==true and K.dangerKeptTailNoLearn==true and K.yellowDismissedNoHold==true,'pass 32 constants')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function near(x,y) return math.abs(((x-y+0.5)%1)-0.5)<1e-12 end

-- ---------------------------------------------------------------------------------------------------------------
-- (1) Défaut. Tous les profils : coupé ; préréglages intégrés de course : coupé ; une case cochée exprès est gardée
-- (validation, sauvegarde, préréglage personnel, migration des données) ; au départ : mode attentif armé seulement coché.
tests.LOCK_FIRSTLAP_DEFAULT_OFF_206=function()
 for _,x in ipairs(C.profiles) do assert(C.defaults(x).firstLapCare==false,x..': careful first lap off by default') end
 assert(C.preset('Course','C',{}).firstLapCare==false and C.preset('Endurance','C',{}).firstLapCare==false,'race presets: off')
 -- Installation neuve.
 local g=C.validateGlobals(C.globalDefaults); local profiles={}
 for _,x in ipairs(C.profiles) do profiles[x]=C.validate(x,C.defaults(x)) end
 C.migrate(g,profiles,{}); assert(profiles.C.firstLapCare==false,'fresh install: off')
 -- Coché exprès : gardé (validation, migration, préréglage personnel).
 profiles.C.firstLapCare=true
 assert(C.validate('C',profiles.C).firstLapCare==true,'explicit on: kept when saved')
 assert(C.migrate(g,profiles,{})==nil and profiles.C.firstLapCare==true,'explicit on: no migration')
 local entry=Presets.capture('Mine','C',profiles.C,g)
 local back=Presets.decode(Presets.encode(entry)); assert(back and back.p.firstLapCare==true,'personal preset: kept on')
 -- Moteur : défaut (coupé) : mode attentif jamais armé au départ, points appris ; coché : armé comme avant.
 for _,care in ipairs({false,true}) do
  local e,f=F.scene('C',3); e.profiles.C.firstLapCare=care==true and true or C.defaults('C').firstLapCare; E.changed(e)
  f.started=false; F.tick(e,f,0.5); f.started=true; F.tick(e,f,0.1)
  if care then assert(e.fl.on and not e.fl.learn and count(e,'premier tour: mode attentif pour')==1,'explicit on: careful mode armed')
  -- 2.0.8-test2h25 (décision du pilote du 7 décembre : premier virage attentif imposé aussi au départ arrêté, réglage décoché ; adapté avec son accord) :
  -- défaut : premier virage seulement, imposé ; points de freinage appris comme avant.
  else assert(e.fl.on and e.fl.forced and e.fl.learn and count(e,'premier tour: mode attentif pour')==1,'default: first corner only (forced), braking points learnt') end
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (2) Apprentissage sans le mode attentif. Scène de tests/review206l.lua : circuit de 5000 m, départ arrêté, voiture 2
-- libre devant, voiture 3 40 m derrière dans sa file, joueur 2500 m devant ; vitesses et frein écrits image par image
-- (l'IA d'AC) : frein léger au lancement (80 -> 67 km/h, relâché), virage à 1500 m (280 -> 90), chicane à 3000 m
-- (260 -> 200), frein léger à 4000 m (270 -> 262) ; voiture 3 laissée 1250 m derrière (fin du premier tour de chaque
-- IA, peloton étiré) ; puis tour 2 : (a) voiture 3 12 m derrière la 2 sur la ligne droite avant l'endroit du lancement
-- (C2), (b) voiture 2 à l'attaque de la 3, côte à côte, dans une courbe prise à fond 600 m avant le virage (C1).
-- care : réglage ; quiet : K.firstLapLearnQuiet. Rend les points, les commandes des voitures 2 et 3 à chaque image du
-- premier tour, les effets du mode attentif vus, la prudence la plus haute de la voiture 3 en (a), les priorités au virage
-- données en (b).
local LINE='premier tour: freinage leger au lancement ignore, Driver_2'
local function scene(care,quiet)
 local was=K.firstLapLearnQuiet; K.firstLapLearnQuiet=quiet
 local ok,r=pcall(function()
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.firstLapCare=care; p.startLaneHold=false; p.personalLineJitter=0
 E.changed(e); E.configure(e); e.g.offsetSign=-1
 f.length=5000; f.started=false
 for i=2,3 do f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 local z=150; local v=0; local gap3=40; local lat3=0
 local r={e=e,f=f,cmds={},flOn=false,flW=0,flCare=0,flApproach=false}
 local lap1=true
 local function place()
  F.place(f,2,z,v,0)
  if gap3 then F.place(f,3,z-gap3-4.4,v,lat3) end
  F.place(f,1,z+2500,v,0)
  for i=2,3 do e.states[i].nextPerception=0 end
 end
 place(); F.tick(e,f,2)
 f.started=true
 local function frame(brake)
  z=z+v/3.6/60; place(); f.cars[2].brake=brake; f.cars[3].brake=0
  F.tick(e,f,1/60)
  if lap1 then
   local row={}
   for i=2,3 do local c=e.commands[i]; local s=e.states[i]
    row[#row+1]=string.format('%.9g/%.9g/%.9g/%.9g/%.9g/%.9g',c.caution or 0,c.level or 0,c.aggression or 0,c.speedLimit or 0,c.brake or 0,c.throttleLimit or 1)
    r.flW=math.max(r.flW,s.flW or 0); r.flCare=math.max(r.flCare,s.flCare or 0); r.flApproach=r.flApproach or s.flApproach==true
   end
   r.cmds[#r.cmds+1]=table.concat(row,' ')
   r.flOn=r.flOn or e.fl.on
  end
 end
 local function accel(to,rate) while v<to do v=math.min(to,v+rate/60); frame(0) end end
 local function cruiseTo(zz) while z<zz do frame(0) end end
 local function brakeTo(to,rate,pedal) while v>to do v=math.max(to,v-rate/60); frame(pedal) end; frame(0) end
 accel(80,80/3); r.launchZ=z; brakeTo(67,20,0.3)
 for _=1,math.ceil(K.firstLapReleaseHold*60) do frame(0) end
 accel(280,30); cruiseTo(1500); brakeTo(90,150,0.8)
 accel(260,30); cruiseTo(3000); brakeTo(200,100,0.6)
 accel(270,30); cruiseTo(4000); brakeTo(262,25,0.3)
 v=250; gap3=1250
 cruiseTo(4900)
 lap1=false
 r.points={}; for k=1,e.fl.count do r.points[k]=e.fl.points[k] end
 r.learnOn=e.fl.learn; r.lineLight=count(e,LINE)
 r.stats=(e.stats.flCare or 0)+(e.stats.flLift or 0)+(e.stats.flBrake or 0)+(e.stats.flAvoid or 0)+(e.stats.flPass or 0)
 -- (a) C2 au tour 2.
 gap3=12; lat3=2
 local zPh=f.length+r.launchZ
 local s=e.states[3]; local c=e.commands[3]; local cau=0
 cruiseTo(zPh-130)
 while z<zPh-10 do frame(0); cau=math.max(cau,c.caution/(s.baseCaution>0 and s.baseCaution or 1)) end
 r.c2cau=cau
 -- (b) C1 au tour 2 : courbe à fond (lacet 0,12 rad/s à 280 km/h) 600 m avant le virage appris à 1500 m.
 local s2=e.states[2]; local zb=f.length+800; local vb=280; local give0=e.stats.cornerGive or 0
 for k=1,90 do
  zb=zb+vb/3.6/60
  F.place(f,2,zb-3,vb,-1.25); F.place(f,3,zb,vb,1.25); F.place(f,1,zb+2500,vb,0)
  for i=2,3 do f.cars[i].yawRate=0.12; f.cars[i].brake=0 end
  if k==1 then s2.state='OVT_HOLD'; s2.reason='pass'; s2.since=e.time; s2.target=3; s2.targetSide=1; s2.passStartAt=e.time; s2.passMinGap=0; s2.passName='Cible'; s2.passAlongside=true; s2.lastPassTarget=3 end
  s2.nextPerception=0; e.states[3].nextPerception=0
  F.tick(e,f,1/60)
 end
 r.c1give=(e.stats.cornerGive or 0)-give0
 return r
 end)
 K.firstLapLearnQuiet=was; assert(ok,r)
 return r
end
tests.LOCK_FIRSTLAP_LEARNS_WITHOUT_CARE_206=function()
 -- 2.0.8-test2h25 (décision du pilote du 7 décembre : premier virage attentif imposé aussi au départ arrêté ; adapté avec son
 -- accord) : ce verrou juge l'apprentissage seul, sans aucun effet de pilotage : scènes sans le premier virage imposé
 -- (K.startT1Care coupé le temps du test) ; tous les contrôles inchangés. Le premier virage imposé au départ arrêté est
 -- jugé par LOCK_FIRSTLAP_DEFAULT_OFF_206 et ROLLING_T1_FORCED_160E.
 -- 2.1.0v (adaptation, décision du pilote du 10 décembre « en course, jamais lâcher pour un adversaire, côté libre ») :
 -- K.raceNoLift coupé le temps du test : la prudence de suivi y juge l'apprentissage (C2), pas le côté libre.
 local t1=K.startT1Care; K.startT1Care=false
 local nl=K.raceNoLift; K.raceNoLift=false
 local flat=K.flatEnabled; K.flatEnabled=false -- 2.2.0 : règle « à fond » du 23 décembre jugée par LOCK_RACE_FLAT_OUT_220V, coupée ici ; contrôles inchangés
 local okAll,errAll=pcall(function()
 local on=scene(true,true); local off=scene(false,true); local before=scene(false,false)
 -- Mêmes points qu'avec le mode attentif, dans la même scène (le frein léger du lancement retiré, une ligne).
 assert(#on.points==3,'careful on: 3 points ('..#on.points..')')
 assert(#off.points==#on.points,'careful off: same number of points ('..#off.points..')')
 for k=1,#on.points do assert(near(off.points[k],on.points[k]),'careful off: point '..k..' at the same spline') end
 assert(off.lineLight==1 and on.lineLight==1,'light launch brake refused, one line, both')
 assert(count(off.e,'premier tour: 3 point(s) de freinage appris en ')==1 and count(off.e,'mode attentif')==0,'careful off: one end line, no careful mode line')
 assert(not off.learnOn,'learning over at the end of lap 1')
 assert(J.english('premier tour: 3 point(s) de freinage appris en 61 s (2 IA)')=='first lap: 3 braking point(s) learnt in 61 s (2 AI)','end line in English')
 -- Aucun effet de pilotage au premier tour : ni mode, ni poids, ni anticipation, ni compteur ; commandes des deux IA à
 -- chaque image identiques à celles d'avant (aucun point appris).
 assert(not off.flOn and off.flW==0 and off.flCare==0 and not off.flApproach and off.stats==0,'careful off: no careful effect on lap 1')
 assert(#off.cmds==#before.cmds,'same frames')
 for k=1,#off.cmds do assert(off.cmds[k]==before.cmds[k],'lap 1, frame '..k..': commands as before ('..off.cmds[k]..' / '..before.cmds[k]..')') end
 assert(on.flOn and on.flW>0,'witness: careful on drives carefully')
 -- Après le premier tour : C2 et C1 comme avec le mode attentif ; avant (aucun point) : fermées.
 assert(on.c2cau<=0.9 and off.c2cau<=0.9,'lap 2 straight: no follow caution (C2), as with the careful mode ('..string.format('%.2f / %.2f',on.c2cau,off.c2cau)..')')
 assert(before.c2cau>1.0,'before: C2 closed, no braking point known ('..string.format('%.2f',before.c2cau)..')')
 assert(on.c1give==0 and off.c1give==0,'lap 2 flat bend: no corner priority (C1), as with the careful mode ('..on.c1give..' / '..off.c1give..')')
 assert(before.c1give==1,'before: unknown braking point, corner priority given ('..before.c1give..')')
 -- Départ lancé, réglage coupé : premier virage attentif imposé comme avant ; apprentissage jusqu'au bout du tour ; un
 -- point posé hors du mode attentif est caché à une IA encore dans son premier tour, celui du mode attentif non.
 local g,h=F.scene('C',3); C.preset('Course','C',g.profiles.C); g.profiles.C.firstLapCare=false; E.changed(g); F.tick(g,h,1/60)
 assert(FirstLap.arm(g,h,g.time,'depart lance',true),'rolling start: forced as before')
 assert(g.fl.on and g.fl.forced and g.fl.learn,'forced first corner and learning')
 F.place(h,1,-3000,100); F.place(h,2,500,150); F.place(h,3,480,150); for i=2,3 do g.states[i].nextPerception=0 end
 F.tick(g,h,0.2); h.cars[2].brake=0.7; F.tick(g,h,0.2); h.cars[2].brake=0
 assert(g.fl.count==1 and g.fl.quiet[1]==false,'first corner point: careful, seen by all')
 local guard=0; while g.fl.on and guard<60*(K.rollT1Max+K.firstLapRelease+2) do F.tick(g,h,1/60); guard=guard+1 end
 assert(not g.fl.on and g.fl.learn,'forced first corner over, learning goes on')
 F.place(h,2,2500,150); F.place(h,3,2480,150); F.tick(g,h,0.2); h.cars[2].brake=0.7; F.tick(g,h,0.2); h.cars[2].brake=0; F.tick(g,h,0.1)
 assert(g.fl.count==2 and g.fl.quiet[2]==true,'later point: learnt, quiet')
 local d3=FirstLap.nextPoint(g.fl,h.cars[3],h.length)
 assert(math.abs(d3-((g.fl.points[1]-h.cars[3].spline)%1)*h.length)<1e-6,'car 3 still on lap 1: sees the careful point, not the quiet one')
 -- Relance, réglage coupé : points oubliés et appris de nouveau, mode attentif jamais armé.
 FirstLap.arm(g,h,g.time,'relance'); assert(g.fl.learn and not g.fl.on and g.fl.count==0,'restart: learning again, careful mode off')
 end)
 K.startT1Care=t1; K.raceNoLift=nl; K.flatEnabled=flat; assert(okAll,errAll)
end

-- ---------------------------------------------------------------------------------------------------------------
-- (3) et (4) Zones gardées. Course du 30 novembre, Monza (5755 m) : zone gardée d'Ascari (0,691501, 3980 m, 151,8 km/h).
-- Voitures qui obéissent au plafond comme AC : vitesse libre = profil relevé dans les replays (r1130), freinage 150 km/h/s,
-- accélération 25 km/h/s. inside : passage dans la fenêtre du départ (course commencée depuis 30 s), sinon 200 s.
local P={275,277,278,279,280,281,282,282,283,284,284,285,286,286,287,288,289,290,291,292,293,294,295,296,297,298,298,299,300,300,301,302,302,303,303,304,304,305,305,306,306,306,307,307,308,308,309,309,310,310,310,311,304,291,274,259,243,225,207,191,182,166,159,152,148,145,148,152,163,169,174,178,176,180,182,177,172,174,180,185,189,191,194,195,198,202,206,210,214,218,221,224,228,231,233,235,236,238,239,241,243,245,247,249,251,253,255,257,259,261,263}
local function vfree(z) local x=(z-3300)/10; local i=math.floor(x); if i<0 then return P[1] end; if i>=#P-1 then return P[#P] end; local fr=x-i; return P[i+1]*(1-fr)+P[i+2]*fr end
local L=5755
local function others(f,me,z)
 for j=2,f.count do if j~=me then F.place(f,j,z+(j-me)*1700,250) end end
 F.place(f,1,z-2600,250)
end
local function pass(e,f,i,lap,inside)
 local base=(lap-1)*L
 local z=3300; local v=vfree(z); local out={}; local capped=false
 while z<4300 do
  e.startedAt=e.time-(inside and 30 or 200)
  F.place(f,i,base+z,v); others(f,i,base+z)
  F.sense(f); E.step(e,f,1/60)
  local lim=e.commands[i].speedLimit or K.unlimitedSpeed
  if lim<K.unlimitedSpeed then capped=true end
  local target=math.min(vfree(z+v/3.6/60),lim)
  if target<v then v=math.max(target,v-150/60) else v=math.min(target,v+25/60) end
  z=z+v/3.6/60
  out[#out+1]={z=z,v=v,lim=lim}
 end
 for _=1,150 do e.startedAt=e.time-(inside and 30 or 200); others(f,i,base+6000); F.place(f,i,base+6000,250); F.sense(f); E.step(e,f,1/60) end
 return out,capped
end
local function at(out,m) for k=1,#out do if out[k].z>=m then return out[k] end end return out[#out] end
local function ascari(noZone)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; E.changed(e); F.tick(e,f,0.2)
 f.length=L; f.track='monza'; F.tick(e,f,0.2)
 if not noZone then Dangerfile.loaded(e.danger,{{spline=0.691501,level=1,count=2,sessions=0,quiet=0,kmh=151.8,date='2026-11-30'}},'monza') end
 for i=2,4 do e.states[i].paceCount=K.paceMinBins end
 return e,f
end
-- (3) Zone gardée seulement dans la fenêtre du départ, du premier tour et des relances : approche plafonnée au repli
-- (0,96 x 151,8 km/h) dans la fenêtre ; hors d'elle, aucun plafond, vitesse libre partout (référence sans zone) ; la
-- zone reste gardée, sans rien compté ni changé ; la fenêtre suit t.hotspotPause. Référence : la même scène sans zone.
tests.LOCK_DANGER_KEPT_START_ONLY_206=function()
 local e,f=ascari(); local re,rf=ascari(true)
 local a1=pass(e,f,2,1,true); pass(re,rf,2,1,true)
 assert(math.abs(at(a1,3975).lim-151.8*0.96)<0.6,'inside the start window: approach capped at the fallback ('..at(a1,3975).lim..')')
 assert(e.incidents.hotspotPause==true,'inside: the window is t.hotspotPause')
 local z=e.danger.zones[1]; local snap=string.format('%d/%d/%d/%d/%.1f',e.danger.n,z.count,z.level,z.quiet,z.kmh)
 for _,c in ipairs({{2,2},{3,1},{4,3}}) do
  local out,capped=pass(e,f,c[1],c[2],false); local ref=pass(re,rf,c[1],c[2],false)
  assert(not capped,'car '..c[1]..', after the start window: no cap at all')
  for _,m in ipairs({3955,3970,3980,3990,4000,4010,4020}) do local o=at(out,m); local q=at(ref,m); assert(math.abs(o.v-q.v)<0.01,'after the window, '..m..' m: speed of the no-zone reference ('..string.format('%.2f / %.2f',o.v,q.v)..')') end
 end
 assert(e.incidents.hotspotPause==false,'outside: t.hotspotPause false')
 local z2=e.danger.zones[1]; assert(string.format('%d/%d/%d/%d/%.1f',e.danger.n,z2.count,z2.level,z2.quiet,z2.kmh)==snap,'zone kept, nothing counted or changed')
 -- Étendue de la zone (allure gardée) jamais apprise, dans la fenêtre comme après (jugement « à fond » des
 -- zones gardées inchangé) ; apprise juste avant et après.
 for i=2,4 do local s=e.states[i]; for _,m in ipairs({3860,3900,3960,3985,3995}) do local b=Delta.bin(m/L,e.delta.bins); assert((s.pace[b] or 0)==0,'car '..i..', '..m..' m: extent never learnt ('..(s.pace[b] or 0)*3.6 ..')') end end
 assert((e.states[2].pace[Delta.bin(4060/L,e.delta.bins)] or 0)>0,'learnt after the extent')
 -- Relance (drapeau vert) : de nouveau dans la fenêtre (tour de relance).
 e.startedAt=e.time-200; e.incidents.restartSerial=(e.incidents.restartSerial or 0)+1; F.tick(e,f,1/60); F.tick(e,f,1/60)
 assert(e.fl.on and e.incidents.hotspotPause==true,'restart lap: inside the window again')
 -- Premier tour attentif coupé (défaut) : la fenêtre suit l'apprentissage du premier tour (fl.learn), au-delà des
 -- K.hotspotStartGrace s du départ, comme le mode attentif avant.
 local g,h=F.scene('C',3); g.profiles.C.firstLapCare=false; E.changed(g)
 h.started=false; F.tick(g,h,0.5); h.started=true; F.tick(g,h,0.1)
 g.startedAt=g.time-200; F.tick(g,h,1/60)
 -- 2.0.8-test2h25 (décision du pilote du 7 décembre : premier virage attentif imposé aussi au départ arrêté, réglage décoché ; adapté avec son accord) :
 -- le premier virage imposé peut être encore en cours : la fenêtre suit toujours l'apprentissage.
 assert(g.fl.learn and (not g.fl.on or g.fl.forced) and g.incidents.hotspotPause==true,'careful off: lap 1 still inside the window')
 -- 2.0.8 (série du 8 décembre) : sans premier virage imposé (onglet Départ décoché : e.run.section_start==false), le mode
 -- attentif n'est pas armé : la fenêtre tient par l'apprentissage seul, comme avant le 7 décembre.
 local g2,h2=F.scene('C',3); g2.profiles.C.firstLapCare=false; g2.profiles.C.section_start=false; E.changed(g2)
 h2.started=false; F.tick(g2,h2,0.5); h2.started=true; F.tick(g2,h2,0.1)
 g2.startedAt=g2.time-200; F.tick(g2,h2,1/60)
 assert(g2.fl.learn and not g2.fl.on and g2.incidents.hotspotPause==true,'careful off and no forced first corner: the window follows the learning alone')
 -- Règle coupée : plafond à chaque tour comme avant.
 local was=K.dangerKeptStartOnly; K.dangerKeptStartOnly=false
 local ok,err=pcall(function() local q,qf=ascari(); local _,c2=pass(q,qf,2,1,false); assert(c2,'rule off: capped after the window as before') end)
 K.dangerKeptStartOnly=was; assert(ok,err)
end
-- (4) Queue de la zone (30 m après elle), dans la fenêtre : jamais apprise sous le plafond, donc jamais plafonnée à 96 %
-- d'elle-même (avant : 146 -> 140 -> 135 -> 130 km/h d'un endroit à l'autre, d'une voiture à l'autre).
tests.LOCK_DANGER_KEPT_TAIL_NO_RATCHET_206=function()
 local e,f=ascari()
 local r1=pass(e,f,2,1,true); local r2=pass(e,f,3,1,true); local r3=pass(e,f,2,2,true)
 local s=e.states[2]
 for _,m in ipairs({3985,3995}) do local b=Delta.bin(m/L,e.delta.bins); assert((s.pace[b] or 0)==0,'tail '..m..' m never learnt ('..(s.pace[b] or 0)*3.6 ..')') end
 assert(math.abs(at(r1,3975).lim-151.8*0.96)<0.6,'approach: fallback cap kept (LOCK_DANGER_KEPT_EXIT_164)')
 for _,r in ipairs({r1,r2,r3}) do assert(at(r,3990).v>=150,'tail free to accelerate ('..string.format('%.0f',at(r,3990).v)..')') end
 local was=K.dangerKeptTailNoLearn; K.dangerKeptTailNoLearn=false
 local ok,err=pcall(function() local g,h=ascari(); pass(g,h,2,1,true); local q=pass(g,h,3,1,true); assert(at(q,3990).v<145,'rule off: the follower capped under the leader as before') end)
 K.dangerKeptTailNoLearn=was; assert(ok,err)
end

-- ---------------------------------------------------------------------------------------------------------------
-- (5) Course du 30 novembre : voiture arrêtée à 974 m, 16,5 m de la trajectoire, « incident ecarte: arretee hors piste,
-- loin de la trajectoire depuis 15 s » ; la zone jaune restait ouverte 10 s de plus (p.yellowHold) : trois voitures à
-- 62-91 km/h au lieu de 79-134. Écartée : zone fermée à la fin de l'incident ; témoins : hors piste sans être loin
-- (écartée au bout de K.incidentMaxAge s) et voiture qui repart : tenue comme avant.
local function stopped(lat,wheels,restart)
 local e,f=F.scene('C',3); F.place(f,2,-4000,120)
 local car=F.place(f,3,974,0,lat); car.offtrack=true; car.wheelsOut=wheels; car.splineLat=lat
 local c=e.incidents.cars[3]
 local guard=0
 while not c.incident and guard<60*10 do F.tick(e,f,1/60); guard=guard+1 end
 assert(c.incident and count(e,'incident: arret')==1,'incident')
 guard=0
 if restart then F.tick(e,f,3); car.offtrack=false; car.wheelsOut=0; F.place(f,3,974,80,0); f.cars[3].kmh=80 end
 while c.incident and guard<60*(K.incidentMaxAge+30) do if restart then F.place(f,3,f.cars[3].z+80/3.6/60,80,0) end; F.tick(e,f,1/60); guard=guard+1 end
 assert(not c.incident,'incident over')
 local endAt=e.time
 local open=c.zoneOpen==true
 F.tick(e,f,1)
 return e,c,open,endAt
end
tests.LOCK_YELLOW_DISMISSED_NO_HOLD_206=function()
 local p=C.validate('C',C.defaults('C')); assert(p.yellowHold>1,'a hold is set')
 local e,c,open=stopped(16.5,4)
 assert(count(e,'incident ecarte: arretee hors piste, loin de la trajectoire')==1,'dismissed far from the line')
 assert(not open and not c.zoneOpen,'dismissed: yellow zone closed at the end of the incident, no hold')
 local e2,c2,open2=stopped(16.5,4,true)
 assert(count(e2,'incident ecarte')==0 and open2 and c2.zoneOpen,'car driving off: hold kept as before')
 local was=K.yellowDismissedNoHold; K.yellowDismissedNoHold=false
 local ok,err=pcall(function() local _,c3,open3=stopped(16.5,4); assert(open3 and c3.zoneOpen,'rule off: hold after the dismissal as before') end)
 K.yellowDismissedNoHold=was; assert(ok,err)
end
return tests
