-- 2.0.8-test2g (course du pilote du 6 décembre à Spa, test2f, arrêtée tôt : journal et replay AC_061226-121038 ;
-- décisions du pilote du 6 décembre, questionnaires 4 et 5) : tests de la test2g (noms en _208), chargés par
-- tests/extended.lua.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function lineOf(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message end end end
-- Course, pilotage plus fin coché (remise des gaz progressive, src/mood.lua).
local function fine(cars)
 local e,f=F.scene('C',cars or 3)
 e.profiles.C.fineInputs=true; E.changed(e)
 for i=1,f.count do local a=f.cars[i]; a.gas=1; a.brake=0; a.position=i end
 F.tick(e,f,0.1)
 return e,f
end
-- Courbe tenue o.curve s (lacet o.yaw rad/s à o.kmh km/h, accélérateur o.gas, frein o.brake), puis ligne droite à fond
-- pendant o.after s : plafond d'accélérateur le plus bas de la ligne droite.
local function curve(e,f,i,o)
 local a=f.cars[i]; a.kmh=o.kmh or 300; a.speed=a.kmh/3.6
 a.yawRate=o.yaw or 0.105; a.gas=o.gas or 1; a.brake=o.brake or 0
 F.tick(e,f,o.curve or 1)
 a.yawRate=0; a.gas=1; a.brake=0
 local low=1
 for _=1,math.floor((o.after or 2)*60+0.5) do F.tick(e,f,1/60); low=math.min(low,e.commands[i].throttleLimit or 1) end
 return low
end

-- Levers de pied en pleine ligne droite (replay de la test2f : 122 levers, voiture seule, accélérateur 255 puis 191 ou
-- 204 pendant environ 1 s, après les courbes rapides de Kemmel prises à fond : 300 km/h, lacet 4 à 8 °/s, rectitude
-- sous cornerMin par l'accélération latérale) : plus aucune rampe après une courbe prise à fond.
tests.LOCK_EXIT_RAMP_FLAT_CURVE_208=function()
 for _,style in ipairs({0,0.5,1}) do
  local e,f=fine(); e.states[2].persona.style=style
  local low=curve(e,f,2,{})
  assert(low==1,string.format('style %.1f: flat-out curve, then a straight: throttle ceiling %.2f',style,low))
  assert(e.stats.exitRamp==nil and e.stats.exitFlat==1,'no ramp counted, one flat-out curve counted')
 end
 -- Courbe plus serrée prise à fond (lacet 8 °/s) : toujours aucune rampe.
 local e,f=fine(); e.states[2].persona.style=1
 local low=curve(e,f,2,{yaw=0.14})
 assert(low==1,'tighter flat-out curve: '..low)
 -- Témoins : vrai lever de pied dans la courbe (0,55), frein, accélérateur partiel (0,92) : rampe servie, jamais sous
 -- l'accélérateur le plus bas du virage.
 e,f=fine(); e.states[2].persona.style=1
 low=curve(e,f,2,{gas=0.55})
 assert(e.stats.exitRamp==1 and math.abs(low-K.exitFromAm)<1e-9,'witness: lifted to 0.55, ramp from exitFromAm: '..low)
 e,f=fine(); e.states[2].persona.style=1
 low=curve(e,f,2,{brake=0.5})
 assert(e.stats.exitRamp==1 and low<1,'witness: braking in the curve counts as a lift: '..low)
 e,f=fine(); e.states[2].persona.style=1
 low=curve(e,f,2,{gas=0.92})
 assert(e.stats.exitRamp==1 and low>=0.92-1e-9 and low<1,'witness: partial throttle 0.92 kept as the floor: '..low)
 -- Un lever bref au début d'une longue courbe compte (accélérateur le plus bas de tout le virage) : remise des gaz à la
 -- fin du virage, rampe servie. (Avant la décision du pilote du 6 décembre, ce témoin tenait l'accélérateur à fond
 -- 0,8 s avant la fin du virage : rampe d'abord, plus de rampe ensuite, LOCK_EXIT_RAMP_LATE_208.)
 e,f=fine(); e.states[2].persona.style=1
 local a=f.cars[2]; a.kmh=300; a.speed=300/3.6; a.yawRate=0.105; a.gas=0.6; F.tick(e,f,0.2); a.gas=0.8; F.tick(e,f,0.8)
 a.yawRate=0; a.gas=1; F.tick(e,f,1/60)
 assert(e.stats.exitRamp==1 and (e.commands[2].throttleLimit or 1)<1,'witness: short lift early in a long curve')
 -- 2.0.8-test2h5 (ajout, rien d'affaibli) : plancher = accélérateur le plus bas de tout le virage (0,6), jamais le dernier
 -- tenu (0,8) : rampe servie depuis exitFromAm.
 assert(math.abs((e.commands[2].throttleLimit or 1)-K.exitFromAm)<1e-9,'witness: floor from the lowest throttle of the whole corner: '..tostring(e.commands[2].throttleLimit))
 -- Interrupteur coupé : comportement d'avant (rampe après une courbe à fond). Avec aussi K.exitLateFull=0 (la courbe est
 -- tenue à fond jusqu'à sa fin : LOCK_EXIT_RAMP_LATE_208, décision du pilote du 6 décembre).
 local was,wasLate=K.exitNeedsLift,K.exitLateFull; K.exitNeedsLift=false; K.exitLateFull=0
 local ok,err=pcall(function()
  e,f=fine(); e.states[2].persona.style=1
  low=curve(e,f,2,{})
  assert(e.stats.exitRamp==1 and low<1,'switch off: ramp as before: '..low)
 end)
 K.exitNeedsLift=was; K.exitLateFull=wasLate; assert(ok,err)
end

-- Levers de pied à la sortie des longues courbes (course du 6 décembre à Spa, test2g, replay AC_061226-145043 : Matthieu
-- Dolce à la sortie de Pouhon à chaque tour, 270 km/h, lacet 6 °/s, accélérateur 255 pendant 0,5 s et plus, puis
-- 178-242 par paliers de 0,05 pendant 1,3 s ; 58 fois en 13,5 min) : IA déjà à fond depuis K.exitLateFull s à la fin
-- du virage : aucune rampe (décision du pilote du 6 décembre). Témoins : remise à fond juste à la fin, à fond tôt puis
-- nouveau lever, accélérateur presque plein (0,9), interrupteur coupé.
local function pouhon(e,f,steps)
 local a=f.cars[2]; a.kmh=270; a.speed=270/3.6; a.yawRate=0.105; a.brake=0
 for _,st in ipairs(steps) do a.gas=st[1]; F.tick(e,f,st[2]) end
 a.yawRate=0; a.gas=1
 local low=1
 for _=1,120 do F.tick(e,f,1/60); low=math.min(low,e.commands[2].throttleLimit or 1) end
 return low
end
tests.LOCK_EXIT_RAMP_LATE_208=function()
 assert(K.exitLateFull==0.2,'constant')
 for _,style in ipairs({0,0.5,1}) do
  local e,f=fine(); e.states[2].persona.style=style
  local low=pouhon(e,f,{{0.5,0.6},{1,0.6}})
  assert(low==1,string.format('style %.1f: already flat out 0.6 s before the end of the curve: no ramp (%.2f)',style,low))
  assert(e.stats.exitRamp==nil and e.stats.exitLate==1 and e.stats.exitFlat==nil,'one skipped ramp counted')
 end
 -- Résumé de la minute : compteur écrit, traduit.
 local J=require('src/journal')
 local e,f=fine(); e.stats.exitLate=3
 local s=J.summary(e,f)
 assert(s:find(' | pilotage fin : sorties progressives 0, erreurs a la limite 0, rampes evitees deja a fond 3',1,true),s)
 assert(J.english(s):find('fine driving: progressive exits 0, mistakes at the limit 0, ramps skipped, already flat out 3',1,true),J.english(s))
 -- Témoins : remise à fond 0,1 s avant la fin du virage, ou à la fin : rampe servie (style amateur : depuis exitFromAm).
 e,f=fine(); e.states[2].persona.style=1
 local low=pouhon(e,f,{{0.5,0.6},{1,0.1}})
 assert(e.stats.exitRamp==1 and math.abs(low-K.exitFromAm)<1e-9,'witness: floored 0.1 s before the end: ramp '..low)
 e,f=fine(); e.states[2].persona.style=1
 low=pouhon(e,f,{{0.5,0.6}})
 assert(e.stats.exitRamp==1 and math.abs(low-K.exitFromAm)<1e-9,'witness: floored at the end: ramp '..low)
 -- À fond au début, puis nouveau lever, remise à fond à la fin : le temps à fond repart de zéro, rampe servie.
 e,f=fine(); e.states[2].persona.style=1
 low=pouhon(e,f,{{1,0.5},{0.4,0.5}})
 assert(e.stats.exitRamp==1 and low<1,'witness: flat out early then lifted again: ramp '..low)
 -- Accélérateur presque plein (0,9) tenu : pas « à fond », rampe servie, jamais sous le plus bas du virage.
 e,f=fine(); e.states[2].persona.style=1
 low=pouhon(e,f,{{0.5,0.4},{0.9,0.6}})
 assert(e.stats.exitRamp==1 and low<1 and low>=0.5-1e-9,'witness: 0.9 held: ramp '..low)
 -- Interrupteur coupé : comportement d'avant (rampe même déjà à fond).
 local was=K.exitLateFull; K.exitLateFull=0
 local ok,err=pcall(function()
  e,f=fine(); e.states[2].persona.style=1
  low=pouhon(e,f,{{0.5,0.6},{1,0.6}})
  assert(e.stats.exitRamp==1 and e.stats.exitLate==nil and math.abs(low-K.exitFromAm)<1e-9,'switch off: ramp as before '..low)
 end)
 K.exitLateFull=was; assert(ok,err)
end

-- Points de freinage appris en course jamais prêts (test2f, Spa : « en attente d un tour complet » pendant 6 min) : le
-- compteur de tours d'AC change à la ligne d'arrivée, pas au départ de la boucle. Ligne d'arrivée à 30 % de la boucle,
-- tour compté une image avant ou une image après le retour de la boucle à 0, ou au même instant : prête après un tour
-- parcouru, jamais avant.
local function sessionStep(e,f,m,line)
 local a=F.place(f,3,f.cars[3].z+m,250)
 if line then a.lap=1+math.floor(a.z/f.length-line) end
 F.tick(e,f,1/60)
end
tests.LOCK_TOW_SESSION_READY_LINE_208=function()
 for _,line in ipairs({0.3,-0.005,0.005,0}) do
  local e,f=F.scene('C',3)
  for _=1,60 do sessionStep(e,f,100,line) end
  assert(e.fl.sess and not e.fl.sess.ready,string.format('line at %.3f: 0.6 lap driven, not ready yet',line))
  for _=1,45 do sessionStep(e,f,100,line) end
  assert(e.fl.sess.ready,string.format('line at %.3f: a full lap driven, ready (distance %.2f)',line,e.fl.sess.from[3] or -1))
 end
 -- Voiture reculée de 0,2 tour d'un coup : la distance repart de zéro (0,6 + 0,6 tour : pas prête).
 local e,f=F.scene('C',3)
 for _=1,60 do sessionStep(e,f,100,0.3) end
 sessionStep(e,f,-0.2*f.length,0.3)
 for _=1,60 do sessionStep(e,f,100,0.3) end
 assert(not e.fl.sess.ready,'moved back 0.2 lap at once: the lap starts again')
 -- Voiture avancée de 0,3 tour d'un coup (plus de K.sessionJump) : repart de zéro aussi.
 e,f=F.scene('C',3)
 for _=1,60 do sessionStep(e,f,100,0.3) end
 sessionStep(e,f,0.3*f.length,0.3)
 for _=1,60 do sessionStep(e,f,100,0.3) end
 assert(not e.fl.sess.ready,'moved 0.3 lap forward at once: the lap starts again')
end

-- ---------------------------------------------------------------------------------------------------------------
-- Voiture 21 (journal spa2f.log) : Miikka Tuominen, suspension 0,24, carrosserie 116, au pas à 30 km/h dans le mode
-- dégradé d'AC (allure de sa classe ici 239 km/h) à 3 651 m, une file derrière elle ; rythme habituel inconnu en course
-- (jugée lente 46 s plus tard) ; appelée aux stands à 4 km de leur entrée (circuit de 7 004 m). Scène : voiture 2 au
-- pas, voiture 3 derrière elle à 40 m à la même allure, joueur loin derrière ; o.susp, o.body : dégâts ; o.kmh : allure
-- de la voiture 2 ; o.entry : entrée des stands apprise (m, nil : inconnue) ; o.known : rythme habituel connu ;
-- o.profile : session. Rend e, f et la première image du dépannage demandé (nil : jamais) en o.time s.
local function learnAll(e,n,kmh) for i=2,n do local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=kmh/3.6 end; s.paceMean=kmh/3.6; s.longRatio=1; s.longRatioTime=K.longRatioMin+1 end end
local function crawler(o)
 o=o or {}
 local e,f=F.scene(o.profile or 'C',3); e.profiles[o.profile or 'C'].personalLineJitter=0; E.changed(e)
 f.length=7004; F.tick(e,f,1/60)
 local kmh=o.kmh or 30
 F.place(f,1,651,200); F.place(f,2,3651,kmh); F.place(f,3,3611,kmh)
 local towAt,abnAt
 for k=1,math.floor((o.time or 20)*60+0.5) do
  learnAll(e,3,239)
  if not o.known then e.states[2].longRatioTime=0 end
  local a2=f.cars[2]; a2.damageSuspension=o.susp or 0.24; a2.damageBody=o.body or 116
  e.pits.entrySpline=o.entry and o.entry/f.length or -1
  F.tick(e,f,1/60,true)
  if e.states[2].abnormal and not abnAt then abnAt=k/60 end
  if e.commands[2].recover and not towAt then towAt=k/60 end
 end
 return e,f,towAt,abnAt
end
-- Rythme inconnu : jugée lente en quelques secondes ; dépannée à son stand vers K.slowTowTime s au pas (réparée, elle
-- repart : pas d'abandon, suspension sous K.brokenSuspension), une ligne au journal ; entrée des stands inconnue ou à
-- 3 km : dépannée. Témoins : entrée des stands à 200 m (24 s à son allure) : pas de dépannage, une ligne ; voiture
-- intacte au pas, rythme inconnu : ni jugée ni dépannée (comme avant) ; vraiment cassée (suspension 0,6) : abandon ;
-- endommagée mais pas au pas (55 % de l'allure de sa classe, rythme connu) : arrêt demandé, jamais dépannée ;
-- interrupteur coupé : comme avant (jamais jugée sur 20 s, rythme inconnu).
tests.LOCK_SLOW_CRAWL_TOWED_208=function()
 for _,entry in ipairs({false,6800}) do
  local e,f,towAt,abnAt=crawler({entry=entry or nil})
  assert(abnAt and abnAt<=K.slowObstacleTime+1,'damaged crawler, own pace unknown: judged slow within seconds: '..tostring(abnAt))
  assert(towAt and towAt>=K.slowTowTime-0.1 and towAt<=K.slowTowTime+1.5,string.format('entry %s: towed after about %d s at a crawl: %s',tostring(entry),K.slowTowTime,tostring(towAt)))
  assert(e.commands[2].recoverReason=='lente et endommagee','tow reason')
  assert(count(e,'IA lente et endommagee au pas: Driver_2 (30 km/h')==1,'one log line')
  local line=lineOf(e,'IA lente et endommagee au pas: Driver_2')
  local m=line and tonumber(line:match('entree des stands a (%d+) m'))
  assert(entry and m and m>3000 and m<3149 or not entry and line and line:find('entree des stands inconnue',1,true),'pit entry in the log line: '..tostring(line))
  assert(not e.states[2].retirePending,'repaired, not retired (suspension under brokenSuspension)')
  assert(not e.commands[3].recover,'the car behind is never towed')
 end
 local e,_,towAt=crawler({entry=3851})
 assert(not towAt and count(e,'de l entree des stands (')==1,string.format('witness: pit entry 200 m away: no tow (%s), one line (%s)',tostring(towAt),tostring(lineOf(e,'IA lente et endommagee'))))
 e,_,towAt=crawler({susp=0,body=0})
 assert(not towAt and not e.states[2].abnormal,'witness: intact crawler, own pace unknown: neither judged nor towed (as before)')
 e,_,towAt=crawler({susp=0,body=0,known=true})
 assert(not towAt and e.states[2].abnormal,'witness: intact crawler, own pace known: judged slow, never towed')
 -- Alerte « IA anormalement lente » (K.slowLogTime s, une voiture derrière) : plafond d'accélérateur de l'app écrit.
 e=crawler({time=K.slowLogTime+2})
 assert(count(e,'limite d accelerateur app 1.00, niveau')==1,'throttle limit in the slow AI warning')
 e,_,towAt=crawler({susp=0.6})
 assert(towAt and e.states[2].retirePending=='lente et endommagee','witness: truly broken: retires')
 e,_,towAt=crawler({kmh=130,known=true,time=40})
 assert(not towAt and e.states[2].abnormal and e.commands[2].rulePit,'witness: damaged at 55 % of its pace: pit stop asked, never towed')
 local was=K.slowCrawlTow; K.slowCrawlTow=false
 local ok,err=pcall(function()
  local e2,_,tow2,abn2=crawler({})
  assert(not tow2 and not abn2,'switch off: as before')
 end)
 K.slowCrawlTow=was; assert(ok,err)
end

-- ---------------------------------------------------------------------------------------------------------------
-- Suiveurs de la voiture 21 (journal spa2f.log, lignes « evitement: ») : Cook à 81 m, 1,6 m de côté dans son cap,
-- -0,3 / 3,9 m de la trajectoire ; Bensimon à 146 m, 1,4 m, 0,0 / 4,0 m : part 0, niveau jamais coupé. Scène : suiveur
-- 2 à 100 km/h, voiture 3 arrêtée à 200 m, xo m de côté dans le cap ; écarts à la trajectoire fixés (la : suiveur,
-- lb : obstacle ; nil : inconnu).
local function trackAvoid(xo,la,lb)
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); E.changed(e)
 for i=1,3 do local a=f.cars[i]; a.leftWidth=6; a.rightWidth=6; a.aiLevel=1.0 end
 F.tick(e,f,1/60)
 local s2=e.states[2]
 local z2,zo=0,200
 local minLevel,base,share=9,nil,nil
 for k=1,60*7 do
  F.place(f,1,-20000,150)
  local a3=F.place(f,3,zo,0,xo); a3.stopped=30
  local a2=F.place(f,2,z2,100,0)
  F.sense(f)
  a2.trackLatValid=la~=nil; a2.trackLat=la or 0
  if lb~=nil then a3.lineLatValid=true; a3.lineLat=lb; a3.lineDist=math.abs(lb) else a3.lineLatValid=false; a3.lineLat=0 end
  f.senseOff=true; F.tick(e,f,1/60); f.senseOff=false
  z2=z2+100/3.6/60
  local lv=e.commands[2].level
  if k<5 then base=lv end
  if s2.state=='AVOID' then share=s2.avoidShare end
  if zo-z2>10 and lv<minLevel then minLevel=lv end
  if zo-z2<6 then break end
 end
 return {e=e,share=share,min=minLevel,base=base}
end
tests.LOCK_AVOID_TRACK_FRAME_208=function()
 for _,c in ipairs({{-1.6,-0.3,3.9},{-1.4,0.0,4.0},{1.6,0.3,-3.9}}) do
  local r=trackAvoid(c[1],c[2],c[3])
  assert(r.share==0,string.format('%+.1f m in the heading frame, %+.1f / %+.1f m from the line: no overlap (share %s)',c[1],c[2],c[3],tostring(r.share)))
  assert(r.min>=r.base-0.01,string.format('level kept (base %.3f, min %.3f)',r.base,r.min))
 end
 -- Témoins : écarts à la trajectoire d'accord avec le cap (obstacle à 1,6 m de la trajectoire) : chevauchement, niveau
 -- coupé comme avant ; écart de l'obstacle inconnu : repère du cap comme avant.
 local r=trackAvoid(-1.6,0,-1.6)
 assert(r.share and r.share>0 and r.min<r.base-0.01,'witness: obstacle 1.6 m from the line: overlap, level cut: '..tostring(r.share))
 r=trackAvoid(-1.6,-0.3,nil)
 assert(r.share and r.share>0,'witness: obstacle line offset unknown: heading frame as before: '..tostring(r.share))
 -- Écart de l'IA à la trajectoire inconnu (jugement des contacts coupé, IA rapide) : jamais estimé de son décalage
 -- commandé : repère du cap comme avant.
 r=trackAvoid(-1.6,nil,3.9)
 assert(r.share and r.share>0,'witness: own offset from the line not measured: heading frame as before: '..tostring(r.share))
 -- Repère de la piste plus serré que celui du cap (obstacle à 3 m dans le cap, 1,8 m selon la piste) : jamais plus
 -- d'évitement qu'avant (repère du cap retenu : aucun chevauchement).
 r=trackAvoid(3,1.2,3)
 assert(r.share==0 and r.min>=r.base-0.01,'witness: track frame closer than the heading frame: as before, no overlap ('..tostring(r.share)..')')
 local was=K.avoidTrackLat; K.avoidTrackLat=false
 local ok,err=pcall(function() local r2=trackAvoid(-1.6,-0.3,3.9); assert(r2.share and r2.share>0,'switch off: heading frame as before') end)
 K.avoidTrackLat=was; assert(ok,err)
end

-- ---------------------------------------------------------------------------------------------------------------
-- IA dépannées restées à leur emplacement (course test2e du 6 décembre à Spa : Röjsel dépanné à 614,1 s, réveillé à
-- 634,2 s, encore là à 704,2 s, jamais reparti ; Gecchele 183,4 / 203,5 / 273,5 s ; reparties : 346,6 → 356,5 s,
-- 388,8 → 402,6 s, 469,0 → 472,9 s) ; décision du pilote du 6 décembre, questionnaire 4. Bancs de tests/review207a.lua.
local J=require('src/journal')
local function lines(e,text) local out={}; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then out[#out+1]=r.message end end return out end
local function raceScene(profile,sessionType)
 local e,f=F.scene(profile or 'C',4); local p=e.profiles[profile or 'C']
 if sessionType then f.type=sessionType; e.g.autoProfile=false; e.g.manualProfile=profile or 'C' end -- 2.0.9.1 : séance d'un autre type, profil Course choisi à la main
 p.neutralization='fcy'; p.redFlagEnabled=false; p.pitRepair=true
 E.changed(e); e.startedAt=-1000; e.teleportCap=true
 F.place(f,1,-6000,150); F.place(f,2,-4000,150); F.place(f,3,1000,150); F.place(f,4,-2000,150)
 F.tick(e,f,1)
 return e,f,e.incidents
end
local function still(e,f) local a=F.place(f,3,1000,0,3.7); a.damageSuspension=0; F.place(f,4,-2000,150); F.tick(e,f,1/60) end
local function towedIntact(e,f,t,late)
 local d=t.cars[3]
 for _=1,90*60 do still(e,f); if d.cannot then break end end
 for _=1,math.floor(((K.unfitTowMax or 3)+1)*60) do if e.commands[3].recover then break end; still(e,f) end
 assert(e.commands[3].recover and e.states[3].retirePending==nil,'scene: intact car towed, never retired')
 -- late : le jeu ne déplace la voiture qu'une image plus tard, la demande n'étant plus là à ce moment.
 if late then still(e,f); e.commands[3].recover=false end
 local a=f.cars[3]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0; a.teleport=true; F.tick(e,f,1/60); a.teleport=false
end
local function applier()
 local host=require('tests/host').create(true)
 physics.preventAIFromRetiring=function(index) host.noRetires=host.noRetires or {}; host.noRetires[index]=(host.noRetires[index] or 0)+1 end
 local A=require('src/applier'); local a=A.new(); assert(A.access(a))
 -- 2.0.9.1 : lignes de l'applicateur gardées à part (host.notes), jamais dans le journal du moteur.
 host.notes={}; a.note=function(level,text) host.notes[#host.notes+1]=text end
 local function apply(e,f,now)
  local saved={}; for i=1,f.count do saved[i]=e.commands[i].active; if i~=3 then e.commands[i].active=false end end
  A.apply(a,f,e.commands,e.g,now)
  for i=1,f.count do e.commands[i].active=saved[i] end
 end
 local function done() require('src/grid').retireGuard=false; physics.preventAIFromRetiring=nil end
 return host,apply,done
end
local function stay(e,f,t,apply,seconds) for _=1,math.floor(seconds*60) do F.tick(e,f,1/60); apply(e,f,t.now) end end
-- Dépannée, réparée à son emplacement (retenue de l'app) ; rend l'instant de la dernière retenue.
local function repaired(e,f,t,apply)
 local pc=e.pits.cars[3]; local cmd=e.commands[3]; local last=t.now
 for _=1,math.floor(((pc.repairTime or 0)+1)*60) do F.tick(e,f,1/60); apply(e,f,t.now); if cmd.pitHold or cmd.stopHold then last=t.now end end
 return last
end

-- Restée à son emplacement sans retenue : réveillée à +K.towWakeAfter s (une ligne) ; replacée une seule fois à
-- +K.towReplaceAfter s (une ligne traduite, avec la ligne de diagnostic : d'où elle a été dépannée, pédales, rapport),
-- plus aucun réveil ensuite ; toujours arrêtée K.towReplaceRetire s plus tard : abandon, garée, une ligne ; jamais un
-- second replacement.
tests.LOCK_TOWED_AI_REPLACED_BOX_208=function()
 -- 2.0.8 (série du 8 décembre) : origine du dépannage notée aussi quand la voiture est encore en piste à l'image où la
 -- demande est vue, puis déplacée après la fin de la demande.
 do
  local e,f,t=raceScene(); towedIntact(e,f,t,true)
  local from=e.pits.cars[3].towFrom
  assert(from and math.abs(from*f.length-1000)<1,'tow origin kept when the car is moved one frame later ('..tostring(from)..')')
 end
 do
  local e,f,t=raceScene()
  e.pits.entrySpline=2000/f.length
  local host,apply,done=applier()
  local ok,err=pcall(function()
   towedIntact(e,f,t)
   local last=repaired(e,f,t,apply)
   local before=host.teleports
   stay(e,f,t,apply,last+K.towReplaceAfter-1-t.now)
   assert(host.teleports==before and count(e,'replacee')==0,'never put back before K.towReplaceAfter s')
   assert(count(e,'IA reveillee a son stand')==1 and (host.awakes[2] or 0)>0,'woken first, one line')
   stay(e,f,t,apply,2)
   assert(host.teleports==before+1,'put back once ('..(host.teleports-before)..')')
   local got=lines(e,'IA bloquee a son emplacement replacee')
   assert(#got==1,'one line ('..#got..')')
   local since,stopped,free,kicks=got[1]:match('^IA bloquee a son emplacement replacee (%d+) s apres son depannage %(arretee depuis (%d+) s, (%d+) s sans retenue de l app, (%d+) reveil%(s%)%), Driver_3$')
   assert(since and tonumber(free)>=K.towReplaceAfter and tonumber(kicks)>=5,got[1])
   assert(J.english(got[1])==string.format('AI stuck in its pit box put back %s s after its recovery (stopped for %s s, %s s without an app hold, %s wake-up(s)), Driver_3',since,stopped,free,kicks),tostring(J.english(got[1])))
   local diag=lines(e,'IA restee aux stands, diagnostic: Driver_3')
   assert(#diag==1 and diag[1]:find('depannee depuis 1000 m (ecart a la trajectoire 3.7 m, entree des stands 1000 m plus loin), gaz 0.00 frein 0.00 rapport 0, ',1,true),'diagnostic line: '..tostring(diag[1]))
   assert(J.english(diag[1]):find('^AI still in the pits, diagnostic: Driver_3, recovered from 1000 m %(3.7 m from the racing line, pit entry 1000 m further on%), throttle 0.00 brake 0.00 gear 0, %d+ wake%-up%(s%)$'),tostring(J.english(diag[1])))
   local a=f.cars[3]; a.teleport=true; F.tick(e,f,1/60); apply(e,f,t.now); a.teleport=false
   local woke=host.awakes[2] or 0
   stay(e,f,t,apply,K.towReplaceRetire-3)
   assert(not e.states[3].retired and e.states[3].retirePending==nil,'not retired before K.towReplaceRetire s')
   assert((host.awakes[2] or 0)==woke,'never woken after the replacement')
   stay(e,f,t,apply,3)
   assert(e.states[3].retired and e.commands[3].scPark,'still stopped: retired, parked until the end')
   assert(count(e,'IA abandonnee: Driver_3 depannee a son stand (toujours bloquee), hors course')==1,'one retirement line')
   stay(e,f,t,apply,K.towReplaceAfter+5)
   assert(host.teleports==before+1 and count(e,'replacee')==1 and #lines(e,'IA restee aux stands, diagnostic')==1,'never put back twice, one diagnostic')
  end)
  done(); assert(ok,err)
 end
 -- Replacée, puis demande d'arrêt d'AC à son emplacement : jamais abandonnée ; ligne de K.towBackLog s écrite, un seul
 -- diagnostic pour l'épisode.
 do
  local e,f,t=raceScene(); local host,apply,done=applier()
  local ok,err=pcall(function()
   towedIntact(e,f,t); local last=repaired(e,f,t,apply); local before=host.teleports
   stay(e,f,t,apply,last+K.towReplaceAfter+1-t.now)
   assert(host.teleports==before+1,'scene: put back once')
   f.cars[3].requestingPit=true
   stay(e,f,t,apply,K.towBackLog)
   assert(not e.states[3].retired and count(e,'IA encore aux stands ')>=1,'AC pit request after the replacement: never retired, 90 s line written')
   assert(#lines(e,'IA restee aux stands, diagnostic')==1,'one diagnostic per episode ('..#lines(e,'IA restee aux stands, diagnostic')..')')
  end)
  done(); assert(ok,err)
 end
 -- Témoins : partie +3,9 s ou +13,8 s après la dernière retenue (dans la voie, puis en piste) : ni replacée ni abandonnée.
 for _,leave in ipairs({3.9,13.8}) do
  local e,f,t=raceScene(); local host,apply,done=applier()
  local ok,err=pcall(function()
   towedIntact(e,f,t); local last=repaired(e,f,t,apply); local before=host.teleports
   stay(e,f,t,apply,last+leave-t.now)
   local a=f.cars[3]; a.inPitBox=false; a.kmh=40; a.speed=40/3.6
   stay(e,f,t,apply,K.towReplaceAfter+K.towReplaceRetire+5)
   assert(host.teleports==before and count(e,'replacee')==0 and not e.states[3].retired and e.states[3].retirePending==nil,'left after '..leave..' s: never put back nor retired')
  end)
  done(); assert(ok,err)
 end
 -- Demande d'arrêt d'AC à son emplacement : jamais replacée ni abandonnée.
 do
  local e,f,t=raceScene(); local host,apply,done=applier()
  local ok,err=pcall(function()
   towedIntact(e,f,t); repaired(e,f,t,apply); local before=host.teleports
   f.cars[3].requestingPit=true
   stay(e,f,t,apply,K.towReplaceAfter+K.towReplaceRetire+5)
   assert(host.teleports==before and not e.states[3].retired and e.states[3].retirePending==nil,'AC pit request: never put back nor retired')
  end)
  done(); assert(ok,err)
 end
 -- Remplacement à l'emplacement coupé : comme la 2.0.7.1, réveillée sans fin, jamais replacée ni abandonnée.
 local saved=K.towReplaceBox; K.towReplaceBox=false
 local ok,err=pcall(function()
  local e,f,t=raceScene(); local host,apply,done=applier()
  local ok2,err2=pcall(function()
   towedIntact(e,f,t); repaired(e,f,t,apply); local before=host.teleports
   stay(e,f,t,apply,K.towReplaceAfter+K.towReplaceRetire+10)
   assert(host.teleports==before and not e.states[3].retired and e.states[3].retirePending==nil and (host.awakes[2] or 0)>=20,'switch off: woken without end, never put back nor retired')
  end)
  done(); assert(ok2,err2)
 end)
 K.towReplaceBox=saved; assert(ok,err)
end

-- IA entrée d'elle-même dans la voie des stands en course (Kumpumäki, test2e : entrée à 186,9 s, jamais ressortie, aucune
-- ligne) : encore aux stands K.towBackLog s après son entrée, sans retenue : une ligne traduite. Témoins : repartie après
-- 30 s : aucune ligne ; course pas lancée : aucune ligne ; diagnostic coupé : aucune ligne.
local function selfLane(o)
 local e,f,t=raceScene(o.profile)
 local host,apply,done=applier()
 local ok,err=pcall(function()
  if o.notStarted then f.started=false end
  local a=f.cars[3]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0
  if o.repair then a.repairingNative=true; stay(e,f,t,apply,o.repair); a.repairingNative=false end
  stay(e,f,t,apply,o.stay)
  if o.leave then a.inPitBox=false; a.pit=false; F.place(f,3,1500,80); stay(e,f,t,apply,K.towBackLog) end
 end)
 done(); assert(ok,err)
 return e
end
-- Essais en jeu du 22 décembre 2026 : voiture du joueur conduite par le pilote automatique d'AC, donc par l'app, déclarée « Retired »
-- par AC à son stand (drapeau rouge) et jamais repartie ; la remise au stand la réveille : une fois, cette voiture seulement.
tests.LOCK_DRIVEN_CAR_LEAVES_ITS_BOX_220T=function()
 local function run(o)
  local e,f,t=raceScene(); local host,apply,done=applier(); local n,first,again
  local ok,err=pcall(function()
   local a=f.cars[3]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0; a.autopilot=o.auto~=false; f.view=o.view or 3; a.requestingPit=o.ask==true
   -- Deuxième essai du même jour : voiture ramenée à son emplacement par AC, demande d'arrêt de l'app restée ouverte.
   if o.back then local c=e.pits.cars[3]; c.backAt=e.time; c.backFree=e.time; e.written=e.written or {}; e.written[3]=setmetatable({pitRequest=true},{__index=e.written[3]}) end
   local before=host.teleports
   stay(e,f,t,apply,K.viewReplaceAfter-3); first=host.teleports-before
   stay(e,f,t,apply,6); n=host.teleports-before
   stay(e,f,t,apply,K.viewReplaceAfter+10); again=host.teleports-before; assert(o.auto==false or o.view==0 or e.commands[3].noRetire==true,'AC never retires it in its box')
  end)
  done(); assert(ok,err); return first,n,again,count(e,'voiture conduite par l app: arretee a son stand')
 end
 local first,n,again,said=run({}); assert(first==0 and n==1 and again==1 and said==1,'put back once, not before '..K.viewReplaceAfter..' s: '..first..' '..n..' '..again..' '..said)
 local _,_,back=run({back=true}); assert(back==1,'back in its box with an old request of the app: put back once ('..back..')')
 local _,_,other=run({view=0}); assert(other==0,'other AI: unchanged')
 _,_,other=run({auto=false}); assert(other==0,'human at the wheel: never moved')
 _,_,other=run({ask=true}); assert(other==0,'pit stop still asked for: left alone')
end
tests.LOCK_TOWED_DIAG_208=function()
 local e=selfLane({stay=K.towBackLog+5})
 local got=lines(e,'apres son entree dans la voie')
 assert(#got==1,'one line ('..#got..')')
 local since,free=got[1]:match('^IA restee aux stands (%d+) s apres son entree dans la voie %(a son emplacement, (%d+) s sans retenue, 0 km/h, gaz 0.00 frein 0.00 rapport 0 ; demande d arret AC: non ; reparation AC: non ; retraite CSP: [%a]+%), Driver_3$')
 assert(since and math.abs(tonumber(free)-K.towBackLog)<=1,got[1])
 assert(J.english(got[1]):find('^AI still in the pits %d+ s after entering the lane %(in its pit box, %d+ s without a hold, 0 km/h, throttle 0.00 brake 0.00 gear 0; AC pit request: no; AC repair: no; CSP retirement: %a+%), Driver_3$'),tostring(J.english(got[1])))
 assert(not e.states[3].retired and e.states[3].retirePending==nil and count(e,'replacee')==0,'diagnostic only: no change of behaviour')
 -- Réparation d'AC 30 s à son emplacement : le décompte part de sa fin.
 e=selfLane({repair=30,stay=K.towBackLog-5})
 assert(#lines(e,'apres son entree dans la voie')==0,'witness: AC repair for 30 s: no line before K.towBackLog s after it')
 e=selfLane({repair=30,stay=K.towBackLog+2})
 assert(#lines(e,'apres son entree dans la voie')==1,'witness: AC repair for 30 s: one line K.towBackLog s after it')
 e=selfLane({stay=30,leave=true})
 assert(#lines(e,'apres son entree dans la voie')==0,'witness: left after 30 s: no line')
 e=selfLane({stay=K.towBackLog+5,notStarted=true})
 assert(#lines(e,'apres son entree dans la voie')==0,'witness: race not started: no line')
 local saved=K.towDiag; K.towDiag=false
 local ok,err=pcall(function() local e2=selfLane({stay=K.towBackLog+5}); assert(#lines(e2,'apres son entree dans la voie')==0,'switch off: no line') end)
 K.towDiag=saved; assert(ok,err)
end

-- 2.0.8-test2h4 (Tastakrad, Overtake, 6 décembre, qualifications d'endurance Hypercars et GT3, journal joint : 33 voitures
-- en « tour de sortie: … laisse filer la voiture devant (ecart vise 2 s) » dès la sortie des stands, dont les deux
-- Ferrari ; « classes reconnues: 1 = 12 voiture(s) …, motif ; 4 = 22 voiture(s) …, motif ») : une voiture d'une classe
-- plus rapide ne garde jamais 2 s derrière une voiture d'une classe plus lente sur son tour de sortie.
tests.LOCK_QUALI_EXIT_GAP_CLASS_208=function()
 local Q=require('src/quali')
 local function run(mine,ahead,p,classified)
  local e,f=F.scene('Q',3); e.frame=f
  local a=f.cars[2]; a.control=true; a.player=false; a.splineValid=true; a.spline=0.2; a.speed=50
  local b=f.cars[3]; b.pit=false; b.valid=true
  local row=e.perception.rows[2]; row.count=1; row.front=1
  local r=row.neighbors[1]; r.index=3; r.gap=25; r.long=25; r.lat=0; r.sa=0
  e.states[2].classified=classified~=false; e.states[2].class=mine
  e.states[3].classified=classified~=false; e.states[3].class=ahead
  local t={active=true,push={},cars={}}
  local c={gapDrop=0,gapLogged=false}; local cmd={}
  local before=count(e,'tour de sortie: ')
  Q.exitGap(t,e,a,c,2,cmd,true,0,10,0.5,p)
  return c.gapDrop,cmd.levelScale,count(e,'tour de sortie: ')-before
 end
 local multi={multiClass=true}
 local drop,scale,lines=run(1,4,multi)
 assert(drop==0 and scale==nil and lines==0,'Hypercar (class 1) 0.5 s behind a GT3 (class 4) on its out-lap: no gap kept')
 -- Témoins : même classe (son journal : 2 s visées), GT3 derrière une Hypercar, multi-classe coupé, voitures pas encore
 -- classées, appel sans réglages : écart gardé comme avant.
 for _,w in ipairs({{4,4,multi},{1,1,multi},{4,1,multi},{1,4,{multiClass=false}},{1,4,multi,false},{1,4,nil}}) do
  drop,scale,lines=run(w[1],w[2],w[3],w[4])
  assert(drop>0 and scale and scale<1 and lines==1,string.format('witness: class %d behind class %d (%s): gap kept',w[1],w[2],w[3]==nil and 'no settings' or w[4]==false and 'not classified' or tostring(w[3].multiClass)))
 end
end
-- Même règle par le moteur (motifs de classe comme dans son journal, réglages de la séance passés jusqu'à la règle) :
-- Hypercar (car_2, classe 1) à 30 m derrière une GT3 (car_3, classe 4) au début de son tour de sortie : aucune baisse ;
-- témoins : multi-classe coupé, même classe : écart rouvert comme en Beta 1.62.
tests.LOCK_QUALI_EXIT_GAP_CLASS_ENGINE_208=function()
 local function run(multi,patterns)
  local e,f=F.scene('Q',3); local p=e.profiles.Q
  p.qualiTraffic=true; p.multiClass=multi; p.classPatterns=patterns; E.changed(e)
  F.place(f,1,1000-3000,150); F.place(f,2,1000,150); F.place(f,3,1030,150)
  F.tick(e,f,1/60)
  for i=2,3 do local q=e.quali.cars[i]; q.noDrop=false; q.exitAt=e.time; q.out=true; q.outLap=f.cars[i].lap end
  F.tick(e,f,K.qualiOutRamp*1.5)
  return e.quali.cars[2].gapDrop,count(e,'laisse filer la voiture devant')
 end
 local drop,lines=run(true,'car_2:1,car_3:4')
 assert(drop==0 and lines==0,'class 1 behind class 4, multi-class on: no gap drop ('..tostring(drop)..', '..lines..' lines)')
 drop,lines=run(false,'car_2:1,car_3:4')
 assert(drop>0 and lines==1,'witness: multi-class off: gap drop kept')
 drop,lines=run(true,'car_2:4,car_3:4')
 assert(drop>0 and lines==1,'witness: same class: gap drop kept')
end

-- 2.0.8-test2h5 (course du pilote du 6 décembre, journal AdvancedIA.log et replay AC_061226-180229 : Yazeed Al-Rajhi et
-- Loïc Coria accidentés au premier tour, presque un tour de retard, « roule devant elle sans l avoir doublee » à la pose
-- de la voiture de sécurité devant le meneur, retenus, puis « doublee par … place a rendre » sept fois au freinage des
-- épingles ; file jamais formée, voiture de sécurité en piste de 142 s à 728 s ; décision du pilote : comme en F1, ils la
-- doublent pour rejoindre la fin du peloton). Scène de tests/review164e.lua : voiture de sécurité car_8 en piste à
-- 2000 m, meneur car_2 derrière elle.
local Incidents=require('src/incidents')
local function scScene(z,lapped,multi,prep)
 local e,f=F.scene('C',8); C.preset('Course','C',e.profiles.C); local p=e.profiles.C; p.neutralization='sc'
 if multi then p.multiClass=true end
 E.changed(e); e.g.safetyCarModel='car_8'
 if multi then e.states[4].class=2; e.states[4].classified=true end
 f.sessionLaps=30; f.leaderLaps=10; f.timedRace=false; f.left=1000
 F.place(f,8,0,0); f.cars[8].pit=true; f.cars[8].inPitBox=true
 local order={}; local L={[8]=11}
 for i=1,6 do
  if z[i] then F.place(f,i,z[i],100); f.cars[i].lap=lapped[i] and 10 or 11; L[i]=f.cars[i].lap; order[#order+1]=i
  else f.cars[i].pit=true; f.cars[i].inPitBox=true end
 end
 table.sort(order,function(x,y) if (lapped[x] and 1 or 0)~=(lapped[y] and 1 or 0) then return not lapped[x] end return z[x]>z[y] end)
 for k,i in ipairs(order) do f.cars[i].position=k end
 local n=#order; for i=1,7 do if not z[i] then n=n+1; f.cars[i].position=n end end
 F.place(f,7,6000,0); f.cars[7].lap=11; L[7]=11
 local t=e.incidents
 for _=1,900 do F.tick(e,f,0.1); if t.safetyPhase=='exit' then break end end
 assert(t.safetyPhase=='exit','Safety Car released')
 f.cars[7].pit=true; f.cars[7].inPitBox=true
 F.place(f,8,2000,100); f.cars[8].pit=false; f.cars[8].inPitBox=false; f.cars[8].lap=11
 if prep then prep(e,f,t) end
 F.tick(e,f,0.1); assert(t.safetyPhase=='out','Safety Car on track')
 return e,f,t,L
end
local function glide(e,f,L,i,z) local a=f.cars[i]; while math.abs(z-a.z)>0.5 do F.place(f,i,a.z+(z>a.z and 0.5 or -0.5),100); a.lap=L[i]; F.tick(e,f,1/60) end; F.place(f,i,z,100); a.lap=L[i]; F.tick(e,f,1/60) end
tests.LOCK_SC_LAPPED_WAVED_208=function()
 -- Attardée (car_4, un tour de retard) entre la voiture de sécurité et le meneur : autorisée à la doubler, puis fin de la file.
 local e,f,t,L=scScene({[4]=1975,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[4]=true})
 F.tick(e,f,0.5)
 assert(t.cars[4].scWave and Incidents.unlapping(t,4) and t.cars[4].scFree,'lapped AI between the Safety Car and the leader: waved past')
 assert(count(e,'voiture de securite: Driver_4 attardee entre elle et le meneur, autorisee a la doubler')==1,'one line')
 glide(e,f,L,4,2030); F.tick(e,f,0.5)
 assert(count(e,'doublee par')==0 and #t.scPasses==0 and not t.cars[4].scPassed,'no place to give back')
 assert(t.cars[4].unlapOut and not t.cars[4].scWave and not Incidents.unlapping(t,4) and not t.cars[4].inTrain,'ahead of her: joins the tail, never counted in the queue')
 assert(count(e,'voiture de securite: Driver_4 attardee l a doublee, rejoint la fin de la file')==1,'one line')
 assert(count(e,'voiture de securite: Driver_4 attardee devant elle')==0,'no second line once it has passed')
 -- Décision du pilote du 6 décembre au soir (questionnaire) : aussi en course multi-classe (attardée sur le meneur général).
 do
  local e2,f2,t2=scScene({[4]=1975,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[4]=true},true)
  assert(t2.classes==2,'scene: multi-class race')
  F.tick(e2,f2,0.5)
  assert(t2.cars[4].scWave and Incidents.unlapping(t2,4),'multi-class race too: waved past')
  assert(count(e2,'voiture de securite: Driver_4 attardee entre elle et le meneur, autorisee a la doubler')==1,'multi-class: one line')
 end
 local J=require('src/journal')
 assert(J.english('voiture de securite: Driver_4 attardee entre elle et le meneur, autorisee a la doubler')=='Safety Car: lapped car Driver_4 between it and the leader, allowed to pass it','english (waved)')
 assert(J.english('voiture de securite: Driver_4 attardee l a doublee, rejoint la fin de la file')=='Safety Car: lapped car Driver_4 has passed it, joins the back of the queue','english (passed)')
 assert(J.english('voiture de securite: Driver_4 attardee devant elle, rejoint la fin de la file')=='Safety Car: lapped car Driver_4 ahead of it, joins the back of the queue','english (ahead)')
 assert(t.unlapTail>0 and t.unlapTail~=4,'last car of the queue known: race pace until it gets there')
 -- Le meneur, lui, ne la double jamais (règle d'avant : place à rendre).
 glide(e,f,L,2,2015); F.tick(e,f,0.2)
 assert(count(e,'voiture de securite: doublee par Driver_2')==1 and t.cars[2].scPassed,'witness: the leader passing her owes the place')
 -- Attardée devant elle sans l'avoir doublée (pose devant le meneur) : ni retenue, ni place à rendre, fin de la file.
 e,f,t,L=scScene({[4]=2090,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[4]=true})
 F.tick(e,f,0.5)
 assert(t.cars[4].unlapOut and not t.cars[4].scLift and not t.cars[4].scPassed,'lapped AI ahead of her: not held')
 assert(count(e,'voiture de securite: Driver_4 attardee devant elle, rejoint la fin de la file')==1 and count(e,'sans l avoir doublee')==0,'one line')
 -- Témoin : meneur devant elle sans l'avoir doublée : il lève le pied (règle d'avant).
 e,f,t,L=scScene({[2]=2050,[3]=1880,[5]=1860,[6]=1840},{})
 F.tick(e,f,0.5)
 assert(t.cars[2].scLift and not t.cars[2].unlapOut and count(e,'voiture de securite: Driver_2 roule devant elle')==1,'witness: leader ahead of her still lifts')
 -- Témoin : joueur attardé entre elle et le meneur : règles d'avant (jamais autorisé, place à rendre).
 e,f,t,L=scScene({[1]=1975,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[1]=true})
 F.tick(e,f,0.5)
 assert(not t.cars[1].scWave and not Incidents.unlapping(t,1) and count(e,'autorisee a la doubler')==0,'witness: the player is never waved')
 glide(e,f,L,1,2030); F.tick(e,f,0.2)
 assert(count(e,'voiture de securite: doublee par Driver_1')==1,'witness: the player still owes the place')
end
-- Même course : attardée autorisée partie, la file se forme et la voiture de sécurité rentre sans attendre l'attardée.
tests.LOCK_SC_LAPPED_WAVED_IN_208=function()
 local e,f,t,L=scScene({[4]=1975,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[4]=true})
 F.tick(e,f,0.5); glide(e,f,L,4,2030); glide(e,f,L,4,2400)
 local at=e.time
 for _=1,90*60 do F.tick(e,f,1/60); if t.safetyPhase~='out' then break end end
 assert(t.safetyPhase=='in' and e.time-at<K.scMinOut+5,'Safety Car comes in once the queue has formed: '..tostring(t.safetyPhase)..' after '..(e.time-at))
 assert(count(e,'peloton non regroupe')==0 and count(e,'doublee par')==0,'queue formed without the lapped car, no place owed')
 -- Fin de la neutralisation : attardée oubliée (plus d'exemption).
 t.neutral=false; t.neutralMode='local'; F.tick(e,f,1/60)
 assert(not t.cars[4].unlapOut and not t.cars[4].scWave and not t.cars[4].scFree and not t.waved,'forgotten once the neutralisation is over')
end

-- 2.0.8-test2h5 (même course, premier tour, 83,6 s : Yazeed, Loïc et Bernt arrêtés sur la trajectoire « attend le passage
-- du peloton » derrière Miikka et Henning, eux aussi accidentés, qui rampaient à 8 km/h ; 4,8 s d'attente, VSC puis voiture
-- de sécurité ; décision du pilote) : une autre voiture accidentée plus lente que la vitesse d'obstacle n'est pas un
-- peloton ; témoins : voiture en course à 8 km/h, accidentée qui roule à 40 km/h : retiennent comme avant.
tests.LOCK_LAP1_WAIT_CRASHED_CRAWL_208=function()
 local L=5300
 local p={rejoinGap=120,obstacleSpeedKmh=25}
 local function frame(d,kmh)
  local a={valid=true,splineValid=true,spline=0.5,kmh=0,pit=false}
  local b={valid=true,splineValid=true,spline=0.5-d/L,kmh=kmh,pit=false}
  return {length=L,count=2,cars={a,b}}
 end
 local crashed={cars={{incident=true},{incident=true}}}
 local racing={cars={{incident=true},{incident=false}}}
 -- 2.0.8-test2h15 (premier tour jugé comme la course, décision du pilote du 7 décembre ; adapté avec son accord) : dans
 -- p.rejoinGap m (avant : jusqu'à K.rejoinLap1Gap m).
 for _,d in ipairs({60,100,115}) do
  assert(not Incidents.trafficTest(frame(d,8),1,p,true,crashed),d..' m: another crashed car crawling at 8 km/h does not hold (first lap)')
  assert(Incidents.trafficTest(frame(d,8),1,p,true,racing),d..' m: witness: a racing car at 8 km/h holds (first lap)')
  assert(Incidents.trafficTest(frame(d,40),1,p,true,crashed),d..' m: witness: a crashed car driving at 40 km/h holds')
 end
end
-- 2.0.8-test2h5 (même course, 69,7 s : « voiture lente devant: Yazeed Al-Rajhi va doubler Olivier Augustin (7 m, +51 km/h,
-- ecart lateral 0.2 m) », contact 0,7 s plus tard ; sept cas dans les journaux du jour ; décision du pilote) : rejointe en
-- moins de K.raceSlowMinTtc s, aucune décision ; témoin : même voiture lente 35 m devant, même rapprochement : la règle joue.
local function slowAhead(gap,kmh,lat)
 local e,f=F.scene('C',3); e.startedAt=-100
 local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
 E.changed(e)
 local s=e.states[2]
 for _=1,120 do
  F.place(f,3,2000+gap,kmh,lat); F.place(f,2,2000,kmh+51); F.place(f,1,-4000,100)
  f.cars[2].yawRate=0.005; f.cars[3].yawRate=0.05
  f.cars[2].lap=3; f.cars[3].lap=3; f.cars[2].lapValid=true; f.cars[3].lapValid=true
  e.fl.points={(f.cars[2].spline+400/f.length)%1}; e.fl.count=1
  s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=250/3.6 end; s.paceMean=250/3.6
  F.tick(e,f,1/60)
 end
 return e
end
tests.LOCK_SLOW_CAR_TTC_208=function()
 for _,lat in ipairs({0.2,-0.2}) do
  local e=slowAhead(7+4.4,100,lat)
  assert((e.stats.slowCarPass or 0)==0 and count(e,'voiture lente devant')==0,lat..': 7 m ahead, +51 km/h: no decision')
  e=slowAhead(35+4.4,100,lat)
  assert((e.stats.slowCarPass or 0)>=1,lat..': witness: 35 m ahead, same closing: the rule plays')
 end
end

-- 2.0.8-test2h5 (journal d'un joueur du 6 décembre, course multi-classe, 12 tours, 2.0.7.1 : Hypercars 13 s au tour plus
-- rapides ; « depassement: M.Vaxivière -> Lance Stroll (rapprochement, 47 m, +45 km/h) », puis « attend dans l aspiration
-- de Lance Stroll (6 m) » et « cote ferme », passée 70 s plus tard ; 58 « attente aspiration » et 91 « radar avant » d'Hypercars
-- derrière des GT3 ; décision du pilote du 6 décembre au soir) : course multi-classe, attaquant aligné dans le sillage d'une
-- classe plus lente à +45 km/h, long bout droit devant : déboîtement dès la distance de déboîtement (une ligne au journal),
-- des deux côtés. Témoins : même scène, même classe (ou course à une seule classe) : il reste dans le sillage jusqu'à
-- K.wakePullGap m (règle d'avant) ; classe plus lente mais freinage trop proche pour arriver à hauteur : pas de déboîtement
-- avant K.pullOutCloseGap m (M.pullOutTime, règle d'avant).
local function classPull(lat,slowerClass,multi,brakeAhead,sa,before)
 local e,f=F.scene('C',3); e.startedAt=-100
 local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
 p.multiClass=multi~=false
 E.changed(e)
 local s=e.states[2]
 s.class=1; s.classified=true; e.states[3].class=slowerClass and 2 or 1; e.states[3].classified=true
 local z2,z3=2000,2050; local v2,v3=180+(sa or 45),180
 local L=f.length
 local pulled=nil
 local states={}
 for _=1,1500 do
  F.place(f,3,z3,v3,lat); F.place(f,2,z2,v2); F.place(f,1,-4000,100)
  f.cars[2].lap=3; f.cars[3].lap=3; f.cars[2].lapValid=true; f.cars[3].lapValid=true
  e.fl.points={((z2+(brakeAhead or 1200))/L)%1}; e.fl.count=1
  s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=250/3.6 end; s.paceMean=250/3.6
  e.states[2].class=1; e.states[2].classified=true; e.states[3].class=slowerClass and 2 or 1; e.states[3].classified=true
  if before then before(s) end
  F.tick(e,f,1/60)
  states[s.state]=true
  if not pulled and s.state=='OVT_IN' then pulled=z3-z2-((f.cars[2].length or 4.4)+(f.cars[3].length or 4.4))*0.5 end
  if pulled then break end
  z2=z2+v2/3.6/60; z3=z3+v3/3.6/60
  if z3-z2<1 then break end
 end
 return e,s,pulled,states
end
tests.LOCK_CLASS_PULL_OUT_208=function()
 for _,lat in ipairs({0.2,-0.2}) do
  local e,s,gap=classPull(lat,true)
  assert(gap and gap>K.pullOutCloseGap+2,lat..': slower class: pulls out at the pull-out distance ('..tostring(gap)..')')
  assert(count(e,'deboite aussitot derriere Driver_3 (classe plus lente')==1,lat..': one line')
  local _,_,same=classPull(lat,false)
  assert(not same or same<=K.wakePullGap+0.5,lat..': witness, same class: stays in the wake until '..K.wakePullGap..' m ('..tostring(same)..')')
  local _,_,single=classPull(lat,true,false)
  assert(not single or single<=K.wakePullGap+0.5,lat..': witness, single-class race: as before ('..tostring(single)..')')
  -- Rapprochement plus faible (+12 km/h, sous K.towTooEarlySa) : pas de « déboîtement trop tôt » non plus.
  local _,_,slow,st=classPull(lat,true,true,nil,12)
  local seen={}; for k in pairs(st) do seen[#seen+1]=k end
  assert(slow and slow>K.pullOutCloseGap+2,lat..': slower class at +12 km/h: pulls out at the pull-out distance ('..tostring(slow)..' ; '..table.concat(seen,',')..')')
  local _,_,slowSame=classPull(lat,false,true,nil,12)
  assert(not slowSame or slowSame<=K.pullOutCloseGap+0.5,lat..': witness, same class at +12 km/h: held in the wake as before ('..tostring(slowSame)..')')
  local _,_,near=classPull(lat,true,true,60)
  assert(not near or near<=K.pullOutCloseGap+0.5,lat..': witness, braking too close to get alongside: no early pull-out ('..tostring(near)..')')
 end
 local J=require('src/journal')
 local text='classe: Driver_2 deboite aussitot derriere Driver_3 (classe plus lente, 18 m, +45 km/h)'
 assert(J.english(text)=='class: Driver_2 pulls out at once behind Driver_3 (slower class, 18 m, +45 km/h)',tostring(J.english(text)))
end

-- 2.0.8-test2h7 (course du pilote du 6 décembre au soir, journal + replay) : « defense anticipee: Anders Kollevold couvre
-- l interieur devant Renaud Neuville (356 m avant le freinage) » lancée au point d'inflexion entre deux virages (replay :
-- rectitude 0,95 sur une seule image à 4066 m, 0 avant et après), puis tenue dans le virage rapide suivant : 5,9 m d'écart
-- vers l'extérieur à 180-195 km/h ; « Martin Hlisnikovský couvre l interieur devant Jonas Fredriksson (381 m avant le
-- freinage) » lancée en sortie de ligne droite, tenue dans la courbe (4,0 m à 215 km/h). Leader 2 couvert par 3 aligné
-- 15 m derrière, +20 km/h, virage au freinage 250 m devant. Lacet du leader par image : yaw(k).
local function coverScene(yaw,steps,dts)
 local Snapshot=require('src/snapshot')
 local e,f=F.scene('C',3); local p=e.profiles.C
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.defenseEnabled=true; p.startDelay=0; p.startRelax=0
 p.towBreakEnabled=false; p.slipstreamEnabled=false
 E.changed(e)
 local saved=Snapshot.turnAhead; Snapshot.turnAhead=function() return 1 end
 local chance=K.coverChance; K.coverChance=1
 local s=e.states[2]; local states={}
 local ok,err=pcall(function()
  local z=3*f.length+1000
  F.place(f,1,z-5000,100); F.place(f,2,z,250); F.place(f,3,z-15-4.4,270,0)
  F.tick(e,f,1/60)
  local m=e.aero; local run=math.floor(250*m.bins/f.length+0.5)
  for b=1,m.bins do m.seen[b]=K.towMapSeen; m.st[b]=1; m.run[b]=run end
  m.at=e.time
  for k=1,steps do
   F.place(f,1,z-5000,100); F.place(f,2,z,250); F.place(f,3,z-15-4.4,270,0)
   f.cars[2].yawRate=yaw(k)
   e.states[3].state='DRIVE'; s.nextPerception=0; m.at=e.time
   -- Image longue : un seul pas du moteur (F.tick la découpe en images de 1/60 s).
   local d=dts and dts(k) or 1/60
   if d>1/60+1e-9 then F.sense(f); E.step(e,f,d); assert(e.errors==0,'unhandled car error') else F.tick(e,f,d) end
   states[#states+1]=s.state..'/'..tostring(s.reason)
   s.sfAt=s.sfAt or {}; s.sfAt[#states]=s.straightFor
  end
 end)
 Snapshot.turnAhead=saved; K.coverChance=chance
 assert(ok,err)
 return s,e,states
end
local function coveredAt(states) for k,v in ipairs(states) do if v=='DEFEND/cover' then return k end end end
tests.LOCK_DEFENSE_CORNER_208=function()
 -- Point d'inflexion : voiture droite une seule image (k=10) au milieu d'un virage : jamais de défense.
 local s,e,st=coverScene(function(k) return k==10 and 0 or 0.4 end,40)
 assert(not coveredAt(st) and count(e,'defense anticipee:')==0,'inflection (one straight frame): no cover ('..table.concat(st,' ')..')')
 -- Témoin : vraie ligne droite : défense anticipée lancée, après K.defenseStraightMin s.
 s,e,st=coverScene(function() return 0 end,40)
 local k=coveredAt(st)
 -- (Relecture de la test2h8 : la vraie règle, temps de ligne droite à l'image du lancement ; l'image de mise en place,
 -- droite, compte aussi.)
 assert(k and s.sfAt[k]>=K.defenseStraightMin-1e-9 and count(e,'defense anticipee:')==1,'straight: cover after '..K.defenseStraightMin..' s ('..tostring(k)..', '..tostring(k and s.sfAt[k])..' s)')
 -- Relecture de la test2h8 : deux images longues (0,2 s, retard des voitures isolées ou saccade) droites au point
 -- d'inflexion : crédit borné, jamais de défense.
 s,e,st=coverScene(function(j) return (j==10 or j==11) and 0 or 0.4 end,40,function(j) return (j==10 or j==11) and 0.2 or 1/60 end)
 assert(not coveredAt(st) and count(e,'defense anticipee:')==0,'two long straight frames at an inflection: no cover ('..table.concat(st,' ',8,14)..')')
 -- Défense en cours, la voiture entre dans un vrai virage : défense rendue (une ligne), plus de côté tenu.
 s,e,st=coverScene(function(j) return j<=40 and 0 or 0.4 end,42)
 assert(coveredAt(st) and s.state=='DRIVE' and s.reason=='defense_corner','corner: defence dropped ('..table.concat(st,' ',38)..')')
 assert(count(e,'defense rendue en virage: Driver_2 reprend sa ligne (defense anticipee)')==1 and e.stats.defenceCornerEnd==1,'one line, counted once')
 -- Témoin : changement de file en ligne droite (rectitude 0,5, au-dessus de K.defenseEndCorner) : défense tenue.
 local lane=0.5*10/(250/3.6)
 s,e,st=coverScene(function(j) return j<=40 and 0 or lane end,60)
 assert(s.state=='DEFEND' and s.reason=='cover' and count(e,'defense rendue en virage')==0,'lane change on a straight: defence held ('..s.state..')')
 local J=require('src/journal')
 assert(J.english('defense rendue en virage: A reprend sa ligne (defense anticipee)')=='defence dropped in a corner: A back on its line (early defence)')
 assert(J.english('defense rendue en virage: A reprend sa ligne (defense)')=='defence dropped in a corner: A back on its line (defence)')
end

-- 2.0.8 (relecture de la test2h7) : tests des sept points de la relecture adversariale des changements test2h4 → test2h7.
-- Point 1 : attardée autorisée à doubler la voiture de sécurité (c.scWave) : autorisation retirée aux stands (avant : gardée,
-- elle ressortait derrière la file avec le droit de la doubler) ou une fois derrière le meneur ; point 6 : jamais
-- autorisée hors piste (mêmes gardes que le dédoublement 1.64).
tests.LOCK_SC_LAPPED_WAVED_WITHDRAWN_208=function()
 local e,f,t,L=scScene({[4]=1975,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[4]=true})
 F.tick(e,f,0.5)
 assert(t.cars[4].scWave and Incidents.unlapping(t,4),'scene: waved past')
 f.cars[4].pit=true; F.tick(e,f,0.2)
 assert(not t.cars[4].scWave and not Incidents.unlapping(t,4) and not t.cars[4].scFree,'in the pits: permission withdrawn')
 assert(count(e,'voiture de securite: Driver_4 attardee, autorisation retiree (aux stands)')==1,'one line')
 -- Relecture de la test2h8 : ressortie des stands entre elle et le meneur (arrêt de plus que la fenêtre de
 -- déduplication du journal, K.logDedup s) : ré-autorisée, notée de nouveau.
 F.tick(e,f,K.logDedup+1); assert(not t.cars[4].scWave,'still in the pits: not waved')
 f.cars[4].pit=false; F.tick(e,f,0.2)
 assert(t.cars[4].scWave and count(e,'voiture de securite: Driver_4 attardee entre elle et le meneur, autorisee a la doubler')==2,'waved again after the pits, logged again')
 -- Derrière le meneur (le meneur l'a rattrapée) : retirée.
 e,f,t,L=scScene({[4]=1975,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[4]=true})
 F.tick(e,f,0.5); assert(t.cars[4].scWave,'scene 2: waved past')
 glide(e,f,L,2,1985); F.tick(e,f,0.2)
 assert(not t.cars[4].scWave and not Incidents.unlapping(t,4) and count(e,'autorisation retiree (derriere le meneur)')==1,'behind the leader: permission withdrawn')
 -- Dernière relecture de la test2h8 : retirée « derriere le meneur » puis de nouveau devant lui (attardée à la hauteur du
 -- meneur) : autorisée de nouveau sans nouvelle ligne, au-delà de la déduplication du journal.
 F.tick(e,f,K.logDedup+1); glide(e,f,L,2,1900); F.tick(e,f,0.2)
 assert(t.cars[4].scWave and count(e,'voiture de securite: Driver_4 attardee entre elle et le meneur, autorisee a la doubler')==1,'waved again beside the leader, no new line')
 -- Hors piste (roues dans l'herbe) : jamais autorisée.
 e,f,t,L=scScene({[4]=1975,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[4]=true},nil,function(_,f2) f2.cars[4].offtrack=true end)
 F.tick(e,f,0.1)
 assert(not t.cars[4].scWave and count(e,'autorisee a la doubler')==0,'off track: never waved')
 -- Relecture de la test2h8 : retenue, en difficulté, tour de relance, arrivée neutralisée : jamais autorisée (états
 -- recalculés à chaque image par le module : tenus de force le temps de la scène). Voiture de sécurité défaillante : jamais
 -- en phase « out » (src/incidents.lua, unavailable), déjà exclue par la phase.
 local function force(tb,key)
  assert(getmetatable(tb)==nil,'plain table'); rawset(tb,key,nil)
  setmetatable(tb,{__index=function(_,k) if k==key then return true end end,__newindex=function(x,k,v) if k~=key then rawset(x,k,v) end end})
 end
 for _,g in ipairs({{'car','holding'},{'car','trouble'},{'race','relaunch'},{'race','scFinal'}}) do
  local held
  e,f,t,L=scScene({[4]=1975,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[4]=true},nil,function(_,_,t2) held=g[1]=='car' and t2.cars[4] or t2; force(held,g[2]) end)
  F.tick(e,f,0.5)
  local waved,n=t.cars[4].scWave,count(e,'autorisee a la doubler')
  setmetatable(held,nil)
  assert(not waved and n==0,g[2]..': never waved')
 end
 local J=require('src/journal')
 assert(J.english('voiture de securite: Driver_4 attardee, autorisation retiree (aux stands)')=='Safety Car: lapped car Driver_4, permission withdrawn (in the pits)','english (pits)')
 assert(J.english('voiture de securite: Driver_4 attardee, autorisation retiree (derriere le meneur)')=='Safety Car: lapped car Driver_4, permission withdrawn (behind the leader)','english (leader)')
end
-- Point 2 : attardée revenue en fin de file : comptée dans la file dès le tour de rentrée ; au vert (« depassement permis
-- apres la ligne »), elle ne double pas la file avant la ligne (avant : jamais dans la file, « depassement permis aussitot »).
tests.LOCK_SC_LAPPED_WAVED_RESTART_208=function()
 local e,f,t,L=scScene({[4]=1975,[2]=1900,[3]=1880,[5]=1860,[6]=1840},{[4]=true})
 assert(e.run.restartOvertake=='line','scene: overtaking allowed after the line')
 F.tick(e,f,0.5); glide(e,f,L,4,2030)
 assert(t.cars[4].unlapOut,'scene: passed the Safety Car')
 -- Un tour plus tard : en fin de file (dédoublée), 10 m derrière la dernière voiture.
 L[4]=11; F.place(f,4,1830,100); f.cars[4].lap=11
 for _=1,120*10 do F.tick(e,f,0.1); if t.safetyPhase~='out' then break end end
 assert(t.safetyPhase=='in','scene: Safety Car comes in ('..tostring(t.safetyPhase)..')')
 F.tick(e,f,0.1)
 assert(not t.cars[4].unlapOut and not t.waved,'Safety Car coming in: back to an ordinary car of the queue')
 f.cars[8].pit=true; f.cars[8].inPitBox=false; F.tick(e,f,0.1)
 assert(count(e,'drapeau vert')>=1,'green flag')
 assert(t.cars[4].restart and count(e,'hors de la file')==0,'back of the queue: no overtaking before the line')
end
-- Point 4 : déboîtement de classe (H.seekLate pas appelé) : jamais une ligne « fronde: » ni « deboitement: » tirée de
-- marques d'une image ou d'une cible d'avant.
tests.LOCK_CLASS_PULL_NO_SLING_208=function()
 for _,lat in ipairs({0.2,-0.2}) do
  local e,s,gap=classPull(lat,true,nil,nil,nil,function(st) st.slingNp=150; st.lastPullWhy='sling' end)
  assert(gap and count(e,'deboite aussitot derriere Driver_3')==1,lat..': scene: class pull-out')
  assert(count(e,'fronde:')==0 and (e.stats.slingPull or 0)==0 and count(e,'deboitement: Driver_2')==0,lat..': no stale slingshot or pull-out line')
 end
end
-- Point 5 : temps de ligne droite remis à zéro par une remise à zéro et hors gestion (stands) : jamais une défense dès la
-- première image après un déplacement d'un coup.
tests.LOCK_DEFENSE_STRAIGHT_RESET_208=function()
 local D=require('src/director')
 local s,e=coverScene(function() return 0 end,40)
 assert((s.straightFor or 0)>=K.defenseStraightMin,'scene: straight counted')
 D.reset(s,e.time,false)
 assert(s.straightFor==0,'reset: straight counted again')
 local e2,f2=F.scene('C',3); F.tick(e2,f2,0.1)
 local s2=e2.states[2]; s2.straightFor=5
 f2.cars[2].pit=true; F.tick(e2,f2,1/60)
 assert(s2.straightFor==0,'in the pits: straight counted again')
end
-- Relecture de la test2h8 : défense ordinaire (« attacker ») : même règle de ligne droite que la défense anticipée ;
-- une image droite au point d'inflexion d'un virage : jamais de défense ; vraie ligne droite : défense (témoin).
local function ordinaryDefence(yaw)
 for lap=1,25 do
  local e,f=F.scene('C',3); e.p.personalLineJitter=0; E.changed(e); F.tick(e,f,1/60)
  local s=e.states[2]; s.persona.assertiveness=1
  for i=1,3 do f.cars[i].lap=lap end
  F.place(f,1,-5000,100); F.place(f,2,0,150); F.place(f,3,-8-4.4,158,0.8)
  s.nextPerception=0
  for k=1,60 do f.cars[2].yawRate=yaw(k); F.tick(e,f,1/60); if s.state=='DEFEND' then return true,e,s end end
 end
 return false
end
tests.LOCK_DEFENSE_ORDINARY_STRAIGHT_208=function()
 assert(not ordinaryDefence(function(k) return k==20 and 0 or 0.4 end),'one straight frame in a corner: no defence')
 local ok,e,s=ordinaryDefence(function() return 0 end)
 assert(ok and s.reason=='attacker' and count(e,'defense: Driver_2 couvre Driver_3')==1,'witness: real straight: ordinary defence')
 assert(s.straightFor>=K.defenseStraightMin-1e-9,'started after the straight time ('..s.straightFor..' s)')
end
-- Point 7 de la relecture de la test2h7 retiré à la relecture de la test2h8 : course finie derrière la voiture de
-- sécurité (garde « ready », le moteur conduit encore) : jamais de garage après l'arrivée (il se battait avec
-- l'applicateur, 60 poses et levées par seconde) ; garde « finished » : garage (témoin). Cas d'intégration du même nom.
tests.LOCK_FINISH_PARK_SC_FINAL_208=function()
 local Cooldown=require('src/cooldown')
 assert(Cooldown.ended('finished'),'witness: finished guard')
 assert(not Cooldown.ended('ready',{finished=true},{scFinal=true}),'race finished behind the Safety Car, engine still driving: never')
 assert(not Cooldown.ended('ready'),'other guard: never')
end

-- 2.0.8-test2h11 (course de Monaco du 7 décembre, premier tour, journal : « depassement: Vincent Loubet -> Yazeed Al-Rajhi
-- (rapprochement, 9 m, +16 km/h) », « attaque poussee » puis « contact : Vincent Loubet touche l arriere de Yazeed
-- Al-Rajhi (20 km/h d ecart) » 1,1 s plus tard, « decalage voulu 0.00, atteint 0.00 … borne la plus basse 0.00 » ;
-- replay : les deux au freinage, Loubet dans l'axe, 30 km/h de plus au choc ; prudence de la cible 1,32) : attaque
-- poussée lancée en ligne droite, puis les deux voitures freinent, l'attaquant dans l'axe de sa cible : sa prudence
-- n'est plus abaissée par l'attaque poussée (avant : ramenée à K.pushCaution, il freinait plus tard que la cible). La
-- prudence commandée passe ensuite par d'autres règles et un lissage : la scène est jouée avec et sans la garde
-- (K.pushBrakeFile) et les deux prudences commandées sont comparées. Témoins : même scène sans freinage, et au freinage
-- sorti de la file : prudence identique avec ou sans la garde (comme avant).
local function pushBrake(sign,phase)
 local e,f=F.scene('C',3); e.g.offsetSign=sign; e.g.sideSign=sign
 local p=e.profiles.C; p.startDelay=0; p.startRelax=0; p.personalLineJitter=0; p.caution=1.3
 E.changed(e)
 for i=1,3 do f.cars[i].sideDot=sign end
 F.place(f,1,-5000,100)
 local s=e.states[2]
 for n=1,240 do
  F.place(f,2,0,220,0); F.place(f,3,20+4.4,180,0); s.nextPerception=0
  F.tick(e,f,1/60)
  if s.pushFor~=nil and s.pushFor==s.passStartAt then break end
 end
 assert(s.pushFor~=nil and s.pushFor==s.passStartAt,sign..' '..phase..': attack push started ('..s.state..')')
 local frames=0
 for n=1,60 do
  F.place(f,2,0,200,phase=='brake_out' and 2.6 or 0); F.place(f,3,12+4.4,184,0)
  local b=phase=='straight' and 0 or 0.8
  local own=phase=='target_brake' and 0 or b
  f.cars[2].brake=own; f.cars[3].brake=b; f.cars[2].gas=own>0 and 0 or 1; f.cars[3].gas=b>0 and 0 or 1
  s.nextPerception=0; F.tick(e,f,1/60)
  if (s.state=='OVT_ARM' or s.state=='OVT_IN' or s.state=='OVT_HOLD') and s.pushFor==s.passStartAt and e.time-s.pushAt<=K.pushMax then frames=frames+1 end
 end
 assert(frames>=50,sign..' '..phase..': push still active ('..frames..' frames, '..s.state..')')
 return e.commands[2].caution
end
-- Même scène sans la garde (comportement d'avant).
local function pushBrakeOld(sign,phase)
 K.pushBrakeFile=false
 local ok,c=pcall(pushBrake,sign,phase)
 K.pushBrakeFile=true
 assert(ok,tostring(c))
 return c
end
tests.LOCK_PUSH_BRAKE_IN_FILE_208=function()
 assert(K.pushBrakeFile==true)
 for _,sign in ipairs({-1,1}) do
  local now,old=pushBrake(sign,'brake_file'),pushBrakeOld(sign,'brake_file')
  assert(now>old*1.1,sign..': braking behind its target, caution not lowered by the push ('..now..' / before '..old..')')
  -- La cible freine la première (Monaco : Al-Rajhi freine 0,2 s avant Loubet), l'attaquant pas encore.
  now,old=pushBrake(sign,'target_brake'),pushBrakeOld(sign,'target_brake')
  assert(now>old*1.1,sign..': target braking first, caution not lowered by the push ('..now..' / before '..old..')')
 end
end
tests.LOCK_PUSH_BRAKE_IN_FILE_208_temoins=function()
 for _,sign in ipairs({-1,1}) do
  for _,phase in ipairs({'straight','brake_out'}) do
   local now,old=pushBrake(sign,phase),pushBrakeOld(sign,phase)
   assert(math.abs(now-old)<1e-9,sign..' '..phase..': same caution as before ('..now..' / '..old..')')
  end
 end
end

-- 2.0.9.1 (journaux d'un joueur, 11 décembre : profil Course choisi à la main en qualifications ; IA qui attendaient à
-- leur stand replacées 203 à 760 s après, retirées 20 s plus tard, puis immobiles au point mort sur la grille de la course ;
-- décision du pilote du 14 décembre) : hors d'une vraie séance de course (essais, qualifications), ni réveil, ni
-- replacement, ni retrait, même avec le profil Course ; une IA retirée puis libérée est réveillée, et relancée une fois la
-- course partie tant qu'elle n'a pas roulé (une ligne de chaque).
tests.LOCK_TOW_RACE_ONLY_2091=function()
 assert(C.realRace({profile='C'},{type=3}) and not C.realRace({profile='C'},{type=2}) and not C.realRace({profile='C'},{type=1}) and not C.realRace({profile='Q'},{type=3}),'real race: Race profile and neither practice nor qualifying')
 local e,f,t=raceScene('C',2); local host,apply,done=applier()
 local ok,err=pcall(function()
  -- Comme dans son journal : revenue à son emplacement à la fin d'un tour, immobile (« apres son retour a l emplacement »).
  local a=F.place(f,3,1000,0,3.7); a.pit=true; a.inPitBox=true; a.damageSuspension=0; F.tick(e,f,1/60)
  local pc=e.pits.cars[3]; pc.backAt=t.now; pc.backFree=t.now; pc.backNoted=false; pc.backTow=false; pc.laneMoveAt=t.now; pc.stillAt=t.now
  local before=host.teleports; local woke=host.awakes[2] or 0
  for _=1,math.floor((K.towReplaceAfter+K.towReplaceRetire+10)*60) do a.pit=true; a.inPitBox=true; a.kmh=0; F.tick(e,f,1/60); apply(e,f,t.now) end
  assert(host.teleports==before and count(e,'replacee')==0 and (host.awakes[2] or 0)==woke and count(e,'IA reveillee a son stand')==0,'qualifying: never woken nor put back')
  assert(not e.states[3].retired and e.states[3].retirePending==nil,'qualifying: never retired')
  -- Retirée (garée), puis libérée : réveillée, une ligne ; course lancée, toujours immobile : relancée, une ligne.
  e.states[3].retired=true; e.states[3].retiredId=f.cars[3].identity or f.cars[3].id
  stay(e,f,t,apply,K.scKickPeriod+1)
  assert(e.commands[3].scPark,'parked')
  local w0=host.awakes[2] or 0
  e.states[3].retired=false; e.states[3].retiredId=nil
  f.started=false; stay(e,f,t,apply,K.scKickPeriod+1) -- relecture du 14 décembre : plus long que le délai de la première relance
  local function noted(text) local n=0; for _,x in ipairs(host.notes) do if x:find(text,1,true) then n=n+1 end end return n end
  assert(noted('IA liberee: Driver_3 reveillee (attentes levees)')==1 and (host.awakes[2] or 0)>w0,'released: woken, one line')
  assert(noted('encore immobile apres le depart')==0,'never sent off before the start')
  -- Relecture du 14 décembre : jamais dès la première image après les feux (premier réveil K.scKickPeriod s après).
  f.started=true; stay(e,f,t,apply,K.scKickPeriod*0.5)
  assert(noted('encore immobile apres le depart')==0,'not on the first frames after the lights')
  stay(e,f,t,apply,K.scKickPeriod*3)
  assert(noted('IA liberee: Driver_3 encore immobile apres le depart, reveil et depart immediat')==1,'after the start, still stationary: sent off, one line')
 end)
 done(); assert(ok,err)
end
-- Course du 22 décembre 2026 à Spa (et du 16 décembre) : IA renvoyée à son emplacement par AC, demande d'arrêt d'AC restée
-- ouverte, jamais servie : arrêtée jusqu'à la fin, aucun réveil. K.pitAskStale s sans réparation : demande périmée.
tests.LOCK_STALE_PIT_REQUEST_220T=function()
 -- Demande jamais servie : rien avant K.pitAskStale s, puis réveillée, replacée une fois, abandonnée en dernier.
 local e,f,t=raceScene(); local host,apply,done=applier()
 local ok,err=pcall(function()
  towedIntact(e,f,t); repaired(e,f,t,apply); f.cars[3].requestingPit=true
  stay(e,f,t,apply,1); local kicks,puts=host.awakes[2] or 0,host.teleports
  stay(e,f,t,apply,K.pitAskStale-3)
  assert((host.awakes[2] or 0)==kicks and host.teleports==puts and count(e,'jamais servie')==0,'pending AC request respected for K.pitAskStale s')
  stay(e,f,t,apply,8)
  assert((host.awakes[2] or 0)>kicks and count(e,'demande d arret d AC jamais servie')==1,'stale request: woken again, one line ('..tostring(host.awakes[2])..')')
  stay(e,f,t,apply,K.towReplaceAfter)
  assert(host.teleports==puts+1 and not e.states[3].retired,'still there: put back once in its pit box')
  stay(e,f,t,apply,K.towReplaceRetire+30)
  assert(e.states[3].retired and count(e,'(toujours bloquee)')==1 and host.teleports==puts+1,'still stopped: retired, as without any request')
 end)
 done(); assert(ok,err)
 -- Réveillée, elle repart : jamais replacée ni abandonnée.
 e,f,t=raceScene(); host,apply,done=applier()
 ok,err=pcall(function()
  towedIntact(e,f,t); repaired(e,f,t,apply); f.cars[3].requestingPit=true
  stay(e,f,t,apply,K.pitAskStale+4); local puts=host.teleports
  local a=f.cars[3]; a.requestingPit=false; a.inPitBox=false; a.kmh=40; a.speed=40/3.6
  stay(e,f,t,apply,K.towReplaceAfter+K.towReplaceRetire+5)
  assert(host.teleports==puts and not e.states[3].retired and e.states[3].retirePending==nil,'leaves after the wake-up: left alone')
 end)
 done(); assert(ok,err)
 -- Arrêt vraiment servi par AC (réparation en cours) : jamais périmé.
 e,f,t=raceScene(); host,apply,done=applier()
 ok,err=pcall(function()
  towedIntact(e,f,t); repaired(e,f,t,apply); f.cars[3].requestingPit=true; f.cars[3].repairingNative=true
  stay(e,f,t,apply,1); local kicks,puts=host.awakes[2] or 0,host.teleports
  stay(e,f,t,apply,K.pitAskStale+K.towReplaceAfter+10)
  assert((host.awakes[2] or 0)==kicks and host.teleports==puts and not e.states[3].retired,'AC repair under way: never disturbed')
  -- Réparation finie, demande encore ouverte : le délai repart de la fin de la réparation, jamais de l'arrivée.
  f.cars[3].repairingNative=false; stay(e,f,t,apply,K.pitAskStale-5)
  assert((host.awakes[2] or 0)==kicks and count(e,'jamais servie')==0,'repair finished: the full delay starts again')
  stay(e,f,t,apply,10); assert(count(e,'jamais servie')==1,'then stale')
 end)
 done(); assert(ok,err)
end

return tests
