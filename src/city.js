import * as THREE from 'three';
import * as CANNON from 'cannon-es';
import {
  createRoadTexture,
  createIntersectionTexture,
  createSidewalkTexture,
  createBuildingTextures,
  createGrassTexture,
} from './textures.js';
import { buildNormalizedInstance } from './assets.js';

export const ROAD_LINES = [-96, -32, 32, 96];
export const ROAD_WIDTH = 14;
export const BLOCK_CENTERS = [-64, 0, 64];

export function buildCity(scene, world, groundMat) {
  const group = new THREE.Group();
  scene.add(group);

  const groundBody = new CANNON.Body({
    mass: 0,
    material: groundMat,
    shape: new CANNON.Plane(),
  });
  groundBody.quaternion.setFromEuler(-Math.PI / 2, 0, 0);
  world.addBody(groundBody);

  const roadTex = createRoadTexture();
  const interTex = createIntersectionTexture();
  const sideTex = createSidewalkTexture();
  const grassTex = createGrassTexture();

  const baseGeo = new THREE.PlaneGeometry(320, 320);
  const baseMat = new THREE.MeshStandardMaterial({ color: 0x1c2129, roughness: 0.92 });
  const baseMesh = new THREE.Mesh(baseGeo, baseMat);
  baseMesh.rotation.x = -Math.PI / 2;
  baseMesh.receiveShadow = true;
  group.add(baseMesh);

  const roadMat = new THREE.MeshStandardMaterial({
    map: roadTex,
    roughness: 0.75,
    metalness: 0.08,
  });

  const interMat = new THREE.MeshStandardMaterial({
    map: interTex,
    roughness: 0.78,
  });

  for (const r of ROAD_LINES) {
    for (const b of BLOCK_CENTERS) {
      const len = 64 - ROAD_WIDTH;
      const vGeo = new THREE.PlaneGeometry(ROAD_WIDTH, len);
      const vMesh = new THREE.Mesh(vGeo, roadMat);
      vMesh.rotation.x = -Math.PI / 2;
      vMesh.position.set(r, 0.02, b);
      vMesh.receiveShadow = true;
      group.add(vMesh);

      const hMesh = new THREE.Mesh(vGeo, roadMat);
      hMesh.rotation.x = -Math.PI / 2;
      hMesh.rotation.z = Math.PI / 2;
      hMesh.position.set(b, 0.02, r);
      hMesh.receiveShadow = true;
      group.add(hMesh);
    }
  }

  const interGeo = new THREE.PlaneGeometry(ROAD_WIDTH, ROAD_WIDTH);
  for (const rx of ROAD_LINES) {
    for (const rz of ROAD_LINES) {
      const m = new THREE.Mesh(interGeo, interMat);
      m.rotation.x = -Math.PI / 2;
      m.position.set(rx, 0.025, rz);
      m.receiveShadow = true;
      group.add(m);
    }
  }

  const sidewalkMat = new THREE.MeshStandardMaterial({ map: sideTex, roughness: 0.88 });
  const grassMat = new THREE.MeshStandardMaterial({ map: grassTex, roughness: 0.95 });

  const buildingSkins = [
    createBuildingTextures('#2b3648', '#7dd3fc'),
    createBuildingTextures('#3b332e', '#fde68a'),
    createBuildingTextures('#222a35', '#38bdf8'),
    createBuildingTextures('#364152', '#fed7aa'),
  ];
  const buildingMats = buildingSkins.map(
    (s) =>
      new THREE.MeshStandardMaterial({
        map: s.map,
        emissiveMap: s.emissiveMap,
        emissive: new THREE.Color(0xffe7a8),
        emissiveIntensity: 0.08,
        roughness: 0.52,
        metalness: 0.28,
      })
  );

  const streetLamps = [];
  const blockSize = 64 - ROAD_WIDTH; // 50m

  // Place the real 41-texture 2026_new_year_city.glb into the 4 Downtown Blocks around the central plaza!
  const realCityBlocks = [
    [0, -64],
    [-64, 0],
    [64, 0],
    [0, 64],
  ];

  for (const bx of BLOCK_CENTERS) {
    for (const bz of BLOCK_CENTERS) {
      const padGeo = new THREE.BoxGeometry(blockSize, 0.18, blockSize);
      const padMesh = new THREE.Mesh(padGeo, sidewalkMat);
      padMesh.position.set(bx, 0.09, bz);
      padMesh.receiveShadow = true;
      group.add(padMesh);

      const isRealCityBlock = realCityBlocks.some(([rx, rz]) => rx === bx && rz === bz);

      if (bx === 0 && bz === 0) {
        buildDrivingSchoolPlaza(group, world, bx, bz);
      } else if (isRealCityBlock) {
        const realCity = buildNormalizedInstance('city_pack', {
          targetSpan: 46,
          castShadow: true,
        });
        if (realCity) {
          realCity.group.position.set(bx, 0.19, bz);
          if (bx === -64) realCity.group.rotation.y = Math.PI / 2;
          if (bx === 64) realCity.group.rotation.y = -Math.PI / 2;
          if (bz === 64) realCity.group.rotation.y = Math.PI;
          group.add(realCity.group);

          // Block physics collider so cars bounce cleanly off real buildings
          const blockBody = new CANNON.Body({
            mass: 0,
            shape: new CANNON.Box(new CANNON.Vec3(20, 12, 20)),
          });
          blockBody.position.set(bx, 12, bz);
          world.addBody(blockBody);
        }
      } else if (bx === 64 && bz === -64) {
        const parkGeo = new THREE.PlaneGeometry(blockSize - 4, blockSize - 4);
        const park = new THREE.Mesh(parkGeo, grassMat);
        park.rotation.x = -Math.PI / 2;
        park.position.set(bx, 0.19, bz);
        park.receiveShadow = true;
        group.add(park);

        for (let tx = -16; tx <= 16; tx += 16) {
          for (let tz = -16; tz <= 16; tz += 16) {
            if (tx === 0 && tz === 0) continue;
            addTree(group, world, bx + tx, bz + tz);
          }
        }
      } else {
        const offsets = [
          [-11, -11],
          [11, -11],
          [-11, 11],
          [11, 11],
        ];
        offsets.forEach(([ox, oz], idx) => {
          const w = 16 + (Math.abs(bx + idx * 7) % 5);
          const d = 16 + (Math.abs(bz + idx * 5) % 5);
          const h = 16 + (Math.abs(bx * 3 + bz * 5 + idx * 11) % 28);
          const mat = buildingMats[Math.abs(bx + bz + idx) % buildingMats.length];
          const bGeo = new THREE.BoxGeometry(w, h, d);
          const bMesh = new THREE.Mesh(bGeo, mat);
          bMesh.position.set(bx + ox, 0.18 + h / 2, bz + oz);
          bMesh.castShadow = true;
          bMesh.receiveShadow = true;
          group.add(bMesh);

          const bBody = new CANNON.Body({
            mass: 0,
            shape: new CANNON.Box(new CANNON.Vec3(w / 2, h / 2, d / 2)),
          });
          bBody.position.set(bx + ox, 0.18 + h / 2, bz + oz);
          world.addBody(bBody);
        });
        addTree(group, world, bx - 22, bz);
        addTree(group, world, bx + 22, bz);
      }

      for (const [lx, lz] of [
        [-23, -23],
        [23, 23],
      ]) {
        streetLamps.push(addStreetLamp(group, bx + lx, bz + lz));
      }
    }
  }

  // Perimeter guardrails
  const wallSpecs = [
    [0, 125, 260, 2],
    [0, -125, 260, 2],
    [125, 0, 2, 260],
    [-125, 0, 2, 260],
  ];
  const wallMat = new THREE.MeshStandardMaterial({ color: 0x475569, metalness: 0.4, roughness: 0.6 });
  for (const [wx, wz, ww, wd] of wallSpecs) {
    const wMesh = new THREE.Mesh(new THREE.BoxGeometry(ww, 1.8, wd), wallMat);
    wMesh.position.set(wx, 0.9, wz);
    group.add(wMesh);

    const wBody = new CANNON.Body({
      mass: 0,
      shape: new CANNON.Box(new CANNON.Vec3(ww / 2, 1.5, wd / 2)),
    });
    wBody.position.set(wx, 1.5, wz);
    world.addBody(wBody);
  }

  const trafficLights = [];
  for (const ix of [-32, 32]) {
    for (const iz of [-32, 32]) {
      trafficLights.push(createIntersectionSignals(group, ix, iz));
    }
  }

  const cones = createSchoolCones(group, world);
  const parkingBeacon = createParkingBeacon(group);

  let signalTimer = 0;
  let signalState = 'NS_GREEN';

  function updateSignals(dt) {
    signalTimer += dt;
    if (signalState === 'NS_GREEN' && signalTimer > 9) {
      signalState = 'NS_YELLOW';
      signalTimer = 0;
    } else if (signalState === 'NS_YELLOW' && signalTimer > 2.5) {
      signalState = 'EW_GREEN';
      signalTimer = 0;
    } else if (signalState === 'EW_GREEN' && signalTimer > 9) {
      signalState = 'EW_YELLOW';
      signalTimer = 0;
    } else if (signalState === 'EW_YELLOW' && signalTimer > 2.5) {
      signalState = 'NS_GREEN';
      signalTimer = 0;
    }
    for (const tl of trafficLights) tl.setState(signalState);
    return signalState;
  }

  function setNightIntensity(nightFactor) {
    for (const m of buildingMats) m.emissiveIntensity = 0.08 + nightFactor * 1.15;
    for (const lamp of streetLamps) lamp.bulbMat.emissiveIntensity = 0.25 + nightFactor * 2.2;
  }

  return {
    group,
    cones,
    parkingBeacon,
    trafficLights,
    updateSignals,
    setNightIntensity,
    getSignalState: () => signalState,
  };
}

function buildDrivingSchoolPlaza(group, world, bx, bz) {
  const lineMat = new THREE.MeshBasicMaterial({ color: 0xfacc15 });
  for (let i = -2; i <= 2; i++) {
    const px = bx + i * 6.5;
    const pz = bz - 16;
    const barL = new THREE.Mesh(new THREE.PlaneGeometry(0.22, 6), lineMat);
    barL.rotation.x = -Math.PI / 2;
    barL.position.set(px - 2.2, 0.2, pz);
    group.add(barL);

    const barR = new THREE.Mesh(new THREE.PlaneGeometry(0.22, 6), lineMat);
    barR.rotation.x = -Math.PI / 2;
    barR.position.set(px + 2.2, 0.2, pz);
    group.add(barR);
  }

  const booth = new THREE.Mesh(
    new THREE.BoxGeometry(10, 4.2, 7),
    new THREE.MeshStandardMaterial({ color: 0x1e3a5f, roughness: 0.5 })
  );
  booth.position.set(bx - 16, 2.28, bz + 16);
  booth.castShadow = true;
  group.add(booth);

  const boothBody = new CANNON.Body({
    mass: 0,
    shape: new CANNON.Box(new CANNON.Vec3(5, 2.1, 3.5)),
  });
  boothBody.position.set(bx - 16, 2.28, bz + 16);
  world.addBody(boothBody);
}

function addTree(group, world, x, z) {
  const trunk = new THREE.Mesh(
    new THREE.CylinderGeometry(0.28, 0.38, 2.2, 7),
    new THREE.MeshStandardMaterial({ color: 0x5c3d28, roughness: 0.9 })
  );
  trunk.position.set(x, 1.28, z);
  trunk.castShadow = true;
  group.add(trunk);

  const foliage = new THREE.Mesh(
    new THREE.DodecahedronGeometry(1.65, 1),
    new THREE.MeshStandardMaterial({ color: 0x2d6a36, roughness: 0.85 })
  );
  foliage.position.set(x, 3.1, z);
  foliage.castShadow = true;
  group.add(foliage);

  const body = new CANNON.Body({
    mass: 0,
    shape: new CANNON.Cylinder(0.45, 0.45, 3, 6),
  });
  body.position.set(x, 1.5, z);
  world.addBody(body);
}

function addStreetLamp(group, x, z) {
  const pole = new THREE.Mesh(
    new THREE.CylinderGeometry(0.1, 0.14, 5.4, 8),
    new THREE.MeshStandardMaterial({ color: 0x334155, metalness: 0.6, roughness: 0.4 })
  );
  pole.position.set(x, 2.88, z);
  group.add(pole);

  const bulbMat = new THREE.MeshStandardMaterial({
    color: 0xfff3c4,
    emissive: new THREE.Color(0xfde047),
    emissiveIntensity: 0.25,
  });
  const bulb = new THREE.Mesh(new THREE.BoxGeometry(0.65, 0.2, 0.4), bulbMat);
  bulb.position.set(x, 5.6, z);
  group.add(bulb);
  return { bulbMat };
}

function createIntersectionSignals(group, ix, iz) {
  const heads = [];
  const corners = [
    { dx: -8.2, dz: -8.2, axis: 'NS' },
    { dx: 8.2, dz: 8.2, axis: 'NS' },
    { dx: 8.2, dz: -8.2, axis: 'EW' },
    { dx: -8.2, dz: 8.2, axis: 'EW' },
  ];

  const poleMat = new THREE.MeshStandardMaterial({ color: 0x1e293b, metalness: 0.6 });
  for (const c of corners) {
    const post = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.15, 4.6, 8), poleMat);
    post.position.set(ix + c.dx, 2.3, iz + c.dz);
    group.add(post);

    const box = new THREE.Mesh(new THREE.BoxGeometry(0.55, 1.4, 0.45), poleMat);
    box.position.set(ix + c.dx, 4.4, iz + c.dz);
    group.add(box);

    const redM = new THREE.MeshBasicMaterial({ color: 0x3f0d0d });
    const yelM = new THREE.MeshBasicMaterial({ color: 0x3f2e08 });
    const grnM = new THREE.MeshBasicMaterial({ color: 0x0b3a1a });

    const rLamp = new THREE.Mesh(new THREE.SphereGeometry(0.16, 8, 8), redM);
    const yLamp = new THREE.Mesh(new THREE.SphereGeometry(0.16, 8, 8), yelM);
    const gLamp = new THREE.Mesh(new THREE.SphereGeometry(0.16, 8, 8), grnM);

    rLamp.position.set(ix + c.dx, 4.82, iz + c.dz);
    yLamp.position.set(ix + c.dx, 4.4, iz + c.dz);
    gLamp.position.set(ix + c.dx, 3.98, iz + c.dz);
    group.add(rLamp, yLamp, gLamp);

    heads.push({ axis: c.axis, redM, yelM, grnM });
  }

  return {
    x: ix,
    z: iz,
    setState(state) {
      for (const h of heads) {
        const isNS = h.axis === 'NS';
        const green = (isNS && state === 'NS_GREEN') || (!isNS && state === 'EW_GREEN');
        const yellow = (isNS && state === 'NS_YELLOW') || (!isNS && state === 'EW_YELLOW');
        const red = !green && !yellow;
        h.redM.color.setHex(red ? 0xff2b2b : 0x3f0d0d);
        h.yelM.color.setHex(yellow ? 0xfacc15 : 0x3f2e08);
        h.grnM.color.setHex(green ? 0x22c55e : 0x0b3a1a);
      }
    },
  };
}

function createSchoolCones(group, world) {
  const conePositions = [
    [-12, 4],
    [-6, 8],
    [0, 4],
    [6, 8],
    [12, 4],
    [18, 8],
  ];
  const coneGeo = new THREE.ConeGeometry(0.32, 0.85, 10);
  const coneMat = new THREE.MeshStandardMaterial({ color: 0xf97316, roughness: 0.45 });

  return conePositions.map(([x, z]) => {
    const mesh = new THREE.Mesh(coneGeo, coneMat);
    mesh.castShadow = true;
    group.add(mesh);

    const body = new CANNON.Body({
      mass: 2.5,
      shape: new CANNON.Cylinder(0.2, 0.32, 0.85, 8),
      linearDamping: 0.4,
      angularDamping: 0.5,
    });
    body.position.set(x, 0.65, z);
    world.addBody(body);

    return { mesh, body, home: new THREE.Vector3(x, 0.65, z), knocked: false };
  });
}

function createParkingBeacon(group) {
  const beaconGroup = new THREE.Group();
  const ring = new THREE.Mesh(
    new THREE.RingGeometry(2.1, 2.55, 32),
    new THREE.MeshBasicMaterial({ color: 0x22c55e, side: THREE.DoubleSide, transparent: true, opacity: 0.88 })
  );
  ring.rotation.x = -Math.PI / 2;
  beaconGroup.add(ring);

  const pillar = new THREE.Mesh(
    new THREE.CylinderGeometry(1.9, 1.9, 5, 24, 1, true),
    new THREE.MeshBasicMaterial({ color: 0x22c55e, side: THREE.DoubleSide, transparent: true, opacity: 0.18 })
  );
  pillar.position.y = 2.5;
  beaconGroup.add(pillar);

  beaconGroup.visible = false;
  beaconGroup.position.set(0, 0.25, -16);
  group.add(beaconGroup);
  return beaconGroup;
}
