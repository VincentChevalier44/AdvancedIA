-- 2.0.6 (passe 30, décision du pilote du 30 novembre) : AI Line Studio, app de la suite qui écrit des zones dans le
-- fichier des zones du circuit (Documents\Assetto Corsa\AdvancedIA\tracks\<clé>.ini, format de src/trackfile.lua et
-- src/zones.lua) : zones source=user de genre attack, caution ou brake, note commençant par K.ailsTag (« [AILS] »).
-- À chaque enregistrement elle publie la clé ac.store K.ailsReloadKey = « v=1;what=zones;key=<clé>;serial=<n> » et le
-- message « v=1;type=reload;from=AILineStudio;target=AdvancedIA;what=zones;key=<clé>;serial=<n> » sur le canal
-- K.ailsChannel ; au lancement, puis toutes les 10 s tant qu'aucune app n'a répondu : « v=1;type=hello;from=AILineStudio;… ».
-- Module pur (texte et listes seulement) ; les lectures, les écritures et le canal sont dans AdvancedIA.lua et
-- src/applier.lua. AdvancedIA ne dépend jamais d'AI Line Studio : sans elle (ou K.ailsSupport=false), rien n'est lu,
-- écrit ni noté de plus.
local C=require('src/config')
local K=C.K
local Zones=require('src/zones')
local M={}

-- État : wait / ackWait (s, horloge comptée en dt : jamais l'heure du moteur, recalée à 24 h), hellos (bonjours reçus pas
-- encore suivis de leur réponse), acked (réponses envoyées), store / event (dernière demande lue dans la clé, reçue sur
-- le canal : {key=…, serial=…}), key / applied (clé des zones chargées et dernière série appliquée), wrote (fichier
-- des zones écrit dans cette image : relecture remise à l'image suivante).
-- linesLogged / linesWait : état des lignes d'AI Line Studio déjà noté ('off' : aucune ligne active), attente avant la
-- ligne suivante (s).
function M.new() return {wait=0,ackWait=0,hellos=0,acked=0,store=nil,event=nil,key=nil,applied=nil,wrote=false,linesLogged='off',linesWait=0} end

-- Champs « k=v » d'un texte de la suite (v=1 en tête), ou nil : texte borné, jamais exécuté.
local function fields(text)
 if type(text)~='string' or #text>K.ailsTextMax or text:sub(1,4)~='v=1;' then return nil end
 local t={}
 for key,value in text:gmatch('([%w_]+)=([^;]*)') do t[key]=value end
 return t
end
-- Demande de rechargement des zones lue (clé ou message) : {key=…, serial=…}, ou nil (clé de fichier et série lisibles).
local function request(t)
 if not t or t.what~='zones' or type(t.key)~='string' or not t.key:match('^[%w_%-]+$') or #t.key>K.trackKeyMax then return nil end
 if type(t.serial)~='string' or not t.serial:match('^%d+$') or #t.serial>12 then return nil end
 return {key=t.key,serial=t.serial}
end
-- Clé ac.store relue (au plus toutes les K.ailsPoll s) : dernière demande gardée ; seulement what=zones, sans cible ou
-- pour AdvancedIA (spline, pit, hints, target=suite… : ignorées sans un mot).
function M.polled(s,text)
 local t=fields(text)
 s.store=t and (t.target==nil or t.target=='AdvancedIA') and request(t) or nil
end
-- Message du canal : bonjour (une réponse à envoyer) ou demande de rechargement des zones adressée à AdvancedIA (autre
-- genre ou autre cible : ignoré sans un mot).
function M.message(s,text)
 local t=fields(text)
 if not t or t.from~='AILineStudio' then return end
 if t.type=='hello' then s.hellos=math.min(K.ailsHelloQueue,s.hellos+1)
 elseif t.type=='reload' and t.target=='AdvancedIA' then local r=request(t); if r then s.event=r end end
end
-- Réponse à un bonjour.
function M.ackText(release) return 'v=1;type=ack;from=AdvancedIA;release='..(tostring(release or ''):gsub('[;=%c]','_')) end
-- Zones du circuit chargées (clé key) : la demande déjà publiée pour ce circuit (clé ac.store lue à cet instant) est
-- comptée comme appliquée : le fichier vient d'être lu.
function M.loaded(s,key,text)
 local r=request(fields(text))
 s.key=key; s.applied=r and r.key==key and r.serial or nil; s.store=nil; s.event=nil; s.linesLogged='off'
end
-- Série à appliquer pour le circuit chargé (clé key), ou nil : demande pour ce circuit, série différente de la dernière
-- appliquée.
function M.pending(s,key)
 if key=='' or key~=s.key then return nil end
 local e,r=s.event,s.store
 if e and e.key==key and e.serial~=s.applied then return e.serial end
 if r and r.key==key and r.serial~=s.applied then return r.serial end
 return nil
end
-- Série appliquée (relue ou refusée) : les demandes déjà lues sont oubliées.
function M.applied(s,serial) s.applied=serial; s.store=nil; s.event=nil end
-- Décision du pilote du 30 novembre (2.0.6 : journal seulement) : lignes qu'AI Line Studio donne aux IA, en mémoire
-- (physics.setAISpline ; spline du circuit inchangée). Clé ac.store K.ailsLinesKey = « v=1;key=<clé>;active=0|1;ai=<n>;
-- source=…;maxdev=<m>;meandev=<m>;serial=<n>[;file=…] » relue avec la clé de rechargement : pour le circuit chargé,
-- une ligne quand active, ai ou maxdev (au dixième de mètre) changent, et une quand elles sont coupées, au plus une
-- toutes les K.ailsLinesGap s (la dernière valeur l'emporte). Les distances à la ligne des IA de l'app restent
-- mesurées sur la spline du circuit ; le fichier .ai n'est jamais lu. Rend le texte de la ligne à écrire, ou nil.
local function meters(v) local n=type(v)=='string' and v:match('^%d+%.?%d*$') and tonumber(v) or nil; return n and n<=1000 and n or nil end
function M.lines(s,text,key,dt)
 s.linesWait=s.linesWait-dt
 local t=fields(text)
 if not t or key=='' or key~=s.key or t.key~=key then return nil end
 local sig,line
 if t.active=='0' then sig='off'; line='AI Line Studio: lignes coupees, IA sur la ligne du circuit'
 elseif t.active=='1' then
  local ai=type(t.ai)=='string' and #t.ai<=4 and t.ai:match('^%d+$') and tonumber(t.ai) or nil
  local maxdev,meandev=meters(t.maxdev),meters(t.meandev)
  if not ai or not maxdev or not meandev then return nil end
  sig=string.format('%d:%.1f',ai,maxdev)
  line=string.format('AI Line Studio: lignes actives pour %d IA, ecart max %.1f m, moyen %.1f m : distances a la ligne des IA mesurees sur la ligne du circuit',ai,maxdev,meandev)
 else return nil end
 if sig==s.linesLogged or s.linesWait>0 then return nil end
 s.linesLogged=sig; s.linesWait=K.ailsLinesGap
 return line
end

-- Zone écrite par AI Line Studio (zone du pilote dont la note commence par K.ailsTag).
function M.tagged(z) return z.source=='user' and type(z.note)=='string' and z.note:sub(1,#K.ailsTag)==K.ailsTag end
local function same(a,b) return a.kind==b.kind and a.from==b.from and a.to==b.to and (a.note or '')==(b.note or '') end
local function within(list,z) for i=1,#list do local q=list[i]; if q.source=='user' and same(q,z) then return true end end return false end

-- Relecture : liste des zones du fichier relu (decoded, Zones.decode) appliquée comme au chargement (Zones.merge), avec
-- les zones du fichier d'origine de l'app, les zones apprises et la série en mémoire ; les zones du pilote marquées et
-- pas encore enregistrées (absentes du fichier, sans la marque d'AI Line Studio) gardées. Rend la liste, le nombre de
-- zones d'AI Line Studio et le nombre de zones marquées gardées.
function M.reloaded(current,decoded)
 local fileZones,user={},{}
 for i=1,#current do local z=current[i]; if z.source~='user' and z.source~='learnt' then fileZones[#fileZones+1]=z end end
 local tagged=0
 for i=1,#decoded.user do local z=decoded.user[i]; user[#user+1]=z; if M.tagged(z) then tagged=tagged+1 end end
 local kept=0
 for i=1,#current do
  local z=current[i]
  if z.source=='user' and not M.tagged(z) and not within(decoded.user,z) and #user<K.maxZones then user[#user+1]=z; kept=kept+1 end
 end
 local zones=Zones.merge(fileZones,{user=user,learnt=current.learnt or {},serial=current.serial~=nil and current.serial or decoded.serial})
 zones.dirty=current.dirty; zones.bumped=current.bumped; zones.cautionPause=current.cautionPause
 return zones,tagged,kept
end

-- Enregistrement, fichier relu valide (fileUser : decoded.user ; décision du pilote du 30 novembre) : il fait foi pour
-- les zones d'AI Line Studio : celles qu'il porte sont écrites, celles de la mémoire qu'il ne porte plus (effacées ou
-- déplacées par elle) ne le sont pas. Elles passent après les zones de l'app (zones du pilote et zones apprises écrites
-- par Zones.encode) ; les limites du fichier (K.maxZones zones du pilote, K.attackMax zones d'attaque, K.zoneBrakeMax
-- points de freinage, comptés comme Zones.decode) ne sont jamais dépassées. Rend la liste à écrire (la mémoire
-- elle-même si ni le fichier ni la mémoire n'ont de zone d'AI Line Studio) et le nombre de ses zones laissées de côté.
-- Fichier absent ou refusé : la mémoire est écrite telle quelle (AdvancedIA.lua, ails.saveList).
function M.keep(zones,fileUser)
 local add,mine={},false
 for i=1,#fileUser do local z=fileUser[i]; if M.tagged(z) then add[#add+1]=z end end
 for i=1,#zones do if M.tagged(zones[i]) then mine=true; break end end
 if #add==0 and not mine then return zones,0 end
 local users,attack,brake=0,0,0
 local function count(z) if z.kind=='attack' then attack=attack+1 elseif z.kind=='brake' then brake=brake+1 end end
 local list={learnt=zones.learnt}
 for i=1,#zones do
  local z=zones[i]
  if not M.tagged(z) then list[#list+1]=z; if z.source=='user' then users=users+1; count(z) end end
 end
 for _,z in ipairs(zones.learnt or {}) do if (z.sessions or 0)>0 or z.off then count(z) end end
 local dropped=0
 for i=1,#add do
  local z=add[i]
  if users>=K.maxZones or z.kind=='attack' and attack>=K.attackMax or z.kind=='brake' and brake>=K.zoneBrakeMax then dropped=dropped+1
  else list[#list+1]=z; users=users+1; count(z) end
 end
 return list,dropped
end
return M
