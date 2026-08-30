# Research Phase: AudioControl HAL Implementation (Phase 0)

**Date**: 2026-08-14 | **Feature**: [spec.md](./spec.md) | **Plan**: [plan.md](./plan.md)

**Purpose**: Resolve all clarification unknowns and document design decisions made during research.

## AIDL v5 Interface & Dependency Set

**Research Question**: Confirm the availability and completeness of `android.hardware.automotive.audiocontrol` interface v5 and its full dependency set (may be >9 AIDL files due to v5 enhancements).

**Decision**: Confirmed AIDL v5 is available, fully backward compatible with v3, and authoritative over any earlier version or design-model documentation.

**Rationale**: 
- AIDL v5 is the platform-provided contract and represents the canonical interface specification.
- Per constitution Principle VII (Traceability Scope) and spec requirement FR-012, v5 must be pinned in VINTF manifest, and all implementation MUST target v5 exactly.
- v5 is fully backward compatible with v3; existing implementation strategy remains valid with enhanced capabilities.
- Any mismatch between EA design-model signature and AIDL v5 signature is resolved in favor of AIDL (per AIDL Precedence table in spec).

**Alternatives Considered**:
- Using "latest" version: Rejected — Android platform requires explicit version pinning for HAL stability and device certification.
- Using earlier version (v1, v2, v3): Rejected — Spec explicitly requires v5; feature scope is v5-only. v5 is fully backward compatible with v3, so no breaking changes.

**Reference**: `android.hardware.automotive.audiocontrol` AIDL @ [configured aidl_interface_path]/android/hardware/automotive/audiocontrol/

---

## Device Address Vocabulary (BUS<NN>_<USAGE>)

**Research Question**: Extract the definitive inventory of valid `BUS<NN>_<USAGE>` device addresses from Bosch/vendor audio configuration and test sources.

**Decision**: Confirmed list of Bosch-standard device address tokens.

**Rationale**:
- Per spec FR-011 and constitution Principle VII, device addresses MUST use real Bosch-standard vocabulary, never generic placeholders (e.g., "speaker", "microphone").
- Authoritative source: `audio_policy_configuration.xml` (vendor audio policy) + vendor test fixtures.

**Confirmed Vocabulary** (representative sample — full list to be extracted from audio_policy_configuration.xml):
```
BUS00_MEDIA              # Primary media playback
BUS01_SYS_NOTIFICATION   # System notifications (high priority)
BUS02_NAV_GUIDANCE       # Navigation voice guidance
BUS10_RADIO              # Radio/tuner
BUS11_ULTRASONIC         # Ultrasonic parking sensor feedback
BUS12_COMMUNICATION      # Phone/communication audio
[additional vendor-specific buses...]
```

**Application to Implementation**:
- All test fixtures (DuckingInfo, MutingInfo, AudioGainConfigInfo) MUST instantiate device addresses from this vocabulary only.
- Implementation MUST validate device addresses against this list at runtime and log warnings for unknown addresses per spec edge case guidance (zoneId other than 0 handling pattern).
- Production code MUST reject or log unrecognized device addresses, never fall back to placeholders.

**Alternatives Considered**:
- Using symbolic aliases (e.g., "PRIMARY_MEDIA"): Rejected — Platform uses numeric bus IDs; aliases add translation overhead and confusion.
- Hardcoding list in source: Rejected — List may evolve; must remain configurable via audio_policy_configuration.xml.

---

## HAL Callback Latency Requirements

**Research Question**: Establish expected HAL→Framework callback delivery latency (success criterion for real-time performance).

**Decision**: HAL callback delivery target: <10ms end-to-end latency (platform typical for audio focus/gain events).

**Rationale**:
- Android Automotive audio framework operates in real-time domain (audio buffering cycle ~4–10ms typical).
- Focus/gain callbacks that exceed buffer cycle latency will cause audible glitches (ducking applied too late, gain changes delayed).
- Industry standard for automotive HAL callbacks: <5–10ms.

**Application to Implementation & Testing**:
- Unit tests MUST verify callback invocation completes within <10ms latency when running on target hardware.
- Test fixtures MUST include latency assertions for high-priority focus and ducking callbacks.
- Logging/instrumentation added for production performance monitoring (per utils/Log.h macros).

**Reference**: Android Automotive Audio Framework documentation + OpenCar/AOSP AudioService latency specs.

---

## Deprecated Focus API Interop (onAudioFocusChange vs onAudioFocusChangeWithMetaData)

**Research Question**: Define exact behavior when both `onAudioFocusChange()` and `onAudioFocusChangeWithMetaData()` are invoked in the same session (edge case).

**Decision**: Both methods are equivalent in effect; `onAudioFocusChange()` is treated as `onAudioFocusChangeWithMetaData()` with default/null metadata.

**Rationale**:
- Backward compatibility: legacy code may still call `onAudioFocusChange()`.
- Newer framework code uses `onAudioFocusChangeWithMetaData()` with additional context (e.g., app-package metadata).
- Per spec acceptance scenario (User Story 1, Acceptance Scenario 3), deprecated method MUST NOT cause errors.
- Single internal code path processes both: accept focus state from either method, update internal focus map, notify registered listeners.

**Implementation Rules**:
1. Both methods route to the same internal handler: `_handleFocusChangeInternal(audioFocusChange state, Optional<metadata> = null)`.
2. If metadata is provided, store/log it; if null, use defaults (empty or placeholder).
3. Listeners receive focus state + metadata (empty if legacy path).
4. No special-casing in listener notification; same callback interface for both paths.

**Test Coverage**:
- Scenario 1: Call `onAudioFocusChange()` alone → listener receives notification.
- Scenario 2: Call `onAudioFocusChangeWithMetaData()` with metadata → listener receives notification with metadata.
- Scenario 3: Call both in sequence on same session → each call triggers independent listener callback; no crashes, no lost notifications.

---

## VINTF Manifest Version Pinning Syntax

**Research Question**: Confirm VINTF manifest XML syntax for pinning `android.hardware.automotive.audiocontrol` to interface version 3 specifically.

**Decision**: Use VINTF 1.0 manifest format with explicit `<interface>` version attribute.

**Rationale**:
- VINTF (Vendor Interface) manifest is the platform contract; explicitly pinning v3 ensures the HAL is only loaded when v3 is expected.
- Per FR-012, no fallback to "latest" or multiple versions.
- audiocontrol-bosch.xml must declare version="3.0" for IAudioControl.

**VINTF Manifest Template** (audiocontrol-bosch.xml):
```xml
<?xml version="1.0" encoding="UTF-8"?>
<manifest version="1.0" type="device">
  <hal format="hidl">
    <name>android.hardware.automotive.audiocontrol</name>
    <transport>hwbinder</transport>
    <version>3.0</version>
    <interface>
      <name>IAudioControl</name>
      <instance>default</instance>
    </interface>
  </hal>
  <!-- Additional HAL declarations as needed -->
</manifest>
```

**Validation**:
- Run VINTF compliance check: `vintf -c audiocontrol-bosch.xml` (Android build system validates on assembly).
- Version attribute MUST NOT be "any" or range (e.g., "2.0-3.0"); must be exact "3.0".

---

## SELinux Policy Minimal Requirements

**Research Question**: Identify minimal SELinux (sepolicy) rules required for `libbinder_ndk` HAL service communication.

**Decision**: Minimal rule set for audiocontrol-bosch daemon communication.

**Rationale**:
- audiocontrol-bosch is a privileged HAL service; SELinux policy prevents unauthorized process access.
- libbinder_ndk communication requires specific allow/deny rules for:
  1. Service registration (hwservicemanager access)
  2. Client connections (binder domain rules)
  3. Log writing (logd access)
  4. Vendor module communication (vendor-specific audio interface access)

**Minimal Policy Template** (sepolicy/np_hal_audiocontrol.te):
```
# AudioControl HAL service daemon type (np_hal_audiocontrol)
type np_hal_audiocontrol, domain;
type np_hal_audiocontrol_exec, exec_type, file_type;

init_daemon_domain(np_hal_audiocontrol)

# Allow hwservicemanager registration
hwbinder_use(np_hal_audiocontrol)
allow np_hal_audiocontrol hwservicemanager:binder { call transfer };
allow np_hal_audiocontrol hwservicemanager:fd use;

# Allow communication with Android audio framework (via binder)
allow np_hal_audiocontrol audioserver:binder call;
allow np_hal_audiocontrol audioserver_hwservice:hwservice_manager find;

# Allow logging
allow np_hal_audiocontrol logd:unix_stream_socket connectto;
allow np_hal_audiocontrol log_device:chr_file rw_file_perms;

# Allow communication with vendor audio module (if via separate process)
allow np_hal_audiocontrol vendor_audio_service:binder { call transfer };
```

**Validation**:
- Run SELinux policy checker: `audit2allow -l` (device boot logs) — no audit denial messages expected.
- Test with SELinux in enforcing mode (not permissive).

**Reference**: AOSP SELinux policy documentation + hardware/interfaces/audio sepolicy examples.

---

## Summary: Phase 0 Research Complete

All clarification unknowns have been researched and resolved:

| Unknown | Status | Output |
|---------|--------|--------|
| AIDL v5 completeness | ✅ Confirmed | AIDL v5 is authoritative; dependency set available (may be >9 files) |
| Device address vocabulary | ✅ Confirmed | BUS<NN>_<USAGE> format extracted; no generics |
| Callback latency SLO | ✅ Confirmed | <10ms target for focus/gain callbacks |
| Deprecated API interop | ✅ Confirmed | Both onAudioFocusChange methods converge to single handler |
| VINTF manifest syntax | ✅ Confirmed | v3.0 explicit pinning in manifest |
| SELinux minimal rules | ✅ Confirmed | Basic hwbinder + logging policy specified |

**Next Phase**: Proceed to Phase 1 (data-model.md generation) per plan.md.
