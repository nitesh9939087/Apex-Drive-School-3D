import * as THREE from 'three';
import * as CANNON from 'cannon-es';
import { buildNormalizedInstance } from './assets.js';

export const CAR_SPECS = {
  velar: {
    name: 'Range Rover Velar',
    modelKey: 'velar',
    targetLength: 4.8,
    mass: 1750,
    maxForce: 3900,
    maxSteer: 0.52,
    topSpeedKmh: 175,
    wheelRadius: 0.44,
    wheelBase: 1.52,
    trackHalf: 0.98,
    bodyW: 2.08,
    bodyH: 0.9,
    bodyL: 4.8,
    yOffset: -0.44,
  },
  bmw_i8: {
    name: 'BMW i8 Supercar',
    modelKey: 'bmw_i8',
    targetLength: 4.68,
    mass: 1380,
    maxForce: 4700,
    maxSteer: 0.5,
    topSpeedKmh: 225,
    wheelRadius: 0.38,
    wheelBase: 1.46,
    trackHalf: 0.96,
    bodyW: 1.98,
    bodyH: 0.66,
    bodyL: 4.68,
    yOffset: -0.4,
  },
  taxi: {
    name: 'City Classic Taxi',
    modelKey: 'taxi',
    targetLength: 4.5,
    mass: 1450,
    maxForce: 3600,
    maxSteer: 0.56,
    topSpeedKmh: 155,
    wheelRadius: 0.39,
    wheelBase: 1.44,
    trackHalf: 0.92,
    bodyW: 1.9,
    bodyH: 0.78,
    bodyL: 4.5,
    yOffset: -0.42,
  },
};

export const GEAR_CAPS = {
  R: 42,
  N: 0,
  '1': 34,
  '2': 62,
  '3': 96,
  '4': 136,
  '5': 178,
  '6': 225,
};

export function createPlayerCar(scene, world, wheelMat, type = 'velar', paintHex = 'original') {
  const spec = CAR_SPECS[type] || CAR_SPECS.velar;

  const chassisShape = new CANNON.Box(
    new CANNON.Vec3(spec.bodyW / 2, spec.bodyH / 2, spec.bodyL / 2)
  );
  const chassisBody = new CANNON.Body({
    mass: spec.mass,
    angularDamping: 0.44,
    linearDamping: 0.05,
  });
  chassisBody.addShape(chassisShape, new CANNON.Vec3(0, 0.25, 0));
  chassisBody.position.set(0, 1.35, 24);

  const vehicle = new CANNON.RaycastVehicle({
    chassisBody,
    indexRightAxis: 0,
    indexUpAxis: 1,
    indexForwardAxis: 2,
  });

  const wheelOptions = {
    radius: spec.wheelRadius,
    directionLocal: new CANNON.Vec3(0, -1, 0),
    suspensionStiffness: 34,
    suspensionRestLength: 0.36,
    frictionSlip: 3.2,
    dampingRelaxation: 2.6,
    dampingCompression: 4.4,
    maxSuspensionForce: 100000,
    rollInfluence: 0.08,
    axleLocal: new CANNON.Vec3(-1, 0, 0),
    chassisConnectionPointLocal: new CANNON.Vec3(),
    maxSuspensionTravel: 0.3,
    customSlidingRotationalSpeed: -30,
    useCustomSlidingRotationalSpeed: true,
  };

  const wheelAnchors = [
    [spec.trackHalf, 0.02, spec.wheelBase],
    [-spec.trackHalf, 0.02, spec.wheelBase],
    [spec.trackHalf, 0.02, -spec.wheelBase],
    [-spec.trackHalf, 0.02, -spec.wheelBase],
  ];
  for (const [wx, wy, wz] of wheelAnchors) {
    wheelOptions.chassisConnectionPointLocal.set(wx, wy, wz);
    vehicle.addWheel({ ...wheelOptions });
  }
  vehicle.addToWorld(world);

  const carGroup = new THREE.Group();
  scene.add(carGroup);

  // Load real high-poly GLB model
  const normalized = buildNormalizedInstance(spec.modelKey, {
    alignToZ: true,
    targetLength: spec.targetLength,
    castShadow: true,
  });

  const originalColors = [];
  let modelRoot = null;

  if (normalized) {
    modelRoot = normalized.group;
    modelRoot.position.y = spec.yOffset;
    carGroup.add(modelRoot);

    // Save original materials for optional paint tint
    modelRoot.traverse((obj) => {
      if (!obj.isMesh || !obj.material) return;
      const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
      mats.forEach((m) => {
        if (m && m.color) {
          originalColors.push({ mat: m, color: m.color.clone() });
        }
      });
    });
  } else {
    // Fallback box mesh only if GLB failed
    const fallback = new THREE.Mesh(
      new THREE.BoxGeometry(spec.bodyW, spec.bodyH, spec.bodyL),
      new THREE.MeshStandardMaterial({ color: 0x1e293b, metalness: 0.7, roughness: 0.25 })
    );
    fallback.position.y = 0.28;
    fallback.castShadow = true;
    carGroup.add(fallback);
  }

  // Headlight SpotLight Beams
  const spotL = new THREE.SpotLight(0xfffbeb, 0, 62, Math.PI / 4.2, 0.45, 1.25);
  spotL.position.set(0.62, 0.42, spec.bodyL / 2 - 0.1);
  spotL.target.position.set(0.62, -0.35, spec.bodyL / 2 + 20);
  carGroup.add(spotL, spotL.target);

  const spotR = new THREE.SpotLight(0xfffbeb, 0, 62, Math.PI / 4.2, 0.45, 1.25);
  spotR.position.set(-0.62, 0.42, spec.bodyL / 2 - 0.1);
  spotR.target.position.set(-0.62, -0.35, spec.bodyL / 2 + 20);
  carGroup.add(spotR, spotR.target);

  // Subtle glowing brake & turn-signal lenses overlaid at bumper corners
  const brakeMat = new THREE.MeshBasicMaterial({ color: 0xff2222, transparent: true, opacity: 0.0 });
  const blL = new THREE.Mesh(new THREE.BoxGeometry(0.38, 0.12, 0.06), brakeMat);
  blL.position.set(spec.bodyW * 0.34, 0.42, -spec.bodyL / 2 - 0.02);
  const blR = blL.clone();
  blR.position.x = -spec.bodyW * 0.34;
  carGroup.add(blL, blR);

  const sigLMat = new THREE.MeshBasicMaterial({ color: 0xf59e0b, transparent: true, opacity: 0.0 });
  const sigRMat = new THREE.MeshBasicMaterial({ color: 0xf59e0b, transparent: true, opacity: 0.0 });
  const sigFL = new THREE.Mesh(new THREE.SphereGeometry(0.11, 8, 8), sigLMat);
  sigFL.position.set(spec.bodyW * 0.45, 0.36, spec.bodyL / 2 - 0.08);
  const sigRL = sigFL.clone();
  sigRL.position.z = -spec.bodyL / 2 + 0.08;
  const sigFR = new THREE.Mesh(new THREE.SphereGeometry(0.11, 8, 8), sigRMat);
  sigFR.position.set(-spec.bodyW * 0.45, 0.36, spec.bodyL / 2 - 0.08);
  const sigRR = sigFR.clone();
  sigRR.position.z = -spec.bodyL / 2 + 0.08;
  carGroup.add(sigFL, sigRL, sigFR, sigRR);

  function setPaint(hex) {
    if (!originalColors.length) return;
    if (!hex || hex === 'original') {
      for (const item of originalColors) item.mat.color.copy(item.color);
      return;
    }
    const tint = new THREE.Color(hex);
    for (const item of originalColors) {
      // Blend gently so glass/wheels/chrome stay believable while body takes finish
      const lum = item.color.r * 0.3 + item.color.g * 0.59 + item.color.b * 0.11;
      if (lum > 0.15) {
        item.mat.color.copy(item.color).lerp(tint, 0.72);
      }
    }
  }
  setPaint(paintHex);

  function syncVisuals(_steerNorm, headlightsMode, isBraking, leftBlink, rightBlink) {
    carGroup.position.copy(chassisBody.position);
    carGroup.quaternion.copy(chassisBody.quaternion);

    for (let i = 0; i < 4; i++) {
      vehicle.updateWheelTransform(i);
    }

    const beamIntensity = headlightsMode === 2 ? 8.5 : headlightsMode === 1 ? 4.8 : 0;
    spotL.intensity = beamIntensity;
    spotR.intensity = beamIntensity;

    brakeMat.opacity = isBraking ? 0.85 : 0.0;
    sigLMat.opacity = leftBlink ? 0.92 : 0.0;
    sigRMat.opacity = rightBlink ? 0.92 : 0.0;
  }

  function destroy() {
    vehicle.removeFromWorld(world);
    scene.remove(carGroup);
  }

  return {
    spec,
    vehicle,
    chassisBody,
    carGroup,
    syncVisuals,
    setPaint,
    destroy,
  };
}
