-- AdvancedIA 2.0.8 : tâche physique de l'aspiration faite par l'app, lancée par src/towpush.lua
-- (physics.startPhysicsWorker, 333 pas par seconde). À chaque pas, pour chaque voiture, la force horizontale écrite
-- par l'app (N, repère du monde) est appliquée au centre de la voiture. Sécurités :
-- - rien n'est appliqué quand l'app ne bat plus depuis STALE pas ;
-- - la force est bornée à CAP m/s² × masse de la voiture ;
-- - la tâche s'arrête quand l'app change de clé d'instance (arrêt, rechargement, nouvelle instance).
-- Elle renvoie à l'app les pas où une force a été appliquée et l'impulsion appliquée (N·s), écrits au journal.
-- La structure partagée doit rester identique à celle de src/towpush.lua (tests/review208a.lua le vérifie).
local STALE,CAP,MASS,WRAP=100,1.0,1000,65536
local SI=ac.StructItem
local d=ac.connect({key=SI.key('AdvancedIA.TowPush.v1'),instance=SI.int32(),beat=SI.int32(),count=SI.int32(),fx=SI.array(SI.float(),64),fz=SI.array(SI.float(),64),steps=SI.int32(),impulse=SI.float()})
local me=worker and worker.input or __input
local zero,force=vec3(),vec3()
local cars={}
local lastBeat,still=-1,0
local total=d.impulse -- cumul en double ; la structure (float) n'en garde que le reste modulo WRAP
function script.update(dt)
 if d.instance~=me then worker.terminate(); return end
 local beat=d.beat
 if beat~=lastBeat then lastBeat=beat; still=0 else still=still+1; if still>STALE then return end end
 local n=d.count; if n>64 then n=64 end
 local any=false
 for i=0,n-1 do
  local x,z=d.fx[i],d.fz[i]
  if x~=0 or z~=0 then
   local f=math.sqrt(x*x+z*z)
   local car=cars[i]; if car==nil then car=ac.getCar(i) or false; cars[i]=car end
   local m=car and car.mass or MASS; if not (m>100 and m<5000) then m=MASS end
   local cap=m*CAP
   if f>cap then x=x*cap/f; z=z*cap/f; f=cap end
   force.x=x; force.y=0; force.z=z
   physics.addForce(i,zero,true,force,false)
   total=total+f*dt; any=true
  end
 end
 if any then d.steps=d.steps+1; d.impulse=total%WRAP end
end
