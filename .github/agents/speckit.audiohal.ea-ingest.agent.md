---
description: Extract AudioControl design data from the configured Enterprise Architect (.qea) model into reviewable JSON, then run the Phase 1 completeness review before requesting human approval.
handoffs:
  - label: Review EA Extraction
    agent: speckit.audiohal.review-ea
    prompt: Review the EA extraction output
    send: true
  - label: Build Technical Plan
    agent: speckit.plan
    prompt: Create a plan for this HAL feature using the approved EA extraction
    send: true
---

<!--
Ported from: AudioControl_CodeGen/.vscode/agents/design-ingestion.agent.md
Migration notes:
- `.vscode/specs/ea-extracted-design.json` -> `specs/<feature>/hal/ea-extracted-design.json`
- Hardcoded workspace path in the original "Execution" section removed;
  paths are resolved from .specify/extensions/audiocontrol-hal/config/audiohal-config.yml
- Step 4 ("Invoke the Review Agent") now runs speckit.audiohal.review-ea's
  own check logic inline as Step 4 below, since there is no core hook point
  for "after a custom command" (see .specify/extensions.yml comments).
-->

## User Input

```text
$ARGUMENTS
```

## Purpose

Extract AudioControl design data directly from an Enterprise Architect `.qea`
file into reviewable JSON for test-first development of this HAL feature.
This command does not use MCP; it reads the `.qea` SQLite file directly.

## Inputs

Read configured values from
`.specify/extensions/audiocontrol-hal/config/audiohal-config.yml` (copy from
`audiohal-config.template.yml` if it does not yet exist), falling back to
defaults below if a key is absent:

```text
qea_model_path (default: .specify/extensions/audiocontrol-hal/artifacts/ea-models/AudioControl_Design.qea)
ea_scope_path (default: Subsystem Audio.BuildingSet.Subsystems.Software.Audio.Management and Control.AudioHAL.Components.AudioControl)
```

Output path: `specs/<feature>/hal/ea-extracted-design.json` (create the
`hal/` subdirectory under the current feature's spec directory,
`SPECIFY_FEATURE_DIRECTORY`, if it does not exist).

Scope rule: extract only objects, diagrams, interfaces, operations, data
types, connectors, and relationships under the configured scope subtree.
Exclude sibling subsystems and unrelated packages.

## Process

### Step 1: Run the extraction script

Execute:

```bash
python3 .specify/extensions/audiocontrol-hal/scripts/extract_ea_design.py \
  --qea-path "<resolved qea_model_path>" \
  --scope "<resolved ea_scope_path>" \
  --output "specs/<feature>/hal/ea-extracted-design.json"
```

If the script does not (yet) accept these flags in your checkout, resolve
paths first and edit the script's default constants, or adapt invocation to
the script's actual CLI — the script's extraction/validation logic is
unmodified from the legacy workflow (byte-for-byte ported).

The script:
1. Opens the `.qea` SQLite database directly (no MCP required)
2. Extracts objects/operations/attributes/relationships/diagrams in scope
3. Retains full traceability (object IDs, GUIDs, operation IDs) for
   engineering review — this is expected in this workflow-internal document
4. Writes the output JSON and reports extraction statistics

### Step 2: Verify script output

- [ ] Output file exists at `specs/<feature>/hal/ea-extracted-design.json`
- [ ] File is valid JSON
- [ ] Each object includes metadata, operations (with parameters/return
      types and `behaviour`/`code` pseudocode fields when populated),
      attributes, relationships, and diagram membership
- [ ] No MCP tools were used (direct SQLite only)

### Step 3: Summarize for review

Report the output path and summarize: number of objects extracted, total
operations, total attributes, diagrams included, and any warnings from the
JSON `warnings` array.

### Step 4: Run the Phase 1 completeness review (speckit.audiohal.review-ea logic)

Perform the same checks as `speckit.audiohal.review-ea` against the output
from Step 1-3 (see that command's Outline for the full check list: JSON
structure validation, extraction completeness for every in-scope
object/method, EA metadata integrity, cross-reference validation, and
pseudocode/behavior extraction completeness).

Write the review report to `specs/<feature>/hal/review-report-ea.md` with a
PASS / PASS WITH GAPS / FAIL verdict, exactly as `speckit.audiohal.review-ea`
would.

### Step 5: Pause for human approval

Do not proceed to `/speckit.plan` (or any downstream HAL command) until:
- The Step 4 review recorded PASS (or human-accepted PASS WITH GAPS), and
- The human explicitly approves the extracted JSON.

Record the approval decision in `specs/<feature>/hal/state.md`
(`ea_ingest.review: pass`, `ea_ingest.approved_by: <human>`,
`ea_ingest.approved_at: <date>`), creating the file if it does not exist.

## Success Criteria

- Complete: JSON contains all in-scope objects with full operation/attribute detail
- Accurate: values extracted directly from the `.qea` database, no invention
- Traceable: EA object IDs and GUIDs retained for review and test mapping
- Approved: downstream work starts only after review PASS and human approval
