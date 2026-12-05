-- 2.0.7-test4 (trois courses du pilote du 3 décembre 2026, journaux et replays ; décision du pilote du 3 décembre :
-- « tout dans la 2.0.7 ») : décalage tenu en mètres aux marches de la largeur annoncée, moment des attaques, IA qui
-- ralentit d'un coup, place du récapitulatif sans la voiture de sécurité. Chargé par tests/extended.lua. Noms LOCK_*_207
-- (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local S=require('src/snapshot')
local K=require('src/config').K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Drapeau du réglage K[key] posé à value pendant fn, rendu ensuite même en cas d'échec.
local function with(key,value,fn) local saved=K[key]; K[key]=value; local ok,err=pcall(fn); K[key]=saved; assert(ok,err) end

-- Largeurs réelles de la course du 3 décembre (fast_lane.ai du circuit, données annexes, gauche et droite en m) :
-- tour de 5457,1 m ; à 5362 m le côté droit saute de 6,9 à 22,9 m (entrée des stands comprise), puis reste au-dessus
-- de 13 m le long de la ligne droite.
local TRACK=5457.1
local REAL={{5300,11.13,4.77},{5304,10.95,4.95},{5308,10.82,5.08},{5312,10.64,5.26},{5316,10.46,5.39},{5320,10.33,5.57},
 {5324,10.15,5.70},{5328,10.02,5.88},{5332,9.84,6.01},{5336,9.72,6.18},{5340,9.58,6.32},{5344,9.42,6.48},{5348,9.29,6.66},
 {5352,9.13,6.78},{5356,8.99,6.91},{5360,8.87,16.31},{5364,8.75,22.85},{5368,8.58,22.83},{5372,8.46,22.80},{5376,8.34,22.73},
 {5380,8.21,22.66},{5384,8.10,22.60},{5388,8.03,22.55},{5392,7.91,22.46},{5396,7.79,22.40},{5400,7.72,22.32},{5404,7.60,22.25},
 {5408,7.50,20.40},{5412,7.41,15.50},{5416,7.33,15.43},{5420,7.20,15.34},{5424,7.11,15.26},{5428,7.02,14.66},{5432,6.90,14.03},
 {5436,6.80,13.40},{5440,6.71,13.54},{5444,6.63,13.62},{5448,6.52,13.74},{5452,6.40,13.86},{5456,6.30,13.98},
 {5457.1+0,6.23,14.05},{5457.1+8,6.01,14.28},{5457.1+16,5.78,14.52},{5457.1+24,5.56,14.69},{5457.1+32,5.40,14.85},
 {5457.1+48,5.09,15.16},{5457.1+64,4.75,15.51},{5457.1+80,4.44,15.86},{5457.1+120,3.70,16.57},{5457.1+160,3.05,17.20},
 {5457.1+200,2.45,17.75},{5457.1+240,1.94,18.26},{5457.1+280,1.70,18.45},{5457.1+400,1.80,18.20},{5457.1+5300,11.13,4.77}}
local function realSides(v)
 local x=(v%1)*TRACK; if x<5300 then x=x+TRACK end
 for k=1,#REAL-1 do
  local p,q=REAL[k],REAL[k+1]
  if x>=p[1] and x<=q[1] then local f=(x-p[1])/(q[1]-p[1]); return {x=p[2]+(q[2]-p[2])*f,y=p[3]+(q[3]-p[3])*f} end
 end
 return {x=REAL[1][2],y=REAL[1][3]}
end
local function filled(fn,length)
 ac.getTrackAISplineSides=fn; S.WIDTHS.reads=0
 local frames=math.ceil(math.floor(length+0.5)/K.sideFillPerFrame)
 S.sideFillTest(length,frames-1)
 assert(not S.WIDTHS.eff,'bounds only once the table is full')
 S.sideFillTest(length,1)
 assert(S.WIDTHS.eff and S.WIDTHS.reads==S.WIDTHS.bins,'table filled in the background, one read per point ('..S.WIDTHS.reads..'/'..S.WIDTHS.bins..')')
end
-- Mètres vers la droite d'un décalage écrit de part share pour une voiture à x m (vitesse v m/s), ici et au point qu'elle
-- vise devant (largeur annoncée), et largeurs bornées aux deux endroits.
local function metres(x,v,share)
 local _,rs,_,r,_,rr=S.sideScalesTest(x/TRACK,v,TRACK)
 local d=v*K.sideNearTime; local _,_,_,rn,_,rrn=S.sideScalesTest(((x+d)/TRACK)%1,0,TRACK)
 return share*rs*rr,share*rs*rrn,r,rn,rs
end

tests.LOCK_SIDE_STEP_METRES_207=function()
 local sides=ac.getTrackAISplineSides
 local ok,err=pcall(function()
  filled(realSides,TRACK)
  -- Avant la marche : rien de changé. Après : côté droit borné à la largeur d'avant (6,9 m), qui regagne K.sideGrow m par
  -- m, jusqu'à rejoindre l'annoncée ; côté gauche jamais touché.
  local l,r=S.sidesAtTest(5350/TRACK,TRACK); local rl,rr=realSides(5350/TRACK).x,realSides(5350/TRACK).y
  assert(math.abs(r-rr)<0.01 and math.abs(l-rl)<0.01,'before the step: announced widths')
  l,r=S.sidesAtTest(5370/TRACK,TRACK)
  assert(r<6.91+K.sideGrow*(5370-5354)+0.2 and math.abs(l-realSides(5370/TRACK).x)<0.01,'after the step: right side held near 6.9 m ('..string.format('%.2f',r)..'), left untouched')
  local _,far=S.sidesAtTest(5450/TRACK,TRACK); assert(math.abs(far-realSides(5450/TRACK).y)<0.01,'announced width rejoined further on')
  -- La course : IA en attaque décalée de 0,53 vers la droite à 230 km/h. Avant : 0,53 de 22,9 m, soit 12 m (au muret).
  -- Désormais, ici comme au point visé devant, jamais plus que 0,53 de la largeur bornée, et au plus les 3,7 m d'avant
  -- la marche plus ce que la largeur bornée a regagné.
  local function held(y) return 0.53*(6.91+K.sideGrow*math.max(0,y-5354))+0.05 end
  local worst,over=0,-math.huge
  for x=5330,5440 do
   local here,ahead,r1,rn=metres(x,230/3.6,0.53)
   assert(here<=0.53*r1+1e-6 and ahead<=0.53*rn+1e-6,'never beyond the held width at '..x..' m')
   if x>=5330 and x<=5380 then worst=math.max(worst,here); over=math.max(over,here-held(x),ahead-held(x+230/3.6*K.sideNearTime)) end
  end
  assert(over<=0 and worst<5,'step crossed at 230 km/h: at most '..string.format('%.2f',worst)..' m to the right ('..string.format('%.2f',over)..' m over)')
  local _,_,_,_,before=metres(5300,230/3.6,0.53); assert(before==1,'far from the step: offset written as wanted')
  -- À l'arrêt (grille) : seulement la largeur ici (jamais tirée vers l'intérieur par une marche juste devant).
  local _,still=S.sideScalesTest(5355/TRACK,0,TRACK); assert(still==1,'standing still before the step: unchanged')
  -- Témoin, réglage coupé (comme la 2.0.7-test3) : largeur annoncée, 12 m à droite après la marche.
  with('sideCap',false,function()
   local _,r2=S.sidesAtTest(5370/TRACK,TRACK); local here=metres(5370,230/3.6,0.53)
   assert(math.abs(r2-22.8)<0.05 and math.abs(here-0.53*22.8)<0.05,'flag off: 12 m to the right as in the race ('..string.format('%.1f',here)..')')
  end)
  -- Circuit sans marche (largeurs qui varient doucement) : rien de changé nulle part.
  local length=5123.4
  filled(function(v) return {x=4+2*math.sin(v*2*math.pi*7),y=5+1.5*math.cos(v*2*math.pi*3)} end,length)
  local diff=0; for b=1,S.WIDTHS.bins do diff=math.max(diff,math.abs(S.WIDTHS.EL[b]-S.WIDTHS.L[b]),math.abs(S.WIDTHS.ER[b]-S.WIDTHS.R[b])) end
  assert(diff==0,'no step: announced widths everywhere ('..diff..')')
  -- Pointe de largeur qui retombe aussitôt (moins de K.sideStepHold m) : pas une marche, rien de changé.
  filled(function(v) local x=v*length; return {x=5,y=(x>=2000 and x<2003) and 12 or 5} end,length)
  local spike=0; for b=1,S.WIDTHS.bins do spike=math.max(spike,math.abs(S.WIDTHS.ER[b]-S.WIDTHS.R[b])) end
  assert(spike==0,'short spike: not a step ('..spike..')')
  -- Point illisible : aucune borne (largeurs annoncées, comme avant).
  ac.getTrackAISplineSides=function(v) if v>0.5 then error('no data') end return {x=6,y=6} end
  S.sideFillTest(length,40); assert(S.WIDTHS.bad and not S.WIDTHS.eff,'unreadable point: no bounds')
 end)
 ac.getTrackAISplineSides=sides; assert(ok,err)
 -- Écriture (src/applier.lua) : part voulue ramenée à la part gardée du côté visé (écrit positif : droite), dans les deux
 -- sens latéraux ; réglage coupé : part voulue écrite telle quelle.
 local host=require('tests/host').create(true)
 local A=require('src/applier')
 local function written(sign,offset,flag)
  local out
  with('sideCap',flag,function()
   local e,f=F.scene('C'); local a=A.new(); assert(A.access(a))
   for _,cmd in ipairs(e.commands) do cmd.active=false end
   e.g.offsetSign=sign; f.cars[2].rightScale=0.3; f.cars[2].leftScale=0.6
   local cmd=e.commands[2]; cmd.active=true; cmd.offset=offset; cmd.levelOwned=true; cmd.aggressionOwned=false; cmd.cautionOwned=false; cmd.level=0.9; cmd.speedLimit=K.unlimitedSpeed
   A.apply(a,f,e.commands,e.g,1); out=host.offsets[1]
  end)
  return out
 end
 assert(math.abs(written(1,0.53,true)-0.159)<1e-6,'right side: 0.53 x 0.3')
 assert(math.abs(written(-1,-0.53,true)-0.159)<1e-6,'other lateral sign, same right side: 0.53 x 0.3')
 assert(math.abs(written(1,-0.5,true)+0.3)<1e-6,'left side: -0.5 x 0.6')
 assert(math.abs(written(1,0.53,false)-0.53)<1e-6,'flag off: written as wanted')
end

-- Moment des attaques (deux courses du 3 décembre, replays : attaques sur rapprochement lancées quand la cible freinait
-- déjà, à 25-30 m, l'attaquant freinant dans les 3 s ; simulation sur les trois replays de la règle retenue : départs
-- 21-25 m derrière, 5-6 s avant le freinage, aucune cible au freinage).
local passStates={OVT_ARM=true,OVT_IN=true,OVT_HOLD=true,OVT_OUT=true}
local function duel(kmh,gap)
 local e,f=F.scene('C',4); local p=e.profiles.C
 p.personalLineJitter=0; p.flashObliviousPct=0; p.pressureEnabled=false; p.yieldEnabled=false; p.redFlagEnabled=false
 E.changed(e); e.startedAt=-1000
 F.place(f,1,14000,kmh); F.place(f,2,16000,kmh); F.place(f,3,20000,kmh); F.place(f,4,20000+gap,kmh)
 F.tick(e,f,6,true)
 assert(not passStates[e.states[3].state],'scene: no attack at the same speed')
 return e,f
end
-- Voiture 3 plus rapide de dv km/h ; renvoie l'instant (s) et l'écart (m) du départ de son attaque, nil sans départ.
local function start(e,f,dv,seconds,each)
 local a=f.cars[3]; a.kmh=a.kmh+dv; a.speed=a.kmh/3.6
 for k=1,math.floor(seconds*60) do
  if each then each(e,f) end
  F.tick(e,f,1/60,true)
  if passStates[e.states[3].state] then return k/60,f.cars[4].z-f.cars[3].z end
 end
end
tests.LOCK_RACE_TIME_START_207=function()
 -- Même allure, 45 m derrière : ni attaque ni tentative refusée (aucun gain en temps).
 do
  local e0,f0=duel(215,45); start(e0,f0,0,4)
  local tried=0; for k,v in pairs(e0.stats) do if k:sub(1,3)=='ref' then tried=tried+v end end
  assert(not passStates[e0.states[3].state] and tried==0,'same pace: no start attempt ('..tried..' refused)')
 end
 -- Un peu plus rapide (+8 km/h) : départ sur le gain en temps, loin derrière, en quelques secondes. Témoin, réglage coupé
 -- (2.0.7-test3) : départ seulement à 6 s du contact, bien plus tard et bien plus près.
 local e,f=duel(215,45); local t,gap=start(e,f,8,10)
 assert(t and t<=5 and gap>=30,'time gain alone: attack started early and far ('..tostring(t)..' s, '..tostring(gap)..' m)')
 with('raceTimeStart',false,function()
  local e2,f2=duel(215,45); local t2=start(e2,f2,8,10)
  assert(t2==nil,'flag off: no start within 10 s ('..tostring(t2)..')')
 end)
 -- Cible qui freine : aucun départ sur rapprochement, compté au résumé. Témoin, réglage coupé : départ aussitôt.
 local brake=function(_,ff) ff.cars[4].brake=1 end
 local e3,f3=duel(215,45); local t3=start(e3,f3,25,4,brake)
 assert(t3==nil and (e3.stats.refTargetBrake or 0)>=1,'target braking: no start ('..tostring(t3)..')')
 with('raceTimeStart',false,function()
  local e4,f4=duel(215,45); local t4=start(e4,f4,25,4,brake)
  assert(t4 and t4<1.5,'flag off: started on the braking target ('..tostring(t4)..')')
 end)
 -- Point de freinage appris à moins de K.raceStartLead s devant l'attaquant : ligne droite trop courte. Plus loin : départ.
 local function point(metres) return function(ee,ff) local fl=ee.fl; fl.count=1; fl.points[1]=(ff.cars[3].spline+metres/ff.length)%1; fl.quiet[1]=false end end
 local e5,f5=duel(215,45); local t5=start(e5,f5,25,3,point(100))
 assert(t5==nil and (e5.stats.refShort or 0)>=1,'braking point 100 m ahead at 240 km/h: no start ('..tostring(t5)..')')
 local e6,f6=duel(215,45); local t6=start(e6,f6,25,3,point(600))
 assert(t6 and t6<1.5,'braking point 600 m ahead: started ('..tostring(t6)..')')
 -- Hors course (essais) : rien de changé (pas de départ sur le gain en temps).
 local e7,f7=F.scene('P',4); local p=e7.profiles.P
 p.personalLineJitter=0; p.flashObliviousPct=0; p.pressureEnabled=false; p.yieldEnabled=false
 E.changed(e7); e7.startedAt=-1000
 F.place(f7,1,14000,215); F.place(f7,2,16000,215); F.place(f7,3,20000,215); F.place(f7,4,20045,215); F.tick(e7,f7,6,true)
 assert(e7.states[3].closeTime==nil,'practice: no time gain tracked')
end

-- Course du 3 décembre, replay : moteur cassé en pleine ligne droite, roue libre de 233 à 24 km/h ; percutée à 563,3 s ;
-- l'app ne l'a prise en charge qu'à son tête-à-queue (566,4 s). Vitesse réelle tous les dixièmes de 557,0 à 563,2 s.
local TRACE={231,233,235,233,229,226,223,222,218,208,202,197,192,188,184,179,172,166,160,154,150,145,139,134,129,124,119,114,110,
 106,100,95,91,86,81,77,72,68,64,60,56,52,49,46,43,41,40,39,38,37,36,34,33,32,31,31,30,29,29,28,27,26,24}
-- Allure apprise de chaque IA (m/s) partout, rythme relatif habituel connu (tests/ai141.lua).
local function learned(e,first,last,speed)
 for i=first,last do local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=speed end; s.longRatio=1; s.longRatioTime=K.longRatioMin end
end
-- Voiture 3 sur la trace (kmh(t), temps de la trace), voiture 4 loin devant, 1 et 2 loin derrière ; renvoie l'instant
-- (temps de la trace) où elle devient un obstacle, nil sinon.
local function drop(kmhAt,t0,t1,each,full)
 local e,f=F.scene('C',4); local p=e.profiles.C
 p.personalLineJitter=0; p.pressureEnabled=false; p.redFlagEnabled=false; p.yieldEnabled=false
 E.changed(e); e.startedAt=-1000
 F.place(f,1,1000,250); F.place(f,2,2000,250); F.place(f,3,5000,250); F.place(f,4,9000,250)
 F.tick(e,f,1/60); learned(e,1,4,250/3.6); F.tick(e,f,12,true)
 local z,z4=f.cars[3].z,f.cars[4].z
 local first
 for k=0,math.floor((t1-t0)*60) do
  local t=t0+k/60; local v=kmhAt(t)
  z=z+v/3.6/60; z4=z4+250/3.6/60
  F.place(f,3,z,v); F.place(f,4,z4,250); F.place(f,1,f.cars[1].z+250/3.6/60,250); F.place(f,2,f.cars[2].z+250/3.6/60,250)
  if each then each(e,f) end
  F.tick(e,f,1/60)
  if e.states[3].abnormal and not first then first=t; if not full then return t,e end end
 end
 return first,e
end
local function real(t) local x=(t-557)*10; local i=math.max(1,math.min(#TRACE-1,math.floor(x)+1)); local f=math.max(0,math.min(1,x-(i-1))); return TRACE[i]+(TRACE[i+1]-TRACE[i])*f end
tests.LOCK_SUDDEN_DROP_207=function()
 -- Trace réelle : obstacle avant 561 s (plus de 2 s avant le contact), une ligne au journal.
 local t,e=drop(real,557,563.2,nil,true)
 assert(t and t<561,'engine dead on the straight: obstacle before 561 s ('..tostring(t)..')')
 assert(count(e,'IA qui ralentit d un coup: Driver_3')==1 and e.stats.dropFast==1,'one log line over the whole trace')
 -- Témoin, réglage coupé (2.0.7-test3) : rien avant le contact.
 with('dropFast',false,function() local t2=drop(real,557,563.2); assert(t2==nil,'flag off: nothing before the contact ('..tostring(t2)..')') end)
 -- Même trace en freinant (freinage d'un virage, d'une IA appelée aux stands par AC...) : rien de plus que d'habitude.
 local t3=drop(real,557,563.2,function(_,f) f.cars[3].brake=1 end); assert(t3==nil,'braking: nothing new ('..tostring(t3)..')')
 -- Levée de pied avant un freinage (de 250 à 140 km/h sans freiner) : jamais un obstacle.
 local t4=drop(function(t) return math.max(140,250-36*(t-557)) end,557,563.2); assert(t4==nil,'lift before braking: never an obstacle')
 -- Voiture lente régulière (100 km/h, sans décélérer) : comme avant, obstacle seulement après K.slowObstacleTime s.
 local t6=drop(function() return 100 end,557,557+K.slowObstacleTime+1.5)
 assert(t6 and t6>=557+K.slowObstacleTime-0.5,'steady slow car: obstacle after the usual time only ('..tostring(t6)..')')
 -- Arrêt aux stands demandé par l'app (règles, météo) : jamais un obstacle de plus.
 local t5=drop(real,557,563.2,function(ee) ee.commands[3].rulePit=true end); assert(t5==nil,'called to the pits: nothing new ('..tostring(t5)..')')
end

-- Récapitulatif de course (course du 3 décembre : « Arrivée P23 sur 22 », dernier derrière la voiture de sécurité classée
-- devant lui) : place sans la voiture de sécurité classée devant le joueur.
tests.LOCK_RECAP_NO_SAFETY_CAR_207=function()
 local function finish(scAhead,flag)
  local out
  local run=flag==nil and function(fn) fn() end or function(fn) with('recapNoSafetyCar',flag,fn) end
  run(function()
   local e,f=F.scene('C',4); e.g.safetyCarModel=f.cars[3].id; e.g.safetyCarPicked=true
   f.started=false; F.place(f,1,0,150); F.place(f,2,20,140); F.place(f,3,2000,150); F.place(f,4,40,150)
   local me=f.cars[1]; me.position=4; me.lap=2; f.cars[3].position=scAhead and 1 or 4; if not scAhead then me.position=3 end
   F.tick(e,f,0.3); f.started=true; F.tick(e,f,0.3)
   me.lap=10; me.finished=true; F.tick(e,f,0.3)
   assert(f.cars[3].safetyCar and e.hud.finished,'scene: safety car known, race finished')
   out={final=e.hud.final,grid=e.hud.grid,cars=e.hud.cars}
  end)
  return out
 end
 local r=finish(true); assert(r.final==3 and r.grid==3 and r.cars==3,'last of 3 cars: P3 of 3 ('..r.final..'/'..r.cars..', grid '..r.grid..')')
 local r2=finish(false,true); assert(r2.final==3 and r2.grid==3,'safety car behind: place unchanged ('..r2.final..')')
 local r3=finish(true,false); assert(r3.final==4 and r3.cars==3,'flag off: P4 of 3 as in the race')
end

return tests
