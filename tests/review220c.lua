-- 2.2.0 (reprise de la version de Codex, domaine C, 21 décembre : mise à jour par le bouton, fichiers de CSP, exigence
-- du pilote « app coupée ou fermée = Assetto Corsa comme avant ») : verrous LOCK_*_220C. Chargé par tests/extended.lua.
-- Chaque verrou échoue sur la version de Codex, sauf LOCK_CLOSE_FILES_BACK_220C (apport 3 gardé, verrouillé ici).
local Up=require('src/update')
local Remote=require('src/remote')
local Fake=require('tests/updatefake')
local tests={}
-- Lecture des fichiers de l'app avant toute imitation du jeu (tests/host.lua remplace io.open par le dossier des journaux).
local openFile=io.open
local root=package.path:match('^([^;]+)/%?%.lua')
local source
local function appSource()
 if not source then local f=assert(openFile(root..'/AdvancedIA.lua','rb')); source=f:read('*a'); f:close() end
 return source
end
-- Toute l'app (AdvancedIA.lua) contre le jeu imité (tests/host.lua) dans un jeu de modules neuf, puis tout rendu
-- (modules, globales, fonctions de io, os, ac, physics, ui, script), comme tests/review205h.lua.
local function sandbox(fn)
 local loaded={}; for name,mod in pairs(package.loaded) do loaded[name]=mod end
 local globals={}; for key,value in pairs(_G) do globals[key]=value end
 local fields={}
 for _,name in ipairs({'io','os','ac','physics','ui','script'}) do
  local t=rawget(_G,name); if type(t)=='table' then local copy={}; for key,value in pairs(t) do copy[key]=value end; fields[name]={t,copy} end
 end
 for name in pairs(loaded) do if type(name)=='string' and (name:sub(1,4)=='src/' or name=='tests/host') then package.loaded[name]=nil end end
 local ok,err=pcall(fn,require('tests/host'))
 for name in pairs(package.loaded) do if loaded[name]==nil then package.loaded[name]=nil end end
 for name,mod in pairs(loaded) do package.loaded[name]=mod end
 for _,pair in pairs(fields) do
  local t,copy=pair[1],pair[2]
  for key in pairs(t) do if copy[key]==nil then t[key]=nil end end
  for key,value in pairs(copy) do t[key]=value end
 end
 for key in pairs(_G) do if globals[key]==nil then rawset(_G,key,nil) end end
 for key,value in pairs(globals) do rawset(_G,key,value) end
 if not ok then error(err,0) end
end
local GUI,STATE,FLOOD='cfgext\\gui.ini','cfgstate\\ACAdvancedIA-cspgui.ini','cfgext\\new_behaviour.ini'
local GUI0='[NEW_UI]\r\nUI_SCALE=1.05\r\n'
local FLOOD0='[AI_FLOOD]\r\nENABLED=0\r\n'
local function boot(H,setup)
 local h=H.create(true); h.sim.currentSessionTime=300; h.files[GUI]=GUI0; h.files[FLOOD]=FLOOD0
 if setup then setup(h) end
 assert(loadstring(appSource(),'=AdvancedIA.lua'))()
 return h
end
local function release(h) h.releasing=true; HUMANAI.release(); h.releasing=false end
-- Journée circuit : l'app écrit l'AI flood (pour le prochain lancement), puis course : IA tenues, options de CSP masquées.
local function scene(H,h)
 local E=require('src/engine')
 local e=HUMANAI.engine; local g=e.g
 e.profiles.J.section_traffic=true; e.profiles.J.section_general=true; e.profiles.J.spawnMinCars=3; E.changed(e); H.tick(h,3)
 assert(h.files[FLOOD]~=FLOOD0 and g.floodBackup~='','scene: AI flood written by the app ('..tostring(h.files[FLOOD])..')')
 E.select(e,'C'); H.tick(h,3)
 local owned=0; for i=1,4 do local c=HUMANAI.host.cars[i]; if c and c.owned then owned=owned+1 end end
 assert(owned>=2,'scene: AI cars driven by the app ('..owned..')')
 assert(h.files[GUI]~=GUI0 and h.files[STATE]~=nil,'scene: CSP options hidden by the app')
 h.transparent={}; script.HUMANAI__HUD()
 assert(h.hudHidden.sessionTime==true and h.blocked==1,'scene: AC session box replaced, AC messages blocked')
 return e,g
end
-- Tout ce que l'app écrit en direct dans le jeu imité, encore différent de la valeur d'AC.
local function residue(h)
 local bad={}
 local function left(what,i) bad[#bad+1]=what..' ('..i..')' end
 for i=0,3 do
  if math.abs(h.offsets[i] or 0)>1e-9 then left('offset',i) end
  if (h.speedLimits[i] or 1e9)<1e9 then left('top speed',i) end
  if (h.throttleLimits[i] or 1)<1 then left('throttle limit',i) end
  if (h.controls[i].brake or 0)>0 then left('brake',i) end
  if h.parked[i] then left('no input',i) end
  if h.pitRequests[i] then left('pit request',i) end
  if h.drsBlocks[i] then left('DRS blocked',i) end
  if (h.grips[i] or 1.2)~=1.2 then left('grip',i) end
  if h.airDensity and (h.airDensity[i] or 1)~=1 then left('air density',i) end
  local fr=h.fuelRequests[i]; if fr and fr.fuel~=math.huge then left('requested fuel',i) end
  local b=h.laneBase[i]
  if b then
   if b.level and math.abs((h.cars[i].aiLevel or 0)-b.level)>1e-6 then left('level',i) end
   if b.aggression and math.abs((h.cars[i].aiAggression or 0)-b.aggression)>1e-6 then left('aggression',i) end
   if b.ers and (h.cars[i].mgukDelivery or 0)~=b.ers then left('MGU-K mode',i) end
  end
 end
 if (h.flag or 0)~=0 then bad[#bad+1]='flag override' end
 return table.concat(bad,', ')
end

-- ---------------------------------------------------------------------------------------------------------------
-- Exigence du pilote du 21 décembre (a) : interrupteur principal coupé = tout rendu à AC dans la même partie : gui.ini à
-- l'octet près (fichier d'état effacé), réglage d'AI flood d'origine (new_behaviour.ini, g.floodBackup vidé), même en
-- pause ; case de session d'AC et messages d'AC rendus ; commandes en direct rendues dès que la physique le permet.
-- Version de Codex : rien en pause (étape CSP exigée hors ligne avec dt>0), new_behaviour.ini jamais rendu, case de
-- session d'AC laissée masquée.
tests.LOCK_SWITCH_OFF_ALL_BACK_220C=function()
 sandbox(function(H)
  local h=boot(H); local _,g=scene(H,h)
  h.sim.isPaused=true
  g.enabled=false; H.tick(h,0.5)
  assert(h.files[GUI]==GUI0 and h.files[STATE]==nil,'paused, switched off: gui.ini given back byte for byte ('..tostring(h.files[GUI])..')')
  assert(h.files[FLOOD]==FLOOD0 and g.floodBackup=='','paused, switched off: AI flood setting given back ('..tostring(h.files[FLOOD])..')')
  h.transparent={}; script.HUMANAI__HUD()
  assert(h.hudHidden.sessionTime==false and h.blocked==0,'switched off: AC session box and AC messages given back')
  h.sim.isPaused=false; H.tick(h,2)
  local left=residue(h); assert(left=='','switched off: still written in the game: '..left)
  for i=1,4 do local c=HUMANAI.host.cars[i]; assert(not (c and c.owned),'switched off: car '..i..' still held') end
  local writes=h.guiWrites; H.tick(h,1); assert(h.guiWrites==writes and h.files[FLOOD]==FLOOD0,'switched off: nothing written again')
  -- Rallumée : options masquées de nouveau ; fermée : options rendues (apport 3 de la 2.2.0).
  g.enabled=true; H.tick(h,1); assert(h.files[GUI]~=GUI0,'switched on again: hidden again')
  release(h)
  assert(h.files[GUI]==GUI0 and h.files[STATE]==nil,'closed: gui.ini given back')
  assert(h.hudHidden.sessionTime==false and h.blocked==0,'closed: AC session box and AC messages given back')
 end)
end

-- (b) Fermeture normale (déchargement de l'app, fermeture du jeu) : gui.ini rendu à l'octet près, aussi en ligne et après
-- le plafond des écritures de la partie ; fichier d'état effacé (rien ne reste à rendre).
tests.LOCK_CLOSE_FILES_BACK_220C=function()
 sandbox(function(H)
  local h=boot(H); H.tick(h,1)
  assert(h.files[GUI]~=GUI0,'scene: hidden')
  h.sim.isOnlineRace=true; HUMANAI.host.cspgui.writes=99
  release(h)
  assert(h.files[GUI]==GUI0 and h.files[STATE]==nil,'closed online, writes capped: gui.ini given back ('..tostring(h.files[GUI])..')')
 end)
end

-- (c) Plantage (app ou jeu arrêtés sans déchargement) : lancement suivant, app allumée : options reprises du fichier
-- d'état et rendues à la fermeture ; app coupée : gui.ini et AI flood rendus dès les premières images.
tests.LOCK_CRASH_GIVEN_BACK_NEXT_LAUNCH_220C=function()
 for _,on in ipairs({true,false}) do
  sandbox(function(H)
   local h=boot(H); scene(H,h)
   local files,storage={},h.storage
   for k,v in pairs(h.files) do files[k]=v end
   -- Plantage : aucun déchargement ; lancement suivant sur les mêmes fichiers et le même stockage.
   local h2=H.create(true); h2.sim.currentSessionTime=300
   for k,v in pairs(files) do h2.files[k]=v end
   for k,v in pairs(storage) do h2.storage[k]=v end
   h2.storage['humanai:g:'].enabled=on
   assert(loadstring(appSource(),'=AdvancedIA.lua'))(); H.tick(h2,1)
   if on then
    release(h2)
    assert(h2.files[GUI]==GUI0 and h2.files[STATE]==nil,'next launch, app on: gui.ini given back at the close')
   else
    assert(h2.files[GUI]==GUI0 and h2.files[STATE]==nil,'next launch, app off: gui.ini given back at once ('..tostring(h2.files[GUI])..')')
    assert(h2.files[FLOOD]==FLOOD0 and HUMANAI.engine.g.floodBackup=='','next launch, app off: AI flood given back ('..tostring(h2.files[FLOOD])..')')
    release(h2)
   end
  end)
 end
end

-- Reste .bak (plantage entre une écriture et l'effacement de son reste) : jamais de blocage. Version de Codex : saveClean
-- refusait toute écriture dès qu'un .bak existait (gui.ini et new_behaviour.ini jamais rendus), floodLeftover retiré.
tests.LOCK_BAK_NEVER_BLOCKS_220C=function()
 sandbox(function(H)
  local h=boot(H,function(h) h.files[GUI..'.bak']='[OLD]\r\n'; h.files[FLOOD..'.bak']=FLOOD0; h.files[STATE..'.bak']='v1\n' end)
  assert(h.files[FLOOD..'.bak']==nil and h.bakDeleted==1,'new_behaviour.ini.bak deleted at launch')
  H.tick(h,1)
  local logged=0; local e=HUMANAI.engine
  for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('nettoyage: new_behaviour.ini.bak efface',1,true) then logged=logged+1 end end
  assert(logged==1,'deletion logged once')
  assert(h.files[GUI]~=GUI0 and h.guiWrites==1 and h.files[GUI..'.bak']==nil and h.files[STATE..'.bak']==nil,'gui.ini written despite a .bak, no .bak left')
  release(h); assert(h.files[GUI]==GUI0 and h.files[GUI..'.bak']==nil,'given back, no .bak left')
  local A=require('src/applier')
  h.files[FLOOD..'.bak']='x'
  assert(A.floodWrite('[AI_FLOOD]\r\nENABLED=1\r\n') and h.files[FLOOD]=='[AI_FLOOD]\r\nENABLED=1\r\n' and h.files[FLOOD..'.bak']==nil,'AI flood written despite a .bak')
 end)
end

-- Options de gui.ini : jamais réécrites à un changement de bureau (version de Codex : deux écritures par changement,
-- K.cspWritesMax épuisé) ; restitution par l'interrupteur aussi en ligne et en replay (fichiers seulement).
tests.LOCK_CSP_FILES_NOT_GATED_220C=function()
 sandbox(function(H)
  local h=boot(H); H.tick(h,1)
  local panel=HUMANAI.panel; local writes=h.guiWrites
  panel.messageDeskHidden=true; panel.flagDeskHidden=true; H.tick(h,0.5)
  panel.messageDeskHidden=false; panel.flagDeskHidden=false; H.tick(h,0.5)
  assert(h.guiWrites==writes,'desktop change: gui.ini not written ('..(h.guiWrites-writes)..')')
  local main=assert(openFile(root..'/AdvancedIA.lua','rb')); local text=main:read('*a'); main:close()
  assert(not text:find('DeskHidden then want',1,true),'gui.ini never follows the desktop')
  for _,mode in ipairs({'online','replay'}) do
   local g=HUMANAI.engine.g
   g.enabled=true; h.sim.isOnlineRace=false; h.sim.isReplayActive=false; H.tick(h,0.5); assert(h.files[GUI]~=GUI0,mode..': hidden first')
   if mode=='online' then h.sim.isOnlineRace=true else h.sim.isReplayActive=true end
   g.enabled=false; H.tick(h,0.2)
   assert(h.files[GUI]==GUI0,mode..', switched off: gui.ini given back ('..tostring(h.files[GUI])..')')
  end
  h.sim.isOnlineRace=false; h.sim.isReplayActive=false
  release(h)
 end)
end

-- ---------------------------------------------------------------------------------------------------------------
-- Overlay en piste (HUMANAI__HUD), défaut signalé par le pilote le 21 décembre : « quand je prends la poignée et que
-- j'essaie de redimensionner proportionnellement, il n'y a rien à l'intérieur du contenu qui se redimensionne », contenu
-- coupé ou superposé, taille ou place perdue. Méthode responsive v5 (sections 2 et 3) : taille 0,5 à 1,5 par pas de 0,05,
-- polices entières, aucun chevauchement, place choisie jamais déplacée. Contenu dessiné à l'échelle de la taille, même si
-- CSP rend une autre taille de fenêtre (ui.windowSize figé ici) ; avant : marges et bornes en pixels (titre plafonné à
-- 33 px, consigne à 17 px), plancher de 10 px qui coupait le texte à 0,5, place réécrite par le recadrage dans l'écran.
tests.LOCK_OVERLAY_RESIZE_220C=function()
 sandbox(function(H)
  local h=boot(H,function(h) h.sim.raceSessionType=3; h.realMeasure=true end)
  local e=HUMANAI.engine; local g=e.g
  require('src/engine').select(e,'C'); H.tick(h,2)
  g.panelShow='always'; g.overlayLocked=true; g.overlayExplain=true
  local texts={}
  local draw0=ui.dwriteDrawTextClipped
  ui.dwriteDrawTextClipped=function(text,size,p1,p2,ha,va,wrap,color) texts[#texts+1]={text=text,size=size,x1=p1.x,y1=p1.y,x2=p2.x,y2=p2.y,wrap=wrap}; return draw0(text,size,p1,p2,ha,va,wrap,color) end
  local tw=ui.transparentWindow
  ui.transparentWindow=function(id,pos,size,a,b,content) return tw(id,pos,size,a,b,function() local keep=ui.windowSize; ui.windowSize=function() return {x=510,y=99} end; content(); ui.windowSize=keep end) end
  local panel=e.panel
  panel.kind='blue'; panel.title='BLUE FLAG — LET THE FASTER CAR THROUGH'; panel.short='Faster car 0.8 s behind, give way at the next straight'
  panel.explain='A faster car is closing in: hold your line and lift on the straight so that it can pass safely without contact.'
  panel.at=e.time; panel.changedAt=e.time-10; panel.noPass=true; panel.passOk='NO OVERTAKING'; panel.drsBlocked=true; panel.drsText='DRS DISABLED'
  panel.notice='Time penalty +5 s: corner cutting'; panel.noticeUntil=e.time+5
  e.hud.msgText='ABS · 3 · Traction control 2'; e.hud.msgUntil=e.time+5; e.hud.msgAt=e.time
  local function draw() texts={}; h.transparent={}; script.HUMANAI__HUD(); return h.transparent.AdvancedIA_overlay end
  local function biggest() local b=0; for _,x in ipairs(texts) do if x.size>b then b=x.size end end; return b end
  g.overlayScale=1; local o1=draw(); local n1,big1=#texts,biggest()
  assert(o1 and n1>=9,'scene: overlay drawn with its content ('..n1..' texts)')
  for k=10,30 do
   local s=k/20; g.overlayScale=s; local o=draw(); local id=string.format('%.2f',s)
   assert(o and math.abs(o.w-600*s)<1e-6,'window at the size '..id)
   assert(#texts==n1,'nothing lost at '..id..' ('..#texts..' / '..n1..')')
   assert(math.abs(biggest()-big1*s)<=1.5,'content follows the size at '..id..' (largest font '..biggest()..', expected '..big1*s..')')
   for i,a in ipairs(texts) do
    assert(a.size==math.floor(a.size),'whole font size at '..id)
    assert(a.x1>=-0.5 and a.y1>=-0.5 and a.x2<=o.w+0.5 and a.y2<=o.h+0.5,'inside the overlay at '..id..': '..a.text)
    if not a.wrap then assert(ui.measureDWriteText(a.text,a.size).x<=a.x2-a.x1+1,'not cut at '..id..': '..a.text) end
    for j=i+1,#texts do local b=texts[j]
     assert(math.min(a.x2,b.x2)-math.max(a.x1,b.x1)<=0.5 or math.min(a.y2,b.y2)-math.max(a.y1,b.y1)<=0.5,'no overlap at '..id..': '..a.text..' / '..b.text)
    end
   end
  end
  -- Poignée : geste suivi depuis son début, taille par pas de 0,05, contenu qui grandit, coin haut gauche gardé.
  g.overlayScale=0.85; g.overlayLocked=false; g.overlayX=-1; g.overlayY=-1
  local o=draw(); local x0,y0,big0=o.x,o.y,biggest()
  local last=0.85
  for _=1,5 do
   h.drags['##aai_overlay_size']=0.5; h.mouseDelta={x=12,y=0}; draw()
   assert(math.abs(g.overlayScale*20-math.floor(g.overlayScale*20+0.5))<1e-9 and g.overlayScale>=last-1e-9,'steps of 0.05 ('..g.overlayScale..')')
   last=g.overlayScale
  end
  h.mouseDelta={x=0,y=0}; o=draw()
  assert(math.abs(g.overlayScale-0.95)<1e-9,'the corner follows the hand: 0.85 x (1 + 60/510) = 0.95 ('..g.overlayScale..')')
  assert(math.abs(o.w-570)<1e-6 and math.abs(o.x-x0)<1e-6 and math.abs(o.y-y0)<1e-6,'drawn at 0.95 from the same top left corner')
  assert(biggest()>=big0+1,'content grown with the handle ('..big0..' -> '..biggest()..')')
  -- Place choisie près du bord : jamais réécrite par le recadrage dans l'écran pendant le geste.
  g.overlayX=1700; g.overlayY=100; draw()
  for _=1,3 do h.drags['##aai_overlay_size']=0.5; h.mouseDelta={x=20,y=0}; draw() end
  h.mouseDelta={x=0,y=0}; draw()
  assert(g.overlayX==1700 and g.overlayY==100 and g.overlayScale>0.95,'chosen place kept while resizing at the screen edge ('..g.overlayX..')')
  -- Bureaux d'AC : place propre à chaque bureau gardée, taille commune.
  local getUI=ac.getUI; local deskNow=0
  ac.getUI=function() return {windowSize={x=1920,y=1080},currentDesktop=deskNow} end
  g.overlayLayout='200,150,-1,-1'; local size=g.overlayScale
  o=draw(); assert(math.abs(o.x-200)<1e-6 and math.abs(o.y-150)<1e-6,'desktop 1: its place')
  h.drags['##aai_overlay_size']=0.5; h.mouseDelta={x=0,y=-15}; draw(); h.mouseDelta={x=0,y=0}; draw()
  assert(g.overlayLayout:sub(1,8)=='200,150,' and g.overlayScale<size,'desktop 1 resized: place kept')
  size=g.overlayScale; deskNow=1; draw(); deskNow=0; o=draw()
  assert(math.abs(o.x-200)<1e-6 and math.abs(o.y-150)<1e-6 and g.overlayScale==size,'back on desktop 1: place and size kept')
  ac.getUI=getUI
  -- Taille plus grande enregistrée avant (jusqu'à 2,5 en 2.1.0) : gardée, dessinée à 1,5 ; jamais sous 0,5.
  g.overlayLocked=true; g.overlayX=-1; g.overlayY=-1; g.overlayLayout=''
  g.overlayScale=2; o=draw(); assert(math.abs(o.w-900)<1e-6 and g.overlayScale==2,'2.1.0 size above 1.5: drawn at 1.5, kept')
  g.overlayScale=0.3; o=draw(); assert(math.abs(o.w-300)<1e-6,'never under 0.5')
  -- Relance (fermeture normale, menu de l'app fermé pendant le geste, puis lancement suivant) : taille et places gardées.
  HUMANAI.host.menuVisible=false
  g.overlayLocked=false; g.overlayX=-1; g.overlayY=-1; g.overlayScale=0.85; g.overlayLayout='-1,-1,-1,-1;300,250,-1,-1'
  draw(); for _=1,2 do h.drags['##aai_overlay_size']=0.5; h.mouseDelta={x=30,y=0}; draw() end
  h.mouseDelta={x=0,y=0}; draw(); g.overlayLocked=true; draw(); H.tick(h,1)
  local keep={scale=g.overlayScale,x=g.overlayX,y=g.overlayY,layout=g.overlayLayout}
  assert(keep.scale>0.85 and keep.x>=0 and keep.y>=0,'scene: resized from the default place')
  release(h)
  local h2=H.create(true); h2.sim.raceSessionType=3
  for k,v in pairs(h.files) do h2.files[k]=v end
  for k,v in pairs(h.storage) do h2.storage[k]=v end
  assert(loadstring(appSource(),'=AdvancedIA.lua'))(); H.tick(h2,1)
  local g2=HUMANAI.engine.g
  assert(g2.overlayScale==keep.scale and math.abs(g2.overlayX-keep.x)<=1 and math.abs(g2.overlayY-keep.y)<=1 and g2.overlayLayout==keep.layout,
   string.format('relaunch: size %s/%s, place %s,%s/%s,%s, desktops %s/%s',tostring(g2.overlayScale),tostring(keep.scale),tostring(g2.overlayX),tostring(keep.x),tostring(g2.overlayY),tostring(keep.y),g2.overlayLayout,keep.layout))
  release(h2)
 end)
end

-- ---------------------------------------------------------------------------------------------------------------
-- Mise à jour par le bouton : possible à l'arrêt partout (menu, pause, en ligne, replay, stand), seulement refusée en
-- roulant (version de Codex : refusée en ligne, en replay et sans voiture) ; redémarrage aussitôt après la copie, même si
-- le pilote est reparti pendant la copie (version de Codex : différé, modules de la nouvelle version chargés tard dans
-- l'ancien code, avertissement « l'app n'a pas redémarré » perdu).
tests.LOCK_UPDATE_STOP_AND_RESTART_220C=function()
 assert(Up.stopped({menu=true,online=true,count=0},nil),'menu, online, no car: stopped')
 assert(Up.stopped({paused=true,replay=true,count=4},nil),'pause in a replay: stopped')
 assert(Up.stopped({paused=false,online=true,count=4},{inPitBox=true,kmh=0}),'online, in the pit box: stopped')
 assert(not Up.stopped({paused=false,online=false,count=4},{inPitBox=false,kmh=120}),'driving: not stopped')
 assert(not Up.stopped(nil,nil),'no frame: not stopped')
 local f=Fake.install({stepBudget=0})
 local ok,err=pcall(function()
  f.app('Beta 1.33'); f.release('Beta 1.34')
  local order={}; f.onRestart=function() order[#order+1]='restartApp' end
  local p=Remote.new(function() order[#order+1]='release' end)
  local u=Up.new('Beta 1.33'); Up.start(u,p,Up.recover(p))
  Up.check(u,p,0); f.flush(); f.watch(); assert(Up.install(u,p,true)); f.flush(); assert(u.phase=='ready','prepared: '..tostring(u.phase))
  local i=0
  repeat i=i+1; Up.tick(u,p,true,10+i*0.016) until u.phase=='placing' or i>200
  assert(u.phase=='placing','placing reached')
  repeat i=i+1; Up.tick(u,p,false,10+i*0.016) until u.phase~='placing' or i>400
  assert(u.phase=='restarting' and not u.restartPending,'driver gone during the copy: restart at once ('..tostring(u.phase)..')')
  assert(order[1]=='release' and order[2]=='restartApp' and f.restarts==1,'AI handed back, then restart, once')
  local log={}; for _,ev in ipairs(Up.take(u,{})) do log[#log+1]=ev[2] end; local text=table.concat(log,'\n')
  assert(text:find('commandes des IA rendues a AC',1,true) and not text:find('differe',1,true),text)
  -- La version tourne encore (redémarrage refusé par CSP) : avertissement après M.restartWait.
  local now=10+i*0.016
  Up.tick(u,p,false,now+Up.restartWait+1)
  local late={}; for _,ev in ipairs(Up.take(u,{})) do late[#late+1]=ev[2] end
  assert(u.restartLate and table.concat(late,'\n'):find('l app n a pas redemarre',1,true),'not restarted: said')
 end)
 f.restore(); assert(ok,err)
end
-- Paquet ordinaire (manifeste, point d'entrée, module de mise à jour et port) accepté : AdvancedIA_tow.lua n'est pas
-- exigé (tâche facultative ; tests/package.py vérifie sa présence dans le paquet publié). Version de Codex : exigé, tout
-- paquet sans lui refusé (imitations des tests, LOCK_REVIEW204F_1).
tests.LOCK_UPDATE_REQUIRED_FILES_220C=function()
 local list={'manifest.ini','AdvancedIA.lua','src/update.lua','src/remote.lua'}
 assert(#Up.required==#list,'required files: '..table.concat(Up.required,', '))
 for k,name in ipairs(list) do assert(Up.required[k]==name,'required: '..name) end
 assert(Up.safeRelative('src/new.lua') and not Up.safeRelative('src/') and not Up.safeRelative('../x.lua') and not Up.safeRelative('src\\x.lua'),'safe relative paths')
end
-- Fichier vide dans l'app ou le paquet, io.load qui ne rend rien pour lui : lu '' (taille 0), la mise à jour se fait.
-- Version de Codex : lectures strictes, « sauvegarde » ou « copie » refusée pour un fichier vide.
tests.LOCK_UPDATE_EMPTY_FILE_220C=function()
 local f=Fake.install({})
 local savedSize=io.fileSize
 local ok,err=pcall(function()
  f.app('Beta 1.33',{['src/empty.lua']=''}); f.release('Beta 1.34',{entries={[Fake.prefix..'src/empty.lua']='-- 1.34\n',[Fake.prefix..'docs/blank.md']=''}})
  local load=io.load
  io.load=function(path,...) local t=load(path,...); if t=='' then return nil end; return t end
  io.fileSize=function(path) local t=f.files[path]; return t and #t or -1 end
  local p=Remote.new(function() end)
  local u=Up.new('Beta 1.33'); Up.start(u,p,Up.recover(p))
  Up.check(u,p,0); f.flush(); f.watch(); assert(Up.install(u,p,true)); f.flush()
  Up.tick(u,p,true,10)
  assert(u.phase=='restarting','empty files: update done ('..tostring(u.phase)..' '..tostring(u.detail)..')')
  assert(f.files[f.root..'/src/empty.lua']=='-- 1.34\n' and f.files[f.root..'/docs/blank.md']=='','files in place')
 end)
 io.fileSize=savedSize
 f.restore(); assert(ok,err)
end
return tests
