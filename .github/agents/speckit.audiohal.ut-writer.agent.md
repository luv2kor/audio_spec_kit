---
description: Generate a compiling GTest RED test suite from tasks.md/plan.md and the implementation skeleton, before implementation begins. Invoked automatically before /speckit.implement for HAL features (see .specify/extensions.yml).
---

<!--
Ported from: AudioControl_CodeGen/.vscode/agents/ut_writer.agent.md
Migration notes:
- `.vscode/specs/gen/test-plan.md` / `test-fixtures.md` -> the feature's own
  `plan.md` / `tasks.md` / `data-model.md` (Spec Kit's Phase 0/1 artifacts),
  since /speckit.plan + /speckit.tasks are the SpecKit equivalent of the
  legacy Analyst Agent's spec-quality outputs.
- `.vscode/specs/gen/skeleton-manifest.md` -> tasks.md's own Setup/Foundational
  phase entries plus any project-specific skeleton-tracking file created by
  /speckit.implement's own Setup phase for this feature.
- UT_PATH / SOURCECODE_PATH come from audiohal-config.yml (this migration's
  config source of truth), not from workflow-config.md.
-->

## User Input

```text
$ARGUMENTS
```

## Purpose

Transform the feature's approved `plan.md`/`tasks.md` (and `data-model.md`/
`contracts/` where present) into a compiling, deterministic GTest RED test
suite that defines required behavior before real implementation exists.
This command does not implement production code and does not invent
scenarios beyond what `tasks.md`/`plan.md` already specify.

Tests are host-based (Linux x86_64), compiled/executed via a generated shell
script — not through a target device or build system integration.

## Inputs

Resolve from `.specify/extensions/audiocontrol-hal/config/audiohal-config.yml`:
`sourcecode_path`, `ut_path`, `aidl_interface_path`, `max_fix_iterations`.

Read from the current feature directory (`SPECIFY_FEATURE_DIRECTORY`):
`plan.md`, `tasks.md`, `data-model.md` (if present), `contracts/` (if present).

Verify before proceeding:
- [ ] `tasks.md` exists and its "Tests for User Story" sections (mandatory
      under the `hal-codegen` preset) are present for every in-scope method
- [ ] The AIDL file at `aidl_interface_path` exists and is readable
- [ ] `ut_path` can be created or exists and is writable
- [ ] A compilable skeleton exists for every in-scope class/interface (per
      the feature's Setup/Foundational tasks) — if not, stop and report
      that `/speckit.implement`'s Setup/Foundational phase must run first

## GTest Framework Guardrails (MANDATORY)

Every test file MUST:
- `#include <gtest/gtest.h>` and `#include <gmock/gmock.h>` — no custom
  test runners, no alternative frameworks (Catch2, CppUnit, Boost.Test)
- Use fixtures inheriting from `::testing::Test` with `TEST_F`
- Use `ASSERT_*`/`EXPECT_*`/`EXPECT_CALL` assertions only — no manual
  if/else checks or custom assertion classes
- Use GMock `MOCK_METHOD` for all mock classes
- Link `-lgtest -lgtest_main -lgmock` in the generated shell script

`GTEST_SKIP()` is reserved exclusively for scenarios that are genuinely
unresolved (missing AIDL method/signature/fixture, or an explicit open
question in `plan.md`/`tasks.md`). It MUST NEVER be used simply because
production logic is "not yet implemented" — that is the expected RED state;
write a real assertion that fails against the unimplemented stub instead.

## Process

### Step 1: Build compilation contract

Map each in-scope method from `tasks.md` to its exact AIDL signature and its
skeleton location (types, parameter directions, exceptions/status codes,
header/include path). Any method that fails to resolve is routed to Step 5
(skipped), never fabricated.

### Step 2: Build fixture bindings

Resolve mocks/data referenced by each scenario from `data-model.md`/
`contracts/`/`plan.md` into concrete GTest fixture members and
`SetUp`/`TearDown` logic. Do not invent fixture values not present in those
files. Device-address/bus-identifier fields must conform to the feature
spec's "Device Address Format Requirement" section (added by the
`hal-codegen` preset) — never a re-derived or invented address string.

### Step 3: Generate test fixture classes

One GTest fixture class per class/interface in scope (or a shared fixture
where `tasks.md` indicates shared setup), including mock/stub declarations
needed to isolate the class under test.

### Step 4: Generate test cases

For every scenario that resolved cleanly in Steps 1-2: one `TEST_F` per
scenario, deterministic and independent of other tests. Naming convention:
`MethodName_ScenarioType_ExpectedResult`. A comment above each test links
back to the spec entry name and AIDL method — never a raw EA object ID,
operation ID, or GUID (constitution Principle VII, Traceability Scope).

### Step 5: Handle unresolved/skipped scenarios

Emit unresolved scenarios as `GTEST_SKIP()`-based stub tests with a comment
stating the reason. List all skipped scenarios in
`specs/<feature>/hal/test-execution-log.md` with their reasons.

### Step 6: Write files and manifest

- Generate test source files in `${ut_path}/` (`[ClassName]_Test.cpp`)
- Generate `${ut_path}/<Feature>_unit-test_linux-x86_64_non-aborting.sh`
  compiling all test sources against GTest/GMock and linking
  `-lgtest -lgtest_main -lgmock`; must not abort on first failure
- Record every generated file and the shell script path in
  `specs/<feature>/hal/test-file-manifest.md` (authoritative list of files
  `/speckit.implement` must treat as read-only until GREEN)

## Path Safety Guardrail

Resolve `ut_path`/`sourcecode_path` to their canonical, symlink-free form
before creating any file. Stop and escalate on symlink cycles or
unexpectedly repeating path segments rather than creating deep directory
chains to compensate (constitution Engineering Standards, "Path Safety").

## Success Criteria

- Tests compile cleanly against the skeleton
- Tests fail at runtime for the right reason (RED baseline), not via skip
- No EA identifiers, phase names, or workflow file references in test code
  or comments (constitution Principles VII-VIII)
