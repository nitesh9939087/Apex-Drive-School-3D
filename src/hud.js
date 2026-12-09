import { ROAD_LINES } from './city.js';

export class GameHUD {
  constructor(callbacks) {
    this.cb = callbacks;
    this.el = {
      hud: document.getElementById('hud'),
      menu: document.getElementById('menu-overlay'),
      wheel: document.getElementById('steering-wheel'),
      gas: document.getElementById('pedal-gas'),
      brake: document.getElementById('pedal-brake'),
      handbrake: document.getElementById('btn-handbrake'),
      gearUp: document.getElementById('btn-gear-up'),
      gearDown: document.getElementById('btn-gear-down'),
      gearBoxLbl: document.getElementById('gear-box-label'),
      hudGear: document.getElementById('hud-gear'),
      hudSpeed: document.getElementById('hud-speed'),
      hudRpm: document.getElementById('hud-rpm'),
      rpmArc: document.getElementById('rpm-arc-fill'),
      hudScore: document.getElementById('hud-score'),
      hudMissionName: document.getElementById('hud-mission-name'),
      hudMissionObj: document.getElementById('hud-mission-obj'),
      toast: document.getElementById('toast-banner'),
      minimap: document.getElementById('minimap'),
      btnEngine: document.getElementById('btn-engine'),
      btnSeatbelt: document.getElementById('btn-seatbelt'),
      btnLights: document.getElementById('btn-lights'),
      btnHazard: document.getElementById('btn-hazard'),
      btnCamera: document.getElementById('btn-camera'),
      lblCamera: document.getElementById('lbl-camera'),
      btnWeather: document.getElementById('btn-weather'),
      lblWeather: document.getElementById('lbl-weather'),
      btnHorn: document.getElementById('btn-horn'),
      btnTrans: document.getElementById('btn-trans'),
      lblTrans: document.getElementById('lbl-trans'),
      btnGarage: document.getElementById('btn-garage'),
      btnReset: document.getElementById('btn-reset-car'),
      btnIndL: document.getElementById('btn-ind-left'),
      btnIndR: document.getElementById('btn-ind-right'),
      lampEng: document.getElementById('lamp-eng'),
      lampBelt: document.getElementById('lamp-belt'),
      lampBrk: document.getElementById('lamp-brk'),
      lampLight: document.getElementById('lamp-light'),
      btnStart: document.getElementById('btn-start-drive'),
      bestScore: document.getElementById('menu-best-score'),
    };

    this.state = {
      steer: 0, // -1 (right) to +1 (left) in Three.js vehicle steer
      gas: 0,
      brake: 0,
      wheelAngleDeg: 0,
      wheelPointerId: null,
      wheelLastAngle: 0,
      selectedCar: 'velar',
      selectedColor: 'original',
      selectedMission: 'free',
    };

    this.keys = {};
    this.toastTimer = null;
    this.minimapCtx = this.el.minimap.getContext('2d');

    this._bindSteeringWheel();
    this._bindPedals();
    this._bindButtons();
    this._bindMenu();
    this._bindKeyboard();
  }

  _bindSteeringWheel() {
    const wheel = this.el.wheel;
    const getAngle = (e) => {
      const r = wheel.getBoundingClientRect();
      const cx = r.left + r.width / 2;
      const cy = r.top + r.height / 2;
      return Math.atan2(e.clientY - cy, e.clientX - cx) * (180 / Math.PI);
    };

    wheel.addEventListener('pointerdown', (e) => {
      e.preventDefault();
      this.cb.onInteract();
      wheel.setPointerCapture(e.pointerId);
      this.state.wheelPointerId = e.pointerId;
      this.state.wheelLastAngle = getAngle(e);
    });

    wheel.addEventListener('pointermove', (e) => {
      if (e.pointerId !== this.state.wheelPointerId) return;
      const a = getAngle(e);
      let delta = a - this.state.wheelLastAngle;
      if (delta > 180) delta -= 360;
      if (delta < -180) delta += 360;
      this.state.wheelLastAngle = a;
      this.state.wheelAngleDeg = Math.max(-360, Math.min(360, this.state.wheelAngleDeg + delta));
    });

    const release = (e) => {
      if (e.pointerId === this.state.wheelPointerId) {
        this.state.wheelPointerId = null;
      }
    };
    wheel.addEventListener('pointerup', release);
    wheel.addEventListener('pointercancel', release);
  }

  _bindPedals() {
    const bindHold = (el, key) => {
      let activeId = null;
      el.addEventListener('pointerdown', (e) => {
        e.preventDefault();
        this.cb.onInteract();
        el.setPointerCapture(e.pointerId);
        activeId = e.pointerId;
        this.state[key] = 1;
        el.classList.add('pressed');
      });
      const up = (e) => {
        if (e.pointerId === activeId) {
          activeId = null;
          this.state[key] = 0;
          el.classList.remove('pressed');
        }
      };
      el.addEventListener('pointerup', up);
      el.addEventListener('pointercancel', up);
    };

    bindHold(this.el.gas, 'gas');
    bindHold(this.el.brake, 'brake');

    let hornId = null;
    this.el.btnHorn.addEventListener('pointerdown', (e) => {
      e.preventDefault();
      hornId = e.pointerId;
      this.el.btnHorn.setPointerCapture(e.pointerId);
      this.cb.onHorn(true);
    });
    const hornUp = (e) => {
      if (e.pointerId === hornId) {
        hornId = null;
        this.cb.onHorn(false);
      }
    };
    this.el.btnHorn.addEventListener('pointerup', hornUp);
    this.el.btnHorn.addEventListener('pointercancel', hornUp);
  }

  _bindButtons() {
    this.el.btnEngine.addEventListener('click', () => this.cb.onToggleEngine());
    this.el.btnSeatbelt.addEventListener('click', () => this.cb.onToggleSeatbelt());
    this.el.btnLights.addEventListener('click', () => this.cb.onCycleLights());
    this.el.btnHazard.addEventListener('click', () => this.cb.onToggleHazard());
    this.el.btnCamera.addEventListener('click', () => this.cb.onCycleCamera());
    this.el.btnWeather.addEventListener('click', () => this.cb.onCycleWeather());
    this.el.btnTrans.addEventListener('click', () => this.cb.onToggleTrans());
    this.el.btnHandbrake.addEventListener('click', () => this.cb.onToggleHandbrake());
    this.el.gearUp.addEventListener('click', () => this.cb.onGearStep(1));
    this.el.gearDown.addEventListener('click', () => this.cb.onGearStep(-1));
    this.el.btnIndL.addEventListener('click', () => this.cb.onToggleIndicator('left'));
    this.el.btnIndR.addEventListener('click', () => this.cb.onToggleIndicator('right'));
    this.el.btnReset.addEventListener('click', () => this.cb.onResetCar());
    this.el.btnGarage.addEventListener('click', () => this.showMenu(true));
  }

  _bindMenu() {
    document.querySelectorAll('#car-list .car-card').forEach((btn) => {
      btn.addEventListener('click', () => {
        document.querySelectorAll('#car-list .car-card').forEach((b) => b.classList.remove('selected'));
        btn.classList.add('selected');
        this.state.selectedCar = btn.dataset.car;
      });
    });

    document.querySelectorAll('#color-list .swatch').forEach((btn) => {
      btn.addEventListener('click', () => {
        document.querySelectorAll('#color-list .swatch').forEach((b) => b.classList.remove('selected'));
        btn.classList.add('selected');
        this.state.selectedColor = btn.dataset.color;
      });
    });

    document.querySelectorAll('#mission-list .mission-card').forEach((btn) => {
      btn.addEventListener('click', () => {
        document.querySelectorAll('#mission-list .mission-card').forEach((b) => b.classList.remove('selected'));
        btn.classList.add('selected');
        this.state.selectedMission = btn.dataset.mission;
      });
    });

    this.el.btnStart.addEventListener('click', () => {
      this.cb.onInteract();
      this.showMenu(false);
      this.cb.onStartGame({
        car: this.state.selectedCar,
        color: this.state.selectedColor,
        mission: this.state.selectedMission,
      });
    });
  }

  _bindKeyboard() {
    window.addEventListener('keydown', (e) => {
      this.keys[e.code] = true;
      if (e.code === 'Space') this.cb.onToggleHandbrake();
      if (e.code === 'KeyL') this.cb.onCycleLights();
      if (e.code === 'KeyC') this.cb.onCycleCamera();
      if (e.code === 'KeyH') this.cb.onHorn(true);
      if (e.code === 'KeyE') this.cb.onGearStep(1);
      if (e.code === 'KeyQ') this.cb.onGearStep(-1);
    });
    window.addEventListener('keyup', (e) => {
      this.keys[e.code] = false;
      if (e.code === 'KeyH') this.cb.onHorn(false);
    });
  }

  showMenu(show) {
    this.el.menu.classList.toggle('hidden', !show);
    this.el.hud.classList.toggle('hidden', show);
  }

  showToast(msg, type = 'warn') {
    const t = this.el.toast;
    t.textContent = msg;
    t.className = `toast ${type}`;
    clearTimeout(this.toastTimer);
    this.toastTimer = setTimeout(() => {
      t.classList.add('hidden');
    }, 2600);
  }

  stepControls(dt) {
    // Keyboard steering override if pressed
    if (this.keys['KeyA'] || this.keys['ArrowLeft']) {
      this.state.wheelAngleDeg = Math.max(-360, this.state.wheelAngleDeg - 420 * dt);
    } else if (this.keys['KeyD'] || this.keys['ArrowRight']) {
      this.state.wheelAngleDeg = Math.min(360, this.state.wheelAngleDeg + 420 * dt);
    } else if (this.state.wheelPointerId === null) {
      // Smooth spring-back to center
      this.state.wheelAngleDeg *= Math.max(0, 1 - dt * 6.5);
      if (Math.abs(this.state.wheelAngleDeg) < 0.8) this.state.wheelAngleDeg = 0;
    }

    this.el.wheel.style.transform = `rotate(${this.state.wheelAngleDeg.toFixed(1)}deg)`;
    // Left on wheel = negative deg -> positive steer in Three.js
    this.state.steer = -this.state.wheelAngleDeg / 360;

    const kbGas = this.keys['KeyW'] || this.keys['ArrowUp'] ? 1 : 0;
    const kbBrk = this.keys['KeyS'] || this.keys['ArrowDown'] ? 1 : 0;
    return {
      steer: this.state.steer,
      gas: Math.max(this.state.gas, kbGas),
      brake: Math.max(this.state.brake, kbBrk),
    };
  }

  updateDisplay(info) {
    this.el.hudSpeed.textContent = Math.round(info.speedKmh);
    this.el.hudRpm.textContent = Math.round(info.rpm);
    const dashOffset = 285 - Math.min(1, info.rpmNorm) * 285;
    this.el.rpmArc.style.strokeDashoffset = dashOffset.toFixed(1);
    this.el.rpmArc.style.stroke = info.rpmNorm > 0.84 ? '#ef4444' : '#38bdf8';

    this.el.hudGear.textContent = info.gear;
    this.el.gearBoxLbl.textContent = info.gear;
    this.el.hudScore.textContent = info.score;
    this.el.hudMissionName.textContent = info.missionTitle;
    this.el.hudMissionObj.textContent = info.missionObjective;

    this.el.btnEngine.classList.toggle('active-green', info.engineOn);
    this.el.lampEng.classList.toggle('on-green', info.engineOn);

    this.el.btnSeatbelt.classList.toggle('active-green', info.seatbelt);
    this.el.btnSeatbelt.classList.toggle('warn-pulse', !info.seatbelt);
    this.el.lampBelt.classList.toggle('on-red', !info.seatbelt);

    this.el.btnLights.classList.toggle('active-blue', info.headlightsMode > 0);
    this.el.lampLight.classList.toggle('on-blue', info.headlightsMode > 0);

    this.el.btnHazard.classList.toggle('active-amber', info.hazard);
    this.el.btnHandbrake.classList.toggle('active', info.handbrake);
    this.el.lampBrk.classList.toggle('on-red', info.handbrake);

    this.el.lblCamera.textContent = info.cameraLabel;
    this.el.lblWeather.textContent = info.weather.toUpperCase();
    this.el.lblTrans.textContent = info.autoTrans ? 'AUTO' : 'MAN';

    this.el.btnIndL.classList.toggle('blinking', info.leftBlink);
    this.el.btnIndR.classList.toggle('blinking', info.rightBlink);

    this._drawMinimap(info.pos, info.yaw, info.traffic, info.target);
  }

  _drawMinimap(pos, yaw, traffic, target) {
    const ctx = this.minimapCtx;
    const w = 128;
    const h = 128;
    ctx.clearRect(0, 0, w, h);

    ctx.fillStyle = '#0f172a';
    ctx.fillRect(0, 0, w, h);

    const scale = w / 256;
    const toMap = (v) => (v + 128) * scale;

    // Roads
    ctx.fillStyle = '#334155';
    for (const r of ROAD_LINES) {
      const m = toMap(r);
      ctx.fillRect(m - 3.5, 0, 7, h);
      ctx.fillRect(0, m - 3.5, w, 7);
    }

    // Mission Target
    if (target) {
      ctx.fillStyle = '#22c55e';
      ctx.beginPath();
      ctx.arc(toMap(target.x), toMap(target.z), 5, 0, Math.PI * 2);
      ctx.fill();
    }

    // AI Traffic dots
    ctx.fillStyle = '#f87171';
    for (const t of traffic) {
      ctx.fillRect(toMap(t.pos.x) - 2, toMap(t.pos.z) - 2, 4, 4);
    }

    // Player arrow
    const px = toMap(pos.x);
    const pz = toMap(pos.z);
    ctx.save();
    ctx.translate(px, pz);
    ctx.rotate(-yaw + Math.PI);
    ctx.fillStyle = '#38bdf8';
    ctx.beginPath();
    ctx.moveTo(0, -6);
    ctx.lineTo(4.5, 5);
    ctx.lineTo(-4.5, 5);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
  }
}
