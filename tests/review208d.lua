-- 2.0.8-test2f (courses de Spa et de Mexico du 6 décembre 2026, 2.0.8-test2e ; décisions du pilote du 6 décembre,
-- questionnaires 2 et 3). Chargé par tests/extended.lua. Noms LOCK_*_208 dans tests/LOCKS.md.
-- - Prudence du défenseur face aux adversaires directs seulement (LOCK_DUEL_DEFEND_RIVAL_208).
-- - Casse d'aspiration jamais au premier tour de course après le tour de formation de l'app (LOCK_TOW_BREAK_FORMATION_208).
-- - Points de freinage appris pendant toute la course pour la porte de la poussée et du coup de pouce
--   (LOCK_TOW_SESSION_POINTS_208, LOCK_TOW_SESSION_GATE_208).
-- Le vrai dépassement compté à une demi-longueur est dans tests/review208b.lua (LOCK_REAL_PASS_HALF_LENGTH_208).
local F=require('tests/fixture')
local E=require('src/engine')
local Snapshot=require('src/snapshot')
local FirstLap=require('src/firstlap')
local K=require('src/config').K
local tests={}

-- Verrou tiré du journal de la course de Spa du 6 décembre (2.0.8-test2e), à 352,7 et 353,4 s :
-- « defense au freinage: Mait Maarend … freine plus tot, Juha-Pekka Laivola … a cote (3.8 m de cote, 4 m derriere) »,
-- puis « defense au freinage: Juha-Pekka Laivola … freine plus tot, Mait Maarend … a cote (4.2 m de cote, 0 m derriere) »
-- et, 0,1 s plus tard, « priorite au virage: Juha-Pekka Laivola … cede a Mait Maarend … (drapeau bleu) » : Maarend
-- prenait un tour à Laivola ; tête-à-queue de Maarend aux Combes à 358,5 s. Décision du pilote du 6 décembre (B2) : la
-- prudence du défenseur seulement face à un adversaire direct (même tour, même classe, ni voiture de sécurité ni voiture
-- aux stands) ; le joueur compte (décision G10).
-- Scène de LOCK_DUEL_DEFEND_208 : IA 3 sur la trajectoire à 250 km/h, voiture « who » (2 par défaut) back m derrière,
-- lat m de côté ; les deux freinent fort. o.lap : tours ajoutés au compteur de la voiture à côté ; o.each(e,f) à chaque
-- image. Rend la fenêtre de prudence de l'IA 3 ouverte ou non.
local function defend(o)
 o=o or {}
 local e,f=F.scene('C',3)
 e.g.offsetSign=1; e.g.sideSign=1
 if o.setup then o.setup(e,f) end
 E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=1 end
 local z=3*f.length+1000
 local who=o.who or 2; local far=who==2 and 1 or 2
 F.place(f,far,z-5000,100); f.started=true; F.tick(e,f,30)
 for _,i in ipairs({who,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
 local function put()
  F.place(f,far,z-5000,100); F.place(f,3,z,250,0); F.place(f,who,z-(o.back or 2),250,o.lat or 4.2)
  local w=f.cars[who]; w.lap=w.lap+(o.lap or 0)
  f.cars[3].brake=0.95; w.brake=0.95; w.yawRate=0; f.cars[3].yawRate=0
  e.fl.known=nil; e.fl.blind=nil; e.fl.count=0
  if o.each then o.each(e,f) end
 end
 put(); F.tick(e,f,0.3)
 for _=1,60 do put(); F.tick(e,f,1/60) end
 return e.time<(e.states[3].duelDefUntil or 0),e
end
tests.LOCK_DUEL_DEFEND_RIVAL_208=function()
 -- Témoin : même tour, même classe : prudence (inchangé).
 assert(defend(),'witness: direct rival alongside at heavy braking: defender caution')
 -- Maarend prend un tour à Laivola : ni pour la voiture prise un tour (l'autre a un tour d'avance), ni pour celle qui
 -- prend le tour (l'autre a un tour de retard).
 assert(not defend({lap=1,back=0}),'car alongside a lap ahead (lapping the defender, blue flag): no defender caution')
 assert(not defend({lap=-1,back=2}),'car alongside a lap down (being lapped): no defender caution')
 -- Classe plus rapide à côté, ou plus lente (multi-classe) : pas un adversaire direct.
 local function classes(c2,c3) return function(e) e.p.multiClass=true; e.classes.nextAt=math.huge
  local s2,s3=e.states[2],e.states[3]; s2.classified=true; s2.class=c2; s3.classified=true; s3.class=c3 end end
 assert(not defend({setup=function(e) e.p.multiClass=true end,each=classes(1,2)}),'faster class alongside: no defender caution')
 assert(not defend({setup=function(e) e.p.multiClass=true end,each=classes(2,1)}),'slower class alongside: no defender caution')
 assert(defend({setup=function(e) e.p.multiClass=true end,each=classes(1,1)}),'witness: same class alongside: defender caution')
 -- Voiture de sécurité à côté : jamais.
 assert(not defend({setup=function(e,f) e.g.safetyCarModel=f.cars[2].id end}),'Safety Car alongside: no defender caution')
 -- Le joueur, même tour : compte (décision du pilote, G10) ; un tour d'avance : non.
 assert(defend({who=1}),'player alongside on the same lap: defender caution (G10)')
 assert(not defend({who=1,lap=1,back=0}),'player alongside a lap ahead: no defender caution')
end

-- Relecture B du 6 décembre (même faille que la poussée et la défense, LOCK_TOW_FORMATION_LAP_208) : après le tour de
-- formation de l'app, qu'AC compte comme tour 1, le premier tour de course n'avait plus droit à la règle « jamais au
-- premier tour » de la casse d'aspiration. Scène de TOW_BREAK_142 (meneur 2, suiveur 3 dans son sillage, tirage certain),
-- base des tours posée : compteur = base, premier tour de course : rien ; tour suivant : casse.
local function towBreak(base)
 local saved=K.towChance; K.towChance=1
 local ok,res=pcall(function()
  local e,f=F.scene('C',3); e.p.personalLineJitter=0
  E.changed(e)
  F.place(f,1,-4000,100); F.place(f,2,1000,200); F.place(f,3,1000-15-4.4,200)
  for k=1,f.count do f.cars[k].lap=2 end
  F.tick(e,f,1/60)
  local m=e.aero; assert(m and m.bins>0,'straight map created')
  for b=1,m.bins do local x=(b-0.5)/m.bins; m.st[b]=(x>=0.5 and x<0.55) and 0 or 1; m.seen[b]=K.towMapSeen end
  m.at=-math.huge
  if base then e.lapBase={base,base,base} end
  F.tick(e,f,1,true)
  local s=e.states[2]
  return s.state=='DEFEND' and s.reason=='tow' and s.towing
 end)
 K.towChance=saved; assert(ok,res); return res
end
tests.LOCK_TOW_BREAK_FORMATION_208=function()
 assert(towBreak(nil),'witness: no formation lap, lap 2: tow broken')
 assert(not towBreak(2),'first racing lap after the formation lap (AC counter = base): no tow break')
 assert(towBreak(1),'next racing lap: tow broken again')
end

-- Points de freinage de la session (décision du pilote du 6 décembre, B1 : « apprendre toute la course ») : relecture B
-- du 6 décembre, la porte de la poussée et du coup de pouce ne lisait que les points du premier tour, appris des seules
-- IA libres au départ (au plus K.firstLapPoints) : joueur en tête au premier tour ou app allumée après le feu vert, aucun
-- point, ni poussée ni coup de pouce de toute la course ; plus de K.firstLapPoints freinages, poussée jusque dans les
-- freinages pas appris.
-- Scène : IA 3 seule (IA 2 loin derrière, joueur loin), 250 km/h, freine à z0 ; vitesse rendue par kmh(k) image après
-- image (frein brake(k)). Rend le moteur.
local function brakeRun(o)
 o=o or {}
 local e,f=F.scene(o.profile or 'C',3)
 E.changed(e)
 local z=o.z or 3*f.length+1000
 F.place(f,1,z-6000,100); F.place(f,2,z-3000,100); F.place(f,3,z-200,250); f.started=true
 if o.setup then o.setup(e,f) end
 F.tick(e,f,0.5)
 local zz=z
 for k=1,(o.frames or 90) do
  local kmh=o.kmh and o.kmh(k) or 250
  F.place(f,1,z-6000,100); F.place(f,2,o.ahead and zz+o.ahead or z-3000,o.ahead and kmh or 100); F.place(f,3,zz,kmh)
  f.cars[3].brake=o.brake and o.brake(k) or (k>=10 and 0.95 or 0); f.cars[3].yawRate=0
  if o.each then o.each(e,f,k) end
  F.tick(e,f,1/60); zz=zz+kmh/3.6/60
 end
 return e,f,z
end
local function slow(k) return k<10 and 250 or math.max(120,250-(k-10)*3) end
local function sess(e) return e.fl.sess or {count=0,points={},ready=false} end
tests.LOCK_TOW_SESSION_POINTS_208=function()
 -- Vrai freinage d'une IA libre : point posé au début du freinage (fusion à K.firstLapPointMerge m).
 local e,f,z=brakeRun({kmh=slow})
 local t=sess(e)
 assert(t.count==1,'free AI, real braking from 250 km/h: one session point ('..t.count..')')
 local at=(t.points[1]*f.length-z)%f.length
 assert(at>=0 and at<=K.firstLapPointMerge,'point at the start of the braking ('..at..' m after z0)')
 assert(e.fl.count==0,'first-lap points untouched (FirstLap.nextPoint unchanged for the other rules)')
 -- Rien : pédale tapée sans vrai freinage (relâchée, vitesse tenue) ; voiture 0,5 s devant (pas libre) ; essais ;
 -- neutralisation ; avant le départ ; tour de formation de l'app.
 local function none(o,why) local x=brakeRun(o); assert(sess(x).count==0,why..' ('..sess(x).count..')') end
 none({brake=function(k) return (k>=10 and k<20) and 0.95 or 0 end},'brake tap without a real braking: no point')
 none({kmh=slow,ahead=35},'car 0.5 s ahead: not free, no point')
 none({kmh=slow,profile='P'},'practice: no point')
 -- Neutralisation et drapeau rouge (posés après la mise à jour des incidents, src/incidents.lua, M.update) : drapeau
 -- jaune de l'IA, rien appris.
 local Inc=require('src/incidents'); local up=Inc.update
 for _,flag in ipairs({'neutral','red'}) do
  Inc.update=function(t,...) local r=up(t,...); t[flag]=true; return r end
  local okN,errN=pcall(none,{kmh=slow},flag..': no point'); Inc.update=up; assert(okN,errN)
 end
 none({kmh=slow,each=function(x,ff) ff.started=false end},'before the start: no point')
 none({kmh=slow,each=function(x) x.incidents.formation=true end},'app formation lap: no point')
 -- Creux de pédale plus court que K.firstLapReleaseHold s dans un vrai freinage : encore le même freinage, point gardé.
 -- Vitesse : 250 km/h, 220 au creux, 205 ensuite : un nouveau freinage compté depuis 220 ne serait jamais un vrai freinage.
 local function dipKmh(k) return k<10 and 250 or k<16 and 250-(k-9)*5 or math.max(205,220-(k-15)) end
 local dip=brakeRun({kmh=dipKmh,frames=60,brake=function(k) return k>=10 and not (k>=14 and k<16) and 0.95 or 0 end})
 assert(sess(dip).count==1,'pedal dip shorter than K.firstLapReleaseHold s: same braking, point kept ('..sess(dip).count..')')
 -- Même freinage au tour suivant : fusionné, un seul point.
 local again={count=0,points={},from={},last={},ready=false}
 for _=1,2 do brakeRun({kmh=slow,setup=function(x) x.fl.sess=again end}) end
 assert(again.count==1,'same braking zone twice: merged into one point ('..again.count..')')
 -- Plus de K.firstLapPoints freinages : tous gardés (au plus K.sessionBrakePoints).
 assert(K.sessionBrakePoints>K.firstLapPoints,'more session points than first-lap points')
 local shared={count=0,points={},from={},last={},ready=false}
 for j=1,40 do
  local ex=brakeRun({frames=40,kmh=slow,z=3*10000+j*240,setup=function(x) x.fl.sess=shared end})
  assert(ex.fl.sess==shared,'scene: shared session points')
 end
 assert(shared.count==40,'40 braking zones 240 m apart: 40 session points ('..shared.count..')')
 -- Nouvelle session : oubliés.
 local e4,f4=brakeRun({kmh=slow}); assert(sess(e4).count==1,'scene: one point')
 f4.session=f4.session+1; F.tick(e4,f4,0.1)
 assert(sess(e4).count==0 and not sess(e4).ready,'new session: session points forgotten')
end

-- Porte de la poussée et du coup de pouce (scène de LOCK_TOW_PUSH_GATE_208 : suiveur IA 3 à 10 m de l'IA 2 à 250 km/h,
-- carte des lignes droites pleine) avec les seuls points de la session posés à la main. o.sess : distances (m) des points
-- de la session devant l'IA 3 ; o.ready ; o.first : distance du point du premier tour (aucun sinon).
local function gate(o)
 local e,f=F.scene('C',3); local p=e.profiles.C
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.defenseEnabled=false; p.startDelay=0; p.startRelax=0
 p.towBreakEnabled=false; p.slipstreamEnabled=false
 E.changed(e)
 local saved=Snapshot.turnAhead; Snapshot.turnAhead=function() return 0 end
 local seen={}
 local ok,err=pcall(function()
  local z=3*f.length+1000
  local function put(k) F.place(f,1,z-5000,100); F.place(f,2,z,250); F.place(f,3,z-10-4.4,250,o.x and o.x(k) or 0); f.cars[2].brake=0; f.cars[3].brake=0 end
  put(0); F.tick(e,f,1/60)
  local m=e.aero; for b=1,m.bins do m.seen[b]=K.towMapSeen; m.st[b]=1; m.run[b]=math.floor(400*m.bins/f.length+0.5) end
  for k=1,(o.steps or 40) do
   put(k); local s=e.states[3]; s.state='DRIVE'; s.nextPerception=0; m.at=e.time
   local fl=e.fl; fl.known=nil; fl.blind=nil
   if o.first then fl.count=1; fl.points[1]=(f.cars[3].spline+o.first/f.length)%1 else fl.count=0 end
   local t={count=0,points={},from={},last={},ready=o.ready~=false}
   for j,d in ipairs(type(o.sess)=='function' and o.sess(k) or o.sess or {}) do t.count=j; t.points[j]=(f.cars[3].spline+d/f.length)%1 end
   fl.sess=t
   F.tick(e,f,1/60); fl.sess=t; seen[k]=e.commands[3].towPush or 0
  end
 end)
 Snapshot.turnAhead=saved
 assert(ok,err)
 return seen[o.steps or 40],e,seen
end
tests.LOCK_TOW_SESSION_GATE_208=function()
 -- Joueur en tête au premier tour, ou app allumée après le feu vert : aucun point du premier tour ; points de la
 -- session prêts (une IA a fait un tour complet) : poussée et coup de pouce, fermés à moins de K.towBoostEndAhead m.
 local push,e=gate({sess={400}})
 assert(push>0 and (e.stats.towBoost or 0)>0,'no first-lap point, session point 400 m ahead: push and level boost')
 push,e=gate({sess={100}})
 assert(push==0 and (e.stats.towBoost or 0)==0,'session point 100 m ahead: no push, no level boost')
 -- Pas encore prêts (aucune IA n'a fait un tour complet pendant l'apprentissage) : comme avant, rien sans point.
 push=gate({sess={400},ready=false}); assert(push==0,'session points not ready, no first-lap point: no push (unchanged)')
 -- Plus de K.firstLapPoints freinages : le premier tour n'a pas appris celui qui arrive (son point à 400 m) ; celui de
 -- la session à 100 m ferme la porte ; et ne la rouvre jamais quand le premier tour la ferme.
 push=gate({first=400,sess={100}}); assert(push==0,'freinage missed by the first lap, session point 100 m ahead: no push')
 push=gate({first=100,sess={400}}); assert(push==0,'first-lap point 100 m ahead: no push, whatever the session points')
 push=gate({first=400,sess={600}}); assert(push>0,'witness: both points far: push')
 -- Poussée gardée au déboîtement (K.towPushHold s, LOCK_TOW_PUSH_HOLD_GATE_208) : coupée dès que le point de la session
 -- passe à moins de K.towBoostEndAhead m, même si celui du premier tour est loin.
 local _,_,held=gate({steps=60,first=400,x=function(k) return k>40 and 3 or 0 end,sess=function(k) return {k>40 and 100 or 400} end})
 assert(held[40]>0 and held[42]==0 and held[50]==0,'pull-out hold: cut by a session point 100 m ahead ('..held[42]..')')
 local _,_,witness=gate({steps=60,first=400,x=function(k) return k>40 and 3 or 0 end,sess={400}})
 assert(witness[40]>0 and witness[42]>0,'witness: pull-out hold kept with both points far')
 -- La porte de la poussée gardée au déboîtement lit les mêmes points (FirstLap.nextGate).
 local a={spline=0.5,splineValid=true}
 local fl={count=0,points={},sess={count=1,points={0.51},from={},last={},ready=true}}
 assert(math.abs(FirstLap.nextGate(fl,a,10000)-100)<1e-6 and FirstLap.nextPoint(fl,a,10000)==math.huge,'nextGate reads the session points, nextPoint does not')
 fl.sess.ready=false; assert(FirstLap.nextGate(fl,a,10000)==math.huge,'not ready: session points ignored')
end
-- Prêt après un tour complet d'une IA pendant l'apprentissage (pas avant) ; repart de zéro après une voiture reculée.
tests.TOW_SESSION_READY_208=function()
 local e,f=brakeRun({kmh=slow})
 assert(sess(e).count==1 and not sess(e).ready,'one point, not ready before a full lap')
 -- L'IA 3 avance par pas de 100 m (moins de K.sessionJump tour) : prête après un tour complet, pas avant.
 local function drive(m) for _=1,math.floor(m/100) do F.place(f,3,f.cars[3].z+100,250); F.tick(e,f,1/60) end end
 drive(f.length*0.6); assert(not sess(e).ready,'0.6 lap later: not ready')
 drive(f.length*0.45); assert(sess(e).ready,'a full lap later: ready')
 -- Voiture déplacée d'un coup (un demi-tour en une image) : son tour repart de là.
 local e2,f2=brakeRun({kmh=slow})
 F.place(f2,3,f2.cars[3].z+f2.length*0.5,250); F.tick(e2,f2,1/60)
 for _=1,60 do F.place(f2,3,f2.cars[3].z+100,250); F.tick(e2,f2,1/60) end
 assert(not sess(e2).ready,'moved half a lap at once, then 0.6 lap: not ready (no full lap driven)')
end

return tests
