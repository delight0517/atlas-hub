import test from 'node:test';
import assert from 'node:assert/strict';
import { run } from './controller.mjs';
const sha='a'.repeat(40), base='b'.repeat(40), merge='c'.repeat(40);
const time=Date.parse('2026-12-29T00:00:00Z');
function fixture({approved=true, changed=false, busy=false, live=false}={}) {
  const writes=[], states=[];
  const pr={number:1,state:'open',draft:false,mergeable:true,changed_files:1,
    base:{ref:'main',sha:base},head:{sha,repo:{full_name:'owner/repo'}},labels:[{name:'deploy-queue'}]};
  let merged=false, reads=0;
  const api=async (path,method='GET',body) => {
    if(method!=='GET') { writes.push([path,method,body]); if(path.endsWith('/merge')) {merged=true; return {merged:true,sha:merge};} return {}; }
    const p=path.split('?')[0];
    if(p==='/repos/owner/repo') return {owner:{login:'owner'},default_branch:'main'};
    if(p.endsWith('/issues')) return path.includes('state=open') ? [{number:1,pull_request:{}}] : merged ? [{number:1,pull_request:{}}] : [];
    if(p.endsWith('/pulls/1')) { reads++; return {...pr,head:{...pr.head,sha:changed && reads>1 ? 'd'.repeat(40):sha},merged,merge_commit_sha:merged?merge:null}; }
    if(p.endsWith('/files')) return [{filename:'game.js'}];
    if(p.endsWith('/comments')) return approved ? [{body:'/atlas approve '+sha,user:{login:'owner',type:'User'},created_at:'x',updated_at:'x'}] : [];
    if(p.endsWith('/reviews')) return [];
    if(p.endsWith('/check-runs')) return {check_runs:[{id:1,name:'atlas-release-checks',head_sha:sha,app:{slug:'github-actions'},status:'completed',conclusion:'success'}]};
    if(p.endsWith('/git/ref/heads/main')) return {object:{sha:base}};
    if(p.endsWith('/labels/atlas-deploy-pending')) return {name:'atlas-deploy-pending'};
    throw Error('Unexpected '+path);
  };
  const fetchFn=async url => ({ok:true,json:async()=>url.endsWith('/status') ?
    {at:new Date(time).toISOString(),players:busy?1:0,held:0,inRound:0} : {revision:live?merge:base}});
  const options={repo:'owner/repo',token:'test',api,fetchFn,now:()=>time,delay:async()=>{},log:s=>states.push(s),
    config:{statusUrl:'https://example.com/status',deployUrls:['https://example.com/version']}};
  return {options,writes,states};
}
test('no approval, busy game or changed head never merges', async () => {
  for (const options of [{approved:false},{busy:true},{changed:true}]) {
    const f=fixture(options); await run(f.options);
    assert.equal(f.writes.some(([p])=>p.endsWith('/merge')),false);
  }
});
test('merge persists verification before merge and remains pending until live', async () => {
  const f=fixture(); await run(f.options);
  const label=f.writes.findIndex(([p])=>p.endsWith('/issues/1/labels'));
  const mergeAt=f.writes.findIndex(([p])=>p.endsWith('/merge'));
  assert.ok(label>=0 && mergeAt>label);
  assert.equal(f.writes[mergeAt][2].sha,sha);
  assert.equal(f.writes.some(([p,m])=>m==='DELETE'),false);
  assert.ok(f.states.some(s=>s.includes('운영 검증 대기')));
});
