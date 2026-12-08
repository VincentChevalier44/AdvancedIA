-- 2.0.7 (course du pilote du 3 décembre 2026, 22 IA, règles F1 : deux IA « ne peut plus rouler: moteur casse » juste après
-- un tête-à-queue, VSC, dépannées à leur stand 3 s après le verdict, jamais abandonnées : « IA de nouveau en piste » 13 et
-- 19 s après ; décision du pilote du 3 décembre) : AC peut signaler la voiture aux stands quelques images après le saut de
-- position ; à l'image du saut, verdict et demande de dépannage sont effacés (src/incidents.lua, clearCar) : l'abandon en
-- attente était effacé avec eux. Abandon gardé en attente pendant le dépannage de l'app (K.towWindow s depuis la dernière
-- demande, src/pits.lua c.appTowAt). Chargé par tests/extended.lua. Noms LOCK_*_207 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local K=require('src/config').K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Course (règles F1 : VSC), sans drapeau rouge, déplacement de CSP en service ; voiture 3 à 1000 m, voiture 4 derrière.
local function scene()
 local e,f=F.scene('C',4); local p=e.profiles['C']
 p.neutralization='vsc'; p.redFlagEnabled=false
 E.changed(e); e.startedAt=-1000; e.teleportCap=true
 F.place(f,1,-6000,150); F.place(f,2,-4000,150); F.place(f,3,1000,150); F.place(f,4,-2000,150)
 F.tick(e,f,1)
 return e,f
end
-- Voiture 3 arrêtée à 1000 m, moteur (vie restante engine), voiture 4 à 25 m derrière, jusqu'à la demande de dépannage.
local function towCalled(engine)
 local e,f=scene(); local c=e.incidents.cars[3]
 local function frame() local a=F.place(f,3,1000,0,3.7); a.engineLife=engine; F.place(f,4,975,80); F.tick(e,f,1/60) end
 for _=1,600 do frame(); if c.cannot or c.rejoinTries>0 then break end end
 for _=1,600 do if e.commands[3].recover then break end; frame() end
 assert(e.commands[3].recover,'scene: tow called')
 return e,f
end
-- Image du saut (position au stand), drapeaux « stands » d'AC lag images plus tard (nil : jamais), puis une image.
local function jump(e,f,lag)
 local a=f.cars[3]; a.teleport=true; a.kmh=0; a.speed=0
 if lag==0 then a.pit=true; a.inPitBox=true end
 F.tick(e,f,1/60); a.teleport=false
 for k=1,(lag or 0) do if k==lag then a.pit=true; a.inPitBox=true end; F.tick(e,f,1/60) end
 F.tick(e,f,1/60)
end

-- Moteur cassé, dépannée : abandon, garée, une ligne, que le drapeau « stands » arrive à l'image du saut (cas d'avant) ou
-- 1 ou 3 images après (la course du 3 décembre). Témoins : IA intacte jamais abandonnée ; dépannage sans arrivée aux
-- stands : abandon oublié après K.towWindow s, comme avant ; garde coupée (K.retireTowHold=false) : comportement de la 2.0.6.
tests.LOCK_RETIRE_TOW_LAG_207=function()
 for _,lag in ipairs({0,1,3}) do
  local e,f=towCalled(0)
  assert(e.states[3].retirePending=='cassee','lag '..lag..': retirement pending at the tow')
  jump(e,f,lag)
  assert(e.states[3].retired and e.commands[3].scPark and e.commands[3].parkReason=='retired','lag '..lag..': retired, parked until the end')
  assert(count(e,'IA abandonnee: Driver_3 depannee a son stand (cassee), hors course')==1,'lag '..lag..': one retirement line')
  assert(count(e,'IA de nouveau en piste')==0,'lag '..lag..': never back on track')
 end
 -- Intacte (moteur neuf), dépannée avec le même retard : jamais abandonnée (réparée, repart).
 do
  local e,f=scene(); local c=e.incidents.cars[3]
  local function frame() local a=F.place(f,3,1000,0,3.7); a.engineLife=K.engineLifeNew; F.place(f,4,975,80); F.tick(e,f,1/60) end
  for _=1,60*40 do frame(); if e.commands[3].recover then break end end
  if e.commands[3].recover then jump(e,f,3) end
  assert(e.states[3].retirePending==nil and not e.states[3].retired,'intact car: never retired')
 end
 -- Dépannage demandé, saut vu, jamais aux stands : abandon gardé au plus K.towWindow s, puis oublié (comme avant).
 do
  local e,f=towCalled(0)
  local a=f.cars[3]; a.teleport=true; F.place(f,3,1500,0,3.7); a.teleport=true; F.tick(e,f,1/60); a.teleport=false
  local held=e.states[3].retirePending=='cassee'
  for _=1,math.floor((K.towWindow+0.5)*60) do local b=F.place(f,3,1500,60); b.engineLife=0; F.tick(e,f,1/60) end
  assert(held,'held right after the jump')
  assert(e.states[3].retirePending==nil and not e.states[3].retired,'never in the pits: retirement forgotten after K.towWindow s')
 end
 -- Garde coupée : comme la 2.0.6 (retard d'une image : jamais abandonnée).
 local saved=K.retireTowHold; K.retireTowHold=false
 local ok,err=pcall(function()
  local e,f=towCalled(0); jump(e,f,1)
  assert(not e.states[3].retired and e.states[3].retirePending==nil,'guard off: 2.0.6 behaviour')
 end)
 K.retireTowHold=saved
 assert(ok,err)
end

-- 2.0.7 (même course, seconde course du pilote du 3 décembre : IA dépannée au premier tour après un tête-à-queue, restée à
-- son emplacement toute la course ; diagnostic de la passe 35 : « 90 s sans retenue de l app », aucune demande ni
-- réparation ; décision du pilote du 3 décembre) : en course, IA dépannée restée K.towWakeAfter s à son emplacement sans
-- retenue : réveillée (réveil, départ immédiat, aucun freinage forcé) toutes les K.scKickPeriod s tant qu'elle y reste.
local J=require('src/journal')
local function lines(e,text) local out={}; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then out[#out+1]=r.message end end return out end
-- Scène de la passe 35 (tests/review206s.lua) : course, FCY, réparations aux stands, déplacement de CSP en service.
local function raceScene(profile)
 local e,f=F.scene(profile or 'C',4); local p=e.profiles[profile or 'C']
 p.neutralization='fcy'; p.redFlagEnabled=false; p.pitRepair=true
 E.changed(e); e.startedAt=-1000; e.teleportCap=true
 F.place(f,1,-6000,150); F.place(f,2,-4000,150); F.place(f,3,1000,150); F.place(f,4,-2000,150)
 F.tick(e,f,1)
 return e,f,e.incidents
end
local function still(e,f) local a=F.place(f,3,1000,0,3.7); a.damageSuspension=0; F.place(f,4,-2000,150); F.tick(e,f,1/60) end
-- IA intacte arrêtée en piste, redémarrages sans effet, dépannée : arrivée à son stand (saut de position).
local function towedIntact(e,f,t)
 local d=t.cars[3]
 for _=1,90*60 do still(e,f); if d.cannot then break end end
 for _=1,math.floor(((K.unfitTowMax or 3)+1)*60) do if e.commands[3].recover then break end; still(e,f) end
 assert(e.commands[3].recover and e.states[3].retirePending==nil,'scene: intact car towed, never retired')
 local a=f.cars[3]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0; a.teleport=true; F.tick(e,f,1/60); a.teleport=false
end
-- Applicateur sur le faux hôte, voiture 3 seule commandée (tests/review206s.lua).
local function applier()
 local host=require('tests/host').create(true)
 physics.preventAIFromRetiring=function(index) host.noRetires=host.noRetires or {}; host.noRetires[index]=(host.noRetires[index] or 0)+1 end
 local A=require('src/applier'); local a=A.new(); assert(A.access(a))
 local function apply(e,f,now)
  local saved={}; for i=1,f.count do saved[i]=e.commands[i].active; if i~=3 then e.commands[i].active=false end end
  A.apply(a,f,e.commands,e.g,now)
  for i=1,f.count do e.commands[i].active=saved[i] end
 end
 local function done() require('src/grid').retireGuard=false; physics.preventAIFromRetiring=nil end
 return host,apply,done
end
-- Séjour à l'emplacement : seconds s d'images (moteur puis applicateur) ; réveils comptés par le faux hôte.
local function stay(e,f,t,apply,seconds) for _=1,math.floor(seconds*60) do F.tick(e,f,1/60); apply(e,f,t.now) end end

tests.LOCK_TOWED_AI_WOKEN_207=function()
 local e,f,t=raceScene()
 local host,apply,done=applier()
 local ok,err=pcall(function()
  towedIntact(e,f,t); local arrival=t.now
  local pc=e.pits.cars[3]; local cmd=e.commands[3]
  assert(pc.backAt and pc.backTow,'scene: tracked after the tow')
  -- Réparation à l'emplacement (retenue de l'app) : jamais réveillée pendant ni K.towWakeAfter s après.
  local last=arrival
  for _=1,math.floor(((pc.repairTime or 0)+K.towWakeAfter-1)*60) do F.tick(e,f,1/60); apply(e,f,t.now); if cmd.pitHold then last=t.now end end
  assert((host.awakes[2] or 0)==0 and count(e,'IA reveillee')==0,'never woken while held, nor within K.towWakeAfter s ('..tostring(host.awakes[2])..')')
  -- Toujours là sans retenue : réveillée, départ immédiat, aucun freinage forcé, toutes les K.scKickPeriod s.
  local before=host.startDelayWrites
  stay(e,f,t,apply,8)
  local kicks=host.awakes[2] or 0
  assert(kicks>=math.floor(7/K.scKickPeriod) and kicks<=math.ceil(9/K.scKickPeriod)+1,'woken every K.scKickPeriod s ('..kicks..')')
  assert(host.startDelays[2]==0 and host.startDelayWrites>before and (host.stops[2] or 0)==0,'immediate start, no stop pulse')
  assert(host.pitRequests[2]~=true,'no pit request')
  local got=lines(e,'IA reveillee a son stand')
  assert(#got==1,'one line at the first wake-up ('..#got..')')
  local since,free=got[1]:match('^IA reveillee a son stand (%d+) s apres son depannage %((%d+) s sans retenue de l app, reveil toutes les 2 s%), Driver_3$')
  assert(since and free and math.abs(tonumber(free)-K.towWakeAfter)<=1 and math.abs(tonumber(since)-(last+K.towWakeAfter-arrival))<=1,got[1])
  assert(J.english(got[1])==string.format('AI woken in its pit box %s s after its recovery (%s s without an app hold, woken every 2 s), Driver_3',since,free),tostring(J.english(got[1])))
  assert(cmd.noRetire==true and not e.states[3].retired,'still protected, never retired')
  -- Elle part : plus aucun réveil, une ligne de sortie, puis « de nouveau en piste ».
  local a=f.cars[3]; a.inPitBox=false; a.kmh=40; a.speed=40/3.6; F.tick(e,f,1/60); apply(e,f,t.now)
  local after=host.awakes[2] or 0
  stay(e,f,t,apply,4)
  assert((host.awakes[2] or 0)==after,'never woken out of its pit box')
  a.pit=false; F.place(f,3,1500,80); F.tick(e,f,1/60); apply(e,f,t.now)
  local text=string.format('IA reveillee: sortie de son stand apres %d reveil(s), Driver_3',pc.wakeKicks>0 and pc.wakeKicks or kicks)
  local left=lines(e,'IA reveillee: sortie de son stand')
  assert(#left==1 and left[1]:match('^IA reveillee: sortie de son stand apres %d+ reveil%(s%), Driver_3$'),'one line when it leaves ('..table.concat(left,' | ')..')')
  assert(J.english(left[1])==left[1]:gsub('^IA reveillee: sortie de son stand apres (%d+) reveil%(s%), Driver_3$','Woken AI: left its pit box after %1 wake-up(s), Driver_3'),tostring(J.english(left[1])))
  assert(count(e,'IA de nouveau en piste')==1 and pc.wakeKicks==0,'back on track, wake-ups forgotten')
  local _=text
 end)
 done(); assert(ok,err)
 -- Témoins : demande d'arrêt d'AC ou réparation d'AC en cours ; hors course ; réveil coupé (K.towWake=false, 2.0.6).
 local function witness(label,prepare,profile)
  local g,h,u=raceScene(profile)
  local hh,apply2,done2=applier()
  local ok2,err2=pcall(function()
   towedIntact(g,h,u); prepare(g,h)
   stay(g,h,u,apply2,(g.pits.cars[3].repairTime or 0)+K.towWakeAfter+6)
   assert((hh.awakes[2] or 0)==0 and count(g,'IA reveillee')==0,label..': never woken ('..tostring(hh.awakes[2])..')')
  end)
  done2(); assert(ok2,label..': '..tostring(err2))
 end
 witness('AC pit request',function(g,h) h.cars[3].requestingPit=true end)
 witness('AC repair',function(g,h) h.cars[3].repairingNative=true end)
 witness('practice',function() end,'P')
 local saved=K.towWake; K.towWake=false
 local ok3,err3=pcall(witness,'wake off (2.0.6)',function() end)
 K.towWake=saved; assert(ok3,err3)
end

-- 2.0.7-test2 (deux courses du pilote du 3 décembre, journal et replay : 212 attaques « rapprochement », aucune réussie,
-- lancées quand la cible freinait déjà ; décision du pilote du 3 décembre) : en course, une attaque sur simple
-- rapprochement exige un vrai gain en temps (K.raceTimeCloseMin m à la vitesse de l'IA).
local P=require('src/perception')
local U=require('src/util')
local passStates={OVT_ARM=true,OVT_IN=true,OVT_HOLD=true,OVT_OUT=true}
-- Course (ou autre session), voiture 3 à gap m derrière la voiture 4 sur une longue ligne droite (troisième tour), voitures
-- 1 et 2 loin derrière ; toutes roulent 6 s à kmh (historique de l'avancement rempli, aucun rapprochement).
local function duel(profile,kmh,gap)
 local e,f=F.scene(profile,4); local p=e.profiles[profile]
 p.personalLineJitter=0; p.flashObliviousPct=0; p.pressureEnabled=false; p.yieldEnabled=false; p.redFlagEnabled=false
 E.changed(e); e.startedAt=-1000
 F.place(f,1,14000,kmh); F.place(f,2,16000,kmh); F.place(f,3,20000,kmh); F.place(f,4,20000+gap,kmh)
 F.tick(e,f,6,true)
 assert(not passStates[e.states[3].state] and count(e,'depassement: ')==0,'scene: no attack at the same speed')
 return e,f
end
-- Même allure pour les deux, la voiture 4 avec lag s d'avance : 80 m/s puis freinage à 35 m/s² jusqu'à 25 m/s, brake m
-- devant elle. Renvoie le nombre d'attaques de la voiture 3, son temps gagné le plus haut (m à sa vitesse), et si elle
-- est passée à l'attaque.
local function sameProfile(e,f,lag,brake,seconds)
 local n=math.floor(seconds*60); local L=math.floor(lag*60)
 local x,v={},{}; local px,pv=f.cars[4].z-80*lag,80; local brakeAt=f.cars[4].z+brake
 for k=1,n+L do
  if px>=brakeAt then pv=math.max(25,pv-35/60) end
  px=px+pv/60; x[k]=px; v[k]=pv
 end
 local z1,z2=f.cars[1].z,f.cars[2].z
 local attacks,best,engaged=0,-math.huge,false
 for k=1,n do
  F.place(f,4,x[k+L],v[k+L]*3.6); F.place(f,3,x[k],v[k]*3.6); F.place(f,1,z1+k*80/60,80*3.6); F.place(f,2,z2+k*80/60,80*3.6)
  F.tick(e,f,1/60)
  local s=e.states[3]; if s.closeTime then best=math.max(best,s.closeTime*f.cars[3].speed) end
  if passStates[s.state] then engaged=true end
 end
 return count(e,'depassement: Driver_3 -> Driver_4 (rapprochement, '),best,engaged
end
-- Voiture 3 vraiment plus rapide (kmh km/h de plus que les autres, en mouvement).
local function faster(e,f,kmh,seconds)
 local a=f.cars[3]; a.kmh=a.kmh+kmh; a.speed=a.kmh/3.6
 local started
 for k=1,math.floor(seconds*60) do
  F.tick(e,f,1/60,true)
  if not started and passStates[e.states[3].state] then started={t=k/60,gain=(e.states[3].closeTime or -1)*f.cars[3].speed,gap=f.cars[4].z-f.cars[3].z} end
 end
 return started
end

tests.LOCK_RACE_TIME_CLOSE_207=function()
 -- Écart en temps : voiture 4 à vitesse constante, la voiture 3 à ds m derrière elle : ds / v.
 do
  local p=P.new(); local cars={{valid=true,splineValid=true,spline=0,speed=50}}
  for k=0,240 do cars[1].spline=(k*50/60)/10000; P.track(p,cars,1,k/60,10000) end
  local tg,vb=P.timeGap(p,1,40,240/60)
  assert(tg and math.abs(tg-0.8)<0.02,'time gap = distance / speed ('..tostring(tg)..')')
  assert(vb and math.abs(vb-50)<1e-6,'speed at that passage ('..tostring(vb)..')')
  assert(P.timeGap(p,1,1000,240/60)==nil,'unknown beyond the history')
  P.rebaseTrack(p,3); local tr=P.timeGap(p,1,40,240/60-3)
  assert(tr and math.abs(tr-tg)<1e-9,'history follows the clock rebase ('..tostring(tr)..')')
  cars[1].teleport=true; P.track(p,cars,1,241/60,10000)
  assert(P.timeGap(p,1,40,241/60)==nil,'history cleared on a position jump')
 end
 -- Même allure, la cible freine la première : l'écart en mètres fond (de 35 à 8 m) sans vrai gain : aucune attaque.
 local e,f=duel('C',288,40)
 local n,best,engaged=sameProfile(e,f,0.5,300,9)
 assert(n==0 and not engaged,'same pace, target braking first: no attack ('..n..', best time gain '..string.format('%.1f',best)..' m)')
 assert(best<K.raceTimeCloseMin,'time gain stays below the threshold ('..string.format('%.1f',best)..' m)')
 assert(e.stats.refClosing and e.stats.refClosing>=1,'held as not enough real gain')
 -- Vraiment plus rapide (+25 km/h) : attaque, lancée avec le temps gagné exigé.
 local e2,f2=duel('C',215,45)
 local st=faster(e2,f2,25,6)
 assert(st and st.gain>=K.raceTimeCloseMin-0.01,'really faster: attack with a real time gain ('..(st and string.format('%.1f m after %.2f s, %.1f m behind',st.gain,st.t,st.gap) or 'none')..')')
 assert(count(e2,'depassement: Driver_3 -> Driver_4 (rapprochement, ')==1,'attack logged as before')
 -- Horloge du moteur recalée (src/engine.lua, M.rebase) : l'historique suit.
 do
  local b=f2.cars[4]; local a=f2.cars[3]; local ds=U.spline(b.spline-a.spline)*f2.length
  local before=P.timeGap(e2.perception,4,ds,e2.time); E.rebase(e2,500)
  local after=P.timeGap(e2.perception,4,ds,e2.time)
  assert(before and after and math.abs(before-after)<1e-6,'engine rebase moves the history too ('..tostring(before)..' / '..tostring(after)..')')
 end
 -- Témoins : hors course (essais) et règle coupée (K.raceTimeClose=false, 2.0.6) : l'écart en mètres seul, l'attaque part.
 local e3,f3=duel('P',288,40)
 local n3,_,eng3=sameProfile(e3,f3,0.5,300,9)
 assert(e3.states[3].closeTime==nil,'practice: no time gain tracked')
 local saved=K.raceTimeClose; K.raceTimeClose=false
 local ok,err=pcall(function()
  local e4,f4=duel('C',288,40)
  local n4,_,eng4=sameProfile(e4,f4,0.5,300,9)
  assert(n4>=1 and eng4,'rule off (2.0.6): attack on the shrinking gap ('..n4..')')
  assert(e4.states[3].closeTime==nil,'rule off: no time gain tracked')
 end)
 K.raceTimeClose=saved; assert(ok,err)
 local _=n3 or eng3
end

-- 2.0.7-test6 (courses du pilote du 4 décembre : IA jugée intacte, dépannée « bloquee », partie de son emplacement,
-- arrêtée dans la voie rapide des stands jusqu'à la fin, rien de l'app ne la retenant ; le réveil dans la voie de la test5
-- ne l'a pas libérée, un nouveau placement d'AC à son emplacement l'a fait repartir ; décision du pilote du 4 décembre) :
-- arrêtée dans la voie hors de son emplacement K.towReplaceAfter s, sans retenue : replacée une seule fois à son
-- emplacement, une ligne ; encore arrêtée K.towReplaceRetire s après : abandon, garée à son stand. Remplace le réveil dans
-- la voie de la test5 (LOCK_TOWED_AI_WOKEN_LANE_207, accord du pilote du 4 décembre).
-- Scène : dépannée, réparée à son emplacement, partie (18 km/h, 2 s), arrêtée dans la voie ; prepare(e,f) avant l'arrêt.
local function laneStop(e,f,t,apply,prepare)
 towedIntact(e,f,t)
 local pc=e.pits.cars[3]
 stay(e,f,t,apply,(pc.repairTime or 0)+1)
 local a=f.cars[3]; a.inPitBox=false; a.kmh=18; a.speed=5; stay(e,f,t,apply,2)
 a.kmh=0; a.speed=0
 if prepare then prepare(e,f) end
 return t.now
end
-- Arrivée à son emplacement après le replacement (saut de position vu par le moteur, voiture arrêtée).
local function boxed(e,f,t,apply) local a=f.cars[3]; a.inPitBox=true; a.kmh=0; a.speed=0; a.teleport=true; F.tick(e,f,1/60); apply(e,f,t.now); a.teleport=false end
-- Jusqu'au replacement (au plus K.towReplaceAfter+2 s d'arrêt dans la voie) ; renvoie le nombre de déplacements écrits.
local function replaced(e,f,t,apply,host)
 local before=host.teleports
 stay(e,f,t,apply,K.towReplaceAfter-1)
 assert(host.teleports==before and count(e,'replacee a son emplacement')==0,'never put back before K.towReplaceAfter s stopped in the lane')
 stay(e,f,t,apply,2)
 assert(host.teleports==before+1,'put back in its pit box once ('..(host.teleports-before)..')')
 return before
end
tests.LOCK_TOWED_AI_REPLACED_LANE_207=function()
 -- Toujours bloquée : replacée une fois (une ligne, traduite), jamais réveillée ; encore arrêtée K.towReplaceRetire s
 -- après, à son emplacement : abandon, garée, une ligne ; jamais un second replacement.
 do
  local e,f,t=raceScene()
  local host,apply,done=applier()
  local ok,err=pcall(function()
   local stopped=laneStop(e,f,t,apply); local pc=e.pits.cars[3]; local cmd=e.commands[3]
   assert(pc.backAt,'scene: tracked')
   local before=replaced(e,f,t,apply,host)
   assert((host.awakes[2] or 0)==0 and count(e,'IA reveillee')==0,'never woken in the lane')
   local got=lines(e,'IA bloquee dans la voie des stands replacee a son emplacement')
   assert(#got==1,'one line ('..#got..')')
   local since,still,free=got[1]:match('^IA bloquee dans la voie des stands replacee a son emplacement (%d+) s apres son depannage %(arretee depuis (%d+) s, (%d+) s sans retenue de l app%), Driver_3$')
   assert(since and math.abs(tonumber(still)-K.towReplaceAfter)<=1 and tonumber(free)>=K.towReplaceAfter,got[1])
   assert(math.abs(tonumber(since)-(stopped+K.towReplaceAfter-pc.backAt))<=1,got[1])
   assert(J.english(got[1])==string.format('AI stuck in the pit lane put back in its pit box %s s after its recovery (stopped for %s s, %s s without an app hold), Driver_3',since,still,free),tostring(J.english(got[1])))
   assert(cmd.noRetire==true and not e.states[3].retired,'still protected, not retired yet')
   boxed(e,f,t,apply)
   stay(e,f,t,apply,K.towReplaceRetire-2)
   assert(not e.states[3].retired and e.states[3].retirePending==nil,'not retired before K.towReplaceRetire s')
   assert((host.awakes[2] or 0)==0,'never woken in its pit box after the replacement ('..tostring(host.awakes[2])..')')
   stay(e,f,t,apply,3)
   assert(e.states[3].retired and cmd.scPark and cmd.parkReason=='retired','still stopped: retired, parked until the end')
   assert(count(e,'IA abandonnee: Driver_3 depannee a son stand (toujours bloquee), hors course')==1,'one retirement line')
   stay(e,f,t,apply,K.towReplaceAfter+5)
   assert(host.teleports==before+1 and count(e,'replacee a son emplacement')==1,'never put back twice')
  end)
  done(); assert(ok,err)
 end
 -- Replacée, elle repart : roule K.towReplaceRetire+5 s dans la voie (au pas compris au-dessus de K.towStillKmh), sort :
 -- jamais abandonnée, « de nouveau en piste ».
 do
  local e,f,t=raceScene()
  local host,apply,done=applier()
  local ok,err=pcall(function()
   laneStop(e,f,t,apply); replaced(e,f,t,apply,host); boxed(e,f,t,apply)
   local a=f.cars[3]; a.inPitBox=false; a.kmh=40; a.speed=40/3.6
   stay(e,f,t,apply,K.towReplaceRetire+5)
   assert(not e.states[3].retired and e.states[3].retirePending==nil,'driving down the lane after the replacement: never retired')
   a.pit=false; F.place(f,3,1500,80); F.tick(e,f,1/60); apply(e,f,t.now)
   assert(count(e,'IA de nouveau en piste')==1 and not e.states[3].retired,'back on track')
  end)
  done(); assert(ok,err)
 end
 -- Replacée, repartie puis de nouveau arrêtée dans la voie : abandon K.towReplaceRetire s après ce nouvel arrêt.
 do
  local e,f,t=raceScene()
  local host,apply,done=applier()
  local ok,err=pcall(function()
   laneStop(e,f,t,apply); replaced(e,f,t,apply,host); boxed(e,f,t,apply)
   local a=f.cars[3]; a.inPitBox=false; a.kmh=30; a.speed=30/3.6; stay(e,f,t,apply,12)
   a.kmh=0; a.speed=0; stay(e,f,t,apply,K.towReplaceRetire-2)
   assert(not e.states[3].retired,'stopped again: not retired before K.towReplaceRetire s')
   stay(e,f,t,apply,3)
   assert(e.states[3].retired and count(e,'(toujours bloquee)')==1,'stopped again: retired')
  end)
  done(); assert(ok,err)
 end
 -- Replacée, puis demande d'arrêt d'AC à son emplacement : jamais abandonnée tant qu'elle est retenue.
 do
  local e,f,t=raceScene()
  local host,apply,done=applier()
  local ok,err=pcall(function()
   laneStop(e,f,t,apply); replaced(e,f,t,apply,host); boxed(e,f,t,apply)
   f.cars[3].requestingPit=true
   stay(e,f,t,apply,K.towReplaceRetire+6)
   assert(not e.states[3].retired and e.states[3].retirePending==nil,'AC pit request after the replacement: never retired')
  end)
  done(); assert(ok,err)
 end
 -- Témoins (jamais replacée ni abandonnée, jamais réveillée dans la voie) : roulant au pas ; demande d'arrêt d'AC ;
 -- déplacement de CSP absent ; retenue de l'app ; restée à son emplacement (le réveil de la 2.0.7 s'en occupe) ; replacement coupé
 -- (K.towReplace=false : comme la 2.0.7-test4).
 local function witness(label,prepare,inBox)
  local g,h,u=raceScene()
  local hh,apply2,done2=applier()
  local ok2,err2=pcall(function()
   local before
   if inBox then towedIntact(g,h,u); before=hh.teleports; stay(g,h,u,apply2,(g.pits.cars[3].repairTime or 0)+K.towReplaceAfter+6)
   else laneStop(g,h,u,apply2,prepare); before=hh.teleports; stay(g,h,u,apply2,K.towReplaceAfter+K.towReplaceRetire+6) end
   assert(hh.teleports==before and count(g,'replacee a son emplacement')==0,label..': never put back ('..(hh.teleports-before)..')')
   assert(not g.states[3].retired and g.states[3].retirePending==nil,label..': never retired')
   if not inBox then assert((hh.awakes[2] or 0)==0 and count(g,'IA reveillee')==0,label..': never woken in the lane') end
  end)
  done2(); assert(ok2,label..': '..tostring(err2))
 end
 witness('crawling down the lane',function(_,h) h.cars[3].kmh=5; h.cars[3].speed=5/3.6 end)
 witness('AC pit request',function(_,h) h.cars[3].requestingPit=true end)
 witness('no CSP teleport',function(g) g.teleportCap=false end)
 -- 2.0.8-test2g (accord du pilote du 6 décembre, questionnaire 4 : témoin changé) : restée à son emplacement, elle est
 -- désormais replacée une fois puis abandonnée (K.towReplaceBox, LOCK_TOWED_AI_REPLACED_BOX_208) ; ce témoin reste vrai
 -- avec ce replacement coupé (comportement de la 2.0.7.1 : réveillée seulement).
 do
  local savedBox=K.towReplaceBox; K.towReplaceBox=false
  local okBox,errBox=pcall(witness,'stuck in its pit box (box replacement off)',nil,true)
  K.towReplaceBox=savedBox; assert(okBox,errBox)
 end
 -- Retenue de l'app dans la voie (priorité dans la voie des stands, dernière à écrire cmd.pitHold) : jamais replacée.
 do
  local Pits=require('src/pits'); local orig=Pits.releaseGuard; local on=false
  Pits.releaseGuard=function(t,fr,commands,...) orig(t,fr,commands,...); if on then commands[3].pitHold=true end end
  local ok4,err4=pcall(witness,'app hold in the lane',function() on=true end)
  Pits.releaseGuard=orig; assert(ok4,err4)
 end
 local saved=K.towReplace; K.towReplace=false
 local ok3,err3=pcall(witness,'replacement off (2.0.7-test4)')
 K.towReplace=saved; assert(ok3,err3)
end

return tests
