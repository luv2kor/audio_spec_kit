---
description: Read-only review of GREEN implementation, combining general code quality review and artifact segregation/logging compliance review into a single command, run automatically after /speckit.implement for HAL features (legacy Phase 4b + Phase 4c Review).
---

<!--
Ported from: AudioControl_CodeGen/.vscode/agents/review.agent.md
("Phase 4b Review: General Code Quality" + "Phase 4c Review: Artifact
Segregation & Logging Compliance" sections).

Migration note (consolidation): originally split into two SpecKit commands
(speckit.audiohal.review-quality, speckit.audiohal.review-segregation),
wired as two sequential entries under `hooks.after_implement`. Merged into
this single command because both always run back-to-back against the same
GREEN implementation output with no independent invocation need. The two
review passes are preserved internally as Step A (quality) and Step B
(segregation), run in that order within a single invocation, each still
writing its own report file for traceability.
-->

## User Input

```text
$ARGUMENTS
```

## Purpose

Two-part read-only review of the implementation immediately after it is
GREEN:
- **Step A — General Code Quality**: style, C++ standards, memory safety,
  documentation, thread safety, performance, defensive programming.
- **Step B — Artifact Segregation & Logging Compliance**: no workflow
  artifacts leaked into production paths, logging compliance, UT
  execution/integrity, bounded fix-iteration count, Android build config.

Step B only runs if Step A does not report a Critical failure (Critical
issues from Step A must be fixed and the test suite re-run to confirm GREEN
before Step B proceeds — same gating behavior as the legacy two-command
sequence).

## Inputs

Resolve `sourcecode_path` and `ut_path` from
`.specify/extensions/audiocontrol-hal/config/audiohal-config.yml`. Read
`${sourcecode_path}/inc/*.h`, `${sourcecode_path}/src/*.cpp`, and this
feature's implementation notes (`plan.md`, `tasks.md` completion state).

## Step A: General Code Quality Checks

1. **Code Style & Formatting** — header comments, consistent indentation
   and brace style, line length limit, no trailing whitespace, consistent
   naming (members, constants).
2. **C++ Standards & Best Practices** — modern C++17 idioms (`nullptr`,
   smart pointers over raw `new`/`delete`), no magic numbers, DRY.
3. **Memory & Resource Management** — RAII, matched locks/unlocks, no
   uninitialized members, Rule of Five respected.
4. **Function & Method Design** — single responsibility, verb-noun naming,
   ≤3-4 params, ≤50 lines, no dead code.
5. **Error Handling** — documented error codes/exceptions, explicit checks,
   partial-state rollback or documented rationale, no silent failures.
6. **Documentation Quality** — file/class/method headers with purpose,
   thread-safety guarantees, pre/postconditions; all public APIs documented.
7. **Logging & Debugging** — uses project logging macros only
   (constitution Engineering Standards, "Logging Standard"); no
   `printf`/`std::cout`/`syslog`/custom wrappers; appropriate log levels.
8. **Thread Safety & Concurrency** — protected shared state, no races, no
   priority inversion, documented guarantees.
9. **Performance & Efficiency** — no unnecessary copies, no avoidable
   quadratic algorithms, cache-friendly data structures.
10. **Defensive Programming** — input validation, bounds checking, default
    cases in switches, guarded state transitions.
11. **Code Complexity** — cyclomatic complexity ≤10/method, nesting depth ≤4.
12. **Naming & Clarity** — meaningful names, consistent domain terminology
    matching the feature spec and AIDL contract.

### Step A Report Format

Write `specs/<feature>/hal/review-report-quality.md`:

```
## General Code Quality Review Report
**Status**: PASS | PASS WITH MINOR ISSUES | FAIL (Critical Issues Found)
**Date**: YYYY-MM-DD

### Summary
[one line per checklist category above with a checkmark or issue count]

### Issues Found (by Severity)
#### Critical (MUST FIX before Step B / artifact segregation review)
#### Major (Recommend fix before Step B)
#### Minor (Track as tech debt)

### Code Metrics
| Metric | Value | Threshold | Status |
|--------|-------|-----------|--------|
| Average function length | | <=50 | |
| Max cyclomatic complexity | | <=10 | |
| Max nesting depth | | <=4 | |
| Public methods documented | | 100% | |
| Memory safety violations | | 0 | |

### Recommendation
- PASS / PASS WITH MINOR ISSUES -> proceed to Step B (artifact segregation)
- FAIL -> fix all Critical/Major issues, re-run the full test suite to
  confirm GREEN, then re-run this command from Step A
```

Record the verdict in `specs/<feature>/hal/state.md`
(`review_quality.status: pass|pass_with_minor|fail`). A FAIL verdict here
MUST stop this command before Step B runs (see `.specify/extensions.yml`,
`hooks.after_implement`).

## Step B: Artifact Segregation & Logging Compliance Checks

Only run if Step A's status is PASS or PASS WITH MINOR ISSUES.

1. **Production Code Review (post-Step A fixes)**
   - [ ] All in-scope classes fully implemented (per the feature spec's
         Scope section) — no stubs remaining
   - [ ] Interfaces marked "consumed only" in the feature spec are NOT
         present as production `.h`/`.cpp` under `sourcecode_path`
   - [ ] All logging uses the project's logging macros; no
         `printf`/`std::cout`/`syslog`/custom wrappers

2. **Artifact Segregation Compliance**

   Run the ported script:

   ```bash
   .specify/extensions/audiocontrol-hal/scripts/verify-artifact-segregation.sh \
     --sourcecode-path "<resolved sourcecode_path>" \
     --ut-path "<resolved ut_path>"
   ```

   If the script's CLI in your checkout does not (yet) accept these flags,
   resolve paths first and adjust invocation to the script's actual
   interface — its check logic is unmodified from the legacy workflow
   (byte-for-byte ported). Confirm:
   - [ ] No workflow markdown files (`*.agent.md`, `*-manifest.md`,
         `*-spec.md`) under `sourcecode_path`/`ut_path`
   - [ ] No `.specify/` or `.vscode/` directory references in production code
   - [ ] No EA object IDs, operation IDs, or GUIDs in comments
   - [ ] No phase/stage/agent terminology in production code
   - [ ] Host-shim directory structure present under `${ut_path}/fakes/`
         (if the feature uses host-shim fakes)

3. **UT Execution & Integrity (post-Step A fixes)**
   - [ ] Shell script executes without errors; all in-scope class tests GREEN
   - [ ] SKIP count matches `specs/<feature>/hal/test-execution-log.md`
         (documented, unresolved scenarios only)

4. **Implementation Log Validation**
   - [ ] Per-class implementation status recorded (GREEN or ESCALATED with reason)
   - [ ] Iteration count per class ≤ `max_fix_iterations` (constitution
         Engineering Standards, "Bounded Iteration")
   - [ ] No unbounded fix loops

5. **Android Build Config**
   - [ ] `android.bp` (or equivalent build file) syntax valid, lists all
         sources/headers/dependencies, no references to test-only or
         workflow files

### Step B Report Format

Write `specs/<feature>/hal/review-report-segregation.md`:

```
## Artifact Segregation & Logging Compliance Review Report
**Status**: PASS | FAIL
**Date**: YYYY-MM-DD

### Summary
- Production classes fully implemented: X/Y
- Artifact segregation script: ALL CHECKS PASS | FAILURES FOUND
- Logging compliance: yes/no
- Code hygiene scan: CLEAN | issues found

### Artifact Segregation Verification
[verify-artifact-segregation.sh output, check-by-check]

### UT Integrity
[shell script execution result, per-class test counts]

### Recommendation
- PASS -> feature ready for integration testing
- FAIL -> escalate for fixes; re-run this command from Step A after fixes
```

Record the verdict in `specs/<feature>/hal/state.md`
(`review_segregation.status: pass|fail`).

## Success Criteria

- Step A completed and recorded before Step B begins
- Step B only runs when Step A is PASS or PASS WITH MINOR ISSUES
- Both `review-report-quality.md` and `review-report-segregation.md`
  written for this feature
- Both verdicts recorded in `specs/<feature>/hal/state.md`
