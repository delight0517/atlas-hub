import test from 'node:test';
import assert from 'node:assert/strict';
import { approvalFor, checksPassed, deployedRevision, idle, sensitivePath } from './gate.mjs';

const sha='a'.repeat(40), other='b'.repeat(40);
const comment=(body, login='owner', time='2026-12-29T00:00:00Z') =>
  ({body,user:{login,type:'User'},created_at:time,updated_at:time});
test('approval is bound to the owner and exact head, with revocation', () => {
  const ok=comment('/atlas approve '+sha);
  assert.equal(approvalFor(sha,'owner',[ok],[]),true);
  assert.equal(approvalFor(other,'owner',[ok],[]),false);
  assert.equal(approvalFor(sha,'owner',[comment('/atlas approve '+sha,'stranger')],[]),false);
  assert.equal(approvalFor(sha,'owner',[ok,comment('/atlas revoke '+sha,'owner','2026-12-29T01:00:00Z')],[]),false);
  assert.equal(approvalFor(sha,'owner',[{...ok,updated_at:'later'}],[]),false);
  assert.equal(approvalFor(sha,'owner',[],[{user:{login:'owner',type:'User'},commit_id:sha,state:'APPROVED',submitted_at:'2026-12-29'}]),true);
});
test('checks, occupancy and protected files fail closed', () => {
  const run={id:1,name:'atlas-release-checks',head_sha:sha,app:{slug:'github-actions'},status:'completed',conclusion:'success'};
  assert.equal(checksPassed([run],sha,run.name),true);
  assert.equal(checksPassed([run,{...run,id:2,conclusion:'failure'}],sha,run.name),false);
  assert.equal(checksPassed([run],other,run.name),false);
  const now=Date.parse('2026-12-29T00:00:00Z'), s={at:new Date(now).toISOString(),players:0,held:0,inRound:0};
  assert.equal(idle(s,now),true);
  assert.equal(idle({...s,inRound:undefined},now),false);
  assert.equal(idle(s,now+121000),false);
  assert.equal(sensitivePath('.github/workflows/release.yml'),true);
  assert.equal(sensitivePath('public/games/room-clean/toyroom.js'),false);
});
test('deployment must include the merge and preserve changed files', () => {
  const files=[{filename:'game.js'}];
  assert.equal(deployedRevision(sha,sha,null,files),true);
  assert.equal(deployedRevision(other,sha,{status:'ahead',files:[{filename:'docs/a.md'}]},files),true);
  assert.equal(deployedRevision(other,sha,{status:'ahead',files:[{filename:'game.js'}]},files),false);
  assert.equal(deployedRevision(other,sha,{status:'diverged',files:[]},files),false);
});
