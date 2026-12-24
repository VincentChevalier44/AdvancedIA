-- 2.2.0 (correction multi-classe, cas Tastakrad, journal Daytona du 19 décembre 2026, 43 voitures, motifs
-- « mph:1,pt:1,gtm:4 » en qualifications et « pt:1,mph:1,px1:1,gtm:4 » en course) : Hypercars sans motif reconnues par
-- leur allure seulement (12 voitures de classe 1 au départ des qualifications, 15 au départ de la course, la dernière
-- reclassée 956 s après le départ), classes effacées entre qualifications et course, Hypercars classées encore retenues
-- derrière les GT3 (153 attentes au freinage, 280 lignes tenues, 76 retours sur la ligne avant une courbe rapide) et,
-- en qualifications, GT3 et Hypercar qui gardent toutes deux leur ligne. Plus l'alerte sur les bords de la ligne des
-- IA du circuit. Chargé par tests/extended.lua. Noms LOCK_*_220D (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local D=require('src/director')
local Classes=require('src/classes')
local Snapshot=require('src/snapshot')
local J=require('src/journal')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end

-- Plateau du journal : 21 voitures de classe 1 (dont le joueur sur la px1) et 22 GT (11 modèles rss_gtm, 2 chacun).
local LMH={'rss_mph_bayer_hybrid_v8','rss_mph_lanzo_v8_evo','rss_mph_protech_p96_v8','vrc_pt_2023_pageau_98','vrc_pt_2024_arden','vrc_pt_2024_ferrenzo',
 'urd_gr010__lmh','urd_dallas_vsr_hybrid','iht_aston_martin_valkyrie','tasta_urd_px1_shiro'}
local GTM={'rss_gtm_adonis_v8_evo','rss_gtm_aero_v10_evo2','rss_gtm_bayer_i6_evo','rss_gtm_cortex_v8','rss_gtm_furiano_96_v6','rss_gtm_hyperion_v8',
 'rss_gtm_lanzo_v8','rss_gtm_lux_v8_evo','rss_gtm_macca_72_evo_v8','rss_gtm_mercer_v8','rss_gtm_protech_p92_f6'}
local function field()
 local ids={}
 for _,m in ipairs(LMH) do ids[#ids+1]=m; ids[#ids+1]=m end
 ids[#ids+1]='tasta_urd_px1_shiro'
 for _,m in ipairs(GTM) do ids[#ids+1]=m; ids[#ids+1]=m end
 local cars,states={},{}
 for i,id in ipairs(ids) do
  cars[i]={slot=i,valid=true,safetyCar=false,id=id,name='Driver_'..i,identity=id..'\0Driver_'..i,bestLap=0}
  states[i]={pace={},paceCount=0,paceMean=0,class=2,classified=false,classCandidate=0,classCycles=0}
 end
 return cars,states,#ids
end
local function tally(states,n)
 local c={}; for i=1,n do local s=states[i]; if s.classified then c[s.class]=(c[s.class] or 0)+1 end end
 return c
end

-- Classes du journal reconnues toutes dès la première lecture (2.1.0 : 12 puis une à une en 10 min) : motifs du joueur,
-- puis modèles connus (gr010, vsr, valkyrie, px1) puisque le plateau mêle deux classes.
tests.LOCK_CLASSES_TASTAKRAD_FIELD_220D=function()
 for _,text in ipairs({'mph:1,pt:1,gtm:4','pt:1,mph:1,px1:1,gtm:4'}) do
  local cars,states,n=field()
  local t=Classes.new(); local p={classGapPct=8,classPatterns=text}
  assert(Classes.configure(t,p),text)
  Classes.update(t,cars,states,n,p,0)
  local c=tally(states,n)
  assert(c[1]==21 and c[4]==22 and n==43,text..': class 1 = '..tostring(c[1])..', class 4 = '..tostring(c[4]))
 end
 -- Un motif « gt:3 » pour une GT de modèle inconnu suffit à reconnaître le mélange : l'Hypercar connue est classée.
 local cars={{slot=1,valid=true,id='urd_gr010__lmh',name='A'},{slot=2,valid=true,id='vrc_gt_unknown_car',name='B'}}
 local states={}; for i=1,2 do states[i]={pace={},paceCount=0,paceMean=0,class=2,classified=false,classCandidate=0,classCycles=0} end
 local t=Classes.new(); local p={classGapPct=8,classPatterns='gt:3'}; Classes.configure(t,p)
 Classes.update(t,cars,states,2,p,0)
 assert(states[1].classified and states[1].class==1 and states[2].class==3,'pattern for the unknown GT, model for the Hypercar')
 -- Plateau d'une seule classe de modèles connus : jamais découpé par le modèle (comme Codex).
 cars={{slot=1,valid=true,id='ks_audi_r8_lms',name='A'},{slot=2,valid=true,id='rss_gtm_lanzo_v8',name='B'}}
 states={}; for i=1,2 do states[i]={pace={},paceCount=0,paceMean=0,class=2,classified=false,classCandidate=0,classCycles=0} end
 t=Classes.new(); p={classGapPct=8,classPatterns='gtm:4'}; Classes.configure(t,p)
 Classes.update(t,cars,states,2,p,0)
 assert(not states[1].classified,'single GT field: the known GT3 model is not split from the pattern class')
end

-- Allure apprise : modèles inconnus (aucun motif, aucun modèle connu), 6 rapides (243 km/h) et 6 lents (214 km/h),
-- allures du journal.
local function paced(n,learnt)
 local cars,states={},{}
 for i=1,n do
  local fast=i<=n/2
  cars[i]={slot=i,valid=true,safetyCar=false,id=fast and 'proto_x' or 'gt_y',name='Driver_'..i,identity=(fast and 'proto_x' or 'gt_y')..'\0Driver_'..i,bestLap=0}
  local s={pace={},paceCount=0,paceMean=0,class=2,classified=false,classCandidate=0,classCycles=0}
  if learnt==nil or learnt(i) then
   local v=(fast and 243 or 214)/3.6
   for b=1,60 do s.pace[b]=v end; s.paceCount=60; s.paceMean=v
  else for b=1,60 do s.pace[b]=0 end end
  states[i]=s
 end
 return cars,states
end
local function newSession(states,n) for i=1,n do local s=states[i]; s.class=2; s.classified=false; s.classCandidate=0; s.classCycles=0; s.paceCount=0; s.paceMean=0; for b=1,#s.pace do s.pace[b]=0 end end end

-- Classe apprise gardée d'une session à l'autre sur le même circuit (qualifications -> course, course -> course),
-- pour la même voiture ; allure des classes gardée (écart connu dès le départ). Autre circuit : rien de gardé.
tests.LOCK_CLASS_KEPT_ACROSS_SESSIONS_220D=function()
 local frame={track='rt_daytona',layout=''}
 for _,previous in ipairs({'Q','C','P'}) do
  local cars,states=paced(12)
  local t=Classes.new(); local p={classGapPct=8,classPatterns=''}
  Classes.session(t,frame,states,nil)
  Classes.update(t,cars,states,12,p,0); Classes.update(t,cars,states,12,p,100)
  assert(states[1].classified and states[1].class==1 and states[12].class==2,previous..': learnt in the first session')
  Classes.session(t,frame,states,previous)
  newSession(states,12)
  Classes.update(t,cars,states,12,p,0)
  assert(states[1].classified and states[1].class==1 and states[1].weekendClass,previous..': class kept from the first lap')
  assert(states[12].classified and states[12].class==2,previous..': slower class kept too')
  assert(Classes.gap(t,1,2)>=13 and Classes.bigGap(t,1,2),previous..': class gap known at the start ('..Classes.gap(t,1,2)..' %)')
 end
 local cars,states=paced(12)
 local t=Classes.new(); local p={classGapPct=8,classPatterns=''}
 Classes.session(t,frame,states,nil)
 Classes.update(t,cars,states,12,p,0); Classes.update(t,cars,states,12,p,100)
 Classes.session(t,{track='ks_monza',layout=''},states,'Q')
 newSession(states,12)
 Classes.update(t,cars,states,12,p,0)
 assert(not states[1].classified and Classes.gap(t,1,2)==0,'another track: nothing kept')
end

-- Hors course, classe d'après le meilleur tour (tours du journal : 1:35.9 Hypercar, 1:48.9 GT3 à l'allure 243 / 214)
-- pour les voitures sans allure apprise ; en course, jamais.
tests.LOCK_CLASS_BEST_LAP_QUALI_220D=function()
 local function run(lapUse)
  local cars,states=paced(12,function(i) return i==1 or i==2 or i==7 or i==8 end)
  for i=1,12 do cars[i].bestLap=i<=6 and 95.9 or 95.9*243/214 end
  local t=Classes.new(); local p={classGapPct=8,classPatterns=''}
  t.lapLength=5693; t.lapUse=lapUse
  Classes.update(t,cars,states,12,p,0); Classes.update(t,cars,states,12,p,100)
  return states
 end
 local q=run(true)
 for i=1,12 do assert(q[i].classified and q[i].class==(i<=6 and 1 or 2),'qualifying: car '..i..' class '..tostring(q[i].class)) end
 assert(q[3].classLap and not q[1].classLap,'class from the best lap marked')
 local r=run(false)
 assert(r[1].classified and not r[3].classified and not r[9].classified,'race: never from the best lap')
 -- Une seule voiture de référence : pas d'échelle, rien d'après le meilleur tour.
 local cars,states=paced(12,function(i) return i==1 end)
 for i=1,12 do cars[i].bestLap=95.9 end
 local t=Classes.new(); local p={classGapPct=8,classPatterns=''}; t.lapLength=5693; t.lapUse=true
 Classes.update(t,cars,states,12,p,0); Classes.update(t,cars,states,12,p,100)
 assert(not states[3].classified,'fewer than K.classLapRefs references: nothing')
end

-- Nuance : la classe nettement plus rapide (13 % dans le journal) passe la classe lente au freinage sans attendre la
-- sortie, et la classe lente s'écarte au lieu de tenir sa ligne ; écart modeste (6 %) : la nuance comme avant.
local function nuanceScene(profile,n)
 local e,f=F.scene(profile,n or 3); local p=e.profiles[profile]
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0; p.laneBiasEnabled=false
 p.classNuance=true; p.multiClass=true
 E.changed(e)
 F.place(f,1,-5000,100)
 return e,f
end
tests.LOCK_CLASS_BIG_GAP_FREE_220D=function()
 local function gate(slowKmh)
  local e,f=nuanceScene('C',3)
  e.states[2].class=1; e.states[3].class=4; e.states[2].classified=true; e.states[3].classified=true; e.classes.nextAt=e.time+600
  F.front(e,f,10,10); F.tick(e,f,0.2); F.front(e,f,10,10)
  e.classes.weekendPace={[1]=243/3.6,[4]=slowKmh/3.6}
  local s=e.states[2]; local row=e.perception.rows[2]; local n=row.neighbors[row.front]
  local a=f.cars[2]; a.corner=1
  e.fl.count=1; e.fl.points[1]=((a.z+40)/f.length)%1
  return D.nuanceGate(e,s,a,n,e.run,'C',f,e.time,2),e
 end
 local why,e=gate(214)
 assert(why==nil,'Hypercar 13 % faster: no wait for the exit ('..tostring(why)..')')
 assert(count(e,'classe: Driver_2 passe Driver_3 sans retenue (classe plus lente de 14 %)')==1 and e.stats.classFree==1,'one line')
 assert(gate(230)=='classe lente au freinage','6 % faster: waits for the exit as before')
 -- Classe lente : déjà décalée derrière elle, la classe rapide ; écart de 13 % : elle s'écarte quand même.
 local function hold(slowKmh)
  local e2,f2=nuanceScene('C',3)
  e2.g.offsetSign=1; e2.g.sideSign=1; E.changed(e2)
  e2.states[2].class=3; e2.states[3].class=1; e2.states[2].classified=true; e2.states[3].classified=true; e2.classes.nextAt=e2.time+600
  e2.classes.weekendPace={[1]=243/3.6,[3]=slowKmh/3.6}
  local t=0
  while t<4 do F.place(f2,2,0,100); F.place(f2,3,-30-4.4,120,2); e2.states[2].nextPerception=0; F.tick(e2,f2,1/60); t=t+1/60 end
  return e2
 end
 local big=hold(214)
 assert(F.yielding(big.states[2].state) and (big.stats.classHold or 0)==0,'13 %: moves aside ('..big.states[2].state..')')
 assert(count(big,'classe: Driver_2 s ecarte pour Driver_3 sans tenir sa ligne')==1,'one line')
 local small=hold(230)
 assert(not F.yielding(small.states[2].state) and small.stats.classHold>=1,'6 %: holds its line as before')
 assert(J.english('classe: A passe B sans retenue (classe plus lente de 14 %)')=='class: A passes B without holding back (slower class by 14%)')
 assert(J.english('classe: A s ecarte pour B sans tenir sa ligne (classe plus rapide de 14 %)')=='class: A moves aside for B instead of holding its line (faster class by 14%)')
end

-- Courbe rapide (banking) : cible d'une classe nettement plus lente, pas de retour sur la ligne ; écart modeste : comme
-- avant (LOCK_PASS_CORNER_2091).
tests.LOCK_PASS_CORNER_BIG_GAP_220D=function()
 local ti=Snapshot.turnInfo
 local function run(slowKmh)
  Snapshot.turnInfo=function() return 1,120,0.5 end
  local e,f=F.scene('C',4); e.g.offsetSign=-1; e.g.sideSign=-1; e.profiles.C.multiClass=true; E.changed(e)
  for i=1,4 do f.cars[i].sideDot=-1 end
  e.states[2].class=1; e.states[3].class=4; e.states[2].classified=true; e.states[3].classified=true; e.classes.nextAt=e.time+600
  e.classes.weekendPace={[1]=243/3.6,[4]=slowKmh/3.6}
  local s=e.states[2]; s.offset=0.5
  for _=1,60 do
   s.state='OVT_IN'; s.reason='pass'; s.target=3; s.targetSide=1; s.base=0; s.passStartAt=e.time; s.passMinGap=12; s.passGap0=12; s.passName='Cible'
   s.abortSlow=0; s.passStall=0; s.passAlongside=false; s.alongside=false; s.passProgRef=12; s.passProgTime=0; s.lastPassTarget=3; s.restUntil=0
   F.place(f,1,-5000,100); F.place(f,2,0,290); F.place(f,3,14,290,0); F.place(f,4,4000,100)
   s.nextPerception=0
   F.tick(e,f,1/60)
  end
  return s.offset,count(e,'avant une courbe rapide'),e
 end
 local ok,err=pcall(function()
  local off,n,e=run(214)
  assert(off>0.45 and n==0 and (e.stats.classFreeCorner or 0)>0,'13 % slower target: stays out ('..off..', '..n..' line(s))')
  local off2,n2=run(230)
  assert(off2<0.4 and n2==1,'6 %: back toward its line as before ('..off2..')')
 end)
 Snapshot.turnInfo=ti
 assert(ok,err)
end

-- Qualifications : la GT3 qui cède garde sa ligne (classe lente prévisible) ; l'Hypercar ne garde plus la sienne loin
-- derrière (K.pqPassLineGap), elle déboîte pour passer.
tests.LOCK_PQ_LINE_CLASS_YIELD_220D=function()
 local function run(predictable)
  local e,f=F.scene('Q',3); local p=e.profiles.Q
  p.qualiTraffic=true; p.rearAwareness=true; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false
  p.multiClass=true; p.predictableSlowClass=predictable
  e.g.offsetSign=-1; e.g.sideSign=-1
  E.changed(e); F.tick(e,f,0.2)
  e.states[2].class=4; e.states[3].class=1; e.states[2].classified=true; e.states[3].classified=true; e.classes.nextAt=e.time+600
  local q=e.quali.cars[2]; q.seen=true; q.out=true; q.outLap=f.cars[2].lap; q.exitAt=e.time-10; q.outPit=true; q.noDrop=true; q.wasPit=false
  local q3=e.quali.cars[3]; q3.seen=true; q3.out=false; q3.wasPit=false
  local far,classYield=0,false
  for k=1,18*60 do
   local t=k/60
   local z2,z3=t*200/3.6,-130+t*225/3.6
   F.place(f,1,-5000,100); F.place(f,2,z2,200,(e.states[2].offset or 0)*6); F.place(f,3,z3,225,(e.states[3].offset or 0)*6)
   for j=1,3 do f.cars[j].yawRate=0 end
   F.tick(e,f,1/60)
   if e.states[2].yieldClass then classYield=true end
   local s3=e.states[3]; local gap=z2-z3
   if (s3.state=='OVT_IN' or s3.state=='OVT_HOLD') and gap>K.pqPassLineGap+5 then far=math.max(far,math.abs((s3.offset or 0)-(s3.base or 0))) end
  end
  return e,far,classYield
 end
 local e,far,cy=run(true)
 assert(cy,'class yield of the slower car')
 assert(far>=0.3 and count(e,'depassement: Driver_3 reste sur sa ligne')==0,'slower class holding its line: the faster car pulls out ('..far..')')
end

-- Bords de la ligne des IA du circuit : 1,5 m de chaque côté presque partout (fichier sans bords) ou très éloignés :
-- constat une fois le tour lu, une ligne de journal, un avertissement À VÉRIFIER ; bords ordinaires : rien.
tests.LOCK_AI_LINE_SIDES_CHECK_220D=function()
 local function check(fn)
  local w={bins=1000,L={},R={}}
  for b=1,1000 do local l,r=fn(b); w.L[b]=l; w.R[b]=r end
  return Snapshot.sideCheck(w),w
 end
 local c,w=check(function() return 1.5,1.5 end)
 assert(c=='default' and w.checkShare==1,'1.5 / 1.5 m everywhere: no edges in the file')
 assert(check(function(b) if b<=950 then return 1.5,1.5 end return 6,6 end)=='default','95 % of the lap: still no edges')
 assert(check(function(b) if b<=800 then return 1.5,1.5 end return 6,6 end)=='','80 %: an ordinary narrow track')
 c,w=check(function() return 20,18 end)
 assert(c=='wide' and w.checkTotal==38,'38 m edge to edge: too wide ('..tostring(w.checkTotal)..')')
 assert(check(function(b) return 4+b%3,5 end)=='','ordinary edges: nothing')
 -- Journal et accueil.
 local e,f=F.scene('C',3)
 f.sideCheck='default'; f.sideShare=0.97; f.sideTotal=3
 F.tick(e,f,0.2); F.tick(e,f,0.2)
 assert(count(e,'ligne des IA du circuit: bords a 1.5 m de chaque cote sur 97 % du tour (fichier sans bords), decalages des IA tres limites')==1,'one journal line')
 f.sideCheck='wide'; f.sideTotal=38; F.tick(e,f,0.2)
 assert(count(e,'ligne des IA du circuit: bords tres larges (38 m de bord a bord en mediane)')==1,'one line for the new finding')
 assert(J.english('ligne des IA du circuit: bords a 1.5 m de chaque cote sur 97 % du tour (fichier sans bords), decalages des IA tres limites')
  =='track AI line: edges at 1.5 m on each side over 97% of the lap (file without edges), AI side moves very limited')
 local L=require('src/lang'); local LE=require('src/lang_en')
 assert(L.aiSidesDefault and L.aiSidesWide and LE.aiSidesDefault and LE.aiSidesWide,'home warnings in both languages')
end

-- Classe nettement plus rapide (au-delà de K.classBigGapPct) derrière sa cible : ni renoncement « sans progrès », ni
-- tentative trop longue, et une courte pause au lieu de la suspension après un autre renoncement (décision du pilote du
-- 21 déc. 2026, cas Tastakrad). En dessous du seuil, comme avant.
tests.LOCK_CLASS_BIG_GAP_KEEPS_TRYING_220D=function()
 local K=C.K
 assert(K.classBigGapPct==10 and K.classBigRetry==5 and K.classBigRetry<K.passIgnoreRace,'threshold and short retry')
 -- io.lines et non io.open : la série test_pdr remplace io.open (journaux seulement dans logs/).
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review220d%.lua$','')
 local parts={}; for line in io.lines(here..'src/director.lua') do parts[#parts+1]=line end; local s=table.concat(parts,'\n')
 assert(s:find('s.classTry=ts~=nil and faster(p,s,ts) and Classes.bigGap(e.classes,s.class,ts.class)',1,true),'big class gap judged on the target')
 assert(s:find('if s.classTry then noProgress=false; tooLong=false end',1,true),'no abandon for lack of progress or length')
 -- Décision du pilote du 21 déc. (soir) : courte pause sauf quand la cible repart plus vite dès qu'elle est attaquée
 -- (abort_slow, boucle du 9 novembre, cas d'intégration « 1.62 : boucle 1.54 »).
 assert(s:find("if s.classTry and why~='abort_slow' then hold=min(hold,K.classBigRetry) end",1,true),'short retry instead of the suspension, except after abort_slow')
 local e=F.scene('P',3)
 e.classes.weekendPace={[1]=243/3.6,[4]=214/3.6}
 assert(Classes.bigGap(e.classes,1,4),'Hypercar 13 % over GT3: big gap')
 e.classes.weekendPace={[1]=243/3.6,[4]=230/3.6}
 assert(not Classes.bigGap(e.classes,1,4),'6 %: as before')
end

-- Journal anglais (série du 21 déc., étape couverture : 5 lignes sans règle ; la comparaison des messages avec la 2.1.0
-- en a donné 14 formes) : chaque phrase ajoutée par la 2.2.0 a sa règle dans src/journal_en.lua.
tests.LOCK_JOURNAL_EN_220D=function()
 local cases={
  {'mode MGU-K refuse: Driver 1 relu 2 apres 2.0 s de reecriture, retour au mode 2, boost coupe','MGU-K mode refused: Driver 1 read back 2 after 2.0 s of rewriting, back to mode 2, boost off'},
  {'Overtake estimation ligne : detection 9500.0 m, activation 0.0 m (projection AC)','Overtake estimate from the finish line: detection 9500.0 m, activation 0.0 m (AC projection)'},
  {'Overtake estimation DRS : detection 4100.0 m, activation 4300.0 m (projection AC)','Overtake estimate from DRS: detection 4100.0 m, activation 4300.0 m (AC projection)'},
  {'Overtake FIA 2026 : detection 4100.0 m, activation 4300.0 m (projection AC)','Overtake FIA 2026: detection 4100.0 m, activation 4300.0 m (AC projection)'},
  {'attente de telemetrie: aucune voiture','waiting for telemetry: no car'},
  {'attente de telemetrie: snapshot.lua:12: nil value','waiting for telemetry: snapshot.lua:12: nil value'},
  {'telemetrie retablie','telemetry restored'},
  {'equipage: Ana Bob pilote 2/3, temps de conduite 62.1 / 0.0 / 0.0 min','crew: Ana Bob driver 2/3, driving time 62.1 / 0.0 / 0.0 min'},
  {'pneus de course: Driver_1, 1 compose(s) sec(s), pluie 1, 0 service(s)','race tyres: Driver_1, 1 dry compound(s), wet 1, 0 service(s)'},
  {'pneus a l arrivee: Ana, hors classement AdvancedIA (classement AC inchange)','tyres at the finish: Ana, not classified by AdvancedIA (AC classification unchanged)'},
  {'pneus a l arrivee: Ana, a verifier sans sanction','tyres at the finish: Ana, to be checked, no penalty'},
  {'trafic: Ana en premiere depuis 8.0 s, 20 km/h, gaz 0.40','traffic: Ana in first gear for 8.0 s, 20 km/h, throttle 0.40'},
  {'vibreur ou bosse: Ana, derive 6.0 deg apres une secousse a 1200 m','kerb or bump: Ana, 6.0 deg slide after a jolt at 1200 m'},
  {'AI flood de CSP: lecture impossible, fichier intact','CSP AI flood: cannot be read, file left untouched'},
  {'options CSP: gui.ini pas relu par CSP en cours de partie: affichage natif conserve','CSP options: gui.ini not reloaded by CSP during the session: native display kept'},
  {'options CSP: messages systeme modifie par vous ou par une autre application, laisse tel quel','CSP options: system messages changed by you or by another app, left as it is'},
  {'qualifications: F1_2025, 3 phases','qualifying: F1_2025, 3 phases'},
  {'qualifications: GT3, 2 phases, groupes seuls','qualifying: GT3, 2 phases, groups only'},
  {'qualifications: F1_2025, 3 phases, horaires adaptes','qualifying: F1_2025, 3 phases, adapted times'},
  {'qualifications: Q1, 20 voiture(s), 18.0 min','qualifying: Q1, 20 car(s), 18.0 min'},
  {'qualifications: Q1, 18 chronos, P1 Ana Bob 88.123 s','qualifying: Q1, 18 lap times, P1 Ana Bob 88.123 s'},
  {'qualifications: Q1, 0 chronos, P1 - 0.000 s','qualifying: Q1, 0 lap times, P1 - 0.000 s'},
 }
 for reason,english in pairs({['chargement en cours de seance']='loaded during the session',['horloge incertaine']='uncertain clock',
  ['horloge immobile']='clock stopped',['classes incompletes']='incomplete classes',['temps insuffisant pour les phases']='not enough time for the phases',
  ['grille ou horloge modifiee']='grid or clock changed',['changement de pilote']='driver change'}) do
  cases[#cases+1]={'qualifications: seance libre ('..reason..')','qualifying: open session ('..english..')'}
 end
 for _,c in ipairs(cases) do
  local text,rule=J.english(c[1])
  assert(rule,'no English rule: '..c[1]); assert(text==c[2],c[1]..' => '..text)
 end
end

-- Relecture du 21 déc. : les compteurs de la correction multi-classe et de l'IA lente figurent au bilan de la minute
-- (règle du pilote : chaque comportement se vérifie dans les journaux), en français et en anglais, et repartent de zéro.
tests.LOCK_CLASS_COUNTERS_IN_SUMMARY_220D=function()
 local e,f=F.scene('C',4); F.tick(e,f,1,true)
 local quiet=J.summary(e)
 for _,w in ipairs({'grand ecart de classe','IA lentes doublees','IA en premiere'}) do assert(not quiet:find(w,1,true),'nothing counted, nothing written: '..w) end
 local s=e.stats; s.classFree=3; s.classFreeCorner=4.25; s.classPass=2; s.slowCarPass=5; s.crawling=1; s.roughLearned=6; s.roughLifts=7
 local text=J.summary(e)
 assert(text:find(' | grand ecart de classe : priorites 3, virages liberes 4.2 s, attaques par la ligne de classe 2',1,true) or text:find('virages liberes 4.3 s',1,true),text)
 assert(text:find(' | IA lentes doublees sans jaune : 5',1,true),text)
 assert(text:find(' | IA en premiere 1, vibreurs appris 6, levers sur vibreur 7',1,true),text)
 local en=J.english(text)
 assert(en:find('large class gap: priorities 3, corners freed',1,true) and en:find('attacks using the class line 2',1,true),en)
 assert(en:find('slow AI overtaken without a yellow: 5',1,true) and en:find('AI in first gear 1, kerbs learnt 6, lifts for a kerb 7',1,true),en)
 assert(not J.summary(e):find('grand ecart de classe',1,true),'counted once')
end

return tests
