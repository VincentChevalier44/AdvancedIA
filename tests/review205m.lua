-- 2.0.6 n (relecture adversariale du 18 novembre, huitième tour : relecteur U) : verrou du journal de session quand
-- io.move lève une erreur, et texte du README sur l'arrêt obligatoire des jeux de règles. Chargé par tests/extended.lua.
-- Relancer après la fin de la session et sens latéral mesuré appliqué aux décalages tenus : cas de
-- tests/integration_cases.lua (LOCK_RERUN_FINISHED_KEEPS_PARKED_205, LOCK_SIGN_MEASURED_OVERRIDES_WRITTEN_205,
-- LOCK_SIGN_CONFIRMED_OVERRIDES_WRITTEN_205, LOCK_SIGN_MEASURE_START_UNSTAMPED_205).
local A=require('src/applier')
local C=require('src/config')
local K=C.K
local openFile=io.open
local tests={}

-- ---------------------------------------------------------------------------------------------------------------
-- Journal au lancement (src/applier.lua journalShift) : io.move qui lève une erreur (au lieu de rendre faux) est traité
-- comme un déplacement refusé, comme dans la 2.0.5 (pcall) : le journal est quand même ouvert, le fichier précédent
-- poursuivi, rien n'est perdu ; avant : l'erreur sortait de journalShift et aucun journal n'était ouvert pour ce
-- lancement. Au changement de fichier à la taille limite (journalNext), même résultat qu'un déplacement refusé.
do
 local function listOf(host,base) local t={}; for path,v in pairs(host.files) do if path:sub(1,#base)==base and path:match('%.log$') then t[#t+1]=path:sub(#base+1)..'='..tostring(v):sub(1,12) end end; table.sort(t); return table.concat(t,' ') end
 -- io.move qui lève (held=nil : chaque déplacement) ou rend faux pour un fichier donné.
 local function faulty(held,raise)
  local move=io.move
  io.move=function(from,to,overwrite)
   if held==nil or from==held or to==held then if raise then error('io.move: access denied') end return false end
   return move(from,to,overwrite)
  end
  return function() io.move=move end
 end
 local function launch(files,held,raise)
  local host=require('tests/host').create(true)
  local base=ac.getFolder(ac.FolderID.Logs)..'/AdvancedIA'
  for name,v in pairs(files) do host.files[base..name]=v end
  local restore=faulty(held and base..held,raise)
  local d=A.new(); d.note=function() end
  local ok,opened,written=pcall(function() local o=A.journalOpen(d); return o,o and A.journalWrite(d,'now\n') end)
  restore(); assert(ok,opened)
  return opened,written,listOf(host,base),d
 end
 tests.LOCK_JOURNAL_MOVE_RAISES_205=function()
  -- Tous les fichiers gardés présents (seul le déplacement du plus ancien est tenté, dans la boucle) ; puis le journal
  -- seul (seul le dernier déplacement, AdvancedIA.log vers .1, est tenté).
  for _,files in ipairs({{['.log']='L0',['.1.log']='L1',['.2.log']='L2'},{['.log']='L0'}}) do
   local opened,written,list=launch(files,nil,true)
   assert(opened and written,'io.move raising at launch: no session log opened ('..list..')')
   assert(list:find('=L0now',1,true),'previous log not continued: '..list)
   for name,v in pairs(files) do if name~='.log' then assert(list:find(name..'='..v,1,true),'previous log '..v..' lost: '..list) end end
  end
  -- Un seul fichier qui lève : même résultat qu'un déplacement refusé (rend faux).
  for _,held in ipairs({'.1.log','.2.log','.log'}) do
   local files={['.log']='L0',['.1.log']='L1',['.2.log']='L2'}
   local o1,w1,raised=launch(files,held,true); local o2,w2,refused=launch(files,held,false)
   assert(o1 and w1 and raised==refused,'io.move raising for '..held..' differs from a refused move: '..raised..' / '..refused)
  end
  -- Taille limite (journalNext), .1 tenu : la part du moment remise en place et arrêt à la taille limite, comme un
  -- déplacement refusé (avant : part laissée en AdvancedIA.next.log).
  local function atCap(raise)
   local host=require('tests/host').create(true)
   local base=ac.getFolder(ac.FolderID.Logs)..'/AdvancedIA'
   host.files[base..'.log']='L0'; host.files[base..'.1.log']='L1'; host.files[base..'.2.log']='L2'
   local d=A.new(); d.note=function() end
   assert(A.journalOpen(d)); assert(A.journalWrite(d,'now\n'))
   local restore=faulty(base..'.1.log',raise)
   d.journalBytes=K.journalMaxBytes; local ok,err=pcall(A.journalWrite,d,'next\n')
   restore(); assert(ok,err)
   return listOf(host,base),d.journalPath
  end
  local raised,p1=atCap(true); local refused,p2=atCap(false)
  assert(raised==refused and p1==p2,'io.move raising at the size limit differs from a refused move: '..raised..' / '..refused)
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- U constat 3 : README, tableau des jeux de règles, ligne « Mandatory stop in the race » : l'arrêt suit la distance de
-- la course pour les quatre jeux de règles (K_RULESETS_STOP_DISTANCE_205) : F1 et GT « on for races over 100 km ».
tests.K_README_RULESETS_STOP_205=function()
 local root=package.path:match('^([^;]+)/%?%.lua'); local file=assert(openFile(root..'/README.md','rb')); local text=file:read('*a'); file:close()
 local row=text:match('\n(| Mandatory stop in the race |[^\n]*)')
 assert(row,'README: no « Mandatory stop in the race » row')
 local cells={}; for cell in row:gmatch('|([^|]*)') do cells[#cells+1]=cell:match('^%s*(.-)%s*$') end
 -- Colonnes : intitulé, base, F1 2025, F1 2026, GT, Endurance.
 local bad={}
 local function want(ok,what) if not ok then bad[#bad+1]=what end end
 want(cells[2] and cells[2]:find('^follows the race distance %(see below%)'),'base: '..tostring(cells[2]))
 -- 2.2.0 (règles F1 de la FIA, B6.3.8, décision du pilote du 21 déc. 2026 « Adapter les tests ») : en F1, deux gommes
 -- sèches sur toute course sèche, quelle que soit la distance ; base et GT gardent la distance ; WEC : aucun arrêt imposé (décision du pilote du
 -- 21 déc. au soir, règles alignées sur les textes officiels).
 want(cells[3] and cells[3]:find('^in every dry race, whatever the distance %(FIA Sporting Regulations%)'),'F1 2025: '..tostring(cells[3]))
 want(cells[4]=='same','F1 2026: '..tostring(cells[4]))
 want(cells[5] and cells[5]:find('^on for races over 100 km %(see below%)'),'GT: '..tostring(cells[5]))
 want(cells[6] and cells[6]:find('^none imposed'),'Endurance: '..tostring(cells[6]))
 assert(#bad==0,'README rule-set row says the mandatory stop does not follow the race distance: '..table.concat(bad,' ; '))
end

return tests
