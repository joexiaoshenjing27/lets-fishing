import * as THREE from 'three';
import {
  BAITS,
  BaitId,
  CREATURES,
  CreatureDef,
  ISLANDS,
  KILL_BONUSES,
  Lang,
  WEAPONS,
  t,
} from '../data/gameData';
import { AssetLoader } from './AssetLoader';
import { AudioManager } from './AudioManager';
import { NetworkClient, RemotePlayerState } from './NetworkClient';
import { InteractablePoint, WorldBuilder } from './WorldBuilder';

export interface InventoryItem {
  uid: string;
  kind: 'rod' | 'weapon' | 'creature' | 'quest';
  id: string;
  nameZh: string;
  nameEn: string;
  // weapon
  ammo?: number;
  maxAmmo?: number;
  // creature
  weight?: number;
  worth?: number;
  isDrip?: boolean;
  isGrilled?: boolean;
  killMult?: number;
}

export interface WorldCreature {
  uid: string;
  def: CreatureDef;
  mesh: THREE.Group;
  pos: THREE.Vector3;
  vel: THREE.Vector3;
  hp: number;
  maxHp: number;
  weight: number;
  isDrip: boolean;
  isDead: boolean;
  killMult: number;
  flopTimer: number;
  attackCooldown: number;
  bossTimer: number;
  hookedByPlayer: boolean;
}

interface ThrownDynamite {
  mesh: THREE.Group;
  pos: THREE.Vector3;
  vel: THREE.Vector3;
  fuse: number;
}

interface RemotePlayerVisual {
  group: THREE.Group;
  line: THREE.Line;
  targetPos: THREE.Vector3;
  targetYaw: number;
  state: RemotePlayerState;
}

export interface EngineCallbacks {
  onHudUpdate: () => void;
  onToast: (msg: string) => void;
  onKillscore: (creatureName: string, bonuses: string[], totalMult: number) => void;
  onInteractPrompt: (text: string | null) => void;
  onFishingPrompt: (status: string | null, chargePct?: number) => void;
  onOpenModal: (kind: InteractablePoint['kind'], islandId: number) => void;
  onChatMessage: (sender: string, text: string) => void;
  onBossUpdate: (name: string | null, hpPct: number, timeSec: number) => void;
  onGameVictory: () => void;
}

export class GameEngine {
  public scene = new THREE.Scene();
  public camera = new THREE.PerspectiveCamera(74, window.innerWidth / window.innerHeight, 0.1, 1400);
  public renderer: THREE.WebGLRenderer;
  public assets = new AssetLoader();
  public audio = new AudioManager();
  public world = new WorldBuilder();
  public net: NetworkClient;

  public lang: Lang = 'zh';
  public running = false;
  public paused = false;
  public modalOpen = false;
  public friendlyFire = true;
  public sharedMoney = true;

  // Player state
  public playerPos = new THREE.Vector3(0, 3.2, 22);
  public playerVel = new THREE.Vector3();
  public yaw = Math.PI; // looking toward ocean (+Z)
  public pitch = 0;
  public grounded = false;
  public hp = 100;
  public maxHp = 100;
  public hunger = 100;
  public money = 50;
  public maxSlots = 5;
  public activeSlot = 0;
  public inventory: (InventoryItem | null)[] = [null, null, null, null, null];
  public ownedBaits: BaitId[] = ['crab_bait'];
  public activeBait: BaitId = 'crab_bait';
  public unlockedIslands = new Set<number>([1]);
  public boatUnlocked = false;
  public grillUnlocked = false;
  public motorLevel = 0; // 0=base, 1=Big Motor, 2=Dual Motors
  public wishboneLevel = 0; // increases Drip chance
  public bulletUpgradeLevel = 0;
  public meleeUpgradeLevel = 0;
  public unlockedSkins: string[] = [];
  public journal = new Map<string, { caught: boolean; drip: boolean; maxWeight: number }>();

  // Quest flags
  public questProgress = {
    i1BeerDone: false,
    i1BossDone: false,
    i2BossDone: false,
    i3GrillDone: false,
    i3BossDone: false,
    i4BossDone: false,
    i5BossDone: false,
  };

  // Boat
  public boatMesh!: THREE.Group;
  public boatPos = new THREE.Vector3(0, 0.3, 38);
  public boatYaw = 0;
  public boatSpeed = 0;
  public drivingBoat = false;
  public boatDriverId: string | null = null;

  // Viewmodel & Fishing
  private vmHolder = new THREE.Group();
  private vmCurrentKey = '';
  private vmRecoil = 0;
  private vmSwing = 0;
  private isAds = false;
  private adsStartTime = 0;
  private fireCooldown = 0;
  private recentYawDelta = 0;
  private yawHistory: { t: number; dy: number }[] = [];

  // Fishing state
  private fishState: 'idle' | 'charging' | 'casting' | 'waiting' | 'biting' | 'reeling' = 'idle';
  private castCharge = 0;
  private baitPos = new THREE.Vector3();
  private baitVel = new THREE.Vector3();
  private baitMesh!: THREE.Mesh;
  private fishLine!: THREE.Line;
  private biteTimer = 0;
  private hookedCreature: WorldCreature | null = null;

  // World entities
  public creatures: WorldCreature[] = [];
  private dynamites: ThrownDynamite[] = [];
  private remotePlayers = new Map<string, RemotePlayerVisual>();
  private tracerLines: { line: THREE.Line; ttl: number }[] = [];

  // Input
  private keys = new Set<string>();
  private mouseDownL = false;
  private mouseDownR = false;
  private eatHoldTimer = 0;
  private clock = new THREE.Clock();
  private elapsed = 0;
  private netSyncTimer = 0;
  private clamRespawnTimer = 0;
  private cb: EngineCallbacks;

  private radarCanvas: HTMLCanvasElement;
  private radarCtx: CanvasRenderingContext2D;

  constructor(canvas: HTMLCanvasElement, radarCanvas: HTMLCanvasElement, cb: EngineCallbacks) {
    this.cb = cb;
    this.radarCanvas = radarCanvas;
    this.radarCtx = radarCanvas.getContext('2d')!;

    this.renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
    this.renderer.setSize(window.innerWidth, window.innerHeight);
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.08;

    this.scene.add(this.camera);
    this.camera.add(this.vmHolder);

    this.net = new NetworkClient({
      onWelcome: (_id, _room, money, islands, boatUnlocked) => {
        if (this.sharedMoney) this.money = money;
        islands.forEach((i) => this.unlockedIslands.add(i));
        if (boatUnlocked) this.boatUnlocked = true;
        this.cb.onHudUpdate();
      },
      onPlayerState: (p) => this.upsertRemotePlayer(p),
      onPlayerLeave: (id) => this.removeRemotePlayer(id),
      onChat: (sender, text) => this.cb.onChatMessage(sender, text),
      onBoatSync: (x, y, z, yaw, driverId) => {
        if (!this.drivingBoat) {
          this.boatPos.set(x, y, z);
          this.boatYaw = yaw;
          this.boatDriverId = driverId;
        }
      },
      onMoneySync: (m) => {
        if (this.sharedMoney) {
          this.money = m;
          this.cb.onHudUpdate();
        }
      },
      onIslandUnlock: (id) => {
        this.unlockedIslands.add(id);
        this.cb.onToast(t(this.lang, `已解锁 ${id} 号岛坐标！查看雷达开船前往`, `Unlocked Island ${id} coordinates! Check Radar`));
      },
      onBoatUnlock: () => {
        this.boatUnlocked = true;
        this.cb.onToast(t(this.lang, '已获得船钥匙！现在可以在码头按 E 开船！', 'Boat Keys unlocked! Press E at the boat to drive!'));
      },
      onPvpHit: (attackerName, dmg) => {
        if (!this.friendlyFire) return;
        this.takePlayerDamage(dmg, `${attackerName}`);
      },
      onBossBroadcast: (bossId, x, y, z) => {
        const def = CREATURES[bossId];
        if (def && !this.creatures.some((c) => c.def.id === bossId && !c.isDead)) {
          this.spawnCreature(def, new THREE.Vector3(x, y, z), false);
        }
      },
      onStatusChange: (_ok, msg) => this.cb.onToast(msg),
    });

    window.addEventListener('resize', () => {
      this.camera.aspect = window.innerWidth / window.innerHeight;
      this.camera.updateProjectionMatrix();
      this.renderer.setSize(window.innerWidth, window.innerHeight);
    });
  }

  public async init(): Promise<void> {
    await this.assets.preloadAll();
    this.world.build(this.scene, this.assets);

    // Boat mesh
    this.boatMesh = this.assets.clone('boat.glb');
    this.boatMesh.position.copy(this.boatPos);
    this.scene.add(this.boatMesh);

    // Bait bobber + Fishing line
    this.baitMesh = new THREE.Mesh(
      new THREE.SphereGeometry(0.14, 8, 8),
      new THREE.MeshStandardMaterial({ color: 0xff3b30, flatShading: true })
    );
    this.baitMesh.visible = false;
    this.scene.add(this.baitMesh);

    const lineGeo = new THREE.BufferGeometry().setFromPoints([new THREE.Vector3(), new THREE.Vector3()]);
    this.fishLine = new THREE.Line(
      lineGeo,
      new THREE.LineBasicMaterial({ color: 0xffffff, linewidth: 2 })
    );
    this.fishLine.visible = false;
    this.scene.add(this.fishLine);

    // Give starting Crab-Fishing Rod
    this.inventory[0] = {
      uid: 'start_crab_rod',
      kind: 'rod',
      id: 'crab_rod',
      nameZh: '钓蟹竿',
      nameEn: 'Crab-Fishing Rod',
    };

    // Spawn initial beach clams on Island 1 and leeches on Island 2
    this.spawnBeachPickups();
    this.setupInputs();
    this.running = true;
    this.loop();
  }

  private spawnBeachPickups() {
    for (let i = 0; i < 6; i++) {
      const ang = (i / 6) * Math.PI * 2;
      const r = 24 + (i % 2) * 3;
      const x = Math.cos(ang) * r;
      const z = Math.sin(ang) * r;
      const y = this.world.getGroundHeight(x, z) + 0.3;
      this.spawnCreature(CREATURES.clam, new THREE.Vector3(x, y, z), false, true);
    }
    // Leeches on Island 2
    const isl2 = ISLANDS[1];
    for (let i = 0; i < 6; i++) {
      const ang = (i / 6) * Math.PI * 2;
      const x = isl2.x + Math.cos(ang) * 18;
      const z = isl2.z + Math.sin(ang) * 18;
      const y = this.world.getGroundHeight(x, z) + 0.3;
      this.spawnCreature(CREATURES.leech, new THREE.Vector3(x, y, z), false, true);
    }
  }

  private setupInputs() {
    window.addEventListener('keydown', (e) => {
      if (this.modalOpen || !this.running) return;
      const activeTag = document.activeElement?.tagName;
      if (activeTag === 'INPUT' || activeTag === 'TEXTAREA') return;

      this.keys.add(e.code);

      if (e.code.startsWith('Digit')) {
        const idx = parseInt(e.code.replace('Digit', ''), 10) - 1;
        if (idx >= 0 && idx < this.maxSlots) {
          this.selectSlot(idx);
        }
      } else if (e.code === 'KeyE') {
        this.handleInteract();
      } else if (e.code === 'KeyQ') {
        this.dropCurrentItem();
      } else if (e.code === 'KeyB') {
        this.cycleBait();
      } else if (e.code === 'KeyR') {
        this.reloadCurrentWeapon();
      } else if (e.code === 'Space' && this.grounded && !this.drivingBoat) {
        this.playerVel.y = 8.4;
        this.grounded = false;
      }
    });

    window.addEventListener('keyup', (e) => {
      this.keys.delete(e.code);
    });

    window.addEventListener('wheel', (e) => {
      if (this.modalOpen || document.pointerLockElement !== this.renderer.domElement) return;
      const dir = e.deltaY > 0 ? 1 : -1;
      this.selectSlot((this.activeSlot + dir + this.maxSlots) % this.maxSlots);
    });

    window.addEventListener('mousemove', (e) => {
      if (document.pointerLockElement !== this.renderer.domElement || this.modalOpen) return;
      const sens = this.isAds ? 0.0012 : 0.0022;
      const dy = -e.movementX * sens;
      this.yaw += dy;
      this.pitch = Math.max(-1.42, Math.min(1.42, this.pitch - e.movementY * sens));
      this.yawHistory.push({ t: this.elapsed, dy });
    });

    window.addEventListener('mousedown', (e) => {
      if (this.modalOpen) return;
      if (document.pointerLockElement !== this.renderer.domElement) {
        this.audio.unlock();
        this.renderer.domElement.requestPointerLock?.();
        return;
      }
      if (e.button === 0) {
        this.mouseDownL = true;
        this.onPrimaryDown();
      } else if (e.button === 2) {
        this.mouseDownR = true;
        this.onSecondaryDown();
      }
    });

    window.addEventListener('mouseup', (e) => {
      if (e.button === 0) {
        this.mouseDownL = false;
        this.onPrimaryUp();
      } else if (e.button === 2) {
        this.mouseDownR = false;
        this.onSecondaryUp();
      }
    });

    window.addEventListener('contextmenu', (e) => e.preventDefault());
  }

  public selectSlot(idx: number) {
    if (this.fishState !== 'idle') this.cancelFishing();
    this.activeSlot = idx;
    this.isAds = false;
    this.cb.onHudUpdate();
  }

  public getHeldItem(): InventoryItem | null {
    return this.inventory[this.activeSlot] ?? null;
  }

  public addInventoryItem(item: InventoryItem): boolean {
    const idx = this.inventory.findIndex((s) => s === null);
    if (idx === -1) {
      this.cb.onToast(t(this.lang, '背包已满！按 Q 丢弃或去商店扩容栏位', 'Inventory full! Press Q to drop or buy extra slots'));
      return false;
    }
    this.inventory[idx] = item;
    this.cb.onHudUpdate();
    return true;
  }

  public addMoney(delta: number) {
    this.money = Math.max(0, Math.round(this.money + delta));
    if (this.net.connected && this.sharedMoney) {
      this.net.send({ type: 'money_delta', delta });
    }
    this.cb.onHudUpdate();
  }

  public cycleBait() {
    if (this.ownedBaits.length === 0) return;
    const i = this.ownedBaits.indexOf(this.activeBait);
    this.activeBait = this.ownedBaits[(i + 1) % this.ownedBaits.length];
    const b = BAITS[this.activeBait];
    this.cb.onToast(t(this.lang, `切换鱼饵：${b.zh}`, `Switched Bait: ${b.en}`));
    this.cb.onHudUpdate();
  }

  private reloadCurrentWeapon() {
    const item = this.getHeldItem();
    if (!item || item.kind !== 'weapon') return;
    const def = WEAPONS[item.id];
    if (!def || def.magSize <= 0) return;
    item.ammo = def.magSize;
    this.audio.playReelTick();
    this.cb.onToast(t(this.lang, '装填完成！', 'Reloaded!'));
    this.cb.onHudUpdate();
  }

  private dropCurrentItem() {
    const item = this.getHeldItem();
    if (!item) return;
    if (item.kind === 'rod') {
      this.cb.onToast(t(this.lang, '钓竿不可丢弃！', 'Cannot drop your fishing rod!'));
      return;
    }
    if (item.kind === 'creature') {
      const def = CREATURES[item.id];
      if (def) {
        const fwd = new THREE.Vector3(0, 0, -1).applyEuler(new THREE.Euler(this.pitch, this.yaw, 0, 'YXZ'));
        const pos = this.playerPos.clone().addScaledVector(fwd, 2.2);
        const c = this.spawnCreature(def, pos, !!item.isDrip, true);
        c.weight = item.weight ?? c.weight;
        c.killMult = item.killMult ?? 1;
        c.vel.copy(fwd).multiplyScalar(7).add(new THREE.Vector3(0, 3, 0));
      }
    }
    this.inventory[this.activeSlot] = null;
    this.cb.onHudUpdate();
  }

  // ---------------- FISHING & COMBAT INPUT ----------------
  private onPrimaryDown() {
    if (this.drivingBoat) return;
    const item = this.getHeldItem();

    if (item?.kind === 'rod') {
      if (this.fishState === 'idle') {
        this.fishState = 'charging';
        this.castCharge = 0;
      } else if (this.fishState === 'waiting' || this.fishState === 'biting') {
        this.reelInStep();
      }
      return;
    }

    if (item?.kind === 'weapon') {
      this.fireWeapon(item);
      return;
    }

    // Bare hands punch!
    this.meleeAttack(14 + this.meleeUpgradeLevel * 8, 2.8, false);
  }

  private onPrimaryUp() {
    if (this.fishState === 'charging') {
      this.castLine();
    }
  }

  private onSecondaryDown() {
    if (this.drivingBoat) return;
    const item = this.getHeldItem();
    if (item?.kind === 'rod') {
      if (this.fishState === 'biting' || this.fishState === 'reeling' || this.fishState === 'waiting') {
        this.reelInStep();
      }
      return;
    }
    if (item?.kind === 'weapon') {
      const def = WEAPONS[item.id];
      if (def?.adsFov) {
        this.isAds = true;
        this.adsStartTime = this.elapsed;
      }
    }
  }

  private onSecondaryUp() {
    this.isAds = false;
    this.eatHoldTimer = 0;
  }

  private castLine() {
    this.audio.playCast();
    this.fishState = 'casting';
    const power = 12 + this.castCharge * 22;
    const fwd = new THREE.Vector3(0, 0, -1).applyEuler(new THREE.Euler(this.pitch, this.yaw, 0, 'YXZ'));
    this.baitPos.copy(this.playerPos).add(new THREE.Vector3(0, 1.5, 0)).addScaledVector(fwd, 1.2);
    this.baitVel.copy(fwd).multiplyScalar(power);
    this.baitVel.y += 5.5;
    this.baitMesh.visible = true;
    this.fishLine.visible = true;
    this.castCharge = 0;
  }

  private cancelFishing() {
    this.fishState = 'idle';
    this.baitMesh.visible = false;
    this.fishLine.visible = false;
    if (this.hookedCreature) {
      this.hookedCreature.hookedByPlayer = false;
      this.hookedCreature = null;
    }
    this.cb.onFishingPrompt(null);
  }

  private reelInStep() {
    this.audio.playReelTick();
    if (this.fishState === 'waiting') {
      this.cancelFishing();
      return;
    }
    if (this.fishState === 'biting') {
      this.fishState = 'reeling';
      // Spawn the hooked creature!
      const bait = BAITS[this.activeBait];
      const pool = bait.pool;
      const chosenId = pool[Math.floor(Math.random() * pool.length)];
      const def = CREATURES[chosenId] || CREATURES.cod;
      const dripChance = def.isBoss ? 0 : 0.08 + this.wishboneLevel * 0.06;
      const isDrip = Math.random() < dripChance;

      const c = this.spawnCreature(def, this.baitPos.clone().add(new THREE.Vector3(0, 0.5, 0)), isDrip, false);
      c.hookedByPlayer = true;
      this.hookedCreature = c;

      if (def.isBoss) {
        this.audio.playBossRoar();
        this.cb.onToast(t(this.lang, `⚠️ 首领出现：${def.zh}！快用武器击杀它！`, `⚠️ BOSS SPAWNED: ${def.en}! Kill it with weapons!`));
        this.net.send({ type: 'boss_spawn', bossId: def.id, x: c.pos.x, y: c.pos.y, z: c.pos.z, hp: c.hp });
      } else {
        this.cb.onToast(t(this.lang, `上钩了：${isDrip ? '✨极品 ' : ''}${def.zh}！右键收线拉上岸！`, `Hooked: ${isDrip ? '✨DRIP ' : ''}${def.en}! Reel it in!`));
      }
    }

    if (this.fishState === 'reeling' && this.hookedCreature) {
      const toPlayer = this.playerPos.clone().sub(this.hookedCreature.pos);
      const dist = toPlayer.length();
      toPlayer.normalize();
      // Pull creature dramatically toward player & upward (classic How to Fish launch!)
      const pullStrength = this.hookedCreature.def.isBoss ? 7.5 : 13.5;
      this.hookedCreature.vel.addScaledVector(toPlayer, pullStrength * 0.45);
      this.hookedCreature.vel.y = Math.max(this.hookedCreature.vel.y, this.hookedCreature.def.isBoss ? 3.5 : 7.5);
      if (dist < 4.5) {
        this.cancelFishing();
      }
    }
  }

  // ---------------- WEAPONS & KILLSCORE ----------------
  private fireWeapon(item: InventoryItem) {
    if (this.fireCooldown > 0) return;
    const def = WEAPONS[item.id];
    if (!def) return;

    this.fireCooldown = 1 / def.fireRate;

    if (def.kind === 'melee') {
      this.meleeAttack(def.damage + this.meleeUpgradeLevel * 12, def.range, true);
      return;
    }

    if (def.kind === 'explosive') {
      if ((item.ammo ?? 0) <= 0) {
        this.cb.onToast(t(this.lang, '炸药已用完，去商店补充！', 'Out of Dynamite! Buy more at Shop'));
        return;
      }
      item.ammo = (item.ammo ?? 1) - 1;
      this.throwDynamite();
      this.cb.onHudUpdate();
      return;
    }

    if (def.magSize > 0) {
      if ((item.ammo ?? 0) <= 0) {
        this.reloadCurrentWeapon();
        return;
      }
      item.ammo = (item.ammo ?? 1) - 1;
    }

    const isLastBullet = def.magSize > 1 && item.ammo === 0;
    const snd = def.isSniper ? 'sniper' : def.kind === 'bow' ? 'bow' : def.id === 'shotgun' ? 'shotgun' : def.id === 'smg' ? 'smg' : 'pistol';
    this.audio.playGunshot(snd);
    this.vmRecoil = Math.min(0.28, this.vmRecoil + def.recoil);
    this.pitch = Math.min(1.42, this.pitch + def.recoil * 0.25);

    const dmg = def.damage * (1 + this.bulletUpgradeLevel * 0.25);
    const origin = this.camera.getWorldPosition(new THREE.Vector3());

    for (let p = 0; p < def.pellets; p++) {
      const spread = this.isAds ? def.spread * 0.25 : def.spread;
      const dir = new THREE.Vector3(
        (Math.random() - 0.5) * spread,
        (Math.random() - 0.5) * spread,
        -1
      )
        .normalize()
        .applyQuaternion(this.camera.quaternion);

      this.raycastShot(origin, dir, def.range, dmg, def.kind, !!def.isSniper, isLastBullet);
    }
    this.cb.onHudUpdate();
  }

  private meleeAttack(dmg: number, range: number, isWeapon: boolean) {
    this.audio.playGunshot('melee');
    this.vmSwing = 1.0;
    const origin = this.camera.getWorldPosition(new THREE.Vector3());
    const dir = new THREE.Vector3(0, 0, -1).applyQuaternion(this.camera.quaternion);
    this.raycastShot(origin, dir, range, dmg, 'melee', false, false, isWeapon);
  }

  private raycastShot(
    origin: THREE.Vector3,
    dir: THREE.Vector3,
    range: number,
    dmg: number,
    kind: 'melee' | 'ranged' | 'bow' | 'explosive',
    isSniper: boolean,
    isLastBullet: boolean,
    isMeleeWeapon = false
  ) {
    let bestDist = range;
    let hitCreature: WorldCreature | null = null;
    let isHeadshot = false;

    for (const c of this.creatures) {
      if (c.isDead) continue;
      const radius = (c.def.isBoss ? 2.1 : 0.75) * c.def.scale;
      const toC = c.pos.clone().add(new THREE.Vector3(0, radius * 0.45, 0)).sub(origin);
      const proj = toC.dot(dir);
      if (proj < 0 || proj > bestDist) continue;
      const closest = origin.clone().addScaledVector(dir, proj);
      const d = closest.distanceTo(c.pos.clone().add(new THREE.Vector3(0, radius * 0.45, 0)));
      if (d <= radius) {
        bestDist = proj;
        hitCreature = c;
        isHeadshot = closest.y > c.pos.y + radius * 0.65;
      }
    }

    // Friendly fire check on remote players
    if (!hitCreature && this.friendlyFire) {
      for (const [id, rp] of this.remotePlayers.entries()) {
        const toP = rp.group.position.clone().add(new THREE.Vector3(0, 1.1, 0)).sub(origin);
        const proj = toP.dot(dir);
        if (proj > 0 && proj < bestDist) {
          const closest = origin.clone().addScaledVector(dir, proj);
          if (closest.distanceTo(rp.group.position.clone().add(new THREE.Vector3(0, 1.1, 0))) < 0.75) {
            this.net.send({ type: 'pvp_hit', targetId: id, dmg: Math.round(dmg * 0.5) });
            this.showHitmarker(false);
            bestDist = proj;
            break;
          }
        }
      }
    }

    // Tracer visual for ranged
    if (kind !== 'melee') {
      const end = origin.clone().addScaledVector(dir, bestDist);
      const geo = new THREE.BufferGeometry().setFromPoints([
        origin.clone().addScaledVector(dir, 0.7).add(new THREE.Vector3(0, -0.1, 0)),
        end,
      ]);
      const line = new THREE.Line(geo, new THREE.LineBasicMaterial({ color: 0xffe066 }));
      this.scene.add(line);
      this.tracerLines.push({ line, ttl: 0.07 });
    }

    if (hitCreature) {
      const finalDmg = isHeadshot ? dmg * 1.6 : dmg;
      this.damageCreature(hitCreature, finalDmg, dir, {
        isHeadshot,
        dist: bestDist,
        kind,
        isSniper,
        isLastBullet,
        isMeleeWeapon,
      });
    }
  }

  private throwDynamite() {
    const mesh = this.assets.clone('weapons/dynamite.glb');
    const fwd = new THREE.Vector3(0, 0, -1).applyQuaternion(this.camera.quaternion);
    const pos = this.playerPos.clone().add(new THREE.Vector3(0, 1.4, 0)).addScaledVector(fwd, 1.0);
    mesh.position.copy(pos);
    this.scene.add(mesh);
    this.dynamites.push({
      mesh,
      pos,
      vel: fwd.multiplyScalar(17).add(new THREE.Vector3(0, 5.5, 0)),
      fuse: 2.2,
    });
  }

  private explodeAt(pos: THREE.Vector3) {
    this.audio.playExplosion();
    // Visual flash sphere
    const flash = new THREE.Mesh(
      new THREE.SphereGeometry(4.5, 10, 10),
      new THREE.MeshBasicMaterial({ color: 0xff6b1a, transparent: true, opacity: 0.85 })
    );
    flash.position.copy(pos);
    this.scene.add(flash);
    setTimeout(() => this.scene.remove(flash), 220);

    for (const c of this.creatures) {
      if (c.isDead) continue;
      const d = c.pos.distanceTo(pos);
      if (d < 10.5) {
        const dir = c.pos.clone().sub(pos).normalize();
        this.damageCreature(c, 240 * (1 - d / 12), dir, {
          isHeadshot: false,
          dist: d,
          kind: 'explosive',
          isSniper: false,
          isLastBullet: false,
          isMeleeWeapon: false,
        });
      }
    }
  }

  private showHitmarker(headshot: boolean) {
    this.audio.playHitmarker(headshot);
    const el = document.getElementById('hitmarker');
    if (!el) return;
    el.style.color = headshot ? '#ffef4d' : '#ff4747';
    el.classList.remove('hidden');
    setTimeout(() => el.classList.add('hidden'), 110);
  }

  private damageCreature(
    c: WorldCreature,
    dmg: number,
    hitDir: THREE.Vector3,
    ctx: {
      isHeadshot: boolean;
      dist: number;
      kind: 'melee' | 'ranged' | 'bow' | 'explosive';
      isSniper: boolean;
      isLastBullet: boolean;
      isMeleeWeapon: boolean;
    }
  ) {
    const wasFullHp = c.hp >= c.maxHp;
    c.hp = Math.max(0, c.hp - dmg);
    c.vel.addScaledVector(hitDir, c.def.isBoss ? 2.5 : 8.5);
    c.vel.y += c.def.isBoss ? 1.5 : 4.2;
    this.showHitmarker(ctx.isHeadshot);

    if (c.hp <= 0 && !c.isDead) {
      c.isDead = true;
      c.hookedByPlayer = false;
      if (this.hookedCreature === c) this.cancelFishing();

      // Calculate How to Fish Killscore Trickshot Bonuses!
      const bonuses: string[] = [];
      let mult = 1.0;
      const addB = (key: keyof typeof KILL_BONUSES) => {
        const b = KILL_BONUSES[key];
        bonuses.push(`${t(this.lang, b.zh, b.en)} +${Math.round(b.mult * 100)}%`);
        mult += b.mult;
      };

      if (ctx.isHeadshot) addB('headshot');
      if (Math.abs(this.recentYawDelta) >= Math.PI * 1.55) addB('spin360');
      if (ctx.isSniper && !this.isAds) addB('noscope');
      if (ctx.isSniper && this.isAds && this.elapsed - this.adsStartTime < 0.55) addB('quickscope');
      if (!this.grounded) addB('aerial');
      const groundAtFish = this.world.getGroundHeight(c.pos.x, c.pos.z);
      if (c.pos.y > Math.max(0.5, groundAtFish) + 1.4) addB('flyfishing');
      if (ctx.dist > 28) addB('longshot');
      if (ctx.dist < 3.5 && ctx.kind === 'ranged') addB('pointblank');
      if (wasFullHp) addB('oneshot');
      if (ctx.kind === 'explosive') addB('explosion');
      if (ctx.kind === 'melee') addB('melee');
      if (ctx.kind === 'bow') addB('archery');
      if (ctx.isLastBullet) addB('lastbullet');

      c.killMult = Number(mult.toFixed(2));
      this.cb.onKillscore(t(this.lang, c.def.zh, c.def.en), bonuses, c.killMult);

      // Record in Fishpedia Journal
      const prev = this.journal.get(c.def.id);
      this.journal.set(c.def.id, {
        caught: true,
        drip: (prev?.drip ?? false) || c.isDrip,
        maxWeight: Math.max(prev?.maxWeight ?? 0, c.weight),
      });

      // Handle Boss defeat progression!
      if (c.def.isBoss) {
        this.onBossDefeated(c.def.id);
      }
    }
  }

  private onBossDefeated(bossId: string) {
    this.audio.playCash();
    if (bossId === 'spider_crab') {
      this.questProgress.i1BossDone = true;
      this.boatUnlocked = true;
      this.unlockedIslands.add(2);
      this.net.send({ type: 'boat_unlock' });
      this.net.send({ type: 'island_unlock', islandId: 2 });
      this.cb.onToast(t(this.lang, '🏆 击败蜘蛛蟹！获得船钥匙 & 2号森林岛坐标！', '🏆 Spider Crab Defeated! Boat Keys & Island 2 Unlocked!'));
    } else if (bossId === 'giant_piranha') {
      this.questProgress.i2BossDone = true;
      this.unlockedIslands.add(3);
      this.net.send({ type: 'island_unlock', islandId: 3 });
      this.cb.onToast(t(this.lang, '🏆 击败大食人鲳！解锁 3号热带荒漠岛！', '🏆 Giant Piranha Defeated! Island 3 Unlocked!'));
    } else if (bossId === 'pufferfish') {
      this.questProgress.i3BossDone = true;
      this.unlockedIslands.add(4);
      this.net.send({ type: 'island_unlock', islandId: 4 });
      this.cb.onToast(t(this.lang, '🏆 击败河鲀！解锁 4号悬崖岛！', '🏆 Pufferfish Defeated! Island 4 Unlocked!'));
    } else if (bossId === 'albatross') {
      this.questProgress.i4BossDone = true;
      this.unlockedIslands.add(5);
      this.net.send({ type: 'island_unlock', islandId: 5 });
      this.cb.onToast(t(this.lang, '🏆 击败信天翁！解锁 5号最终火山岛！', '🏆 Albatross Defeated! Island 5 (Volcano) Unlocked!'));
    } else if (bossId === 'bowhead_whale') {
      this.questProgress.i5BossDone = true;
      this.cb.onToast(t(this.lang, '🌋 击败变异弓头鲸！前往火山口祭坛完成逃生通关！', '🌋 Mutated Bowhead Whale Defeated! Visit the Volcano Crater to win!'));
    }
    this.cb.onHudUpdate();
  }

  public spawnCreature(def: CreatureDef, pos: THREE.Vector3, isDrip: boolean, startDead = false): WorldCreature {
    const mesh = this.assets.clone(def.model, def.color, isDrip);
    mesh.scale.setScalar(def.scale);
    mesh.position.copy(pos);
    this.scene.add(mesh);

    const weight = Number((def.weightMin + Math.random() * (def.weightMax - def.weightMin)).toFixed(2));
    const c: WorldCreature = {
      uid: `${def.id}_${Math.random().toString(36).slice(2, 8)}`,
      def,
      mesh,
      pos: pos.clone(),
      vel: new THREE.Vector3((Math.random() - 0.5) * 3, 2, (Math.random() - 0.5) * 3),
      hp: startDead ? 0 : def.maxHp,
      maxHp: def.maxHp,
      weight,
      isDrip,
      isDead: startDead,
      killMult: 1.0,
      flopTimer: Math.random() * 2,
      attackCooldown: 1.2,
      bossTimer: def.bossTimeSec ?? 180,
      hookedByPlayer: false,
    };
    this.creatures.push(c);
    return c;
  }

  // ---------------- INTERACTIONS ----------------
  private getNearestInteractable(): { type: 'station'; station: InteractablePoint } | { type: 'boat' } | { type: 'creature'; creature: WorldCreature } | null {
    if (this.drivingBoat) return { type: 'boat' };

    // Boat check
    if (this.playerPos.distanceTo(this.boatPos) < 5.5) {
      return { type: 'boat' };
    }

    // Dead creatures pickup
    let bestC: WorldCreature | null = null;
    let bestCDist = 4.2;
    for (const c of this.creatures) {
      if (!c.isDead) continue;
      const d = this.playerPos.distanceTo(c.pos);
      if (d < bestCDist) {
        bestCDist = d;
        bestC = c;
      }
    }
    if (bestC) return { type: 'creature', creature: bestC };

    // Island stations
    let bestS: InteractablePoint | null = null;
    let bestSDist = 5.2;
    for (const s of this.world.interactables) {
      const d = this.playerPos.distanceTo(s.position);
      if (d < bestSDist) {
        bestSDist = d;
        bestS = s;
      }
    }
    if (bestS) return { type: 'station', station: bestS };

    return null;
  }

  private handleInteract() {
    const target = this.getNearestInteractable();
    if (!target) return;

    if (target.type === 'boat') {
      if (this.drivingBoat) {
        this.drivingBoat = false;
        this.boatDriverId = null;
        this.playerPos.copy(this.boatPos).add(new THREE.Vector3(0, 2.2, 0));
        this.net.send({ type: 'boat_sync', x: this.boatPos.x, y: this.boatPos.y, z: this.boatPos.z, yaw: this.boatYaw, driverId: null });
        return;
      }
      if (!this.boatUnlocked) {
        this.cb.onToast(t(this.lang, '还没有船钥匙！在1号岛用空酒罐钓出并击败蜘蛛蟹即可解锁！', 'No Boat Keys! Defeat the Island 1 Spider Crab Boss first!'));
        return;
      }
      if (this.fishState !== 'idle') this.cancelFishing();
      this.drivingBoat = true;
      this.boatDriverId = this.net.myId;
      this.cb.onToast(t(this.lang, '已登船！WASD 驾驶，按 E 下船，看右下角雷达寻找岛屿', 'Driving Boat! WASD to steer, E to exit, check Radar'));
      return;
    }

    if (target.type === 'creature') {
      const c = target.creature;
      const ok = this.addInventoryItem({
        uid: c.uid,
        kind: 'creature',
        id: c.def.id,
        nameZh: c.def.zh,
        nameEn: c.def.en,
        weight: c.weight,
        worth: c.def.worth,
        isDrip: c.isDrip,
        isGrilled: false,
        killMult: c.killMult,
      });
      if (ok) {
        this.scene.remove(c.mesh);
        this.creatures = this.creatures.filter((x) => x !== c);
        this.audio.playReelTick();
        // Record clam/leech pickup in journal
        const prev = this.journal.get(c.def.id);
        this.journal.set(c.def.id, {
          caught: true,
          drip: (prev?.drip ?? false) || c.isDrip,
          maxWeight: Math.max(prev?.maxWeight ?? 0, c.weight),
        });
      }
      return;
    }

    if (target.type === 'station') {
      const s = target.station;
      if (s.kind === 'sell') {
        this.sellAllCreatures();
      } else if (s.kind === 'grill') {
        this.grillHeldCreature();
      } else if (s.kind === 'volcano') {
        if (this.questProgress.i5BossDone) {
          this.cb.onGameVictory();
        } else {
          this.cb.onToast(t(this.lang, '请先用科技首领饵钓出并击败变异弓头鲸！', 'Defeat the Mutated Bowhead Whale first!'));
        }
      } else {
        document.exitPointerLock?.();
        this.cb.onOpenModal(s.kind, s.islandId);
      }
    }
  }

  public sellAllCreatures() {
    let total = 0;
    let count = 0;
    for (let i = 0; i < this.inventory.length; i++) {
      const it = this.inventory[i];
      if (it && it.kind === 'creature') {
        const val = Math.round(
          (it.worth ?? 10) *
            (it.killMult ?? 1) *
            (it.isGrilled ? 1.5 : 1) *
            (it.isDrip ? 2.5 : 1)
        );
        total += val;
        count++;
        this.inventory[i] = null;
      }
    }
    if (count === 0) {
      this.cb.onToast(t(this.lang, '背包里没有可售卖的动物！', 'No creatures in inventory to sell!'));
      return;
    }
    this.addMoney(total);
    this.audio.playCash();
    this.cb.onToast(t(this.lang, `卖出 ${count} 只动物，获得 $${total}！`, `Sold ${count} creature(s) for $${total}!`));
  }

  public grillHeldCreature() {
    const it = this.getHeldItem();
    if (!it || it.kind !== 'creature') {
      this.cb.onToast(t(this.lang, '请先手持一条鱼再进行烧烤！', 'Hold a caught creature to grill it!'));
      return;
    }
    if (it.isGrilled) {
      this.cb.onToast(t(this.lang, '这条鱼已经烤熟了！', 'Already grilled!'));
      return;
    }
    it.isGrilled = true;
    this.audio.playSplash();
    this.cb.onToast(t(this.lang, `🔥 烤熟了 ${it.nameZh}！售价提升 1.5 倍！`, `🔥 Grilled ${it.nameEn}! Sell value 1.5x!`));
    this.cb.onHudUpdate();
  }

  private takePlayerDamage(dmg: number, source: string) {
    this.hp = Math.max(0, this.hp - dmg);
    this.cb.onToast(t(this.lang, `受到 ${source} 攻击 -${Math.round(dmg)} HP`, `Hit by ${source} -${Math.round(dmg)} HP`));
    if (this.hp <= 0) {
      this.hp = this.maxHp;
      this.hunger = 80;
      const isl = this.world.getIslandAt(this.playerPos.x, this.playerPos.z) || ISLANDS[0];
      this.playerPos.set(isl.x, this.world.getGroundHeight(isl.x, isl.z + 18) + 2, isl.z + 18);
      this.playerVel.set(0, 0, 0);
      this.cb.onToast(t(this.lang, '💀 你阵亡了！已在岛屿岸边复活', '💀 You died! Respawned on the island shore'));
    }
    this.cb.onHudUpdate();
  }

  // ---------------- REMOTE PLAYERS ----------------
  private upsertRemotePlayer(p: RemotePlayerState) {
    let rp = this.remotePlayers.get(p.id);
    if (!rp) {
      const group = this.assets.clone('player_bean.glb');
      group.traverse((obj) => {
        if ((obj as THREE.Mesh).isMesh) {
          const m = (obj as THREE.Mesh).material as THREE.MeshStandardMaterial;
          if (m.name === 'Hat') m.color.set(p.hatColor || '#f2bf24');
          if (m.name === 'Outfit') m.color.set(p.outfitColor || '#2e73d1');
        }
      });
      this.scene.add(group);
      const line = new THREE.Line(
        new THREE.BufferGeometry().setFromPoints([new THREE.Vector3(), new THREE.Vector3()]),
        new THREE.LineBasicMaterial({ color: 0xffffff })
      );
      line.visible = false;
      this.scene.add(line);
      rp = { group, line, targetPos: new THREE.Vector3(p.x, p.y, p.z), targetYaw: p.yaw, state: p };
      this.remotePlayers.set(p.id, rp);
    }
    rp.state = p;
    rp.targetPos.set(p.x, p.y, p.z);
    rp.targetYaw = p.yaw;
  }

  private removeRemotePlayer(id: string) {
    const rp = this.remotePlayers.get(id);
    if (!rp) return;
    this.scene.remove(rp.group);
    this.scene.remove(rp.line);
    this.remotePlayers.delete(id);
  }

  // ---------------- MAIN LOOP ----------------
  private loop = () => {
    requestAnimationFrame(this.loop);
    const dt = Math.min(0.05, this.clock.getDelta());
    this.elapsed += dt;
    this.world.waterUniforms.uTime.value = this.elapsed;

    if (!this.modalOpen && !this.paused) {
      this.updatePlayer(dt);
      this.updateBoat(dt);
      this.updateFishing(dt);
      this.updateCreatures(dt);
      this.updateDynamites(dt);
      this.updateViewmodel(dt);
      this.updateNetwork(dt);
    }

    this.updateRemotePlayers(dt);
    this.updateTracers(dt);
    this.drawRadar();

    this.renderer.render(this.scene, this.camera);
  };

  private updatePlayer(dt: number) {
    if (this.fireCooldown > 0) this.fireCooldown -= dt;

    // Spin history for 360 trickshot
    this.yawHistory = this.yawHistory.filter((h) => this.elapsed - h.t < 0.75);
    this.recentYawDelta = this.yawHistory.reduce((s, h) => s + h.dy, 0);

    // Hunger drain
    this.hunger = Math.max(0, this.hunger - dt * 0.25);
    if (this.hunger <= 0) {
      this.hp = Math.max(1, this.hp - dt * 1.5);
    }

    // Hold RMB to eat held creature
    const held = this.getHeldItem();
    if (this.mouseDownR && held?.kind === 'creature') {
      this.eatHoldTimer += dt;
      if (this.eatHoldTimer > 0.75) {
        const def = CREATURES[held.id];
        this.hunger = Math.min(100, this.hunger + (def?.fullness ?? 25));
        this.hp = Math.min(this.maxHp, this.hp + (def?.hpRestore ?? 10));
        this.inventory[this.activeSlot] = null;
        this.eatHoldTimer = 0;
        this.audio.playEat();
        this.cb.onToast(t(this.lang, `😋 吃掉了 ${held.nameZh}，恢复体力和饱食度！`, `😋 Ate ${held.nameEn}!`));
        this.cb.onHudUpdate();
      }
    } else {
      this.eatHoldTimer = 0;
    }

    // Smooth ADS FOV
    let targetFov = 74;
    if (this.isAds && held?.kind === 'weapon') {
      targetFov = WEAPONS[held.id]?.adsFov ?? 55;
    }
    this.camera.fov += (targetFov - this.camera.fov) * Math.min(1, dt * 14);
    this.camera.updateProjectionMatrix();

    const scopeEl = document.getElementById('scope-overlay');
    if (scopeEl) {
      const showScope = this.isAds && held?.kind === 'weapon' && !!WEAPONS[held.id]?.isSniper;
      scopeEl.classList.toggle('hidden', !showScope);
    }

    // Full-auto firing for SMG / Assault Rifle
    if (this.mouseDownL && held?.kind === 'weapon' && (held.id === 'smg' || held.id === 'assault_rifle')) {
      this.fireWeapon(held);
    }

    if (this.drivingBoat) {
      this.playerPos.copy(this.boatPos).add(new THREE.Vector3(0, 1.35, 0));
      this.camera.position.copy(this.playerPos).add(new THREE.Vector3(0, 1.1, 0));
      this.camera.rotation.order = 'YXZ';
      this.camera.rotation.y = this.yaw;
      this.camera.rotation.x = this.pitch;
      return;
    }

    // Movement
    const move = new THREE.Vector3();
    if (this.keys.has('KeyW')) move.z -= 1;
    if (this.keys.has('KeyS')) move.z += 1;
    if (this.keys.has('KeyA')) move.x -= 1;
    if (this.keys.has('KeyD')) move.x += 1;
    if (move.lengthSq() > 0) move.normalize();

    const speed = this.keys.has('ShiftLeft') ? 10.5 : 6.4;
    const forward = new THREE.Vector3(Math.sin(this.yaw), 0, Math.cos(this.yaw));
    const right = new THREE.Vector3(Math.cos(this.yaw), 0, -Math.sin(this.yaw));
    const wish = new THREE.Vector3()
      .addScaledVector(forward, move.z)
      .addScaledVector(right, move.x)
      .multiplyScalar(speed);

    this.playerVel.x = THREE.MathUtils.lerp(this.playerVel.x, wish.x, Math.min(1, dt * 10));
    this.playerVel.z = THREE.MathUtils.lerp(this.playerVel.z, wish.z, Math.min(1, dt * 10));

    const waveY = this.world.getWaveHeight(this.playerPos.x, this.playerPos.z, this.elapsed);
    const groundY = this.world.getGroundHeight(this.playerPos.x, this.playerPos.z);

    if (this.playerPos.y < waveY - 0.3 && groundY < waveY - 0.5) {
      // Swimming buoyancy
      this.playerVel.y += (waveY - 0.25 - this.playerPos.y) * 18 * dt;
      this.playerVel.y *= 0.9;
      if (this.keys.has('Space')) this.playerVel.y = 4.2;
      this.grounded = false;
    } else {
      this.playerVel.y -= 22 * dt;
    }

    this.playerPos.addScaledVector(this.playerVel, dt);

    if (this.playerPos.y <= groundY) {
      this.playerPos.y = groundY;
      this.playerVel.y = 0;
      this.grounded = true;
    } else {
      this.grounded = false;
    }

    this.camera.position.set(this.playerPos.x, this.playerPos.y + 1.65, this.playerPos.z);
    this.camera.rotation.order = 'YXZ';
    this.camera.rotation.y = this.yaw;
    this.camera.rotation.x = this.pitch;

    // Update Interact Prompt
    const near = this.getNearestInteractable();
    if (!near) {
      this.cb.onInteractPrompt(null);
    } else if (near.type === 'boat') {
      this.cb.onInteractPrompt(
        this.boatUnlocked
          ? t(this.lang, '[E] 驾驶摩托艇', '[E] Drive Boat')
          : t(this.lang, '🔒 摩托艇 (需先击败1号岛蜘蛛蟹获得钥匙)', '🔒 Boat (Defeat Island 1 Spider Crab for keys)')
      );
    } else if (near.type === 'creature') {
      const c = near.creature;
      this.cb.onInteractPrompt(
        t(this.lang, `[E] 拾取 ${c.isDrip ? '✨极品 ' : ''}${c.def.zh} (${c.weight}kg)`, `[E] Pick up ${c.isDrip ? '✨DRIP ' : ''}${c.def.en} (${c.weight}kg)`)
      );
    } else {
      this.cb.onInteractPrompt(t(this.lang, near.station.labelZh, near.station.labelEn));
    }

    // Current Island HUD update
    const isl = this.world.getIslandAt(this.playerPos.x, this.playerPos.z);
    const islEl = document.getElementById('island-name');
    if (islEl) {
      islEl.textContent = isl ? t(this.lang, isl.zh, isl.en) : t(this.lang, '🌊 开放海域 (Open Sea)', '🌊 Open Sea');
    }
  }

  private updateBoat(dt: number) {
    if (this.drivingBoat) {
      const maxSpd = 22 + this.motorLevel * 12;
      const accel = this.keys.has('KeyW') ? 1 : this.keys.has('KeyS') ? -0.6 : 0;
      const steer = (this.keys.has('KeyA') ? 1 : 0) - (this.keys.has('KeyD') ? 1 : 0);

      this.boatSpeed = THREE.MathUtils.lerp(this.boatSpeed, accel * maxSpd, Math.min(1, dt * 2.5));
      this.boatYaw += steer * 1.65 * dt;

      const nextX = this.boatPos.x - Math.sin(this.boatYaw) * this.boatSpeed * dt;
      const nextZ = this.boatPos.z - Math.cos(this.boatYaw) * this.boatSpeed * dt;
      // Keep boat off high land
      if (this.world.getGroundHeight(nextX, nextZ) < 0.7) {
        this.boatPos.x = nextX;
        this.boatPos.z = nextZ;
      } else {
        this.boatSpeed *= -0.35;
      }
    } else {
      this.boatSpeed *= Math.max(0, 1 - dt * 2);
    }

    const wy = this.world.getWaveHeight(this.boatPos.x, this.boatPos.z, this.elapsed);
    this.boatPos.y = wy + 0.15;
    this.boatMesh.position.copy(this.boatPos);
    this.boatMesh.rotation.y = this.boatYaw;
    this.boatMesh.rotation.z = Math.sin(this.elapsed * 1.8) * 0.04;
    this.boatMesh.rotation.x = Math.cos(this.elapsed * 1.4) * 0.03;
  }

  private updateFishing(dt: number) {
    const held = this.getHeldItem();
    if (held?.kind !== 'rod') {
      if (this.fishState !== 'idle') this.cancelFishing();
      this.cb.onFishingPrompt(null);
      return;
    }

    if (this.fishState === 'charging') {
      this.castCharge = Math.min(1, this.castCharge + dt * 1.15);
      this.cb.onFishingPrompt(t(this.lang, '松开左键甩竿！', 'Release LMB to Cast!'), this.castCharge * 100);
    } else if (this.fishState === 'casting') {
      this.baitVel.y -= 18 * dt;
      this.baitPos.addScaledVector(this.baitVel, dt);
      const wy = this.world.getWaveHeight(this.baitPos.x, this.baitPos.z, this.elapsed);
      const gy = this.world.getGroundHeight(this.baitPos.x, this.baitPos.z);
      if (this.baitPos.y <= wy && gy < wy) {
        this.baitPos.y = wy;
        this.fishState = 'waiting';
        const bait = BAITS[this.activeBait];
        this.biteTimer = bait.catchTimeMin + Math.random() * (bait.catchTimeMax - bait.catchTimeMin);
        this.audio.playSplash();
        this.cb.onFishingPrompt(t(this.lang, '等待鱼儿咬钩... (右键可收回)', 'Waiting for a bite... (RMB to cancel)'));
      } else if (this.baitPos.y <= gy) {
        this.cancelFishing();
        this.cb.onToast(t(this.lang, '鱼饵落在了陆地上！请面向大海甩竿', 'Bait landed on ground! Cast into the ocean'));
      }
    } else if (this.fishState === 'waiting') {
      this.baitPos.y = this.world.getWaveHeight(this.baitPos.x, this.baitPos.z, this.elapsed);
      this.biteTimer -= dt;
      if (this.biteTimer <= 0) {
        this.fishState = 'biting';
        this.audio.playBite();
        this.cb.onFishingPrompt(t(this.lang, '❗ 咬钩了！狂按右键收线！', '❗ BITE! Spam RMB to Reel In!'));
      }
    } else if (this.fishState === 'biting') {
      this.baitPos.y = this.world.getWaveHeight(this.baitPos.x, this.baitPos.z, this.elapsed) - 0.25 + Math.sin(this.elapsed * 26) * 0.18;
    } else if (this.fishState === 'reeling' && this.hookedCreature) {
      this.baitPos.copy(this.hookedCreature.pos);
      if (this.mouseDownR) {
        const toP = this.playerPos.clone().sub(this.hookedCreature.pos).normalize();
        this.hookedCreature.vel.addScaledVector(toP, dt * 16);
      }
      this.cb.onFishingPrompt(t(this.lang, '右键收线将鱼拉上岸，然后切武器击杀！', 'Reel to shore, then switch to weapon to kill!'));
    } else {
      this.cb.onFishingPrompt(t(this.lang, '长按左键蓄力甩竿 | [B] 切换鱼饵', 'Hold LMB to Cast | [B] Switch Bait'));
    }

    if (this.baitMesh.visible) {
      this.baitMesh.position.copy(this.baitPos);
      // Rod tip world position
      const tipLocal = new THREE.Vector3(0.32, -0.1, -2.1);
      const tipWorld = tipLocal.applyMatrix4(this.camera.matrixWorld);
      const mid = tipWorld.clone().lerp(this.baitPos, 0.5);
      mid.y -= 0.45;
      this.fishLine.geometry.setFromPoints([tipWorld, mid, this.baitPos]);
    }
  }

  private updateCreatures(dt: number) {
    let activeBoss: WorldCreature | null = null;

    this.clamRespawnTimer += dt;
    if (this.clamRespawnTimer > 30 && this.creatures.length < 18) {
      this.clamRespawnTimer = 0;
      const ang = Math.random() * Math.PI * 2;
      const x = Math.cos(ang) * 25;
      const z = Math.sin(ang) * 25;
      this.spawnCreature(CREATURES.clam, new THREE.Vector3(x, this.world.getGroundHeight(x, z) + 0.4, z), false, true);
    }

    for (let i = this.creatures.length - 1; i >= 0; i--) {
      const c = this.creatures[i];
      const gy = this.world.getGroundHeight(c.pos.x, c.pos.z);
      const wy = this.world.getWaveHeight(c.pos.x, c.pos.z, this.elapsed);
      const inWater = c.pos.y <= wy && gy < wy;

      if (c.def.isBoss && !c.isDead) {
        activeBoss = c;
        c.bossTimer -= dt;
        if (c.bossTimer <= 0) {
          this.scene.remove(c.mesh);
          this.creatures.splice(i, 1);
          this.cb.onToast(t(this.lang, '首领已离开海域！', 'Boss has left the area!'));
          continue;
        }
      }

      if (!c.isDead) {
        // Alive physics: flopping fish or aggressive chasing boss!
        c.flopTimer -= dt;
        if (c.def.aggressive) {
          const toPlayer = this.playerPos.clone().sub(c.pos);
          const dist = toPlayer.length();
          toPlayer.y = 0;
          if (toPlayer.lengthSq() > 0.01) toPlayer.normalize();
          const spd = c.def.id === 'albatross' ? 9.5 : c.def.isBoss ? 5.2 : 4.2;
          c.vel.x = THREE.MathUtils.lerp(c.vel.x, toPlayer.x * spd, dt * 2.5);
          c.vel.z = THREE.MathUtils.lerp(c.vel.z, toPlayer.z * spd, dt * 2.5);
          c.mesh.lookAt(this.playerPos.x, c.pos.y, this.playerPos.z);

          if (c.def.id === 'albatross') {
            c.pos.y = THREE.MathUtils.lerp(c.pos.y, Math.max(gy, wy) + 4.5 + Math.sin(this.elapsed * 3) * 1.5, dt * 2);
          }

          c.attackCooldown -= dt;
          if (dist < (c.def.isBoss ? 3.8 : 2.1) && c.attackCooldown <= 0 && !this.drivingBoat) {
            c.attackCooldown = 1.6;
            this.takePlayerDamage(c.def.attackDmg ?? 12, t(this.lang, c.def.zh, c.def.en));
          }
        } else if (c.flopTimer <= 0 && c.pos.y <= Math.max(gy, wy) + 0.4) {
          // Hilarious How to Fish flopping on land!
          c.flopTimer = 0.65 + Math.random() * 1.1;
          c.vel.y = 4.2 + Math.random() * 3.2;
          c.vel.x += (Math.random() - 0.5) * 4.5;
          c.vel.z += (Math.random() - 0.5) * 4.5;
          c.mesh.rotation.y += (Math.random() - 0.5) * 2.5;
        }
      } else {
        // Dead fish lies sideways
        c.mesh.rotation.z = THREE.MathUtils.lerp(c.mesh.rotation.z, Math.PI / 2, dt * 8);
      }

      // Gravity / Buoyancy
      if (c.def.id !== 'albatross' || c.isDead) {
        if (inWater) {
          c.vel.y += (wy - c.pos.y) * 10 * dt;
          c.vel.multiplyScalar(0.95);
        } else {
          c.vel.y -= 18 * dt;
        }
      }

      c.pos.addScaledVector(c.vel, dt);
      if (c.pos.y < gy + 0.18) {
        c.pos.y = gy + 0.18;
        c.vel.y = Math.max(0, c.vel.y);
        c.vel.x *= 0.84;
        c.vel.z *= 0.84;
      }
      c.mesh.position.copy(c.pos);
    }

    if (activeBoss) {
      this.cb.onBossUpdate(
        t(this.lang, activeBoss.def.zh, activeBoss.def.en),
        (activeBoss.hp / activeBoss.maxHp) * 100,
        activeBoss.bossTimer
      );
    } else {
      this.cb.onBossUpdate(null, 0, 0);
    }
  }

  private updateDynamites(dt: number) {
    for (let i = this.dynamites.length - 1; i >= 0; i--) {
      const d = this.dynamites[i];
      d.fuse -= dt;
      d.vel.y -= 18 * dt;
      d.pos.addScaledVector(d.vel, dt);
      const gy = this.world.getGroundHeight(d.pos.x, d.pos.z);
      if (d.pos.y < gy + 0.15) {
        d.pos.y = gy + 0.15;
        d.vel.multiplyScalar(0.5);
      }
      d.mesh.position.copy(d.pos);
      d.mesh.rotation.x += dt * 7;
      if (d.fuse <= 0) {
        this.scene.remove(d.mesh);
        this.dynamites.splice(i, 1);
        this.explodeAt(d.pos);
      }
    }
  }

  private updateViewmodel(dt: number) {
    const held = this.getHeldItem();
    const key = held ? `${held.kind}:${held.id}:${held.isDrip ? 1 : 0}` : 'empty';
    if (key !== this.vmCurrentKey) {
      this.vmCurrentKey = key;
      while (this.vmHolder.children.length > 0) this.vmHolder.remove(this.vmHolder.children[0]);

      if (held) {
        let modelPath = '';
        let tint: number | undefined;
        let scale = 1;
        if (held.kind === 'rod') {
          modelPath = held.id === 'crab_rod' ? 'crab_rod.glb' : 'fishing_rod.glb';
        } else if (held.kind === 'weapon') {
          modelPath = WEAPONS[held.id]?.model || 'weapons/pistol.glb';
        } else if (held.kind === 'creature') {
          const def = CREATURES[held.id];
          modelPath = def?.model || 'creatures/fish_generic.glb';
          tint = def?.color;
          scale = Math.min(0.85, (def?.scale ?? 1) * 0.55);
        }
        if (modelPath) {
          const m = this.assets.clone(modelPath, tint, !!held.isDrip);
          m.scale.setScalar(scale);
          this.vmHolder.add(m);
        }
      }
    }

    this.vmRecoil = Math.max(0, this.vmRecoil - dt * 1.4);
    this.vmSwing = Math.max(0, this.vmSwing - dt * 5.0);

    const bob = (this.keys.has('KeyW') || this.keys.has('KeyA') || this.keys.has('KeyS') || this.keys.has('KeyD')) && this.grounded
      ? Math.sin(this.elapsed * 10) * 0.025
      : 0;

    const targetX = this.isAds ? 0.0 : 0.34;
    const targetY = (this.isAds ? -0.18 : -0.30) + bob;
    const targetZ = -0.58 + this.vmRecoil;

    this.vmHolder.position.lerp(new THREE.Vector3(targetX, targetY, targetZ), Math.min(1, dt * 16));
    this.vmHolder.rotation.x = this.castCharge * 0.85 + this.vmRecoil * 1.2 - Math.sin(this.vmSwing * Math.PI) * 0.9;
    this.vmHolder.rotation.y = this.vmSwing * 0.4;
  }

  private updateNetwork(dt: number) {
    if (!this.net.connected) return;
    this.netSyncTimer += dt;
    if (this.netSyncTimer >= 0.066) {
      this.netSyncTimer = 0;
      this.net.send({
        type: 'state',
        x: Number(this.playerPos.x.toFixed(2)),
        y: Number(this.playerPos.y.toFixed(2)),
        z: Number(this.playerPos.z.toFixed(2)),
        yaw: Number(this.yaw.toFixed(2)),
        heldItem: this.getHeldItem()?.id ?? '',
        baitPos: this.baitMesh.visible ? [this.baitPos.x, this.baitPos.y, this.baitPos.z] : null,
        drivingBoat: this.drivingBoat,
      });
      if (this.drivingBoat) {
        this.net.send({
          type: 'boat_sync',
          x: Number(this.boatPos.x.toFixed(2)),
          y: Number(this.boatPos.y.toFixed(2)),
          z: Number(this.boatPos.z.toFixed(2)),
          yaw: Number(this.boatYaw.toFixed(2)),
          driverId: this.net.myId,
        });
      }
    }
  }

  private updateRemotePlayers(dt: number) {
    for (const rp of this.remotePlayers.values()) {
      rp.group.position.lerp(rp.targetPos, Math.min(1, dt * 12));
      rp.group.rotation.y = rp.targetYaw;
      if (rp.state.baitPos) {
        rp.line.visible = true;
        const start = rp.group.position.clone().add(new THREE.Vector3(0, 1.4, 0));
        const end = new THREE.Vector3(...rp.state.baitPos);
        rp.line.geometry.setFromPoints([start, end]);
      } else {
        rp.line.visible = false;
      }
    }
  }

  private updateTracers(dt: number) {
    for (let i = this.tracerLines.length - 1; i >= 0; i--) {
      this.tracerLines[i].ttl -= dt;
      if (this.tracerLines[i].ttl <= 0) {
        this.scene.remove(this.tracerLines[i].line);
        this.tracerLines.splice(i, 1);
      }
    }
  }

  private drawRadar() {
    const ctx = this.radarCtx;
    const w = this.radarCanvas.width;
    const h = this.radarCanvas.height;
    const cx = w / 2;
    const cy = h / 2;
    const scale = 0.16; // world units to radar px

    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = '#061c22';
    ctx.beginPath();
    ctx.arc(cx, cy, cx - 2, 0, Math.PI * 2);
    ctx.fill();

    // Grid rings
    ctx.strokeStyle = 'rgba(46,213,115,0.22)';
    ctx.lineWidth = 1;
    for (const r of [24, 48, 70]) {
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.stroke();
    }

    const toRadar = (wx: number, wz: number) => {
      const dx = wx - this.playerPos.x;
      const dz = wz - this.playerPos.z;
      const cos = Math.cos(this.yaw);
      const sin = Math.sin(this.yaw);
      const rx = dx * cos - dz * sin;
      const rz = dx * sin + dz * cos;
      return { x: cx + rx * scale, y: cy + rz * scale };
    };

    // Islands
    for (const isl of ISLANDS) {
      const p = toRadar(isl.x, isl.z);
      const unlocked = this.unlockedIslands.has(isl.id);
      ctx.fillStyle = unlocked ? '#ffef4d' : 'rgba(255,255,255,0.28)';
      ctx.beginPath();
      ctx.arc(p.x, p.y, Math.max(4, isl.radius * scale), 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = '#000';
      ctx.font = 'bold 10px sans-serif';
      ctx.textAlign = 'center';
      ctx.fillText(String(isl.id), p.x, p.y + 3.5);
    }

    // Boat dot
    const bp = toRadar(this.boatPos.x, this.boatPos.z);
    ctx.fillStyle = '#00d2ff';
    ctx.fillRect(bp.x - 3, bp.y - 3, 6, 6);

    // Remote players
    for (const rp of this.remotePlayers.values()) {
      const pp = toRadar(rp.group.position.x, rp.group.position.z);
      ctx.fillStyle = '#2ed573';
      ctx.beginPath();
      ctx.arc(pp.x, pp.y, 3.5, 0, Math.PI * 2);
      ctx.fill();
    }

    // Player center triangle
    ctx.fillStyle = '#ffffff';
    ctx.beginPath();
    ctx.moveTo(cx, cy - 5);
    ctx.lineTo(cx - 4, cy + 4);
    ctx.lineTo(cx + 4, cy + 4);
    ctx.closePath();
    ctx.fill();
  }
}
