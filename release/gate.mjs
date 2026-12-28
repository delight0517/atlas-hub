export const APPROVAL = /^\/atlas (approve|revoke) ([a-f0-9]{40})\s*$/;
export const SHA = /^[a-f0-9]{40}$/;

// Only an explicit, current decision from the repository owner authorizes a release.
export function approvalFor(sha, owner, comments, reviews) {
  if (!SHA.test(sha) || !owner) return false;
  const events = [];
  for (const c of comments) {
    if (c.user?.login !== owner || c.user?.type !== 'User' || c.created_at !== c.updated_at) continue;
    const m = (c.body || '').trim().match(APPROVAL);
    if (m?.[2] === sha) events.push([c.created_at, m[1] === 'approve']);
  }
  for (const r of reviews) {
    if (r.user?.login !== owner || r.user?.type !== 'User' || r.commit_id !== sha) continue;
    if (['APPROVED', 'CHANGES_REQUESTED', 'DISMISSED'].includes(r.state))
      events.push([r.submitted_at, r.state === 'APPROVED']);
  }
  events.sort((a,b) => String(a[0]).localeCompare(String(b[0])) || Number(a[1])-Number(b[1]));
  return events.at(-1)?.[1] === true;
}

export function sensitivePath(p) {
  return /(^|\/)(\.github|\.atlas|\.env)(?:\/|\.|$)/i.test(p) ||
    /(^|\/)(?:[^/]*(?:secret|credential|auth|token|billing|payment|permission|security|deploy|release)[^/]*|wrangler\.[^/]+|package(?:-lock)?\.json)(?:\/|$)/i.test(p);
}
export function checksPassed(runs, sha, name) {
  const matches = runs.filter(r => r.name === name && r.head_sha === sha && r.app?.slug === 'github-actions');
  if (!matches.length) return false;
  const latest = matches.sort((a,b) => b.id-a.id)[0];
  return latest.status === 'completed' && latest.conclusion === 'success';
}
export function idle(s, now = Date.now()) {
  const at = Date.parse(s?.at);
  return Number.isFinite(at) && Math.abs(now-at) <= 120000 &&
    s.players === 0 && s.held === 0 && s.inRound === 0;
}
export function deployedRevision(revision, merge, comparison, files) {
  if (!SHA.test(revision || '') || !SHA.test(merge || '')) return false;
  if (revision === merge) return true;
  if (comparison?.status !== 'ahead' || !Array.isArray(comparison.files) || comparison.files.length >= 300) return false;
  const touched = new Set(files.flatMap(f => [f.filename, f.previous_filename].filter(Boolean)));
  return !comparison.files.some(f => touched.has(f.filename) || touched.has(f.previous_filename));
}
