-- 2.0.7.1 (signalé par SpotterEngineer le 5 décembre 2026, décision du pilote du 5 décembre : correctif publié le jour
-- même) : place du classement corrigé sans la voiture de sécurité classée devant, comme la place du récapitulatif
-- (LOCK_RECAP_NO_SAFETY_CAR_207, tests/review207b.lua). Chargé par tests/extended.lua. Noms LOCK_*_2071 (tests/LOCKS.md).
local F=require('tests/fixture')
local K=require('src/config').K
local Sanctions=require('src/sanctions')
local tests={}
-- Drapeau du réglage K[key] posé à value pendant fn, rendu ensuite même en cas d'échec.
local function with(key,value,fn) local saved=K[key]; K[key]=value; local ok,err=pcall(fn); K[key]=saved; assert(ok,err) end
local function hasLine(lines,text) for _,l in ipairs(lines) do if tostring(l):find(text,1,true) then return true end end return false end

-- Même scène que LOCK_RECAP_NO_SAFETY_CAR_207 (profil course, sanctions actives par défaut) : le joueur arrive dernier
-- des 3 concurrents, derrière la voiture de sécurité classée devant lui par AC (P4).
tests.LOCK_CORRECTED_NO_SAFETY_CAR_2071=function()
 local L=require('src/lang')
 local corrected=L.sanctionTexts.classification:gsub('%%s.*$','')
 local function finish(scAhead,flag,penalty)
  local out
  local run=flag==nil and function(fn) fn() end or function(fn) with('recapNoSafetyCar',flag,fn) end
  run(function()
   local e,f=F.scene('C',4); e.g.safetyCarModel=f.cars[3].id; e.g.safetyCarPicked=true
   f.started=false; F.place(f,1,0,150); F.place(f,2,20,140); F.place(f,3,2000,150); F.place(f,4,40,150)
   local me=f.cars[1]; me.position=4; me.lap=2; f.cars[3].position=scAhead and 1 or 4; if not scAhead then me.position=3 end
   f.cars[2].position=scAhead and 2 or 1; f.cars[4].position=scAhead and 3 or 2
   F.tick(e,f,0.3); f.started=true; F.tick(e,f,0.3)
   -- Les deux IA arrivent d'abord ; une pénalité de temps pour la première (classement corrigé recalculé).
   f.cars[2].lap=10; f.cars[2].finished=true; f.cars[4].lap=10; f.cars[4].finished=true; F.tick(e,f,0.3)
   if penalty then e.sanctions.cars[2].time=penalty; e.sanctions.classDirty=true end
   F.tick(e,f,0.3)
   me.lap=10; me.finished=true; F.tick(e,f,0.3); F.tick(e,f,0.3)
   assert(f.cars[3].safetyCar and e.hud.finished and e.sanctions,'scene: safety car known, race finished, sanctions on')
   out={final=e.hud.final,corrected=e.hud.corrected,pos=Sanctions.position(e.sanctions,1),line=hasLine(e.hud.recap,corrected),
    ac=e.sanctions.cars[1].finishPos,p2=Sanctions.position(e.sanctions,2),p4=Sanctions.position(e.sanctions,4)}
  end)
  return out
 end
 local function show(r) return string.format('final %s corrected %s position %s line %s ac %s',r.final,r.corrected,r.pos,tostring(r.line),r.ac) end
 -- Voiture de sécurité classée devant : P3 partout, aucune ligne « classement corrigé » ; la place d'AC reste P4.
 local r=finish(true)
 assert(r.final==3 and r.corrected==3 and r.pos==3 and not r.line,'safety car ahead: P3 everywhere, no corrected line ('..show(r)..')')
 assert(r.ac==4,'AC place kept for "P%d in AC" and ac_pos ('..show(r)..')')
 assert(r.p2==1 and r.p4==2,'AI places without the safety car ('..tostring(r.p2)..', '..tostring(r.p4)..')')
 -- Pénalité de 60 s pour la 1re IA (arrivée moins d'une seconde avant le joueur) : elle passe 3e, le joueur gagne une
 -- place ; places 1 à 3 redistribuées sans la voiture de sécurité, et la vraie ligne « classement corrigé : P2 » reste.
 local rp=finish(true,nil,60)
 assert(rp.p4==1 and rp.pos==2 and rp.p2==3 and rp.corrected==2 and rp.final==3 and rp.line,'time penalty: places 1-3 without the safety car, real corrected line kept ('..tostring(rp.p2)..', '..tostring(rp.p4)..', '..show(rp)..')')
 -- Voiture de sécurité derrière : rien ne change.
 local r2=finish(false,true)
 assert(r2.final==3 and r2.corrected==3 and r2.pos==3 and not r2.line,'safety car behind: unchanged ('..show(r2)..')')
 -- Témoin, réglage coupé : place d'AC partout (P4), comme en 2.0.6.
 local r3=finish(true,false)
 assert(r3.final==4 and r3.corrected==4 and r3.pos==4 and not r3.line,'flag off: P4 as in AC ('..show(r3)..')')
end

-- 2.0.7.1 b (signalé par SpotterEngineer le 5 décembre, décision du pilote du 5 décembre) : POS du bandeau de l'overlay
-- pendant la course sans la voiture de sécurité classée devant (« 6/22 » au lieu de « 5/22 »).
tests.LOCK_POS_STRIP_NO_SAFETY_CAR_2071=function()
 local L=require('src/lang')
 local function pos(scAhead,flag)
  local out,seen
  local run=flag==nil and function(fn) fn() end or function(fn) with('recapNoSafetyCar',flag,fn) end
  run(function()
   local e,f=F.scene('C',4); e.g.safetyCarModel=f.cars[3].id; e.g.safetyCarPicked=true
   f.started=false; F.place(f,1,0,150); F.place(f,2,20,140); F.place(f,3,2000,150); F.place(f,4,40,150)
   local me=f.cars[1]; me.position=4; me.lap=2; f.cars[3].position=scAhead and 1 or 4; if not scAhead then me.position=3 end
   f.cars[2].position=scAhead and 2 or 1; f.cars[4].position=scAhead and 3 or 2
   F.tick(e,f,0.3); f.started=true
   for _=1,math.ceil((K.hudStripPeriod or 1)/0.3)+3 do F.tick(e,f,0.3) end
   seen=f.cars[3].safetyCar
   local h=e.hud
   for k=1,h.stripCount do local it=h.strip[k]; if it.label==L.hudPosition then out=it.value end end
  end)
  assert(seen,'scene: safety car known')
  return out
 end
 local a=pos(true); assert(a=='3/3','safety car ahead: POS 3/3 ('..tostring(a)..')')
 local b=pos(false,true); assert(b=='3/3','safety car behind: unchanged ('..tostring(b)..')')
 local c=pos(true,false); assert(c=='4/3','flag off: AC place as before ('..tostring(c)..')')
end

return tests
