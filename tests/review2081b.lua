-- 2.0.8.1 b (course du pilote du 8 décembre à Silverstone, 33 IA, journal et replay ; décision du pilote du même jour par
-- questionnaire, A, B et C) : évitement en plein freinage sans coupure du niveau devant un obstacle qui roule (A), voiture
-- hors piste qui revient lentement en coupant la file évitée (B), radar avant derrière une voiture qui freine bien avant
-- le point de freinage connu (C). Chargé par tests/extended.lua. Noms LOCK_*_2081 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function lineOf(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message end end end

tests.K_2081B=function()
 assert(K.avoidKeepLevelKmh==100 and K.rejoinThreat==true and K.rejoinThreatRatio==0.6 and K.rejoinThreatSa==60 and K.rejoinThreatLat==15 and K.rejoinThreatRate==1.5 and K.rejoinThreatMinKmh==20 and K.rejoinThreatTime==3,'A and B constants')
 assert(K.radarAheadBrake==0.5 and K.radarAheadKmh==150 and K.radarAheadEarly==60 and K.radarAheadTTC==2 and K.radarAheadBrakeMax==0.7 and K.radarAheadLead==40 and K.radarAheadWindow==150,'C constants')
 assert(K.firstLapPointSa==10 and K.firstLapPointLat==6 and K.firstLapPointTTC==5,'first lap point constants')
end

-- Course lancée (premier tour attentif coupé, départ passé), joueur (1) loin, IA 2 et 3, piste de 12 m de large.
local function race()
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0; p.firstLapCare=false
 E.changed(e)
 for i=1,3 do local a=f.cars[i]; a.leftWidth=6; a.rightWidth=6; a.aiLevel=1.0 end
 F.place(f,1,-20000,150); F.place(f,2,0,180); F.place(f,3,-30000,100); F.tick(e,f,1/60)
 return e,f,p
end

-- ---------------------------------------------------------------------------------------------------------------
-- (A) Journal du 8 décembre, 41,9-43,4 s : « evitement: Ivan Domingues evite Brad Benavides (36 m, 2.8 m de cote ...,
-- part 1.00, cote libre) », puis niveau 0.47 en AVOID et tête-à-queue à 107 km/h ; Matias Zagazeta, côté bloqué, niveau
-- 0.75, tête-à-queue à 117 km/h ; replay : les deux freinaient déjà (200 -> 120 km/h) pour l'Abbey. IA 2 à 180 km/h,
-- frein brake (0 : ne freine pas), voiture 3 devant à obKmh km/h en glissade (0 : arrêtée), dans sa file ; IA 4 à sa
-- hauteur côté libre quand blocked. Rend le niveau d'avant l'obstacle, le plus bas pendant l'évitement, la ligne.
local function brakingAvoid(brake,obKmh,blocked)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0; p.firstLapCare=false
 E.changed(e)
 for i=1,4 do local a=f.cars[i]; a.leftWidth=6; a.rightWidth=6; a.aiLevel=1.0 end
 local s=e.states[2]
 local z2,zo=0,260
 local base,minLevel,seen=nil,9,false
 for k=1,60*14 do
  F.place(f,1,-20000,150)
  local o=F.place(f,3,zo,obKmh,0.8); o.slip=obKmh>0 and 90 or 0; o.stopped=obKmh>0 and 0 or 30
  local far=zo-z2>200
  local a=F.place(f,2,z2,180,0); a.brake=not far and brake or 0
  if blocked then F.place(f,4,z2+1,180,-2.6) else F.place(f,4,-30000,100) end
  F.tick(e,f,1/60)
  z2=z2+180/3.6/60; zo=zo+obKmh/3.6/60
  local lv=e.commands[2].level
  if far then base=lv end
  if s.state=='AVOID' then seen=true; if lv<minLevel then minLevel=lv end end
  if zo-z2<15 then break end
 end
 return {e=e,seen=seen,base=base,min=minLevel,line=lineOf(e,'evitement: Driver_2 evite Driver_3')}
end
-- LOCK (A) : IA qui freine, obstacle qui roule encore : niveau jamais coupé par l'évitement (ni la part, ni côté bloqué),
-- ligne « niveau garde » ; sans la correction (K.avoidKeepLevelKmh coupé), coupé comme le 8 décembre.
tests.LOCK_AVOID_BRAKING_KEEPS_LEVEL_2081=function()
 for _,blocked in ipairs({false,true}) do
  local r=brakingAvoid(0.8,100,blocked)
  assert(r.seen and r.line,'avoidance of the spinning car: '..tostring(r.line))
  assert(r.line:find('niveau garde',1,true),'line says the level is kept: '..r.line)
  assert(r.min>=r.base-0.02,string.format('braking, rolling obstacle, blocked %s: level kept (base %.3f, min %.3f)',tostring(blocked),r.base,r.min))
  local keep=K.avoidKeepLevelKmh; K.avoidKeepLevelKmh=nil
  local old=brakingAvoid(0.8,100,blocked); K.avoidKeepLevelKmh=keep
  assert(old.min<=old.base*(1-0.2)+0.02,string.format('8 December: cut while braking (base %.3f, min %.3f)',old.base,old.min))
 end
end
-- LOCK (A, cas inchangés) : IA qui ne freine pas, ou obstacle arrêté dans la file en zone de freinage : niveau coupé comme
-- avant, sans « niveau garde ».
tests.LOCK_AVOID_CUT_UNCHANGED_2081=function()
 for _,case in ipairs({{0,100},{0.8,0}}) do
  local r=brakingAvoid(case[1],case[2],true)
  assert(r.seen and r.line and not r.line:find('niveau garde',1,true),'avoidance logged without « niveau garde »: '..tostring(r.line))
  assert(r.min<=r.base*(1-0.2)+0.02,string.format('brake %.1f, obstacle %d km/h: cut as before (base %.3f, min %.3f)',case[1],case[2],r.base,r.min))
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (B) Journal du 8 décembre, 649,7-650,0 s : « limites de piste IA: Noah Stromsted ... avertissement 1 / 3 » puis
-- « contact: Noah Stromsted touche l arriere de Louis Sharp (91 km/h d ecart) » ; replay : Stromsted à 13,5 m de la
-- trajectoire, revenu à 68-74 km/h vers la file (de -13 à -4 m en une seconde) ; Sharp à 186 km/h, 20 m derrière, sur
-- la trajectoire. IA 2 à aiKmh km/h sur la trajectoire ; voiture 3 (ou le joueur) gap m devant, lat m sur le côté, hors
-- piste, à kmh km/h, cap tourné de 25 degrés vers la file (toward) ou à l'opposé. Rend les états vus et la ligne.
local function rejoin(o)
 local e,f=race()
 local s=e.states[2]
 local who=o.player and 1 or 3
 local st={}; local z2=0; local lat=o.lat or -10
 local turn=math.rad(25); local away=o.away and -1 or 1
 -- Voiture 3 vers la file de l'IA (x = 0) : cap tourné vers x = 0.
 local lx=(lat<0 and 1 or -1)*away*math.sin(turn); local lz=math.cos(turn)
 if o.pitExit then e.states[3].pitExitUntil=e.time+30 end
 for k=1,60 do
  if who==3 then F.place(f,1,-20000,150) else F.place(f,3,-30000,100) end
  local b=F.place(f,who,z2+(o.gap or 25),o.kmh or 70,lat); b.offtrack=o.on~=true; b.wheelsOut=o.on and 0 or 4; b.lx=lx; b.lz=lz; b.pit=o.pit==true
  F.place(f,2,z2,o.aiKmh or 186,0)
  F.tick(e,f,1/60)
  st[s.state]=true; st.min=math.min(st.min or 9,e.commands[2].level)
  z2=z2+(o.aiKmh or 186)/3.6/60
  if not o.still then lat=lat+lx*(o.kmh or 70)/3.6/60 end
 end
 return st,e,s
end
tests.LOCK_REJOIN_THREAT_AVOIDED_2081=function()
 for _,side in ipairs({-10,10}) do
  local st,e,s=rejoin({lat=side})
  assert(st.AVOID,side..': the car coming back across the lane is avoided ('..tostring(s.state)..')')
  assert(count(e,'retour en piste: Driver_3 revient lentement devant Driver_2 (70 km/h contre 186')==1,side..': one line')
  assert((e.stats.rejoinThreat or 0)==1,side..': counted once')
  local was=K.rejoinThreat; K.rejoinThreat=false; local st2=rejoin({lat=side}); K.rejoinThreat=was
  assert(not st2.AVOID,side..': 8 December: never avoided')
  assert(st.min<st2.min-0.05,string.format('%d: the AI lifts while avoiding (level %.3f, 8 December %.3f)',side,st.min,st2.min))
 end
end
-- LOCK (B, cas exclus) : voiture qui s'éloigne de la file, de retour sur la piste, joueur, voie des stands, sortie des
-- stands, pas assez lente (rapport ou écart de vitesse), trop loin sur le côté ; Spa, 8 décembre (essai de la correction) :
-- presque arrêtée (6 km/h), contact à plus de K.rejoinThreatTime s (100 m devant) : jamais évitée.
tests.LOCK_REJOIN_THREAT_EXCLUDED_2081=function()
 local cases={{away=true},{on=true},{player=true},{pit=true},{pitExit=true},{kmh=125},{kmh=120,aiKmh=170},{lat=-18,still=true},{kmh=15},{gap=130}}
 for n,c in ipairs(cases) do
  local st,e=rejoin(c)
  assert(not st.AVOID and count(e,'retour en piste:')==0,'case '..n..': not avoided')
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (C) Journal du 8 décembre, 229,7-230,3 s : « radar avant: N. Stathos freine derriere Tim Tramnitz (9 m, 29 km/h plus
-- vite), suiveur a 29 m » puis « contact: N. Stathos touche l arriere de Tim Tramnitz (38 km/h d ecart) » ; replay :
-- Tramnitz freine à 2742 m, 25 m avant les voitures voisines et 77 m avant le freinage habituel de Copse (2819 m),
-- Stathos à 18 m dans son aspiration, à 250 km/h. IA 2 à 250 km/h, voiture 3 devant (gap m) à 250-sa km/h, frein
-- leadBrake ; prochain point de freinage connu à gate m de l'IA 2 (nil : aucun) ; frein de l'IA ownBrake.
local function aheadBrake(o)
 local e,f=race()
 local s=e.states[2]
 local maxBrake,why=0,nil
 local z2=1000
 for k=1,30 do
  e.fl.count=o.gate and 1 or 0; if o.gate then e.fl.points[1]=((z2+o.gate)/f.length)%1; if e.fl.quiet then e.fl.quiet[1]=false end end
  F.place(f,1,-20000,150)
  local b=F.place(f,3,z2+(o.gap or 10)+5,250-(o.sa or 25),0); b.brake=o.leadBrake or 1
  local a=F.place(f,2,z2,250,0); a.brake=o.ownBrake or 0
  e.states[2].nextPerception=0
  F.tick(e,f,1/60)
  maxBrake=math.max(maxBrake,s.radarBrake or 0)
 end
 return maxBrake,lineOf(e,'radar avant: Driver_2 freine derriere Driver_3'),e
end
-- 2.2.0 (accord du pilote du 23 décembre 2026, « garder les feux stop ») : l'ancienne règle du radar jugée seule, réaction aux feux stop coupée ici
-- (M.stopLights a son propre verrou, LOCK_BRAKE_LIGHTS_220W) ; mêmes assertions.
tests.LOCK_RADAR_EARLY_BRAKE_AHEAD_2081=function()
 local lights=K.stopEnabled; K.stopEnabled=false
 local ok,err=pcall(function()
 -- 10 m, 25 km/h : 1,4 s du contact (au-dessus de K.radarTTC) : rien avant la correction ; frein au-delà de K.radarBrakeMax.
 local b,line=aheadBrake({gate=120})
 assert(b>K.radarBrakeMax+0.05,string.format('early braking ahead: the radar brakes, up to K.radarAheadBrakeMax (%.2f)',b))
 assert(line and line:find('(freinage tot devant)',1,true),'logged: '..tostring(line))
 local was=K.radarAheadBrake; K.radarAheadBrake=nil; local b0=aheadBrake({gate=120}); K.radarAheadBrake=was
 assert(b0==0,string.format('8 December: nothing at 1.4 s from contact (%.2f)',b0))
 end); K.stopEnabled=lights; assert(ok,err)
end
-- LOCK (C, cas inchangés) : point de freinage proche (freinage attendu), aucun point connu, IA qui freine déjà, voiture
-- devant qui ne freine pas ; Spa, 8 décembre (essai de la correction) : voiture devant qui freine loin de tout point
-- connu (IA déjà dans la zone, point suivant à 385 m) : radar comme avant (rien à 1,4 s du contact).
-- 2.2.0 (accord du pilote du 23 décembre 2026, « garder les feux stop ») : l'ancienne règle du radar jugée seule, réaction aux feux stop coupée ici
-- (M.stopLights a son propre verrou, LOCK_BRAKE_LIGHTS_220W) ; mêmes assertions.
tests.LOCK_RADAR_AHEAD_UNCHANGED_2081=function()
 local lights=K.stopEnabled; K.stopEnabled=false
 local ok,err=pcall(function()
 for n,c in ipairs({{gate=40},{},{gate=120,ownBrake=0.6},{gate=120,leadBrake=0.2},{gate=400}}) do
  local b,line=aheadBrake(c)
  assert(b==0 and not (line and line:find('freinage tot devant',1,true)),string.format('case %d: radar as before (%.2f)',n,b))
 end
 end); K.stopEnabled=lights; assert(ok,err)
end

-- ---------------------------------------------------------------------------------------------------------------
-- (Monza, 8 décembre, essai des corrections) Journal : « premier virage attentif fini: Mari Boya (zone de freinage
-- passee) a 396 m, 158 km/h » et 12 autres vers 395 m (première chicane vers 800-900 m), puis « contact: Jean Ogier touche
-- l arriere de Mari Boya (12 km/h d ecart) » et trois autres en chaîne à 46,3-47,0 s ; replay : peloton freiné de 120 à
-- 65 km/h vers 250-300 m derrière des voitures plus lentes, dans les deux files. Départ arrêté, IA 2 lancée à 120 km/h,
-- voiture 3 devant (gap m, lat m de côté, kmh3 km/h) ; IA 2 freine jusqu'à 80 km/h : point appris ?
local FirstLap=require('src/firstlap')
local function accordion(gap,lat,kmh3)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=false; f.length=5755; E.changed(e)
 F.place(f,1,-3000,100); F.place(f,2,200,120); F.place(f,3,200+gap,kmh3,lat); F.place(f,4,-2000,100)
 F.tick(e,f,1/60)
 assert(FirstLap.arm(e,f,e.time,'depart arrete',true),'armed')
 e.fl.count=0
 local z2,z3=200,200+gap
 -- Approche sans freiner (perception à jour, comme en jeu).
 for k=1,10 do
  F.place(f,2,z2,120,0).brake=0; F.place(f,3,z3,kmh3,lat); F.place(f,1,-3000,100); F.place(f,4,-2000,100)
  e.states[2].nextPerception=0; F.tick(e,f,1/60)
  z2=z2+120/3.6/60; z3=z3+kmh3/3.6/60
 end
 e.fl.count=0
 for k=1,40 do
  local kmh=120-k
  local a=F.place(f,2,z2,kmh,0); a.brake=0.8; F.place(f,3,z3,kmh3,lat); F.place(f,1,-3000,100); F.place(f,4,-2000,100)
  e.states[2].nextPerception=0; F.tick(e,f,1/60)
  z2=z2+kmh/3.6/60; z3=z3+kmh3/3.6/60
 end
 return e.fl.count
end
tests.LOCK_FIRST_LAP_NO_POINT_BEHIND_SLOWER_2081=function()
 assert(accordion(45,5,80)==0,'braking behind a slower car in the other file: not a braking point')
 assert(accordion(45,0,80)==0,'same file: not a braking point')
 assert(accordion(3000,0,80)==1,'nobody ahead: braking point learned as before')
 assert(accordion(45,5,125)==1,'car ahead not slower: braking point learned as before')
 local was=K.firstLapPointSa; K.firstLapPointSa=nil; local n=accordion(45,5,80); K.firstLapPointSa=was
 assert(n==1,'8 December: learned behind the slower car')
end

return tests
