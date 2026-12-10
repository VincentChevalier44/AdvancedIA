-- 2.1.0 (décisions du pilote du 9 décembre) : réglages de base pilote par pilote (src/drivers.lua, tableau de Réglages >
-- Général). Automatique par défaut = comportement d'avant ; à la main : niveau, agressivité, prudence propres, sans
-- dispersion ni Pro-Am, BoP gardée ; mémorisés par nom pour tous les profils. Chargé par tests/extended.lua. Noms
-- LOCK_*_210 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local Drivers=require('src/drivers')
local Director=require('src/director')
local Mistakes=require('src/mistakes')
local Applier=require('src/applier')
local K=C.K
local tests={}
local function near(a,b,eps) return math.abs(a-b)<=(eps or 1e-9) end
tests.K_210A=function()
 assert(K.driverNameMax==64 and K.driverMax==400,'drivers constants')
 assert(Drivers.bounds.lv[1]==40 and Drivers.bounds.lv[2]==110 and Drivers.bounds.ag[1]==0 and Drivers.bounds.ag[2]==105 and Drivers.bounds.ca[1]==0.5 and Drivers.bounds.ca[2]==8,'bounds = general sliders')
end
-- Texte gardé : noms avec séparateurs, valeurs bornées, entrées illisibles ignorées et comptées.
tests.LOCK_DRIVERS_STORE_210=function()
 local d=Drivers.new('')
 assert(next(d.map)==nil and d.errors==0 and not d.dirty,'empty')
 local p={levelPct=95,aggressionPct=55,caution=1.6,section_general=true}
 local e=Drivers.manual(d,'  A;B=C,D%E  ',p)
 assert(e and e.lv==95 and e.ag==55 and e.ca==1.6 and d.dirty,'manual starts from the profile values')
 assert(Drivers.set(d,'A;B=C,D%E','lv',200) and e.lv==110,'clamped high')
 assert(Drivers.set(d,'A;B=C,D%E','ca',0.1) and e.ca==0.5,'clamped low')
 assert(not Drivers.set(d,'A;B=C,D%E','ca',0.5),'same value: no change')
 assert(not Drivers.set(d,'A;B=C,D%E','xx',1) and not Drivers.set(d,'nobody','lv',90),'unknown field or driver')
 Drivers.manual(d,'Zed',p); Drivers.set(d,'Zed','ag',12.5)
 local text=Drivers.encode(d.map)
 assert(not text:find('A;B',1,true),'separators escaped')
 local back,errors=Drivers.decode(text)
 assert(errors==0 and back['A;B=C,D%E'] and back['A;B=C,D%E'].lv==110 and back['A;B=C,D%E'].ca==0.5 and back.Zed.ag==12.5,'round trip')
 local bad,n=Drivers.decode('X=1,2;=90,50,2;Y=nan,50,2;Z=90,50,2;W=500,-3,99')
 assert(n==3 and bad.Z and bad.W and bad.W.lv==110 and bad.W.ag==0 and bad.W.ca==8 and not bad.X,'bad entries ignored and counted, values clamped')
 assert(Drivers.auto(d,'Zed') and d.map.Zed==nil and not Drivers.auto(d,'Zed'),'back to automatic')
 assert(Drivers.key('')==nil and Drivers.key('   ')==nil and Drivers.key(string.rep('x',65))==nil and Drivers.key(5)==nil,'no key')
 -- Plafond du nombre de pilotes.
 local full=Drivers.new('')
 for i=1,K.driverMax do assert(Drivers.manual(full,'D'..i,p),'room') end
 assert(Drivers.manual(full,'extra',p)==nil and Drivers.manual(full,'D1',p),'cap: no new driver, existing kept')
end
-- Réglage trouvé pour une voiture : section Général cochée, IA nommée, jamais le joueur.
tests.LOCK_DRIVERS_FIND_210=function()
 local d=Drivers.new('Driver_2=80,30,3')
 local p={section_general=true}
 assert(Drivers.find(d,{name='Driver_2'},p)==d.map.Driver_2,'found')
 assert(Drivers.find(d,{name=' Driver_2 '},p)==d.map.Driver_2,'trimmed')
 assert(Drivers.find(d,{name='Driver_2',player=true},p)==nil,'never the player')
 assert(Drivers.find(d,{name='Driver_2'},{section_general=false})==nil,'general section off: AC levels')
 assert(Drivers.find(d,{name='Driver_3'},p)==nil and Drivers.find(nil,{name='Driver_2'},p)==nil,'automatic')
end
-- Calcul de base : automatique = d'avant (profil, dispersion, Pro-Am, BoP) ; à la main = ses valeurs, sans dispersion ni
-- Pro-Am, BoP et variation de course gardées.
tests.LOCK_DRIVERS_MODIFIERS_210=function()
 local e,f=F.scene('C',3)
 local p=e.profiles.C; local s=e.states[2]; local a=f.cars[2]
 p.levelPct=95; p.aggressionPct=50; p.caution=2; p.bopEnabled=true; p.enduranceOverlay=false; p.weatherAdaptation=false; p.paceDriftPct=0
 s.bop=0.01; s.persona.levelSpread=0.05; s.persona.aggrSpread=-0.1; s.persona.cautSpread=0.2; s.persona.gradeLevel=0.9; s.persona.gradeCaution=1.3
 s.manual=nil
 local l,g,c=Director.baseModifiersTest(s,p,100,a)
 assert(near(l,0.95*K.levelLift*1.05*0.9*1.01) and near(g,0.5*K.maxAggression*0.9) and near(c,2*1.2*1.3),'automatic: as before')
 s.manual={lv=80,ag=30,ca=3}
 l,g,c=Director.baseModifiersTest(s,p,100,a)
 assert(near(l,0.8*K.levelLift*1.01) and near(g,0.3*K.maxAggression) and near(c,3),'manual: own values, BoP kept, no spread, no Pro-Am')
 p.paceDriftPct=4; local l2=Director.baseModifiersTest(s,p,100,a); local l3=Director.baseModifiersTest(s,p,137,a)
 assert(l2~=l3 or l2~=l,'manual: race drift kept')
 p.bopEnabled=false; p.paceDriftPct=0; l=Director.baseModifiersTest(s,p,100,a)
 assert(near(l,0.8*K.levelLift),'no BoP')
 -- Erreurs de pilotage : niveau à la main, sans dispersion ni Pro-Am.
 local frame={wet=0,rain=0}
 s.lapseUntil=0; s.fatigue=1; s.moodRisk=1
 local r1=Mistakes.riskTest(s,p,frame,100)
 s.manual=nil; local r2=Mistakes.riskTest(s,p,frame,100)
 assert(near(r1,math.min(K.mistakeSkillMax,math.max(K.mistakeSkillMin,1+(1-0.8)*K.mistakeSkill))) and near(r2,math.min(K.mistakeSkillMax,math.max(K.mistakeSkillMin,1+(1-0.95*1.05*0.9)*K.mistakeSkill))),'mistake risk')
end
-- Moteur : le réglage est posé sur la voiture à chaque image (nom, section), et il agit sur la commande.
tests.LOCK_DRIVERS_ENGINE_210=function()
 local e,f=F.scene('C',3)
 F.tick(e,f,0.5)
 assert(e.states[2].manual==nil and e.states[3].manual==nil,'default: automatic')
 local auto=e.commands[2].level
 local m=Drivers.manual(e.drivers,'Driver_2',e.p)
 F.tick(e,f,1/60)
 assert(e.states[2].manual==m and e.states[3].manual==nil,'resolved per car')
 Drivers.set(e.drivers,'Driver_2','lv',60); F.tick(e,f,0.5)
 assert(e.commands[2].level<auto-0.1,'manual level lowers the command')
 e.p.section_general=false; F.tick(e,f,1/60)
 assert(e.states[2].manual==nil,'general off: nothing manual')
 e.p.section_general=true; f.cars[2].name='Someone'; F.tick(e,f,1/60)
 assert(e.states[2].manual==nil,'another driver in this car: automatic')
end
-- Sauvegarde : un réglage changé est écrit dans son propre stockage, hors des profils.
tests.LOCK_DRIVERS_SAVE_210=function()
 local e=F.scene('C',3)
 local a={stores={drivers={list=''}},drivers=e.drivers,dirty=false,dirtyAt=0,lastSave=-math.huge,errors=0}
 Applier.save(a,e.g,e.profiles,10,false,true)
 assert(a.stores.drivers.list=='','nothing changed: nothing written')
 Drivers.manual(e.drivers,'Driver_2',e.p); Drivers.set(e.drivers,'Driver_2','lv',88)
 Applier.save(a,e.g,e.profiles,10,false,true)
 assert(a.stores.drivers.list=='Driver_2=88,'..string.format('%g',e.p.aggressionPct)..','..string.format('%g',e.p.caution) and not e.drivers.dirty,'written')
 Applier.save(a,e.g,e.profiles,20,true,true); assert(not e.drivers.dirty,'replay: untouched')
 -- Reprise des niveaux de Content Manager : niveau d'AC de chaque IA, joueur jamais.
 local d=Drivers.new('')
 -- 2.0.9 (relecture) : IA de cette machine seulement (a.control, posé par src/snapshot.lua) ; pilote en ligne jamais.
 local frame={count=4,cars={{name='Me',player=true,baseLevel=1},{name='A',control=true,baseLevel=0.9*K.levelLift},{name='',control=true,baseLevel=1},{name='Online',control=false,baseLevel=1}}}
 assert(Drivers.fromContentManager(d,frame,e.p)==1 and near(d.map.A.lv,90,1e-9) and d.map.Me==nil and d.map.Online==nil,'Content Manager levels')
end
-- Fenêtre en ligne (promesse à un joueur, Overtake du 9 décembre) : jamais ouverte seule dans les menus ; hors ligne,
-- comme avant.
tests.LOCK_WINDOW_ONLINE_210=function()
 local saved,savedOpen=ac.setWindowOpen,ac.isWindowOpen
 local calls={}
 ac.setWindowOpen=function(id,open) calls[#calls+1]=id..':'..tostring(open) end
 ac.isWindowOpen=function() return false end
 local ok,err=pcall(function()
  local a={onlineSession=true}
  Applier.menu(a,true); assert(#calls==0 and a.menuVisible==true,'online: not opened in the menu')
  Applier.menu(a,false); assert(calls[1]=='main:false','online: leaving the menu closes as before')
  calls={}; a={onlineSession=false}
  Applier.menu(a,true); assert(calls[1]=='main:true','offline: opened in the menu')
  Applier.menu(a,false); assert(calls[2]=='main:false','offline: closed after')
 end)
 ac.setWindowOpen,ac.isWindowOpen=saved,savedOpen
 assert(ok,err)
end
-- Relecture 2.1.0 (B, C, D, F) : noms de Content Manager à suffixe changeant, niveaux de race.ini au-delà de 100 %,
-- caractères spéciaux, table vide sans recherche.
tests.LOCK_DRIVERS_REVIEW_210=function()
 -- B : stockage réel du 9 décembre (« Armin Hahn (101%, 65%) ») et race.ini du lancement suivant (« (100%, 100%) »).
 assert(Drivers.key('Armin Hahn (101%, 65%)')=='Armin Hahn' and Drivers.key('Armin Hahn (100%, 100%)')=='Armin Hahn','CM suffix removed')
 assert(Drivers.key('Team (B)')=='Team (B)' and Drivers.key('X (50%)')=='X (50%)','other brackets kept')
 local d=Drivers.new('Armin Hahn (101%25%2C 65%25)=98.0392,80,1.2;Armin Hahn (104%25%2C 63%25)=90,80,1.2')
 assert(d.errors==0 and d.count==1 and near(d.map['Armin Hahn'].lv,98.0392,1e-6),'old entries migrated, duplicate kept once without error')
 assert(Drivers.find(d,{name='Armin Hahn (100%, 100%)'},{section_general=true})==d.map['Armin Hahn'],'found under the new suffix')
 -- D : apostrophe, guillemets, crochets, accents : écrits en %XX (sauf UTF-8), relus à l'identique.
 local names={"Liam O'Brien",'Zoë "Z" [GT3]','Błażej Gryc','a'..string.char(92)..'b'}
 local s=Drivers.new('')
 for _,n in ipairs(names) do Drivers.manual(s,n,{levelPct=90,aggressionPct=40,caution=2}) end
 local text=Drivers.encode(s.map)
 assert(not text:find("'",1,true) and not text:find('"',1,true) and not text:find('[',1,true) and not text:find(string.char(92),1,true) and text:find('Błażej',1,true),'escaped, UTF-8 kept')
 local back=Drivers.decode(text); for _,n in ipairs(names) do assert(back[n],n) end
 -- C : niveaux de race.ini (au-delà de 100 %) avant a.baseLevel.
 local c=Drivers.new('')
 local frame={count=3,cars={{index=0,name='Me',player=true},{index=1,name='A',control=true,baseLevel=1},{index=2,name='B',control=true,baseLevel=0.95}}}
 assert(Drivers.fromContentManager(c,frame,{levelPct=95,aggressionPct=50,caution=2},{[1]=1.04})==2,'two AI')
 assert(near(c.map.A.lv,104/K.levelLift,1e-9) and near(c.map.B.lv,95/K.levelLift,1e-9),'race.ini level first, AC level otherwise')
 -- F : compte tenu à jour ; table vide : le moteur ne cherche rien.
 assert(c.count==2 and Drivers.auto(c,'A') and c.count==1,'count')
 local e,f=F.scene('C',3); F.tick(e,f,0.2)
 assert(e.drivers.count==0 and e.states[2].manualFor==nil,'empty table: no lookup')
 local m=Drivers.manual(e.drivers,'Driver_2',e.p); F.tick(e,f,1/60)
 assert(e.states[2].manual==m and e.states[2].manualFor=='Driver_2','looked up once')
 Drivers.auto(e.drivers,'Driver_2'); F.tick(e,f,1/60)
 assert(e.states[2].manual==nil,'back to automatic at once')
 Drivers.manual(e.drivers,'Driver_2',e.p); e.p.section_general=false; F.tick(e,f,1/60); e.p.section_general=true; F.tick(e,f,1/60)
 assert(e.states[2].manual==e.drivers.map.Driver_2,'general section ticked again: found again')
end
-- Clignotement signalé par le pilote le 9 décembre (ligne MAIN puis AUTO puis MAIN, niveau 106 % / 88 % sur la piste) :
-- le nom affiché porte le niveau que l'app applique, réécrit chaque seconde (src/engine.lua names) ; le réglage suit le
-- nom de base, sans jamais basculer.
tests.LOCK_DRIVERS_NO_BLINK_210=function()
 local e,f=F.scene('C',3)
 local a=f.cars[2]; a.cmSuffix=true; a.baseName='Armin Hahn'; a.name='Armin Hahn (100%, 100%)'
 F.tick(e,f,1.5)
 local m=Drivers.manual(e.drivers,'Armin Hahn',e.p); Drivers.set(e.drivers,'Armin Hahn','lv',85); Drivers.set(e.drivers,'Armin Hahn','ag',30)
 local flips,names,last=0,{},nil
 for _=1,60 do
  F.tick(e,f,0.5)
  local on=e.states[2].manual==m
  if last~=nil and on~=last then flips=flips+1 end
  last=on; names[a.name]=true
 end
 local n=0; for _ in pairs(names) do n=n+1 end
 assert(n>=1 and a.name~='Armin Hahn (100%, 100%)','scene: the shown name carries the applied level')
 assert(last and flips==0,'manual setting held for 30 s, never dropped')
 assert(Drivers.nameOf(a)=='Armin Hahn' and Drivers.find(e.drivers,a,e.p)==m,'found by base name')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- 2.1.0 (essais du pilote du 10 décembre, journal 08:56 : départ réglé « prudence ×1,00, agressivité ×1,00 », 110 %,
-- bonus de grip ; au premier tour « indice de grip 1.00 -> 0.85 » sur les 21 IA, levée 242 -> 180 km/h ; décisions du
-- pilote) : les freins du premier tour suivent l'agressivité du départ ; défaut (×0,80) = comportement d'avant. Pneus
-- froids : décision revue le même jour (le préréglage Course ne coche pas « Premier tour attentif ») : comme en 2.0.8.1,
-- case cochée ou non (adaptation notée dans tests/LOCKS.md).
tests.LOCK_FIRST_LAP_BOLD_210=function()
 assert(K.startBoldFrom==0.8 and K.coldHintBold==0.95 and K.coldInsideBoldKmh==240 and K.firstLapBrakeCautionBold==1.05 and K.firstLapFollowCautionBold==1.1,'constants')
 assert(C.startBoldness({startAggrMult=0.8})==0 and C.startBoldness({startAggrMult=0.5})==0 and C.startBoldness(nil)==0 and C.startBoldness({})==0,'default and prudent: 0')
 assert(near(C.startBoldness({startAggrMult=0.9}),0.5,1e-9) and C.startBoldness({startAggrMult=1})==1,'0.9: half, 1: full')
 local H=require('tests/host'); H.create(true)
 local writes,notes={},{}
 local was=physics.setAITyresHint; local wasIni=ac.INIConfig.carData
 physics.setAITyresHint=function(index,value) writes[#writes+1]={index=index,value=value} end
 ac.INIConfig.carData=function() return {get=function(_,_,_,fallback) return fallback end} end
 local function hint(mult,care)
  local e,f=F.scene('C',3); local a=Applier.new(); assert(Applier.access(a))
  a.note=function(_,text) notes[#notes+1]=text end
  e.run.startAggrMult=mult; e.run.firstLapCare=care
  f.started=true
  for i=1,3 do F.place(f,i,100*i,150); f.cars[i].lap=0; e.commands[i].active=true end
  f.cars[1].player=true
  local n=#writes; Applier.coldHint(a,f,e)
  local v; for k=#writes,n+1,-1 do if writes[k].index==f.cars[2].index then v=writes[k].value; break end end
  return v,e
 end
 local ok,err=pcall(function()
  local v,e=hint(0.8,true)
  assert(near(v,0.85,1e-9),'default start: 0.85 as before ('..tostring(v)..')')
  local logged=0; for _,text in ipairs(notes) do if text:find('indice de grip 1.00 -> 0.85 jusqu a la ligne (audace du depart 0.00, depart rapide 0.00)',1,true) then logged=logged+1 end end
  assert(logged==2 and e,'log with the boldness ('..logged..')')
  v=hint(1,true); assert(near(v,0.95,1e-9),'most aggressive start: 0.95 ('..tostring(v)..')')
  v=hint(0.9,true); assert(near(v,0.90,1e-9),'half: 0.90 ('..tostring(v)..')')
  v=hint(1,false); assert(near(v,0.95,1e-9),'careful first lap off: cold hint all the same, with the boldness')
  v=hint(0.8,false); assert(near(v,0.85,1e-9),'careful first lap off, default aggression: 0.85 as in 2.0.8.1')
  -- Vrais réglages par défaut : préréglage Course sur les valeurs d'usine (premier tour attentif décoché) : 0,85.
  local e,f=F.scene('C',3); e.profiles.C=C.preset('Course','C',C.defaults('C')); E.changed(e); E.configure(e)
  assert(e.run.firstLapCare==false and e.run.section_start==true and e.run.startAggrMult==0.8,'Course preset: careful first lap unticked')
  local a=Applier.new(); assert(Applier.access(a)); f.started=true
  for i=1,3 do F.place(f,i,100*i,150); f.cars[i].lap=0; e.commands[i].active=true end
  f.cars[1].player=true
  local n=#writes; Applier.coldHint(a,f,e)
  local got; for k=#writes,n+1,-1 do if writes[k].index==f.cars[2].index then got=writes[k].value; break end end
  assert(near(got,0.85,1e-9),'Course preset defaults: cold hint 0.85 as in 2.0.8.1 ('..tostring(got)..')')
  -- Section Départ décochée (agressivité forcée à 1, neutre) : aucune audace.
  e.profiles.C.section_start=false; E.changed(e); E.configure(e)
  assert(e.run.startAggrMult==1 and C.startBoldness(e.run)==0,'start section off: boldness 0')
 end)
 physics.setAITyresHint=was; ac.INIConfig.carData=wasIni
 assert(ok,err)
end
-- Levée à l'intérieur d'une courbe rapide au tour 1 (scène de LOCK_COLD_INSIDE_LIFT_2081) : 180 km/h par défaut, 210 à mi
-- audace, aucune au plus agressif.
tests.LOCK_FIRST_LAP_LIFT_BOLD_210=function()
 local Snapshot=require('src/snapshot')
 local ti,ta=Snapshot.turnInfo,Snapshot.trackAcross
 Snapshot.turnInfo=function() return 1,150,0.46 end
 Snapshot.trackAcross=function(a) return ({[1]=0,[2]=0.60,[3]=0.02})[a.slot or a.index] end
 local function limit(mult)
  local e,f=F.scene('C',3); e.g.offsetSign=-1; if e.runtimeG then e.runtimeG.offsetSign=-1 end
  e.p.startAggrMult=mult; E.changed(e)
  f.started=true
  F.place(f,1,-3000,100); F.place(f,2,100,250); F.place(f,3,100,250,-6)
  for i=1,3 do f.cars[i].lap=0; f.cars[i].slot=i end
  F.tick(e,f,4)
  return e.commands[2].speedLimit
 end
 local ok,err=pcall(function()
  local l=limit(0.8); assert(math.abs(l-180)<0.01,'default: held at 180 km/h ('..l..')')
  l=limit(0.9); assert(math.abs(l-210)<0.01,'half boldness: 210 km/h ('..l..')')
  l=limit(1); assert(l>=K.unlimitedSpeed,'most aggressive: no lift ('..l..')')
 end)
 Snapshot.turnInfo=ti; Snapshot.trackAcross=ta
 assert(ok,err)
end
-- Prudence du premier tour attentif (anticipation des freinages) : ×1,25 par défaut, ×1,05 au plus agressif.
tests.LOCK_FIRST_LAP_ANTICIPATION_BOLD_210=function()
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review210a%.lua$','')
 -- io.lines (io.open est remplacé par l'hôte des tests, réservé au dossier des journaux).
 local parts={}; for line in io.lines(here..'src/director.lua') do parts[#parts+1]=line end; local src=table.concat(parts,'\n')
 assert(src:find('local brakeCaution=K.firstLapBrakeCaution+(K.firstLapBrakeCautionBold-K.firstLapBrakeCaution)*bold',1,true),'brake caution follows the boldness')
 assert(src:find('local followCaution=K.firstLapFollowCaution+(K.firstLapFollowCautionBold-K.firstLapFollowCaution)*bold',1,true),'follow caution follows the boldness')
 assert(src:find('U.lerp(1,brakeCaution,s.flCare)',1,true) and src:find('timeFactor=U.lerp(followCaution,1,',1,true),'used by the careful first lap')
 assert(K.firstLapBrakeCaution==1.25 and K.firstLapFollowCaution==1.3,'default values unchanged')
end
-- Journal complet (règle du pilote du 10 décembre) : relevé des réglages effectifs, puis une ligne par réglage modifié,
-- bonus de grip compris ; réglages pilote par pilote notés.
tests.LOCK_SETTINGS_LOG_210=function()
 local e,f=F.scene('C',3)
 -- 2.0.9 (relecture : curseur glissé, une ligne par image) : relevé regroupé, au plus un par seconde (valeur finale).
 local function settle() for _=1,70 do F.tick(e,f,1/60) end end
 F.tick(e,f,1/60); settle()
 local full=count(e,'reglages effectifs (profil C) 1/')
 assert(full>=1 and full<=2,'full settings written at the start ('..full..')')
 local before=count(e,'reglage modifie')
 e.p.section_globals=true; e.g.useGripBoost=true; e.g.gripPerLevelPct=0.01; E.changed(e); F.tick(e,f,1/60); settle()
 assert(e.runtimeG.useGripBoost==true,'grip bonus applied')
 assert(count(e,'reglage modifie (profil C): g.useGripBoost false -> true')==1,'grip bonus change written')
 assert(count(e,'reglage modifie (profil C): g.gripPerLevelPct 0.004 -> 0.01')==1,'grip per level change written')
 local after=count(e,'reglage modifie'); F.tick(e,f,0.2); assert(count(e,'reglage modifie')==after and after>=before+2,'nothing written without a change')
 Drivers.manual(e.drivers,'Driver_2',e.p); Drivers.set(e.drivers,'Driver_2','lv',88); F.tick(e,f,1/60)
 assert(count(e,'pilote a la main: Driver_2 niveau 88 %')==1,'manual driver written')
 Drivers.auto(e.drivers,'Driver_2'); F.tick(e,f,1/60)
 assert(count(e,'pilote en automatique: Driver_2')==1,'back to automatic written')
end
-- 2.1.0 (lancement du pilote du 10 décembre 09:37 : « preset_session: Course (profil C) » puis p.section_globals=false ;
-- ses réglages de la veille effacés ; décision du pilote : garder ses retouches) : le préréglage de session s'applique,
-- puis chaque réglage retouché à la main dans ce profil est remis ; un préréglage chargé par le pilote les oublie.
tests.LOCK_PRESET_KEEPS_RETOUCHES_210=function()
 local function session(g)
  local e,f=F.scene('C',3); e.g.presetBySession=true; e.g.autoProfile=true; f.configType=3; f.track='test'
  if g then e.g.retouched=g end
  return e,f
 end
 -- Sans retouche : préréglage Course comme avant.
 local e,f=session()
 e.profiles.C.section_globals=true; e.profiles.C.startAggrMult=1
 E.step(e,f,1/60)
 assert(count(e,'preset_session: Course (profil C)')==1,'session preset applied')
 assert(e.profiles.C.section_globals==false and e.profiles.C.startAggrMult==0.8,'no retouch: preset values as before')
 -- Retouches notées : gardées par-dessus le préréglage, journal.
 local g={}; assert(C.retouch(g,'C','section_globals') and C.retouch(g,'C','startAggrMult') and not C.retouch(g,'C','startAggrMult'),'retouches noted once')
 assert(not C.retouch(g,'C','notAKey') and C.retouch(g,'P','levelPct'),'unknown keys refused, per profile')
 assert(g.retouched=='C=section_globals,startAggrMult;P=levelPct','stored text ('..g.retouched..')')
 e,f=session(g.retouched)
 e.profiles.C.section_globals=true; e.profiles.C.startAggrMult=1; e.profiles.C.levelPct=110
 E.step(e,f,1/60)
 assert(count(e,'preset_session: Course (profil C)')==1,'session preset applied')
 assert(e.profiles.C.section_globals==true and e.profiles.C.startAggrMult==1,'retouches kept')
 assert(e.profiles.C.levelPct==C.defaults('C').levelPct,'other settings: preset value')
 assert(count(e,'preset_session: retouches du pilote gardees (profil C): section_globals=true startAggrMult=1')==1,'kept retouches written')
 -- Effacées par un préréglage chargé ou une remise par défaut.
 C.clearRetouches(g,'C',{'startAggrMult'}); assert(g.retouched=='C=section_globals;P=levelPct','section reset: its keys forgotten')
 C.clearRetouches(g,'C'); assert(g.retouched=='P=levelPct','preset loaded: all retouches of the profile forgotten')
 -- Stockage borné et validé.
 local v=C.validateGlobals({retouched='C=a b'}); assert(v.retouched=='','invalid text refused')
 v=C.validateGlobals({retouched='C=startAggrMult'}); assert(v.retouched=='C=startAggrMult','valid text kept')
end
-- 2.1.0 (règle du pilote du 10 décembre : journaux complets ; départs de Slovakia Ring sans place du joueur au journal) :
-- place du joueur au départ et à la fin de chaque tour de course, places gagnées depuis le départ.
tests.LOCK_PLAYER_PLACES_210=function()
 local e,f=F.scene('C',3)
 local a=f.cars[1]; a.position=3; a.lap=0; a.spline=0.98; a.splineValid=true
 f.started=false; E.playerPlaces(e,f,1); assert(count(e,'joueur: place')==0,'before the start: nothing')
 f.started=true; E.playerPlaces(e,f,2)
 assert(count(e,'joueur: place 3 au depart (3 voitures)')==1,'start place')
 a.lap=1; a.spline=0.01; a.position=2; E.playerPlaces(e,f,3)
 assert(count(e,'joueur: tour')==0,'grid behind the line: crossing it at the start is not a lap')
 a.lap=2; a.position=1; E.playerPlaces(e,f,90)
 assert(count(e,'joueur: tour 1 termine, place 1 (+2 places depuis le depart)')==1,'lap 1 done')
 E.playerPlaces(e,f,91); assert(count(e,'joueur: tour 1')==1,'written once')
 -- Relance : nouvelle place de départ.
 f.started=false; E.playerPlaces(e,f,100); f.started=true; a.position=2; a.lap=0; a.spline=0.98; E.playerPlaces(e,f,101)
 assert(count(e,'joueur: place 2 au depart')==1,'restart: start place again')
 -- Hors course : rien.
 local e2,f2=F.scene('P',3); f2.cars[1].position=1; f2.started=true; E.playerPlaces(e2,f2,1); assert(count(e2,'joueur:')==0,'practice: nothing')
end
-- 2.1.0 (demande et décisions du pilote du 10 décembre, audit du départ : à ×1,00, déjà au plus haut, les IA restent
-- lentes au départ) : « Agressivité au départ » jusqu'à ×1,50 ; de ×1,00 à ×1,50, départ rapide : pneus froids vers 1,00,
-- premier virage imposé vers ×1,00, réactions plus vives et moins d'envols manqués (suivi, aspiration, fenêtre et borne
-- d'agressivité du tour 1 : src/director.lua). Défaut ×0,80 : rien ne change.
tests.LOCK_FAST_START_210=function()
 -- 2.1.0p (décision du pilote du 10 décembre) : départ rapide par « Départ des IA » (agressif), « Agressivité au départ »
 -- revenu à ×1,00 au plus ; « Normal » par défaut = comportement d'avant.
 local s,st
 for _,x in ipairs(C.schema) do if x.key=='startAggrMult' then s=x end; if x.key=='startStyle' then st=x end end
 assert(s.max==1 and s.defaults.C==0.8,'aggression at the start back to x1.00 at most, default x0.80')
 assert(st and st.defaults.C=='normal' and st.defaults.J=='normal' and st.defaults.Q=='normal','AI start: normal by default')
 assert(C.startRush({startStyle='normal'})==0 and C.startRush({startStyle='soft'})==0 and C.startRush(nil)==0,'normal and soft: no fast start')
 assert(C.startRush({startStyle='aggressive'})==1 and C.startSoft({startStyle='soft'})==1,'aggressive: full fast start; soft')
 assert(C.startRush({startStyle='aggressive',section_start=false})==0,'start section off: none')
 -- Pneus froids.
 local H=require('tests/host'); H.create(true)
 local writes={}
 local was=physics.setAITyresHint; local wasIni=ac.INIConfig.carData
 physics.setAITyresHint=function(index,value) writes[#writes+1]={index=index,value=value} end
 ac.INIConfig.carData=function() return {get=function(_,_,_,fallback) return fallback end} end
 local function hint(mult)
  local e,f=F.scene('C',3); local a=Applier.new(); assert(Applier.access(a)); a.note=function() end
  e.run.startStyle=mult>1 and 'aggressive' or 'normal'; e.run.startAggrMult=math.min(mult,1); f.started=true
  for i=1,3 do F.place(f,i,100*i,150); f.cars[i].lap=0; e.commands[i].active=true end
  f.cars[1].player=true
  local n=#writes; Applier.coldHint(a,f,e)
  for k=#writes,n+1,-1 do if writes[k].index==f.cars[2].index then return writes[k].value end end
 end
 local ok,err=pcall(function()
  assert(near(hint(1),0.95,1e-9),'x1.00: 0.95 as before')
  local v=hint(1.5); assert(v==nil or near(v,1,1e-9),'x1.50: no grip loss assumed ('..tostring(v)..')')
 end)
 physics.setAITyresHint=was; ac.INIConfig.carData=wasIni
 assert(ok,err)
 -- Réactions et envols manqués (tirages de src/antics.lua).
 local Antics=require('src/antics')
 local function draw(mult)
  local e,f=F.scene('C',24); e.profiles.C.startRealism=true; e.profiles.C.startStyle=mult; E.changed(e)
  for i=1,f.count do f.cars[i].position=i; F.place(f,i,-(10+(i-1)*8),0) end
  F.tick(e,f,1/60)
  local t=Antics.new(); local hi,poor=0,0
  for seed=1,20 do
   Antics.start(t,e,f,e.time,'ac',seed)
   for i=2,24 do hi=math.max(hi,t.react[i] or 0); if t.poor[i] then poor=poor+1 end end
  end
  return hi,poor
 end
 local hi0,poor0=draw('normal'); local hi1,poor1=draw('aggressive')
 assert(hi0>0.3 and poor0>0,'default: reactions up to '..K.anticReactMax..' s and missed starts ('..hi0..', '..poor0..')')
 assert(hi1<=K.rushReactMax+1e-9 and poor1==0,'x1.50: reactions at most '..K.rushReactMax..' s, no missed start ('..hi1..', '..poor1..')')
end
-- 2.1.0 (signalé par le pilote le 10 décembre : 100 % d'agressivité affiché 95 %) : réglage jusqu'à 105 % (1,00 natif,
-- maximum d'AC) ; à 100 % et en dessous, valeurs et plafond 0,95 inchangés.
tests.LOCK_AGGRESSION_105_210=function()
 local s
 for _,x in ipairs(C.schema) do if x.key=='aggressionPct' then s=x end end
 assert(s.max==105 and K.maxAggression==0.95 and K.aggrCeil==1,'105 %, ceiling 1.00, 100 % still 0.95')
 assert(Drivers.bounds.ag[2]==105,'manual drivers up to 105 %')
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review210a%.lua$','')
 local src={}; for line in io.lines(here..'src/director.lua') do src[#src+1]=line end; src=table.concat(src,'\n')
 -- 2.0.9 (relecture : 105 % donnait 0,9975, jamais 1,00) : échelle propre au-delà de 100 % (0,95 à 100 %, 1,00 à 105 %).
 assert(src:find('local aggrMax=max(K.maxAggression,M.aggrNative(pct))',1,true),'ceiling raised only above 100 %')
 assert(near(Director.aggrNative(100),0.95,1e-12) and near(Director.aggrNative(105),1,1e-12) and near(Director.aggrNative(50),0.475,1e-12) and near(Director.aggrNative(102.5),0.975,1e-12),'0.95 at 100 %, 1.00 at 105 %')
end
-- 2.1.0 (signalé par le pilote le 10 décembre : niveau 110 % réglé, 109 % écrit) : un petit écart qui dure est écrit.
tests.LOCK_LEVEL_SETTLES_210=function()
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review210a%.lua$','')
 local src={}; for line in io.lines(here..'src/applier.lua') do src[#src+1]=line end; src=table.concat(src,'\n')
 assert(src:find("if not s[key] then s[key]=now elseif now-s[key]>=K.readbackPeriod then send(a,s,name,index,value,0); s[key]=nil end",1,true),'small lasting gap written')
 assert(src:find("K.levelEpsilon,s.originalLevel,now)",1,true) and src:find("s.originalAggression,now)",1,true) and src:find("K.defaultCaution,now)",1,true),'level, aggression, caution')
end
-- 2.1.0 (demande du pilote du 10 décembre : toutes les IA patinent pareil au départ) : chaque IA dose l'accélérateur
-- selon le patinage de ses roues, adresse tirée par départ ; l'adroite coupe plus tôt et plus fort que la maladroite.
tests.LOCK_LAUNCH_SLIP_210=function()
 local Antics=require('src/antics'); local Snapshot=require('src/snapshot')
 local e,f=F.scene('C',6); e.profiles.C.startRealism=true; e.profiles.C.startStyle='aggressive'; E.changed(e)
 for i=1,f.count do f.cars[i].position=i; F.place(f,i,-(10+(i-1)*8),0) end
 F.tick(e,f,1/60)
 local t=Antics.new()
 Antics.start(t,e,f,e.time,'ac',7)
 local n=0; for i=2,6 do if t.skill[i] then n=n+1; assert(t.skill[i]>=0 and t.skill[i]<=1 and t.lcOn[i],'skill drawn '..i) end end
 assert(n==5,'every AI drawn')
 assert(count(e,'depart: adresse au lancement pour 5 IA')==1,'start line') -- 2.0.9 : ligne renommée (aucun dosage)
 local was=Snapshot.maxWheelSlip
 Snapshot.maxWheelSlip=function() return 8.3*1.6,0.5 end -- 2.1.0p : écart pneu/piste (m/s) à 30 km/h : patinage 1,6
 local ok,err=pcall(function()
  -- 2.1.0r (essai du pilote : le plafond d'accélérateur ralentissait sans réduire le patinage) : patinage seulement mesuré,
  -- jamais de plafond d'accélérateur ; l'adresse passe à l'état de l'IA (adhérence de départ, src/director.lua).
  for i=2,6 do assert(e.states[i].launchSkill==t.skill[i],'skill handed to the director '..i) end
  for i=2,6 do t.react[i]=0; f.cars[i].kmh=30; f.cars[i].speed=30/3.6 end
  for _=1,30 do for i=1,6 do e.commands[i].throttleLimit=nil end; Antics.launch(t,e,f,t.at+0.5,1/60) end
  for i=2,6 do assert((e.commands[i].throttleLimit or 1)==1,'no throttle cap from the wheelspin measure '..i) end
  assert(t.lcMax[2]>1.5,'slip measured')
  -- Départ rapide au plein : encore des maladroites et des moyennes (premier essai : toutes adroites).
  local e2,f2=F.scene('C',24); e2.profiles.C.startRealism=true; e2.profiles.C.startStyle='aggressive'; E.changed(e2)
  for i=1,f2.count do f2.cars[i].position=i; F.place(f2,i,-(10+(i-1)*8),0) end
  F.tick(e2,f2,1/60)
  local t2=Antics.new(); local low,high=0,0
  for seed=1,10 do Antics.start(t2,e2,f2,e2.time,'ac',seed); for i=2,24 do if t2.skill[i] then if t2.skill[i]<0.67 then low=low+1 else high=high+1 end end end end
  assert(low>=0.25*(low+high) and high>=0.4*(low+high),'x1.50: variety kept ('..low..' below 0.67, '..high..' above)')
  -- Fin : 100 km/h atteints, ligne du journal, plus de plafond.
  f.cars[2].kmh=K.launchEndKmh+1; e.commands[2].throttleLimit=nil
  Antics.launch(t,e,f,t.at+3,1/60)
  assert(not t.lcOn[2] and (e.commands[2].throttleLimit or 1)==1,'released at 100 km/h')
  assert(count(e,'depart: patinage, ')>=1,'per-AI line')
  -- Départ lancé : pas de dosage.
  Antics.start(t,e,f,e.time,'roll',3)
  for i=2,6 do assert(not t.lcOn[i],'rolling start: none') end
  for i=2,6 do assert(e.states[i].launchSkill==nil,'rolling start: previous skill forgotten') end
 end)
 Snapshot.maxWheelSlip=was
 assert(ok,err)
end
-- 2.1.0p (demande du pilote du 10 décembre : « même si l'attente au départ est à 0 ou 2 secondes, il faut quand même
-- qu'il gère ce départ ») : le dosage du patinage (src/antics.lua) ne lit jamais l'attente au départ, et la commande de
-- chaque IA est active avant l'état d'attente (IDLE) : l'accélérateur est écrit dès le feu vert, quelle que soit l'attente.
tests.LOCK_LAUNCH_ANY_DELAY_210=function()
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review210a%.lua$','')
 local function read(f) local parts={}; for line in io.lines(here..f) do parts[#parts+1]=line end; return table.concat(parts,'\n') end
 local antics,director=read('src/antics.lua'),read('src/director.lua')
 assert(not antics:find('startDelay',1,true),'launch metering never reads the start wait')
 local active=director:find(' cmd.active=true; cmd.brake=0',1,true)
 local idle=director:find("if profile=='C' and (not frame.started or elapsed<p.startDelay)",1,true)
 assert(active and idle and active<idle,'command active before the start wait (IDLE)')
 local applier=read('src/applier.lua')
 assert(applier:find("local wanted=(cmd.throttleLimit or 1)<1 or",1,true),'a throttle cap alone makes the car driven')
end
-- 2.1.0p (décisions du pilote du 10 décembre) : « Normal » = comportement d'avant (aucun dosage, aucune adhérence en
-- plus) ; « Agressif » : adhérence en plus de la ligne, rendue à 100 km/h ou au premier freinage.
tests.LOCK_START_STYLE_210=function()
 local Antics=require('src/antics')
 local function scene(style)
  local e,f=F.scene('C',6); e.profiles.C.startRealism=true; e.profiles.C.startStyle=style; E.changed(e)
  for i=1,f.count do f.cars[i].position=i; F.place(f,i,-(10+(i-1)*8),0) end
  F.tick(e,f,1/60); return e,f
 end
 local e,f=scene('normal'); local t=Antics.new(); Antics.start(t,e,f,e.time,'ac',5)
 for i=2,6 do assert(not t.lcOn[i] and t.skill[i]==nil,'normal: no metering '..i) end
 assert(count(e,'depart: adresse au lancement')==0,'normal: no launch skill line') -- 2.0.9 : ligne renommée
 e,f=scene('soft'); t=Antics.new(); Antics.start(t,e,f,e.time,'ac',5)
 local n=0; for i=2,6 do if t.lcOn[i] then n=n+1 end end; assert(n==5,'soft: metering')
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review210a%.lua$','')
 local parts={}; for line in io.lines(here..'src/director.lua') do parts[#parts+1]=line end; local src=table.concat(parts,'\n')
 -- 2.0.9 (relecture : après un tour de formation, p.raceStart vaut 'formation' et le départ est lancé) : vrai départ arrêté
 -- seulement (e.launchStanding).
 assert(src:find("if (rush>0 or soft>0) and standing and elapsed>=0 and elapsed<K.launchGripMax+K.launchGripFade then",1,true) and src:find("local standing=frame.started and e.launchStanding==true",1,true),'soft or aggressive standing start only')
 assert(src:find("local grip=rush>0 and K.launchGripPct*(K.launchGripMinShare+(1-K.launchGripMinShare)*skill) or -K.softGripCut*(1-skill)",1,true),'grip by skill: aggressive +8 to +20 %, soft 0 to -8 %')
 -- 2.1.0r (essai du pilote : adhérence rendue à 0 km/h, frein tenu sur la grille) : freinage compté seulement lancé.
 -- 2.1.0s (essai du pilote : adhérence rendue à 55 km/h par un freinage dans le trafic) : jamais pour un freinage.
 assert(src:find("if not s.lgEnd and (a.kmh>=K.launchEndKmh or M.nextPointNear(e,s,a,frame,now,K.rushBrakeLead) or elapsed>=K.launchGripMax) then s.lgEnd=elapsed; s.lgKmh=a.kmh end",1,true),'released at 100 km/h, near the first braking point or the limit')
 assert(src:find("return s.np<math.huge and s.np<=max(a.speed,1)*lead",1,true),'braking point near: same rule (2.0.9 : one shared helper)')
 -- Pleine accélération jusqu'au premier virage : prudence au plus bas, agressivité au plafond, sauf danger au radar.
 assert(src:find("if not danger then caution=min(caution,K.rushCaution); aggression=max(aggression,aggrMax) end",1,true) and K.rushCaution==0.5,'full throttle to the first corner')
 assert(K.launchGripPct==0.25 and K.launchGripMinShare==0.4 and K.softGripCut==0.05,'+10 to +25 %, -5 % (2.1.0w)')
end
-- 2.1.0s (demande du pilote du 10 décembre : une IA bien partie derrière une IA mal partie déboîte tout de suite, radar
-- latéral vérifié, jusqu'au bord utilisable, dans les trois modes de départ).
tests.LOCK_START_DODGE_210=function()
 local e,f=F.scene('C',4); f.started=true; e.fl=nil
 local g={offsetSign=-1}
 local function car(w)
  local a=f.cars[2]
  a.leftWidth,a.rightWidth,a.leftAhead,a.rightAhead,a.leftAhead2,a.rightAhead2=w,w,w,w,w,w
  a.width=1.9; a.length=4.5; a.kmh=60; a.speed=60/3.6; a.splineLatValid=true; a.splineLat=0; a.name='A'
  f.cars[3].width=1.9; f.cars[3].name='B'; f.cars[4].width=1.9
  return a
 end
 local function fresh()
  local s=e.states[2]; s.offset=0; s.zone={maxOffset=1}; s.sdKey=nil; s.sdOn=false; s.lane=0; s.laneActive=false; return s
 end
 local function row(extra,left,right)
  local r={count=1,front=1,left=left or false,right=right or false,neighbors={{index=3,long=10,lat=0,gap=5.5,sa=20}}}
  if extra then r.count=2; r.neighbors[2]=extra end
  return r
 end
 local function run(a,s,r,t0) Director.startDodge(e,s,a,r,g,f,t0,2,3,0); return Director.startDodge(e,s,a,r,g,f,t0+0.25,2,3,0) end
 -- Piste large : déboîte à côté de la voiture lente (2,7 m), jamais avant sdArm s.
 local a=car(6); local s=fresh()
 assert(Director.startDodge(e,s,a,row(),g,f,100,2,3,0)==nil,'armed first')
 local off=Director.startDodge(e,s,a,row(),g,f,100.25,2,3,0)
 assert(off and near(math.abs(off),2.7/6,1e-6) and s.sdOn and s.laneActive,'pulls out beside the slow car ('..tostring(off)..')')
 -- Côté +1 occupé (voisine à côté) : l'autre côté.
 s=fresh(); off=run(a,s,row({index=4,long=0,lat=-2.5,gap=-4,sa=0},false,true),200)
 assert(off and s.sdSide==-1,'the free side')
 -- Les deux côtés occupés : rien.
 s=fresh(); off=run(a,s,row({index=4,long=0,lat=-2.5,gap=-4,sa=0},true,true),300)
 assert(off==nil and not s.sdOn,'both sides taken: stays')
 -- Voiture qui arrive vite de l'arrière sur le trajet : ce côté refusé.
 s=fresh(); off=run(a,s,row({index=4,long=-12,lat=-2.7,gap=7.5,sa=40}),400)
 assert(off and s.sdSide==-1,'car coming from behind on that side: other side')
 -- Piste étroite (2,5 m de chaque côté) : pas la place.
 a=car(2.5); s=fresh(); off=run(a,s,row(),500)
 assert(off==nil,'narrow track: no room')
 -- Rapprochement faible : rien.
 a=car(6); s=fresh(); local slow=row(); slow.neighbors[1].sa=5
 assert(run(a,s,slow,600)==nil,'not closing fast enough')
 -- Abandon : une voiture entre dans le trajet.
 s=fresh(); off=run(a,s,row(),700); assert(s.sdOn,'started')
 s.offset=0.1
 local back=Director.startDodge(e,s,a,row({index=4,long=3,lat=-s.sdSide*1.5,gap=-1.5,sa=0}),g,f,701,2,3,0)
 assert(back==0.1 and not s.sdOn and not s.laneActive,'path closed: line held, episode over')
 -- Fin une fois passée.
 s=fresh(); off=run(a,s,row(),800); assert(s.sdOn,'started again')
 local passed={count=1,front=0,left=false,right=false,neighbors={{index=3,long=-6,lat=2.7,gap=1.5,sa=-20}}}
 assert(Director.startDodge(e,s,a,passed,g,f,802,2,5,0)==nil and not s.sdOn and s.lane==0,'passed: back to normal driving')
 -- Au premier freinage lancé : fini.
 s=fresh(); off=run(a,s,row(),900); assert(s.sdOn,'started a third time')
 assert(Director.startDodge(e,s,a,row(),g,f,901,2,5,0.5)==nil and not s.sdOn,'first braking: over')
end
-- 2.1.0s (décisions du pilote du 10 décembre : en course, jamais lâcher l'accélérateur à cause d'un adversaire ; bloquée,
-- lever de pied à 1,5 s ; dépassements jusqu'au bord ; air sale gardé).
tests.LOCK_RACE_NO_LIFT_210=function()
 local a={leftWidth=6,rightWidth=6,leftAhead=6,rightAhead=6,leftAhead2=6,rightAhead2=6,width=1.9}
 local g={offsetSign=-1}
 assert(Director.sideOpen({left=false,right=false},a,g),'free side with room: open')
 assert(Director.sideOpen({left=true,right=false},a,g),'one side taken, the other free: open')
 assert(not Director.sideOpen({left=true,right=true},a,g),'both sides taken: blocked')
 local narrow={leftWidth=2,rightWidth=2,leftAhead=2,rightAhead=2,leftAhead2=2,rightAhead2=2,width=1.9}
 assert(not Director.sideOpen({left=false,right=false},narrow,g),'no room to the edge: blocked')
 -- Bord des dépassements : place réelle moins une demi-voiture et 1 m (6 m : (6 - 0,95 - 1) / 6).
 assert(near(Director.passEdgeBound(a,true),(6-0.95-1)/6,1e-9),'overtake up to 1 m from the edge')
 local wide={leftWidth=12,rightWidth=12,leftAhead=12,rightAhead=12,leftAhead2=12,rightAhead2=12,width=1.9}
 assert(near(Director.passEdgeBound(wide,true),(6-0.95-1)/12,1e-9),'side announced over 6 m counted as 6 m (run-off)')
 assert(K.raceNoLift and K.raceWarnTTC==1.5 and K.passToEdge and K.passEdge==1,'constants')
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review210a%.lua$','')
 local parts={}; for line in io.lines(here..'src/director.lua') do parts[#parts+1]=line end; local src=table.concat(parts,'\n')
 assert(src:find("if not launch and not straightRun and not passFree and not straightFree and not sideOpen then",1,true),'following caution only when blocked')
 assert(src:find("local sideOpen=K.raceNoLift and profile=='C' and frame.started and not s.yellow and not e.incidents.neutral and not e.incidents.red",1,true),'race only, never under flags')
 -- 2.0.9 (verrous LOCK_BRAKING_DIVE_163 et LOCK_PUSH_BRAKE_IN_FILE_208) : jamais en freinage ni près du point de freinage.
 assert(src:find("and ownBrake<=K.ruleBrake and not M.nextPointNear(e,s,a,frame,now,K.overlapYieldBrakeLead) and M.sideOpen(row,a,g,s)",1,true),'never while braking or near the braking point')
 assert(src:find("and ownBrake<=K.ruleBrake and not M.nextPointNear(e,s,a,frame,now,K.overlapYieldBrakeLead) -- 2.0.9 : jamais en freinage",1,true),'warning caution: same rule')
 -- 2.0.9 (relecture) : place mesurée depuis la position de l'IA (décalage en cours), bornée par la zone des stands.
 local s0={offset=0,zone={maxOffset=1}}
 assert(Director.sideOpen({left=false,right=true},a,g,s0),'centre, one side free: open')
 assert(not Director.sideOpen({left=false,right=true},a,g,{offset=0,zone={maxOffset=0.2}}),'pit zone: no room past its bound')
 local far={offset=0.7,zone={maxOffset=1}}
 local openRight=Director.sideOpen({left=true,right=false},a,g,far); local openLeft=Director.sideOpen({left=false,right=true},a,g,far)
 assert(openRight~=openLeft,'already near one edge: only the other side has room')
 assert(src:find("if K.passToEdge and passStates[s.state] then bound=max(bound,min(passEdgeBound(a,toRight),s.zone and s.zone.maxOffset or 1)) end",1,true),'overtakes up to the edge, pit zone kept')
end
-- 2.1.0u (journal du pilote du 10 décembre : levers de pied du radar en courbe derrière une voiture plus lente, aucun
-- déboîtement ; décision : peloton au niveau du meilleur pendant le départ agressif).
tests.LOCK_RUSH_FULL_210=function()
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review210a%.lua$','')
 local parts={}; for line in io.lines(here..'src/director.lua') do parts[#parts+1]=line end; local src=table.concat(parts,'\n')
 -- 2.0.9 (relecture) : jamais pour un obstacle presque arrêté, trop près, une voiture qui cale, sous drapeau ou en évitement.
 assert(src:find("local rushKeep=s.startFree and (lift or radarTarget>0) and closeTTC>=K.flGuardTTC and close.sa<K.radarStraightObstacleKmh and close.gap>=K.flZoneGap",1,true)
  and src:find("and not H.bogging(e,close.index,now) and not s.yellow and not e.incidents.neutral and not e.incidents.red and s.state~='AVOID' and M.sideOpen(row,a,g,s)",1,true),'no radar lift while a side is free at the aggressive and normal starts')
 -- 2.1.0v (décisions du pilote) : Normal à mi-chemin (radar seulement), Doux plus prudent, sans déboîtement.
 assert(src:find("else s.startFree=soft==0; s.rushFree=rush>0; s.softFree=soft>0 end",1,true),'one window, three starts')
 assert(src:find("if s.softFree then caution=caution*(1+K.softCautionAdd) end",1,true) and K.softCautionAdd==0.15,'soft: more caution')
 assert(src:find("if close and s.softFree then closeTTC=closeTTC/(1+K.softRadarLead) end",1,true) and K.softRadarLead==0.3,'soft: radar earlier')
 assert(src:find("if s.sdPast or flag or s.softStyle then s.sdArmAt=nil; return nil end",1,true),'soft: no pull-out (2.0.9 : whole start, flags too)')
 -- 2.0.9 (décision du pilote : section Départ décochée = rien, comme en 2.0.8.1).
 assert(C.startNormal({startStyle='normal'})==1 and C.startNormal({section_start=false,startStyle='aggressive'})==0 and C.startNormal({section_start=false,startStyle='normal'})==0 and C.startNormal({startStyle='soft'})==0 and C.startNormal({startStyle='aggressive'})==0,'normal style')
 assert(src:find("if rushKeep then lift=false; radarTarget=0; cmd.throttleLimit=rushThrottle;",1,true),'throttle given back')
 assert(src:find("if s.rushFree and startOk and (s.rushBase or 0)>0 and (e.rushTop or 0)>0 then level=level*max(1,e.rushTop/s.rushBase)*(1+K.rushLevelAdd) end",1,true) and K.rushLevelAdd==0.02,'field at the best level, +2 %')
 assert(src:find("local startOk=not s.yellow and not e.incidents.neutral and not e.incidents.red and s.state~='AVOID'",1,true),'2.0.9 : never under flags or while avoiding')
 assert(src:find("if s.startFree and startOk and not s.rushFree and not ((s.radarBrake or 0)>0) and not firstLap then caution=caution*(1-K.normalCautionCut); aggression=aggression*(1+K.normalAggrAdd) end",1,true) and K.normalAggrAdd==0.15 and K.normalCautionCut==0.1,'normal: a little bolder')
 assert(src:find("elseif profile=='C' and frame.started and e.launchStanding==true and elapsed<K.sdMax and not s.sdPast and (s.state=='DRIVE' or s.state=='IDLE' or s.state=='CALM') then",1,true),'pull-out searched after the start window')
 -- Déclencheur après la fenêtre : point de freinage proche = plus de déboîtement jusqu'au départ suivant.
 local e={stats={},startedAt=1,launchAt=0,fl=nil,incidents={}} -- 2.0.9 : drapeaux lus (moteur : toujours présents)
 local s={offset=0,lane=0,laneActive=false,state='DRIVE'}
 local a={leftWidth=6,rightWidth=6,leftAhead=6,rightAhead=6,leftAhead2=6,rightAhead2=6,width=1.9,length=4.5,kmh=150,speed=41.7,splineLat=0,splineLatValid=true,name='A'}
 local f={index=2,gap=10,sa=25,lat=0,long=10,alongside=false}
 local row={count=1,neighbors={f},front=1,back=0,left=false,right=false}
 local frame={started=true,cars={[2]={width=1.9,name='B',pos={x=0,y=0,z=0}}},count=2,length=5000}
 local ok=pcall(Director.startDodge,e,s,a,row,{offsetSign=-1},frame,10,1,8,0)
 assert(ok,'trigger runs after the start window')
end
return tests
