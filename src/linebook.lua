-- 2.2.0 : carnet des lignes alternatives d'un circuit : fichiers et écarts, échangés en texte entre le fil séparé et l'app.
-- Calcul pur (aucune fonction de CSP).
local M={}
local xor=require('bit').bxor
-- Empreinte de 16 chiffres hexadécimaux (deux FNV-1a de 32 bits).
function M.hash(s)
 local function run(h) for i=1,#s do h=xor(h,s:byte(i)); h=(h*403+(h%256)*16777216)%4294967296 end return h end
 return string.format('%08x%08x',run(2166136261)%4294967296,run(84696351)%4294967296)
end
-- « v1|virages|bords douteux|bins » puis, par ligne : « condition|sorte|fichier|écart max|écart moyen|place|écarts|bords gauches|bords droits » (cm).
function M.encode(r)
 local bins=#r.lines[1].table; local out={string.format('v1|%d|%d|%d',r.corners,r.doubt,bins)}
 for _,l in ipairs(r.lines) do out[#out+1]=string.format('%s|%s|%s|%.2f|%.2f|%.2f|%s|%s|%s',l.condition,l.kind,l.file,l.most,l.mean,l.edge==math.huge and 99 or l.edge,table.concat(l.table,','),table.concat(l.left,','),table.concat(l.right,',')) end
 return table.concat(out,'\n')
end
-- Carnet : {corners, doubt, bins, lines={dry={inside={file,most,mean,edge,table},…},wet={…},snow={…}}} ; nil et la raison sinon.
function M.decode(text)
 if type(text)~='string' or text=='' then return nil,'vide' end
 if text:sub(1,1)=='!' then return nil,text:sub(2,200) end
 local book,rows
 for row in text:gmatch('[^\n]+') do
  if not book then
   local c,d,b=row:match('^v1|(%d+)|(%d+)|(%d+)$'); if not c then return nil,'format inconnu' end
   book={corners=tonumber(c),doubt=tonumber(d),bins=tonumber(b),lines={}}; rows=0
  else
   local condition,kind,file,most,mean,edge,shift,left,right=row:match('^(%l+)|(%l+)|([%w_%-%. ]+%.ai)|([%d%.]+)|([%d%.]+)|([%d%.]+)|([%-%d,]+)|([%-%d,]+)|([%-%d,]+)$')
   if not condition or file:find('..',1,true) then return nil,'ligne illisible' end
   local function numbers(list) local t={}; for v in list:gmatch('%-?%d+') do t[#t+1]=tonumber(v) end return #t==book.bins and t or nil end
   local t,l,r=numbers(shift),numbers(left),numbers(right)
   if not (t and l and r) then return nil,'table incomplete' end
   book.lines[condition]=book.lines[condition] or {}
   book.lines[condition][kind]={file=file,most=tonumber(most),mean=tonumber(mean),edge=tonumber(edge),table=t,left=l,right=r}; rows=rows+1
  end
 end
 if not book or rows==0 then return nil,'aucune ligne' end
 return book
end
return M
