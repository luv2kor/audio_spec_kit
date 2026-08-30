# Feature Specification: AudioControl HAL Implementation

**Feature Branch**: `[001-audiocontrol-hal]`

**Created**: 2026-08-13

**Status**: Draft

**Input**: User description: "Implement the Android Automotive AudioControl HAL service (AudioControl, AudioModuleHalClient, AudioGainCallbackHandler) against android.hardware.automotive.audiocontrol IAudioControl interface version 5, driven by the approved Enterprise Architect design model. See docs/guidelines/spec_ref.md for the full scope reference."

## Clarifications

### Session 2026-08-13

- Q: Should `setBalanceTowardRight()` enforce the same `[-1.0, 1.0]` range validation that `setFadeTowardFront()` has? → A: Yes — apply the same `[-1.0, 1.0]` range check to balance (treat the EA pseudocode's omission of this check as a gap, not an intentional difference); out-of-range values MUST be rejected with `ILLEGAL_ARGUMENT`, matching `setFadeTowardFront()`.

### Session 2026-08-14

- Q: Should we use AIDL `android.hardware.automotive.audiocontrol` interface version 5 instead of version 3? → A: Yes — v5 is confirmed available and fully backward compatible with v3; proceed with version 5 (new methods and enhanced functionality in v5 provide better support for focus metadata, gain synchronization, and module-change callbacks without requiring breaking changes to the core implementation strategy).
- Q: Should SELinux policy files follow a standardized naming convention (np_hal_audiocontrol)? → A: Yes — rename `audiocontrol_bosch.te` → `np_hal_audiocontrol.te` (includes hwservice domain rules), `audiocontrol_bosch.fc` → `file_contexts` (standard name), and merge `audiocontrol_bosch_hwservice.te` into the main `.te` file. Update type names to `np_hal_audiocontrol` for consistency with the HAL naming convention.
- Q: Should `onDevicesToDuckChange()` and `onDevicesToMuteChange()` have interface-level sequence diagrams in the plan, not just activity diagrams? → A: Yes — add two separate sequence diagrams (Diagram 4a for ducking, Diagram 4b for muting) showing Framework → AudioControl → AudioModuleHalClient → Vendor interactions, validation, state updates, and error handling. Maintains consistency with the sequence diagrams for focus, gain, and balance/fade flows.
- Q: Should business logic for `onDevicesToDuckChange()` be kept in a private handler function? → A: Yes — implement as thin public wrapper that delegates to private `_handleDuckingStateChange()` containing all validation, state updates, serialization, vendor forwarding, error handling, and logging. **All business logic and error handling remain encapsulated in the private method; public wrapper simply calls it.** Improves testability and maintainability; pattern established for potential expansion to muting/focus/gain in future.
- Q: Should all orchestration logic (validation, state updates, serialization, vendor forwarding, error handling, logging) be kept in the private `_handleDuckingStateChange()` method? → A: Yes — complete encapsulation in private method. Public `onDevicesToDuckChange()` is a thin wrapper that only delegates to `_handleDuckingStateChange()`. No error propagation to caller; all error handling and logging occurs within the private method (graceful degradation on vendor unavailability).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Audio Focus Registration & Notification (Priority: P1)

As the Android audio framework, I need to register a focus listener with the HAL and receive focus-change notifications (including metadata) so that audio focus arbitration between apps is correctly reflected at the hardware/vendor layer.

**Why this priority**: Audio focus is the foundational interaction between the framework and the HAL; without it, no other audio behavior (ducking, muting, gain) can be correctly triggered.

**Independent Test**: Can be fully tested by registering a focus listener against the `AudioControl` class in isolation (with a mocked `AudioModuleHalClient`) and asserting the listener receives the expected callback for a given focus-change scenario, delivering value even before ducking/muting/gain logic exists.

**Acceptance Scenarios**:

1. **Given** a connected HAL client, **When** `registerFocusListener()` is called, **Then** the listener is stored and later invoked on a focus-change event.
2. **Given** a registered focus listener, **When** `onAudioFocusChangeWithMetaData()` is invoked with metadata, **Then** the listener receives the updated focus state and metadata.
3. **Given** a legacy caller, **When** the deprecated `onAudioFocusChange()` is invoked, **Then** the HAL still processes it without error for backward compatibility.

---

### User Story 2 - Bidirectional Gain Synchronization (Priority: P1)

As the Android audio framework, I need to register a gain callback and push/receive device gain changes so that volume/gain state stays synchronized between the framework and the vendor audio module.

**Why this priority**: Gain synchronization is a HIGH-priority class (`AudioGainCallbackHandler`) and directly affects user-perceived volume correctness; it is independently valuable and testable without ducking/muting logic.

**Independent Test**: Can be fully tested by registering a gain callback, invoking `setAudioDeviceGainsChanged()` with a set of `AudioGainConfigInfo` values using real `BUS<NN>_<USAGE>` device addresses, and asserting the callback handler notifies listeners with the correct gain state.

**Acceptance Scenarios**:

1. **Given** a registered gain callback, **When** `registerGainCallback()` is called, **Then** the callback handler is stored for later notification.
2. **Given** device gain changes reported by the vendor module, **When** `setAudioDeviceGainsChanged()` is invoked, **Then** `AudioGainCallbackHandler` notifies all registered listeners with the correct `AudioGainConfigInfo` values.
3. **Given** a gain change for a device address not in the confirmed `BUS<NN>_<USAGE>` vocabulary, **When** the scenario is processed, **Then** it is flagged as an Open Question rather than silently accepted with a placeholder address.

---

### User Story 3 - Ducking & Muting Orchestration (Priority: P2)

As the Android audio framework, I need devices to be ducked/unducked and muted/unmuted in response to focus and policy changes so that competing audio sources (navigation, alerts, media) are audible at the correct relative levels.

**Why this priority**: Ducking/muting builds on focus (User Story 1) and gain (User Story 2); it is the next-most-critical behavior but depends on those foundations being in place first.

**Independent Test**: Can be fully tested by invoking `onDevicesToDuckChange()` / `onDevicesToMuteChange()` with `DuckingInfo`/`MutingInfo` fixtures using real bus addresses (e.g. `BUS00_MEDIA`) and asserting the correct `deviceStateMap` / `VendorParameter` serialization occurs, independent of balance/fade behavior.

**Acceptance Scenarios**:

1. **Given** a `DuckingInfo[]` payload naming devices to duck, **When** `onDevicesToDuckChange()` is invoked, **Then** the 5-phase ducking data flow (DuckingInfo[] → deviceStateMap → FocusInfo extraction → VendorParameter serialization → HAL invocation) completes and the correct devices are ducked.
2. **Given** previously ducked devices, **When** an unduck request is received, **Then** the corresponding devices are unducked via `deviceAddressesToUnduck`.
3. **Given** a `MutingInfo` payload, **When** `onDevicesToMuteChange()` is invoked, **Then** the named devices are muted/unmuted per `deviceAddressesToMute`/`deviceAddressesToUnmute`.

---

### User Story 4 - Balance, Fade & Module Change Control (Priority: P3)

As the Android audio framework, I need to control speaker balance/fade and be notified of module configuration changes so that spatial audio presentation and module-level reconfiguration are supported.

**Why this priority**: Balance/fade and module-change callbacks are MEDIUM/lower-frequency operations relative to focus, gain, and ducking/muting; they are independently testable but least critical to core audio correctness.

**Independent Test**: Can be fully tested by invoking `setBalanceTowardRight()` / `setFadeTowardFront()` with boundary and mid-range values and asserting the HAL bridge (`AudioModuleHalClient::setAudioModuleParameter()`) receives the correct parameter, independent of focus/gain/ducking logic.

**Acceptance Scenarios**:

1. **Given** a balance value in the valid `[-1.0, 1.0]` range, **When** `setBalanceTowardRight()` is called, **Then** the value is forwarded to the vendor module via `AudioModuleHalClient`.
2. **Given** a balance value outside `[-1.0, 1.0]`, **When** `setBalanceTowardRight()` is called, **Then** the call MUST be rejected with `ILLEGAL_ARGUMENT` and no value forwarded to the vendor module.
3. **Given** a fade value in the valid `[-1.0, 1.0]` range, **When** `setFadeTowardFront()` is called, **Then** the value is forwarded to the vendor module via `AudioModuleHalClient`.
4. **Given** a fade value outside `[-1.0, 1.0]`, **When** `setFadeTowardFront()` is called, **Then** the call is rejected with `ILLEGAL_ARGUMENT`.
5. **Given** a registered module-change callback, **When** `setModuleChangeCallback()` / `clearModuleChangeCallback()` are called, **Then** registration/cleanup behaves correctly with no dangling callback references.

### Edge Cases

- What happens when a device address used in a ducking/muting/gain scenario does not match the confirmed `BUS<NN>_<USAGE>` vocabulary? (Must be flagged as an Open Question, never a generic placeholder like `"speaker"`.)
- How does the system handle the deprecated `onAudioFocusChange()` being invoked alongside the newer `onAudioFocusChangeWithMetaData()` in the same session?
- What happens if `AudioModuleHalClient`'s underlying AIDL service connection is unavailable when a method is invoked?
- ~~How does the system handle balance/fade values outside the AIDL-documented valid range?~~ Resolved (see Clarifications): both `setBalanceTowardRight()` and `setFadeTowardFront()` MUST reject values outside `[-1.0, 1.0]` with `ILLEGAL_ARGUMENT`.
- What happens if the EA design model and the version-5 AIDL interface disagree on a method signature? (Resolved by AIDL Precedence — see below.)
- What happens when a `DuckingInfo.zoneId` other than `0` is received? Per the EA design model's documented `handleDuckingStateChange` behavior, `zoneId` is always `0` in this system; any other value is logged as unexpected and that `DuckingInfo` entry is skipped (not treated as a fatal error).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The HAL MUST implement `registerFocusListener()` to register a caller-provided focus listener.
- **FR-002**: The HAL MUST implement `registerGainCallback()` to register a caller-provided gain callback.
- **FR-003**: The HAL MUST implement `setAudioDeviceGainsChanged()` for bidirectional gain synchronization using `AudioGainConfigInfo`.
- **FR-004**: The HAL MUST implement `setBalanceTowardRight()` and `setFadeTowardFront()` for speaker balance/fade control; both MUST validate the input value is within `[-1.0, 1.0]` and return `ILLEGAL_ARGUMENT` for out-of-range values before forwarding to the vendor module.
- **FR-005**: The HAL MUST implement `onAudioFocusChangeWithMetaData()` and the deprecated `onAudioFocusChange()` for focus state updates.
- **FR-006**: The HAL MUST implement `onDevicesToMuteChange()` and `onDevicesToDuckChange()` to orchestrate muting/ducking using `MutingInfo`/`DuckingInfo`.
- **FR-007**: The HAL MUST implement `setModuleChangeCallback()` and `clearModuleChangeCallback()` for module-change callback lifecycle management.
- **FR-008**: `AudioModuleHalClient` MUST abstract all AIDL communication with the vendor audio module, including `setAudioModuleParameter()`.
- **FR-009**: `AudioGainCallbackHandler` MUST manage gain-change callback registration and notify listeners of device gain changes.
- **FR-010**: The HAL service MUST be deployable via `main.cpp` (entry point), `audiocontrol-bosch.rc` (init boot script), `audiocontrol-bosch.xml` (VINTF manifest pinned to interface version 5), and `sepolicy/*` (SELinux policy).
- **FR-011**: All device-address fields (`DuckingInfo.deviceAddressesToDuck/Unduck`, `MutingInfo.deviceAddressesToMute/Unmute`, `AudioGainConfigInfo.device`) MUST use the real `BUS<NN>_<USAGE>` naming convention, never generic placeholders.
- **FR-012**: All implementation and generated artifacts MUST target `android.hardware.automotive.audiocontrol` interface **version 5** specifically, never "latest" or another numbered version.
- **FR-013**: All logging MUST use the project's `utils/Log.h` macros (`ALOGE`/`ALOGW`/`ALOGI`/`ALOGV`); no `printf`/`std::cout`/`syslog`/custom wrappers.
- **FR-014**: Production code MUST NOT contain workflow markdown references, EA model identifiers (`Object_ID`, `GUID`), phase identifiers, or workflow/agent terminology.

*Interfaces consumed but not implemented by this feature (see Scope section below): `IAudioControl`, `IAudioGainCallback`, `IFocusListener`, `IModuleChangeCallback`.*

### Key Entities *(include if feature involves data)*

- **AudioGainConfigInfo**: Represents a device's gain configuration; includes a device address field that must use the `BUS<NN>_<USAGE>` format.
- **DuckingInfo**: Represents ducking request data — devices to duck/unduck.
- **MutingInfo**: Represents muting request data — devices to mute/unmute.
- **Reasons**: Enum/constant set describing the reason for a focus/gain/ducking/muting change.
- **AudioFocusChange**: Represents an audio focus change event/state.
- **IAudioControl / IAudioGainCallback / IFocusListener / IModuleChangeCallback**: AIDL interfaces consumed by this feature's classes but not implemented as production `.h`/`.cpp` here.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: All 11+ `AudioControl` interface methods (per version-5 `IAudioControl.aidl`) have a corresponding, independently testable implementation. (Note: v5 may define additional methods beyond v3; all exposed methods MUST be implemented.)
- **SC-002**: 100% of in-scope device-address fields in generated fixtures/tests use the confirmed `BUS<NN>_<USAGE>` vocabulary, with zero generic placeholder values.
- **SC-003**: The generated GTest RED suite compiles cleanly against the implementation skeleton for all in-scope classes before any production logic is written.
- **SC-004**: Zero references to AIDL versions other than 5 appear in the VINTF manifest, build configuration, or generated implementation/test artifacts.
- **SC-005**: Zero workflow/EA-model artifacts (markdown filenames, `Object_ID`/`GUID`, phase labels) appear in production source after the final artifact-segregation review.

## Assumptions

- The Enterprise Architect design model (`ea-extracted-design.json`) has been extracted and approved prior to this spec (or will be via the optional EA-ingestion step offered before this command).
- `android.hardware.automotive.audiocontrol` interface version 5 and its full AIDL dependency set (may be >9 files due to v5 additions) are available at the configured `aidl_interface_path`.
- The Bosch vendor `BUS<NN>_<USAGE>` device-address vocabulary (confirmed via `audio_policy_configuration.xml` and vendor test sources) is the authoritative source for device addresses.
- `sepolicy/*`, `android.bp`, and other build/deployment configuration are in scope for delivery but are configuration artifacts, not C++ production classes.
- Mobile/desktop audio frameworks outside Android Automotive are out of scope.
- `zoneId` is always `0` in this deployment (single-zone system); multi-zone support is out of scope.

## Traceability Links *(EA-traced)*

<!-- Source: docs/guidelines/ea-extracted-design.json (extracted 2026-08-03T23:20:22, target_objects: [13, 15, 16, 17, 18]) -->

### C++ Implementation Classes

- `AudioControl`: Object_ID: 16, GUID: `{90F81C64-97FE-38A9-8612-D84280119A77}`
- `AudioModuleHalClient`: Object_ID: 17, GUID: `{9A3279D5-2BCD-C8E8-9186-0621F2D6B895}`
- `AudioGainCallbackHandler`: Object_ID: 18, GUID: `{A596F797-4739-99FE-AC7D-1E959471CC18}`

### Consumed Interfaces (Object_ID + GUID)

- `IAudioControl`: Object_ID: 13, GUID: `{8C95D414-DBA3-66FA-A6D8-B06AD3D5250E}`
- `IAudioGainCallback`: Object_ID: 15, GUID: `{AD89C28D-7ED1-7E77-A7DE-0931FEE0FB74}`

**Correction note**: `docs/guidelines/spec_ref.md` recorded the `AudioControl` GUID as
`{90F81C64-97FE-38A9-8E0D-4BDEDD72070A}` and listed `AudioModuleHalClient`/
`AudioGainCallbackHandler` GUIDs as `{TBD}`. The real `ea-extracted-design.json`
extraction (authoritative source) gives the values above; this spec uses the
JSON-sourced values as ground truth per constitution Principle VII
(Traceability Scope).

## Scope: In-Implementation Classes/Interfaces *(HAL features only)*

- **In-scope (implemented here)**: `AudioControl`, `AudioModuleHalClient`, `AudioGainCallbackHandler`, `main.cpp`, `audiocontrol-bosch.rc`, `audiocontrol-bosch.xml`, `sepolicy/*`
- **Consumed only (never implemented as production .h/.cpp by this feature)**: `IAudioControl`, `IAudioGainCallback`, `IFocusListener`, `IModuleChangeCallback`
- Extraction/design tooling MAY return a broader set (e.g. all interfaces referenced for contract traceability) than the implementation scope above. A broader extraction set is not itself an error; flag it only if a consumed-only interface ends up with generated production or test files.

## AIDL Precedence Applied *(HAL features only)*

| Method | Design-Model Signature | AIDL Signature | Resolution |
|--------|------------------------|-----------------|------------|
| — | — | — | No AIDL/design-model structural mismatches found for this feature (to be re-verified during `/speckit.plan`'s Cross-Check step against the version-5 AIDL dependency set). |

## Device Address Format Requirement *(HAL features only)*

- Authoritative format: `BUS<NN>_<USAGE>` (e.g. `BUS00_MEDIA`, `BUS01_SYS_NOTIFICATION`, `BUS02_NAV_GUIDANCE`)
- Applies to fields: `DuckingInfo.deviceAddressesToDuck`, `DuckingInfo.deviceAddressesToUnduck`, `MutingInfo.deviceAddressesToMute`, `MutingInfo.deviceAddressesToUnmute`, `AudioGainConfigInfo.device`
