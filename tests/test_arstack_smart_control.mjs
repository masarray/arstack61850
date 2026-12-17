import {test} from 'node:test';
import assert from 'node:assert/strict';
import {parseCommand, authorizedEvent, validatePr, hasEarlierRequest,
  validatedNativePreviewRun, processComment, REPO} from '../scripts/arstack_smart_control.mjs';
const SHA='0c135fb59c9ee720a5aec14e604e918b9800b7d5';
const MERGE='6a828b5afd97035a1e3b21e5b11d41ffc4c0aa83';
function event(body='/arstack-release rc '+SHA){return {repository:{full_name:REPO},
  issue:{number:365,pull_request:{url:'https://api.github.com/repos/masarray/arstack61850/pulls/365'}},
  comment:{id:777,body,user:{login:'masarray'},author_association:'OWNER'}};}
function pr(open=false){return {number:365,state:open?'open':'closed',merged_at:open?null:'2026-12-17T13:18:55Z',
  merge_commit_sha:MERGE,base:{ref:'main',repo:{full_name:REPO}},
  head:{sha:SHA,ref:'feat/studio-manual-sv-wire-identity',repo:{full_name:REPO}}};}
function run(){return {id:50052947142,head_sha:SHA,status:'completed',conclusion:'success',event:'pull_request',head_repository:{full_name:REPO}};}
function artifacts(){return ['arstack-studio-native-preview-win-x64-365-'+SHA,
 'arstack-studio-linux-esp32p4-dual-preview','arstack-esp32p4-smv-firmware'].map((name,id)=>({id:17100000+id,name,expired:false,
 digest:'sha256:'+'a'.repeat(64),workflow_run:{id:50052947142,head_sha:SHA}}));}
function apiForRelease(overrides={}){const record=[];const map={
 '/pulls/365':pr(), '/issues/365/comments?per_page=100&page=1':[],
 ['/git/commits/'+SHA]:{tree:{sha:'tree-exact'}},['/git/commits/'+MERGE]:{tree:{sha:'tree-exact'}},
 ['/compare/'+MERGE+'...main']:{status:'identical',behind_by:0},
 ['/commits/'+SHA+'/check-runs?per_page=100']:{check_runs:[{conclusion:'success'}, {conclusion:'success'}]},
 ['/actions/workflows/arstack-studio-native-preview.yml/runs?per_page=100&head_sha='+SHA]:{workflow_runs:[run()]},
 '/actions/runs/50052947142/artifacts?per_page=100':{artifacts:artifacts()}
 };return {record,api:async(path,method='GET',data)=>{record.push({path,method,data});
 if(method==='POST' && path.endsWith('/dispatches'))return null;
 if(Object.hasOwn(overrides,path))return overrides[path];
 if(path.startsWith('/releases/tags/'))throw Error('GITHUB_API_404');
 if(!Object.hasOwn(map,path))throw Error('TEST_UNEXPECTED_ENDPOINT:'+path);
 return map[path];}};}

test('exact grammar: only supported minimal owner commands',()=>{
 assert.deepEqual(parseCommand('/arstack-ci field '+SHA),{family:'ci',lane:'field',sha:SHA});
 assert.deepEqual(parseCommand('/arstack-ci firmware '+SHA),{family:'ci',lane:'firmware',sha:SHA});
 assert.deepEqual(parseCommand('/arstack-ci status '+SHA),{family:'ci',lane:'status',sha:SHA});
 for(const body of ['/arstack-release stable '+SHA,'/arstack-ci full '+SHA,
 '/arstack-release rc main','/arstack-release rc '+SHA+' extra',
 '/arstack-ci field '+SHA.toUpperCase(),'/arstack-release rc '+SHA+'\nrun malicious'])
   assert.equal(parseCommand(body),null);
});
test('only repository owner PR comments may request execution',()=>{
 assert.equal(authorizedEvent(event()),true);
 for(const patch of [{repository:{full_name:'evil/repo'}},{issue:{number:365}},
 {comment:{...event().comment,user:{login:'attacker'}}},
 {comment:{...event().comment,author_association:'COLLABORATOR'}}])
  assert.equal(authorizedEvent({...event(),...patch}),false);
});
test('PR input is immutable and same-repo main only',()=>{
 assert.equal(validatePr(event(),pr(),parseCommand(event().comment.body)).number,365);
 assert.throws(()=>validatePr(event(),{...pr(),head:{...pr().head,sha:MERGE}},parseCommand(event().comment.body)),/EXACT/);
 assert.throws(()=>validatePr(event(),{...pr(),head:{...pr().head,repo:{full_name:'evil/repo'}}},parseCommand(event().comment.body)),/EXACT/);
 assert.throws(()=>validatePr(event(),pr(true),parseCommand(event().comment.body)),/MERGED/);
 assert.throws(()=>validatePr(event('/arstack-ci field '+SHA),pr(),parseCommand('/arstack-ci field '+SHA)),/OPEN/);
});
test('duplicate owner command avoids redundant build/release',()=>{
 assert.equal(hasEarlierRequest([{id:123,user:{login:'masarray'},author_association:'OWNER',body:event().comment.body}],event(),parseCommand(event().comment.body)),true);
 assert.equal(hasEarlierRequest([{id:999,user:{login:'masarray'},author_association:'OWNER',body:event().comment.body}],event(),parseCommand(event().comment.body)),false);
});
test('matched artifact contract rejects expiry, swapped PR SHA and missing firmware',()=>{
 assert.equal(validatedNativePreviewRun([run()],artifacts(),365,SHA).run,50052947142);
 for(const change of [a=>a.pop(),a=>{a[0].expired=true},a=>{a[1].workflow_run.head_sha=MERGE},a=>{a[2].digest=null}]){
  const list=artifacts();change(list);
  assert.throws(()=>validatedNativePreviewRun([run()],list,365,SHA),/PAIRED_ARTIFACT/);
 }
});
test('release happy path uses already tested artifact and emits immutable tag identity',async()=>{
 const {record,api}=apiForRelease();const result=await processComment(event(),api);
 assert.deepEqual(result,{kind:'release',tag:'arstack-studio-pr365-rc1',pr:365,sha:SHA,
 merge:MERGE,run:50052947142,windows:'arstack-studio-native-preview-win-x64-365-'+SHA});
 assert.ok(!record.some(x=>x.method!=='GET'));
});
test('release refuses nonmatching merge tree and unqualified source',async()=>{
 const a=apiForRelease({['/git/commits/'+MERGE]:{tree:{sha:'other-tree'}}});
 await assert.rejects(processComment(event(),a.api),/SOURCE_TREE_DIFFERS/);
 const b=apiForRelease({['/commits/'+SHA+'/check-runs?per_page=100']:{check_runs:[{conclusion:'success'},{conclusion:'failure'}]}});
 await assert.rejects(processComment(event(),b.api),/NOT_ALL_GREEN/);
});
test('field CI requests one exact PR branch dispatch with source-SHA preflight',async()=>{
 const e=event('/arstack-ci field '+SHA);const base=apiForRelease({'/pulls/365':pr(true),
 ['/actions/workflows/arstack-studio-native-preview.yml/runs?per_page=100&head_sha='+SHA]:{workflow_runs:[]}});
 const result=await processComment(e,base.api);
 assert.equal(result.kind,'dispatched');assert.equal(result.lane,'field');
 const d=base.record.find(x=>x.method==='POST');
 assert.deepEqual(d.data,{ref:pr().head.ref,inputs:{pr_number:'365',expected_sha:SHA}});
});
