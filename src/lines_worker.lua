-- 2.2.0 : calcul des lignes d'IA alternatives dans un fil séparé de CSP (ac.startBackgroundWorker) : aucun coût par image.
-- worker.input : {source=fichier d'origine, folder=dossier de l'app, name=circuit et tracé, conditions={…}, bins=nombre, most=taille maximale du fichier d'origine}.
-- Refait à chaque ouverture d'un circuit (quelques centièmes de seconde) : jamais de fichier périmé. Résultat : texte de
-- src/linebook.lua, ou « ! » suivi de la raison.
local Lines=require('src/lines')
local Book=require('src/linebook')
local q=worker.input
local function run()
 local data=io.load(q.source); if type(data)~='string' then return '!ligne d origine illisible' end
 if #data>q.most then return '!circuit trop grand' end -- huit fichiers de cette taille sur le disque
 io.createDir(q.folder); local kept={}
 local r,why=Lines.build(data,q.conditions,q.bins,function() worker.sleep(0) end,function(l)
  -- Nom tiré du contenu : CSP garde en mémoire une ligne déjà chargée sous un nom.
  l.file=q.name..'__'..l.condition..'_'..l.kind..'_'..Book.hash(l.bytes)..'.ai'; kept[l.file]=true
  local path=q.folder..'/'..l.file
  -- Fichier entier ou rien (disque plein, coupure) : écrit à part puis déplacé, et sa taille relue ; un fichier tronqué est refait.
  local size=#l.bytes; local whole=io.fileExists(path) and (type(io.fileSize)~='function' or io.fileSize(path)==size)
  if not whole and (io.save(path,l.bytes,true)==false or type(io.fileSize)=='function' and io.fileSize(path)~=size) then return false end
  l.bytes=nil; return true
 end)
 if not r then return '!'..tostring(why) end
 -- Anciens fichiers : du même circuit, ou plus vieux que keep secondes.
 local old={}
 io.scanDir(q.folder,'*.ai',function(name,attr)
  if not kept[name] and (name:sub(1,#q.name+2)==q.name..'__' or attr and tonumber(attr.lastWriteTime) and q.now-tonumber(attr.lastWriteTime)>q.keep) then old[#old+1]=name end
 end)
 for _,name in ipairs(old) do io.deleteFile(q.folder..'/'..name) end
 return Book.encode(r)
end
local ok,text=pcall(run)
worker.result=ok and text or '!'..tostring(text):sub(1,200)
