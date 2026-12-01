// Run with tsx from the scripts directory of Ara 3D Gen at commit 7c9659b.
import { mkdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { clipById } from '../src/core/anim/clips';
import { Animator, type BakedClip } from '../src/core/anim/evaluate';
import { buildHuman, textureFiles } from '../src/core/human';
import { DEFAULT_PARAMS, yearsToAge, ageToYears, type HumanParams } from '../src/core/params';
import { registerBucketHat } from './ministreet-bucket-hat';
import { exportGLB } from '../src/export/glb';
import { nodeLibrary } from './node-assets';

const output = resolve(process.argv[2] ?? 'ministreetcity-characters');
mkdirSync(output, { recursive: true });
const library = await nodeLibrary();
registerBucketHat();
// These are provisional geometry candidates, not photo-matched likenesses.
const targetHeights: Record<string, number> = { danya: 1.53, tolik: 1.56, roma: 1.58 };
const measured: Record<string, unknown>[] = [];
const common = {
  ...DEFAULT_PARAMS,
  outfit: 'none',
  top: 'oversized_tee',
  bottom: 'resort_shorts',
  shoes: 'sneakers',
  hat: 'ministreet_bucket_hat',
  age: yearsToAge(12),
  facialHair: 'none',
  tattoos: [],
  speechShapes: false,
} satisfies HumanParams;

const characters: HumanParams[] = [
  {
    ...common, name: 'danya', seed: 24, height: 0.36, weight: 0.38, muscle: 0.32,
    eyes: 'lightblue', hair: 'short02', hairTint: '#947253', carry: 'backpack',
    garmentStyles: {
      oversized_tee: { pattern: 'jersey', color: '#f2f1ea', color2: '#dedbd3' },
      resort_shorts: { pattern: 'linen', color: '#4f5962' },
      sneakers: { pattern: 'workwear', color: '#26333b', color2: '#39434a' },
      ministreet_bucket_hat: { pattern: 'workwear', color: '#eac426', color2: '#d3ab20' },
      backpack: { pattern: 'workwear', color: '#343943', color2: '#242830' },
    },
  },
  {
    ...common, name: 'tolik', seed: 72, height: 0.48, weight: 0.50, muscle: 0.38,
    eyes: 'grey', hair: 'short04', hairTint: '#a2845e', eyebrows: 'eyebrow007',
    african: 0.02, asian: 0.01, caucasian: 0.97,
    garmentStyles: {
      oversized_tee: { pattern: 'jersey', color: '#656467', color2: '#4b4a4c' },
      resort_shorts: { pattern: 'linen', color: '#31343a' },
      sneakers: { pattern: 'workwear', color: '#eeeae4', color2: '#333439' },
      ministreet_bucket_hat: { pattern: 'workwear', color: '#eac426', color2: '#d3ab20' },
    },
  },
  {
    ...common, name: 'roma', seed: 13, height: 0.57, weight: 0.65, muscle: 0.35,
    eyes: 'brown', hair: 'short03', hairTint: '#322822', carry: 'backpack',
    african: 0.18, asian: 0.08, caucasian: 0.74,
    garmentStyles: {
      oversized_tee: { pattern: 'jersey', color: '#222225', color2: '#353638' },
      resort_shorts: { pattern: 'linen', color: '#27282b' },
      sneakers: { pattern: 'workwear', color: '#27292b', color2: '#41434a' },
      ministreet_bucket_hat: { pattern: 'workwear', color: '#eac426', color2: '#d3ab20' },
      backpack: { pattern: 'workwear', color: '#282b2d', color2: '#353639' },
    },
  },
];

const sampleRate = 30;
// Calibrate the upstream age-morphed body, rather than shrinking an adult mesh.
async function calibrated(params: HumanParams) {
  const target = targetHeights[params.name];
  let lo = 0, hi = 1;
  let best = await buildHuman(library, params);
  for (let i = 0; i < 9; i++) {
    if (Math.abs(best.height - target) <= 0.007) break;
    const mid = (lo + hi) / 2;
    const model = await buildHuman(library, { ...params, height: mid });
    if (Math.abs(model.height - target) < Math.abs(best.height - target)) best = model;
    if (model.height < target) lo = mid; else hi = mid;
  }
  if (!Number.isFinite(best.height) || best.height < 1.50 || best.height > 1.60 ||
      Math.abs(best.height - target) > 0.015) {
    throw new Error(`${params.name}: height calibration failed (${best.height} m, target ${target} m)`);
  }
  return best;
}
for (const recipe of characters) {
  const human = await calibrated(recipe);
  const params = human.params;
  measured.push({ name: params.name, ageYears: ageToYears(params.age), heightMeters: human.height,
    requestedHeightMeters: targetHeights[params.name], heightSlider: params.height,
    weightSlider: params.weight, hat: params.hat, likeness: 'provisional; no photo supplied' });
  if (!human.rig) throw new Error(`Missing skeleton for ${params.name}`);
  const animator = new Animator(human.rig, human.face);
  const driver = params.name === 'danya';
  const clips = [
    ['idle', 0], ['walk', 7], ['run', 14], [driver ? 'drive_car' : 'sit_passenger', 21],
    [driver ? 'board_car' : 'board_car_passenger', 28],
    [driver ? 'alight_car' : 'alight_car_passenger', 35],
  ] as const;
  const timeline: BakedClip = { name: 'Gameplay', loop: false, times: [], frames: [] };
  for (const [id, start] of clips) {
    const clip = clipById.get(id);
    if (!clip) throw new Error(`Missing animation ${id}`);
    const expressive = {
      ...clip,
      sample(time: number) {
        const base = clip.sample(time);
        const rise = Math.sin(Math.PI * time / clip.duration) ** 2;
        return {
          ...base,
          face: {
            ...base.face,
            browInnerUp: (id === 'run' ? 0.12 : 0.05) * rise,
            mouthSmile: (id === 'sit_passenger' ? 0.17 : 0.04) * rise,
          },
        };
      },
    };
    const bake = animator.bake(expressive, sampleRate, { rootMotion: false });
    timeline.times.push(...bake.times.map((_, index) => start + index / sampleRate));
    timeline.frames.push(...bake.frames);
    if (start === 21 || start === 28 || start === 35) {
      const measure = (frame: typeof bake.frames[number]) => {
        const positions = animator.positions(frame);
        return Object.fromEntries(['Hips', 'Head', 'LeftLeg', 'RightLeg', 'LeftFoot', 'RightFoot', 'LeftHand', 'RightHand']
          .map(joint => [joint, positions[human.rig!.bones.findIndex(bone => bone.name === joint)]]));
      };
      console.log(params.name, id, measure(bake.frames[0]), measure(bake.frames.at(-1)!));
    }
    console.log(`${params.name} ${id}: ${start}…${start + (bake.frames.length - 1) / sampleRate}s`);
  }
  const mesh = human.mesh;
  if (mesh.morphs) {
    // Drop facial targets unused in the six bundled clips; the USD exporter stores each target's offsets.
    const morphs = mesh.morphs;
    const active = morphs.names.map((_, index) => index).filter(index =>
      timeline.frames.some(frame => (frame.morph?.[index] ?? 0) > 0.001));
    mesh.morphs = {
      names: active.map(index => morphs.names[index]),
      deltas: active.map(index => morphs.deltas[index]),
      defaults: active.map(index => morphs.defaults[index]),
    };
    for (const frame of timeline.frames) frame.morph = active.map(index => frame.morph?.[index] ?? 0);
  }
  const textures = new Map(await Promise.all(textureFiles(mesh).map(async name => [name, await library.texture(name)] as const)));
  const bytes = exportGLB(mesh, params.name, textures, human.rig, [timeline]);
  writeFileSync(resolve(output, `${params.name}.glb`), bytes);
}

writeFileSync(resolve(output, 'character-measurements.json'), JSON.stringify(measured, null, 2) + '\n');
