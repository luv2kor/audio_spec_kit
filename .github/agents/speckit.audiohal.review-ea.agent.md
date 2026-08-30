---
description: Read-only review of Enterprise Architect extraction completeness for this HAL feature (legacy Phase 1 Review).
---

<!--
Ported from: AudioControl_CodeGen/.vscode/agents/review.agent.md
("Phase 1 Review: EA Data Completeness" section).
Read-only: this command never edits the JSON or any spec/plan/tasks file.
-->

## User Input

```text
$ARGUMENTS
```

## Purpose

Validate the completeness and integrity of
`specs/<feature>/hal/ea-extracted-design.json` before the feature proceeds
to `/speckit.plan`. This command is read-only.

## Checks

1. **JSON Structure Validation**
   - [ ] File exists and is valid JSON
   - [ ] Required top-level keys present (extraction metadata, objects/classes,
         interfaces, operations)

2. **Extraction Completeness**
   - [ ] Every object declared in-scope (per the feature's configured
         `ea_scope_path`) is present, with object ID/GUID recorded
   - [ ] Every operation has parameter names, types, and return type recorded
         (no NULL/missing/truncated fields)
   - [ ] Every attribute is recorded

3. **EA Metadata Integrity**
   - [ ] All objects have non-empty GUIDs
   - [ ] All operations have an operation ID
   - [ ] Relationships (inheritance, dependency) captured where defined

4. **Cross-Reference Validation**
   - [ ] All referenced data types are defined in the JSON or explicitly
         marked external
   - [ ] No dangling references (e.g. a method referencing an undefined
         parameter type)

5. **Pseudocode / Behavior Extraction**
   - [ ] Query the source `.qea` directly and confirm every operation with
         non-empty `Behaviour`/`Code` in the database also has that content
         present in the JSON (`operations[].behaviour` / `operations[].code`)
   - [ ] The count of operations with non-empty pseudocode in the database
         and in the JSON MUST match
   - [ ] FAIL if any operation has pseudocode in the model missing from the JSON

## Report Format

Write `specs/<feature>/hal/review-report-ea.md`:

```
## EA Extraction Review Report
**Status**: PASS | PASS WITH GAPS | FAIL
**Date**: YYYY-MM-DD

### Summary
- Objects extracted: X/Y expected
- Methods with full signatures: X/Y
- Pseudocode operations: X in .qea, Y in JSON (must match)

### Detailed Findings
[list any failed checks with a JSON path/line reference]

### Blockers
[if FAIL: what must be fixed before re-running speckit.audiohal.ea-ingest]

### Recommendation
- PASS -> proceed to /speckit.plan with human approval
- FAIL -> escalate to speckit.audiohal.ea-ingest for re-extraction
```

Record the verdict in `specs/<feature>/hal/state.md` (`ea_ingest.review:
pass|fail|gaps`).
