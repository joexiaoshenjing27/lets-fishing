import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';

export class AssetLoader {
  private loader = new GLTFLoader();
  private cache = new Map<string, THREE.Group>();

  public async preloadAll(): Promise<void> {
    const paths = [
      'player_bean.glb',
      'npc_fisherman.glb',
      'fishing_rod.glb',
      'crab_rod.glb',
      'boat.glb',
      'weapons/pistol.glb',
      'weapons/shotgun.glb',
      'weapons/smg.glb',
      'weapons/assault_rifle.glb',
      'weapons/sniper_rifle.glb',
      'weapons/knife.glb',
      'weapons/brass_knuckles.glb',
      'weapons/bow.glb',
      'weapons/dynamite.glb',
      'creatures/fish_generic.glb',
      'creatures/crab.glb',
      'creatures/clam.glb',
      'creatures/shark.glb',
      'creatures/spider_crab.glb',
      'creatures/giant_piranha.glb',
      'creatures/pufferfish.glb',
      'creatures/albatross.glb',
      'creatures/bowhead_whale.glb',
      'props/lighthouse.glb',
      'props/pine_tree.glb',
      'props/palm_tree.glb',
      'props/sell_box.glb',
      'props/grill_box.glb',
      'props/slot_machine.glb',
      'props/shop_stall.glb',
    ];
    await Promise.all(paths.map((p) => this.load(p)));
  }

  public async load(relPath: string): Promise<THREE.Group> {
    if (this.cache.has(relPath)) {
      return this.cache.get(relPath)!;
    }
    const gltf = await this.loader.loadAsync(`./models/${relPath}`);
    const root = gltf.scene;
    root.traverse((obj) => {
      if ((obj as THREE.Mesh).isMesh) {
        const mesh = obj as THREE.Mesh;
        mesh.castShadow = true;
        mesh.receiveShadow = true;
      }
    });
    this.cache.set(relPath, root);
    return root;
  }

  public clone(relPath: string, tintHex?: number, isDrip = false): THREE.Group {
    const orig = this.cache.get(relPath);
    if (!orig) {
      const fallback = new THREE.Group();
      fallback.add(
        new THREE.Mesh(
          new THREE.BoxGeometry(0.5, 0.5, 0.5),
          new THREE.MeshStandardMaterial({ color: tintHex ?? 0xff00ff, flatShading: true })
        )
      );
      return fallback;
    }
    const clone = orig.clone(true);
    clone.traverse((obj) => {
      if ((obj as THREE.Mesh).isMesh) {
        const mesh = obj as THREE.Mesh;
        const oldMat = mesh.material as THREE.MeshStandardMaterial;
        const mat = oldMat.clone();
        mat.flatShading = true;
        if (isDrip) {
          mat.color.setHex(0xffd700);
          mat.metalness = 0.92;
          mat.roughness = 0.14;
          mat.emissive = new THREE.Color(0x6b21a8);
          mat.emissiveIntensity = 0.45;
        } else if (tintHex !== undefined && /Body|Fish|Shell|Crab|Shark/i.test(mat.name || mesh.name)) {
          mat.color.setHex(tintHex);
        }
        mat.needsUpdate = true;
        mesh.material = mat;
      }
    });
    return clone;
  }
}
