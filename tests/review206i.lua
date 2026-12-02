-- 2.0.6 (passe 25, course du pilote du 28 novembre, décisions du pilote du 28 novembre) : aucune zone dangereuse armée là
-- où les IA sont à fond, zone gardée à un tel endroit ignorée, une chaîne d'incidents comptée une fois pour le point
-- difficile. Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local Incidents=require('src/incidents')
local Dangerfile=require('src/dangerfile')
local K=C.K
local DK=Incidents.DK
local tests={}
tests.K_206I=function()
 assert(K.dangerFlatOut==true and K.hotspotChainTime==20,'pass 25 constants')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Circuit de la course : 5755 m ; allure du champ (vitesse du 70e centile, tours 2 et suivants, une valeur tous les 30 m
-- depuis la ligne, km/h) relevée dans la rediffusion de la course du 28 novembre. Ligne droite des stands de la sortie
-- de la dernière courbe (~5500 m) à 750 m (freinage de la première chicane à ~760 m).
local L=5755
local PROF={242,246,249,252,255,257,260,262,264,266,268,270,272,274,274,276,278,278,279,280,282,283,284,286,286,283,256,224,190,149,105,72,73,77,109,134,151,165,177,186,193,201,209,215,220,225,230,234,238,241,245,248,251,254,256,258,260,262,264,266,268,269,270,272,274,275,272,241,207,171,129,96,104,100,124,143,158,171,182,191,198,206,195,169,161,163,164,167,177,186,193,200,207,208,170,147,150,157,169,178,188,197,205,212,218,223,228,233,237,241,245,249,251,253,256,259,262,264,267,269,270,272,273,275,276,277,278,264,232,200,164,137,143,157,166,171,179,185,188,195,202,209,214,219,224,229,234,238,242,246,250,253,255,258,260,263,265,267,269,270,272,274,275,277,278,279,281,275,242,209,186,164,157,159,165,174,182,190,197,203,209,214,212,217,219,224,228,228,227,231,235,239}
local function profKmh(m) m=m%L; local x=m/30; local k=math.floor(x); local a=PROF[k%#PROF+1]; local b=PROF[(k+1)%#PROF+1]; return a+(b-a)*(x-k) end
-- Allure apprise par chaque IA et allure de la flotte : celles du champ de la course, dans la classe de chaque IA (la
-- scène est en multi-classes, toutes les IA dans la même classe : les autres classes n'ont rien appris), comme la
-- médiane de la flotte (src/delta.lua) les donne après un tour de piste.
local function learn(e,f)
 local bins=e.delta.bins; local multi=e.run.multiClass==true; local used={}
 for i=2,f.count do local s=e.states[i]; for b=1,bins do s.pace[b]=profKmh((b-0.5)/bins*L)/3.6 end; s.paceCount=bins; used[multi and s.class or 1]=true end
 for c=1,K.classMax do
  local fl=e.delta.fleet[c]
  if used[c] or fl then fl=fl or {}; e.delta.fleet[c]=fl; for b=1,bins do fl[b]=used[c] and profKmh((b-0.5)/bins*L)/3.6 or 0 end end
 end
end
local function monza(n)
 local e,f=F.scene('C',n or 6); C.preset('Course','C',e.profiles.C); E.changed(e); F.tick(e,f,0.2)
 f.length=L; for i=1,f.count do F.place(f,i,(i-1)*700+1500,150) end
 -- Course lancée depuis longtemps (au-delà de K.hotspotStartGrace) : point difficile possible.
 e.startedAt=-1000
 F.tick(e,f,1/60)
 return e,f
end
local function capAt(e,f,i,meters)
 F.place(f,i,meters,200); F.tick(e,f,1/60)
 local s=e.states[i]; local cmd=e.commands[i]; cmd.speedLimit=K.unlimitedSpeed; s.dangerCapped=false
 E.dangerCapTest(e,i,s,e.time)
 return s.dangerCapped,cmd.speedLimit
end

-- ---------------------------------------------------------------------------------------------------------------
-- (1a) Course du 28 novembre : trois voitures arrêtées à 272 m dans la ligne droite des stands (« point difficile: 272 m
-- (3 incidents en 300 s au plus) », « zone dangereuse: 272 m, vitesse des IA plafonnee a -4 % ... de 150 m avant a 100 m
-- apres ») : toutes les IA perdaient ensuite ~14 km/h dans cette ligne droite. Les trois arrêts ici sont espacés de 60 s
-- (pas une chaîne). À fond : ni point difficile, ni zone, ni plafond, une ligne ; au freinage de la chicane : comme avant.
tests.LOCK_DANGER_ZONE_NOT_FLAT_OUT_206=function()
 local e,f=monza(); learn(e,f); F.tick(e,f,1/60)
 local t=e.incidents; local now=e.time
 for k=1,3 do Incidents.hotspotNote(t,272/L,L,now+(k-1)*60,k+1) end
 assert(t.hotspotN==0,'flat out: no difficult spot ('..t.hotspotN..')')
 assert(not t.dangerEvents or #t.dangerEvents==0,'flat out: no danger zone event')
 assert(count(e,'zone dangereuse refusee: 272 m, IA a fond a cet endroit (ni virage ni freinage de 150 m avant a 100 m apres), aucun point difficile')==1,'one line')
 assert(count(e,'point difficile: ')==0 and count(e,'zone dangereuse: ')==0,'no arming line')
 assert(Incidents.dangerCut(t,250/L,L,now+120,false)==0,'no cut')
 F.tick(e,f,1/60); assert(e.danger.n==0,'nothing kept for the track')
 local capped,limit=capAt(e,f,2,250); assert(not capped and limit>=K.unlimitedSpeed,'no cap on the straight ('..tostring(limit)..')')
 -- Même endroit, nouvel incident : refusé de nouveau, aucune ligne de plus (une par endroit et par lancement).
 Incidents.hotspotNote(t,285/L,L,now+150,5)
 assert(t.hotspotN==0 and count(e,'zone dangereuse refusee: ')==1,'same spot: one line only')
 -- Au départ, au premier tour, à une relance : jamais gardée là non plus.
 local ep,fp=monza(); learn(ep,fp); F.tick(ep,fp,1/60)
 for i=2,4 do Incidents.hotspotNote(ep.incidents,272/L,L,ep.time,i,true) end
 assert((not ep.incidents.dangerEvents or #ep.incidents.dangerEvents==0) and count(ep,'zone dangereuse gardee: ')==0,'start: not kept on the straight')
 assert(count(ep,'zone dangereuse refusee: 272 m, IA a fond a cet endroit (ni virage ni freinage de 150 m avant a 30 m apres)')==1,'start: one line')
 for i=2,4 do Incidents.hotspotNote(ep.incidents,760/L,L,ep.time,i,true) end
 assert(#ep.incidents.dangerEvents==1 and count(ep,'zone dangereuse gardee: 760 m')==1,'start, chicane braking: kept as before')
 -- Les trois mêmes au freinage de la première chicane (760 m) : armé comme avant, plafond avant lui.
 local e2,f2=monza(); learn(e2,f2); F.tick(e2,f2,1/60)
 local t2=e2.incidents; local now2=e2.time
 for k=1,3 do Incidents.hotspotNote(t2,760/L,L,now2+(k-1)*60,k+1) end
 assert(t2.hotspotN==1 and count(e2,'point difficile: 760 m')==1 and count(e2,'zone dangereuse: 760 m')==1,'braking zone: armed as before')
 assert(count(e2,'zone dangereuse refusee')==0 and #t2.dangerEvents==1,'braking zone: kept for the track as before')
 assert(Incidents.dangerCut(t2,700/L,L,now2+120,false)==DK.dangerPct[1],'braking zone: cut before it')
 -- Témoins armés comme avant : 600 m (ligne droite, mais freinage de la chicane à moins de 2 s après l'étendue),
 -- 1150 m (sortie de la chicane : la voiture remonte de 77 à 220 km/h sur l'étendue), et 272 m avec un endroit encore
 -- inconnu sur l'étendue.
 local function armedAt(meters,hole)
  local ea,fa=monza(); learn(ea,fa)
  if hole then local b=require('src/delta').bin(hole/L,ea.delta.bins); for c=1,K.classMax do if ea.delta.fleet[c] then ea.delta.fleet[c][b]=0 end end; for i=2,fa.count do ea.states[i].pace[b]=0 end end
  F.tick(ea,fa,1/60)
  for k=1,3 do Incidents.hotspotNote(ea.incidents,meters/L,L,ea.time+(k-1)*60,k+1) end
  return ea.incidents.hotspotN==1 and count(ea,'zone dangereuse refusee')==0
 end
 assert(armedAt(600),'600 m, braking under 2 s after the zone: armed as before')
 assert(armedAt(1150),'1150 m, corner exit: armed as before')
 assert(armedAt(272,200),'272 m, pace unknown at 200 m: armed as before')
 -- Relevée au freinage : comme avant.
 for k=1,DK.dangerRaise do Incidents.hotspotNote(t2,760/L,L,now2+130+k,10+k) end
 assert(t2.hotspots[1].level==2 and count(e2,'zone dangereuse relevee: 760 m')==1,'braking zone: raised as before')
 -- Allure encore inconnue : armé à 272 m comme avant ; allure connue ensuite : plus relevé à cet endroit.
 local e3,f3=monza(); local t3=e3.incidents; local now3=e3.time
 for k=1,3 do Incidents.hotspotNote(t3,272/L,L,now3+(k-1)*60,k+1) end
 assert(t3.hotspotN==1 and count(e3,'point difficile: 272 m')==1,'pace unknown: armed as before')
 learn(e3,f3); F.tick(e3,f3,1/60)
 for k=1,DK.dangerRaise do Incidents.hotspotNote(t3,272/L,L,now3+130+k,10+k) end
 assert(t3.hotspots[1].level==1 and count(e3,'zone dangereuse relevee')==0,'flat out now: not raised')
 -- Règle coupée (K.dangerFlatOut=false) : armé comme avant.
 local was=K.dangerFlatOut; K.dangerFlatOut=false
 local ok,err=pcall(function()
  local e4,f4=monza(); learn(e4,f4); F.tick(e4,f4,1/60)
  for k=1,3 do Incidents.hotspotNote(e4.incidents,272/L,L,e4.time+(k-1)*60,k+1) end
  assert(e4.incidents.hotspotN==1,'rule off: armed as before')
 end)
 K.dangerFlatOut=was; assert(ok,err)
end

-- ---------------------------------------------------------------------------------------------------------------
-- (1b) Fichier gardé du circuit (Documents\Assetto Corsa\AdvancedIA\danger\monza__monza_f1_2026.ini après la course) :
-- zone1 à 0,047311 du tour (272 m, vitesse de la flotte 259,1 km/h), et une zone de virage (sortie de la première
-- chicane, 943 m, 72,9 km/h). Allure inconnue (premier tour) : les deux appliquées comme avant ; allure connue : la zone
-- de la ligne droite ignorée (une ligne), celle du virage appliquée ; ni fichier ni zone changés, aucun incident compté.
tests.LOCK_DANGER_KEPT_FLAT_OUT_IGNORED_206=function()
 local e,f=monza()
 Dangerfile.loaded(e.danger,{{spline=0.047311,level=1,count=1,sessions=0,quiet=0,kmh=259.1,date='2026-11-28'},{spline=0.163856,level=1,count=1,sessions=2,quiet=2,kmh=72.9,date='2026-11-14'}},'monza')
 assert(e.danger.n==2,'two kept zones')
 -- 2.0.6 (passe 33, pilote 30 nov., Q5) : dans la fenêtre du départ (horloge de la scène seulement), plafonné comme avant.
 local startedAt=e.startedAt; e.startedAt=e.time-30
 local capped,limit=capAt(e,f,2,250)
 assert(capped and math.abs(limit-259.1*(1-DK.dangerPct[1]))<0.5,'pace unknown: straight zone applied as before ('..tostring(limit)..')')
 capped,limit=capAt(e,f,3,900)
 assert(capped and math.abs(limit-72.9*(1-DK.dangerPct[1]))<0.5,'pace unknown: corner zone applied as before ('..tostring(limit)..')')
 e.startedAt=startedAt
 capped,limit=capAt(e,f,2,250)
 assert(not capped and limit>=K.unlimitedSpeed,'pace unknown, straight zone, after the start window: no cap (owner approval 30 Nov) ('..tostring(limit)..')')
 capped,limit=capAt(e,f,3,900)
 assert(not capped and limit>=K.unlimitedSpeed,'pace unknown, corner zone, after the start window: no cap (owner approval 30 Nov) ('..tostring(limit)..')')
 learn(e,f); F.tick(e,f,0.1)
 local z1,z2=e.danger.zones[1],e.danger.zones[2]
 assert(z1.flat==true and not z2.flat,'straight zone ignored, corner zone kept')
 assert(count(e,'zone dangereuse gardee ignoree: 272 m, IA a fond a cet endroit (ni virage ni freinage de 150 m avant a 30 m apres)')==1,'one line')
 F.tick(e,f,0.5); assert(count(e,'zone dangereuse gardee ignoree: ')==1,'one line per zone and launch')
 capped,limit=capAt(e,f,2,250)
 assert(not capped and limit>=K.unlimitedSpeed,'pace known: straight zone not applied ('..tostring(limit)..')')
 capped=capAt(e,f,2,290); assert(not capped,'pace known: straight zone not applied past it either')
 capped,limit=capAt(e,f,3,900)
 assert(not capped and limit>=K.unlimitedSpeed,'corner zone, after the start window: no cap (owner approval 30 Nov) ('..tostring(limit)..')')
 -- Aucun incident compté dans la zone ignorée : trois arrêts à 272 m (refusés), zone1 inchangée.
 for k=1,3 do Incidents.hotspotNote(e.incidents,272/L,L,e.time+(k-1)*60,k+1) end
 F.tick(e,f,1/60)
 assert(e.danger.n==2 and z1.count==1 and z1.quiet==1 and z1.level==1,'ignored zone: nothing counted')
 -- Fichier : mêmes zones, mêmes valeurs, même format.
 local list=assert(Dangerfile.decode(Dangerfile.encode(e.danger,{track=f.track,layout='',length=L}),f.track,'',L),'decoded')
 assert(#list==2 and math.abs(list[1].spline-0.047311)<1e-6 and list[1].count==1 and list[1].quiet==1 and list[1].sessions==1 and math.abs(list[1].kmh-259.1)<0.05 and list[1].level==1,'zone1 kept as it was')
 assert(math.abs(list[2].spline-0.163856)<1e-6 and list[2].count==1 and list[2].quiet==3 and math.abs(list[2].kmh-72.9)<0.05,'corner zone kept as it was')
 -- Lancement suivant : vieillie d'un lancement comme toute zone calme, jugée de nouveau.
 local e2,f2=monza(); assert(Dangerfile.loaded(e2.danger,list,'monza')==2 and e2.danger.zones[1].quiet==2 and not e2.danger.zones[1].flat,'next launch: aged as before')
 -- Une zone ignorée n'est jamais retrouvée par une zone armée tout près (aucun incident compté).
 local d=Dangerfile.new(); Dangerfile.loaded(d,{{spline=0.5,level=1,count=4,sessions=1,quiet=1,kmh=200,date=''}},'k'); d.zones[1].flat=true
 Dangerfile.armed(d,0.5,L,1,200,''); assert(d.n==2 and d.zones[1].count+d.zones[2].count==5 and (d.zones[1].flat and d.zones[1].count==4 or d.zones[2].flat and d.zones[2].count==4),'ignored zone: not counted')
 assert(Dangerfile.cut(d,0.5-50/L,L,150,30,DK.dangerPct)==DK.dangerPct[1],'the new zone applies')
 d.zones[1].flat=true; d.zones[2].flat=true; assert(Dangerfile.cut(d,0.5-50/L,L,150,30,DK.dangerPct)==0,'ignored zones: no cut')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (1c) Même course : tête-à-queue de Benavides à 176 m (690,6 s), Tsolov arrêté derrière l'épave à 279 m (698,6 s),
-- Mari Boya à 272 m (703,6 s) : une seule chaîne, comptée trois incidents. Ici au freinage de la première chicane (pour
-- que la règle « à fond » n'y soit pour rien) : une voiture arrêtée, deux autres arrêtées 8 et 13 s plus tard, 30 m devant et 25 m derrière elle (hors de la file), à moins
-- de 100 m d'elle pendant qu'elle est toujours arrêtée : un incident, aucun point difficile. Témoin : trois arrêts au
-- même endroit à 25 s d'écart (au-delà de K.hotspotChainTime) : point difficile comme avant.
local function stops(gaps)
 local e,f=monza(6); learn(e,f); F.tick(e,f,1/60)
 local at={760,790,735}
 F.place(f,2,at[1],0,-3); F.tick(e,f,K.obstacleTime+0.5)
 for k=2,3 do F.tick(e,f,gaps[k-1]); F.place(f,k+1,at[k],0,-3) end
 F.tick(e,f,K.obstacleTime+1)
 return e,f
end
tests.LOCK_DANGER_CHAIN_ONE_206=function()
 local e,f=stops({8-K.obstacleTime-0.5,5})
 local t=e.incidents
 assert(count(e,'incident: arret')==3,'three stops ('..count(e,'incident: arret')..')')
 assert(not t.hotspotPause and t.recentN==3,'counted for the difficult spot ('..t.recentN..')')
 assert(t.cars[2].chainId~=nil and t.cars[3].chainId==t.cars[2].chainId and t.cars[4].chainId==t.cars[2].chainId,'one chain')
 assert(t.hotspotN==0 and count(e,'point difficile: ')==0,'one chain: one incident, no difficult spot')
 local e2,f2=stops({25,25})
 assert(count(e2,'incident: arret')==3,'witness: three stops')
 assert(e2.incidents.hotspotN==1 and count(e2,'point difficile: ')==1,'25 s apart: three incidents, difficult spot as before')
 -- Chaîne : incident commencé depuis au plus K.hotspotChainTime s, encore en cours, à moins de K.hotspotMeters m.
 local ti=e.incidents; local c2=ti.cars[2]
 assert(Incidents.chainOfTest(ti,f,5,760/L,e.time)==c2.chainId,'incidents in progress nearby: same chain')
 for j=2,4 do ti.cars[j].since=e.time-K.hotspotChainTime-1 end
 assert(Incidents.chainOfTest(ti,f,5,760/L,e.time)==nil,'incidents older than the chain time: no chain')
 c2.since=e.time-1; assert(Incidents.chainOfTest(ti,f,5,760/L,e.time)==c2.chainId,'fresh incident nearby: same chain')
 assert(Incidents.chainOfTest(ti,f,5,(760+150)/L,e.time)==nil,'150 m away: no chain')
 for j=2,4 do ti.cars[j].incident=false end
 assert(Incidents.chainOfTest(ti,f,5,760/L,e.time)==nil,'ended incident: no chain from it')
end
return tests
