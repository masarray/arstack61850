# ARStack61850 — CI routing and runner-budget contract

**Purpose:** fast iterations without sacrificing reliable release validation.
A normal WIP/experimental feature push must NOT start a firmware matrix,
Windows package, sanitizer run, or broad unrelated subsystem regression.

## Routing by lifecycle

| Event | What runs | What must **not** run |
| --- | --- | --- |
| Draft PR, opened/synchronized | Lightweight routing policy and deliberately opted-in checkpoint jobs | Heavy ESP-IDF, Windows Qt/installer, GCC+Clang+MSVC, sanitizers, control/MMS matrices |
| Explicit single checkpoint | Engineer selects the exact workflow/ref via `workflow_dispatch`, or a temporary opt-in one-job gate | Unrelated workflows and full platform/release packaging |
| PR `ready_for_review`, later synchronize | All *relevant* path-filtered CI, including specialized required regression | Unrelated subsystem matrices |
| `main` integration push | Relevant path-scoped integration tests (including security, control, firmware) | All-workflows-on-every-commit |
| Tagged `v*` release or manual release dispatch | ARStack Studio Windows installer + release firmware as requested | Installer on ordinary PR commits |

Every workflow keeps its own **`paths`** filters for ready PR checks.
When a Draft PR is updated, GitHub may show a workflow **skipped** record;
that record is not a passed test and must not allocate the heavy job runner.
We cannot prevent the GitHub PR event itself without also losing up-to-date
Ready-PR checks on `synchronize`.

## Firmware and PTP–SMV strategy

- **ESP32-P4 PTP Lab Profile** and **ESP32-P4 SMV Injector**:
  feature-branch `push` events are disabled; automatic `push` is scoped to
  `main` plus relevant paths. `workflow_dispatch` is supported on exact
  feature refs to create a test firmware artifact intentionally.
- `workflow_call` in the existing SV firmware workflow remains available
  to the manually/tag-triggered Studio release process.
- Draft PTP/SV development can use a **single explicit target** in the
  existing workflow (e.g. M2/M3 phase regressions plus guarded SOURCE build),
  then remove the opt-in after receiving exact-SHA evidence.
- The default firmware must never be made falsely green by treating a
  **skipped** experimental test as proof of PTP synchronization or IED lock.

## Studio, IED Simulator and protocol tests

- Studio installer (`arstack-studio-release.yml`) triggers only from a
  version tag or explicit `workflow_dispatch`, not normal PRs.
- Studio Qt, Simulator Qt and Windows lifecycle jobs remain path-scoped for
  Ready PRs but skip expensive jobs on Draft.
- Interoperability server no longer matches *all* IEC61850 headers:
  a standalone PTP time-sync change does not invoke MMS-server CI.
- Core C++, embedded and security jobs use existing PR affected-file paths
  on `main` too. Control/BRCB specialized CI uses its own affected paths
  on `main`, instead of rebuilding every Control variant for unrelated UI.
- Superseded PR heads are cancelled via workflow-specific `concurrency`
  groups. Avoid workflows that cause additional commits or dispatch siblings
  merely to perform ordinary validation.

## Working discipline

1. Implement a coherent milestone in one local/remote batch. Avoid push after
   every line edit, generated formatting change, or README adjustment.
2. Check what can be tested without hardware first (portable CTest/lint).
3. Choose **one** targeted CI checkpoint on the selected feature SHA.
4. Resolve failures, then mark Ready when normal path-scoped checks should run.
5. Before integration/release, insist on relevant **non-skipped** exact-head
   results; select the release workflow explicitly if an installer is needed.
6. A CI routing policy modification is always checked by the cheap
   `ci-routing-policy.yml` job, which runs
   `scripts/check_ci_trigger_policy.py`.

**Cost/accountability:** A skipped Draft run is acceptable metadata.
A repeated 25-minute ESP-IDF image pull, full Windows package, irrelevant
protocol matrix or repeated action per WIP commit is not.


## Owner-controlled Studio CI and public release (December 2026)

Heavy Studio paired packaging no longer triggers on normal PR synchronization.
Required, path-scoped protocol and Qt regression checks remain active for ready PRs.
The owner writes one of these **exact single-line top-level PR comments**:

- /arstack-ci status <40-character PR head SHA> — inspect checks, no new build.
- /arstack-ci firmware <40-character PR head SHA> — one firmware-only CI dispatch.
- /arstack-ci field <40-character PR head SHA> — one paired ESP32-P4,
  Windows Inno Setup/portable and Linux AppImage preview at the pinned SHA.
- /arstack-release rc <40-character merged PR source SHA> — promote already
  green, unexpired, exact-source paired preview artifacts to a public **prerelease**.
  No firmware/compiler rebuild, no replacement of latest stable.

Use the source SHA from the PR's **head** before squash merge, not the merge
commit SHA. Only repository-owner comments on same-repository main-target PRs
are authorized. The controller runs exclusively from reviewed default-branch
code, validates SHA/branch/ownership and avoids duplicate runs and duplicate tags.
The publisher additionally checks byte-identical Git trees, successful CI,
artifact provenance, SHA256s, dual-revision firmware image identities and
paired ZIP contents. Missing/expired evidence fails closed. GitHub-hosted
Actions artifacts expire; release them before their retention deadline.

The controller deliberately does **not** support an automatic stable promotion.
Physical packet capture/subscriber acceptance and explicit release qualification
are separate. The previous dual-RC publication workflow remains available only
by an explicit workflow dispatch for historical recovery.
