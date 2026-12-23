import * as THREE from 'three';
import { ISLANDS, IslandDef } from '../data/gameData';
import { AssetLoader } from './AssetLoader';

export interface InteractablePoint {
  id: string;
  kind: 'npc' | 'shop' | 'sell' | 'grill' | 'casino' | 'slot' | 'volcano';
  islandId: number;
  position: THREE.Vector3;
  labelZh: string;
  labelEn: string;
  mesh?: THREE.Object3D;
}

export class WorldBuilder {
  public waterMesh!: THREE.Mesh;
  public waterUniforms = {
    uTime: { value: 0 },
    uDeepColor: { value: new THREE.Color(0x0b537d) },
    uShallowColor: { value: new THREE.Color(0x28a9c9) },
  };
  public interactables: InteractablePoint[] = [];
  public boatDockPos = new THREE.Vector3(0, 0.3, 35.5);

  public getWaveHeight(x: number, z: number, time: number): number {
    return (
      Math.sin(x * 0.08 + time * 1.4) * 0.22 +
      Math.cos(z * 0.07 + time * 1.15) * 0.18 +
      Math.sin((x + z) * 0.05 - time * 0.9) * 0.12
    );
  }

  public getIslandAt(x: number, z: number): IslandDef | null {
    for (const isl of ISLANDS) {
      const dx = x - isl.x;
      const dz = z - isl.z;
      if (dx * dx + dz * dz <= (isl.radius + 14) ** 2) return isl;
    }
    return null;
  }

  public getGroundHeight(x: number, z: number): number {
    let bestY = -6.0;
    for (const isl of ISLANDS) {
      const dx = x - isl.x;
      const dz = z - isl.z;
      const dist = Math.hypot(dx, dz);

      // Dock bridge extending +Z from each island
      if (Math.abs(dx) <= 3.0 && dz >= isl.radius - 6 && dz <= isl.radius + 9) {
        bestY = Math.max(bestY, 1.15);
      }

      if (dist < isl.radius + 6) {
        const t = Math.max(0, 1 - dist / isl.radius);
        // Gentle beach + flat plateau + volcano rim on Island 5
        let h = -2.2 + Math.pow(t, 0.62) * 5.2;
        if (isl.theme === 'cliffs' && dist < isl.radius * 0.55) {
          h += (1 - dist / (isl.radius * 0.55)) * 5.5;
        }
        if (isl.theme === 'volcano') {
          if (dist < 14) {
            // Crater depression
            h = 7.8 - (1 - dist / 14) * 4.2;
          } else if (dist < 26) {
            h += (1 - Math.abs(dist - 16) / 10) * 5.0;
          }
        }
        // Subtle stylized bumps
        h += Math.sin(x * 0.17) * Math.cos(z * 0.17) * 0.35 * t;
        bestY = Math.max(bestY, h);
      }
    }
    return bestY;
  }

  public build(scene: THREE.Scene, assets: AssetLoader): void {
    // Sky & Sun lighting (bright Landfall low-poly vibe)
    scene.background = new THREE.Color(0x7fd2f5);
    scene.fog = new THREE.FogExp2(0x8cd9f8, 0.0014);

    const hemi = new THREE.HemisphereLight(0xdff6ff, 0x3b6e52, 0.95);
    scene.add(hemi);

    const sun = new THREE.DirectionalLight(0xfff5d6, 1.55);
    sun.position.set(120, 180, 90);
    sun.castShadow = true;
    sun.shadow.mapSize.set(2048, 2048);
    sun.shadow.camera.near = 20;
    sun.shadow.camera.far = 520;
    const d = 95;
    sun.shadow.camera.left = -d;
    sun.shadow.camera.right = d;
    sun.shadow.camera.top = d;
    sun.shadow.camera.bottom = -d;
    scene.add(sun);

    // Sun visual disc
    const sunDisc = new THREE.Mesh(
      new THREE.SphereGeometry(18, 12, 12),
      new THREE.MeshBasicMaterial({ color: 0xfff3a8 })
    );
    sunDisc.position.set(260, 260, -200);
    scene.add(sunDisc);

    // Animated Stylized Ocean
    const waterGeo = new THREE.PlaneGeometry(2400, 2400, 140, 140);
    waterGeo.rotateX(-Math.PI / 2);
    const waterMat = new THREE.ShaderMaterial({
      uniforms: this.waterUniforms,
      transparent: true,
      vertexShader: `
        uniform float uTime;
        varying float vWave;
        varying vec3 vWorldPos;
        void main() {
          vec3 pos = position;
          vec4 wp = modelMatrix * vec4(pos, 1.0);
          float w = sin(wp.x * 0.08 + uTime * 1.4) * 0.22
                  + cos(wp.z * 0.07 + uTime * 1.15) * 0.18
                  + sin((wp.x + wp.z) * 0.05 - uTime * 0.9) * 0.12;
          pos.y += w;
          vWave = w;
          vWorldPos = (modelMatrix * vec4(pos, 1.0)).xyz;
          gl_Position = projectionMatrix * modelViewMatrix * vec4(pos, 1.0);
        }
      `,
      fragmentShader: `
        uniform vec3 uDeepColor;
        uniform vec3 uShallowColor;
        varying float vWave;
        varying vec3 vWorldPos;
        void main() {
          float crest = smoothstep(0.18, 0.44, vWave);
          vec3 col = mix(uDeepColor, uShallowColor, 0.45 + vWave * 0.8);
          col = mix(col, vec3(0.92, 0.98, 1.0), crest * 0.45);
          float distFade = clamp(length(vWorldPos.xz) / 1100.0, 0.0, 0.65);
          col = mix(col, vec3(0.55, 0.85, 0.97), distFade);
          gl_FragColor = vec4(col, 0.91);
        }
      `,
    });
    this.waterMesh = new THREE.Mesh(waterGeo, waterMat);
    this.waterMesh.position.y = 0;
    scene.add(this.waterMesh);

    // Build all 5 Islands
    for (const isl of ISLANDS) {
      this.buildIsland(scene, assets, isl);
    }
  }

  private buildIsland(scene: THREE.Scene, assets: AssetLoader, isl: IslandDef): void {
    const group = new THREE.Group();

    // Sculpted low-poly terrain disc
    const segs = 32;
    const geo = new THREE.PlaneGeometry(isl.radius * 2.3, isl.radius * 2.3, segs, segs);
    geo.rotateX(-Math.PI / 2);
    const pos = geo.attributes.position;
    const colors: number[] = [];
    const cGround = new THREE.Color(isl.groundColor);
    const cSand = new THREE.Color(isl.sandColor);
    const cRock = new THREE.Color(0x52575e);
    const cLava = new THREE.Color(0xff4d12);

    for (let i = 0; i < pos.count; i++) {
      const lx = pos.getX(i);
      const lz = pos.getZ(i);
      const wx = isl.x + lx;
      const wz = isl.z + lz;
      const y = this.getGroundHeight(wx, wz);
      pos.setY(i, y);

      let c = cGround;
      const dist = Math.hypot(lx, lz);
      if (isl.theme === 'volcano' && dist < 11) {
        c = cLava;
      } else if (y < 1.2) {
        c = cSand;
      } else if (y > 5.5) {
        c = cRock;
      }
      colors.push(c.r, c.g, c.b);
    }
    geo.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
    geo.computeVertexNormals();

    const mat = new THREE.MeshStandardMaterial({
      vertexColors: true,
      flatShading: true,
      roughness: 0.88,
    });
    const mesh = new THREE.Mesh(geo, mat);
    mesh.position.set(isl.x, 0, isl.z);
    mesh.receiveShadow = true;
    group.add(mesh);

    // Wooden Dock (+Z side)
    const dockLen = 15;
    const dock = new THREE.Mesh(
      new THREE.BoxGeometry(5.6, 0.45, dockLen),
      new THREE.MeshStandardMaterial({ color: 0x7a512a, flatShading: true, roughness: 0.9 })
    );
    dock.position.set(isl.x, 0.95, isl.z + isl.radius + 1.5);
    dock.castShadow = true;
    dock.receiveShadow = true;
    group.add(dock);

    // Dock pillars
    const pillarMat = new THREE.MeshStandardMaterial({ color: 0x4d3218, flatShading: true });
    for (const px of [-2.4, 2.4]) {
      for (const pz of [isl.radius - 4, isl.radius + 2, isl.radius + 8]) {
        const p = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.25, 3.2, 6), pillarMat);
        p.position.set(isl.x + px, -0.3, isl.z + pz);
        group.add(p);
      }
    }

    // Core Island Stations: NPC, Shop Stall, Sell Box
    const placeOnGround = (obj: THREE.Object3D, ox: number, oz: number, rotY = 0) => {
      const wx = isl.x + ox;
      const wz = isl.z + oz;
      const wy = this.getGroundHeight(wx, wz);
      obj.position.set(wx, wy, wz);
      obj.rotation.y = rotY;
      group.add(obj);
      return new THREE.Vector3(wx, wy, wz);
    };

    const npc = assets.clone('npc_fisherman.glb');
    const npcPos = placeOnGround(npc, -6, isl.radius * 0.42, 0.4);
    this.interactables.push({
      id: `npc_${isl.id}`,
      kind: 'npc',
      islandId: isl.id,
      position: npcPos,
      labelZh: `[E] 与 ${isl.npcNameZh} 交谈`,
      labelEn: `[E] Talk to ${isl.npcNameEn}`,
      mesh: npc,
    });

    const shop = assets.clone('props/shop_stall.glb');
    const shopPos = placeOnGround(shop, 8, isl.radius * 0.38, -0.4);
    this.interactables.push({
      id: `shop_${isl.id}`,
      kind: 'shop',
      islandId: isl.id,
      position: shopPos,
      labelZh: '[E] 打开商店 (购买钓竿/饵料/武器/升级)',
      labelEn: '[E] Open Shop (Rods/Baits/Weapons/Upgrades)',
      mesh: shop,
    });

    const sell = assets.clone('props/sell_box.glb');
    const sellPos = placeOnGround(sell, 2.5, isl.radius * 0.56, 0);
    this.interactables.push({
      id: `sell_${isl.id}`,
      kind: 'sell',
      islandId: isl.id,
      position: sellPos,
      labelZh: '[E] 贩卖箱 (卖出捕获的鱼)',
      labelEn: '[E] Sell Box (Sell Caught Fish)',
      mesh: sell,
    });

    // Grill Box on Island 1 & 3+ (unlockable on Island 3 or available via quest)
    if (isl.id === 1 || isl.id === 3 || isl.id === 5) {
      const grill = assets.clone('props/grill_box.glb');
      const grillPos = placeOnGround(grill, -11, isl.radius * 0.22, 0.6);
      this.interactables.push({
        id: `grill_${isl.id}`,
        kind: 'grill',
        islandId: isl.id,
        position: grillPos,
        labelZh: '[E] 烧烤架 (烤鱼售价 1.5x)',
        labelEn: '[E] Grill Box (Cook Fish for 1.5x Value)',
        mesh: grill,
      });
    }

    // Casino Roulette on Island 3 & 4
    if (isl.id === 3 || isl.id === 4) {
      const casinoMesh = new THREE.Mesh(
        new THREE.CylinderGeometry(1.4, 1.2, 1.0, 12),
        new THREE.MeshStandardMaterial({ color: 0x167a3e, flatShading: true })
      );
      const cPos = placeOnGround(casinoMesh, 13, 2, 0);
      casinoMesh.position.y += 0.5;
      this.interactables.push({
        id: `casino_${isl.id}`,
        kind: 'casino',
        islandId: isl.id,
        position: cPos,
        labelZh: '[E] 荒岛轮盘赌 (红/黑/绿 下注)',
        labelEn: '[E] Island Roulette (Bet Black/Red/Green)',
        mesh: casinoMesh,
      });
    }

    // Slot Machine (Reel of Fortune) on Island 4 & 1 (for quick access)
    if (isl.id === 4 || isl.id === 1) {
      const slot = assets.clone('props/slot_machine.glb');
      const sPos = placeOnGround(slot, 13, isl.radius * 0.15, -0.8);
      this.interactables.push({
        id: `slot_${isl.id}`,
        kind: 'slot',
        islandId: isl.id,
        position: sPos,
        labelZh: '[E] 幸运老虎机 (投入极品鱼抽皮肤)',
        labelEn: '[E] Reel of Fortune (Insert Drip Fish for Skins)',
        mesh: slot,
      });
    }

    // Theme-specific landmarks
    if (isl.theme === 'lighthouse') {
      const lh = assets.clone('props/lighthouse.glb');
      placeOnGround(lh, -8, -10, 0);
      for (const [tx, tz] of [[12, -12], [-15, -4], [6, -18]]) {
        placeOnGround(assets.clone('props/pine_tree.glb'), tx, tz, tx);
      }
    } else if (isl.theme === 'forest') {
      for (let i = 0; i < 14; i++) {
        const ang = (i / 14) * Math.PI * 2;
        const r = 10 + (i % 3) * 7;
        placeOnGround(assets.clone('props/pine_tree.glb'), Math.cos(ang) * r, Math.sin(ang) * r, ang);
      }
    } else if (isl.theme === 'desert') {
      for (let i = 0; i < 10; i++) {
        const ang = (i / 10) * Math.PI * 2;
        const r = 13 + (i % 2) * 8;
        placeOnGround(assets.clone('props/palm_tree.glb'), Math.cos(ang) * r, Math.sin(ang) * r, ang);
      }
    } else if (isl.theme === 'cliffs') {
      const rockMat = new THREE.MeshStandardMaterial({ color: 0x5c646d, flatShading: true });
      for (let i = 0; i < 8; i++) {
        const ang = (i / 8) * Math.PI * 2;
        const rock = new THREE.Mesh(new THREE.DodecahedronGeometry(3.2 + (i % 3), 0), rockMat);
        const rp = placeOnGround(rock, Math.cos(ang) * 14, Math.sin(ang) * 14, ang);
        rock.position.y = rp.y + 1.2;
      }
    } else if (isl.theme === 'volcano') {
      const lava = new THREE.Mesh(
        new THREE.CircleGeometry(10.5, 16),
        new THREE.MeshBasicMaterial({ color: 0xff4500 })
      );
      lava.rotation.x = -Math.PI / 2;
      lava.position.set(isl.x, 4.2, isl.z);
      group.add(lava);
      const lavaLight = new THREE.PointLight(0xff5500, 4, 45);
      lavaLight.position.set(isl.x, 8, isl.z);
      group.add(lavaLight);
      this.interactables.push({
        id: 'volcano_crater',
        kind: 'volcano',
        islandId: 5,
        position: new THREE.Vector3(isl.x, 5, isl.z),
        labelZh: '[E] 火山口祭坛 (击败变异弓头鲸后通关！)',
        labelEn: '[E] Volcano Crater (Finish Game after defeating Whale!)',
      });
    }

    scene.add(group);
  }
}
