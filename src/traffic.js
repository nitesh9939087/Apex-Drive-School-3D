import * as THREE from 'three';
import * as CANNON from 'cannon-es';
import { buildNormalizedInstance } from './assets.js';

const TRAFFIC_LOOPS = [
  {
    modelKey: 'ambulance',
    targetLength: 5.3,
    speed: 11.2,
    pts: [
      [28.6, 96],
      [28.6, -28.6],
      [-28.6, -28.6],
      [-28.6, 28.6],
      [28.6, 28.6],
    ],
  },
  {
    modelKey: 'taxi',
    targetLength: 4.45,
    speed: 12.0,
    pts: [
      [-35.4, -96],
      [-35.4, 35.4],
      [35.4, 35.4],
      [35.4, -35.4],
      [-35.4, -35.4],
    ],
  },
  {
    modelKey: 'bmw_i8',
    targetLength: 4.65,
    speed: 13.8,
    pts: [
      [-92.6, -92.6],
      [92.6, -92.6],
      [92.6, 92.6],
      [-92.6, 92.6],
    ],
  },
  {
    modelKey: 'velar',
    targetLength: 4.75,
    speed: 12.4,
    pts: [
      [99.4, 99.4],
      [-99.4, 99.4],
      [-99.4, -99.4],
      [99.4, -99.4],
    ],
  },
];

// Sidewalk pedestrian patrol segments
const PEDESTRIAN_PATHS = [
  { a: [-22, -22], b: [22, -22], speed: 1.55 },
  { a: [22, 22], b: [-22, 22], speed: 1.4 },
  { a: [-22, -22], b: [-22, 22], speed: 1.5 },
  { a: [22, -22], b: [22, 22], speed: 1.45 },
  { a: [-42, -22], b: [-42, 22], speed: 1.6 },
  { a: [42, 22], b: [42, -22], speed: 1.5 },
  { a: [-22, -42], b: [22, -42], speed: 1.48 },
  { a: [22, 42], b: [-22, 42], speed: 1.52 },
];

export function createTrafficSystem(scene, world) {
  const vehicles = [];
  const pedestrians = [];

  // 1. Real GLB AI Traffic Vehicles
  for (const cfg of TRAFFIC_LOOPS) {
    const group = new THREE.Group();
    const inst = buildNormalizedInstance(cfg.modelKey, {
      alignToZ: true,
      targetLength: cfg.targetLength,
      castShadow: true,
    });

    if (inst) {
      group.add(inst.group);
    } else {
      const box = new THREE.Mesh(
        new THREE.BoxGeometry(1.9, 1.3, cfg.targetLength),
        new THREE.MeshStandardMaterial({ color: 0xdc2626, roughness: 0.4 })
      );
      box.position.y = 0.65;
      group.add(box);
    }

    scene.add(group);

    const physBody = new CANNON.Body({
      mass: 0,
      type: CANNON.Body.KINEMATIC,
      shape: new CANNON.Box(new CANNON.Vec3(1.0, 0.78, cfg.targetLength / 2)),
    });
    physBody.position.set(cfg.pts[0][0], 0.85, cfg.pts[0][1]);
    world.addBody(physBody);

    vehicles.push({
      cfg,
      group,
      physBody,
      wpIndex: 1,
      pos: new THREE.Vector3(cfg.pts[0][0], 0.04, cfg.pts[0][1]),
      yaw: 0,
    });
  }

  // 2. Real Animated Mixamo Pedestrians (mr_man_walking.glb)
  for (let i = 0; i < PEDESTRIAN_PATHS.length; i++) {
    const path = PEDESTRIAN_PATHS[i];
    const inst = buildNormalizedInstance('pedestrian', {
      skinned: true,
      targetHeight: 1.74,
      castShadow: true,
    });
    if (!inst) continue;

    const group = inst.group;
    scene.add(group);

    let mixer = null;
    if (inst.animations && inst.animations.length > 0) {
      mixer = new THREE.AnimationMixer(group);
      const action = mixer.clipAction(inst.animations[0]);
      action.play();
      action.time = (i * 0.37) % Math.max(0.5, inst.animations[0].duration || 1);
    }

    pedestrians.push({
      group,
      mixer,
      a: new THREE.Vector3(path.a[0], 0.2, path.a[1]),
      b: new THREE.Vector3(path.b[0], 0.2, path.b[1]),
      t: (i * 0.23) % 1,
      dir: 1,
      speed: path.speed,
    });
  }

  function update(dt, signalState, playerPos) {
    // Update AI Vehicles
    for (const v of vehicles) {
      const pts = v.cfg.pts;
      const [tx, tz] = pts[v.wpIndex];
      const dx = tx - v.pos.x;
      const dz = tz - v.pos.z;
      const dist = Math.hypot(dx, dz);

      if (dist < 1.3) {
        v.wpIndex = (v.wpIndex + 1) % pts.length;
      }

      const dirX = dx / Math.max(dist, 0.001);
      const dirZ = dz / Math.max(dist, 0.001);
      const targetYaw = Math.atan2(dirX, dirZ);

      let diff = targetYaw - v.yaw;
      while (diff > Math.PI) diff -= Math.PI * 2;
      while (diff < -Math.PI) diff += Math.PI * 2;
      v.yaw += diff * Math.min(1, dt * 6);

      let shouldStop = false;
      const toPX = playerPos.x - v.pos.x;
      const toPZ = playerPos.z - v.pos.z;
      const pDist = Math.hypot(toPX, toPZ);
      if (pDist < 10.5) {
        const dot = (toPX * dirX + toPZ * dirZ) / Math.max(pDist, 0.001);
        if (dot > 0.7) shouldStop = true;
      }

      if (!shouldStop) {
        for (const ix of [-32, 32]) {
          for (const iz of [-32, 32]) {
            const toIX = ix - v.pos.x;
            const toIZ = iz - v.pos.z;
            const iDist = Math.hypot(toIX, toIZ);
            if (iDist > 7 && iDist < 14) {
              const dot = (toIX * dirX + toIZ * dirZ) / iDist;
              if (dot > 0.85) {
                const movingNS = Math.abs(dirZ) > Math.abs(dirX);
                const isGreen =
                  (movingNS && signalState === 'NS_GREEN') ||
                  (!movingNS && signalState === 'EW_GREEN');
                if (!isGreen) shouldStop = true;
              }
            }
          }
        }
      }

      if (!shouldStop) {
        v.pos.x += dirX * v.cfg.speed * dt;
        v.pos.z += dirZ * v.cfg.speed * dt;
      }

      v.group.position.set(v.pos.x, v.pos.y, v.pos.z);
      v.group.rotation.y = v.yaw;

      v.physBody.position.set(v.pos.x, 0.85, v.pos.z);
      v.physBody.quaternion.setFromEuler(0, v.yaw, 0);
    }

    // Update Animated Walking Pedestrians
    for (const p of pedestrians) {
      if (p.mixer) p.mixer.update(dt);
      const segLen = Math.max(1, p.a.distanceTo(p.b));
      p.t += (p.speed / segLen) * dt * p.dir;
      if (p.t >= 1) {
        p.t = 1;
        p.dir = -1;
      } else if (p.t <= 0) {
        p.t = 0;
        p.dir = 1;
      }
      p.group.position.lerpVectors(p.a, p.b, p.t);
      const target = p.dir > 0 ? p.b : p.a;
      p.group.lookAt(target.x, p.group.position.y, target.z);
    }
  }

  return { vehicles, pedestrians, update };
}
