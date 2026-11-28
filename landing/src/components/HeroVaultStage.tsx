import { useCallback, useEffect, useRef, useState } from 'react';
import * as THREE from 'three';
import { COPY, type Lang } from '../data/copy';

export interface HeroVaultStageProps {
  motionPaused: boolean;
  lang: Lang;
}

export function shouldAnimateStage(
  visible: boolean,
  motionPaused: boolean
): boolean {
  return visible && !motionPaused;
}

export const STACK_DOC_COUNT = 3;

export interface CardPose {
  x: number;
  y: number;
  z: number;
  rotX: number;
  rotY: number;
  rotZ: number;
  scale: number;
  tint: number;
}

// Fanned archival stack slots: front paper slightly left, two papers unmistakably fanned right underneath
export const STACK_SLOTS: readonly [CardPose, CardPose, CardPose] = [
  {
    x: -0.62,
    y: 0.14,
    z: 0.64,
    rotX: -0.02,
    rotY: 0.12,
    rotZ: 0.032,
    scale: 1.0,
    tint: 1.0,
  },
  {
    x: 0.44,
    y: -0.02,
    z: -0.18,
    rotX: 0.02,
    rotY: -0.14,
    rotZ: -0.068,
    scale: 0.94,
    tint: 0.955,
  },
  {
    x: 1.24,
    y: -0.18,
    z: -0.94,
    rotX: 0.05,
    rotY: -0.25,
    rotZ: -0.14,
    scale: 0.88,
    tint: 0.905,
  },
];

export function computeStackSlot(
  cardIndex: number,
  activeIndex: number,
  total: number = STACK_DOC_COUNT
): number {
  return (((cardIndex - activeIndex) % total) + total) % total;
}

function easeInOutCubic(p: number): number {
  const clamped = Math.max(0, Math.min(1, p));
  return clamped < 0.5
    ? 4 * clamped * clamped * clamped
    : 1 - Math.pow(-2 * clamped + 2, 3) / 2;
}

function lerp(a: number, b: number, t: number): number {
  return a + (b - a) * t;
}

/**
 * Computes a smooth, collision-free 3D card pose between stack slots.
 * - Going Next (fromSlot 0 -> 2): front card lifts forward, swings gracefully left, and tucks behind.
 * - Going Prev (fromSlot 2 -> 0): back card swings out right behind the stack, then sweeps forward to front.
 * - Non-wrapping cards glide smoothly into their adjacent slots with strict z-separation.
 */
export function computeCardTransitionPose(
  fromSlot: number,
  toSlot: number,
  progress: number,
  direction: 1 | -1
): CardPose {
  const from = STACK_SLOTS[fromSlot] ?? STACK_SLOTS[0];
  const to = STACK_SLOTS[toSlot] ?? STACK_SLOTS[0];
  const p = Math.max(0, Math.min(1, progress));
  const t = easeInOutCubic(p);

  let x = lerp(from.x, to.x, t);
  let y = lerp(from.y, to.y, t);
  let z = lerp(from.z, to.z, t);
  let rotX = lerp(from.rotX, to.rotX, t);
  let rotY = lerp(from.rotY, to.rotY, t);
  let rotZ = lerp(from.rotZ, to.rotZ, t);
  const scale = lerp(from.scale, to.scale, t);
  const tint = lerp(from.tint, to.tint, t);

  const arc = Math.sin(Math.PI * p);
  const waveZ = Math.sin(2 * Math.PI * p);

  if (direction === 1 && fromSlot === 0 && toSlot === STACK_DOC_COUNT - 1) {
    // Front card sweeps left and tucks cleanly behind the stack
    x -= 1.85 * arc;
    y += 0.28 * arc;
    z += 0.58 * waveZ;
    rotY += 0.42 * arc;
    rotZ += 0.16 * arc;
    rotX -= 0.04 * arc;
  } else if (
    direction === -1 &&
    fromSlot === STACK_DOC_COUNT - 1 &&
    toSlot === 0
  ) {
    // Back card slides out right and sweeps cleanly forward onto the top of the stack
    x += 1.65 * arc;
    y += 0.26 * arc;
    z -= 0.58 * waveZ;
    rotY -= 0.36 * arc;
    rotZ -= 0.12 * arc;
    rotX -= 0.03 * arc;
  } else if (fromSlot !== toSlot) {
    // Subtle vertical breath while sliding between adjacent layers
    y += 0.05 * arc;
  }

  return { x, y, z, rotX, rotY, rotZ, scale, tint };
}

function drawRightEdgeTab(
  ctx: CanvasRenderingContext2D,
  stripeColor: string,
  textColor: string,
  tabLabel: string
) {
  // Subtle right-edge index strip so peeking cards underneath are immediately legible
  ctx.fillStyle = stripeColor;
  ctx.fillRect(450, 22, 40, 616);

  ctx.save();
  ctx.translate(470, 330);
  ctx.rotate(Math.PI / 2);
  ctx.fillStyle = textColor;
  ctx.font = '700 18px monospace';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(tabLabel, 0, 0);
  ctx.restore();
}

function makeMeralcoTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 512;
  canvas.height = 660;
  const ctx = canvas.getContext('2d');
  if (!ctx) return new THREE.CanvasTexture(canvas);

  ctx.fillStyle = '#fff9ee';
  ctx.fillRect(0, 0, 512, 660);

  // Header band
  ctx.fillStyle = '#fbebd3';
  ctx.fillRect(22, 22, 468, 102);

  drawRightEdgeTab(ctx, '#f4d7ac', '#6d3c0c', '01 · MERALCO BILL');

  ctx.strokeStyle = '#d9c5a2';
  ctx.lineWidth = 4;
  ctx.strokeRect(20, 20, 472, 620);

  ctx.fillStyle = '#33281c';
  ctx.font = '600 30px Georgia, serif';
  ctx.fillText('Meralco Bill', 42, 72);

  ctx.fillStyle = '#7a4510';
  ctx.font = '700 17px monospace';
  ctx.fillText('ELECTRIC BILL · AUG 2025', 42, 104);

  ctx.strokeStyle = 'rgba(51, 40, 28, 0.2)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(42, 152);
  ctx.lineTo(432, 152);
  ctx.stroke();

  ctx.fillStyle = '#4b3e30';
  ctx.font = '500 20px monospace';
  ctx.fillText('ACCT:  •••• •••• 0000', 42, 198);
  ctx.fillText('DUE :  Aug 24, 2025', 42, 240);
  ctx.fillText('USAGE: 318 kWh', 42, 282);

  for (let y = 332; y <= 464; y += 44) {
    ctx.strokeStyle = 'rgba(51, 40, 28, 0.14)';
    ctx.beginPath();
    ctx.moveTo(42, y);
    ctx.lineTo(432, y);
    ctx.stroke();
  }

  // Total pill
  ctx.fillStyle = '#dceadf';
  ctx.fillRect(42, 504, 390, 68);
  ctx.fillStyle = '#1d4a35';
  ctx.font = '700 26px monospace';
  ctx.fillText('TOTAL  PHP 3,820.50', 58, 548);

  ctx.fillStyle = '#5e5141';
  ctx.font = '500 15px sans-serif';
  ctx.fillText('Saved & locked offline in Siloed', 42, 612);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  return tex;
}

function makeGCashTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 512;
  canvas.height = 660;
  const ctx = canvas.getContext('2d');
  if (!ctx) return new THREE.CanvasTexture(canvas);

  ctx.fillStyle = '#f2f7fc';
  ctx.fillRect(0, 0, 512, 660);

  ctx.fillStyle = '#dce9f7';
  ctx.fillRect(22, 22, 468, 102);

  drawRightEdgeTab(ctx, '#c5dcf3', '#1e4266', '02 · GCASH RECEIPT');

  ctx.strokeStyle = '#b4cbe2';
  ctx.lineWidth = 4;
  ctx.strokeRect(20, 20, 472, 620);

  ctx.fillStyle = '#20374f';
  ctx.font = '600 30px Georgia, serif';
  ctx.fillText('GCash Receipt', 42, 72);

  ctx.fillStyle = '#365675';
  ctx.font = '700 17px monospace';
  ctx.fillText('PAYMENT · SAMPLE-0042', 42, 104);

  ctx.strokeStyle = 'rgba(32, 55, 79, 0.18)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(42, 152);
  ctx.lineTo(432, 152);
  ctx.stroke();

  ctx.fillStyle = '#33485c';
  ctx.font = '500 20px monospace';
  ctx.fillText('DATE:  Aug 1, 2025', 42, 198);
  ctx.fillText('REF :  •••• 0042', 42, 240);
  ctx.fillText('SENT:  PHP 1,450.00', 42, 282);

  // Subtle verification stamp box
  ctx.strokeStyle = 'rgba(47, 107, 79, 0.35)';
  ctx.lineWidth = 2;
  ctx.strokeRect(42, 336, 390, 126);
  ctx.fillStyle = '#2d5c45';
  ctx.font = '700 18px monospace';
  ctx.fillText('STATUS: COMPLETED', 64, 386);
  ctx.fillStyle = '#4c6275';
  ctx.font = '500 17px monospace';
  ctx.fillText('CHECKSUM VERIFIED OFFLINE', 64, 428);

  ctx.fillStyle = '#dceadf';
  ctx.fillRect(42, 504, 390, 68);
  ctx.fillStyle = '#1d4a35';
  ctx.font = '700 22px monospace';
  ctx.fillText('ORIGINAL SAVED UNTOUCHED', 56, 546);

  ctx.fillStyle = '#4c6176';
  ctx.font = '500 15px sans-serif';
  ctx.fillText('Saved & locked offline in Siloed', 42, 612);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  return tex;
}

function makeWarrantyTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 512;
  canvas.height = 660;
  const ctx = canvas.getContext('2d');
  if (!ctx) return new THREE.CanvasTexture(canvas);

  ctx.fillStyle = '#f3f8f4';
  ctx.fillRect(0, 0, 512, 660);

  ctx.fillStyle = '#dceadf';
  ctx.fillRect(22, 22, 468, 102);

  drawRightEdgeTab(ctx, '#bdd9c5', '#1d4a35', '03 · WARRANTY CARD');

  ctx.strokeStyle = '#acc8b5';
  ctx.lineWidth = 4;
  ctx.strokeRect(20, 20, 472, 620);

  ctx.fillStyle = '#1d3a2c';
  ctx.font = '600 28px Georgia, serif';
  ctx.fillText('Appliance Warranty', 42, 72);

  ctx.fillStyle = '#2d5c45';
  ctx.font = '700 17px monospace';
  ctx.fillText('WARRANTY · SAMPLE-8810', 42, 104);

  ctx.strokeStyle = 'rgba(29, 58, 44, 0.2)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(42, 152);
  ctx.lineTo(432, 152);
  ctx.stroke();

  ctx.fillStyle = '#2d4739';
  ctx.font = '500 20px monospace';
  ctx.fillText('DATE  : Nov 12, 2024', 42, 198);
  ctx.fillText('SERIAL: •••• 8810', 42, 240);
  ctx.fillText('COVER : 24 Months', 42, 282);

  for (let y = 332; y <= 464; y += 44) {
    ctx.strokeStyle = 'rgba(29, 58, 44, 0.14)';
    ctx.beginPath();
    ctx.moveTo(42, y);
    ctx.lineTo(432, y);
    ctx.stroke();
  }

  ctx.fillStyle = '#dceadf';
  ctx.fillRect(42, 504, 390, 68);
  ctx.fillStyle = '#1d4a35';
  ctx.font = '700 22px monospace';
  ctx.fillText('2 PAGES · VERIFIED COPY', 58, 546);

  ctx.fillStyle = '#476354';
  ctx.font = '500 15px sans-serif';
  ctx.fillText('Saved & locked offline in Siloed', 42, 612);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  return tex;
}

function makePaperBackTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 256;
  canvas.height = 330;
  const ctx = canvas.getContext('2d');
  if (!ctx) return new THREE.CanvasTexture(canvas);

  ctx.fillStyle = '#ece2d2';
  ctx.fillRect(0, 0, 256, 330);
  ctx.strokeStyle = '#d4c6b0';
  ctx.lineWidth = 3;
  ctx.strokeRect(14, 14, 228, 302);

  ctx.fillStyle = 'rgba(69, 58, 46, 0.32)';
  ctx.font = '700 13px monospace';
  ctx.textAlign = 'center';
  ctx.fillText('SILOED VAULT', 128, 158);
  ctx.font = '500 11px monospace';
  ctx.fillText('AES-256-GCM OFFLINE', 128, 178);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function makeShadowTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 256;
  canvas.height = 256;
  const ctx = canvas.getContext('2d');
  if (!ctx) return new THREE.CanvasTexture(canvas);

  const grad = ctx.createRadialGradient(128, 128, 30, 128, 128, 122);
  grad.addColorStop(0, 'rgba(51, 38, 25, 0.30)');
  grad.addColorStop(0.6, 'rgba(51, 38, 25, 0.14)');
  grad.addColorStop(1, 'rgba(51, 38, 25, 0)');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, 256, 256);

  const tex = new THREE.CanvasTexture(canvas);
  return tex;
}

interface FallbackDocCard {
  id: string;
  toneClass: string;
  headerBg: string;
  accentColor: string;
  tabLabel: string;
  title: string;
  subtitle: string;
  lines: string[];
  badge: string;
}

const FALLBACK_DOCS: readonly FallbackDocCard[] = [
  {
    id: 'meralco',
    toneClass: 'is-meralco',
    headerBg: '#fbebd3',
    accentColor: '#7a4510',
    tabLabel: '01 · BILL',
    title: 'Meralco Bill',
    subtitle: 'ELECTRIC BILL · AUG 2025',
    lines: ['ACCT: •••• •••• 0000', 'DUE : Aug 24, 2025', 'USAGE: 318 kWh'],
    badge: 'TOTAL PHP 3,820.50',
  },
  {
    id: 'gcash',
    toneClass: 'is-gcash',
    headerBg: '#dce9f7',
    accentColor: '#365675',
    tabLabel: '02 · RECEIPT',
    title: 'GCash Receipt',
    subtitle: 'PAYMENT · SAMPLE-0042',
    lines: ['DATE: Aug 1, 2025', 'REF : •••• 0042', 'SENT: PHP 1,450.00'],
    badge: 'ORIGINAL SAVED UNTOUCHED',
  },
  {
    id: 'warranty',
    toneClass: 'is-warranty',
    headerBg: '#dceadf',
    accentColor: '#2d5c45',
    tabLabel: '03 · WARRANTY',
    title: 'Appliance Warranty',
    subtitle: 'WARRANTY · SAMPLE-8810',
    lines: ['DATE  : Nov 12, 2024', 'SERIAL: •••• 8810', 'COVER : 24 Months'],
    badge: '2 PAGES · VERIFIED COPY',
  },
];

export function HeroVaultStage({ motionPaused, lang }: HeroVaultStageProps) {
  const viewportRef = useRef<HTMLDivElement | null>(null);
  const canvasHostRef = useRef<HTMLDivElement | null>(null);
  const motionPausedRef = useRef(motionPaused);
  const activeIndexRef = useRef(0);
  const syncLoopRef = useRef<(() => void) | null>(null);
  const triggerTransitionRef = useRef<
    ((targetIdx: number, direction: 1 | -1) => void) | null
  >(null);

  const [webglFailed, setWebglFailed] = useState(false);
  const [activeIndex, setActiveIndex] = useState(0);

  motionPausedRef.current = motionPaused;

  const navigateTo = useCallback((nextIdx: number, forcedDir?: 1 | -1) => {
    const normalized =
      ((nextIdx % STACK_DOC_COUNT) + STACK_DOC_COUNT) % STACK_DOC_COUNT;
    const current = activeIndexRef.current;
    if (normalized === current) return;

    const forwardSteps =
      (normalized - current + STACK_DOC_COUNT) % STACK_DOC_COUNT;
    const direction: 1 | -1 =
      forcedDir ?? (forwardSteps <= STACK_DOC_COUNT / 2 ? 1 : -1);

    activeIndexRef.current = normalized;
    setActiveIndex(normalized);
    triggerTransitionRef.current?.(normalized, direction);
  }, []);

  const goNext = useCallback(() => {
    navigateTo(activeIndexRef.current + 1, 1);
  }, [navigateTo]);

  const goPrev = useCallback(() => {
    navigateTo(activeIndexRef.current - 1, -1);
  }, [navigateTo]);

  useEffect(() => {
    syncLoopRef.current?.();
  }, [motionPaused]);

  useEffect(() => {
    const host = canvasHostRef.current;
    const viewport = viewportRef.current;
    if (!host || !viewport) return;

    let renderer: THREE.WebGLRenderer | null = null;
    try {
      const canvas = document.createElement('canvas');
      const gl =
        canvas.getContext('webgl2', { antialias: true, alpha: true }) ||
        canvas.getContext('webgl', { antialias: true, alpha: true });
      if (!gl) {
        setWebglFailed(true);
        return;
      }
      renderer = new THREE.WebGLRenderer({
        canvas,
        context: gl,
        antialias: true,
        alpha: true,
        powerPreference: 'high-performance',
      });
    } catch {
      setWebglFailed(true);
      return;
    }

    const width = Math.max(host.clientWidth, 180);
    const height = Math.max(host.clientHeight, 180);
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    renderer.setSize(width, height, false);
    renderer.domElement.style.width = '100%';
    renderer.domElement.style.height = '100%';
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.04;

    host.innerHTML = '';
    host.appendChild(renderer.domElement);

    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0xefe7da);

    const camera = new THREE.PerspectiveCamera(34, width / height, 0.1, 40);
    const updateCameraDistance = (aspect: number) => {
      const baseZ = 9.05;
      camera.position.set(
        0.18,
        0.08,
        aspect < 1.12 ? Math.min(baseZ / (aspect / 1.12), 11.4) : baseZ
      );
      camera.lookAt(0.16, -0.02, 0);
    };
    updateCameraDistance(width / height);

    // Warm archival daylight lighting
    const ambient = new THREE.AmbientLight(0xfff6e9, 0.96);
    scene.add(ambient);

    const keyLight = new THREE.DirectionalLight(0xfffaf2, 0.86);
    keyLight.position.set(3.4, 5.2, 6.2);
    scene.add(keyLight);

    const rimLight = new THREE.DirectionalLight(0x7fd1a4, 0.42);
    rimLight.position.set(-4.2, -2.0, 3.2);
    scene.add(rimLight);

    const rootGroup = new THREE.Group();
    scene.add(rootGroup);

    const geometries: THREE.BufferGeometry[] = [];
    const materials: THREE.Material[] = [];
    const textures: THREE.Texture[] = [];

    // Subtle Archival Forest Green lock ring framing behind the stack
    const ringGeo = new THREE.TorusGeometry(2.58, 0.04, 20, 72);
    geometries.push(ringGeo);
    const ringMat = new THREE.MeshStandardMaterial({
      color: 0x2f6b4f,
      roughness: 0.36,
      metalness: 0.28,
    });
    materials.push(ringMat);
    const ring = new THREE.Mesh(ringGeo, ringMat);
    ring.position.set(0.22, -0.02, -1.55);
    ring.rotation.set(0.22, -0.24, 0);
    rootGroup.add(ring);

    // Shared 3D paper geometry (real thickness + soft contact shadow)
    const cardGeo = new THREE.BoxGeometry(2.58, 3.32, 0.044);
    const shadowGeo = new THREE.PlaneGeometry(3.15, 3.85);
    geometries.push(cardGeo, shadowGeo);

    const backTex = makePaperBackTexture();
    const shadowTex = makeShadowTexture();
    const docTextures = [
      makeMeralcoTexture(),
      makeGCashTexture(),
      makeWarrantyTexture(),
    ];
    textures.push(backTex, shadowTex, ...docTextures);

    const edgeMat = new THREE.MeshStandardMaterial({
      color: 0xd9ccb8,
      roughness: 0.82,
      metalness: 0.02,
    });
    const backMat = new THREE.MeshStandardMaterial({
      map: backTex,
      roughness: 0.72,
      metalness: 0.02,
    });
    materials.push(edgeMat, backMat);

    // Corner lock pips attached to the active front card
    const pipGeo = new THREE.SphereGeometry(0.072, 16, 16);
    geometries.push(pipGeo);
    const pipMat = new THREE.MeshStandardMaterial({
      color: 0x2f6b4f,
      roughness: 0.32,
      metalness: 0.18,
    });
    materials.push(pipMat);

    const cornerFrame = new THREE.Group();
    const cornerOffsets: Array<[number, number]> = [
      [-1.26, 1.62],
      [1.26, 1.62],
      [1.26, -1.62],
      [-1.26, -1.62],
    ];
    cornerOffsets.forEach(([cx, cy]) => {
      const pip = new THREE.Mesh(pipGeo, pipMat);
      pip.position.set(cx, cy, 0.055);
      cornerFrame.add(pip);
    });
    rootGroup.add(cornerFrame);

    interface CardEntry {
      index: number;
      group: THREE.Group;
      mesh: THREE.Mesh;
      frontMat: THREE.MeshStandardMaterial;
      hoverLift: number;
    }

    const cards: CardEntry[] = docTextures.map((tex, index) => {
      const frontMat = new THREE.MeshStandardMaterial({
        map: tex,
        roughness: 0.54,
        metalness: 0.02,
      });
      const shadowMat = new THREE.MeshBasicMaterial({
        map: shadowTex,
        transparent: true,
        opacity: 0.72,
        depthWrite: false,
      });
      materials.push(frontMat, shadowMat);

      const cardMaterials = [
        edgeMat,
        edgeMat,
        edgeMat,
        edgeMat,
        frontMat,
        backMat,
      ];

      const group = new THREE.Group();
      const mesh = new THREE.Mesh(cardGeo, cardMaterials);
      mesh.userData.cardIndex = index;
      group.add(mesh);

      const shadowMesh = new THREE.Mesh(shadowGeo, shadowMat);
      shadowMesh.position.set(0.08, -0.1, -0.045);
      group.add(shadowMesh);

      rootGroup.add(group);
      return { index, group, mesh, frontMat, hoverLift: 0 };
    });

    const cardMeshes = cards.map((c) => c.mesh);
    const raycaster = new THREE.Raycaster();
    const ndc = new THREE.Vector2();

    // Animation & interaction state
    const TRANSITION_DURATION_MS = 540;
    let fromActive = activeIndexRef.current;
    let toActive = activeIndexRef.current;
    let transitionDir: 1 | -1 = 1;
    let transitionStart = 0;
    let isTransitioning = false;

    let pointerX = 0;
    let pointerY = 0;
    let smoothX = 0;
    let smoothY = 0;
    let hoveredCard: number | null = null;

    let pointerDown = false;
    let activePointerId: number | null = null;
    let dragStartX = 0;
    let dragStartY = 0;
    let dragDeltaX = 0;
    let isDragging = false;
    let smoothDrag = 0;

    let visible = true;
    let rafId = 0;
    let elapsed = 0;
    let lastTs = performance.now();

    const updateCursor = () => {
      if (isDragging) {
        viewport.style.cursor = 'grabbing';
      } else if (hoveredCard !== null) {
        viewport.style.cursor = 'pointer';
      } else {
        viewport.style.cursor = 'grab';
      }
    };

    const pickCardAtClient = (clientX: number, clientY: number): number | null => {
      const rect = viewport.getBoundingClientRect();
      if (!rect.width || !rect.height) return null;
      ndc.x = ((clientX - rect.left) / rect.width) * 2 - 1;
      ndc.y = -((clientY - rect.top) / rect.height) * 2 + 1;
      raycaster.setFromCamera(ndc, camera);
      const hits = raycaster.intersectObjects(cardMeshes, false);
      if (hits.length === 0) return null;
      const idx = hits[0].object.userData.cardIndex;
      return typeof idx === 'number' ? idx : null;
    };

    const stopLoop = () => {
      if (rafId !== 0) {
        window.cancelAnimationFrame(rafId);
        rafId = 0;
      }
    };

    const applySceneState = (now: number) => {
      if (!renderer) return;

      let progress = 1;
      if (isTransitioning) {
        progress = Math.min(
          (now - transitionStart) / TRANSITION_DURATION_MS,
          1
        );
        if (progress >= 1) {
          isTransitioning = false;
          fromActive = toActive;
        }
      }

      const scrollTilt = motionPausedRef.current
        ? 0
        : Math.min(window.scrollY / 900, 1) * 0.14;
      const idleSway = motionPausedRef.current
        ? 0
        : Math.sin(elapsed * 0.55) * 0.055;

      rootGroup.rotation.y = smoothX * 0.16 + idleSway;
      rootGroup.rotation.x = smoothY * 0.08 + scrollTilt;
      ring.rotation.z = elapsed * 0.12 + toActive * 0.45;

      const dragNorm = Math.max(-1, Math.min(1, smoothDrag));

      cards.forEach((card) => {
        const fromSlot = computeStackSlot(card.index, fromActive);
        const toSlot = computeStackSlot(card.index, toActive);
        const pose = isTransitioning
          ? computeCardTransitionPose(fromSlot, toSlot, progress, transitionDir)
          : STACK_SLOTS[toSlot];

        // Hover peek-out on underneath cards (clear invitation to click!)
        const targetHover =
          !isTransitioning && !isDragging && hoveredCard === card.index && toSlot > 0
            ? 1
            : 0;
        card.hoverLift += (targetHover - card.hoverLift) * 0.16;

        let x = pose.x;
        let y = pose.y;
        let z = pose.z;
        let rotX = pose.rotX;
        let rotY = pose.rotY;
        let rotZ = pose.rotZ;
        const scale = pose.scale + card.hoverLift * 0.025;

        // Gentle vertical breathing when motion is active
        if (!motionPausedRef.current && !isTransitioning) {
          y += Math.sin(elapsed * 1.05 + card.index * 1.9) * 0.04;
        }

        // Hover lift slides peeking cards out smoothly to the right & forward
        if (card.hoverLift > 0.001) {
          x += 0.28 * card.hoverLift;
          y += 0.1 * card.hoverLift;
          z += 0.18 * card.hoverLift;
          rotY += 0.07 * card.hoverLift;
          rotZ += 0.03 * card.hoverLift;
        }

        // Real-time drag peel feedback
        if (Math.abs(dragNorm) > 0.001 && !isTransitioning) {
          if (toSlot === 0) {
            x += dragNorm * 1.1;
            z += Math.abs(dragNorm) * 0.24;
            rotY -= dragNorm * 0.26;
            rotZ -= dragNorm * 0.1;
          } else if (toSlot === 1 && dragNorm < 0) {
            const pull = Math.abs(dragNorm);
            x -= pull * 0.24;
            z += pull * 0.24;
            rotY += pull * 0.08;
          } else if (toSlot === 2 && dragNorm > 0) {
            const pull = dragNorm;
            x += pull * 0.32;
            z += pull * 0.26;
            rotY -= pull * 0.08;
          }
        }

        card.group.position.set(x, y, z);
        card.group.rotation.set(rotX, rotY, rotZ);
        card.group.scale.setScalar(scale);

        const brightness = Math.min(1, pose.tint + card.hoverLift * 0.07);
        card.frontMat.color.setRGB(brightness, brightness, brightness);

        // Lock corner framing pips smoothly onto the active front card
        if (card.index === toActive) {
          cornerFrame.position.copy(card.group.position);
          cornerFrame.rotation.copy(card.group.rotation);
          const pipScale = isTransitioning
            ? 0.88 + 0.12 * easeInOutCubic(progress)
            : scale;
          cornerFrame.scale.setScalar(pipScale);
        }
      });

      renderer.render(scene, camera);
    };

    const renderFrame = (now: number) => {
      rafId = 0;
      const keepAnimating =
        shouldAnimateStage(visible, motionPausedRef.current) ||
        (visible && (isTransitioning || isDragging || Math.abs(smoothDrag) > 0.005));

      if (!keepAnimating || !renderer) {
        return;
      }

      const dt = Math.min((now - lastTs) / 1000, 0.05);
      lastTs = now;
      if (!motionPausedRef.current) {
        elapsed += dt;
      }

      smoothX += (pointerX - smoothX) * 0.08;
      smoothY += (pointerY - smoothY) * 0.08;

      const targetDrag = isDragging
        ? dragDeltaX / Math.max(viewport.clientWidth * 0.42, 140)
        : 0;
      smoothDrag += (targetDrag - smoothDrag) * (isDragging ? 0.32 : 0.16);

      applySceneState(now);
      rafId = window.requestAnimationFrame(renderFrame);
    };

    const ensureLoopRunning = () => {
      if (rafId === 0 && visible) {
        lastTs = performance.now();
        rafId = window.requestAnimationFrame(renderFrame);
      }
    };

    const syncLoop = () => {
      if (shouldAnimateStage(visible, motionPausedRef.current)) {
        ensureLoopRunning();
      } else {
        stopLoop();
        isTransitioning = false;
        fromActive = toActive;
        smoothDrag = 0;
        applySceneState(performance.now());
      }
    };
    syncLoopRef.current = syncLoop;

    triggerTransitionRef.current = (targetIdx: number, direction: 1 | -1) => {
      if (motionPausedRef.current) {
        fromActive = targetIdx;
        toActive = targetIdx;
        isTransitioning = false;
        smoothDrag = 0;
        applySceneState(performance.now());
        return;
      }

      fromActive = toActive;
      toActive = targetIdx;
      transitionDir = direction;
      transitionStart = performance.now();
      isTransitioning = true;
      smoothDrag = 0;
      ensureLoopRunning();
    };

    const onPointerDown = (ev: PointerEvent) => {
      if (ev.button !== 0) return;
      pointerDown = true;
      activePointerId = ev.pointerId;
      dragStartX = ev.clientX;
      dragStartY = ev.clientY;
      dragDeltaX = 0;
      isDragging = false;
      try {
        viewport.setPointerCapture(ev.pointerId);
      } catch {
        // Ignore if capture is unsupported
      }
      updateCursor();
    };

    const onPointerMove = (ev: PointerEvent) => {
      const rect = viewport.getBoundingClientRect();
      if (!rect.width || !rect.height) return;
      pointerX = ((ev.clientX - rect.left) / rect.width - 0.5) * 2;
      pointerY = ((ev.clientY - rect.top) / rect.height - 0.5) * 2;

      if (pointerDown && activePointerId === ev.pointerId) {
        const dx = ev.clientX - dragStartX;
        const dy = ev.clientY - dragStartY;
        if (!isDragging && Math.abs(dx) > 8 && Math.abs(dx) > Math.abs(dy) * 0.9) {
          isDragging = true;
        }
        if (isDragging) {
          dragDeltaX = dx;
          ensureLoopRunning();
        }
      } else {
        hoveredCard = pickCardAtClient(ev.clientX, ev.clientY);
      }
      updateCursor();
    };

    const onPointerUp = (ev: PointerEvent) => {
      if (!pointerDown || activePointerId !== ev.pointerId) return;
      const wasDragging = isDragging;
      const finalDx = dragDeltaX;

      pointerDown = false;
      activePointerId = null;
      isDragging = false;
      dragDeltaX = 0;

      try {
        if (viewport.hasPointerCapture(ev.pointerId)) {
          viewport.releasePointerCapture(ev.pointerId);
        }
      } catch {
        // Ignore
      }

      if (wasDragging) {
        if (finalDx < -40) {
          goNext();
        } else if (finalDx > 40) {
          goPrev();
        } else {
          ensureLoopRunning();
        }
      } else {
        const hitIndex = pickCardAtClient(ev.clientX, ev.clientY);
        if (hitIndex !== null) {
          if (hitIndex === activeIndexRef.current) {
            goNext();
          } else {
            navigateTo(hitIndex);
          }
        }
      }

      hoveredCard = pickCardAtClient(ev.clientX, ev.clientY);
      updateCursor();
    };

    const onPointerCancel = () => {
      pointerDown = false;
      activePointerId = null;
      isDragging = false;
      dragDeltaX = 0;
      updateCursor();
    };

    const onPointerLeave = () => {
      pointerX = 0;
      pointerY = 0;
      hoveredCard = null;
      if (!pointerDown) {
        updateCursor();
      }
    };

    viewport.addEventListener('pointerdown', onPointerDown);
    viewport.addEventListener('pointermove', onPointerMove);
    viewport.addEventListener('pointerup', onPointerUp);
    viewport.addEventListener('pointercancel', onPointerCancel);
    viewport.addEventListener('pointerleave', onPointerLeave);
    updateCursor();

    const observer = new IntersectionObserver(
      (entries) => {
        visible = entries[0]?.isIntersecting ?? true;
        syncLoop();
      },
      { threshold: 0.05 }
    );
    observer.observe(viewport);

    const onResize = () => {
      if (!renderer) return;
      const w = Math.max(host.clientWidth, 180);
      const h = Math.max(host.clientHeight, 180);
      camera.aspect = w / h;
      updateCameraDistance(camera.aspect);
      camera.updateProjectionMatrix();
      renderer.setSize(w, h, false);
      applySceneState(performance.now());
    };
    window.addEventListener('resize', onResize);
    const resizeObserver =
      typeof ResizeObserver !== 'undefined' ? new ResizeObserver(onResize) : null;
    resizeObserver?.observe(host);

    // Draw initial crisp frame immediately, then start loop only if allowed
    applySceneState(performance.now());
    syncLoop();

    return () => {
      syncLoopRef.current = null;
      triggerTransitionRef.current = null;
      stopLoop();
      observer.disconnect();
      resizeObserver?.disconnect();
      viewport.removeEventListener('pointerdown', onPointerDown);
      viewport.removeEventListener('pointermove', onPointerMove);
      viewport.removeEventListener('pointerup', onPointerUp);
      viewport.removeEventListener('pointercancel', onPointerCancel);
      viewport.removeEventListener('pointerleave', onPointerLeave);
      window.removeEventListener('resize', onResize);
      geometries.forEach((g) => g.dispose());
      materials.forEach((m) => m.dispose());
      textures.forEach((tex) => tex.dispose());
      renderer?.dispose();
    };
  }, [goNext, goPrev, navigateTo]);

  const handleKeyDown = (ev: React.KeyboardEvent<HTMLDivElement>) => {
    if (ev.key === 'ArrowRight' || ev.key === 'ArrowDown') {
      ev.preventDefault();
      goNext();
    } else if (ev.key === 'ArrowLeft' || ev.key === 'ArrowUp') {
      ev.preventDefault();
      goPrev();
    } else if (ev.key === 'Home') {
      ev.preventDefault();
      navigateTo(0);
    } else if (ev.key === 'End') {
      ev.preventDefault();
      navigateTo(STACK_DOC_COUNT - 1);
    }
  };

  const t = COPY[lang].hero;
  const activeDoc = t.stageDocs[activeIndex];

  return (
    <div className="stage-card">
      <div className="stage-header">
        <strong>{t.stageLabel}</strong>
        <span className="stage-pill">{t.stagePill}</span>
      </div>

      <div
        className="stage-viewport"
        ref={viewportRef}
        tabIndex={0}
        role="region"
        aria-roledescription="carousel"
        aria-label={t.stageLabel}
        onKeyDown={handleKeyDown}
      >
        <div
          className="stage-canvas-layer"
          ref={canvasHostRef}
          aria-hidden={webglFailed}
        />

        {webglFailed && (
          <div
            className="stage-fallback"
            data-testid="hero-stage-fallback"
            data-active-index={activeIndex}
          >
            <div className="stage-fallback-ring" aria-hidden="true" />
            <div className="stage-fallback-stack">
              {FALLBACK_DOCS.map((doc, idx) => {
                const slot = computeStackSlot(idx, activeIndex);
                const isFront = slot === 0;
                return (
                  <button
                    key={doc.id}
                    type="button"
                    className={`stage-fallback-card ${doc.toneClass} is-slot-${slot}`}
                    aria-pressed={isFront}
                    onClick={() => (isFront ? goNext() : navigateTo(idx))}
                  >
                    <span
                      className="stage-fallback-tab"
                      style={{ color: doc.accentColor }}
                    >
                      {doc.tabLabel}
                    </span>
                    <span
                      className="stage-fallback-head"
                      style={{ backgroundColor: doc.headerBg }}
                    >
                      <span className="stage-fallback-title">{doc.title}</span>
                      <span
                        className="stage-fallback-sub mono"
                        style={{ color: doc.accentColor }}
                      >
                        {doc.subtitle}
                      </span>
                    </span>
                    <span className="stage-fallback-lines mono">
                      {doc.lines.map((line) => (
                        <span key={line}>{line}</span>
                      ))}
                    </span>
                    <span className="stage-fallback-badge mono">
                      {doc.badge}
                    </span>
                  </button>
                );
              })}
            </div>
          </div>
        )}
      </div>

      <div
        className="stage-controls"
        role="group"
        aria-label={t.stageControlsLabel}
      >
        <div className="stage-nav-row">
          <button
            type="button"
            className="stage-nav-btn"
            onClick={goPrev}
          >
            ← {t.stagePrev}
          </button>

          <div
            className="stage-status"
            aria-live="polite"
            data-testid="stage-active-status"
          >
            <span className="stage-page-count mono">
              {activeIndex + 1} / {STACK_DOC_COUNT}
            </span>
            <span className="stage-doc-name">{activeDoc.fullTitle}</span>
          </div>

          <button
            type="button"
            className="stage-nav-btn"
            onClick={goNext}
          >
            {t.stageNext} →
          </button>
        </div>

        <div
          className="stage-doc-tabs"
          role="group"
          aria-label={t.stageDocSelectLabel}
        >
          {t.stageDocs.map((doc, idx) => (
            <button
              key={doc.id}
              type="button"
              className={`stage-doc-tab is-tone-${doc.id}`}
              aria-pressed={activeIndex === idx}
              onClick={() => navigateTo(idx)}
            >
              <span className="stage-doc-dot" aria-hidden="true" />
              <span>{doc.shortLabel}</span>
            </button>
          ))}
        </div>
      </div>

      <p className="stage-caption">{t.stageCaption}</p>
    </div>
  );
}
