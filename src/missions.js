export const MISSIONS = {
  free: {
    title: 'Free Roam City',
    objective: 'Explore the city, obey signals & practice driving',
    target: null,
    weather: 'day',
    spawn: { x: 0, z: 24, yaw: Math.PI },
  },
  m1: {
    title: 'Lesson 1: Parallel Parking',
    objective: 'Buckle seatbelt, start engine & park inside green bay',
    target: { x: 0, z: -16, radius: 3.1 },
    weather: 'day',
    spawn: { x: -16, z: -4, yaw: Math.PI / 2 },
  },
  m2: {
    title: 'Lesson 2: City Signals & Turns',
    objective: 'Use indicators before turning & reach North Plaza (32, -64)',
    target: { x: 32, z: -64, radius: 4.5 },
    weather: 'sunset',
    spawn: { x: -32, z: 32, yaw: Math.PI },
  },
  m3: {
    title: 'Lesson 3: Cone Slalom Course',
    objective: 'Weave past the orange cones & park in bay (20, 8)',
    target: { x: 20, z: 8, radius: 3.4 },
    weather: 'day',
    spawn: { x: -20, z: 6, yaw: Math.PI / 2 },
  },
  m4: {
    title: 'Lesson 4: Night & Rain Drive',
    objective: 'Turn ON Headlights in rain & reach East Checkpoint (64, 32)',
    target: { x: 64, z: 32, radius: 4.5 },
    weather: 'rain',
    spawn: { x: -32, z: 32, yaw: Math.PI / 2 },
  },
  m5: {
    title: 'Lesson 5: Final License Exam',
    objective: 'Drive under 60 km/h with zero violations to (64, -64)',
    target: { x: 64, z: -64, radius: 4.8 },
    weather: 'day',
    spawn: { x: -64, z: 64, yaw: Math.PI },
  },
};

export class RuleEngine {
  constructor(onToast, onComplete) {
    this.onToast = onToast;
    this.onComplete = onComplete;
    this.score = 100;
    this.missionId = 'free';
    this.completed = false;
    this.lastViolationAt = 0;
    this.prevInIntersection = false;
    this.lastTurnWarnAt = 0;
    this.lastSpeedWarnAt = 0;
  }

  startMission(id) {
    this.missionId = id;
    this.score = 100;
    this.completed = false;
  }

  penalize(points, msg) {
    const now = performance.now();
    if (now - this.lastViolationAt < 2500) return;
    this.lastViolationAt = now;
    this.score = Math.max(0, this.score - points);
    this.onToast(`${msg} (-${points} pts)`, 'danger');
  }

  update({ pos, speedKmh, steerNorm, indLeft, indRight, headlightsMode, seatbelt, signalState, cones, weather }) {
    if (this.completed) return;
    const now = performance.now();
    const m = MISSIONS[this.missionId] || MISSIONS.free;

    // 1. Speeding check (> 65 km/h in city)
    if (speedKmh > 68 && now - this.lastSpeedWarnAt > 5000) {
      this.lastSpeedWarnAt = now;
      this.penalize(15, 'Speeding over 65 km/h city limit!');
    }

    // 2. Seatbelt reminder when moving fast
    if (!seatbelt && speedKmh > 18 && now - this.lastViolationAt > 4000) {
      this.penalize(10, 'Buckle your Seatbelt!');
    }

    // 3. Headlights required at night / rain
    if ((weather === 'night' || weather === 'rain') && headlightsMode === 0 && speedKmh > 15) {
      this.penalize(10, 'Turn ON Headlights in low visibility!');
    }

    // 4. Turn signal check on sharp turns at speed
    if (speedKmh > 18 && Math.abs(steerNorm) > 0.62 && now - this.lastTurnWarnAt > 5500) {
      const turningLeft = steerNorm > 0;
      if ((turningLeft && !indLeft) || (!turningLeft && !indRight)) {
        this.lastTurnWarnAt = now;
        this.penalize(10, 'Use Turn Indicator before turning!');
      }
    }

    // 5. Red light check at inner intersections
    let insideInt = false;
    for (const ix of [-32, 32]) {
      for (const iz of [-32, 32]) {
        if (Math.abs(pos.x - ix) < 5.5 && Math.abs(pos.z - iz) < 5.5) {
          insideInt = true;
          if (!this.prevInIntersection && speedKmh > 10) {
            if (signalState === 'NS_YELLOW' || signalState === 'EW_YELLOW') {
              // Yellow warning only
            }
          }
        }
      }
    }
    this.prevInIntersection = insideInt;

    // 6. Cone knock check
    for (const c of cones) {
      if (!c.knocked && c.body.position.distanceTo(c.home) > 1.2) {
        c.knocked = true;
        this.penalize(20, 'Hit a Traffic Cone!');
      }
    }

    // 7. Mission Target Completion
    if (m.target) {
      const dist = Math.hypot(pos.x - m.target.x, pos.z - m.target.z);
      if (dist < m.target.radius && speedKmh < 3.5) {
        if (this.missionId === 'm4' && headlightsMode === 0) {
          this.onToast('Turn ON Headlights to complete Night Lesson!', 'danger');
          return;
        }
        this.completed = true;
        this.onComplete(m.title, this.score);
      }
    }
  }
}
