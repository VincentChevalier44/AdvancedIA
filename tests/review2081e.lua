-- 2.0.8.1 (9 décembre) : audit de la course de Spa app coupée (scratchpad ana0910audit/rapport.md) ; décisions du pilote
-- du même jour : IA hors piste qui revient lentement devant le trafic retenue (src/incidents.lua), IA renvoyée à son stand
-- par AC suivie comme après un dépannage (src/pits.lua, src/engine.lua). Chargé par tests/extended.lua. Noms LOCK_*_2081
-- (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
tests.K_2081E=function()
 assert(K.slowRejoinHold==true and K.slowRejoinMinKmh==8 and K.slowRejoinKmh==45 and K.slowRejoinCrawlKmh==15,'slow rejoin constants')
 assert(K.acBackTrack==true and K.acBackWindow==2,'AC send-back constants')
end
-- Replay app coupée du 9 décembre : Stenshorne revient à 35 km/h à la sortie d'une courbe rapide (s=1384) juste devant
-- Nael à 181 km/h, puis Garfias percute Nael ; Van Hoepen revient à 17 km/h (s=1408) devant Tsaknis à 223 km/h. Ici : IA
-- 2 en tête-à-queue (120 km/h, 90°), puis hors piste à 35 km/h, voiture 3 lancée 60 m derrière.
local function spinOff(kmh,traffic,profile)
 local e,f=F.scene(profile or 'C',3)
 e.profiles[profile or 'C'].incidentStop=true; E.changed(e)
 F.place(f,2,1384,150); F.place(f,3,traffic and 1324 or 5000,traffic and 200 or 100)
 F.tick(e,f,0.5)
 local a=f.cars[2]; a.slip=90; a.kmh=120; a.speed=120/3.6; F.tick(e,f,0.7)
 a.slip=10; a.offtrack=true; a.x=-12; a.kmh=kmh; a.speed=kmh/3.6; F.tick(e,f,0.2)
 return e,f,a
end
tests.LOCK_SLOW_REJOIN_HOLD_2081=function()
 -- Course de Spa du 9 décembre (2.0.8.1k, réglages extrêmes) : retenue à l'arrêt, AC serrait le frein hors piste et l'IA ne
 -- repartait plus seule ; décision du pilote du même jour : tenue au pas (K.slowRejoinCrawlKmh), jamais arrêtée.
 local e,f,a=spinOff(35,true)
 local c=e.incidents.cars[2]
 assert(c.crawl and e.commands[2].crawlKmh==K.slowRejoinCrawlKmh and not c.holding and not e.commands[2].stopHold,'rolling back slowly in front of traffic: walking pace, never stopped')
 assert(count(e,'IA hors piste tenue au pas avant son retour en piste (35 km/h, trafic qui arrive), Driver_2')==1,'one line')
 -- Trafic passé : rendue ; toujours hors piste et lente avec du trafic de nouveau : pas une seconde fois (une fois par
 -- sortie).
 F.place(f,3,5000,100); F.tick(e,f,2/60)
 assert(not c.crawl and e.commands[2].crawlKmh>=K.unlimitedSpeed,'released once the track behind is clear')
 assert(count(e,'IA hors piste repart apres')==1 and count(e,'au pas (piste libre)')==1,'release line')
 assert(c.incident or c.spun,'scene: still in its incident')
 F.place(f,3,1324,200); F.tick(e,f,2/60)
 assert(not c.crawl and count(e,'IA hors piste tenue au pas')==1,'once per exit')
 -- De retour sur la piste avec le trafic : rendue aussitôt (jamais au pas sur la piste).
 e,f,a=spinOff(35,true); c=e.incidents.cars[2]; assert(c.crawl,'scene 2: walking pace')
 a.offtrack=false; a.x=0; F.tick(e,f,2/60)
 assert(not c.crawl and count(e,'au pas (en piste)')==1,'back on the track: released')
 -- Attente bornée.
 e,f,a=spinOff(35,true); c=e.incidents.cars[2]; F.tick(e,f,K.rejoinWaitMax+0.5)
 assert(not c.crawl and count(e,'au pas (attente maximale)')==1,'bounded wait')
 -- 17 km/h (Van Hoepen) : au pas, ou arrêtée par la règle d'origine.
 e=spinOff(17,true)
 assert(e.incidents.cars[2].crawl or e.incidents.cars[2].holding,'17 km/h: held')
 -- Témoins : sans trafic, rien ; au-delà de K.slowRejoinKmh, rien.
 e=spinOff(35,false); assert(not e.incidents.cars[2].crawl and count(e,'IA hors piste tenue au pas')==0,'no traffic: nothing')
 e=spinOff(60,true); assert(not e.incidents.cars[2].crawl,'60 km/h: nothing')
end
-- IA déjà arrêtée pour cette sortie (règle d'origine, INCIDENT_STOP_HOLD) : à la fin de son attente bornée, jamais tenue
-- au pas en plus, même toujours lente hors piste avec du trafic.
tests.LOCK_SLOW_REJOIN_AFTER_STOP_2081=function()
 local e,f=F.scene('J',3); F.place(f,2,0,150); F.place(f,3,-60,150)
 F.tick(e,f,0.5); f.cars[2].collided=true; f.cars[2].offtrack=true; f.cars[2].kmh=8; f.cars[2].speed=8/3.6; F.tick(e,f,0.5); f.cars[2].collided=false
 local c=e.incidents.cars[2]; assert(c.holding,'scene: held after stopping')
 F.tick(e,f,K.rejoinWaitMaxJ+e.profiles.J.incidentStopMax+1)
 assert(not c.holding and not c.crawl and count(e,'IA hors piste tenue au pas')==0,'end of the bounded wait: never held again at walking pace')
end
-- Écriture : allure au pas écrite hors piste (la conduite n'y écrit rien), rendue une fois à la fin.
tests.LOCK_SLOW_REJOIN_CRAWL_WRITE_2081=function()
 local H=require('tests/host'); local A=require('src/applier'); local Caps=require('src/caps')
 local host=H.create(true); local e,f=F.scene('C')
 local a=A.new(); assert(A.access(a))
 for _,cmd in ipairs(e.commands) do cmd.active=false end
 local g=e.g; Caps.mode(a.caps,g)
 f.cars[2].offtrack=true
 local cmd=e.commands[2]; cmd.crawlKmh=K.slowRejoinCrawlKmh
 A.apply(a,f,e.commands,g,10)
 assert(host.speedLimits[1]==K.slowRejoinCrawlKmh and a.cars[2].speed==K.slowRejoinCrawlKmh,'walking pace written off track')
 A.apply(a,f,e.commands,g,10.1); assert(host.speedLimits[1]==K.slowRejoinCrawlKmh,'held')
 cmd.crawlKmh=K.unlimitedSpeed; A.apply(a,f,e.commands,g,10.2)
 assert(host.speedLimits[1]>=K.unlimitedSpeed and a.cars[2].speed==nil,'handed back once')
 A.apply(a,f,e.commands,g,10.3); assert(a.cars[2].speed==nil,'nothing written again')
end
-- Témoin : coupure par l'échappatoire (aucun tête-à-queue, aucun choc), 40 km/h, trafic derrière : jamais retenue.
tests.LOCK_SLOW_REJOIN_NOT_ESCAPE_ROAD_2081=function()
 local e,f=F.scene('C',3)
 e.profiles.C.incidentStop=true; E.changed(e)
 F.place(f,2,1384,150); F.place(f,3,1324,200)
 F.tick(e,f,0.5)
 local a=f.cars[2]; a.offtrack=true; a.x=-12; a.kmh=40; a.speed=40/3.6; F.tick(e,f,0.5)
 assert(not e.incidents.cars[2].holding and not e.incidents.cars[2].crawl and not e.commands[2].stopHold,'escape-road cut: never held')
 assert(count(e,'IA hors piste tenue au pas')==0,'no line')
end
-- Replay app coupée du 9 décembre : Wharton renvoyé à son stand par AC à 577 s, jamais ressorti. Ici : IA 2 déplacée
-- d'un coup de la piste à son emplacement, course lancée.
local function sendBack(profile,teleport)
 local e,f=F.scene(profile or 'C',3)
 F.place(f,2,1000,150); F.tick(e,f,0.5)
 local a=f.cars[2]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0; a.teleport=teleport~=false; F.tick(e,f,1/60)
 a.teleport=false; F.tick(e,f,0.5)
 return e,f,a
end
tests.LOCK_AC_SEND_BACK_TRACKED_2081=function()
 local e=sendBack('C')
 assert(count(e,'IA renvoyee a son stand par AC, suivie jusqu a sa sortie: Driver_2')==1,'one line')
 assert(e.pits.cars[2].backAt~=nil and not e.pits.cars[2].backTow,'followed like a return to the box')
 assert(e.commands[2].noRetire,'protected from AC retirement while followed')
 -- Restée à son emplacement sans retenue : réveillée (même chemin que le dépannage).
 local f; e,f=sendBack('C'); F.tick(e,f,K.towWakeAfter+1)
 assert(count(e,'IA reveillee a son stand')==1,'woken in its box')
 -- Témoins : qualifications, course non lancée, arrivée normale (sans déplacement) : rien.
 e=sendBack('Q'); assert(count(e,'renvoyee a son stand par AC')==0 and e.pits.cars[2].backAt==nil,'qualifying: nothing')
 e=sendBack('C',false); assert(count(e,'renvoyee a son stand par AC')==0 and e.pits.cars[2].backAt==nil,'driven into the box: nothing')
end
-- Demande de SuperHUD (9 décembre, accord du pilote) : prudence écrite par l'app pour chaque IA publiée dans ac.store.
tests.LOCK_CAUTION_KEY_2081=function()
 local H=require('tests/host'); local A=require('src/applier'); local Caps=require('src/caps')
 local host=H.create(true); local e,f=F.scene('C')
 local a=A.new(); assert(A.access(a))
 for _,cmd in ipairs(e.commands) do cmd.active=false end
 local cmd=e.commands[2]; cmd.active=true; cmd.levelOwned=false; cmd.aggressionOwned=false; cmd.cautionOwned=true; cmd.caution=1.6; cmd.offset=0
 local g=e.g; Caps.mode(a.caps,g)
 A.publishCaution(a,f,0); assert(host.values['AdvancedIA.caution']==nil,'nothing written yet: no key')
 A.apply(a,f,e.commands,g,10); A.publishCaution(a,f,1)
 local idx=f.cars[2].index
 assert(host.values['AdvancedIA.caution']=='v=1;stamp=1;c='..idx..':1.60','format: '..tostring(host.values['AdvancedIA.caution']))
 -- Rien de changé : aucune écriture ; changement avant K.cautionPeriod : attend ; après : stamp 2.
 local writes=host.storeWrites; A.publishCaution(a,f,1+K.cautionPeriod); assert(host.storeWrites==writes,'unchanged: not written')
 cmd.caution=2; A.apply(a,f,e.commands,g,11); A.publishCaution(a,f,1+K.cautionPeriod+0.1)
 assert(host.storeWrites==writes,'at most every K.cautionPeriod s')
 A.publishCaution(a,f,1+2*K.cautionPeriod+0.01)
 assert(host.values['AdvancedIA.caution']=='v=1;stamp=2;c='..idx..':2.00','changed: stamp + 1')
 -- Voiture rendue à AC (prudence plus écrite) : absente, liste vide.
 cmd.cautionOwned=false; A.apply(a,f,e.commands,g,12); A.publishCaution(a,f,5)
 assert(host.values['AdvancedIA.caution']=='v=1;stamp=3;c=','handed back: absent')
 -- Restitution finale : liste vide écrite une fois si quelque chose était publié.
 cmd.cautionOwned=true; A.apply(a,f,e.commands,g,13); A.publishCaution(a,f,6)
 assert(host.values['AdvancedIA.caution']=='v=1;stamp=4;c='..idx..':2.00','published again')
 A.restore(a,f,false,14,true)
 assert(host.values['AdvancedIA.caution']=='v=1;stamp=5;c=','final restore: empty list')
end
-- Course du pilote du 9 décembre (premier virage d'un circuit rapide, journal et replay) : zone gardée à 0,0712 (413 m
-- sur 5802 m), niveau 2, vitesse de repli 214,9 km/h : plafond 200 km/h (214,9 x 0,93) de 263 m à 443 m ; la courbe
-- commence à 195 m (rayon 125-250 m) : le plafond tombait en pleine courbe à 220 km/h, 17 tête-à-queue sur deux départs.
-- Décision du pilote : plafond d'une zone gardée seulement avant le virage.
local Dangerfile=require('src/dangerfile')
local C2=require('src/config')
local SL=5802
local function keptScene()
 local e,f=F.scene('C',4); C2.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; E.changed(e); F.tick(e,f,0.2)
 f.length=SL; f.track='ks_silverstone'; F.tick(e,f,0.2)
 Dangerfile.loaded(e.danger,{{spline=0.0712,level=2,count=8,sessions=3,quiet=0,kmh=214.9,date='2026-12-09'}},'ks_silverstone')
 return e,f
end
-- Passage de la voiture 2 de z0 à 480 m à 220 km/h ; yaw(z) : vitesse de rotation (rad/s) ; autres voitures loin.
local function keptPass(e,f,lap,z0,yaw)
 local base=(lap-1)*SL; local z=z0; local out={}
 while z<480 do
  e.startedAt=e.time-30
  F.place(f,2,base+z,220); f.cars[2].yawRate=yaw(z)
  for j=3,f.count do F.place(f,j,base+z+(j-1)*1500,250); f.cars[j].yawRate=0 end
  F.place(f,1,base+z-2600,250)
  F.sense(f); E.step(e,f,1/60)
  out[#out+1]={z=z,lim=e.commands[2].speedLimit or K.unlimitedSpeed,kin=e.states[2].dangerKeptIn==true}
  z=z+220/3.6/60
 end
 return out
end
local function limits(out,a,b) local lo,hi=math.huge,0; for _,o in ipairs(out) do if o.z>=a and o.z<=b then lo=math.min(lo,o.lim); hi=math.max(hi,o.lim) end end return lo,hi end
tests.LOCK_DANGER_KEPT_STRAIGHT_ONLY_2081=function()
 assert(K.dangerKeptStraightOnly==true,'rule on by default')
 -- (1) Cas réel : déjà en courbe en entrant dans l'étendue (rotation 0,3 rad/s dès 195 m) : jamais plafonnée.
 local e,f=keptScene()
 local n0=count(e,'plafond leve en virage')
 local out=keptPass(e,f,1,150,function(z) return z>=195 and 0.3 or 0 end)
 local lo=limits(out,255,450)
 assert(lo>=K.unlimitedSpeed,'already turning when the extent starts: no cap at all ('..lo..')')
 assert(count(e,'plafond leve en virage')-n0==1,'one log line for the pass')
 -- Étendue toujours marquée (aucune allure apprise sous l'ancien plafond, LOCK_DANGER_KEPT_TAIL_NO_RATCHET_206 inchangé).
 for _,o in ipairs(out) do if o.z>=270 and o.z<=440 then assert(o.kin,'extent still marked kept at '..string.format('%.0f',o.z)..' m') end end
 -- (2) Approche en ligne droite, virage à 330 m, rotation retombée à 0 entre 380 et 400 m : plafonnée à 200 km/h avant le
 -- virage, plus rien dès le virage jusqu'à la sortie de l'étendue (verrou du passage), même sur le replat.
 local g,h=keptScene()
 local yaw=function(z) return (z>=330 and not (z>=380 and z<400)) and 0.3 or 0 end
 local o2=keptPass(g,h,1,150,yaw)
 local l1,h1=limits(o2,275,325)
 assert(math.abs(l1-214.9*0.93)<0.6 and math.abs(h1-214.9*0.93)<0.6,'straight approach: capped at the fallback ('..l1..', '..h1..')')
 local l2=limits(o2,332,450)
 assert(l2>=K.unlimitedSpeed,'from the corner on, latch: no cap until the extent ends, flat bit included ('..l2..')')
 -- (3) Passage suivant (toujours dans la fenêtre du départ) : verrou remis à zéro, de nouveau plafonnée avant le virage.
 local o3=keptPass(g,h,2,150,yaw)
 local l3=limits(o3,275,325)
 assert(math.abs(l3-214.9*0.93)<0.6,'next pass: capped again on the straight ('..l3..')')
 assert(limits(o3,332,450)>=K.unlimitedSpeed,'next pass: released again in the corner')
 -- (4) Règle coupée : plafond en pleine courbe comme avant (référence ; repli seulement jusqu'au point de la zone, 413 m).
 local was=K.dangerKeptStraightOnly; K.dangerKeptStraightOnly=false
 local ok,err=pcall(function()
  local q,qf=keptScene(); local o4=keptPass(q,qf,1,150,function(z) return z>=195 and 0.3 or 0 end)
  local l4,h4=limits(o4,300,410); assert(math.abs(h4-214.9*0.93)<0.6,'rule off: capped mid-corner as before ('..l4..', '..h4..')')
 end)
 K.dangerKeptStraightOnly=was; assert(ok,err)
end
-- 2.0.8.1 (départs du pilote du 9 décembre, sonde latérale : IA à l'intérieur d'Abbey, sur le vibreur, +0,66 à +0,84 de
-- la demi-largeur, 210-225 km/h, tête-à-queue sur pneus froids ; celles du milieu de la piste passaient ; décision du
-- pilote : « lever avant ») : premier tour, intérieur d'une courbe rapide : vitesse plafonnée à K.coldInsideKmh, atteinte
-- au plus à K.coldInsideDecel km/h par seconde, jamais de déplacement latéral. Virage d'Abbey vu par Snapshot.turnInfo
-- depuis 100 m : sens +1, braquage à 150 m, 0,46 rad (calculé sur la trajectoire du circuit) ; repère du jeu : signe -1.
tests.LOCK_COLD_INSIDE_LIFT_2081=function()
 assert(K.coldInside==true and K.coldInsideKmh==180 and K.coldInsideDecel==25 and K.coldInsideShare==0.25,'constants')
 local Snapshot=require('src/snapshot')
 local ti,ta=Snapshot.turnInfo,Snapshot.trackAcross
 local turn,across={1,150,0.46},{}
 Snapshot.turnInfo=function() return turn[1],turn[2],turn[3] end
 Snapshot.trackAcross=function(a) return across[a.slot or a.index] end
 local function run()
  local function scene(sign,x2,kmh,lap)
   local e,f=F.scene('C',3); e.g.offsetSign=sign; if e.runtimeG then e.runtimeG.offsetSign=sign end
   f.started=true
   F.place(f,1,-3000,100); F.place(f,2,100,kmh or 215); F.place(f,3,100,kmh or 215,-6)
   for i=1,3 do f.cars[i].lap=lap or 0; f.cars[i].slot=i end
   across={[1]=0,[2]=x2,[3]=0.02}
   return e,f
  end
  local function lim(e,i) return e.commands[i].speedLimit end
  -- (1) Silverstone (signe -1, virage +1 : intérieur à droite) : voiture 2 à +0,60 : lève le pied, 25 km/h par seconde au
  -- plus ; la voiture 3 au milieu de la piste : rien.
  local e,f=scene(-1,0.60)
  F.tick(e,f,0.5)
  local l=lim(e,2)
  assert(l<K.unlimitedSpeed and l>=215-25*0.5-1 and l<=215-25*0.5+3,'lift progressively ('..l..')')
  assert(lim(e,3)>=K.unlimitedSpeed,'middle of the track: nothing')
  F.tick(e,f,2)
  assert(math.abs(lim(e,2)-180)<0.01,'held at 180 km/h ('..lim(e,2)..')')
  assert(count(e,'premier tour: Driver_2 a l interieur d un virage rapide (+0.60), leve le pied (215 -> 180 km/h, virage a 150 m)')==1,'one log line')
  -- Toujours à l'intérieur au-dessus de K.coldInsideRelease : gardé ; sortie de l'intérieur : rendu.
  across[2]=0.18; F.tick(e,f,0.5); assert(lim(e,2)<=180.01,'still inside: kept')
  across[2]=0.05; F.tick(e,f,0.5); assert(lim(e,2)>=K.unlimitedSpeed,'no longer inside: released')
  assert(count(e,'premier tour: Driver_2 rendu apres')==1 and count(e,'(plus a l interieur,')==1,'release line')
  -- (2) Extérieur du virage (-0,60) : rien.
  e,f=scene(-1,-0.60); F.tick(e,f,1); assert(lim(e,2)>=K.unlimitedSpeed,'outside of the corner: nothing')
  -- (3) Repère inverse (signe +1) : l'intérieur passe à gauche.
  e,f=scene(1,-0.60); F.tick(e,f,1); assert(lim(e,2)<K.unlimitedSpeed,'mirrored frame: left is the inside')
  e,f=scene(1,0.60); F.tick(e,f,1); assert(lim(e,2)>=K.unlimitedSpeed,'mirrored frame: right is the outside')
  -- (4) Virage à gauche (sens -1), signe -1 : intérieur à gauche.
  turn={-1,150,0.46}; e,f=scene(-1,-0.60); F.tick(e,f,1); assert(lim(e,2)<K.unlimitedSpeed,'left-hander: left is the inside')
  turn={1,150,0.46}
  -- (5) Virage trop loin, trop doux, voiture trop lente, deuxième tour : rien.
  turn={1,400,0.46}; e,f=scene(-1,0.60); F.tick(e,f,1); assert(lim(e,2)>=K.unlimitedSpeed,'corner too far: nothing')
  turn={1,150,0.2}; e,f=scene(-1,0.60); F.tick(e,f,1); assert(lim(e,2)>=K.unlimitedSpeed,'gentle bend: nothing')
  turn={1,150,0.46}
  e,f=scene(-1,0.60,140); F.tick(e,f,1); assert(lim(e,2)>=K.unlimitedSpeed,'slow car: nothing')
  e,f=scene(-1,0.60,215,1); F.tick(e,f,1); assert(lim(e,2)>=K.unlimitedSpeed,'second lap: nothing')
  -- (6) Durée bornée.
  e,f=scene(-1,0.60); F.tick(e,f,K.coldInsideMax+0.6); assert(lim(e,2)>=K.unlimitedSpeed and count(e,'(duree,')==1,'bounded')
  F.tick(e,f,2); assert(lim(e,2)>=K.unlimitedSpeed and count(e,'leve le pied')==1,'not taken again while still inside')
  across[2]=0.05; F.tick(e,f,0.5); across[2]=0.60; F.tick(e,f,0.5); assert(lim(e,2)<K.unlimitedSpeed and count(e,'leve le pied')==2,'inside again later: lifts again')
  -- (7) Jamais sous K.coldInsideKmh : voiture à 160 km/h, plafond à 180.
  e,f=scene(-1,0.60,160); F.tick(e,f,1); assert(math.abs(lim(e,2)-180)<0.01,'never below 180 km/h ('..lim(e,2)..')')
  -- (8) Règle coupée : rien.
  K.coldInside=false
  local okR,errR=pcall(function() local e2,f2=scene(-1,0.60); F.tick(e2,f2,1); assert(lim(e2,2)>=K.unlimitedSpeed,'rule off: nothing') end)
  K.coldInside=true; assert(okR,errR)
 end
 local ok,err=pcall(run)
 Snapshot.turnInfo=ti; Snapshot.trackAcross=ta
 assert(ok,err)
end
-- 2.0.8.1 (départs du pilote du 9 décembre, essais à 0,90, 0,95 et 0,85 ; décision du pilote : 0,85 avec le lever avant,
-- validé sur le tracé d'origine) : premier tour de course, indice de grip supposé par l'IA d'AC (HINT d'ai.ini) à 0,85
-- fois sa valeur d'origine ; rendu à la ligne, à l'arrêt de l'app et à la restitution finale ; jamais le joueur, jamais
-- hors course.
tests.LOCK_COLD_HINT_2081=function()
 assert(K.coldHint==true and K.coldHintFactor==0.85,'constants')
 local H=require('tests/host'); local A=require('src/applier')
 H.create(true)
 local writes,reads,special={},0,nil
 local was=physics.setAITyresHint; local wasIni=ac.INIConfig.carData
 physics.setAITyresHint=function(index,value) writes[#writes+1]={index=index,value=value} end
 ac.INIConfig.carData=function(index,file) assert(file=='ai.ini'); reads=reads+1; return {get=function(_,section,key,fallback) assert(section=='TYRES' and key=='HINT'); return index==special and '1.10' or fallback end} end
 local function run()
  local e,f=F.scene('C',3); local a=A.new(); assert(A.access(a))
  f.started=true
  for i=1,3 do F.place(f,i,100*i,150); f.cars[i].lap=0; e.commands[i].active=true end
  f.cars[1].player=true -- joueur (commande active : seul « joueur » l'exclut)
  local function last(idx) for k=#writes,1,-1 do if writes[k].index==idx then return writes[k].value end end end
  local i2,i3=f.cars[2].index,f.cars[3].index; special=i2
  A.coldHint(a,f,e)
  assert(math.abs(last(i2)-1.10*0.85)<1e-9 and math.abs(last(i3)-0.85)<1e-9,'lap 1: base x 0.85 ('..tostring(last(i2))..', '..tostring(last(i3))..')')
  assert(last(f.cars[1].index)==nil,'player: never')
  local n=#writes; A.coldHint(a,f,e); assert(#writes==n and reads==2,'written once, base read once')
  -- Ligne franchie : rendu.
  f.cars[2].lap=1; A.coldHint(a,f,e); assert(math.abs(last(i2)-1.10)<1e-9 and #writes==n+1,'line crossed: given back')
  -- Arrêt de l'app (restitution non finale) : rendu aussi.
  A.restore(a,f,false,10,false); assert(math.abs(last(i3)-1)<1e-9,'app stopped: given back')
  n=#writes; A.restore(a,f,false,11,false); assert(#writes==n,'nothing left to give back')
  -- Autre voiture à la même place : indice d'origine relu.
  f.cars[3].identity='other'; A.coldHint(a,f,e); assert(reads==3 and math.abs(last(i3)-0.85)<1e-9,'new car in the slot: base read again')
  A.restore(a,f,false,12,true); assert(math.abs(last(i3)-1)<1e-9,'final restore: given back')
  -- Hors course, avant le départ, règle coupée : rien.
  local e2,f2=F.scene('P',3); local a2=A.new(); assert(A.access(a2)); f2.started=true
  for i=1,3 do F.place(f2,i,100*i,150); f2.cars[i].lap=0; e2.commands[i].active=true end
  n=#writes; A.coldHint(a2,f2,e2); assert(#writes==n,'practice: nothing')
  local e3,f3=F.scene('C',3); local a3=A.new(); assert(A.access(a3)); f3.started=false
  for i=1,3 do F.place(f3,i,100*i,150); f3.cars[i].lap=0; e3.commands[i].active=true end
  A.coldHint(a3,f3,e3); assert(#writes==n,'before the start: nothing')
  f3.started=true; K.coldHint=false
  local okR,errR=pcall(function() A.coldHint(a3,f3,e3); assert(#writes==n,'rule off: nothing') end)
  K.coldHint=true; assert(okR,errR)
 end
 local ok,err=pcall(run)
 physics.setAITyresHint=was; ac.INIConfig.carData=wasIni
 assert(ok,err)
end
return tests
