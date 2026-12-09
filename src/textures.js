import * as THREE from 'three';

function makeCanvas(w, h) {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  return c;
}

export function createRoadTexture() {
  const c = makeCanvas(512, 512);
  const ctx = c.getContext('2d');

  ctx.fillStyle = '#262b33';
  ctx.fillRect(0, 0, 512, 512);

  // Subtle asphalt grain
  for (let i = 0; i < 6500; i++) {
    const x = Math.random() * 512;
    const y = Math.random() * 512;
    const v = 30 + Math.floor(Math.random() * 26);
    ctx.fillStyle = `rgb(${v},${v + 2},${v + 5})`;
    ctx.fillRect(x, y, 2, 2);
  }

  // Outer white edge lines
  ctx.fillStyle = '#e2e8f0';
  ctx.fillRect(14, 0, 8, 512);
  ctx.fillRect(490, 0, 8, 512);

  // Center double yellow line
  ctx.fillStyle = '#f5b942';
  ctx.fillRect(247, 0, 6, 512);
  ctx.fillRect(259, 0, 6, 512);

  // Dashed lane dividers
  ctx.fillStyle = '#cbd5e1';
  for (let y = 16; y < 512; y += 64) {
    ctx.fillRect(130, y, 5, 34);
    ctx.fillRect(377, y, 5, 34);
  }

  const tex = new THREE.CanvasTexture(c);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 8;
  return tex;
}

export function createIntersectionTexture() {
  const c = makeCanvas(512, 512);
  const ctx = c.getContext('2d');

  ctx.fillStyle = '#242931';
  ctx.fillRect(0, 0, 512, 512);

  for (let i = 0; i < 4500; i++) {
    const v = 28 + Math.floor(Math.random() * 24);
    ctx.fillStyle = `rgb(${v},${v + 2},${v + 4})`;
    ctx.fillRect(Math.random() * 512, Math.random() * 512, 2, 2);
  }

  // Crosswalks on all 4 sides
  ctx.fillStyle = '#f1f5f9';
  for (let i = 34; i < 478; i += 36) {
    ctx.fillRect(i, 14, 18, 46);
    ctx.fillRect(i, 452, 18, 46);
    ctx.fillRect(14, i, 46, 18);
    ctx.fillRect(452, i, 46, 18);
  }

  const tex = new THREE.CanvasTexture(c);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 8;
  return tex;
}

export function createSidewalkTexture() {
  const c = makeCanvas(256, 256);
  const ctx = c.getContext('2d');
  ctx.fillStyle = '#6c7380';
  ctx.fillRect(0, 0, 256, 256);

  ctx.strokeStyle = '#535964';
  ctx.lineWidth = 2;
  for (let i = 0; i <= 256; i += 64) {
    ctx.beginPath();
    ctx.moveTo(i, 0);
    ctx.lineTo(i, 256);
    ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(0, i);
    ctx.lineTo(256, i);
    ctx.stroke();
  }

  for (let i = 0; i < 1800; i++) {
    const v = 90 + Math.floor(Math.random() * 32);
    ctx.fillStyle = `rgba(${v},${v},${v},0.35)`;
    ctx.fillRect(Math.random() * 256, Math.random() * 256, 2, 2);
  }

  const tex = new THREE.CanvasTexture(c);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(8, 8);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

export function createBuildingTextures(baseColor = '#2a3342', accentColor = '#7dd3fc') {
  const diffuse = makeCanvas(256, 512);
  const emissive = makeCanvas(256, 512);
  const dCtx = diffuse.getContext('2d');
  const eCtx = emissive.getContext('2d');

  dCtx.fillStyle = baseColor;
  dCtx.fillRect(0, 0, 256, 512);
  eCtx.fillStyle = '#000000';
  eCtx.fillRect(0, 0, 256, 512);

  // Horizontal floor bands
  dCtx.fillStyle = 'rgba(0,0,0,0.22)';
  for (let y = 0; y < 512; y += 32) {
    dCtx.fillRect(0, y, 256, 4);
  }

  // Windows grid
  for (let y = 10; y < 500; y += 32) {
    for (let x = 14; x < 242; x += 36) {
      const lit = Math.random() > 0.35;
      dCtx.fillStyle = lit ? '#334e68' : '#182230';
      dCtx.fillRect(x, y, 22, 18);
      if (lit) {
        eCtx.fillStyle = Math.random() > 0.25 ? '#fef08a' : accentColor;
        eCtx.fillRect(x + 2, y + 2, 18, 14);
      }
    }
  }

  const map = new THREE.CanvasTexture(diffuse);
  map.wrapS = THREE.RepeatWrapping;
  map.wrapT = THREE.RepeatWrapping;
  map.colorSpace = THREE.SRGBColorSpace;

  const emMap = new THREE.CanvasTexture(emissive);
  emMap.wrapS = THREE.RepeatWrapping;
  emMap.wrapT = THREE.RepeatWrapping;
  emMap.colorSpace = THREE.SRGBColorSpace;

  return { map, emissiveMap: emMap };
}

export function createGrassTexture() {
  const c = makeCanvas(256, 256);
  const ctx = c.getContext('2d');
  ctx.fillStyle = '#2d5a34';
  ctx.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 3000; i++) {
    ctx.fillStyle = Math.random() > 0.5 ? '#356b3d' : '#244b2a';
    ctx.fillRect(Math.random() * 256, Math.random() * 256, 3, 3);
  }
  const tex = new THREE.CanvasTexture(c);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(4, 4);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}
