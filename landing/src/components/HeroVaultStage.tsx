import { useEffect, useRef, useState } from 'react';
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

function makeMeralcoTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 512;
  canvas.height = 660;
  const ctx = canvas.getContext('2d');
  if (!ctx) return new THREE.CanvasTexture(canvas);

  ctx.fillStyle = '#fff9ee';
  ctx.fillRect(0, 0, 512, 660);

  ctx.strokeStyle = '#d9c5a2';
  ctx.lineWidth = 4;
  ctx.strokeRect(20, 20, 472, 620);

  // Header band
  ctx.fillStyle = '#fbebd3';
  ctx.fillRect(22, 22, 468, 92);

  ctx.fillStyle = '#33281c';
  ctx.font = '600 30px Georgia, serif';
  ctx.fillText('Meralco Bill', 44, 72);

  ctx.fillStyle = '#7a4510';
  ctx.font = '700 18px monospace';
  ctx.fillText('ELECTRIC BILL · AUG 2025', 44, 100);

  ctx.strokeStyle = 'rgba(51, 40, 28, 0.2)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(44, 146);
  ctx.lineTo(468, 146);
  ctx.stroke();

  ctx.fillStyle = '#4b3e30';
  ctx.font = '500 20px monospace';
  ctx.fillText('ACCT:  •••• •••• 0000', 44, 192);
  ctx.fillText('DUE :  Aug 24, 2025', 44, 234);
  ctx.fillText('USAGE: 318 kWh', 44, 276);

  for (let y = 326; y <= 462; y += 44) {
    ctx.strokeStyle = 'rgba(51, 40, 28, 0.14)';
    ctx.beginPath();
    ctx.moveTo(44, y);
    ctx.lineTo(468, y);
    ctx.stroke();
  }

  // Total pill
  ctx.fillStyle = '#dceadf';
  ctx.fillRect(44, 506, 424, 68);
  ctx.fillStyle = '#1d4a35';
  ctx.font = '700 28px monospace';
  ctx.fillText('TOTAL   PHP 3,820.50', 64, 550);

  ctx.fillStyle = '#5e5141';
  ctx.font = '500 16px sans-serif';
  ctx.fillText('Saved & locked offline in Siloed', 44, 614);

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

  ctx.strokeStyle = '#bfd2e6';
  ctx.lineWidth = 4;
  ctx.strokeRect(20, 20, 472, 620);

  ctx.fillStyle = '#dce9f7';
  ctx.fillRect(22, 22, 468, 92);

  ctx.fillStyle = '#243a52';
  ctx.font = '600 30px Georgia, serif';
  ctx.fillText('GCash Receipt', 44, 72);

  ctx.fillStyle = '#3b5875';
  ctx.font = '700 18px monospace';
  ctx.fillText('PAYMENT · SAMPLE-0042', 44, 100);

  ctx.fillStyle = '#3a4b5c';
  ctx.font = '500 20px monospace';
  ctx.fillText('DATE:  Aug 1, 2025', 44, 192);
  ctx.fillText('REF :  •••• 0042', 44, 234);
  ctx.fillText('SENT:  PHP 1,450.00', 44, 276);

  ctx.fillStyle = '#dceadf';
  ctx.fillRect(44, 506, 424, 68);
  ctx.fillStyle = '#1d4a35';
  ctx.font = '700 24px monospace';
  ctx.fillText('ORIGINAL SAVED UNTOUCHED', 64, 548);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  return tex;
}

export function HeroVaultStage({ motionPaused, lang }: HeroVaultStageProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const motionPausedRef = useRef(motionPaused);
  const syncLoopRef = useRef<(() => void) | null>(null);
  const [webglFailed, setWebglFailed] = useState(false);

  motionPausedRef.current = motionPaused;

  useEffect(() => {
    syncLoopRef.current?.();
  }, [motionPaused]);

  useEffect(() => {
    const host = containerRef.current;
    if (!host) return;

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
    renderer.toneMappingExposure = 1.05;

    host.innerHTML = '';
    host.appendChild(renderer.domElement);

    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0xefe7da);

    const camera = new THREE.PerspectiveCamera(34, width / height, 0.1, 40);
    camera.position.set(0.15, 0.2, 8.4);
    camera.lookAt(0, 0, 0);

    // Warm archival daylight lighting
    const ambient = new THREE.AmbientLight(0xfff5e6, 0.92);
    scene.add(ambient);

    const keyLight = new THREE.DirectionalLight(0xfff9f0, 0.85);
    keyLight.position.set(3.5, 5, 6);
    scene.add(keyLight);

    const rimLight = new THREE.DirectionalLight(0x7fd1a4, 0.45);
    rimLight.position.set(-4, -2, 3);
    scene.add(rimLight);

    const rootGroup = new THREE.Group();
    scene.add(rootGroup);

    const geometries: THREE.BufferGeometry[] = [];
    const materials: THREE.Material[] = [];
    const textures: THREE.Texture[] = [];

    // Archival vault base slabs (representing locked document layers)
    const slabGeo = new THREE.BoxGeometry(3.3, 4.1, 0.09);
    geometries.push(slabGeo);

    const backSlabMat = new THREE.MeshStandardMaterial({
      color: 0xd8ccb8,
      roughness: 0.78,
      metalness: 0.04,
    });
    materials.push(backSlabMat);
    const backSlab = new THREE.Mesh(slabGeo, backSlabMat);
    backSlab.position.set(0.55, -0.22, -0.78);
    backSlab.rotation.set(0.06, -0.22, -0.08);
    rootGroup.add(backSlab);

    // Middle GCash receipt card
    const gcashTex = makeGCashTexture();
    textures.push(gcashTex);
    const gcashMat = new THREE.MeshStandardMaterial({
      map: gcashTex,
      roughness: 0.62,
      metalness: 0.02,
    });
    materials.push(gcashMat);
    const gcashCard = new THREE.Mesh(new THREE.PlaneGeometry(2.75, 3.55), gcashMat);
    geometries.push(gcashCard.geometry);
    gcashCard.position.set(0.45, -0.05, -0.22);
    gcashCard.rotation.set(0.04, -0.18, -0.06);
    rootGroup.add(gcashCard);

    // Front Meralco Bill paper card
    const meralcoTex = makeMeralcoTexture();
    textures.push(meralcoTex);
    const meralcoMat = new THREE.MeshStandardMaterial({
      map: meralcoTex,
      roughness: 0.58,
      metalness: 0.02,
    });
    materials.push(meralcoMat);
    const meralcoCard = new THREE.Mesh(
      new THREE.PlaneGeometry(2.85, 3.68),
      meralcoMat
    );
    geometries.push(meralcoCard.geometry);
    meralcoCard.position.set(-0.22, 0.1, 0.32);
    meralcoCard.rotation.set(-0.02, 0.12, 0.035);
    rootGroup.add(meralcoCard);

    // Subtle Archival Forest Green lock ring framing the stack
    const ringGeo = new THREE.TorusGeometry(2.48, 0.042, 20, 72);
    geometries.push(ringGeo);
    const ringMat = new THREE.MeshStandardMaterial({
      color: 0x2f6b4f,
      roughness: 0.36,
      metalness: 0.32,
    });
    materials.push(ringMat);
    const ring = new THREE.Mesh(ringGeo, ringMat);
    ring.position.set(0.08, 0.02, -0.42);
    ring.rotation.set(0.24, -0.25, 0);
    rootGroup.add(ring);

    // Corner lock pips (representing gentle edge framing)
    const pipGeo = new THREE.SphereGeometry(0.085, 16, 16);
    geometries.push(pipGeo);
    const pipMat = new THREE.MeshStandardMaterial({
      color: 0x2f6b4f,
      roughness: 0.32,
      metalness: 0.18,
    });
    materials.push(pipMat);
    const corners: Array<[number, number]> = [
      [-1.4, 1.82],
      [1.4, 1.82],
      [1.4, -1.82],
      [-1.4, -1.82],
    ];
    corners.forEach(([x, y]) => {
      const pip = new THREE.Mesh(pipGeo, pipMat);
      pip.position.set(x, y, 0.06);
      meralcoCard.add(pip);
    });

    let pointerX = 0;
    let pointerY = 0;
    let smoothX = 0;
    let smoothY = 0;
    let visible = true;
    let rafId = 0;
    let elapsed = 0;
    let lastTs = performance.now();

    const onPointerMove = (ev: PointerEvent) => {
      const rect = host.getBoundingClientRect();
      if (!rect.width || !rect.height) return;
      pointerX = ((ev.clientX - rect.left) / rect.width - 0.5) * 2;
      pointerY = ((ev.clientY - rect.top) / rect.height - 0.5) * 2;
    };

    const onPointerLeave = () => {
      pointerX = 0;
      pointerY = 0;
    };

    host.addEventListener('pointermove', onPointerMove);
    host.addEventListener('pointerleave', onPointerLeave);

    const stopLoop = () => {
      if (rafId !== 0) {
        window.cancelAnimationFrame(rafId);
        rafId = 0;
      }
    };

    const drawStaticOrCurrent = () => {
      if (!renderer) return;
      const scrollTilt = motionPausedRef.current
        ? 0
        : Math.min(window.scrollY / 900, 1) * 0.16;
      rootGroup.rotation.y = smoothX * 0.18 + Math.sin(elapsed * 0.55) * 0.07;
      rootGroup.rotation.x = smoothY * 0.1 + scrollTilt;
      meralcoCard.position.y = 0.1 + Math.sin(elapsed * 1.1) * 0.07;
      gcashCard.position.y = -0.05 + Math.cos(elapsed * 0.95) * 0.05;
      ring.rotation.z = elapsed * 0.14;
      renderer.render(scene, camera);
    };

    const renderFrame = (now: number) => {
      rafId = 0;
      if (!shouldAnimateStage(visible, motionPausedRef.current) || !renderer) {
        return;
      }

      const dt = Math.min((now - lastTs) / 1000, 0.05);
      lastTs = now;
      elapsed += dt;
      smoothX += (pointerX - smoothX) * 0.06;
      smoothY += (pointerY - smoothY) * 0.06;

      drawStaticOrCurrent();
      rafId = window.requestAnimationFrame(renderFrame);
    };

    const syncLoop = () => {
      if (shouldAnimateStage(visible, motionPausedRef.current)) {
        if (rafId === 0) {
          lastTs = performance.now();
          rafId = window.requestAnimationFrame(renderFrame);
        }
      } else {
        stopLoop();
        drawStaticOrCurrent();
      }
    };
    syncLoopRef.current = syncLoop;

    const observer = new IntersectionObserver(
      (entries) => {
        visible = entries[0]?.isIntersecting ?? true;
        syncLoop();
      },
      { threshold: 0.05 }
    );
    observer.observe(host);

    const onResize = () => {
      if (!renderer) return;
      const w = Math.max(host.clientWidth, 180);
      const h = Math.max(host.clientHeight, 180);
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
      renderer.setSize(w, h, false);
      drawStaticOrCurrent();
    };
    window.addEventListener('resize', onResize);
    const resizeObserver =
      typeof ResizeObserver !== 'undefined' ? new ResizeObserver(onResize) : null;
    resizeObserver?.observe(host);

    // Draw initial crisp frame immediately, then start loop only if allowed
    drawStaticOrCurrent();
    syncLoop();

    return () => {
      syncLoopRef.current = null;
      stopLoop();
      observer.disconnect();
      resizeObserver?.disconnect();
      host.removeEventListener('pointermove', onPointerMove);
      host.removeEventListener('pointerleave', onPointerLeave);
      window.removeEventListener('resize', onResize);
      geometries.forEach((g) => g.dispose());
      materials.forEach((m) => m.dispose());
      textures.forEach((tex) => tex.dispose());
      renderer?.dispose();
    };
  }, []);

  const t = COPY[lang].hero;

  return (
    <div className="stage-card">
      <div className="stage-header">
        <strong>{t.stageLabel}</strong>
        <span className="stage-pill">{t.stagePill}</span>
      </div>

      <div className="stage-viewport" ref={containerRef}>
        {webglFailed && (
          <div
            data-testid="hero-stage-fallback"
            style={{
              width: '100%',
              height: '100%',
              padding: '1.5rem',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              position: 'relative',
            }}
          >
            <svg
              viewBox="0 0 380 310"
              role="img"
              aria-label="Meralco Bill and GCash Receipt locked offline inside Siloed"
              style={{ width: '100%', height: '100%', maxHeight: '300px' }}
            >
              <circle
                cx="195"
                cy="155"
                r="128"
                fill="none"
                stroke="#2f6b4f"
                strokeWidth="3"
                strokeDasharray="6 6"
                opacity="0.45"
              />
              {/* Back GCash Receipt */}
              <g transform="translate(150 48) rotate(5)">
                <rect
                  width="175"
                  height="218"
                  rx="12"
                  fill="#eef5fc"
                  stroke="#b7cde3"
                  strokeWidth="2"
                />
                <text x="16" y="34" fontSize="14" fontWeight="700" fill="#243a52">
                  GCash Receipt
                </text>
                <text x="16" y="56" fontSize="11" fill="#46607a" fontFamily="monospace">
                  REF: SAMPLE-0042
                </text>
                <text x="16" y="82" fontSize="12" fontWeight="700" fill="#1d4a35" fontFamily="monospace">
                  PHP 1,450.00
                </text>
              </g>
              {/* Front Meralco Bill */}
              <g transform="translate(54 34) rotate(-3)">
                <rect
                  width="196"
                  height="236"
                  rx="14"
                  fill="#fff9ee"
                  stroke="#d9c5a2"
                  strokeWidth="2"
                />
                <rect x="2" y="2" width="192" height="48" rx="12" fill="#fbebd3" />
                <text x="16" y="31" fontSize="16" fontWeight="700" fill="#33281c">
                  Meralco Bill
                </text>
                <text x="16" y="76" fontSize="11.5" fill="#5e5141" fontFamily="monospace">
                  ACCT: •••• •••• 0000
                </text>
                <text x="16" y="98" fontSize="11.5" fill="#5e5141" fontFamily="monospace">
                  DUE : Aug 24, 2025
                </text>
                <rect x="14" y="168" width="168" height="36" rx="8" fill="#dceadf" />
                <text x="26" y="191" fontSize="13.5" fontWeight="700" fill="#1d4a35" fontFamily="monospace">
                  TOTAL PHP 3,820.50
                </text>
              </g>
            </svg>
          </div>
        )}
      </div>

      <p className="stage-caption">{t.stageCaption}</p>
    </div>
  );
}
