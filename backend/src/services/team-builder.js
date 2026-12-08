/**
 * Splits a group into project teams. Deterministic for a seed and explainable (no AI):
 * people are taken in a seeded random order and each goes to the team where they add the
 * most skills the team lacks; ties go to the team they share the most free time with,
 * then to the smaller team.
 */

/** Small seeded PRNG (mulberry32): the same seed always gives the same line-up. */
function mulberry32(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function shuffled(items, seed) {
  const out = [...items];
  const random = mulberry32(seed);
  for (let i = out.length - 1; i > 0; i -= 1) {
    const j = Math.floor(random() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

const skillKey = (skill) => skill.trim().toLowerCase();

/** Skills of a team without case-insensitive repeats, in first-seen order. */
export function teamSkills(members) {
  const seen = new Set();
  const out = [];
  for (const member of members) {
    for (const skill of member.skills ?? []) {
      if (seen.has(skillKey(skill))) continue;
      seen.add(skillKey(skill));
      out.push(skill);
    }
  }
  return out;
}

/**
 * @template {{id: string, skills?: string[]}} M
 * @param {{members: M[], teamCount: number, seed: number,
 *   sharedMinutes: (aId: string, bId: string) => number}} input
 * @returns {M[][]} `teamCount` teams whose sizes differ by at most one
 */
export function buildTeams({ members, teamCount, seed, sharedMinutes }) {
  const base = Math.floor(members.length / teamCount);
  const extra = members.length % teamCount;
  const teams = Array.from({ length: teamCount }, (_, index) => ({
    capacity: base + (index < extra ? 1 : 0),
    members: [],
    skills: new Set(),
  }));

  for (const member of shuffled(members, seed)) {
    const own = new Set((member.skills ?? []).map(skillKey));
    let best = null;
    for (const team of teams) {
      if (team.members.length >= team.capacity) continue;
      const score = [
        [...own].filter((skill) => !team.skills.has(skill)).length,
        team.members.reduce((sum, other) => sum + sharedMinutes(member.id, other.id), 0),
        -team.members.length,
      ];
      const better = best === null || score.some((value, i) => (
        value > best.score[i] && score.slice(0, i).every((v, k) => v === best.score[k])
      ));
      if (better) best = { team, score };
    }
    best.team.members.push(member);
    for (const skill of own) best.team.skills.add(skill);
  }
  return teams.map((team) => team.members);
}
