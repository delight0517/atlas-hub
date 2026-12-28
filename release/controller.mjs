import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { approvalFor, checksPassed, deployedRevision, idle, sensitivePath, SHA } from './gate.mjs';

const PENDING = 'atlas-deploy-pending';
const QUEUE = 'deploy-queue';
const MARK = '<!-- atlas-release-state-v1 -->';
const CHECK = 'atlas-release-checks';
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

export function createApi(token, fetchFn = fetch) {
  return async (path, method = 'GET', body) => {
    const r = await fetchFn('https://api.github.com' + path, {
      method, signal: AbortSignal.timeout(30000),
      headers: { Authorization: 'Bearer ' + token, Accept: 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28', ...(body ? {'Content-Type':'application/json'} : {}) },
      ...(body ? {body:JSON.stringify(body)} : {})
    });
    const data = r.status === 204 ? null : await r.json().catch(() => null);
    if (!r.ok) throw Object.assign(new Error('GitHub API ' + r.status + ' ' + path.split('?')[0]), {status:r.status});
    return data;
  };
}
async function pages(api, path, key) {
  const out = [];
  for (let page=1; page<=20; page++) {
    const result = await api(path + (path.includes('?') ? '&' : '?') + 'per_page=100&page=' + page);
    const rows = key ? result?.[key] : result;
    if (!Array.isArray(rows)) throw Error('Invalid GitHub response');
    out.push(...rows);
    if (rows.length < 100) return out;
  }
  throw Error('Pagination limit reached');
}
export async function run({repo, token, config, api = createApi(token), fetchFn = fetch,
  now = Date.now, delay = sleep, log = console.log, dry = false}) {
  if (!/^[\w.-]+\/[\w.-]+$/.test(repo || '') || !token) throw Error('Repository and token required');
  if (!Array.isArray(config.deployUrls) || !config.deployUrls.length ||
      !config.deployUrls.every(u => new URL(u).protocol === 'https:') ||
      !config.statusUrl || new URL(config.statusUrl).protocol !== 'https:') throw Error('Invalid release configuration');
  const root = '/repos/' + repo;
  const meta = await api(root);
  const owner = meta.owner?.login, branch = meta.default_branch;
  if (!owner || !branch) throw Error('Repository identity unavailable');
  async function state(n, message) {
    log('#' + n + ' ' + message);
    if (dry) return;
    const cs = await pages(api, root + '/issues/' + n + '/comments');
    const old = cs.find(c => c.user?.login === 'github-actions[bot]' && c.body?.startsWith(MARK));
    const body = MARK + '\nAtlas 배포 상태 · ' + message;
    if (old?.body === body) return;
    if (old) await api(root + '/issues/comments/' + old.id, 'PATCH', {body});
    else await api(root + '/issues/' + n + '/comments', 'POST', {body});
  }
  async function status() {
    try {
      const r = await fetchFn(config.statusUrl, {cache:'no-store', signal:AbortSignal.timeout(30000)});
      return r.ok && idle(await r.json(), now());
    } catch { return false; }
  }
  async function approved(p) {
    const comments = await pages(api, root + '/issues/' + p.number + '/comments');
    const reviews = await pages(api, root + '/pulls/' + p.number + '/reviews');
    return approvalFor(p.head.sha, owner, comments, reviews);
  }
  const queued = await pages(api, root + '/issues?state=open&labels=' + QUEUE);
  let mergedThisRun = false;
  for (const issue of queued.filter(i => i.pull_request)) {
    const n = issue.number, p = await api(root + '/pulls/' + n);
    if (p.state !== 'open' || p.base.ref !== branch || p.draft || p.head.repo?.full_name !== repo) {
      await state(n, '검토 대기 · 초안, 대상 브랜치 또는 저장소 확인 필요'); continue;
    }
    const sha = p.head.sha;
    if (!(await approved(p))) { await state(n, '승인 대기 · 현재 커밋에 대한 소유자 승인 필요'); continue; }
    const files = await pages(api, root + '/pulls/' + n + '/files');
    if (files.length !== p.changed_files || files.some(f => sensitivePath(f.filename) || f.previous_filename && sensitivePath(f.previous_filename))) {
      await state(n, '수동 검토 필요 · 보호 설정 변경 또는 파일 목록 확인 실패'); continue;
    }
    const checks = await pages(api, root + '/commits/' + sha + '/check-runs?filter=all', 'check_runs');
    if (!checksPassed(checks, sha, CHECK)) { await state(n, '검사 대기 · ' + sha.slice(0, 12)); continue; }
    if (p.mergeable !== true) { await state(n, '충돌 또는 병합 가능 여부 확인 대기'); continue; }
    if (!(await status())) { await state(n, '접속 상태 확인 대기'); continue; }
    await delay(60000);
    if (!(await status())) { await state(n, '접속 상태 재확인 대기'); continue; }
    const fresh = await api(root + '/pulls/' + n);
    const base = await api(root + '/git/ref/heads/' + encodeURIComponent(branch));
    if (fresh.state !== 'open' || fresh.draft || fresh.head.sha !== sha || fresh.base.sha !== p.base.sha ||
        base.object?.sha !== p.base.sha || fresh.mergeable !== true || !(await approved(fresh)) ||
        !fresh.labels.some(l => l.name === QUEUE)) {
      await state(n, '승인 또는 브랜치 변경 · 재검사 대기'); continue;
    }
    const finalChecks = await pages(api, root + '/commits/' + sha + '/check-runs?filter=all', 'check_runs');
    if (!checksPassed(finalChecks, sha, CHECK)) { await state(n, '검사 재확인 대기'); continue; }
    if (dry) { await state(n, '병합 가능 · dry run'); continue; }
    // Persist the pending label before merging, so a crash cannot lose verification.
    try { await api(root + '/labels/' + PENDING); }
    catch (e) {
      if (e.status !== 404) throw e;
      await api(root + '/labels', 'POST', {name:PENDING, color:'d4a72c'});
    }
    await api(root + '/issues/' + n + '/labels', 'POST', {labels:[PENDING]});
    const result = await api(root + '/pulls/' + n + '/merge', 'PUT', {merge_method:'squash', sha});
    if (!result?.merged) throw Error('Merge not confirmed');
    await state(n, '병합 완료 · 배포 검증 대기 · ' + result.sha);
    mergedThisRun = true;
    break; // Recheck the base and game occupancy before any further merge.
  }
  const pending = await pages(api, root + '/issues?state=closed&labels=' + PENDING);
  for (const issue of pending.filter(i => i.pull_request)) {
    const p = await api(root + '/pulls/' + issue.number);
    if (!p.merged || !SHA.test(p.merge_commit_sha || '')) continue;
    const files = await pages(api, root + '/pulls/' + p.number + '/files');
    const results = [];
    for (const url of config.deployUrls) {
      let ok = false;
      try {
        const r = await fetchFn(url, {cache:'no-store', signal:AbortSignal.timeout(30000)});
        const rev = r.ok ? (await r.json()).revision : null;
        const cmp = SHA.test(rev || '') && rev !== p.merge_commit_sha
          ? await api(root + '/compare/' + p.merge_commit_sha + '...' + rev) : null;
        ok = deployedRevision(rev, p.merge_commit_sha, cmp, files);
      } catch { /* Unknown remains pending. */ }
      results.push(ok);
    }
    if (results.every(Boolean)) {
      await state(p.number, '운영 배포 검증 완료 · ' + p.merge_commit_sha);
      if (!dry) await api(root + '/issues/' + p.number + '/labels/' + PENDING, 'DELETE');
    } else await state(p.number, '병합 완료 · 운영 검증 대기 ' + results.filter(Boolean).length + '/' + results.length);
  }
  return {mergedThisRun};
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const config = JSON.parse(readFileSync(process.env.ATLAS_CONFIG || '.atlas/release.json', 'utf8'));
  run({repo:process.env.GITHUB_REPOSITORY, token:process.env.GH_TOKEN, config,
    dry:process.argv.includes('--dry')}).catch(e => { console.error(e.message); process.exitCode=1; });
}
