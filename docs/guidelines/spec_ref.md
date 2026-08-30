# AudioControl Implementation Scope

## Overview

This document defines the scope of classes and interfaces to be implemented in Phase 3 and tested in the TDD workflow. All entries below are extracted from the approved EA design model (`ea-extracted-design.json`).

**Target AIDL Interface Version: 3 (mandatory).** All generation, implementation, and build
configuration steps in this workflow MUST target `android.hardware.automotive.audiocontrol`
interface version 3 specifically — never the "latest" available frozen version. See the
"AIDL Interface Version Requirement" section below for full rationale and enforcement rules.

## In-Scope Classes and Interfaces

### C++ Implementation Classes

| Name | Type | Priority | Notes |
|------|------|----------|-------|
| `AudioControl` | Class | HIGH | Main implementation; orchestrates focus listeners, gain callbacks, ducking/muting logic |
| `AudioModuleHalClient` | Class | HIGH | HAL bridge; abstracts AIDL communication; manages service connection |
| `AudioGainCallbackHandler` | Class | MEDIUM | Manages gain change callbacks; notifies listeners of device gain changes |

### Infrastructure and Configuration Files

| Name | Type | Purpose |
|------|------|---------|
| `main.cpp` | Service Entry Point | Starts the AudioControl HAL service daemon; instantiates service, registers with hwservice/servicemanager, keeps service alive |
| `audiocontrol-bosch.rc` | Init Boot Script | Declares service to Android init system; specifies executable path, user/group, class (hal), enables auto-start at boot |
| `audiocontrol-bosch.xml` | VINTF Manifest | Declares HAL interface to service discovery framework; registers `android.hardware.automotive.audiocontrol.IAudioControl/default` pinned to **interface version 3** (`<version>3</version>`), enables version compatibility checking |
| `sepolicy/*` | SELinux Policy | Defines mandatory access control permissions for service binding, device access, inter-service communication, property read/write |

## Scope Boundaries

- **In scope:** The 3 C++ implementation classes + 4 infrastructure/configuration files (Main.cpp, audiocontrol-bosch.rc, audiocontrol-bosch.xml, sepolicy)
- **Out of scope (Phase 3/4):** 
  - `IAudioControl` (AIDL interface - consumed, not implemented)
  - `IAudioGainCallback` (AIDL interface - consumed, not implemented)
  - `IFocusListener` (callback interface - scope for future phase)
  - `IModuleChangeCallback` (v2.1+ feature - scope for future phase)
  - Data structures (AudioGainConfigInfo, DuckingInfo, MutingInfo, etc.) - consumed but not implemented in C++
  - `main()` entry point (stub only)
  - `Module` HAL service stub (external dependency, not implemented)

## Key Target Operations

### AudioControl Interface Methods (All Target)

All 11 methods of the AudioControl interface are implementation targets:

1. **AudioControl::registerFocusListener()**
   - Callback registration for audio focus requests

2. **AudioControl::registerGainCallback()**
   - Callback registration for gain change notifications

3. **AudioControl::setAudioDeviceGainsChanged()**
   - Bidirectional gain synchronization

4. **AudioControl::setBalanceTowardRight()**
   - Speaker balance control

5. **AudioControl::setFadeTowardFront()**
   - Speaker fade control

6. **AudioControl::onAudioFocusChangeWithMetaData()**
   - Audio focus state updates with metadata

7. **AudioControl::onDevicesToMuteChange()**
   - Muting logic orchestration

8. **AudioControl::onDevicesToDuckChange()**
   - Ducking logic orchestration (5-phase ducking per EA design; data flow: DuckingInfo[] → deviceStateMap → FocusInfo extraction → VendorParameter serialization → HAL invocation)

9. **AudioControl::setModuleChangeCallback()**
   - Module change callback registration

10. **AudioControl::clearModuleChangeCallback()**
    - Module change callback cleanup

11. **AudioControl::onAudioFocusChange()** [DEPRECATED]
    - Legacy audio focus handling

### Supporting Implementation Classes

- **AudioModuleHalClient::setAudioModuleParameter()** — HAL bridge communication layer
- **AudioGainCallbackHandler** — Gain callback management and notifications

### Infrastructure Files (Deployment and Boot)

All of the following infrastructure files are required for complete HAL service deployment:

- **main.cpp** — Service entry point; instantiates AudioControl, registers with hwservice/servicemanager
- **audiocontrol-bosch.rc** — Init script; orchestrates service startup at boot, specifies user/group/class
- **audiocontrol-bosch.xml** — VINTF manifest; enables service discovery and version compatibility checking; MUST declare `<version>3</version>` per the AIDL Interface Version Requirement below
- **sepolicy/** — SELinux policy files; grants mandatory access control permissions

## Traceability Links

### C++ Implementation Classes (EA-traced)

All in-scope implementation classes below are tied to EA JSON design model via Object_ID and GUID:

- `AudioControl`: Object_ID: 16, GUID: {90F81C64-97FE-38A9-8E0D-4BDEDD72070A}
- `AudioModuleHalClient`: Object_ID: 17, GUID: {TBD}
- `AudioGainCallbackHandler`: Object_ID: 18, GUID: {TBD}

### Infrastructure Files (Workflow-generated)

These files are generated as part of the HAL service deployment workflow; they do not have EA object IDs:

- `main.cpp` — Service executable entry point
- `audiocontrol-bosch.rc` — Init boot script (Android init system)
- `audiocontrol-bosch.xml` — VINTF manifest (service discovery)
- `sepolicy/*` — SELinux access control policy

### Out-of-scope interfaces (consumed but not implemented)
- `IAudioControl`: Object_ID: 13 (AIDL Interface)
- `IAudioGainCallback`: Object_ID: 15 (AIDL Interface)

## Device Address Format Requirement

The following fields hold audio device *addresses*, not device-category names, and their values come from this project's real bus-address vocabulary (`audio_policy_configuration.xml`-defined addresses), not generic placeholders:

- `DuckingInfo.deviceAddressesToDuck`
- `DuckingInfo.deviceAddressesToUnduck`
- `MutingInfo.deviceAddressesToMute`
- `MutingInfo.deviceAddressesToUnmute`
- `AudioGainConfigInfo.device`

**Rule:** All values for these fields — in the feature's `plan.md`/`tasks.md`/`data-model.md` and any generated test code — MUST use the real `BUS<NN>_<USAGE>` naming convention (e.g. `BUS00_MEDIA`, `BUS01_SYS_NOTIFICATION`, `BUS02_NAV_GUIDANCE`), never generic device-category placeholders such as `"speaker"`, `"microphone"`, or `"aux"`.

- `BUS00_MEDIA` is confirmed for ducking scenarios by the EA design model (documented there as `bus_media_out`) and by Bosch vendor source (`AudioControlClientUtest.cpp`).
- Other `BUS<NN>_<USAGE>` values confirmed to exist in the Bosch vendor tree (e.g. `BUS01_CALL`, `BUS01_SYS_NOTIFICATION`, `BUS02_NAV_GUIDANCE`, `BUS03_PHONE`, `BUS05_ALERTS`, `BUS06_MISC`) may be used for additional test scenarios needing distinct addresses, but their applicability to a specific scenario is inferred, not EA-confirmed — it must be flagged explicitly (e.g. in a "Device Address Convention" note) rather than presented as verified EA data.
- If no BUS-format value is available or confirmed for a needed scenario, list it under Open Questions instead of inventing one.

This rule applies when generating `plan.md`/`tasks.md`/`data-model.md` content and when generating test source from them (`speckit.audiohal.ut-writer`).

## Production Code Hygiene Requirement

**Rule:** Production code (C++, configuration files, SELinux policy) MUST NOT contain any agentic workflow metadata or EA design model artifacts.

### Prohibited Content in Production Code

The following MUST NOT appear in generated production source files (`.cpp`, `.h`, `.rc`, `.xml`, `sepolicy/*`):

| Prohibited Pattern | Examples |
|--------------------|----------|
| Workflow markdown file references | any `*.md` artifact name (spec, plan, tasks, test-file-manifest, etc.) |
| Phase/stage identifiers | `Phase 1`, `Phase 2`, `Phase 3`, `Phase 4` |
| EA model references | `Object_ID`, `GUID`, `ea-extracted-design.json`, `EA design` |
| Workflow terminology | agent/command names, `agentic workflow` |
| Traceability comments | `// From EA model`, `// Per spec.md`, `// Phase 3 implementation` |

### Allowed Content

- Standard code comments explaining *what* the code does (not *where* it came from)
- AOSP-style copyright headers and license notices
- Technical documentation comments (Doxygen-style for APIs)
- TODO/FIXME comments referencing bug tracker IDs (not workflow phases)

### Rationale

Production code must be self-contained, vendor-ready, and free of internal tooling artifacts. Workflow metadata belongs exclusively in `specs/<feature>/hal/` files, not in deliverable source.

### Enforcement

This rule applies to:
- `/speckit.implement` (when generating C++ source from `plan.md`/`tasks.md`)
- `speckit.audiohal.ut-writer` (when generating test source from `plan.md`/`tasks.md`)
- Any code review or validation step (`speckit.audiohal.review-*`)

## Logging Requirement

**Rule:** All logging in generated C++ production code MUST use the project's `utils/Log.h` logging macros. No other logging mechanism (e.g. `printf`, `std::cout`, `syslog`, raw Android `ALOG` from a different header, custom log wrappers) is permitted.

### Required Macros

| Macro | Purpose |
|-------|---------|
| `ALOGE` | Error conditions (failures, invalid state, unrecoverable errors) |
| `ALOGW` | Warnings (recoverable issues, unexpected but non-fatal conditions) |
| `ALOGI` | Informational messages (lifecycle events, state transitions, notable operations) |
| `ALOGV` | Verbose/debug tracing (detailed flow tracing, parameter dumps) |

### Usage

- Include `utils/Log.h` in every implementation file (`.cpp`) that logs.
- Choose the macro matching the severity of the event being logged; do not default everything to `ALOGI` or `ALOGE`.
- Log messages must not include workflow metadata or EA artifacts (see Production Code Hygiene Requirement above).

### Enforcement

This rule applies to:
- `/speckit.implement` (when generating C++ source from `plan.md`/`tasks.md`)
- Any code review or validation step (`speckit.audiohal.review-*`)

## AIDL Interface Version Requirement

**Rule:** This workflow MUST target `android.hardware.automotive.audiocontrol` **interface version 3**
for all Phase 3/4 generation and build configuration — never an unpinned "latest" reference and
never any other numbered version (1, 2, 4, 5, ...).

### Why Version 3

- Version 3's `IAudioControl` interface declares **exactly the 11 methods** already listed in this
  document's "Key Target Operations" section — no more, no fewer.
- Later frozen versions (4, 5) add extra methods not in this document's scope
  (`getAudioDeviceConfiguration()`, `getOutputMirroringDevices()`, `getCarAudioZones()`). Pinning to
  version 3 keeps the implementation surface exactly aligned with the 11-method scope defined here,
  with no additional interface methods to stub, implement, or explain as out-of-scope.
- Pinning to a specific numbered version (rather than a "latest" build-system alias) makes the
  implementation's interface contract explicit, reproducible, and immune to silently picking up a
  newer interface version if the AOSP source tree is updated later.

### What Must Reference Version 3

| Artifact | Requirement |
|----------|-------------|
| `audiocontrol-bosch.xml` (VINTF manifest) | `<version>3</version>` for the `android.hardware.automotive.audiocontrol` `IAudioControl/default` entry |
| `android.bp` (Soong build config) | Depend on the version-3-specific generated library (e.g. `android.hardware.automotive.audiocontrol-V3-ndk`), not a `latest_android_hardware_automotive_audiocontrol_*` alias/default |
| `AudioControl` class (`inc/`, `src/`) | Implement only the methods declared by version 3's `IAudioControl` (the 11 methods in "Key Target Operations"); do not declare/override methods that only exist in later versions |
| `plan.md` / `tasks.md` / generated tests | Derived only from version 3's method signatures; any AIDL Precedence Applied note (see below) must cite version 3, not "latest" |

### Interaction with the Design/Requirements Conflict Precedence Rule

The precedence rule below (AIDL over EA on structural conflicts) still applies, but "the AIDL
interface" always means **version 3** specifically for this project — not whatever the latest
frozen snapshot happens to be at generation time.

### Full AIDL Dependency Set (Version 3)

`IAudioControl.aidl` does not stand alone — its 11 methods reference 8 other types owned by the
same `android.hardware.automotive.audiocontrol` package. **Every one of these dependency files must
be sourced from the same version-3 snapshot directory as `IAudioControl.aidl` itself** — never mixed
in from a different version or from an unfrozen `current/` copy, even if only one file appears to
have changed between versions. The complete version-3 dependency set is:

- `IAudioControl.aidl` (top-level interface)
- `AudioFocusChange.aidl`, `AudioGainConfigInfo.aidl`, `DuckingInfo.aidl`, `MutingInfo.aidl`, `Reasons.aidl` (parcelables/enums used by its methods)
- `IAudioGainCallback.aidl`, `IFocusListener.aidl`, `IModuleChangeCallback.aidl` (callback interfaces used by its methods)

A local read-only mirror of all 9 of these files (complete dependency set) may be kept for
introspection and must stay byte-consistent with the version-3 source at `aidl_interface_path`
(resolved from `audiohal-config.yml`); if the AOSP tree's version-3 snapshot ever changes, refresh
any local copies from there rather than editing them independently. `aidl_interface_path` and its
sibling files in the same version-3 snapshot directory remain the authoritative source-of-truth.
Types owned by *other* AIDL packages (e.g. `android.hardware.audio.common.PlaybackTrackMetadata`,
`android.media.audio.common.AudioPort`) are outside this interface's own version-3 dependency set
and are not mirrored locally.

### Enforcement

This rule applies to:
- `/speckit.plan` (must resolve method signatures against version 3's `IAudioControl.aidl` and its full dependency set above, not a "latest"-resolved copy)
- `/speckit.implement` (skeleton and production code must declare/implement only version 3's methods; `android.bp` must pin the version-3 library)
- `speckit.audiohal.ut-writer` (generated tests must not target methods absent from version 3)
- `speckit.audiohal.review-*` commands (flag any reference to "latest", to version 1/2/4/5, or any dependency `.aidl` file sourced from a different version than `IAudioControl.aidl`, as a violation of this rule)

## Design/Requirements Conflict Precedence Rule

**Rule:** When `ea-extracted-design.json` (EA design model) and `IAudioControl.aidl` (interface requirements) disagree on a **structural/contractual** point — method signature, parameter name/type/direction, return type, presence/absence of a method, exceptions/status codes — the **AIDL interface definition takes precedence**. AIDL is the compiled, binding contract that ships with the HAL; the EA model is a design-time artifact that can drift out of sync with it.

### What AIDL Precedence Covers (structural/contractual)

- Method existence and naming
- Parameter count, name, type, and direction (`in`/`out`/`inout`)
- Return type / status type
- Declared exceptions or `ScopedAStatus` error contract
- Constants and enum values defined in AIDL

When EA and AIDL disagree on any of the above, `plan.md` and `tasks.md` MUST be generated using the **AIDL-defined signature**, not the EA one. `/speckit.plan` documents the discrepancy (both values, source of each) in an "AIDL Precedence Applied" note — this is a visibility record, not an open question requiring a stop-and-ask, since the resolution is already determined by this rule.

### What Is NOT Covered by This Precedence (still requires escalation)

AIDL does not define behavior, so this rule does **not** resolve:
- Missing or ambiguous preconditions/postconditions
- Pseudocode-only boundary/range constraints (EA `Behaviour` field) that can't be mapped to a structured value
- Internal state machine or concurrency behavior
- Any gap where EA provides no behavioral detail at all and AIDL only defines the signature

These remain **Open Questions** requiring human clarification per the existing Cross-Check process — AIDL precedence only resolves *structural* conflicts, never fills in missing *behavioral* detail.

### Enforcement

This rule applies to:
- `/speckit.plan` (when resolving method signatures and generating `plan.md`/`tasks.md`)
- `speckit.audiohal.ut-writer` (when resolving a scenario's method signature against AIDL vs. EA)
- `speckit.audiohal.review-*` commands (verify AIDL-precedence discrepancies are documented, not silently dropped or resolved in EA's favor)

## Approval Gate

**Status:** Ready for `/speckit.plan`  
**Scope Approved By:** [Awaiting Human Review]  
**Date Approved:** [To be filled]  
**Comments:** [Optional]

---

**Next Step:** `/speckit.plan` processes this scope definition against `ea-extracted-design.json` and `IAudioControl.aidl` to generate the feature's `plan.md`, `tasks.md`, and `data-model.md`.

**Note:** `plan.md`, `tasks.md`, and `data-model.md` are generated artifacts, not hand-authored specs. They should not be edited directly outside the workflow — if a defect is found in them (e.g. a fixture value that doesn't match an AIDL-documented format), fix the root cause in this scope definition and/or the relevant command's guardrails, then regenerate, so the fix is durable across future regenerations rather than a one-off patch.
