import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';

const loader = new GLTFLoader();

const MODEL_PATHS = {
  velar: './models/velar.glb',
  bmw_i8: './models/bmw_i8.glb',
  taxi: './models/taxi.glb',
  ambulance: './models/ambulance.glb',
  city_pack: './models/city_pack.glb',
  pedestrian: './models/pedestrian.glb',
};

export const loadedAssets = {};

function enhanceMaterials(root, enableShadow = true) {
  root.traverse((obj) => {
    if (!obj.isMesh) return;
    obj.castShadow = enableShadow;
    obj.receiveShadow = true;
    const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
    for (const m of mats) {
      if (!m) continue;
      if ('envMapIntensity' in m) {
        m.envMapIntensity = 1.25;
      }
      if (m.map) {
        m.map.colorSpace = THREE.SRGBColorSpace;
      }
      m.needsUpdate = true;
    }
  });
}

/**
 * Wraps a loaded GLTF scene in a normalized Group:
 * - Aligns longest horizontal axis to +Z if alignToZ is true (for vehicles)
 * - Uniformly scales to targetLength (along Z) or targetHeight (along Y) or targetSpan (max X/Z)
 * - Centers X & Z around 0 and places bottom (min.y) flush at y = 0
 */
export function buildNormalizedInstance(key, opts = {}) {
  const entry = loadedAssets[key];
  if (!entry || !entry.scene) return null;

  const clone = opts.skinned ? SkeletonUtils.clone(entry.scene) : entry.scene.clone(true);
  enhanceMaterials(clone, opts.castShadow !== false);

  const wrapper = new THREE.Group();
  wrapper.add(clone);

  // Step 1: initial bounds
  wrapper.updateMatrixWorld(true);
  let box = new THREE.Box3().setFromObject(wrapper);
  let size = box.getSize(new THREE.Vector3());

  // Step 2: orient car along Z axis if exported along X axis
  if (opts.alignToZ && size.x > size.z * 1.12) {
    clone.rotation.y += Math.PI / 2;
    wrapper.updateMatrixWorld(true);
    box = new THREE.Box3().setFromObject(wrapper);
    size = box.getSize(new THREE.Vector3());
  }

  if (opts.extraYaw) {
    clone.rotation.y += opts.extraYaw;
    wrapper.updateMatrixWorld(true);
    box = new THREE.Box3().setFromObject(wrapper);
    size = box.getSize(new THREE.Vector3());
  }

  // Step 3: uniform scale
  let scale = 1;
  if (opts.targetLength && size.z > 0.0001) {
    scale = opts.targetLength / size.z;
  } else if (opts.targetHeight && size.y > 0.0001) {
    scale = opts.targetHeight / size.y;
  } else if (opts.targetSpan) {
    const span = Math.max(size.x, size.z, 0.0001);
    scale = opts.targetSpan / span;
  }
  clone.scale.multiplyScalar(scale);

  // Step 4: ground snap (min.y -> 0) & center X/Z
  wrapper.updateMatrixWorld(true);
  box = new THREE.Box3().setFromObject(wrapper);
  const center = box.getCenter(new THREE.Vector3());
  clone.position.x -= center.x;
  clone.position.z -= center.z;
  clone.position.y -= box.min.y;

  wrapper.updateMatrixWorld(true);
  const finalSize = new THREE.Box3().setFromObject(wrapper).getSize(new THREE.Vector3());

  return {
    group: wrapper,
    size: finalSize,
    animations: entry.animations || [],
  };
}

export async function preloadAllAssets(onProgress) {
  const keys = Object.keys(MODEL_PATHS);
  let done = 0;

  for (const key of keys) {
    const url = MODEL_PATHS[key];
    try {
      const gltf = await new Promise((resolve, reject) => {
        loader.load(url, resolve, undefined, reject);
      });
      loadedAssets[key] = gltf;
    } catch (err) {
      console.warn(`[assets] failed to load ${key}:`, err);
      loadedAssets[key] = null;
    }
    done += 1;
    if (onProgress) onProgress(done / keys.length, key);
  }
}
