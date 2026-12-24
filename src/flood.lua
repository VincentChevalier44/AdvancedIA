-- AI flood de CSP (Beta 1.26, demande du pilote) : en journée circuit, CSP fait apparaître et disparaître les IA autour
-- du joueur (à moins de 1 km par défaut), sur les circuits assez longs. Réglage de l'utilisateur dans
-- Documents/Assetto Corsa/cfg/extension/new_behaviour.ini, section [AI_FLOOD] ; valeurs par défaut de CSP dans
-- extension/config/new_behaviour.ini. Texte pur, sans accès au jeu : seules les clés gérées de la section changent, le
-- reste du fichier (sections, commentaires, fins de ligne) est conservé tel quel.
local C=require('src/config')
local K=C.K
local M={}
M.section='AI_FLOOD'
M.keys={'ENABLED','SPAWN_MIN_DISTANCE_TO_PLAYER','SPAWN_DISTANCE','SPAWN_RANGE','SPAWN_DESPAWN'}
-- Distances de CSP pour 1 km de portée (une voie, plusieurs voies), mises à l'échelle de la portée choisie.
M.spawn={SPAWN_MIN_DISTANCE_TO_PLAYER={400,200},SPAWN_DISTANCE={600,300},SPAWN_RANGE={200,100},SPAWN_DESPAWN={1000,400}}
local function trim(s) return (s:gsub('^%s+',''):gsub('%s+$','')) end
local function lines(text)
 local out={}
 local normalized=(text or ''):gsub('\r\n','\n')
 if normalized~='' and normalized:sub(-1)~='\n' then normalized=normalized..'\n' end
 for line in normalized:gmatch('([^\n]*)\n') do out[#out+1]=line end
 return out
end
local function header(line) local name=line:gsub('^\239\187\191',''):match('^%s*%[([^%]]+)%]'); return name and trim(name):upper() or nil end
local function keyOf(line) local k=line:match('^%s*([^=;%[]+)=') ; return k and trim(k):upper() or nil end
-- Valeur d'une clé (dernière occurrence dans la section), commentaire « ; » retiré ; nil si absente.
function M.get(text,section,key)
 local current,value=nil,nil
 section=section:upper(); key=key:upper()
 for _,line in ipairs(lines(text)) do
  local name=header(line)
  if name then current=name
  elseif current==section and keyOf(line)==key then value=trim((line:match('=(.*)$') or ''):gsub(';.*$','')) end
 end
 return value
end
-- Clés de values (texte, ou false pour la retirer) écrites dans la section, dans l'ordre de order (M.keys par défaut ;
-- Beta 1.40 : aussi pour les options de CSP de gui.ini) ; les autres lignes restent intactes. Section ajoutée en fin de
-- fichier si elle manque.
function M.edit(text,section,values,order)
 text=text or ''
 local eol=text:find('\r\n',1,true) and '\r\n' or '\n'
 local target=section:upper()
 local out,done={},{}
 local current,last=nil,nil
 for _,line in ipairs(lines(text)) do
  local name=header(line)
  if name then
   current=name; out[#out+1]=line
   if current==target and not last then last=#out end
  else
   local key=current==target and keyOf(line) or nil
   if key and values[key]~=nil then
    if values[key]~=false and not done[key] then out[#out+1]=key..'='..values[key]; done[key]=true end
   else out[#out+1]=line end
   if current==target and last and trim(line)~='' and #out>last then last=#out end
  end
 end
 local add={}
 for _,key in ipairs(order or M.keys) do if values[key] and not done[key] then add[#add+1]=key..'='..values[key] end end
 if #add>0 then
  if last then for k=#add,1,-1 do table.insert(out,last+1,add[k]) end
  else
   if #out>0 and trim(out[#out])~='' then out[#out+1]='' end
   out[#out+1]='['..section..']'
   for _,line in ipairs(add) do out[#out+1]=line end
  end
 end
 if #out==0 then return '' end
 return table.concat(out,eol)..eol
end

-- Preserve line endings, unrelated bytes, comments and original spelling.
-- This is used on live CSP files. M.edit remains the canonical formatter.
function M.patch(text,section,values,order)
 local eol=text:find('\r\n',1,true) and '\r\n' or '\n'
 local target,out,seen=section:upper(),{},{}
 local current,insert,at=nil,nil,1
 while at<=#text do
  local nl=text:find('\n',at,true)
  local line=text:sub(at,nl and nl-1 or #text)
  local ending=nl and '\n' or ''
  if line:sub(-1)=='\r' then line=line:sub(1,-2); ending='\r'..ending end
  at=nl and nl+1 or #text+1
  local group=header(line)
  if group then current=group end
  local key=not group and current==target and keyOf(line)
  local keep=true
  if key and values[key]~=nil then
   local value=values[key]
   keep=value~=false
   if keep then
    local prefix,rest=line:match('^(.-=%s*)(.*)$')
    local suffix=rest:match('(%s*;.*)$') or rest:match('(%s*)$')
    line=prefix..value..suffix
    seen[key]=true
   end
  end
  if keep then
   out[#out+1]=line..ending
   if current==target and trim(line)~='' then insert=#out end
  end
 end
 local additions={}
 for _,key in ipairs(order or M.keys) do
  if values[key] and not seen[key] then additions[#additions+1]=key..'='..values[key]..eol end
 end
 if #additions>0 then
  if not insert then
   local sep=(#out>0 and (out[#out]:sub(-1)=='\n' and eol or eol..eol) or '')
   out[#out+1]=sep..'['..section..']'..eol; insert=#out
  end
  if out[insert]:sub(-1)~='\n' then out[insert]=out[insert]..eol end
  table.insert(out,insert+1,table.concat(additions))
 end
 return table.concat(out)
end
-- Booléen d'une valeur d'INI (nil si absente) ; aussi pour les options de CSP de gui.ini (Beta 1.40).
function M.truthy(v) if v==nil then return nil end v=v:lower(); return not (v=='0' or v=='false' or v=='no' or v=='off') end
-- État d'AI flood : actif ou non, longueur minimale du circuit (m) ; réglage de l'utilisateur, sinon défaut de CSP.
function M.state(user,system)
 local enabled=M.truthy(M.get(user,M.section,'ENABLED'))
 if enabled==nil then enabled=M.truthy(M.get(system,M.section,'ENABLED')) end
 if enabled==nil then enabled=true end
 local length=tonumber(M.get(user,M.section,'MIN_TRACK_LENGTH') or '') or tonumber(M.get(system,M.section,'MIN_TRACK_LENGTH') or '') or K.floodMinLength
 return enabled,length
end
local function round(v) return math.floor(v/K.floodRound+0.5)*K.floodRound end
-- Valeurs voulues : désactivé (portée inchangée), ou activé avec la portée en km.
function M.values(on,range)
 local out={ENABLED=on and '1' or '0'}
 if on then
  for key,pair in pairs(M.spawn) do out[key]=string.format('%d, %d',round(pair[1]*range),round(pair[2]*range)) end
 end
 return out
end

local function encode(values)
 local parts={'v1'}
 for _,key in ipairs(M.keys) do
  local v=values[key]
  if v and v:find('[%c|]') then return nil end
  parts[#parts+1]=v and key..'='..v or key
 end
 local result=table.concat(parts,'|')
 if #result<=K.floodBackupBytes then return result end
end
-- Sauvegarde des clés gérées telles qu'avant la première écriture de l'app (clé absente : nom seul).
function M.backup(text)
 local parts={'v1'}
 for _,key in ipairs(M.keys) do
  local v=M.get(text,M.section,key)
  parts[#parts+1]=v and key..'='..v:gsub('|','') or key
 end
 return table.concat(parts,'|')
end
function M.restore(backup)
 local out={}
 for part in (backup or ''):gmatch('[^|]+') do
  local key,value=part:match('^([%u_]+)=(.*)$')
  if key then out[key]=value elseif part:match('^[%u_]+$') and part~='v1' then out[part]=false end
 end
 return out
end

-- Build a reversible update from the latest file. Restore a key only if
-- it still has the last value written by this app.
function M.prepare(text,g,requested)
 local restoring=requested==nil
 local before=M.restore(g.floodBackup)
 local previous=M.restore(g.floodWritten)
 local mask,clean,foreign={},{},false
 for _,key in ipairs(M.keys) do
  local current=M.get(text,M.section,key) or false
  if g.floodBackup~='' and before[key]==nil then return nil end
  local changed=previous[key]~=nil and current~=previous[key]
  if g.floodBackup=='' or changed then clean[key]=current else clean[key]=before[key] end
  -- 2.2.0 (relecture du 21 déc., soir) : clé changée hors de l'app (Content Manager, préréglage de CSP, plantage entre la
  -- sauvegarde et l'écriture) : gardée comme valeur d'origine, et le réglage de l'app s'applique comme en 2.1.0. Avant,
  -- l'app ne gérait plus jamais l'AI flood, sans le dire. À la restitution, la valeur changée reste telle quelle.
  if restoring then if not changed then mask[key]=before[key] end
  elseif requested[key]~=nil then mask[key]=requested[key] end
  if changed then foreign=true end
 end
 local out=M.patch(text,M.section,mask)
 if restoring then return out,'','' end
 local last={}
 for _,key in ipairs(M.keys) do last[key]=M.get(out,M.section,key) or false end
 local backup,written=encode(clean),encode(last)
 if not backup or not written then return nil end
 return out,backup,written,foreign
end
-- Décision pour une journée circuit : 'restore' (départ laissé au jeu : réglage d'origine rendu), 'off' (assez d'IA
-- pour les répartir sur tout le circuit), 'on' (sous le seuil : AI flood avec la portée choisie).
-- Beta 1.52 : réglage absent : valeur du schéma (profil Course : départ laissé au jeu), au lieu de valeurs répétées ici.
local fallback=C.defaults('C')
function M.decide(p,count)
 if (p.spawnMode or fallback.spawnMode)=='native' then return 'restore' end
 return count>=(p.spawnMinCars or fallback.spawnMinCars) and 'off' or 'on'
end
return M
