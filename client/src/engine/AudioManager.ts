export class AudioManager {
  private ctx: AudioContext | null = null;
  private masterGain: GainNode | null = null;
  private muted = false;

  public unlock() {
    if (!this.ctx) {
      this.ctx = new AudioContext();
      this.masterGain = this.ctx.createGain();
      this.masterGain.gain.value = 0.35;
      this.masterGain.connect(this.ctx.destination);
    }
    if (this.ctx.state === 'suspended') {
      this.ctx.resume();
    }
  }

  public setMuted(m: boolean) {
    this.muted = m;
    if (this.masterGain) this.masterGain.gain.value = m ? 0 : 0.35;
  }

  private tone(freq: number, endFreq: number, dur: number, type: OscillatorType = 'sine', vol = 0.4) {
    if (this.muted) return;
    this.unlock();
    if (!this.ctx || !this.masterGain) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    const g = this.ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, now);
    osc.frequency.exponentialRampToValueAtTime(Math.max(20, endFreq), now + dur);
    g.gain.setValueAtTime(vol, now);
    g.gain.exponentialRampToValueAtTime(0.001, now + dur);
    osc.connect(g);
    g.connect(this.masterGain);
    osc.start(now);
    osc.stop(now + dur);
  }

  private noise(dur: number, vol = 0.4, filterFreq = 1200) {
    if (this.muted) return;
    this.unlock();
    if (!this.ctx || !this.masterGain) return;
    const now = this.ctx.currentTime;
    const len = Math.floor(this.ctx.sampleRate * dur);
    const buf = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
    const data = buf.getChannelData(0);
    for (let i = 0; i < len; i++) data[i] = Math.random() * 2 - 1;
    const src = this.ctx.createBufferSource();
    src.buffer = buf;
    const filt = this.ctx.createBiquadFilter();
    filt.type = 'lowpass';
    filt.frequency.setValueAtTime(filterFreq, now);
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(vol, now);
    g.gain.exponentialRampToValueAtTime(0.001, now + dur);
    src.connect(filt);
    filt.connect(g);
    g.connect(this.masterGain);
    src.start(now);
  }

  public playCast() {
    this.tone(420, 140, 0.22, 'triangle', 0.35);
    this.noise(0.18, 0.2, 2200);
  }

  public playSplash() {
    this.noise(0.32, 0.45, 900);
    this.tone(240, 90, 0.25, 'sine', 0.25);
  }

  public playReelTick() {
    this.tone(920, 620, 0.04, 'square', 0.14);
  }

  public playBite() {
    this.tone(520, 880, 0.12, 'triangle', 0.5);
    setTimeout(() => this.tone(880, 1180, 0.14, 'triangle', 0.5), 90);
  }

  public playGunshot(kind: 'pistol' | 'shotgun' | 'smg' | 'sniper' | 'bow' | 'melee') {
    if (kind === 'melee') {
      this.noise(0.09, 0.3, 1400);
      this.tone(200, 80, 0.09, 'sawtooth', 0.25);
      return;
    }
    if (kind === 'bow') {
      this.tone(360, 140, 0.14, 'triangle', 0.35);
      return;
    }
    const dur = kind === 'shotgun' || kind === 'sniper' ? 0.28 : 0.12;
    const freq = kind === 'sniper' ? 2800 : kind === 'shotgun' ? 1100 : 1800;
    this.noise(dur, kind === 'smg' ? 0.35 : 0.65, freq);
    this.tone(kind === 'sniper' ? 180 : 140, 38, dur, 'sawtooth', 0.45);
  }

  public playHitmarker(headshot = false) {
    this.tone(headshot ? 1600 : 1100, headshot ? 2100 : 800, 0.055, 'triangle', 0.45);
  }

  public playExplosion() {
    this.noise(0.65, 0.9, 500);
    this.tone(110, 24, 0.65, 'sawtooth', 0.7);
  }

  public playCash() {
    this.tone(880, 1320, 0.1, 'sine', 0.45);
    setTimeout(() => this.tone(1320, 1760, 0.18, 'sine', 0.45), 85);
  }

  public playEat() {
    this.noise(0.12, 0.35, 1600);
    setTimeout(() => this.noise(0.12, 0.35, 1300), 140);
  }

  public playBossRoar() {
    this.tone(130, 52, 0.75, 'sawtooth', 0.65);
    this.noise(0.5, 0.4, 600);
  }
}
