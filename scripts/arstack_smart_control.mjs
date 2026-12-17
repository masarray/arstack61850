// SPDX-License-Identifier: AGPL-3.0-only
// Owner-authorized GitHub comment controller. Runs ONLY from trusted main code.
import { readFileSync, appendFileSync } from 'node:fs';

export const REPO = 'masarray/arstack61850';
export const PREVIEW_WORKFLOW = 'arstack-studio-native-preview.yml';
const SHA = '[0-9a-f]{40}';
const commandPattern = new RegExp('^/arstack-(ci|release) (status|field|firmware|rc) (' + SHA + ')$');

export function parseCommand(body) {
  const match = commandPattern.exec(typeof body === 'string' ? body.trim() : '');
  if (!match) return null;
  const [, family, lane, sha] = match;
  if (family === 'ci' && !['status', 'field', 'firmware'].includes(lane)) return null;
  if (family === 'release' && lane !== 'rc') return null;
  return { family, lane, sha };
}

export function authorizedEvent(event) {
  return !!(event?.repository?.full_name === REPO &&
    event?.issue?.pull_request && Number.isSafeInteger(event?.issue?.number) &&
    event?.comment?.author_association === 'OWNER' &&
    event?.comment?.user?.login === 'masarray' &&
    Number.isSafeInteger(event?.comment?.id) &&
    parseCommand(event?.comment?.body));
}

export function validatePr(event, pr, command) {
  if (!authorizedEvent(event)) throw Error('OWNER_PR_COMMENT_REQUIRED');
  if (pr?.number !== event.issue.number || pr?.base?.repo?.full_name !== REPO ||
      pr?.base?.ref !== 'main' || pr?.head?.repo?.full_name !== REPO ||
      pr?.head?.sha !== command.sha || !/^[a-zA-Z0-9._/-]{1,120}$/.test(pr?.head?.ref || ''))
    throw Error('EXACT_SAME_REPO_MAIN_PR_REQUIRED');
  if (command.family === 'ci' && pr.state !== 'open') throw Error('CI_REQUIRES_OPEN_PR');
  if (command.family === 'release' &&
      (pr.state !== 'closed' || !pr.merged_at || !/^[0-9a-f]{40}$/.test(pr.merge_commit_sha || '')))
    throw Error('RELEASE_REQUIRES_MERGED_PR');
  return {number: pr.number, head: pr.head.sha, branch: pr.head.ref, merge: pr.merge_commit_sha};
}

export function hasEarlierRequest(comments, event, command) {
  if (!Array.isArray(comments)) throw Error('COMMENT_HISTORY_INVALID');
  return comments.some(c => c.id < event.comment.id && c.user?.login === 'masarray' &&
    c.author_association === 'OWNER' &&
    parseCommand(c.body)?.family === command.family &&
    parseCommand(c.body)?.lane === command.lane &&
    parseCommand(c.body)?.sha === command.sha);
}

export function validatedNativePreviewRun(runs, artifacts, pr, sha) {
  if (!Array.isArray(runs) || !Array.isArray(artifacts)) throw Error('PREVIEW_EVIDENCE_INVALID');
  const run = runs.filter(r => r.head_sha === sha && r.conclusion === 'success' &&
    r.status === 'completed' && ['pull_request', 'workflow_dispatch'].includes(r.event) &&
    (r.head_repository?.full_name === REPO || r.head_repository === undefined) &&
    (r.event === 'pull_request' || r.display_title === 'ARStack Studio Field PR' + pr + ' ' + sha))
    .sort((a, b) => b.id - a.id)[0];
  if (!run) throw Error('EXACT_HEAD_NATIVE_PREVIEW_SUCCESS_REQUIRED');
  const expected = ['arstack-studio-native-preview-win-x64-' + pr + '-' + sha,
    'arstack-studio-linux-esp32p4-dual-preview', 'arstack-esp32p4-smv-firmware'];
  for (const name of expected) {
    const hits = artifacts.filter(a => a.name === name && !a.expired &&
      a.workflow_run?.id === run.id && a.workflow_run?.head_sha === sha &&
      /^sha256:[a-f0-9]{64}$/.test(a.digest || ''));
    if (hits.length !== 1) throw Error('PAIRED_ARTIFACT_NOT_VERIFIED: ' + name);
  }
  return { run: run.id, windows: expected[0] };
}

export async function getComments(api, number) {
  const comments = [];
  for (let page = 1; page <= 10; page++) {
    const chunk = await api('/issues/' + number + '/comments?per_page=100&page=' + page);
    if (!Array.isArray(chunk)) throw Error('COMMENTS_API_INVALID');
    comments.push(...chunk);
    if (chunk.length < 100) return comments;
  }
  throw Error('COMMENTS_PAGINATION_LIMIT');
}

export async function processComment(event, api) {
  if (!authorizedEvent(event)) return { kind: 'ignored' };
  const command = parseCommand(event.comment.body);
  const pr = await api('/pulls/' + event.issue.number);
  const target = validatePr(event, pr, command);
  const comments = await getComments(api, pr.number);
  if (hasEarlierRequest(comments, event, command))
    return {kind: 'skipped', reason: 'duplicate-owner-command'};

  if (command.family === 'ci') {
    if (command.lane === 'status') {
      const checks = await api('/commits/' + target.head + '/check-runs?per_page=100');
      return {kind: 'status', sha: target.head,
        checks: (checks.check_runs || []).map(c => ({name: c.name, conclusion: c.conclusion}))};
    }
    const workflow = command.lane === 'field' ? PREVIEW_WORKFLOW : 'esp32p4-smv-injector.yml';
    const existing = await api('/actions/workflows/' + workflow + '/runs?per_page=100&head_sha=' + target.head);
    if (!Array.isArray(existing.workflow_runs)) throw Error('RUN_HISTORY_INVALID');
    const earlier = existing.workflow_runs.filter(r => r.head_sha === target.head &&
      (r.event === 'pull_request' || r.event === 'workflow_dispatch') &&
      (command.lane !== 'field' ||
        (r.event === 'pull_request' || r.display_title ===
          'ARStack Studio Field PR' + pr.number + ' ' + target.head)));
    if (earlier.some(r => r.conclusion === 'success' || r.status !== 'completed'))
      return {kind: 'skipped', reason: 'exact-head-ci-already-available-or-active'};
    if (earlier.some(r => r.status === 'completed'))
      throw Error('FAILED_CI_REQUIRES_SOURCE_FIX_NOT_REPEAT');
    const current = await api('/pulls/' + pr.number);
    validatePr(event, current, command); // Fail closed on moving PR head.
    await api('/actions/workflows/' + workflow + '/dispatches', 'POST', {
      ref: target.branch,
      inputs: command.lane === 'field' ?
        {pr_number: String(pr.number), expected_sha: target.head} :
        {dual_revision_preview: 'true'}
    });
    return {kind: 'dispatched', lane: command.lane, sha: target.head};
  }

  // No rebuild on release: consume an immutable, exactly paired PR preview.
  const headCommit = await api('/git/commits/' + target.head);
  const mergeCommit = await api('/git/commits/' + target.merge);
  if (headCommit?.tree?.sha !== mergeCommit?.tree?.sha || !headCommit?.tree?.sha)
    throw Error('MERGED_SOURCE_TREE_DIFFERS_FROM_PUBLISHED_BINARIES');
  const ancestry = await api('/compare/' + target.merge + '...main');
  if (!['ahead', 'identical'].includes(ancestry.status) || ancestry.behind_by !== 0)
    throw Error('MERGED_SOURCE_NOT_IN_MAIN');
  const checks = await api('/commits/' + target.head + '/check-runs?per_page=100');
  if (!Array.isArray(checks.check_runs) || checks.check_runs.length < 2 ||
    checks.check_runs.some(c => c.conclusion !== 'success'))
    throw Error('EXACT_SOURCE_CHECKS_NOT_ALL_GREEN');
  const runs = await api('/actions/workflows/' + PREVIEW_WORKFLOW +
    '/runs?per_page=100&head_sha=' + target.head);
  if (!Array.isArray(runs.workflow_runs)) throw Error('PREVIEW_RUN_HISTORY_INVALID');
  const matching = runs.workflow_runs.filter(r => r.head_sha === target.head &&
    r.status === 'completed' && r.conclusion === 'success');
  if (!matching.length) throw Error('NO_SUCCESSFUL_PREVIEW_RUN');
  let preview = null;
  for (const run of matching.sort((a,b) => b.id-a.id)) {
    const response = await api('/actions/runs/' + run.id + '/artifacts?per_page=100');
    try { preview = validatedNativePreviewRun([run], response.artifacts, pr.number, target.head); break; }
    catch (err) { if (!/^PAIRED_ARTIFACT_NOT_VERIFIED|EXACT_HEAD_NATIVE_PREVIEW/.test(err.message)) throw err; }
  }
  if (!preview) throw Error('NO_UNEXPIRED_PAIRED_PREVIEW_ARTIFACTS');
  const tag = 'arstack-studio-pr' + pr.number + '-rc1';
  try {
    const existing = await api('/releases/tags/' + tag);
    if (existing?.tag_name === tag) return {kind: 'skipped', reason: 'release-already-public', tag};
    throw Error('RELEASE_TAG_UNEXPECTED_API_RESULT');
  } catch (e) { if (!String(e.message).startsWith('GITHUB_API_404')) throw e; }
  const confirmedPr = await api('/pulls/' + pr.number);
  validatePr(event, confirmedPr, command);
  if (confirmedPr.merge_commit_sha !== target.merge) throw Error('MERGE_COMMIT_DRIFT');
  return {kind: 'release', tag, pr: pr.number, sha: target.head,
    merge: target.merge, run: preview.run, windows: preview.windows};
}

async function main() {
  const token = process.env.GH_TOKEN;
  if (!token || process.env.GITHUB_REPOSITORY !== REPO) throw Error('CONTROLLER_ENV_INVALID');
  const event = JSON.parse(readFileSync(process.env.GITHUB_EVENT_PATH, 'utf8'));
  const api = async (path, method = 'GET', data) => {
    const response = await fetch('https://api.github.com/repos/' + REPO + path, {
      method,
      headers: {Authorization: 'Bearer ' + token, Accept: 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28', ...(data ? {'Content-Type': 'application/json'} : {})},
      ...(data ? {body: JSON.stringify(data)} : {})
    });
    if (!response.ok) throw Error('GITHUB_API_' + response.status + ' ' + path + ' ' +
      (await response.text()).slice(0, 300));
    return response.status === 204 ? null : response.json();
  };
  const result = await processComment(event, api);
  console.log('ARSTACK_CONTROL_' + result.kind.toUpperCase() + ': ' + JSON.stringify(result));
  if (process.env.GITHUB_OUTPUT) {
    for (const key of ['kind', 'tag', 'pr', 'sha', 'merge', 'run', 'windows'])
      if (result[key] !== undefined) appendFileSync(process.env.GITHUB_OUTPUT,
        key + '=' + String(result[key]) + '\n');
  }
}
if (process.argv[1]?.replaceAll('\\', '/').endsWith('/scripts/arstack_smart_control.mjs'))
  main().catch(error => {console.error(error.message); process.exitCode = 1;});
