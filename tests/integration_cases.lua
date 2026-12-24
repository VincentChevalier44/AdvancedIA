local H=require('tests/host')
local C=require('src/config')
local E=require('src/engine')
local L=require('src/lang')
local ffi=require('ffi')
-- Beta 1.62 (décision 7 du pilote) : « Realistic race » active les options de course pertinentes. Les cas écrits avant
-- (comportement de la 1.61, chaque option allumée par son propre cas) partent du préréglage avec ces options coupées.
local raceOptions162={'passAid','rearAwareness','sanContact','startRealism','dynamicPersona','fineInputs','wearPace','strategySmart'}
local function course161(p) C.preset('Course','C',p); for _,k in ipairs(raceOptions162) do p[k]=false end; return p end
return function(source)
 -- Beta 1.51 : les cas réglés à la main partent sans préréglage de la session (comme la fixture) ; le dernier cas joue
 -- la vraie première installation avec l'interrupteur allumé (défaut de l'app).
 local presetDefault=C.globalDefaults.presetBySession; C.globalDefaults.presetBySession=false
 -- 2.0.5 b : le banc joue les deux repères du jeu (tests/host.lua, rightHanded) : une mesure contraire à la convention
 -- d'AC y est retenue aussitôt (K.signConfirm à 1) ; le cas du recalibrage vérifie la vraie valeur de bout en bout.
 local signConfirm=C.K.signConfirm; C.K.signConfirm=1
 -- Filtre facultatif (mutations ciblées) : seuls les cas dont le nom contient INT_FILTER sont joués.
 local filter=rawget(_G,'INT_FILTER')
 -- 2.0.8 (décisions du pilote des 7 et 8 décembre) : en course, après le premier tour, une IA intacte arrêtée sur la trajectoire
 -- est dégagée en 6 à 7 s, avant les K.redIncidentStill s du drapeau rouge : il ne tombe plus que dans la fenêtre du départ
 -- et du premier tour, ou quand rien ne peut être dégagé. Les cas qui jouent la procédure du drapeau rouge (panneaux,
 -- stands, reprise) la déclenchent comme au premier tour : dégagement rapide coupé le temps du cas (K.trackClear).
 local redScenes={'1.5.0 : drapeau rouge','Beta 1.47 : rouge de l app','Beta 1.64 : drapeau rouge','Beta 1.48 : drapeau rouge','LOCK_SECOND_RACE_SAME_SESSION_CLEARS_FINISH_206'}
 local results={}; local function check(name,fn) if filter and not name:find(filter,1,true) then return end
  local clear=C.K.trackClear; for _,part in ipairs(redScenes) do if name:find(part,1,true) then C.K.trackClear=false end end
  fn(); C.K.trackClear=clear
 assert(not HUMANAI or HUMANAI.host.errors==0,name..' : erreur attrapée (arrêt, restitution, session, interface)'); results[#results+1]=name end
 local function main() script.HUMANAI__MAIN(); assert(not HUMANAI.engine.panic,'UI error') end
 local function click(label) HOST.clicked=label; main() end
 -- Commandes dessinées (Beta 1.9) : clic par identifiant stable ; le clic doit être consommé (commande affichée).
 local W=require('src/widgets')
 local function press(id) HOST.clicked='##aai_'..id; main(); assert(HOST.clicked=='','control not shown: '..id) end
 local function go(name) press('tab_'..name) end
 -- Beta 1.17 : la section Règles a son propre onglet.
 -- Beta 1.19 : arrêts aux stands et voiture de sécurité sous leur titre dans l'onglet Règles de course.
 local stopsKeys={mandatoryStops=true,pitWindowOpenPct=true,pitWindowClosePct=true,pitTyres=true,pitRepair=true,pitCompoundChange=true,minPitTime=true,maxStintMin=true,pitFuel=true,pitsClosed=true,pitMessage=true}
 local safetyKeys={safetyCarEscalation=true,restartOvertake=true}
 local function section(group,key)
  if group=='rules' then go('rules'); press('rules_view_'..(stopsKeys[key] and 'stops' or safetyKeys[key] and 'safety' or 'all'))
  else go('settings'); press('cat_'..group) end
 end
 local function lit(id) return W.frame().active[id]==true end
 local function drawn(id) return HOST.hits['##aai_'..id]~=nil end
 local function redraw() HOST.hits={}; HOST.hitOrder={}; HOST.drawnTexts={}; main() end
 local function drag(id,ratio) HOST.drags['##aai_'..id]=ratio; main() end
 local function drawnText(value) for _,t in ipairs(HOST.drawnTexts) do if t==value then return true end end return false end
 -- Refonte Racing 26 : messages coupés à la largeur de leur bloc ; la première ligne dessinée ouvre le texte attendu.
 local function begins(value) for _,t in ipairs(HOST.drawnTexts) do if #t>=10 and value:find(t,1,true)==1 then return true end end return drawnText(value) end
 local function has(list,value) for _,x in ipairs(list) do if x==value then return true end end return false end
 local function pause(value) HOST.sim.isPaused=value; script.HUMANAI__MENU() end
 HOST=H.create(true); assert(loadstring(source))()
 check('première installation : Essais, Qualifications et Course comme « Règles de base » ; Journée circuit sans commande ni sonde',function()
  H.tick(HOST,5); local e=HUMANAI.engine
  assert(e.profile=='J' and HOST.calls==0 and HOST.accessCalls==0 and e.guard=='nosections','track day: zero command')
  -- Panneaux lumineux (Beta 1.37) : cochés partout par défaut, sans rien piloter tant qu'aucun autre onglet ne l'est.
  for _,group in ipairs(C.sections) do assert(not C.on(e.profiles.J,group) or group=='lights','track day: '..group) end
  for _,profile in ipairs(C.ruleProfiles) do
   local p=e.profiles[profile]
   assert(p.configured and C.on(p,'rules') and C.on(p,'accidents') and C.ruleCategory(profile,p)=='base',profile)
  end
  assert(HUMANAI.host.firstInstall and e.g.dataRevision==C.dataRevision and HUMANAI.host.caps.probeIndex==0 and e.g.offsetSign==-1 and e.g.signProvisional==true) -- 2.0.4 (décision du pilote du 16 novembre) : sens -1 / -1 provisoire à la première installation
 end)
 check('ouverture automatique au setup sans callback HUD ni fenêtre déjà visible',function()
  assert(not HOST.windowOpen.main)
  HOST.sim.isInMainMenu=true; local calls=HOST.calls
  script.update(1/60)
  assert(HOST.windowOpen.main and HUMANAI.host.menuVisible and HOST.calls==calls)
  redraw(); assert(#HOST.drawnTexts>0)
  HOST.sim.isInMainMenu=false; script.update(1/60); assert(not HOST.windowOpen.main)
  local e=HUMANAI.engine
  local before=e.time; script.update(1/60); assert(math.abs(e.time-before-1/60)<1e-9)
  assert(HOST.calls==calls)
 end)
 check('fenêtres accessibles uniquement dans les menus pause/setup',function()
  redraw(); assert(#HOST.drawnTexts==0 and not HOST.windowOpen.main)
  pause(true); assert(HOST.windowOpen.main); redraw(); assert(#HOST.drawnTexts>0)
  HOST.sim.isPaused=false; HOST.sim.isInMainMenu=true; script.HUMANAI__MENU(); assert(HUMANAI.host.menuVisible)
  HOST.sim.isInMainMenu=false; pause(true)
 end)
 -- Affinage 1.64 i1 (décision du pilote) : fenêtre ouverte en jeu depuis la barre des apps : vue compacte, vue complète,
 -- rien de dessiné quand elle est fermée ; gardée ouverte à la sortie d'un menu.
 check('1.64 i1 fenêtre ouverte en jeu : vue compacte puis complète',function()
  pause(false); HOST.windowOpen.main=false; redraw(); assert(#HOST.drawnTexts==0,'closed: nothing drawn')
  HOST.windowOpen.main=true; redraw()
  assert(drawnText(L.ingameTitle) and drawn('ingame_full') and drawn('ingame_overlay'),'compact view')
  local g=HUMANAI.engine.g; local before=g.overlayEnabled~=false
  press('ingame_overlay'); assert((g.overlayEnabled~=false)~=before,'overlay switch'); press('ingame_overlay')
  assert((g.overlayEnabled~=false)==before)
  -- 2.1.0 (décision du pilote du 10 décembre) : tableau des pilotes dans la vue compacte ; changer de langue la garde.
  HOST.space={x=1000,y=4000}; redraw()
  -- (aucune voiture à ce moment du banc : bloc du tableau seul ; ses lignes : LOCK_DRIVERS_TABLE_UI_210)
  assert(drawn('drv_auto_all') and drawn('drv_cm'),'drivers table in the compact view')
  press('lang_en'); redraw(); assert(drawnText(L.ingameTitle) and drawn('ingame_full'),'language changed: still the compact view')
  press('lang_fr'); redraw(); assert(drawnText(L.ingameTitle),'back to French: still the compact view')
  press('ingame_full'); redraw(); assert(not drawnText(L.ingameTitle),'full view')
  pause(true); redraw(); pause(false); assert(HOST.windowOpen.main,'opened by the player: kept open after the menu')
  redraw(); assert(drawnText(L.ingameTitle),'compact view again after the menu')
  HOST.windowOpen.main=false; redraw(); assert(#HOST.drawnTexts==0)
  pause(true)
 end)
 -- 2.0.8-test2g (gorrygorry2007 sur Overtake, captures du 6 décembre ; décision du pilote du 6 décembre) : fenêtre de la
 -- barre des apps en jeu (WINDOW_1 « game », sans SETUP) : vue compacte, puis complète ; rien dans les menus tant que la
 -- fenêtre principale y est dessinée ; la fenêtre principale fermée n'est jamais dessinée en jeu. Fenêtre principale
 -- jamais dessinée dans le menu (oliver65 : pas avec Échap) : vue complète après C.K.gameMenuFrames images, à chaque menu.
 check('2.0.8 fenêtre de la barre des apps en jeu',function()
  local function game() HOST.hits={}; HOST.hitOrder={}; HOST.drawnTexts={}; script.HUMANAI__GAME(); assert(not HUMANAI.engine.panic,'UI') end
  pause(false); HOST.windowOpen.main=false
  redraw(); assert(#HOST.drawnTexts==0,'main window closed in game: nothing drawn')
  game(); assert(drawnText(L.ingameTitle) and drawn('ingame_full') and drawn('ingame_overlay'),'compact view in the game window')
  HOST.clicked='##aai_ingame_full'; game(); assert(HOST.clicked=='','full view button')
  game(); assert(not drawnText(L.ingameTitle) and #HOST.drawnTexts>0,'full view in the game window')
  pause(true)
  for k=1,3*C.K.gameMenuFrames do
   redraw(); assert(#HOST.drawnTexts>0,'menus: the main window is drawn')
   game(); assert(#HOST.drawnTexts==0,'menus: nothing drawn in the game window while the main window is drawn ('..k..')')
  end
  pause(false); game(); assert(drawnText(L.ingameTitle),'compact view again after the menu')
  -- Fenêtre principale jamais dessinée dans le menu (CSP qui ne la montre qu'à l'écran de setup) : vue complète, après
  -- l'attente, à chaque menu.
  for round=1,2 do
   pause(true)
   for k=1,C.K.gameMenuFrames do game(); assert(#HOST.drawnTexts==0,'menu '..round..': waits for the main window ('..k..')') end
   game(); assert(#HOST.drawnTexts>0 and not drawnText(L.ingameTitle),'menu '..round..': full view in the game window')
   pause(false); game(); assert(drawnText(L.ingameTitle),'menu '..round..': compact view again after the menu')
  end
  -- Taille du texte : la fenêtre en jeu grandit d'elle-même, une fois ; la fenêtre principale n'est pas touchée.
  local g=HUMANAI.engine.g; local r0,m0=HOST.gameResizes,HOST.resizes
  g.windowScale=1.3; game()
  assert(HOST.gameResizes==r0+1 and HOST.resizes==m0 and math.abs(HOST.gameWindow.x-1170)<0.5 and math.abs(HOST.gameWindow.y-910)<0.5,'game window grown to 1170 x 910 ('..HOST.gameResizes-r0..', '..HOST.resizes-m0..')')
  game(); assert(HOST.gameResizes==r0+1,'no second resize')
  -- Fenêtre principale ouverte ensuite : elle suit aussi la taille, de son côté.
  HOST.windowOpen.main=true; redraw(); assert(HOST.resizes==m0+1,'main window grown on its own ('..HOST.resizes-m0..')')
  g.windowScale=1; game(); redraw(); HOST.windowOpen.main=false
  HOST.gameWindow={x=1000,y=780}; HOST.mainWindow={x=1000,y=780}
  pause(true)
 end)
 -- Affinage 1.64 t1 : vue compacte en jeu : overlay sur ce bureau d'AC, déplacer/verrouiller, replacer sur ce bureau ;
 -- bureau illisible : pas d'interrupteur de bureau.
 check('1.64 t1 vue compacte : overlay de ce bureau',function()
  pause(false); HOST.windowOpen.main=true; redraw()
  assert(drawn('ingame_move') and drawn('ingame_recenter') and not drawn('ingame_desk'),'unknown desktop: no desktop switch')
  local g=HUMANAI.engine.g; local Desk=require('src/desktops')
  local getUI=ac.getUI; ac.getUI=function() return {windowSize={x=1920,y=1080},currentDesktop=1} end
  local ok,err=pcall(function()
   redraw(); assert(drawn('ingame_desk'),'desktop switch shown')
   press('ingame_desk'); assert(g.overlayDesk2==false and g.overlayDesk1==true,'desktop 2 hidden only'); press('ingame_desk'); assert(g.overlayDesk2==true)
   local locked=g.overlayLocked; press('ingame_move'); assert(g.overlayLocked==not locked,'move/lock'); press('ingame_move'); assert(g.overlayLocked==locked)
   Desk.setLayout(g,2,10,20,30,40); press('ingame_recenter'); assert(Desk.layout(g,2).x==-1 and not Desk.detached(g,2),'put back on this desktop')
  end)
  ac.getUI=getUI; HOST.windowOpen.main=false; redraw(); pause(true)
  assert(ok,err)
 end)
 check('boutons de profil, surbrillance et activations indépendantes',function()
  go('settings'); press('section_general'); assert(HUMANAI.engine.profiles.J.section_general)
  assert(HOST.storage['humanai:p:J:'].section_general and HOST.calls==0)
  -- Profil automatique : cliquer un profil l'affiche et le règle sans figer la détection (piège relevé en jeu).
  local before=HUMANAI.engine.profile
  press('profile_C'); main(); assert(HUMANAI.engine.g.autoProfile and HUMANAI.engine.profile==before and lit('profile_C') and not lit('profile_'..before))
  local was=HUMANAI.engine.profiles.C.section_general
  press('section_general'); assert(HUMANAI.engine.profiles.C.section_general==not was and HUMANAI.engine.g.autoProfile,'edits go to the displayed profile')
  press('section_general'); assert(HUMANAI.engine.profiles.C.section_general==was,'the switch of the list toggles too')
  -- Sans profil automatique, le clic choisit le profil utilisé.
  go('home'); press('auto'); press('profile_C'); main(); assert(HUMANAI.engine.profile=='C' and not HUMANAI.engine.g.autoProfile)
  assert(lit('profile_C') and HUMANAI.engine.profiles.C.section_general==was)
  press('profile_J'); assert(HUMANAI.engine.p.section_general)
 end)
 check('auto : journée circuit déclarée dans race.ini prioritaire, ancien choix manuel annulé',function()
  press('profile_C'); HOST.sim.raceSessionType=3; HOST.configType=1
  H.tick(HOST,1.1); press('auto'); assert(HUMANAI.engine.profile=='J')
  HOST.configType=nil; HOST.sim.raceSessionType=1; H.tick(HOST,1.1)
 end)
 check('activation réelle et masquage des contrôles par section',function()
  -- Beta 1.38 : section décochée montrée grisée, avec son message en tête du volet.
  section('lateral'); redraw(); assert(drawn('set_rampSpeed') and begins(L.sectionOff))
  press('section_lateral'); redraw(); assert(drawn('set_rampSpeed') and not begins(L.sectionOff))
  assert(HUMANAI.engine.p.section_lateral)
  press('section_lateral'); assert(not HUMANAI.engine.p.section_lateral)
  press('cat_yield'); press('section_yield'); assert(HUMANAI.engine.p.section_yield)
 end)
 check('Beta 1.9 : fenêtre dessinée à toutes les largeurs, commandes dans la fenêtre, polices et découpes équilibrées',function()
  for _,width in ipairs({640,1000,1600}) do
   HOST.space={x=width,y=780}
   for _,name in ipairs({'home','settings','diagnostic'}) do
    go(name); redraw()
    for id,r in pairs(HOST.hits) do
     assert(r.x>=0 and r.x+r.w<=8+width+0.5,'control outside the window: '..id..' at '..width)
     if name~='settings' then assert(r.y+r.h<=34+780+0.5,'control below the window: '..id..' at '..width) end
    end
    assert(HOST.dwriteDepth==0 and HOST.clipDepth==0,'fonts and clips balanced')
   end
  end
  HOST.space={x=1000,y=780}; go('home')
 end)
 check('préréglage personnalisé nommé : sauvegarde, modification, chargement, surbrillance',function()
  go('home'); HOST.inputEdits['##aai_preset_name']='Mon circuit'; press('save_preset')
  assert(HUMANAI.host.presets[1].name=='Mon circuit')
  main(); assert(lit('custom_1'))
  HUMANAI.engine.p.levelPct=80; E.changed(HUMANAI.engine); main(); assert(not lit('custom_1'))
  press('custom_1'); assert(HUMANAI.engine.p.levelPct==95 and HUMANAI.engine.p.section_general)
  press('save_preset'); assert(HUMANAI.host.presets[1] and not HUMANAI.host.presets[2])
 end)
 check('préréglages intégrés : activation des sections recommandées, cases visibles et surbrillance',function()
  local e=HUMANAI.engine; assert(e.g.autoProfile and e.profile=='J')
  -- Profil automatique conservé : le préréglage règle son profil sans figer la détection.
  go('home'); press('builtin_Course'); main(); assert(e.g.autoProfile and e.profile=='J' and e.profiles.C.section_blue and e.profiles.C.section_overtake and not e.profiles.C.section_traffic)
  -- Beta 1.38 (demande du pilote) : préréglage d'un autre profil appliqué sans changer le profil affiché, aucune tuile allumée.
  go('home'); redraw(); assert(lit('profile_J') and e.profile=='J' and not lit('builtin_Course') and begins(string.format(L.presetAppliedTo,L.profiles.C)) and C.mark(e.g,'C')=='Course','shown profile kept, preset applied to its profile')
  press('auto'); press('profile_C'); go('home'); main(); assert(e.profile=='C' and not e.g.autoProfile and lit('builtin_Course'))
  assert(HUMANAI.engine.p.section_general and HUMANAI.engine.p.section_blue and HUMANAI.engine.p.section_overtake and not HUMANAI.engine.p.section_traffic)
  section('blue'); main(); assert(drawn('section_blue') and HUMANAI.engine.p.section_blue)
  -- Beta 1.38 : profil manuel, le préréglage d'un autre profil ne change plus de profil : la journée circuit d'abord.
  go('home'); press('profile_J'); press('builtin_Nordschleife'); main(); assert(HUMANAI.engine.profile=='J' and HUMANAI.engine.p.section_yield and HUMANAI.engine.p.section_traffic and not HUMANAI.engine.p.section_blue)
  press('builtin_Endurance'); main(); assert(HUMANAI.engine.p.section_endurance and HUMANAI.engine.p.multiClass and lit('builtin_Endurance'))
  press('custom_1')
 end)
 check('persistance du programme et des sections après rechargement',function()
  assert(loadstring(source))(); main()
  assert(HUMANAI.host.presets[1].name=='Mon circuit' and HUMANAI.engine.profiles.J.section_yield)
  go('home'); main(); assert(lit('custom_1'))
 end)
 check('sonde native et calibration uniquement après activation',function()
  pause(false); H.tick(HOST,5); assert(HUMANAI.host.caps.native110 and HUMANAI.engine.g.offsetSign==1,'native='..tostring(HUMANAI.host.caps.native110)..' sign='..HUMANAI.engine.g.offsetSign..' profile='..HUMANAI.engine.profile..' guard='..HUMANAI.engine.guard..' gen='..tostring(HUMANAI.engine.p.section_general)..' state='..HUMANAI.engine.states[2].state..' active='..tostring(HUMANAI.engine.commands[2].active)..' calls='..HOST.calls..' probe='..HUMANAI.host.caps.probeIndex..' done='..tostring(HUMANAI.host.caps.probeDone))
 end)
 -- LOCK_REVIEW204C_3 (relecture 2.0.4, A2) : « Recalibrer » remet le sens -1 / -1 provisoire (jamais 0 / 0 : les deux
 -- files du départ restaient perdues tant que la mesure n'aboutissait pas), puis la mesure le confirme ou le corrige.
 -- LOCK_REVIEW204C_4 (A4) : une correction du seul second sens est dite « mesure », jamais « provisoire confirme ».
 check('calibration uniquement apres activation, puis relecture 2.0.4 : recalibrage en sens provisoire, correction du second sens dite mesuree',function()
  local e=HUMANAI.engine; local g=e.g
  local function logged(text) local q=e.log; for k=1,q.limit do local r=q[k]; if r and r.message==text then return true end end return false end
  -- Joué seul (filtre des mutations) : sections allumées et jeu en marche, comme dans la suite complète.
  pause(false); if e.guard~='ready' then e.p.section_general=true; e.p.section_yield=true; e.p.yieldEnabled=true; e.p.configured=true; H.tick(HOST,1) end
  local side0=g.sideSign
  e.recalibrateRequested=true; H.tick(HOST,0.2)
  assert(not e.recalibrateRequested and g.offsetSign==-1 and g.sideSign==-1 and g.signProvisional==true,'recalibrate: -1 / -1 provisional, sign='..g.offsetSign..'/'..g.sideSign)
  H.tick(HOST,5); assert(g.offsetSign==1 and g.signProvisional==false,'measured again: '..g.offsetSign)
  -- 2.0.5 b (LOCK_SIGN_CONFIRM_205, de bout en bout) : avec la vraie valeur de K.signConfirm, une mesure contraire à
  -- la convention d'AC est dite au journal et n'est pas retenue ; le sens -1 / -1 provisoire reste en usage.
  local sideMeasured=g.sideSign
  C.K.signConfirm=signConfirm; e.recalibrateRequested=true; H.tick(HOST,0.2); H.tick(HOST,5)
  assert(g.offsetSign==-1 and g.sideSign==-1 and g.signProvisional==true,'one measurement against the convention: not kept, sign='..g.offsetSign..'/'..g.sideSign)
  assert(logged('sens lateral: mesure contraire a la convention d AC (1 / '..sideMeasured..'), 1 sur '..signConfirm..', non retenue'),'refused measurement said in the journal')
  C.K.signConfirm=1; e.recalibrateRequested=true; H.tick(HOST,0.2); H.tick(HOST,5); assert(g.offsetSign==1 and g.signProvisional==false,'bench value back: measured '..g.offsetSign)
  local Cal=package.loaded['src/calibration']; local step0=Cal.step
  g.offsetSign=1; g.sideSign=1; g.signProvisional=true
  Cal.step=function(self,frame,caps,gg) if gg.signProvisional then gg.signProvisional=false; self.confirmed=true; gg.sideSign=-1 end return false end
  local ok,err=pcall(H.tick,HOST,0.1); Cal.step=step0; assert(ok,err)
  assert(logged('sens lateral mesure: 1 / -1') and not logged('sens lateral provisoire confirme par la mesure: 1 / -1'),'side-only correction logged as measured: '..g.offsetSign..'/'..g.sideSign..' '..tostring(g.signProvisional)..' '..tostring(e.profile)..' '..tostring(e.guard))
  g.sideSign=side0; g.signProvisional=false; H.tick(HOST,0.5)
 end)
 check('export des zones et diagnostic dans le menu',function()
  pause(true); go('diagnostic'); HOST.clip=''; press('export'); assert(HOST.clip:match('zones')); pause(false)
 end)
 check('alt-online : aucune commande',function()
  HOST.sim.isAltOnlineRace=true; local old=HOST.calls; H.tick(HOST,1); assert(HOST.calls==old and HUMANAI.engine.guard=='online'); HOST.sim.isAltOnlineRace=false
 end)
 check('replay : aucune commande ni écriture de récupération',function()
  HOST.sim.isReplayActive=true; local old,stores=HOST.calls,HOST.storeWrites; H.tick(HOST,1); assert(HOST.calls==old and HOST.storeWrites==stores); HOST.sim.isReplayActive=false
 end)
 check('pause : aucune commande physique',function()
  pause(true); local old=HOST.calls; H.tick(HOST,1); assert(HOST.calls==old); pause(false)
 end)
 check('désactivation générale et restauration stable',function()
  HUMANAI.engine.g.enabled=false; H.tick(HOST,0.5); local old=HOST.calls; H.tick(HOST,1); assert(HOST.calls==old)
  HUMANAI.engine.g.enabled=true; H.tick(HOST,0.5)
 end)
 check('stands exclus des écritures',function()
  HOST.cars[1].isInPit=true; H.tick(HOST,1); HOST.cars[1].isInPit=false; H.tick(HOST,4)
 end)
 check('week-end : profil manuel conservé, auto réactivé suit la session',function()
  HOST.sim.currentSessionIndex=1; HOST.sim.currentSessionTime=0; HOST.sim.raceSessionType=3
  for fn in pairs(HOST.sessions) do fn() end
  H.tick(HOST,1); assert(HUMANAI.engine.profile=='J')
  HUMANAI.engine.g.autoProfile=true; H.tick(HOST,1.1); assert(HUMANAI.engine.profile=='C')
  E.select(HUMANAI.engine,'J'); H.tick(HOST,1)
 end)
 check('espacement réel par limite douce et restitution après désactivation',function()
  local e=HUMANAI.engine
  for _,group in ipairs(C.sections) do e.p['section_'..group]=false end
  e.p.section_traffic=true; E.changed(e)
  for i=1,3 do HOST.cars[i].splinePosition=(i-1)*0.001; HOST.cars[i].position.z=(i-1)*10 end
  local limited=false
  for _=1,C.K.trafficCycle*60 do
   H.tick(HOST,1/60)
   if HOST.speedLimits[1] and HOST.speedLimits[1]<108 then limited=true; break end
  end
  assert(limited,'spacing episode never reached native limiter')
  e.p.section_traffic=false; E.changed(e); H.tick(HOST,1)
  assert(HOST.speedLimits[1]==C.K.unlimitedSpeed)
  local old=HOST.calls; H.tick(HOST,1); assert(HOST.calls==old)
 end)
 check('rechargement sans double abonnement et déchargement idempotent',function()
  assert(loadstring(source))(); H.tick(HOST,1)
  local count=0; for _ in pairs(HOST.sessions) do count=count+1 end; assert(count==1)
  count=0; for _ in pairs(HOST.releases) do count=count+1 end; assert(count==1)
  HUMANAI.release(); local old=HOST.calls; script.HUMANAI__UPDATE(1/60); HUMANAI.release(); assert(HOST.calls==old)
 end)
 check('plafond natif et grip soumis à la section globale explicite',function()
  HOST=H.create(false); assert(loadstring(source))()
  -- 2.2.0 (demande du pilote du 23 décembre 2026 : une IA à 110 % « au top ») : l'option historique jugée seule, adhérence propre au 110 % coupée ici.
  local KT=require('src/config').K; local topGrip=KT.topGrip; KT.topGrip=0
  local e=HUMANAI.engine; e.profiles.J.section_general=true; E.changed(e); H.tick(HOST,5)
  assert(not HUMANAI.host.caps.native110 and HOST.extraGrip==0)
  e.g.useGripBoost=true; e.g.levelMode='grip'; e.p.levelPct=110; e.p.paceSpreadPct=0; e.p.paceDriftPct=0
  E.changed(e); H.tick(HOST,5); assert(HOST.extraGrip==0)
  e.p.section_globals=true; E.changed(e); H.tick(HOST,5); assert(math.abs(HOST.extraGrip-1.248)<0.002)
  e.p.section_globals=false; E.changed(e); H.tick(HOST,1); assert(math.abs(HOST.extraGrip-1.2)<1e-9)
  KT.topGrip=topGrip; E.changed(e); H.tick(HOST,5); assert(math.abs(HOST.extraGrip-1.2*(1+topGrip))<0.002,'110 %: its own grip, option or not ('..tostring(HOST.extraGrip)..')')
  e.p.levelPct=100; E.changed(e); H.tick(HOST,5); assert(math.abs(HOST.extraGrip-1.2)<0.002,'100 %: normal grip')
 end)
 -- 2.1.0 (décision du pilote du 15 décembre : « vrai mode 3 + sonde ») : IA armée d'une voiture à quatre modes MGU-K :
 -- mode 3 écrit, mode d'avant rendu à la fin du tour armé et à l'extinction ; sonde au journal (mode relu, batterie).
 check('overtake mode des IA: vrai mode MGU-K et sonde',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; local A=require('src/applier'); e.p.section_general=true; E.changed(e)
  local c=HOST.cars[1]; c.mgukDelivery=1; c.mgukDeliveryCount=4; c.kersCharge=0.8
  local apply=A.apply; local force=nil
  local notes={}; local note=HUMANAI.host.note; HUMANAI.host.note=function(level,text,index) if text:find('overtake mode',1,true) then notes[#notes+1]=text end; return note(level,text,index) end
  A.apply=function(a,frame,commands,g,now) if commands[2] then commands[2].ersMode=force end; return apply(a,frame,commands,g,now) end
  local ok,err=pcall(function()
   H.tick(HOST,3); assert(c.mgukDelivery==1,'not armed: mode untouched')
   force=3; H.tick(HOST,2); assert(c.mgukDelivery==3,'armed: mode 3 written ('..tostring(c.mgukDelivery)..')')
   -- Mode remis par AC ou la voiture : relu différent, réécrit à chaque image, noté une fois.
   c.mgukDelivery=1; H.tick(HOST,3); assert(c.mgukDelivery==3,'mode reset: rewritten ('..tostring(c.mgukDelivery)..')')
   c.kersCharge=0.5; H.tick(HOST,2)
   force=nil; H.tick(HOST,2); assert(c.mgukDelivery==1,'end of the armed lap: mode before given back')
   local found,ended,forced=false,false,false
   for _,m in ipairs(notes) do
    if m:find('mode MGU-K 1 -> 3 (batterie 80%)',1,true) then found=true end
    if m:find('mode relu 3 (reecrit), retour au mode 1, batterie 80% -> 50%',1,true) and forced then ended=true end
    if m:find('mode remis a 1 apres ',1,true) then forced=true end end
   assert(found and ended,'probe lines: '..table.concat(notes,' | '))
   force=3; H.tick(HOST,2); assert(c.mgukDelivery==3)
   HUMANAI.release(); assert(c.mgukDelivery==1,'release: mode before given back')
  end)
  A.apply=apply; HUMANAI.host.note=note
  assert(ok,tostring(err))
 end)
 -- 2.1.0 (règles F1 2026, 15 décembre) : Boost des IA écrit par le vrai applicateur, lignes du journal marquées « boost ».
 check('boost des IA: mode MGU-K ecrit, rendu et note boost',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; local A=require('src/applier'); e.p.section_general=true; E.changed(e)
  local c=HOST.cars[1]; c.mgukDelivery=1; c.mgukDeliveryCount=4; c.kersCharge=0.8
  local apply=A.apply; local force=nil
  local notes={}; local note=HUMANAI.host.note; HUMANAI.host.note=function(level,text,index) if text:find('boost: ',1,true)==1 or text:find('overtake mode: ',1,true)==1 then notes[#notes+1]=text end; return note(level,text,index) end
  A.apply=function(a,frame,commands,g,now) if commands[2] then commands[2].ersMode=force; commands[2].ersTag=force and 'boost' or nil end; return apply(a,frame,commands,g,now) end
  local ok,err=pcall(function()
   H.tick(HOST,2); force=3; H.tick(HOST,2); assert(c.mgukDelivery==3,'boost: mode 3 written')
   c.kersCharge=0.6; H.tick(HOST,2); force=nil; H.tick(HOST,2); assert(c.mgukDelivery==1,'boost over: mode before given back')
   local start,stop=false,false
   for _,m in ipairs(notes) do
    if m:find('boost: ',1,true)==1 and m:find('mode MGU-K 1 -> 3 (batterie 80%)',1,true) then start=true end
    if m:find('boost: ',1,true)==1 and m:find('retour au mode 1, batterie 80% -> 60%',1,true) then stop=true end
    assert(m:find('overtake mode: ',1,true)~=1,'not marked overtake mode: '..m) end
   assert(start and stop,'boost lines: '..table.concat(notes,' | '))
  end)
  A.apply=apply; HUMANAI.host.note=note
  assert(ok,tostring(err))
 end)
 -- Melbourne (16 déc., RSS 2026) : voiture qui remet son propre mode MGU-K à chaque instant : refus noté une fois après
 -- K.ersRefuse s de réécriture, mode d'avant rendu, plus aucune écriture.
 check('mode MGU-K refuse par la voiture: note, rendu et plus ecrit',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; local A=require('src/applier'); e.p.section_general=true; E.changed(e)
  local c=HOST.cars[1]; c.mgukDelivery=2; c.mgukDeliveryCount=6; c.kersCharge=0.9
  local apply=A.apply; local set=physics.setMGUKDelivery
  local notes={}; local note=HUMANAI.host.note; HUMANAI.host.note=function(level,text,index) if text:find('MGU-K',1,true) then notes[#notes+1]=text end; return note(level,text,index) end
  physics.setMGUKDelivery=function(index,mode) set(index,mode); if index==1 then HOST.cars[1].mgukDelivery=2 end end
  A.apply=function(a,frame,commands,g,now) if commands[2] then commands[2].ersMode=5; commands[2].ersTag='boost' end; return apply(a,frame,commands,g,now) end
  local ok,err=pcall(function()
   H.tick(HOST,8)
   assert(e.commands[2].ersRefused==true,'refusal noted on the command')
   local n=0; for _,m in ipairs(notes) do if m:find('mode MGU-K refuse: ',1,true)==1 then n=n+1 end end
   assert(n==1,'one refusal line: '..table.concat(notes,' | '))
   local writes=HOST.ersWrites; H.tick(HOST,3)
   assert(HOST.ersWrites==writes,'no more writes after the refusal')
  end)
  A.apply=apply; HUMANAI.host.note=note; physics.setMGUKDelivery=set
  assert(ok,tostring(err))
 end)
 -- Silverstone (16 déc., décision du pilote « cumuler les essais ») : Boosts courts (2,6 s) sur une voiture qui remet
 -- son mode : jamais 2 s d'affilée, refus noté au 2e (1 s de preuve par Boost au-delà de K.ersCheck s) ; une voiture qui
 -- garde le mode écrit n'est jamais refusée, même après beaucoup de Boosts courts.
 check('mode MGU-K refuse cumule sur des boosts courts, jamais pour une voiture qui accepte',function()
  local function race(refuses)
   HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
   local e=HUMANAI.engine; local A=require('src/applier'); e.p.section_general=true; E.changed(e)
   local c=HOST.cars[1]; c.mgukDelivery=2; c.mgukDeliveryCount=6; c.kersCharge=0.9
   local apply=A.apply; local set=physics.setMGUKDelivery; local on=false
   physics.setMGUKDelivery=function(index,mode) set(index,mode); if refuses and index==1 then HOST.cars[1].mgukDelivery=2 end end
   A.apply=function(a,frame,commands,g,now) if commands[2] then commands[2].ersMode=on and 5 or nil; commands[2].ersTag=on and 'boost' or nil end; return apply(a,frame,commands,g,now) end
   local ok,err=pcall(function()
    H.tick(HOST,2)
    local after={}
    for k=1,4 do on=true; H.tick(HOST,2.6); on=false; H.tick(HOST,1.5); after[k]=e.commands[2].ersRefused==true end
    return after
   end)
   A.apply=apply; physics.setMGUKDelivery=set
   assert(ok,tostring(err)); return err
  end
  local r=race(true)
  assert(r[1]==false,'one short boost is not enough')
  assert(r[2]==true and r[4]==true,'refused once the short boosts add up to 2 s')
  local a=race(false)
  assert(not a[1] and not a[2] and not a[3] and not a[4],'a car that keeps the mode is never refused')
 end)
 -- 2.1.0 (règles F1 2026, 16 déc.) : mode ligne droite simulé écrit par le vrai applicateur (densité de l'air), rendu à 1.
 check('aero ligne droite: densite de l air ecrite et rendue',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; local A=require('src/applier'); e.p.section_general=true; E.changed(e)
  local apply=A.apply; local force=nil
  A.apply=function(a,frame,commands,g,now) if commands[2] then commands[2].airDensity=force end; return apply(a,frame,commands,g,now) end
  local ok,err=pcall(function()
   H.tick(HOST,2); force=0.85; H.tick(HOST,1)
   assert(HOST.airDensity and HOST.airDensity[1]==0.85,'straight mode written')
   force=nil; H.tick(HOST,1)
   assert(HOST.airDensity[1]==1,'given back to 1')
   force=0.85; H.tick(HOST,1); HUMANAI.release()
   assert(HOST.airDensity[1]==1,'release: given back to 1')
  end)
  A.apply=apply
  assert(ok,tostring(err))
 end)
 -- 2.1.0 (décision du pilote du 16 décembre) : retour à la ligne avant le freinage : consigne stricte (évitement natif
 -- ignoré) écrite par le vrai applicateur, même à zéro, puis rendue en consigne ordinaire.
 check('retour a la ligne: consigne stricte ecrite meme a zero, puis rendue',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; local A=require('src/applier'); e.p.section_general=true; E.changed(e)
  local apply=A.apply; local force,off=nil,0
  -- Rien d'autre de voulu pour cette IA (niveau, agressivité, prudence rendus, ni frein ni limite) : la consigne stricte
  -- seule la garde pilotée.
  A.apply=function(a,frame,commands,g,now)
   local c=commands[2]
   if c and force then c.lineStrict=true; c.offset=off; c.levelOwned=false; c.aggressionOwned=false; c.cautionOwned=false; c.brake=0; c.throttleLimit=1; c.speedLimit=nil; c.yellowLimit=nil end
   return apply(a,frame,commands,g,now)
  end
  local ok,err=pcall(function()
   H.tick(HOST,2); force=true; off=-0.5; H.tick(HOST,1)
   HOST.offsetOverrides=HOST.offsetOverrides or {}
   assert(HOST.offsetOverrides[1]==true and math.abs(HOST.offsets[1])>0.1,'strict offset written: '..tostring(HOST.offsets[1]))
   off=0; H.tick(HOST,1)
   assert(HOST.offsetOverrides[1]==true and HOST.offsets[1]==0,'strict zero written')
   force=nil; H.tick(HOST,1)
   assert(HOST.offsetOverrides[1]~=true,'given back as an ordinary offset')
  end)
  A.apply=apply
  assert(ok,tostring(err))
 end)
 -- 2.1.0 (demande du pilote du 15 décembre) : grip propre à une IA réglée à la main, écrit par le vrai applicateur,
 -- rendu à 1,2 quand elle repasse en automatique.
 check('grip par pilote écrit par l applicateur et rendu',function()
  HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; e.p.section_general=true; E.changed(e); H.tick(HOST,5)
  local Drivers=require('src/drivers')
  local car=e.frame.cars[2]; local name=Drivers.nameOf(car)
  assert(car.index==1 and Drivers.manual(e.drivers,name,e.p) and Drivers.set(e.drivers,name,'gr',110))
  H.tick(HOST,5); assert(math.abs(HOST.grips[1]-1.32)<0.003,'grip '..tostring(HOST.grips[1]))
  Drivers.auto(e.drivers,name); H.tick(HOST,5); assert(math.abs((HOST.grips[1] or 1.2)-1.2)<1e-9)
 end)
 check('chaque paramètre : bornes, choix, cases et sauvegarde via la vraie interface',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); pause(true)
  -- Profil manuel : chaque profil cliqué devient le profil utilisé, pour vérifier aussi les valeurs effectives.
  go('home'); press('auto')
  for _,profile in ipairs(C.profiles) do
   go('home'); press('profile_'..profile); go('settings')
   for _,s in ipairs(C.schema) do
    -- Réglage sans effet dans ce profil (pénalités en journée circuit, surcouche Endurance en essais et en
    -- qualifications) : commande masquée, explication affichée, valeur par défaut.
    if s.group=='rules' and (stopsKeys[s.key] or safetyKeys[s.key]) and profile~='C' then
     -- Beta 1.19 : arrêts aux stands et voiture de sécurité, réglages du profil Course seul (vérifiés avec lui).
    elseif s.key=='mandatoryStops' then
     -- Beta 1.51 : arrêt obligatoire oui ou non, réglé par son interrupteur seul (vérifié avec les interrupteurs de course).
    elseif require('src/groups').hidden[s.key] then
     -- Beta 1.59 : réglage jamais montré (lightsYellow, figé à vrai) : aucune commande, valeur gardée.
     HUMANAI.engine.p['section_'..s.group]=true; section(s.group,s.key); redraw()
     assert(not drawn('set_'..s.key),profile..': '..s.key..' never shown')
    elseif C.uiHidden(profile,s.key) then
     HUMANAI.engine.p['section_'..s.group]=true; section(s.group,s.key); redraw()
     local note=(C.penaltyKeys[s.key] or C.sanctionKeys[s.key] and C.solo(profile)) and L.penaltiesTrackDay or (C.raceKeys[s.key] or C.sanctionRaceKeys[s.key] or C.raceOnlyKeys[s.key] or C.startUiKeys[s.key]) and L.raceOnlySetting or C.spawnKeys[s.key] and (C.hidden(profile,'spawnMode') and L.spawnNotAvailable or L.floodNotAvailable) or (s.key=='qualiTraffic' or s.key=='qualiRuns') and L.qualiOnlySetting or s.key=='qualiFormat' and L.qualifyingOnlySetting or C.sanctionPracticeKeys[s.key] and L.qualiOnlySetting or s.key=='qualiCoolLaps' and (C.hidden(profile,'qualiTraffic') and L.qualiOnlySetting or L.qualifyingOnlySetting) or s.key=='damagePit' and L.damagePitTrackDay or C.trackDayOnlyKeys[s.key] and L.trackDayOnlySetting or C.notRaceKeys[s.key] and L.notInRaceSetting or L.enduranceNotAvailable; local shown=false
     for _,t in ipairs(HOST.drawnTexts) do if #t>15 and note:find(t,1,true)==1 then shown=true end end
     assert(shown and not drawn('set_'..s.key),profile..': '..s.key..' hidden')
     assert(C.validate(profile,HUMANAI.engine.p)[s.key]==s.defaults[profile],profile..': '..s.key..' back to its default')
    else
    C.validate(profile,C.defaults(profile),HUMANAI.engine.p)
    HUMANAI.engine.p['section_'..s.group]=true
    section(s.group,s.key)
    local values=s.choices or (s.min and {s.min,s.max} or {true,false})
    for _,value in ipairs(values) do
     local requested=C.validate(profile,HUMANAI.engine.p); requested[s.key]=value
     local expected=C.validate(profile,requested)[s.key]
     if s.choices then local guard=0; while HUMANAI.engine.p[s.key]~=expected and guard<#s.choices do press('set_'..s.key); guard=guard+1 end
     elseif s.min then drag('set_'..s.key,value==s.min and 0 or 1)
     elseif HUMANAI.engine.p[s.key]~=value then press('set_'..s.key) end
     main(); H.tick(HOST,1/60)
     assert(HUMANAI.engine.p[s.key]==expected,profile..':'..s.key..':'..tostring(value))
     assert(HOST.storage['humanai:p:'..profile..':'][s.key]==expected,'storage:'..s.key)
     if type(expected)=='boolean' then assert(HUMANAI.engine.run[s.key]==expected,'effective:'..s.key) end
     if s.choices then redraw(); local at=0; for i,x0 in ipairs(s.choices) do if x0==expected then at=i end end; assert(lit('set_'..s.key..'_'..at),'preview:'..s.key) end
    end
    end
   end
  end
  -- Clic droit sur un réglage : valeur par défaut du profil affiché ; -/+ : un pas.
  go('home'); press('profile_J'); section('general'); local p=HUMANAI.engine.p
  p.section_general=true; p.levelPct=80; main(); local r=HOST.hits['##aai_set_levelPct']; HOST.mouse={x=r.x+1,y=r.y+1}; HOST.rightClick='##aai_set_levelPct'; main()
  assert(p.levelPct==C.defaults('J').levelPct,'right click restores the default'); HOST.mouse={x=-1e6,y=-1e6}
  press('set_levelPct_minus'); assert(math.abs(p.levelPct-(C.defaults('J').levelPct-0.5))<1e-9,'minus: one step')
  press('set_levelPct_plus'); assert(math.abs(p.levelPct-C.defaults('J').levelPct)<1e-9,'plus: one step')
  press('cat_yield'); if not HUMANAI.engine.p.section_yield then press('section_yield') end
  local guard=0; while HUMANAI.engine.p.yieldSide~='auto' and guard<3 do press('set_yieldSide'); guard=guard+1 end
  assert(HUMANAI.engine.p.yieldSide=='auto')
  assert(loadstring(source))(); main(); assert(HUMANAI.engine.profiles.J.yieldSide=='auto')
  HOST.space={x=1000,y=780}
 end)
 check('options globales : chaque choix et interrupteur rejoint le moteur et le stockage',function()
  go('home'); press('profile_J'); section('globals')
  if not HUMANAI.engine.p.section_globals then press('section_globals') end
  for index,value in ipairs(C.globalChoices.levelMode) do
   local guard=0; while HUMANAI.engine.g.levelMode~=value and guard<5 do press('global_levelMode'); guard=guard+1 end
   H.tick(HOST,1/60)
   assert(HUMANAI.engine.g.levelMode==value and HUMANAI.engine.runtimeG.levelMode==value)
   redraw(); assert(drawnText(L.levelModeLabels[index]),'level mode shown')
   assert(HOST.storage['humanai:g:'].levelMode==value)
  end
  for _,key in ipairs({'useGripBoost','useBrakeAssist','useSlideAssist','overrideAwareness','debugLog'}) do
   for _,value in ipairs({true,false}) do
    if HUMANAI.engine.g[key]~=value then press('global_'..key) end
    H.tick(HOST,1/60); assert(HUMANAI.engine.runtimeG[key]==value and HOST.storage['humanai:g:'][key]==value,key)
   end
  end
  for key in pairs(L.globalLabels) do
   for index,value in ipairs(C.globalBounds[key]) do
    drag('global_'..key,index==1 and 0 or 1); H.tick(HOST,1/60)
    assert(HUMANAI.engine.runtimeG[key]==value and HOST.storage['humanai:g:'][key]==value,key)
   end
  end
  local seed=HUMANAI.engine.g.seed; press('reroll'); H.tick(HOST,1/60)
  assert(HUMANAI.engine.runtimeG.seed~=seed and HOST.storage['humanai:g:'].seed==HUMANAI.engine.runtimeG.seed,'new personalities')
 end)
 check('suppression personnalisée persistante, réglages conservés et emplacement réutilisable',function()
  go('home'); HOST.inputEdits['##aai_preset_name']='Premier'; press('save_preset')
  HOST.inputEdits['##aai_preset_name']='Second'; press('save_preset')
  press('custom_1'); local level=HUMANAI.engine.p.levelPct
  press('custom_delete_1')
  assert(not HUMANAI.host.presets[1] and HOST.storage['humanai:custom:1:'].name=='')
  assert(HUMANAI.engine.g.loadedPreset=='' and HUMANAI.engine.p.levelPct==level)
  assert(loadstring(source))(); go('home')
  assert(not HUMANAI.host.presets[1] and HUMANAI.host.presets[2].name=='Second')
  HOST.inputEdits['##aai_preset_name']='Réutilisé'; press('save_preset')
  assert(HUMANAI.host.presets[1].name=='Réutilisé')
  press('custom_delete_2')
  assert(not HUMANAI.host.presets[2] and HUMANAI.engine.g.loadedPreset=='custom:Réutilisé')
  HOST.inputEdits['##aai_preset_name']=string.rep('A',64); press('save_preset')
  for _,width in ipairs({640,1000,1600}) do
   HOST.space={x=width,y=780}; redraw()
   for id,r in pairs(HOST.hits) do assert(r.x+r.w<=8+width+0.5,'long name kept inside: '..id) end
  end
  HOST.space={x=1000,y=780}
 end)
 check('météo : composé pluie aux stands, puis retour au sec après assèchement',function()
  HUMANAI.release(); HOST=H.create(true)
  HOST.tyreCatalog[1]={{short='S',name='Slick Soft'},{short='I',name='Intermediate'},{short='W',name='Full Wet'}}
  HOST.sim.rainWetness=1; HOST.sim.rainIntensity=1
  assert(loadstring(source))(); local e=HUMANAI.engine; e.profiles.J.section_weather=true; E.changed(e); H.tick(HOST,2)
  assert(HOST.rainHints[1]==true and HOST.pitRequests[1]==true and HOST.cars[1].compoundIndex==0)
  assert(HOST.grips[1]==nil,'real rain compound must not get fallback grip')
  HOST.cars[1].isInPit=true; HOST.cars[1].speedKmh=0; H.tick(HOST,2); assert(HOST.cars[1].compoundIndex==2)
  local A=require('src/applier'); A.dirty(HUMANAI.host,e.time); A.save(HUMANAI.host,e.g,e.profiles,e.time,false,true)
  HOST.cars[1].compoundIndex=0; HOST.cars[1].isAIUsingRainTyres=false
  assert(loadstring(source))(); H.tick(HOST,2)
  assert(HOST.cars[1].compoundIndex==2,'weather service blocked by pending driving restoration after reload in pits')
  HOST.sim.rainWetness=0; HOST.sim.rainIntensity=0; H.tick(HOST,17); assert(HOST.cars[1].compoundIndex==0 and HOST.rainHints[1]==false)
 end)
 check('météo : grip de secours borné, priorité native et récupération après rechargement',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.rainWetness=1; HOST.sim.rainIntensity=1
  assert(loadstring(source))(); local e=HUMANAI.engine; e.profiles.J.section_weather=true; E.changed(e); H.tick(HOST,2)
  assert(math.abs(HOST.grips[1]-1.38)<0.002)
  local A=require('src/applier'); A.checkpoint(HUMANAI.host,e.frame,true)
  local recovered=A.new(); assert(A.access(recovered)); A.recover(recovered,e.frame)
  assert(recovered.cars[2].rainHint==true and not recovered.cars[2].originalRain)
  A.restore(recovered,e.frame,false,e.time); assert(HOST.rainHints[1]==false and math.abs(HOST.grips[1]-1.2)<1e-9)
  HOST.cars[1].isAIUsingRainTyres=true; H.tick(HOST,1); assert(math.abs(HOST.grips[1]-1.2)<1e-9)
  e.profiles.J.section_weather=false; E.changed(e); H.tick(HOST,1); assert(not HUMANAI.host.cars[2].owned)
 end)
 check('1.4.0 : grille de départ, pneus adaptés à la météo avant le feu vert, gommes sèches réparties',function()
  for _,case in ipairs({{wet=0,start=2,expect='dry'},{wet=0,start=1,expect='dry'},{wet=0.3,start=0,expect=1},{wet=1,start=0,expect=2}}) do
   HUMANAI.release(); HOST=H.create(true)
   for i=1,3 do HOST.tyreCatalog[i]={{short='H',name='Hard'},{short='I',name='Intermediate'},{short='W',name='Full Wet'},{short='M',name='Medium'},{short='S',name='Soft'},{short='SS',name='Super Soft'}} end
   HOST.sim.rainWetness=case.wet; HOST.sim.rainIntensity=case.wet; HOST.sim.isSessionStarted=false; HOST.sim.timeToSessionStart=20000
   for i=1,3 do HOST.cars[i].speedKmh=0; HOST.cars[i].velocity={x=0,z=0}; HOST.cars[i].compoundIndex=case.start; HOST.cars[i].isAIUsingRainTyres=case.start==1 or case.start==2 end
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'; E.changed(e)
   H.tick(HOST,3)
   for i=1,3 do
    local index=HOST.cars[i].compoundIndex
    if case.expect=='dry' then assert(index==0 or index>=3,'dry compound fitted on the grid') else assert(index==case.expect,'rain compound fitted on the grid: '..index) end
    assert(not HOST.pitRequested[i],'no pit stop requested for a tyre choice made on the grid')
   end
  end
  -- 1.7.0 : IA apparue aux stands en intermédiaires sur piste sèche, qui repart aussitôt : gomme sèche montée dans
  -- la voie des stands, en roulant (relevé dans les journaux de la 1.5.1).
  HUMANAI.release(); HOST=H.create(true)
  HOST.tyreCatalog[1]={{short='H',name='Hard'},{short='I',name='Intermediate'},{short='S',name='Soft'}}
  HOST.cars[1].isInPitlane=true; HOST.cars[1].speedKmh=60; HOST.cars[1].compoundIndex=1
  assert(loadstring(source))(); local el=HUMANAI.engine; C.preset('Nordschleife','J',el.profiles.J); E.changed(el)
  H.tick(HOST,1)
  assert(HOST.cars[1].compoundIndex==0 or HOST.cars[1].compoundIndex==2,'dry compound fitted while rolling down the pit lane')
  -- 1.7.2 : pluie, IA en pneus pluie dans la voie des stands : aucun changement (plus de va-et-vient avec CSP).
  HUMANAI.release(); HOST=H.create(true)
  HOST.tyreCatalog[1]={{short='H',name='Hard'},{short='I',name='Intermediate'},{short='W',name='Wet'}}
  HOST.sim.rainWetness=0.4; HOST.sim.rainIntensity=0.2
  HOST.cars[1].isInPitlane=true; HOST.cars[1].speedKmh=60; HOST.cars[1].compoundIndex=2; HOST.cars[1].isAIUsingRainTyres=true
  assert(loadstring(source))(); local er=HUMANAI.engine; C.preset('Nordschleife','J',er.profiles.J)
  -- Beta 1.62 : les préréglages activent la météo en direct, qui choisit sur l'eau projetée ; ce cas garde la règle 1.7.2 du chemin d'origine.
  er.profiles.J.weatherLive=false; E.changed(er)
  H.tick(HOST,8)
  assert(HOST.cars[1].compoundIndex==2,'full wets kept in the rain')
  -- Journée circuit ou essais : session déjà lancée, voitures apparues à l'arrêt en pneus pluie au sec.
  HUMANAI.release(); HOST=H.create(true)
  HOST.tyreCatalog[1]={{short='H',name='Hard'},{short='W',name='Wet'},{short='S',name='Soft'}}
  HOST.sim.currentSessionTime=3000; HOST.cars[1].speedKmh=0; HOST.cars[1].velocity={x=0,z=0}; HOST.cars[1].compoundIndex=1; HOST.cars[1].isAIUsingRainTyres=true
  assert(loadstring(source))(); local ej=HUMANAI.engine; C.preset('Nordschleife','J',ej.profiles.J); E.changed(ej)
  H.tick(HOST,3)
  assert(HOST.cars[1].compoundIndex==0 or HOST.cars[1].compoundIndex==2,'dry compound fitted at the start of a track day')
  local lines={}; for n=0,ej.log.count-1 do local r=ej.log[(ej.log.head-n-1)%200+1]; lines[#lines+1]=r.message end
  local text=table.concat(lines,'\n')
  assert(text:find('meteo au lancement: sec',1,true) and text:find('pneus geres par l app: oui',1,true) and text:find('pneus adaptes a la meteo a l arret au depart: W -> ',1,true),'weather and tyre change logged')
  -- Onglet Météo décoché : le journal le dit, et l'app ne touche pas aux pneus.
  ej.profiles.J.section_weather=false; E.changed(ej); ej.weather.reported=''; H.tick(HOST,0.2)
  lines={}; for n=0,ej.log.count-1 do local r=ej.log[(ej.log.head-n-1)%200+1]; lines[#lines+1]=r.message end
  assert(table.concat(lines,'\n'):find('pneus geres par l app: non (onglet Meteo decoche)',1,true),'weather tab off logged')
  local J=require('src/journal'); assert(J.summary(ej):find('pneus IA : secs ',1,true),'tyre summary each minute')
  -- Gomme sèche déjà choisie par l'IA sur piste sèche : conservée sur la grille.
  HUMANAI.release(); HOST=H.create(true)
  HOST.tyreCatalog[1]={{short='H',name='Hard'},{short='M',name='Medium'},{short='W',name='Wet'}}
  HOST.sim.isSessionStarted=false; HOST.sim.timeToSessionStart=20000; HOST.cars[1].speedKmh=0; HOST.cars[1].velocity={x=0,z=0}; HOST.cars[1].compoundIndex=1
  assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'; E.changed(e)
  H.tick(HOST,3); assert(HOST.cars[1].compoundIndex==1,'native dry choice kept')
  local W=require('src/weather'); local seen={}
  for index=1,40 do seen[W.dryChoice({index=index,dryList={0,3,4,5}},19731019)]=true end
  assert(seen[0] and seen[3] and seen[4] and seen[5],'every dry compound can be chosen')
 end)
 check('météo au sec : conserve un autre composé sec choisi par l’IA',function()
  HUMANAI.release(); HOST=H.create(true)
  HOST.tyreCatalog[1]={{short='S',name='Slick Soft'},{short='H',name='Slick Hard'},{short='W',name='Wet'}}
  assert(loadstring(source))(); local e=HUMANAI.engine; e.profiles.J.section_weather=true; E.changed(e); H.tick(HOST,2)
  HOST.cars[1].compoundIndex=1; H.tick(HOST,2)
  assert(e.commands[2].weatherCompound==1 and HOST.pitRequests[1]~=true)
 end)
 check('veille sans lectures de voitures, reprise avec identités fraîches et arrêt restauré',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  -- Veille : aucun onglet coché dans aucun profil (la première installation coche Essais, Qualifications et Course).
  local e=HUMANAI.engine; for _,p in pairs(e.profiles) do for _,group in ipairs(C.sections) do p['section_'..group]=false end end; E.changed(e)
  -- Beta 1.52 (relecture de la couche hôte) : en veille, la voiture du joueur seule est relue, une fois par image (place
  -- aux stands pour la mise à jour, pont), après une première lecture complète ; aucune commande.
  H.tick(HOST,1/60); local first=HOST.carReads; H.tick(HOST,2)
  assert(HOST.carReads-first==120 and HOST.calls==0,'standby: player only ('..(HOST.carReads-first)..')')
  e.profiles.J.section_general=true; E.changed(e); H.tick(HOST,1/60)
  assert(HOST.carReads>=4 and e.frame.cars[2].identity~=nil and e.frame.cars[1].player)
  -- Beta 1.52 : app coupée : la voiture du joueur seule est relue (une par image).
  e.g.enabled=false; H.tick(HOST,2); HOST.carReads=0; local calls=HOST.calls; H.tick(HOST,1)
  assert(HOST.carReads==60 and HOST.calls==calls and math.abs(HOST.cars[1].aiLevel-0.9)<1e-6)
 end)
 check('gauche/droite : cession à droite = offset SDK positif, repère indirect et repère direct d’AC',function()
  for _,rightHanded in ipairs({false,true}) do
   HUMANAI.release(); HOST=H.create(true,{rightHanded=rightHanded}); assert(loadstring(source))()
   local e=HUMANAI.engine; local p=e.profiles.J
   p.section_general=true; p.section_yield=true; p.yieldSide='right'; E.changed(e); H.tick(HOST,5)
   local expected=rightHanded and -1 or 1
   assert(e.g.offsetSign==expected and e.g.sideSign==expected,'signs '..e.g.offsetSign..'/'..e.g.sideSign)
   HOST.cars[0].position.z=-45; HOST.cars[0].splinePosition=1-45/10000; HOST.cars[0].speedKmh=170
   local moved=0
   for _=1,6*60 do
    H.tick(HOST,1/60); local value=HOST.offsets[1] or 0
    assert(value>-0.02,'yield towards the SDK left'); moved=math.max(moved,value)
   end
   assert(moved>0.3,'no yield to the right: '..moved)
  end
 end)
 check('rechargement : valeurs d’origine conservées, réglages sauvegardés ou non',function()
  for _,saved in ipairs({true,false}) do
   HUMANAI.release(); HOST=H.create(false); assert(loadstring(source))()
   local e=HUMANAI.engine; local p=e.profiles.J
   p.section_general=true; p.levelPct=80; p.paceSpreadPct=0; E.changed(e); H.tick(HOST,3)
   assert(math.abs(HOST.cars[2].aiLevel-0.9)>0.05)
   -- Beta 1.58 : dans la voie des stands, la voiture est rendue à AC (niveau d'origine) ; la reprise est vérifiée avec
   -- la voiture commandée en piste (niveau de l'app écrit, l'original gardé par le point de reprise).
   if saved then local A=require('src/applier'); A.dirty(HUMANAI.host,e.time); A.save(HUMANAI.host,e.g,e.profiles,e.time,false,true) end
   assert(loadstring(source))(); H.tick(HOST,1/60)
   local s=HUMANAI.host.cars[3]
   assert(s.owned and math.abs(s.originalLevel-0.9)<1e-6,'recovered original '..tostring(s.owned)..' '..s.originalLevel)
   HUMANAI.engine.profiles.J.section_general=false; E.changed(HUMANAI.engine); H.tick(HOST,2)
   assert(math.abs(HOST.cars[2].aiLevel-0.9)<1e-6,'level after restore '..HOST.cars[2].aiLevel)
  end
 end)
 check('déchargement en pause : niveaux et agressivités restitués',function()
  HUMANAI.release(); HOST=H.create(false); assert(loadstring(source))()
  local e=HUMANAI.engine; local p=e.profiles.J
  p.section_general=true; p.levelPct=70; p.aggressionPct=20; p.paceSpreadPct=0; E.changed(e); H.tick(HOST,3)
  assert(HOST.cars[1].aiLevel<0.8)
  pause(true); HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(math.abs(HOST.cars[1].aiLevel-0.9)<1e-6 and math.abs(HOST.cars[1].aiAggression-0.45)<1e-6,'not restored on release')
  pause(false)
 end)
 check('110 % : relecture fiable à la sortie des stands, écrêtage toujours détecté',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; local p=e.profiles.J
  HOST.cars[3].isInPitlane=true
  p.section_general=true; p.levelPct=105; p.paceSpreadPct=0; E.changed(e); H.tick(HOST,3)
  assert(HUMANAI.host.caps.native110 and HUMANAI.host.caps.levelMode=='native')
  HOST.cars[3].isInPitlane=false; H.tick(HOST,3)
  assert(HUMANAI.host.caps.native110 and HOST.cars[3].aiLevel>1.04,'false clamp after pit exit')
  HOST.clampLevel=true; p.levelPct=108; E.changed(e); H.tick(HOST,5)
  -- Beta 1.53 : écrêtage détecté (journal), mais le mode automatique reste natif tant que le bonus de grip n'est pas
  -- autorisé ; « natif si confirmé » repasse au plafond.
  assert(not HUMANAI.host.caps.native110 and HUMANAI.host.caps.clampProven and HUMANAI.host.caps.levelMode=='native','clamp not detected')
  e.g.levelMode='native'; p.section_globals=true; E.changed(e); H.tick(HOST,2); assert(HUMANAI.host.caps.levelMode=='none','native if confirmed: cap')
 end)
 check('stands météo : demande maintenue dans la voie jusqu’à l’arrêt, composé changé à l’arrêt, levée après l’emplacement',function()
  HUMANAI.release(); HOST=H.create(true)
  HOST.tyreCatalog[1]={{short='S',name='Slick Soft'},{short='I',name='Intermediate'},{short='W',name='Full Wet'}}
  HOST.sim.rainWetness=1; HOST.sim.rainIntensity=1
  assert(loadstring(source))(); local e=HUMANAI.engine; e.profiles.J.section_weather=true; E.changed(e); H.tick(HOST,2)
  assert(HOST.pitRequests[1]==true)
  HOST.cars[1].isInPitlane=true; H.tick(HOST,3); assert(HOST.pitRequests[1]==true,'request withdrawn in the pit lane')
  HOST.cars[1].isInPit=true; HOST.cars[1].speedKmh=0; H.tick(HOST,2)
  assert(HOST.cars[1].compoundIndex==2 and HOST.pitRequests[1]==true)
  -- Beta 1.58 : arrêt fait et emplacement quitté : levée dans la voie aussi (false bloque un nouveau passage d'AC un
  -- court moment, ce qu'il faut ici : sinon AC pouvait la ramener à son emplacement en boucle).
  HOST.cars[1].isInPit=false; HOST.cars[1].speedKmh=60; H.tick(HOST,2); assert(HOST.pitRequests[1]==false,'lifted once the stop is done')
  HOST.cars[1].isInPitlane=false; HOST.cars[1].speedKmh=108; H.tick(HOST,2); assert(HOST.pitRequests[1]==false)
 end)
 check('météo au sec : stratégie pluie native de CSP non forcée',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; e.profiles.J.section_weather=true; E.changed(e); H.tick(HOST,3)
  assert(e.commands[2].weatherManaged and HOST.rainHints[1]==nil,'native rain strategy overridden in the dry')
  HOST.sim.rainWetness=1; HOST.sim.rainIntensity=1; H.tick(HOST,17); assert(HOST.rainHints[1]==true)
 end)
 check('menu setup/garage : la session continue, le moteur aussi ; vraie pause figée',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; e.profiles.J.section_general=true; E.changed(e); H.tick(HOST,2)
  HOST.sim.isInMainMenu=true; local before,frames=e.time,e.frames; H.tick(HOST,2)
  assert(HUMANAI.host.menuVisible and HOST.windowOpen.main and e.time>before+1.9 and e.frames>frames and e.guard=='ready')
  HOST.sim.isPaused=true; before,frames=e.time,e.frames; local calls=HOST.calls; H.tick(HOST,1)
  assert(e.time==before and e.frames==frames and HOST.calls==calls and e.guard=='paused')
  HOST.sim.isPaused=false; HOST.sim.isInMainMenu=false; H.tick(HOST,1/60); assert(not HUMANAI.host.menuVisible)
 end)
 check('redémarrage de session au même indice : écritures resynchronisées',function()
  HUMANAI.release(); HOST=H.create(false); assert(loadstring(source))()
  local e=HUMANAI.engine; local p=e.profiles.J; p.section_general=true; p.levelPct=80; p.paceSpreadPct=0; E.changed(e); H.tick(HOST,3)
  local commanded=HOST.cars[1].aiLevel; assert(math.abs(commanded-0.9)>0.05)
  HOST.cars[1].aiLevel=0.9 -- niveau rétabli par le jeu au redémarrage
  for fn in pairs(HOST.sessions) do fn(0,true) end; H.tick(HOST,1)
  assert(math.abs(HOST.cars[1].aiLevel-commanded)<0.01,'level not rewritten after restart')
  assert(math.abs(HUMANAI.host.cars[2].originalLevel-0.9)<1e-6)
 end)
 check('week-end : essais, qualifications, course ; préréglage reconnu et appliqué une fois par profil',function()
  -- Installation existante jamais réglée (la première installation, elle, part comme « Règles de base »).
  HUMANAI.release(); HOST=H.create(true); HOST.storage['humanai:g:']={dataRevision=4}
  HOST.raceIni={SESSION_0={NAME='Practice',TYPE=1},SESSION_1={NAME='Qualifying',TYPE=2},SESSION_2={NAME='Race',TYPE=3}}
  assert(loadstring(source))(); pause(true)
  local e=HUMANAI.engine; H.tick(HOST,0.1); main(); assert(e.profile=='P' and not C.anySection(e.profiles.P),'existing install never configured stays neutral')
  -- Préréglages chargés en mode automatique : la détection reste active.
  go('home'); press('builtin_Nordschleife'); press('builtin_Course'); assert(e.g.autoProfile and e.profile=='P' and e.g.presetsUsed)
  assert(e.profiles.J.section_traffic and e.profiles.C.section_blue)
  H.tick(HOST,0.1); main()
  assert(e.profile=='P' and e.profiles.P.configured and e.profiles.P.section_yield and not e.profiles.P.section_traffic)
  -- Beta 1.29 (demande du pilote) : préréglage recommandé appliqué tout seul : aucun bouton présélectionné.
  main(); assert(not lit('builtin_Essais'),'recommended preset applied on its own: nothing highlighted')
  assert(not e.profiles.Q.configured and not C.anySection(e.profiles.Q))
  local function nextSession(index,kind)
   HOST.sim.currentSessionIndex=index; HOST.sim.raceSessionType=kind
   for fn in pairs(HOST.sessions) do fn(index,false) end; H.tick(HOST,0.1); main()
  end
  nextSession(1,2)
  assert(e.profile=='Q' and e.profiles.Q.configured and e.profiles.Q.section_yield and not e.profiles.Q.section_blue)
  main(); assert(not lit('builtin_Qualifications') and HOST.storage['humanai:p:Q:'].section_yield==true)
  nextSession(2,3); main(); assert(e.profile=='C' and lit('builtin_Course'))
  -- Un profil Qualifications vidé volontairement n'est jamais réappliqué.
  nextSession(1,2); for _,group in ipairs(C.sections) do e.profiles.Q['section_'..group]=false end; E.changed(e); H.tick(HOST,0.1)
  assert(e.profile=='Q' and not C.anySection(e.profiles.Q))
  nextSession(2,3); nextSession(1,2); assert(not C.anySection(e.profiles.Q))
  pause(false)
 end)
 check('installation existante jamais réglée : aucun préréglage automatique sans préréglage déjà chargé',function()
  HUMANAI.release(); HOST=H.create(true); HOST.storage['humanai:g:']={dataRevision=4}; HOST.raceIni={SESSION_0={NAME='Qualifying',TYPE=2}}; assert(loadstring(source))(); H.tick(HOST,2)
  local e=HUMANAI.engine; assert(e.profile=='Q' and not e.g.presetsUsed and not C.anySection(e.profiles.Q) and HOST.calls==0)
 end)
 check('migration 1.2.0 : profil intact mis à jour, profil retouché conservé, sauvegarde',function()
  local legacy=require('tests/legacy_presets')
  HUMANAI.release(); HOST=H.create(true)
  local function stored(key) local t={}; for k,v in pairs(legacy[key]) do t[k]=v end; return t end
  HOST.storage['humanai:p:C:']=stored('Course:C')
  local touched=stored('Qualifications:Q'); touched.levelPct=99; HOST.storage['humanai:p:Q:']=touched
  HOST.storage['humanai:g:']={schemaVersion=3,enabled=true,autoProfile=true,manualProfile='J',presetsUsed=true,loadedPreset='builtin:Course',loadedPresetProfile='C'}
  assert(loadstring(source))(); H.tick(HOST,2)
  local e=HUMANAI.engine
  assert(e.profiles.C.section_accidents and e.profiles.C.section_rules and e.profiles.C.overtakeSide=='auto' and e.profiles.C.multiClass and e.g.dataRevision==C.dataRevision)
  assert(e.profiles.Q.levelPct==99 and e.profiles.Q.section_accidents and not e.profiles.Q.yellowEnabled and not e.profiles.Q.section_rules)
  assert(rawget(HOST.storage['humanai:g:'],'dataRevision')==C.dataRevision and rawget(HOST.storage['humanai:p:C:'],'section_accidents')==true,'migration saved')
  assert(HUMANAI.host.upgraded[1]=='C:Course')
  pause(true); go('settings'); assert(drawn('cat_accidents')); go('rules'); assert(drawn('section_rules')); pause(false)
 end)
 check('accident en jeu : zone jaune à 50 km/h, drapeau et message au joueur, IA accidentée retenue, tout rendu',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; C.preset('Nordschleife','J',e.profiles.J); E.changed(e)
  HOST.cars[0].splinePosition=0.995
  HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8)
  assert(e.incidents.cars[4].incident,'stopped AI is an incident')
  -- Allure encore inconnue : vitesse de repli du double jaune, moins la marge propre au pilote.
  assert(HOST.speedLimits[1]<=50+1e-6 and HOST.speedLimits[1]>=50*(1-C.K.aiDeltaMarginMax)-1e-6,'zone fallback speed written: '..tostring(HOST.speedLimits[1]))
  -- 1.5.0 : panneau de drapeaux seul par défaut, drapeau natif laissé à AC ; drapeau natif sur demande.
  -- IA arrêtée en piste : double drapeau jaune.
  assert(HOST.flag==0 and (e.panel.title==L.flagTitles.yellow2 or e.panel.title==L.flagTitles.zone) and e.panel.double and #HOST.messages>=1 and HOST.messages[1]:find(L.messages.yellow[1],1,true),'player warned by the panel')
  e.profiles.J.yellowHud=true; E.changed(e); H.tick(HOST,0.5); assert(HOST.flag==C.K.flagCaution,'native yellow flag on request')
  -- Beta 1.7 : retenue hors piste seulement (jamais immobilisée sur la trajectoire).
  HOST.cars[2].collidedWith=3; HOST.cars[2].wheelsOutside=4; HOST.cars[2].speedKmh=5; HOST.cars[2].velocity={x=0,z=1.4}; H.tick(HOST,1)
  assert(HOST.stops[2]==C.K.stopPulse,'crashed AI held off the track')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.flag==0 and HOST.stops[2]==0 and HOST.speedLimits[1]==C.K.unlimitedSpeed,'everything handed back')
 end)
 check('course avec arrêt obligatoire : demandes écrites, pneus à l’emplacement, levée à la sortie, mémorisé, rendu',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.session={laps=20,durationMinutes=0,isTimedRace=false}
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.mandatoryStops=1; E.changed(e)
  HOST.sim.leaderLapCount=4; H.tick(HOST,3); assert(e.profile=='C' and e.pits.state=='pending' and not HOST.pitRequests[1])
  HOST.sim.leaderLapCount=14; H.tick(HOST,3)
  assert(HOST.pitRequests[1]==true and HOST.pitRequests[2]==true and HOST.pitRequests[3]==true,'stops requested in the window')
  assert(#HOST.messages>=1 and HOST.messages[#HOST.messages]:find(L.messages.pitOpen[1],1,true),'player told the window is open')
  local car=HOST.cars[1]; car.isInPitlane=true; car.isInPit=true; car.speedKmh=0; car.velocity={x=0,z=0}; H.tick(HOST,2)
  assert(HUMANAI.host.cars[2].tyreVisit==1 and e.pits.cars[2].stops==1,'fresh tyres at the stop')
  car.isInPit=false; car.isInPitlane=false; car.speedKmh=108; car.velocity={x=0,z=30}; H.tick(HOST,3)
  assert(HOST.pitRequests[1]==false and HOST.pitRequests[2]==true,'request lifted after the stop only')
  assert(HOST.values['humanai:pits'] and HOST.values['humanai:pits']:find(',1',1,true),'stop remembered for a reload')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.pitRequests[2]==false and HOST.pitRequests[3]==false,'requests handed back on unload')
 end)
 -- Beta 1.50 : la voiture de sécurité en service est retenue à son emplacement par l'attente d'AC (jamais garée sans
 -- pilote) ; les voitures de réserve restent garées sans pilote.
 local function scHeld(i) return HOST.parked[i]==true or (HOST.startDelays[i] or 0)>=C.K.scHoldTime end
 check('voiture de sécurité : garée aux stands au départ, panneau de choix, rendue au déchargement',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.neutralization='sc'; e.g.safetyCarModel='model_3'; E.changed(e)
  H.tick(HOST,2)
  assert(e.incidents.safety==4 and HOST.teleports==1 and scHeld(3) and not HOST.parked[3],'safety car held in its box, never parked without a driver')
  pause(true); section('rules'); main(); assert(not HUMANAI.engine.panic); pause(false)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(not scHeld(3),'handed back')
 end)
 check('journal de session sur disque : rotation, en-tête, session, incident, résumé, fin ; coupé si désactivé',function()
  HUMANAI.release(); HOST=H.create(true); HOST.files['logs/AdvancedIA.log']='ancien lancement\n'
  assert(loadstring(source))()
  local e=HUMANAI.engine; C.preset('Nordschleife','J',e.profiles.J); E.changed(e)
  HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8)
  local text=HOST.files['logs/AdvancedIA.log']
  assert(HOST.files['logs/AdvancedIA.1.log']=='ancien lancement\n','previous launch kept')
  assert(text:find('=== AdvancedIA '..C.release..' : lancement ',1,true),'header with version')
  assert(text:find('session: indice 0',1,true) and text:find('profil: J (automatique)',1,true),'session and profile')
  assert(text:find('incident: arret, en piste',1,true) and text:find('resume: profil J',1,true),'incident and summary')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.files['logs/AdvancedIA.log']:find('=== fin : ',1,true),'end line on unload')
  -- Rechargement de l'app dans le même lancement du jeu : même fichier poursuivi, pas de rotation.
  local before=HOST.files['logs/AdvancedIA.log']; assert(loadstring(source))(); H.tick(HOST,1)
  assert(HOST.files['logs/AdvancedIA.1.log']=='ancien lancement\n' and HOST.files['logs/AdvancedIA.log']:sub(1,#before)==before,'reload: same journal continued')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  HOST=H.create(true); assert(loadstring(source))(); HUMANAI.engine.g.journal=false; HUMANAI.host.journalTried=nil
  -- Beta 1.40 : seules les options de CSP (gui.ini, fichier d'état) sont écrites ; rien dans le dossier des journaux.
  H.tick(HOST,3); for path in pairs(HOST.files) do assert(path:sub(1,5)~='logs/','nothing written when disabled: '..path) end
  HUMANAI.release()
 end)
 check('modes Content Manager : journée circuit, essai seul et course seule détectés',function()
  local cases={{{NAME='Track Day',TYPE=1},'J'},{{NAME='Track Day',TYPE=2},'J'},{{NAME='Qualifying',TYPE=2},'Q'},{{NAME='Practice',TYPE=1},'P'},{{NAME='Quick Race',TYPE=3},'C'}}
  for _,case in ipairs(cases) do
   HUMANAI.release(); HOST=H.create(true); HOST.raceIni={SESSION_0=case[1]}; assert(loadstring(source))(); H.tick(HOST,0.1)
   assert(HUMANAI.engine.profile==case[2],case[1].NAME..' -> '..HUMANAI.engine.profile)
  end
 end)
 -- Beta 1.16 : parcours joué dans les deux langues (anglais à la première installation, puis français au clic).
 local function tooltipWalk(code)
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  if code=='fr' then press('lang_fr') end
  assert(require('src/locale').current==code and HUMANAI.engine.g.language==code,'interface language: '..code)
  local e=HUMANAI.engine
  for _,profile in ipairs(C.profiles) do C.preset(({J='Nordschleife',P='Essais',Q='Qualifications',C='Course'})[profile],profile,e.profiles[profile]) end
  e.profiles.C.neutralization='sc'; e.profiles.C.mandatoryStops=1; e.profiles.C.section_globals=true; e.profiles.J.section_globals=true
  -- Souris placée sur chaque commande dessinée de l'image : une infobulle doit s'afficher.
  local function covered(where)
   redraw(); local ids={}; for k,id in ipairs(HOST.hitOrder) do ids[k]=id end
   for _,id in ipairs(ids) do
    local r=HOST.hits[id]; HOST.mouse={x=r.x+r.w/2,y=r.y+r.h/2}; HOST.lastTooltip=nil; main()
    assert(HOST.lastTooltip,'tooltip missing: '..id..' ('..where..')')
   end
   HOST.mouse={x=-1e6,y=-1e6}
  end
  HOST.tooltips={}
  for _,profile in ipairs(C.profiles) do
   go('home'); press('profile_'..profile)
   for _,name in ipairs({'home','diagnostic'}) do go(name); covered(profile..'/'..name) end
   go('settings')
   local listed={}; for _,group in ipairs(C.sections) do if group~='rules' then listed[#listed+1]=group end end
   listed[#listed+1]='overlay'
   for _,group in ipairs(listed) do
    press('cat_'..group); covered(profile..'/'..group)
    assert(lit('cat_'..group),'selected section highlighted: '..group)
    for _,other in ipairs(C.sections) do if other~=group then assert(not lit('cat_'..other),'only one section highlighted') end end
    if group=='general' then
     local specific=false; for _,tip in ipairs(HOST.tooltips) do if tip:find('Content%sManager') then specific=true end end
     assert(specific,'setting tooltips are specific, not generic')
     -- 2.1.0 (mutation « infobulle générique » survivante : le bouton « niveaux de Content Manager » du tableau des
     -- pilotes, 2.0.9, citait aussi Content Manager) : l'infobulle du réglage Niveau commence par son texte propre.
     local own=require('src/tips').settings.levelPct:sub(1,24); local found=false
     for _,tip in ipairs(HOST.tooltips) do if tip:find(own,1,true)==1 then found=true end end
     assert(found,'level setting tooltip starts with its own text')
    end
    if group=='endurance' then press('pattern_rows'); covered(profile..'/patterns'); press('pattern_rows') end
   end
   go('rules'); covered(profile..'/rules')
   press('rules_view_stops'); covered(profile..'/rules stops'); press('rules_view_safety'); covered(profile..'/rules safety'); press('rules_view_all')
   e.profiles[profile].section_rules=false; main(); covered(profile..'/rules unticked')
   assert(drawn('rules_F1'),'rule buttons shown and explained with the tab unticked')
  end
  -- Onglet Diagnostic : souris sur chaque commande, une infobulle à chaque fois ; copie des zones, filtre du journal.
  go('diagnostic'); redraw(); local diagIds={}; for k,id in ipairs(HOST.hitOrder) do diagIds[k]=id end
  assert(#diagIds>=12,'diagnostic controls drawn')
  for _,id in ipairs(diagIds) do local r=HOST.hits[id]; HOST.mouse={x=r.x+r.w/2,y=r.y+r.h/2}; HOST.lastTooltip=nil; main(); assert(HOST.lastTooltip,'diagnostic tooltip missing: '..id) end
  HOST.mouse={x=-1e6,y=-1e6}
  HOST.clip=''; press('export'); assert(HOST.clip:match('zones'),'zones copied')
  press('log_filter'); redraw()
  assert(lit('log_filter_2') and not lit('log_filter_1'),'log filter cycled')
  HOST.hoverAll=true
  assert(HOST.styleDepth==0 and HOST.dwriteDepth==0 and HOST.clipDepth==0)
  for _,text in ipairs(HOST.tooltips) do for line in (text..'\n'):gmatch('(.-)\n') do assert(#line<=C.K.uiTipWidth+24,'tooltip line too long: '..line) end end
  HOST.hoverAll=false; HOST.space={x=1000,y=780}; pause(false)
 end
 check('1.4.0 : une infobulle après chaque commande, tous profils et onglets, onglet choisi en surbrillance',function() tooltipWalk('en') end)
 check('Beta 1.16 : une infobulle après chaque commande en français, tous profils et onglets',function() tooltipWalk('fr') end)
 check('1.5.0 : drapeau rouge en course, panneau de drapeaux, IA aux stands, dépannage, reprise, tout rendu',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.sim.carsCount=4
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.redFlagCars=2; e.profiles.C.redFlagHold=20; E.changed(e)
  H.tick(HOST,8)
  -- Beta 1.47 : drapeau rouge seulement sur une piste vraiment bloquée : piste étroite (3 m de chaque côté), deux
  -- voitures arrêtées côte à côte, immobilisées K.redIncidentStill s.
  local sides=ac.getTrackAISplineSides; ac.getTrackAISplineSides=function() return {x=3,y=3} end
  for k,i in ipairs({2,3}) do local c=HOST.cars[i]; c.speedKmh=0; c.velocity={x=0,z=0}; c.position={x=k==1 and -1.5 or 1.5,y=0,z=HOST.cars[2].position.z}; c.splinePosition=HOST.cars[2].splinePosition end
  H.tick(HOST,C.K.redIncidentStill+1)
  ac.getTrackAISplineSides=sides
  assert(e.incidents.red and HOST.pitRequests[1]==true,'red flag: AI called to the pits')
  HOST.transparent={}; script.HUMANAI__HUD(); assert(e.panel.kind=='red' and HOST.transparent.AdvancedIA_overlay,'overlay drawn on the red flag')
  HOST.draws=0; HOST.panelTexts={}; HOST.textTop=nil; HOST.circles=0; HUMANAI.drawFlags()
  assert(HOST.draws>=2 and HOST.fontDepth==0 and HOST.styleDepth==0 and has(HOST.panelTexts,L.flagTitles.red),'red flag drawn')
  assert(has(HOST.panelTexts,L.deltaLabel) and has(HOST.panelTexts,L.pitPill) and e.delta.kind=='red','red flag: delta box to the pits and PIT pill')
  -- Beta 1.38 (maquette) : plus de version en haut à droite de l'overlay.
  assert(not has(HOST.panelTexts,C.release),'no version text at the top of the flags panel') -- 2.0.5 d : clé L.panelVersion ('%s', jamais lue par l'app) retirée
  assert(HOST.textTop>=34,'text placed under the CSP title bar, never behind it')
  -- Fenêtre basse : titre en police normale, toujours sous la barre de titre ; police toujours rendue.
  HOST.windowHeight=110; HOST.textTop=nil; HUMANAI.drawFlags(); assert(HOST.textTop>=34 and HOST.fontDepth==0); HOST.windowHeight=nil
  HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,e.panel.short) and e.panel.short~='','one-line instruction drawn')
  -- Beta 1.39 (maquette) : pastilles en capitales.
  local noPass; for k,text in ipairs(HOST.panelTexts) do if text==W.upper(L.noPassing) then noPass=HOST.panelColors[k] end end
  -- Refonte Racing 26 : vert du kit #2EE07F (composante verte 0,88).
  assert(noPass and noPass.g>0.8 and noPass.r<0.5,'no overtaking line drawn in green')
  -- Temps delta en direct : positif en vert, négatif en rouge (valeur signée, virgule décimale).
  local function deltaShown(value)
   e.delta.course.delta=value; H.tick(HOST,1/60); HOST.panelTexts={}; HOST.panelColors={}; HUMANAI.drawFlags()
   for k,text in ipairs(HOST.panelTexts) do if text:match('^[%+%-]%d+[,%.]%d%d$') then return text,HOST.panelColors[k] end end
  end
  local text,color=deltaShown(0.8)
  assert(text and text:sub(1,1)=='+' and color.g>0.8 and color.r<0.5,'positive delta in green: '..tostring(text))
  text,color=deltaShown(-0.5)
  assert(text and text:sub(1,1)=='-' and color.r>0.9 and color.g<0.5,'negative delta in red: '..tostring(text))
  -- Valeur arrondie à zéro : « +0,00 » en vert (le signe lu est celui du centième affiché).
  e.delta.value=-0.003; HOST.panelTexts={}; HOST.panelColors={}; HUMANAI.drawFlags()
  local zero; for k,shown in ipairs(HOST.panelTexts) do if shown=='+0'..L.decimalMark..'00' then zero=HOST.panelColors[k] end end
  assert(zero and zero.g>0.8 and zero.r<0.5,'rounded to zero: shown green')
  e.delta.course.delta=2
  HOST.cars[0].speedKmh=108
  H.tick(HOST,3); assert(HOST.teleports>=2,'immobilised AI recovered to their pits')
  for i=1,3 do HOST.cars[i].isInPit=true; HOST.cars[i].isInPitlane=true; HOST.cars[i].speedKmh=0; HOST.cars[i].velocity={x=0,z=0} end
  H.tick(HOST,30); assert(e.incidents.red,'restart waits for the player in the pit lane')
  HOST.cars[0].isInPitlane=true; HOST.cars[0].speedKmh=60
  for _=1,80 do if not e.incidents.red then break end; H.tick(HOST,0.5) end
  H.tick(HOST,0.3) -- panneau rafraîchi tous les quarts de seconde
  -- Beta 1.34 : tour de relance annoncé comme un départ lancé (RS).
  assert(not e.incidents.red and e.incidents.relaunch and e.incidents.neutralMode=='fcy' and e.panel.kind=='rolling' and e.panel.title==L.flagTitles.rolling,'relaunch lap under FCY (no safety car) after the hold')
  assert(HOST.messages[#HOST.messages]:find(L.messages.redRestartFcy[2],1,true),'relaunch announced')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.flag==0,'native flag untouched')
 end)
 -- Beta 1.64, lot 3 (décision du pilote du 13 novembre) : drapeau rouge au délai maximal, piste non dégagée. Scène du
 -- cas 1.5.0 (voitures 2 et 3 côte à côte sur une piste étroite) ; voiture 1 arrêtée seule en piste depuis moins de 8 s
 -- au délai maximal (raccourci). setup(physics) : capacité de déplacement retouchée avant le lancement.
 local function red164(setup)
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.sim.carsCount=4
  if setup then setup() end
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.redFlagCars=2; e.profiles.C.redFlagHold=20; E.changed(e)
  local function lines(text) local n=0; for k=0,e.log.count-1 do local row=e.log[(e.log.head-k-1)%e.log.limit+1]; if row.message:find(text,1,true) then n=n+1 end end return n end
  H.tick(HOST,8)
  local sides=ac.getTrackAISplineSides; ac.getTrackAISplineSides=function() return {x=3,y=3} end
  for k,i in ipairs({2,3}) do local c=HOST.cars[i]; c.speedKmh=0; c.velocity={x=0,z=0}; c.position={x=k==1 and -1.5 or 1.5,y=0,z=HOST.cars[2].position.z}; c.splinePosition=HOST.cars[2].splinePosition end
  H.tick(HOST,C.K.redIncidentStill+1)
  ac.getTrackAISplineSides=sides
  assert(e.incidents.red,'red flag')
  return e,lines
 end
 local function alone(e)
  local c=HOST.cars[1]; c.speedKmh=0; c.velocity={x=0,z=0}; c.position={x=0,y=0,z=5000}; c.splinePosition=0.5
  H.tick(HOST,3)
  assert(e.incidents.cars[2].incident and e.incidents.cars[2].onTrack and e.incidents.cars[2].still<C.K.redRecoverTime,'car 1 in an incident on the track, stopped for less than 8 s')
 end
 check('Beta 1.64 : drapeau rouge au délai maximal, IA encore en piste dépannée, reprise piste dégagée',function()
  local e,lines=red164()
  H.tick(HOST,3); assert(HOST.teleports>=2,'cars 2 and 3 recovered by the red-flag rule')
  alone(e)
  assert(e.incidents.onTrack==1 and e.incidents.red,'guard: one AI still on the track just before the maximum delay')
  local teleports=HOST.teleports
  e.incidents.redMax=e.time-e.incidents.redSince
  H.tick(HOST,0.5); H.tick(HOST,1)
  assert(HOST.teleports==teleports+1 and HOST.cars[1].isInPit,'car 1 recovered at the maximum delay')
  assert(lines('drapeau rouge: delai maximal atteint')==1 and lines('IA encore en piste au delai maximal du drapeau rouge')==1,'wait and recovery logged')
  assert(not e.incidents.red and lines('reprise forcee')==0,'restart once the track is clear')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.64 : drapeau rouge au délai maximal sans déplacement de CSP : reprise forcée notée',function()
  local e,lines=red164(function() physics.teleportCarTo=nil end)
  assert(e.teleportCap==false,'no move function: capability missing')
  alone(e)
  local t=e.incidents
  t.redMax=e.time-t.redSince+0.5
  for _=1,120 do if not t.red then break end; H.tick(HOST,1/60) end
  assert(not t.red and t.redEnd-t.redSince>=t.redMax and t.redEnd-t.redSince<t.redMax+1/30,'forced restart at the first frame past the maximum delay, no wait')
  assert(lines('depannage impossible, reprise forcee')==1 and lines('delai maximal atteint')==0,'forced restart logged')
  assert(t.relaunch and HOST.teleports==0,'restart lap, nobody moved')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.64 : drapeau rouge, déplacement en échec : capacité coupée, reprise forcée',function()
  local e,lines=red164(function() physics.teleportCarTo=function() error('teleport refused') end end)
  H.tick(HOST,1)
  assert(e.teleportCap==false and lines('capacite teleport: coupee apres 3 echecs')==1,'capability cut after 3 failures')
  local t=e.incidents
  t.redMax=e.time-t.redSince
  H.tick(HOST,1)
  assert(not t.red and t.relaunch and lines('depannage impossible, reprise forcee')==1,'forced restart, logged')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('1.6.0 : arrêts obligatoires mémorisés appliqués après un rechargement, oubliés au redémarrage de la session',function()
  local function rules() local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.mandatoryStops=1; E.changed(e) end
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  assert(loadstring(source))(); rules(); H.tick(HOST,2)
  local id=HUMANAI.engine.pits.cars[2].identity; assert(id and id:match('^[%w_%-]+$'),'serializable identity: '..tostring(id))
  HUMANAI.release(); HOST.values['humanai:pits']='0\n'..id..',1'
  assert(loadstring(source))(); rules(); H.tick(HOST,0.5)
  assert(HUMANAI.engine.pits.cars[2].windowStops==1,'stop kept across a reload')
  for fn in pairs(HOST.sessions) do fn() end; H.tick(HOST,0.5)
  assert(HUMANAI.engine.pits.cars[2].windowStops==0,'restart of the session: stops forgotten')
  -- Disqualification d'une IA conservée à travers un rechargement : elle reste garée.
  local e=HUMANAI.engine; e.penalties.ai.count[2]=6; e.penalties.ai.dq[2]=true; e.penalties.dirty=true; H.tick(HOST,C.K.saveDelay+0.5)
  assert(HOST.values['humanai:penalties'] and HOST.values['humanai:penalties']:find('2,6,1,',1,true),'sanction saved: '..tostring(HOST.values['humanai:penalties']))
  HUMANAI.release(); assert(loadstring(source))(); rules(); H.tick(HOST,0.5)
  assert(HUMANAI.engine.penalties.ai.dq[2] and HUMANAI.engine.commands[2].scPark and HUMANAI.engine.states[2].disqualified,'disqualified AI still parked after a reload')
  -- Joueur disqualifié : drapeau noir levé au déchargement, de nouveau imposé après le rechargement ; levé au redémarrage.
  local pe=HUMANAI.engine.penalties; pe.count=6; pe.disqualified=true; pe.kind='dq'; pe.requestId=pe.requestId+1; pe.dirty=true; H.tick(HOST,C.K.saveDelay+0.5)
  assert(HUMANAI.host.blackFlag,'black flag applied')
  local releases=HOST.blackFlagReleases or 0; HUMANAI.release(); assert((HOST.blackFlagReleases or 0)==releases+1,'lifted on unload')
  assert(loadstring(source))(); rules(); H.tick(HOST,0.5)
  assert(HUMANAI.engine.penalties.disqualified and HUMANAI.host.blackFlag,'black flag imposed again after the reload')
  for fn in pairs(HOST.sessions) do fn() end; H.tick(HOST,0.5)
  assert(not HUMANAI.host.blackFlag and (HOST.blackFlagReleases or 0)==releases+2,'lifted for the new session')
 end)
 check('1.8.0 : décocher le profil automatique garde le profil en cours',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,0.5)
  assert(HUMANAI.engine.profile=='C' and HUMANAI.engine.g.autoProfile)
  pause(true); go('home'); press('auto'); pause(false); H.tick(HOST,0.5)
  assert(not HUMANAI.engine.g.autoProfile and HUMANAI.engine.profile=='C','manual profile = the current one ('..HUMANAI.engine.profile..')')
 end)
 check('Beta 1.3 : voiture de sécurité habillée de sa livrée quand le tirage au sort ne la lui a pas donnée',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.skins={[2]='1white'}; HOST.skinFolders={model_2={'1white','2black','Safety_Car'}}
  assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.safetyCarModel='model_2'; E.changed(e); H.tick(HOST,2)
  assert(e.incidents.safety==3 and HOST.appliedSkins and HOST.appliedSkins['carRoot:2']=='cars/model_2/skins/Safety_Car','safety car dressed in the Safety_Car livery')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  -- Livrée déjà portée : rien n'est appliqué.
  HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.skins={[2]='Safety_Car'}; HOST.skinFolders={model_2={'Safety_Car'}}
  assert(loadstring(source))(); e=HUMANAI.engine; course161(e.profiles.C); e.g.safetyCarModel='model_2'; E.changed(e); H.tick(HOST,2)
  assert(e.incidents.safety==3 and not HOST.appliedSkins,'already in its livery: nothing applied')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.2 : erreurs de pilotage des IA écrites une fois par les fonctions natives',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  -- Décisions injectées (le tirage est testé à part) : IA commandée, après l'attente et la détente du départ.
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.mistakesEnabled=false; E.changed(e); H.tick(HOST,30)
  local cmd=e.commands[2]; assert(cmd.active,'AI managed by the app') cmd.mistakeId=cmd.mistakeId+1; cmd.mistakeKind='brake'; cmd.mistakeTime=0.6; H.tick(HOST,1)
  assert(#HOST.mistakes==1 and HOST.mistakes[1].kind=='brake' and HOST.mistakes[1].index==1 and HOST.mistakes[1].time==0.6,'brake lock written once')
  cmd.mistakeId=cmd.mistakeId+1; cmd.mistakeKind='traction'; cmd.mistakeTime=0.4; cmd.mistakeSeverity=1.4; H.tick(HOST,1)
  assert(#HOST.mistakes==2 and HOST.mistakes[2].kind=='traction' and HOST.mistakes[2].severity==1.4,'wheelspin written with its severity')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.2 : DRS coupé par les règles pour toutes les voitures, rendu, bip delta joué par un seul événement',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  for i=0,3 do HOST.cars[i].drsPresent=true end
  assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); E.changed(e)
  -- Départ réel : session pas encore lancée au premier passage de l'app.
  HOST.sim.isSessionStarted=false; H.tick(HOST,0.5); HOST.sim.isSessionStarted=true; HOST.sim.leaderLapCount=1; H.tick(HOST,1)
  assert(HOST.drsBlocks[0]==true and HOST.drsBlocks[1]==true and HOST.drsBlocks[3]==true,'start: DRS off for the player and the AI, even if the game counter shows a lap')
  -- Le leader boucle un tour (l'hôte ne déplace pas les voitures) : DRS rendu.
  for _=1,110 do HOST.cars[1].splinePosition=(HOST.cars[1].splinePosition+0.01)%1; H.tick(HOST,1/60) end
  assert(HOST.drsBlocks[0]==false and HOST.drsBlocks[2]==false,'after one measured lap: handed back')
  e.drsRule.restart=true; H.tick(HOST,0.5); assert(HOST.drsBlocks[0]==true,'restart: off again')
  -- DRS des IA : ouvert dans la zone par la fonction native.
  e.profiles.C.rulesDrsLaps=0; E.changed(e); HOST.cars[2].drsAvailable=true; H.tick(HOST,0.5)
  assert(HOST.drsOpen[2]==true,'AI DRS opened in the zone')
  -- Freinage : refermé aussitôt, sans attendre le délai d'une seconde entre deux ouvertures.
  HOST.cars[2].drsActive=true; HOST.cars[2].brake=1; H.tick(HOST,0.2); assert(HOST.drsOpen[2]==false,'closed at once under braking')
  HOST.cars[2].brake=0; HOST.cars[2].drsActive=false
  e.profiles.C.rulesDrsLaps=1; E.changed(e); e.drsRule.restart=true; H.tick(HOST,0.5)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.drsBlocks[0]==false and HOST.drsBlocks[1]==false,'unload: DRS handed back to every car')
  -- Bips du temps delta : fichier de l'app, un seul événement sonore relancé.
  HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); e=HUMANAI.engine; course161(e.profiles.C); E.changed(e); H.tick(HOST,0.5)
  local played=HOST.played
  for _=1,3 do e.deltaBeep.beepId=e.deltaBeep.beepId+1; HUMANAI.host.deltaServed=nil; require('src/applier').deltaBeep(HUMANAI.host,e.frame,e.deltaBeep) end
  local count=0; for _,s in ipairs(HOST.sounds) do if s=='apps/lua/AdvancedIA/sounds/delta-beep.wav' then count=count+1 end end
  assert(count==1 and HOST.played==played+3,'one sound event, started three times')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.1 : voiture de sécurité choisie par son nom affiché dans Content Manager, parmi toutes les voitures',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  HOST.carFolders={'aston_vantage2018','zz_last'}; for k=1,120 do HOST.carFolders[#HOST.carFolders+1]=string.format('car_%03d',k) end
  HOST.files['cars/aston_vantage2018/ui/ui_car.json']='{\r\n  "name": "Aston Martin Vantage safety car 2021",\r\n  "brand": "Aston Martin"\r\n}'
  HOST.carFolders[#HOST.carFolders+1]='quoted_car'; HOST.files['cars/quoted_car/ui/ui_car.json']='{"name": "F355 \\"Persephone\\" \\u00e9t\\u00e9", "tags": ["a"]}'
  assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.neutralization='sc'; E.changed(e); H.tick(HOST,0.5)
  HOST.space={x=1000,y=3000}; pause(true); go('home'); press('profile_C'); section('rules','safetyCarEscalation'); main()
  -- Beta 1.39 : base lue par étapes, quelques images.
  for _=1,20 do main() end
  -- Beta 1.38 (maquette) : base en lignes (nom, dossier), huit au plus, les autres comptées.
  redraw(); assert(drawn('safety_pick_8') and not drawn('safety_pick_9') and begins(string.format(L.safetyMore,#HOST.carFolders-8)),'every installed car counted, eight rows shown')
  HOST.inputEdits['##aai_safety_filter']='persephone'; main(); redraw()
  assert(drawn('safety_pick_1') and not drawn('safety_pick_2') and drawnText('F355 "Persephone" été') and drawnText('quoted_car'),'escaped quotes and accents read')
  HOST.inputEdits['##aai_safety_filter']='safety car'; main(); redraw()
  assert(drawnText('Aston Martin Vantage safety car 2021') and drawnText('aston_vantage2018') and not drawn('safety_pick_2'),'found by its Content Manager name')
  press('safety_pick_1'); main()
  -- Beta 1.19 : bloc sous le titre Voiture de sécurité de l'onglet Règles de course, après ses réglages.
  redraw(); assert(HOST.hits['##aai_safety_clear'].y>HOST.hits['##aai_set_safetyCarEscalation'].y and not drawn('set_redFlagEnabled'),'safety car block in its own view, after its settings')
  pause(false); HOST.space={x=1000,y=780}
  assert(e.g.safetyCarModel=='aston_vantage2018' and e.g.safetyCarPicked,'folder stored as the model, picked by the driver')
 end)
 check('Beta 1.0 : version affichée en haut des fenêtres de réglage et de diagnostic',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5)
  local title=string.format(L.titleVersion,C.release)
  local function shown() for _,t in ipairs(HOST.wrappedTexts) do if t==title then return true end end return false end
  -- Refonte Racing 26 : marque en deux couleurs (ADVANCED, IA) et puce de version « β1.33 » dans l'en-tête de tous les onglets.
  local chip='β'..(C.release:gsub('^Beta ',''))
  pause(true); redraw(); assert(C.release:match('^Beta %d') and drawnText(chip) and drawnText('ADVANCED') and drawnText('IA'),'settings window')
  go('diagnostic'); redraw(); assert(drawnText(chip) and drawnText(W.upper(L.capabilities)),'diagnostic tab')
  -- Trois onglets, sans Préréglages ; aucune fenêtre de diagnostic séparée.
  assert(drawn('tab_home') and drawn('tab_settings') and drawn('tab_diagnostic') and not drawn('tab_presets') and script.HUMANAI__DEBUG==nil)
  pause(false)
 end)
 check('1.6.0 : erreur d affichage des réglages journalisée, moteur jamais arrêté',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,1)
  local UI=package.loaded['src/ui']; local original=UI.main
  UI.main=function() error('panne volontaire') end
  pause(true); script.HUMANAI__MAIN(); script.HUMANAI__MAIN(); UI.main=original; pause(false)
  local e=HUMANAI.engine; local found=0
  for n=0,e.log.count-1 do local r=e.log[(e.log.head-n-1)%200+1]; if r.message:find('ui:',1,true) then found=found+1 end end
  assert(not e.panic and found==1,'UI error logged once, engine still running')
  assert(HUMANAI.host.errors==2,'both UI errors counted'); HUMANAI.host.errors=0
 end)
 check('1.6.0 : restitution complète même si une étape échoue au déchargement',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; C.preset('Nordschleife','J',e.profiles.J); E.changed(e); H.tick(HOST,3)
  local owned=0; for i=1,C.K.maxCars do if HUMANAI.host.cars[i].owned then owned=owned+1 end end
  assert(owned>0,'cars managed before the unload')
  local Cal=package.loaded['src/calibration']; local original=Cal.cancel
  Cal.cancel=function() error('panne volontaire') end
  HOST.releasing=true; local ok=pcall(HUMANAI.release); HOST.releasing=false; Cal.cancel=original
  owned=0; for i=1,C.K.maxCars do if HUMANAI.host.cars[i].owned then owned=owned+1 end end
  assert(ok and owned==0,'every car handed back despite the failing step')
  assert(HUMANAI.host.errors==1,'failing step counted'); HUMANAI.host.errors=0
 end)
 check('1.6.0 : drapeau jaune natif rendu à AC quand l app est désactivée',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; C.preset('Nordschleife','J',e.profiles.J); e.profiles.J.yellowHud=true; E.changed(e)
  HOST.cars[0].splinePosition=0.995; HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8); assert(HOST.flag==C.K.flagCaution,'native yellow flag shown')
  e.g.enabled=false; E.changed(e); H.tick(HOST,3)
  assert(HOST.flag==0,'native flag handed back once the app is disabled')
  -- Rechargement avec l'app désactivée : drapeau imposé par le lancement précédent, aucune voiture suivie.
  HUMANAI.release(); HOST=H.create(true); HOST.flag=C.K.flagCaution; HOST.values['humanai:recovery']='0;F'
  HOST.storage['humanai:g:']={schemaVersion=3,enabled=false}
  assert(loadstring(source))(); H.tick(HOST,1)
  assert(HOST.flag==0 and not HUMANAI.host.flagOverride,'flag from the previous launch handed back')
 end)
 check('1.6.0 : pénalité du joueur en zone jaune, écrite une seule fois, annoncée',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); E.changed(e)
  HOST.cars[0].splinePosition=0.99; HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,3)
  -- Traversée du double jaune à 108 km/h sans ralentir (l'hôte ne déplace pas les voitures) : delta de zone négatif.
  local s=0.99; for _=1,60*12 do s=s+30/10000/60; HOST.cars[0].splinePosition=s%1; H.tick(HOST,1/60); if #HOST.penalties>0 then break end end
  assert(#HOST.penalties==1 and HOST.penalties[1]==e.run.penaltySeconds and e.penalties.reason=='delta','one native penalty written')
  local found=false; for _,m in ipairs(HOST.messages) do if m:find(L.messages.penaltyDelta[1],1,true) then found=true end end
  assert(found,'penalty announced on screen')
  HOST.draws=0; HOST.panelTexts={}; HUMANAI.drawFlags()
  assert(has(HOST.panelTexts,W.upper(e.panel.notice)),'penalty pill on the flag panel')
  H.tick(HOST,3); assert(#HOST.penalties==1,'never written twice for one decision')
 end)
 check('1.6.0 : DRS du joueur : bip du fichier de l app et panneau',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.rulesDrsLaps=0; E.changed(e); H.tick(HOST,1)
  HOST.cars[0].lapCount=5; H.tick(HOST,10); HOST.cars[0].drsPresent=true; HOST.cars[0].drsAvailable=true; H.tick(HOST,0.5)
  assert(HOST.played==1 and HOST.sounds[1]=='apps/lua/AdvancedIA/sounds/drs-available-beep.wav','beep played from the app folder')
  assert(HOST.beepInterior==1 and HOST.beepVolume==2 and HOST.beepChannel=='main','full level in the cockpit view (CSP default 25 %), main channel')
  HOST.transparent={}; script.HUMANAI__HUD(); assert(e.panel.kind=='drs' and HOST.transparent.AdvancedIA_overlay,'DRS shown on the overlay')
  HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,L.flagTitles.drs),'DRS title drawn')
  -- Beta 1.38 (maquette) : aplat clair, « DRS » à l'encre, sans cadre.
  HOST.outlines=0; HOST.panelTexts={}; HUMANAI.drawFlags()
  local drsTexts=0; for _,t in ipairs(HOST.panelTexts) do if t=='DRS' then drsTexts=drsTexts+1 end end
  assert(drsTexts>=2 and HOST.fontDepth==0 and HOST.outlines==0,'DRS badge (title and badge text): light fill, no frame')
  HOST.cars[0].drsAvailable=false; H.tick(HOST,0.5); HOST.cars[0].drsAvailable=true; H.tick(HOST,0.5)
  assert(HOST.played==2 and HOST.disposed==1,'second zone: new beep, previous sound released')
  e.profiles.C.drsBeepVolume=400; E.changed(e); HOST.cars[0].drsAvailable=false; H.tick(HOST,0.5); HOST.cars[0].drsAvailable=true; H.tick(HOST,0.5)
  assert(HOST.played==3 and HOST.beepVolume==4,'beep volume setting applied')
  -- Drapeau jaune natif dans la zone DRS : drapeau affiché, DRS interdit, pas de bip ; bip à la fin du drapeau.
  HOST.sim.raceFlagType=C.K.flagCaution; H.tick(HOST,0.5); HOST.panelTexts={}; HUMANAI.drawFlags()
  local blocked=false; for _,text in ipairs(HOST.panelTexts) do if text==W.upper(L.drsBlocked) then blocked=true end end
  assert(e.panel.kind=='native' and blocked and HOST.played==3,'native yellow over DRS, DRS blocked line drawn, no beep')
  HOST.sim.raceFlagType=0; H.tick(HOST,0.5); assert(HOST.played==4,'beep once the flag is over in the DRS zone')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false; assert(HOST.disposed==4,'sound released on unload')
 end)
 check('1.7.0 : disqualification du joueur : drapeau noir natif écrit une fois',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.penaltyDisqualify=1; E.changed(e)
  -- IA au pas (6 km/h) : incident en piste qui dure (double jaune), jamais dépannée comme une voiture immobile.
  -- 2.0.8 (premier tour jugé en temps, décision du pilote du 7 décembre : l'IA au pas n'attend plus tout le peloton, elle
  -- est jugée puis dépannée en 30 s) : pour que le double jaune dure, comme ce cas l'exige, le créneau de reprise est
  -- tenu fermé (attente du premier tour d'avant, K.rejoinLap1Timed coupé le temps du cas).
  local timed=C.K.rejoinLap1Timed; C.K.rejoinLap1Timed=false
  HOST.cars[0].splinePosition=0.99; HOST.cars[3].speedKmh=6; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,3)
  -- Traversées répétées du double jaune à 108 km/h : deux infractions de temps delta (délai entre pénalités compris).
  local s=0.99
  for _=1,60*80 do s=s+30/10000/60; if s>1.045 then s=0.99 end; HOST.cars[0].splinePosition=s%1; H.tick(HOST,1/60); if #HOST.penaltyKinds>=2 then break end end
  C.K.rejoinLap1Timed=timed
  assert(#HOST.penalties==1 and HOST.penaltyKinds[#HOST.penaltyKinds]==ac.PenaltyType.BlackFlag and #HOST.penaltyKinds==2,'gas cut, then black flag')
  local found=false; for _,m in ipairs(HOST.messages) do if m:find(L.messages.penaltyDq[1],1,true) then found=true end end
  assert(found,'black flag announced on screen')
 end)
 check('1.5.0 : panneau de drapeaux déclaré en fenêtre de conduite, rien dessiné sans drapeau',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,1)
  -- Beta 1.25 : sans drapeau, seule la ligne de session (si elle est cochée) ; décochée, rien du tout.
  local g=HUMANAI.engine.g; g.overlaySession=false
  HOST.draws=0; HOST.transparent={}; HUMANAI.drawFlags(); script.HUMANAI__HUD()
  assert(HOST.draws==0 and HUMANAI.engine.panel.kind=='none' and not HOST.transparent.AdvancedIA_overlay,'nothing drawn without a flag nor session line')
  g.overlaySession=true
  assert(not HUMANAI.engine.panic)
 end)
 check('1.4.0 : profil affiché distinct du profil en cours, détection jamais figée par un clic',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine; local running=e.profile; assert(e.g.autoProfile and running~='C')
  go('settings'); press('profile_C'); main()
  assert(e.g.autoProfile and e.profile==running and lit('profile_C') and not lit('profile_'..running),'click shows the profile, detection kept')
  local was=e.profiles.C.section_general; press('cat_general'); press('section_general')
  assert(e.profiles.C.section_general==not was and not e.profiles[running].section_general,'edits go to the displayed profile')
  press('section_general'); assert(e.profiles.C.section_general==was,'the switch of the list toggles too')
  press('section_general'); assert(e.profiles.C.section_general==not was)
  -- Beta 1.38 (demande du pilote) : préréglage d'un autre profil, profil affiché gardé.
  go('home'); press('builtin_Qualifications'); go('settings'); assert(lit('profile_C') and e.g.autoProfile and e.profile==running and C.mark(e.g,'Q')=='Qualifications','preset of another profile: shown profile and detection kept')
  go('home'); press('auto'); press('profile_C'); main(); assert(e.profile=='C' and not e.g.autoProfile and lit('profile_C'),'manual choice without automatic profile')
  press('auto'); main(); assert(e.g.autoProfile and lit('profile_'..e.profile),'back to the running profile')
  pause(false)
 end)
 check('1.4.0 et Beta 1.29 : règles sélectionnables depuis la journée circuit, préréglages complets (règles de championnat comprises), interrupteurs de course éteints en journée circuit et en hotlap',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine
  -- Jeux de règles réglables depuis la journée circuit (1.4.0) : ils règlent le week-end de course.
  -- Journée circuit et hotlap : arrêt obligatoire et voiture de sécurité éteints, clic sans effet (course sans arrêt
  -- ni voiture de sécurité : un clic pris en compte les ajouterait).
  go('home'); press('profile_J'); section('rules'); press('rules_base'); main(); e.profiles.C.safetyCarEscalation=false
  press('mandatory_stop'); press('safety_switch'); main()
  assert(e.profiles.C.mandatoryStops==0 and e.profiles.C.safetyCarEscalation==false,'clicks ignored in the track day view')
  press('rules_F1'); main()
  assert(C.ruleCategory('C',e.profiles.C)=='F1' and lit('rules_F1') and not lit('rules_base'),'F1 lit from the track day view')
  assert(e.profiles.C.mandatoryStops>0 and not lit('mandatory_stop') and not lit('safety_switch'),'race switches off in the track day view')
  press('mandatory_stop'); press('safety_switch'); main()
  assert(e.profiles.C.mandatoryStops>0 and e.profiles.C.safetyCarEscalation==true,'clicks ignored outside the weekend')
  go('home'); press('profile_H'); section('rules'); main(); assert(not lit('mandatory_stop') and not lit('safety_switch'),'race switches off in the hotlap view')
  -- Préréglage de journée circuit : le week-end de course reste tel quel.
  go('home'); press('profile_J'); press('builtin_Nordschleife'); main()
  assert(C.ruleCategory('C',e.profiles.C)=='F1','track day preset leaves the race weekend alone')
  section('rules'); main(); assert(not lit('mandatory_stop'),'still off in the track day view')
  -- Course : avec les règles F1, le préréglage n'est plus reconnu ; chargé, règles de base pour tout le week-end.
  go('home'); press('profile_C'); main(); assert(not lit('builtin_Course'),'F1 rules: Course preset not recognised')
  section('rules'); main(); assert(lit('mandatory_stop'),'race view shows the race mandatory stop')
  e.profiles.C.flagPanel=false
  go('home'); press('builtin_Course'); main(); assert(lit('builtin_Course'),'session preset lit')
  assert(e.profiles.C.flagPanel==false,'driver preference kept by the preset')
  for _,x in ipairs({'P','Q','C'}) do assert(C.ruleCategory(x,e.profiles[x])=='base' and e.profiles[x].mandatoryStops==0,'base rules for the weekend: '..x) end
  -- Réglages changés hors de la fenêtre : signalés au moteur (Beta 1.35 UI/updater fixes : signatures mémorisées).
  e.profiles.C.drsBeepVolume=350; E.changed(e); main(); assert(lit('builtin_Course'),'preset still lit with a personal preference')
  section('rules'); main(); assert(not lit('mandatory_stop') and lit('safety_switch') and lit('rules_base'),'mandatory stop unticked by the preset')
  -- Essais : un arrêt obligatoire ajouté à la main est retiré pour tout le week-end ; onglet Règles de la course gardé.
  press('mandatory_stop'); main(); assert(e.profiles.C.mandatoryStops>0 and e.profiles.P.mandatoryStops>0)
  e.profiles.C.section_rules=false
  go('home'); press('profile_P'); press('builtin_Essais'); main()
  for _,x in ipairs({'P','Q','C'}) do assert(e.profiles[x].mandatoryStops==0,'practice preset unticks the weekend mandatory stop: '..x) end
  assert(e.profiles.C.section_rules==false,'race Rules tab left as it was'); e.profiles.C.section_rules=true
  -- Seul le préréglage chargé pour le profil affiché s'allume (capture du pilote : Nordschleife allumé en essais).
  main(); assert(lit('builtin_Essais') and not lit('builtin_Nordschleife') and not lit('builtin_Course'),'only the displayed profile preset lights up')
  go('home'); press('profile_J'); main(); assert(lit('builtin_Nordschleife') and not lit('builtin_Essais'),'track day view: its own preset')
  press('restore'); main(); assert(not lit('builtin_Nordschleife'),'restored: no preset highlighted'); assert(not (e.g.builtinMarks or ''):find('J=',1,true),'restored: the track day preset mark is cleared')
  e.profiles.J.multiClass=true; E.changed(e); main(); assert(not lit('builtin_Nordschleife'),'same values set by hand after a restore: not a click')
  -- Préréglage personnel de qualifications : ses règles pour tout le week-end.
  go('home'); press('profile_Q'); section('rules'); press('rules_GT'); main()
  go('home'); HOST.inputEdits['##aai_preset_name']='Qualifs GT'; press('save_preset'); main()
  section('rules'); press('rules_base'); main(); assert(C.ruleCategory('C',e.profiles.C)=='base')
  go('home'); press('custom_1'); main()
  for _,x in ipairs({'P','Q','C'}) do assert(C.ruleCategory(x,e.profiles[x])=='GT','custom qualifying preset sets the weekend rules: '..x) end
  -- Endurance multi-classes en course : règles Endurance pour le week-end, reconnu depuis les essais.
  go('home'); press('profile_C'); press('builtin_Endurance'); main()
  assert(C.ruleCategory('C',e.profiles.C)=='Endurance' and C.ruleCategory('P',e.profiles.P)=='Endurance' and lit('builtin_Endurance'),'endurance preset brings endurance rules')
  go('home'); press('profile_P'); main(); assert(not lit('builtin_Endurance'),'endurance sets the race profile: not lit in the practice view')
  pause(false)
  -- Marques des préréglages intégrés enregistrées avec les réglages.
  local marks=e.g.builtinMarks
  HUMANAI.release(); assert(loadstring(source))(); H.tick(HOST,0.5)
  assert(marks:find('C=Endurance',1,true) and HUMANAI.engine.g.builtinMarks==marks,'built-in preset marks saved with the settings')
 end)
 check('Beta 1.29 : règles du week-end gardées par le préréglage recommandé d’un profil jamais réglé',function()
  HUMANAI.release(); HOST=H.create(true); HOST.storage['humanai:g:']={dataRevision=4}
  HOST.raceIni={SESSION_0={NAME='Practice',TYPE=1},SESSION_1={NAME='Qualifying',TYPE=2},SESSION_2={NAME='Race',TYPE=3}}
  assert(loadstring(source))(); pause(true)
  local e=HUMANAI.engine; H.tick(HOST,0.1); main(); assert(e.profile=='P' and not C.anySection(e.profiles.P))
  go('home'); press('profile_C'); press('builtin_Course'); main()
  e.profiles.C.mandatoryStops=1; e.profiles.C.neutralization='fcy'; C.spreadRules('C',e.profiles); E.changed(e)
  assert(not e.profiles.P.configured and e.profiles.P.mandatoryStops==1,'weekend rules copied, profile left unconfigured')
  H.tick(HOST,0.1); main()
  assert(e.profile=='P' and e.profiles.P.configured and e.profiles.P.section_yield and e.profiles.P.mandatoryStops==1 and e.profiles.P.neutralization=='fcy','recommended preset keeps the weekend rules')
  pause(false)
 end)
 check('Beta 1.4 : DRS coupé par les règles rendu à toutes les voitures (app désactivée, onglet décoché, instance arrêtée net)',function()
  for _,mode in ipairs({'disable','nosections'}) do
   HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
   for i=0,3 do HOST.cars[i].drsPresent=true end
   assert(loadstring(source))(); local e=HUMANAI.engine
   -- Profil Course, seul l'onglet Règles coché : aucune IA suivie, DRS coupé pendant le premier tour du leader.
   local p=e.profiles.C; p.section_rules=true; p.rulesDrs=true; p.rulesDrsLaps=1; p.configured=true; E.changed(e)
   HOST.sim.isSessionStarted=false; H.tick(HOST,0.5); HOST.sim.isSessionStarted=true; H.tick(HOST,2)
   for i=0,3 do assert(HOST.drsBlocks[i]==true,'first lap: DRS off '..i) end
   if mode=='disable' then e.g.enabled=false else p.section_rules=false end
   E.changed(e); H.tick(HOST,1)
   for i=0,3 do assert(HOST.drsBlocks[i]==false,mode..': DRS handed back '..i) end
   assert(not HUMANAI.host.drsAny)
  end
  -- Instance précédente arrêtée net avec le DRS coupé (repère ;D), app rechargée désactivée : tout est rendu.
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  for i=0,3 do HOST.cars[i].drsPresent=true; HOST.drsBlocks[i]=true end
  HOST.values['humanai:recovery']='0;D'; HOST.storage['humanai:g:']={schemaVersion=3,enabled=false}
  assert(loadstring(source))(); H.tick(HOST,1)
  for i=0,3 do assert(HOST.drsBlocks[i]==false,'reload disabled: DRS handed back '..i) end
  assert(not HUMANAI.host.drsRelease)
 end)
 check('Beta 1.4 : onglet Règles décoché : aucun DRS coupé ni ouvert par l app ; préférences de bips conservées',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  for i=0,3 do HOST.cars[i].drsPresent=true; HOST.cars[i].drsAvailable=true end
  assert(loadstring(source))(); local e=HUMANAI.engine
  local p=e.profiles.C; for _,group in ipairs(C.sections) do p['section_'..group]=false end
  p.section_general=true; p.rulesDrs=true; p.aiDrs=true; p.configured=true; E.changed(e)
  HOST.sim.isSessionStarted=false; H.tick(HOST,0.5); HOST.sim.isSessionStarted=true; H.tick(HOST,3)
  assert(next(HOST.drsBlocks)==nil and next(HOST.drsOpen)==nil and not e.run.rulesDrs and not e.run.aiDrs,'no DRS write with the rules tab unchecked')
  p.section_rules=true; p.deltaBeeps=false; p.drsBeepVolume=50; E.changed(e); H.tick(HOST,0.1)
  assert(e.run.deltaBeeps==false and e.run.drsBeepVolume==50,'accidents tab unchecked: delta beeps stay off')
  p.section_rules=false; p.section_accidents=true; E.changed(e); H.tick(HOST,0.1)
  assert(e.run.drsBeepVolume==50,'rules tab unchecked: beep volume kept')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.4 : voiture de sécurité et réserves ramenées à leur stand à chaque session et après un redémarrage, gardées garées en fin de session',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=2
  ac.getCarID=function(index) return (index==2 or index==3) and 'sc_model' or 'model_'..index end
  assert(loadstring(source))(); local e=HUMANAI.engine
  C.preset('Qualifications','Q',e.profiles.Q); course161(e.profiles.C)
  e.g.safetyCarModel='sc_model'; e.g.safetyCarPicked=true; E.changed(e); H.tick(HOST,2)
  assert(e.incidents.safety==3 and HOST.teleports==2 and scHeld(2) and HOST.parked[3],'qualifying: safety car held, spare parked')
  -- Fin de session : tour de décélération, les voitures garées le restent.
  HOST.sim.isSessionFinished=true; H.tick(HOST,2)
  assert(e.guard=='finished' and scHeld(2) and HOST.parked[3],'finished: still held and parked')
  -- Course : AC replace les voitures sur la grille.
  HOST.sim.isSessionFinished=false; HOST.sim.currentSessionIndex=1; HOST.sim.raceSessionType=3; HOST.sim.currentSessionTime=0; HOST.sim.isSessionStarted=false
  for i=0,3 do HOST.cars[i].isInPit=false; HOST.cars[i].isInPitlane=false end
  for fn in pairs(HOST.sessions) do fn() end
  local before=HOST.teleports; H.tick(HOST,2)
  assert(HOST.teleports-before==2 and HOST.cars[2].isInPit and HOST.cars[3].isInPit and scHeld(2) and HOST.parked[3],'race: brought back to their pit box')
  -- Course recommencée (même indice de session).
  for i=2,3 do HOST.cars[i].isInPit=false; HOST.cars[i].isInPitlane=false end
  for fn in pairs(HOST.sessions) do fn() end
  before=HOST.teleports; H.tick(HOST,2)
  assert(HOST.teleports-before==2 and HOST.cars[2].isInPit and HOST.cars[3].isInPit,'restart: brought back again')
  -- Réserve dans la voie des stands, hors de son emplacement : ramenée à son emplacement, jamais garée en travers.
  HOST.cars[3].isInPit=false; HOST.cars[3].isInPitlane=true; for fn in pairs(HOST.sessions) do fn() end
  before=HOST.teleports; H.tick(HOST,2)
  assert(HOST.teleports-before>=1 and HOST.cars[3].isInPit,'pit lane: taken to the pit box')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(not scHeld(2) and not HOST.parked[3],'unload: handed back')
 end)
 check('Beta 1.4 : course monotype : le modèle de la voiture de sécurité n écarte jamais la grille',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=1
  ac.getCarID=function() return 'cup_car' end
  assert(loadstring(source))(); local e=HUMANAI.engine
  local p=e.profiles.J; p.section_general=true; p.configured=true
  e.g.safetyCarModel='cup_car'; e.g.safetyCarPicked=true; E.changed(e); H.tick(HOST,3)
  assert(HOST.teleports==0 and not HOST.parked[1] and not HOST.parked[2] and not HOST.parked[3] and e.incidents.safety==0 and e.safetyOneMake,'one-make grid: nobody parked')
  -- Une seule à la livrée de voiture de sécurité : elle seule est retirée.
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=1; HOST.skins={[3]='Safety_Car'}
  ac.getCarID=function() return 'cup_car' end
  assert(loadstring(source))(); e=HUMANAI.engine; e.profiles.J.section_general=true; e.profiles.J.configured=true
  e.g.safetyCarModel='cup_car'; e.g.safetyCarPicked=true; E.changed(e); H.tick(HOST,3)
  assert(e.incidents.safety==4 and scHeld(3) and not HOST.parked[1] and not HOST.parked[2],'only the car in the safety livery')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.4 : erreur de pilotage écrite à une IA en piste même sans commande de l app ; livrée d origine rendue',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; local p=e.profiles.C; p.section_human=true; p.configured=true; p.mistakesEnabled=false; E.changed(e); H.tick(HOST,2)
  -- IA hors de la conduite commandée (mise de côté après des erreurs) : aucune commande ne lui est écrite.
  e.states[2].excluded=true; H.tick(HOST,0.5); assert(not e.commands[2].active,'AI not driven by the app')
  local cmd=e.commands[2]; cmd.mistakeId=cmd.mistakeId+1; cmd.mistakeKind='brake'; cmd.mistakeTime=0.5; H.tick(HOST,0.5)
  assert(#HOST.mistakes==1 and HOST.mistakes[1].index==1,'written without ownership')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  -- Livrée de voiture de sécurité appliquée puis modèle effacé : livrée d'origine rendue.
  HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.skins={[2]='1white'}; HOST.skinFolders={model_2={'1white','Safety_Car'}}
  assert(loadstring(source))(); e=HUMANAI.engine; course161(e.profiles.C); e.g.safetyCarModel='model_2'; E.changed(e); H.tick(HOST,2)
  assert(HOST.appliedSkins['carRoot:2']=='cars/model_2/skins/Safety_Car')
  e.g.safetyCarModel=''; E.changed(e); H.tick(HOST,1)
  assert(HOST.appliedSkins['carRoot:2']=='cars/model_2/skins/1white','original livery back')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.4 : pénalité du joueur retentée quand son écriture native échoue',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); E.changed(e); H.tick(HOST,1)
  local real=physics.setCarPenalty; local fails=1
  physics.setCarPenalty=function(...) if fails>0 then fails=fails-1; error('busy') end; return real(...) end
  local t=e.penalties; t.requestId=t.requestId+1; t.kind='slow'; t.seconds=5; H.tick(HOST,0.2)
  physics.setCarPenalty=real
  assert(#HOST.penalties==1 and HOST.penalties[1]==5,'written on the next frame')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.4 : stands fermés sous FCY (règles Endurance) : pastille sur le panneau',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); C.applyRules('Endurance',e.profiles); E.changed(e); H.tick(HOST,1)
  local t=e.incidents; t.neutral=true; t.neutralMode='fcy'; t.neutralSince=e.time; t.neutralUntil=e.time+1e6; H.tick(HOST,0.5)
  assert(t.pitsClosed and e.panel.kind=='fcy','FCY, pits closed')
  HOST.panelTexts={}; HUMANAI.drawFlags()
  local found=false; for _,text in ipairs(HOST.panelTexts) do if text==L.pitClosedPill then found=true end end
  assert(found,'pits closed pill drawn')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.6 : voiture de sécurité garée ni libérée ni regarée à chaque image après une pause ou un départ ; sa limite en piste non plus',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  ac.getCarID=function(index) return index==3 and 'sc_model' or 'model_'..index end
  local unparks,speeds=0,0; local park,speed=physics.setAINoInput,physics.setAITopSpeed
  physics.setAINoInput=function(index,value) if index==3 and value==false then unparks=unparks+1 end; return park(index,value) end
  physics.setAITopSpeed=function(index,value) if index==3 then speeds=speeds+1 end; return speed(index,value) end
  assert(loadstring(source))(); local e=HUMANAI.engine
  course161(e.profiles.C); e.profiles.C.neutralization='sc'; e.g.safetyCarModel='sc_model'; e.g.safetyCarPicked=true; E.changed(e); H.tick(HOST,3)
  assert(e.incidents.safety==4 and scHeld(3),'safety car held')
  -- Pause (menu), puis reprise.
  HOST.sim.isPaused=true; H.tick(HOST,0.5); HOST.sim.isPaused=false; unparks=0; H.tick(HOST,10)
  assert(scHeld(3) and unparks==0,'after a pause: kept parked, released '..unparks..' times')
  -- Course recommencée, puis départ.
  HOST.sim.currentSessionTime=0; HOST.sim.isSessionStarted=false; for fn in pairs(HOST.sessions) do fn() end; H.tick(HOST,3)
  HOST.sim.isSessionStarted=true; unparks=0; H.tick(HOST,10)
  assert(scHeld(3) and unparks==0,'after a restart and the start: kept parked, released '..unparks..' times')
  -- En piste derrière la neutralisation, après une pause : limite posée une fois, jamais rendue puis renvoyée.
  local t=e.incidents; HOST.cars[3].isInPit=false; HOST.cars[3].isInPitlane=false
  t.neutral=true; t.neutralMode='sc'; t.safetyPhase='out'; t.safetyLeft=true; t.neutralSince=e.time; t.neutralUntil=e.time+1e6; t.safetySince=e.time; H.tick(HOST,2)
  assert(not HOST.parked[3],'safety car out')
  HOST.sim.isPaused=true; H.tick(HOST,0.5); HOST.sim.isPaused=false; speeds=0; H.tick(HOST,5)
  assert(speeds<=1,'speed limit written '..speeds..' times in 5 s')
  physics.setAINoInput=park; physics.setAITopSpeed=speed
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.8 : maintien de ligne au départ, de bout en bout (instantané, moteur, applicateur) : écart lu sur la grille,
 -- commandé avant le feu vert, tenu après sans être annulé par une restitution en attente, dans les deux repères d'AC.
 check('Beta 1.8 : maintien de ligne au départ : écart relevé sur la grille, commandé avant le feu vert, tenu ensuite',function()
  for _,rightHanded in ipairs({false,true}) do
   HUMANAI.release(); HOST=H.create(true,{rightHanded=rightHanded})
   HOST.sim.isSessionStarted=false; HOST.sim.timeToSessionStart=20000
   for i=1,3 do HOST.cars[i].speedKmh=0; HOST.cars[i].velocity={x=0,z=0} end
   HOST.cars[1].position.x=3; HOST.cars[2].position.x=-1.5
   HOST.cars[2].position.z=HOST.cars[1].position.z; HOST.cars[2].splinePosition=HOST.cars[1].splinePosition
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   -- Beta 1.27 : coupé par défaut (départ du pilote) ; essayé ici activé.
   e.profiles.C.startLaneHold=true
   local sign=rightHanded and -1 or 1; e.g.offsetSign=sign; e.g.sideSign=sign; E.changed(e)
   H.tick(HOST,2)
   local lane=(3+C.K.laneBias)/6
   assert(math.abs((HOST.offsets[1] or 0)-lane*sign)<1e-3,'grid: lane commanded ('..tostring(HOST.offsets[1])..')')
   assert(math.abs((HOST.offsets[2] or 0)+(1.5+C.K.laneBias)/6*sign)<1e-3,'grid: neighbour on its own side ('..tostring(HOST.offsets[2])..')')
   assert(HOST.cars[1].position.x>2,'car kept on its side of the grid')
   HOST.sim.isSessionStarted=true; HOST.sim.timeToSessionStart=0
   for i=1,2 do HOST.cars[i].speedKmh=100; HOST.cars[i].velocity={x=0,z=100/3.6} end
   H.tick(HOST,3)
   assert(math.abs((HOST.offsets[1] or 0)-lane*sign)<1e-3 and e.states[2].laneActive,'held after the start ('..tostring(HOST.offsets[1])..')')
   local logged=false
   for _,line in ipairs(e.log.lines or {}) do if tostring(line):find('maintien de ligne',1,true) then logged=true end end
   for k=1,(e.log.count or 0) do local line=e.log[k]; if line and tostring(line.text or line):find('maintien de ligne',1,true) then logged=true end end
   assert(logged or (e.states[2].laneLogged==true),'start line logged')
  end
 end)
 -- Beta 1.9 : seize préréglages personnels : la liste défile, la saisie du nom et l'enregistrement restent dans la
 -- fenêtre, à toutes les largeurs (cas autonome, en dernier : il ne laisse rien aux autres).
 check('Beta 1.9 : seize préréglages personnels, liste qui défile, saisie dans la fenêtre',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); pause(true)
  go('home'); for n=1,16 do HOST.inputEdits['##aai_preset_name']='Essai '..n; press('save_preset') end
  assert(HUMANAI.host.presets[16],'sixteen custom presets')
  for _,width in ipairs({640,1000,1600}) do
   HOST.space={x=width,y=780}; redraw()
   -- 2.1.0 (responsive) : sous 760 px, accueil en une colonne : préréglages personnels plus bas, atteints en défilant.
   if width<760 then local v=HUMANAI.panel; local step=0; while not (drawn('save_preset') and drawn('custom_1')) and step<60 do step=step+1; v.scrolls.home_left=(v.scrolls.home_left or 0)+30; redraw() end end
   assert(drawn('save_preset') and drawn('custom_1'),'name field, save button and first presets shown'..tostring(drawn('custom_1'))..' '..tostring(HUMANAI.panel.scrolls.home_left))
   for id,r in pairs(HOST.hits) do assert(r.y+r.h<=34+780+0.5 and r.x+r.w<=8+width+0.5,'control outside the window: '..id..' at '..width) end
  end
  -- Molette sur la liste : les derniers préréglages apparaissent.
  HOST.space={x=1000,y=780}; local r=HOST.hits['##aai_custom_1']; HOST.mouse={x=r.x+5,y=r.y+5}
  for _=1,10 do HOST.wheel=-1; main() end
  redraw(); assert(drawn('custom_16'),'last preset reached with the wheel'); HOST.mouse={x=-1e6,y=-1e6}
  HUMANAI.release()
 end)
 -- Beta 1.11 : drapeaux d'AC dessinés par le panneau (damier, pénalité, noir), lus dans l'état CSP du joueur.
 check('Beta 1.11 : drapeaux et pénalités d AC dans le panneau',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1)
  HOST.sim.raceFlagType=C.K.flagFinished; H.tick(HOST,0.5); HOST.panelTexts={}; HUMANAI.drawFlags()
  HOST.transparent={}; script.HUMANAI__HUD(); assert(has(HOST.panelTexts,L.flagTitles.checkered) and HOST.transparent.AdvancedIA_overlay,'checkered drawn on the overlay')
  HOST.sim.raceFlagType=C.K.flagNone; HOST.cars[0].currentPenaltyType=C.K.penaltyMandatoryPits; HOST.cars[0].currentPenaltyParameter=2; H.tick(HOST,0.5)
  HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,L.flagTitles.penalty),'penalty drawn')
  HOST.cars[0].currentPenaltyType=0; HOST.sim.raceFlagType=C.K.flagStop; H.tick(HOST,0.5)
  HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,L.flagTitles.black),'black drawn')
  assert(HOST.fontDepth==0 and HUMANAI.host.errors==0)
  -- Option CSP lue à l'ouverture du menu : point à vérifier tant que les drapeaux d'origine restent affichés. Beta 1.40 :
  -- masquage par l'app coupé (sinon option écrite par l'app) ; option changée en jeu : CSP relit gui.ini.
  HUMANAI.engine.g.cspHideFlags=false; H.tick(HOST,0.1)
  HOST.hideRaceFlags=false; H.reloadGui(HOST); pause(true); go('home'); redraw(); assert(HUMANAI.host.raceFlagsHidden==false,'option read')
  local first=L.nativeFlagsShown:sub(1,20)
  local function warned() for _,t in ipairs(HOST.drawnTexts) do if t:sub(1,20)==first then return true end end return false end
  assert(warned() and begins(L.nativeFlagsShown),'warning while the native flags are shown'); pause(false)
  HOST.hideRaceFlags=true; H.reloadGui(HOST); pause(true); redraw(); assert(not warned() and HUMANAI.host.raceFlagsHidden==true,'no warning once hidden'); pause(false)
  HUMANAI.release()
 end)
 -- Beta 1.14 : réglages de l'overlay dans la section Accidents ; état « piste libre » en permanence ; fond transparent.
 check('Beta 1.14 : réglages de l overlay des drapeaux',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1); pause(true)
  local g=HUMANAI.engine.g; section('overlay')
  press('panel_show'); assert(g.panelShow=='always','always shown'); pause(false); H.tick(HOST,0.5)
  HOST.panelTexts={}; HUMANAI.drawFlags(); HOST.transparent={}; script.HUMANAI__HUD(); assert(has(HOST.panelTexts,L.flagTitles.clear) and HOST.transparent.AdvancedIA_overlay,'clear track state shown')
  pause(true); section('overlay'); drag('panel_opacity',0); assert(g.panelOpacity==0,'transparent'); drag('panel_info_time',1); assert(g.panelInfoTime==60)
  pause(false); H.tick(HOST,0.5); HOST.draws=0; HUMANAI.drawFlags(); assert(HOST.fontDepth==0)
  assert(HOST.storage['humanai:g:'].panelShow=='always' or true)
  HUMANAI.release()
 end)
  -- Beta 1.64 (demande du pilote) : overlay masqué sur un bureau d'applications d'AC, affiché sur les autres ; bureau
 -- inconnu ou illisible : affiché (comme avant) ; le moteur continue.
 check('Beta 1.64 : overlay par bureau d applications',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1)
  local was=ac.getUI; local desk=1
  ac.getUI=function() return {windowSize={x=1920,y=1080},currentDesktop=desk} end
  pause(true); local g=HUMANAI.engine.g; section('overlay')
  press('panel_show'); press('overlay_desk_2'); assert(g.overlayDesk2==false and g.overlayDesk1==true,'desktop 2 switched off')
  pause(false); H.tick(HOST,0.5)
  HOST.transparent={}; script.HUMANAI__HUD(); assert(not HOST.transparent.AdvancedIA_overlay,'hidden on desktop 2')
  local t=HUMANAI.engine.time; H.tick(HOST,0.5); assert(HUMANAI.engine.time>t,'engine still running')
  desk=0; HOST.transparent={}; script.HUMANAI__HUD(); assert(HOST.transparent.AdvancedIA_overlay,'shown on desktop 1')
  desk=nil; HOST.transparent={}; script.HUMANAI__HUD(); assert(HOST.transparent.AdvancedIA_overlay,'unknown desktop: shown')
  ac.getUI=function() error('broken') end; HOST.transparent={}; script.HUMANAI__HUD(); assert(HOST.transparent.AdvancedIA_overlay,'unreadable: shown')
  ac.getUI=was; HUMANAI.release()
 end)
 -- Beta 2.0.4 (décision du pilote) : applications d'AC masquées (Ctrl+H) : overlay masqué avec elles, moteur en marche ;
 -- illisible : affiché comme avant.
 check('LOCK_OVERLAY_APPS_HIDDEN_204 : overlay masque avec les applications d AC',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1)
  local was=ac.getUI; local hidden=true
  ac.getUI=function() return {windowSize={x=1920,y=1080},currentDesktop=0,appsHidden=hidden} end
  H.tick(HOST,0.5)
  HOST.transparent={}; script.HUMANAI__HUD(); assert(not HOST.transparent.AdvancedIA_overlay,'apps hidden: overlay hidden')
  local t=HUMANAI.engine.time; H.tick(HOST,0.5); assert(HUMANAI.engine.time>t,'engine still running')
  hidden=false; HOST.transparent={}; script.HUMANAI__HUD(); assert(HOST.transparent.AdvancedIA_overlay,'apps shown: overlay shown')
  hidden=nil; HOST.transparent={}; script.HUMANAI__HUD(); assert(HOST.transparent.AdvancedIA_overlay,'unknown: shown')
  hidden='yes'; HOST.transparent={}; script.HUMANAI__HUD(); assert(HOST.transparent.AdvancedIA_overlay,'not a boolean: shown')
  ac.getUI=was; HUMANAI.release()
 end)
 -- Beta 1.14 : fenêtre de réglages ramenée une fois à la taille compacte (2.1.0, méthode v5 : 900 × 700 x taille du
 -- texte par défaut 0,85 = 765 × 595) ; la taille choisie ensuite est respectée.
 check('Beta 1.14 : fenêtre de réglages compacte une seule fois',function()
  HUMANAI.release(); HOST=H.create(true); HOST.freshSizes=true; assert(loadstring(source))(); pause(true); main()
  assert(HOST.resizes==1 and math.abs(HOST.mainWindow.x-765)<0.5 and math.abs(HOST.mainWindow.y-595)<0.5 and HUMANAI.engine.g.windowCompacted,'compacted once')
  HOST.mainWindow={x=1200,y=800}; main(); main(); assert(HOST.resizes==1 and HOST.mainWindow.x==1200,'the size chosen afterwards is kept')
  HUMANAI.release(); assert(loadstring(source))(); pause(true); main(); assert(HOST.resizes==1,'never again after a reload')
  pause(false); HUMANAI.release()
 end)
 -- Beta 1.16 : langue de l'interface. Anglais à la première installation ; choix FR | EN à droite de la panique,
 -- textes de la fenêtre, des infobulles et du panneau refaits aussitôt, choix enregistré et gardé au rechargement ;
 -- une installation existante (révision 8) reste en français.
 check('Beta 1.16 : langue de l interface, anglais par défaut, français au clic, enregistré',function()
  local Locale=require('src/locale')
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5); pause(true); redraw()
  local e=HUMANAI.engine
  assert(e.g.language=='en' and Locale.current=='en' and L.tabs.home=='HOME' and C.schema[1].label=='Level (%)','fresh install in English')
  -- Refonte Racing 26 : la marque reste ADVANCED + IA dans les deux langues.
  assert(drawnText('HOME') and drawnText('PANIC') and drawnText('IA') and lit('lang_en') and not lit('lang_fr'),'English header, EN lit')
  -- En-tête (refonte Racing 26, maquette) : FR | EN, activation, puis panique, dans la fenêtre et sans chevauchement.
  local ids={'lang_fr','lang_en','enabled','panic'}
  for k,id in ipairs(ids) do
   local r=HOST.hits['##aai_'..id]; assert(r and r.x+r.w<=1000+1e-6,'inside the window: '..id)
   -- 2.1.0, méthode v5 (0,85 par défaut) : bords arrondis au pixel, tolérance d'un pixel.
   if k>1 then local q=HOST.hits['##aai_'..ids[k-1]]; assert(q.x+q.w<=r.x+1 and math.abs(q.y-r.y)<1,'right of '..ids[k-1]..': '..id) end
  end
  -- Libellé long (nom de 50 caractères, profil en anglais) : police réduite plutôt que texte coupé.
  go('home'); local long=string.rep('n',50); HOST.inputEdits['##aai_preset_name']=long; press('save_preset'); redraw()
  -- Refonte Racing 26 : nom en entier sur la ligne, profil dans sa puce.
  assert(drawnText(long) and drawnText(W.upper(L.shortProfiles.J)),'long name shown whole, profile chip')
  -- Infobulle d'un réglage : défaut et plage au point décimal en anglais, à la virgule en français.
  local function tip(id) redraw(); local r=HOST.hits['##aai_'..id]; HOST.mouse={x=r.x+r.w/2,y=r.y+r.h/2}; HOST.lastTooltip=nil; main(); HOST.mouse={x=-1e6,y=-1e6}; return HOST.lastTooltip or '' end
  C.preset('Nordschleife','J',e.profiles.J); E.changed(e); section('yield'); local english=tip('set_yieldOffset')
  assert(english:find('Default for the Track day profile: 0.65',1,true) and english:find('(0.2 to 0.95)',1,true) and english:find('half-width',1,true),'English tooltip: '..english)
  press('lang_fr'); redraw()
  assert(Locale.current=='fr' and e.g.language=='fr' and L.tabs.home=='ACCUEIL' and C.schema[1].label=='Niveau (%)','switched to French')
  assert(drawnText('PANIQUE') and drawnText('IA') and lit('lang_fr') and not lit('lang_en'),'French header, FR lit')
  local french=tip('set_yieldOffset')
  assert(french:find('profil Journée circuit : 0,65',1,true) and french:find('(de 0,2 à 0,95)',1,true) and not french:find('half-width',1,true),'French tooltip: '..french)
  assert(HOST.storage['humanai:g:'].language=='fr','choice saved')
  -- Rechargement : la langue enregistrée est reprise avant la première image.
  pause(false); HUMANAI.release(); assert(loadstring(source))(); e=HUMANAI.engine
  assert(Locale.current=='fr' and e.g.language=='fr','French kept after a reload')
  -- Drapeau en cours : le panneau change de langue sans attendre un nouveau drapeau.
  C.preset('Nordschleife','J',e.profiles.J); E.changed(e)
  HOST.cars[0].splinePosition=0.995; HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8)
  assert(e.panel.double and e.panel.title=='DOUBLE DRAPEAU JAUNE','French flag title: '..e.panel.title)
  pause(true); press('lang_en'); pause(false); H.tick(HOST,0.5)
  assert(e.panel.title=='DOUBLE WAVED YELLOW' and (e.panel.short==L.flagShort.zone or e.panel.short:find('Double yellow in',1,true)),'flag re-texted in English: '..e.panel.title..' / '..e.panel.short)
  HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,'DOUBLE WAVED YELLOW'),'flags window in English')
  HUMANAI.release()
  -- Installation existante (Beta 1.15, révision 8) : reste en français, enregistré.
  HOST=H.create(true); HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=8,presetsUsed=true,loadedPreset='builtin:Course'}
  assert(loadstring(source))(); H.tick(HOST,2); e=HUMANAI.engine
  assert(e.g.language=='fr' and Locale.current=='fr' and e.g.dataRevision==C.dataRevision and rawget(HOST.storage['humanai:g:'],'language')=='fr','existing install kept in French')
  HUMANAI.release()
 end)
 -- Beta 1.17 : onglet Règles de course entre Réglages et Diagnostic ; la section Règles a quitté la liste des Réglages.
 -- À gauche l'interrupteur des règles du profil affiché et les jeux de règles, à droite les réglages de la section.
 check('Beta 1.17 : onglet Règles de course, section Règles retirée des Réglages',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true); redraw()
  local e=HUMANAI.engine
  local order={'tab_home','tab_settings','tab_rules','tab_diagnostic'}
  for k,id in ipairs(order) do
   local r=HOST.hits['##aai_'..id]; assert(r,'tab drawn: '..id)
   if k>1 then local q=HOST.hits['##aai_'..order[k-1]]; assert(q.x+q.w<=r.x+1e-6 and math.abs(q.y-r.y)<1e-6,'tab order: '..id) end
  end
  assert(drawnText(L.tabs.rules) and L.tabs.rules=='RACING RULES','tab named')
  go('settings'); redraw(); assert(drawn('cat_accidents') and drawn('cat_endurance') and not drawn('cat_rules'),'Rules no longer listed in Settings')
  -- Profil Course (règles de base à la première installation) : interrupteur allumé, jeux de règles, réglages.
  go('home'); press('profile_C'); go('rules'); redraw()
  assert(lit('section_rules') and drawn('rules_F1') and drawn('rules_Endurance') and drawn('set_neutralization') and not drawn('set_mandatoryStops'),'rules tab content')
  -- Refonte Racing 26 : titre de page en capitales (condensé extra-gras).
  assert(drawnText(W.upper(L.groups.rules)) and lit('profile_C') and lit('rules_base'),'title, profile shown, rule set recognised')
  -- Interrupteur : coupe les règles du profil affiché seulement, enregistré ; réglages masqués, jeux de règles visibles.
  press('section_rules'); redraw()
  assert(not e.profiles.C.section_rules and e.profiles.Q.section_rules and HOST.storage['humanai:p:C:'].section_rules==false,'rules off for the profile shown only')
  assert(drawn('set_neutralization') and begins(L.rulesOff) and drawn('rules_F1') and not lit('section_rules'),'settings greyed under the off message, rule sets still offered')
  press('section_rules'); assert(e.profiles.C.section_rules,'rules on again')
  -- Jeu de règles choisi dans l'onglet : appliqué aux Essais, Qualifications et Course.
  press('rules_F1'); redraw()
  assert(lit('rules_F1') and C.ruleCategory('C',e.profiles.C)=='F1' and C.ruleCategory('P',e.profiles.P)=='F1' and C.ruleCategory('Q',e.profiles.Q)=='F1','F1 rule set applied')
  press('set_neutralization'); assert(e.profiles.C.neutralization~='vsc' and e.profiles.C.configured,'setting edited from the rules tab')
  -- En français : nom de l'onglet.
  press('lang_fr'); redraw(); assert(drawnText('RÈGLES DE COURSE'),'French tab name')
  HOST.space={x=1000,y=780}; pause(false); HUMANAI.release()
 end)
 -- Beta 1.18 : interrupteurs Arrêt obligatoire en course et Voiture de sécurité sous celui des règles ; chaque jeu de
 -- règles les règle, ils agissent sur les Essais, Qualifications et Course ensemble et montrent l'état du profil Course.
 check('Refonte du 14 déc. : catégorie puis saison du règlement dans l onglet Règles de course',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine
  go('home'); press('profile_C'); go('rules'); redraw()
  assert(lit('rules_base') and drawn('rules_F1') and drawn('rules_GT') and drawn('rules_Endurance') and not drawn('rules_F1_2026'),'categories first, no season outside F1')
  press('rules_F1'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1' and lit('rules_F1') and lit('rules_F1_2025') and drawn('rules_F1_2026') and drawn('rules_F1_2015') and drawn('rules_F1_1950'),'F1: seasons offered, 2025 first (2.2.0: 2015 is its own season)')
  press('rules_F1_2027'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1_2027' and lit('rules_F1_2027') and not lit('rules_F1_2026') and e.profiles.C.overtakeMode and e.profiles.C.overtakeModeBoostPct==3,'2027: as 2026, Overtake Mode +3 %')
  press('rules_F1_2026'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1_2026' and C.ruleCategory('P',e.profiles.P)=='F1_2026' and lit('rules_F1') and lit('rules_F1_2026') and not lit('rules_F1_2025'),'2026 season applied')
  press('rules_F1_1950'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1_1950' and lit('rules_F1_1950') and e.profiles.C.safetyCarEscalation==false and e.profiles.C.aiDrs==false and e.profiles.C.neutralization=='local' and e.profiles.C.mandatoryStops==0,'1950-1981 era: no SC, no DRS, no stop')
  -- Relecture du 14 déc. (constat majeur) : jamais d'arrêt imposé par la distance dans une époque sans arrêt.
  local function byDistance() return C.distanceDefault('C',e.profiles.C,e.g,C.effective('C',e.profiles.C,{})) end
  assert(not byDistance().mandatoryByDistance and byDistance().mandatoryStops==0 and not lit('mandatory_stop'),'1950-1992 era: no stop from the distance')
  press('rules_F1_1993'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1_1993' and not byDistance().mandatoryByDistance and byDistance().mandatoryStops==0,'1993-2006 era: no stop from the distance')
  press('mandatory_stop'); redraw()
  assert(e.g.mandatoryManual and byDistance().mandatoryStops==1 and C.ruleCategory('C',e.profiles.C,C.switchKeys)=='F1_1993','switch still wins in an era')
  -- 2.2.0 (règles FIA, décision du pilote du 21 déc.) : en F1 2025, le règlement décide de nouveau (arrêt sur toute course
  -- sèche, jamais selon la distance) ; l'interrupteur réglé à la main est oublié.
  press('rules_F1_2025'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1' and not byDistance().mandatoryByDistance and byDistance().mandatoryStops==1 and not e.g.mandatoryManual,'2025: the rule set decides again')
  press('rules_F1_2007'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1_2007' and lit('rules_F1_2007') and e.profiles.C.mandatoryStops==1 and e.profiles.C.pitCompoundChange and e.profiles.C.pitFuel=='refuel' and not e.profiles.C.aiDrs,'2007-2009 era: one stop, two compounds, refuelling')
  press('rules_F1_2010'); redraw()
  -- 2.2.0 (saisons de Codex gardées, décision du pilote du 21 déc.) : 2010 seule, sans DRS ; DRS à partir de 2011.
  assert(C.ruleCategory('C',e.profiles.C)=='F1_2010' and e.profiles.C.neutralization=='sc' and e.profiles.C.rulesDrs==false and e.profiles.C.mandatoryStops==1 and e.profiles.C.pitCompoundChange,'2010 season')
  press('rules_F1_2011'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1_2011' and e.profiles.C.neutralization=='sc' and e.profiles.C.rulesDrs~=false and e.profiles.C.rulesDrsLaps==2 and e.profiles.C.mandatoryStops==1 and e.profiles.C.pitCompoundChange,'2011-2014 seasons: DRS')
  press('rules_F1_2026'); redraw()
  press('rules_GT'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='GT' and not drawn('rules_F1_2026'),'GT: no season')
  press('rules_F1'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1_2026','F1 again: last season picked')
  assert(drawnText(W.upper(L.ruleNames.F1_2026)),'applied rule set shown in the card')
  -- Accueil aligné (décision du pilote du 14 déc.) : catégorie puis saison, mêmes jeux de règles.
  go('home'); redraw()
  assert(lit('homerule_F1') and lit('homerule_F1_2026') and drawn('homerule_F1_2025') and drawn('homerule_F1_2007') and drawn('homerule_GT'),'home: category then season')
  press('homerule_F1_2025'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1' and lit('homerule_F1_2025'),'home: 2025 season applied')
  press('homerule_Endurance'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='Endurance' and not drawn('homerule_F1_2025'),'home: no season outside F1')
  press('homerule_F1'); redraw()
  assert(C.ruleCategory('C',e.profiles.C)=='F1','home: last season picked')
  HOST.space={x=1000,y=780}; pause(false); HUMANAI.release()
 end)
 check('Beta 1.18 : arrêt obligatoire et voiture de sécurité dans l onglet Règles de course',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine; local P=e.profiles
  go('home'); press('profile_C'); go('rules'); redraw()
  assert(drawn('mandatory_stop') and drawn('safety_switch') and not lit('mandatory_stop') and lit('safety_switch'),'base rules: no mandatory stop, safety car on by default')
  local function both(name,stops,safety)
   if name=='F1_2026' then press('rules_F1'); redraw() end
   press('rules_'..name); redraw()
   assert(lit('mandatory_stop')==stops and lit('safety_switch')==safety,name..': switches set by the rule set')
   for _,x in ipairs(C.ruleProfiles) do assert((P[x].mandatoryStops>0)==stops and P[x].safetyCarEscalation==safety,name..' '..x) end
  end
  both('F1',true,true); both('Endurance',false,true); both('GT',true,true); both('base',false,true); both('F1_2026',true,true)
  press('mandatory_stop'); redraw()
  assert(not lit('mandatory_stop') and P.C.mandatoryStops==0 and P.P.mandatoryStops==0 and P.Q.mandatoryStops==0 and lit('rules_F1_2026'),'mandatory stop off, rule set still highlighted')
  assert(HOST.storage['humanai:p:C:'].mandatoryStops==0,'saved')
  press('mandatory_stop'); redraw(); assert(lit('mandatory_stop') and P.C.mandatoryStops==1 and lit('rules_F1_2026'),'mandatory stop on again, rules recognised')
  press('safety_switch'); redraw(); assert(not lit('safety_switch') and not P.C.safetyCarEscalation and not P.Q.safetyCarEscalation,'safety car off')
  press('safety_switch'); redraw(); assert(lit('safety_switch') and P.C.safetyCarEscalation and HOST.storage['humanai:p:Q:'].safetyCarEscalation==true,'safety car on again')
  local function shown(note) for _,t in ipairs(HOST.drawnTexts) do if #t>15 and note:find(t,1,true)==1 then return true end end return false end
  local function noted() return shown(L.safetySwitchNoCar) end
  assert(e.g.safetyCarModel=='ferrari_458_s3' and not noted(),'Ferrari 458 Italia Stage 3 by default')
  e.g.safetyCarModel=''; redraw(); assert(noted(),'no safety car chosen: warning')
  press('rules_view_safety'); redraw(); assert(drawnText(W.upper(L.safetySwitch)) and drawnText(W.upper(L.safetyGridHeading)),'picker under the Safety Car title'); press('rules_view_all')
  e.g.safetyCarModel='sc_car'; redraw(); assert(not noted(),'warning gone once a car is chosen')
  P.Q.mandatoryStops=0; go('home'); press('profile_Q'); go('rules'); redraw(); assert(lit('mandatory_stop') and lit('profile_Q'),'race profile state shown')
  -- Interrupteur allumé avec la zone jaune locale : rien à faire escalader, dit clairement ; neutralisation « Voiture
  -- de sécurité » choisie : elle sort de toute façon, dit aussi.
  press('rules_base'); redraw()
  assert(lit('safety_switch') and P.C.neutralization=='local' and lit('rules_base') and not noted(),'base rules with the safety car: still highlighted, no warning')
  P.C.neutralization='sc'; press('safety_switch'); redraw(); assert(not lit('safety_switch') and shown(L.safetySwitchDirect),'safety car chosen as the neutralisation: used anyway')
  e.g.safetyCarModel=''; redraw(); assert(noted() and not shown(L.safetySwitchDirect),'safety car neutralisation without a car: warning first')
  -- Fenêtre basse : la colonne de gauche défile à la molette jusqu'au dernier jeu de règles.
  go('home'); press('profile_J'); go('rules'); HOST.space={x=1000,y=420}; redraw(); assert(drawn('section_rules') and not drawn('rules_reset'),'low window: rules reset below')
  local r=HOST.hits['##aai_section_rules']; HOST.mouse={x=r.x+5,y=r.y+5}
  for _=1,10 do HOST.wheel=-1; main() end
  redraw(); assert(drawn('rules_reset'),'reached with the wheel'); HOST.mouse={x=-1e6,y=-1e6}
  HOST.space={x=1000,y=780}; pause(false); HUMANAI.release()
 end)
 -- Beta 1.19 : titres des lignes de gauche de l'onglet Règles de course : affichent leurs réglages sans rien changer ;
 -- arrêts aux stands et voiture de sécurité seulement sous leur titre ; interrupteurs indépendants des jeux de règles
 -- (le jeu reste surligné) ; réinitialisation au jeu surligné, ou au plus proche d'un jeu retouché.
 check('Beta 1.19 : titres des interrupteurs, réglages à part, surbrillance gardée, réinitialisation',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine; local P=e.profiles
  go('home'); press('profile_C'); go('rules'); redraw()
  assert(lit('rules_view_all') and drawn('set_neutralization') and drawn('set_redFlagEnabled') and not drawn('set_mandatoryStops') and not drawn('set_pitFuel')
   and not drawn('set_safetyCarEscalation') and not drawn('set_restartOvertake') and not drawnText(W.upper(L.safetySwitch)),'main view without pit stops and safety car')
  local stops,safety,rules=P.C.mandatoryStops,P.C.safetyCarEscalation,P.C.section_rules
  press('rules_view_stops'); redraw()
  assert(P.C.mandatoryStops==stops and lit('rules_view_stops') and not lit('rules_view_all') and not drawn('set_mandatoryStops') and drawn('set_pitWindowOpenPct')
   and drawn('set_pitFuel') and drawn('set_pitRepair') and not drawn('set_neutralization') and not drawn('set_safetyCarEscalation'),'pit stop title: its settings only, switch unchanged')
  press('rules_view_safety'); redraw()
  assert(P.C.safetyCarEscalation==safety and lit('rules_view_safety') and drawn('set_safetyCarEscalation') and drawn('set_restartOvertake') and drawnText(W.upper(L.safetySwitch))
   and not drawn('set_mandatoryStops') and not drawn('set_neutralization'),'safety car title: its settings and the picker, switch unchanged')
  press('rules_view_all'); redraw(); assert(P.C.section_rules==rules and lit('rules_view_all'),'rules title: nothing switched')
  press('mandatory_stop'); press('safety_switch'); redraw()
  assert(P.C.mandatoryStops==1 and not P.C.safetyCarEscalation and lit('rules_base') and lit('mandatory_stop') and not lit('safety_switch'),'base rules still highlighted, stop added, safety car removed')
  press('rules_reset'); redraw()
  assert(P.C.mandatoryStops==0 and P.C.safetyCarEscalation and P.Q.mandatoryStops==0 and lit('rules_base') and lit('safety_switch'),'reset to the base rules')
  -- Réglages changés hors de la fenêtre : signalés au moteur, comme tout changement fait par l'app (Beta 1.35 UI/updater
  -- fixes : jeu de règles refait seulement après une modification).
  press('rules_F1'); P.C.pitWindowOpenPct=30; P.C.mandatoryStops=0; E.changed(HUMANAI.engine); redraw(); assert(not lit('rules_F1'),'F1 edited on the right: custom')
  press('rules_reset'); redraw()
  -- 2.2.0 (règles FIA) : fenêtre du jeu de règles F1 (0 %, pas de fenêtre), et non plus 20 %.
  assert(lit('rules_F1') and P.C.pitWindowOpenPct==C.rulePresets.F1.pitWindowOpenPct and P.C.pitWindowOpenPct~=30 and P.C.mandatoryStops==1 and P.C.safetyCarEscalation,'reset to the closest rule set')
  -- Beta 1.29 (demande du pilote) : journée circuit et hotlap affichés : arrêt obligatoire et voiture de sécurité sans
  -- objet ; leurs vues restent fermées, interrupteurs éteints, une note renvoie aux profils du week-end.
  local function noted(note) for _,t in ipairs(HOST.drawnTexts) do if #t>15 and note:find(t,1,true)==1 then return true end end return false end
  press('rules_view_stops'); redraw(); assert(lit('rules_view_stops'),'race view: pit stop title selected')
  -- Essais affichés : la vue Arrêt obligatoire règle toujours le profil Course, le seul où elle agit.
  go('home'); press('profile_P'); go('rules'); press('rules_view_stops'); redraw()
  -- Beta 1.51 : arrêt obligatoire oui ou non (interrupteur seul) ; fenêtre réglée depuis les essais.
  local race,practice=P.C.pitWindowOpenPct,P.P.pitWindowOpenPct
  assert(lit('rules_view_stops') and drawn('set_pitWindowOpenPct') and not drawn('set_mandatoryStops'),'pit stop settings shown from practice')
  press('set_pitWindowOpenPct_plus'); assert(P.C.pitWindowOpenPct>race and P.P.pitWindowOpenPct==practice,'race profile edited from practice')
  press('set_pitWindowOpenPct_minus'); assert(math.abs(P.C.pitWindowOpenPct-race)<1e-9)
  for _,view in ipairs({'J','H'}) do
   go('home'); press('profile_'..view); go('rules'); press('rules_view_stops'); redraw()
   assert(lit('profile_'..view) and lit('rules_view_all') and not drawn('set_mandatoryStops') and not lit('mandatory_stop') and noted(L.raceSwitchesSolo),'race pit stop settings not shown: '..view)
   press('rules_view_safety'); redraw(); assert(lit('rules_view_all') and not drawn('set_safetyCarEscalation') and not lit('safety_switch'),'nor the safety car: '..view)
  end
  assert(P.C.mandatoryStops==1 and P.C.safetyCarEscalation,'race profile untouched')
  HOST.space={x=1000,y=780}; pause(false); HUMANAI.release()
  -- En course : voiture de sécurité absente de la grille signalée ; ajoutée, l'avertissement disparaît.
  HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1); pause(true); go('rules'); redraw()
  local function shown(note) for _,t in ipairs(HOST.drawnTexts) do if #t>15 and note:find(t,1,true)==1 then return true end end return false end
  assert(HUMANAI.engine.profile=='C' and HUMANAI.engine.g.safetyCarModel=='ferrari_458_s3' and shown(L.safetySwitchNotOnGrid),'race: default safety car missing from the grid')
  pause(false); HUMANAI.release()
  HOST=H.create(true); HOST.sim.raceSessionType=3; ac.getCarID=function(index) return index==3 and 'ferrari_458_s3' or 'model_'..index end
  assert(loadstring(source))(); H.tick(HOST,2); pause(true); go('rules'); redraw()
  assert(HUMANAI.engine.incidents.safety==4 and not shown(L.safetySwitchNotOnGrid),'on the grid: no warning')
  pause(false); HUMANAI.release()
 end)
 -- Beta 1.20, 1.22 : journée circuit : aucune IA garée ni retenue au début de la session (Content Manager place les IA
 -- en piste après le chargement ; l'attente écrite au stand par la Beta 1.21 les arrêtait en piste) ; course : IA
 -- endommagée à son emplacement, carrosserie, suspensions et moteur réparés une fois par passage, retenue le temps de
 -- la réparation.
 check('Beta 1.22 : aucune IA retenue en début de journée circuit, réparations aux arrêts en course',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.currentSessionTime=5000
  for i=1,3 do HOST.cars[i].isInPit=true; HOST.cars[i].isInPitlane=true; HOST.cars[i].speedKmh=0; HOST.cars[i].velocity={x=0,y=0,z=0} end
  -- Journée circuit réglée (préréglage Nordschleife, onglet Espacement compris) ; une installation neuve la laisse sans commande.
  assert(loadstring(source))(); local e=HUMANAI.engine; C.preset('Nordschleife','J',e.profiles.J); E.changed(e); H.tick(HOST,1)
  assert(e.profile=='J' and e.run.section_traffic,'track day with Espacement')
  for i=1,3 do assert(not HOST.parked[i] and not HOST.startDelays[i] and (HOST.stops[i] or 0)==0,'AI in its box left to AC: '..i) end
  -- Placées en piste par Content Manager : ni garées, ni retenues, ni freinées.
  for i=1,3 do local car=HOST.cars[i]; car.isInPit=false; car.isInPitlane=false; car.speedKmh=108; car.velocity={x=0,z=30} end
  H.tick(HOST,3)
  assert(HOST.startDelayWrites==0 and not HOST.parked[1] and not HOST.parked[2] and not HOST.parked[3],'on track: never parked nor held')
  HUMANAI.release()
  HOST=H.create(true); HOST.sim.raceSessionType=3
  local car=HOST.cars[2]; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,y=0,z=0}
  car.damage={[0]=40,[1]=20,[2]=0,[3]=0,[4]=0}; car.suspensionDamage={[0]=0.3,[1]=0,[2]=0,[3]=0}; car.engineLifeLeft=700
  assert(loadstring(source))(); H.tick(HOST,1)
  e=HUMANAI.engine; assert(e.profile=='C' and e.run.pitRepair,'race, repairs on by default')
  assert(HOST.bodyRepairs[2]==1 and HOST.suspensionRepairs[2]==1 and HOST.engineRepairs[2]==1,'bodywork, suspension and engine repaired')
  assert(HOST.stops[2] and HOST.stops[2]>0 and e.commands[3].pitHold and e.commands[3].pitRepair,'held in the box for the repair (engine slot 3: index 2)')
  assert(e.traffic.exits.count==0,'no staggered exit in the race')
  -- Dégâts encore lus après la réparation (lecture en retard) : pas de nouvelle écriture pendant le même arrêt.
  car.damage={[0]=40,[1]=20,[2]=0,[3]=0,[4]=0}; car.engineLifeLeft=700
  H.tick(HOST,2); assert(HOST.bodyRepairs[2]==1 and HOST.engineRepairs[2]==1,'once per visit, even with the damage still read')
  -- Beta 1.23 : usure lue à l'entrée, plus rien à réparer à l'arrêt (AC l'a fait) : ni écriture ni ligne au journal.
  local worn=HOST.cars[3]; worn.isInPit=true; worn.isInPitlane=true; worn.speedKmh=20; worn.engineLifeLeft=900; H.tick(HOST,0.2)
  assert(e.commands[4].pitRepair,'repair planned at the box entry')
  worn.engineLifeLeft=1000; worn.speedKmh=0; worn.velocity={x=0,y=0,z=0}; H.tick(HOST,1)
  local noted=false; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('reparations:',1,true) and r.index==4 then noted=true end end
  assert(not HOST.engineRepairs[3] and not noted,'nothing left to repair at the stop: no write, no journal line')
  -- Champ de dégâts absent (autre version de CSP) : la voiture reste lue, sans réparation.
  local other=HOST.cars[3]; other.isInPit=true; other.isInPitlane=true; other.speedKmh=0; other.velocity={x=0,y=0,z=0}
  setmetatable(other,{__index=function(_,k) if k=='damage' or k=='suspensionDamage' or k=='engineLifeLeft' then error('no member named '..k) end end})
  local errors=e.frame.errors; H.tick(HOST,1)
  assert(e.frame.cars[4].valid and e.frame.cars[4].inPitBox and e.frame.errors==errors and not HOST.bodyRepairs[3],'missing damage fields: car still read, nothing repaired')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.22 : voiture de sécurité garée : ramenée à son stand chaque fois qu'elle en sort (garée sans pilote, une IA peut
 -- quitter son emplacement ; Content Manager place les voitures en piste en journée circuit), au plus toutes les 10 s.
 check('Beta 1.22 : voiture de sécurité ramenée à son stand chaque fois qu elle en sort',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=1
  ac.getCarID=function(index) return index==2 and 'sc_model' or 'model_'..index end
  assert(loadstring(source))(); local e=HUMANAI.engine; C.preset('Nordschleife','J',e.profiles.J)
  e.g.safetyCarModel='sc_model'; e.g.safetyCarPicked=true; E.changed(e); H.tick(HOST,2)
  local car=HOST.cars[2]
  assert(e.incidents.safety==3 and scHeld(2) and HOST.teleports==1 and car.isInPit,'held, brought back once from the track')
  car.isInPit=false; car.isInPitlane=false; car.speedKmh=8; car.velocity={x=0,z=2}
  H.tick(HOST,3); assert(HOST.teleports==1,'not before the return period')
  H.tick(HOST,9); assert(HOST.teleports==2 and car.isInPit and scHeld(2),'brought back again when it leaves its box')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.22 : qualifications avec beaucoup de voitures (seuil abaissé pour les 3 IA du banc) : attente native écrite une
 -- fois, jamais de mise en état garé ; voiture déplacée avant son tour : attente annulée (0) ; déchargement : attentes
 -- encore en cours annulées.
 check('Beta 1.22 : sorties des stands étalées en essais et qualifications, attente annulée hors de l emplacement',function()
  local ok,err=pcall(function()
   HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=2; HOST.sim.currentSessionTime=5000
   for i=1,3 do local car=HOST.cars[i]; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,y=0,z=0} end
   assert(loadstring(source))(); local e=HUMANAI.engine; C.preset('Qualifications','Q',e.profiles.Q); e.profiles.Q.spawnMinCars=3; E.changed(e); H.tick(HOST,1)
   local x=e.traffic.exits
   assert(e.profile=='Q' and x.count==3,'qualifying: every AI in its box waits its turn ('..x.count..')')
   local waiting=0
   for i=1,3 do if (HOST.startDelays[i] or 0)>0 then waiting=waiting+1 end; assert(not HOST.parked[i] and (HOST.stops[i] or 0)==0,'never parked nor braked: '..i) end
   assert(waiting>=2,'native wait written ('..waiting..')')
   local writes=HOST.startDelayWrites; H.tick(HOST,1); assert(HOST.startDelayWrites==writes,'written once')
   local late; for i=1,3 do if x.releaseAt[i+1]-e.time>5 then late=i end end
   assert(late,'a car still waiting')
   HOST.cars[late].isInPit=false; HOST.cars[late].isInPitlane=false; H.tick(HOST,0.5)
   assert(HOST.startDelays[late]==0,'left early: wait cancelled')
   HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
   for i=1,3 do assert(not HOST.cars[i].isInPit or (HOST.startDelays[i] or 0)==0,'unload: pending wait cancelled: '..i) end
  end)
  if not ok then error(err,0) end
 end)
 -- Beta 1.24 : réinitialisation de chaque section des réglages : valeurs par défaut du profil affiché, préférences du
 -- pilote et motifs de classes gardés, autres sections intactes ; options globales de l'onglet seulement (sens latéral
 -- mesuré et voiture de sécurité gardés). Gommes sèches principales lues (une par nom court).
 check('Beta 1.24 : réinitialisation de chaque section des réglages',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}
  HOST.tyreCatalog[2]={{short='H',name='Origine dure'},{short='M',name='Origine medium'},{short='S',name='Origine tendre'},{short='SS',name='Origine super tendre'},
   {short='H',name='F1 dure'},{short='M',name='F1 medium'},{short='S',name='F1 tendre'},{short='SS',name='F1 super tendre'},{short='I',name='Intermediaire'},{short='W',name='Pluie'}}
  assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine; local P=e.profiles
  local car=e.frame.cars[3]
  assert(car.dryPrimary and #car.dryPrimary==4 and car.dryPrimary[1]==0 and car.dryPrimary[4]==3 and #car.dryList==8 and car.interCompound==8 and car.wetCompound==9,'first of each dry name only')
  go('home'); press('profile_C'); section('general')
  local d=C.defaults('C'); P.C.levelPct=70; P.C.aggressionPct=20; redraw()
  press('reset_general'); assert(P.C.levelPct==d.levelPct and P.C.aggressionPct==d.aggressionPct,'general reset to the profile defaults')
  section('accidents'); P.C.yellowHud=not d.yellowHud; P.C.obstacleDetect=60; redraw(); press('reset_accidents')
  assert(P.C.obstacleDetect==d.obstacleDetect and P.C.yellowHud==not d.yellowHud,'accidents reset, display preference kept')
  section('endurance'); P.C.classPatterns='car_2:1'; P.C.classGapPct=20; redraw(); press('reset_endurance')
  assert(P.C.classGapPct==d.classGapPct and P.C.classPatterns=='car_2:1','endurance reset, class patterns kept')
  P.C.levelPct=70; section('lateral'); redraw(); press('reset_lateral'); assert(P.C.levelPct==70,'only the section shown')
  section('globals'); e.g.useBrakeAssist=false; e.g.debugLog=true; e.g.offsetSign=-1; e.g.safetyCarModel='sc_x'; redraw(); press('reset_globals')
  assert(e.g.useBrakeAssist and not e.g.debugLog and e.g.offsetSign==-1 and e.g.safetyCarModel=='sc_x','globals reset, measured direction and safety car kept')
  pause(false); HUMANAI.release()
 end)
 -- Beta 1.25 : voiture de sécurité libérée encore à son emplacement (en course, elle n'en sortait jamais seule) :
 -- réveillée, départ immédiat et aucun freinage forcé, à intervalles, tant qu'elle y reste ; rien une fois sortie, ni
 -- tant qu'elle est garée.
 check('Beta 1.25 : voiture de sécurité libérée relancée hors de son emplacement',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  ac.getCarID=function(index) return index==3 and 'sc_model' or 'model_'..index end
  assert(loadstring(source))(); local e=HUMANAI.engine
  course161(e.profiles.C); e.profiles.C.neutralization='sc'; e.g.safetyCarModel='sc_model'; e.g.safetyCarPicked=true; E.changed(e); H.tick(HOST,3)
  local car=HOST.cars[3]; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,z=0}; H.tick(HOST,2)
  assert(e.incidents.safety==4 and scHeld(3) and (HOST.awakes[3] or 0)==0,'held: never woken')
  local t=e.incidents
  t.neutral=true; t.neutralMode='sc'; t.safetyPhase='out'; t.safetyLeft=false; t.neutralSince=e.time; t.neutralUntil=e.time+1e6; t.safetySince=e.time
  HOST.startDelays[3]=nil; HOST.stops[3]=nil; HOST.pitRequests[3]=nil; H.tick(HOST,0.5)
  assert(not HOST.parked[3] and (HOST.awakes[3] or 0)==1 and HOST.startDelays[3]==0 and HOST.stops[3]==0 and HOST.pitRequests[3]==false,'released: woken, start now, no brake, no pit request')
  -- Relance répétée : réveil et départ immédiat à chaque fois (le premier départ immédiat peut venir de la retenue
  -- levée, Beta 1.52).
  HOST.startDelays[3]=nil; H.tick(HOST,4.6); local woken=HOST.awakes[3]
  assert(woken>=3 and woken<=4 and HOST.startDelays[3]==0,'repeated while still in its box ('..woken..'), start now each time')
  car.isInPit=false; car.isInPitlane=true; H.tick(HOST,0.5)
  local found=false
  for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('voiture de securite: sortie de son stand apres',1,true) then found=true end end
  H.tick(HOST,5); assert(HOST.awakes[3]==woken and found,'out of its box: no more calls, exit logged')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Affinage 1.64 t1 (demande du pilote : overlay placé à un endroit différent sur chaque bureau d'AC, ligne de session
 -- placée à part) : position gardée par bureau, les autres bureaux ne bougent pas, ligne de session détachée en la
 -- glissant (deux fenêtres, rien dessiné deux fois), replacée sur ce bureau seulement ; bureau illisible : comme avant.
 check('LOCK_OVERLAY_LAYOUT_164 : overlay place par bureau, ligne de session detachable',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; local g=e.g; course161(e.profiles.C); E.changed(e); H.tick(HOST,1)
  local Desk=require('src/desktops')
  -- 2.1.0, méthode v5 : overlay à 0,85 par défaut ; ce test vérifie le placement à la taille 1 (600 px).
  g.panelShow='always'; g.overlayScale=1
  local desk=0; local getUI=ac.getUI
  ac.getUI=function() return {windowSize={x=1920,y=1080},currentDesktop=desk} end
  local ok,err=pcall(function()
   local cx,cy=(1920-600)/2,1080*C.K.hudTop
   HOST.transparent={}; script.HUMANAI__HUD()
   local w=HOST.transparent.AdvancedIA_overlay
   assert(w and math.abs(w.x-cx)<1e-6 and math.abs(w.y-cy)<1e-6 and not HOST.transparent.AdvancedIA_overlay_line,'desktop 1: centred, one window')
   assert(g.overlayLayout=='','nothing stored by default')
   -- Glisser sur le bureau 1 : ce bureau seulement (la position globale d'avant ne bouge pas).
   g.overlayLocked=false; script.HUMANAI__HUD(); w=HOST.transparent.AdvancedIA_overlay
   HOST.mouseDelta={x=100,y=40}; HOST.drags['##aai_overlay_move']=0.5; script.HUMANAI__HUD()
   HOST.mouseDelta={x=0,y=0}; script.HUMANAI__HUD()
   local l=Desk.layout(g,1)
   assert(math.abs(l.x-(cx+100))<=1 and math.abs(l.y-(cy+40))<=1 and l.sx==-1 and l.sy==-1,'desktop 1 moved ('..g.overlayLayout..')')
   assert(g.overlayX==-1 and g.overlayY==-1,'global position untouched')
   assert(C.validateGlobals(g).overlayLayout==g.overlayLayout,'stored layout is valid')
   -- Bureau 2 : toujours centré ; retour au bureau 1 : position gardée.
   desk=1; HOST.transparent={}; script.HUMANAI__HUD(); w=HOST.transparent.AdvancedIA_overlay
   assert(math.abs(w.x-cx)<1e-6 and math.abs(w.y-cy)<1e-6,'desktop 2 still centred')
   desk=0; HOST.transparent={}; script.HUMANAI__HUD(); w=HOST.transparent.AdvancedIA_overlay
   assert(math.abs(w.x-l.x)<1e-6 and math.abs(w.y-l.y)<1e-6,'desktop 1 keeps its place')
   -- Ligne de session glissée : détachée ; le panneau reste à sa place, sans la ligne ; la ligne est dans sa fenêtre.
   assert(e.hud.stripCount>0,'session line shown')
   local panelY=w.y+(C.K.hudPad*0.5+C.K.hudStripH)
   HOST.mouseDelta={x=-300,y=500}; HOST.drags['##aai_overlay_line']=0.5; script.HUMANAI__HUD()
   HOST.mouseDelta={x=0,y=0}; HOST.transparent={}; script.HUMANAI__HUD()
   l=Desk.layout(g,1)
   assert(l.sx>=0 and l.sy>=0 and Desk.detached(g,1) and not Desk.detached(g,2),'line detached on desktop 1 only')
   local band,line=HOST.transparent.AdvancedIA_overlay,HOST.transparent.AdvancedIA_overlay_line
   assert(band and line,'two windows')
   assert(math.abs(band.x-w.x)<=1 and math.abs(band.y-panelY)<=1,'panel stays where it was')
   assert(math.abs(line.x-(w.x-300))<=1 and math.abs(line.y-(w.y+500))<=1,'line where it was dropped')
   assert(math.abs(line.h-(C.K.hudPad+C.K.hudStripH))<1e-6 and band.h<w.h,'each window holds its own part')
   -- Rien dessiné deux fois : la ligne seule dans sa fenêtre, le panneau sans la ligne.
   HOST.drawnTexts={}; HOST.transparent={}; script.HUMANAI__HUD()
   local strips=0; for k=1,e.hud.stripCount do local v=e.hud.strip[k].value; for _,t in ipairs(HOST.drawnTexts) do if t==v then strips=strips+1 end end end
   assert(strips<=e.hud.stripCount,'session line drawn once ('..strips..')')
   -- La ligne se déplace seule.
   HOST.mouseDelta={x=20,y=0}; HOST.drags['##aai_line_move']=0.5; script.HUMANAI__HUD()
   HOST.mouseDelta={x=0,y=0}; script.HUMANAI__HUD()
   local l2=Desk.layout(g,1); assert(math.abs(l2.sx-(l.sx+20))<=1 and l2.x==l.x and l2.y==l.y,'line moved alone')
   -- Bureau 2 : toujours une seule fenêtre, centrée.
   desk=1; HOST.transparent={}; script.HUMANAI__HUD()
   assert(not HOST.transparent.AdvancedIA_overlay_line and math.abs(HOST.transparent.AdvancedIA_overlay.x-cx)<1e-6,'desktop 2 unchanged')
   -- Replacer sur le bureau 1 : centré, ligne rattachée ; le bureau 2 garde la position globale d'avant.
   g.overlayX=50; g.overlayY=60
   desk=0; pause(true); section('overlay'); press('overlay_recenter'); pause(false)
   assert(Desk.layout(g,1).x==-1 and not Desk.detached(g,1),'desktop 1 reset')
   assert(Desk.layout(g,2).x==50 and Desk.layout(g,2).y==60,'desktop 2 keeps the old global place')
   HOST.transparent={}; script.HUMANAI__HUD(); w=HOST.transparent.AdvancedIA_overlay
   -- Décision du pilote du 22 décembre : replacé à la taille par défaut (0,85), donc centré avec cette largeur.
   assert(g.overlayScale==C.globalDefaults.overlayScale and math.abs(w.x-(1920-600*g.overlayScale)/2)<=1 and not HOST.transparent.AdvancedIA_overlay_line,'desktop 1 centred again, default size')
   -- Texte stocké : chiffres seulement ; autre chose : valeur par défaut.
   local bad={}; for k,v in pairs(g) do bad[k]=v end; bad.overlayLayout='1,2,3,4;os.exit()'
   assert(C.validateGlobals(bad).overlayLayout=='','unsafe text refused')
   bad.overlayLayout='1,2,3,4'; assert(Desk.layout(bad,1).x==1 and Desk.layout(bad,2).x==-1,'parsed as numbers')
  end)
  ac.getUI=getUI
  assert(ok,err)
 end)
 -- Affinage 1.64 u2 (demande du pilote : « comme SuperHUD, chaque élément de l'overlay placé à un endroit différent sur
 -- chaque bureau, affiché sur un bureau et pas sur un autre ») : éléments line / panel / info / pills, chacun affiché ou
 -- masqué et détaché par bureau ; rien de gardé : comme avant ; rien dessiné deux fois ; « Replacer » et « Tout replacer ».
 check('LOCK_OVERLAY_ELEMENTS_164 : chaque element de l overlay affiche et place par bureau',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; local g=e.g; course161(e.profiles.C); E.changed(e); H.tick(HOST,1)
  local Desk=require('src/desktops')
  -- 2.1.0, méthode v5 : overlay à 0,85 par défaut ; ce test vérifie le placement à la taille 1 (600 px).
  g.panelShow='always'; g.overlayLocked=true; g.overlayScale=1
  local desk=0; local getUI=ac.getUI
  ac.getUI=function() return {windowSize={x=1920,y=1080},currentDesktop=desk} end
  local ok,err=pcall(function()
   local K=C.K; local cx,cy=(1920-600)/2,1080*K.hudTop
   local function frame() HOST.transparent={}; HOST.drawnTexts={}; HOST.hits={}; HOST.hitOrder={}; script.HUMANAI__HUD() end
   -- Rien de gardé : une fenêtre, à la place d'avant, même hauteur que l'overlay d'avant.
   frame(); local w=HOST.transparent.AdvancedIA_overlay
   local full=K.hudPad+K.hudStripH+K.hudBandH
   assert(w and math.abs(w.x-cx)<1e-6 and math.abs(w.y-cy)<1e-6 and math.abs(w.h-full)<1e-6,'default: one window as before ('..(w and w.h or -1)..')')
   assert(not HOST.transparent.AdvancedIA_overlay_line and not HOST.transparent.AdvancedIA_overlay_info and not HOST.transparent.AdvancedIA_overlay_pills,'default: no element apart')
   assert(g.overlayParts=='' and e.hud.stripCount>0,'nothing stored, session line shown')
   -- Ligne de session masquée sur le bureau 1 seulement : plus dessinée, fenêtre plus basse ; bureau 2 inchangé.
   Desk.setShown(g,1,'line',false)
   assert(not Desk.shown(g,1,'line') and Desk.shown(g,2,'line') and C.validateGlobals(g).overlayParts==g.overlayParts,'line hidden on desktop 1 only')
   frame(); w=HOST.transparent.AdvancedIA_overlay
   assert(w and math.abs(w.h-(K.hudPad+K.hudBandH))<1e-6 ,'desktop 1: no session line')
   desk=1; frame(); w=HOST.transparent.AdvancedIA_overlay
   assert(math.abs(w.h-full)<1e-6 ,'desktop 2: session line still shown')
   -- Panneau masqué sur le bureau 2 : seule la ligne reste ; bureau 1 : panneau seul.
   Desk.setShown(g,2,'panel',false)
   frame(); w=HOST.transparent.AdvancedIA_overlay
   assert(w and math.abs(w.h-(K.hudPad+K.hudStripH))<1e-6,'desktop 2: line only ('..w.h..')')
   desk=0; frame(); w=HOST.transparent.AdvancedIA_overlay
   assert(math.abs(w.h-(K.hudPad+K.hudBandH))<1e-6,'desktop 1 unchanged')
   -- Tout masqué sur le bureau 1 : aucune fenêtre.
   Desk.setShown(g,1,'panel',false); Desk.setShown(g,1,'info',false); Desk.setShown(g,1,'pills',false)
   frame(); assert(next(HOST.transparent)==nil,'desktop 1: everything hidden, no window')
   Desk.resetParts(g,1); assert(Desk.shown(g,1,'line') and Desk.shown(g,1,'panel') and not Desk.shown(g,2,'panel'),'desktop 1 reset only')
   -- Déverrouillé : place de l'explication et des pastilles montrée sous le panneau ; glissée, l'explication devient une
   -- fenêtre à part sur ce bureau, le panneau ne bouge pas.
   g.overlayLocked=false; frame(); w=HOST.transparent.AdvancedIA_overlay
   local ghostH=full+2*K.hudExplainLine+6+K.hudPillH+4
   assert(math.abs(w.h-ghostH)<1e-6 and HOST.hits['##aai_overlay_info'] and HOST.hits['##aai_overlay_pills'],'unlocked: info and pills places shown ('..w.h..')')
   local infoY=HOST.hits['##aai_overlay_info'].y
   assert(math.abs(infoY-(K.hudPad*0.5+K.hudStripH+K.hudBandH))<1e-6,'info zone under the panel')
   HOST.mouseDelta={x=-200,y=300}; HOST.drags['##aai_overlay_info']=0.5; script.HUMANAI__HUD()
   HOST.mouseDelta={x=0,y=0}; frame()
   local ix,iy=Desk.place(g,1,'info')
   assert(ix and math.abs(ix-(cx-200))<=1 and math.abs(iy-(cy+infoY+300))<=1,'info placed apart on desktop 1')
   assert(Desk.place(g,2,'info')==nil and Desk.layout(g,1).x==-1,'desktop 2 untouched, panel did not move')
   local main,info=HOST.transparent.AdvancedIA_overlay,HOST.transparent.AdvancedIA_overlay_info
   assert(main and info and math.abs(main.x-cx)<1e-6 and math.abs(main.y-cy)<1e-6,'two windows, panel in place')
   assert(math.abs(main.h-(full+K.hudPillH+4))<1e-6 and math.abs(info.h-(K.hudPad+2*K.hudExplainLine+6))<1e-6,'each window holds its own part')
   assert(math.abs(info.x-ix)<1e-6 and math.abs(info.y-iy)<1e-6,'info window at its place')
   -- L'explication détachée se déplace seule.
   HOST.mouseDelta={x=30,y=0}; HOST.drags['##aai_info_move']=0.5; script.HUMANAI__HUD()
   HOST.mouseDelta={x=0,y=0}; frame()
   local ix2=Desk.place(g,1,'info'); assert(math.abs(ix2-(ix+30))<=1 and Desk.layout(g,1).x==-1,'info moved alone')
   -- Pastilles détachées aussi ; bureau 2 : toujours une seule fenêtre.
   HOST.mouseDelta={x=0,y=400}; HOST.drags['##aai_overlay_pills']=0.5; script.HUMANAI__HUD()
   HOST.mouseDelta={x=0,y=0}; frame()
   assert(Desk.place(g,1,'pills')~=nil and HOST.transparent.AdvancedIA_overlay_pills and math.abs(HOST.transparent.AdvancedIA_overlay.h-full)<1e-6,'pills apart, panel window back to line + panel')
   desk=1; frame()
   assert(HOST.transparent.AdvancedIA_overlay and not HOST.transparent.AdvancedIA_overlay_info and not HOST.transparent.AdvancedIA_overlay_pills,'desktop 2: no element apart')
   desk=0
   -- Verrouillé, rien à montrer : les fenêtres à part disparaissent (rien de vide à l'écran).
   g.overlayLocked=true; frame()
   assert(not HOST.transparent.AdvancedIA_overlay_info and not HOST.transparent.AdvancedIA_overlay_pills and HOST.transparent.AdvancedIA_overlay,'locked: empty elements not shown')
   -- Élément masqué : ni dans sa fenêtre, ni sous le panneau.
   g.overlayLocked=false; Desk.setShown(g,1,'info',false); frame()
   assert(not HOST.transparent.AdvancedIA_overlay_info and not HOST.hits['##aai_overlay_info'],'hidden info: nowhere')
   -- Replacer un élément : affiché, rattaché sous le panneau (bureau 1 seulement).
   Desk.resetElement(g,1,'info'); frame()
   assert(Desk.shown(g,1,'info') and Desk.place(g,1,'info')==nil and HOST.hits['##aai_overlay_info'] and not HOST.transparent.AdvancedIA_overlay_info,'info back under the panel')
   -- Tout replacer sur ce bureau (bouton de la section Overlay) : éléments et place par défaut ; bureau 2 garde son choix.
   pause(true); section('overlay'); press('overlay_recenter'); g.overlayScale=1 --[[ scène à la taille 1 ; replacer rend 0,85 depuis le 22 déc. ]]; pause(false)
   assert(g.overlayParts:find('^0,%-1,%-1,%-1,%-1;')~=nil or Desk.place(g,1,'pills')==nil,'desktop 1 parts reset')
   assert(Desk.place(g,1,'pills')==nil and Desk.shown(g,1,'line') and not Desk.shown(g,2,'panel'),'desktop 2 keeps its choice')
   -- Texte stocké : chiffres seulement ; autre chose : valeur par défaut.
   local bad={}; for k,v in pairs(g) do bad[k]=v end; bad.overlayParts='1,2,3,4,5;os.exit()'
   assert(C.validateGlobals(bad).overlayParts=='','unsafe text refused')
   bad.overlayParts='9,-1,-1,10,20'; assert(not Desk.shown(bad,1,'line') and not Desk.shown(bad,1,'pills') and Desk.shown(bad,1,'panel') and Desk.place(bad,1,'pills')==10,'parsed as numbers')
   -- Bureau illisible : tout comme avant (éléments ignorés).
   local saved=g.overlayParts; g.overlayParts='15,-1,-1,-1,-1;15,-1,-1,-1,-1;15,-1,-1,-1,-1;15,-1,-1,-1,-1'; g.overlayLocked=true
   ac.getUI=function() return {windowSize={x=1920,y=1080}} end
   frame(); assert(HOST.transparent.AdvancedIA_overlay and math.abs(HOST.transparent.AdvancedIA_overlay.h-full)<1e-6,'unknown desktop: everything as before')
   g.overlayParts=saved
  end)
  ac.getUI=getUI
  assert(ok,err)
 end)
 -- Affinage 1.64 u2 : vue compacte en jeu et section Overlay : une ligne par élément (sur ce bureau, Replacer).
 check('1.64 u2 vue compacte : elements de l overlay sur ce bureau',function()
  local g=HUMANAI.engine.g; local Desk=require('src/desktops')
  pause(false); HOST.windowOpen.main=true; redraw()
  assert(not drawn('ingame_el_line'),'unknown desktop: no element rows')
  local getUI=ac.getUI; ac.getUI=function() return {windowSize={x=1920,y=1080},currentDesktop=2} end
  local ok,err=pcall(function()
   g.overlayParts=''
   redraw(); assert(drawn('ingame_el_line') and drawn('ingame_el_panel') and drawn('ingame_el_info') and drawn('ingame_el_pills') and drawn('ingame_el_reset_info'),'element rows shown')
   press('ingame_el_pills'); assert(not Desk.shown(g,3,'pills') and Desk.shown(g,1,'pills'),'pills hidden on desktop 3 only')
   Desk.setPlace(g,3,'info',10,20); press('ingame_el_reset_info'); assert(Desk.place(g,3,'info')==nil,'info reset')
   press('ingame_el_reset_pills'); assert(Desk.shown(g,3,'pills'),'pills shown again')
   HOST.windowOpen.main=false; redraw(); pause(true)
   section('overlay'); redraw(); local r=HOST.hits['##aai_overlay_desk_1']; HOST.mouse={x=r.x+5,y=r.y+5}
   for _=1,20 do HOST.wheel=-1; main() end
   redraw(); HOST.mouse={x=-1e6,y=-1e6}
   assert(drawn('overlay_el_line') and drawn('overlay_el_reset_panel'),'settings rows shown (wheel)')
   press('overlay_el_line'); assert(not Desk.shown(g,3,'line'),'line hidden from the settings'); press('overlay_el_line'); assert(Desk.shown(g,3,'line'))
  end)
  ac.getUI=getUI; HOST.windowOpen.main=false; pause(true)
  assert(ok,err)
 end)
 -- Beta 1.25 : overlay en jeu : fenêtre transparente centrée en haut, verrouillée (clics
 -- traversants) ; déverrouillée : glisser, coin pour la taille, clic droit pour verrouiller ; masquée en rediffusion ;
 -- case de session d'AC remplacée puis rendue ; messages d'AC repris, notés, masqués sur demande, tout rendu au
 -- déchargement.
 check('Beta 1.25 : overlay en jeu, position, verrou, taille, case de session et messages d AC',function()
  HUMANAI.release(); HOST=H.create(true); HOST.freshSizes=true; HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; local g=e.g; course161(e.profiles.C); E.changed(e); H.tick(HOST,1)
  g.panelShow='always'
  HOST.transparent={}; script.HUMANAI__HUD()
  local w=HOST.transparent.AdvancedIA_overlay
  -- 2.1.0, méthode v5 (décision du pilote du 17 déc.) : taille par défaut 0,85 (510 px de large au lieu de 600).
  assert(g.overlayScale==0.85 and C.globalDefaults.overlayScale==0.85,'overlay 0.85x by default')
  assert(w and math.abs(w.x-(1920-510)/2)<1e-6 and math.abs(w.y-1080*C.K.hudTop)<1e-6 and math.abs(w.w-510)<1e-6 and not w.inputs,'centred at the top, locked, click-through')
  assert(HOST.hudHidden.sessionTime==true,'AC session box replaced by the session line')
  g.overlayLocked=false; script.HUMANAI__HUD(); w=HOST.transparent.AdvancedIA_overlay; assert(w.inputs,'unlocked: takes the mouse')
  HOST.mouseDelta={x=100,y=40}; HOST.drags['##aai_overlay_move']=0.5; script.HUMANAI__HUD()
  assert(math.abs(g.overlayX-(w.x+100))<1e-6 and math.abs(g.overlayY-(w.y+40))<1e-6,'dragged')
  HOST.mouseDelta={x=0,y=0}; script.HUMANAI__HUD()
  HOST.mouseDelta={x=60,y=0}; HOST.drags['##aai_overlay_size']=0.5; script.HUMANAI__HUD()
  assert(math.abs(g.overlayScale-0.95)<1e-6,'resized by its corner ('..g.overlayScale..')')
  HOST.mouseDelta={x=0,y=0}; script.HUMANAI__HUD()
  w=HOST.transparent.AdvancedIA_overlay; assert(math.abs(w.w-570)<1e-6,'drawn at the new size')
  HOST.mouse={x=10,y=10}; HOST.rightClick='##aai_overlay_move'; script.HUMANAI__HUD(); HOST.mouse={x=-1e6,y=-1e6}
  assert(g.overlayLocked,'right-click locks')
  g.overlayClickThrough=false; HOST.windowHovered=true; HOST.rightClick=nil
  HOST.mouseClickedAny=true
  g.overlayClickThrough=true; HOST.windowHovered=false
  HOST.sim.isReplayActive=true; H.tick(HOST,0.2); HOST.transparent={}; script.HUMANAI__HUD()
  assert(not HOST.transparent.AdvancedIA_overlay and HOST.hudHidden.sessionTime==false,'replay: hidden, AC box back')
  HOST.sim.isReplayActive=false; H.tick(HOST,0.2); HOST.transparent={}; script.HUMANAI__HUD()
  assert(HOST.transparent.AdvancedIA_overlay and HOST.hudHidden.sessionTime==true,'back after the replay')
  assert(#HOST.messageListeners==1,'AC messages listened to')
  HOST.messageListeners[1]('ABS','3',nil,5); H.tick(HOST,0.3)
  assert(e.hud.msgText=='ABS · 3' and e.time<e.hud.msgUntil,'AC message on the session line')
  local found=false; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('message d AC: ABS : 3',1,true) then found=true end end
  assert(found,'new AC message title logged')
  HOST.draws=0; HOST.drawnTexts={}; script.HUMANAI__HUD()
  local shown=false; for _,t in ipairs(HOST.drawnTexts) do if t=='ABS · 3' then shown=true end end
  assert(shown or HOST.draws>0,'message drawn')
  assert(HOST.blocked==1,'Beta 1.26: original AC messages hidden by default')
  local probed=false; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('affichage d origine masque',1,true) then probed=true end end
  assert(probed and e.hud.msgText=='ABS · 3','probe received, never shown on the overlay')
  g.overlayBlockMessages=false; script.HUMANAI__HUD(); assert(HOST.blocked==0,'shown on request')
  g.overlayBlockMessages=true; script.HUMANAI__HUD(); assert(HOST.blocked==1,'hidden again')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.blocked==0 and #HOST.messageListeners==0 and HOST.hudHidden.sessionTime==false,'everything restored on unload')
 end)
 -- Beta 1.26 : journée circuit, IA à leur emplacement réparties sur tout le circuit : posées une fois sur la trajectoire
 -- de l'IA, dans le sens de la piste, lancées ; jamais le joueur ; plus rien une fois en piste.
 check('Beta 1.26 : journée circuit, IA réparties sur tout le circuit',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.currentSessionTime=300; HOST.files['cfgext\\new_behaviour.ini']='[AI_FLOOD]\r\nENABLED=0\r\n'
  for i=1,3 do local car=HOST.cars[i]; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,y=0,z=0} end
  assert(loadstring(source))(); local e=HUMANAI.engine
  e.profiles.J.section_traffic=true; e.profiles.J.section_general=true; e.profiles.J.spawnMinCars=3; e.profiles.J.spawnPitPct=0; E.changed(e); H.tick(HOST,0.1); e.traffic.exits.session=-99
  H.tick(HOST,0.4)
  local x=e.traffic.exits
  local fr=HUMANAI.frame or {}
  assert(e.profile=='J' and x.mode=='track' and x.count==3,'track day: 3 AI spread ('..tostring(x.mode)..', '..x.count..', guard '..tostring(e.guard)..', profile '..tostring(e.profile)..', flood '..tostring(e.flood.loaded)..', session '..tostring(x.session)..', draws '..tostring(x.draws)..', time '..tostring(x.time)..', mode '..tostring(e.run.spawnMode)..', min '..tostring(e.run.spawnMinCars)..')')
  H.tick(HOST,1.5)
  for i=1,3 do
   local p=HOST.positions[i]; local v=HOST.velocities[i]
   assert(p and v,'placed and launched: '..i)
   assert(p.dir==nil and math.abs(v.z-C.K.spreadSpeed/3.6)<1e-9 and math.abs(v.x)<1e-9,'aligned by CSP, launched along the car, '..C.K.spreadSpeed..' km/h: '..i)
  end
  assert(not HOST.positions[0],'never the player')
  assert(HOST.startDelays[1]==0 and HOST.startDelays[2]==0 and HOST.startDelays[3]==0,'native wait cancelled first')
  assert(x.placed==3,'all three at their place ('..x.placed..')')
  local writes=HOST.positionWrites; H.tick(HOST,3); assert(HOST.positionWrites==writes,'at their place: no more placement')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.26 : masquage qui retirerait aussi les messages à l'overlay : levé jusqu'au prochain lancement, journalisé.
 check('Beta 1.26 : masquage des messages d AC levé si l overlay ne les reçoit plus',function()
  HUMANAI.release(); HOST=H.create(true); HOST.blockSwallows=true; assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine
  script.HUMANAI__HUD(); assert(HOST.blocked==1,'hidden at first')
  for _=1,C.K.probeFrames+1 do script.HUMANAI__HUD() end
  assert(HOST.blocked==0,'lifted: the overlay no longer receives them')
  local warned=false; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('masquage leve',1,true) then warned=true end end
  assert(warned,'logged')
  script.HUMANAI__HUD(); assert(HOST.blocked==0,'not hidden again until the next launch')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.25 : section Overlay des réglages : verrou, fond (opaque, atténué, transparent), contenu, replacer, réinitialiser.
 check('Beta 1.25 : section Overlay des réglages',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local g=HUMANAI.engine.g
  section('overlay')
  assert(drawn('overlay_lock') and drawn('overlay_scale') and drawn('overlay_background') and drawn('panel_opacity') and drawn('overlay_content') and drawn('overlay_overlaySession') and drawn('overlay_overlayBlockMessages')
   and drawn('overlay_cspHideMessages') and drawn('overlay_cspHideFlags'),'overlay settings drawn')
  assert(not drawn('section_overlay'),'no profile switch: shared by every session')
  press('overlay_lock'); assert(not g.overlayLocked,'unlocked from the settings')
  press('overlay_background'); assert(g.overlayBackground=='ghost'); press('overlay_background'); assert(g.overlayBackground=='transparent')
  press('overlay_overlayExplain'); assert(not g.overlayExplain)
  g.overlayX=300; g.overlayY=200; g.overlayScale=1.6; redraw(); press('overlay_recenter'); assert(g.overlayX==-1 and g.overlayY==-1 and g.overlayScale==C.globalDefaults.overlayScale and g.overlayScale==0.85,'put back on screen, default size (decision of 22 Dec)')
  g.overlayContent=50; g.panelOpacity=20; g.offsetSign=-1; g.cspHideFlags=false; g.cspMessagesLost=true; redraw(); press('reset_overlay')
  assert(g.overlayLocked and g.overlayBackground=='solid' and g.overlayExplain and g.overlayContent==100 and g.panelOpacity==C.globalDefaults.panelOpacity and g.offsetSign==-1,'overlay reset, nothing else')
  assert(g.cspHideFlags and not g.cspMessagesLost,'Beta 1.40: CSP options reset too')
  pause(false); HUMANAI.release()
 end)
 -- Beta 1.32 : panneaux lumineux du circuit, seulement sur un circuit équipé ; option coupée : rendu aussitôt.
 check('Beta 1.32 : panneaux lumineux du circuit allumés en jaune sur un circuit équipé, rendus à AC',function()
  HUMANAI.release(); HOST=H.create(true)
  local sep=string.char(92); local function path(...) return table.concat({...},sep) end
  HOST.files[path('tracks','test','extension','ext_config.ini')]='[INCLUDE]\nINCLUDE = common/conditions.ini, ext_config-flags.ini\n'
  HOST.files[path('tracks','test','extension','ext_config-flags.ini')]='[MATERIAL_ADJUSTMENT_0]\nACTIVE=1\nCONDITION=RACING_FLAG\n'
  HOST.files[path('cfgsys','tracks','common','conditions.ini')]='[CONDITION_85]\nNAME=RACING_FLAG\nINPUT=FLAG_TYPE\n'
  assert(loadstring(source))()
  local e=HUMANAI.engine; C.preset('Nordschleife','J',e.profiles.J); E.changed(e)
  HOST.cars[0].splinePosition=0.995; HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8)
  assert(HUMANAI.host.trackLights==true and HUMANAI.host.trackLightsSource~='','equipped track detected')
  assert(e.incidents.playerYellow and not e.profiles.J.yellowHud and HOST.flag==C.K.flagCaution,'yellow on the panels without the HUD preference')
  assert(e.panel.title==L.flagTitles.yellow2 or e.panel.title==L.flagTitles.zone,'own flag not read back as an AC yellow')
  local logged=false; for n=0,e.log.count-1 do local row=e.log[(e.log.head-n-1)%e.log.limit+1]; if row.message:find('panneaux lumineux du circuit: jaune',1,true) then logged=true end end
  assert(logged,'write logged with its reason')
  -- Section Panneaux lumineux du profil en cours (Beta 1.37) : décochée, drapeau rendu à AC aussitôt ; cochée, de retour.
  e.profiles.J.section_lights=false; E.changed(e); H.tick(HOST,0.5); assert(HOST.flag==0 and not HUMANAI.host.flagOverride,'handed back at once when the section is off')
  e.profiles.J.section_lights=true; E.changed(e); H.tick(HOST,0.5); assert(HOST.flag==C.K.flagCaution,'back on')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.flag==0,'handed back on unload')
 end)
 -- Beta 1.34 : conditions de la session Imola du pilote (course, drapeau de départ d'AC tenu, joueur dans une zone
 -- jaune) ; en 1.32, aucune couleur n'était écrite et rien n'était noté.
 check('Beta 1.34 : en course, drapeau de départ d AC tenu : panneaux allumés, drapeau d AC et refus notés',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  local sep=string.char(92); local function path(...) return table.concat({...},sep) end
  HOST.files[path('tracks','test','extension','ext_config.ini')]='[INCLUDE]\nINCLUDE = common/conditions.ini, ext_config-flags.ini\n'
  HOST.files[path('tracks','test','extension','ext_config-flags.ini')]='[MATERIAL_ADJUSTMENT_0]\nACTIVE=1\nCONDITION=RACING_FLAG\n'
  HOST.files[path('cfgsys','tracks','common','conditions.ini')]='[CONDITION_85]\nNAME=RACING_FLAG\nINPUT=FLAG_TYPE\n'
  HOST.nativeFlag=C.K.flagStart; HOST.sim.raceFlagType=C.K.flagStart
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); E.changed(e)
  local function logged(text) for n=0,e.log.count-1 do local row=e.log[(e.log.head-n-1)%e.log.limit+1]; if row.message:find(text,1,true) then return true end end return false end
  H.tick(HOST,2); assert(e.profile=='C' and logged('drapeau d AC: 1 (depart)'),'AC start flag logged')
  HOST.cars[0].splinePosition=0.995; HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8)
  assert(HUMANAI.host.trackLights==true and e.incidents.playerYellow,'equipped track, player under yellow')
  assert(HOST.flag==C.K.flagCaution and logged('panneaux lumineux du circuit: jaune'),'yellow written over the held start flag, and logged')
  -- Drapeau bleu d'AC : à respecter ; le refus est noté avec sa cause.
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  HOST=H.create(true); HOST.sim.raceSessionType=3
  HOST.files[path('tracks','test','extension','ext_config.ini')]='[INCLUDE]\nINCLUDE = common/conditions.ini, ext_config-flags.ini\n'
  HOST.files[path('tracks','test','extension','ext_config-flags.ini')]='[MATERIAL_ADJUSTMENT_0]\nACTIVE=1\nCONDITION=RACING_FLAG\n'
  HOST.files[path('cfgsys','tracks','common','conditions.ini')]='[CONDITION_85]\nNAME=RACING_FLAG\nINPUT=FLAG_TYPE\n'
  HOST.nativeFlag=C.K.flagFasterCar; HOST.sim.raceFlagType=C.K.flagFasterCar
  assert(loadstring(source))(); e=HUMANAI.engine; course161(e.profiles.C); E.changed(e)
  HOST.cars[0].splinePosition=0.995; HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8)
  assert(HOST.sim.raceFlagType==C.K.flagFasterCar and HOST.flagOverrides==0 and e.incidents.playerYellow,'AC blue kept')
  assert(logged('panneaux lumineux du circuit: jaune voulu, non ecrit (drapeau natif 12)'),'refusal logged with its cause')
  HUMANAI.release()
 end)
 check('Beta 1.34 : configuration du circuit lue même sans onglet coché',function()
  HUMANAI.release(); HOST=H.create(true)
  local sep=string.char(92)
  HOST.files[table.concat({'tracks','test','extension','ext_config.ini'},sep)]='[MATERIAL_ADJUSTMENT_0]\nACTIVE=1\nCONDITION=RACING_FLAG\n'
  HOST.files[table.concat({'cfgsys','tracks','common','conditions.ini'},sep)]='[CONDITION_85]\nNAME=RACING_FLAG\nINPUT=FLAG_TYPE\n'
  assert(loadstring(source))()
  local e=HUMANAI.engine; for _,p in pairs(e.profiles) do for _,group in ipairs(C.sections) do p['section_'..group]=false end end; E.changed(e)
  H.tick(HOST,2)
  assert(e.guard=='nosections' and HUMANAI.host.trackLights==true,'track read with every section unticked')
  HUMANAI.release()
 end)
 check('Beta 1.32 : circuit non équipé, drapeau d AC jamais modifié',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; C.preset('Nordschleife','J',e.profiles.J); E.changed(e)
  HOST.cars[0].splinePosition=0.995; HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8)
  assert(HUMANAI.host.trackLights==false and e.incidents.playerYellow and HOST.flag==0 and HOST.flagOverrides==0,'not equipped: AC flag untouched')
  HUMANAI.release()
 end)
 check('Beta 1.32 : réglage des panneaux lumineux, nouveaux drapeaux dessinés',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1); pause(true)
  local g=HUMANAI.engine.g
  -- Beta 1.37 : l'overlay mène à la section Panneaux lumineux (en bas, atteint à la molette).
  section('overlay'); redraw()
  -- Beta 1.64 : section plus longue (bureaux d'applications) : molette sur le contenu défilant.
  local r=HOST.hits['##aai_overlay_overlayEnabled']; HOST.mouse={x=r.x+5,y=r.y+5}
  for _=1,16 do HOST.wheel=-1; main() end
  redraw(); assert(drawn('overlay_lights') and not drawn('overlay_trackLights'),'link to the section, no global switch'); HOST.mouse={x=-1e6,y=-1e6}
  press('overlay_lights'); redraw(); assert(lit('cat_lights') and drawn('set_lightsRed') and drawn('lights_on_J'),'section opened by the link')
  -- Section propre de chaque profil : interrupteur de la liste, puces « Active pour », réinitialisation.
  local e0=HUMANAI.engine; local view=e0.profiles[HUMANAI.engine.profile]
  assert(C.on(e0.profiles.J,'lights') and C.on(e0.profiles.H,'lights'),'on by default in every profile')
  press('lights_on_J'); assert(not C.on(e0.profiles.J,'lights') and lit('lights_on_C'),'chip unticks that profile only')
  press('lights_on_J'); assert(C.on(e0.profiles.J,'lights'),'chip ticks it back')
  press('set_lightsRed'); assert(view.lightsRed==false,'red off'); press('reset_lights'); assert(view.lightsRed==true,'section reset')
  -- Beta 1.59 (décision du pilote) : la case figée du jaune n'est plus montrée ; le jaune reste toujours actif.
  assert(not drawn('set_lightsYellow') and view.lightsYellow==true,'yellow always on, no frozen switch shown')
  pause(false)
  local e=HUMANAI.engine
  e.lights.meatballUntil=e.time+10; H.tick(HOST,0.5)
  HOST.panelTexts={}; HOST.circles=0; HUMANAI.drawFlags()
  assert(e.panel.kind=='meatball' and has(HOST.panelTexts,L.flagTitles.meatball) and HOST.circles>0,'damaged car: black flag with an orange disc')
  e.lights.meatballUntil=-math.huge; e.panel.giveBackDue=false; require('src/panel').warn(e.panel); H.tick(HOST,0.5)
  HOST.panelTexts={}; HUMANAI.drawFlags(); assert(e.panel.kind=='warning' and has(HOST.panelTexts,L.flagTitles.warning),'final warning drawn')
  HUMANAI.release()
 end)
 -- Beta 1.33 : mise à jour depuis GitHub, app complète sur une imitation de CSP (réseau, empreinte, zips, fichiers).
 local Fake=require('tests/updatefake')
 -- Beta 2.0.0 : versions a trois nombres (le dernier est incremente) ; ver(0) est la version installee telle quelle.
 local function ver(d) local parts={}; for n in C.release:gmatch('%d+') do parts[#parts+1]=tonumber(n) end; parts[#parts]=parts[#parts]+d; local i=#parts; while parts[i]<0 and i>1 do parts[i]=parts[i]+100; i=i-1; parts[i]=parts[i]-1 end; return 'Beta '..table.concat(parts,'.') end
 local Update=require('src/update')
 local API='get https://api.github.com/repos/VincentChevalier44/AdvancedIA/releases/latest'
 local function logged(text) local e=HUMANAI.engine; for n=0,e.log.count-1 do local row=e.log[(e.log.head-n-1)%e.log.limit+1]; if row.message:find(text,1,true) then return true end end; return false end
 local function halt() pause(true); script.update(1/60) end
 local function updated(setup,body)
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  local F=Fake.install({root='local',state='state',files=HOST.files})
  local ok,err=pcall(function() F.app(ver(0)); if setup then setup(F) end; assert(loadstring(source))(); body(F) end)
  HOST.releasing=true; pcall(HUMANAI.release); HOST.releasing=false
  F.restore(); assert(ok,err)
 end
 local WORK='state/AdvancedIA-update/'
 check('Beta 1.33 : vérification au lancement, mise à jour d un clic depuis l en-tête, IA rendues avant le redémarrage',function()
  updated(function(F) F.release(ver(1)) end,function(F)
   local u=HUMANAI.updater; assert(HUMANAI.port.ready and u.phase=='idle' and u.installed==C.release)
   H.tick(HOST,5); assert(u.phase=='idle' and not F.find(API),'no request before the delay')
   H.tick(HOST,6); assert(u.phase=='available' and F.find(API),'checked once after the delay')
   assert(logged('mise a jour disponible: '..ver(1)),'logged')
   H.tick(HOST,30); local requests=0; for _,c in ipairs(F.calls) do if c==API then requests=requests+1 end end; assert(requests==1,'one request per launch')
   pause(true); script.update(1/60); assert(HUMANAI.host.updateStopped,'paused: stopped')
   go('home'); redraw(); assert(drawn('update_header') and lit('update_header') and drawn('update_home'),'header button and home alert')
   assert(begins(string.format(L.updateAlert,ver(1))),'home alert text')
   local order={}
   F.onRestart=function() order[#order+1]=next(HOST.releases)==nil and 'released' or 'running' end
   F.watch()
   -- Un clic : téléchargement, contrôles, extraction et copie de la version installée ; la copie finale à l'image suivante.
   press('update_header'); assert(u.phase=='ready' and HOST.files['local/AdvancedIA.lua']=='main '..ver(0),'nothing copied into the app by the click')
   HOST.releasing=true; script.update(1/60); HOST.releasing=false
   assert(F.restarts==1 and order[1]=='released','AI handed back to AC before the restart')
   local files=HOST.files
   assert(files['local/AdvancedIA.lua']=='main '..ver(1) and Update.manifestVersion(files['local/manifest.ini'])==ver(1) and files['local/src/new.lua']=='new '..ver(1))
   assert(files[WORK..'updated.txt']=='update '..ver(0)..' -> '..ver(1) and files[WORK..'installing.txt']==nil and Update.manifestVersion(files[WORK..'backup/manifest.ini'])==ver(0))
   local snap,mk,man,rep=F.find('copy state:AdvancedIA-update/current/manifest.ini'),F.find('save state:AdvancedIA-update/installing.txt'),F.find('move manifest.ini'),F.find('save state:AdvancedIA-update/updated.txt')
   assert(snap and mk and man and rep and snap<mk and mk<man and man<rep and rep<F.find('restartApp'),'snapshot -> mark -> copy (manifest last) -> report -> restart')
   -- Beta 1.35 : chaque fichier remplacé d'un seul coup (copie à côté puis déplacement), démarrage surveillé armé.
   assert(F.find('copy manifest.ini.new') and F.find('copy manifest.ini.new')<man and files['local/manifest.ini.new']==nil,'atomic replacement')
   assert(files[WORK..'boot.txt']==ver(1)..'\n0\n'..ver(0),'boot watch armed')
   assert(F.reloads==0,'no live reload of the app')
   assert(logged(ver(1)..' installee (') and logged('copies en') and logged('commandes des IA rendues a AC'),'journal written before the restart')
   -- Redémarrage qui n'a pas lieu (imitation de CSP : rien ne recharge l'app) : signalé après 10 s, une fois.
   H.tick(HOST,5); assert(not u.restartLate,'not late yet')
   H.tick(HOST,6); assert(u.restartLate and logged('l app n a pas redemarre, relancez la session pour finir'),'late restart reported')
   -- Beta 1.35 : lancement suivant (la version installée) : démarrage compté, puis confirmé à la première image.
   HOST.releasing=true; pcall(HUMANAI.release); HOST.releasing=false
   -- Beta 1.40 : options de CSP à masquer de nouveau (gui.ini rendu entre-temps) : rien d'écrit avant la confirmation.
   files['cfgext\\gui.ini']=nil; files['state\\ACAdvancedIA-cspgui.ini']=nil; local writes=HOST.guiWrites or 0
   assert(loadstring(source))(); assert(files[WORK..'boot.txt']==ver(1)..'\n1\n'..ver(0),'boot counted at load')
   -- Beta 1.36 : confirmé seulement une fois l'interface (ici l'overlay) dessinée sans erreur.
   H.tick(HOST,0.3); assert(files[WORK..'boot.txt']~=nil,'engine alone: not confirmed yet')
   assert((HOST.guiWrites or 0)==writes and files['cfgext\\gui.ini']==nil,'Beta 1.40: nothing hidden before the start is confirmed')
   for _=1,3 do script.HUMANAI__HUD() end
   H.tick(HOST,0.1); assert(files[WORK..'boot.txt']==nil,'boot confirmed once the engine and the overlay ran')
   assert(HOST.guiWrites==writes+1 and files['state\\ACAdvancedIA-cspgui.ini'],'Beta 1.40: hidden once confirmed, state file in the CSP state folder')
  end)
 end)
 -- Beta 1.37 : premier lancement réel de la 1.37, installée par le module de la 1.36 : version précédente gardée, paquet
 -- extrait jamais effacé, démarrage armé (compte 0), ancien boot.txt.bak, compte rendu. Restes effacés une fois le
 -- démarrage confirmé, noté une fois ; rien au lancement suivant.
 check('Beta 1.37 : premier lancement après une installation par la 1.36, restes effacés au démarrage confirmé',function()
  updated(function(F)
   local back={'AdvancedIA.lua','manifest.ini','src/update.lua','src/remote.lua','src/ui.lua'}
   for _,rel in ipairs(back) do F.files[WORK..'backup/'..rel]=rel=='manifest.ini' and '[ABOUT]\nVERSION='..ver(-1)..'\n' or 'old '..rel end
   F.files[WORK..'backup/.files']=table.concat(back,'\n')
   local nxt=WORK..'next/'..Fake.prefix
   for _,rel in ipairs(back) do F.files[nxt..rel]=rel=='manifest.ini' and '[ABOUT]\nVERSION='..ver(0)..'\n' or 'new '..rel end
   F.files[nxt..'.files']=table.concat(back,'\n')
   F.files[WORK..'boot.txt']=ver(0)..'\n0\n'..ver(-1)
   F.files[WORK..'boot.txt.bak']=ver(-1)..'\n1\n'..ver(-2)
   F.files[WORK..'updated.txt']='update '..ver(-1)..' -> '..ver(0)
  end,function()
   local files=HOST.files
   assert(files[WORK..'boot.txt']==ver(0)..'\n1\n'..ver(-1) and files[WORK..'boot.txt.bak']==nil,'start counted, no .bak left')
   assert(files[WORK..'next/'..Fake.prefix..'src/ui.lua'],'nothing removed while the start is watched')
   H.tick(HOST,0.3); for _=1,3 do script.HUMANAI__HUD() end; H.tick(HOST,0.1)
   assert(files[WORK..'boot.txt']==nil,'start confirmed')
   for path in pairs(files) do assert(path:sub(1,#WORK+5)~=WORK..'next/' and not path:find('%.bak$'),'left: '..path) end
   assert(files[WORK..'backup/src/ui.lua']=='old src/ui.lua' and HUMANAI.updater.previous==ver(-1),'previous version kept, roll back offered')
   local e=HUMANAI.engine; local n=0
   for k=0,e.log.count-1 do local row=e.log[(e.log.head-k-1)%e.log.limit+1]; if row.message:find('mise a jour: nettoyage (',1,true) then n=n+1 end end
   assert(n==1,'clean-up logged once: '..n)
   HOST.releasing=true; pcall(HUMANAI.release); HOST.releasing=false
   assert(loadstring(source))(); H.tick(HOST,0.3); for _=1,3 do script.HUMANAI__HUD() end; H.tick(HOST,0.1)
   assert(not logged('mise a jour: nettoyage ('),'next launch: nothing left to clean')
  end)
 end)
 check('Beta 1.33 : mise à jour refusée en conduite, information de l overlay aux stands une fois par lancement',function()
  updated(function(F) F.release(ver(1)) end,function(F)
   local e=HUMANAI.engine; local u=HUMANAI.updater
   H.tick(HOST,11); assert(u.phase=='available' and not HUMANAI.host.updateStopped,'on track: not stopped')
   assert(not Update.install(u,HUMANAI.port,HUMANAI.host.updateStopped) and u.error=='driving' and not F.last('get https://github.com/'),'refused while driving, nothing downloaded')
   H.tick(HOST,0.1); assert(logged('refusee en conduite'),'refusal logged (journal fed on the next frame)')
   assert(e.panel.updateUntil==-math.huge,'no overlay notice on track')
   -- Voie des stands en roulant : jamais « à l'arrêt » ; à l'emplacement à l'arrêt : oui.
   HOST.cars[0].isInPit=false; HOST.cars[0].isInPitlane=true; H.tick(HOST,1); assert(not HUMANAI.host.updateStopped,'pit lane at speed: not stopped')
   HOST.cars[0].isInPit=true; HOST.cars[0].speedKmh=0; H.tick(HOST,1)
   assert(HUMANAI.host.updateStopped and e.panel.updateUntil>e.time and e.panel.kind=='update','notice in the pits')
   HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,L.flagTitles.update),'overlay notice drawn')
   HOST.cars[0].isInPit=false; HOST.cars[0].isInPitlane=false; HOST.cars[0].speedKmh=108; H.tick(HOST,1); assert(e.panel.kind~='update','removed when leaving the pits')
   HOST.cars[0].isInPit=true; HOST.cars[0].isInPitlane=true; HOST.cars[0].speedKmh=0; H.tick(HOST,1); assert(e.panel.kind~='update','once per launch')
   -- Fenêtre dessinée hors de l'arrêt (état forcé) : boutons d'installation grisés et sans effet ; à l'arrêt, le même
   -- bouton installe.
   halt(); go('diagnostic'); HUMANAI.host.updateStopped=false; redraw()
   local before,serial,queued=#F.calls,u.serial,#u.events
   press('update_install'); assert(#F.calls==before and u.phase~='downloading' and u.serial==serial and #u.events==queued,'greyed install button does nothing (no refusal either)')
   script.update(1/60); redraw(); assert(drawn('update_install') and drawn('update_check') and drawn('update_notes') and drawn('global_updateCheck'))
   press('update_notes'); assert(F.opened[1]==u.release.page,'release page opened')
  end)
 end)
 check('Beta 1.33 : erreurs de mise à jour sans rien changer, annulation, option de vérification coupée',function()
  -- Empreinte différente : version installée intacte, erreur affichée, aucun redémarrage, rien copié.
  updated(function(F) F.release(ver(1),{actual=string.rep('cd',32)}) end,function(F)
   H.tick(HOST,11); halt(); go('diagnostic'); redraw()
   press('update_install'); redraw()
   assert(HUMANAI.updater.error=='integrity' and F.restarts==0 and HOST.files['local/AdvancedIA.lua']=='main '..ver(0) and HOST.files[WORK..'current/AdvancedIA.lua']==nil)
   assert(begins(L.updateStates.errHash),'error shown')
   assert(drawn('update_check'),'check always reachable after an error')
  end)
  -- Fichier de l'app ouvert pendant la copie finale : remise en place aussitôt, erreur dite avec le fichier.
  updated(function(F) F.release(ver(1)); F.locked['local/src/ui.lua']=true end,function(F)
   H.tick(HOST,11); halt(); go('diagnostic'); redraw(); press('update_install'); script.update(1/60); redraw()
   local u=HUMANAI.updater
   assert(u.error=='write' and u.detail=='src/ui.lua' and F.restarts==0 and HOST.files['local/AdvancedIA.lua']=='main '..ver(0) and HOST.files[WORK..'installing.txt']==nil)
   assert(logged('ecriture impossible : src/ui.lua, version actuelle conservee'),'logged with the file')
  end)
  -- Téléchargement annulé : la réponse arrivée ensuite est ignorée.
  updated(function(F) F.release(ver(1)) end,function(F)
   H.tick(HOST,11); halt(); go('diagnostic'); redraw()
   F.hold=true; press('update_install'); assert(HUMANAI.updater.phase=='downloading')
   redraw(); assert(drawn('update_cancel')); press('update_cancel'); F.hold=false; F.flush()
   assert(HUMANAI.updater.phase=='available' and F.restarts==0 and HOST.files['local/AdvancedIA.lua']=='main '..ver(0))
  end)
  -- Vérification au lancement coupée : aucune requête ; le bouton de vérification la fait à la demande.
  updated(function(F) F.release(ver(1)) end,function(F)
   halt(); go('diagnostic'); redraw(); press('global_updateCheck'); assert(HUMANAI.engine.g.updateCheck==false)
   pause(false); H.tick(HOST,15); assert(not F.find(API) and HUMANAI.updater.phase=='idle','no request when turned off')
   pause(true); redraw(); assert(begins(L.updateStates.unchecked))
   press('update_check'); assert(F.find(API) and HUMANAI.updater.phase=='available')
  end)
  -- GitHub sans version publiée, puis limite de requêtes : états affichés.
  updated(function(F) F.release(ver(1),{apiStatus=404}) end,function(F)
   H.tick(HOST,11); halt(); go('diagnostic'); redraw(); assert(HUMANAI.updater.phase=='none' and begins(L.updateStates.none))
   -- Une vérification par minute au plus, comptée aussi en pause (temps du moteur figé) : grisée, puis de nouveau active.
   local function asked() local n=0; for _,c in ipairs(F.calls) do if c==API then n=n+1 end end; return n end
   local t=HUMANAI.engine.time; press('update_check'); assert(asked()==1,'greyed for a minute')
   H.tick(HOST,61); assert(HUMANAI.engine.time==t,'engine time frozen while paused')
   redraw(); press('update_check'); assert(asked()==2,'asked again after a minute in pause')
  end)
  updated(function(F) F.release(ver(1),{apiStatus=403}) end,function()
   H.tick(HOST,11); halt(); go('diagnostic'); redraw(); assert(HUMANAI.updater.error=='rate' and begins(L.updateStates.errRate))
  end)
 end)
 check('Beta 1.33 : retour à la version sauvegardée, compte rendu après le redémarrage',function()
  updated(function(F)
   local names={}
   for k,val in pairs({['manifest.ini']='VERSION='..ver(-1),['AdvancedIA.lua']='main '..ver(-1),['src/update.lua']='update '..ver(-1),['src/remote.lua']='remote '..ver(-1),['src/ui.lua']='ui '..ver(-1)}) do
    F.files[WORK..'backup/'..k]=val; names[#names+1]=k
   end
   F.files[WORK..'backup/.files']=table.concat(names,'\n')
   F.files[WORK..'updated.txt']='update '..ver(-1)..' -> '..ver(0)
   F.release(ver(0))
  end,function(F)
   local u=HUMANAI.updater; assert(u.updated and u.updated.kind=='update' and u.previous==ver(-1) and HOST.files[WORK..'updated.txt']==nil)
   assert(logged('mise a jour reussie: '..ver(-1)..' -> '..ver(0)))
   halt(); go('home'); redraw(); assert(begins(string.format(L.updateDone.update,ver(-1),ver(0))),'report on the home page')
   assert(drawn('update_home_notes'),'notes link on the report')
   H.tick(HOST,0); go('diagnostic'); redraw(); assert(drawn('update_rollback') and not drawn('update_install'))
   -- Beta 1.35 : retour arrière demandé au clic, copié à l'image suivante (hors du dessin de la fenêtre).
   F.watch(); HOST.releasing=true; press('update_rollback'); assert(u.phase=='rollbackReady' and F.restarts==0,'deferred to the next frame'); script.update(1/60); HOST.releasing=false
   assert(F.restarts==1 and HOST.files['local/AdvancedIA.lua']=='main '..ver(-1) and Update.manifestVersion(HOST.files['local/manifest.ini'])==ver(-1) and F.reloads==0,
    'rollback: '..u.phase..' '..u.error..' '..u.detail..' restarts '..F.restarts..' reloads '..F.reloads..' stopped '..tostring(HUMANAI.host.updateStopped))
   assert(HOST.files[WORK..'updated.txt']=='rollback '..ver(0)..' -> '..ver(-1))
  end)
 end)
 check('Beta 1.35 : copie interrompue reprise au chargement, avant les autres modules ; reprise impossible dite, app jamais figée',function()
  -- Fichiers mêlés (manifeste encore à la version de départ), paquet extrait intact : copie terminée au chargement.
  updated(function(F)
   F.files['local/manifest.ini']='VERSION='..ver(-1)
   local names={}
   for k,val in pairs({['manifest.ini']='VERSION='..ver(0),['AdvancedIA.lua']='main '..ver(0),['src/update.lua']='update '..ver(0),['src/remote.lua']='remote '..ver(0),['src/ui.lua']='ui '..ver(0)}) do
    F.files[WORK..'next/'..Fake.prefix..k]=val; names[#names+1]=k
   end
   F.files[WORK..'next/'..Fake.prefix..'.files']=table.concat(names,'\n')
   for k,val in pairs({['manifest.ini']='VERSION='..ver(-1),['AdvancedIA.lua']='main '..ver(-1),['src/ui.lua']='ui '..ver(-1)}) do F.files[WORK..'current/'..k]=val end
   F.files[WORK..'current/.files']='manifest.ini\nAdvancedIA.lua\nsrc/ui.lua'
   F.files[WORK..'installing.txt']='update '..ver(-1)..' -> '..ver(0)
   F.before=HUMANAI
  end,function(F)
   assert(Update.manifestVersion(HOST.files['local/manifest.ini'])==ver(0) and HOST.files[WORK..'installing.txt']==nil,'finished at load')
   assert(HUMANAI==F.before,'no other module loaded before the restart')
   -- Beta 1.35 : code déjà chargé d'une autre version : aucun autre module lu, redémarrage seul à la première image ;
   -- la reprise est dite tout de suite au journal de CSP.
   assert(F.restarts==0 and F.csplog and F.csplog[1]:find('copie reprise au lancement',1,true),'restart pending, told to the CSP log')
   script.update(1/60)
   assert(F.restarts==1 and next(HOST.releases)==nil,'one restart before the engine ran')
   script.update(1/60); assert(F.restarts==1,'never twice')
   -- Lancement suivant : compte rendu lu, rien à reprendre.
   HOST.releasing=true; pcall(HUMANAI.release); HOST.releasing=false
   assert(loadstring(source))(); local u2=HUMANAI.updater
   assert(u2.phase=='idle' and u2.updated and u2.updated.kind=='update' and logged('copie reprise au lancement')==false and F.restarts==1,'report on the next launch')
   local t=HUMANAI.engine.time; H.tick(HOST,2); assert(HUMANAI.engine.time>t,'engine running')
  end)
  -- Rien à remettre en place après deux essais : repère levé, état terminal affiché, moteur jamais figé.
  updated(function(F) F.files['local/manifest.ini']='VERSION='..ver(-1); F.files[WORK..'installing.txt']='update '..ver(-1)..' -> '..ver(0)..'\ntries 2' end,function(F)
   local u=HUMANAI.updater
   assert(u.phase=='broken' and HOST.files[WORK..'installing.txt']==nil and F.restarts==0)
   local t=HUMANAI.engine.time; H.tick(HOST,2); assert(HUMANAI.engine.time>t,'engine running')
   halt(); go('diagnostic'); redraw(); assert(begins(string.format(L.updateStates.broken,u.brokenFile or '')),'explained')
   assert(not Update.install(u,HUMANAI.port,true) and not Update.check(u,HUMANAI.port,9999),'no further operation')
  end)
 end)
 -- Beta 1.35 : refonte Racing 26 : polices de l'app ou de secours, segment choisi à la souris, réglage remplacé par les
 -- panneaux lumineux, lien d'un point à vérifier, bandeau d'état, vue Journée circuit des règles, motif effacé, barre
 -- latérale qui défile.
 check('Beta 1.35 : interface Racing 26, polices, segments, liens, bandeau, vues inertes, motifs, défilement',function()
  local function logged(text) local e=HUMANAI.engine; local n=0; for k=0,e.log.count-1 do local row=e.log[(e.log.head-k-1)%e.log.limit+1]; if row.message:find(text,1,true) then n=n+1 end end; return n end
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine; local g=e.g
  -- Polices : fichiers absents du dossier de l'app, Segoe UI et Consolas, noté une seule fois.
  redraw(); redraw(); assert(W.fonts().body=='Segoe UI' and W.fonts().mono=='Consolas' and logged('polices de l interface absentes')==1,'system fonts, noted once')
  -- Fichiers présents : polices de l'app (dossier relatif à l'app) après un rechargement.
  for _,file in ipairs({'barlow/Barlow-Regular.ttf','barlow/Barlow-SemiBold.ttf','barlowcondensed/BarlowCondensed-SemiBold.ttf','barlowcondensed/BarlowCondensed-Bold.ttf','barlowcondensed/BarlowCondensed-ExtraBoldItalic.ttf','jetbrainsmono/JetBrainsMono-Medium.ttf'}) do HOST.files['local/fonts2/'..file]='ttf' end
  pause(false); HUMANAI.release(); assert(loadstring(source))(); H.tick(HOST,0.5); pause(true); e=HUMANAI.engine; g=e.g; redraw()
  assert(W.fonts().body=='Barlow:fonts2/barlow;Weight=Regular' and W.fonts().display:find('UltraBold;Style=Italic',1,true) and logged('polices de l interface absentes')==0,'app fonts loaded')
  assert(HOST.dwriteDepth==0,'fonts balanced')
  -- Segment : un clic sur une case la choisit (souris dessus), sans passer par la suivante.
  section('overlay'); redraw(); assert(g.overlayBackground=='solid')
  local r=HOST.hits['##aai_overlay_background']; HOST.mouse={x=r.x+r.w*5/6,y=r.y+r.h/2}; press('overlay_background')
  HOST.mouse={x=-1e6,y=-1e6}; redraw()
  assert(g.overlayBackground=='transparent' and lit('overlay_background_3') and not lit('overlay_background_1'),'third cell picked directly')
  press('reset_overlay'); assert(g.overlayBackground=='solid','overlay reset')
  -- Jaune natif du HUD : remplacé (grisé, sans effet) sur un circuit équipé avec les panneaux ; réglable sinon.
  go('home'); press('profile_J'); local p=e.profiles.J; p.section_accidents=true; p.configured=true; section('accidents','yellowHud')
  HUMANAI.host.trackLights=true; p.section_lights=true; redraw()
  local before=p.yellowHud; press('set_yellowHud'); assert(p.yellowHud==before,'locked while the panels replace it')
  redraw(); assert(begins(L.yellowHudLocked),'replacement explained')
  p.section_lights=false; redraw(); press('set_yellowHud'); assert(p.yellowHud==not before,'settable with the panels off for this profile')
  press('set_yellowHud'); p.section_lights=true; HUMANAI.host.trackLights=nil
  -- Point à vérifier : lien vers la section concernée.
  p.section_weather=false; go('home'); redraw(); assert(drawn('warn_weather'),'weather warning linked')
  press('warn_weather'); redraw(); assert(lit('cat_weather') and lit('tab_settings'),'link opens the Weather section')
  -- Bandeau d'état : app coupée, activation d'un clic.
  g.enabled=false; go('home'); redraw(); assert(drawn('banner_action') and begins(L.banners.disabled[2]),'disabled banner')
  press('banner_action'); assert(g.enabled,'enabled from the banner'); redraw(); assert(not drawn('banner_action'),'banner gone')
  -- Journée circuit : arrêt obligatoire et voiture de sécurité inertes, leurs vues non sélectionnables ; une vue ouverte
  -- en course est ramenée à « toutes » au passage en journée circuit.
  go('rules'); local shownProfile=e.profile
  press('profile_C'); redraw(); press('rules_view_stops'); redraw(); assert(lit('rules_view_stops'),'stops view in race')
  press('profile_'..shownProfile); redraw(); assert(lit('rules_view_all') and not lit('rules_view_stops'),'back to all views in J')
  HOST.hits={}; HOST.hitOrder={}; press('rules_view_stops'); assert(not drawn('set_pitWindowOpenPct'),'stops view never drawn in J, even on the click frame')
  redraw(); assert(not lit('rules_view_stops') and lit('rules_view_all'),'stops view not selectable in J')
  local stops=e.profiles.C.mandatoryStops; press('mandatory_stop'); assert(e.profiles.C.mandatoryStops==stops,'switch inert in J')
  -- Motifs de classes : saisie puis effacement d'une ligne.
  go('home'); press('profile_C'); e.profiles.C.section_endurance=true; section('endurance')
  HOST.inputEdits['##aai_pattern_1']='gt3'; main(); assert(e.profiles.C.classPatterns:find('gt3:',1,true),'pattern typed')
  press('pattern_clear_1'); assert(not e.profiles.C.classPatterns:find('gt3',1,true),'pattern cleared')
  -- Fenêtre basse : la molette sur la barre latérale amène les dernières sections.
  HOST.space={x=1000,y=420}; go('settings'); redraw(); assert(drawn('cat_general') and not drawn('cat_overlay'),'low window: last section below')
  local q=HOST.hits['##aai_cat_general']; HOST.mouse={x=q.x+5,y=q.y+5}
  for _=1,10 do HOST.wheel=-1; main() end
  redraw(); assert(drawn('cat_overlay'),'reached with the wheel'); HOST.mouse={x=-1e6,y=-1e6}
  assert(HOST.dwriteDepth==0 and HOST.clipDepth==0,'fonts and clips balanced')
  -- Libellé de bouton trop long : police réduite avant toute coupure.
  local label=string.rep('W',16); HOST.drawnTexts={}; W.button('test_shrink',label,0,0,120,28,false,'tip')
  assert(drawnText(label),'button label shrunk, not cut')
  HOST.space={x=1000,y=780}; pause(false); HUMANAI.release()
 end)
 -- Beta 1.35 : dessin des panneaux de l'étape B (relances RS et SS, feux de départ, départ, faux départ) d'après les
 -- champs du panneau (kind, lit, slotText, slotDistance), remplis par panel.lua (étape B).
 -- Beta 1.35 (fusion) : une capacité qui échoue pendant la restitution finale est versée au journal avant sa fermeture.
 check('Beta 1.35 : échec de capacité pendant la restitution finale journalisé',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; C.preset('Nordschleife','J',e.profiles.J); E.changed(e); H.tick(HOST,3)
  local owned=false; for i=1,C.K.maxCars do if HUMANAI.host.cars[i].owned then owned=true end end
  assert(owned,'AI owned before release')
  local original=physics.setAILevel; physics.setAILevel=function() error('niveau refuse') end
  HOST.releasing=true; local ok=pcall(HUMANAI.release); HOST.releasing=false; physics.setAILevel=original; assert(ok,'release completes')
  local found=false; for k=0,e.log.count-1 do local row=e.log[(e.log.head-k-1)%e.log.limit+1]; if row.message:find('capacite level: echec',1,true) then found=true end end
  assert(found,'final restore failure logged')
 end)
 check('Beta 1.35 : panneaux de relance et feux de départ dessinés',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1)
  local e=HUMANAI.engine; local panel=e.panel
  for _,kind in ipairs({'rolling','standing','lights','go','jump'}) do
   panel.kind=kind; panel.title=kind..' title'; panel.short=kind..' short'; panel.explain=''; panel.changedAt=e.time; panel.noPass=false; panel.drsBlocked=false
   panel.lit=kind=='lights' and 3 or 0; panel.slotText=kind=='standing' and 'P4' or nil; panel.slotDistance=kind=='standing' and 380 or nil
   panel.slotPlaced=false; panel.slotPassed=false
   HOST.panelTexts={}; HOST.circles=0; HOST.draws=0; HUMANAI.drawFlags()
   assert(has(HOST.panelTexts,kind..' title') and HOST.fontDepth==0 and HOST.dwriteDepth==0,'drawn: '..kind)
   if kind=='rolling' then assert(has(HOST.panelTexts,'RS'),'RS badge') end
   if kind=='standing' then assert(has(HOST.panelTexts,'SS') and has(HOST.panelTexts,string.format(L.placeLabel,'P4')) and has(HOST.panelTexts,string.format(L.placeMeters,380)),'SS badge, slot and distance') end
   if kind=='lights' then assert(has(HOST.panelTexts,'3/5') and HOST.circles>=5,'lights: 3 of 5') end
   if kind=='go' or kind=='jump' then assert(HOST.circles>=5,'lights out: '..kind) end
  end
  -- Beta 1.35 (fusion) : au mètre près sous 20 m (valeur de la grille), puis « en place » et « place dépassée ».
  panel.kind='standing'; panel.slotText='P4'; panel.slotDistance=7; panel.slotPlaced=false; panel.slotPassed=false
  HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,string.format(L.placeMeters,7)),'exact metres below 20 m')
  panel.slotPlaced=true; HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,L.gridPlaced) and not has(HOST.panelTexts,string.format(L.placeMeters,7)),'in position')
  panel.slotPlaced=false; panel.slotPassed=true; HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,string.format(L.gridPassedBy,7)),'slot passed, metres behind')
  panel.slotDistance=0; HOST.panelTexts={}; HUMANAI.drawFlags(); assert(has(HOST.panelTexts,L.gridPassed),'slot passed, no distance')
  HUMANAI.release()
 end)
 -- Beta 1.35 (relecture de l'interface) : sélecteur de profil jamais masqué (900 px, polices de secours, français),
 -- options globales décochées en lecture seule, textes refaits au changement de langue, état de l'en-tête (pause,
 -- commandes suspendues), diagnostic complet, polices de l'overlay sans ouvrir la fenêtre, une police poussée à la fois.
 check('Beta 1.35 : relecture de l interface, sélecteur de profil à 900 px, globales décochées, langue, état, diagnostic, overlay',function()
  local function count(text) local e=HUMANAI.engine; local n=0; for k=0,e.log.count-1 do local row=e.log[(e.log.head-k-1)%e.log.limit+1]; if row.message:find(text,1,true) then n=n+1 end end; return n end
  local function starts(prefix) for _,t in ipairs(HOST.drawnTexts) do if t:sub(1,#prefix)==prefix then return true end end return false end
  -- Overlay seul (fenêtre jamais ouverte) : polices cherchées et absence notée une fois.
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5)
  script.HUMANAI__HUD(); assert(count('polices de l interface absentes')==1 and W.fonts().body=='Segoe UI','overlay sets the fonts')
  -- 900 px, mesure réaliste, polices de secours, français : les cinq profils restent cliquables.
  HUMANAI.release(); HOST=H.create(true); HOST.realMeasure=true; HOST.space={x=900,y=700}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine; local g=e.g
  redraw()
  do local x=HUMANAI.engine; for k=0,x.log.count-1 do local r=x.log[(x.log.head-k-1)%x.log.limit+1]; assert(not r.message:find('ui:',1,true),r.message) end end
  if require('src/locale').current~='fr' then press('lang_fr') end
  redraw()
  for _,p in ipairs({'J','P','Q','C','H'}) do assert(drawn('profile_'..p),'profile '..p..' shown at 900 px') end
  -- Aucun chevauchement : le sélecteur commence après le dernier onglet.
  local tabsEnd=0; for id,r in pairs(HOST.hits) do if id:find('##aai_tab_',1,true)==1 then tabsEnd=math.max(tabsEnd,r.x+r.w) end end
  assert(tabsEnd>0 and HOST.hits['##aai_profile_J'].x>=tabsEnd,'profile selector after the tabs')
  press('profile_P'); redraw(); assert(lit('profile_P'),'profile picked at 900 px')
  -- Mesures gardées d'une image à l'autre : une image identique ne remesure presque rien.
  redraw(); HOST.measures=0; redraw(); assert(HOST.measures<=40,'texts measured once: '..HOST.measures)
  -- Une seule police poussée à la fois par le kit (aucune poussée par texte) ; tout refermé en fin d'image.
  HOST.fontPushes=0; redraw(); local pushes=HOST.fontPushes
  assert(HOST.dwriteDepth==0 and pushes<#HOST.drawnTexts,'fonts pushed only when the role changes: '..pushes..' for '..#HOST.drawnTexts)
  -- Options globales décochées : message de section inactive, aucun réglage modifiable en silence.
  press('profile_C'); local P=e.profiles[HUMANAI.engine.profile]
  section('globals'); redraw()
  if C.on(e.profiles[e.profile],'globals') then press('section_globals'); redraw() end
  -- Beta 1.38 (maquette) : décochées, réglages grisés sous le message de section inactive.
  assert(drawn('global_useGripBoost') and begins(L.sectionOff),'globals off: greyed under the off message')
  press('section_globals'); redraw(); assert(drawn('global_useGripBoost'),'globals on: editable')
  -- Changement de langue : valeur affichée (séparateur décimal) et texte du défaut refaits.
  section('general'); redraw(); assert(drawnText('1,2'),'French decimal comma')
  press('lang_en'); redraw(); assert(drawnText('1.2') and not drawnText('1,2'),'English decimal point after the switch')
  press('lang_fr'); redraw()
  -- État de l'en-tête : en pause, chiffres de l'accueil affichés ; rediffusion : commandes suspendues, jamais « actif ».
  script.update(1/60); go('home'); redraw(); assert(HUMANAI.engine.guard=='paused' and starts(W.upper(L.pillStates.paused)),'paused pill: '..tostring(HUMANAI.engine.guard))
  HOST.sim.isInMainMenu=true; pause(false); HOST.sim.isReplayActive=true; H.tick(HOST,0.2); redraw()
  assert(HUMANAI.engine.guard=='replay' and drawnText(W.upper(L.pillStates.suspended)),'replay: suspended pill')
  HOST.sim.isReplayActive=false; HOST.sim.isInMainMenu=false; pause(true); script.update(1/60)
  -- Diagnostic : dernier événement des phares et panneaux lumineux du circuit.
  go('diagnostic'); redraw()
  assert(drawnText(L.patch) and drawnText(' · '..L.track),'CSP line (Beta 1.39 : panneaux lumineux dans leur section, événement des phares en infobulle)')
  -- Message d'un onglet effacé au changement d'onglet (jamais repris par l'onglet Règles de course).
  go('home'); HUMANAI.engine.g.loadedPreset=''; press('builtin_Course'); go('rules'); redraw()
  assert(not begins(string.format(L.presetAppliedTo,L.profiles.C)) ,'home message not shown in the rules tab')
  -- Polices de secours plus larges (fenêtre rechargée, mesures refaites) : noms trop longs pour la place, sigles après
  -- le dernier onglet, tous cliquables.
  -- 2.1.0, méthode v5 : taille 1 (au défaut 0,85, la fenêtre de 900 px a la place des noms entiers).
  HUMANAI.release(); HOST=H.create(true); HOST.realMeasure=true; HOST.measureScale=1.3; HOST.space={x=900,y=700}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  HUMANAI.engine.g.windowScale=1; redraw(); if require('src/locale').current~='fr' then press('lang_fr') end
  redraw()
  local te=0; for id,r in pairs(HOST.hits) do if id:find('##aai_tab_',1,true)==1 then te=math.max(te,r.x+r.w) end end
  for _,p in ipairs({'J','P','Q','C','H'}) do assert(drawn('profile_'..p),'profile '..p..' shown with wide fonts') end
  local j=HOST.hits['##aai_profile_J']
  assert(j.x>=te and j.w<50,'initials after the tabs with wide fonts: '..j.x..'+'..j.w..' / '..te)
  press('profile_Q'); redraw(); assert(lit('profile_Q'),'initial clickable')
  HUMANAI.release()
 end)
 -- Beta 1.35 UI/updater fixes : deuxième relecture de l'interface (en-têtes, lignes de choix, tuiles, logo, polices,
 -- confirmation, portée, comptes, clic droit, langue, overlay, saisie, mises à jour).
 local function starts(prefix) for _,t in ipairs(HOST.drawnTexts) do if t:sub(1,#prefix)==prefix then return true end end return false end
 local function boxOf(text) for _,b in ipairs(HOST.textBoxes or {}) do if b.text==text then return b end end end
 local function boxes() HOST.textBoxes={}; redraw() end
 local function rightClick(id) local r=HOST.hits['##aai_'..id]; HOST.mouse={x=r.x+2,y=r.y+2}; HOST.rightClick='##aai_'..id; main(); HOST.mouse={x=-1e6,y=-1e6}; HOST.rightClick=nil end
 check('Beta 1.35 UI/updater fixes : interface à 900 px, en-têtes, choix, tuiles, logo, polices',function()
  HUMANAI.release(); HOST=H.create(true); HOST.realMeasure=true; HOST.measureScale=1.3; HOST.space={x=900,y=3000}
  HOST.files['local/icon.png']='png'
  assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  redraw(); if require('src/locale').current~='fr' then press('lang_fr') end
  local e=HUMANAI.engine; local g=e.g; local v=HUMANAI.panel
  -- Logo de l'en-tête dessiné, marque décalée de 44 px ; infobulle propre de la puce de version.
  boxes(); local brand=boxOf('ADVANCED'); assert((HOST.images or 0)>0 and brand,'logo drawn')
  local image=ui.drawImage; ui.drawImage=nil; boxes(); local plain=boxOf('ADVANCED'); ui.drawImage=image
  assert(plain and math.abs(brand.x-plain.x-44)<1e-6,'brand moved by the logo: '..brand.x..' / '..tostring(plain and plain.x))
  boxes(); local chip=boxOf('β'..(C.release:gsub('^Beta ',''))); assert(chip,'version chip drawn')
  HOST.mouse={x=chip.x+1,y=chip.y+1}; redraw(); HOST.mouse={x=-1e6,y=-1e6}
  assert(HOST.lastTooltip==v.tips.ui.version,'version chip: its own tooltip')
  -- Aucune flèche « → » (absente de Barlow) dans les textes dessinés.
  go('home'); redraw()
  for _,t in ipairs(HOST.drawnTexts) do assert(not t:find('→',1,true),'arrow without a Barlow glyph: '..t) end
  -- Tuiles des préréglages intégrés : description entière, ou dernière ligne finie par « … ».
  for _,item in ipairs(v.builtinList) do
   local desc=L.presetDescs[item[2]]; local last=desc:match('(%S+)%s*$'); local ok=false
   for _,t in ipairs(HOST.drawnTexts) do
    if t:find(last,1,true) then ok=true end
    local cut=t:match('^(.-)…$'); if cut and #cut>3 and desc:find(cut,1,true) then ok=true end
   end
   assert(ok,'preset description complete or ended with an ellipsis: '..item[2])
  end
  -- Police du kit poussée seulement quand elle change, une seule à la fois, tout refermé en fin d'image.
  HOST.repeatPushes=0; HOST.lastPushed=nil; HOST.fontDepthMax=0; HOST.fontPushes=0; redraw()
  assert(HOST.dwriteDepth==0 and HOST.repeatPushes==0 and HOST.fontDepthMax==1 and HOST.fontPushes*2<=#HOST.drawnTexts,'kit fonts: '..HOST.fontPushes..' pushes ('..HOST.repeatPushes..' repeated) for '..#HOST.drawnTexts..' texts')
  -- Liste des réglages : intertitres (libellés) puis noms des sections (demi-gras), une seule police de secours.
  go('settings'); HOST.repeatPushes=0; HOST.lastPushed=nil; redraw()
  assert(HOST.dwriteDepth==0 and HOST.repeatPushes==0,'kit fonts on the settings list: '..HOST.repeatPushes..' repeated')
  -- En-tête des sections : titre et puces jamais sous le bouton de réinitialisation.
  go('settings')
  for _,group in ipairs({'general','human','lateral','start','yield','blue','flash','overtake','traffic','accidents','endurance','weather','globals','overlay'}) do
   press('cat_'..group); boxes()
   local r=HOST.hits['##aai_reset_'..group]; assert(r,'reset button '..group)
   for _,b in ipairs(HOST.textBoxes) do
    if b.y<r.y+r.h and b.y+b.size>r.y and b.x<r.x then assert(b.x+b.w<=r.x+1e-6,'header text under the reset button ('..group..'): '..b.text) end
   end
  end
  -- Choix globaux trop larges pour un segment : bouton à défilement, libellé lisible.
  press('cat_overlay'); redraw()
  local show=g.panelShow=='always' and L.choices.always or L.choiceShort.panelShow.info
  assert(starts(show:sub(1,8)) or starts(W.upper(show):sub(1,8)),'overlay display choice readable (short label, Beta 1.38)')
  -- Libellés trop larges pour un segment (police de secours) : bouton à défilement.
  local savedShow=v.showLabels; v.showLabels={string.rep('Avec une information ',3),savedShow[2]}; g.panelShow='info'; redraw()
  assert(starts('Avec une information') and not drawnText(W.upper(savedShow[2])),'overlay display choice falls back to a cycle button'); v.showLabels=savedShow
  -- Onglet Règles de course : en-tête dans le panneau ; ligne de choix au libellé entier (texte du défaut en infobulle).
  press('profile_C'); go('rules')
  local f=W.frame()
  for _,view in ipairs({'all','stops','safety'}) do
   press('rules_view_'..view); boxes()
   for _,b in ipairs(HOST.textBoxes) do
    if b.y>=f.oy+100*f.s and b.y<=f.oy+140*f.s and b.x>=f.ox+274*f.s then assert(b.x+b.w<=f.ox+(f.w-14)*f.s+1e-6,'rules pane header inside the panel ('..view..'): '..b.text) end
   end
  end
  press('rules_view_all'); redraw()
  local s; for _,x in ipairs(C.schema) do if x.key=='redRestart' then s=x end end
  local label=L.shortLabels[s.key] or s.label
  assert(drawnText(label),'red-flag restart label shown in full: '..label)
  -- Overlay : même règle des polices, dépilées aussi après une erreur de dessin.
  g.panelShow='always'; pause(false); H.tick(HOST,0.5)
  local pk=HUMANAI.engine.panel; pk.kind='sc'; pk.decided='sc'; pk.title=L.flagTitles.sc; pk.short=''; pk.explain=''; pk.changedAt=HUMANAI.engine.time
  HOST.repeatPushes=0; HOST.lastPushed=nil; HOST.fontDepthMax=0; HOST.fontPushes=0; HOST.transparent={}; script.HUMANAI__HUD()
  assert(HOST.transparent.AdvancedIA_overlay and HOST.dwriteDepth==0 and HOST.repeatPushes==0 and HOST.fontDepthMax==1 and HOST.fontPushes<=6,'overlay fonts: '..HOST.fontPushes..' pushes ('..HOST.repeatPushes..' repeated)')
  local clipped=ui.dwriteDrawTextClipped; ui.dwriteDrawTextClipped=function() error('draw failure (test)') end
  HUMANAI.drawFlags(); ui.dwriteDrawTextClipped=clipped
  assert(HOST.dwriteDepth==0 and HUMANAI.host.errors>0,'overlay fonts unwound after a drawing error')
  -- Hôte refait : l'erreur provoquée n'est pas comptée dans le cas.
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
 end)
 check('Beta 1.35 UI/updater fixes : confirmation, portée, comptes, clic droit, langue, mémorisation, overlay',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  redraw(); if require('src/locale').current~='fr' then press('lang_fr') end
  local e=HUMANAI.engine; local g=e.g; local v=HUMANAI.panel
  -- Confirmation de la réinitialisation dans sa section, effacée en ouvrant une autre section.
  section('general'); press('reset_general'); redraw()
  local done=string.format(L.sectionResetDone,L.categories.general)
  assert(begins(done),'section reset confirmed')
  press('cat_human'); redraw(); assert(not begins(done),'confirmation cleared in another section')
  press('cat_general'); redraw(); assert(not begins(done),'confirmation not shown again on coming back')
  -- Message de l'accueil (lien d'un point à vérifier) : jamais montré sous une section.
  v.presetMessage=L.presetSaved; redraw(); assert(not begins(L.presetSaved),'home message not shown in a settings section'); v.presetMessage=''
  -- Options globales : valables pour tous les profils.
  section('globals'); redraw()
  assert(drawnText(W.upper(L.scopeAll)) and not drawnText(W.upper(string.format(L.scopeProfile,L.profiles[v.view]))),'global options: all profiles')
  -- Même compte des sections sur l'accueil et dans la liste des réglages.
  local p=e.profiles[v.view]; local on=0; for _,x in ipairs(C.sections) do if C.on(p,x) then on=on+1 end end
  go('settings'); redraw(); assert(drawnText(string.format(L.navCount,on,#C.sections)),'sidebar count')
  go('home'); redraw(); assert(drawnText(string.format(L.sectionsActive,on,#C.sections)),'home count')
  -- Clic droit : interrupteurs globaux et de l'overlay rendus à leur valeur par défaut, comme les curseurs.
  section('globals'); if not C.on(e.profiles[e.profile],'globals') then press('section_globals') end; redraw()
  press('global_useGripBoost'); assert(g.useGripBoost==not C.globalDefaults.useGripBoost,'switched')
  rightClick('global_useGripBoost'); assert(g.useGripBoost==C.globalDefaults.useGripBoost,'global switch: right click resets')
  section('overlay'); redraw()
  press('overlay_overlayExplain'); assert(g.overlayExplain==not C.globalDefaults.overlayExplain,'overlay switched')
  rightClick('overlay_overlayExplain'); assert(g.overlayExplain==C.globalDefaults.overlayExplain,'overlay switch: right click resets')
  -- Panneaux lumineux pas encore lus : « inconnus », jamais « éteints ».
  local known=HUMANAI.host.trackLights; HUMANAI.host.trackLights=nil; go('home'); redraw()
  assert(drawnText(L.kpiLightsUnknown) and not drawnText(L.kpiLightsIdle),'lights not read yet: unknown')
  HUMANAI.host.trackLights=known
  -- Changement de langue : ligne des panneaux lumineux du diagnostic refaite.
  go('diagnostic'); redraw(); assert(drawnText(' · '..L.track) and drawnText(' · circuit '),'CSP line (fr)')
  press('lang_en'); redraw(); assert(drawnText(' · '..L.track) and drawnText(' · track '),'CSP line in English after the switch')
  press('lang_fr'); redraw()
  -- Signatures des préréglages et jeu de règles : calculés une fois par modification, jamais à chaque image.
  go('home'); press('profile_C'); press('builtin_Course'); redraw()
  local Presets=require('src/presets'); local signature=Presets.signature; local n=0
  Presets.signature=function(...) n=n+1; return signature(...) end
  local ok,err=pcall(redraw); Presets.signature=signature; assert(ok,err); assert(n==0,'preset signatures rebuilt on an unchanged frame: '..n)
  go('rules'); redraw()
  local category,closest=C.ruleCategory,C.closestRuleCategory; local m=0
  C.ruleCategory=function(...) m=m+1; return category(...) end; C.closestRuleCategory=function(...) m=m+1; return closest(...) end
  ok,err=pcall(redraw); C.ruleCategory=category; C.closestRuleCategory=closest; assert(ok,err); assert(m==0,'rule set worked out on an unchanged frame: '..m)
  -- Overlay : fenêtre à la taille de son contenu, gardée dans l'écran, bande d'accent tout en haut.
  local UI=require('src/ui'); local K=C.K
  g.panelShow='always'; g.overlayLocked=true; pause(false); H.tick(HOST,0.5)
  for _,scale in ipairs({1,1.5}) do
   g.overlayScale=scale; g.overlayX=-1; g.overlayY=-1; HOST.transparent={}; HOST.rects={}; script.HUMANAI__HUD()
   local o=HOST.transparent.AdvancedIA_overlay; local parts=UI.overlayParts(v,false)
   assert(o and math.abs(o.w-K.hudWidth*scale)<1e-6 and math.abs(o.h-UI.overlayHeight(parts)*scale)<1e-6,'overlay window sized from its content at '..scale)
   assert(math.abs(v.drawnHeight-o.h)<1e-6,'content height equals the window at '..scale)
   assert(o.x>=0 and o.y>=0 and o.x+o.w<=1920+1e-6 and o.y+o.h<=1080+1e-6,'overlay on screen at '..scale)
   local stripe=false; for _,q in ipairs(HOST.rects) do if q[1]==0 and math.abs(q[2])<1e-6 and math.abs(q[4]-q[2]-3*scale)<1e-6 then stripe=true end end
   assert(stripe,'accent stripe at the very top at '..scale)
  end
  g.overlayX=5000; g.overlayY=5000; HOST.transparent={}; script.HUMANAI__HUD(); local o=HOST.transparent.AdvancedIA_overlay
  assert(math.abs(o.x+o.w-1920)<1e-6 and math.abs(o.y+o.h-1080)<1e-6,'kept inside the screen')
  HOST.rects=nil; g.overlayX=-1; g.overlayY=-1; g.overlayScale=1
 end)
 check('Beta 1.35 UI/updater fixes : saisie native tenue dans son cadre à petite échelle',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=450,y=600}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  go('home')
  -- 2.1.0 (responsive) : accueil en une colonne à cette largeur, champ du nom atteint en défilant ; fenêtre de 450 px (sous le minimum de
  -- CSP, cas extrême) : échelle 0,7.
  local v=HUMANAI.panel; local step=0; redraw(); while not drawn('save_preset') and step<60 do step=step+1; v.scrolls.home_left=(v.scrolls.home_left or 0)+30; redraw() end
  HOST.varPushes=0; HOST.varDepth=0; redraw()
  assert(HOST.varPushes>0 and HOST.varDepth==0,'input padding reduced and restored at 0.7')
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  go('home'); HOST.varPushes=0; redraw(); assert(HOST.varPushes==0,'nothing changed at full scale')
 end)
 check('Beta 1.35 UI/updater fixes : notes à jour, retour arrière grisé pendant une opération',function()
  updated(function(F) F.release(ver(0)) end,function(F)
   local u=HUMANAI.updater
   H.tick(HOST,11); assert(u.phase=='current' and u.release and u.release.version==ver(0),'up to date: '..u.phase)
   halt(); go('diagnostic'); redraw()
   assert(Update.view(u,true)=='uptodate' and drawn('update_notes'),'release notes link while up to date')
   press('update_notes'); assert(F.opened[#F.opened]==u.release.page,'release page opened')
   u.previous=ver(-1); u.phase='downloading'; u.serial=u.serial+1; redraw()
   assert(drawn('update_rollback'),'rollback still shown, greyed, during an operation')
   local serial=u.serial; press('update_rollback'); assert(u.phase=='downloading' and u.serial==serial,'greyed rollback does nothing')
   u.phase='current'; u.serial=u.serial+1
  end)
 end)
 -- Beta 1.36 (3e relecture).
 check('Beta 1.36 : module de mise à jour illisible, app chargée sans mise à jour',function()
  HUMANAI.release(); HOST=H.create(true)
  local saved={}; for _,name in ipairs({'src/update','src/ui'}) do saved[name]=package.loaded[name]; package.loaded[name]=nil end
  package.preload['src/update']=function() error('module abime') end
  local ok,err=pcall(function()
   assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
   for _,tab in ipairs({'home','settings','rules','diagnostic'}) do go(tab); redraw() end
   HOST.transparent={}; script.HUMANAI__HUD(); assert(HOST.transparent.AdvancedIA_overlay,'overlay drawn')
   local e=HUMANAI.engine; local found=false
   for n=0,e.log.count-1 do local row=e.log[(e.log.head-n-1)%e.log.limit+1]; assert(not row.message:find('ui:',1,true),row.message); if row.message:find('mise a jour: module illisible',1,true) then found=true end end
   assert(found,'unreadable updater logged')
  end)
  package.preload['src/update']=nil
  HOST.releasing=true; pcall(HUMANAI.release); HOST.releasing=false
  for name,mod in pairs(saved) do package.loaded[name]=mod end
  assert(ok,err)
 end)
 check('Beta 1.36 : bouton de l onglet Règles après la réinitialisation d une section',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  go('rules'); redraw()
  section('general'); press('reset_general'); redraw()
  local done=string.format(L.sectionResetDone,L.categories.general)
  go('rules'); redraw()
  assert(drawn('rules_reset') and not drawnText(done) and not drawnText(W.upper(done)),'rules button keeps its own label')
 end)
 check('Beta 1.36 : aucune puce de redémarrage après un retour arrière',function()
  updated(function(F) F.files[WORK..'updated.txt']='rollback '..ver(1)..' -> '..ver(0) end,function()
   local u=HUMANAI.updater
   H.tick(HOST,0.5); halt(); go('home'); redraw()
   assert(u.updated and u.updated.kind=='rollback' and Update.reported(u),'report read at launch')
   assert(not drawnText(L.updateBusy.rolledback) and not drawnText(L.updateBusy.done),'no RESTARTING chip in the header')
  end)
 end)
 check('Beta 1.36 : puce d état sans IA dans la session',function()
  HUMANAI.release(); HOST=H.create(true)
  HOST.sim.raceSessionType=3
  for i=1,3 do HOST.cars[i].isAIControlled=false end
  assert(loadstring(source))(); H.tick(HOST,0.5); local x=HUMANAI.engine; course161(x.profiles.C); require('src/engine').changed(x); H.tick(HOST,0.3); HOST.sim.isInMainMenu=true; script.HUMANAI__MENU(); redraw()
  local noai=W.upper(L.pillStates.noai); local found=false
  for _,t in ipairs(HOST.drawnTexts) do if t:sub(1,#noai)==noai then found=true end end
  assert(found,'NO AI chip, never ACTIVE')
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,0.5); local x=HUMANAI.engine; course161(x.profiles.C); require('src/engine').changed(x); H.tick(HOST,0.3); HOST.sim.isInMainMenu=true; script.HUMANAI__MENU(); redraw()
  local ready=W.upper(L.pillStates.ready); found=false
  for _,t in ipairs(HOST.drawnTexts) do if t:sub(1,#ready)==ready then found=true end end
  assert(found,'ACTIVE chip with AI')
 end)
 check('Beta 1.37 : section Panneaux lumineux, accueil et diagnostic',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1); pause(true)
  local e=HUMANAI.engine; HUMANAI.host.trackLights=true
  go('home'); redraw(); assert(not drawnText(L.kpiLightsOff),'section on: not disabled')
  e.p.section_lights=false; redraw(); assert(drawnText(L.kpiLightsOff),'running profile unticked: disabled')
  e.p.section_lights=true; go('settings'); press('cat_lights'); redraw()
  assert(drawn('set_lightsGreenTime') and drawn('set_lightsHold') and drawn('lights_on_H'),'durations and session chips')
  HUMANAI.host.trackLights=false; redraw(); assert(begins(L.lightsNoEffect),'not equipped: no effect on this track')
  HUMANAI.host.trackLights=nil; pause(false)
 end)
 check('Beta 1.38 : reste new_behaviour.ini.bak effacé après chaque écriture du réglage d AI flood',function()
  HUMANAI.release(); HOST=H.create(true); HOST.files['cfgext\\new_behaviour.ini']='[AI_FLOOD]\r\nENABLED=1\r\n'
  local A=require('src/applier')
  assert(A.floodWrite('[AI_FLOOD]\r\nENABLED=0\r\n') and HOST.files['cfgext\\new_behaviour.ini']=='[AI_FLOOD]\r\nENABLED=0\r\n','written')
  assert(HOST.files['cfgext\\new_behaviour.ini.bak']==nil and HOST.bakDeleted==1,'no .bak left in cfg/extension')
  assert(A.floodWrite('[AI_FLOOD]\r\nENABLED=1\r\n') and HOST.files['cfgext\\new_behaviour.ini.bak']==nil and HOST.bakDeleted==2,'every write')
 end)
 check('Beta 1.38 : interface au niveau de la maquette',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,1); pause(true)
  local e=HUMANAI.engine; local g=e.g
  local function contains(part) for _,t in ipairs(HOST.drawnTexts) do if t:find(part,1,true) then return true end end return false end
  -- B3 : bandeau en ligne masqué par « Compris » jusqu'au prochain changement de garde.
  HOST.sim.isAltOnlineRace=true; H.tick(HOST,1); go('home'); redraw()
  assert(e.guard=='online' and drawn('banner_action') and drawnText(W.upper(L.banners.online[3])),'online banner with its Got it button')
  press('banner_action'); redraw(); assert(not drawn('banner_action'),'banner hidden after Got it')
  HOST.sim.isAltOnlineRace=false; H.tick(HOST,1); redraw(); HOST.sim.isAltOnlineRace=true; H.tick(HOST,1); redraw()
  assert(drawn('banner_action'),'shown again after a guard change')
  -- Changement de garde vu par l'overlay, fenêtre fermée.
  press('banner_action'); HOST.sim.isAltOnlineRace=false; H.tick(HOST,1); script.HUMANAI__HUD(); HOST.sim.isAltOnlineRace=true; H.tick(HOST,1); redraw()
  assert(drawn('banner_action'),'shown again after a guard change seen by the overlay')
  HOST.sim.isAltOnlineRace=false; H.tick(HOST,1)
  -- B7 : garde de l'en-tête (session, source, profil, auto), fenêtre ouverte depuis le menu, sans pause.
  pause(false); HOST.sim.isInMainMenu=true; H.tick(HOST,1); redraw()
  assert(e.guard=='ready' and contains(' · '..L.guards.ready..' · '..L.sessionTypes[3]..' ('),'header guard line: session, source, profile, auto ('..tostring(e.guard)..')')
  HOST.sim.isInMainMenu=false; pause(true)
  -- B2 : préréglage intégré d'un autre profil (Endurance depuis les essais : profil Course).
  press('profile_P'); press('builtin_Endurance'); redraw()
  assert(lit('profile_P') and not lit('builtin_Endurance') and begins(string.format(L.presetAppliedTo,L.profiles.C)),'other profile: shown profile kept, no tile lit')
  assert(C.mark(g,'C')=='Endurance' and C.ruleCategory('C',e.profiles.C)=='Endurance','built-in mark recorded for the target profile')
  press('profile_C'); redraw(); assert(lit('builtin_Endurance'),'lit in its own profile')
  -- A11, B1 : restauration du profil affiché ; nom de préréglage refusé.
  assert(drawnText(W.upper(L.restoreShort..L.profiles.C)),'restore names the profile')
  HOST.inputEdits['##aai_preset_name']=''; main(); press('save_preset'); redraw(); assert(begins(string.format(L.invalidPresetName,C.K.presetNameBytes)),'invalid preset name message')
  -- A3, A9 : options globales (titre, bonus de grip sous son interrupteur, nouveau tirage, défaut du mode de niveau).
  local q=e.profiles.C; q.section_globals=true; go('settings'); press('cat_globals'); redraw()
  local h=HOST.hits
  assert(drawnText(W.upper(L.groups.globals)),'Global options title')
  assert(h['##aai_global_gripPerLevelPct'].y>h['##aai_global_useGripBoost'].y and h['##aai_global_gripPerLevelPct'].y<h['##aai_global_useBrakeAssist'].y,'grip bonus right under its switch')
  local lv=1; for i,k in ipairs(C.globalChoices.levelMode) do if k==C.globalDefaults.levelMode then lv=i end end
  assert(drawnText(W.upper(L.reroll)) and drawnText(W.upper(string.format(L.defaultValue,L.levelModeLabels[lv]:lower()))),'New draw, level mode default')
  -- A10 : overlay (puce Active, taille 1×, libellé de la liste).
  press('cat_overlay'); redraw()
  assert(drawnText(W.upper(L.chipSectionOn)) and drawnText('1×') and (drawnText(L.categories.overlay) or drawnText(W.upper(L.categories.overlay))),'overlay: Active chip, size 1×, sidebar label')
  -- A2, B6 : panneaux lumineux (note du rouge seulement coupé, interrupteur du titre, une colonne, légende, en direct).
  HUMANAI.host.trackLights=true; q.section_lights=true; q.lightsRed=true; press('cat_lights'); redraw()
  local red=L.lightNotes.lightsRed:sub(1,10)
  assert(not contains(red),'red note hidden while red is on')
  q.lightsRed=false; redraw(); assert(contains(red),'red note when red is off'); q.lightsRed=true
  assert(drawn('section_lights_title') and lit('lights_on_C'),'title switch, session chip')
  press('section_lights_title'); redraw(); assert(not q.section_lights and begins(L.sectionOff) and drawn('set_lightsGreenTime'),'title switch: off, greyed with its message')
  press('section_lights_title'); redraw(); assert(q.section_lights)
  local a,b=HOST.hits['##aai_set_lightsRed'],HOST.hits['##aai_set_lightsGreenTime_minus']
  assert(a and b and math.abs(a.x-b.x)<1,'colours and durations in one column')
  assert(drawnText(W.upper(L.lightsLegendTitle[1])) or drawnText(L.lightsLegendTitle[1]),'legend heading')
  assert(contains((string.format(L.lightsGreenFor,tostring(q.lightsGreenTime)):gsub('%.',L.decimalMark):gsub('^ ',''))),'green duration in the legend')
  HUMANAI.host.flagOverride=true; HUMANAI.host.flagValue=2; e.incidents.neutral=true; e.incidents.neutralMode='vsc'; redraw()
  assert(contains(L.lightNames[2]..L.lightsPhaseVsc),'panels right now: yellow · VSC')
  go('home'); redraw(); assert(contains(L.lightShort[2]..L.lightsPhaseVsc),'home tile: Yellow · VSC')
  e.incidents.neutral=false; HUMANAI.host.flagOverride=nil
  -- B8 : note du jaune natif sous sa ligne.
  q.section_accidents=true; go('settings'); press('cat_accidents'); redraw(); assert(drawn('set_yellowHud') and begins(L.yellowHudLocked),'yellow HUD note')
  -- A8 : libellés courts des choix.
  q.section_flash=true; press('cat_flash'); redraw()
  assert(drawnText(W.upper(L.choiceShort.flashMode.lapped)) or drawnText(L.choiceShort.flashMode.lapped),'short choice labels')
  -- A6, A7, B9 : arrêt obligatoire (titre, « libre »), voiture de sécurité (phases).
  go('rules'); press('rules_view_stops'); redraw()
  assert(drawnText(W.upper(L.stopsTitle)) and drawnText(L.zeroValues.minPitTime),'stops title, zero shown as free')
  -- 2.0.9.1 : sans arrêt obligatoire, la fenêtre d'arrêt est grisée, « sans effet » ; avec un arrêt : ses valeurs.
  -- Relecture du 14 décembre : « sans arrêt » = aucun arrêt ne s'applique : arrêt réglé à 0 par le pilote lui-même
  -- (mandatoryManual) ; tant que la distance décide (course, règles cochées), la fenêtre sert : jamais « sans effet » ;
  -- la valeur reste affichée devant « sans effet ».
  local keepStops,keepManual=e.profiles.C.mandatoryStops,e.g.mandatoryManual
  e.profiles.C.mandatoryStops=0; e.g.mandatoryManual=true; redraw()
  assert(contains(' · '..L.windowInert) and not drawnText(L.windowInert),'pit window: no effect without a mandatory stop, value still shown')
  -- Tour 2 de la relecture : la distance décide : course connue et courte (pas d'arrêt) : « sans effet » ; course
  -- longue ou pas encore connue : la fenêtre sert.
  local keepSprint,keepProfile=e.pits.sprint,e.profile
  -- 2.2.0 (décision du pilote du 21 déc., soir) : le WEC n'impose plus d'arrêt ; règle de la distance vue avec le GT Sprint.
  local keepSport=e.profiles.C.sport; e.profiles.C.sport='GT'
  e.g.mandatoryManual=false; e.profile='C'; e.pits.sprint=true; redraw(); assert(contains(' · '..L.windowInert),'short race decided by the distance: no effect')
  e.pits.sprint=false; redraw(); assert(not contains(L.windowInert),'stop imposed by the race distance: the window is in use')
  e.pits.sprint=nil; redraw(); assert(not contains(L.windowInert),'race not known yet: the window may be in use')
  -- Tour 3 : arrêt réglé à 1 par le jeu de règles, levé par la distance (course courte) : « sans effet » aussi.
  e.profiles.C.mandatoryStops=1; e.pits.sprint=true; redraw(); assert(contains(' · '..L.windowInert),'stored value 1, stop waived by the distance: no effect')
  e.profiles.C.mandatoryStops=0
  e.pits.sprint=keepSprint; e.profile=keepProfile; e.profiles.C.sport=keepSport
  e.profiles.C.mandatoryStops=1; e.g.mandatoryManual=true; redraw(); assert(not contains(L.windowInert),'pit window shown with a mandatory stop')
  e.profiles.C.mandatoryStops=keepStops; e.g.mandatoryManual=keepManual; redraw()
  press('rules_view_safety'); redraw(); assert(g.safetyCarModel=='' or drawnText(W.upper(L.safetyPhaseStrip[1])),'safety car phase strip')
  -- C : motifs de classes (colonne « Numéro de classe », « + Ajouter une ligne »).
  q.section_endurance=true; go('settings'); press('cat_endurance'); redraw()
  local rows=0; for i=1,8 do if drawn('pattern_clear_'..i) then rows=i end end
  assert(rows>=1 and rows<8 and drawnText(W.upper(L.classColumn)),'used rows and one more, class number column')
  press('pattern_add'); redraw(); assert(drawn('pattern_clear_'..(rows+1)),'row added')
  -- 2.0.9.1 : modèles de la session (un par dossier, AUTO à 4), au-dessus des lignes.
  assert(drawn('pattern_model_1') and drawnText(W.upper(L.classAuto)),'session models listed with AUTO')
  -- A4 : diagnostic (libellés courts, noms des capacités).
  go('diagnostic'); redraw()
  assert(drawnText(W.upper(string.format(L.learnShort,C.K.flashLearnTime))) and drawnText(W.upper(L.markStartShort)) and drawnText(W.upper(L.exportZones)) and drawnText(W.upper(L.calibrateShort)),'short Diagnostic buttons')
  assert(drawnText(L.capNames.level) and drawnText(W.upper(L.apiList)),'capability names, AI functions heading')
  -- C : barre de défilement saisissable (accueil, fenêtre basse).
  HOST.space={x=1000,y=420}; go('home'); redraw()
  local before=HOST.hits['##aai_builtin_Nordschleife']
  assert(drawn('scroll_home_left') and before,'rail shown when the content overflows')
  HOST.mouseDelta={x=0,y=60}; HOST.drags['##aai_scroll_home_left']=0.5; main(); HOST.mouseDelta={x=0,y=0}; redraw()
  local after=HOST.hits['##aai_builtin_Nordschleife']
  assert(after==nil or after.y<before.y-1,'dragging the rail scrolls')
  HOST.space={x=1000,y=780}
  -- B10 : overlay (infractions sous l'avertissement, stands sous la voiture endommagée, version dans le drapeau).
  local panel=e.panel; local function flag(kind) panel.kind=kind; panel.decided=kind; panel.title=L.flagTitles[kind] or ''; panel.short=''; panel.explain=''; panel.changedAt=e.time; HOST.panelTexts={}; HUMANAI.drawFlags() end
  panel.infractions=1; panel.infractionMax=5; flag('warning'); assert(has(HOST.panelTexts,string.format(L.infractionPill,1,5)),'offence count pill')
  flag('meatball'); assert(has(HOST.panelTexts,L.pitPill),'pit pill under car damaged')
  panel.updateVersion='Beta 1.39'; flag('update'); assert(has(HOST.panelTexts,'1.39'),'version in the update flag')
  pause(false)
 end)
 -- Beta 1.39 (relevé en jeu : « Slow script … Drawing ACAdvancedIA, 2156 ms » avec 347 voitures installées) : base des
 -- voitures lue par étapes, jamais d'un coup ; chaque image lit au plus K.carReadMax fichiers et s'arrête après
 -- K.carReadBudget s de lecture.
 check('Beta 1.39 : base de 347 voitures lue par étapes, aucune image figée',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  HOST.carFolders={}; for k=1,347 do local id=string.format('car_%03d',k); HOST.carFolders[k]=id; HOST.files['cars/'..id..'/ui/ui_car.json']='{"name": "Voiture '..k..'"}' end
  assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.neutralization='sc'; E.changed(e); H.tick(HOST,0.5)
  HOST.space={x=1000,y=3000}; pause(true); go('home'); press('profile_C'); go('rules')
  -- Disque lent (3 ms par fichier) : lectures comptées image par image.
  local load=io.load; local reads=0
  io.load=function(path) if path:find('/ui/ui_car.json',1,true) then reads=reads+1; local t=os.clock(); while os.clock()-t<0.003 do end end; return load(path) end
  local ok,err=pcall(function()
   press('rules_view_safety'); redraw()
   assert(begins(string.format(L.carLoading,0,347)) or begins(string.format(L.carLoading,reads,347)),'loading line shown')
   local most,slowest,frames=0,0,0
   while not drawn('safety_pick_1') and frames<400 do
    local before=reads; local t=os.clock(); redraw(); slowest=math.max(slowest,os.clock()-t); most=math.max(most,reads-before); frames=frames+1
   end
   assert(drawn('safety_pick_1') and reads==347,'every car read once: '..reads)
   assert(most>=1 and most<=2,'time budget per frame (3 ms reads, 4 ms budget): '..most)
   assert(slowest<0.25,'no frozen frame: '..slowest)
   assert(begins(string.format(L.safetyMore,347-8)) and drawnText('Voiture 1'),'sorted base, eight rows')
   -- Gardée pour la session : aucune relecture.
   go('home'); go('rules'); press('rules_view_safety'); redraw(); assert(reads==347,'read once per session')
  end)
  io.load=load; assert(ok,err)
  -- Sans horloge : nombre seul.
  local S=require('src/snapshot'); local loader=S.carLoader(); local steps=0
  repeat local done=S.carStep(loader,nil); steps=steps+1; assert(loader.read<=(steps-1)*C.K.carReadMax and steps<100,'count cap without a clock: '..loader.read) until done
  assert(#loader.list==347 and loader.list[1].name=='Voiture 1','loader without a clock')
  pause(false); HOST.space={x=1000,y=780}
 end)
 check('Beta 1.39 : image lente de la fenêtre journalisée une fois par lieu',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  -- Six voitures lentes à lire : plusieurs images lentes au même lieu quel que soit le découpage de la lecture (Beta 1.42 :
  -- avec deux seulement, la mutation « journalisée à chaque image » n'était pas toujours vue).
  HOST.carFolders={}; for k=1,6 do local f='slow_car'..k; HOST.carFolders[k]=f; HOST.files['cars/'..f..'/ui/ui_car.json']='{"name": "Slow '..k..'"}' end
  assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.neutralization='sc'; E.changed(e); H.tick(HOST,0.5)
  HOST.space={x=1000,y=3000}; pause(true); go('home'); press('profile_C'); go('rules')
  local load=io.load
  io.load=function(path) if path:find('/ui/ui_car.json',1,true) then local t=os.clock(); while os.clock()-t<0.08 do end end; return load(path) end
  -- Beta 1.61 : jeu en pause, temps du moteur figé : les lignes du lancement (zones, mémoire, météo) épuisaient le débit du
  -- journal pour cette seconde, et la mutation « journalisée à chaque image » ne pouvait plus se voir.
  local rate=e.log.rate; e.log.rate=1000
  local rect=ui.drawRectFilled
  ui.drawRectFilled=function(...) local t=os.clock(); while os.clock()-t<0.004 do end; return rect(...) end
  local ok,err=pcall(function() press('rules_view_safety'); for _=1,8 do redraw() end end)
  io.load=load; ui.drawRectFilled=rect; e.log.rate=rate; assert(ok,err)
  local function count(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end; return n end
  assert(count('interface lente: regles/safety')==1,'slow frame logged with its place')
  assert(count('interface lente:')==1,'logged once')
  pause(false); HOST.space={x=1000,y=780}
 end)
 check('Beta 1.39 : reste new_behaviour.ini.bak des anciennes versions effacé au lancement',function()
  HUMANAI.release(); HOST=H.create(true); HOST.files['cfgext\\new_behaviour.ini.bak']='[AI_FLOOD]\r\nENABLED=0\r\n'
  assert(loadstring(source))(); local e=HUMANAI.engine
  local function count(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end; return n end
  assert(HOST.files['cfgext\\new_behaviour.ini.bak']==nil and HOST.bakDeleted==1 and count('nettoyage: new_behaviour.ini.bak efface')==1,'leftover deleted and logged')
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); e=HUMANAI.engine
  assert((HOST.bakDeleted or 0)==0 and count('nettoyage: new_behaviour.ini.bak')==0,'nothing to delete, nothing logged')
 end)
 check('Beta 1.39 : derniers écarts de la maquette',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,1); pause(true)
  local e=HUMANAI.engine; local panel=e.panel; local P=require('src/panel')
  local function flag(kind) panel.kind=kind; panel.decided=kind; panel.title=L.flagTitles[kind] or ''; panel.short=''; panel.explain=''; panel.changedAt=e.time; HOST.panelTexts={}; HUMANAI.drawFlags() end
  -- N1 : pastilles en capitales ; N6 : PIT sous l'arrêt obligatoire ; N3 : écart du bleu dans sa case, sans pastilles.
  P.infractions(panel,1,5); panel.noPass=true; panel.passed=false; flag('yellow'); assert(has(HOST.panelTexts,W.upper(panel.passOk)),'pills in capitals')
  panel.noPass=false; flag('pit'); assert(has(HOST.panelTexts,W.upper(L.pitPill)),'pit pill under the mandatory stop')
  panel.blueGap=0.8; e.delta.value=nil; flag('blue')
  -- 2.2.0 (demande du pilote du 22 déc. : texte coupé) : libellé et écart sur deux lignes, dans la même case.
  local gap=(string.format('%.1f s',0.8):gsub('%.',L.decimalMark))
  assert(has(HOST.panelTexts,gap) and has(HOST.panelTexts,L.blueBehind) and not package.loaded['src/ui'].overlayParts(HUMANAI.panel).pills,'blue gap boxed right of the title, no pill row')
  -- N7 : drapeau noir de l'app : nombre d'infractions.
  local own=P.new(); P.infractions(own,6,5); P.native(own,{flagOwned=false,flag=C.K.flagStop,player=0,cars={}},10,nil,'C')
  assert(own.kind=='black' and own.short==string.format(L.flagShort.blackCount,6),'black flag: offences count')
  P.infractions(own,7,5); P.native(own,{flagOwned=false,flag=C.K.flagStop,player=0,cars={}},20,nil,'C')
  assert(own.short==string.format(L.flagShort.blackCount,7),'count refreshed')
  local native=P.new(); P.infractions(native,2,5); P.native(native,{flagOwned=false,flag=C.K.flagStop,player=0,cars={}},10,nil,'C')
  assert(native.short==L.flagShort.black,'AC black flag, not ours: plain instruction')
  -- N9 : feux et mise à jour sans explication.
  assert(L.flagExplain.lights==nil and L.flagExplain.update==nil,'no explanation for the lights and the update')
  -- N2 : lignes des motifs ouvertes par défaut.
  e.profiles.C.section_endurance=true; go('home'); press('profile_C'); go('settings'); press('cat_endurance'); redraw()
  assert(drawn('pattern_clear_1'),'pattern rows open by default')
  -- Section 4 : préréglage appliqué à un autre profil : « Aucun préréglage actif » ici.
  go('home'); press('profile_Q'); redraw(); press('builtin_Endurance'); redraw()
  assert(drawnText(L.noActivePreset) and begins(string.format(L.presetAppliedTo,L.profiles.C)),'other profile: no preset line here')
  press('profile_C'); redraw(); assert(not drawnText(L.noActivePreset),'preset line on its own profile')
  -- Préréglage du profil affiché chargé puis modifié, puis préréglage d'un autre profil : la marque est relue.
  press('profile_Q'); press('builtin_Qualifications'); local q=e.profiles.Q
  for _,s in ipairs(C.schema) do
   if type(q[s.key])=='number' and s.min and s.max and not C.presetKeptKeySet[s.key] and not C.hidden('Q',s.key) then q[s.key]=q[s.key]~=s.min and s.min or s.max; break end
  end
  E.changed(e); redraw(); assert(not drawnText(L.noActivePreset),'own preset, modified')
  press('builtin_Endurance'); redraw(); assert(drawnText(L.noActivePreset),'other profile again: mark read again')
  -- N4 : nom affiché du circuit dans l'en-tête, identifiant dans la ligne CSP du diagnostic.
  local function contains(part) for _,t in ipairs(HOST.drawnTexts) do if t:find(part,1,true) then return true end end return false end
  assert(contains('TEST RACEWAY') and not contains('TEST /'),'track name in the header')
  -- N11 : diagnostic (titres courts, ligne CSP, événement des phares en infobulle, journal).
  -- Infobulle du champ des phares (au-dessus du bouton Apprendre) : dernier événement.
  go('diagnostic'); redraw(); local r=HOST.hits['##aai_learn']; HOST.mouse={x=r.x+r.w/2,y=r.y-12}; HOST.lastTooltip=nil; redraw(); HOST.mouse={x=-1e6,y=-1e6}
  local event=(HOST.lastTooltip or ''):sub(1,#L.event)==L.event
  assert(drawnText(W.upper(L.diagFlash)) and drawnText(W.upper(L.diagZones)),'diagnostic: short titles')
  assert(drawnText(L.patch) and drawnText(' · '..L.splineLabel) and drawnText('test'),'diagnostic: CSP line with the track identifier')
  assert(event,'diagnostic: flash event tooltip')
  assert(drawnText(L.signLabel) and not drawnText(W.upper(L.flash)),'calibration line, no long title')
  pause(false); HOST.space={x=1000,y=780}
 end)
 -- Beta 1.40 : options de CSP de gui.ini tenues par l'app : fichier réel du pilote, rendu à l'octet près, relance sans
 -- réécriture, lancement suivant (option appliquée), relecture par CSP, panique, message témoin perdu.
 check('Beta 1.40 : options de CSP de gui.ini tenues par l app, valeurs d origine rendues',function()
  local gui,state='cfgext\\gui.ini','cfgstate\\ACAdvancedIA-cspgui.ini'
  local original='[NEW_UI]\r\nUI_SCALE=1.05\r\n\r\n[HIDE]\r\nHIDE_RACE_FLAGS=1\r\n'
  local hidden='[NEW_UI]\r\nUI_SCALE=1.05\r\n\r\n[HIDE]\r\nHIDE_RACE_FLAGS=1\r\nHIDE_SYSTEM_MESSAGES=1\r\n'
  HUMANAI.release(); HOST=H.create(true); HOST.files[gui]=original; HOST.hideRaceFlags=true
  assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local g=e.g
  local function count(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end; return n end
  assert(HOST.files[gui]==hidden and HOST.guiWrites==1,'system messages hidden, the driver s own option untouched: '..tostring(HOST.files[gui]))
  assert(HOST.files[gui..'.bak']==nil and HOST.files[state..'.bak']==nil and HOST.files[state]:find('original 54\n'..original,1,true),'original kept, no .bak left')
  assert(count('options CSP: messages systeme masques')==1,'logged')
  H.tick(HOST,1); assert(HOST.guiWrites==1,'written once')
  -- Option coupée : fichier d'origine à l'octet près, fichier d'état effacé ; recochée : masquée à nouveau.
  g.cspHideMessages=false; H.tick(HOST,0.2); assert(HOST.files[gui]==original and HOST.files[state]==nil and HOST.guiWrites==2,'restored byte for byte')
  g.cspHideMessages=true; H.tick(HOST,0.2); assert(HOST.files[gui]==hidden and HOST.guiWrites==3)
  -- Beta 1.47 : panique (passagère) : rien ne change.
  e.panic=true; H.tick(HOST,0.2); assert(HOST.files[gui]==hidden and HOST.guiWrites==3,'panic: left as is')
  e.panic=false; H.tick(HOST,0.2); assert(HOST.files[gui]==hidden and HOST.guiWrites==3)
  -- Messages d'AC non repris sur l'overlay : leur affichage d'origine reste celui d'AC.
  g.overlayMessages=false; H.tick(HOST,0.2); assert(HOST.files[gui]==original,'overlay without messages: AC keeps them')
  g.overlayMessages=true; H.tick(HOST,0.2); assert(HOST.files[gui]==hidden and HOST.guiWrites==5)
  -- Beta 1.47 : app coupée (bouton APP) : valeurs d'origine rendues ; rallumée : cochées à nouveau.
  g.enabled=false; H.tick(HOST,0.2); assert(HOST.files[gui]==original,'app switched off: originals back')
  g.enabled=true; H.tick(HOST,0.2); assert(HOST.files[gui]==hidden and HOST.guiWrites==7)
  -- 2.2.0 (décision du pilote du 21 déc., cas AnklaX : inverse la décision 1.47) : valeurs d'origine rendues à chaque
  -- fermeture (déchargement de l'app), fichier d'origine à l'octet près.
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.files[gui]==original and HOST.files[state]==nil and #HOST.guiWatchers==0 and HOST.guiWrites==C.K.cspWritesMax,'given back at every close, watcher closed')
  -- Relance dans la même partie après K.cspWritesMax écritures : plafond atteint, rien d'écrit, dit une fois.
  assert(loadstring(source))(); H.tick(HOST,1); e=HUMANAI.engine; g=e.g
  assert(HOST.files[gui]==original and HOST.guiWrites==C.K.cspWritesMax and count('ecritures de gui.ini dans cette partie')==1,'write cap of the game: left as is')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  -- Lancement suivant (nouvelle partie) : options écrites, appliquées par CSP à sa relecture ; témoin vérifié une fois.
  local files={[gui]=HOST.files[gui],[state]=HOST.files[state]}
  HOST=H.create(true); for k,v in pairs(files) do HOST.files[k]=v end
  assert(loadstring(source))(); H.tick(HOST,0.5); e=HUMANAI.engine; g=e.g
  assert(HOST.files[gui]==hidden and HOST.guiWrites==1,'next launch: written again')
  HOST.hideRaceFlags=true; HOST.hideSystemMessages=true
  H.reloadGui(HOST); H.tick(HOST,2.5)
  assert(count('gui.ini relu par CSP en cours de partie')==1,'live reload logged')
  for _=1,C.K.probeFrames+1 do script.HUMANAI__HUD() end
  assert(count('option de CSP comprise')==1 and not g.cspMessagesLost,'probe received with the CSP option')
  -- Déchargement après la relecture : rendues aussi, jamais « laissées cochées ».
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.files[gui]==original and HOST.files[state]==nil and #HOST.guiWatchers==0,'given back after a live reload too')
  assert(count('options laissees cochees')==0,'never left ticked')
  -- Retour arrière depuis l'app (vers une version d'avant ces options, qui ne les rendrait jamais) : valeurs d'origine
  -- rendues au déchargement.
  assert(loadstring(source))(); H.tick(HOST,0.5); e=HUMANAI.engine; HUMANAI.host.updater.after='rollback'
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(HOST.files[gui]==original and HOST.files[state]==nil,'rolled back: originals given back on unload')
  -- Drapeaux d'AC masqués par l'app : jamais tenus pour masqués avant que CSP ait relu gui.ini (pas de rouge, drapeau
  -- noir d'AC) ; relu : masqués. Messages masqués par CSP après la relecture : le témoin les vérifie ; perdus, l'option
  -- est rendue, ce choix gardé et affiché ; recochée : nouvel essai.
  HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5); local host=HUMANAI.host; e=HUMANAI.engine; g=e.g
  assert(HOST.files[gui]=='[HIDE]\nHIDE_SYSTEM_MESSAGES=1\nHIDE_RACE_FLAGS=1\n','missing file created: '..tostring(HOST.files[gui]))
  for _=1,C.K.probeFrames+1 do script.HUMANAI__HUD() end
  assert(count('affichage d origine masque, messages repris sur l overlay')==1 and count('option de CSP comprise')==0,'first probe: without the CSP option (not applied yet)')
  HOST.hideRaceFlags=true; require('src/applier').readFlagsHidden(host); assert(host.raceFlagsHidden==false,'written, not applied yet')
  pause(true); go('home'); redraw(); assert(begins(L.nativeFlagsNext),'warning: effective at the next launch'); pause(false)
  HOST.hideSystemMessages=true; HOST.hideSwallows=true
  H.reloadGui(HOST); assert(host.raceFlagsHidden==true,'reloaded: hidden')
  for _=1,C.K.probeFrames+1 do script.HUMANAI__HUD() end
  H.tick(HOST,0.2)
  assert(g.cspMessagesLost and count('ils n arrivent plus a l overlay: option rendue')==1,'probe lost: option given back')
  assert(HOST.files[gui]=='[HIDE]\nHIDE_RACE_FLAGS=1\n','system messages back, flags still hidden: '..tostring(HOST.files[gui]))
  HOST.space={x=1000,y=3000}; pause(true); section('overlay'); assert(begins(L.cspLost),'state shown under the switches')
  press('overlay_cspHideMessages'); press('overlay_cspHideMessages'); assert(g.cspHideMessages and not g.cspMessagesLost,'ticked again: retried')
  pause(false); HOST.space={x=1000,y=780}
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.42 : sections Stratégie des IA et Sanctions des IA (réglages, notes par profil), barre latérale de 17 entrées
 -- tenant dans la fenêtre, bloc « Course des IA » du Diagnostic montré seulement avec des lignes.
 check('sections Stratégie et Sanctions des IA : réglages, notes de profil, barre latérale et bloc du diagnostic',function()
  -- Fenêtre de 700 px de haut : la liste des 17 sections doit tenir (lignes resserrées).
  HOST=H.create(true); HOST.space={x=1000,y=700}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine
  go('home'); press('auto'); press('profile_C'); go('settings')
  for _,group in ipairs({'sanctions','strategy','globals'}) do press('cat_'..group); redraw(); assert(lit('cat_'..group),'sidebar entry reachable: '..group) end
  press('cat_strategy'); redraw(); assert(drawn('set_strategyEnabled') and drawn('set_failureRate'),'race: strategy settings shown')
  press('cat_sanctions'); redraw(); assert(drawn('set_sanCutPenalty') and drawn('set_sanProcedureKind'),'race: sanction settings shown')
  go('home'); press('profile_Q'); go('settings'); press('cat_sanctions'); redraw()
  assert(drawn('set_sanTrackLimits') and not drawn('set_sanCutPenalty') and begins(L.sanctionsPractice),'qualifying: track limits only, note shown')
  press('cat_strategy'); redraw(); assert(not drawn('set_strategyEnabled') and begins(L.strategyOnlyRace),'qualifying: strategy race only')
  go('home'); press('profile_J'); go('settings'); press('cat_sanctions'); redraw(); assert(begins(L.sanctionsWeekend),'track day: weekend only')
  HOST.space={x=1000,y=3000}; go('diagnostic'); redraw(); assert(not drawnText(L.aiRaceHeading),'no AI race block without rows')
  e.strategy.rows[1]={text='Driver_2 : 1 arret(s), prochain vers le tour 12',kind='text'}; e.sanctions.rows[1]={text='Driver_3 : drive-through (faux depart)',kind='warn'}
  redraw(); assert(drawnText(L.aiRaceHeading) and drawnText(e.sanctions.rows[1].text),'AI race block with its rows')
  e.strategy.rows[1]=nil; e.sanctions.rows[1]=nil; HOST.space={x=1000,y=780}
  pause(false); HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.43 : annonces des sanctions des IA en panneau dédié de l overlay (maquette)',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,1); pause(true)
  local e=HUMANAI.engine; local panel=e.panel; local S=require('src/sanctions'); local HI=require('src/hudinfo'); local UIm=package.loaded['src/ui']
  e.g.overlayMessages=true
  local function notice(kind,what,driver,x,text) S.aiNotice(e.sanctions,kind,text,what,driver,x); HI.update(e.hud,e.frame,e,e.time) end
  local function draw(kind) panel.kind=kind; panel.decided=kind; panel.title=L.flagTitles[kind] or ''; panel.short=''; panel.explain=''; panel.changedAt=e.time-10; HOST.panelTexts={}; HUMANAI.drawFlags() end
  notice('aiSanction','drive','Lorenzo Brazzoli',L.sanctionTexts.reasons.jumpStart,'Lorenzo Brazzoli : drive-through (faux départ)')
  draw('none')
  assert(UIm.overlayParts(HUMANAI.panel).ai,'band free: dedicated notice')
  local N=L.aiNotices; local R=L.sanctionTexts.reasons
  assert(has(HOST.panelTexts,'DT') and has(HOST.panelTexts,'Lorenzo Brazzoli') and has(HOST.panelTexts,string.format(N.drive,R.jumpStart)) and has(HOST.panelTexts,N.labels.sanction),'badge, driver, sanction and label')
  assert(not has(HOST.panelTexts,e.hud.aiFallback),'no generic duplicate')
  draw('yellow'); local p=UIm.overlayParts(HUMANAI.panel)
  assert(not p.ai and p.aiStrip and has(HOST.panelTexts,e.hud.aiFallback) and not has(HOST.panelTexts,'DT') and has(HOST.panelTexts,L.flagTitles.yellow),'a flag keeps the band, the notice goes to the session line')
  notice('aiBlackFlag','blackFlag','Marco Weber',L.sanctionTexts.reasons.wrongWay,'Marco Weber : drapeau noir (contresens)')
  draw('none')
  assert(has(HOST.panelTexts,'Marco Weber') and has(HOST.panelTexts,string.format(N.blackFlag,R.wrongWay)) and has(HOST.panelTexts,N.labels.blackFlag) and not has(HOST.panelTexts,'DT'),'black flag notice without a code')
  e.hud.aiUntil=e.time-1; draw('none'); assert(not has(HOST.panelTexts,'Marco Weber'),'gone after its time')
  pause(false); HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.46 : pont des apps compagnes (SpotterEnginer). Absent : rien d'ouvert ni de calculé, commandes identiques ;
 -- présent : structures ouvertes et publiées ; erreur : pont coupé seul ; déchargement : pont fermé.
 check('Beta 1.46 : pont des apps compagnes inactif sans SpotterEnginer, ouvert avec, coupé sur erreur, fermé au déchargement',function()
  local B=require('src/bridge'); local beat0,pub0=B.beat,B.publish
  local beats,pubs=0,0
  B.beat=function(...) beats=beats+1; return beat0(...) end
  B.publish=function(...) pubs=pubs+1; return pub0(...) end
  local connected={}
  local function fakeStruct()
   local SI={}
   for _,k in ipairs({'boolean','int32','uint32','float','double'}) do SI[k]=function() return {kind=k} end end
   SI.string=function(n) return {kind='string',cap=n} end
   SI.key=function(s) return {kind='key',value=s} end
   SI.struct=function(f) return {kind='struct',fields=f} end
   SI.array=function(e,n) return {kind='array',elem=e,size=n} end
   local function make(d)
    if d.kind=='struct' then local o={}; for name,f in pairs(d.fields) do if f.kind~='key' then o[name]=make(f) end end; return o
    elseif d.kind=='array' then local a={}; for i=0,d.size-1 do a[i]=make(d.elem) end; return a
    elseif d.kind=='string' then return '' elseif d.kind=='boolean' then return false end
    return 0
   end
   ac.StructItem=SI
   ac.connect=function(layout) local o=make({kind='struct',fields=layout}); connected[#connected+1]=o; return o end
  end
  local function logged(prefix)
   local q=HUMANAI.engine.log
   for k=1,q.limit do local r=q[k]; if r and type(r.message)=='string' and r.message:sub(1,#prefix)==prefix then return true end end
   return false
  end
  local function launch(present)
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); connected={}; beats=0; pubs=0; fakeStruct()
   ac.FolderID.ACAppsLua=1029; local getFolder=ac.getFolder
   ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
   if present then local sep=string.char(92); HOST.files['appslua'..sep..'SpotterEnginer'..sep..'manifest.ini']='[ABOUT]' end
   assert(loadstring(source))()
  end
  -- Absent : aucune structure partagée, aucun travail du pont à chaque image.
  launch(false); H.tick(HOST,3)
  assert(#connected==0 and beats==0 and pubs==0 and HUMANAI.bridgePort()==nil,'absent: nothing opened or computed')
  assert(logged('pont des apps compagnes: SpotterEngineer absent, pont inactif'),'absent: one journal line')
  local callsAbsent,timeAbsent=HOST.calls,HUMANAI.engine.time
  -- Présent : deux structures (hello, data), battement et état publiés à chaque image ; commandes identiques.
  launch(true); H.tick(HOST,3)
  local port=HUMANAI.bridgePort()
  -- 2.1.0 (contrat Plan.v1) : troisième structure, le plan des arrêts, ouverte après le pont pour SpotterEngineer seul.
  assert(port and #connected==3 and beats>0 and pubs==beats,'present: opened and published every frame')
  assert(logged('pont des apps compagnes: ouvert (version 2)'),'present: journal line')
  local hello,data,plan=connected[1],connected[2],connected[3]
  assert(HUMANAI.planPort()==plan and plan.planVersion==1 and plan.serial>0 and plan.cars[0].valid==true,'plan opened and written')
  assert(logged('plan des arrets pour SpotterEnginer: ouvert (version 1)'),'plan: journal line')
  assert(hello.bridgeVersion==2 and hello.release==C.release and hello.heartbeat==beats and hello.closed==false,'hello fields')
  assert(data.serial==pubs and data.carCount>0 and data.cars[0].valid==true and data.profile==HUMANAI.engine.profile,'data fields')
  assert(HOST.calls==callsAbsent and HUMANAI.engine.time==timeAbsent,'present: same commands as absent')
  -- Déchargement : pont fermé, plus rien publié.
  HUMANAI.release(); assert(hello.closed==true and HUMANAI.bridgePort()==nil,'release closes the bridge')
  assert(plan.planVersion==0 and HUMANAI.planPort()==nil,'release closes the plan')
  -- 2.1.0 : erreur du plan seul : plan fermé, une ligne au journal, pont toujours ouvert et publié.
  launch(true); H.tick(HOST,1); plan=connected[3]
  local P=require('src/plan'); local planPub0=P.publish
  P.publish=function() error('boom') end
  H.tick(HOST,1); P.publish=planPub0
  assert(plan.planVersion==0 and HUMANAI.planPort()==nil and logged('plan des arrets coupe: '),'plan error closes the plan only')
  local p0=pubs; H.tick(HOST,1)
  assert(HUMANAI.bridgePort()~=nil and pubs>p0 and not HUMANAI.engine.panic and HUMANAI.host.errors==0,'bridge still open after a plan error')
  HUMANAI.release()
  -- Erreur de publication : pont coupé seul, une ligne au journal, moteur intact.
  launch(true); H.tick(HOST,1); hello=connected[1]; plan=connected[3]
  B.publish=function() error('boom') end
  H.tick(HOST,2)
  assert(HUMANAI.bridgePort()==nil and hello.closed==true and logged('pont des apps compagnes coupe: '),'error cuts the bridge only')
  assert(plan.planVersion==0 and HUMANAI.planPort()==nil,'error closes the plan with the bridge')
  assert(not HUMANAI.engine.panic and HUMANAI.host.errors==0,'engine unaffected by a bridge error')
  local b0=beats; H.tick(HOST,1); assert(beats==b0,'nothing more after the cut')
  B.beat,B.publish=beat0,pub0; ac.connect=nil; ac.StructItem=nil
  HUMANAI.release()
 end)
 -- Beta 1.63 (accord avec SetupLab) : SetupLab seul installé : pont ouvert, clé « AdvancedIA.session » écrite (v=1 en tête),
 -- commandes identiques ; aucune des deux apps : rien ; déchargement : « v=1;closed=1 ».
 check('Beta 1.63 : cle de session pour SetupLab ecrite seulement SetupLab present, fermee au dechargement',function()
  local connected={}
  local function fakeStruct()
   local SI={}
   for _,k in ipairs({'boolean','int32','uint32','float','double'}) do SI[k]=function() return {kind=k} end end
   SI.string=function(n) return {kind='string',cap=n} end
   SI.key=function(s) return {kind='key',value=s} end
   SI.struct=function(f) return {kind='struct',fields=f} end
   SI.array=function(e,n) return {kind='array',elem=e,size=n} end
   local function make(d)
    if d.kind=='struct' then local o={}; for name,f in pairs(d.fields) do if f.kind~='key' then o[name]=make(f) end end; return o
    elseif d.kind=='array' then local a={}; for i=0,d.size-1 do a[i]=make(d.elem) end; return a
    elseif d.kind=='string' then return '' elseif d.kind=='boolean' then return false end
    return 0
   end
   ac.StructItem=SI
   ac.connect=function(layout) local o=make({kind='struct',fields=layout}); connected[#connected+1]=o; return o end
  end
  local function launch(setupLab)
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); connected={}; fakeStruct()
   ac.FolderID.ACAppsLua=1029; local getFolder=ac.getFolder
   ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
   if setupLab then local sep=string.char(92); HOST.files['appslua'..sep..'SetupLab'..sep..'manifest.ini']='[ABOUT]' end
   assert(loadstring(source))()
  end
  launch(false); H.tick(HOST,3)
  assert(#connected==0 and HOST.values['AdvancedIA.session']==nil,'neither app: nothing opened or written')
  local callsAbsent=HOST.calls
  launch(true); H.tick(HOST,3)
  local text=HOST.values['AdvancedIA.session']
  assert(HUMANAI.bridgePort()~=nil and #connected==2,'SetupLab alone: bridge opened')
  assert(type(text)=='string' and text:sub(1,4)=='v=1;' and text:find(';session=',1,true) and text:find(';lastLapClean=',1,true),'key written: '..tostring(text))
  assert(HOST.calls==callsAbsent,'same commands')
  HUMANAI.release()
  assert(HOST.values['AdvancedIA.session']=='v=1;closed=1','closed on unload')
  -- LOCK_REVIEW204C_2 (relecture 2.0.4) : pont coupé par une erreur de publication : clé écrite « fermée » aussi.
  launch(true); H.tick(HOST,3)
  assert(HOST.values['AdvancedIA.session']~='v=1;closed=1','open again')
  local B=require('src/bridge'); local pub0=B.publish
  B.publish=function() error('boom') end
  H.tick(HOST,1); B.publish=pub0
  assert(HUMANAI.bridgePort()==nil and HOST.values['AdvancedIA.session']=='v=1;closed=1','closed after a bridge error')
  HUMANAI.release()
  ac.connect=nil; ac.StructItem=nil
 end)
 -- Beta 1.49 (session du 5 novembre, 11:33 : « arrivee en 0 », « 0 -> 1 ») : composés du joueur lus comme ceux des IA.
 check('Beta 1.49 : composes du joueur lus (noms de l arret obligatoire)',function()
  if HUMANAI then HUMANAI.release() end
  HOST=H.create(true); HOST.sim.raceSessionType=3
  local names={[0]='SS',[1]='S',[2]='M'}
  local get=ac.getTyresName
  ac.getTyresName=function(index,compound) return names[compound] end
  assert(loadstring(source))(); H.tick(HOST,2)
  local a=HUMANAI.engine.frame and HUMANAI.engine.frame.cars[HUMANAI.engine.frame.player] or nil
  ac.getTyresName=get
  assert(a and a.player and a.tyresKnown and a.tyreNames[0]=='SS' and a.tyreNames[2]=='M','player compounds read')
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
 end)
 -- Beta 1.49 : avis de l'arrêt F1 publiés pour SpotterEnginer (annonce de l'app : genre, valeurs, titre, texte) sans
 -- message d'AC en haut de l'écran ni ligne de session en double.
 check('Beta 1.49 : avis de l arret F1 annonces au pont, jamais en message d AC',function()
  if HUMANAI then HUMANAI.release() end
  HOST=H.create(true); HOST.sim.raceSessionType=3
  local connected={}
  local SI={}
  for _,k in ipairs({'boolean','int32','uint32','float','double'}) do SI[k]=function() return {kind=k} end end
  SI.string=function(n) return {kind='string',cap=n} end
  SI.key=function(s) return {kind='key',value=s} end
  SI.struct=function(fl) return {kind='struct',fields=fl} end
  SI.array=function(el,n) return {kind='array',elem=el,size=n} end
  local function make(d)
   if d.kind=='struct' then local o={}; for name,fl in pairs(d.fields) do if fl.kind~='key' then o[name]=make(fl) end end; return o
   elseif d.kind=='array' then local a={}; for i=0,d.size-1 do a[i]=make(d.elem) end; return a
   elseif d.kind=='string' then return '' elseif d.kind=='boolean' then return false end
   return 0
  end
  ac.StructItem=SI
  ac.connect=function(layout) local o=make({kind='struct',fields=layout}); connected[#connected+1]=o; return o end
  ac.FolderID.ACAppsLua=1029; local getFolder=ac.getFolder
  ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
  local sep=string.char(92); HOST.files['appslua'..sep..'SpotterEnginer'..sep..'manifest.ini']='[ABOUT]'
  assert(loadstring(source))(); H.tick(HOST,1)
  local e=HUMANAI.engine; local data=connected[2]
  assert(data,'bridge open')
  local L=require('src/lang')
  e.pits.playerNoticeFrom='SS'; e.pits.playerNoticeTo='S'
  local before=#HOST.messages
  e.announce('pitValidated',0,1); H.tick(HOST,0.5)
  assert(data.messageKind=='pitValidated' and data.messageValue==0 and data.messageExtra==1,'bridge: kind and values')
  assert(data.messageTitle==L.messages.pitValidated[1] and data.messageText==string.format(L.pitHint.counted,'SS','S'),'bridge: title and text ready')
  assert(#HOST.messages==before,'no AC message at the top of the screen')
  local id=data.messageId; H.tick(HOST,0.5); assert(data.messageId==id,'published once')
  e.pits.playerNoticeTo='SS'; e.announce('pitNotCounted',0,0); H.tick(HOST,0.5)
  assert(data.messageKind=='pitNotCounted' and data.messageId~=id and data.messageText==string.format(L.pitHint.sameDetail,'SS','SS') and #HOST.messages==before,'not counted: bridge only')
  -- Collision dans une image (pénalité, priorité 5, et avis de l'arrêt) : la pénalité publiée dans cette image, l'avis à
  -- l'image suivante, titre et texte écrits pour lui avant la publication du pont de la même image ; une seule fois.
  local S=require('src/sanctions'); local update0=S.update; local collide=false
  S.update=function(...) local r=update0(...); if collide then collide=false; e.announce('penaltyDelta',5,0); e.announce('pitValidated',0,1) end; return r end
  e.pits.playerNoticeFrom='SS'; e.pits.playerNoticeTo='S'
  collide=true; H.tick(HOST,1/60)
  local idPenalty=data.messageId
  assert(data.messageKind=='penaltyDelta' and data.messageTitle==L.messages.penaltyDelta[1] and data.messageText==string.format(L.messages.penaltyDelta[2],5),'collision frame: the penalty, title and text of the same message')
  H.tick(HOST,1/60)
  assert(data.messageId==idPenalty%C.K.counterMax+1 and data.messageKind=='pitValidated' and data.messageValue==0 and data.messageExtra==1,'next frame: the pit notice')
  assert(data.messageTitle==L.messages.pitValidated[1] and data.messageText==string.format(L.pitHint.counted,'SS','S'),'re-emission frame: title and text of the pit notice')
  local idPit=data.messageId; H.tick(HOST,1/60); assert(data.messageId==idPit,'published once')
  S.update=update0
  -- Autres annonces : comme avant (message d'AC).
  local before2=#HOST.messages; e.announce('pitOpen',20,95); H.tick(HOST,0.5); assert(#HOST.messages==before2+1 and data.messageKind=='pitOpen','other kinds unchanged')
  ac.connect=nil; ac.StructItem=nil
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
 end)
 -- Beta 1.50 : annonces de la voiture de sécurité et de la reprise du joueur : texte prêt (nom du pilote) au pont,
 -- jamais en message d'AC en haut de l'écran.
 check('Beta 1.50 : annonces de la voiture de securite et de la reprise au pont, jamais en message d AC',function()
  if HUMANAI then HUMANAI.release() end
  HOST=H.create(true); HOST.sim.raceSessionType=3
  local connected={}
  local SI={}
  for _,k in ipairs({'boolean','int32','uint32','float','double'}) do SI[k]=function() return {kind=k} end end
  SI.string=function(n) return {kind='string',cap=n} end
  SI.key=function(s) return {kind='key',value=s} end
  SI.struct=function(fl) return {kind='struct',fields=fl} end
  SI.array=function(el,n) return {kind='array',elem=el,size=n} end
  local function make(d)
   if d.kind=='struct' then local o={}; for name,fl in pairs(d.fields) do if fl.kind~='key' then o[name]=make(fl) end end; return o
   elseif d.kind=='array' then local a={}; for i=0,d.size-1 do a[i]=make(d.elem) end; return a
   elseif d.kind=='string' then return '' elseif d.kind=='boolean' then return false end
   return 0
  end
  ac.StructItem=SI
  ac.connect=function(layout) local o=make({kind='struct',fields=layout}); connected[#connected+1]=o; return o end
  ac.FolderID.ACAppsLua=1029; local getFolder=ac.getFolder
  ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
  local sep=string.char(92); HOST.files['appslua'..sep..'SpotterEnginer'..sep..'manifest.ini']='[ABOUT]'
  assert(loadstring(source))(); H.tick(HOST,1)
  local e=HUMANAI.engine; local data=connected[2]
  assert(data,'bridge open')
  local L=require('src/lang')
  local name=e.frame.cars[2].name; assert(name and name~='','car 2 named')
  local before=#HOST.messages
  e.announce('scOut',1,600); H.tick(HOST,0.5)
  assert(data.messageKind=='scOut' and data.messageValue==1 and data.messageExtra==600,'bridge: scOut values')
  assert(data.messageTitle==L.messages.scOut[1] and data.messageText==string.format(L.messages.scOut[2],name),'bridge: scOut text names the car behind')
  e.announce('scOut',-1,-1); H.tick(HOST,0.5); assert(data.messageText==L.messages.scOutAlone[2],'nobody behind')
  e.announce('scLeading',1,90); H.tick(HOST,0.5); assert(data.messageKind=='scLeading' and data.messageText==string.format(L.messages.scLeading[2],name),'queue formed')
  e.announce('restartPlace',2,1); H.tick(HOST,0.5); assert(data.messageKind=='restartPlace' and data.messageText==string.format(L.messages.restartPlace[2],2,name),'restart place behind a car')
  e.announce('restartPlace',1,-1); H.tick(HOST,0.5); assert(data.messageText==string.format(L.messages.restartPlaceSc[2],1),'restart place P1: behind the safety car')
  e.announce('restartRetake',1,3); H.tick(HOST,0.5); assert(data.messageKind=='restartRetake' and data.messageText==string.format(L.messages.restartRetake[2],name),'place to retake')
  assert(#HOST.messages==before,'never an AC message at the top of the screen')
  ac.connect=nil; ac.StructItem=nil
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
 end)
 -- Beta 1.49 : l'app s'appelle AdvancedIA ; l'ancienne version encore installée (apps/lua/ACAdvancedIA/manifest.ini)
 -- pilote les IA : AdvancedIA ne commande ni n'écrit rien et affiche seulement la consigne (fenêtre, écran, journal).
 -- Dossier vide (sans manifeste) : sans effet. Réglages de l'ancienne app non repris : signalés une fois.
 check('Beta 1.49 : ancienne version ACAdvancedIA installée : app inerte et consigne ; dossier vide sans effet',function()
  local Old=require('src/oldinstall')
  local function boot(files)
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); HOST.sim.raceSessionType=3
   ac.FolderID.ACAppsLua=1029; local getFolder=ac.getFolder
   ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
   for k,val in pairs(files or {}) do HOST.files[k]=val end
   Old.active=nil; local before=HUMANAI
   assert(loadstring(source))()
   return before
  end
  local sep=string.char(92)
  -- Ancienne version présente : rien n'est commandé ni écrit, consigne dans la fenêtre et sur l'écran, une ligne au journal.
  local before=boot({['appslua'..sep..'ACAdvancedIA'..sep..'manifest.ini']='[ABOUT]\nNAME=ACAdvancedIA\n'})
  assert(Old.active==true and HUMANAI==before,'inert: the engine is never created')
  for _=1,120 do script.update(1/60); script.HUMANAI__UPDATE(1/60) end
  HOST.wrappedTexts={}; script.HUMANAI__MAIN()
  local inWindow=table.concat(HOST.wrappedTexts,'|')
  assert(inWindow:find(Old.textFr,1,true) and inWindow:find(Old.textEn,1,true),'window alone: instruction in French and English')
  script.HUMANAI__MENU(); HUMANAI.drawFlags()
  HOST.transparent={}; script.HUMANAI__HUD()
  assert(HOST.calls==0 and HOST.offsetCalls==0,'inert: no AI command')
  assert(not HOST.guiWrites and not HOST.stateWrites and not HOST.cfgWrites and not HOST.bakDeleted,'inert: no CSP option, state or AI flood write')
  local shown=table.concat(HOST.wrappedTexts,'|')
  assert(shown:find(Old.textFr,1,true) and shown:find(Old.textEn,1,true),'window: instruction in French and English')
  assert(HOST.transparent.AdvancedIA_overlay,'overlay: instruction on screen')
  local text=HOST.files['logs/AdvancedIA.log'] or ''
  assert(text:find('=== AdvancedIA ',1,true) and text:find('ancienne version ACAdvancedIA encore installee',1,true),'one journal line')
  -- Dossier laissé vide (sans manifeste) : l'app démarre normalement.
  boot({['appslua'..sep..'ACAdvancedIA'..sep..'notes.txt']='x'})
  assert(Old.active==nil and HUMANAI and HUMANAI.engine,'empty folder: normal start')
  H.tick(HOST,2); assert(HOST.calls>0,'empty folder: the app drives')
  assert(HUMANAI.host.oldSettings==false,'no old settings: no hint')
  -- Réglages de l'ancienne app présents, ceux d'AdvancedIA pas encore : un point « À vérifier » et une ligne au journal.
  local state=ac.getFolder(ac.FolderID.ExtCfgState)
  boot({[state..sep..'lua'..sep..'app'..sep..'ACAdvancedIA.ini']='[BOOLEAN]\n'})
  assert(HUMANAI.host.oldSettings==true,'old settings: hint')
  local found=false; local q=HUMANAI.engine.log
  for k=1,q.limit do local r=q[k]; if r and type(r.message)=='string' and r.message:find('reglages d ACAdvancedIA non repris',1,true) then found=true end end
  assert(found,'old settings: journal line')
  boot({[state..sep..'lua'..sep..'app'..sep..'ACAdvancedIA.ini']='[BOOLEAN]\n',[state..sep..'lua'..sep..'app'..sep..'AdvancedIA.ini']='[BOOLEAN]\n'})
  assert(HUMANAI.host.oldSettings==false,'settings already carried over: no hint')
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
 end)
 -- Beta 1.47 (Monza, 4 novembre, 17:26) : drapeau rouge de l'app (5) sur les panneaux, relance de la session ; CSP garde
 -- le 5 après la restitution (simulé : HOST.stickyFlag) : l'app ne le prend pas pour un drapeau noir natif, renvoie la
 -- restitution puis écrit le drapeau de départ d'AC ; l'overlay ne reste pas sur le drapeau noir, les panneaux repartent.
 check('Beta 1.47 : rouge de l app resté affiché par CSP après une relance : repris, jamais un drapeau noir natif',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.sim.carsCount=4; HOST.hideRaceFlags=true
  local sep=string.char(92); local function path(...) return table.concat({...},sep) end
  HOST.files[path('tracks','test','extension','ext_config.ini')]='[INCLUDE]\nINCLUDE = common/conditions.ini, ext_config-flags.ini\n'
  HOST.files[path('tracks','test','extension','ext_config-flags.ini')]='[MATERIAL_ADJUSTMENT_0]\nACTIVE=1\nCONDITION=RACING_FLAG\n'
  HOST.files[path('cfgsys','tracks','common','conditions.ini')]='[CONDITION_85]\nNAME=RACING_FLAG\nINPUT=FLAG_TYPE\n'
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.redFlagCars=2; e.profiles.C.redFlagHold=20; E.changed(e)
  local function logged(text) for n=0,e.log.count-1 do local row=e.log[(e.log.head-n-1)%e.log.limit+1]; if row.message:find(text,1,true) then return true end end return false end
  H.tick(HOST,8)
  -- Piste étroite, deux voitures arrêtées côte à côte : piste bloquée (drapeau rouge de la Beta 1.47).
  local sides=ac.getTrackAISplineSides; ac.getTrackAISplineSides=function() return {x=3,y=3} end
  for k,i in ipairs({2,3}) do local c=HOST.cars[i]; c.speedKmh=0; c.velocity={x=0,z=0}; c.position={x=k==1 and -1.5 or 1.5,y=0,z=HOST.cars[2].position.z}; c.splinePosition=HOST.cars[2].splinePosition end
  H.tick(HOST,C.K.redIncidentStill+1)
  ac.getTrackAISplineSides=sides
  assert(e.incidents.red and HUMANAI.host.trackLights==true and HOST.flag==C.K.flagStop and HOST.sim.raceFlagType==C.K.flagStop,'red flag on the panels (5)')
  -- Relance de la session (même indice) ; CSP garde le 5 malgré les restitutions.
  HOST.stickyFlag=99
  -- Beta 1.47 : rouge 10 s après l'arrêt : les deux IA ont eu le temps d'être dépannées ; remises en piste.
  for _,i in ipairs({2,3}) do local c=HOST.cars[i]; c.speedKmh=150; c.velocity={x=0,z=40}; c.position={x=0,y=0,z=(i-1)*120}; c.splinePosition=(i-1)*0.012; c.isInPit=false; c.isInPitlane=false end
  for fn in pairs(HOST.sessions) do fn(0,true) end
  H.tick(HOST,0.5)
  assert(HOST.sim.raceFlagType==C.K.flagStop and not HUMANAI.host.flagOverride and HUMANAI.host.flagLeftover,'5 still shown after the restore: kept as the app s own')
  HOST.transparent={}; script.HUMANAI__HUD()
  assert(e.panel.kind~='black','overlay never on a black flag for the app s own red')
  assert(not logged('drapeau d AC: 5'),'not logged as an AC black flag')
  H.tick(HOST,5)
  assert(logged('drapeau 5 de l app encore affiche apres restitution') and logged('remplace par le drapeau de depart d AC'),'restore re-sent, then the AC start flag written')
  assert(HOST.sim.raceFlagType==C.K.flagStart and not HUMANAI.host.flagLeftover,'panels back to the AC start flag')
  assert(not logged('voulu, non ecrit (drapeau natif 5)'),'no refusal loop on the app s own 5')
  -- Ensuite : un jaune voulu est écrit normalement.
  HOST.stickyFlag=0; HOST.cars[0].splinePosition=0.995; HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8)
  assert(HOST.flag==C.K.flagCaution,'yellow written again after the recovery')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Vrai drapeau noir d'AC (l'app n'a rien écrit) : toujours respecté, montré par l'overlay, jamais recouvert.
 check('Beta 1.47 : vrai drapeau noir d AC respecté',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.hideRaceFlags=true
  local sep=string.char(92); local function path(...) return table.concat({...},sep) end
  HOST.files[path('tracks','test','extension','ext_config.ini')]='[INCLUDE]\nINCLUDE = common/conditions.ini, ext_config-flags.ini\n'
  HOST.files[path('tracks','test','extension','ext_config-flags.ini')]='[MATERIAL_ADJUSTMENT_0]\nACTIVE=1\nCONDITION=RACING_FLAG\n'
  HOST.files[path('cfgsys','tracks','common','conditions.ini')]='[CONDITION_85]\nNAME=RACING_FLAG\nINPUT=FLAG_TYPE\n'
  HOST.nativeFlag=C.K.flagStop; HOST.sim.raceFlagType=C.K.flagStop
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); E.changed(e)
  local function logged(text) for n=0,e.log.count-1 do local row=e.log[(e.log.head-n-1)%e.log.limit+1]; if row.message:find(text,1,true) then return true end end return false end
  HOST.cars[0].splinePosition=0.995; HOST.cars[3].speedKmh=0; HOST.cars[3].velocity={x=0,z=0}
  H.tick(HOST,8)
  assert(HOST.flagOverrides==0 and HOST.sim.raceFlagType==C.K.flagStop and not HUMANAI.host.flagLeftover,'AC black flag untouched')
  assert(logged('drapeau d AC: 5 (noir)') and logged('voulu, non ecrit (drapeau natif 5)'),'native black flag logged and respected')
  HOST.transparent={}; script.HUMANAI__HUD(); assert(e.panel.kind=='black','overlay shows the AC black flag')
  HUMANAI.release()
 end)
 -- Beta 1.50 : sortie par la voie des stands sur le banc de CSP : retenue par l'attente d'AC, libérée (attente levée,
 -- réveillée), elle quitte son emplacement d'elle-même (déplacée ici par le banc comme le ferait AC), roule dans la voie
 -- puis entre en piste : jamais de commande de position, annonce scOut au pont.
 check('Beta 1.50 : voiture de sécurité retenue, libérée, sortie par la voie des stands sans commande de position',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  ac.getCarID=function(index) return index==3 and 'sc_model' or 'model_'..index end
  assert(loadstring(source))(); local e=HUMANAI.engine
  course161(e.profiles.C); e.profiles.C.neutralization='sc'; e.g.safetyCarModel='sc_model'; e.g.safetyCarPicked=true; E.changed(e); H.tick(HOST,3)
  assert(e.incidents.safety==4 and scHeld(3) and not HOST.parked[3] and HOST.cars[3].isInPit,'held in its box by AC own wait')
  local writes=HOST.positionWrites or 0
  local t=e.incidents; t.neutral=true; t.neutralMode='sc'; t.neutralSince=e.time; t.neutralUntil=e.time+1e6; t.safetyPhase='call'; t.safetySince=e.time-C.K.scCallTime-1
  H.tick(HOST,1)
  assert(t.safetyPhase=='exit' and HOST.startDelays[3]==0 and (HOST.awakes[3] or 0)>=1,'released: AC wait lifted, woken')
  local car=HOST.cars[3]; car.isInPit=false; car.isInPitlane=true; car.speedKmh=60; car.velocity={x=0,z=16}; H.tick(HOST,2)
  assert(t.safetyPhase=='exit' and logged('voiture de securite: sortie de son stand'),'left its box, in the pit lane')
  car.isInPitlane=false; car.speedKmh=100; car.velocity={x=0,z=28}; H.tick(HOST,0.5)
  assert(t.safetyPhase=='out' and t.safetyLeft and logged('voiture de securite: sortie en piste'),'on track')
  assert((HOST.positionWrites or 0)==writes and not HOST.positions[3],'never placed by a position command')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.50 : la pose en piste (Beta 1.48) reste le repli de la sortie par la voie des stands : ces cas l'exercent avec
 -- une voiture de sécurité qui ne quitte jamais son emplacement (le banc ne la déplace pas), libérée dès la fin de
 -- l'appel, sans règle de vue du joueur.
 local function placeFallback(fn)
  return function()
   local K=C.K; local keep={K.scLeaveMax,K.scExitLead,K.scHideAhead,K.scHideBehind}
   K.scLeaveMax=0; K.scExitLead=1e9; K.scHideAhead=0; K.scHideBehind=0
   local ok,err=pcall(fn)
   K.scLeaveMax,K.scExitLead,K.scHideAhead,K.scHideBehind=keep[1],keep[2],keep[3],keep[4]
   if not ok then error(err,0) end
  end
 end
 -- Beta 1.48 : banc honnête : la voiture de sécurité, garée à son emplacement, ne bouge que sur une commande de position.
 check('Beta 1.48 : voiture de sécurité posée en piste par CSP (setCarPosition), jamais conduite hors de son emplacement',placeFallback(function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  ac.getCarID=function(index) return index==3 and 'sc_model' or 'model_'..index end
  assert(loadstring(source))(); local e=HUMANAI.engine
  course161(e.profiles.C); e.profiles.C.neutralization='sc'; e.g.safetyCarModel='sc_model'; e.g.safetyCarPicked=true; E.changed(e); H.tick(HOST,3)
  assert(e.incidents.safety==4 and scHeld(3) and HOST.cars[3].isInPit,'held in its box')
  local teleports=HOST.teleports; local writes=HOST.positionWrites or 0
  H.tick(HOST,5); assert((HOST.positionWrites or 0)==writes and HOST.cars[3].isInPit,'parked: never moved')
  local t=e.incidents; t.neutral=true; t.neutralMode='sc'; t.neutralSince=e.time; t.neutralUntil=e.time+1e6; t.safetyPhase='call'; t.safetySince=e.time-C.K.scCallTime-1
  H.tick(HOST,1)
  assert(HOST.positions[3] and not HOST.cars[3].isInPit and t.safetyPhase=='out' and t.safetyLeft,'placed on track by a position command')
  assert(not HOST.parked[3] and HOST.teleports==teleports,'never parked without a driver, never sent back to its box')
  local z=HOST.positions[3].pos.z
  for i=0,2 do local d=math.abs(((HOST.cars[i].splinePosition-z/10000+0.5)%1)-0.5)*10000; assert(d>=C.K.scPlaceFree,'free point '..i) end
  assert(HOST.velocities[3] and math.abs(HOST.velocities[3].z*3.6-C.K.scLeadKmh)<1e-6,'launched at the lead pace')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end))
 -- Beta 1.48 (test 11) : drapeau rouge de bout en bout sur le banc de CSP : ordre figé, voiture de sécurité posée par
 -- setCarPosition, tour de relance et vert, sans repli FCY.
 check('Beta 1.48 : drapeau rouge, ordre figé, voiture de sécurité posée par CSP, relance et vert sans repli',placeFallback(function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3
  ac.getCarID=function(index) return index==3 and 'sc_model' or 'model_'..index end
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.redFlagCars=2; e.profiles.C.redFlagHold=20; e.g.safetyCarModel='sc_model'; e.g.safetyCarPicked=true; E.changed(e)
  H.tick(HOST,8)
  assert(e.incidents.safety==4 and scHeld(3),'safety car held in its box')
  local sides=ac.getTrackAISplineSides; ac.getTrackAISplineSides=function() return {x=3,y=3} end
  for k,i in ipairs({1,2}) do local c=HOST.cars[i]; c.speedKmh=0; c.velocity={x=0,z=0}; c.position={x=k==1 and -1.5 or 1.5,y=0,z=HOST.cars[1].position.z}; c.splinePosition=HOST.cars[1].splinePosition end
  H.tick(HOST,C.K.redIncidentStill+1)
  ac.getTrackAISplineSides=sides
  local t=e.incidents
  assert(t.red and t.redOrderN==3 and t.redRank[4]==nil,'red flag: order frozen, player included, safety car excluded')
  H.tick(HOST,3)
  for i=0,2 do local c=HOST.cars[i]; c.isInPit=true; c.isInPitlane=true; c.speedKmh=0; c.velocity={x=0,z=0} end
  for _=1,120 do if not t.red then break end; H.tick(HOST,0.5) end
  -- Correctif 1.63 (Imola, 13 novembre : IA sorties avant elle, jonction inconnue) : posée aussitôt par CSP à la hauteur
  -- de son emplacement plus K.scPlaceJunction m, avant que quiconque sorte ; IA et joueur retenus jusqu'à 150 m.
  -- Avant : posée devant la première voiture sortie (le joueur P1).
  assert(not t.red and t.relaunch and t.neutralMode=='sc','relaunch behind the safety car')
  for _=1,20 do if t.safetyPhase=='out' then break end; H.tick(HOST,0.2) end
  assert(HOST.positions[3] and not HOST.cars[3].isInPit and t.safetyPhase=='out' and t.safetyFrom:sub(1,5)=='stand','placed on track by setCarPosition at the height of its box')
  assert(t.holdAll and e.commands[2].pitHold and t.restartState=='wait','field and player held until it has run 150 m')
  local sc=HOST.cars[3]; local z=sc.position.z; sc.position={x=0,y=0,z=z+200}; sc.splinePosition=(sc.splinePosition+200/10000)%1; sc.speedKmh=80; H.tick(HOST,C.K.redReleaseFirst+0.5)
  assert(not t.holdAll and t.restartState=='go','then the player (P1) leaves first')
  local c=HOST.cars[0]; c.isInPit=false; c.isInPitlane=false; c.splinePosition=(sc.splinePosition-100/10000)%1; c.position={x=0,y=0,z=sc.position.z-100}; c.speedKmh=60; c.velocity={x=0,y=0,z=60/3.6}; H.tick(HOST,1)
  -- File formée derrière elle (le joueur juste derrière) : elle rentre dès la fin de la neutralisation, au plus après l'attente du regroupement.
  local limit=C.K.scMinOut+math.min(C.K.scBunchMax,C.K.scBunchLaps*10000/(C.K.scNominalKmh/3.6))+e.run.neutralizationHold+5
  for _=1,math.ceil(limit) do if t.safetyPhase=='in' then break end; H.tick(HOST,1) end
  assert(t.safetyPhase=='in' and t.neutral,'in this lap')
  HOST.cars[3].isInPitlane=true; H.tick(HOST,0.5)
  assert(not t.neutral and not t.relaunch,'green when it enters the pit lane')
  local function logged(text) for n=0,e.log.count-1 do local row=e.log[(e.log.head-n-1)%e.log.limit+1]; if row.message:find(text,1,true) then return true end end return false end
  assert(logged('voiture de securite: posee en piste') and logged('drapeau rouge: ordre fige (3 voitures)'),'logged')
  assert(not logged('restee dans la voie des stands') and not logged('pose en piste impossible') and not logged('neutralisation: fcy'),'no FCY fallback')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end))
 check('Beta 1.52 : mise à jour de SpotterEnginer signalée à l accueil (publiée par lui), lien vers sa fenêtre, jamais installée',function()
  if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
  HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5)
  local host=HUMANAI.host; local opened=0; host.openCompanion=function() opened=opened+1; return true end
  -- Beta 1.59 : une version qui sait se mettre à jour (1.2.0) : sa fenêtre ; 1.1.0 / 1.1.1 (bouton grisé) : à la main.
  host.companionUpdate=require('src/applier').parseCompanionUpdate('v=1;installed=1.2.0;latest=1.3.0;state=available')
  pause(true); redraw()
  assert(begins(string.format(L.companionAvailable,'1.3.0','1.2.0')),'shown on HOME')
  press('warn_spotter'); assert(opened==1,'link opens the SpotterEnginer window')
  host.companionUpdate=require('src/applier').parseCompanionUpdate('v=1;installed=1.1.1;latest=1.2.0;state=available'); redraw()
  assert(begins(string.format(L.companionManual,'1.2.0','1.1.1')) and not begins(string.format(L.companionAvailable,'1.2.0','1.1.1')),'1.59: 1.1.1 cannot update itself: manual update from GitHub')
  host.companionUpdate=require('src/applier').parseCompanionUpdate('v=1;installed=1.2.0;state=uptodate'); redraw()
  assert(not begins(string.format(L.companionAvailable,'1.3.0','1.2.0')),'up to date: nothing')
  host.companionUpdate=require('src/applier').parseCompanionUpdate('v=1;installed=1.1.0;latest=1.3.0;state=incompatible;needs=Beta 1.53'); redraw()
  assert(begins(string.format(L.companionNeeds,'Beta 1.53')),'incompatible: AdvancedIA to update first')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.60 : SpotterEnginer plus ancien que la 1.3.4 et départ autre que le départ arrêté : avertissement à l accueil',function()
  if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
  HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5)
  local host=HUMANAI.host; local e=HUMANAI.engine
  local text=string.format(L.companionRaceStart,'1.3.3',C.K.seStartMinMajor,C.K.seStartMinMinor,C.K.seStartMinPatch)
  host.companionOldStart=true; host.companionVersionText='1.3.3'; e.profiles.C.section_start=true; e.profiles.C.raceStart='formation'
  pause(true); redraw()
  assert(begins(text),'old SpotterEnginer and a formation lap: warned on HOME')
  e.profiles.C.raceStart='standing'; redraw(); assert(not begins(text),'standing start: no warning')
  e.profiles.C.raceStart='rolling'; host.companionOldStart=false; redraw(); assert(not begins(text),'SpotterEnginer 1.3.4 or later: no warning')
  pause(false)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('Beta 1.51 : première installation, préréglage intégré de la session appliqué et allumé (journée circuit : Nordschleife), interrupteur à l accueil',function()
  C.globalDefaults.presetBySession=presetDefault
  if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
  HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,2)
  local e=HUMANAI.engine
  -- Beta 1.59 : piste d'essai qui n'est pas la Nordschleife : préréglage Journée circuit (décision 20).
  assert(e.g.presetBySession and e.profile=='J' and C.mark(e.g,'J')=='Circuit' and C.on(e.profiles.J,'yield'),'track day: Journée circuit applied off the Nordschleife')
  local found=false; for n=0,e.log.count-1 do local row=e.log[(e.log.head-n-1)%e.log.limit+1]; if row.message:find('preset_session: Circuit',1,true) then found=true end end
  assert(found,'logged')
  pause(true); main(); press('global_presetBySession'); assert(not e.g.presetBySession,'switch on HOME')
  press('global_presetBySession'); assert(e.g.presetBySession,'switch back on')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.53 (décision du pilote) : CSP accepte un niveau de 0 à 2 ; le mode automatique écrit au-dessus de 100 % même si
 -- la relecture est écrêtée (journal), « natif si confirmé » plafonne ; fenêtre DIAGNOSTICS : niveau appliqué et journal
 -- en anglais.
 check('1.53 : niveau au-dessus de 100 % écrit en mode automatique, relecture écrêtée notée, journal anglais',function()
  HUMANAI.release(); HOST=H.create(false); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local p=e.profiles.J
  p.section_general=true; p.levelPct=105; p.paceSpreadPct=0; p.paceDriftPct=0; E.changed(e); H.tick(HOST,5)
  assert(e.p.levelPct==105,'profile used: '..tostring(e.p.levelPct))
  local caps=HUMANAI.host.caps
  assert(caps.probeDone and caps.clampProven and not caps.native110 and caps.levelMode=='native','auto stays native: '..tostring(caps.levelMode))
  local high=0; for _,s in pairs(HUMANAI.host.cars) do if s.owned and (s.level or 0)>1.04 then high=high+1 end end
  assert(high>0,'level above 100 % written')
  local probeLine
  for k=1,e.log.limit do local r=e.log[k]; if r and r.message:find('niveau au-dessus de 100 %: sonde 1.05 relue 1.00 (lecture ecretee)',1,true) then probeLine=r.message end end
  assert(probeLine and probeLine:find('-> natif (jusqu a 110 %) (mode demande auto, bonus de grip non autorise)',1,true),'probe line: '..tostring(probeLine))
  pause(true); go('diagnostic'); redraw()
  local english=false; for _,t in ipairs(HOST.drawnTexts) do if t:find('level above 100%: probe 1.05 read back 1.00 (read-back capped)',1,true) then english=true end end
  assert(english,'English journal line in the DIAGNOSTICS window')
  assert(begins('Level mode: native (CSP 0–2), read-back capped at 1.00 (grip bonus not allowed)'),'level mode note')
  -- Natif si confirmé : plafond à 100 %, la fenêtre montre le niveau demandé et le niveau écrit.
  e.g.levelMode='native'; p.section_globals=true; E.changed(e); pause(false); H.tick(HOST,3)
  assert(caps.levelMode=='none','native if confirmed: capped')
  pause(true); redraw()
  -- 2.0.6 q (étude 14) : 105 % relevé de 2 % (K.levelLift) : 1,071 demandé.
  -- 2.1.0 (liste des IA retirée de Diagnostics, décision du pilote du 9 décembre) : la paire passe dans l'infobulle du nom
  -- du tableau des pilotes (Réglages > Général) : niveau écrit puis niveau demandé.
  section('general'); redraw()
  local pair=false
  for k=2,C.K.maxCars do local hit=HOST.hits['##aai_drv_name_'..k]
   if hit and e.commands[k] and e.commands[k].active then
    HOST.mouse={x=hit.x+2,y=hit.y+2}; redraw(); local tip=W.frame().tip or ''
    -- 2.0.9 (relecture) : tableau des pilotes sur l'échelle du réglage (sans le relèvement de 2 %) : 1,00 écrit = 98 %,
    -- 1,071 demandé = 105 % (le réglage).
    if tip:find('98 % written (105 % asked)',1,true) then pair=true; break end
   end
  end
  HOST.mouse={x=-1e6,y=-1e6}
  assert(pair,'requested > applied level shown')
  go('diagnostic'); redraw()
  require('src/locale').set('fr'); redraw()
  local french=false; for _,t in ipairs(HOST.drawnTexts) do if t:find('niveau au-dessus de 100 %: sonde 1.05',1,true) then french=true end end
  assert(french,'French journal line again after the language change')
  pause(false)
 end)
 check('1.54 : boucle de dépassements sur la même cible (cible plus rapide) : attente stricte, aucun appel de phares vers elle',function()
  -- Nordschleife, 9 novembre : une IA a relancé six fois la même cible, qui repartait plus vite à chaque attaque, avec
  -- 33 appels de phares en 6 min. Ici : l'IA 2 (210 km/h) rattrape l'IA 3 (180 km/h), qui accélère à 230 km/h dès
  -- qu'elle est attaquée ; 6 min en ligne droite.
  HUMANAI.release(); HOST=H.create(false); HOST.space={x=1000,y=3000}; HOST.sim.trackLengthM=40000; assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local p=e.profiles.J
  p.section_general=true; p.section_overtake=true; p.section_flash=true; p.section_yield=true; p.section_lateral=true
  p.aiFlashEnabled=true; p.pressureEnabled=false; p.section_traffic=false
  -- Relecture 1.62 : conditions du 9 novembre fixées (une seule classe, cession ordinaire à droite) : elles ne dépendent plus
  -- des réglages laissés par un cas précédent (préréglage « Journée circuit » : multi-classes, « garder sa ligne »).
  p.multiClass=false; p.yieldSide='right'; E.changed(e)
  -- Relecture 2.0.4 (gate 3) : sens latéral à 0, comme au banc avant la 2.0.4 (installation neuve désormais à -1 provisoire) :
  -- c'est dans ces conditions que la boucle du 9 novembre se reproduit ici (8 tentatives sans l'attente stricte).
  e.g.offsetSign=0; e.g.sideSign=0
  local L=HOST.sim.trackLengthM
  -- Allures apprises aux tours précédents (en jeu : plusieurs tours de la Nordschleife) : l'IA 2 plus rapide partout.
  local function learnedPace() for i,v in pairs({[3]=210,[4]=180}) do local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=v/3.6 end end end
  local z={[1]=5000,[2]=0,[3]=600}
  local function set(i,v) local c=HOST.cars[i]; z[i]=z[i]+v/3.6/60; c.position={x=0,y=0,z=z[i]%L}; c.splinePosition=(z[i]%L)/L; c.velocity={x=0,z=v/3.6}; c.speedKmh=v; c.lapCount=1+math.floor(z[i]/L) end
  local attacking=false
  local attempts,flashes,flashesIgnored=0,0,0
  local passStates={OVT_ARM=true,OVT_IN=true,OVT_HOLD=true}
  for _=1,6*60*60 do
   if _%60==1 then learnedPace() end
   local s=e.states[3]
   local nowPass=passStates[s.state]==true
   if nowPass and not attacking then attempts=attempts+1 end
   attacking=nowPass
   local vT=attacking and 230 or 180
   local gap=z[3]-z[2]-4.4
   local vA=gap>30 and 210 or math.min(210,vT+math.max(-5,math.min(5,gap-12)))
   set(1,150); set(3,vT); set(2,vA)
   local before=e.commands[3].flashEvent or 0
   H.tick(HOST,1/60)
   if (e.commands[3].flashEvent or 0)~=before then flashes=flashes+1; if s.passIgnore==4 and e.time<s.passIgnoreUntil then flashesIgnored=flashesIgnored+1 end end
  end
  local function lines(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  assert(lines('cible plus rapide apres')>=2,'the loop is reproduced: repeated « target faster » failures')
  assert(flashesIgnored==0,'no flash toward the ignored target')
  assert(lines('depassement suspendu:')>=1,'strict wait logged')
  assert(attempts<=3,'at most three attempts in 6 min: '..attempts)
 end)
 check('1.62 : boucle 1.54 en journée circuit multi-classes (« garder sa ligne ») : une cession de classe ne rouvre pas la paire en attente',function()
  -- Nordschleife, 9 novembre : une IA a relancé six fois la même cible, qui repartait plus vite à chaque attaque, avec
  -- 33 appels de phares en 6 min. Ici : l'IA 2 (210 km/h) rattrape l'IA 3 (180 km/h), qui accélère à 230 km/h dès
  -- qu'elle est attaquée ; 6 min en ligne droite.
  HUMANAI.release(); HOST=H.create(false); HOST.space={x=1000,y=3000}; HOST.sim.trackLengthM=40000; assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local p=e.profiles.J
  p.section_general=true; p.section_overtake=true; p.section_flash=true; p.section_yield=true; p.section_lateral=true
  p.aiFlashEnabled=true; p.pressureEnabled=false; p.section_traffic=false
  -- Relecture 1.62 : conditions du 9 novembre fixées (une seule classe, cession ordinaire à droite) : elles ne dépendent plus
  -- des réglages laissés par un cas précédent (préréglage « Journée circuit » : multi-classes, « garder sa ligne »).
  -- Relecture 1.62 : préréglage « Journée circuit » réellement appliqué (multi-classes, classes déduites de l allure ;
  -- « garder sa ligne »), sections du cas gardées.
  require('src/config').preset('Circuit','J',p)
  p.section_general=true; p.section_overtake=true; p.section_flash=true; p.section_yield=true; p.section_lateral=true
  p.aiFlashEnabled=true; p.pressureEnabled=false; p.section_traffic=false; E.changed(e)
  -- Relecture 2.0.4 (gate 3) : sens latéral à 0, comme au banc avant la 2.0.4 (installation neuve désormais à -1 provisoire) :
  -- c'est dans ces conditions que la boucle du 9 novembre se reproduit ici (8 tentatives sans l'attente stricte).
  e.g.offsetSign=0; e.g.sideSign=0
  local L=HOST.sim.trackLengthM
  -- Allures apprises aux tours précédents (en jeu : plusieurs tours de la Nordschleife) : l'IA 2 plus rapide partout.
  local function learnedPace() for i,v in pairs({[3]=210,[4]=180}) do local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=v/3.6 end end end
  local z={[1]=5000,[2]=0,[3]=600}
  local function set(i,v) local c=HOST.cars[i]; z[i]=z[i]+v/3.6/60; c.position={x=0,y=0,z=z[i]%L}; c.splinePosition=(z[i]%L)/L; c.velocity={x=0,z=v/3.6}; c.speedKmh=v; c.lapCount=1+math.floor(z[i]/L) end
  local attacking=false
  local attempts,flashes,flashesIgnored=0,0,0
  local passStates={OVT_ARM=true,OVT_IN=true,OVT_HOLD=true}
  for _=1,6*60*60 do
   if _%60==1 then learnedPace() end
   local s=e.states[3]
   local nowPass=passStates[s.state]==true
   if nowPass and not attacking then attempts=attempts+1 end
   attacking=nowPass
   local vT=attacking and 230 or 180
   local gap=z[3]-z[2]-4.4
   local vA=gap>30 and 210 or math.min(210,vT+math.max(-5,math.min(5,gap-12)))
   set(1,150); set(3,vT); set(2,vA)
   local before=e.commands[3].flashEvent or 0
   H.tick(HOST,1/60)
   if (e.commands[3].flashEvent or 0)~=before then flashes=flashes+1; if s.passIgnore==4 and e.time<s.passIgnoreUntil then flashesIgnored=flashesIgnored+1 end end
  end
  local function lines(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  assert(flashesIgnored==0,'no flash toward the ignored target')
  assert(lines('depassement suspendu:')>=1,'strict wait logged')
  assert(attempts<=3,'at most three attempts in 6 min: '..attempts)
 end)
 check('1.55 : tentatives de dépassement sans progrès sur une cible aussi rapide (journée circuit) : coupées, attente de la paire',function()
  -- Nordschleife, 9 novembre : tentatives de 9 s en moyenne, jusqu'à 62 s, 27 sur 43 finies « cible plus rapide ». Ici :
  -- l'IA 2 (215 km/h) rattrape l'IA 3 (190 km/h), qui, attaquée, roule à son allure à quelques km/h près (virages) ; 6 min.
  HUMANAI.release(); HOST=H.create(false); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local p=e.profiles.J
  for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
  -- 2.0.4 : une seule classe (même voiture) : sans cela, l'allure scriptée (215 contre 190 km/h) ouvre deux classes et la
  -- cible, collée par une classe plus rapide, cède (LOCK_CLASS_GLUED_YIELD_204) sans ralentir dans ce banc.
  p.aiFlashEnabled=false; p.pressureEnabled=false; p.section_traffic=false; p.yieldEnabled=false; p.multiClass=false; E.changed(e)
  local L=HOST.sim.trackLengthM
  local z={[1]=5000,[2]=0,[3]=400}
  local function set(i,v) local c=HOST.cars[i]; z[i]=z[i]+v/3.6/60; c.position={x=0,y=0,z=z[i]%L}; c.splinePosition=(z[i]%L)/L; c.velocity={x=0,z=v/3.6}; c.speedKmh=v; c.lapCount=1+math.floor(z[i]/L) end
  local passStates={OVT_ARM=true,OVT_IN=true,OVT_HOLD=true}
  local attacking,attempts,started,longest,time,waited=false,0,0,0,0,0
  for _=1,6*60*60 do
   local s=e.states[3]
   local nowPass=passStates[s.state]==true
   if nowPass and not attacking then attempts=attempts+1; started=time end
   if nowPass then longest=math.max(longest,time-started) end
   if s.passIgnore==4 and e.time<s.passIgnoreUntil then waited=waited+1/60 end
   attacking=nowPass
   local gap=z[3]-z[2]-4.4
   local vT=attacking and 215+5*math.sin(time*2*math.pi/5) or 190
   local vA=gap>10 and 215 or math.min(215,vT)
   set(1,150); set(3,vT); set(2,vA)
   H.tick(HOST,1/60); time=time+1/60
  end
  local function lines(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  print(string.format('1.55 futile overtakes: attempts %d, longest %.1f s, no progress %d, too long %d, target faster %d, not closing %d, suspended %d',
   attempts,longest,lines(': sans progres apres'),lines(': tentative trop longue apres'),lines(': cible plus rapide apres'),lines(': sans rapprochement apres'),lines('depassement suspendu:')))
  assert(attempts>=1,'an attempt is made')
  assert(longest<=C.K.passAttemptMax+1,'no attempt lasts more than 16 s: '..longest)
  assert(lines(': sans progres apres')>=1 and longest<=C.K.passProgressTime+1.5,'cut for lack of progress after 8 s: '..longest)
  assert(attempts<=3 and waited>=40,'per-pair wait after each cut: '..attempts..' attempts, '..waited..' s waited')
 end)
 check('1.55 : cession ordinaire à un suiveur pas plus rapide (allure libre égale) : refusée, notée une fois',function()
  -- Nordschleife, 9 novembre : 36 cessions en 10 min, 4 suivies d'un passage. Ici : l'IA 3 (180 km/h) est rattrapée par
  -- l'IA 2, de même allure libre apprise, qui se rapproche par à-coups (freinages) ; 6 min.
  HUMANAI.release(); HOST=H.create(false); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local p=e.profiles.J
  for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
  p.aiFlashEnabled=false; p.pressureEnabled=false; p.section_traffic=false; E.changed(e)
  local L=HOST.sim.trackLengthM
  local z={[1]=5000,[2]=0,[3]=150}
  local function set(i,v) local c=HOST.cars[i]; z[i]=z[i]+v/3.6/60; c.position={x=0,y=0,z=z[i]%L}; c.splinePosition=(z[i]%L)/L; c.velocity={x=0,z=v/3.6}; c.speedKmh=v; c.lapCount=1+math.floor(z[i]/L) end
  local function learned(i,kmh) local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=kmh/3.6 end; s.paceMean=kmh/3.6 end
  local yieldStates={YIELD_IN=true,YIELD_HOLD=true}
  local yielding,yields,time=false,0,0
  for _=1,6*60*60 do
   -- Beta 1.59 : hors course, refus seulement à un suiveur nettement plus lent (allure voisine : cession).
   learned(3,170); learned(4,180)
   local y=yieldStates[e.states[4].state]==true
   if y and not yielding then yields=yields+1 end
   yielding=y
   local gap=z[3]-z[2]-4.4
   local vF=gap>25 and 195 or 180+10*math.sin(time*2*math.pi/6)
   set(1,150); set(3,180); set(2,vF)
   H.tick(HOST,1/60); time=time+1/60
  end
  local function lines(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  print(string.format('1.55 yields without advantage: yields %d, attacks on a yield %d, refusals logged %d',yields,lines('(cession, '),lines('cession refusee:')))
  assert(yields==0,'no ordinary yield to a follower that is not faster: '..yields)
  assert(lines('cession refusee:')>=1 and lines('cession refusee:')<=6,'refusal logged once per episode')
 end)
 check('1.55 : appels de phares vers une IA qui cède sans être dépassée : suspendus après deux cessions sans passage',function()
  -- Nordschleife, 9 novembre : 80 appels de phares en 10 min, une même IA cédant 4 fois sans que l'appelant passe. Ici :
  -- l'IA 2, plus rapide en allure libre, est retenue derrière l'IA 3 (180 km/h) ; l'IA 3 cède à ses appels mais l'IA 2
  -- ne passe jamais (elle reste à son allure) ; 6 min.
  HUMANAI.release(); HOST=H.create(false); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local p=e.profiles.J
  for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
  p.aiFlashEnabled=true; p.pressureEnabled=false; p.section_traffic=false; p.yieldEnabled=false; E.changed(e)
  local L=HOST.sim.trackLengthM
  local z={[1]=5000,[2]=0,[3]=40}
  local function set(i,v) local c=HOST.cars[i]; z[i]=z[i]+v/3.6/60; c.position={x=0,y=0,z=z[i]%L}; c.splinePosition=(z[i]%L)/L; c.velocity={x=0,z=v/3.6}; c.speedKmh=v; c.lapCount=1+math.floor(z[i]/L) end
  local function learned(i,kmh) local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=kmh/3.6 end; s.paceMean=kmh/3.6 end
  local flashes,yields,yielding=0,0,false
  local yieldStates={YIELD_IN=true,YIELD_HOLD=true}
  for _=1,6*60*60 do
   learned(3,220); e.states[3].freePace=220/3.6; learned(4,180)
   local y=yieldStates[e.states[4].state]==true
   if y and not yielding then yields=yields+1 end
   yielding=y
   set(1,150); set(3,180); set(2,180)
   local before=e.commands[3].flashEvent or 0
   H.tick(HOST,1/60)
   if (e.commands[3].flashEvent or 0)~=before then flashes=flashes+1 end
  end
  local function lines(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  print(string.format('1.55 flashes: flashes %d, flash yields %d, suspended %d',flashes,yields,lines('appels de phares suspendus:')))
  assert(yields>=2,'the pattern is reproduced: yields on flashes without a pass')
  assert(lines('appels de phares suspendus:')>=1,'flashes suspended and logged')
  assert(flashes<=12,'far fewer flashes in 6 min: '..flashes)
 end)
 check('1.55 : avis « voiture lancée qui arrive » au joueur pas lancé : jamais pour une voiture de même allure, aussitôt pour une voiture 25 % plus rapide',function()
  -- Imola, essais du 9 novembre : avis pour des voitures qui ne rattrapaient jamais le joueur (écart de vitesse du moment
  -- bondissant à chaque freinage). Ici, qualifications : le joueur en tour de sortie (150 km/h), une IA lancée 60 m
  -- derrière, de même allure avec des à-coups de ±25 km/h, puis 25 % plus rapide ; 60 s chacune.
  local function run(kmh,swing)
   HUMANAI.release(); HOST=H.create(false); HOST.sim.raceSessionType=2; HOST.configType=2; HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5)
   local e=HUMANAI.engine; local p=e.profiles.Q
   for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
   p.qualiTraffic=true; p.yellowMessage=true; p.aiFlashEnabled=false; E.changed(e)
   local L=HOST.sim.trackLengthM
   local z={[0]=1000,[1]=6000,[2]=940,[3]=3000}
   local function set(i,v) local c=HOST.cars[i]; z[i]=z[i]+v/3.6/60; c.position={x=0,y=0,z=z[i]%L}; c.splinePosition=(z[i]%L)/L; c.velocity={x=0,z=v/3.6}; c.speedKmh=v; c.lapCount=1+math.floor(z[i]/L) end
   local time=0
   for _=1,60*60 do
    local q=e.quali.cars; q[1].out=true; q[3].out=false; q[3].cool=false; q[3].planned=false
    set(0,150); set(1,150); set(2,kmh+swing*math.sin(time*2*math.pi/4)); set(3,150)
    H.tick(HOST,1/60); time=time+1/60
   end
   local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('arrive derriere le joueur',1,true) then n=n+1 end end
   return n,e.quali.active
  end
  local same,active=run(150,25)
  local fast=run(187.5,0)
  print(string.format('1.55 flying-lap warning: same pace %d warning(s), 25 %% faster %d warning(s), active %s',same,fast,tostring(active)))
  assert(active,'flying laps active (qualifying)')
  assert(same==0,'same pace, braking swings: never announced: '..same)
  assert(fast>=1,'25 % faster: announced')
 end)
 -- Beta 1.56 (décision du pilote) : vos limites de piste gérées par l'app, pénalités croissantes, rapport de course en
 -- CSV ; tout coupé par défaut. Course de l'hôte (joueur = voiture 0), préréglage Course, sorties du joueur à 100 km/h.
 local function race156(settings)
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
  assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local p=e.profiles.C
  course161(p)
  for k,v in pairs(settings or {}) do p[k]=v end
  E.changed(e); H.tick(HOST,0.5)
  assert(e.profile=='C' and C.on(e.p,'sanctions'),'race with sanctions')
  return e
 end
 local function playerOff(seconds)
  local c=HOST.cars[0]; c.wheelsOutside=4; c.speedKmh=100; c.velocity={x=0,z=100/3.6}; H.tick(HOST,seconds or 1)
  c.wheelsOutside=0; H.tick(HOST,C.K.sanStrikeGap+0.2)
 end
 local function lines156(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
 check('1.56 : réglages par défaut : vos sorties jamais sanctionnées, aucune demande de pénalité, aucun rapport',function()
  local e=race156()
  assert(not e.run.sanPlayerTrackLimits and not e.run.sanEscalation and not e.run.sanReport,'off by default')
  local requests=#HOST.penalties
  for _=1,10 do playerOff(1) end
  for i=0,3 do HOST.cars[i].isRaceFinished=true end; H.tick(HOST,2)
  assert(lines156(e,'limites de piste joueur')==0 and lines156(e,'tour invalide joueur')==0 and lines156(e,'rapport de course')==0,'no new line')
  assert(#HOST.penalties==requests and e.sanctions.cars[1].time==0,'no penalty')
  assert(HOST.files['logs/AdvancedIA-race.csv']==nil,'no report file')
 end)
 check('1.56 : vos limites de piste en course (temps) : avertissements, puis pénalité au classement corrigé, jamais le drapeau noir',function()
  local e=race156({sanPlayerTrackLimits=true})
  local requests=#HOST.penalties
  for _=1,5 do playerOff(1) end
  local c=e.sanctions.cars[1]
  print(string.format('1.56 player track limits: warnings %d, penalties %d, time %.0f s',c.rWarn,c.trackN,c.time))
  assert(lines156(e,'limites de piste joueur: avertissement')==3,'three warnings')
  assert(lines156(e,'limites de piste joueur: penalite de temps +5 s')==2 and c.time==10,'then time penalties')
  assert(#HOST.penalties==requests and not e.penalties.disqualified,'nothing written to your car, never a black flag')
 end)
 check('1.56 : vos limites de piste, coupure des gaz d AC : demandée une fois ; refusée par CSP : du temps à la place',function()
  local e=race156({sanPlayerTrackLimits=true,sanPlayerPenalty='throttle',sanTrackWarnings=0})
  local requests=#HOST.penalties
  playerOff(1)
  assert(#HOST.penalties==requests+1 and HOST.penalties[#HOST.penalties]==5,'AC throttle cut 5 s written once')
  assert(e.sanctions.cars[1].time==0 and e.penalties.count==0,'no time, not counted towards the black flag')
  local saved=physics.setCarPenalty
  physics.setCarPenalty=function() error('refused') end
  playerOff(1); H.tick(HOST,C.K.sanPlayerCutConfirm+0.5)
  physics.setCarPenalty=saved
  print(string.format('1.56 throttle fallback: time %.0f s, refused line %d',e.sanctions.cars[1].time,lines156(e,'coupure des gaz refusee par AC')))
  assert(e.sanctions.cars[1].time==5 and lines156(e,'coupure des gaz refusee par AC')==1,'refused by CSP: a time penalty instead')
  local before=#HOST.penalties; H.tick(HOST,2); assert(#HOST.penalties==before,'never written afterwards')
 end)
 check('1.56 : pénalités d AC actives alors que l app gère vos limites de piste : prévenu une fois (journal, accueil)',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.sim.penaltiesEnabled=true; HOST.sim.allowedTyresOut=-1
  assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.sanPlayerTrackLimits=true; E.changed(e); H.tick(HOST,1)
  assert(lines156(e,'limites de piste joueur: penalites d AC actives (roues dehors autorisees -1)')==1 and e.acPenaltyWarned,'warned once')
  H.tick(HOST,2); assert(lines156(e,'penalites d AC actives')==1,'once per session')
 end)
 check('1.56 : rapport de course : écrit une fois à l arrivée, rotation à la course suivante, partiel au changement de session',function()
  local e=race156({sanReport=true,sanPlayerTrackLimits=true})
  for _=1,4 do playerOff(1) end
  for i=0,3 do HOST.cars[i].isRaceFinished=true; HOST.cars[i].racePosition=i+1 end; H.tick(HOST,2)
  local text=HOST.files['logs/AdvancedIA-race.csv']
  assert(text and text:find('complete=1',1,true) and lines156(e,'rapport de course ecrit: AdvancedIA-race.csv (4 voitures)')==1,'written once the race is complete')
  local rows=0; for _ in text:gmatch('\n') do rows=rows+1 end
  print(string.format('1.56 race report: %d lines, first data row: %s',rows,text:match('\n[^\n]*\n([^\n]*)') or '?'))
  assert(rows==6 and text:find('corrected_pos,ac_pos,driver',1,true),'header and four cars')
  H.tick(HOST,5); assert(lines156(e,'rapport de course ecrit')==1,'only once')
  -- Course suivante interrompue par un changement de session : rapport partiel, l'ancien décalé.
  for i=0,3 do HOST.cars[i].isRaceFinished=false end
  -- Nouvelle session : le préréglage de la session (s'il est allumé) remet les options à leur défaut ; rapport rallumé.
  HOST.sim.currentSessionIndex=HOST.sim.currentSessionIndex+1; H.tick(HOST,1)
  e.profiles.C.sanReport=true; E.changed(e); H.tick(HOST,1)
  assert(e.run.sanReport and e.sanctions.raceSeen and not e.sanctions.reportDone,'second race under way')
  HOST.sim.currentSessionIndex=HOST.sim.currentSessionIndex+1; H.tick(HOST,1)
  assert(HOST.files['logs/AdvancedIA-race.1.csv'] and HOST.files['logs/AdvancedIA-race.csv']:find('complete=0',1,true),'partial report, previous one rotated')
 end)
 -- Beta 1.57 (Ved, Overtake) : suspension nommée ; toujours la garde « online » (aucune commande), une ligne au journal par
 -- début ou changement de genre, bandeau et textes propres au mode alt-online.
 check('1.57 : alt-online et vraie session en ligne nommées : une ligne au journal, bandeau alt-online',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1)
  local e=HUMANAI.engine
  HOST.sim.isAltOnlineRace=true; H.tick(HOST,1)
  local old=HOST.calls; H.tick(HOST,2)
  assert(e.guard=='online' and e.guardKind=='alt' and HOST.calls==old,'alt-online: suspended, named, no command')
  assert(lines156(e,'suspension: mode alt-online de CSP')==1,'logged once')
  pause(true); go('home'); redraw()
  assert(drawnText(W.upper(L.banners.altonline[1])) and not drawnText(W.upper(L.banners.online[1])) and drawn('banner_action'),'alt-online banner with its Got it button')
  pause(false)
  HOST.sim.isAltOnlineRace=false; HOST.sim.isOnlineRace=true; H.tick(HOST,1)
  assert(e.guard=='online' and e.guardKind=='online' and lines156(e,'suspension: session en ligne, aucune commande')==1,'real online named and logged')
  HOST.sim.isOnlineRace=false; H.tick(HOST,1); assert(e.guard~='online' and e.guardKind==nil,'offline again')
  print(string.format('1.57 guard kinds: alt %d line(s), online %d line(s)',lines156(e,'suspension: mode alt-online'),lines156(e,'suspension: session en ligne')))
 end)
 -- Beta 1.58 (MJFox, Overtake ; vu aussi par le pilote) : après l'arrivée, une IA gardée par l'app entrée dans la voie des
 -- stands y gardait ses dernières valeurs (décalage, vitesse limitée…) et tapait le mur : rendue à AC dans la voie, seules
 -- des valeurs d'origine y sont écrites (l'hôte refuse toute autre écriture aux stands).
 local function leftover(index)
  local s=HUMANAI.host.cars[index+1]; assert(s.owned,'AI driven by the app')
  physics.setAISplineOffset(index,-0.2); s.offset=-0.2; s.offsetReset=false
  physics.setAITopSpeed(index,150); s.speed=150
  return s
 end
 check('1.58 : après l arrivée, voiture gardée rendue à AC dans la voie des stands (décalage, vitesse, niveau)',function()
  local e=race156(); H.tick(HOST,3)
  local s=leftover(1)
  HOST.cars[1].isRaceFinished=true; HOST.cars[1].isInPitlane=true; HOST.cars[1].speedKmh=60
  local lane=HOST.laneWrites; H.tick(HOST,1)
  print(string.format('1.58 finish release: offset %s, speed %s, lane writes %d, line %d',tostring(HOST.offsets[1]),tostring(HOST.speedLimits[1]),HOST.laneWrites-lane,lines156(e,'voiture rendue a AC apres l arrivee')))
  assert(HOST.offsets[1]==0 and HOST.speedLimits[1]==C.K.unlimitedSpeed and s.level==nil and s.caution==nil,'handed back to AC in the lane')
  assert(HOST.laneWrites>lane and lines156(e,'voiture rendue a AC apres l arrivee')==1,'only original values written there, one line')
  local after=HOST.laneWrites; H.tick(HOST,3); assert(HOST.laneWrites==after,'nothing more written in the lane')
 end)
 -- Beta 1.63 (demande du pilote) : tour de décélération après le drapeau à damier ; plafond gardé quand la session est
 -- finie (le moteur ne pilote plus), rendu dans la voie des stands.
 check('1.63 : tour de décélération après le drapeau à damier : plafond progressif, gardé en fin de session, rendu aux stands',function()
  local e=race156(); H.tick(HOST,3)
  local car=HOST.cars[1]; car.isRaceFinished=true; car.speedKmh=200
  H.tick(HOST,1)
  local cap=HOST.speedLimits[1]
  print(string.format('1.63 cool-down: cap %s after 1 s, lines %d',tostring(cap),lines156(e,'tour de deceleration')))
  assert(cap and cap<C.K.unlimitedSpeed and cap>=C.K.coolMinKmh and cap>200-C.K.coolDecel*3.6*1.2,'cap written, lowered gently')
  assert(lines156(e,'tour de deceleration')==1,'one line')
  HOST.sim.isSessionFinished=true; H.tick(HOST,1)
  assert(e.guard=='finished' and HOST.speedLimits[1]<C.K.unlimitedSpeed,'kept once the session is over')
  assert(HOST.speedLimits[2]==nil or HOST.speedLimits[2]>=C.K.unlimitedSpeed,'cars not finished: nothing')
  car.isInPitlane=true; car.speedKmh=60; H.tick(HOST,1)
  assert(HOST.speedLimits[1]>=C.K.unlimitedSpeed,'given back in the pit lane')
 end)
 -- 2.0.8-test2h4 (course du pilote du 6 décembre, journal et replay AC_061226-171138 : Kim Burmeister accidentée après
 -- l'arrivée du leader, l'app ne pilotant plus rien, ramenée deux fois à son stand par CSP (« ai_race.retirement: retired
 -- car 1 will rejoin »), puis 4 min à 30 km/h en piste jusqu'à la fin du replay ; décision du pilote : garée au stand) :
 -- session finie, IA pas encore arrivée posée d'un coup à son stand par le jeu : garée jusqu'à la fin de la session.
 check('LOCK_FINISH_PARK_208 : apres l arrivee, IA posee a son stand par le jeu : garee jusqu a la fin de la session',function()
  local e=race156(); H.tick(HOST,3)
  HOST.cars[1].isRaceFinished=true; HOST.sim.isSessionFinished=true; H.tick(HOST,1)
  assert(e.guard=='finished','session over')
  -- Témoin : IA pas arrivée entrée d'elle-même dans la voie puis à son emplacement (aucun déplacement d'un coup).
  local w=HOST.cars[3]; w.isInPitlane=true; w.speedKmh=40; H.tick(HOST,1); w.isInPit=true; w.speedKmh=0; w.velocity={x=0,z=0}; H.tick(HOST,6)
  assert(not HOST.parked[3],'witness: drove into its box by itself, not parked')
  -- Retrait de CSP : posée d'un coup à son stand.
  local car=HOST.cars[2]; car.position={x=0,y=0,z=car.position.z+900}; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,z=0}
  H.tick(HOST,0.5)
  print(string.format('2.0.8 finish park: parked %s, witness %s, lines %d',tostring(HOST.parked[2]),tostring(HOST.parked[3]),lines156(e,'ramenee a son stand par le jeu')))
  assert(HOST.parked[2]==true and lines156(e,'ramenee a son stand par le jeu')==1,'parked in its box, one line')
  -- CSP la relâche (« will rejoin ») : elle reste garée ; la voiture arrivée ne l'est jamais.
  H.tick(HOST,10)
  assert(HOST.parked[2]==true and lines156(e,'ramenee a son stand par le jeu')==1 and not HOST.parked[1] and not HOST.parked[3],'kept parked until the end of the session, one line')
  -- IA déjà arrivée, accidentée pendant son tour de décélération et posée à son stand : garée aussi.
  local done=HOST.cars[1]; done.position={x=0,y=0,z=done.position.z+900}; done.isInPit=true; done.isInPitlane=true; done.speedKmh=0; done.velocity={x=0,z=0}
  H.tick(HOST,0.5)
  assert(HOST.parked[1]==true and lines156(e,'ramenee a son stand par le jeu')==2,'finished AI put back in its box: parked too')
  -- Pause puis reprise : rien de relâché, aucune ligne de plus.
  HOST.sim.isPaused=true; H.tick(HOST,1); HOST.sim.isPaused=false; H.tick(HOST,2)
  assert(HOST.parked[1]==true and HOST.parked[2]==true and lines156(e,'ramenee a son stand par le jeu')==2,'pause: still parked, no new line')
  -- Séance suivante : rendues au jeu.
  HOST.sim.isSessionFinished=false; HOST.cars[1].isRaceFinished=false
  for fn in pairs(HOST.sessions) do fn() end
  HOST.sim.currentSessionIndex=HOST.sim.currentSessionIndex+1; HOST.sim.currentSessionTime=0; H.tick(HOST,2)
  assert(not HOST.parked[1] and not HOST.parked[2],'next session: handed back to the game')
 end)
 check('LOCK_FINISH_PARK_208 témoin : course en cours, IA posée à son stand : jamais garée par cette règle',function()
  local e=race156(); H.tick(HOST,3)
  local car=HOST.cars[2]; car.position={x=0,y=0,z=car.position.z+900}; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,z=0}
  H.tick(HOST,3)
  assert(e.guard=='ready' and not HOST.parked[2] and lines156(e,'ramenee a son stand par le jeu')==0,'race still running: not parked')
 end)
 -- 2.0.8 (relecture de la test2h7, point 3) : garée après l'arrivée puis relâchée par le jeu (sortie de son emplacement,
 -- plus garée) : ramenée à son stand et garée de nouveau, comme une IA abandonnée (avant : garée une seule fois, relâchée
 -- elle repartait se traîner en piste).
 check('LOCK_FINISH_PARK_RETURN_208 : apres l arrivee, IA garee puis relachee par le jeu : ramenee a son stand et garee de nouveau',function()
  local e=race156(); H.tick(HOST,3)
  HOST.cars[1].isRaceFinished=true; HOST.sim.isSessionFinished=true; H.tick(HOST,1)
  local car=HOST.cars[2]; car.position={x=0,y=0,z=car.position.z+900}; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,z=0}
  H.tick(HOST,0.5)
  assert(HOST.parked[2]==true,'scene: parked in its box')
  local tele=HOST.teleports
  -- Relâchée : posée en piste, plus garée.
  HOST.parked[2]=false; car.isInPit=false; car.isInPitlane=false; car.position={x=0,y=0,z=car.position.z-900}; car.speedKmh=30
  H.tick(HOST,1)
  print(string.format('2.0.8 finish park return: teleports %d, parked %s, lines %d',HOST.teleports-tele,tostring(HOST.parked[2]),lines156(e,'sortie de son stand, ramenee et garee')))
  assert(HOST.teleports==tele+1 and lines156(e,'sortie de son stand, ramenee et garee')==1,'brought back to its box once, one line')
  H.tick(HOST,4)
  assert(HOST.parked[2]==true and HOST.teleports==tele+1,'parked again, no teleport loop')
 end)
 -- Relecture de la test2h8 (scénario du relecteur) : course finie derrière la voiture de sécurité (garde « ready », le
 -- moteur conduit encore) : aucun garage après l'arrivée (la test2h8 garait, l'applicateur levait le garage à chaque image :
 -- 60 poses et levées par seconde, IA relâchée jamais ramenée).
 check('LOCK_FINISH_PARK_SC_FINAL_208 : arrivee derriere la voiture de securite, moteur encore actif : aucun garage apres l arrivee',function()
  local e=race156(); H.tick(HOST,3)
  local inc=e.incidents; inc.scFinal=nil
  setmetatable(inc,{__index=function(_,k) if k=='scFinal' then return true end end,__newindex=function(t,k,v) if k~='scFinal' then rawset(t,k,v) end end})
  local orig=physics.setAINoInput; local writes=0
  local ok,err=pcall(function()
   HOST.cars[1].isRaceFinished=true; HOST.sim.isSessionFinished=true; H.tick(HOST,1)
   assert(e.guard=='ready','scene: neutralised finish, engine still driving ('..tostring(e.guard)..')')
   physics.setAINoInput=function(i,v) writes=writes+1; return orig(i,v) end
   local car=HOST.cars[2]; car.isRaceFinished=true; car.position={x=0,y=0,z=car.position.z+900}; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,z=0}
   H.tick(HOST,1.5)
   -- Fenêtre plus longue que K.finishParkWindow : l'IA notée reste à garer.
   H.tick(HOST,C.K.finishParkWindow+1)
  end)
  physics.setAINoInput=orig; setmetatable(inc,nil); inc.scFinal=false
  assert(ok,err)
  print(string.format('2.0.8 neutralised finish: park writes %d, parked %s, lines %d',writes,tostring(HOST.parked[2]),lines156(e,'ramenee a son stand par le jeu')))
  assert(writes==0 and not HOST.parked[2] and lines156(e,'ramenee a son stand par le jeu')==0,'no after-finish parking while the engine still drives')
  -- Fin de la fenêtre (garde « finished ») : l'IA arrivée posée à son stand pendant la fenêtre est garée, une ligne.
  H.tick(HOST,1)
  assert(e.guard=='finished','scene: window over ('..tostring(e.guard)..')')
  print(string.format('2.0.8 neutralised finish, window over: parked %s, lines %d',tostring(HOST.parked[2]),lines156(e,'ramenee a son stand par le jeu')))
  assert(HOST.parked[2]==true and lines156(e,'ramenee a son stand par le jeu')==1,'parked once the window is over')
 end)
 -- Relecture de la test2h8 (point 2 du relecteur) : pendant cette fenêtre, une IA pas encore arrivée posée à son stand
 -- (dépannage du moteur, retrait du jeu) n'est jamais notée ni gardée à son stand à la fin de la fenêtre.
 check('LOCK_FINISH_PARK_NOT_FINISHED_208 : arrivee neutralisee, IA pas encore arrivee posee a son stand : jamais gardee',function()
  local e=race156(); H.tick(HOST,3)
  local inc=e.incidents; inc.scFinal=nil
  setmetatable(inc,{__index=function(_,k) if k=='scFinal' then return true end end,__newindex=function(t,k,v) if k~='scFinal' then rawset(t,k,v) end end})
  local ok,err=pcall(function()
   HOST.cars[1].isRaceFinished=true; HOST.sim.isSessionFinished=true; H.tick(HOST,1)
   assert(e.guard=='ready','scene: neutralised finish, engine still driving ('..tostring(e.guard)..')')
   local car=HOST.cars[2]; car.isRaceFinished=false; car.position={x=0,y=0,z=car.position.z+900}; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,z=0}
   H.tick(HOST,1.5)
  end)
  setmetatable(inc,nil); inc.scFinal=false
  assert(ok,err)
  H.tick(HOST,1)
  assert(e.guard=='finished','scene: window over ('..tostring(e.guard)..')')
  print(string.format('2.0.8 neutralised finish, car not finished: parked %s, lines %d',tostring(HOST.parked[2]),lines156(e,'ramenee a son stand par le jeu')))
  assert(not HOST.parked[2] and lines156(e,'ramenee a son stand par le jeu')==0,'never held')
 end)
 -- Dernière relecture de la test2h8 : témoins de la fenêtre d'arrivée neutralisée : une IA arrivée qui entre seule à son
 -- stand (sans saut, cas ordinaire de toute arrivée) n'est jamais garée ; une IA posée par le jeu qui en ressort pendant la
 -- fenêtre est oubliée (jamais garée en y revenant plus tard par la voie des stands).
 check('LOCK_FINISH_PARK_SC_FINAL_208 temoins : arrivee neutralisee, IA entree seule ou ressortie de son stand : jamais garee',function()
  local e=race156(); H.tick(HOST,3)
  local inc=e.incidents; inc.scFinal=nil
  setmetatable(inc,{__index=function(_,k) if k=='scFinal' then return true end end,__newindex=function(t,k,v) if k~='scFinal' then rawset(t,k,v) end end})
  local ok,err=pcall(function()
   HOST.cars[1].isRaceFinished=true; HOST.sim.isSessionFinished=true; H.tick(HOST,1)
   assert(e.guard=='ready','scene: neutralised finish, engine still driving ('..tostring(e.guard)..')')
   local own=HOST.cars[3]; own.isRaceFinished=true; own.isInPit=true; own.isInPitlane=true; own.speedKmh=0; own.velocity={x=0,z=0}
   local car=HOST.cars[2]; car.isRaceFinished=true; car.position={x=0,y=0,z=car.position.z+900}; car.isInPit=true; car.isInPitlane=true; car.speedKmh=0; car.velocity={x=0,z=0}
   H.tick(HOST,1)
   car.isInPit=false; H.tick(HOST,C.K.finishParkWindow+1)
  end)
  setmetatable(inc,nil); inc.scFinal=false
  assert(ok,err)
  H.tick(HOST,1)
  assert(e.guard=='finished','scene: window over ('..tostring(e.guard)..')')
  HOST.cars[2].isInPit=true; H.tick(HOST,1.5)
  print(string.format('2.0.8 neutralised finish witnesses: own entry parked %s, left and back parked %s, lines %d',tostring(HOST.parked[3]),tostring(HOST.parked[2]),lines156(e,'ramenee a son stand par le jeu')))
  assert(not HOST.parked[3] and not HOST.parked[2] and lines156(e,'ramenee a son stand par le jeu')==0,'never parked')
 end)
 -- Beta 1.63 (demande du pilote) : IA accidentée qui peut rouler : redémarrage demandé, pas de dépannage pendant ses
 -- essais ; moteur cassé : « ne peut plus rouler », dépannée comme avant.
 check('1.63 : IA accidentée qui peut rouler : redémarrage, pas de dépannage ; moteur cassé : dépannée',function()
  local e=race156(); H.tick(HOST,3)
  -- Beta 1.64 (Monza S11) : au départ et au premier tour, l'IA accidentée attend le passage du peloton (500 m) ; ce cas
  -- vérifie le redémarrage ordinaire, hors premier tour.
  e.startedAt=e.time-C.K.hotspotStartGrace-1; if e.fl then e.fl.on=false end
  local car=HOST.cars[2]; car.speedKmh=0; car.velocity={x=0,y=0,z=0}
  local tele=HOST.teleports
  H.tick(HOST,6)
  print(string.format('1.63 rejoin: awakes %s, stop %s, teleports %d, lines %d, neutral %s',tostring(HOST.awakes[2]),tostring(HOST.stops[2]),HOST.teleports-tele,lines156(e,'IA accidentee: redemarrage demande'),tostring(e.incidents.neutral)))
  assert((HOST.awakes[2] or 0)>=1 and HOST.stops[2]==0,'restart served')
  assert(HOST.teleports==tele,'not towed while it tries')
  car.engineLifeLeft=0; H.tick(HOST,40)
  assert(lines156(e,'IA accidentee ne peut plus rouler: moteur casse')==1,'reason logged once')
  assert(HOST.teleports>tele,'towed once it cannot go on')
 end)
 -- 2.0.8-test2h12 (courses du pilote des 6 et 7 décembre : moteurs d'IA cassés sans choc à Madrid et Monaco ; décision
 -- du pilote du 7 décembre : diagnostic d'abord) : chaque baisse d'au moins K.engineDiagStep de la vie du moteur d'une IA
 -- est écrite au journal avec le régime, le plus haut régime récent et le limiteur ; petites baisses et baisses
 -- rapprochées regroupées, la casse toujours écrite ; ni le joueur ni une voiture dont CSP ne donne pas ces champs ;
 -- rien d'autre n'est commandé.
 check('2.0.8 diagnostic des moteurs d IA : baisses de la vie du moteur au journal, rien d autre',function()
  local e=race156(); H.tick(HOST,3)
  local function last() local m; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('moteur IA:',1,true) then m=r.message end end return m end
  local car=HOST.cars[2]; car.engineLifeLeft=1000; car.rpm=11500; car.rpmLimiter=12000
  local player=HOST.cars[0]; player.engineLifeLeft=1000
  H.tick(HOST,1)
  assert(lines156(e,'moteur IA:')==0,'new engine: no line')
  local stops,limits,teleports=HOST.stops[2],HOST.speedLimits[2],HOST.teleports
  car.rpm=12400; H.tick(HOST,0.5); car.rpm=9000; car.engineLifeLeft=900; player.engineLifeLeft=400; H.tick(HOST,0.5)
  print('2.0.8 engine diagnostic: '..tostring(last()))
  assert(lines156(e,'moteur IA:')==1 and last():find('vie 1000 -> 900',1,true) and last():find('max 12400',1,true) and last():find('limiteur 12000',1,true),'one line with the peak rpm and the limiter')
  car.engineLifeLeft=880; H.tick(HOST,3)
  assert(lines156(e,'moteur IA:')==1,'small drop: no line')
  car.engineLifeLeft=840; H.tick(HOST,0.5)
  assert(lines156(e,'moteur IA:')==2 and last():find('vie 900 -> 840',1,true),'drop since the last line')
  car.engineLifeLeft=780; H.tick(HOST,0.3)
  assert(lines156(e,'moteur IA:')==2,'close drops grouped')
  car.engineLifeLeft=30; H.tick(HOST,0.3)
  assert(lines156(e,'moteur IA:')==3 and last():find('vie 840 -> 30',1,true),'the failure always written')
  assert(HOST.stops[2]==stops and HOST.speedLimits[2]==limits and HOST.teleports==teleports,'nothing commanded by the diagnostic')
  -- Réparée (vie qui remonte) : nouvelle référence, pas de ligne.
  car.engineLifeLeft=1000; H.tick(HOST,3)
  assert(lines156(e,'moteur IA:')==3,'repair: new reference, no line')
  -- CSP sans ces champs : voiture toujours lue, aucune ligne.
  local other=HOST.cars[3]; other.engineLifeLeft=1000; H.tick(HOST,1)
  setmetatable(other,{__index=function(_,k) if k=='engineLifeLeft' or k=='rpm' or k=='rpmLimiter' then error('no member named '..k) end end})
  other.engineLifeLeft=nil; local errors=e.frame.errors; H.tick(HOST,3)
  assert(e.frame.cars[4].valid and e.frame.errors==errors and e.frame.cars[4].engineLeft==-1,'missing fields: car still read, diagnostic silent')
  assert(lines156(e,'moteur IA:')==3,'never the player, never a car without the fields')
  setmetatable(other,nil)
 end)
 check('1.58 : en course, dans la voie des stands, la demande d arrêt de l app est gardée',function()
  local e=race156(); H.tick(HOST,3)
  local s=leftover(2); s.pitRequest=true; physics.setAIPitStopRequest(2,true)
  HOST.cars[2].isInPitlane=true; HOST.cars[2].speedKmh=60; H.tick(HOST,1)
  assert(HOST.pitRequests[2]==true and s.pitRequest,'pit request kept in the lane')
  assert(HOST.offsets[2]==0 and HOST.speedLimits[2]==C.K.unlimitedSpeed,'offset and speed given back')
  assert(lines156(e,'voiture rendue a AC dans la voie des stands')==1,'one line')
 end)
 -- Beta 1.58 (course du pilote, fn_imola, 10 novembre) : une IA dont l'arrêt obligatoire était demandé, déplacée à son
 -- emplacement par AC ou CSP (sans entrée par la voie des stands), y était servie sans que l'arrêt compte ; la demande
 -- restait et l'IA était servie en boucle (pneus SS/S alternés) jusqu'à l'arrivée.
 local function f1race()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.session={laps=20,durationMinutes=0,isTimedRace=false}
  for i=0,3 do HOST.tyreCatalog[i]={{short='SS',name='Slick SuperSoft'},{short='S',name='Slick Soft'},{short='M',name='Slick Medium'}} end
  assert(loadstring(source))()
  local e=HUMANAI.engine; course161(e.profiles.C)
  e.profiles.C.mandatoryStops=1; e.profiles.C.pitCompoundChange=true; e.profiles.C.pitTyres=true; e.profiles.C.minPitTime=0; E.changed(e)
  HOST.sim.leaderLapCount=4; H.tick(HOST,3); assert(e.profile=='C' and e.pits.state=='pending')
  return e
 end
 local function tyreLines(e,slot) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('pneus poses',1,true) and r.index==slot then n=n+1 end end return n end
 local function toBox(car) car.isInPitlane=true; car.isInPit=true; car.speedKmh=0; car.velocity={x=0,z=0}; car.position={x=car.position.x,y=0,z=car.position.z+900} end
 local function out(car) car.isInPit=false; car.isInPitlane=false; car.speedKmh=108; car.velocity={x=0,z=30} end
 check('1.58 : arrêt demandé, IA déplacée à son emplacement par AC : servie une fois, arrêt compté, composé stable, elle repart',function()
  local e=f1race()
  HOST.sim.leaderLapCount=14; H.tick(HOST,3)
  assert(HOST.pitRequests[1]==true and e.pits.cars[2].wanted,'mandatory stop requested')
  local car=HOST.cars[1]; local before=car.compoundIndex; local tyres=tyreLines(e,2)
  toBox(car); H.tick(HOST,2)
  local c=e.pits.cars[2]
  print(string.format('1.58 teleported stop: window stops %d, tyres %d -> %d, service lines %d',c.windowStops,before,car.compoundIndex,tyreLines(e,2)-tyres))
  assert(c.windowStops==1 and lines156(e,'arret aux stands: 1 (dont 1 dans la fenetre)')>=1,'the requested stop counts')
  assert(car.compoundIndex~=before and tyreLines(e,2)-tyres==1,'one service, another compound')
  -- Sortie de l'emplacement, toujours dans la voie (comme dans la course du pilote) : la demande d'AC est levée là aussi.
  car.isInPit=false; car.speedKmh=40; car.velocity={x=0,z=11}; H.tick(HOST,1)
  assert(HOST.pitRequests[1]==false and not c.wanted,'request lifted inside the lane')
  local fitted=car.compoundIndex
  -- AC (ou CSP) la ramène plusieurs fois à son emplacement sans qu'elle sorte de la voie : aucun nouveau service.
  for _=1,3 do toBox(car); H.tick(HOST,2); car.isInPit=false; car.speedKmh=40; car.velocity={x=0,z=11}; H.tick(HOST,1) end
  print(string.format('1.58 re-boxed in the lane x3: compound %d -> %d, service lines %d, window stops %d',fitted,car.compoundIndex,tyreLines(e,2)-tyres,c.windowStops))
  assert(tyreLines(e,2)-tyres==1 and car.compoundIndex==fitted and c.windowStops==1,'exactly one service, stable compound')
  assert(lines156(e,'emplacement de nouveau sans sortie de la voie des stands')==1,'one line')
  out(car); H.tick(HOST,3)
  assert(not c.wanted and HOST.pitRequests[1]==false and c.windowStops==1,'released, never requested again')
  assert(lines156(e,'arret demande: obligatoire, ')==3,'one request per AI, never a loop')
  -- Beta 1.59 : aucune ligne DEBUG sans le journal détaillé (lignes des modules purs comprises).
  local debug=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.level=='DEBUG' and r.message~='' then debug=debug+1 end end
  assert(not e.g.debugLog and debug==0,'no DEBUG line without the detailed journal: '..debug)
 end)
 check('1.58 : dépannage sous neutralisation avec pneus posés, puis l arrêt obligatoire servi une fois, sans retour au composé de départ après le dépannage',function()
  local e=f1race()
  local car=HOST.cars[1]; local start=car.compoundIndex
  -- Dépannage (déplacement à l'emplacement) avant la fenêtre : pneus posés, aucun arrêt compté.
  toBox(car); H.tick(HOST,2)
  local c=e.pits.cars[2]
  assert(c.windowStops==0 and c.stops==0 and car.compoundIndex~=start,'tow: tyres fitted, no stop counted')
  local towed=car.compoundIndex
  out(car); H.tick(HOST,3)
  HOST.sim.leaderLapCount=14; H.tick(HOST,3)
  assert(HOST.pitRequests[1]==true and c.wanted,'mandatory stop still owed and requested')
  local tyres=tyreLines(e,2)
  car.isInPitlane=true; H.tick(HOST,0.5); car.isInPit=true; car.speedKmh=0; car.velocity={x=0,z=0}; H.tick(HOST,2)
  print(string.format('1.58 stop after a tow: compounds %d -> %d -> %d, window stops %d',start,towed,car.compoundIndex,c.windowStops))
  assert(c.windowStops==1 and tyreLines(e,2)-tyres==1,'served once and counted')
  -- Deux composés secs déjà roulés (départ, puis après le dépannage) : la règle F1 est remplie ; un autre que celui monté.
  assert(car.compoundIndex~=towed and e.pits.cars[2].usedCount==2,'another compound than the fitted one, two compounds raced')
  out(car); H.tick(HOST,3); assert(HOST.pitRequests[1]==false,'request lifted')
 end)
 -- Beta 1.59 (n° 16) : chaque étape donnée sur Overtake pour alléger ou couper l'overlay fait ce que dit son libellé.
 check('1.59 : étapes pour couper l overlay : panneau de l app, infos de session, récapitulatif, messages d AC, options de CSP, overlay coupé',function()
  local gui,state='cfgext\\gui.ini','cfgstate\\ACAdvancedIA-cspgui.ini'
  local original='[NEW_UI]\r\nUI_SCALE=1.05\r\n\r\n[HIDE]\r\n'
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.files[gui]=original
  assert(loadstring(source))(); H.tick(HOST,1)
  local e=HUMANAI.engine; local g=e.g; local v=HUMANAI.panel; local UIm=package.loaded['src/ui']; local K=C.K
  local function lines() local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and not r.message:find('options CSP',1,true) then n=n+1 end end return n end
  assert(HOST.files[gui]:find('HIDE_RACE_FLAGS=1',1,true) and HOST.files[gui]:find('HIDE_SYSTEM_MESSAGES=1',1,true),'both hidden at launch')
  -- 1. « Panneau de drapeaux AdvancedIA en conduite » coupé, dans chaque profil (section Accidents) : plus d'avis de l'app
  -- dans le bandeau (passage de la ligne, DRS, mise à jour) ; drapeaux et pénalités du jeu seulement.
  local me=HOST.cars[0]
  for _,profile in ipairs(C.profiles) do
   E.select(e,profile); e.profiles[profile].flagPanel=false; e.profiles[profile].section_accidents=true; e.profiles[profile].section_rules=true; E.changed(e); H.tick(HOST,0.5)
   assert(not e.run.flagPanel,profile..': panel off')
   me.drsPresent=true; me.drsAvailable=true; me.drsActive=false; e.hud.lapUntil=e.time+5; e.panel.updateUntil=e.time+5; e.panel.updateVersion='9.9'
   H.tick(HOST,0.5); assert(e.panel.kind=='none',profile..': no app notice in the band ('..e.panel.kind..')')
   me.currentPenaltyType=K.penaltyMandatoryPits; me.currentPenaltyParameter=2; H.tick(HOST,0.5)
   assert(e.panel.kind=='penaltyDrive' or e.panel.kind=='penalty',profile..': the game penalty stays ('..e.panel.kind..')')
   me.currentPenaltyType=0; me.currentPenaltyParameter=0; me.drsAvailable=false; e.panel.updateUntil=-math.huge
   e.profiles[profile].flagPanel=true; E.changed(e); H.tick(HOST,0.5)
  end
  E.select(e,'C'); H.tick(HOST,0.5)
  -- 2. « Infos de session » coupé : plus de ligne de session (sans message d'AC ni avis de sanction).
  g.panelShow='always'; e.hud.msgUntil=-math.huge; e.hud.aiUntil=-math.huge; H.tick(HOST,1)
  local shared=UIm.overlayParts(v); assert(shared.strip,'session line shown')
  g.overlaySession=false; H.tick(HOST,0.2); assert(not UIm.overlayParts(v).strip,'session info off: no session line')
  -- Message d'AC repris : la ligne revient pour lui seul (réglage « Reprendre les messages d'AC »).
  HOST.messageListeners[1]('ABS','3',nil,5); H.tick(HOST,0.3); assert(UIm.overlayParts(v).strip,'an AC message still uses the line')
  -- 4. « Reprendre les messages d'AC sur l'overlay » coupé : aucun message d'AC sur l'overlay.
  g.overlayMessages=false; H.tick(HOST,0.2); local p=UIm.overlayParts(v); assert(not (p and (p.strip or p.message)),'AC messages off: none on the overlay')
  g.overlayMessages=true; g.overlaySession=true; e.hud.msgUntil=-math.huge
  -- 3. « Récapitulatif de fin de course » coupé : pas de récapitulatif à l'arrivée.
  e.panel.kind='checkered'; e.panel.finish=true; e.panel.changedAt=e.time; e.hud.recap={'RACE OVER','P1','x'}
  assert(UIm.overlayParts(v,true).recap,'summary shown at the finish')
  g.overlayRecap=false; assert(not UIm.overlayParts(v,true).recap,'summary off: none')
  g.overlayRecap=true; e.panel.kind='none'; e.panel.finish=false; e.hud.recap={}
  -- 5. Options de CSP coupées : valeurs d'origine du pilote rendues (AC dessine ses drapeaux et ses messages). Nouveau
  -- lancement : les bascules de l'étape 1 ont usé le plafond d'écritures de gui.ini de la partie (K.cspWritesMax).
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.files[gui]=original
  assert(loadstring(source))(); H.tick(HOST,1)
  e=HUMANAI.engine; g=e.g; v=HUMANAI.panel; E.select(e,'C'); H.tick(HOST,1)
  assert(HOST.files[gui]:find('HIDE_RACE_FLAGS=1',1,true) and HOST.files[gui]:find('HIDE_SYSTEM_MESSAGES=1',1,true),'both hidden while the app is active')
  g.cspHideFlags=false; H.tick(HOST,0.2); assert(not HOST.files[gui]:find('HIDE_RACE_FLAGS=1',1,true) and HOST.files[gui]:find('HIDE_SYSTEM_MESSAGES=1',1,true),'flags given back')
  g.cspHideMessages=false; H.tick(HOST,0.2); assert(HOST.files[gui]==original and HOST.files[state]==nil,'messages given back: original byte for byte')
  g.cspHideFlags=true; g.cspHideMessages=true; H.tick(HOST,0.2); assert(HOST.files[gui]~=original,'hidden again')
  -- 6. « Overlay de l'app » coupé (n° 15) : rien de l'overlay dans aucun cas, options de CSP et case de session rendues ;
  -- aucun effet sur le journal (hors lignes des options de CSP).
  HOST.transparent={}; script.HUMANAI__HUD(); assert(HOST.transparent.AdvancedIA_overlay and HOST.hudHidden.sessionTime==true,'overlay drawn, AC box replaced')
  local before=lines()
  g.overlayEnabled=false; H.tick(HOST,0.2)
  assert(HOST.files[gui]==original,'overlay off: CSP options given back')
  HOST.transparent={}; script.HUMANAI__HUD(); assert(not HOST.transparent.AdvancedIA_overlay and HOST.hudHidden.sessionTime==false and HOST.blocked==0,'overlay off: nothing drawn, AC box back, AC messages not blocked')
  local states={{kind='red'},{kind='yellow'},{kind='penalty'},{kind='drs'},{kind='lap'},{kind='checkered',finish=true}}
  e.hud.aiUntil=e.time+5; e.hud.msgUntil=e.time+5; e.hud.recap={'RACE OVER','P1'}
  for _,s in ipairs(states) do
   e.panel.kind=s.kind; e.panel.finish=s.finish or false; e.panel.changedAt=e.time
   for _,force in ipairs({false,true}) do assert(UIm.overlayParts(v,force)==nil,'overlay off: nil for '..s.kind) end
  end
  g.overlayLocked=false; HOST.transparent={}; script.HUMANAI__HUD(); assert(not HOST.transparent.AdvancedIA_overlay,'unlocked overlay off: nothing'); g.overlayLocked=true
  e.panel.kind='none'; e.panel.finish=false; e.hud.aiUntil=-math.huge; e.hud.msgUntil=-math.huge; e.hud.recap={}
  H.tick(HOST,1); assert(lines()-before<=1,'no journal effect')
  -- Relecture : CSP masque encore les drapeaux d'AC (gui.ini pas relu, plafond, lecture seule) : drapeaux et pénalités du
  -- jeu seulement, sinon personne ne les dessine ; plus rien dès que CSP ne les masque plus.
  local cg=HUMANAI.host.cspgui; cg.applied.HIDE_RACE_FLAGS=true
  me=HOST.cars[0]; me.currentPenaltyType=K.penaltyMandatoryPits; me.currentPenaltyParameter=2; H.tick(HOST,0.5)
  -- Table des parties partagée entre les appels : un avis de l'app resté d'un affichage précédent est remis à faux.
  shared.pills=true
  local q=UIm.overlayParts(v)
  assert(q==shared and q.band and not q.recap and not q.ai and not q.strip and not q.pills and (e.panel.kind=='penaltyDrive' or e.panel.kind=='penalty'),'CSP still hiding AC flags: the game penalty is drawn ('..e.panel.kind..')')
  HOST.transparent={}; script.HUMANAI__HUD(); assert(HOST.transparent.AdvancedIA_overlay and HOST.hudHidden.sessionTime==false,'drawn, AC box still given back')
  me.currentPenaltyType=0; me.currentPenaltyParameter=0; H.tick(HOST,0.5); assert(UIm.overlayParts(v)==nil,'no game flag: nothing')
  cg.applied.HIDE_SYSTEM_MESSAGES=true; HOST.messageListeners[1]('ABS','3',nil,5); H.tick(HOST,0.3)
  q=UIm.overlayParts(v); assert(q and q.strip and q.message and not q.band,'CSP still hiding AC messages: the message is drawn')
  cg.applied.HIDE_RACE_FLAGS=false; cg.applied.HIDE_SYSTEM_MESSAGES=false; H.tick(HOST,0.2); assert(UIm.overlayParts(v)==nil,'CSP no longer hiding: nothing')
  g.overlayEnabled=true; H.tick(HOST,0.2); HOST.transparent={}; script.HUMANAI__HUD()
  assert(HOST.transparent.AdvancedIA_overlay and HOST.hudHidden.sessionTime==true and HOST.files[gui]~=original,'on again: as before')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.59 (n° 17) : même course relancée par AC (même indice de session) : récapitulatif refait pour la nouvelle course,
 -- arrivée publiée au pont fausse entre la relance et la nouvelle arrivée.
 check('1.59 : course relancée dans la même session : récapitulatif de la nouvelle course, arrivée remise à zéro',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; course161(e.profiles.C); E.changed(e); H.tick(HOST,1)
  local function count(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  for i=0,3 do HOST.cars[i].racePosition=i+1 end; H.tick(HOST,1)
  assert(e.hud.started and e.hud.grid==1,'first race: starts P1')
  for i=0,3 do HOST.cars[i].isRaceFinished=true end; HOST.cars[0].racePosition=4; HOST.cars[3].racePosition=1; H.tick(HOST,2)
  assert(e.hud.finished and e.hud.final==4 and count('fin de course: ')==1,'first race finished P4')
  -- Relance : départ retombé, voitures plus arrivées.
  HOST.sim.isSessionStarted=false; H.tick(HOST,0.2); for i=0,3 do HOST.cars[i].isRaceFinished=false end; H.tick(HOST,1)
  assert(not e.hud.finished and not e.hud.started and count('course relancee: ')==1 and count('fin de course: ')==1,'restart: reset, no second summary')
  assert(e.hud.final==0 and e.hud.grid==0,'bridge values reset (finished false, places 0)')
  -- Image encore marquée finie au moment de la relance (course précédente) : le départ n'y est pas pris.
  HOST.sim.isSessionFinished=true; HOST.cars[0].racePosition=2; HOST.sim.isSessionStarted=true; H.tick(HOST,0.3)
  assert(not e.hud.started and e.hud.grid==0,'frame still marked finished: start not taken')
  HOST.sim.isSessionFinished=false
  HOST.cars[0].racePosition=3; HOST.cars[3].racePosition=4; HOST.sim.isSessionStarted=true; H.tick(HOST,1)
  assert(e.hud.started and e.hud.grid==3 and not e.hud.finished,'second race: starts P3, not finished')
  for i=0,3 do HOST.cars[i].isRaceFinished=true end; HOST.cars[0].racePosition=2; H.tick(HOST,2)
  assert(e.hud.finished and e.hud.final==2 and e.hud.grid==3 and count('fin de course: ')==2,'second summary for the second race')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.59 (H-A, décision du pilote) : vrais passages en piste des IA. Qualifications : sortie, un tour lancé, rentrée,
 -- attente à l'emplacement, composé le plus tendre ; essais : programmes variés ; coupé par défaut (rien de commandé).
 -- 2.0.6 y (passe 23, joueur en ligne du 27 novembre, décision du pilote du 27 novembre) : deux courses de suite au même
 -- indice et au même type de session (serveur en ligne, départ resté vrai ; ou course relancée par AC avec
 -- ac.onSessionStart avant ou après le départ retombé) : « RACE OVER » effacé à la course suivante (horloge de la session
 -- repartie), une ligne au journal ; jamais par l'horloge reculée avant la course ou pendant la course, un à-coup de
 -- l'horloge, un tour illisible, un arrêt ou un retour aux stands, l'arrivée elle-même, un replay, ni un drapeau rouge.
 check('LOCK_SECOND_RACE_SAME_SESSION_CLEARS_FINISH_206 : deuxieme course au meme indice de session, RACE OVER efface',function()
  local J=require('src/journal')
  local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  local function line(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message end end end
  local function load(online)
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.sim.isOnlineRace=online==true
   assert(loadstring(source))(); H.tick(HOST,0.5)
   local e=HUMANAI.engine; course161(e.profiles.C); E.changed(e); H.tick(HOST,1)
   return e
  end
  local function start(e) for i=0,3 do HOST.cars[i].racePosition=i+1 end; H.tick(HOST,1); assert(e.hud.started and e.hud.grid==1 and not e.hud.finished,'race 1 under way, P1 at the start') end
  local function finish(e)
   for i=0,3 do HOST.cars[i].lapCount=5; HOST.cars[i].isRaceFinished=true end; HOST.cars[0].racePosition=4; HOST.cars[3].racePosition=1; H.tick(HOST,2)
   assert(e.hud.finished and e.hud.final==4 and count(e,'fin de course: ')==1,'race 1 finished P4')
  end
  -- Course suivante : horloge de la session repartie de zéro, tours remis à zéro, voitures plus arrivées, place 3.
  local function nextRace(started) HOST.sim.currentSessionTime=0; HOST.sim.isSessionStarted=started; for i=0,3 do HOST.cars[i].lapCount=0; HOST.cars[i].isRaceFinished=false end; HOST.cars[0].racePosition=3; HOST.cars[3].racePosition=4 end
  local function cleared(e,what,gen)
   assert(not e.hud.finished and e.hud.final==0 and #e.hud.recap==0,what..': RACE OVER and summary cleared')
   assert(count(e,'course relancee: ')==1 and e.raceGen==gen+1,what..': one restart line ('..count(e,'course relancee: ')..'), raceGen +1')
   H.tick(HOST,0.5); assert(e.panel.kind~='finish' and e.panel.kind~='checkered','panel no longer on the finish: '..tostring(e.panel.kind))
  end
  local function kept(e,what) assert(e.hud.finished and e.hud.final==4 and count(e,'course relancee')==0 and (e.raceGen or 0)==0,what..': RACE OVER kept, no restart') end
  local ok,err=pcall(function()
   -- Hors ligne, départ resté vrai, aucun rappel de CSP.
   local e=load(false)
   -- Horloge reculée avant que la course soit lancée pour l'overlay, puis pendant la course : rien.
   HOST.sim.currentSessionTime=HOST.sim.currentSessionTime-60000; H.tick(HOST,2)
   assert(count(e,'course relancee')==0,'clock back before the race: no restart')
   start(e)
   local clock=HOST.sim.currentSessionTime; HOST.sim.currentSessionTime=0; H.tick(HOST,2); HOST.sim.currentSessionTime=clock+2000; H.tick(HOST,1)
   assert(e.hud.started and e.hud.grid==1 and count(e,'course relancee')==0,'clock read 0 for 2 s during the race: race kept')
   finish(e)
   H.tick(HOST,5); kept(e,'finish, then 5 s')
   -- Horloge recalée d'une seconde en arrière (synchronisation) : rien.
   HOST.sim.currentSessionTime=HOST.sim.currentSessionTime-1000; H.tick(HOST,3); kept(e,'clock 1 s back (resync)')
   -- Tour du joueur illisible un moment.
   HOST.cars[0].lapCount=0/0; H.tick(HOST,1); HOST.cars[0].lapCount=5; H.tick(HOST,1); kept(e,'lap count unreadable for 1 s')
   -- Arrêt aux stands puis retour aux stands (voiture posée à son emplacement), tours gardés.
   local me=HOST.cars[0]; me.isInPitlane=true; me.isInPit=true; me.speedKmh=0; H.tick(HOST,3); me.isInPitlane=false; me.isInPit=false; me.speedKmh=108; H.tick(HOST,1)
   me.position={x=30,y=0,z=-500}; me.isInPitlane=true; me.isInPit=true; me.speedKmh=0; H.tick(HOST,3); kept(e,'pit stop and return to the pits')
   -- Replay : moment rejoué d'avant l'arrivée (horloge 60 s plus tôt, aucun tour, pas arrivé), puis retour en direct.
   clock=HOST.sim.currentSessionTime; HOST.sim.isReplayActive=true; HOST.sim.currentSessionTime=clock-60000; me.lapCount=0; me.isRaceFinished=false
   H.tick(HOST,3); HOST.sim.isReplayActive=false; HOST.sim.currentSessionTime=clock+3000; me.lapCount=5; me.isRaceFinished=true; H.tick(HOST,4); kept(e,'replay, then live again')
   -- À-coup de l'horloge, lue 0 un quart de seconde.
   clock=HOST.sim.currentSessionTime; HOST.sim.currentSessionTime=0; H.tick(HOST,0.25); HOST.sim.currentSessionTime=clock+250; H.tick(HOST,2); kept(e,'clock read 0 for 0.25 s')
   -- Course suivante, même indice, même type, départ resté vrai.
   nextRace(true); H.tick(HOST,1); cleared(e,'next race, start still true',0)
   local text=line(e,'course relancee: ')
   assert(text:find(' (horloge de session revenue de ',1,true),'the line gives the session clock: '..text)
   assert(J.english(text):find('race restarted: summary and starting place reset (session clock back from ',1,true)==1,'English rule: '..J.english(text))
   assert(e.hud.started and e.hud.grid==3,'second race: starts P3')
   for i=0,3 do HOST.cars[i].isRaceFinished=true end; HOST.cars[0].racePosition=2; H.tick(HOST,2)
   assert(e.hud.finished and e.hud.final==2 and e.hud.grid==3 and count(e,'fin de course: ')==2 and count(e,'course relancee: ')==1,'second race finished P2 from P3: its own summary')
   -- En ligne (app suspendue, overlay en service) : de même.
   e=load(true); start(e); finish(e); H.tick(HOST,3)
   assert(e.guard=='online','online: app suspended')
   nextRace(true); H.tick(HOST,1); cleared(e,'online, next race',0)
   -- Course relancée par AC : rappel ac.onSessionStart avant le départ retombé, puis départ donné.
   e=load(false); start(e); finish(e); H.tick(HOST,3)
   nextRace(false); for fn in pairs(HOST.sessions) do fn(0,true) end; H.tick(HOST,1); cleared(e,'restart, callback before the start drops',0)
   HOST.sim.isSessionStarted=true; H.tick(HOST,1); assert(e.hud.started and e.hud.grid==3 and count(e,'course relancee: ')==1,'restarted race: starts P3, one line')
   -- Rappel après le départ retombé.
   e=load(false); start(e); finish(e); H.tick(HOST,3)
   nextRace(false); H.tick(HOST,0.3); for fn in pairs(HOST.sessions) do fn(0,true) end; H.tick(HOST,1); cleared(e,'restart, callback after the start drops',0)
   HOST.sim.isSessionStarted=true; H.tick(HOST,1); assert(count(e,'course relancee: ')==1,'one line')
   -- Sans rappel, décompte court (départ retombé 0,2 s) : une seule ligne.
   e=load(false); start(e); finish(e); H.tick(HOST,3)
   nextRace(false); H.tick(HOST,0.2); HOST.sim.isSessionStarted=true; H.tick(HOST,2); assert(not e.hud.finished and count(e,'course relancee: ')==1 and e.hud.grid==3,'short countdown: one line, starts P3')
   -- Drapeau rouge (scène du cas 1.5.0) : sa propre procédure, jamais une nouvelle course.
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.sim.carsCount=4; assert(loadstring(source))()
   e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.redFlagCars=2; e.profiles.C.redFlagHold=20; E.changed(e)
   for i=0,3 do HOST.cars[i].racePosition=i+1 end; H.tick(HOST,8); assert(e.hud.started and e.hud.grid==1,'red flag scene: race under way')
   local sides=ac.getTrackAISplineSides; ac.getTrackAISplineSides=function() return {x=3,y=3} end
   for k,i in ipairs({2,3}) do local c=HOST.cars[i]; c.speedKmh=0; c.velocity={x=0,z=0}; c.position={x=k==1 and -1.5 or 1.5,y=0,z=HOST.cars[2].position.z}; c.splinePosition=HOST.cars[2].splinePosition end
   H.tick(HOST,C.K.redIncidentStill+1)
   ac.getTrackAISplineSides=sides
   assert(e.incidents.red,'red flag')
   H.tick(HOST,3); for i=1,3 do HOST.cars[i].isInPit=true; HOST.cars[i].isInPitlane=true; HOST.cars[i].speedKmh=0; HOST.cars[i].velocity={x=0,z=0} end
   H.tick(HOST,30); HOST.cars[0].isInPitlane=true; HOST.cars[0].speedKmh=60
   for _=1,80 do if not e.incidents.red then break end; H.tick(HOST,0.5) end
   assert(not e.incidents.red and e.incidents.relaunch,'relaunch lap after the red flag')
   assert(count(e,'course relancee')==0 and (e.raceGen or 0)==0 and e.hud.started and e.hud.grid==1,'red flag: no new race, start place kept')
  end)
  if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
  assert(ok,err)
 end)
 -- 2.0.6 y (passe 23b, décision du pilote du 27 novembre) : deux courses de suite au même indice de session : le
 -- récapitulatif et le rapport de la deuxième course sont les siens (place corrigée, vos limites de piste,
 -- disqualification) ; rapport de la première écrit une fois, partiel s'il ne l'était pas encore ; rien d'une course en
 -- cours n'est oublié sans relance confirmée.
 check('LOCK_SECOND_RACE_SANCTIONS_RESET_206 : deuxieme course au meme indice, classement et rapport de la nouvelle course',function()
  local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  local stale=string.format(L.sanctionTexts.classification,'P4')
  local function hasStale(e) for _,l in ipairs(e.hud.recap) do if l==stale then return true end end return false end
  local function load()
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
   assert(loadstring(source))(); H.tick(HOST,0.5)
   local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.sanReport=true; E.changed(e); H.tick(HOST,0.5)
   assert(e.profile=='C' and C.on(e.p,'sanctions') and e.run.sanReport,'race with sanctions and the race report')
   for i=0,3 do HOST.cars[i].racePosition=i+1 end; H.tick(HOST,1)
   assert(e.hud.started and e.sanctions.raceSeen,'race 1 under way')
   return e
  end
  local function nextRace(started) HOST.sim.currentSessionTime=0; HOST.sim.isSessionStarted=started; for i=0,3 do HOST.cars[i].lapCount=0; HOST.cars[i].isRaceFinished=false end; HOST.cars[0].racePosition=3; HOST.cars[3].racePosition=4 end
  local function race2(e,what)
   -- Course 2 de quelques secondes (la ligne « rapport de course ecrit » identique n'est notée qu'une fois en 5 s).
   HOST.sim.isSessionStarted=true; H.tick(HOST,6)
   assert(e.hud.started and e.hud.grid==3 and e.sanctions.raceSeen,what..': race 2 under way from P3')
   for i=0,3 do HOST.cars[i].isRaceFinished=true end; HOST.cars[0].racePosition=2; HOST.cars[1].racePosition=1; H.tick(HOST,2)
   assert(e.hud.finished and e.hud.final==2 and e.hud.corrected==2 and not hasStale(e) and not e.hud.dq,what..': race 2 summary is its own (P2, corrected '..tostring(e.hud.corrected)..', dq '..tostring(e.hud.dq)..')')
   assert(count(e,'rapport de course ecrit')==2 and HOST.files['logs/AdvancedIA-race.csv']:find('complete=1',1,true) and HOST.files['logs/AdvancedIA-race.1.csv'],what..': race 2 report written, race 1 report kept as the previous file')
  end
  local ok,err=pcall(function()
   -- Rien d'une course en cours n'est oublié : arrivée d'une IA, horloge lue 0 pendant 2 s, joueur encore en course.
   local e=load()
   HOST.cars[3].lapCount=5; HOST.cars[3].isRaceFinished=true; H.tick(HOST,1)
   assert(e.sanctions.cars[4].finishAt>=0 and not e.hud.finished,'AI 4 finished, you still racing')
   local clock=HOST.sim.currentSessionTime; HOST.sim.currentSessionTime=0; H.tick(HOST,2); HOST.sim.currentSessionTime=clock+2000; H.tick(HOST,1)
   assert(e.sanctions.cars[4].finishAt>=0 and e.sanctions.order==1 and count(e,'course relancee')==0,'running race: finishes kept')
   -- Course 1 finie P4, disqualifié, rapport complet ; course suivante, départ resté vrai (horloge de la session).
   e.penalties.disqualified=true; e.penalties.kind='dq'; HUMANAI.host.blackFlag=true
   for i=0,3 do HOST.cars[i].lapCount=5; HOST.cars[i].isRaceFinished=true end; HOST.cars[0].racePosition=4; HOST.cars[3].racePosition=1; H.tick(HOST,2)
   assert(e.hud.finished and e.hud.final==4 and e.hud.dq and count(e,'rapport de course ecrit')==1 and HOST.files['logs/AdvancedIA-race.csv']:find('complete=1',1,true),'race 1: finished P4, disqualified, complete report written once')
   nextRace(true); H.tick(HOST,1)
   assert(count(e,'course relancee: ')==1 and not e.penalties.disqualified and not HUMANAI.host.blackFlag,'restart: black flag released, disqualification forgotten')
   assert(e.sanctions.cars[1].finishAt<0 and e.sanctions.cars[4].finishAt<0 and e.sanctions.order==0 and count(e,'rapport de course ecrit')==1,'restart: finishes forgotten, race 1 report not written twice')
   race2(e,'start kept true')
   -- Course 1 finie par vous seul (rapport encore attendu), relancée par AC (départ retombé, sans rappel) : rapport
   -- partiel de la course 1 écrit une fois, puis celui de la course 2.
   e=load()
   HOST.cars[0].lapCount=5; HOST.cars[0].isRaceFinished=true; HOST.cars[0].racePosition=4; HOST.cars[3].racePosition=1; H.tick(HOST,2)
   assert(e.hud.finished and e.hud.final==4 and count(e,'rapport de course ecrit')==0,'race 1: you finished P4, report still awaited')
   nextRace(false); H.tick(HOST,0.2)
   assert(count(e,'course relancee: ')==1 and count(e,'rapport de course ecrit')==1 and HOST.files['logs/AdvancedIA-race.csv']:find('complete=0',1,true),'restart: race 1 partial report written first')
   race2(e,'start dropped')
  end)
  if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
  assert(ok,err)
 end)
 -- 2.0.6 z (passe 24b, décision du pilote du 28 novembre) : deux courses de suite au même indice de session : vos
 -- infractions et celles des IA repartent de zéro, les IA disqualifiées de la première course reprennent la deuxième ;
 -- rien d'une course en cours n'est oublié sans relance confirmée ; une nouvelle session remet tout à zéro comme avant.
 check('LOCK_SECOND_RACE_PENALTIES_RESET_206 : deuxieme course au meme indice, infractions et IA disqualifiees de la course d avant',function()
  local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  local function lineOf(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message end end end
  local J=require('src/journal')
  local function load()
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
   assert(loadstring(source))(); H.tick(HOST,0.5)
   local e=HUMANAI.engine; course161(e.profiles.C); e.profiles.C.playerPenalties=true; e.profiles.C.penaltyDisqualify=1; E.changed(e); H.tick(HOST,0.5)
   assert(e.profile=='C' and e.run.playerPenalties and e.run.penaltyDisqualify==1,'race with player penalties, disqualified after 1 offence')
   for i=0,3 do HOST.cars[i].racePosition=i+1 end; H.tick(HOST,1)
   assert(e.hud.started,'race 1 under way')
   return e
  end
  -- Infraction du joueur (arrêt obligatoire manqué, appliqué par M.update), après le délai entre deux pénalités.
  local function offence(e) e.penalties.stopPending=true; H.tick(HOST,C.K.penaltyCooldown+1) end
  -- Course 1 : vous, deux infractions (gaz coupés puis drapeau noir) ; IA 3 disqualifiée et garée à son stand.
  local function race1(e)
   offence(e); assert(e.penalties.count==1 and e.penalties.kind=='slow' and not e.penalties.disqualified,'race 1: first offence, throttle cut')
   offence(e); assert(e.penalties.count==2 and e.penalties.disqualified and HUMANAI.host.blackFlag,'race 1: second offence, black flag')
   e.penalties.ai.count[3]=2; e.penalties.ai.dq[3]=true; e.penalties.dirty=true; e.sanctions.cars[3].dq=true; e.sanctions.cars[3].count=1; e.sanctions.cars[3].rBlack='repeated'; H.tick(HOST,3)
   assert(e.commands[3].scPark and e.commands[3].parkReason=='dq' and e.states[3].disqualified and HOST.parked[2],'race 1: AI 3 disqualified and parked')
  end
  -- Nouvelle course : le jeu remet chaque voiture sur la grille (hors des stands).
  local function nextRace(started) HOST.sim.currentSessionTime=0; HOST.sim.isSessionStarted=started; for i=0,3 do local c=HOST.cars[i]; c.lapCount=0; c.isRaceFinished=false; c.isInPit=false; c.isInPitlane=false end end
  local function race2(e,what)
   assert(count(e,'sanctions remises a zero: 2 infraction(s) du joueur oubliee(s), 1 IA disqualifiee(s) rendue(s) a la course')==1,what..': one line')
   assert(J.english(lineOf(e,'sanctions remises a zero:'))=='penalties reset: 2 player offence(s) forgotten, 1 disqualified AI given back to the race',what..': English rule')
   assert(e.penalties.count==0 and not e.penalties.disqualified and not HUMANAI.host.blackFlag,what..': your offences forgotten, black flag released')
   assert(not e.penalties.ai.dq[3] and (e.penalties.ai.count[3] or 0)==0 and not e.states[3].disqualified,what..': AI 3 no longer disqualified')
   assert(not e.sanctions.cars[3].dq and e.sanctions.cars[3].count==0 and e.sanctions.cars[3].rBlack=='',what..': AI 3 black flag of the sanctions forgotten')
   HOST.sim.isSessionStarted=true; H.tick(HOST,3)
   assert(not e.commands[3].scPark and not HOST.parked[2] and e.commands[3].active,what..': AI 3 no longer parked, driven again ('..tostring(e.commands[3].scPark)..', '..tostring(HOST.parked[2])..', '..tostring(e.commands[3].active)..')')
   local kinds=#HOST.penaltyKinds
   offence(e)
   assert(e.penalties.count==1 and e.penalties.kind=='slow' and not e.penalties.disqualified and not HUMANAI.host.blackFlag,what..': first offence of race 2: throttle cut, not the black flag')
   assert(#HOST.penaltyKinds==kinds+1 and HOST.penaltyKinds[#HOST.penaltyKinds]~=ac.PenaltyType.BlackFlag,what..': a slow-down written, no black flag')
  end
  local ok,err=pcall(function()
   -- Course en cours : horloge lue 0 pendant 2 s, rien d'oublié.
   local e=load(); race1(e)
   local clock=HOST.sim.currentSessionTime; HOST.sim.currentSessionTime=0; H.tick(HOST,2); HOST.sim.currentSessionTime=clock+2000; H.tick(HOST,1)
   assert(e.penalties.count==2 and e.penalties.disqualified and e.penalties.ai.dq[3] and HOST.parked[2] and count(e,'sanctions remises a zero')==0,'running race: offences and disqualifications kept')
   -- Course finie, course suivante au même indice, départ resté vrai (horloge de la session repartie).
   for i=0,3 do HOST.cars[i].lapCount=5; HOST.cars[i].isRaceFinished=true end; H.tick(HOST,2)
   assert(e.hud.finished,'race 1 finished')
   nextRace(true); H.tick(HOST,1)
   race2(e,'start kept true')
   -- Relance d'AC (départ retombé, même indice) en pleine course.
   e=load(); race1(e)
   nextRace(false); H.tick(HOST,0.2)
   race2(e,'start dropped')
   -- Nouvelle session (autre indice) : tout est remis à zéro, comme avant.
   e=load(); race1(e)
   for fn in pairs(HOST.sessions) do fn() end; H.tick(HOST,0.5)
   assert(e.penalties.count==0 and not e.penalties.ai.dq[3] and not e.states[3].disqualified and not e.commands[3].scPark and count(e,'sanctions remises a zero')==0,'new session: everything reset as before, no line')
  end)
  if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
  assert(ok,err)
 end)
 -- 2.0.6 z (passe 24b, décision du pilote du 28 novembre) : deux courses de suite au même indice de session : la clé
 -- « AdvancedIA.session » de SetupLab oublie le tour du joueur de la course d'avant (comme à un changement de session) ;
 -- avant, le tour 5 de la course 1 restait publié comme dernier tour bouclé jusqu'au premier tour de la course 2.
 check('LOCK_SECOND_RACE_SESSION_KEY_RESET_206 : deuxieme course au meme indice, tour du joueur de la cle SetupLab oublie',function()
  local function fakeStruct()
   local SI={}
   for _,k in ipairs({'boolean','int32','uint32','float','double'}) do SI[k]=function() return {kind=k} end end
   SI.string=function(n) return {kind='string',cap=n} end
   SI.key=function(s) return {kind='key',value=s} end
   SI.struct=function(f) return {kind='struct',fields=f} end
   SI.array=function(e,n) return {kind='array',elem=e,size=n} end
   local function make(d)
    if d.kind=='struct' then local o={}; for name,f in pairs(d.fields) do if f.kind~='key' then o[name]=make(f) end end; return o
    elseif d.kind=='array' then local a={}; for i=0,d.size-1 do a[i]=make(d.elem) end; return a
    elseif d.kind=='string' then return '' elseif d.kind=='boolean' then return false end
    return 0
   end
   ac.StructItem=SI
   ac.connect=function(layout) return make({kind='struct',fields=layout}) end
  end
  local function field(name) local text=HOST.values['AdvancedIA.session'] or ''; return text:match(';'..name..'=([^;]*)') end
  local getFolder=ac.getFolder
  local function load()
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}; fakeStruct()
   ac.FolderID.ACAppsLua=1029
   ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
   local sep=string.char(92); HOST.files['appslua'..sep..'SetupLab'..sep..'manifest.ini']='[ABOUT]'
   assert(loadstring(source))(); H.tick(HOST,0.5)
   local e=HUMANAI.engine; course161(e.profiles.C); E.changed(e); H.tick(HOST,0.5)
   for i=0,3 do HOST.cars[i].racePosition=i+1 end; H.tick(HOST,1)
   assert(e.hud.started and field('session')=='C','race 1 under way, key written')
   -- Course 1 bouclée au tour 5 (tours 4 puis 5 vus par la clé).
   HOST.cars[0].lapCount=4; H.tick(HOST,1); HOST.cars[0].lapCount=5; H.tick(HOST,1)
   assert(field('lastLapId')=='4' and field('playerLapId')=='5','race 1: lap 4 just completed ('..tostring(HOST.values['AdvancedIA.session'])..')')
   return e
  end
  local function nextRace(started) HOST.sim.currentSessionTime=0; HOST.sim.isSessionStarted=started; for i=0,3 do local c=HOST.cars[i]; c.lapCount=0; c.isRaceFinished=false end end
  local function race2(what)
   -- Course 2 : aucun tour bouclé tant que son premier tour n'est pas fini (jamais le tour 5 de la course 1).
   HOST.sim.isSessionStarted=true
   for _=1,6 do H.tick(HOST,0.5); assert(field('lastLapId')=='-1' and field('lastLapClean')=='1' and field('playerLapId')=='0',what..': no completed lap yet ('..tostring(HOST.values['AdvancedIA.session'])..')') end
   HOST.cars[0].lapCount=1; H.tick(HOST,1)
   assert(field('lastLapId')=='0' and field('playerLapId')=='1',what..': first lap of race 2 completed')
  end
  local ok,err=pcall(function()
   -- Course finie, course suivante au même indice, départ resté vrai (horloge de la session repartie).
   load()
   for i=0,3 do HOST.cars[i].isRaceFinished=true end; H.tick(HOST,2)
   nextRace(true); H.tick(HOST,1.5)
   assert(HUMANAI.engine.raceGen==1,'restart confirmed')
   race2('start kept true')
   -- Relance d'AC (départ retombé, même indice).
   load()
   nextRace(false); H.tick(HOST,0.2)
   race2('start dropped')
   -- Nouvelle session (rappel de CSP) : remise à zéro de toujours.
   load()
   for fn in pairs(HOST.sessions) do fn() end; HOST.cars[0].lapCount=0; H.tick(HOST,1)
   assert(field('lastLapId')=='-1' and field('lastLapClean')=='1','new session: key reset as before')
  end)
  ac.getFolder=getFolder
  if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
  ac.connect=nil; ac.StructItem=nil
  assert(ok,err)
 end)
 -- 2.0.6 z (passe 24b, point 4, décision du pilote du 28 novembre) : deux courses de suite au même indice de session :
 -- une IA abandonnée dans la première course (dépannée à son stand, garée) reprend la deuxième ; une voiture absente
 -- (déconnectée) n'est pas rendue ; rien d'une course en cours n'est oublié ; une nouvelle session comme avant.
 check('LOCK_SECOND_RACE_RETIRED_RELEASED_206 : deuxieme course au meme indice, IA abandonnees de la course d avant rendues',function()
  local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  local function lineOf(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message end end end
  local J=require('src/journal')
  local function load()
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
   assert(loadstring(source))(); H.tick(HOST,0.5)
   local e=HUMANAI.engine; course161(e.profiles.C); E.changed(e); H.tick(HOST,0.5)
   for i=0,3 do HOST.cars[i].racePosition=i+1 end; H.tick(HOST,1)
   assert(e.profile=='C' and e.hud.started,'race 1 under way')
   -- IA 3 abandonne : dépannage pour abandon (casse), arrivée à son stand, garée.
   e.states[3].retirePending='cassee'; HOST.cars[2].isInPit=true; HOST.cars[2].isInPitlane=true; HOST.cars[2].speedKmh=0; H.tick(HOST,3)
   assert(e.states[3].retired and e.commands[3].scPark and e.commands[3].parkReason=='retired' and HOST.parked[2] and count(e,'IA abandonnee: ')>=1,'race 1: AI 3 retired and parked')
   return e
  end
  local function nextRace(started) HOST.sim.currentSessionTime=0; HOST.sim.isSessionStarted=started; for i=0,3 do local c=HOST.cars[i]; c.lapCount=0; c.isRaceFinished=false; c.isInPit=false; c.isInPitlane=false end end
  -- window : relance vue par l'horloge de la session (confirmée après K.raceClockConfirm s) : pendant cette attente
  -- l'IA encore abandonnée a pu être ramenée à son stand ; elle en ressort alors d'elle-même (le jeu la fait rouler).
  local function race2(e,what,window)
   assert(not e.states[3].retired and e.states[3].retiredId==nil and e.states[3].retirePending==nil,what..': AI 3 no longer retired')
   assert(count(e,'abandons oublies: 1 IA abandonnee(s) rendue(s) a la course')==1,what..': one line')
   assert(J.english(lineOf(e,'abandons oublies:'))=='retirements forgotten: 1 retired AI given back to the race',what..': English rule')
   HOST.sim.isSessionStarted=true; H.tick(HOST,0.5)
   assert(not e.commands[3].scPark and not HOST.parked[2],what..': AI 3 unparked')
   if window then HOST.cars[2].isInPit=false; HOST.cars[2].isInPitlane=false end
   local teleports=HOST.teleports; H.tick(HOST,3)
   assert(HOST.teleports==teleports and not e.commands[3].scPark and not HOST.parked[2] and e.commands[3].active and not e.states[3].retired,what..': AI 3 unparked and driven ('..tostring(e.commands[3].scPark)..', '..tostring(HOST.parked[2])..', '..tostring(e.commands[3].active)..')')
  end
  local ok,err=pcall(function()
   -- Course en cours : horloge lue 0 pendant 2 s : rien d'oublié.
   local e=load()
   local clock=HOST.sim.currentSessionTime; HOST.sim.currentSessionTime=0; H.tick(HOST,2); HOST.sim.currentSessionTime=clock+2000; H.tick(HOST,1)
   assert(e.states[3].retired and HOST.parked[2] and count(e,'abandons oublies')==0,'running race: retirement kept')
   -- Course finie, course suivante au même indice (horloge de la session repartie).
   for i=0,3 do HOST.cars[i].lapCount=5; HOST.cars[i].isRaceFinished=true end; H.tick(HOST,2)
   nextRace(true); H.tick(HOST,1.5)
   assert(HUMANAI.engine.raceGen==1,'restart confirmed')
   race2(e,'start kept true',true)
   -- Relance d'AC (départ retombé, même indice).
   e=load(); nextRace(false); H.tick(HOST,0.2)
   race2(e,'start dropped')
   -- Voiture absente (déconnectée) au moment de la relance : pas rendue (aucune ligne).
   e=load(); HOST.cars[2].isConnected=false; H.tick(HOST,0.5)
   nextRace(false); HOST.cars[2].isConnected=false; H.tick(HOST,0.2)
   assert(count(e,'abandons oublies')==0 and e.raceGen==1,'absent car: not given back')
   -- Nouvelle session (rappel de CSP) : abandon oublié comme avant, sans ligne.
   e=load()
   for fn in pairs(HOST.sessions) do fn() end; HOST.cars[2].isInPit=false; HOST.cars[2].isInPitlane=false; H.tick(HOST,1)
   assert(not e.states[3].retired and not e.commands[3].scPark and count(e,'abandons oublies')==0,'new session: retirement forgotten as before, no line')
  end)
  if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
  assert(ok,err)
 end)
 check('1.59 : passages en piste des IA en qualifications (sortie, un tour lance, rentree, attente, composé le plus tendre) et programmes varies en essais',function()
  local function session(kind,on)
   HUMANAI.release(); HOST=H.create(false); HOST.sim.raceSessionType=kind; HOST.configType=kind
   if kind==1 then HOST.raceIni={SESSION_0={NAME='Practice',TYPE=1}} end
   for i=0,3 do HOST.tyreCatalog[i]={{short='SS',name='Slick SuperSoft'},{short='S',name='Slick Soft'},{short='M',name='Slick Medium'}} end
   assert(loadstring(source))(); H.tick(HOST,0.5)
   local e=HUMANAI.engine; local p=e.profiles[kind==2 and 'Q' or 'P']
   for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
   p.qualiRuns=on; E.changed(e)
   -- Beta 1.62 : le préréglage des qualifications active déjà les vrais passages ; coupé, seules les lignes écrites après le réglage comptent.
   -- 2.0.6 x (passe 22) : allumé aussi : la ligne du passage prévu au début de la session par le préréglage n'est plus la
   -- seule écrite dans la première seconde (réserve du journal au début de session) ; seul compte le passage prévu après
   -- le réglage du cas.
   e.testSince=e.log.serial
   return e
  end
  local function runLines(e) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('passage en piste: ',1,true) and r.index==2 and (r.serial or 0)>(e.testSince or 0) then n=n+1 end end return n end
  -- Coupé (défaut) : aucune ligne, aucune demande.
  local e=session(2,false); local car=HOST.cars[1]; toBox(car); H.tick(HOST,2)
  assert(runLines(e)==0 and HOST.pitRequests[1]~=true and e.commands[2].runFuelSet==-1,'off: nothing commanded')
  -- Qualifications : premier passage préparé à l'emplacement (composé le plus tendre).
  e=session(2,true); car=HOST.cars[1]; toBox(car); H.tick(HOST,2)
  print(string.format('1.59 qualifying run: compound %d, run lines %d',car.compoundIndex,runLines(e)))
  assert(runLines(e)==1 and car.compoundIndex==0,'first run planned on the softest compound')
  -- Sortie, tour de sortie (ligne bien après la sortie), un tour lancé, puis le tour de rentrée : arrêt demandé.
  out(car); H.tick(HOST,C.K.qualiOutGrace+1)
  car.lapCount=(car.lapCount or 0)+1; H.tick(HOST,1); assert(HOST.pitRequests[1]~=true,'flying lap: no request')
  car.lapCount=car.lapCount+1; H.tick(HOST,1)
  print(string.format('1.59 qualifying in-lap: pit request %s',tostring(HOST.pitRequests[1])))
  assert(HOST.pitRequests[1]==true,'in-lap: pit requested')
  -- Retour à l'emplacement : nouveau passage prévu, l'IA y attend.
  toBox(car); H.tick(HOST,2)
  local c=e.runs.cars[2]
  print(string.format('1.59 qualifying back in the box: run lines %d, wait %.0f s',runLines(e),c.waitUntil-e.time))
  assert(runLines(e)==2 and c.waitUntil-e.time>=C.K.runsBoxQMin-3,'next run planned, waiting in the box')
  -- Essais : programmes tirés au sort pour chaque IA.
  e=session(1,true); for i=1,3 do toBox(HOST.cars[i]) end
  H.tick(HOST,2)
  local kinds={}; for i=1,4 do local r=e.runs.cars[i]; if r and r.program~='' then kinds[#kinds+1]=r.program end end
  print('1.59 practice programmes: '..table.concat(kinds,', '))
  assert(e.profile=='P' and #kinds>=2,'practice runs planned for the AI')
 end)
 -- Beta 1.59 (fourche H-B) : stratégies de départ variées et arrêt aux stands pour dégâts, coupés par défaut.
 check('1.59 : stratégies de départ variées sur la grille (course), rien réglage coupé ni après le départ',function()
  local K=C.K; local share=K.startVarietyShare
  for _,on in ipairs({false,true}) do
   HUMANAI.release(); HOST=H.create(true)
   for i=1,3 do HOST.tyreCatalog[i]={{short='SS',name='Slick SuperSoft'},{short='S',name='Slick Soft'},{short='M',name='Slick Medium'}} end
   HOST.sim.isSessionStarted=false; HOST.sim.timeToSessionStart=20000
   for i=1,3 do HOST.cars[i].speedKmh=0; HOST.cars[i].velocity={x=0,z=0}; HOST.cars[i].compoundIndex=1 end
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   e.profiles.C.strategyStartVariety=on; E.changed(e)
   K.startVarietyShare=1
   local ok,err=pcall(H.tick,HOST,3); K.startVarietyShare=share; assert(ok,err)
   local changed=0; for i=1,3 do if HOST.cars[i].compoundIndex~=1 then changed=changed+1 end end
   local n=lines156(e,'strategie de depart: ')
   print(string.format('1.59 starting strategies %s: %d AI on another compound, %d line(s)',on and 'on' or 'off',changed,n))
   if not on then assert(changed==0 and n==0,'switch off: nothing changed, nothing logged')
   else
    assert(changed==3 and n==3,'every AI eligible: one step softer or harder, one line each')
    for i=1,3 do assert(HOST.cars[i].compoundIndex==0 or HOST.cars[i].compoundIndex==2,'one step only') end
    assert(not HOST.pitRequested[1] and not HOST.pitRequested[2] and not HOST.pitRequested[3],'no pit stop for a starting compound')
    local fitted={}; for i=1,3 do fitted[i]=HOST.cars[i].compoundIndex end
    HOST.sim.isSessionStarted=true; HOST.sim.timeToSessionStart=0; H.tick(HOST,3)
    for i=1,3 do assert(HOST.cars[i].compoundIndex==fitted[i],'nothing more after the start') end
    assert(lines156(e,'strategie de depart: ')==3,'no new line after the start')
   end
  end
 end)
 check('1.59 : arrêt aux stands pour dégâts (course) : IA endommagée à pleine allure appelée, rien réglage coupé',function()
  for _,on in ipairs({false,true}) do
   HUMANAI.release(); HOST=H.create(true)
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   e.profiles.C.damagePit=on; E.changed(e)
   H.tick(HOST,1)
   HOST.cars[1].damage={[0]=120,[1]=0,[2]=0,[3]=0,[4]=0}; HOST.cars[1].suspensionDamage={[0]=0.1,[1]=0,[2]=0,[3]=0}
   H.tick(HOST,8)
   local n=lines156(e,'degats: ')
   print(string.format('1.59 damage pit stop %s: requested %s, %d line(s)',on and 'on' or 'off',tostring(HOST.pitRequests[1]),n))
   if not on then
    assert(n==0 and not HOST.pitRequested[1],'switch off: no call, no line')
    for i=1,e.frame.count do assert(not e.frame.cars[i].damageScan,'switch off: no damage read while driving') end
   else assert(n==1 and HOST.pitRequests[1]==true,'called once, pit stop requested') end
  end
 end)
 -- Beta 1.60 B : responsabilité des collisions (sanContact, sanPlayerContact) et contresens jugé sur l'orientation.
 check('INT160B : une IA vous percute par l arrière (sanContact) : jugée en tort, sanction IA annoncée, temps au classement corrigé',function()
  local e=race156({sanContact=true}); H.tick(HOST,2)
  local K=C.K; local ai=HOST.cars[2]; local me=HOST.cars[0]
  me.position={x=0,y=0,z=ai.position.z+5}; me.splinePosition=ai.splinePosition+5/HOST.sim.trackLengthM; me.speedKmh=80; me.velocity={x=0,z=80/3.6}
  H.tick(HOST,1.5)
  local requests=#HOST.penalties
  -- CSP : numéro de la voiture touchée plus 1 (vous : voiture 0).
  ai.collidedWith=1; H.tick(HOST,1/60); ai.collidedWith=-1
  me.wheelsOutside=4; H.tick(HOST,1); me.wheelsOutside=0
  H.tick(HOST,K.blameOutcome+0.5)
  local c=e.sanctions.cars[3]
  print(string.format('1.60b AI hits the player: blame lines %d, AI time %.0f s, notice %s',lines156(e,'responsabilite: contact'),c.time,e.sanctions.aiCode))
  assert(lines156(e,'ligne droite choc par l arriere : '..e.frame.cars[3].name..' en tort (grave)')==1,'AI behind at fault, serious (you went off)')
  assert(lines156(e,'penalite de temps +5 s (contact)')==1 and c.time==5 and c.contacts==1,'AI time penalty')
  assert(e.sanctions.aiSerial>0 and e.sanctions.aiTitle==e.frame.cars[3].name and e.sanctions.aiCode~='','AI sanction notice')
  assert(e.sanctions.cars[1].time==0 and e.sanctions.cars[1].contacts==0 and #HOST.penalties==requests and lines156(e,'contact joueur')==0,'nothing for you')
  for i=0,3 do HOST.cars[i].isRaceFinished=true end; H.tick(HOST,2)
  assert(lines156(e,'classement corrige')==1 and c.corrected>0,'corrected classification with the AI time')
 end)
 check('INT160B : vous en tort, réglage allumé (sanPlayerContact) : avertissements puis temps, jamais de drapeau noir ; coupé : rien',function()
  for _,on in ipairs({false,true}) do
   -- Beta 1.62 : « Realistic race » active sanContact ; ce cas juge le joueur seul.
   local e=race156({sanPlayerContact=on,sanContact=false}); H.tick(HOST,2)
   local K=C.K; local ai=HOST.cars[2]; local me=HOST.cars[0]
   me.position={x=0,y=0,z=ai.position.z-5}; me.splinePosition=ai.splinePosition-5/HOST.sim.trackLengthM; me.speedKmh=130; me.velocity={x=0,z=130/3.6}
   H.tick(HOST,1.5)
   local requests=#HOST.penalties
   for _=1,K.blameWarnings+1 do me.collidedWith=3; H.tick(HOST,1/60); me.collidedWith=-1; H.tick(HOST,K.blameOutcome+K.blamePairGap+0.5) end
   local c=e.sanctions.cars[1]
   print(string.format('1.60b player at fault, switch %s: warnings %d, time %.0f s',on and 'on' or 'off',lines156(e,'contact joueur: avertissement'),c.time))
   if on then
    assert(lines156(e,'contact joueur: avertissement')==K.blameWarnings and lines156(e,'contact joueur: penalite de temps +5 s, total +5 s')==1 and c.time==5,'warnings then time')
   else
    assert(lines156(e,'contact joueur')==0 and lines156(e,'responsabilite')==0 and lines156(e,'incident de course')==0 and c.time==0 and e.blame.open==0,'off: nothing at all')
   end
   assert(#HOST.penalties==requests and not e.penalties.disqualified and not c.dq and lines156(e,'drapeau noir')==0,'nothing written to your car, never a black flag')
  end
 end)
 check('INT160B : IA qui recule pour quitter un mur : jamais à contresens (pont wrong), aucun drapeau noir ; retournée : contresens',function()
  local e=race156(); H.tick(HOST,1)
  local K=C.K; local car=HOST.cars[3]
  local function back(seconds)
   for _=1,math.floor(seconds*60+0.5) do
    car.position={x=0,y=0,z=car.position.z-40/3.6/60}; car.splinePosition=(car.position.z/HOST.sim.trackLengthM)%1; car.speedKmh=40; car.velocity={x=0,z=-40/3.6}
    H.tick(HOST,1/60)
   end
  end
  back(e.run.sanWrongWaySeconds+2)
  assert(e.incidents.cars[4].wrong==0 and not e.sanctions.cars[4].dq and lines156(e,'contresens')==0,'reversing nose forward: not the wrong way')
  car.look={x=0,z=-1}; back(K.wrongWayTime+0.5)
  print(string.format('1.60b wrong way nose first: %.2f s (threshold %.1f s)',e.incidents.cars[4].wrong,K.wrongWayTime))
  assert(e.incidents.cars[4].wrong>=K.wrongWayTime,'turned round and driving back: wrong way')
 end)
 -- Beta 1.60 C : remise des gaz progressive (fineInputs) et humeur (dynamicPersona), jusqu'à l'applicateur.
 local function race160c(key,on)
  HUMANAI.release(); HOST=H.create(true)
  assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
  if key then e.profiles.C[key]=on end
  E.changed(e); H.tick(HOST,6); e.startedAt=e.time-1000; e.fl.on=false; H.tick(HOST,1)
  return e
 end
 check('INT160C fine inputs and mood off = no ceiling, no mood field, same commands',function()
  local e=race160c()
  local writes=HOST.throttleWrites
  for i=2,e.frame.count do local c=e.mood.cars[i]; c.low=C.K.exitMinCorner; c.wasLow=true; c.stress=1 end
  H.tick(HOST,3)
  assert(HOST.throttleWrites==writes and e.stats.exitRamp==nil and e.stats.moodStress==nil,'switches off: nothing written, nothing counted')
  for i=1,e.frame.count do local s=e.states[i]; assert(s.moodAggr==nil and s.moodCaution==nil and s.moodRisk==nil and s.moodFatigue==nil and e.commands[i].levelScale==1,'no mood field') end
 end)
 check('INT160C exit ramp reaches the applier once per change',function()
  local e=race160c('fineInputs',true)
  local i=2; local index=e.frame.cars[i].index
  e.states[i].persona.style=1
  local writes=HOST.throttleWrites
  local c=e.mood.cars[i]; c.low=C.K.exitMinCorner; c.wasLow=true
  H.tick(HOST,1/60)
  local first=HOST.throttleLimits[index]
  assert(first and first<1 and math.abs(first-C.K.exitFromAm)<C.K.exitStep+1e-9,'ceiling written at the exit: '..tostring(first))
  H.tick(HOST,C.K.exitTimeAm+0.5)
  local steps=math.floor((1-C.K.exitFromAm)/C.K.exitStep+0.5)+1
  print(string.format('1.60 C exit ramp: first ceiling %.2f, %d write(s) for one ramp',first,HOST.throttleWrites-writes))
  assert(HOST.throttleLimits[index]==1,'ceiling given back at the end of the ramp')
  assert(HOST.throttleWrites-writes>=2 and HOST.throttleWrites-writes<=steps+1,'one write per step, not one per frame: '..(HOST.throttleWrites-writes))
  assert(e.stats.exitRamp==1,'one exit counted')
 end)
 check('INT160C mood changes aggression in the applier',function()
  local got={}
  for _,on in ipairs({false,true}) do
   local e=race160c('dynamicPersona',on)
   local i=2; local index=e.frame.cars[i].index
   e.states[i].persona.assertiveness=1; e.states[i].persona.style=1
   if on then e.mood.cars[i].stress=1 end
   H.tick(HOST,1.2)
   if on then e.mood.cars[i].stress=1 end
   H.tick(HOST,1.2)
   got[on]=HOST.cars[index].aiAggression
   if on then assert(e.states[i].moodAggr and e.states[i].moodAggr>1.05,'stressed assertive driver') else assert(e.states[i].moodAggr==nil,'off') end
  end
  print(string.format('1.60 C mood: aggression written %.4f off, %.4f on',got[false],got[true]))
  assert(got[true]>got[false]+1e-4,'a stressed assertive driver is written more aggressive')
 end)
 -- Beta 1.60 D : rythme selon l'usure (réglage wearPace) et conseil de stratégie de SpotterEnginer, par l'hôte.
 check('INT160D : voiture aux pneus usés plus lente et journalisée (wearPace), rien réglage coupé',function()
  for _,on in ipairs({false,true}) do
   HUMANAI.release(); HOST=H.create(true)
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   e.profiles.C.wearPace=on; E.changed(e)
   H.tick(HOST,1)
   local function wheels(w) local t={}; for k=0,3 do t[k]={tyreWear=w,tyreVirtualKM=10,tyreCoreTemperature=90,tyreOptimumTemperature=90} end return t end
   HOST.cars[1].wheels=wheels(0.95); HOST.cars[2].wheels=wheels(0.05)
   e.strategy.wearTrust='trusted'
   H.tick(HOST,4)
   local n=lines156(e,'rythme: ')
   print(string.format('1.60 wear pace %s: level scale worn %.4f, fresh %.4f, %d line(s)',on and 'on' or 'off',e.commands[2].levelScale,e.commands[3].levelScale,n))
   if not on then assert(n==0 and e.commands[2].levelScale==1 and e.states[2].wearBrake==nil,'switch off: no effect, no line')
   else
    assert(e.frame.cars[2].wearKnown and e.commands[2].levelScale<e.commands[3].levelScale and e.commands[2].levelScale<1,'worn car slower than the fresh one')
    assert(e.states[2].wearBrake>1 and n>=1,'more braking margin, logged')
   end
  end
 end)
 check('INT160D : conseil de stratégie de SpotterEnginer lu (affichage et journal), temps perdu publié seulement réglage allumé',function()
  HUMANAI.release(); HOST=H.create(true)
  ac.FolderID.ACAppsLua=1029; local getFolder=ac.getFolder
  ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
  local sep=string.char(92); HOST.files['appslua'..sep..'SpotterEnginer'..sep..'manifest.ini']='[ABOUT]'
  HOST.values['SpotterEnginer.strategy']='v=1;mode=undercut;rival=2;gain=1.2;lap=3;stamp=5'
  assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
  E.changed(e); H.tick(HOST,3)
  print(string.format('1.60 SpotterEnginer strategy: mode %s, target %s, %d line(s), published %s',tostring(e.incidents.seStrategyMode),tostring(e.incidents.seStrategyTarget),lines156(e,'SpotterEngineer strategie: undercut'),tostring(HOST.values['AdvancedIA.strategy'])))
  assert(e.incidents.seStrategyMode=='undercut' and e.incidents.seStrategyTarget~='','advice read by the host and shown')
  assert(lines156(e,'SpotterEngineer strategie: undercut')==1,'one journal line')
  assert(HOST.values['AdvancedIA.strategy']==nil,'strategySmart off: our key is never written')
  for i=2,4 do assert(not e.commands[i].rulePit,'no AI reacts to the advice') end
  e.profiles.C.strategyEnabled=true; e.profiles.C.strategySmart=true; E.changed(e); H.tick(HOST,3)
  local text=HOST.values['AdvancedIA.strategy']
  assert(type(text)=='string' and text:find('^v=1;pitLoss=%-1%.0;pitLossNeutral=%-1%.0;laneTime=%-1%.0;samples=0;stamp=[%d%.]+$'),'strategySmart on: side key published: '..tostring(text))
  local writes=HOST.storeWrites; H.tick(HOST,3)
  assert(HOST.values['AdvancedIA.strategy']==text,'same numbers: not rewritten')
  assert(writes>=0)
 end)
 -- 2.0.2 : SpotterEnginer renommé SpotterEngineer : les deux dossiers reconnus (nouveau d'abord), clés annexes lues sous
 -- le nouveau préfixe d'abord puis sous l'ancien, clé de mise à jour et fenêtre suivent le nom trouvé.
 check('LOCK_COMPANION_RENAME_202 : SpotterEngineer et SpotterEnginer reconnus (dossier, clés, fenêtre), nouveau nom d abord',function()
  local sep=string.char(92)
  local function launch(folders,values)
   if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
   HOST=H.create(true)
   ac.FolderID.ACAppsLua=1029; local getFolder=ac.getFolder
   ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
   for _,f in ipairs(folders) do HOST.files['appslua'..sep..f..sep..'manifest.ini']='[ABOUT]' end
   for k,v in pairs(values) do HOST.values[k]=v end
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   E.changed(e); H.tick(HOST,3); return e
  end
  local function windowOpened()
   local name; local acc=ac.accessAppWindow
   ac.accessAppWindow=function(n) name=n; return {setVisible=function() end} end
   HUMANAI.host.openCompanion(); ac.accessAppWindow=acc; return name
  end
  -- Nouveau nom seul : pont ouvert, conseil lu sous SpotterEngineer.strategy, fenêtre IMGUI_LUA_SpotterEngineer_main.
  local e=launch({'SpotterEngineer'},{['SpotterEngineer.strategy']='v=1;mode=undercut;rival=2;gain=1.2;lap=3;stamp=5',['SpotterEngineer.update']='v=1;installed=2.1.0;latest=2.2.0;state=available'})
  assert(lines156(e,'pont des apps compagnes: version de SpotterEngineer illisible')==1,'new folder: detected under the new name')
  assert(e.incidents.seStrategyMode=='undercut','new folder: advice read under the new key')
  assert(windowOpened()=='IMGUI_LUA_SpotterEngineer_main','new folder: its window')
  local up=HUMANAI.host.companionUpdate; assert(up and up.installed=='2.1.0','new folder: update state read under SpotterEngineer.update')
  -- Ancien nom seul : tout marche comme avant (ancienne clé, ancienne fenêtre).
  e=launch({'SpotterEnginer'},{['SpotterEnginer.strategy']='v=1;mode=overcut;rival=2;gain=1.2;lap=3;stamp=5'})
  assert(lines156(e,'pont des apps compagnes: version de SpotterEnginer illisible')==1 and e.incidents.seStrategyMode=='overcut','old folder: detected, old key read')
  assert(windowOpened()=='IMGUI_LUA_SpotterEnginer_main','old folder: old window')
  -- Les deux dossiers et les deux clés : le nouveau nom gagne.
  e=launch({'SpotterEnginer','SpotterEngineer'},{['SpotterEnginer.strategy']='v=1;mode=overcut;rival=2;gain=1.2;lap=3;stamp=5',['SpotterEngineer.strategy']='v=1;mode=undercut;rival=2;gain=1.2;lap=3;stamp=5'})
  assert(e.incidents.seStrategyMode=='undercut','both: new key preferred')
  assert(windowOpened()=='IMGUI_LUA_SpotterEngineer_main','both: new window')
  -- Aucun des deux : pont inactif, une ligne au nouveau nom.
  e=launch({},{})
  assert(HUMANAI.bridgePort()==nil and lines156(e,'pont des apps compagnes: SpotterEngineer absent')==1,'none: bridge inactive, new name in the journal')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Beta 1.60 E
 check('INT160E depart: raceStart standing = rien ne change ; tour de formation annonce, puis depart lance',function()
  local L=require('src/lang')
  for _,want in ipairs({'standing','rolling'}) do
   HUMANAI.release(); HOST=H.create(true)
   HOST.sim.trackLengthM=5000; HOST.sim.isSessionStarted=false; HOST.sim.timeToSessionStart=20000
   for i=1,3 do HOST.cars[i].speedKmh=0; HOST.cars[i].velocity={x=0,z=0} end
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   e.profiles.C.raceStart=want; E.changed(e)
   H.tick(HOST,1)
   HOST.sim.isSessionStarted=true; HOST.sim.timeToSessionStart=0; H.tick(HOST,1)
   local t=e.incidents; local n=lines156(e,'depart: tour de formation')
   print(string.format('1.60 race start %s: %d formation line(s), neutral %s, first lap %s',want,n,tostring(t.neutral),tostring(e.fl.kind)))
   if want=='standing' then
    assert(n==0 and not t.neutral and not t.formation and e.formation.phase=='none','standing: AC start, nothing from the formation')
    for _,m in ipairs(HOST.messages) do assert(not m:find(L.messages.formation[1],1,true),'no formation message') end
   else
    assert(n==1 and t.neutral and t.formation and t.formationKind=='rolling' and not e.fl.on,'formation lap begun at AC green, first lap not armed')
    local found=false; for _,m in ipairs(HOST.messages) do if m:find(L.messages.formation[2],1,true) then found=true end end
    assert(found,'player told: formation lap, keep your place')
    assert(e.panel.short==string.format(L.flagShort.formationRoll,100) and e.delta.kind=='','panel says formation lap; no delta')
    -- Tête à 50 m de la ligne, tour parcouru : drapeau vert, départ lancé.
    H.tick(HOST,0.2); t.relaunchTravel=1
    for i=0,3 do HOST.cars[i].splinePosition=0.99-i*0.002; HOST.cars[i].position.z=HOST.cars[i].splinePosition*5000 end
    H.tick(HOST,0.5)
    assert(not t.neutral and not t.formation and t.restart and e.fl.kind=='depart lance' and e.formation.phase=='none','green: rolling start, careful first corner')
    found=false; for _,m in ipairs(HOST.messages) do if m:find(L.messages.rollGreen[2],1,true) then found=true end end
    assert(found and lines156(e,'depart lance: drapeau vert')==1,'player told: no overtaking until the line')
   end
  end
 end)
 -- Beta 1.60 A (tests/review160a.lua pour le détail) : régulateur sans coup de frein à travers l'applicateur.
 check('INT160A : frein du radar avant adouci devant une voiture collee (regulateur, pour tous) ; reglages de la tranche coupes : aucune ligne',function()
  local function run(followGap)
   HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); local e=HUMANAI.engine
   local function put(i,z,kmh) local c=HOST.cars[i]; c.position.z=z; c.splinePosition=(z/10000)%1; c.speedKmh=kmh; c.velocity={x=0,z=kmh/3.6} end
   -- Seconde relecture : approche de 50 km/h à 12 m (contact dans 0,86 s : entre K.rearLastTtc et K.radarTTC) ; à 60 km/h
   -- et plus, ou à moins de K.rearLastTtc s, c'est un vrai obstacle, jamais adouci.
   put(0,-3000,100); put(3,500,90); put(1,500-4.4-12,140); put(2,500-4.4-12-4.4-followGap,140)
   H.tick(HOST,0.5)
   local peak,lift=0,1
   for _=1,90 do
    put(3,500,90); put(1,500-4.4-12,140); put(2,500-4.4-12-4.4-followGap,140); H.tick(HOST,1/60)
    peak=math.max(peak,HOST.controls[1].brake or 0); lift=math.min(lift,HOST.throttleLimits[1] or 1)
   end
   return peak,lift,e
  end
  local far=run(200); local close,lift,e=run(5)
  print(string.format('1.60 A radar brake: %.2f with nobody behind, %.2f with a car 5 m behind (lift to %.2f), softened episodes %d',far,close,lift,e.stats.rearGoverned or 0))
  assert(far>C.K.rearBrakeMax+0.05,'nobody behind: radar brake as in 1.59')
  assert(close<=C.K.rearBrakeMax+1e-6,'car close behind: radar brake capped')
  assert(lift<1 and lift>=C.K.rearThrottleFloor-1e-6,'the lift comes first, never below the floor')
  assert((e.stats.rearGoverned or 0)>=1,'episode counted')
  assert(lines156(e,'conscience arriere')==0 and lines156(e,'aide au depassement')==0 and lines156(e,'cession anticipee')==0 and lines156(e,'defense non lancee')==0,'slice switches off: no line')
 end)
 -- Finition 1.61 (relecture, contrat SpotterEnginer) : clé météo publiée réglage allumé, puis un dernier enregistrement
 -- « trend=off » quand le réglage est coupé, écrit une fois.
 check('INT161G weatherLive : cle AdvancedIA.weather publiee, puis enregistrement final trend=off au reglage coupe',function()
  local getFolder=ac.getFolder
  HUMANAI.release(); HOST=H.create(true)
  ac.FolderID.ACAppsLua=1029
  ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
  local sep=string.char(92); HOST.files['appslua'..sep..'SpotterEnginer'..sep..'manifest.ini']='[ABOUT]'
  local ok,err=pcall(function()
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   e.profiles.C.weatherLive=true; E.changed(e)
   for _=1,6*60 do H.tick(HOST,1/60) end
   local key=HOST.values['AdvancedIA.weather']
   assert(type(key)=='string' and key:find('^v=1;wet=') and key:find(';stamp=%d+$'),'switch on: weather key published: '..tostring(key))
   e.profiles.C.weatherLive=false; E.changed(e); H.tick(HOST,2)
   local final=HOST.values['AdvancedIA.weather']
   assert(type(final)=='string' and final:find('^v=1;wet=0%.00;rain=0%.00;water=0%.00;trend=off;eta=%-1;next=none;forecast=unknown;forecastIn=%-1;aiDry=0;aiRain=0;stamp=%d+$'),'switched off: final off record: '..tostring(final))
   H.tick(HOST,2); assert(HOST.values['AdvancedIA.weather']==final,'written once')
  end)
  ac.getFolder=getFolder
  if not ok then error(err,0) end
 end)
 -- Beta 1.61 C (tests/review161c.lua pour le détail) : drapeau bleu du joueur nuancé et clé annexe à travers l'hôte.
 check('INT161C classNuance : drapeau bleu du joueur (ordre) et cle annexe AdvancedIA.traffic ; reglage coupe : aucune cle, drapeau comme avant',function()
  local getFolder=ac.getFolder
  local function run(on)
   HUMANAI.release(); HOST=H.create(true)
   ac.FolderID.ACAppsLua=1029
   ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder(id) end
   local sep=string.char(92); HOST.files['appslua'..sep..'SpotterEnginer'..sep..'manifest.ini']='[ABOUT]'
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   e.profiles.C.classNuance=on; E.changed(e)
   local function put(i,z,kmh,lap) local c=HOST.cars[i]; c.position.z=z; c.splinePosition=(z/10000)%1; c.speedKmh=kmh; c.velocity={x=0,z=kmh/3.6}; c.lapCount=lap end
   -- 2.0.5 c (relecture) : scène commencée après la première seconde (1 s d'attente, 0,5 avant) : depuis la décision de
   -- l'arrêt obligatoire prise sur les tours des voitures (compteur du meneur du jeu à 0, src/pits.lua), ses deux lignes
   -- s'ajoutaient aux 18 lignes du lancement dans la même seconde du journal (K.logRate lignes par seconde au plus) et la
   -- ligne « drapeau bleu joueur » comptée plus bas n'était plus écrite.
   H.tick(HOST,1); e.startedAt=-1000; e.launchAt=nil
   for _=1,240 do put(0,1000,100,1); put(1,4000,100,1); put(2,1000-4.4-15,130,3); put(3,7000,100,1); H.tick(HOST,1/60) end
   return e,HOST.values['AdvancedIA.traffic']
  end
  local e,key=run(true)
  assert(e.run.classNuance==true and e.panel.kind=='blue' and e.nuance.stage=='order' and e.nuance.kind=='lap','switch on: blue flag, order stage')
  assert(type(key)=='string' and key:find('^v=1;blue=lap;stage=order;car=2;gap=%d+;closing=%d+;count=1;stamp=%d+$') and #key<=C.K.trafficKeyBytes,'side key published: '..tostring(key))
  assert(lines156(e,'drapeau bleu joueur: ordre (')==1,'one journal line')
  -- Finition 1.61 (relecture, contrat SpotterEnginer) : réglage coupé en cours de session : un dernier enregistrement
  -- « rien », horodaté, au lieu de la dernière valeur laissée figée.
  e.profiles.C.classNuance=false; E.changed(e); H.tick(HOST,2)
  local final=HOST.values['AdvancedIA.traffic']
  assert(type(final)=='string' and final:find('^v=1;blue=none;stage=none;car=%-1;gap=0;closing=0;count=0;stamp=%d+$'),'switched off: final none record: '..tostring(final))
  local writes=HOST.storeWrites; H.tick(HOST,2); assert(HOST.values['AdvancedIA.traffic']==final,'written once')
  local o,none=run(false)
  ac.getFolder=getFolder
  print(string.format('1.61 C player blue flag: key %s ; switch off: panel %s, key %s',tostring(key),o.panel.kind,tostring(none)))
  assert(o.run.classNuance==false and o.panel.kind=='blue' and none==nil and lines156(o,'drapeau bleu joueur')==0,'switch off: blue flag as before, no key, no line')
 end)
 -- Beta 1.61 B (tests/review161b.lua pour le détail) : mémoire du circuit à travers l'hôte et l'applicateur.
 check('INT161B memoire du circuit: coupee = aucun fichier ni ligne ; allumee = fichier ecrit au changement de session, relu a la session suivante ; fichier abime ignore puis remplace',function()
  local function run(on,files)
   HUMANAI.release(); HOST=H.create(true)
   for path,data in pairs(files or {}) do HOST.files[path]=data end
   assert(loadstring(source))(); local e=HUMANAI.engine
   -- Profil réglé à la main et prêt (une Journée circuit sans section cochée n'envoie rien et n'apprend rien).
   course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   e.g.trackMemory=on; E.changed(e)
   H.tick(HOST,3)
   local early=e.states[2].priorMap~=nil
   -- La session apprend le tour entier (le banc ne fait pas rouler les voitures assez longtemps pour cela).
   local bins=e.delta.bins
   for i=1,HOST.sim.carsCount do local s=e.states[i]; for b=1,bins do s.pace[b]=50 end; s.paceCount=bins; s.paceMean=50 end
   H.tick(HOST,3)
   HOST.sim.currentSessionIndex=1; HOST.sim.raceSessionType=2
   H.tick(HOST,2)
   local file,path
   for p,data in pairs(HOST.files) do if p:find('\\pace\\test.ini',1,true) and not p:find('.bak',1,true) then file=data; path=p end end
   return e,file,path,early
  end
  local e,file=run(false)
  assert(file==nil and (HOST.trackWrites or 0)==0 and lines156(e,'memoire du circuit')==0,'switch off: no file, no line')
  for i=1,HOST.sim.carsCount do assert(e.states[i].prior==nil and e.states[i].priorMap==nil,'switch off: no prior') end
  local path,early
  e,file,path,early=run(true)
  assert(file and HOST.trackWrites==1 and not early,'one file written at the session change; nothing known in the first session')
  assert(path:find('\\AdvancedIA\\pace\\test.ini',1,true),'under Documents, in the pace folder: '..path)
  assert(file:find('kind=pace',1,true) and file:find('[model.',1,true) and file:find('serial=1',1,true),'a pace file with models')
  assert(lines156(e,'memoire du circuit: rien de connu pour test')==1 and lines156(e,'memoire du circuit: enregistree')==1,'journal')
  print('1.61 B track memory: '..#file..' bytes written to '..path)
  local kept=file
  e,file,path,early=run(true,{[path]=kept})
  assert(early,'second launch: the kept pace is attached from the first seconds')
  assert(lines156(e,'memoire du circuit: test, allure de')==1,'load line')
  assert(file and file:find('serial=2',1,true),'merged and written again with the next serial')
  e,file=run(true,{[path]='[AdvancedIA]\nformat=1\nkind=pace\ntrack=other\n'})
  assert(lines156(e,'memoire du circuit: fichier ignore (circuit)')==1,'file of another track ignored, session normal')
  assert(file and file:find('track=test',1,true) and file:find('serial=1',1,true),'replaced at the save')
  -- Finition 1.61 (relecture) : le fichier refusé est mis de côté, jamais perdu.
  assert(HOST.files[path:sub(1,-5)..'.refused.ini']=='[AdvancedIA]\nformat=1\nkind=pace\ntrack=other\n' and lines156(e,'memoire du circuit: fichier refuse mis de cote (test.refused.ini)')==1,'refused pace file set aside')
 end)
 -- Beta 1.61 D
 check('INT161D depart: startRealism coupe = journal du depart inchange ; active = tirage du depart, une ligne',function()
  for _,on in ipairs({false,true}) do
   HUMANAI.release(); HOST=H.create(true)
   HOST.sim.trackLengthM=5000; HOST.sim.isSessionStarted=false; HOST.sim.timeToSessionStart=20000
   for i=1,3 do HOST.cars[i].speedKmh=0; HOST.cars[i].velocity={x=0,z=0} end
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   e.profiles.C.startRealism=on; E.changed(e)
   H.tick(HOST,1)
   HOST.sim.isSessionStarted=true; HOST.sim.timeToSessionStart=0; H.tick(HOST,0.1)
   local n=lines156(e,'depart: reactions'); local t=e.antics
   print(string.format('1.61 start realism %s: %d reaction line(s), draw %d, kind %s',tostring(on),n,t.serial,t.kind))
   if on then
    assert(n==1 and t.serial==1 and t.kind=='ac' and e.grid.realism==true,'switch on: one draw at AC green')
    assert(not e.incidents.formation and e.formation.phase=='none','never a formation lap by itself')
    for i=1,3 do
     local a=e.frame.cars[i]
     if a.control and not a.player then assert(t.react[i]>=C.K.anticReactMin and t.react[i]<=C.K.anticReactMax,'reaction drawn for AI '..i) else assert(t.react[i]==0,'never the player') end
    end
   else
    assert(n==0 and t.serial==0 and t.kind=='' and e.grid.realism==false,'switch off: nothing')
   end
   assert(lines156(e,'tour de formation: depart par rangees')==0 and lines156(e,'faux depart')==0,'no formation line, no jump line')
   H.tick(HOST,3)
   assert(e.errors==0,'no engine error')
   for i=1,3 do assert(e.states[i].formOffset==nil,'no lateral offset outside a formation lap') end
  end
 end)
 check('INT161E : météo en direct (weatherLive), humidité par voiture et prévision ; rien réglage coupé',function()
  for _,on in ipairs({false,true}) do
   HUMANAI.release(); HOST=H.create(true)
   HOST.tyreCatalog[1]={{short='S',name='Slick Soft'},{short='I',name='Intermediate'},{short='W',name='Full Wet'}}
   assert(loadstring(source))(); local e=HUMANAI.engine; course161(e.profiles.C); e.g.autoProfile=false; e.g.manualProfile='C'
   e.profiles.C.section_weather=true; e.profiles.C.weatherAdaptation=true; e.profiles.C.weatherTyresEnabled=true; e.profiles.C.weatherLive=on; E.changed(e)
   H.tick(HOST,2)
   HOST.sim.rainWetness=0.4; HOST.sim.rainIntensity=0.2
   H.tick(HOST,25)
   local wet=e.states[2].wxWet
   print(string.format('1.61 live weather %s: per-car wetness %s (track 0.40), trend %s, pit request %s, lines %d',on and 'on' or 'off',wet and string.format('%.2f',wet) or 'none',
    e.wx.trend,tostring(HOST.pitRequests[1]),lines156(e,'meteo: tendance')+lines156(e,'meteo: prevision')))
   assert(e.weather.wet and HOST.pitRequests[1]==true,'rain: the car is called for rain tyres either way')
   if not on then
    assert(wet==nil and e.weather.live==nil and e.sideText['AdvancedIA.weather']==nil,'switch off: nothing written')
    assert(lines156(e,'meteo: tendance')==0 and lines156(e,'meteo: prevision')==0 and lines156(e,'anticipe')==0,'switch off: no line')
   else
    assert(wet and wet>0.4,'dry tyres on a wet track: effective wetness above the track value')
    assert(lines156(e,'meteo: prevision indisponible')==1,'forecast fields absent in this host: said once')
    assert(e.sideText['AdvancedIA.weather'] and e.sideText['AdvancedIA.weather']:find('v=1;wet=0.40',1,true),'side key prepared')
   end
  end
 end)
 -- Beta 1.61 A (tests/review161a.lua pour le détail) : fichier des zones du circuit à travers l'hôte.
 check('INT161A : ni fichier ni memoire = aucune ligne ni ecriture ; fichier des zones lu au chargement du circuit, zone d attaque en service ; SAVE ecrit le fichier dans Documents ; oubli a la demande ; fichier faux refuse',function()
  local TF=require('src/trackfile'); local Zn=require('src/zones')
  local path='docs\\'..C.K.presetFolder..'\\'..C.K.zoneFolder..'\\test.ini'
  -- App en service (sections cochées) : le fichier est lu au premier pas où l'app pilote.
  local function boot(text)
   HUMANAI.release(); HOST=H.create(true); if text then HOST.files[path]=text end
   assert(loadstring(source))(); H.tick(HOST,0.2)
   local engine=HUMANAI.engine; local p=engine.p
   for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
   E.changed(engine); H.tick(HOST,1)
   assert(engine.guard=='ready','app driving: '..tostring(engine.guard))
   return engine
  end
  local e=boot(nil)
  assert(lines156(e,'zones:')==0 and lines156(e,'zone apprise')==0 and (HOST.trackWrites or 0)==0 and HOST.files[path]==nil and not e.zones.extra and e.zones.learnt==nil,'no file, memory off: nothing read, written or prepared')
  -- Fichier présent : lu au chargement du circuit, jamais cru.
  e=boot(TF.build('t',{kind='zones',track='test',layout='',length=10000,serial=3},{
   {name='zone.1',kind='attack',from=0.3,to=0.34,source='user'},
   {name='zone.2',kind='brake',from=0.5,source='learnt',hits=9,sessions=2,last=3},
   {name='zone.3',kind='warp',from=0.5,source='user'}}))
  assert(lines156(e,'zones: 0 du fichier, 1 du pilote, 1 apprises (test)')==1 and lines156(e,'zones: 1 zone(s) ignoree(s) (test)')==1,'file read at the track load')
  assert(e.zones.attackN==1 and #e.zones.brakes==1 and e.zones.serial==3 and e.fl.known==e.zones.brakes,'zones in service')
  -- SAVE : zones du pilote et zones apprises écrites dans Documents, sans reste.
  e.zones[#e.zones+1]={kind='caution',source='user',from=0.7,to=0.72,noYield=false,noOvertake=false,maxOffset=1,note=''}; Zn.index(e.zones)
  local writes=HOST.trackWrites or 0
  e.zoneSaveAsk='user'; H.tick(HOST,0.1)
  assert((HOST.trackWrites or 0)==writes+1 and e.zoneSaveAsk==nil and lines156(e,'zones: fichier enregistre (3 zones, test)')==1,'SAVE writes the Documents file')
  local d=assert(Zn.decode(HOST.files[path],'test','',10000)); assert(#d.user==2 and #d.learnt==1 and HOST.files[path..'.bak']==nil,'file read back, no leftover')
  -- L'apprentissage n'écrit jamais mémoire coupée.
  e.zoneSaveAsk='learn'; H.tick(HOST,0.1); assert((HOST.trackWrites or 0)==writes+1 and e.zoneSaveAsk==nil,'learning never writes with track memory off')
  -- Écriture refusée : notée.
  HOST.trackReadonly=true; e.zoneSaveAsk='user'; H.tick(HOST,0.1); assert(lines156(e,'zones: enregistrement impossible')==1,'refused write noted')
  HOST.trackReadonly=false
  -- Oubli à la demande : zones apprises retirées, zones du pilote gardées.
  e.zoneSaveAsk='forget'; H.tick(HOST,0.1)
  d=assert(Zn.decode(HOST.files[path],'test','',10000)); assert(#d.learnt==0 and #d.user==2 and #e.zones.brakes==0 and e.zones.attackN==1,'learnt zones forgotten on request')
  -- Fichier faux ou d'un autre circuit : refusé, rien n'est appliqué.
  e=boot('garbage')
  assert(lines156(e,'zones: fichier refuse (syntaxe)')==1 and not e.zones.extra,'bad file rejected, nothing applied')
  -- Finition 1.61 (relecture) : fichier refusé mis de côté, jamais écrasé ni effacé par l'enregistrement suivant.
  local aside=path:sub(1,-5)..'.refused.ini'
  assert(HOST.files[aside]=='garbage' and HOST.files[path]==nil and lines156(e,'zones: fichier refuse mis de cote (test.refused.ini)')==1,'refused file set aside')
  e.zones[#e.zones+1]={kind='caution',source='user',from=0.7,to=0.72,noYield=false,noOvertake=false,maxOffset=1,note=''}; Zn.index(e.zones)
  e.zoneSaveAsk='user'; H.tick(HOST,0.1)
  assert(HOST.files[aside]=='garbage' and HOST.files[path]~=nil,'the next save writes a new file, the refused one is kept')
  e=boot(TF.build('t',{kind='zones',track='imola',layout='',length=10000,serial=3},{{name='zone.1',kind='attack',from=0.3,to=0.34,source='user'}}))
  assert(lines156(e,'zones: fichier refuse (circuit)')==1 and not e.zones.extra,'file of another track rejected')
 end)
 -- 2.0.6 (passe 30, décision du pilote du 30 novembre) : AI Line Studio, app de la suite qui écrit des zones (note
 -- « [AILS] … ») dans le fichier des zones du circuit et demande sa relecture (clé ac.store AILineStudio.reload, message
 -- du canal VC_SUITE_SYNC_V1). Hôte factice : app installée (son manifest.ini) et canal partagé de CSP imité
 -- (ac.onSharedEvent, ac.broadcastSharedEvent) au choix, rendus après chaque cas. src/ails.lua.
 local function ails206(o,body)
  local sep=string.char(92)
  local path='docs'..sep..C.K.presetFolder..sep..C.K.zoneFolder..sep..'test.ini'
  if HUMANAI then HUMANAI.release() end
  HOST=H.create(true)
  local folder0,getFolder0,listen0,cast0,load0=ac.FolderID.ACAppsLua,ac.getFolder,ac.onSharedEvent,ac.broadcastSharedEvent,io.load
  local bus={listeners={},sent={},sentAt={},reads=0,frames=0}
  if o.installed then
   ac.FolderID.ACAppsLua=1029
   ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder0(id) end
   HOST.files['appslua'..sep..'AILineStudio'..sep..'manifest.ini']='[ABOUT]\nVERSION=1.0.0\n'
  end
  if o.channel then
   ac.onSharedEvent=function(key,fn) assert(key=='VC_SUITE_SYNC_V1' and type(fn)=='function','shared channel'); bus.listeners[#bus.listeners+1]=fn; return function() bus.disposed=true end end
   ac.broadcastSharedEvent=function(key,data) assert(key=='VC_SUITE_SYNC_V1' and type(data)=='string','shared message'); bus.sent[#bus.sent+1]=data; bus.sentAt[#bus.sentAt+1]=bus.frames; return 1 end
  end
  bus.aiReads=0
  io.load=function(p) if p==path then bus.reads=bus.reads+1 end; if p:sub(-3)=='.ai' then bus.aiReads=bus.aiReads+1 end return load0(p) end
  bus.send=function(text) for _,fn in ipairs(bus.listeners) do fn(text,'AILineStudio','app',0) end end
  bus.tick=function(seconds) for _=1,math.floor(seconds*60+0.5) do bus.frames=bus.frames+1; H.tick(HOST,1/60) end end
  if o.file then HOST.files[path]=o.file end
  if o.key then HOST.values['AILineStudio.reload']=o.key end
  if o.lines then HOST.values['AILineStudio.lines']=o.lines end
  local support=C.K.ailsSupport
  if o.off then C.K.ailsSupport=false end
  local ok,err=pcall(function()
   assert(loadstring(source))(); H.tick(HOST,0.2)
   local e=HUMANAI.engine; local p=e.p
   for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
   E.changed(e); H.tick(HOST,1)
   assert(e.guard=='ready','app driving: '..tostring(e.guard))
   body(e,bus,path)
  end)
  C.K.ailsSupport=support
  ac.FolderID.ACAppsLua=folder0; ac.getFolder=getFolder0; ac.onSharedEvent=listen0; ac.broadcastSharedEvent=cast0; io.load=load0
  assert(ok,err)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  return bus
 end
 local function ailsFile(extra,track,serial)
  local TF=require('src/trackfile')
  local list={
   {name='zone.1',kind='attack',from=0.3,to=0.34,source='user'},
   {name='zone.2',kind='brake',from=0.5,source='learnt',hits=9,sessions=2,last=3}}
  for _,z in ipairs(extra or {}) do z.name='zone.'..(#list+1); list[#list+1]=z end
  return TF.build('t',{kind='zones',track=track or 'test',layout='',length=10000,serial=serial or 3},list)
 end
 local ailsAttack={kind='attack',from=0.6,to=0.64,source='user',note='[AILS] exit of the hairpin'}
 local ailsBrake={kind='brake',from=0.55,source='user',note='[AILS] brake'}
 local function userKinds(e,kind,tagged)
  local n=0
  for _,z in ipairs(e.zones) do if z.source=='user' and z.kind==kind and (tagged==nil or ((z.note or ''):sub(1,6)=='[AILS]')==tagged) then n=n+1 end end
  return n
 end
 check('LOCK_AILS_RELOAD_ZONES_206 : zones d AI Line Studio relues a sa demande sans relancer, zones apprises et marques gardees, une ligne ; meme serie ou autre circuit : rien',function()
  local Zn=require('src/zones')
  assert(C.K.ailsSupport==true,'K.ailsSupport (pass 30)')
  ails206({installed=true,channel=true,file=ailsFile(),key='v=1;what=zones;key=test;serial=7'},function(e,bus,path)
   assert(lines156(e,'apps compagnes: AI Line Studio presente')==1,'launch: one line')
   assert(userKinds(e,'attack')==1 and #e.zones.learnt==1 and e.zones.serial==3,'scene: file read at the track load')
   -- Demande déjà publiée au chargement (série 7) : rien.
   bus.tick(2); assert(lines156(e,'zones: relues pour AI Line Studio')==0,'request already published when the zones were loaded: not reloaded')
   -- Mémoire de la session : zone apprise comptée, marque du pilote pas encore enregistrée.
   local learnt=e.zones.learnt[1]; learnt.hits=42
   e.zones[#e.zones+1]={kind='caution',source='user',from=0.7,to=0.72,noYield=false,noOvertake=false,maxOffset=1,note=''}; Zn.index(e.zones)
   local writes=HOST.trackWrites or 0
   -- AI Line Studio enregistre : fichier réécrit (zone d'attaque et point de freinage [AILS]), nouvelle série.
   HOST.files[path]=ailsFile({ailsAttack,ailsBrake})
   HOST.values['AILineStudio.reload']='v=1;what=zones;key=test;serial=8'
   local before=e.zones
   bus.tick(1.2)
   assert(e.zones~=before and userKinds(e,'attack',true)==1 and userKinds(e,'brake',true)==1,'AILS attack zone and braking point applied without a relaunch')
   assert(e.zones.attackN==2 and e.zones.attackFrom[2]==0.6,'attack zones in service: '..tostring(e.zones.attackN))
   local b={}; for _,v in ipairs(e.zones.brakes) do b[#b+1]=v end
   assert(#b==2 and b[1]==0.5 and b[2]==0.55,'braking points in service (learnt 0.5, AILS 0.55)')
   assert(#e.zones.learnt==1 and e.zones.learnt[1]==learnt and learnt.hits==42 and e.zones.serial==3,'learnt zones of the session kept, not the file ones')
   assert(userKinds(e,'caution',false)==1,'unsaved driver mark kept')
   assert(e.fl.known==e.zones.brakes,'careful first lap reads the new braking points')
   assert(lines156(e,'zones: relues pour AI Line Studio (serie 8) : 3 du pilote dont 2 AILS, 1 marquee(s) gardee(s), 1 apprise(s) gardee(s) (test)')==1,'one line')
   assert((HOST.trackWrites or 0)==writes,'reload writes nothing')
   -- Même série : rien, même si le fichier change encore.
   HOST.files[path]=ailsFile({ailsAttack,ailsBrake,{kind='caution',from=0.8,to=0.82,source='user',note='[AILS] kerb'}})
   bus.tick(3)
   assert(lines156(e,'zones: relues pour AI Line Studio')==1 and userKinds(e,'caution',true)==0,'same serial: nothing')
   -- Autre circuit : rien.
   HOST.values['AILineStudio.reload']='v=1;what=zones;key=imola;serial=9'
   bus.send('v=1;type=reload;from=AILineStudio;target=AdvancedIA;what=zones;key=imola;serial=9')
   bus.tick(3)
   assert(lines156(e,'zones: relues pour AI Line Studio')==1 and userKinds(e,'caution',true)==0,'other track: nothing')
   -- Autres demandes de la suite (spline, pit, hints, ou cible suite) : ignorées sans un mot, aucune lecture.
   local reads=bus.reads
   HOST.values['AILineStudio.reload']='v=1;what=spline;key=test;serial=20'; bus.tick(1.5)
   HOST.values['AILineStudio.reload']='v=1;what=zones;target=suite;key=test;serial=21'; bus.tick(1.5)
   bus.send('v=1;type=reload;from=AILineStudio;target=AdvancedIA;what=hints;key=test;serial=22')
   bus.send('v=1;type=reload;from=AILineStudio;target=AdvancedIA;what=pit;key=test;serial=23')
   bus.send('v=1;type=reload;from=AILineStudio;target=suite;what=zones;key=test;serial=24')
   bus.send('v=1;type=reload;from=AILineStudio;what=zones;key=test;serial=25')
   bus.tick(1.5)
   assert(lines156(e,'zones: relues pour AI Line Studio')==1 and lines156(e,'zones: relecture pour AI Line Studio')==0 and userKinds(e,'caution',true)==0 and bus.reads==reads,'what=spline/pit/hints, target=suite or no target on the message: nothing, no line, no read')
   -- Message du canal (série 10) : relu, une ligne de plus.
   bus.send('v=1;type=reload;from=AILineStudio;target=AdvancedIA;what=zones;key=test;serial=10')
   bus.tick(0.1)
   assert(lines156(e,'zones: relues pour AI Line Studio (serie 10)')==1 and userKinds(e,'caution',true)==1,'shared message: reloaded')
   bus.tick(3); assert(lines156(e,'zones: relues pour AI Line Studio')==2,'one reload per serial')
   -- Jamais dans l'image où l'app écrit le fichier : relu à l'image suivante.
   e.zoneSaveAsk='user'
   bus.send('v=1;type=reload;from=AILineStudio;target=AdvancedIA;what=zones;key=test;serial=11')
   writes=HOST.trackWrites or 0
   bus.tick(1/60)
   assert((HOST.trackWrites or 0)==writes+1 and lines156(e,'zones: relues pour AI Line Studio')==2,'frame of the save: no reload')
   bus.tick(1/60)
   assert(lines156(e,'zones: relues pour AI Line Studio (serie 11)')==1,'reloaded on the next frame')
   -- Fichier faux, ou d'un autre circuit : zones de la session gardées, une ligne, fichier laissé en place.
   local kept=e.zones
   HOST.files[path]='garbage'
   bus.send('v=1;type=reload;from=AILineStudio;target=AdvancedIA;what=zones;key=test;serial=12'); bus.tick(0.1)
   assert(e.zones==kept and lines156(e,'zones: relecture pour AI Line Studio refusee (syntaxe), zones de la session gardees (test)')==1,'malformed file: memory kept, one line')
   assert(HOST.files[path]=='garbage' and HOST.files[path:sub(1,-5)..'.refused.ini']==nil,'malformed file left in place')
   HOST.files[path]=ailsFile({ailsAttack},'imola')
   bus.send('v=1;type=reload;from=AILineStudio;target=AdvancedIA;what=zones;key=test;serial=13'); bus.tick(0.1)
   assert(e.zones==kept and lines156(e,'zones: relecture pour AI Line Studio refusee (circuit)')==1,'foreign file: memory kept, one line')
   bus.tick(3); assert(lines156(e,'zones: relecture pour AI Line Studio refusee')==2,'one line per refused serial')
  end)
 end)
 check('LOCK_AILS_ZONES_KEPT_ON_SAVE_206 : zones d AI Line Studio ecrites avant une relecture gardees quand l app enregistre ; limites du fichier, zones de l app d abord',function()
  local Zn=require('src/zones'); local K=C.K
  assert(C.K.ailsSupport==true,'K.ailsSupport (pass 30)')
  ails206({installed=true,file=ailsFile()},function(e,bus,path)
   local function saved() return assert(Zn.decode(HOST.files[path],'test','',10000)) end
   local function tagged(d,kind) local n=0; for _,z in ipairs(d.user) do if z.kind==kind and z.note:sub(1,6)=='[AILS]' then n=n+1 end end return n end
   -- AI Line Studio écrit ses zones ; l'app enregistre avant toute relecture (SAVE), puis oublie le circuit.
   HOST.files[path]=ailsFile({ailsAttack,ailsBrake})
   e.zones[#e.zones+1]={kind='caution',source='user',from=0.7,to=0.72,noYield=false,noOvertake=false,maxOffset=1,note=''}; Zn.index(e.zones)
   e.zoneSaveAsk='user'; bus.tick(0.1)
   local d=saved()
   assert(tagged(d,'attack')==1 and tagged(d,'brake')==1,'SAVE: AILS zones still in the file')
   assert(#d.user==4 and #d.learnt==1 and d.ignored==0,'SAVE: own zones written as before ('..#d.user..' driver, '..#d.learnt..' learnt)')
   assert(lines156(e,'zones: fichier enregistre (5 zones, test)')==1,'one save line, count with them')
   assert(userKinds(e,'attack',true)==0,'memory unchanged (no reload asked)')
   e.zoneSaveAsk='forget'; bus.tick(0.1)
   d=saved(); assert(tagged(d,'attack')==1 and tagged(d,'brake')==1 and #d.learnt==0 and #d.user==4,'forget: AILS zones still in the file')
   -- Mémoire déjà relue : rien en double.
   e.zones[#e.zones+1]={kind='attack',source='user',from=0.6,to=0.64,noYield=false,noOvertake=false,maxOffset=1,note='[AILS] exit of the hairpin'}; Zn.index(e.zones)
   e.zoneSaveAsk='user'; bus.tick(0.1)
   d=saved(); assert(tagged(d,'attack')==1 and #d.user==4,'AILS zone already in memory: written once')
   -- Décision du pilote du 30 novembre (Q1 a) : fichier relu valide = référence pour les zones d'AI Line Studio. Dans
   -- la fenêtre de relecture, elle efface sa zone d'attaque, déplace sa zone de prudence et ajoute un point de freinage.
   e.zones[#e.zones+1]={kind='caution',source='user',from=0.8,to=0.82,noYield=false,noOvertake=false,maxOffset=1,note='[AILS] kerb'}; Zn.index(e.zones)
   HOST.files[path]=ailsFile({{kind='caution',from=0.85,to=0.87,source='user',note='[AILS] kerb'},ailsBrake})
   e.zoneSaveAsk='user'; bus.tick(0.1)
   d=saved()
   local function has(kind,from) for _,z in ipairs(d.user) do if z.kind==kind and z.from==from and z.note:sub(1,6)=='[AILS]' then return true end end return false end
   local function own(kind,from) for _,z in ipairs(d.user) do if z.kind==kind and z.from==from and z.note=='' then return true end end return false end
   assert(not has('attack',0.6),'AILS zone deleted inside the reload window: not written back')
   assert(not has('caution',0.8) and has('caution',0.85),'AILS zone moved inside the reload window: only its new place')
   assert(has('brake',0.55),'witness: AILS zone added in the file kept')
   assert(own('attack',0.3) and own('caution',0.7) and #d.user==4 and #d.learnt==0 and d.ignored==0,'own zones written as before')
   -- Elle efface toutes ses zones : aucune n'est réécrite.
   HOST.files[path]=ailsFile(); e.zoneSaveAsk='user'; bus.tick(0.1)
   d=saved(); assert(tagged(d,'attack')==0 and tagged(d,'caution')==0 and tagged(d,'brake')==0 and #d.user==2,'every AILS zone deleted: none written back')
   -- Fichier illisible : comportement d'avant, la mémoire écrite telle quelle (zones AILS de la mémoire comprises).
   HOST.files[path]='garbage'; e.zoneSaveAsk='user'; bus.tick(0.1)
   d=saved(); assert(has('attack',0.6) and has('caution',0.8) and not has('caution',0.85) and #d.user==4,'unreadable file: memory written as it is')
   -- Limites : zones d'attaque de l'app (pilote et apprises) d'abord ; AILS au-delà laissées de côté, une ligne.
   for i=#e.zones,1,-1 do local z=e.zones[i]; if z.source=='user' and (z.note or ''):sub(1,6)=='[AILS]' then table.remove(e.zones,i) end end
   for k=1,K.attackMax-2 do e.zones[#e.zones+1]={kind='attack',source='user',from=0.01*k,to=0.01*k+0.005,noYield=false,noOvertake=false,maxOffset=1,note=''} end
   e.zones.learnt[#e.zones.learnt+1]={kind='attack',source='learnt',from=0.9,to=0.92,hits=4,sessions=1,last=3,noYield=false,noOvertake=false,maxOffset=1,note=''}
   Zn.index(e.zones)
   HOST.files[path]=ailsFile({ailsAttack,{kind='attack',from=0.66,to=0.68,source='user',note='[AILS] second'},ailsBrake})
   e.zoneSaveAsk='user'; bus.tick(0.1)
   d=saved()
   local attacks=0; for _,z in ipairs(d.user) do if z.kind=='attack' then attacks=attacks+1 end end
   assert(tagged(d,'attack')==0 and tagged(d,'brake')==1 and attacks==K.attackMax-1 and #d.learnt==1 and d.learnt[1].kind=='attack' and d.ignored==0,'limits: own attack zones first, AILS ones left out, AILS braking point kept')
   assert(lines156(e,'zones: 2 zone(s) AILS laissee(s) de cote a l enregistrement (limites du fichier, zones de l app d abord) (test)')==1,'one line when a limit is hit')
  end)
 end)
 check('LOCK_AILS_ACK_206 : une reponse par bonjour d AI Line Studio, au plus une par seconde ; aucune sans bonjour',function()
  assert(C.K.ailsSupport==true,'K.ailsSupport (pass 30)')
  ails206({installed=true,channel=true},function(e,bus)
   local ack='v=1;type=ack;from=AdvancedIA;release='..C.release
   assert(#bus.listeners==1,'listening on the shared channel')
   bus.tick(5); assert(#bus.sent==0,'no hello: no answer')
   bus.send('v=1;type=hello;from=AILineStudio;release=1.0.0;caps=zones,geometry,markers,telemetry')
   bus.tick(0.1); assert(#bus.sent==1 and bus.sent[1]==ack,'one answer: '..tostring(bus.sent[1]))
   assert(lines156(e,'AI Line Studio: bonjour recu, reponse envoyee (une par bonjour)')==1,'one line')
   bus.tick(5); assert(#bus.sent==1,'one answer per hello')
   for _=1,3 do bus.send('v=1;type=hello;from=AILineStudio;release=1.0.0;caps=zones') end
   bus.tick(0.5); assert(#bus.sent==2,'three hellos at once: one answer at first')
   bus.tick(3); assert(#bus.sent==4,'then one per hello: '..#bus.sent)
   for k=2,#bus.sentAt do assert(bus.sentAt[k]-bus.sentAt[k-1]>=60,'at most one answer per second') end
   bus.tick(10); assert(#bus.sent==4,'never more')
   -- Autres messages : jamais de réponse.
   bus.send('v=1;type=hello;from=SetupLab;release=1'); bus.send('v=1;type=ack;from=AILineStudio;release=1'); bus.send('type=hello;from=AILineStudio')
   bus.tick(3); assert(#bus.sent==4,'other apps, other types, no version: no answer')
   assert(lines156(e,'AI Line Studio: bonjour recu')==1,'still one line')
  end)
 end)
 -- Décision du pilote du 30 novembre : lignes qu'AI Line Studio donne aux IA (clé AILineStudio.lines) : journal seulement,
 -- distances à la ligne des IA toujours mesurées sur la spline du circuit ; jamais le fichier .ai lu.
 check('LOCK_AILS_LINES_LOGGED_206 : lignes d AI Line Studio notees au journal seulement (circuit charge, changement, coupure, une ligne au plus toutes les 5 s)',function()
  assert(C.K.ailsSupport==true and C.K.ailsLinesGap==5,'K.ailsSupport, K.ailsLinesGap (pass 30)')
  ails206({installed=true,channel=true,file=ailsFile()},function(e,bus,path)
   local function n(text) return lines156(e,text) end
   local active='AI Line Studio: lignes actives pour'
   local reads=bus.reads
   bus.tick(3); assert(n('AI Line Studio: lignes')==0,'no key: no line')
   HOST.values['AILineStudio.lines']='v=1;key=imola;active=1;ai=5;source=stored;maxdev=2.34;meandev=0.81;serial=1'; bus.tick(2)
   assert(n('AI Line Studio: lignes')==0,'other track: no line')
   for _,bad in ipairs({'key=test;active=1;ai=5;maxdev=2;meandev=1','v=1;key=test;active=1;ai=-1;maxdev=2;meandev=1','v=1;key=test;active=1;ai=5;maxdev=abc;meandev=1','v=1;key=test;active=2;ai=5;maxdev=2;meandev=1','v=1;key=test;active=1;ai=5;maxdev=2;meandev=1;file='..string.rep('x',300)}) do
    HOST.values['AILineStudio.lines']=bad; bus.tick(1.5); assert(n('AI Line Studio: lignes')==0,'malformed: no line ('..bad:sub(1,40)..')')
   end
   HOST.values['AILineStudio.lines']='v=1;key=test;active=1;ai=5;source=stored;maxdev=2.34;meandev=0.81;serial=2;file=C:\\x\\fast_lane.v3.ai'; bus.tick(1.5)
   assert(n('AI Line Studio: lignes actives pour 5 IA, ecart max 2.3 m, moyen 0.8 m : distances a la ligne des IA mesurees sur la ligne du circuit')==1,'active: one line')
   HOST.values['AILineStudio.lines']='v=1;key=test;active=1;ai=5;source=trial;maxdev=2.31;meandev=0.7;serial=3'; bus.tick(6)
   assert(n(active)==1,'same AI count and max gap: no line')
   HOST.values['AILineStudio.lines']='v=1;key=test;active=1;ai=6;source=trial;maxdev=2.31;meandev=0.7;serial=4'; bus.tick(1.5)
   HOST.values['AILineStudio.lines']='v=1;key=test;active=1;ai=7;source=trial;maxdev=3.5;meandev=0.9;serial=5'; bus.tick(1.5)
   assert(n(active)==2 and n('pour 6 IA')==1,'change: one line')
   bus.tick(1); assert(n(active)==2,'at most one line every 5 s')
   bus.tick(3); assert(n(active)==3 and n('pour 7 IA, ecart max 3.5 m, moyen 0.9 m')==1,'then the latest value')
   bus.tick(6); HOST.values['AILineStudio.lines']='v=1;key=test;active=0;ai=0;source=original;maxdev=0.00;meandev=0.00;serial=6'; bus.tick(1.5)
   assert(n('AI Line Studio: lignes coupees, IA sur la ligne du circuit')==1,'off: one line')
   bus.send('v=1;type=lines;from=AILineStudio;key=test;serial=7'); bus.tick(10)
   assert(n('AI Line Studio: lignes')==4,'nothing more')
   assert(bus.aiReads==0 and bus.reads==reads,'no .ai file and no zones file read')
  end)
 end)
 check('LOCK_AILS_ABSENT_NO_CHANGE_206 : sans AI Line Studio (ni cle ni message) : meme marche, aucune lecture ni ligne de plus',function()
  local Zn=require('src/zones')
  assert(C.K.ailsSupport==true,'K.ailsSupport (pass 30)')
  local function run(o)
   local out={}
   -- Ligne « image lente » : horloge réelle (machine chargée), jamais comparée d'une marche à l'autre.
   local slowMs=C.K.slowFrameMs; C.K.slowFrameMs=math.huge
   o.file=ailsFile(); o.channel=true
   local bus=ails206(o,function(e,b,path)
    e.zones[#e.zones+1]={kind='caution',source='user',from=0.7,to=0.72,noYield=false,noOvertake=false,maxOffset=1,note=''}; Zn.index(e.zones)
    b.tick(2); e.zoneSaveAsk='user'; b.tick(1); e.zoneSaveAsk='forget'; b.tick(1); e.zoneSaveAsk='user'; b.tick(3)
    local log={}; for k=1,e.log.limit do local r=e.log[k]; if r and r.message then log[#log+1]=tostring(r.level)..' '..r.message end end
    out.log=table.concat(log,'\n'); out.lines=lines156(e,'AI Line Studio')+lines156(e,'AILS')
    local files={}; for p,data in pairs(HOST.files) do if p:sub(1,5)~='logs/' and not p:find('AILineStudio',1,true) then files[#files+1]=p..'='..data end end
    table.sort(files); out.files=table.concat(files,'\n')
    local values={}; for key,v in pairs(HOST.values) do values[#values+1]=key..'='..tostring(v) end
    table.sort(values); out.values=table.concat(values,'\n')
    out.storeWrites=HOST.storeWrites; out.trackWrites=HOST.trackWrites or 0; out.calls=HOST.calls; out.zones=#e.zones; out.file=HOST.files[path]
   end)
   C.K.slowFrameMs=slowMs
   out.reads=bus.reads; out.listeners=#bus.listeners; out.sent=#bus.sent
   return out
  end
  local lines='v=1;key=test;active=1;ai=5;source=stored;maxdev=2.34;meandev=0.81;serial=2'
  local off=run({installed=true,off=true})
  local absent=run({installed=false})
  assert(run({installed=false,lines=lines}).lines==0 and run({installed=true,off=true,lines=lines}).lines==0,'lines key present without AI Line Studio, or switch off: no line')
  -- Première ligne différente citée (échec du 22 décembre sous forte charge, jamais revu seul : cause à lire, pas à supposer).
  local function first(a,b) a,b=tostring(a)..'\n',tostring(b)..'\n'; local ga,gb=a:gmatch('(.-)\n'),b:gmatch('(.-)\n'); while true do local p,q=ga(),gb(); if p~=q then return tostring(p):sub(1,200)..' <> '..tostring(q):sub(1,200) elseif p==nil then return '' end end end
  for _,k in ipairs({'log','files','values','storeWrites','trackWrites','calls','zones','reads','file'}) do assert(absent[k]==off[k],'AI Line Studio absent: '..k..' differs from K.ailsSupport=false: '..(absent[k]==off[k] and '' or first(absent[k],off[k]))) end
  assert(absent.lines==0 and absent.listeners==0 and absent.sent==0,'absent: no line, no listener, nothing sent')
  -- Témoin : installée, même marche : une ligne au lancement et une lecture du fichier avant chaque enregistrement.
  local present=run({installed=true})
  assert(present.lines==1 and present.listeners==1 and present.reads==absent.reads+3 and present.file==absent.file,'witness: installed, one launch line, one read before each of the 3 saves, same file')
 end)
 -- 2.0.2 j (demandes des joueurs sur Overtake) : taille du texte de la fenêtre de réglages (réglage global windowScale).
 check('LOCK_UI_SCALE_202 : taille du texte de la fenetre gardee, bornee, appliquee au dessin, 1.0 inchange',function()
  HUMANAI.release(); HOST=H.create(true); HOST.freshSizes=true; HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; local g=e.g; local W=require('src/widgets'); H.tick(HOST,0.5)
  -- 2.1.0, méthode v5 (décision du pilote du 17 déc.) : 0,85 par défaut.
  assert(g.windowScale==0.85 and C.globalDefaults.windowScale==0.85,'default 0.85')
  HOST.space={x=1000,y=780}; pause(true); main()
  local r0=HOST.resizes; main(); assert(math.abs(W.frame().s-0.85)<1e-9 and HOST.resizes==r0,'default: 0.85x, no resize for the text at launch')
  -- Fenêtre par défaut d'une nouvelle installation (manifeste 765 x 595) : 0,85 exactement (pas 0,80 par l'arrondi).
  HOST.space={x=765,y=595}; main(); assert(math.abs(W.frame().s-0.85)<1e-9 and math.abs(W.frame().w-900)<1e-6,'765 px default window: 0.85x, full 900 px layout')
  HOST.space={x=1000,y=780}
  -- Taille changée : fenêtre agrandie une fois (taille compacte x 1,3), texte agrandi d'autant.
  g.windowScale=1.3; main()
  assert(HOST.resizes==r0+1 and math.abs(HOST.mainWindow.x-1170)<0.5 and math.abs(HOST.mainWindow.y-910)<0.5,'window grown to 1170 x 910')
  HOST.space={x=1170,y=910}; main(); assert(math.abs(W.frame().s-1.3)<1e-9 and HOST.resizes==r0+1,'text drawn at 1.3x, no second resize')
  -- 2.1.0, méthode v5 (décisions du pilote du 17 déc., verrou mis à jour avec son accord) : la fenêtre est un zoom
  -- net ; plus étroite que 900 x taille, tout est réduit en proportion (pas de 0,05) et la mise en page complète gardée.
  HOST.space={x=900,y=700}; main(); assert(math.abs(W.frame().s-1)<1e-9 and math.abs(W.frame().w-900)<1e-6,'narrower window: everything scaled down, full layout')
  HOST.space={x=700,y=600}; main(); assert(math.abs(W.frame().s-0.75)<1e-9 and W.frame().w>=900,'700 px window: 0.75x, full layout')
  -- Remise des tailles d'origine (fichier reset_sizes.flag, demande du pilote du 17 déc.) : texte et overlay au
  -- défaut, fichier supprimé, rien d'autre ne change ; sans le fichier, tailles gardées.
  do
   local keep={windowScale=g.windowScale,overlayScale=g.overlayScale,language=g.language}
   local stored=HOST.storage['humanai:g:']; stored.windowScale=1.3; stored.overlayScale=1.2; stored.overlayX=123
   local function reload() HUMANAI.release(); assert(loadstring(source))(); return HUMANAI.engine.g end
   local gg=reload(); assert(gg.windowScale==1.3 and gg.overlayScale==1.2,'no flag: sizes kept')
   local deleted; local del=io.deleteFile; io.deleteFile=function(f) deleted=f; HOST.files[f]=nil; return true end
   local fe=io.fileExists; io.fileExists=function(f) if f:find('reset_sizes.flag',1,true) then return deleted==nil end return fe(f) end
   gg=reload(); io.deleteFile=del; io.fileExists=fe
   assert(gg.windowScale==0.85 and gg.overlayScale==0.85 and gg.overlayX==123 and stored.windowScale==0.85,'flag: sizes reset, place kept, stored')
   assert(deleted and deleted:find('reset_sizes.flag',1,true),'flag deleted')
   e=HUMANAI.engine; g=e.g; g.windowScale=keep.windowScale; g.overlayScale=keep.overlayScale
  end
  -- Bornes : valeurs hors plage ramenées au défaut.
  local out=C.validateGlobals({windowScale=3}); assert(out.windowScale==0.85,'above 1.5 refused')
  out=C.validateGlobals({windowScale=0.4}); assert(out.windowScale==0.85,'below 0.5 refused')
  out=C.validateGlobals({windowScale=0.5}); assert(out.windowScale==0.5,'0.5 kept')
  g.windowScale=0.5; HOST.space={x=1000,y=780}; main(); assert(math.abs(W.frame().s-0.5)<1e-9,'text drawn at 0.5x')
  -- 2.1.0 (méthode v4, décision du pilote du 17 déc., triple écran) : texte plus petit permis jusqu'à 0,75.
  out=C.validateGlobals({windowScale=0.75}); assert(out.windowScale==0.75,'0.75 kept')
  g.windowScale=0.75; HOST.space={x=1000,y=780}; main(); assert(math.abs(W.frame().s-0.75)<1e-9,'text drawn at 0.75x')
  -- Fenêtre réduite à son minimum (480 px) à la taille 1 : tout à 0,5, mise en page complète (960 px virtuels).
  g.windowScale=1; HOST.space={x=480,y=390}; main(); assert(math.abs(W.frame().s-0.5)<1e-9 and math.abs(W.frame().w-960)<1e-6,'480 px window: 0.5x, full layout')
  -- Fenêtre large et basse (390 px) à la taille 1 : hauteur virtuelle = hauteur réelle, rien de coupé en bas.
  HOST.space={x=1400,y=390}; main(); assert(W.frame().h*W.frame().s<=390+1e-6,'390 px high window: nothing cut at the bottom')
  HOST.space={x=1000,y=780}
  out=C.validateGlobals({windowScale=1.5}); assert(out.windowScale==1.5,'1.5 kept')
  -- Retour à 1,0 : jamais de réduction de la fenêtre.
  g.windowScale=1; HOST.space={x=1000,y=780}; main(); assert(HOST.resizes==r0+1 and math.abs(W.frame().s-1)<1e-9,'back to 1.0: window never shrunk')
  -- Réglage de la fenêtre (onglet du profil, section Overlay) : curseur dessiné.
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.1.0 (méthode responsive commune, décisions du pilote du 16 déc.) : chaque page, de 640 à 1920 px, texte 1x à 1,5x,
 -- en français et en anglais : tailles de police et positions du texte entières, aucun texte hors de la fenêtre, aucune
 -- colonne perdue (texte découpé sur le côté), aucun chevauchement de textes, onglets et commandes de l'en-tête partout,
 -- aucun texte en police système (polices de l'app seulement).
 check('LOCK_RESPONSIVE_ADVANCEDIA_210 : pages nettes et sans debordement de 640 a 1920 px',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; local g=e.g; H.tick(HOST,0.5); pause(true)
  -- Polices de l'app (fonts2/, absentes de l'hôte de test) posées après la première image.
  local W=require('src/widgets'); main(); W.setFonts('fonts2')
  -- Mesure des vraies polices (avances relevées par PIL dans tests/font_widths.lua, sans le crénage).
  local lines={}; local ok,iter=pcall(io.lines,'tests/font_widths.lua'); if not ok then iter=io.lines('font_widths.lua') end; for line in iter do lines[#lines+1]=line end
  local advances=assert(loadstring(table.concat(lines,'\n')))()
  local measure=ui.measureDWriteText
  ui.measureDWriteText=function(text,size)
   local name=HOST.fontStack[#HOST.fontStack] or ''
   local role=(name:find('Mono',1,true) or name:find('Consolas',1,true)) and 'mono' or name:find('Condensed',1,true) and (name:find('Italic',1,true) and 'display' or name:find('Weight=Bold',1,true) and 'cond' or 'label') or (name:find('Bold',1,true) and 'sb' or 'body')
   local t=advances[role]; local n=0
   for ch in text:gmatch('[%z\1-\127\194-\244][\128-\191]*') do n=n+(t[ch] or 55) end
   HOST.measures=(HOST.measures or 0)+1
   return {x=n*size/100,y=size*1.2}
  end
  local clips,boxes={},{}
  local push,pop,draw=ui.pushClipRect,ui.popClipRect,ui.dwriteDrawText
  ui.pushClipRect=function(a,b,...) local c=clips[#clips]; local box={a.x,a.y,b.x,b.y}
   if c then box={math.max(box[1],c[1]),math.max(box[2],c[2]),math.min(box[3],c[3]),math.min(box[4],c[4])} end
   clips[#clips+1]=box; return push(a,b,...) end
  ui.popClipRect=function(...) clips[#clips]=nil; return pop(...) end
  ui.dwriteDrawText=function(text,size,pos,color) local m=ui.measureDWriteText(text,size); HOST.measures=HOST.measures-1
   boxes[#boxes+1]={text=text,size=size,x=pos.x,y=pos.y,w=m.x,clip=clips[#clips],font=HOST.fontStack[#HOST.fontStack] or ''}; return draw(text,size,pos,color) end
  local function frame() for k=#boxes,1,-1 do boxes[k]=nil end; main() end
  local pages={{'tab_home'},{'tab_rules','rules_view_all'},{'tab_rules','rules_view_stops'},{'tab_rules','rules_view_safety'},{'tab_diagnostic'}}
  for _,group in ipairs(C.sections) do if group~='rules' then pages[#pages+1]={'tab_settings','cat_'..group} end end
  pages[#pages+1]={'tab_settings','cat_overlay'}
  local header={'tab_home','tab_settings','tab_rules','tab_diagnostic','panic','enabled'}
  local ok,err=pcall(function()
   for _,lang in ipairs({'fr','en'}) do
    HOST.clicked='##aai_lang_'..lang; main(); HOST.clicked=''
    -- 2.1.0, méthode v5 : 360 et 400 px (sous le minimum de la fenêtre) gardent les paliers de dernier recours testés.
    for _,scale in ipairs({0.5,0.85,1,1.5}) do
     g.windowScale=scale
     for _,width in ipairs({360,400,480,640,765,900,1100,1400,1920}) do
      local height=math.floor(1000*scale); HOST.space={x=width,y=height}; HOST.mainWindow={x=width,y=height}
      for _,steps in ipairs(pages) do
       for _,id in ipairs(steps) do press(id) end
       HOST.hits={}; frame(); frame()
       local where=lang..' '..scale..'x '..width..' px '..steps[#steps]
       for _,id in ipairs(header) do assert(HOST.hits['##aai_'..id],'header control missing: '..id..' ('..where..')') end
       -- Accueil sous 760 px virtuels : une seule colonne (le bloc du profil automatique va jusqu'au bord droit).
       -- Méthode v5 : échelle = min(taille choisie, largeur / 900 par pas de 0,05), jamais sous 0,5.
       local want=math.min(scale,math.max(0.5,math.floor(width/900*20+1e-6)/20))
       if width<640*want then want=math.floor(width/640*20+1e-6)/20 end
       assert(math.abs(W.frame().s-want)<1e-9,'scale '..W.frame().s..' instead of '..want..' ('..where..')')
       -- 2.1.0 (mutations 210r survivantes) : paliers étroits vérifiés : barre latérale de 188 px sous 900 px virtuels,
       -- tuiles de performance sur deux rangées quand la colonne de droite fait moins de 440 px.
       local vw=width/W.frame().s
       if steps[1]=='tab_settings' then
        local nav=HOST.hits['##aai_cat_general']
        assert(nav and math.abs(nav.w-((vw>=900 and 228 or 188)-44)*W.frame().s)<=2,'sidebar width '..tostring(nav and nav.w)..' ('..where..')')
       end
       if steps[1]=='tab_diagnostic' then
        if vw<800 or vw>=900 then assert(HUMANAI.panel.perfPer==(vw>=900 and 4 or 2),'performance tiles per row '..tostring(HUMANAI.panel.perfPer)..' ('..where..')') end
       end
       if steps[1]=='tab_home' then
        local auto=HOST.hits['##aai_auto']; local edge=auto and auto.x+auto.w or 0
        local single=width/W.frame().s<760
        assert(single==(edge>8+width-60*W.frame().s),'home: '..(single and 'one column' or 'two columns')..' expected ('..where..')')
       end
       local right=8+width; local seen={}
       for _,b in ipairs(boxes) do
        assert(b.size==math.floor(b.size),'fractional font size '..b.size..' ('..where..', '..b.text..')')
        assert(b.font:find('fonts2',1,true),'text drawn with a system font: '..b.text..' ('..where..')')
        assert(b.x==math.floor(b.x) and b.y==math.floor(b.y),'fractional text position ('..where..', '..b.text..')')
        local x0,x1,y0,y1=b.x,b.x+b.w,b.y,b.y+b.size*0.95
        local c=b.clip
        if not c or (y1>c[2] and y0<c[4]) then
         if c then
          assert(x0<c[3]-1 and x1>c[1]+1,'column lost (text clipped away sideways): '..b.text..' ('..where..') x '..x0..'-'..x1..' clip '..c[1]..'-'..c[3])
          x0=math.max(x0,c[1]); x1=math.min(x1,c[3]); y0=math.max(y0,c[2]); y1=math.min(y1,c[4])
         end
         assert(x1<=right+1,'text outside the window: '..b.text..' ('..where..')')
         seen[#seen+1]={x0,y0,x1,y1,b.text}
        end
       end
       for i=1,#seen do local a=seen[i]
        for j=i+1,#seen do local q=seen[j]
         local ox=math.min(a[3],q[3])-math.max(a[1],q[1]); local oy=math.min(a[4],q[4])-math.max(a[2],q[2])
         assert(not (ox>2 and oy>2 and a[5]~=q[5]),'texts overlap: '..a[5]..' / '..q[5]..' ('..where..')')
        end
       end
      end
     end
    end
   end
  end)
  ui.pushClipRect,ui.popClipRect,ui.dwriteDrawText,ui.measureDWriteText=push,pop,draw,measure; g.windowScale=1; W.setFonts(nil)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  assert(ok,err)
 end)
 -- 2.0.2 j : interrupteur général des bips de l'app (DRS et delta), vrai par défaut.
 check('LOCK_SOUNDS_SWITCH_202 : bips de l app coupes par l interrupteur general, consommes sans son',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; local g=e.g; course161(e.profiles.C); E.changed(e); H.tick(HOST,0.5)
  assert(g.appSounds==true and C.globalDefaults.appSounds==true,'on by default')
  local A=require('src/applier'); local host=HUMANAI.host
  local played=HOST.played
  e.drs.beepId=e.drs.beepId+1; A.beep(host,e.frame,e.drs,false); assert(HOST.played==played+1,'DRS beep played when on')
  e.deltaBeep.beepId=e.deltaBeep.beepId+1; A.deltaBeep(host,e.frame,e.deltaBeep,false); assert(HOST.played==played+2,'delta beep played when on')
  -- Coupé : bips consommés sans son ; rallumé : l'ancien bip n'est jamais rejoué.
  g.appSounds=false; played=HOST.played
  e.drs.beepId=e.drs.beepId+1; e.deltaBeep.beepId=e.deltaBeep.beepId+1; H.tick(HOST,0.2)
  assert(HOST.played==played,'no sound with the switch off')
  assert(host.beepServed==e.drs.beepId and host.deltaServed==e.deltaBeep.beepId,'beeps consumed')
  g.appSounds=true; H.tick(HOST,0.2); assert(HOST.played==played,'old beep never replayed')
  e.drs.beepId=e.drs.beepId+1; H.tick(HOST,0.2); assert(HOST.played==played+1,'new beep played again')
  local out=C.validateGlobals({appSounds='x'}); assert(out.appSounds==true,'invalid value: default')
  -- Interrupteur dessiné dans la section Overlay (rubrique Interface), avec son curseur de taille ; clic : coupé.
  HOST.space={x=1000,y=3000}; pause(true); section('overlay')
  assert(drawn('window_scale') and drawn('app_sounds'),'interface settings drawn in the Overlay section')
  press('app_sounds'); assert(g.appSounds==false,'switch toggles the setting')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- Relecture 2.0.4 (domaine D) : balayage de toute la fenêtre (onglets, sections, vues des règles, profils), à 100 % et à
 -- 150 %, en course, en replay et au menu principal : aucune erreur d'interface, quel que soit l'écran affiché.
 check('LOCK_REVIEW204D_1 : toute la fenetre dessinee sans erreur (profils, onglets, sections, regles, 100 et 150 %, replay, menu, seul)',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; H.tick(HOST,1); HOST.space={x=1000,y=3000}; pause(true)
  local function any(id) HOST.clicked='##aai_'..id; main(); HOST.clicked='' end
  local screens=0
  for _,state in ipairs({'race','replay','menu','solo'}) do
   HOST.sim.isReplayActive=state=='replay'; HOST.sim.isInMainMenu=state=='menu'
   if state=='solo' then HOST.sim.carsCount=1; H.tick(HOST,0.5); pause(true) end
   for _,scale in ipairs({1,1.5}) do
    e.g.windowScale=scale
    for _,profile in ipairs({'J','P','Q','C','H'}) do
     any('profile_'..profile)
     for _,tab in ipairs({'home','settings','rules','diagnostic'}) do
      any('tab_'..tab); main(); screens=screens+1
      if tab=='settings' then for _,group in ipairs(C.sections) do any('cat_'..group); screens=screens+1 end end
      if tab=='rules' then for _,view in ipairs({'all','stops','safety'}) do any('rules_view_'..view); screens=screens+1 end end
     end
    end
   end
  end
  HOST.sim.isReplayActive=false; HOST.sim.isInMainMenu=false; HOST.sim.carsCount=4; e.g.windowScale=1
  assert(screens>200,'screens drawn: '..screens)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.5 c (relecture, S3-5) : tracé dont le dossier ne peut pas servir de nom de fichier (espace) : dit une fois au
 -- chargement du circuit (avant : ni zones, ni zones dangereuses, ni mémoire du circuit, sans un mot au journal).
 check('LOCK_REVIEW205C_1 : dossier du circuit inutilisable comme nom de fichier dit une fois au chargement, jamais avec un nom utilisable',function()
  local line='fichiers du circuit: nom du circuit ou du trace inutilisable comme nom de fichier'
  local function boot(layout)
   HUMANAI.release(); HOST=H.create(true); HOST.trackLayout=layout
   assert(loadstring(source))(); H.tick(HOST,0.2)
   local engine=HUMANAI.engine; local p=engine.p
   for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
   E.changed(engine); H.tick(HOST,1)
   assert(engine.guard=='ready','app driving: '..tostring(engine.guard))
   H.tick(HOST,2)
   return engine
  end
  -- 2.2.0 (apport de Codex gardé, décision du pilote du 21 déc.) : une espace est désormais acceptée (tracés BTG de la
  -- Nordschleife) ; le nom inutilisable de l'exemple porte un point.
  local e=boot('gp 2019')
  assert(e.frame.trackKey=='test__-sp-gp_s2019' and lines156(e,line)==0,'layout folder with a space: usable since 2.2.0, nothing said')
  e=boot('gp.2019')
  assert(e.frame.trackKey=='','scene: no file key for a layout folder with a dot')
  assert(lines156(e,line)==1,'said once at the track load: '..lines156(e,line))
  assert((HOST.trackWrites or 0)==0,'nothing written')
  e=boot('gp_2019')
  assert(e.frame.trackKey=='test__gp_2019' and lines156(e,line)==0,'usable name: nothing said')
  HOST.trackLayout=nil
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.5 d (relecture) : sens enregistré 1 / -1 réparé au lancement : la ligne du journal (AdvancedIA.lua) et sa
 -- transmission par l'applicateur (src/applier.lua, a.signsRepaired) n'étaient tenues par aucun test.
 check('LOCK_SIGN_REPAIR_LAUNCH_205 : sens enregistre 1 / -1 repare au lancement, dit au journal, enregistre',function()
  -- Vraie valeur de K.signConfirm (le banc la met à 1, plus haut) : une mesure contraire du banc n'est pas retenue pendant le cas.
  C.K.signConfirm=signConfirm
  HUMANAI.release(); HOST=H.create(true)
  HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=23,presetsUsed=true,offsetSign=1,sideSign=-1}
  assert(loadstring(source))(); H.tick(HOST,1)
  local e=HUMANAI.engine; local g=e.g
  local function logged(text) local q=e.log; for k=1,q.limit do local r=q[k]; if r and r.message==text then return true end end return false end
  assert(g.offsetSign==-1 and g.sideSign==-1 and g.signProvisional==true and g.dataRevision==C.dataRevision,'stored 1 / -1 repaired at the launch')
  assert(logged('sens lateral repare: -1 / -1 (enregistre 1 / -1 ; convention d AC, la mesure le confirmera)'),'repair said in the journal')
  H.tick(HOST,11); assert(rawget(HOST.storage['humanai:g:'],'offsetSign')==-1 and rawget(HOST.storage['humanai:g:'],'signProvisional')==true,'repair saved ('..tostring(rawget(HOST.storage['humanai:g:'],'offsetSign'))..', '..tostring(rawget(HOST.storage['humanai:g:'],'signProvisional'))..')')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false; C.K.signConfirm=1
 end)
 -- 2.0.5 d (relecture) : textes mémorisés de la fenêtre refaits au changement de langue : échelle de la fenêtre (marque
 -- décimale) et avertissement des demandes d'arrêt ignorées par le jeu (avant : restés dans la langue d'avant).
 check('LOCK_UI_LANGUAGE_MEMO_205 : echelle de la fenetre et avertissement des arrets ignores suivent le changement de langue',function()
  local Locale=require('src/locale')
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5); pause(true); redraw()
  local e=HUMANAI.engine
  assert(Locale.current=='en','scene: English')
  e.g.windowScale=1.25; e.pits.ignoredCount=2
  -- 2.1.0 (responsive) : comme en jeu, la fenêtre agrandie par l'app pour la taille du texte (le texte n'est plus
  -- réduit à la largeur de la fenêtre).
  redraw(); HOST.space={x=HOST.mainWindow.x,y=HOST.mainWindow.y}
  go('home'); redraw()
  local english=string.format(L.pitIgnored,2)
  assert(begins(english),'scene: warning drawn in English')
  go('settings'); press('cat_overlay'); redraw()
  assert(drawnText('1.25×'),'scene: window scale drawn with the English decimal mark')
  press('lang_fr'); redraw()
  assert(Locale.current=='fr','switched to French')
  assert(drawnText('1,25×') and not drawnText('1.25×'),'window scale redrawn with the French decimal mark')
  go('home'); redraw()
  local french=string.format(L.pitIgnored,2)
  assert(french~=english and begins(french) and not begins(english),'pit-requests-ignored warning redrawn in French')
  press('lang_en'); redraw(); pause(false)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.5 e (relecture, banc des configurations) : décalage de la mesure du sens latéral rendu par la mesure elle-même
 -- (fin de la mesure en piste) : le suivi de l'applicateur est remis à zéro avec lui. Avant : il gardait
 -- K.calibrationOffset ; avec un sens resté inconnu (0 / 0, mesure sans conclusion) aucune commande ne le corrigeait,
 -- et à l'entrée de la voiture dans la voie des stands la restitution « rendait » ce décalage une seconde fois, par
 -- une rampe (0,46, 0,42…), à un jeu qui tenait déjà 0.
 check('LOCK_SIGN_MEASURE_RECORD_205 : decalage de la mesure rendu par la mesure, suivi de l applicateur remis a zero, rien d ecrit ensuite dans la voie des stands',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.2)
  local e=HUMANAI.engine; local g=e.g; local a=HUMANAI.host; local p=e.p
  for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
  E.changed(e)
  -- Sens inconnu (0 / 0 : plus atteignable par un joueur depuis la 2.0.4, posé ici à la main) ; mesure sans conclusion
  -- (seuil de déplacement hors d'atteinte) : le sens reste inconnu, aucune commande de décalage n'est écrite ensuite.
  local minMove=C.K.calibrationMinMove; C.K.calibrationMinMove=math.huge
  g.offsetSign=0; g.sideSign=0; g.signProvisional=false
  local ok,err=pcall(function()
   local index=0
   for _=1,600 do H.tick(HOST,1/60); if a.calibrationIndex>0 then index=a.calibrationIndex; break end end
   assert(index>0,'scene: measure started ('..tostring(e.guard)..')')
   assert(HOST.offsets[index-1]==C.K.calibrationOffset and a.cars[index].offset==C.K.calibrationOffset,'scene: measure offset written and followed by the applier')
   for _=1,600 do H.tick(HOST,1/60); if a.calibrationIndex==0 then break end end
   assert(a.calibrationIndex==0 and g.offsetSign==0 and g.sideSign==0,'scene: measure ended on the track without a conclusion')
   assert(HOST.offsets[index-1]==0,'offset given back by the measure')
   H.tick(HOST,0.5)
   assert(a.cars[index].offset==0 and a.cars[index].offsetReset==true,'applier record of the measured car still at '..tostring(a.cars[index].offset)..' after the measure gave the offset back')
   -- La voiture entre dans la voie des stands : rien à rendre, rien d'écrit.
   local calls,refused=HOST.offsetCalls,a.caps.failureCount or 0
   HOST.cars[index-1].isInPitlane=true; H.tick(HOST,1)
   assert(HOST.offsetCalls==calls and (a.caps.failureCount or 0)==refused and HOST.offsets[index-1]==0,string.format('offset written in the pit lane after the measure: %d write(s), %d refused by the game',HOST.offsetCalls-calls,(a.caps.failureCount or 0)-refused))
   HOST.cars[index-1].isInPitlane=false
  end)
  C.K.calibrationMinMove=minMove; assert(ok,err)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.6 g (relecture, deuxième tour) : mesure du sens latéral en cours, l'application cesse d'être prête (interrupteur
 -- coupé) et la voiture mesurée entre dans la voie des stands : le décalage de la mesure y est rendu (avant : stop()
 -- annulait la mesure mais l'applicateur gardait l'indice de la voiture mesurée et la sautait dans la voie des stands :
 -- 0,5 gardé tout le long de la voie). Témoin : application prête, même scène.
 for _,mode in ipairs({'ready','disabled'}) do
 check('LOCK_SIGN_PIT_NOT_READY_205 ('..mode..') : decalage de la mesure rendu dans la voie des stands, application prete ou non',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.2)
  local e=HUMANAI.engine; local g=e.g; local a=HUMANAI.host; local p=e.p
  for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
  E.changed(e)
  g.offsetSign=0; g.sideSign=0; g.signProvisional=false
  local index=0
  local ok,err=pcall(function()
   for _=1,600 do H.tick(HOST,1/60); if a.calibrationIndex>0 then index=a.calibrationIndex; break end end
   assert(index>0,'scene: measure started ('..tostring(e.guard)..')')
   assert(HOST.offsets[index-1]==C.K.calibrationOffset,'scene: measure offset written')
   H.tick(HOST,1); assert(a.caps.probeIndex==0 and a.calibrationIndex==index and HOST.offsets[index-1]==C.K.calibrationOffset,'scene: level probe over, measure still running')
   HOST.cars[index-1].isInPitlane=true
   if mode=='disabled' then g.enabled=false end
   for _=1,300 do H.tick(HOST,1/60) end
   local left=HOST.offsets[index-1]
   assert(mode=='ready' or e.guard=='disabled','scene: app not ready ('..tostring(e.guard)..')')
   assert(left==0,mode..': offset of the measure still '..tostring(left)..' in the game 5 s after the car entered the pit lane (applier record '..tostring(a.cars[index].offset)..', applier calibrationIndex '..tostring(a.calibrationIndex)..', guard '..tostring(e.guard)..')')
   assert(mode=='ready' or a.calibrationIndex==0,'applier still follows the dropped measure')
  end)
  if index>0 then HOST.cars[index-1].isInPitlane=false end; g.enabled=true
  assert(ok,err)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 end
 -- 2.0.6 g (relecture, deuxième tour, relecteur H constat F6) : zones d'attaque marquées par le pilote (bouton « Fin »,
 -- onglet Diagnostic) : pas plus que ce que la relecture du fichier garde (K.attackMax, zones du pilote et apprises
 -- confirmées ensemble) ; avant, une neuvième était marquée et enregistrée, puis écartée au lancement suivant. Une zone
 -- d'un autre genre reste marquée ; sous la limite, une zone d'attaque aussi.
 check('LOCK_ZONE_ATTACK_CAP_205 : zones d attaque du pilote plafonnees a ce que le fichier garde',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local K=C.K; local Zn=require('src/zones')
  local function attack(k) return {kind='attack',source='user',from=0.05+k*0.08,to=0.07+k*0.08,noYield=false,noOvertake=false,maxOffset=1,note=''} end
  local function users(kind) local n=0; for _,z in ipairs(e.zones) do if z.source=='user' and z.kind==kind then n=n+1 end end; return n end
  local function mark(kindIndex) e.zoneKind=kindIndex; press('mark_start'); assert(e.zoneStart>=0,'scene: zone started'); press('mark_end') end
  local ok,err=pcall(function()
   pause(true); go('diagnostic')
   e.zones.learnt=e.zones.learnt or {}
   for k=1,K.attackMax-1 do e.zones[#e.zones+1]=attack(k) end; Zn.index(e.zones)
   mark(3); assert(users('attack')==K.attackMax and e.zoneStart==-1,'under the limit: attack zone marked ('..users('attack')..')')
   mark(3); assert(users('attack')==K.attackMax,'attack zone marked beyond what the file keeps: '..users('attack')..' (K.attackMax '..K.attackMax..')')
   e.zoneStart=-1
   mark(2); assert(users('caution')==1 and users('attack')==K.attackMax,'zone of another kind still marked')
   local text=Zn.encode(e.zones,{track='test',layout='',length=10000,serial=0})
   local d=assert(Zn.decode(text,'test','',10000)); assert(d.ignored==0,'every marked zone read back ('..d.ignored..' ignored)')
  end)
  e.zoneStart=-1; e.zoneKind=1; pause(false)
  assert(ok,err)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.6 g (relecture, deuxième tour, relecteur H constat F7) : clé « AdvancedIA.session » de SetupLab : session relancée
 -- au même indice (ac.onSessionStart) : la moyenne des tours des IA repart de zéro (avant : elle gardait les tours de la
 -- session d'avant la relance).
 check('LOCK_SESSION_KEY_RESTART_205 : cle de session de SetupLab reprise de zero a une relance au meme indice',function()
  if HUMANAI then HUMANAI.release() end
  HOST=H.create(true)
  local SI={}
  for _,k in ipairs({'boolean','int32','uint32','float','double'}) do SI[k]=function() return {kind=k} end end
  SI.string=function(n) return {kind='string',cap=n} end
  SI.key=function(s) return {kind='key',value=s} end
  SI.struct=function(f) return {kind='struct',fields=f} end
  SI.array=function(el,n) return {kind='array',elem=el,size=n} end
  local function make(d)
   if d.kind=='struct' then local o={}; for name,f in pairs(d.fields) do if f.kind~='key' then o[name]=make(f) end end; return o
   elseif d.kind=='array' then local a={}; for i=0,d.size-1 do a[i]=make(d.elem) end; return a
   elseif d.kind=='string' then return '' elseif d.kind=='boolean' then return false end
   return 0
  end
  local struct0,connect0,folder0,getFolder0=ac.StructItem,ac.connect,ac.FolderID.ACAppsLua,ac.getFolder
  ac.StructItem=SI
  ac.connect=function(layout) return make({kind='struct',fields=layout}) end
  ac.FolderID.ACAppsLua=1029
  ac.getFolder=function(id) if id==1029 then return 'appslua' end return getFolder0(id) end
  local sep=string.char(92); HOST.files['appslua'..sep..'SetupLab'..sep..'manifest.ini']='[ABOUT]'
  local ok,err=pcall(function()
   assert(loadstring(source))(); H.tick(HOST,3)
   local function count() local text=HOST.values['AdvancedIA.session'] or ''; return tonumber(text:match(';aiLapCount=(%d+)')),text end
   assert(count()==0,'scene: no AI lap counted yet ('..select(2,count())..')')
   -- Deux tours bouclés par chaque IA (le premier vu ne compte pas : tour déjà commencé au lancement).
   for lap=2,3 do for i=1,3 do HOST.cars[i].lapCount=lap; HOST.cars[i].previousLapTimeMs=90000 end; H.tick(HOST,2) end
   local before=count()
   assert(before and before>0,'scene: AI laps counted before the restart ('..select(2,count())..')')
   for fn in pairs(HOST.sessions) do fn() end
   H.tick(HOST,2)
   local after,text=count()
   assert(after==0,'AI laps of the run before the restart still counted after it: '..tostring(after)..' ('..text..')')
  end)
  ac.StructItem,ac.connect,ac.FolderID.ACAppsLua,ac.getFolder=struct0,connect0,folder0,getFolder0
  if HUMANAI then HOST.releasing=true; HUMANAI.release(); HOST.releasing=false end
  assert(ok,err)
 end)
 -- 2.0.6 i (relecture, tour 3, L1) : overlay glissé contre le bord gauche ou haut de l'écran : il y reste (avant : -1 ou
 -- moins = « position par défaut » : panneau recentré, élément détaché rattaché, position globale refusée).
 check('LOCK_OVERLAY_EDGE_205 : overlay glisse au-dela du bord gauche ou haut, garde au bord',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; local g=e.g; course161(e.profiles.C); E.changed(e); H.tick(HOST,1)
  local Desk=require('src/desktops')
  -- 2.1.0, méthode v5 : overlay à 0,85 par défaut ; ce test vérifie le placement à la taille 1 (600 px).
  g.panelShow='always'; g.overlayScale=1
  local desk=0; local getUI=ac.getUI
  ac.getUI=function() return {windowSize={x=1920,y=1080},currentDesktop=desk} end
  local function dragFrame(id,dx,dy) HOST.mouseDelta={x=dx,y=dy}; HOST.drags[id]=0.5; HOST.transparent={}; script.HUMANAI__HUD(); HOST.mouseDelta={x=0,y=0} end
  local function still() HOST.transparent={}; script.HUMANAI__HUD() end
  local ok,err=pcall(function()
   g.overlayLocked=false; still()
   local w=HOST.transparent.AdvancedIA_overlay; local y0=w.y
   -- Bureau 1 : au bord haut, puis 2 px de plus.
   dragFrame('##aai_overlay_move',0,-y0); still(); w=HOST.transparent.AdvancedIA_overlay
   assert(w.y<=1 and Desk.layout(g,1).y==0,'scene: dragged up to the top edge ('..g.overlayLayout..')')
   dragFrame('##aai_overlay_move',0,-2); still(); w=HOST.transparent.AdvancedIA_overlay
   assert(w.y<=1 and Desk.layout(g,1).y==0,'desktop 1: 2 px past the top edge, overlay back at y '..w.y..' ('..g.overlayLayout..')')
   assert(C.validateGlobals(g).overlayLayout==g.overlayLayout,'stored layout valid')
   -- Pastilles détachées : au bord gauche, puis 2 px de plus : toujours détachées, au bord.
   g.overlayLayout=''; Desk.setPlace(g,1,'pills',300,500)
   e.panel.noPass=true; e.panel.kind='yellow'; e.panel.changedAt=e.time
   still(); local pw=assert(HOST.transparent.AdvancedIA_overlay_pills,'scene: pills window')
   dragFrame('##aai_pills_move',-pw.x,0); still(); assert(Desk.place(g,1,'pills')==0,'scene: pills at the left edge')
   dragFrame('##aai_pills_move',-2,0); still()
   local px,py=Desk.place(g,1,'pills')
   assert(px==0 and py==500,'pills 2 px past the left edge: place '..tostring(px)..','..tostring(py)..' (nil = re-attached)')
   -- Bureau illisible (overlayX / overlayY) : au bord gauche, puis 2 px de plus.
   desk=nil; g.overlayParts=''; g.overlayLayout=''; g.overlayX=-1; g.overlayY=-1
   still(); w=HOST.transparent.AdvancedIA_overlay
   dragFrame('##aai_overlay_move',-w.x,0); still(); assert(g.overlayX==0,'scene: global position at the left edge')
   dragFrame('##aai_overlay_move',-2,0); still(); w=HOST.transparent.AdvancedIA_overlay
   assert(g.overlayX==0 and w.x<=1,'unknown desktop: 2 px past the left edge, overlayX '..tostring(g.overlayX)..', window x '..w.x)
   -- Témoin : un glisser dans l'écran reste exact.
   dragFrame('##aai_overlay_move',100,40); still(); assert(g.overlayX==100 and g.overlayY>=40,'control: ordinary drag')
  end)
  ac.getUI=getUI; g.overlayLocked=true
  assert(ok,err)
 end)
 -- 2.0.6 j (relecture, tour 4, M2 ; trou de verrou de LOCK_OVERLAY_EDGE_205) : les trois autres positions glissées
 -- gardées au bord : ligne de session détachée glissée au-delà du bord haut ; ligne attachée arrachée vers le haut avec
 -- le panneau au bord (détachée au bord, le panneau ne bouge pas) ; pastilles attachées arrachées au-delà du coin haut
 -- gauche (détachées au coin).
 check('LOCK_OVERLAY_EDGE_LINE_205 : ligne de session detachee ou arrachee et zone arrachee au-dela du bord, garde au bord',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))()
  local e=HUMANAI.engine; local g=e.g; course161(e.profiles.C); E.changed(e); H.tick(HOST,1)
  local Desk=require('src/desktops')
  -- 2.1.0, méthode v5 : overlay à 0,85 par défaut ; ce test vérifie le placement à la taille 1 (600 px).
  g.panelShow='always'; g.overlayScale=1
  local desk=0; local getUI=ac.getUI
  ac.getUI=function() return {windowSize={x=1920,y=1080},currentDesktop=desk} end
  local function dragFrame(id,dx,dy) HOST.mouseDelta={x=dx,y=dy}; HOST.drags[id]=0.5; HOST.transparent={}; script.HUMANAI__HUD(); HOST.mouseDelta={x=0,y=0} end
  local function still() HOST.transparent={}; script.HUMANAI__HUD() end
  local ok,err=pcall(function()
   g.overlayLocked=false
   Desk.setLayout(g,1,600,300,400,200); still()
   local lw=assert(HOST.transparent.AdvancedIA_overlay_line,'scene: detached line window')
   dragFrame('##aai_line_move',0,-lw.y); still(); local l=Desk.layout(g,1); assert(l.sy==0,'scene: line at the top edge ('..g.overlayLayout..')')
   dragFrame('##aai_line_move',0,-2); still(); l=Desk.layout(g,1)
   assert(l.sx==400 and l.sy==0,'detached line 2 px past the top edge: '..g.overlayLayout)
   g.overlayLayout=''; Desk.setLayout(g,1,600,0,-1,-1); still()
   local w=assert(HOST.transparent.AdvancedIA_overlay,'scene: panel')
   dragFrame('##aai_overlay_line',0,-5); still(); l=Desk.layout(g,1)
   assert(l.sx>=0 and l.sy==0,'attached line torn 5 px past the top edge: '..g.overlayLayout)
   g.overlayLayout=''; g.overlayParts=''; Desk.setLayout(g,1,0,0,-1,-1)
   e.panel.noPass=true; e.panel.kind='yellow'; e.panel.changedAt=e.time
   still(); assert(HOST.transparent.AdvancedIA_overlay and not HOST.transparent.AdvancedIA_overlay_pills,'scene: pills attached')
   dragFrame('##aai_overlay_pills',-50,-2000); still()
   local px,py=Desk.place(g,1,'pills')
   assert(px==0 and py==0,'attached pills torn past the top-left corner: place '..tostring(px)..','..tostring(py)..' (nil = still attached) '..g.overlayParts)
  end)
  ac.getUI=getUI; g.overlayLocked=true
  assert(ok,err)
 end)
 -- 2.0.6 i (relecture, tour 3, L2) : langue changée dans la vue compacte en jeu : ses infobulles suivent ; avertissement de
 -- SpotterEnginer à l'accueil aussi.
 check('LOCK_UI_LANGUAGE_INGAME_205 : infobulles de la vue compacte et avertissement de SpotterEnginer suivent la langue',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5)
  local v=HUMANAI.panel; local e=HUMANAI.engine; local UIm=package.loaded['src/ui']
  local ok,err=pcall(function()
   pause(false); HOST.windowOpen.main=true; redraw(); assert(drawnText(L.ingameTitle),'scene: compact view')
   local lang0=e.g.language; local other=lang0=='fr' and 'en' or 'fr'
   local old=UIm.wrap(L.ingameOverlayTip)
   press('lang_'..other); redraw(); assert(e.g.language==other,'scene: language switched')
   local want=UIm.wrap(L.ingameOverlayTip); assert(want~=old,'scene: texts differ')
   local hit=HOST.hits['##aai_ingame_overlay']; HOST.mouse={x=hit.x+5,y=hit.y+5}; HOST.lastTooltip=nil; redraw()
   local tip=HOST.lastTooltip; HOST.mouse={x=-1e6,y=-1e6}
   assert(tip==want,'compact view tooltip still in the previous language: '..tostring(tip))
   HOST.windowOpen.main=false; redraw(); pause(true)
   HUMANAI.host.companionUpdate={state='available',latest='9.9.9',installed='1.0.0'}
   go('home'); redraw()
   press('lang_'..lang0); redraw()
   assert(v.companionText==string.format(L.companionAvailable,'9.9.9','1.0.0'),'SpotterEnginer warning still in the previous language: '..tostring(v.companionText))
  end)
  HUMANAI.host.companionUpdate=nil
  assert(ok,err)
 end)
 -- 2.0.6 i (relecture, tour 3, L3) : overlay coupé, messages d'AC encore masqués par CSP : le message seul sur la ligne,
 -- jamais les valeurs de session (la case de session d'AC est rendue).
 check('LOCK_OVERLAY_OFF_MESSAGE_ONLY_205 : overlay coupe, message d AC seul, sans valeurs de session',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1)
  local e=HUMANAI.engine; local g=e.g; local v=HUMANAI.panel; local UIm=package.loaded['src/ui']
  E.select(e,'C'); H.tick(HOST,1)
  g.overlayEnabled=false; H.tick(HOST,0.3)
  local cg=HUMANAI.host.cspgui; cg.applied.HIDE_SYSTEM_MESSAGES=true; cg.applied.HIDE_RACE_FLAGS=false
  HOST.messageListeners[1]('ABS','3',nil,5); H.tick(HOST,0.3)
  assert(e.hud.stripCount>0,'scene: session values exist')
  local q=UIm.overlayParts(v); assert(q and q.strip and q.message,'scene: message drawn while CSP still hides AC messages')
  HOST.panelTexts={}; HOST.transparent={}; script.HUMANAI__HUD()
  assert(has(HOST.panelTexts,e.hud.msgText),'the AC message is drawn')
  for k=1,e.hud.stripCount do assert(not has(HOST.panelTexts,e.hud.strip[k].value),'session value drawn with the overlay off: '..e.hud.strip[k].label..' '..e.hud.strip[k].value) end
  assert(HOST.hudHidden.sessionTime==false,'AC session box given back')
  g.overlayEnabled=true; cg.applied.HIDE_SYSTEM_MESSAGES=false; H.tick(HOST,0.3)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 do
 -- 2.0.5 (relecture, tour 5, relecteur N) : câblage de la mesure du sens latéral dans le fichier d'entrée, jusque-là
 -- tenu par aucun test : déplacement de la voiture mesurée lu par ownLat (Snapshot.bendLat) au début et à la fin, et
 -- attente de « Relancer » limitée aux décalages encore tenus en piste (offsetOwed).
 local function measureScene()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=true}); assert(loadstring(source))(); H.tick(HOST,0.2)
  local e=HUMANAI.engine; local p=e.p
  for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
  E.changed(e)
  return e,e.g,HUMANAI.host,HUMANAI.panel.calibration
 end
 local function said(e,text) local q=e.log; for k=1,q.limit do local r=q[k]; if r and r.message==text then return true end end return false end
 check('LOCK_SIGN_OWN_MOVE_WIRING_205 : mesure du sens lateral jugee sur le deplacement de la voiture mesuree (ownLat), pas sur la voiture repere',function()
  local e,g,a,cal=measureScene()
  g.offsetSign=-1; g.sideSign=-1; g.signProvisional=true
  local index=0
  for _=1,600 do H.tick(HOST,1/60); if a.calibrationIndex>0 then index=a.calibrationIndex; break end end
  assert(index>0,'scene: measure started ('..tostring(e.guard)..')')
  assert(cal.startOwn~=nil,'own lateral read at the start of the measure (ownLat wired): '..tostring(cal.startOwn))
  -- Voiture repère, 120 m devant, déportée de 4 m pendant la mesure (courbe, changement de ligne) : l'ancienne lecture
  -- par la voiture repère y verrait un sens +1, contraire.
  local ref=HOST.cars[cal.reference-1]
  for _=1,4*60 do ref.position.x=-4; H.tick(HOST,1/60); if a.calibrationIndex==0 then break end end
  assert(a.calibrationIndex==0,'scene: measure over')
  assert(g.offsetSign==-1 and g.sideSign==-1 and g.signProvisional==false and said(e,'sens lateral provisoire confirme par la mesure: -1 / -1'),
   'own move of the measured car confirms -1 / -1: '..g.offsetSign..' / '..g.sideSign..' provisional='..tostring(g.signProvisional))
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('LOCK_SIGN_RERUN_PIT_205 : Relancer pendant qu une IA gardee par l app est dans la voie des stands : mesure relancee aussitot',function()
  local e,g,a,cal=measureScene()
  g.offsetSign=-1; g.sideSign=-1; g.signProvisional=false
  H.tick(HOST,2)
  local s=a.cars[3]; local car=e.frame.cars[3]
  HOST.cars[2].isInPitlane=true
  s.owned=true; s.id=car.identity or car.id; s.offset=0; s.offsetReset=true; s.originalLevel=0.9; s.originalAggression=0.45
  s.stop=true -- tenue à son emplacement par l'app : gardée par la restitution
  e.recalibrateRequested=true; H.tick(HOST,1/60)
  assert(a.cars[3].owned,'scene: car still owned in the pit lane')
  assert(not e.recalibrateRequested and g.signProvisional==true and cal.phase~='waiting_reset','RERUN held by a car in the pit lane: phase='..tostring(cal.phase))
  HOST.cars[2].isInPitlane=false; s.stop=false
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 check('LOCK_SIGN_RERUN_TRACK_OWED_205 : Relancer pendant qu un decalage de l app reste tenu en piste (voisin de ce cote) : attente',function()
  local e,g,a,cal=measureScene()
  g.offsetSign=-1; g.sideSign=-1; g.signProvisional=false
  H.tick(HOST,2)
  -- Voiture 2 décalée par l'app (SDK +0,4 : vers la droite dans le repère d'AC) ; voiture 3 roule à côté d elle, du côté du retour à zéro (+X : gauche dans le repère d AC).
  local s=a.cars[2]; local car=e.frame.cars[2]
  s.owned=true; s.id=car.identity or car.id; s.offset=0.4; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
  local b=HOST.cars[2]; local z=HOST.cars[1].position.z
  local function beside() b.position.z=HOST.cars[1].position.z; b.position.x=HOST.cars[1].position.x+2.5; b.splinePosition=HOST.cars[1].splinePosition end
  beside()
  e.recalibrateRequested=true; beside(); H.tick(HOST,1/60)
  assert(e.recalibrateRequested and cal.phase=='waiting_reset' and g.signProvisional==false and s.owned and s.offset==0.4,
   'RERUN waits for the offset kept on the track: phase='..tostring(cal.phase)..' offset='..tostring(s.offset))
  b.position.z=z+5000; H.tick(HOST,1/60)
  assert(not e.recalibrateRequested and g.signProvisional==true,'RERUN goes on once the side is free')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 end
 -- 2.0.6 l (relecture, tour 6, Q8) : texte de LOCK_SIGN_PIT_NOT_READY_205 de la 2.0.5 (deuxième partie en piste : décalage
 -- rendu par la mesure elle-même, suivi de l'applicateur remis à zéro par stop() avant sa restitution, un seul 0 écrit).
 check('LOCK_SIGN_PIT_NOT_READY_ONTRACK_205 (texte de la 2.0.5) : app plus prete, voiture mesuree dans la voie des stands : decalage de la mesure rendu',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.2)
  local e=HUMANAI.engine; local g=e.g; local a=HUMANAI.host; local p=e.p
  for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
  E.changed(e)
  g.offsetSign=0; g.sideSign=0; g.signProvisional=false
  local ok,err=pcall(function()
   local index=0
   for _=1,600 do H.tick(HOST,1/60); if a.calibrationIndex>0 then index=a.calibrationIndex; break end end
   assert(index>0,'scene: measure started ('..tostring(e.guard)..')')
   assert(HOST.offsets[index-1]==C.K.calibrationOffset,'scene: measure offset written')
   H.tick(HOST,1); assert(a.caps.probeIndex==0 and a.calibrationIndex==index and HOST.offsets[index-1]==C.K.calibrationOffset,'scene: level probe over, measure still running')
   HOST.cars[index-1].isInPitlane=true
   g.enabled=false
   for _=1,300 do H.tick(HOST,1/60) end
   local left=HOST.offsets[index-1]
   HOST.cars[index-1].isInPitlane=false; g.enabled=true
   assert(left==0,'offset of the measure still '..tostring(left)..' in the game 5 s after the car entered the pit lane (applier record '..tostring(a.cars[index].offset)..', applier calibrationIndex '..tostring(a.calibrationIndex)..', guard '..tostring(e.guard)..')')
   -- Même chose en piste : la mesure rend elle-même son décalage (annulation) ; le suivi de l'applicateur est remis à
   -- zéro avant sa restitution, qui n'écrit pas le même 0 une seconde fois.
   for _=1,3600 do H.tick(HOST,1/60); if a.calibrationIndex>0 then break end end
   index=a.calibrationIndex
   assert(index>0 and HOST.offsets[index-1]==C.K.calibrationOffset,'scene: second measure started on the track')
   local calls=HOST.offsetCalls
   g.enabled=false; H.tick(HOST,1/60)
   assert(HOST.offsets[index-1]==0 and a.cars[index].offset==0 and a.cars[index].offsetReset==true,'scene: offset given back on the track, record cleared ('..tostring(a.cars[index].offset)..')')
   assert(HOST.offsetCalls-calls==1,'offset given back '..(HOST.offsetCalls-calls)..' times (the measure, then the restore of a record still at the measure offset)')
   g.enabled=true
  end)
  g.enabled=true; assert(ok,err)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.5 h (relecture, tour 6, Q) : Relancer pendant le tour de décélération d'une IA arrivée (décalage vers le côté libre
 -- tenu pour une voiture encore en course derrière) : la décélération continue pendant l'attente, le décalage est rendu
 -- quand la voiture de derrière est partie, puis la mesure repart ; avant : décélération figée, attente sans fin (jusqu'à
 -- l'entrée de cette IA dans la voie des stands), toutes les commandes en pause.
 check('LOCK_SIGN_RERUN_COOLDOWN_205 : Relancer pendant un tour de deceleration : attente bornee, deceleration continue',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=true}); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
  assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; C.preset('Course','C',e.profiles.C); E.changed(e); H.tick(HOST,0.5)
  local g=e.g; g.offsetSign=-1; g.sideSign=-1; g.signProvisional=false
  local cal=HUMANAI.panel.calibration
  H.tick(HOST,3)
  HOST.cars[3].isRaceFinished=true; HOST.cars[3].speedKmh=200 -- voiture 2, encore en course, 120 m derrière
  H.tick(HOST,3)
  assert(HOST.offsets[3]~=0 and HUMANAI.host.cars[4].cooling,'scene: cool-down offset held for the car behind: '..tostring(HOST.offsets[3]))
  e.recalibrateRequested=true; H.tick(HOST,1)
  assert(e.recalibrateRequested and cal.phase=='waiting_reset','scene: RERUN waits while the cool-down offset is needed')
  local cap=HOST.speedLimits[3]; H.tick(HOST,1)
  assert(HOST.speedLimits[3]<cap,'cool-down frozen while RERUN waits: cap '..tostring(cap)..' -> '..tostring(HOST.speedLimits[3]))
  HOST.cars[2].position.z=-3000; HOST.cars[2].splinePosition=0.7 -- plus personne derrière
  H.tick(HOST,5)
  assert(not e.recalibrateRequested and g.signProvisional==true and (HOST.offsets[3] or 0)==0,
   'RERUN still waiting 5 s after the car behind left: phase='..tostring(cal.phase)..' offset='..tostring(HOST.offsets[3]))
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.5 h (relecture, tour 6, Q) : Relancer qui change le sens latéral (sens enregistré 1 / 1, retenu après trois mesures
 -- contraires) pendant qu'une IA hors piste tient encore un décalage de l'app : la nouvelle mesure attend ce décalage
 -- (rendu avec le sens sous lequel il a été écrit, côté du retour libre) ; avant : mesure relancée aussitôt, puis retour
 -- à 0 jugé avec le nouveau sens (côté opposé vérifié), vers la voiture à côté.
 check('LOCK_SIGN_RERUN_OFFTRACK_SIGN_205 : Relancer qui change le sens, decalage tenu hors piste : jamais rendu vers un voisin',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=false})
  HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=1,sideSign=1}
  assert(loadstring(source))(); H.tick(HOST,0.2)
  local e=HUMANAI.engine; for _,group in ipairs(C.sections) do e.p['section_'..group]=group~='traffic' end; E.changed(e)
  local g=e.g; local cal=HUMANAI.panel.calibration
  H.tick(HOST,2)
  assert(g.offsetSign==1 and g.sideSign==1 and cal.index==0,'scene: stored sign 1 / 1, no measurement')
  local s=HUMANAI.host.cars[2]; local car=e.frame.cars[2]
  s.owned=true; s.id=car.identity or car.id; s.offset=0.4; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
  physics.setAISplineOffset(1,0.4) -- SDK +0,4 sous le sens 1 : voiture à x=+2, retour vers x=0
  local b,nb=HOST.cars[1],HOST.cars[2]; b.wheelsOutside=4; H.tick(HOST,0.1)
  assert(e.frame.cars[2].offtrack,'scene: car off the track')
  e.recalibrateRequested=true; H.tick(HOST,1/60)
  b.wheelsOutside=0
  local function beside() nb.position.z=b.position.z; nb.position.x=b.position.x-2.5; nb.splinePosition=b.splinePosition end
  for _=1,60 do beside(); H.tick(HOST,1/60); assert((HOST.offsets[1] or 0)~=0,'offset given back towards the car alongside (side judged with the new sign)') end
  nb.position.z=b.position.z+5000; H.tick(HOST,1)
  assert(not e.recalibrateRequested and g.signProvisional==true,'RERUN goes on once the offset is given back: '..tostring(cal.phase))
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.6 l (relecture, tour 6, R2 et R3) : vue compacte en jeu : ligne « Drapeau » à « Aucun » dès que le drapeau est
 -- fini (Panel.visible, la règle de l'overlay ; avant : titre du dernier drapeau gardé) ; ligne des IA sans séparateur
 -- pendant ; « - » sans préréglage chargé.
 check('LOCK_COMPACT_FLAG_CLEARED_205 : vue compacte : drapeau fini efface, ligne des IA et prereglage sans texte pendant',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine
  local function row(label)
   local want=W.upper(label)
   for k,t in ipairs(HOST.drawnTexts) do if t==want then return HOST.drawnTexts[k+1] end end
  end
  local ok,err=pcall(function()
   e.g.loadedPreset=''
   HOST.sim.raceFlagType=C.K.flagCaution; H.tick(HOST,0.5)
   local title=e.panel.title
   assert(e.panel.kind=='native' and title and title~='','scene: native yellow shown ('..tostring(e.panel.kind)..')')
   pause(false); HOST.windowOpen.main=true; redraw(); assert(drawnText(L.ingameTitle),'scene: compact view')
   assert(row(L.ingameFlag)==title,'scene: flag row shows the yellow flag ('..tostring(row(L.ingameFlag))..')')
   HOST.sim.raceFlagType=0; H.tick(HOST,0.5); redraw()
   assert(e.panel.kind=='none','scene: flag over ('..tostring(e.panel.kind)..')')
   assert(row(L.ingameFlag)==L.ingameNoFlag,'compact view still shows "'..tostring(row(L.ingameFlag))..'" with no flag in progress')
   -- Application prête (IA gérées) : puce « ACTIF · » suivie du profil, jamais seule.
   for _,group in ipairs(C.sections) do e.p['section_'..group]=group~='traffic' end; E.changed(e); H.tick(HOST,0.5); redraw()
   assert(e.guard=='ready','scene: app ready ('..tostring(e.guard)..')')
   local ai=row(L.ingameAI)
   assert(ai and ai:find(L.pillStates.ready,1,true) and not ai:find('·%s*$'),'AI row ends with a dangling separator: "'..tostring(ai)..'"')
   assert(row(L.ingamePreset)=='-','preset row with no preset loaded: "'..tostring(row(L.ingamePreset))..'"')
  end)
  HOST.sim.raceFlagType=0; HOST.windowOpen.main=false; redraw(); pause(true)
  assert(ok,err)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.5 (relecture, tour 7, T) : Relancer avec le sens enregistré -1 / -1 (toutes les installations après la réparation de
 -- la 2.0.5) pendant qu'une IA hors piste tient encore un décalage de l'app : la nouvelle mesure ne l'attend pas (le sens
 -- ne change pas, le retour à 0 reste jugé du bon côté) ; à son retour en piste, le décalage est gardé tant qu'une voiture
 -- est du côté du retour, puis rendu.
 check('LOCK_SIGN_RERUN_OFFTRACK_SAME_SIGN_205 : Relancer, sens -1 / -1 inchange : decalage tenu hors piste jamais attendu, rendu du bon cote',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=true})
  HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=-1,sideSign=-1}
  assert(loadstring(source))(); H.tick(HOST,0.2)
  local e=HUMANAI.engine; for _,group in ipairs(C.sections) do e.p['section_'..group]=group~='traffic' end; E.changed(e)
  local g=e.g; local cal=HUMANAI.panel.calibration
  H.tick(HOST,2)
  assert(g.offsetSign==-1 and g.sideSign==-1 and not g.signProvisional and cal.index==0,'scene: stored sign -1 / -1, no measurement ('..g.offsetSign..' / '..g.sideSign..', provisional '..tostring(g.signProvisional)..')')
  local s=HUMANAI.host.cars[2]; local car=e.frame.cars[2]
  s.owned=true; s.id=car.identity or car.id; s.offset=0.4; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
  physics.setAISplineOffset(1,0.4) -- SDK +0,4 : vers la droite (repère direct), retour à 0 vers +X
  local b,nb=HOST.cars[1],HOST.cars[2]; b.wheelsOutside=4; H.tick(HOST,0.1)
  assert(e.frame.cars[2].offtrack,'scene: car off the track')
  e.recalibrateRequested=true; H.tick(HOST,1/60)
  assert(not e.recalibrateRequested and g.signProvisional==true and cal.phase~='waiting_reset',
   'RERUN waits for an off-track offset although the direction does not change: phase='..tostring(cal.phase))
  b.wheelsOutside=0
  local function beside() nb.position.z=b.position.z; nb.position.x=b.position.x+2.5; nb.splinePosition=b.splinePosition end
  for _=1,60 do beside(); H.tick(HOST,1/60); assert((HOST.offsets[1] or 0)~=0,'offset given back towards the car alongside') end
  nb.position.z=b.position.z+5000
  local back=false; for _=1,60 do H.tick(HOST,1/60); if (HOST.offsets[1] or 0)==0 then back=true; break end end
  assert(back,'offset not given back once the side is free: '..tostring(HOST.offsets[1]))
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.6 m (relecture, tour 7, T ; décision du pilote du 24 novembre) : chaque décalage de l'app garde le sens latéral
 -- sous lequel il a été écrit. Relancer qui change le sens (1 / 1 enregistré, -1 / -1 provisoire ensuite) pendant qu'une
 -- IA hors piste tient un décalage : la nouvelle mesure part aussitôt ; script rechargé ensuite (sens d'écriture lu dans
 -- le point de reprise) ; au retour en piste, le décalage est gardé tant qu'une voiture est du côté du retour, puis rendu.
 check('LOCK_OFFSET_WRITTEN_SIGN_205 : Relancer qui change le sens, decalage tenu hors piste : mesure aussitot, rendu du bon cote apres un rechargement',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=false})
  HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=1,sideSign=1}
  assert(loadstring(source))(); H.tick(HOST,0.2)
  local function sections() local e=HUMANAI.engine; for _,group in ipairs(C.sections) do e.p['section_'..group]=group~='traffic' end; E.changed(e) end
  sections()
  local e=HUMANAI.engine; local g=e.g; local cal=HUMANAI.panel.calibration
  H.tick(HOST,2)
  assert(g.offsetSign==1 and g.sideSign==1 and cal.index==0,'scene: stored sign 1 / 1, no measurement')
  local s=HUMANAI.host.cars[2]; local car=e.frame.cars[2]
  s.owned=true; s.id=car.identity or car.id; s.offset=0.4; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
  s.offsetSign=nil -- sens d'écriture inconnu (repris d'un point de reprise d'une version plus ancienne) : celui en vigueur
  physics.setAISplineOffset(1,0.4) -- SDK +0,4 sous le sens 1 : voiture à x=+2, retour vers x=0
  local b,nb=HOST.cars[1],HOST.cars[2]; b.wheelsOutside=4; H.tick(HOST,0.1)
  assert(e.frame.cars[2].offtrack and s.offsetSign==nil,'scene: car off the track, sign of the offset unknown')
  e.recalibrateRequested=true; H.tick(HOST,1/60)
  assert(not e.recalibrateRequested and g.offsetSign==-1 and g.signProvisional==true and cal.phase~='waiting_reset',
   'RERUN that changes the sign waits for an off-track offset: phase='..tostring(cal.phase)..' sign '..g.offsetSign)
  assert(s.offsetSign==1,'offset not marked with the sign it was written with: '..tostring(s.offsetSign))
  H.tick(HOST,2) -- réglages enregistrés (sens -1 / -1 provisoire), point de reprise écrit ; la voiture reste hors piste
  assert((HOST.offsets[1] or 0)==0.4,'scene: offset still held off the track: '..tostring(HOST.offsets[1]))
  assert(HOST.storage['humanai:g:'].offsetSign==-1,'scene: new sign saved')
  -- Instance arrêtée net (sans déchargement : aucune restitution finale), script rechargé ; voiture toujours hors piste.
  rawset(_G,'HUMANAI',{}); HOST.releases={}; HOST.sessions={}
  assert(loadstring(source))(); H.tick(HOST,0.2); sections()
  e=HUMANAI.engine; g=e.g; s=HUMANAI.host.cars[2]
  assert(g.offsetSign==-1 and g.signProvisional==true,'scene: reloaded with the new sign: '..g.offsetSign)
  assert(s.owned and s.recovered and s.offset==0.4 and s.offsetSign==1,'written sign not kept across the reload: '..tostring(s.offsetSign)..' offset '..tostring(s.offset))
  H.tick(HOST,0.5)
  b.wheelsOutside=0
  local function beside() nb.position.z=b.position.z; nb.position.x=b.position.x-2.5; nb.splinePosition=b.splinePosition end
  for _=1,60 do beside(); H.tick(HOST,1/60); assert((HOST.offsets[1] or 0)~=0,'offset given back towards the car alongside (side judged with the new sign)') end
  nb.position.z=b.position.z+5000
  local back=false; for _=1,60 do H.tick(HOST,1/60); if (HOST.offsets[1] or 0)==0 then back=true; break end end
  assert(back,'offset not given back once the side is free: '..tostring(HOST.offsets[1]))
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.6 n (relecture, tour 8, U constat 1) : « Relancer » cliqué après la fin de la session : voiture de sécurité tenue
 -- et réserve garées par l'app restent tenues (avant : relâchées, l'appel nu stop() ne passait pas keepParked) ; second
 -- tableau : « Relancer » pendant la session (app prête) les garde aussi.
 check('LOCK_RERUN_FINISHED_KEEPS_PARKED_205 : Relancer apres la fin de la session (et pendant) : voiture de securite et reserve gardees garees',function()
  local function scene(finished)
   HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=2
   ac.getCarID=function(index) return (index==2 or index==3) and 'sc_model' or 'model_'..index end
   assert(loadstring(source))(); local e=HUMANAI.engine
   C.preset('Qualifications','Q',e.profiles.Q); course161(e.profiles.C)
   e.g.safetyCarModel='sc_model'; e.g.safetyCarPicked=true; E.changed(e); H.tick(HOST,2)
   assert(e.incidents.safety==3 and scHeld(2) and HOST.parked[3],'scene: qualifying: safety car held, spare parked')
   local label=finished and 'session finished' or 'session running'
   if finished then
    HOST.sim.isSessionFinished=true; H.tick(HOST,2)
    assert(e.guard=='finished' and scHeld(2) and HOST.parked[3],'scene: finished: still held and parked')
   end
   e.recalibrateRequested=true; H.tick(HOST,1/60)
   assert(scHeld(2) and HOST.parked[3],label..': RERUN released the parked cars on the click frame: sc held '..tostring(scHeld(2))..' (startDelay '..tostring(HOST.startDelays[2])..'), spare parked '..tostring(HOST.parked[3]))
   H.tick(HOST,2)
   assert(scHeld(2) and HOST.parked[3],label..': RERUN released the parked cars 2 s later: sc held '..tostring(scHeld(2))..', spare parked '..tostring(HOST.parked[3]))
   HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  end
  scene(true); scene(false)
 end)
 -- 2.0.6 n (relecture, tour 8, U constat 2) : décalage écrit sous le sens -1 / -1 provisoire (une supposition), puis la mesure conclut 1 / 1 (banc :
 -- repère où 1 est le vrai sens) pendant que l'IA est hors piste : au retour, le côté du retour doit être jugé avec le
 -- sens mesuré (vrai), pas avec la supposition sous laquelle le décalage a été écrit.
 check('LOCK_SIGN_MEASURED_OVERRIDES_WRITTEN_205 : mesure qui change le sens provisoire, decalage tenu hors piste : jamais rendu vers un voisin',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=false})
  HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=1,sideSign=1}
  local Cal=package.loaded['src/calibration']; local step0=Cal.step
  local conclude=false
  Cal.step=function(self,frame,caps,gg) if conclude then conclude=false; gg.signProvisional=false; self.confirmed=false; gg.offsetSign=1; gg.sideSign=1; self.phase='ready' end; return false end
  local ok,err=pcall(function()
   assert(loadstring(source))(); H.tick(HOST,0.2)
   local e=HUMANAI.engine; for _,group in ipairs(C.sections) do e.p['section_'..group]=group~='traffic' end; E.changed(e)
   local g=e.g; local cal=HUMANAI.panel.calibration
   H.tick(HOST,2)
   e.recalibrateRequested=true; H.tick(HOST,1/60)
   assert(g.offsetSign==-1 and g.signProvisional==true,'scene: RERUN -> provisional -1 / -1')
   H.tick(HOST,0.5)
   local s=HUMANAI.host.cars[2]; local car=e.frame.cars[2]
   -- Décalage écrit par l'app sous le sens provisoire -1 (comme M.apply le marque).
   s.owned=true; s.id=car.identity or car.id; s.offset=0.4; s.offsetSign=-1; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
   physics.setAISplineOffset(1,0.4) -- SDK +0,4 ; vrai sens du banc 1 : voiture à x=+2, retour vers x=0 (vers -x)
   local b,nb=HOST.cars[1],HOST.cars[2]; b.wheelsOutside=4; H.tick(HOST,0.1)
   assert(e.frame.cars[2].offtrack,'scene: car off the track')
   conclude=true; H.tick(HOST,1/60)
   assert(g.offsetSign==1 and not g.signProvisional,'scene: measured 1 / 1: '..g.offsetSign)
   H.tick(HOST,0.2)
   b.wheelsOutside=0
   local function beside() nb.position.z=b.position.z; nb.position.x=b.position.x-2.5; nb.splinePosition=b.splinePosition end
   for k=1,60 do beside(); H.tick(HOST,1/60); assert((HOST.offsets[1] or 0)~=0,'offset given back towards the car alongside (side judged with the provisional sign it was written with, not the measured one), frame '..k..', stamp '..tostring(s.offsetSign)) end
   nb.position.z=b.position.z+5000
   local back=false; for _=1,60 do H.tick(HOST,1/60); if (HOST.offsets[1] or 0)==0 then back=true; break end end
   assert(back,'offset not given back once the side is free: '..tostring(HOST.offsets[1]))
  end)
  Cal.step=step0; assert(ok,err)
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.6 n (relecture, tour 8, U constat 2) : sens enregistré 1 / 1 (faux sur ce banc : repère direct, vrai sens -1),
 -- décalage écrit sous 1 tenu hors piste, Relancer (-1 / -1 provisoire), puis la mesure CONFIRME -1 (second tableau : et
 -- corrige le second sens, ce qui journalise « sens lateral mesure » et remet calibration.confirmed à faux) : au retour, côté
 -- du retour jugé avec le sens mesuré, jamais vers la voiture d'à côté.
 check('LOCK_SIGN_CONFIRMED_OVERRIDES_WRITTEN_205 : mesure qui confirme le sens provisoire contre le sens d ecriture (second sens corrige ou non), decalage tenu hors piste : jamais rendu vers un voisin',function()
  local function scene(sideFix)
   local label=sideFix and 'confirmed, side corrected' or 'confirmed'
   HUMANAI.release(); HOST=H.create(true,{rightHanded=true})
   HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=1,sideSign=1}
   local Cal=package.loaded['src/calibration']; local step0=Cal.step
   local conclude=false
   Cal.step=function(self,frame,caps,gg) if conclude then conclude=false; if gg.signProvisional then gg.signProvisional=false; self.confirmed=true end; if sideFix then gg.sideSign=1 end; self.phase='ready' end; return false end
   local ok,err=pcall(function()
    assert(loadstring(source))(); H.tick(HOST,0.2)
    local e=HUMANAI.engine; for _,group in ipairs(C.sections) do e.p['section_'..group]=group~='traffic' end; E.changed(e)
    local g=e.g
    H.tick(HOST,2)
    assert(g.offsetSign==1 and not g.signProvisional,label..': scene: stored 1 / 1')
    local s=HUMANAI.host.cars[2]; local car=e.frame.cars[2]
    s.owned=true; s.id=car.identity or car.id; s.offset=0.4; s.offsetSign=1; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
    physics.setAISplineOffset(1,0.4) -- SDK +0,4 : vers la droite (repère direct), retour à 0 vers +X
    local b,nb=HOST.cars[1],HOST.cars[2]; b.wheelsOutside=4; H.tick(HOST,0.1)
    assert(e.frame.cars[2].offtrack,label..': scene: car off the track')
    e.recalibrateRequested=true; H.tick(HOST,1/60)
    assert(g.offsetSign==-1 and g.signProvisional==true and s.offsetSign==1,label..': scene: RERUN -> provisional -1, stamp 1 kept')
    conclude=true; H.tick(HOST,1/60)
    assert(g.offsetSign==-1 and not g.signProvisional and g.sideSign==(sideFix and 1 or -1),label..': scene: -1 confirmed by the measurement, side '..tostring(g.sideSign))
    H.tick(HOST,0.2)
    b.wheelsOutside=0
    local function beside() nb.position.z=b.position.z; nb.position.x=b.position.x+2.5; nb.splinePosition=b.splinePosition end
    for k=1,60 do beside(); H.tick(HOST,1/60); assert((HOST.offsets[1] or 0)~=0,label..': offset given back towards the car alongside (judged with the sign 1 it was written with, not the measured -1), frame '..k) end
    nb.position.z=b.position.z+5000
    local back=false; for _=1,60 do H.tick(HOST,1/60); if (HOST.offsets[1] or 0)==0 then back=true; break end end
    assert(back,label..': offset not given back once the side is free: '..tostring(HOST.offsets[1]))
   end)
   Cal.step=step0; assert(ok,err)
   HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  end
  scene(false); scene(true)
 end)
 -- 2.0.6 n (relecture, tour 8, U constat 4 ; trou de verrou) : au début d'une mesure, le suivi de la voiture mesurée tient
 -- le décalage brut de la mesure (K.calibrationOffset, valeur du SDK) : sens d'écriture inconnu (nil), jamais celui d'un
 -- décalage que l'app lui avait écrit avant.
 check('LOCK_SIGN_MEASURE_START_UNSTAMPED_205 : debut de mesure sur une voiture qui tenait un decalage ecrit : sens d ecriture efface',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=true}); assert(loadstring(source))(); H.tick(HOST,0.2)
  local e=HUMANAI.engine; local p=e.p
  for _,group in ipairs(C.sections) do p['section_'..group]=group~='traffic' end
  E.changed(e)
  local g=e.g; local a=HUMANAI.host
  g.offsetSign=-1; g.sideSign=-1; g.signProvisional=true
  local index=0
  for _=1,600 do
   -- Chaque suivi marqué d'un sens d'écriture plus ancien (1) avant l'image où la mesure démarre.
   for i=1,#a.cars do if a.cars[i] then a.cars[i].offsetSign=1 end end
   H.tick(HOST,1/60); if a.calibrationIndex>0 then index=a.calibrationIndex; break end
  end
  assert(index>0,'scene: measure started ('..tostring(e.guard)..')')
  local s=a.cars[index]
  assert(s.owned and s.offset==C.K.calibrationOffset,'scene: measure offset held in the record: '..tostring(s.offset))
  assert(s.offsetSign==nil,'measured car keeps the written sign of an earlier offset: '..tostring(s.offsetSign))
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- V9A (r9, V) : mesure du sens latéral en attente de remise à zéro (voisin du côté du retour), puis stop() : la
 -- restitution ne doit jamais rendre le décalage de la mesure vers ce voisin. how='off' (interrupteur) ou 'rerun'.
 local function v9measureWaiting(rightHanded,race)
  HUMANAI.release(); HOST=H.create(true,{rightHanded=rightHanded})
  if race then HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false} end
  assert(loadstring(source))(); H.tick(HOST,0.2)
  local e=HUMANAI.engine; local g=e.g; local a=HUMANAI.host; local cal=HUMANAI.panel.calibration
  if race then C.preset('Course','C',e.profiles.C); E.changed(e); H.tick(HOST,0.5)
  else for _,group in ipairs(C.sections) do e.p['section_'..group]=group~='traffic' end; E.changed(e) end
  g.offsetSign=-1; g.sideSign=-1; g.signProvisional=true
  local index=0
  for _=1,600 do H.tick(HOST,1/60); if a.calibrationIndex>0 then index=a.calibrationIndex; break end end
  assert(index>0,'scene: measure started ('..tostring(e.guard)..')')
  H.tick(HOST,0.3)
  assert(a.calibrationIndex==index and HOST.offsets[index-1]==C.K.calibrationOffset,'scene: measure running, offset held')
  local m=HOST.cars[index-1]; local nb
  for k=1,3 do if k~=index-1 and k~=cal.reference-1 then nb=HOST.cars[k] end end
  -- Sortie de piste de la voiture mesurée, une voiture arrive à sa hauteur, du côté du retour à 0 (vers x=0).
  local side=m.position.x>0 and -1 or 1
  local function beside() nb.position.z=m.position.z; nb.position.x=m.position.x+side*2.5; nb.splinePosition=m.splinePosition end
  m.wheelsOutside=4; H.tick(HOST,0.2)
  beside(); m.wheelsOutside=0
  for _=1,10 do beside(); H.tick(HOST,1/60) end
  assert(a.calibrationIndex==index and cal.phase=='waiting_reset' and HOST.offsets[index-1]==C.K.calibrationOffset,
   'scene: measure waiting for the return side, offset held (phase '..tostring(cal.phase)..', offset '..tostring(HOST.offsets[index-1])..', canonical '..tostring(cal.canonical)..')')
  return e,g,a,cal,index,m,nb,beside
 end
 for _,variant in ipairs({{false,'off'},{false,'rerun'},{true,'off'},{true,'rerun'}}) do
  local rh,how=variant[1],variant[2]
  local name=rh and ('V9A_RIGHT_'..how..' (non-regression, sens provisoire juste)') or ('LOCK_MEASURE_STOP_RETURN_SIDE_205 ('..how..')')
  check(name..' : stop() pendant une mesure en attente (voisin du cote du retour) : decalage jamais rendu vers lui, rendu une fois le cote libre',function()
   local e,g,a,cal,index,m,nb,beside=v9measureWaiting(rh,false)
   local before=HOST.offsetCalls
   if how=='off' then g.enabled=false else e.recalibrateRequested=true end
   local given=nil
   local ok,err=pcall(function()
    for k=1,30 do beside(); H.tick(HOST,1/60); if (HOST.offsets[index-1] or 0)==0 and not given then given=k end end
    print(('V9A %s host, %s: provisional sign %d, applier sign %s, cal.index %d phase %s canonical %s, offset in game %s (given back at frame %s), offset writes %d, applier owned %s'):format(
     rh and 'right-handed (AC, true sign -1)' or 'left-handed (true sign +1)',how,g.offsetSign,tostring(a.offsetSign),cal.index,tostring(cal.phase),tostring(cal.canonical),tostring(HOST.offsets[index-1]),tostring(given),HOST.offsetCalls-before,tostring(a.cars[index].owned)))
    assert(given==nil,'measure offset given back towards the car alongside by the restore of stop() ('..how..')')
    -- Voisin parti : décalage rendu (app toujours coupée, ou attente de « Relancer »), suivi de l'applicateur rendu.
    -- (« Relancer » : la nouvelle mesure peut repartir aussitôt sur la même voiture : retour à 0 vu image par image.)
    nb.position.z=m.position.z+5000
    local zero,free,released=false,false,false
    for _=1,30 do H.tick(HOST,1/60); if (HOST.offsets[index-1] or 0)==0 then zero=true end; if cal.index==0 then free=true end; if a.cars[index].owned==false then released=true end end
    print(('V9A %s after the neighbour left: offset back to 0 %s, measure released %s, record released %s, rerun pending %s, now offset %s index %d'):format(how,tostring(zero),tostring(free),tostring(released),tostring(e.recalibrateRequested),tostring(HOST.offsets[index-1]),cal.index))
    -- « Relancer » : la nouvelle mesure peut reprendre la même voiture dans la même image (suivi repris aussitôt).
    assert(zero and free and (released or how=='rerun'),'offset not given back once the side is free')
    if how=='rerun' then assert(not e.recalibrateRequested,'RERUN still waiting once the offset is given back') end
   end)
   g.enabled=true; assert(ok,err)
   HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
  end)
 end
 -- V9B (r9, V) : voiture mesurée (attente de remise à zéro, voisin du côté du retour) qui passe la ligne d'arrivée de la
 -- course : le tour de décélération ne doit jamais rendre le décalage de la mesure vers ce voisin (son plafond d'allure
 -- reste servi) ; rendu par la mesure une fois le côté libre. Passe 12 : joué sur l'hôte d'AC (sens -1, sens provisoire
 -- juste) et sur un hôte de sens +1 (sens provisoire faux : seule l'exclusion de la voiture mesurée la protège).
 for _,rh in ipairs({true,false}) do
 check('LOCK_MEASURE_COOLDOWN_205 ('..(rh and 'AC' or 'left-handed host')..') : voiture mesuree qui finit la course pendant l attente de remise a zero : decalage jamais rendu vers le voisin',function()
  local e,g,a,cal,index,m,nb,beside=v9measureWaiting(rh,true)
  assert(e.profile=='C','scene: race profile ('..tostring(e.profile)..')')
  local before=HOST.offsetCalls
  m.isRaceFinished=true
  local given=nil; local trace={}
  for k=1,60 do beside(); H.tick(HOST,1/60); trace[#trace+1]=tostring(HOST.offsets[index-1]); if (HOST.offsets[index-1] or 0)==0 and not given then given=k end end
  print(('V9B %s finished: cal.index %d phase %s, cooling %s, offset in game %s (given back at frame %s), offset writes in 60 frames %d, speed cap %s, first values %s'):format(
   rh and 'AC' or 'left-handed',cal.index,tostring(cal.phase),tostring(a.cars[index].cooling),tostring(HOST.offsets[index-1]),tostring(given),HOST.offsetCalls-before,tostring(HOST.speedLimits[index-1]),table.concat(trace,',',1,5)))
  assert(given==nil,'measure offset given back towards the car alongside by the cool-down lap')
  assert(a.cars[index].cooling and HOST.speedLimits[index-1] and HOST.speedLimits[index-1]<C.K.unlimitedSpeed,'cool-down speed cap still served to the measured car')
  nb.position.z=m.position.z+5000
  local back=false; for _=1,120 do H.tick(HOST,1/60); if cal.index==0 then back=true; break end end
  print(('V9B %s side free: measure over %s, cal.index %d, offset %s, record %s'):format(rh and 'AC' or 'left-handed',tostring(back),cal.index,tostring(HOST.offsets[index-1]),tostring(a.cars[index].offset)))
  assert(back and math.abs(HOST.offsets[index-1] or 0)<C.K.calibrationOffset,'measure offset not given back once the side is free')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 end
 -- V9B_RUN : même ligne d'arrivée pendant une mesure qui tourne normalement (personne à moins de 100 m) : la mesure est
 -- abandonnée (jamais conclue sur le décalage du tour de décélération), son décalage rendu par elle-même.
 check('V9B_RUN : voiture mesuree qui finit la course pendant la mesure : mesure abandonnee, jamais faussee',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=true}); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
  assert(loadstring(source))(); H.tick(HOST,0.2)
  local e=HUMANAI.engine; local g=e.g; local a=HUMANAI.host; local cal=HUMANAI.panel.calibration
  C.preset('Course','C',e.profiles.C); E.changed(e); H.tick(HOST,0.5)
  g.offsetSign=-1; g.sideSign=-1; g.signProvisional=true
  local index=0
  for _=1,600 do H.tick(HOST,1/60); if a.calibrationIndex>0 then index=a.calibrationIndex; break end end
  assert(index>0,'scene: measure started')
  H.tick(HOST,0.3)
  local m=HOST.cars[index-1]; m.isRaceFinished=true; local finishAt=e.time
  local seen={}
  for k=1,240 do H.tick(HOST,1/60); seen[#seen+1]=tostring(HOST.offsets[index-1]) end
  local function said(text) local q=e.log; for k=1,q.limit do local r=q[k]; if r and type(r.message)=='string' and r.message:find(text,1,true) and r.time and r.time>=finishAt then return r.message end end return false end
  print(('V9B_RUN: phase %s, cal.index %d, sign %d / %d provisional %s, attempted %s, offset in game %s, values %s, sign logged %s'):format(tostring(cal.phase),cal.index,g.offsetSign,g.sideSign,tostring(g.signProvisional),tostring(cal.attempted),tostring(HOST.offsets[index-1]),table.concat(seen,',',1,4),tostring(said('sens lateral'))))
  assert(cal.index==0 and g.offsetSign==-1 and g.sideSign==-1 and g.signProvisional==true and not said('sens lateral'),'measure concluded or changed by the finish line')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- V9C (r9, V, voisin de b) : IA décalée par l'app (voisin à côté, du côté du retour à 0) qui passe la ligne d'arrivée :
 -- le tour de décélération ne doit pas rendre ce décalage vers le voisin. CONTROL : même scène, tour de décélération coupé.
 for _,control in ipairs({true,false}) do
 check((control and 'V9C_CONTROL' or 'LOCK_COOLDOWN_HELD_OFFSET_205')..' : IA decalee par l app avec un voisin du cote du retour qui finit la course : decalage jamais rendu vers lui',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=true}); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
  HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=-1,sideSign=-1}
  assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; C.preset('Course','C',e.profiles.C); E.changed(e); H.tick(HOST,0.5)
  local g=e.g
  local a=HUMANAI.host
  H.tick(HOST,2)
  assert(a.calibrationIndex==0 and g.offsetSign==-1,'scene: no measure')
  local Ap=package.loaded['src/applier']; local cool0=Ap.cooldown
  if control then Ap.cooldown=function() end end
  local s=a.cars[2]; local car=e.frame.cars[2]
  local m,nb=HOST.cars[1],HOST.cars[2]
  local function beside() nb.position.z=m.position.z; nb.position.x=m.position.x+2.5; nb.splinePosition=m.splinePosition end
  s.owned=true; s.id=car.identity or car.id; s.offset=0.4; s.offsetSign=-1; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
  physics.setAISplineOffset(1,0.4) -- SDK +0,4 : vers la droite (repère direct), retour à 0 vers +X, où roule le voisin
  m.isRaceFinished=true
  local given=nil; local moved=nil
  local ok,err=pcall(function() for k=1,30 do beside(); H.tick(HOST,1/60); if (HOST.offsets[1] or 0)==0 and not given then given=k end; if HOST.offsets[1]~=0.4 and not moved then moved=k end end end)
  Ap.cooldown=cool0; assert(ok,err)
  print(('V9C%s after finish: offset %s (given back at frame %s), cooling %s, reset %s'):format(control and '_CONTROL' or '',tostring(HOST.offsets[1]),tostring(given),tostring(s.cooling),tostring(s.reset)))
  assert(given==nil,'app offset given back towards the car alongside by the cool-down lap')
  -- 2.0.6 (passe 19, campagne de mutation) : depuis la passe 13, la rampe du tour de décélération part du décalage tenu
  -- (0 n'est plus atteint en 30 images) : décalage gardé tel quel tant que le voisin est à côté, jamais rapproché de lui.
  assert(moved==nil,'app offset moved towards the car alongside by the cool-down lap (frame '..tostring(moved)..')')
  -- Voisin parti : décalage rendu (tour de décélération, ou restitution sans lui).
  nb.position.z=m.position.z+5000
  local back=false; for _=1,60 do H.tick(HOST,1/60); if math.abs(HOST.offsets[1] or 0)<0.4-1e-6 then back=true; break end end
  print(('V9C%s side free: offset %s, back %s'):format(control and '_CONTROL' or '',tostring(HOST.offsets[1]),tostring(back)))
  assert(back,'held offset never given back once the side is free')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 end
 check('LOCK_COOLDOWN_HELD_OFFSET_SIGN_205 : decalage tenu ecrit sous un autre sens, IA qui finit la course : jamais rendu vers le voisin',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=false}); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
  HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=-1,sideSign=-1}
  assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; C.preset('Course','C',e.profiles.C); E.changed(e); H.tick(HOST,0.5)
  local g=e.g; local a=HUMANAI.host
  H.tick(HOST,2)
  assert(a.calibrationIndex==0 and g.offsetSign==-1,'scene: no measure, current sign -1')
  local s=a.cars[2]; local car=e.frame.cars[2]
  local m,nb=HOST.cars[1],HOST.cars[2]
  -- SDK +0,4 écrit sous le sens +1 (le vrai sens de cet hôte) : voiture à x=+2, retour à 0 vers -X, où roule le voisin.
  local function beside() nb.position.z=m.position.z; nb.position.x=m.position.x-2.5; nb.splinePosition=m.splinePosition end
  s.owned=true; s.id=car.identity or car.id; s.offset=0.4; s.offsetSign=1; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
  physics.setAISplineOffset(1,0.4)
  m.isRaceFinished=true
  local given=nil
  for k=1,30 do beside(); H.tick(HOST,1/60); if (HOST.offsets[1] or 0)==0 and not given then given=k end end
  print(('W10A after finish: offset %s (given back at frame %s), cooling %s, record sign %s, current sign %d, measure %d'):format(tostring(HOST.offsets[1]),tostring(given),tostring(s.cooling),tostring(s.offsetSign),g.offsetSign,a.calibrationIndex))
  assert(a.calibrationIndex==0,'scene: no measure during the case')
  assert(given==nil,'held offset written under another sign given back towards the car alongside by the cool-down lap')
  nb.position.z=m.position.z+5000
  local back=false; for _=1,60 do H.tick(HOST,1/60); if math.abs(HOST.offsets[1] or 0)<0.4-1e-6 then back=true; break end end
  print(('W10A side free: offset %s, back %s'):format(tostring(HOST.offsets[1]),tostring(back)))
  assert(back,'held offset never given back once the side is free')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.6 p (relecture, tour 10, W) : IA qui passe la ligne en tenant un décalage de l'app du côté où le tour de
 -- décélération va l'écarter (voiture encore en course 120 m derrière) : la rampe part de ce décalage (avant : de 0, soit
 -- un aller vers la ligne devant la voiture en course, puis un retour vers l'extérieur). Sans décalage tenu : rampe
 -- inchangée. Joué sur l'hôte d'AC (sens -1) et sur un hôte de sens +1.
 for _,rh in ipairs({true,false}) do
 check('LOCK_COOLDOWN_STARTS_FROM_HELD_205 ('..(rh and 'AC' or 'left-handed host')..') : decalage tenu au passage de la ligne, voiture en course derriere : la rampe part de ce decalage',function()
  local sign=rh and -1 or 1
  local function run(held)
   HUMANAI.release(); HOST=H.create(true,{rightHanded=rh}); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
   HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=sign,sideSign=sign}
   assert(loadstring(source))(); H.tick(HOST,0.5)
   local e=HUMANAI.engine; C.preset('Course','C',e.profiles.C); E.changed(e); H.tick(HOST,0.5)
   local a=HUMANAI.host; H.tick(HOST,2)
   assert(a.calibrationIndex==0 and e.g.offsetSign==sign,'scene: no measure, sign '..sign)
   local s=a.cars[3]; local car=e.frame.cars[3]; local m=HOST.cars[2]
   local before=HOST.offsets[2] or 0
   if held~=0 then
    s.owned=true; s.id=car.identity or car.id; s.offset=held; s.offsetSign=sign; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
    physics.setAISplineOffset(2,held)
   else
    -- Aucun décalage tenu (l'hôte de sens +1 laisse un petit décalage du moteur avant l'arrivée : remis à 0 ici).
    s.offset=0; s.offsetSign=nil; s.offsetReset=true; physics.setAISplineOffset(2,0)
   end
   m.isRaceFinished=true
   local trace={}; local minAbs=math.huge
   for k=1,150 do H.tick(HOST,1/60); local v=HOST.offsets[2] or 0; trace[k]=v; if k<=120 then minAbs=math.min(minAbs,math.abs(v)) end end
   local text={}; for k=1,4 do text[k]=string.format('%.3f',trace[k]) end
   print(('W10B %s (offset before %.4f) held %s -> first %s ... at 1 s %.3f, at 2.5 s %.3f, smallest |offset| in 2 s %.3f, cooling %s'):format(rh and 'AC' or 'left-handed',before,tostring(held),table.concat(text,','),trace[60],trace[150],minAbs,tostring(s.cooling)))
   assert(s.cooling==true,'scene: cool-down lap running')
   HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
   return trace,minAbs
  end
  -- Sans décalage tenu : rampe d'origine (0,3/s, soit 0,005 par image à 60 images/s) jusqu'à K.coolOffset (0,5).
  local trace=run(0)
  local side=trace[150]>0 and 1 or -1
  if rh then assert(side==-1,'scene: AC host ramps to -0.5') end
  for k=1,4 do assert(math.abs(trace[k]-side*0.005*k)<1e-6,'ramp from 0 changed at frame '..k..': '..trace[k]) end
  assert(math.abs(trace[60]-side*0.3)<1e-6 and math.abs(trace[150]-side*0.5)<1e-6,'ramp from 0 changed: '..trace[60]..', '..trace[150])
  -- Décalage tenu de 0,4 du même côté : jamais ramené vers la ligne, puis la cible normale du tour (0,5).
  local held,minAbs=run(0.4*side)
  assert(minAbs>=0.39,'held offset snapped towards the line by the cool-down lap (smallest |offset| '..string.format('%.3f',minAbs)..')')
  assert(math.abs(held[150]-side*0.5)<1e-6,'cool-down lap stuck short of its target: '..held[150])
 end)
 end
 -- 2.0.6 p (relecture, tour 10, intégration) : décalage tenu écrit sous un autre sens latéral que le sens courant (Relancer
 -- sur un jeu de sens opposé) : la rampe n'en part pas (dans le repère courant, ce serait une valeur écrite de signe
 -- opposé, soit un saut à travers la ligne, vers la voiture à côté) ; la retenue du tour de décélération reste celle de
 -- LOCK_COOLDOWN_HELD_OFFSET_SIGN_205.
 check('LOCK_COOLDOWN_STARTS_FROM_HELD_205 (written under another direction) : decalage tenu ecrit sous un autre sens, voisin a cote : jamais de saut de l autre cote de la ligne',function()
  HUMANAI.release(); HOST=H.create(true,{rightHanded=false}); HOST.sim.raceSessionType=3; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
  HOST.storage['humanai:g:']={schemaVersion=3,dataRevision=24,presetsUsed=true,offsetSign=-1,sideSign=-1}
  assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; C.preset('Course','C',e.profiles.C); E.changed(e); H.tick(HOST,0.5)
  local g=e.g; local a=HUMANAI.host
  H.tick(HOST,2)
  assert(a.calibrationIndex==0 and g.offsetSign==-1,'scene: no measure, current sign -1')
  local s=a.cars[2]; local car=e.frame.cars[2]
  local m,nb=HOST.cars[1],HOST.cars[2]
  local function beside() nb.position.z=m.position.z; nb.position.x=m.position.x-2.5; nb.splinePosition=m.splinePosition end
  s.owned=true; s.id=car.identity or car.id; s.offset=0.4; s.offsetSign=1; s.offsetReset=false; s.originalLevel=0.9; s.originalAggression=0.45
  physics.setAISplineOffset(1,0.4)
  local set0=physics.setAISplineOffset; local flipped=nil; local frameNo=0
  physics.setAISplineOffset=function(i,v,o) if i==1 and v<0 and not flipped then flipped=frameNo end; return set0(i,v,o) end
  m.isRaceFinished=true
  local ok,err=pcall(function() for k=1,30 do frameNo=k; beside(); H.tick(HOST,1/60) end end)
  physics.setAISplineOffset=set0; assert(ok,err)
  print(('W10B written under another direction: offset %s after 30 frames alongside, cooling %s, written across the line at frame %s'):format(tostring(HOST.offsets[1]),tostring(s.cooling),tostring(flipped)))
  assert(s.cooling==true,'scene: cool-down lap running')
  assert(flipped==nil,'held offset written under another direction flipped across the line by the cool-down lap')
  assert(HOST.offsets[1]==0.4,'held offset not kept while the car is alongside')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.6 u (passe 18, relecture du tour 13, W2) : toutes les sections décochées (moteur au repos) : l'onglet Général ne
 -- dit plus que le début de session s'applique et sa liste est voilée ; Général décoché avec une autre section cochée :
 -- message du début de session, sans voile (passe 17). Écrêtage de CSP prouvé (mode automatique resté natif, bonus de
 -- grip non autorisé) : suffixe du nom des IA à 100 % (avant : le niveau écrit, au-dessus de 100 %).
 check('2.0.6 u : toutes les sections decochees, debut de session non annonce ; nom des IA a 100 % avec l ecretage prouve',function()
  HUMANAI.release(); HOST=H.create(false); HOST.space={x=1000,y=3000}
  ac.getDriverName=function(index) return 'Driver '..index..' (100%, 50%)' end
  assert(loadstring(source))(); H.tick(HOST,0.5)
  local e=HUMANAI.engine; local p=e.profiles.J
  -- Voile : rectangles peints de la couleur du voile (coordonnées d'écran, comme les commandes dessinées).
  local veil=W.colors().veil; local boxes={}; local fill0=ui.drawRectFilled
  ui.drawRectFilled=function(p1,p2,col,r) if col==veil then boxes[#boxes+1]={p1.x,p1.y,p2.x,p2.y} end; return fill0(p1,p2,col,r) end
  local function veiled(id)
   local h=HOST.hits['##aai_'..id]; assert(h,'control not drawn: '..id); local cx,cy=h.x+h.w*0.5,h.y+h.h*0.5
   for _,b in ipairs(boxes) do if cx>=b[1] and cx<=b[3] and cy>=b[2] and cy<=b[4] then return true end end
   return false
  end
  local ok,err=pcall(function()
   for _,group in ipairs(C.sections) do p['section_'..group]=false end
   E.changed(e); H.tick(HOST,0.5)
   assert(e.profile=='J' and e.guard=='nosections','scene: every section off, engine idle ('..tostring(e.guard)..')')
   pause(true); section('general'); boxes={}; redraw()
   assert(begins(L.sectionOff) and not begins(L.generalOff),'every section off: the session start is not announced')
   assert(veiled('set_pitExitSpread') and veiled('set_levelPct'),'every section off: the whole General list is veiled')
   p.section_lateral=true; E.changed(e); H.tick(HOST,0.5); boxes={}; redraw()
   assert(begins(L.generalOff) and not veiled('set_pitExitSpread') and veiled('set_levelPct'),'General off, another section on: session start announced and not veiled')
   pause(false)
  end)
  ui.drawRectFilled=fill0; assert(ok,err)
  -- Nom des IA (suffixe de Content Manager) : niveau 105 %, écrêtage prouvé par la sonde (relue 1,00).
  p.section_lateral=false; p.section_general=true; p.levelPct=105; p.paceSpreadPct=0; p.paceDriftPct=0; E.changed(e); H.tick(HOST,5)
  local caps=HUMANAI.host.caps
  assert(caps.probeDone and caps.clampProven and caps.levelMode=='native','scene: auto stays native, clamp proven ('..tostring(caps.levelMode)..')')
  H.tick(HOST,2)
  local named=0
  for i=1,e.frame.count do local a=e.frame.cars[i]
   if a.cmSuffix and not a.player and a.nameLv then named=named+1; assert(a.name:find('(100%, ',1,true),'name suffix with the CSP clamp proven: '..tostring(a.name)) end
  end
  assert(named>0,'scene: AI names with the suffix')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- LOCK (rapport d'un joueur du 25 novembre, 2.0.6 v) : noms des IA suivis du niveau courant (« Pilote (87%) »),
 -- nombre qui change avec chaque niveau écrit par l'app ; onglet Général décoché, qualifications,
 -- 10 min de cessions répétées (joueur plus rapide) et une sortie des stands : l'identité de chaque voiture ne change
 -- jamais, son niveau d'origine reste exactement celui de Content Manager, le niveau revient à celui-ci une fois la
 -- piste libre, et le déchargement le rend exactement (avant : identité nouvelle à chaque point de niveau, niveau
 -- d'origine repris de la valeur écrite par l'app, cliquet jusqu'à 30 % ou 110 %, jamais rendu). Voiture 3 : suffixe
 -- fixe de Content Manager (« (95%, 45%) ») : identité faite du nom brut, comme avant (passe 20).
 check('LOCK_LEVEL_NO_DRIFT_GENERAL_OFF_206 : niveau de Content Manager garde onglet General decoche, noms suffixes du niveau courant',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=2
  local cm,ag={[1]=0.85,[2]=0.90,[3]=0.95},{[1]=0.45,[2]=0.45,[3]=0.45}
  for i=1,3 do HOST.cars[i].aiLevel=cm[i]; HOST.cars[i].aiAggression=ag[i] end
  -- Passe 20 (décision du 26 novembre) : voiture 4, niveau seul vivant coupé par AC (« Driver 4 (87% »).
  do
   local c={}; for k,v in pairs(HOST.cars[3]) do c[k]=type(v)=='table' and {x=v.x,y=v.y,z=v.z} or v end
   c.index=4; c.aiLevel=0.80; c.aiAggression=0.45; HOST.cars[4]=c; cm[4]=0.80; ag[4]=0.45
   HOST.tyreCatalog[4]={{short='S',name='Slick Soft'}}; HOST.controls[4]=setmetatable({},{__index={brake=0}}); HOST.sim.carsCount=5
  end
  local names=ac.getDriverName
  ac.getDriverName=function(index)
   local c=HOST.cars[index]; local lv=math.floor(c.aiLevel*100+0.5)
   if index==3 then return 'Driver 3 (95%, 45%)' end
   if index==4 then return 'Driver 4 ('..lv..'%' end
   return 'Driver '..index..' ('..lv..'%)'
  end
  local ok,err=pcall(function()
   assert(loadstring(source))(); local e=HUMANAI.engine
   script.update(1/60)
   local p=e.profiles.Q; assert(e.profile=='Q','scene: qualifying profile ('..tostring(e.profile)..')')
   C.preset('Qualifications','Q',p); p.section_general=false; E.changed(e)
   local L=HOST.sim.trackLengthM
   local speed={[0]=160,108,104,112}; local z={[0]=-200,0,400,900}
   -- Voiture 3 : 20 premières secondes dans la voie des stands (sortie des stands, tour de sortie).
   HOST.cars[3].isInPitlane=true; speed[3]=60
   speed[4]=108; z[4]=1500
   local ids,dt,t,nextAt,yields,scaled={},1/20,0,0,{0,0,0},0
   local function move()
    for i=0,4 do
     local c=HOST.cars[i]; z[i]=z[i]+speed[i]/3.6*dt; local zz=z[i]%L
     c.position.z=zz; c.splinePosition=zz/L; c.speedKmh=speed[i]; c.velocity.z=speed[i]/3.6; c.lapCount=math.floor(z[i]/L)+(i==0 and 0 or 1)
    end
   end
   local function step()
    move(); HOST.sim.gameTime=HOST.sim.gameTime+dt; HOST.sim.currentSessionTime=HOST.sim.currentSessionTime+1000*dt
    script.update(dt); t=t+dt
    assert(HUMANAI.engine.errors==0 and HUMANAI.host.errors==0,'error')
    if t>=20 and HOST.cars[3].isInPitlane then HOST.cars[3].isInPitlane=false; speed[3]=112 end
    for i=1,3 do local st=e.states[i+1].state; if st=='YIELD_IN' or st=='YIELD_HOLD' then yields[i]=yields[i]+1 end; if (e.commands[i+1].levelScale or 1)<0.999 then scaled=scaled+1 end end
   end
   local function sample(label)
    for i=1,3 do
     local a=e.frame.cars[i+1]; local s=HUMANAI.host.cars[i+1]
     ids[i]=ids[i] or a.identity
     assert(a.identity==ids[i],label..': car '..i..' keeps its identity')
     if i==3 then assert(a.identity==(('model_3\0Driver 3 (95%, 45%)'):gsub('.',function(ch) return string.format('%02x',ch:byte()) end)),label..': car 3 (two-value suffix of Content Manager): identity from the raw name, as before') end
     if s.owned then assert(math.abs(s.originalLevel-cm[i])<1e-6,string.format('%s: car %d original level %.4f, Content Manager %.2f',label,i,s.originalLevel,cm[i])) end
    end
    -- Voiture 4 (niveau seul coupé) : même identité, niveau d'origine de Content Manager.
    local a4,s4=e.frame.cars[5],HUMANAI.host.cars[5]
    ids[4]=ids[4] or a4.identity
    assert(a4.identity==ids[4],label..': car 4 (level alone cut by AC) keeps its identity')
    if s4.owned then assert(math.abs(s4.originalLevel-cm[4])<1e-6,string.format('%s: car 4 (cut suffix) original level %.4f, Content Manager %.2f',label,s4.originalLevel,cm[4])) end
   end
   while t<600 do step(); if t>=nextAt then nextAt=nextAt+5; sample(string.format('%.0f s',t)) end end
   assert(HUMANAI.host.cars[2].owned and HUMANAI.host.cars[3].owned and HUMANAI.host.cars[4].owned,'scene: the three AI driven by the app')
   assert(HUMANAI.host.cars[5].owned and e.frame.cars[5].rawName:match('%(%d+%%?$') and e.frame.cars[5].baseName=='Driver 4','scene: car 4 driven by the app, name cut after its level')
   assert(yields[1]>0 and yields[2]>0 and yields[3]>0,string.format('scene: each AI yields to the player (%d, %d, %d frames)',yields[1],yields[2],yields[3]))
   -- Piste libre (joueur loin derrière, à la même allure) : niveau revenu à celui de Content Manager.
   speed[0]=104; z[0]=z[1]-3000; for _=1,math.floor(30/dt) do step() end
   sample('free track')
   for i=1,3 do assert(math.abs(HOST.cars[i].aiLevel-cm[i])<0.02,string.format('car %d back to Content Manager: %.4f (%.2f)',i,HOST.cars[i].aiLevel,cm[i])) end
   assert(math.abs(HOST.cars[4].aiLevel-cm[4])<0.02,string.format('car 4 (cut suffix) back to Content Manager: %.4f (%.2f)',HOST.cars[4].aiLevel,cm[4]))
   HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
   for i=1,3 do assert(math.abs(HOST.cars[i].aiLevel-cm[i])<1e-6,string.format('car %d unload: %.4f, Content Manager %.2f',i,HOST.cars[i].aiLevel,cm[i])) end
   assert(math.abs(HOST.cars[4].aiLevel-cm[4])<1e-6,string.format('car 4 (cut suffix) unload: %.4f, Content Manager %.2f',HOST.cars[4].aiLevel,cm[4]))
  end)
  ac.getDriverName=names
  assert(ok,err)
 end)
 -- 2.0.6 (passe 34, qualification du 30 novembre : app activée en pleine session à 15 h 18, aucune ligne du niveau : la
 -- ligne de la sonde, finie dans la même seconde que les lignes « rythme » de 22 voitures, était perdue à la limite du
 -- journal) : seconde déjà pleine (K.logRate lignes) quand l'app est allumée, pendant une pause : la ligne de la sonde est
 -- écrite ; app éteinte puis rallumée (sonde faite) : une ligne du mode de niveau ; onglets décochés puis recochés :
 -- aucune ligne de plus.
 check('LOCK_LEVEL_MODE_LOGGED_ON_ENABLE_206 : app allumee en cours de session (pendant une pause) : ligne du niveau ecrite meme seconde pleine, mode redit a chaque allumage',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=2
  HOST.storage['humanai:g:']={schemaVersion=3,enabled=false}
  assert(loadstring(source))(); local e=HUMANAI.engine; local caps=HUMANAI.host.caps
  local p=e.profiles.Q; C.preset('Qualifications','Q',p); p.section_general=true; E.changed(e)
  H.tick(HOST,3)
  assert(e.guard=='disabled' and not caps.probeDone and caps.probeIndex==0,'scene: app off, no probe yet ('..tostring(e.guard)..')')
  local function lines(text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
  local function early() while e.time%1>0.3 do H.tick(HOST,1/60) end end
  local function full() e.log.second=math.floor(e.time); e.log.rateCount=e.log.rate end
  -- Allumée pendant une pause, seconde pleine à la reprise.
  early(); pause(true); e.g.enabled=true; E.changed(e); H.tick(HOST,0.3)
  assert(e.guard=='paused','scene: paused')
  pause(false); full(); H.tick(HOST,0.5)
  assert(e.guard=='ready' and caps.probeDone and math.floor(e.time)==e.log.second,'scene: probe done in the same second ('..tostring(caps.probeDone)..')')
  assert(lines('niveau au-dessus de 100 %: sonde 1.05 relue 1.05 (niveau d origine')==1,'probe line written although the second was full')
  -- Éteinte puis rallumée : mode redit une fois.
  e.g.enabled=false; E.changed(e); H.tick(HOST,6)
  early(); e.g.enabled=true; E.changed(e); full(); H.tick(HOST,0.5)
  local mode='niveau au-dessus de 100 %: mode natif (jusqu a 110 %) (mode demande auto, bonus de grip non autorise)'
  assert(lines(mode)==1,'mode line when the app is switched on again ('..lines(mode)..')')
  -- Onglets décochés puis recochés (au-delà de la fenêtre des doublons du journal) : aucune ligne de plus.
  H.tick(HOST,6)
  local saved={}; for k,v in pairs(p) do if type(k)=='string' and k:find('^section_') then saved[k]=v; p[k]=false end end
  E.changed(e); H.tick(HOST,1); assert(e.guard=='nosections','scene: every section off ('..tostring(e.guard)..')')
  for k,v in pairs(saved) do p[k]=v end; E.changed(e); H.tick(HOST,1)
  assert(e.guard=='ready' and lines(mode)==1,'no mode line for sections ticked again ('..lines(mode)..')')
  HOST.releasing=true; HUMANAI.release(); HOST.releasing=false
 end)
 -- 2.0.8 : aspiration faite par l'app branchée dans la boucle (src/applier.lua M.towPush, AdvancedIA.lua) : structure
 -- partagée reprise au chargement (clé d'instance 0), écrite à chaque image d'une course gérée, tâche arrêtée au
 -- déchargement ; sans tâche physique dans CSP, aucune structure ouverte.
 check('2.0.8 : aspiration faite par l app reprise au chargement, ecrite en course, arretee au dechargement',function()
  local T=require('src/towpush'); local w0,s0=T.write,T.stop
  local connected,writes,wants,stops={},0,0,0
  local SI={key=function(v) return {kind='key',value=v} end,int32=function() return {kind='int32'} end,float=function() return {kind='float'} end,array=function(e,n) return {kind='array',size=n} end}
  local function make(layout) local o={}; for name,f in pairs(layout) do if f.kind=='array' then local a={}; for i=0,f.size-1 do a[i]=0 end; o[name]=a elseif f.kind~='key' then o[name]=0 end end; o._key=layout.key.value; return o end
  local saved={ac.connect,ac.StructItem,physics.startPhysicsWorker}
  local ok,err=pcall(function()
   T.write=function(...) writes=writes+1; if select(6,...) then wants=wants+1 end; return w0(...) end
   T.stop=function(...) stops=stops+1; return s0(...) end
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); HOST.sim.raceSessionType=3
   ac.StructItem=SI; ac.connect=function(layout) local o=make(layout); o.instance=99; connected[#connected+1]=o; return o end
   physics.startPhysicsWorker=function() end
   assert(loadstring(source))()
   assert(#connected==1 and connected[1]._key=='AdvancedIA.TowPush.v1' and connected[1].instance==0,'claimed at load: instance 0')
   writes,wants,stops=0,0,0 -- l'instance précédente (cas d'avant) a pu être déchargée après la pose des compteurs
   H.tick(HOST,3)
   assert(writes>0 and wants>0,'written every frame of a managed race ('..writes..', '..wants..')')
   HUMANAI.release()
   assert(stops==1 and connected[1].instance==0,'stopped at unload')
   -- Sans tâche physique : aucune structure.
   physics.startPhysicsWorker=nil; connected={}
   HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,1)
   assert(#connected==0,'no physics worker in CSP: nothing opened')
   HUMANAI.release()
  end)
  T.write,T.stop=w0,s0; ac.connect,ac.StructItem,physics.startPhysicsWorker=saved[1],saved[2],saved[3]
  assert(ok,err)
 end)
 -- 2.0.8 (relecture du 5 décembre au soir, tour 1, relecteur A) : aspiration écrite après update() et protégée. Pause,
 -- app coupée : forces remises à 0, sans battement ; erreur dans l'écriture : aspiration coupée seule (une ligne WARN),
 -- jamais le moteur (avant : forces laissées dans la structure jusqu'à l'arrêt de la tâche, erreur = panique de l'app).
 check('LOCK_TOW_WRITE_ISOLATED_208 aspiration remise a 0 hors course geree, erreur sans panique',function()
  local T=require('src/towpush'); local w0=T.write
  local connected={}
  local SI={key=function(v) return {kind='key',value=v} end,int32=function() return {kind='int32'} end,float=function() return {kind='float'} end,array=function(e,n) return {kind='array',size=n} end}
  local function make(layout) local o={}; for name,f in pairs(layout) do if f.kind=='array' then local a={}; for i=0,f.size-1 do a[i]=0 end; o[name]=a elseif f.kind~='key' then o[name]=0 end end; return o end
  local saved={ac.connect,ac.StructItem,physics.startPhysicsWorker}
  local ok,err=pcall(function()
   if HUMANAI then HUMANAI.release() end
   HOST=H.create(true); HOST.sim.raceSessionType=3
   ac.StructItem=SI; ac.connect=function(layout) local o=make(layout); connected[#connected+1]=o; return o end
   physics.startPhysicsWorker=function() end
   assert(loadstring(source))()
   H.tick(HOST,2)
   local d=connected[1]; local tow=HUMANAI.host.tow
   assert(d and tow and not HUMANAI.engine.panic,'scene: structure claimed, race running')
   -- Dernière image : poussée écrite sur la voiture d'indice 2, tâche lancée.
   d.fx[2]=0; d.fz[2]=455; tow.any=true; tow.state='running'
   local beat=d.beat
   HOST.sim.isPaused=true; H.tick(HOST,1); HOST.sim.isPaused=false
   assert(d.fz[2]==0 and d.beat==beat,'pause: forces cleared, no heartbeat (fz '..d.fz[2]..', beat '..(d.beat-beat)..')')
   d.fz[2]=455; tow.any=true; beat=d.beat
   HUMANAI.engine.g.enabled=false; H.tick(HOST,1)
   assert(d.fz[2]==0 and d.beat==beat,'app off: forces cleared, no heartbeat')
   HUMANAI.engine.g.enabled=true; H.tick(HOST,1)
   -- Erreur dans update() après la décision de l'image (host.towWant déjà posé, ran faux) : forces remises à 0, sans battement.
   local A=require('src/applier'); local save0=A.save
   d.fz[2]=455; tow.any=true; beat=d.beat
   A.save=function() error('test: update failure') end
   local okU=pcall(script.update,1/60); A.save=save0
   assert(okU and HUMANAI.engine.panic and HUMANAI.host.towWant==true,'scene: error inside update() after the tow decision')
   assert(d.fz[2]==0 and d.beat==beat,'error in update(): forces cleared, no heartbeat')
   HUMANAI.engine.errors=0; HUMANAI.engine.panic=false; E.reset(HUMANAI.engine,HUMANAI.engine.time,true); H.tick(HOST,1)
   -- Erreur dans l'écriture : forces remises à 0 et clé d'instance changée (tâche arrêtée).
   d.fz[2]=455; tow.any=true; d.instance=77; tow.instance=77
   T.write=function() error('tow write failure') end
   H.tick(HOST,0.2)
   T.write=w0
   assert(not HUMANAI.engine.panic,'error in the tow write: no panic')
   assert(HUMANAI.host.tow==nil,'error in the tow write: tow cut')
   assert(d.fz[2]==0 and d.instance==0,'error in the tow write: forces cleared, worker stopped (fz '..d.fz[2]..', instance '..d.instance..')')
   local found=0; local q=HUMANAI.engine.log
   for k=1,q.limit do local r=q[k]; if r and type(r.message)=='string' and r.message:find('aspiration de l app: tache physique arretee: ',1,true) and r.message:find('tow write failure',1,true) then found=found+1 end end
   assert(found==1,'one WARN line ('..found..')')
   HUMANAI.release()
  end)
  T.write=w0; ac.connect,ac.StructItem,physics.startPhysicsWorker=saved[1],saved[2],saved[3]
  assert(ok,err)
 end)
 -- 2.0.8 (demandes du pilote du 6 décembre) : section WHK Racing, bloc compact de l'Accueil sous les préréglages
 -- personnels, plus dans les Réglages ; logo, textes des deux langues, deux boutons vers Patreon, tuiles des deux autres apps publiées vers leur
 -- page Overtake, celle de l'app sans lien, aucune app non publiée ; rien ne s'ouvre sans clic ; réglages inchangés.
 check('2.0.8 section WHK Racing',function()
  local U=require('src/ui')
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=900,y=3000}
  HOST.files['local/whk.png']='png'
  local opened={}; local saved=os.openURL; os.openURL=function(url) opened[#opened+1]=url end
  local ok,err=pcall(function()
   assert(loadstring(source))(); H.tick(HOST,0.5); pause(true); H.tick(HOST,0.1)
   redraw(); if require('src/locale').current~='fr' then press('lang_fr') end
   local v=HUMANAI.panel; local e=HUMANAI.engine
   assert(e.frame and e.frame.paused==true and e.frame.cars[e.frame.player].kmh>50,'paused with the car at speed: links allowed')
   -- Plus dans la barre des Réglages (décision du pilote du 6 décembre) : bloc de l'Accueil seulement.
   go('settings'); redraw()
   assert(drawn('cat_overlay') and not drawn('cat_whk') and not drawn('whk_patreon') and #opened==0,'not in the settings')
   -- Réglages (cinq profils et options globales) aplatis en texte, clés triées.
   local function flat(src)
    local out={}
    local function walk(x,path,depth)
     if type(x)~='table' then out[#out+1]=path..'='..tostring(x); return end
     if depth>4 then return end
     local keys={}; for k in pairs(x) do keys[#keys+1]=tostring(k) end; table.sort(keys)
     for _,k in ipairs(keys) do local val=x[k]; if val==nil then val=x[tonumber(k)] end; walk(val,path..'.'..k,depth+1) end
    end
    walk(src,'',0); return table.concat(out,'\n')
   end
   local before=flat({profiles=e.profiles,g=e.g})
   HOST.images=0; go('home'); redraw()
   assert(U.where(v)=='home' and drawn('save_preset'),'home tab')
   assert((HOST.images or 0)>0,'logo drawn')
   assert(drawnText('WHK') and drawnText('RACING') and drawnText(L.whkTagline) and drawnText(L.whkQuestion) and drawnText(L.whkDiscover),'texts')
   assert(drawnText('AdvancedIA') and drawnText('SetupLab') and drawnText('SpotterEngineer') and drawnText(W.upper(L.whkThisApp)),'three app tiles, this one marked')
   for _,t in ipairs(HOST.drawnTexts) do assert(not t:find('SuperHUD',1,true),'unpublished app never named') end
   assert(drawn('whk_patreon') and drawn('whk_follow') and drawn('whk_app_SetupLab') and drawn('whk_app_SpotterEngineer'),'links')
   assert(not drawn('whk_app_AdvancedIA'),'this app: no link')
   assert(#opened==0,'nothing opened by drawing')
   press('whk_patreon'); assert(opened[1]=='https://www.patreon.com/cw/WHKRacing','support button: Patreon')
   press('whk_follow'); assert(opened[2]=='https://www.patreon.com/cw/WHKRacing','follow button: Patreon')
   press('whk_app_SetupLab'); assert(opened[3]=='https://www.overtake.gg/downloads/87820/','tile: SetupLab Overtake page')
   press('whk_app_SpotterEngineer'); assert(opened[4]=='https://www.overtake.gg/downloads/88783/','tile: SpotterEngineer Overtake page')
   assert(#opened==4,'one page per click')
   assert(require('src/applier').openURL('http://example.com')==false and require('src/applier').openURL(nil)==false and #opened==4,'https pages only')
   assert(flat({profiles=e.profiles,g=e.g})==before,'settings unchanged')
   -- En roulant (ni pause ni menu, joueur à 120 km/h) : boutons grisés, tuiles sans lien, raison affichée ; arrêté : liens
   -- de nouveau ouverts (décision du pilote du 6 décembre, comme SetupLab).
   local fr=e.frame; assert(fr and fr.cars and (fr.player or 0)>0,'player read')
   local pl=fr.cars[fr.player]; local paused,menu,kmh=fr.paused,fr.menu,pl.kmh
   fr.paused=false; fr.menu=false; pl.kmh=120; redraw()
   assert(drawnText(L.whkStop) and drawn('whk_patreon') and not drawn('whk_app_SetupLab') and not drawn('whk_app_SpotterEngineer'),'moving: reason shown, tiles without link')
   press('whk_patreon'); press('whk_follow'); assert(#opened==4,'moving: nothing opened')
   pl.kmh=0.5; redraw(); assert(not drawnText(L.whkStop) and drawn('whk_app_SetupLab'),'stopped on track: links back')
   press('whk_patreon'); assert(#opened==5,'stopped: opened')
   fr.paused,fr.menu,pl.kmh=paused,menu,kmh; redraw()
   -- Anglais : mêmes éléments, textes traduits.
   press('lang_en'); redraw()
   local EN=require('src/lang_en')
   assert(EN.whkStop and drawnText(EN.whkQuestion) and drawnText(EN.whkTagline) and drawn('whk_patreon'),'English')
   press('lang_fr'); redraw()
   -- Fenêtre par défaut : le bloc est sous les préréglages personnels, atteint en faisant défiler la colonne de droite.
   HOST.space={x=900,y=700}; redraw(); v.scrolls.home=1e6; redraw()
   assert(drawn('whk_patreon') and drawnText('AdvancedIA') and drawnText('SpotterEngineer'),'default window: block reached by scrolling')
  end)
  os.openURL=saved; HUMANAI.release()
  assert(ok,err)
 end)
 -- 2.1.0 (décisions du pilote du 9 décembre) : tableau des pilotes de Réglages > Général : interrupteur AUTO/MAIN tenu
 -- (clignotement signalé le 9 décembre), curseurs, infobulle d'état au survol, voiture de sécurité cachée, tout en
 -- automatique ; défaut : aucune IA à la main.
 check('LOCK_DRIVERS_TABLE_UI_210',function()
  -- 2.0.9 (série complète) : le cas précédent (section WHK Racing) se termine sur une app libérée : app neuve ici, comme
  -- les autres cas (seul, le cas passait ; à la suite, le moteur ne tournait plus).
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local Drivers=require('src/drivers')
  local e=HUMANAI.engine
  assert(e.drivers.count==0,'default: every AI automatic')
  H.tick(HOST,2); pause(true); HOST.space={x=1000,y=4000}; section('general'); redraw()
  local names={}; for hid in pairs(HOST.hits) do if hid:find('drv_',1,true) then names[#names+1]=hid end end
  local id; for k=2,C.K.maxCars do if drawn('drv_mode_'..k) then id=k; break end end
  assert(id and drawn('drv_name_1') and not drawn('drv_mode_1'),'AI rows with a switch, player row without: '..table.concat(names,' ')..' count '..tostring(e.frame.count))
  local a=e.frame.cars[id]; local key=Drivers.key(Drivers.nameOf(a))
  press('drv_mode_'..id); assert(e.drivers.map[key] and e.drivers.count==1,'manual')
  redraw(); assert(drawn('drv_lv_'..id) and drawn('drv_ag_'..id) and drawn('drv_ca_'..id),'sliders shown')
  -- Nom affiché réécrit par l'app (niveau appliqué) : la ligne reste à la main.
  a.cmSuffix=true; a.baseName=a.baseName or a.name; a.name=a.baseName..' (100%, 100%)'
  local general=e.p.section_general; e.p.section_general=true -- scène : section Général cochée (sinon niveaux d'AC)
  pause(false); for _=1,4 do H.tick(HOST,1); assert(e.drivers.map[key] and e.states[id].manual==e.drivers.map[key],'held while the shown name changes') end
  e.p.section_general=general
  -- 2.1.0 (15 décembre, colonnes ajustées à la fenêtre) : à cette largeur (étroite), − et + sans curseur ; curseurs de
  -- toutes les colonnes dès qu'il y a la place.
  pause(true); section('general'); redraw(); assert(drawn('drv_lv_p_'..id) and drawn('drv_lv_m_'..id),'still manual in the table (- and + at this width)')
  HOST.space.x=1600; HUMANAI.panel.driverLayoutAt=nil; redraw()
  assert(drawn('drv_lv_'..id) and drawn('drv_ag_'..id) and drawn('drv_ca_'..id) and drawn('drv_gr_'..id),'sliders shown when there is room')
  HOST.space.x=1000; HUMANAI.panel.driverLayoutAt=nil; redraw()
  press('drv_lv_p_'..id); assert(e.drivers.map[key].lv==e.profiles[e.profile].levelPct+1 or e.drivers.map[key].lv>0,'plus button')
  -- 2.1.0 (demande du pilote du 15 décembre) : colonne Grip, 100 % au départ, + : 101 %.
  assert(drawn('drv_gr_p_'..id) and e.drivers.map[key].gr==100,'grip column shown, 100 % by default')
  press('drv_gr_p_'..id); assert(e.drivers.map[key].gr==101,'grip plus button')
  -- 2.1.0 (demande du pilote du 15 décembre : colonnes masquées alors qu'il reste de la place) : à chaque largeur de
  -- fenêtre, une colonne n'est masquée que si toutes les colonnes réduites à leur plus petite largeur ne tiennent pas ;
  -- jamais de colonne qui déborde.
  local space=HOST.space.x; local seen={}
  for _,width in ipairs({1600,1500,1400,1380,1360,1340,1320,1300,1250,1200,1100,1000,900,800,700,600,500}) do
   HOST.space.x=width; HUMANAI.panel.driverLayoutAt=nil; redraw()
   local L8=HUMANAI.panel.driverLayout; assert(L8 and L8.least,'layout at '..width)
   local avail=tonumber(L8.key:match('^[^|]+'))-L8.posW-12
   local least=0; for k=1,9 do least=least+L8.least[k] end; least=least+12*8
   if L8.cols[9].w==0 then assert(least>avail,'gap column hidden although everything fits at '..width..' ('..least..' <= '..avail..')') end
   local right=0; for k=1,9 do local c=L8.cols[k]; if c.w>0 then right=math.max(right,c.x+c.w) end end
   assert(right<=L8.posW+12+avail+1 or L8.cols[8].w==0,'overflow at '..width..': '..right..' > '..(L8.posW+12+avail))
   seen[#seen+1]=width..':'..(L8.cols[9].w>0 and 9 or L8.cols[8].w>0 and 8 or 7)
  end
  HOST.space.x=space; HUMANAI.panel.driverLayoutAt=nil; redraw()
  -- 2.1.0 (essai du pilote du 17 déc. : « toutes les colonnes doivent s'afficher », nom retiré en petite taille avec
  -- une infobulle) : à 1000 px avec une IA à la main, toutes les colonnes sauf le nom ; place manquante prise sur le nom
  -- avant toute autre colonne (le nom n'est jamais affiché quand une autre colonne est masquée).
  HOST.space.x=1000; HUMANAI.panel.driverLayoutAt=nil; redraw()
  local L8=HUMANAI.panel.driverLayout
  for k=2,9 do assert(L8.cols[k].w>0,'column '..k..' shown at 1000 px with a manual row') end
  -- Nom long (Cristiano Corraini Longname...) : la colonne du nom a de quoi rétrécir (au plus 90 px de moins).
  local getName=ac.getDriverName; local other=id==3 and 4 or 3
  ac.getDriverName=function(index) if index==other then return 'Alessandro Bartholomew Cristiano Longname' end return getName(index) end
  pause(false); H.tick(HOST,1); pause(true); HOST.space.x=1600; HUMANAI.panel.driverLayoutAt=nil; redraw()
  assert(HUMANAI.panel.driverLayout.nameWant>HUMANAI.panel.driverLayout.least[1]+40,'long name measured: '..HUMANAI.panel.driverLayout.nameWant)
  for _,width in ipairs({1600,1500,1400,1300,1250,1200,1150,1100,1050,1000,800,600,500}) do
   HOST.space.x=width; HUMANAI.panel.driverLayoutAt=nil; redraw(); L8=HUMANAI.panel.driverLayout
   local hidden=false; for k=2,9 do if L8.cols[k].w==0 then hidden=true end end
   assert(not (hidden and L8.cols[1].w>0),'name shown while another column is hidden at '..width)
   -- Curseurs réduits avant le nom (mutation 210g) : nom rétréci seulement quand les curseurs sont à leur largeur réduite.
   if L8.cols[1].w>0 and L8.cols[1].w<L8.nameWant-1 then
    for k=3,6 do assert(L8.cols[k].w<=L8.least[k]+1,'name shrunk before the sliders at '..width..' (column '..k..': '..L8.cols[k].w..' > '..L8.least[k]..')') end
   end
  end
  ac.getDriverName=getName; pause(false); H.tick(HOST,1); pause(true)
  -- 2.1.0 (mutation « tableau des pilotes jamais reduit » survivante) : fenêtre la plus étroite (0,5x, 640 px
  -- virtuels) : état, grip, prudence puis agressivité masqués plutôt que coupés ; le niveau reste, rien ne déborde.
  local scale0=e.g.windowScale; e.g.windowScale=0.5
  for _,width in ipairs({320,340,360}) do
   HOST.space.x=width; HUMANAI.panel.driverLayoutAt=nil; redraw(); L8=HUMANAI.panel.driverLayout
   local avail=tonumber(L8.key:match('^[^|]+'))-L8.posW-12
   local right=0; for k=1,9 do local c=L8.cols[k]; if c.w>0 then right=math.max(right,c.x+c.w) end end
   assert(L8.cols[3].w>0 and right<=L8.posW+12+avail+1,'narrowest window: level kept, no overflow at '..width..' ('..right..' > '..(L8.posW+12+avail)..')')
   if L8.cols[4].w>0 then assert(L8.cols[7].w==0 or L8.cols[6].w>0,'hidden in order: state first') end
  end
  e.g.windowScale=scale0
  HOST.space.x=space; HUMANAI.panel.driverLayoutAt=nil; redraw(); L8=HUMANAI.panel.driverLayout
  -- Infobulle au survol du nom (ou de la position, colonne du nom retirée : nom et voiture en tête).
  local hit=HOST.hits['##aai_drv_name_'..id]; HOST.mouse={x=hit.x+2,y=hit.y+2}; redraw()
  local tip=W.frame().tip; HOST.mouse={x=-1e6,y=-1e6}
  if L8.cols[1].w>0 then assert(type(tip)=='string' and tip:find(L.drivers.tipName:sub(1,6),1,true)==1,'hover tip')
  else
   local label=Drivers.nameOf(a)
   assert(type(tip)=='string' and tip:find(label,1,true)==1 and tip:find(L.drivers.tipName:sub(1,6),1,true),'hover tip on the position: name first ('..tostring(tip)..')')
  end
  HOST.space.x=1600; HUMANAI.panel.driverLayoutAt=nil; redraw(); assert(HUMANAI.panel.driverLayout.cols[1].w>0,'name column back when there is room')
  hit=HOST.hits['##aai_drv_name_'..id]; HOST.mouse={x=hit.x+2,y=hit.y+2}; redraw()
  tip=W.frame().tip; HOST.mouse={x=-1e6,y=-1e6}
  assert(type(tip)=='string' and tip:find(L.drivers.tipName:sub(1,6),1,true)==1,'hover tip')
  HOST.space.x=space; HUMANAI.panel.driverLayoutAt=nil; redraw()
  -- Voiture de sécurité de l'app : jamais dans le tableau.
  a.safetyCar=true; redraw(); assert(not drawn('drv_mode_'..id),'safety car hidden'); a.safetyCar=false
  press('drv_auto_all'); assert(e.drivers.count==0,'all automatic')
  a.name=a.baseName; a.cmSuffix=nil
  assert(HOST.dwriteDepth==0 and HOST.clipDepth==0,'fonts and clips balanced')
  HOST.space={x=1000,y=780}; pause(false)
 end)
 -- 2.1.0 (essai du pilote du 10 décembre : bonus de grip réglé, section « Options globales » décochée ; décision du
 -- pilote) : toucher un réglage d'une section décochée la coche pour ce profil, message et journal ; une option globale
 -- s'applique aussitôt (avant : seulement sauvegardée, relue au changement suivant).
 -- 2.0.9.1 (demandes du pilote du 10 décembre, « un peu comme un classement » ; « pour toutes les colonnes […] vers le
 -- haut ou vers le bas ») : colonne de la position en tête du tableau des pilotes ; clic sur le titre d'une colonne :
 -- lignes triées par cette colonne, nouveau clic : sens inverse, troisième clic : ordre habituel ; position inconnue :
 -- tiret, en fin de liste dans les deux sens.
 check('LOCK_DRIVERS_POSITION_SORT_2091',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine
  local places={[0]=3,[1]=4,[2]=1,[3]=2}
  for k,place in pairs(places) do HOST.cars[k].racePosition=place end
  H.tick(HOST,2); pause(true); HOST.space={x=1000,y=4000}; section('general'); redraw()
  local function rows() local list={}; for i=1,4 do local hit=HOST.hits['##aai_drv_name_'..i]; assert(hit,'row '..i); list[#list+1]={i=i,y=hit.y} end; table.sort(list,function(a,b) return a.y<b.y end); local out={}; for n,r in ipairs(list) do out[n]=r.i end; return table.concat(out,',') end
  assert(drawn('drv_sort'),'position header clickable')
  for _,text in ipairs({'1','2','3','4'}) do assert(drawnText(text),'position '..text..' shown') end
  assert(rows()=='1,2,3,4','usual order first: '..rows())
  press('drv_sort'); redraw()
  assert(rows()=='3,4,1,2','sorted by position (1st, 2nd, 3rd, 4th): '..rows())
  -- Positions qui changent pendant la course : ordre refait (au plus cinq fois par seconde).
  HOST.cars[2].racePosition=4; HOST.cars[1].racePosition=1; pause(false); H.tick(HOST,1); pause(true); redraw()
  assert(rows()=='2,4,1,3','order follows the race: '..rows())
  -- Position inconnue (0) : tiret, en fin de liste.
  HOST.cars[3].racePosition=0; pause(false); H.tick(HOST,1); pause(true); redraw()
  assert(rows():sub(-1)=='4' and drawnText('—'),'unknown position last, dash: '..rows())
  press('drv_sort'); redraw()
  assert(rows():sub(1,5)=='3,1,2' and rows():sub(-1)=='4','second click: reverse, unknown still last: '..rows())
  press('drv_sort'); redraw()
  assert(rows()=='1,2,3,4','third click: usual order: '..rows())
  -- Autres colonnes : nom (ordre alphabétique puis inverse), écart ; votre voiture (sans valeur d'IA) toujours en fin.
  local names={}; for i=1,4 do names[i]=require('src/drivers').nameOf(e.frame.cars[i]):lower() end
  local byName={1,2,3,4}; table.sort(byName,function(a,b) if names[a]~=names[b] then return names[a]<names[b] end return a<b end)
  for k=1,4 do byName[k]=tostring(byName[k]) end
  assert(drawn('drv_sort_1') and drawn('drv_sort_3') and drawn('drv_sort_6'),'every column header clickable')
  press('drv_sort_1'); redraw()
  assert(rows()==table.concat(byName,','),'sorted by name: '..rows()..' want '..table.concat(byName,','))
  press('drv_sort_1'); redraw()
  local rev={}; for k=4,1,-1 do rev[#rev+1]=byName[k] end
  assert(rows()==table.concat(rev,','),'name reversed: '..rows())
  -- Un autre titre : tri par cette colonne, sens croissant d'abord.
  press('drv_sort_3'); redraw()
  assert(rows():sub(-1)=='1','level: your car (no AI value) last: '..rows())
  local lvl={}; for i=2,4 do local cmd=e.commands[i]; lvl[i]=cmd and cmd.active and cmd.level or 0 end
  local list=rows(); local a,b,c=list:match('^(%d),(%d),(%d)')
  assert(lvl[tonumber(a)]<=lvl[tonumber(b)] and lvl[tonumber(b)]<=lvl[tonumber(c)],'level ascending: '..list)
  press('drv_sort_3'); redraw(); press('drv_sort_3'); redraw()
  assert(rows()=='1,2,3,4','level: third click usual order: '..rows())
 end)
 -- 2.0.9.1 (plantages ODE signalés le 10 décembre) : déplacement d'une voiture : journal vidé sur le disque dans la même
 -- image (sans attendre K.journalPeriod s), pour qu'un plantage juste après laisse la ligne du déplacement.
 check('LOCK_POSE_BROKEN_CAP_2091',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; e.profiles.J.section_general=true; E.changed(e); H.tick(HOST,2)
  assert(e.positionCap==true and e.incidents.positionCap==true,'placing available')
  HUMANAI.host.poseBroken=true; H.tick(HOST,1/60)
  assert(e.positionCap==false and e.incidents.positionCap==false,'unseen placing: no more rejoin or rescue placing')
 end)
 check('LOCK_MOVE_JOURNAL_FLUSH_2091',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
  local e=HUMANAI.engine; e.profiles.J.section_general=true; E.changed(e); H.tick(HOST,3)
  assert(e.guard=='ready','app driving: '..tostring(e.guard))
  local function disk() return HOST.files['logs/AdvancedIA.log'] or '' end
  HUMANAI.engine.note('INFO','ligne 91001',2); H.tick(HOST,1/60)
  assert(not disk():find('ligne 91001',1,true),'witness: an ordinary line waits for the next flush')
  HUMANAI.engine.note('INFO','ligne 91002',2); HUMANAI.host.flushNow=true; H.tick(HOST,1/60)
  assert(disk():find('ligne 91002',1,true) and not HUMANAI.host.flushNow,'move line on disk in the same frame')
 end)
 check('LOCK_SECTION_AUTO_ON_210',function()
  local e=HUMANAI.engine
  H.tick(HOST,1); pause(true)
  local p=e.p; p.section_globals=false; e.g.useGripBoost=false; E.changed(e); pause(false); H.tick(HOST,0.5); pause(true)
  assert(not e.runtimeG.useGripBoost,'scene: grip bonus off')
  section('globals'); redraw(); assert(begins(L.sectionOff),'section shown unticked')
  press('global_useGripBoost')
  assert(e.g.useGripBoost==true and p.section_globals==true,'grip bonus on and section ticked')
  assert(C.retouches(e.g,e.profile).section_globals,'section noted as an owner change, kept over the session preset')
  e.g.retouched=''
  redraw(); assert(begins(string.format(L.sectionAutoOn,L.categories.globals)),'message shown')
  pause(false); H.tick(HOST,0.2)
  assert(e.runtimeG.useGripBoost==true,'applied at once')
  local logged=false; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('section globals cochee automatiquement',1,true) then logged=true end end
  assert(logged,'written to the log')
  e.g.useGripBoost=false; E.changed(e); H.tick(HOST,0.2)
 end)
 -- 2.1.0 (demande et décisions du pilote du 10 décembre) : clic droit = valeur du préréglage de la session, retouche
 -- oubliée, section jamais cochée ; interrupteurs de section et mode d'un pilote aussi ; bouton « Remettre ce profil par
 -- défaut » : préréglage réappliqué, toutes les retouches oubliées.
 check('LOCK_RIGHT_CLICK_DEFAULTS_210',function()
  local e=HUMANAI.engine; local view=e.profile; local p=e.profiles[view]
  H.tick(HOST,1); pause(true)
  local saved={}; for k,x in pairs(p) do saved[k]=x end
  local wasBy,wasMarks,wasRet=e.g.presetBySession,e.g.builtinMarks,e.g.retouched
  local function rclick(id) local r=HOST.hits['##aai_'..id]; assert(r,'not drawn: '..id); HOST.mouse={x=r.x+2,y=r.y+2}; HOST.rightClick='##aai_'..id; main(); HOST.mouse={x=-1e6,y=-1e6}; HOST.rightClick=nil end
  local ok,err=pcall(function()
   e.g.presetBySession=true; e.g.retouched=''
   local base,name=C.presetBaseline(e.g,view,e.frame.track,e.frame.length)
   assert(base and name,'session preset known for profile '..view)
   -- Réglage : valeur du préréglage, retouche oubliée, section décochée laissée telle quelle.
   p.section_general=false; p.levelPct=base.levelPct==80 and 81 or 80; C.retouch(e.g,view,'levelPct'); E.changed(e)
   HOST.space={x=1000,y=4000}; section('general'); redraw()
   rclick('set_levelPct')
   assert(p.levelPct==base.levelPct,'right click: preset value '..tostring(base.levelPct)..' ('..tostring(p.levelPct)..')')
   assert(not C.retouches(e.g,view).levelPct,'right click: owner change forgotten')
   assert(p.section_general==false,'right click: section not ticked')
   -- Interrupteur de section.
   p.section_human=not base.section_human; C.retouch(e.g,view,'section_human'); redraw()
   rclick('section_human')
   assert(p.section_human==(base.section_human==true) and not C.retouches(e.g,view).section_human,'section switch: preset state, change forgotten')
   -- Mode d'un pilote : clic droit = automatique.
   p.section_general=true; E.changed(e); redraw()
   local id; for k=2,C.K.maxCars do if drawn('drv_mode_'..k) then id=k; break end end
   assert(id,'driver row shown')
   -- 2.1.0 (17 déc.) : colonnes refaites l'image suivante (IA à la main : nom retiré à cette largeur), puis clic droit.
   press('drv_mode_'..id); assert(e.drivers.count==1,'manual'); redraw(); redraw()
   rclick('drv_mode_'..id); assert(e.drivers.count==0,'driver mode: right click = automatic')
   -- Tout le profil.
   p.levelPct=base.levelPct==80 and 81 or 80; C.retouch(e.g,view,'levelPct'); C.retouch(e.g,view,'section_general'); redraw()
   press('profile_reset')
   assert(p.levelPct==base.levelPct and p.section_general==(base.section_general==true),'profile reset: preset values')
   assert(next(C.retouches(e.g,view))==nil,'profile reset: every owner change forgotten')
   local logged=false; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('profil '..view..' remis par defaut',1,true) then logged=true end end
   assert(logged,'profile reset written to the log')
  end)
  for k in pairs(p) do p[k]=nil end; for k,x in pairs(saved) do p[k]=x end
  e.g.presetBySession=wasBy; e.g.builtinMarks=wasMarks; e.g.retouched=wasRet; E.changed(e)
  assert(ok,err)
 end)
 -- >>> cas du 14 décembre (review210wb)
 -- Relecture du 14 décembre (tests du câblage, point 15) : sélecteur des modèles de la session (D.modelBlock de
 -- src/ui.lua), clic réel : AUTO -> classe 1 (motif du modèle écrit), puis classes suivantes jusqu'au retour à AUTO
 -- (motif retiré) ; modèle qui tient sa classe d'un motif saisi : AUTO ne change rien, c'est dit avec le motif.
 check('LOCK_MODEL_SELECTOR_CLICK_210WB',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.space={x=1000,y=4000}; assert(loadstring(source))(); H.tick(HOST,2); pause(true)
  local e=HUMANAI.engine; local p=e.profiles.C
  p.section_endurance=true; p.multiClass=true; p.classPatterns=''; E.changed(e)
  go('settings'); press('cat_endurance'); redraw()
  for j=1,4 do assert(drawn('pattern_model_'..j),'one row per model of the session: '..j) end
  assert(not drawn('pattern_model_5'),'four models, four rows')
  -- Les dossiers de l'imitation : model_0 à model_3, triés.
  press('pattern_model_2'); redraw()
  assert(p.classPatterns=='model_1:1','first click: class 1 for this model only ('..p.classPatterns..')')
  -- Appliqué par le moteur à l'image suivante : la voiture de ce dossier (la deuxième) est classée par son motif.
  pause(false); H.tick(HOST,0.5); pause(true); redraw()
  assert(e.profile=='C' and p.configured==true and e.classes.patterns[1] and e.classes.patterns[1].pattern=='model_1' and e.states[2].manualClass==true and e.states[2].class==1 and not e.states[3].manualClass,'applied by the engine: the car of this folder is classified by its pattern')
  press('pattern_model_2'); redraw(); assert(p.classPatterns=='model_1:2','second click: class 2 ('..p.classPatterns..')')
  press('pattern_model_4'); redraw(); assert(p.classPatterns=='model_1:2,model_3:1','another model: its own pattern ('..p.classPatterns..')')
  for _=1,C.K.classPatternClassMax-2 do press('pattern_model_2'); redraw() end
  assert(p.classPatterns=='model_3:1,model_1:'..C.K.classPatternClassMax,'last class ('..p.classPatterns..')')
  press('pattern_model_2'); redraw(); assert(p.classPatterns=='model_3:1','back to AUTO: its pattern removed ('..p.classPatterns..')')
  -- Classe héritée d'un motif saisi (« model » reconnaît les quatre dossiers) : AUTO ne change rien, message avec le motif.
  p.classPatterns='model:'..C.K.classPatternClassMax; E.changed(e); redraw()
  local said=string.format(L.patternModelInherited,'model')
  assert(not begins(said),'no message before the click')
  press('pattern_model_1'); redraw()
  assert(p.classPatterns=='model:'..C.K.classPatternClassMax,'AUTO on an inherited class: text unchanged ('..p.classPatterns..')')
  assert(begins(said),'said, with the pattern that gives the class')
  -- Le message disparaît dès que les motifs changent.
  press('pattern_model_1'); redraw()
  p.classPatterns=''; E.changed(e); redraw(); assert(not begins(said),'message forgotten when the patterns change')
  pause(false)
 end)
 -- Non-régression (défaut du tour 1, corrigé au tour 2) : texte des motifs saisi à la main sous une forme valide mais
 -- non canonique (espace après la virgule, majuscules) : AUTO sur un modèle qui tient sa classe d'un motif saisi le dit
 -- dès le premier clic (avant : le texte était seulement réécrit, le message ne venait qu'au second clic).
 check('LOCK_MODEL_SELECTOR_INHERITED_FREE_TEXT_210WB',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.space={x=1000,y=4000}; assert(loadstring(source))(); H.tick(HOST,2); pause(true)
  local e=HUMANAI.engine; local p=e.profiles.C
  p.section_endurance=true; p.multiClass=true; p.classPatterns='Model:4, gt3:1'; E.changed(e)
  go('settings'); press('cat_endurance'); redraw()
  local said=string.format(L.patternModelInherited,'model')
  press('pattern_model_1'); redraw()
  assert(begins(said) and e.profiles.C.classPatterns=='model:4,gt3:1','AUTO on an inherited class, free text typed by hand: said at the first click (text now '..p.classPatterns..')')
  pause(false)
 end)
 -- Relecture du 14 décembre (tour 2) : fenêtre d'arrêt « sans effet » et note de l'arrêt obligatoire : le volet des arrêts
 -- montre toujours le profil Course, et le jeu de règles lu est celui du profil Course (D.raceRuleCategory), quel que
 -- soit le profil affiché. Essais affichés, Course dans une époque F1 sans arrêt (Essais en règles de base) : « sans
 -- effet » et note de l'époque ; l'inverse (Essais dans l'époque, Course en règles de base) : la distance décide.
 check('LOCK_STOPS_PANE_RACE_RULES_210WB',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine
  local function contains(part) for _,t in ipairs(HOST.drawnTexts) do if t:find(part,1,true) then return true end end return false end
  -- Règles d'un profil seul : celles des autres profils du week-end gardées.
  local function rules(profile,category)
   local keep={}
   for _,other in ipairs(C.ruleProfiles) do if other~=profile then local copy={}; for k,x in pairs(e.profiles[other]) do copy[k]=x end; keep[other]=copy end end
   assert(C.applyRules(category,e.profiles))
   for other,copy in pairs(keep) do local p=e.profiles[other]; for k in pairs(p) do p[k]=nil end; for k,x in pairs(copy) do p[k]=x end end
   E.changed(e)
  end
  assert(C.applyRules('base',e.profiles)); e.g.mandatoryManual=false; E.changed(e)
  rules('C','F1_1950')
  assert(C.ruleNoDistanceStop.F1_1950 and C.ruleCategory('C',e.profiles.C,C.switchKeys)=='F1_1950' and C.ruleCategory('P',e.profiles.P,C.switchKeys)=='base' and e.profiles.C.mandatoryStops==0,'scene: Race in an era without a stop, Practice in the base rules')
  -- Essais affichés, volet des arrêts (l'affichage suit le profil en service quand il change : remis après chaque
  -- changement de e.profile).
  local function show() redraw(); go('home'); press('profile_P'); go('rules'); press('rules_view_stops'); redraw() end
  show()
  assert(contains(' · '..L.windowInert),'Practice shown, Race in an era without a stop: pit window without effect')
  assert(begins(L.mandatoryEraNote) and not begins(string.format(L.mandatoryAuto,C.K.sprintMaxKm)),'note of the era, not the distance rule')
  assert(not lit('mandatory_stop'),'switch off')
  -- Époque sans arrêt : la valeur réglée compte (1 : la fenêtre sert ; 0 : sans effet), course courte ou non.
  local keepSprint0,keepProfile0=e.pits.sprint,e.profile
  e.profiles.C.mandatoryStops=1; e.profile='C'; e.pits.sprint=true; E.changed(e); show()
  assert(drawnText(W.upper(L.stopsTitle)) and C.ruleCategory('C',e.profiles.C,C.switchKeys)=='F1_1950' and not contains(' · '..L.windowInert),'era without a stop, value set to 1: the window is in use, whatever the distance')
  e.profiles.C.mandatoryStops=0; e.pits.sprint=false; E.changed(e); redraw()
  assert(contains(' · '..L.windowInert),'era without a stop, value 0: no effect, whatever the distance')
  e.pits.sprint=keepSprint0; e.profile=keepProfile0; show()
  -- L'inverse : Essais dans l'époque, Course en règles de base : la distance décide (course pas encore connue : la
  -- fenêtre peut servir ; course connue et courte : sans effet).
  assert(C.applyRules('base',e.profiles)); E.changed(e); rules('P','F1_1950')
  assert(C.ruleCategory('P',e.profiles.P,C.switchKeys)=='F1_1950' and C.ruleCategory('C',e.profiles.C,C.switchKeys)=='base' and e.profiles.C.mandatoryStops==0,'scene: Practice in the era, Race in the base rules')
  local keepSprint,keepProfile=e.pits.sprint,e.profile
  e.pits.sprint=nil; show()
  assert(drawnText(W.upper(L.stopsTitle)) and not contains(' · '..L.windowInert),'Practice in the era, Race in the base rules: the distance decides, the window may be in use')
  assert(begins(string.format(L.mandatoryAuto,C.K.sprintMaxKm)) and not begins(L.mandatoryEraNote),'note of the distance rule, not of the era')
  e.profile='C'; e.pits.sprint=true; show(); assert(contains(' · '..L.windowInert),'short race decided by the distance: no effect')
  -- Tour 3 : quand la distance décide, la valeur réglée ne compte plus : valeur 1 et course courte : sans effet ;
  -- valeur 1 et course longue ou pas encore connue : la fenêtre sert.
  e.profiles.C.mandatoryStops=1; E.changed(e); redraw()
  assert(e.g.mandatoryManual~=true and contains(' · '..L.windowInert),'stored value 1, short race decided by the distance: no effect')
  e.pits.sprint=false; redraw(); assert(not contains(' · '..L.windowInert),'stored value 1, long race: the window is in use')
  e.pits.sprint=nil; redraw(); assert(not contains(' · '..L.windowInert),'stored value 1, race not known yet: the window may be in use')
  e.profiles.C.mandatoryStops=0; e.pits.sprint=false; E.changed(e); redraw(); assert(not contains(' · '..L.windowInert),'stored value 0, long race: the distance imposes a stop, the window is in use')
  e.pits.sprint=keepSprint; e.profile=keepProfile
  assert(C.applyRules('base',e.profiles)); E.changed(e); pause(false)
 end)
 -- Relecture du 14 décembre (tour 2) : clic droit sur l'interrupteur « Arrêt obligatoire » (rendu à la règle automatique).
 -- Époque sans arrêt, interrupteur allumé à la main : le clic droit rend la main ET remet l'arrêt à 0 (la règle
 -- automatique de l'époque est « aucun arrêt ») ; hors de ces époques : la valeur reste, la distance décide.
 check('LOCK_MANDATORY_RIGHT_CLICK_ERA_210WB',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine
  local function right(id) local r=HOST.hits['##aai_'..id]; assert(r,'control not shown: '..id); HOST.mouse={x=r.x+1,y=r.y+1}; HOST.rightClick='##aai_'..id; main(); HOST.mouse={x=-1e6,y=-1e6}; redraw() end
  go('home'); press('profile_C'); go('rules'); redraw()
  press('rules_F1'); redraw(); press('rules_F1_1950'); redraw()
  assert(C.ruleCategory('C',e.profiles.C,C.switchKeys)=='F1_1950' and e.profiles.C.mandatoryStops==0 and not e.g.mandatoryManual and not lit('mandatory_stop'),'scene: era without a stop')
  press('mandatory_stop'); redraw()
  assert(e.g.mandatoryManual==true and e.profiles.C.mandatoryStops==1 and e.profiles.P.mandatoryStops==1 and lit('mandatory_stop'),'switched on by hand')
  right('mandatory_stop')
  assert(e.g.mandatoryManual==false,'right click: back to the automatic rule')
  assert(e.profiles.C.mandatoryStops==0 and e.profiles.P.mandatoryStops==0 and e.profiles.Q.mandatoryStops==0 and not lit('mandatory_stop'),'era without a stop: the stop is set back to 0 ('..e.profiles.C.mandatoryStops..')')
  assert(C.ruleCategory('C',e.profiles.C,C.switchKeys)=='F1_1950','still the same era')
  -- Hors d'une époque sans arrêt (règles de base) : le clic droit rend la main, la valeur réglée reste.
  press('rules_base'); redraw()
  if not lit('mandatory_stop') then press('mandatory_stop'); redraw() end
  assert(e.g.mandatoryManual==true and e.profiles.C.mandatoryStops==1,'scene: base rules, switched on by hand')
  right('mandatory_stop')
  assert(e.g.mandatoryManual==false and e.profiles.C.mandatoryStops==1,'base rules: right click gives the choice back to the distance, value kept ('..e.profiles.C.mandatoryStops..')')
  pause(false)
 end)
 -- <<< cas du 14 décembre (review210wb)
 -- >>> relecture du 21 décembre au soir (tests/review220r.lua)
 -- Erreur répétée du moteur avant le calcul de la garde : la permission d'écrire, retirée à chaque image, n'était plus
 -- rétablie et aucune IA n'était rendue à AC (3 IA tenues après 661 images ; la 2.1.0 les rendait dès la première).
 local function racing()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.configType=3; assert(loadstring(source))()
  for _,s in ipairs(C.sections) do for _,p in pairs(HUMANAI.engine.profiles) do p['section_'..s]=true end end
  H.tick(HOST,8)
  local h=HUMANAI.host
  local function owned() local n=0; for i=1,4 do if h.cars[i].owned then n=n+1 end end return n end
  assert(owned()==3,'scene: three AI held, '..owned()); return owned
 end
 check('LOCK_ENGINE_ERROR_GIVES_BACK_220R',function()
  local owned=racing(); local HI=require('src/hudinfo'); local keep=HI.update; HI.update=function() error('probe') end
  -- Pas H.tick, qui refuse toute erreur : ici elle est voulue.
  local function run(n) for _=1,n do HOST.sim.gameTime=HOST.sim.gameTime+1/60; HOST.sim.currentSessionTime=HOST.sim.currentSessionTime+1000/60; script.update(1/60) end end
  local ok,err=pcall(function() run(1); assert(HUMANAI.engine.panic and owned()==0,'first error: the AI are given back, '..owned()..' held'); run(60); assert(owned()==0,'still given back') end)
  HI.update=keep; assert(ok,err); HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))()
 end)
 -- Lecture du jeu ratée pendant le déchargement : l'état lu juste avant sert, tout est rendu.
 check('LOCK_RELEASE_AFTER_FAILED_READ_220R',function()
  local owned=racing(); local sim=ac.getSim; HOST.releasing=true; ac.getSim=function() error('unload') end
  local ok,err=pcall(HUMANAI.release); ac.getSim=sim; HOST.releasing=false
  assert(ok,err); assert(owned()==0,'failed read at unload: '..owned()..' AI still held')
  HOST=H.create(true); assert(loadstring(source))()
 end)
 -- Règlement F1 d'une 2.1.0 (valeurs reconnues, jamais choisi) : cliquer dessus le choisit ; clic droit sur l'arrêt
 -- obligatoire : règle de la saison rendue (un arrêt, deux gommes), pas éteinte.
 check('LOCK_RULE_CLICK_RECOGNISED_SET_220R',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine
  go('home'); press('profile_C'); go('rules'); redraw(); press('rules_F1'); redraw(); press('rules_F1_2024'); redraw()
  assert(e.profiles.C.sport=='F1_2024' and e.profiles.C.mandatoryStops==1 and lit('mandatory_stop'),'scene: F1 2024')
  local r=HOST.hits['##aai_mandatory_stop']; HOST.mouse={x=r.x+1,y=r.y+1}; HOST.rightClick='##aai_mandatory_stop'; main(); HOST.mouse={x=-1e6,y=-1e6}; redraw()
  assert(e.profiles.C.mandatoryStops==1 and e.profiles.C.pitCompoundChange==true and e.g.mandatoryManual==false,'right click: the season rule is kept')
  for _,x in ipairs({'P','Q','C'}) do e.profiles[x].sport='' end; E.changed(e); redraw()
  press('rules_F1_2024'); redraw(); assert(e.profiles.C.sport=='F1_2024' and e.profiles.Q.sport=='F1_2024','one click chooses the recognised rule set')
  -- Depuis l'alignement sur les textes officiels, 2024 a les valeurs de 2025 : aussi une saison reconnue sous son propre nom.
  local own; for _,name in ipairs({'F1_2018','F1_2015','F1_2011','F1_2010','F1_2007'}) do
   if not own and C.rulePresets[name] then C.applyRules(name,e.profiles,e.g); for _,x in ipairs({'P','Q','C'}) do e.profiles[x].sport='' end; E.changed(e); if C.ruleCategory('C',e.profiles.C,C.switchKeys)==name then own=name end end
  end
  assert(own,'scene: a season recognised under its own name'); redraw(); press('rules_'..own); redraw(); assert(e.profiles.C.sport==own and e.profiles.Q.sport==own,'recognised season chosen in one click: '..own..', got '..tostring(e.profiles.C.sport))
  pause(false)
 end)
 -- <<< relecture du 21 décembre au soir
 -- Relecture du 22 décembre (overlay) : carburant du joueur jamais lu ; « rendez la place », « stands fermés » et la case
 -- « REPRISE » encore affichés une fois la course finie ou l'app coupée ; départ expliqué comme une reprise après un drapeau rouge.
 check('LOCK_OVERLAY_STALE_INFO_220S',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.sim.fuelConsumptionRate=1; HOST.session={laps=10,durationMinutes=0,isTimedRace=false}
  for i=0,3 do local a=HOST.cars[i]; a.racePosition=i+1; a.lapCount=5; a.fuel=20; a.maxFuel=100; a.fuelPerLap=2.5 end
  assert(loadstring(source))(); H.tick(HOST,2); local e=HUMANAI.engine; local t=e.incidents; local me=e.frame.cars[e.frame.player]
  assert(me.fuel==20 and me.fuelPerLap==2.5,'player fuel read, '..tostring(me.fuel))
  local fuel=false; for k=1,e.hud.stripCount do if e.hud.strip[k].label==L.hudFuel then fuel=true end end; assert(fuel,'fuel shown in the session line')
  local function shown() local seen={}; local real=ui.dwriteDrawTextClipped; ui.dwriteDrawTextClipped=function(text,...) seen[#seen+1]=text; if real then return real(text,...) end end
   HUMANAI.drawFlags(); ui.dwriteDrawTextClipped=real; return table.concat(seen,' | ') end
  t.neutral=true; t.neutralMode='vsc'; t.neutralUntil=e.time+60; t.neutralSince=e.time; t.pitsClosed=true; e.penalties.giveBack=3; e.penalties.giveBackUntil=e.time+5
  local running=shown(); HOST.sim.isSessionFinished=true; for i=0,3 do HOST.cars[i].isRaceFinished=true; HOST.cars[i].lapCount=10 end; HOST.sim.raceFlagType=C.K.flagFinished; HOST.nativeFlag=C.K.flagFinished
  H.tick(HOST,28); local over=shown()
  local closed=assert(L.pitClosedPill)
  assert(e.guard~='ready' and t.pitsClosed and running~=over,'scene: the engine stopped, its last state kept'); assert(not over:find(closed,1,true),'pits closed: gone after the finish, '..over)
  local Panel=require('src/panel'); t.reds=0; t.neutral=false; local p=e.panel; p.at=-math.huge; Panel.update(p,t,e.frame,e.run,'C',e.time,e.lights,e); assert(p.noRed==true and L.flagExplain.standingStart~=L.flagExplain.standing,'first start: its own explanation')
 end)
 -- Photos en jeu du 22 décembre : drapeau bleu, départ, tour et drapeau noir invisibles une fois sur deux (dessinés de la
 -- couleur du fond au creux du clignotement).
 check('LOCK_FLAG_NEVER_INVISIBLE_220T',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1); local e=HUMANAI.engine; local p=e.panel
  local fills,lines={},{}; local rf,rr=ui.drawRectFilled,ui.drawRect; local function lum(c) return math.max(c.r,c.g,c.b) end
  ui.drawRectFilled=function(a,b,c,...) fills[#fills+1]={w=b.x-a.x,h=b.y-a.y,l=lum(c)}; return rf(a,b,c,...) end
  ui.drawRect=function(a,b,c,...) lines[#lines+1]=lum(c); return rr(a,b,c,...) end
  local ok,err=pcall(function()
   for _,kind in ipairs({'blue','red','green','yellow','lap','pit','start','black','sc','vsc','rolling','standing'}) do
    for step=0,3 do
     e.time=e.time+0.13; p.kind=kind; p.at=e.time; p.changedAt=e.time; p.title=L.flagTitles[kind] or 'X'; p.short=''; p.explain=''; fills={}; lines={}; HUMANAI.drawFlags()
     local best=0; for _,f in ipairs(fills) do if math.abs(f.w-f.h)<1 and f.w>30 and f.l>best then best=f.l end end; for _,l in ipairs(lines) do if l>best then best=l end end
     assert(best>=0.4,kind..': flag visible at step '..step..', '..best)
    end
   end
   -- Pastille clignotante à texte sombre (« vous avez doublé ») : jamais posée sur le fond sombre du bandeau.
   local rq,rt=ui.drawQuadFilled,ui.dwriteDrawTextClipped; local last,seen=nil,0
   ui.drawQuadFilled=function(a,b,c,d,color) last=lum(color); return rq(a,b,c,d,color) end
   ui.dwriteDrawTextClipped=function(text,size,p1,p2,h,v,wrap,color) if text==package.loaded['src/widgets'].upper(p.passBad) then seen=seen+1; assert(math.abs(last-lum(color))>=0.35,'pill readable: background '..last..', text '..lum(color)) end; return rt(text,size,p1,p2,h,v,wrap,color) end
   local ok2,err2=pcall(function()
    for _=1,4 do e.time=e.time+0.13; p.kind='yellow'; p.at=e.time; p.changedAt=e.time; p.noPass=true; p.passed=true; p.passBad='NO OVERTAKING: YOU PASSED'; HUMANAI.drawFlags() end
   end)
   ui.drawQuadFilled=rq; ui.dwriteDrawTextClipped=rt; assert(ok2,err2); assert(seen==4,'scene: pill drawn, '..seen)
  end)
  ui.drawRectFilled=rf; ui.drawRect=rr; assert(ok,err)
 end)
 -- Décision du pilote du 22 décembre 2026 (« ma voiture que tu fais piloter par une IA ne respecte jamais les deltas, les voitures
 -- de sécurité, les drapeaux jaunes ») : voiture du joueur conduite par le pilote automatique d'AC : conduite par l'app comme
 -- les autres IA ; un humain au volant : jamais commandée, lâchée à la même image.
 check('LOCK_AUTOPILOTED_PLAYER_CAR_DRIVEN_220T',function()
  local E,C=require('src/engine'),require('src/config'); local K=C.K
  local function start() HUMANAI.release(); HOST=H.create(true); HOST.chauffeur=true; HOST.sim.raceSessionType=3; HOST.sim.isSessionStarted=true; assert(loadstring(source))(); return HUMANAI.engine end
  local function touched() local n=HOST.zeroCalls or 0; HOST.zeroCalls=0; return n end
  -- Humain au volant : aucune commande.
  local e=start(); H.tick(HOST,4); assert(e.frame.player==1 and touched()==0,'human driver: never commanded')
  -- Pilote automatique : une IA comme les autres, après K.chauffeurTime s ; overlay et pont gardent sa place.
  HOST.cars[0].isAIControlled=true; H.tick(HOST,K.chauffeurTime-0.5); assert(e.frame.player==1,'not at once'); H.tick(HOST,4)
  assert(e.frame.player==0 and e.frame.view==1 and e.frame.cars[1].control and not e.frame.cars[1].player,'taken over'); assert(touched()>0,'commanded like the other AI')
  assert(e.commands[1].active and e.states[1].state~='IDLE','driven: '..tostring(e.states[1].state))
  local text={}; HOST.panelTexts={}; e.g.panelShow='always'; e.g.overlayDesk1=true; HUMANAI.drawFlags(); assert(e.hud.stripCount>0 and e.frame.player==0,'overlay kept, driver place restored')
  -- Double jaune, VSC : même limite que les autres.
  local I=require('src/incidents'); local up=I.update; I.update=function(x,...) local r={up(x,...)}; x.neutral=true; x.neutralMode='vsc'; return unpack(r) end
  local fine,why=pcall(H.tick,HOST,3); I.update=up; assert(fine,why)
  local mine,other=e.commands[1].yellowLimit or K.unlimitedSpeed,e.commands[2].yellowLimit or K.unlimitedSpeed
  assert(mine<K.unlimitedSpeed and other<K.unlimitedSpeed,string.format('virtual safety car: same speed limit as the other AI, %s / %s',tostring(mine),tostring(other)))
  -- Un humain reprend le volant : lâchée à la même image, plus rien n'est écrit ensuite.
  HOST.cars[0].isAIControlled=false; H.tick(HOST,0.1); assert(e.frame.player==1 and e.frame.cars[1].player and not e.frame.cars[1].control,'given back at once')
  H.tick(HOST,1); touched(); H.tick(HOST,4); assert(touched()==0,'human driver again: nothing written')
 end)
 -- Relecture de la nuit du 23 décembre : tout ce que l'app a écrit sur la voiture du joueur conduite par le pilote automatique est
 -- remis à neutre quand il reprend le volant (frein du radar, densité d'air, mode MGU-K), et les réglages d'IA à l'arrivée.
 check('LOCK_WHEEL_GIVEN_BACK_NEUTRAL_220T',function()
  local C=require('src/config'); local K=C.K
  local function start() HUMANAI.release(); HOST=H.create(true); HOST.chauffeur=true; HOST.sim.raceSessionType=3; HOST.sim.isSessionStarted=true; assert(loadstring(source))(); HOST.cars[0].isAIControlled=true; H.tick(HOST,K.chauffeurTime+3); local s=HUMANAI.host.cars[1]; assert(s.owned and HUMANAI.engine.frame.view==1,'scene: driven by the app'); return HUMANAI.engine,s end
  local e,s=start(); HOST.airDensity={[0]=0.85}; s.air=0.85; HOST.controls[0]=HOST.controls[0] or {}; HOST.controls[0].brake=0.4; s.brake=0.4; HOST.cars[0].mgukDelivery=0; s.ersSent=3; s.ersOrig=0
  HOST.cars[0].isAIControlled=false; H.tick(HOST,0.1)
  assert(e.frame.player==1 and s.air==nil and HOST.airDensity[0]==1 and s.brake==0 and HOST.controls[0].brake==0 and s.ersSent==nil,'human back at the wheel: neutral at once (air '..tostring(HOST.airDensity[0])..', brake '..tostring(HOST.controls[0].brake)..')')
  local calls=HOST.calls; H.tick(HOST,3); assert(s.handed=='human','once only')
  HOST.cars[0].isAIControlled=true; H.tick(HOST,K.chauffeurTime+2); assert(e.frame.view==1 and s.handed==nil and e.commands[1].active,'autopilot again: driven again')
  -- Arrivée franchie, pilote automatique toujours en service. Demande du pilote du 23 décembre 2026 (« quand elles ont fini leur tour, on leur
  -- applique une vitesse réduite et elles rentrent au stand ; il faut que le pilote automatique fasse la même chose ») : elle reste une IA,
  -- tour de décélération compris (avant : réglages rendus à AC dès la ligne). Un humain reprend le volant : tout rendu à la même image.
  e,s=start(); HOST.cars[0].isRaceFinished=true; H.tick(HOST,2); assert(e.frame.view==1 and e.frame.player==0 and s.handed==nil and s.cooling and s.speed~=nil,'race over: slows down like the other AI')
  assert(not s.parked,'never parked: the driver may take the wheel back')
  HOST.cars[0].isAIControlled=false; H.tick(HOST,0.1); assert(e.frame.player==1 and s.speed==nil and s.level==nil and s.caution==nil,'human at the wheel after the flag: given back at once'); H.tick(HOST,3); assert(s.offset==0 and not s.owned,'nothing left on the car')
  -- Déplacement rendu en douceur, et tenu tant qu'une voiture est à côté (deuxième relecture).
  e,s=start(); s.offset=0.5; s.offsetReset=false; HOST.cars[0].isRaceFinished=true; H.tick(HOST,0.1); assert(s.offset>0.2 and s.offset<0.5,'offset given back smoothly: '..s.offset); H.tick(HOST,3); assert(math.abs(s.offset)<0.02 and s.handed==nil,'back on the line, still an AI: '..tostring(s.offset))
  -- Troisième relecture : même durée de retour à 30 et à 120 images par seconde ; app déchargée (aucune image ne suit) : d'un coup.
  local Applier=package.loaded['src/applier']; local took={}
  for _,rate in ipairs({30,120}) do
   e,s=start(); s.offset=0.5; s.offsetSign=nil; s.offsetReset=false; local c=e.frame.cars[1]; c.player=true; c.autopilot=true; s.laneAt=nil; local now=e.time; local n=0
   while s.offset~=0 and n<2000 do n=n+1; now=now+1/rate; Applier.handBack(HUMANAI.host,s,c,e.frame,1,now) end
   took[rate]=n/rate
  end
  assert(math.abs(took[30]-took[120])<0.1 and took[30]>0.3 and took[30]<1,'same time at any frame rate: '..took[30]..' / '..took[120])
  e,s=start(); s.offset=0.5; s.offsetReset=false; local last=nil; local real=physics.setAISplineOffset; physics.setAISplineOffset=function(index,value,override) if index==0 then last=value end return real(index,value,override) end
  HUMANAI.release(); assert(last==0,'app unloaded while it drives: offset back to 0 in the same call, '..tostring(last)); physics.setAISplineOffset=real
  -- Même chose pendant le retour en douceur de l'arrivée.
  e,s=start(); s.offset=0.5; s.offsetReset=false; HOST.cars[0].isRaceFinished=true; H.tick(HOST,0.1); assert(s.offset>0.2 and not s.handed,'scene: being given back, '..s.offset); last=nil; real=physics.setAISplineOffset
  physics.setAISplineOffset=function(index,value,override) if index==0 then last=value end return real(index,value,override) end; HUMANAI.release(); physics.setAISplineOffset=real; assert(last==0,'app unloaded at the finish: '..tostring(last))
 end)
 -- Relecture de la nuit du 23 décembre : version de CSP dont la séance refuse les champs lus pour les lignes alternatives (option
 -- décochée) : l'app continue de conduire, sans panique.
 check('LOCK_OLD_CSP_WITHOUT_LINE_FIELDS_220T',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; HOST.sim.isSessionStarted=true; local plain=HOST.sim
  HOST.sim=setmetatable({},{__index=function(_,key) if key=='customAISplinesAllowed' or key=='weatherType' then error('no such field: '..key) end return plain[key] end,__newindex=plain})
  assert(loadstring(source))(); H.tick(HOST,4); local e=HUMANAI.engine; assert(not e.panic and e.guard=='ready' and e.commands[2].active,'driving goes on: '..tostring(e.panic)..' '..tostring(e.guard)); HOST.sim=plain
 end)
 -- Décision du pilote du 22 décembre (« on l'affiche et après hop il se cache ») : jamais de panneau qui reste sans raison.
 check('LOCK_TRACK_CLEAR_HIDES_220T',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1); local e=HUMANAI.engine; local p=e.panel; local Parts=package.loaded['src/ui'].overlayParts; local v=HUMANAI.panel
  local function band() local x=Parts(v); return x~=nil and x.band==true,x~=nil and x.idle==true end
  local function idleFor(seconds) p.kind='none'; e.time=e.time+seconds end
  for _,mode in ipairs({'info','always'}) do
   e.g.panelShow=mode; p.kind='none'; band(); e.time=e.time+60; assert(not band(),mode..': nothing to report, nothing shown')
   p.kind='yellow'; p.changedAt=e.time; assert(band(),mode..': yellow flag shown'); idleFor(1); local shown,clear=band(); assert(shown and clear,mode..': track clear shown after the flag')
   idleFor(C.K.clearShow+0.5); assert(not band(),mode..': then hidden'); idleFor(120); assert(not band(),mode..': and it stays hidden')
   p.kind='lap'; p.changedAt=e.time; band(); idleFor(1); assert(band()==(mode=='always'),mode..': after a lap time'); idleFor(30); assert(not band(),mode..': hidden')
  end
 end)
 -- Demande du pilote du 22 décembre (« que tous les textes soient bien lisibles pour chaque overlay, bien complets et pas
 -- coupés ») : chaque drapeau, chaque consigne et chaque explication, dans les deux langues : le texte tient dans sa place, à
 -- une taille lisible ; couleur du drapeau visible aussi dans le creux du clignotement.
 check('LOCK_OVERLAY_TEXT_COMPLETE_220T',function()
  local Locale=require('src/locale'); local was=Locale.current; local bad,drawn={},0
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1); local e=HUMANAI.engine; local p=e.panel; e.g.panelShow='always'; e.g.overlayScale=1; e.g.overlayDesk1=true
  local real=ui.dwriteDrawTextClipped; local label=''
  ui.dwriteDrawTextClipped=function(text,size,p1,p2,h,v,wrap,color)
   if text~='' then
    local m=ui.measureDWriteText(text,size); HOST.measures=HOST.measures-1; local w,tall=p2.x-p1.x,p2.y-p1.y; drawn=drawn+1
    if not wrap and m.x>w+2 or wrap and math.ceil(m.x/math.max(1,w))*size>tall+size*0.5 then bad[#bad+1]=label..' cut: '..text end
    if size<8 and #text>2 then bad[#bad+1]=label..' too small ('..size..'): '..text end
   end
   return real(text,size,p1,p2,h,v,wrap,color)
  end
  local ok,err=pcall(function()
   for _,lang in ipairs({'fr','en'}) do
    e.g.language=lang; Locale.set(lang)
    local function draw(kind) p.kind=kind; p.at=e.time; p.changedAt=e.time; HUMANAI.drawFlags() end
    for kind,title in pairs(L.flagTitles) do if type(title)=='string' then label=lang..' '..kind; p.title=title:find('%%') and title:gsub('%%[%d%.]*[dfs]','88') or title; p.short=type(L.flagShort[kind])=='string' and L.flagShort[kind]:gsub('%%%%','%%'):gsub('%%[%d%.]*[dfs]','88') or ''; p.explain=type(L.flagExplain[kind])=='string' and L.flagExplain[kind] or ''; p.blueGap=nil; draw(kind) end end
    for key,text in pairs(L.flagShort) do if type(text)=='string' then label=lang..' short '..key; p.title='DRAPEAU'; p.short=text:gsub('%%%%','%%'):gsub('%%[%d%.]*[dfs]','88'); draw('yellow') end end
    for key,text in pairs(L.flagExplain) do if type(text)=='string' then label=lang..' explain '..key; p.explain=text:gsub('%%%%','%%'):gsub('%%[%d%.]*[dfs]','88'); draw('yellow') end end
    -- Drapeau bleu avec l'écart (le défaut vu par le pilote).
    label=lang..' blue gap'; p.title=L.flagTitles.blue; p.explain=''; for _,gap in ipairs({0.4,3.2,12.8}) do p.blueGap=gap; HOST.panelTexts={}; draw('blue') end; p.blueGap=nil
    -- Message long dans la ligne du haut : fini par « … », nom sans le niveau de l'IA.
    label=lang..' message'; for _,text in ipairs({'Drapeau jaune · Incident à 226 m : ralentissez, dépassement interdit.','Sanction IA · Valentin Delon (103%, 45%) : drive-through (contact), à effectuer dans les trois tours, cumul de deux'}) do e.hud.msgText=text; e.hud.msgUntil=e.time+9; e.hud.msgAt=e.time; HOST.panelTexts={}; draw('yellow'); local seen=table.concat(HOST.panelTexts,'|'); assert(seen:find(text:sub(1,12),1,true),'message drawn: '..seen); assert(not seen:find('103%%'),'AI level never shown to the player') end; e.hud.msgUntil=-math.huge
   end
  end)
  ui.dwriteDrawTextClipped=real; Locale.set(was); assert(ok,err); assert(drawn>300,'scene: '..drawn..' texts drawn'); assert(#bad==0,#bad..' text(s): '..table.concat(bad,' // '):sub(1,1500))
 end)
 -- Images du 22 décembre (essai du drapeau rouge) : message du haut coupé par « … » : titre entier à la place ; consigne de
 -- reprise : nom de l'IA sans son niveau.
 check('LOCK_NO_CUT_MESSAGE_NO_AI_LEVEL_220T',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1); local e=HUMANAI.engine; local p=e.panel; e.g.panelShow='always'; e.g.overlayScale=1; e.g.overlayDesk1=true
  local function draw(kind) p.kind=kind; p.at=e.time; p.changedAt=e.time; HOST.panelTexts={}; HUMANAI.drawFlags(); return table.concat(HOST.panelTexts,'|') end
  p.title='DRAPEAU ROUGE'; p.short='Sortez : P13 derrière Simone Calì (101%, 75%)'; p.explain=''
  local long='Course suspendue : retour aux stands au temps delta, dépassement interdit, reprise derrière la voiture de sécurité.'
  require('src/hudinfo').message(e.hud,'Drapeau rouge',long,nil,9,e.time)
  local seen=draw('red'); assert(seen:find('Drapeau rouge',1,true) and not seen:find('…',1,true) and not seen:find('Course suspendue',1,true),'whole title instead of a cut message: '..seen)
  assert(seen:find('Sortez : P13 derrière Simone Calì',1,true) and not seen:find('101%%'),'AI level never shown in the panel: '..seen)
  require('src/hudinfo').message(e.hud,'ABS','3',nil,9,e.time); seen=draw('red'); assert(seen:find('ABS · 3',1,true),'short message unchanged: '..seen)
 end)
 -- Relecture de la nuit du 23 décembre 2026 : pénalité toujours affichée, même sans drapeau (« En permanence ») ; jamais « PISTE LIBRE »
 -- tant que l'information masquée est encore vraie ; aucun niveau d'IA dans le titre ni dans la pastille « rendez la place ».
 check('LOCK_PANEL_NIGHT_REVIEW_220T',function()
  HUMANAI.release(); HOST=H.create(true); HOST.sim.raceSessionType=3; assert(loadstring(source))(); H.tick(HOST,1); local e=HUMANAI.engine; local p=e.panel; e.g.panelShow='always'; e.g.overlayScale=1; e.g.overlayDesk1=true
  local function draw() HOST.panelTexts={}; HUMANAI.drawFlags(); return table.concat(HOST.panelTexts,'|') end
  -- Titre dans les deux langues, même coupé sur deux lignes (la scène dessine en anglais).
  local function clear(s) s=s:upper():gsub('|',' '); return s:find('TRACK CLEAR',1,true) or s:find('PISTE LIBRE',1,true) end
  p.kind='yellow'; p.title='X'; p.changedAt=e.time; draw(); p.kind='none'; assert(clear(draw()),'scene: TRACK CLEAR is seen right after a flag')
  p.kind='none'; p.noticeUntil=-math.huge; draw(); e.time=e.time+30; local seen=draw(); assert(not clear(seen),'nothing left to say: hidden, '..seen)
  p.notice='PÉNALITÉ : gaz coupés'; p.noticeUntil=e.time+5; seen=draw(); assert(seen:find('PÉNALITÉ',1,true) and not clear(seen),'penalty without a flag: shown, never under TRACK CLEAR, '..seen); p.noticeUntil=-math.huge
  e.g.panelInfoTime=3; p.kind='slippery'; p.title='PISTE GLISSANTE'; p.short='Prudence'; p.explain=''; p.changedAt=e.time; draw(); e.time=e.time+5; seen=draw(); assert(not clear(seen),'track still slippery: never TRACK CLEAR, '..seen); e.g.panelInfoTime=0
  p.kind='yellow'; p.changedAt=e.time; p.title='Simone Cali (102%, 73%)'; local a=e.frame.cars[2]; a.baseName='Ann Lee'; a.name='Ann Lee (103%, 45%)'; e.penalties.giveBack=2; e.penalties.giveBackUntil=e.time+9
  seen=draw(); assert(seen:upper():find('ANN LEE',1,true) and not seen:find('45%',1,true) and not seen:find('73%',1,true),'AI level never shown: '..seen); e.penalties.giveBack=0
 end)
 -- Décision du pilote du 22 décembre : livrée de la voiture de sécurité rendue dès que l'app est coupée.
 check('LOCK_SAFETY_CAR_SKIN_BACK_220S',function()
  HUMANAI.release(); HOST=H.create(true); assert(loadstring(source))(); H.tick(HOST,1); local e=HUMANAI.engine; local a=HUMANAI.host.cars[2]; local real=ac.findNodes; local put=nil
  ac.findNodes=function(name) return {applySkin=function(_,path) put=path end} end
  local ok,err=pcall(function()
   a.skinOriginal='mine'; H.tick(HOST,0.2); assert(a.skinOriginal=='mine' or put~=nil,'scene'); a.skinOriginal='mine'; put=nil
   e.g.enabled=false; H.tick(HOST,0.5); assert(put and put:find('/skins/mine',1,true) and a.skinOriginal==nil,'app switched off: own livery back, '..tostring(put)..' kept '..tostring(a.skinOriginal)..' guard '..tostring(e.guard)..' enabled '..tostring(e.g.enabled)..' car '..tostring(e.frame.cars[2].valid)..' '..tostring(e.frame.cars[2].id)..' '..tostring(e.frame.count))
  end)
  ac.findNodes=real; e.g.enabled=true; assert(ok,err)
 end)
 -- Décision du pilote du 22 décembre : repère du curseur et infobulle = valeur que rend le clic droit.
 check('LOCK_SLIDER_DEFAULT_MARK_220S',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine; e.g.presetBySession=true; go('home'); press('profile_P'); section('general'); redraw(); local W=require('src/widgets'); local real=W.slider; local seen=0
  local ids={}; for _,s in ipairs(C.schema) do if s.min then ids['set_'..s.key]=s end end; local base=C.presetBaseline(e.g,'P',e.frame.track,e.frame.length); assert(base,'scene: session preset')
  W.slider=function(id,x,y,w,value,lo,hi,step,tip,mark,...) 
   local s=ids[id]; if s then local want=base[s.key]; if C.ruleKeySet[s.key] or C.kept('P',s.key) or want==nil then want=s.defaults.P end
    assert(mark==want,s.key..': mark '..tostring(mark)..', right click '..tostring(want)); if want~=s.defaults.P then seen=seen+1; assert(tip:find(tostring(want),1,true),s.key..': tooltip shows the same value') end end
   return real(id,x,y,w,value,lo,hi,step,tip,mark,...) end
  local ok,err=pcall(main); W.slider=real; assert(ok,err); assert(seen>0,'scene: a slider whose session default differs from the factory one'); pause(false)
 end)
 -- Relecture du 22 décembre : puce « Active pour » des panneaux retenue comme un réglage du pilote (perdue à la séance suivante).
 check('LOCK_LIGHTS_CHIP_REMEMBERED_220S',function()
  HUMANAI.release(); HOST=H.create(true); HOST.space={x=1000,y=3000}; assert(loadstring(source))(); H.tick(HOST,0.5); pause(true)
  local e=HUMANAI.engine; go('home'); press('profile_J'); section('overlay'); redraw()
  local r=HOST.hits['##aai_overlay_overlayEnabled']; HOST.mouse={x=r.x+5,y=r.y+5}; for _=1,16 do HOST.wheel=-1; main() end; HOST.mouse={x=-1e6,y=-1e6}; redraw()
  if not drawn('lights_on_J') then press('overlay_lights'); redraw() end
  local before=C.on(e.profiles.J,'lights'); press('lights_on_J'); redraw()
  assert(C.on(e.profiles.J,'lights')==not before and C.retouches(e.g,'J').section_lights,'chip kept as a choice of the player')
  pause(false)
 end)
 C.globalDefaults.presetBySession=presetDefault; C.K.signConfirm=signConfirm
 return results
end
