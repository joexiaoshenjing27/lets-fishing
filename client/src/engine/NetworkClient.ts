export interface RemotePlayerState {
  id: string;
  name: string;
  hatColor: string;
  outfitColor: string;
  x: number;
  y: number;
  z: number;
  yaw: number;
  heldItem: string;
  baitPos?: [number, number, number] | null;
  drivingBoat?: boolean;
}

export interface NetCallbacks {
  onWelcome: (id: string, room: string, money: number, unlockedIslands: number[], boatUnlocked: boolean) => void;
  onPlayerState: (p: RemotePlayerState) => void;
  onPlayerLeave: (id: string) => void;
  onChat: (sender: string, text: string) => void;
  onBoatSync: (x: number, y: number, z: number, yaw: number, driverId: string | null) => void;
  onMoneySync: (money: number) => void;
  onIslandUnlock: (islandId: number) => void;
  onBoatUnlock: () => void;
  onPvpHit: (attackerName: string, dmg: number) => void;
  onBossBroadcast: (bossId: string, x: number, y: number, z: number, hp: number) => void;
  onStatusChange: (connected: boolean, msg: string) => void;
}

export class NetworkClient {
  private ws: WebSocket | null = null;
  public myId = 'local';
  public roomCode = 'SOLO';
  public connected = false;
  private cb: NetCallbacks;

  constructor(cb: NetCallbacks) {
    this.cb = cb;
  }

  public connect(serverUrl: string, roomCode: string, name: string, hatColor: string, outfitColor: string) {
    this.disconnect();
    const cleanBase = serverUrl.trim().replace(/\/+$/, '');
    const wsUrl = cleanBase.replace(/^http/, 'ws') + `/room/${encodeURIComponent(roomCode.toUpperCase())}`;
    this.roomCode = roomCode.toUpperCase();

    try {
      this.ws = new WebSocket(wsUrl);
    } catch (e) {
      this.cb.onStatusChange(false, 'WebSocket URL 无效，已切换单人模式');
      return;
    }

    this.ws.onopen = () => {
      this.connected = true;
      this.cb.onStatusChange(true, `已连接到 Cloudflare 房间 ${this.roomCode}`);
      this.send({ type: 'join', name, hatColor, outfitColor });
    };

    this.ws.onmessage = (ev) => {
      try {
        const msg = JSON.parse(ev.data);
        switch (msg.type) {
          case 'welcome':
            this.myId = msg.id;
            this.cb.onWelcome(msg.id, msg.room, msg.money, msg.unlockedIslands || [1], !!msg.boatUnlocked);
            break;
          case 'player_state':
            if (msg.player && msg.player.id !== this.myId) {
              this.cb.onPlayerState(msg.player);
            }
            break;
          case 'player_leave':
            this.cb.onPlayerLeave(msg.id);
            break;
          case 'chat':
            this.cb.onChat(msg.sender, msg.text);
            break;
          case 'boat_sync':
            this.cb.onBoatSync(msg.x, msg.y, msg.z, msg.yaw, msg.driverId);
            break;
          case 'money_sync':
            this.cb.onMoneySync(msg.money);
            break;
          case 'island_unlock':
            this.cb.onIslandUnlock(msg.islandId);
            break;
          case 'boat_unlock':
            this.cb.onBoatUnlock();
            break;
          case 'pvp_hit':
            if (msg.targetId === this.myId) {
              this.cb.onPvpHit(msg.attackerName, msg.dmg);
            }
            break;
          case 'boss_spawn':
            this.cb.onBossBroadcast(msg.bossId, msg.x, msg.y, msg.z, msg.hp);
            break;
        }
      } catch {
        // ignore malformed packets
      }
    };

    this.ws.onclose = () => {
      this.connected = false;
      this.cb.onStatusChange(false, '联机连接已断开');
    };

    this.ws.onerror = () => {
      this.connected = false;
      this.cb.onStatusChange(false, '无法连接联机服务器，当前为本地游玩');
    };
  }

  public send(data: Record<string, unknown>) {
    if (this.ws && this.ws.readyState === WebSocket.OPEN) {
      this.ws.send(JSON.stringify(data));
    }
  }

  public disconnect() {
    if (this.ws) {
      this.ws.close();
      this.ws = null;
    }
    this.connected = false;
  }
}
