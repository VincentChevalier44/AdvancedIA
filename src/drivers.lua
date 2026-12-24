-- 2.1.0 (décisions du pilote du 9 décembre) : réglages de base pilote par pilote, dans l'onglet Réglages > Général.
-- Chaque IA est « automatique » (réglage du profil et dispersion au hasard, exactement comme avant) ou réglée à la main :
-- niveau, agressivité, prudence. Mémorisés par nom de pilote, communs à tous les profils (essais, qualifications,
-- course) : un seul texte dans le stockage de l'app, hors des profils (les préréglages intégrés, le préréglage de la
-- session et l'export des préréglages ne le touchent jamais). Une IA réglée à la main : dispersion et Pro-Am ignorés,
-- BoP émulée et variations de course gardées (src/director.lua baseModifiers, src/mistakes.lua risk). Section Général
-- décochée : niveaux d'AC, rien à la main. Deux voitures du même nom partagent la même ligne.
local U=require('src/util')
local C=require('src/config')
local K=C.K
local M={}
local fields={{'lv','levelPct'},{'ag','aggressionPct'},{'ca','caution'}}
local bounds={}
for _,s in ipairs(C.schema) do for _,f in ipairs(fields) do if s.key==f[2] then bounds[f[1]]={s.min,s.max} end end end
-- 2.1.0 (demande du pilote du 15 décembre) : grip propre à l'IA, en % (100 = adhérence normale des IA d'AC) ; facultatif
-- dans le texte gardé (4e valeur, écrite seulement quand elle n'est pas 100 : un texte sans grip reste lisible partout).
bounds.gr={K.driverGripMin,K.driverGripMax}
M.bounds=bounds
-- Nom de pilote : clé de la ligne (blancs de tête et de queue retirés, longueur bornée) ; vide : pas de réglage à la main.
-- Relecture 2.1.0 (B, clignotement signalé par le pilote le 9 décembre) : le nom affiché d'une IA dont le nom porte le
-- suffixe de Content Manager est réécrit par l'app chaque seconde avec le niveau qu'elle applique (src/engine.lua names :
-- « Armin Hahn (97%, 55%) ») ; une clé tirée de ce nom changeait donc avec le réglage lui-même (ligne MAIN, puis AUTO,
-- puis MAIN…). Clé = nom de base (M.nameOf : a.baseName, src/snapshot.lua stripName) ; suffixe « (x%, y%) » retiré
-- aussi ici (entrées déjà gardées, noms venus d'ailleurs).
function M.key(name)
 if type(name)~='string' then return nil end
 name=name:gsub('%s*%(%d+%%,%s*%d+%%%)%s*$','')
 name=name:match('^%s*(.-)%s*$')
 if name=='' or #name>K.driverNameMax then return nil end
 return name
end
function M.nameOf(a) return a.baseName or a.name end
local function clean(entry)
 if type(entry)~='table' then return nil end
 local out={}
 for _,f in ipairs(fields) do
  local b=bounds[f[1]]; local v=tonumber(entry[f[1]])
  if not U.finite(v) then return nil end
  out[f[1]]=U.clamp(v,b[1],b[2])
 end
 local gr=entry.gr==nil and 100 or tonumber(entry.gr)
 if not U.finite(gr) then return nil end
 out.gr=U.clamp(gr,bounds.gr[1],bounds.gr[2])
 return out
end
-- Texte gardé : « nom=niveau,agressivité,prudence » séparés par « ; » ; %, ;, = et , du nom écrits en %XX.
-- Relecture 2.1.0 (D) : tout caractère hors lettres, chiffres, espace, - . _ ( ) et octets UTF-8 écrit en %XX (apostrophe,
-- guillemets, crochets… : jamais tels quels dans le fichier de CSP).
local function escape(name) return (name:gsub('[^%w %-%._%(%)\128-\255]',function(c) return string.format('%%%02X',c:byte()) end)) end
local function unescape(text) return (text:gsub('%%(%x%x)',function(h) return string.char(tonumber(h,16)) end)) end
function M.encode(map)
 local names={}
 for name in pairs(map) do names[#names+1]=name end
 table.sort(names)
 local parts={}
 for _,name in ipairs(names) do
  local e=map[name]
  if #parts>=K.driverMax then break end
  parts[#parts+1]=(e.gr or 100)~=100 and string.format('%s=%g,%g,%g,%g',escape(name),e.lv,e.ag,e.ca,e.gr) or string.format('%s=%g,%g,%g',escape(name),e.lv,e.ag,e.ca)
 end
 return table.concat(parts,';')
end
-- Lecture tolérante : une entrée illisible est ignorée et comptée (erreurs du stockage), jamais une erreur de l'app.
function M.decode(text)
 local map,count,errors={},0,0
 if type(text)~='string' or text=='' then return map,0 end
 for item in text:gmatch('[^;]+') do
  local name,lv,ag,ca=item:match('^([^=]*)=([^,]*),([^,]*),([^,]*)$')
  local gr
  if not name then name,lv,ag,ca,gr=item:match('^([^=]*)=([^,]*),([^,]*),([^,]*),([^,]*)$') end
  local key=name and M.key(unescape(name))
  local entry=key and clean({lv=lv,ag=ag,ca=ca,gr=gr})
  -- Deux anciennes entrées du même pilote (suffixe de Content Manager retiré) : la première gardée, sans erreur.
  if entry and not map[key] and count<K.driverMax then map[key]=entry; count=count+1 elseif not entry then errors=errors+1 end
 end
 return map,errors,count
end
-- count : pilotes réglés à la main (table vide : aucune recherche à chaque image) ; stamp : change à chaque modification.
function M.new(text)
 local map,errors,count=M.decode(text)
 return {map=map,errors=errors,dirty=false,stamp=0,count=count or 0}
end
-- Réglage à la main de cette voiture, ou nil (automatique, section Général décochée, joueur, nom vide).
function M.find(d,a,p)
 if not d or (d.count or 0)==0 or not p or not p.section_general or not a or a.player then return nil end
 local key=M.key(M.nameOf(a))
 return key and d.map[key] or nil
end
-- Ligne passée à la main : valeurs de départ = réglage du profil (rien ne bouge tant qu'on ne les change pas).
function M.manual(d,name,p)
 local key=M.key(name); if not d or not key then return nil end
 if not d.map[key] then
  if d.count>=K.driverMax then return nil end
  d.map[key]=clean({lv=p.levelPct,ag=p.aggressionPct,ca=p.caution,gr=100}); d.count=d.count+1; d.dirty=true; d.stamp=d.stamp+1
 end
 return d.map[key]
end
function M.auto(d,name)
 local key=M.key(name)
 if d and key and d.map[key] then d.map[key]=nil; d.count=math.max(0,d.count-1); d.dirty=true; d.stamp=d.stamp+1; return true end
 return false
end
function M.set(d,name,field,value)
 local key=M.key(name); local e=d and key and d.map[key]; local b=bounds[field]
 if not e or not b or not U.finite(value) then return false end
 value=U.clamp(value,b[1],b[2])
 if e[field]==value then return false end
 e[field]=value; d.dirty=true; d.stamp=d.stamp+1
 return true
end
-- Bouton « Reprendre les niveaux de Content Manager » : chaque IA de la session passe à la main avec son niveau de
-- Content Manager ; agressivité et prudence : celles du profil, ou déjà réglées à la main. Rendu : nombre d'IA reprises.
-- Relecture 2.1.0 (C) : AC ramène à 100 % le niveau qu'il applique ; levels (facultatif, src/applier.lua
-- raceLevels) : niveaux de race.ini par index de voiture (AI_LEVEL / 100, au-delà de 100 % compris), sinon a.baseLevel.
function M.fromContentManager(d,frame,p,levels)
 local n=0
 if not d or not frame then return 0 end
 for i=1,frame.count do
  local a=frame.cars[i]
  -- 2.0.9 (relecture) : IA de cette machine seulement (jamais un pilote en ligne).
  local base=a and a.control and not a.player and not a.safetyCar and (levels and levels[a.index] or a.baseLevel or a.aiLevel)
  if U.finite(base) and M.key(M.nameOf(a)) then
   local e=M.manual(d,M.nameOf(a),p)
   if e then local before=e.lv; e.lv=U.clamp(base*100/C.levelFactor(p),bounds.lv[1],bounds.lv[2]); if e.lv~=before then d.dirty=true; d.stamp=d.stamp+1 end; n=n+1 end
  end
 end
 return n
end
return M
