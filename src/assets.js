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
      if ('envMapIntensity' in m) m.envMapIntensity = 1.25;
      if (m.map) m.map.colorSpace = THREE.SRGBColorSpace;
      m.needsUpdate = true;
    }
  });
}

export function buildNormalizedInstance(key, opts = {}) {
  const entry = loadedAssets[key];
  if (!entry || !entry.scene) return null;

  const clone = opts.skinned ? SkeletonUtils.clone(entry.scene) : entry.scene.clone(true);
  enhanceMaterials(clone, opts.castShadow !== false);

  const wrapper = new THREE.Group();
  wrapper.add(clone);

  wrapper.updateMatrixWorld(true);
  let box = new THREE.Box3().setFromObject(wrapper);
  let size = box.getSize(new THREE.Vector3());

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

async function loadOneGlb(url, timeoutMs = 12000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch(url, { signal: controller.signal });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const buffer = await res.arrayBuffer();
    return await new Promise((resolve, reject) => {
      const parseTimer = setTimeout(() => reject(new Error('GLB parse timeout')), timeoutMs);
      loader.parse(
        buffer,
        './models/',
        (gltf) => {
          clearTimeout(parseTimer);
          resolve(gltf);
        },
        (err) => {
          clearTimeout(parseTimer);
          reject(err);
        }
      );
    });
  } finally {
    clearTimeout(timer);
  }
}

export async function preloadAllAssets(onProgress) {
  const keys = Object.keys(MODEL_PATHS);
  let done = 0;

  for (const key of keys) {
    if (onProgress) onProgress(done / keys.length, `Loading ${key.toUpperCase()} (${done + 1}/${keys.length})...`);
    // Yield a frame so Android WebView repaints the loading bar
    await new Promise((r) => setTimeout(r, 30));
    try {
      loadedAssets[key] = await loadOneGlb(MODEL_PATHS[key], 12000);
    } catch (err) {
      console.warn(`[assets] skipped ${key}:`, err);
      loadedAssets[key] = null;
    }
    done += 1;
    if (onProgress) onProgress(done / keys.length, `Loaded ${key.toUpperCase()} (${Math.round((done / keys.length) * 100)}%)`);
  }
}
