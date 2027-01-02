# Agent Instructions

## Non-Interactive Shell Commands

**ALWAYS use non-interactive flags** with file operations to avoid hanging on confirmation prompts.

Shell commands like `cp`, `mv`, and `rm` may be aliased to include `-i` (interactive) mode on some systems, causing the agent to hang indefinitely waiting for y/n input.

**Use these forms instead:**
```bash
# Force overwrite without prompting
cp -f source dest           # NOT: cp source dest
mv -f source dest           # NOT: mv source dest
rm -f file                  # NOT: rm file

# For recursive operations
rm -rf directory            # NOT: rm -r directory
cp -rf source dest          # NOT: cp -r source dest
```

**Other commands that may prompt:**
- `scp` - use `-o BatchMode=yes` for non-interactive
- `ssh` - use `-o BatchMode=yes` to fail instead of prompting
- `apt-get` - use `-y` flag
- `brew` - use `HOMEBREW_NO_AUTO_UPDATE=1` env var

## Issue tracking

Tasks are GitHub Issues, managed with the `gh` CLI:

```bash
gh issue list                                       # Find open work
gh issue create --title "..." --body "..."          # File a task
gh issue close <n> --comment "Completed in #<pr>"   # Complete work
```

For follow-up work discovered along the way, file a new issue and reference the parent issue number (for example "Follow-up to #12") in the body.

## Session Completion

**When ending a work session**, you MUST complete ALL steps below. Work is NOT complete until `git push` succeeds.

**MANDATORY WORKFLOW:**

1. **File issues for remaining work** - Create GitHub Issues for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **PUSH TO REMOTE** - This is MANDATORY:
   ```bash
   git pull --rebase
   git push
   git status  # MUST show "up to date with origin"
   ```
5. **Clean up** - Clear stashes, prune remote branches
6. **Verify** - All changes committed AND pushed
7. **Hand off** - Provide context for next session

**CRITICAL RULES:**
- Work is NOT complete until `git push` succeeds
- NEVER stop before pushing - that leaves work stranded locally
- NEVER say "ready to push when you are" - YOU must push
- If push fails, resolve and retry until it succeeds

## Build & Test

```bash
bash scripts/test-gestures.sh            # gesture, layout, shift and undo suite
bash scripts/test-dictation.sh           # dictation text suite
bash Tests/Release/test-app-group-check.sh   # TestFlight app group check
bash Tests/Tools/test-tools.sh           # developer tool smoke tests
# Set JUNIT_XML=reports/<suite>.xml to write the reports the Specify gate reads.

swiftlint lint --strict && ast-grep test --skip-snapshot-tests && ast-grep scan
shellcheck $(git ls-files '*.sh' ':!formal')
./formal/specify gate --base origin/main --no-cache   # after refreshing reports
```

The full lint set (ruff, ESLint, clang-tidy) is in `.github/workflows/specify.yml`.

Every gate run is recorded as a Git note under `refs/notes/specify-gate`
(`"gate": {"pushRecords": true}` pushes them). To fetch them in a clone, run once:
`git config --add remote.origin.fetch '+refs/notes/specify-gate*:refs/notes/remotes/origin/specify-gate*'`.
`./formal/specify gate-stats` reports pass rates and timings.

## Shipping to TestFlight

Run `scripts/upload-testflight.sh` on the Mac. Never archive with
`CODE_SIGNING_ALLOWED=NO`: the export still succeeds, but the signed app and
keyboard lose the `group.com.gm2211.tapeze` entitlement, so the keyboard can't
read any setting from the app (build 47 shipped like this). The script now
refuses to upload an IPA whose bundles lack that entitlement.

## Architecture Overview

_Add a brief overview of your project architecture_

## Conventions & Patterns

_Add your project-specific conventions here_

## Remote Control on the Mac

The Claude desktop app serves at most six folders for Remote Control, and
`~/projects/tapeze` is often not one of them. A Remote Control request that
names an unserved folder posts a card that fails with "Couldn't record your
choice", however often it is stopped and restarted. Instead, call
`list_devices`, pick any folder on the same Mac whose state is `served`, pass
its `environment_id` to `start_remote_control`, and tell the session to leave
that folder alone and work in `/Users/gmecocci/projects/tapeze` (in a git
worktree, so the user's checkout stays untouched).


<!-- specify:begin:formal-workflow -->
## Formal properties (Specify)

Use `./formal/specify capabilities` and `./formal/specify guide` for current commands and examples.
Run `./formal/specify discover` to inventory existing evidence and `./formal/specify status` to choose one gap.
For “assess this repo using specify”, complete adoption unless the user requests a read-only
review. The `assess` command itself stays read-only. Verify the latest official release archive
against SHA256SUMS, compare capabilities and use that release to preview `upgrade --dry-run`,
review and apply `upgrade`, or run `init` for a new project. Preserve customizations. Adopt
applicable features including CI, hooks and PR previews. Check the installed version and run
`doctor`, the full gate below and report any exclusions with reasons. To bring the project to the
current guidance in one step, run the release's `converge` and repeat until it exits 0. It applies
upgrades and configuration defaults and lists each remaining item with an id and a next command.
Use `converge --verify` to move the gate policy toward strict and `--tighten` once it runs clean.

Install verification tools during onboarding, not later. `init`, `upgrade` and `doctor` list each
required tool under `toolchain`. Run `bash formal/install-tools.sh` to install pinned,
checksum-verified tools into `.specify/tools`, which the CLI puts on PATH. Do not use a package
manager such as brew. If a local install is blocked, keep the requirement, the architecture policy
and the gate policy unchanged. Never make a check optional or add a waiver because a tool is
missing locally. Make sure CI installs the tools (`init --ci` or `upgrade --ci`), and report the
blocked command.

Every production language needs a linter that CI and a hook run. `./formal/specify assess` and
`./formal/specify discover` list each language whose linter is missing or never run, with a setup step.
Set it up and read the linter's output before finishing. Specify does not run linters or read their
output.

Beyond common rules, encode project properties as static checks where the property is structural,
such as "handlers never call the database directly", "only the clock module reads system time" or
"library code never panics". Prefer an AST-based rule over grep: the language's linter
configuration first (Clippy `disallowed-methods`, ESLint `no-restricted-syntax`, Ruff `banned-api`),
then a custom rule (Dylint, a go/analysis analyzer for golangci-lint, an ESLint plugin) or
ast-grep and Semgrep for any language. `./formal/specify assess` lists the mechanism per language under
Project rules. Name the requirement in the rule's message, add a fixture that must fail and one that
must pass, and run the rules with the linter in CI and a hook. Keep the requirement's tests and
formal links: Specify does not read lint results. Record the rule, or `none` with a reason when a
linter is not a good fit, as `staticRule` on each new or changed row of the change review. Generate import boundaries from `.ael` with
`./formal/specify boundaries` rather than writing them by hand. Leave behavior that depends on values or
state to tests and models.

Review architecture separately with `./formal/specify assess`. Model boundaries in `.ael/`, bind
production sources, declare forbidden dependencies and add a negative control in `.ael/control.json`.
Check AEL in CI. For unsupported languages record a reviewed waiver with a reason.

When asked to use, install or upgrade Specify, run `./formal/specify assess` and pursue one important
gap in specification coverage or verification within scope. Check undocumented invariants and
paths that bypass verified functions. Compare available authorized read-only logs, metrics, traces
and incidents against current specs. Run `./formal/specify assess --observations events.jsonl` on
sanitized caller events. With no spec, omit requirement IDs and propose candidates. For linked
events add `--rules rules.json` with reviewed rules. Report intended, inferred, observed and
verified behavior separately, including sample size, freshness, blind spots and what improved.
Cite the caller, observation filename and applicable requirement ID. Label hypotheses explicitly.
If telemetry is missing, propose a query or measurement.

Run `./formal/specify investigate --deep` to examine a suspected bug. Confirm intent, reproduce the
counterexample through a production caller and keep a passing control. Preview
`./formal/specify capture --input finding.json` before writing a proposal. Review changed paths with
`./formal/specify drift`.

After committing, run `./formal/specify pr-spec --base origin/main --format markdown` with the fetched
PR target. Include the marked preview in the PR description even without CI. After pushes, pass
`--body current.md` with the latest description and use the output to update it. Preserve other
text and review the result before publishing.

For an offline HTML walkthrough, run `./formal/specify investigate --walkthrough --deep`.
Trace one user action through requirements, callers and counterexamples. Cite sources, distinguish
declared checks from results and flag evidence gaps.

Use `./formal/specify guide --workflow design` to review contrasting examples, decisions and open questions.
Save Markdown drafts with `./formal/specify design --area <area> --change <name> --save`. Propose them
for review before accepting an agreed revision with its decision source.

Run `./formal/specify start "task description"` before editing. Reconcile each affected behavior with
`./formal/specify review --base origin/main` using the fetched target. Generate a draft with `--template`
and complete the review record (in the reviewRecords folder, else formal/review.json) with specific reasons and passing test selectors. Investigate new
symbols even in linked files. Treat unresolved rows as open work. Never edit intent to clear review.

Review inferred properties with the owner. Update OpenSpec requirements before changing behavior.
Use `./formal/specify impact --base origin/main` with the project's target branch to find affected
requirements. Link production callers with `Implementation:`, native harnesses with `Test-source:`,
imported contracts with `Dependency:` and tests with `Verify: test`. Attach checked `Evidence:`
for `conform`, `refine` or `mutate`. Include a matching OpenSpec delta in the same diff when
changing intent, selectors, bounds or bindings. A passing `Verify: test` covers a requirement
under strict. Mark a requirement `Invariant: yes` when it must also have a `Formal:` model. Add
`Formal: none (reason)` only to an invariant or a requirement with no test. Delete waivers that
`converge` lists as redundant. Never introduce a verification exemption to silence a finding.
For positive Quint properties include a negative case with `expect=fails`.
Distinguish observed results from hypothetical counterexamples. Run native tests to refresh reports.
Regenerate configured receipts with `./formal/specify receipt` after fresh runs.

Before pushing or finishing, run `./formal/specify gate --base <ref> --no-cache` locally with the
target branch or commit. Quick hooks skip test reports. Do not assume CI will run.
Review link changes before refreshing the lock.
Report proof scope, model checks, implementation tests and remaining gaps separately.
Use `./formal/specify doctor` to check installation drift.
<!-- specify:end:formal-workflow -->
