-- 2.2.0 : choix de la ligne de chaque IA et conversion du décalage écrit (src/lineuse.lua, src/linebook.lua).
local Lines=require('src/lines')
local Book=require('src/linebook')
local Use=require('src/lineuse')
local C=require('src/config')
local K=C.K
local tests={}
local BINS,LENGTH=1000,4000
-- Carnet d'essai : virage à droite de 1000 à 1200 m (intérieure à droite), virage à gauche de 2500 à 2700 m ; écarts en cm.
local function book()
 local r={corners=2,doubt=0,lines={}}
 local function shape(m,sign) local function bump(from,to) if m<from-120 or m>to+80 then return 0 end; if m<from then return 1-(from-m)/120 elseif m>to then return 1-(m-to)/80 end return 1 end; return (bump(1000,1200)-bump(2500,2700))*sign end
 for _,c in ipairs({'dry','wet','snow'}) do for _,k in ipairs({'ideal','inside','outside'}) do if c~='dry' or k~='ideal' then
  local t,l,q={},{},{}
  for b=1,BINS do
   local m=(b-0.5)*LENGTH/BINS; local base=c=='dry' and 0 or shape(m,-1)*130; local v=base+(k=='inside' and shape(m,1)*220 or k=='outside' and shape(m,-1)*240 or 0)
   t[b]=math.floor(v+0.5); l[b]=500+t[b]; q[b]=600-t[b]
  end
  r.lines[#r.lines+1]={condition=c,kind=k,file='t__l__'..c..'_'..k..'_0123456789abcdef.ai',most=2.4,mean=0.4,edge=1.5,table=t,left=l,right=q}
 end end end
 return Book.encode(r)
end
local function scene()
 local u=Use.new(); assert(Use.load(u,book(),'F:/lines')); u.enabled=true
 local calls={line={},offset={}}; local Caps={}
 function Caps.call(_,name,_,value) calls[name][#calls[name]+1]=value==nil and 'original' or value; return calls.refuse~=name end
 function Caps.restoreCall(_,name,_,value) calls[name][#calls[name]+1]=value==nil and 'original' or value; return calls.refuse~=name end
 local a={caps={line={available=true}}}; local s={offset=0}
 local car={valid=true,control=true,player=false,pit=false,offtrack=false,finished=false,splineValid=true,spline=0,index=3,kmh=150,leftWidth=5,rightWidth=6,leftScale=1,rightScale=1}
 local frame={length=LENGTH,replay=false,online=false}
 local function at(m,offset,now,cmd) car.spline=m/LENGTH; cmd=cmd or {}; cmd.active=cmd.active~=false; local sent,lined,place=Use.convert(u,a,s,car,cmd,offset,frame,now,Caps); s.askedOffset=place; s.offset=place; return sent,lined end
 -- Position réelle par rapport à la ligne du circuit (m, + à droite), depuis la ligne en cours et le décalage écrit.
 local function real(sent) if not s.line then return Use.metres(car,sent) end; local l=u.book.lines[u.condition][s.lineKind]; local side=sent>0 and Lines.at(l.right,car.spline) or Lines.at(l.left,car.spline); return Lines.at(l.table,car.spline)+sent*side end
 return {u=u,a=a,s=s,car=car,frame=frame,calls=calls,Caps=Caps,at=at,real=real}
end
tests.LOCK_LINES_SAME_PLACE_220M=function()
 -- La position demandée est tenue, quelle que soit la ligne : aucun à-coup au changement ni sur tout le virage.
 local t=scene(); local offset=2.2/6; local worst=0
 for m=860,1290,2 do local sent,lined=t.at(m,offset,(m-860)/40); worst=math.max(worst,math.abs(t.real(sent)-2.2)); assert(sent>=-1 and sent<=1 and (lined==(t.s.line~=nil)),'written value in range') end
 assert(worst<0.03,'asked place kept: '..worst); assert(t.u.changes==1 and t.u.taken.inside==1,'use counted'); assert(t.s.lineKind=='inside' and #t.calls.line==1,'attack on the right of a right-hander: inside line, one change ('..#t.calls.line..')')
 -- Même demande avant un virage à gauche : la droite est l'extérieur.
 t=scene(); for m=2360,2600,2 do t.at(m,offset,(m-2360)/40) end; assert(t.s.lineKind=='outside','right of a left-hander: outside line')
 -- Aucune demande : ligne du circuit, aucun appel.
 t=scene(); for m=0,LENGTH-1,5 do local sent=t.at(m,0,m/40); assert(sent==0,'nothing asked: nothing written') end; assert(#t.calls.line==0 and t.s.line==nil,'nothing asked: no line')
 -- Demande en ligne droite : décalage seul.
 t=scene(); for m=1500,2100,5 do t.at(m,offset,m/40) end; assert(#t.calls.line==0,'on a straight: offset only')
end
tests.LOCK_LINES_GIVEN_BACK_220M=function()
 local offset=2.2/6
 local cases={pit=function(t) t.car.pit=true end,offtrack=function(t) t.car.offtrack=true end,['pit call']=function(_,cmd) cmd.rulePit=true end,['AC pit request']=function(t) t.car.requestingPit=true end,neutral=function(_,cmd) cmd.linesOff=true end,
  finished=function(t) t.car.finished=true end,['switched off']=function(t) t.u.enabled=false end,replay=function(t) t.frame.replay=true end,grid=function(_,cmd) cmd.gridStrict=true end,inactive=function(_,cmd) cmd.active=false end}
 for name,change in pairs(cases) do
  local t=scene(); for m=860,1100,2 do t.at(m,offset,(m-860)/40) end; assert(t.s.line,'scene: on a line'); local n,k=#t.calls.line,#t.calls.offset; local cmd={}; change(t,cmd)
  local sent,lined=t.at(1102,offset,7,cmd); assert(t.s.line==nil and t.calls.line[n+1]=='original' and not lined and sent==offset,name..': circuit line given back')
  assert(#t.calls.offset==k+1 and t.calls.offset[k+1]==offset,name..': asked offset written again for the circuit line, no jump')
 end
 -- Refus de CSP : rien n'est cru, nouvelle demande plus tard.
 local t=scene(); t.calls.refuse='line'; for m=860,1000,2 do local sent,lined=t.at(m,offset,(m-860)/40); assert(sent==offset and not lined,'refused: plain offset') end; assert(t.s.line==nil and #t.calls.line<=3 and t.u.failures>=1,'refused: retried at most every K.lineDwell s')
end
tests.LOCK_LINES_CALM_220M=function()
 local offset=2.2/6
 -- Évitement d'urgence : jamais de changement de ligne.
 local t=scene(); for m=860,1200,2 do t.at(m,offset,(m-860)/40,{lineHold=true}) end; assert(#t.calls.line==0,'emergency: line kept')
 -- Demande qui hésite d'un côté à l'autre : au plus un changement par K.lineDwell s.
 t=scene(); for k=0,240 do t.at(960+k*0.5,k%2==0 and offset or -2.2/5,k/60) end; assert(#t.calls.line<=math.ceil(4/K.lineDwell)+1,'no flicker: '..#t.calls.line)
 -- Trop lente : décalage seul.
 t=scene(); t.car.kmh=30; for m=860,1200,2 do t.at(m,offset,(m-860)/8) end; assert(#t.calls.line==0,'too slow: offset only')
 -- Premier usage d'un fichier (chargé en arrière-plan) : seulement là où les deux lignes se touchent.
 t=scene(); t.at(1100,offset,1); assert(#t.calls.line==0,'first use: never in the middle of the corner'); t.at(884,offset,2); assert(#t.calls.line==1,'first use where the lines meet')
end
tests.LOCK_LINES_CONDITIONS_220M=function()
 -- Pluie : sans demande, l'IA suit la ligne de pluie ; une attaque part de cette ligne.
 local t=scene(); local u=t.u; local f=t.frame
 assert(not Use.track(u,f,true,0) and u.condition=='dry','not at once'); assert(not Use.track(u,f,true,K.lineCondition-1),'still confirming'); assert(Use.track(u,f,true,K.lineCondition) and u.condition=='wet','rain confirmed')
 local n=0; for m=700,1300,2 do local sent=t.at(m,0,100+(m-700)/40); if t.s.line then n=n+1; assert(math.abs(sent)<0.01,'on the wet line: no offset left '..sent) end end
 assert(t.s.lineKind=='ideal' and n>200 and #t.calls.line==1,'wet ideal line taken once'); assert(math.abs(t.real(0)-Use.base(u,t.car.spline))<0.01,'its own line')
 t=scene(); t.u.condition='wet'; t.u.wantCondition='wet'; for m=700,1150,2 do local sent=t.at(m,2.2/6,(m-700)/40); if m>1000 then assert(math.abs(t.real(sent)-(2.2+Use.base(t.u,t.car.spline)))<0.03,'attack counted from the wet line') end end; assert(t.s.lineKind=='inside','inside line of the rain set')
 -- Neige et grésil annoncés par le jeu, retour au sec.
 t=scene(); t.frame.weatherType=10; Use.track(t.u,t.frame,true,0); Use.track(t.u,t.frame,true,30); assert(t.u.condition=='snow','snow'); t.frame.weatherType=15; Use.track(t.u,t.frame,false,40); Use.track(t.u,t.frame,false,70); assert(t.u.condition=='dry','dry again')
 assert(Use.wants(t.u,t.frame,t.car,{active=true})==false,'dry: no car taken over for its line'); t.u.condition='snow'; assert(Use.wants(t.u,t.frame,t.car,{active=true})==true,'snow: every AI gets its line')
end
tests.LOCK_LINES_BOOK_220M=function()
 local text=book(); local b=assert(Book.decode(text)); assert(b.bins==BINS and b.corners==2 and b.lines.dry.inside.file:find('dry_inside',1,true) and b.lines.wet.ideal and not b.lines.dry.ideal,'read back')
 for name,bad in pairs({empty='',reason='!fichier abime',version='v2|1|1|5',short=text:sub(1,3000),path=text:gsub('t__l__dry_inside','../../x',1)}) do local r,why=Book.decode(bad); assert(r==nil and type(why)=='string',name..' refused') end
 assert(Book.hash('a')~=Book.hash('b') and #Book.hash(('x'):rep(5000))==16 and Book.hash('abc')==Book.hash('abc'),'content name')
 local u=Use.new(); Use.load(u,'!raison','x'); assert(u.book==nil and u.state=='none' and u.why=='raison','reason kept'); Use.clear(u); assert(u.state=='off','new track')
end
-- Demande du pilote du 22 décembre : deux voitures dans un virage, chacune sa ligne, sans se gêner.
tests.LOCK_LINES_SIDE_BY_SIDE_220M=function()
 for _,WORLD in ipairs({1,-1}) do -- les deux sens latéraux (celui d'AC est -1)
 local function car(m,lat,o) o=o or {}; return {valid=true,control=not o.player,player=o.player==true,pit=o.pit==true,splineValid=true,spline=m/LENGTH,x=lat*WORLD,z=m,lx=0,lz=1,leftWidth=5,rightWidth=6} end -- 2.2.0 : positions réelles des voitures (relecture de la nuit du 23 déc.)
 local function sides(list,now,u) u=u or Use.new(); local f={length=LENGTH,count=#list,cars=list}; local c={}; for k=1,#list do c[k]={} end; Use.sides(u,f,c,now or 0,WORLD); return c,u end
 local c=sides({car(1000,-1.5),car(1003,1.5)}); assert(c[1].lineSide==-1 and c[2].lineSide==1,'left car left, right car right')
 c=sides({car(1000,-1.5),car(1012,1.5)}); assert(c[1].lineSide==nil,'not overlapping'); c=sides({car(1000,0.2),car(1003,-0.3)}); assert(c[1].lineSide==nil,'one behind the other: no side')
 c=sides({car(1000,-3),car(1001,0),car(1002,3)}); assert(c[1].lineSide==-1 and c[2].lineSide==nil and c[3].lineSide==1,'three wide: the middle car keeps its line')
 c=sides({car(1000,-1.5,{player=true}),car(1003,1.5)}); assert(c[1].lineSide==nil and c[2].lineSide==1,'beside the player: the AI leaves room'); c=sides({car(2,-1.5),car(LENGTH-2,1.5)}); assert(c[2].lineSide==1,'across the line')
 local u; c,u=sides({car(1000,-1.5),car(1003,1.5)},10); c=sides({car(1000,-1.5),car(1030,1.5)},10+K.altSideHold*0.5,u); assert(c[1].lineSide==-1,'side kept for a moment'); c=sides({car(1000,-1.5),car(1030,1.5)},12+K.altSideHold,u); assert(c[1].lineSide==nil,'then forgotten')
 c=(function() local u=Use.new(); local f={length=LENGTH,count=2,cars={car(1000,-1.5),car(1003,1.5)}}; local x={{},{}}; Use.sides(u,f,x,0,0); return x end)(); assert(c[1].lineSide==nil and c[2].lineSide==nil,'lateral direction not measured yet: no side')
 end
 -- Virage à droite : celle de droite prend l'intérieur, celle de gauche l'extérieur ; écart d'une voiture au moins à la corde.
 local place={}
 for _,side in ipairs({1,-1}) do
  local t=scene(); local sent; for m=860,1100,2 do sent=t.at(m,0,(m-860)/40,{lineSide=side}) end
  assert(t.s.lineKind==(side>0 and 'inside' or 'outside'),'its own line: '..tostring(t.s.lineKind)); place[side]=t.real(sent)
  assert(math.abs(t.s.askedOffset and Use.metres(t.car,t.s.askedOffset)-place[side] or 0)<0.03,'real place kept in memory')
 end
 assert(place[1]-place[-1]>=2.2,'room for both cars at the apex: '..(place[1]-place[-1]))
 -- Demande déjà plus écartée que la ligne : gardée ; en ligne droite : rien.
 local t=scene(); local sent; for m=860,1100,2 do sent=t.at(m,3.5/6,(m-860)/40,{lineSide=1}) end; assert(math.abs(t.real(sent)-3.5)<0.03,'wider request kept'); t=scene(); for m=1500,2100,5 do t.at(m,0,m/40,{lineSide=1}) end; assert(#t.calls.line==0,'on a straight: nothing')
end
-- Fin du côte à côte en plein virage, ou neutralisation : retour progressif, jamais un écart d'un coup.
tests.LOCK_LINES_NO_JUMP_220M=function()
 for name,last in pairs({['neighbour gone']={},neutral={linesOff=true}}) do
  local t=scene(); local before,sent; for m=860,1100,1 do sent=t.at(m,0,(m-860)/40,{lineSide=-1}) end; before=t.real(sent); assert(before<-1.5,'scene: on the outside line '..before)
  local worst=0; for k=1,120 do local cmd={}; for key,value in pairs(last) do cmd[key]=value end; sent=t.at(1100+k*40/60,0,6+k/60,cmd); local place=t.real(sent); worst=math.max(worst,math.abs(place-before)); before=place end
  assert(worst<=K.altRate/60+0.06,name..': largest sideways step '..worst); assert(math.abs(before)<0.1,name..': back on its line '..before)
 end
end
-- App rechargée pendant qu'une autre app donne ses lignes aux IA (contrat avec elle, 22 décembre 2026) : le nettoyage du
-- démarrage ne les efface jamais ; sans elle, les lignes restées d'une instance plantée sont rendues une fois.
tests.LOCK_OTHER_APP_LINES_KEPT_220M=function()
 local Applier,Caps=require('src/applier'),require('src/caps'); local restore,load,store,sim=Caps.restoreCall,Applier.loadText,Applier.storeText,ac.getSim
 local function run(other)
  local given,cleared=0,false; Caps.restoreCall=function(_,name,_,value) if name=='line' and value==nil then given=given+1 end return true end
  Applier.loadText=function(key) return key==K.linesKey and '1' or key==K.ailsLinesKey and other or nil end; Applier.storeText=function(key,value) if key==K.linesKey and value=='' then cleared=true end end; ac.getSim=function() return {} end
  local cars={}; for k=1,3 do cars[k]={valid=true,control=true,player=k==1,index=k-1} end; local a={lineuse=Use.new(),caps={line={available=true}},cars={{},{},{}}}
  local e={time=1,run={altLines=true},states={{},{},{}},commands={{},{},{}}}; Applier.linesTick(a,{count=3,cars=cars,trackKey='',length=0},e); return given,cleared,a.lineuse.other
 end
 local ok,err=pcall(function()
  local given,cleared,other=run('v=1;key=test;active=1;ai=2;source=track-test;serial=4'); assert(given==0 and cleared and other==true,'other app driving the lines: nothing erased, '..given)
  given,cleared,other=run('v=1;key=test;active=0;ai=0;serial=5'); assert(given==2 and cleared and other==false,'nobody else: lines left by a crash given back, '..given)
 end)
 Caps.restoreCall=restore; Applier.loadText=load; Applier.storeText=store; ac.getSim=sim; assert(ok,err)
end
return tests
