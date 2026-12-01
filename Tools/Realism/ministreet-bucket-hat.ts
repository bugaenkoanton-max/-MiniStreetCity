// Original Mini Street City accessory; installed only into the pinned generator process.
import type { Vec3 } from '../src/core/math';
import { cm, REGION } from '../src/core/garments/body';
import { garmentById } from '../src/core/garments/catalog';
import { cloth, points, type GarmentDef, type GCtx, type GarmentStyle, type GPart } from '../src/core/garments/kit';
import { cord, hullRing, loftRings, v3 } from '../src/core/garments/ring';

function bucketHat(g: GCtx, st: GarmentStyle): GPart[] {
  const b = g.body, h = b.L.crownY - b.L.chinY;
  const bandY = b.L.chinY + h * 0.72;
  const head = points(b, v => v.region === REGION.head);
  const band = hullRing(head, { origin: [0, bandY, b.L.headZ], normal: [0,1,0], ref: [0,0,1] },
    { slab: cm(1.2), samples: 48, offset: cm(0.9) });
  if (!band) throw new Error('Bucket hat: head band fit failed');
  const c: Vec3 = [0, bandY, 0];
  for (const p of band) { c[0] += p[0] / band.length; c[2] += p[2] / band.length; }
  const topY = b.L.crownY + cm(1.4);
  const ring = (factor: number, y: number, reach = 0): Vec3[] => band.map((p, i) => {
    const outward = v3.norm([p[0]-c[0],0,p[2]-c[2]]);
    const wave = Math.sin(i * Math.PI * 6 / band.length) * cm(0.15);
    return [c[0]+(p[0]-c[0])*factor+outward[0]*reach,
      y+wave, c[2]+(p[2]-c[2])*factor+outward[2]*reach];
  });
  // Continuous crown and all-round sloping brim, rather than a peaked cap.
  const profile = [ring(1,bandY-cm(1.9),cm(4.4)), ring(1,bandY-cm(0.8),cm(2.2)),
    ring(1,bandY), ring(0.97,bandY+cm(0.8)), ring(0.91,topY-cm(0.4)),
    ring(0.86,topY), ring(0.05,topY+cm(0.15))];
  const mesh = loftRings(profile,{closedAround:true,closedAcross:false,tileU:0.12,tileV:0.12});
  const seamPath = ring(1,bandY+cm(0.15),cm(0.15));
  const seam = cord([...seamPath,seamPath[0]],cm(0.09),false,6);
  const material = cloth(g,'Yellow bucket hat',st,{doubleSided:true,roughness:0.92});
  return [{mesh,material,headwear:true,smooth:true},
    {mesh:seam,material:{...material,name:'Bucket hat crown seam'},headwear:true}];
}

const def: GarmentDef = {
  id:'ministreet_bucket_hat', label:'Mini Street City bucket hat', slot:'hat',
  patterns:['workwear','solid'], color:'#eac426', color2:'#d3ab20', build:bucketHat
};
export function registerBucketHat() { garmentById.set(def.id,def); }
