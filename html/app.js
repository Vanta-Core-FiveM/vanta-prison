// vanta-prison page: the skill check for hacking a gate (from vanta-vehiclekeys). It only reports whether
// the player hit the zones; the server checks the gate, the items and the timing and decides the rest.
(() => {
    const IN_GAME = typeof GetParentResourceName === 'function';
    const $ = (id) => document.getElementById(id);
    const post = (name, data) => IN_GAME
        ? fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) }).then((r) => r.json()).catch(() => ({}))
        : Promise.resolve(console.log('[preview]', name, data));

    // Each round a zone appears and the line sweeps back and forth; hit the key while it's inside.
    const LEVELS = { easy: { rounds: 2, zone: 22, speed: 0.9 }, medium: { rounds: 3, zone: 16, speed: 1.15 }, hard: { rounds: 4, zone: 11, speed: 1.45 } };
    let skill = null;

    function newRound() {
        const s = skill;
        s.zoneStart = 15 + Math.random() * (80 - s.level.zone);
        $('skillZone').style.left = `${s.zoneStart}%`;
        $('skillZone').style.width = `${s.level.zone}%`;
        $('skillCount').textContent = `${s.done + 1} / ${s.level.rounds}`;
        $('skill').classList.remove('is-hit', 'is-miss');
    }

    function tick(t) {
        if (!skill) return;
        if (skill.last == null) skill.last = t;
        const dt = (t - skill.last) / 1000;
        skill.last = t;
        skill.pos += skill.dir * skill.level.speed * 100 * dt;
        if (skill.pos >= 100) { skill.pos = 100; skill.dir = -1; }
        if (skill.pos <= 0) { skill.pos = 0; skill.dir = 1; }
        $('skillNeedle').style.left = `${skill.pos}%`;
        skill.frame = requestAnimationFrame(tick);
    }

    function startSkill(difficulty) {
        if (skill) cancelAnimationFrame(skill.frame);
        const level = LEVELS[difficulty] || LEVELS.medium;
        skill = { level, done: 0, pos: 0, dir: 1, last: null, locked: false };
        newRound();
        $('skill').classList.remove('is-hidden');
        skill.frame = requestAnimationFrame(tick);
    }

    function endSkill(success) {
        if (!skill) return;
        cancelAnimationFrame(skill.frame);
        skill = null;
        setTimeout(() => $('skill').classList.add('is-hidden'), 250);
        post('skillDone', { success });
        if (!IN_GAME) setTimeout(() => startSkill('medium'), 1200); // preview: go again
    }

    function press() {
        const s = skill;
        if (!s || s.locked) return;
        const hit = s.pos >= s.zoneStart && s.pos <= s.zoneStart + s.level.zone;
        $('skill').classList.add(hit ? 'is-hit' : 'is-miss');
        s.locked = true;
        if (!hit) return setTimeout(() => endSkill(false), 300);
        s.done += 1;
        if (s.done >= s.level.rounds) return setTimeout(() => endSkill(true), 300);
        setTimeout(() => { if (skill === s) { s.locked = false; newRound(); } }, 300);
    }

    window.addEventListener('keydown', (e) => {
        if (!skill) return;
        if (e.key === 'Escape') { e.preventDefault(); return endSkill(false); }
        if (e.key === 'e' || e.key === 'E' || e.key === ' ') { e.preventDefault(); if (!e.repeat) press(); }
    });

    window.addEventListener('message', (e) => {
        const d = e.data || {};
        if (d.action === 'skill') startSkill(d.difficulty);
    });

    if (IN_GAME) {
        post('vantaAccent').then((d) => { if (d && /^#[0-9a-f]{3,8}$/i.test(d.accent || '')) document.documentElement.style.setProperty('--v-accent', d.accent); });
    } else {
        // Browser preview with sample data
        document.body.style.background = 'radial-gradient(ellipse at 60% 40%, #64748b, #1e293b 60%, #0f172a)';
        startSkill(location.search.includes('hard') ? 'hard' : 'medium');
    }
})();
