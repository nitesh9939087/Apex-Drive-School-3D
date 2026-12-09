import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import * as CANNON from 'cannon-es';
import { preloadAllAssets } from './assets.js';
import { buildCity } from './city.js';
import { createPlayerCar, GEAR_CAPS } from './car.js';
import { createTrafficSystem } from './traffic.js';
import { MISSIONS, RuleEngine } from './missions.js';
import { CarAudio } from './audio.js';
import { GameHUD } from './hud.js';

const WEATHERS = ['day', 'sunset', 'night', 'rain'];
const CAMERAS = ['CHASE', 'COCKPIT', 'HOOD'];
const GEARS_ORDER = ['R', 'N', '1', '2', '3', '4', '5', '6'];

const canvas = document.getElementById('game-canvas');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5));
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.12;

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x7cc4fa);
scene.fog = new THREE.FogExp2(0x7cc4fa, 0.0042);

// Real PBR metallic reflections for Range Rover Velar, BMW i8, Taxi & Ambulance
try {
  const pmremGenerator = new THREE.PMREMGenerator(renderer);
  const envRT = pmremGenerator.fromScene(new RoomEnvironment(), 0.04);
  scene.environment = envRT.texture;
  pmremGenerator.dispose();
} catch (e) {
  console.warn('[env] RoomEnvironment fallback:', e);
}

const camera = new THREE.PerspectiveCamera(62, window.innerWidth / window.innerHeight, 0.15, 420);

window.addEventListener('resize', () => {
  camera.aspect = window.innerWidth / window.innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(window.innerWidth, window.innerHeight);
});

const hemiLight = new THREE.HemisphereLight(0xdbeafe, 0x334155, 0.9);
scene.add(hemiLight);

const sunLight = new THREE.DirectionalLight(0xfff7ed, 2.3);
sunLight.position.set(55, 85, 45);
sunLight.castShadow = true;
sunLight.shadow.mapSize.set(1024, 1024);
sunLight.shadow.camera.near = 10;
sunLight.shadow.camera.far = 230;
const d = 85;
sunLight.shadow.camera.left = -d;
sunLight.shadow.camera.right = d;
sunLight.shadow.camera.top = d;
sunLight.shadow.camera.bottom = -d;
scene.add(sunLight);
scene.add(sunLight.target);

// Rain particles
const rainCount = 700;
const rainGeo = new THREE.BufferGeometry();
const rainPos = new Float32Array(rainCount * 3);
for (let i = 0; i < rainCount; i++) {
  rainPos[i * 3] = (Math.random() - 0.5) * 60;
  rainPos[i * 3 + 1] = Math.random() * 28;
  rainPos[i * 3 + 2] = (Math.random() - 0.5) * 60;
}
rainGeo.setAttribute('position', new THREE.BufferAttribute(rainPos, 3));
const rainMat = new THREE.PointsMaterial({
  color: 0xbae6fd,
  size: 0.22,
  transparent: true,
  opacity: 0.65,
});
const rainPoints = new THREE.Points(rainGeo, rainMat);
rainPoints.visible = false;
scene.add(rainPoints);

// Physics World
const world = new CANNON.World({
  gravity: new CANNON.Vec3(0, -9.82, 0),
});
world.broadphase = new CANNON.SAPBroadphase(world);
world.defaultContactMaterial.friction = 0.35;

const groundMat = new CANNON.Material('ground');
const wheelMat = new CANNON.Material('wheel');
world.addContactMaterial(
  new CANNON.ContactMaterial(wheelMat, groundMat, {
    friction: 0.38,
    restitution: 0.0,
    contactEquationStiffness: 1e6,
  })
);

const audio = new CarAudio();

const sim = {
  carType: 'velar',
  paintColor: 'original',
  engineOn: true,
  seatbelt: false,
  headlightsMode: 0,
  hazard: false,
  indLeft: false,
  indRight: false,
  handbrake: true,
  autoTrans: true,
  gear: 'N',
  cameraIdx: 0,
  weatherIdx: 0,
  rpm: 850,
  bestScore: 100,
  lastCrashAt: 0,
};

let city = null;
let traffic = null;
let playerCar = null;

const hud = new GameHUD({
  onInteract: () => audio.unlock(),
  onToggleEngine: () => {
    sim.engineOn = !sim.engineOn;
    if (sim.engineOn) audio.playStarter();
    hud.showToast(sim.engineOn ? 'Engine Started' : 'Engine Stopped', sim.engineOn ? 'success' : 'warn');
  },
  onToggleSeatbelt: () => {
    sim.seatbelt = !sim.seatbelt;
    hud.showToast(sim.seatbelt ? 'Seatbelt Buckled' : 'Seatbelt Unbuckled', sim.seatbelt ? 'success' : 'danger');
  },
  onCycleLights: () => {
    sim.headlightsMode = (sim.headlightsMode + 1) % 3;
    const labels = ['Headlights OFF', 'Low Beam ON', 'High Beam ON'];
    hud.showToast(labels[sim.headlightsMode], 'success');
  },
  onToggleHazard: () => {
    sim.hazard = !sim.hazard;
  },
  onCycleCamera: () => {
    sim.cameraIdx = (sim.cameraIdx + 1) % CAMERAS.length;
  },
  onCycleWeather: () => {
    sim.weatherIdx = (sim.weatherIdx + 1) % WEATHERS.length;
    applyWeather(WEATHERS[sim.weatherIdx]);
  },
  onHorn: (active) => audio.setHorn(active),
  onToggleTrans: () => {
    sim.autoTrans = !sim.autoTrans;
    hud.showToast(sim.autoTrans ? 'Automatic Gearbox' : 'Manual 6-Speed Gearbox', 'success');
  },
  onToggleHandbrake: () => {
    sim.handbrake = !sim.handbrake;
  },
  onGearStep: (dir) => {
    const idx = GEARS_ORDER.indexOf(sim.gear);
    const next = Math.max(0, Math.min(GEARS_ORDER.length - 1, idx + dir));
    if (next !== idx) {
      sim.gear = GEARS_ORDER[next];
      audio.playGearShift();
    }
  },
  onToggleIndicator: (side) => {
    if (side === 'left') {
      sim.indLeft = !sim.indLeft;
      if (sim.indLeft) sim.indRight = false;
    } else {
      sim.indRight = !sim.indRight;
      if (sim.indRight) sim.indLeft = false;
    }
  },
  onResetCar: () => spawnForMission(rules.missionId, false),
  onStartGame: ({ car, color, mission }) => {
    if (!playerCar) return;
    if (car !== sim.carType) {
      playerCar.destroy();
      sim.carType = car;
      playerCar = createPlayerCar(scene, world, wheelMat, car, color);
      attachCrashListener();
    } else {
      playerCar.setPaint(color);
    }
    sim.paintColor = color;
    spawnForMission(mission, true);
  },
});

const rules = new RuleEngine(
  (msg, type) => hud.showToast(msg, type),
  (title, score) => {
    audio.playChime(true);
    if (score > sim.bestScore) sim.bestScore = score;
    hud.el.bestScore.textContent = `${sim.bestScore}%`;
    hud.showToast(`PASSED: ${title} (${score}%)`, 'success');
    setTimeout(() => hud.showMenu(true), 2400);
  }
);

function attachCrashListener() {
  if (!playerCar) return;
  playerCar.chassisBody.addEventListener('collide', (e) => {
    const impact = Math.abs(e.contact.getImpactVelocityAlongNormal());
    const now = performance.now();
    if (impact > 4.2 && now - sim.lastCrashAt > 1200) {
      sim.lastCrashAt = now;
      audio.playCrash(Math.min(2, impact / 6));
      rules.penalize(25, 'Collision!');
    }
  });
}

function applyWeather(w) {
  rainPoints.visible = w === 'rain';
  if (w === 'day') {
    scene.background.setHex(0x7cc4fa);
    scene.fog.color.setHex(0x7cc4fa);
    scene.fog.density = 0.004;
    sunLight.color.setHex(0xfff7ed);
    sunLight.intensity = 2.3;
    hemiLight.intensity = 0.9;
    if (city) city.setNightIntensity(0);
  } else if (w === 'sunset') {
    scene.background.setHex(0xe88b5a);
    scene.fog.color.setHex(0xd97757);
    scene.fog.density = 0.0052;
    sunLight.color.setHex(0xfdba74);
    sunLight.intensity = 1.65;
    hemiLight.intensity = 0.6;
    if (city) city.setNightIntensity(0.45);
  } else if (w === 'night') {
    scene.background.setHex(0x09101d);
    scene.fog.color.setHex(0x09101d);
    scene.fog.density = 0.0072;
    sunLight.color.setHex(0x93c5fd);
    sunLight.intensity = 0.45;
    hemiLight.intensity = 0.25;
    if (city) city.setNightIntensity(1);
  } else if (w === 'rain') {
    scene.background.setHex(0x334155);
    scene.fog.color.setHex(0x334155);
    scene.fog.density = 0.0085;
    sunLight.color.setHex(0xcbd5e1);
    sunLight.intensity = 0.9;
    hemiLight.intensity = 0.5;
    if (city) city.setNightIntensity(0.65);
  }
}

function spawnForMission(missionId, resetScore) {
  if (!playerCar || !city) return;
  const m = MISSIONS[missionId] || MISSIONS.free;
  if (resetScore) rules.startMission(missionId);

  const b = playerCar.chassisBody;
  b.velocity.set(0, 0, 0);
  b.angularVelocity.set(0, 0, 0);
  b.position.set(m.spawn.x, 1.35, m.spawn.z);
  b.quaternion.setFromEuler(0, m.spawn.yaw, 0);

  sim.handbrake = false;
  sim.gear = '1';
  sim.engineOn = true;
  sim.weatherIdx = WEATHERS.indexOf(m.weather);
  applyWeather(m.weather);

  for (const c of city.cones) {
    c.knocked = false;
    c.body.velocity.set(0, 0, 0);
    c.body.angularVelocity.set(0, 0, 0);
    c.body.position.set(c.home.x, c.home.y, c.home.z);
    c.body.quaternion.set(0, 0, 0, 1);
  }

  if (m.target) {
    city.parkingBeacon.visible = true;
    city.parkingBeacon.position.set(m.target.x, 0.24, m.target.z);
  } else {
    city.parkingBeacon.visible = false;
  }

  hud.showToast(m.objective, 'success');
}

const camPosSmooth = new THREE.Vector3(0, 6, 34);
const camLookSmooth = new THREE.Vector3(0, 1, 24);
const fwdVec = new THREE.Vector3();
const upVec = new THREE.Vector3(0, 1, 0);
let lastTime = performance.now();

function animate(now) {
  requestAnimationFrame(animate);
  const dt = Math.min(0.05, (now - lastTime) / 1000);
  lastTime = now;

  if (!playerCar || !city || !traffic) {
    renderer.render(scene, camera);
    return;
  }

  const ctrl = hud.stepControls(dt);
  const b = playerCar.chassisBody;

  fwdVec.set(0, 0, 1).applyQuaternion(b.quaternion);
  const velVec = new THREE.Vector3(b.velocity.x, b.velocity.y, b.velocity.z);
  const forwardSpeedMs = velVec.dot(fwdVec);
  const speedKmh = Math.abs(forwardSpeedMs) * 3.6;

  if (sim.autoTrans && sim.engineOn) {
    if (ctrl.brake > 0.1 && forwardSpeedMs < 0.8 && sim.gear !== 'R') {
      sim.gear = 'R';
    } else if (ctrl.gas > 0.1 && sim.gear === 'R' && forwardSpeedMs > -0.5) {
      sim.gear = '1';
    } else if (sim.gear !== 'R' && sim.gear !== 'N') {
      if (speedKmh > 28 && sim.gear === '1') sim.gear = '2';
      else if (speedKmh > 52 && sim.gear === '2') sim.gear = '3';
      else if (speedKmh > 84 && sim.gear === '3') sim.gear = '4';
      else if (speedKmh > 120 && sim.gear === '4') sim.gear = '5';
      else if (speedKmh > 158 && sim.gear === '5') sim.gear = '6';
      else if (speedKmh < 20 && sim.gear === '2') sim.gear = '1';
      else if (speedKmh < 42 && sim.gear === '3') sim.gear = '2';
      else if (speedKmh < 72 && sim.gear === '4') sim.gear = '3';
      else if (speedKmh < 108 && sim.gear === '5') sim.gear = '4';
      else if (speedKmh < 142 && sim.gear === '6') sim.gear = '5';
    }
  }

  const steerLimit = playerCar.spec.maxSteer * Math.max(0.45, 1 - speedKmh / 240);
  const steerAngle = ctrl.steer * steerLimit;
  playerCar.vehicle.setSteeringValue(steerAngle, 0);
  playerCar.vehicle.setSteeringValue(steerAngle, 1);

  let engineForce = 0;
  let brakeForce = 0;
  const gearCap = GEAR_CAPS[sim.gear] ?? 0;

  if (sim.handbrake) {
    brakeForce = 95;
  } else if (sim.engineOn && sim.gear !== 'N') {
    if (sim.gear === 'R') {
      if (ctrl.brake > 0 && sim.autoTrans) {
        if (speedKmh < gearCap) engineForce = -playerCar.spec.maxForce * 0.72 * ctrl.brake;
      } else if (ctrl.gas > 0) {
        if (speedKmh < gearCap) engineForce = -playerCar.spec.maxForce * 0.72 * ctrl.gas;
      }
      if (ctrl.gas > 0 && sim.autoTrans) brakeForce = 65;
    } else {
      if (ctrl.gas > 0 && speedKmh < gearCap) {
        engineForce = playerCar.spec.maxForce * ctrl.gas;
      }
      if (ctrl.brake > 0) brakeForce = 85 * ctrl.brake;
    }
  } else if (ctrl.brake > 0) {
    brakeForce = 85 * ctrl.brake;
  }

  playerCar.vehicle.applyEngineForce(engineForce * 0.45, 0);
  playerCar.vehicle.applyEngineForce(engineForce * 0.45, 1);
  playerCar.vehicle.applyEngineForce(engineForce * 0.85, 2);
  playerCar.vehicle.applyEngineForce(engineForce * 0.85, 3);

  playerCar.vehicle.setBrake(brakeForce, 0);
  playerCar.vehicle.setBrake(brakeForce, 1);
  playerCar.vehicle.setBrake(brakeForce * 1.1, 2);
  playerCar.vehicle.setBrake(brakeForce * 1.1, 3);

  world.step(1 / 60, dt, 3);

  for (const c of city.cones) {
    c.mesh.position.copy(c.body.position);
    c.mesh.quaternion.copy(c.body.quaternion);
  }

  const targetRpm = !sim.engineOn
    ? 0
    : sim.gear === 'N'
    ? 850 + ctrl.gas * 4800
    : Math.min(7200, 900 + (speedKmh / Math.max(25, gearCap)) * 5600 + ctrl.gas * 700);
  sim.rpm += (targetRpm - sim.rpm) * Math.min(1, dt * 8);
  const rpmNorm = Math.max(0, Math.min(1, sim.rpm / 7200));

  const blinkPhase = Math.floor(now / 380) % 2 === 0;
  const leftBlink = (sim.indLeft || sim.hazard) && blinkPhase;
  const rightBlink = (sim.indRight || sim.hazard) && blinkPhase;
  if ((sim.indLeft || sim.indRight || sim.hazard) && blinkPhase) {
    audio.playIndicatorTick(true);
  }

  const slip = sim.handbrake && speedKmh > 25 ? 0.8 : 0;
  audio.updateEngine(sim.engineOn, rpmNorm, ctrl.gas, slip);

  playerCar.syncVisuals(
    ctrl.steer,
    sim.headlightsMode,
    ctrl.brake > 0 || sim.handbrake,
    leftBlink,
    rightBlink
  );

  const sigState = city.updateSignals(dt);
  traffic.update(dt, sigState, b.position);

  sunLight.position.set(b.position.x + 55, 85, b.position.z + 45);
  sunLight.target.position.set(b.position.x, 0, b.position.z);

  if (rainPoints.visible) {
    rainPoints.position.set(b.position.x, 0, b.position.z);
    const arr = rainGeo.attributes.position.array;
    for (let i = 0; i < rainCount; i++) {
      arr[i * 3 + 1] -= 26 * dt;
      if (arr[i * 3 + 1] < 0) arr[i * 3 + 1] = 26;
    }
    rainGeo.attributes.position.needsUpdate = true;
  }

  const camMode = CAMERAS[sim.cameraIdx];
  const carPos = new THREE.Vector3(b.position.x, b.position.y, b.position.z);
  if (camMode === 'CHASE') {
    const desiredPos = carPos
      .clone()
      .addScaledVector(fwdVec, -7.4)
      .addScaledVector(upVec, 3.15);
    camPosSmooth.lerp(desiredPos, Math.min(1, dt * 7.5));
    const lookTarget = carPos.clone().addScaledVector(fwdVec, 6).addScaledVector(upVec, 1.1);
    camLookSmooth.lerp(lookTarget, Math.min(1, dt * 10));
    camera.position.copy(camPosSmooth);
    camera.lookAt(camLookSmooth);
  } else if (camMode === 'COCKPIT') {
    const side = new THREE.Vector3(1, 0, 0).applyQuaternion(b.quaternion);
    const eye = carPos
      .clone()
      .addScaledVector(side, 0.36)
      .addScaledVector(upVec, 1.18)
      .addScaledVector(fwdVec, 0.25);
    const look = eye.clone().addScaledVector(fwdVec, 15).addScaledVector(upVec, -0.32);
    camera.position.copy(eye);
    camera.lookAt(look);
  } else {
    const eye = carPos
      .clone()
      .addScaledVector(upVec, 1.15)
      .addScaledVector(fwdVec, 1.45);
    const look = eye.clone().addScaledVector(fwdVec, 18).addScaledVector(upVec, -0.2);
    camera.position.copy(eye);
    camera.lookAt(look);
  }

  const yaw = Math.atan2(fwdVec.x, fwdVec.z);
  const activeMission = MISSIONS[rules.missionId] || MISSIONS.free;

  rules.update({
    pos: carPos,
    speedKmh,
    steerNorm: ctrl.steer,
    indLeft: sim.indLeft,
    indRight: sim.indRight,
    headlightsMode: sim.headlightsMode,
    seatbelt: sim.seatbelt,
    signalState: sigState,
    cones: city.cones,
    weather: WEATHERS[sim.weatherIdx],
  });

  hud.updateDisplay({
    speedKmh,
    rpm: sim.rpm,
    rpmNorm,
    gear: sim.gear,
    score: rules.score,
    missionTitle: activeMission.title,
    missionObjective: activeMission.objective,
    engineOn: sim.engineOn,
    seatbelt: sim.seatbelt,
    headlightsMode: sim.headlightsMode,
    hazard: sim.hazard,
    handbrake: sim.handbrake,
    cameraLabel: camMode,
    weather: WEATHERS[sim.weatherIdx],
    autoTrans: sim.autoTrans,
    leftBlink,
    rightBlink,
    pos: carPos,
    yaw,
    traffic: traffic.vehicles,
    target: activeMission.target,
  });

  renderer.render(scene, camera);
}

window.addEventListener('error', (ev) => {
  const txtEl = document.getElementById('load-status');
  if (txtEl) txtEl.textContent = 'Error: ' + (ev.message || 'init failed');
});

async function boot() {
  const loaderEl = document.getElementById('loading-overlay');
  const barEl = document.getElementById('load-bar-fill');
  const txtEl = document.getElementById('load-status');
  try {
    await preloadAllAssets((pct, label) => {
      const p = Math.max(8, Math.round(pct * 100));
      if (barEl) barEl.style.width = `${p}%`;
      if (txtEl) txtEl.textContent = label;
    });
    if (txtEl) txtEl.textContent = 'Building 3D City & Garage...';
    await new Promise((r) => setTimeout(r, 30));
    city = buildCity(scene, world, groundMat);
    traffic = createTrafficSystem(scene, world);
    playerCar = createPlayerCar(scene, world, wheelMat, sim.carType, sim.paintColor);
    attachCrashListener();
    spawnForMission('free', true);
    requestAnimationFrame(animate);
  } catch (err) {
    console.error('[boot] error:', err);
    if (txtEl) txtEl.textContent = 'Boot error: ' + (err?.message || err);
  } finally {
    if (loaderEl) loaderEl.classList.add('hidden');
  }
}

boot();
