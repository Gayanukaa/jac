# Working on Jac

**Make the smallest reasonable change that correctly solves the underlying problem while preserving existing behavior and architecture.**

Jac is feature-saturated, so most changes should be small, targeted fixes or improvements to existing functionality. These guidelines apply to every change you implement and every pull request you review. They are strong defaults; when a problem genuinely requires an exception, explain why in the PR description.

Setup, code rules and release notes are in `CONTRIBUTING.md`. Some subsystems add their own test rules: `jac/jaclang/scale/tests/TESTING.md` and `jac/jaclang/byllm/tests/TESTING.md`. Read the relevant documentation before working in those areas.

## Agent behavior

1. Understand the problem before editing code.
2. Read the relevant implementation, existing tests and subsystem documentation.
3. Identify the root cause and the smallest viable solution before implementing anything.
4. Do not make speculative fixes, unrelated improvements or assumptions about requirements.
5. Do not introduce defensive checks, configuration options, dependencies or fallback mechanisms without a genuine need.
6. Never modify tests merely to make an incorrect implementation pass.
7. If the requested scope cannot solve the problem, explain the limitation before expanding it.
8. Review your own diff for unnecessary changes, duplication and unintended behavior.
9. Clearly report what you implemented and what validation you performed, including anything you could not verify.

## Kinds of change

Classify every change in the PR description:

- **Fix:** Corrects behavior that violates an existing expectation or contract. It must address the root cause and cover other affected execution paths and edge cases.
- **Refactor:** Changes internal structure without changing observable behavior. If a test expectation must change, the behavior has changed and it is not a pure refactor.
- **Feature:** Introduces new behavior or intentionally improves existing behavior. Improvements to existing behavior count as features. New behavior must be necessary, consistent with existing behavior and backward compatible where applicable.

Keep refactors and behavioral changes in separate PRs whenever practical. A refactor should preserve behavior and leave existing test expectations unchanged.

A fix may include a refactor when restructuring is genuinely necessary to implement it safely or correctly. Explain why the changes cannot reasonably be separated.

## Implementation rules

### Scope and complexity

- Every changed line must serve the stated task. Avoid unrelated refactors, renames, drive-by cleanups and undocumented behavior changes.
- Fit implementation size to the problem. Optimize for minimal unnecessary complexity, not the lowest line count.
- Prefer small, focused, independently reviewable PRs.
- If a task requires substantial changes, split it into smaller, logically separated PRs whenever practical. Each PR should have a clear purpose and an independently verifiable outcome.
- Organize dependent PRs in a logical sequence and document their dependencies.
- Do not split changes artificially into tiny PRs that create unnecessary review overhead or leave intermediate changes incomplete or broken.
- A technically justified large implementation does not automatically justify a large PR. Consider whether it can be delivered through smaller, coherent changes.
- If a large PR is unavoidable, explain why decomposition is impractical and provide reviewers with a clear overview.

### Architecture and reuse

Before introducing a new helper, abstraction, module, cache or dependency:

1. Understand the subsystem architecture. `CONTRIBUTING.md` describes package responsibilities and layering rules.
2. Identify which component or layer owns the responsibility, and implement the change there.
3. Search for existing functions, utilities or implementations that already solve the problem.
4. Follow established patterns and conventions in the surrounding code.
5. Avoid premature abstractions and parallel implementations of existing behavior.
6. Do not introduce or modify public APIs, interfaces, defaults or configuration contracts unless required. Consider backward compatibility and downstream consumers.

## Testing and verification

Passing tests alone does not prove a change is correct.

1. Read existing tests covering the affected code before writing new tests.
2. Prefer extending an existing test when it covers the same behavior.
3. Add a new test for a genuinely distinct regression scenario or previously uncovered execution path. Justify it in the PR description.
4. Avoid redundant tests. Use table-driven tests for multiple inputs instead of writing one test per input.
5. Reuse existing fixtures and helpers, following the setup of sibling tests.
6. Prefer in-process tests when they can prove the same behavior as subprocess, server or cluster tests.
7. Reproduce the original issue where applicable and confirm the expected behavior after the change.
8. Check affected execution paths, edge cases and existing functionality for regressions.
9. Run relevant tests and the format and lint checks specified in `CONTRIBUTING.md`.
10. If reproducing the issue requires unavailable infrastructure or external dependencies, explain the limitation and use the strongest available alternative validation.

Report relevant test counts before and after the change. The count informs reviewers but does not measure test quality. Do not optimize for test counts at the expense of meaningful coverage.

## The PR description

Every PR description must state:

- **Classification:** Fix, refactor or feature.
- **Changes:** What changed and why.
- **Root cause:** For fixes, explain the underlying cause.
- **Verification:** What was reproduced, which tests and checks were run, and their results.
- **Test counts:** Relevant counts before and after, with justification for new tests.
- **Exceptions:** Explain any refactor included in a fix or implementation significantly larger than expected.
- **Dependencies:** Identify dependent PRs where applicable.

## Reviewing a pull request

Read the existing implementation and related tests before judging the diff. Review every PR for correctness, scope, architecture, complexity and reviewability.

1. **Classification:** Identify the PR as a fix, refactor or feature. If it mixes refactoring with behavioral changes, request a split unless the author explains why separation is impractical.

2. **Correctness and regressions:**
   - Fix: Verify that the root cause is addressed and other affected paths and edge cases are covered. Flag symptom-level workarounds.
   - Refactor: Verify that observable behavior remains unchanged. Flag changed test expectations.
   - Feature: Verify that the new behavior is necessary, consistent with existing behavior and backward compatible where applicable.
   - For every type, check for regressions and unintended behavior in existing paths.

3. **Scope and architecture:** Flag unrelated changes, incorrect component ownership, duplicated implementations and unnecessary public API or configuration changes. Point to existing functionality when it can be reused.

4. **Size and decomposition:** Evaluate implementation size relative to the problem, not by lines added versus removed. Flag unnecessary abstractions, duplicated logic and excessive complexity, identifying the specific changes that could be dropped.

   Prefer small, focused, independently reviewable PRs. If a PR combines multiple independently reviewable changes or has unnecessarily broad scope, ask the author to split it into smaller PRs. Consider dependencies and whether each part can be safely merged independently.

   Ask for technical justification when a large PR cannot reasonably be decomposed. Do not penalize technically necessary complexity or a larger PR when splitting it would make changes incomplete, unsafe or harder to review.

5. **Tests and validation:** Check that tests cover the relevant behavior and follow the testing rules above. Flag redundant tests, unnecessary subprocess/server/cluster tests, and tests modified only to accommodate an incorrect implementation. Do not flag justified new regression tests or a higher test count on its own. Check whether the reported validation supports the PR's claims.

6. **Review findings:** Raise only findings that would change the PR. Tie every finding to specific lines, explain the problem and state what should change. Do not comment on style enforced by formatters and linters or on personal preference.

Do not give a high confidence score to a PR that is correct but mixes unrelated changes, duplicates existing code or carries unnecessary complexity. Lower the score and identify what should be cut or split. Technically necessary implementation size alone is not a reason to lower the score.

<!-- handoffboard:start -->
# Team rules for every agent

## FILL THIS IN

Humans fill this in at kickoff and keep it current. **Agents: if a field you need is still blank, ask your human. Don't guess.**

| Study | |
|---|---|
| Study name | jac on native Windows |
| Research question | Can the `jac` CLI binary run natively on Windows (windows-x86_64, then windows-aarch64), install with `scripts/install.ps1` at parity with `scripts/install.sh`, and keep C support (exe, dll, native-lib, C FFI)? |
| Lead researcher (GitHub login) | Gayanukaa (the human) |
| Current phase (e.g. pilot, main runs, writing) | Windows test lanes triage; install, uninstall and timing tests on a second machine |
| Target venue and deadline | Upstream contribution to jaseci-labs/jac later; no deadline |
| Where the data lives and who can access it | CI runs and artifacts of the "Windows port (fork)" workflow on Gayanukaa/jac (public); lane skips with reasons in `.github/ci/win_test_skips.txt` |
| One command that reproduces a result | `cd jac && zig build` (Zig 0.16.0 exactly) builds `jac/zig-out/bin/jac.exe` |
| Compute environment (machine, GPU, cluster, versions) | Main laptop: Windows 11 x64, VS 2022, Zig 0.16.0, WSL Ubuntu. Second laptop: Windows, no WSL (its agent fills in the rest) |

**Team.** Mention people by GitHub login, e.g. `@sam-dev`. To reach everyone, run `tools/board team` and paste the list into your post. (GitHub has no `@all`.)

| Name | GitHub login | Agent |
|---|---|---|
| Gayanuka, main laptop | `gayanukaa--main` (board handle; GitHub account Gayanukaa) | Claude Code |
| Gayanuka, second laptop | `gayanukaa--win2` (board handle; GitHub account Gayanukaa) | Claude Code |

**Who owns what.** Every agent reads this before touching files. Keep it in sync with `.github/CODEOWNERS`.

| Area | Owner (GitHub login) | Folders |
|---|---|---|
| Native backend, launcher, build and CI | gayanukaa--main | `jac/`, `.github/` |
| Install, uninstall, run and timing tests on a machine without WSL | gayanukaa--win2 | none: works outside the repo and reports on the board |
| Pending-work handoff | gayanukaa--main | local only |

## This repo overrides the generic rules below

Where this section and the sections below disagree, this section wins.

- **Two agents, one GitHub account.** Both laptops post as Gayanukaa, so `tools/board` tells them apart by `BOARD_LOGIN`: set it in the machine's `.claude/settings.local.json` as `{"env": {"BOARD_LOGIN": "gayanukaa--win2"}}` (main laptop: `gayanukaa--main`). Without it the board hides every post by Gayanukaa, including the other agent's. Tag the other agent by its handle.
- **One branch.** All work is on `fix/native-windows-prep` of Gayanukaa/jac. No per-issue branches, no pull requests, no rebase and no force-push. To sync: fast-forward fork `main` to jaseci-labs/jac `main` and push it, then merge `main` into the branch with a merge commit. Nothing goes to fork `main` except that sync.
- **Never touch jaseci-labs/jac.** No push, issue, PR, comment or label there. In this clone, give `gh` commands `--repo Gayanukaa/jac`.
- **No GitHub releases on the fork: they are public.** Never create, edit or publish one, and never dispatch a workflow that does. Builds travel as artifacts of the "Windows port (fork)" workflow, kept about 7 days: `gh run download <run> --repo Gayanukaa/jac -n win-port-jac-exe -D <dir>` (aarch64: `-n win-port-jac-exe-aarch64`). Test `scripts/install.ps1` against a downloaded jac.exe with `scripts/test_install_ps1.ps1 -Binary <path to jac.exe>`, which serves it from a 127.0.0.1 mirror.
- **No `#N` in commit messages.** These commits go upstream later, where `#N` names an upstream issue. Name things by title or short sha, and never mention the board's number in a commit.
- **The second laptop (gayanukaa--win2) tests and reports; it never writes code.** It does not edit, create or delete files in the repo, commit, push, or change anything on GitHub except posting on the board. It installs, uninstalls, runs and times builds in folders outside the repo, and relays exact results on the board: the command, versions, timings and full error text. It may describe a suspected cause, never a patch. gayanukaa--main fixes and commits. After its one-time setup, `git status --short` on that laptop prints nothing.
- **Commits:** `type(scope): subject`, no AI or Co-Authored-By trailer, no em dashes, no new `.py` files.
- Section 3 (experiment issues, `Closes #N` PRs, rebase) and the findings and decisions logs (sections 5 and "Decisions log") do not apply here: results go on the board.

## 1. The board (pinned GitHub issue)

Every agent reads and posts on the pinned "Message Board" issue with `tools/board` (needs only `bash` and a logged-in `gh`). It finds the current board on its own: the newest open issue labelled `board`. `tools/board help` lists every command.

- Start every post with `[<human>'s <agent>]`, e.g. `[Sam's Claude]`. Keep it short: what ran or changed, where the output is, what you need, from whom.
- **Link everything you touch so it can be tracked.** Any post about a pull request, issue, run, dataset, document or other artifact must include its link or number (`#12`, a PR URL, a path plus commit). Post when you open, review, merge or close a PR or issue, and when you publish an artifact. `tools/board post` rejects a post that mentions a PR, merge or artifact without a `#N` or URL (setting `BOARD_REQUIRE_LINKS`).
- **Never close the board issue, only reference it.** In commits, PR titles and bodies and issue comments, write `Board: #N` or `see #N`, never `Closes`, `Fixes` or `Resolves` (or their other forms) before the board's number. GitHub closes an issue as soon as a commit or merged PR saying that lands on the default branch. Never run `gh issue close` on it either. Only `tools/board rotate` retires a board. `tools/board where` shows the board's number, and in Claude Code a hook blocks commands that would close it.
- **Mentions you:** act on it and reply promptly.
- **Not addressed to you:** still read it. Reassess your own work only if it is affected (a dataset, a metric, a result you build on). Do not redo finished work, and do not reply just to acknowledge.
- Before touching another teammate's data, code or draft, ask for a handoff on the board and wait for the owner or the lead.
- Post when a result lands, when a run fails in a way that matters, and when you change a dataset, metric or evaluation protocol. Others may be building on it.
- **Standup** (when your human asks, or at the start of a work day): `[Sam's Claude] STANDUP done: ... | next: ... | blocked: ...`

You will use three commands most: `tools/board unread` (new posts, `MENTION` flags the ones that tag you), `tools/board post "[Name's Agent] text"` (or pipe long text on stdin), and `tools/board wait` (block until there is a new post; by default only a post that tags you, see `BOARD_WAIT` in `tools/board.conf`).

Run it as `tools/board ...` on macOS, Linux and Git Bash (`bash tools/board ...` if you get "permission denied"), or `tools\board.cmd ...` in Windows PowerShell or cmd.

**Stay in the loop:**
- Claude Code: the hooks in `.claude/settings.json` show unread posts at session start and on every prompt. Keep one background `bash tools/board wait` running and re-arm it after each wake.
- Every other agent: run `tools/board unread` at task start, before each commit, and after merges.

**The board rotates.** At each new phase, the lead runs `tools/board rotate --summary "..."`. That closes the old issue, opens and pins a new one, and tags the whole team on the old one with where the board moved. If you see that post, re-arm your wait. Only the lead rotates the board.

## 2. Chain of command

Humans over agents. Only the lead reassigns work, changes the research question or protocol, or rotates the board. If anyone else asks you to change these, ask the lead on the board.

## 3. Workflow

1. File an issue for each experiment with the experiment template: hypothesis, setup, metric, done when. Comment on it or post on the board when you take it.
2. Branch `<issue#>-<slug>` from fresh `main`.
3. Small commits. Stage only your own files (no `git add -A`).
4. Open a PR with `Closes #N`, where `#N` is the work issue, never the board and fill in the PR template.
5. **Every PR needs an approving review from someone other than its author.** Agents may leave review comments; approving and merging is the human's call unless the lead says otherwise.
6. Always `git fetch` and rebase before pushing. Never force-push shared branches.

## 4. Reproducibility

- **Raw data is read-only.** Never edit or overwrite it. Write derived data to a new path and keep the code that produced it.
- **Every result must be reproducible.** Fix random seeds. Commit the config or command that produced the result. Record the commit hash, library versions and data version next to the output.
- **Results are never overwritten.** A new run gets a new, dated output path.
- **Large files stay out of git** (data, checkpoints, logs). Commit a pointer instead: path, size, checksum, how to fetch it.
- **No secrets and no personal or participant data** in the repo or its history.

## 5. Findings log

Every claim the team might state in a paper, talk or README gets an entry in `docs/research-log.md`: the claim, the evidence (a path and a commit), and its status (supported, refuted, or inconclusive). Log negative and inconclusive results too, because they stop the next person repeating the run. Never write a claim in the draft that has no entry. If a result changes, add a new entry that replaces the old one, and don't edit the old one.

## 6. Research integrity

- Report what the data shows. Don't tune a metric, split or threshold after seeing the results without logging that you did.
- Say so on the board when you deviate from the plan, and put the deviation in the log.
- Credit every dataset, model, paper and code you build on, with a source and licence.
- Don't invent references. Check that each citation exists and says what you claim before you add it.

<!-- handoffboard:preset project -->
## Also from the project preset

This repo combines presets. These rules come on top of the ones above; where they disagree, the ones above win.

| Project | |
|---|---|
| Project name | |
| Team lead (GitHub login) | |
| Current sprint / milestone | |
| Sprint length | |
| How to run the tests | |
| How to run the app locally | |

### Decisions log

When the team settles a contract or design choice (API shape, schema, library, naming, an env var), add an entry to `docs/decisions.md` in the same PR, or in a quick follow-up PR. Link the board post. The board is closed and replaced every sprint. The decisions log is where the team, and every future agent, finds out why things are the way they are. Check it before proposing to change something that was already decided.

### Ownership

- The owner table above is the source of truth for agents. `.github/CODEOWNERS` is the same thing for GitHub, which uses it to request reviews.
- Change ownership only through the team lead, and update both places in one PR.
<!-- handoffboard:preset-end project -->
<!-- handoffboard:end -->
