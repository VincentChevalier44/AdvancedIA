-- 2.0.6 (passe 26, course du pilote du 29 novembre, décision du pilote du 29 novembre) : zone gardée sur une ligne
-- droite prise à fond enfin ignorée : aucune IA n'apprend son allure sous le plafond, l'étendue plafonnée restait
-- inconnue et la zone n'était jamais jugée « à fond ». Allure APPRISE EN ROULANT ici (rien n'est écrit dans l'allure).
-- Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local Incidents=require('src/incidents')
local Dangerfile=require('src/dangerfile')
local Delta=require('src/delta')
local K=C.K
local DK=Incidents.DK
local tests={}
tests.K_206K=function()
 assert(K.dangerKeptHoles==true and K.dangerFlatOut==true,'pass 26 constants')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Circuit et allure du champ de la course du 28 novembre (comme tests/review206i.lua) : 5755 m, une valeur tous les 30 m.
local L=5755
local PROF={242,246,249,252,255,257,260,262,264,266,268,270,272,274,274,276,278,278,279,280,282,283,284,286,286,283,256,224,190,149,105,72,73,77,109,134,151,165,177,186,193,201,209,215,220,225,230,234,238,241,245,248,251,254,256,258,260,262,264,266,268,269,270,272,274,275,272,241,207,171,129,96,104,100,124,143,158,171,182,191,198,206,195,169,161,163,164,167,177,186,193,200,207,208,170,147,150,157,169,178,188,197,205,212,218,223,228,233,237,241,245,249,251,253,256,259,262,264,267,269,270,272,273,275,276,277,278,264,232,200,164,137,143,157,166,171,179,185,188,195,202,209,214,219,224,229,234,238,242,246,250,253,255,258,260,263,265,267,269,270,272,274,275,277,278,279,281,275,242,209,186,164,157,159,165,174,182,190,197,203,209,214,212,217,219,224,228,228,227,231,235,239}
local function profKmh(m) m=m%L; local x=m/30; local k=math.floor(x); local a=PROF[k%#PROF+1]; local b=PROF[(k+1)%#PROF+1]; return a+(b-a)*(x-k) end
local function monza()
 local e,f=F.scene('C',6); C.preset('Course','C',e.profiles.C); E.changed(e); F.tick(e,f,0.2)
 f.length=L; for i=1,f.count do F.place(f,i,(i-1)*700+1500,150) end
 e.startedAt=-1000
 F.tick(e,f,1/60)
 return e,f
end
-- Roulage : chaque IA suit l'allure du champ, jamais au-dessus de la vitesse permise par l'application ; le directeur
-- apprend l'allure lui-même. Rend quand la zone watch est ignorée (stop) ou après laps tours ; mesure, après ce moment,
-- la vitesse de la voiture 2 entre 200 et 270 m (minimum) et entre 860 et 910 m, avant la zone de virage (maximum).
local function drive(e,f,z,laps,watch,stop)
 for i=2,f.count do z[i]=z[i] or (i-1)*700+1500 end
 local steps=math.floor(laps*L/70*60); local minAfter,maxCorner=math.huge,0
 for _=1,steps do
  for i=2,f.count do
   local v=profKmh(z[i]); local lim=e.commands[i].speedLimit or K.unlimitedSpeed
   if e.commands[i].active and lim<v then v=lim end
   z[i]=z[i]+v/3.6/60; F.place(f,i,z[i],v)
   if i==2 and watch and watch.flat then local m=z[i]%L; if m>200 and m<270 then minAfter=math.min(minAfter,v) elseif m>860 and m<910 then maxCorner=math.max(maxCorner,v) end end
  end
  F.tick(e,f,1/60)
  if stop and watch and watch.flat then return true,minAfter,maxCorner end
 end
 return watch~=nil and watch.flat==true,minAfter,maxCorner
end
-- Sonde du plafond à un endroit : la voiture y est posée une image à l'allure du champ sans rien y apprendre (sinon la
-- sonde écrirait l'allure de l'endroit).
local function capAt(e,f,i,meters)
 e.states[i].dangerCapped=true; F.place(f,i,meters,profKmh(meters)); F.tick(e,f,1/60)
 local s=e.states[i]; local cmd=e.commands[i]; cmd.speedLimit=K.unlimitedSpeed; s.dangerCapped=false
 E.dangerCapTest(e,i,s,e.time)
 return s.dangerCapped,cmd.speedLimit
end
local KEPT={spline=0.047311,level=1,count=1,sessions=0,quiet=0,kmh=259.1,date='2026-11-28'}
local CORNER={spline=0.163856,level=1,count=1,sessions=2,quiet=2,kmh=72.9,date='2026-11-14'}
local function copy(z) local o={}; for k,v in pairs(z) do o[k]=v end return o end
local function zeroBins(e,from,to)
 local n=0; local bins=e.delta.bins
 for c=1,K.classMax do local fl=e.delta.fleet[c]; if fl then for b=1,bins do local m=(b-0.5)/bins*L; if m>=from and m<=to and (fl[b] or 0)>0 then n=n+1 end end end end
 return n
end

-- ---------------------------------------------------------------------------------------------------------------
-- Course du 29 novembre (fichier de la veille : zone à 0,047311, 272 m, 259,1 km/h ; et la zone de virage à 943 m) :
-- la zone de la ligne droite appliquée à chaque tour (248,7 km/h de 200 à 270 m), jamais ignorée. Allure apprise en
-- roulant : ignorée en moins de 3 tours alors que le plafond empêche toujours d'apprendre l'étendue, une ligne, plus de
-- plafond à 250 m ; zone de virage appliquée ; une nouvelle chaîne près de la zone gardée encore jugée : refusée, rien
-- compté dans la zone. Puis la règle elle-même, sur une allure de flotte écrite (pas l'allure d'une IA).
tests.LOCK_DANGER_KEPT_FLAT_OUT_LEARNT_206=function()
 local e,f=monza()
 Dangerfile.loaded(e.danger,{copy(KEPT),copy(CORNER)},'monza')
 local z1,z2=e.danger.zones[1],e.danger.zones[2]
 local z={}
 local flat=drive(e,f,z,3,z1,true)
 assert(flat,'straight zone ignored within 3 laps of driving')
 assert(zeroBins(e,140,250)==0,'still never learnt under the cap when ignored (the rule, not learning, ignored it)')
 assert(count(e,'zone dangereuse gardee ignoree: 272 m, IA a fond a cet endroit (ni virage ni freinage de 150 m avant a 30 m apres)')==1,'one line')
 assert(not z2.flat,'corner zone still applied')
 -- Nouvelle chaîne à 272 m pendant que la zone gardée est encore jugée (étendue toujours inconnue) : refusée, ni point
 -- difficile ni zone comptée (avant : armée, la zone gardée relevée au niveau 2).
 z1.flat=nil
 local t=e.incidents
 for k=1,3 do Incidents.hotspotNote(t,272/L,L,e.time+(k-1)*60,k+1) end
 assert(t.hotspotN==0 and (not t.dangerEvents or #t.dangerEvents==0),'new chain near the kept zone: refused')
 assert(count(e,'zone dangereuse refusee: 272 m')==1,'refused: one line')
 z1.flat=true
 F.tick(e,f,1/60)
 assert(e.danger.n==2 and z1.count==1 and z1.level==1 and z1.quiet==1,'nothing counted into the kept zone')
 -- Le reste des 3 tours : plus de plafond sur la ligne droite, la zone de virage appliquée.
 local _,minAfter,maxCorner=drive(e,f,z,2,z1,false)
 assert(minAfter<math.huge and minAfter>=profKmh(200)-0.5,'no cap from 200 to 270 m once ignored ('..tostring(minAfter)..')')
 assert(maxCorner>CORNER.kmh*(1-DK.dangerPct[1])+0.5,'corner zone while driving, after the start window: no cap (owner approval 30 Nov) ('..tostring(maxCorner)..')')
 assert(count(e,'zone dangereuse gardee ignoree: ')==1,'one line per zone and launch')
 local capped,limit=capAt(e,f,2,250); assert(not capped and limit>=K.unlimitedSpeed,'no cap at 250 m ('..tostring(limit)..')')
 capped,limit=capAt(e,f,3,900); assert(not capped and limit>=K.unlimitedSpeed,'corner zone, after the start window: no cap (owner approval 30 Nov) ('..tostring(limit)..')')
 assert(not z2.flat,'corner zone never ignored')
 -- La règle (une classe, allure de la flotte écrite, 70 m/s partout) : zone à 1000 m, son étendue plafonnée (150 m avant à
 -- 30 m après, endroits hb à he) inconnue.
 local bins=400
 local hb,he=Delta.bin((1000-DK.dangerBefore)/L,bins),Delta.bin((1000+K.dangerKeptAfter)/L,bins)
 local function fleet(fn) local fl={}; for b=1,bins do fl[b]=(b>=hb and b<=he) and 0 or fn(b) end return fl end
 local plain=function() return 70 end
 local function judge(fl,kmh,classes,second)
  local zones={n=1,zones={{spline=1000/L,kmh=kmh}}}
  local fls={fl}; if classes==2 then fls={fl,second} end
  return Incidents.flatOut(fls,classes or 1,bins,1000/L,L,DK.dangerBefore,K.dangerKeptAfter,zones)
 end
 assert(Incidents.flatOut({fleet(plain)},1,bins,1000/L,L,DK.dangerBefore,K.dangerKeptAfter,nil)==false,'no kept zones: unknown stretch is a gap, as before')
 assert(judge(fleet(plain),252)==true,'unknown capped stretch, kept speed at the point: flat out')
 assert(judge(fleet(plain),0)==false,'no kept speed at the point: applied as before')
 assert(judge(fleet(plain),150)==false,'kept speed under 0.9 x the pace before: a corner, applied')
 assert(judge(fleet(function(b) if b==he+5 then return 0 end return 70 end),252)==false,'unknown place outside the stretch within 2 s: applied')
 assert(judge(fleet(function(b) if b>he and b<=he+3 then return 50 end return 70 end),252)==false,'braking just after the stretch: applied')
 assert(judge(fleet(function(b) if b>=he+6 and b<=he+9 then return 50 end return 70 end),252)==false,'braking 90 to 130 m after the stretch (horizon from the kept speed): applied')
 assert(judge(fleet(function(b) if b<hb then return 40 end return 60+(b-he)*0.5 end),45*3.6)==false,'corner exit (slow before, fast after): applied')
 -- Étendue entièrement apprise (plus lent avant, plus rapide après) : jugée comme avant (règle de la passe 25, à fond).
 local learnt={}; for b=1,bins do learnt[b]=b<hb and 40 or b<=he and 70 or 100 end
 assert(Incidents.flatOut({learnt},1,bins,1000/L,L,DK.dangerBefore,K.dangerKeptAfter,nil)==true and judge(learnt,252)==true,'fully learnt stretch: judged as before')
 assert(judge(fleet(plain),252,2,fleet(plain))==true,'two classes: the second (no kept speed) not judged, the first decides')
 assert(judge(fleet(function() return 0 end),252,2,fleet(plain))==false,'two classes, the first knows nothing: applied')
 local was=K.dangerKeptHoles; K.dangerKeptHoles=false
 local ok,res=pcall(judge,fleet(plain),252)
 K.dangerKeptHoles=was; assert(ok and res==false,'K.dangerKeptHoles=false: as before')
end

-- ---------------------------------------------------------------------------------------------------------------
-- Même circuit : chaîne au départ (trois voitures à 272 m dans la ligne droite des stands, allure encore inconnue) et
-- témoin de virage (trois à 943 m) : gardées comme avant (zone sans allure gardée). Même lancement : ignorée une fois
-- l'allure autour apprise (une zone née sans allure gardée ne plafonne que là où une allure est connue). Lancement
-- suivant (fichier relu : allure gardée, la zone plafonne dès le départ et l'étendue n'est plus jamais apprise) :
-- ignorée en moins de 3 tours (avant : appliquée à chaque tour), une ligne, plus de plafond à 250 m ; virage appliqué.
tests.LOCK_DANGER_LAP1_FLAT_OUT_NOT_KEPT_206=function()
 local e,f=monza(); local t=e.incidents
 for i=2,4 do Incidents.hotspotNote(t,272/L,L,e.time,i,true) end
 for i=2,4 do Incidents.hotspotNote(t,943/L,L,e.time,i,true) end
 assert(count(e,'zone dangereuse gardee: 272 m (3 incidents au depart, au premier tour ou a la relance)')==1 and count(e,'zone dangereuse gardee: 943 m')==1,'start chain: kept as before')
 assert(count(e,'zone dangereuse refusee')==0,'pace unknown: not refused')
 F.tick(e,f,1/60)
 assert(e.danger.n==2 and (e.danger.zones[1].kmh or 0)==0 and (e.danger.zones[2].kmh or 0)==0,'two kept zones, no speed kept yet')
 local z={}
 assert(drive(e,f,z,3,e.danger.zones[1],false),'same launch: ignored once the pace around is known')
 assert(not e.danger.zones[2].flat and count(e,'zone dangereuse gardee ignoree: ')==1,'same launch: one line, corner kept')
 local list=assert(Dangerfile.decode(Dangerfile.encode(e.danger,{track=f.track,layout='',length=L}),f.track,'',L),'decoded')
 assert(#list==2 and list[1].kmh>200 and list[2].kmh>0 and list[2].kmh<100,'file: speeds kept at both zones')
 -- Lancement suivant.
 local e2,f2=monza(); assert(Dangerfile.loaded(e2.danger,list,'monza')==2,'next launch: two zones')
 local y1,y2=e2.danger.zones[1],e2.danger.zones[2]
 -- 2.0.6 (passe 33, pilote 30 nov., Q5) : dans la fenêtre du départ (horloge de la scène seulement), plafonné comme avant.
 local startedAt=e2.startedAt; e2.startedAt=e2.time-30
 local capped,limit=capAt(e2,f2,2,250); assert(capped and limit<K.unlimitedSpeed,'next launch, pace unknown: applied as before ('..tostring(limit)..')')
 e2.startedAt=startedAt
 capped,limit=capAt(e2,f2,2,250); assert(not capped and limit>=K.unlimitedSpeed,'next launch, pace unknown, after the start window: no cap (owner approval 30 Nov) ('..tostring(limit)..')')
 local flat,minAfter,maxCorner=drive(e2,f2,{},3,y1,false)
 assert(flat,'next launch: ignored within 3 laps of driving')
 assert(count(e2,'zone dangereuse gardee ignoree: 272 m')==1 and count(e2,'zone dangereuse gardee ignoree: ')==1,'next launch: one line')
 assert(minAfter<math.huge and minAfter>=profKmh(200)-0.5,'next launch: no cap from 200 to 270 m once ignored ('..tostring(minAfter)..')')
 assert(maxCorner>y2.kmh*(1-DK.dangerPct[1])+0.5,'next launch: corner zone while driving, after the start window: no cap (owner approval 30 Nov) ('..tostring(maxCorner)..')')
 capped,limit=capAt(e2,f2,2,250); assert(not capped and limit>=K.unlimitedSpeed,'next launch: no cap at 250 m ('..tostring(limit)..')')
 capped,limit=capAt(e2,f2,3,900); assert(not capped and limit>=K.unlimitedSpeed,'next launch: corner zone, after the start window: no cap (owner approval 30 Nov) ('..tostring(limit)..')')
 assert(not y2.flat,'corner zone never ignored')
end
return tests
