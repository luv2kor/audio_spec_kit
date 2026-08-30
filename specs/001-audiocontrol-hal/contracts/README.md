# Interface Contracts: AudioControl HAL Implementation

**Date**: 2026-08-14 | **Feature**: [../../spec.md](../../spec.md) | **Plan**: [../../plan.md](../../plan.md)

**Purpose**: Document the interface contracts consumed and exposed by the AudioControl HAL feature.

---

## Overview

The AudioControl HAL service **consumes** several AIDL interfaces from the Android platform and **exposes** its own service interface to the audio framework. This directory documents the contracts for:

1. **Consumed Interfaces** (implemented by platform; called by HAL)
   - `android.hardware.automotive.audiocontrol::IAudioControl` — The main HAL service interface
   - `android.hardware.automotive.audiocontrol::IAudioGainCallback` — Gain-change listener callback
   - `android.hardware.automotive.audiocontrol::IFocusListener` — Focus-change listener callback
   - `android.hardware.automotive.audiocontrol::IModuleChangeCallback` — Module reconfiguration callback

2. **Exposed Interface** (implemented by HAL; called by audio framework)
   - `android.hardware.automotive.audiocontrol::IAudioControl` — The HAL service implementation

---

## Consumed Interfaces

### 1. IAudioControl (Consumed)

**AIDL Path**: `android/hardware/automotive/audiocontrol/IAudioControl.aidl`

**Version**: 3.0 (pinned; see VINTF manifest requirement)

**Methods Implemented by This Feature**:

| Method | Parameters | Return | Purpose |
|--------|------------|--------|---------|
| `registerFocusListener()` | `IFocusListener listener` | `void` | Register a focus-change listener |
| `registerGainCallback()` | `IAudioGainCallback callback` | `void` | Register a gain-change listener |
| `setAudioDeviceGainsChanged()` | `AudioGainConfigInfo[] gains` | `void` | Update device gain state |
| `setBalanceTowardRight()` | `float value` | `StatusCode` | Set speaker balance |
| `setFadeTowardFront()` | `float value` | `StatusCode` | Set speaker fade |
| `onAudioFocusChange()` | `AudioFocusChange focus` | `void` | Legacy focus notification (deprecated) |
| `onAudioFocusChangeWithMetaData()` | `AudioFocusChange focus, FocusMetadata metadata` | `void` | Focus notification with metadata |
| `onDevicesToDuckChange()` | `DuckingInfo[] duckingInfos` | `void` | Apply ducking to devices |
| `onDevicesToMuteChange()` | `MutingInfo[] mutingInfos` | `void` | Apply muting to devices |
| `setModuleChangeCallback()` | `IModuleChangeCallback callback` | `void` | Register module-change listener |
| `clearModuleChangeCallback()` | none | `void` | Unregister module-change listener |

**Constraints**:
- All methods MUST be implemented (11 methods per v3 spec)
- Balance/fade values MUST be validated: `[-1.0, 1.0]` range only; return `ILLEGAL_ARGUMENT` if out-of-range
- Device addresses in gain/ducking/muting info MUST follow `BUS<NN>_<USAGE>` vocabulary; invalid addresses logged as warnings and skipped
- `zoneId` in DuckingInfo MUST be 0 (single-zone system); other values logged and entry skipped
- No external MCP/DBEA dependencies; all interaction is local to HAL process

---

### 2. IAudioGainCallback (Consumed)

**AIDL Path**: `android/hardware/automotive/audiocontrol/IAudioGainCallback.aidl`

**Methods Called by AudioGainCallbackHandler**:

| Method | Parameters | Return | Purpose |
|--------|------------|--------|---------|
| `onAudioGainChanged()` | `AudioGainConfigInfo[] gains` | `void` | Notify listeners of device gain changes |

**Listener Implementation**: 
- Listeners implement this interface to receive gain updates
- HAL forwards gain changes synchronously (or via callback thread)
- Listeners MUST NOT be null-checked in registration; test must provide valid callback

---

### 3. IFocusListener (Consumed)

**AIDL Path**: `android/hardware/automotive/audiocontrol/IFocusListener.aidl`

**Methods Called by AudioControl**:

| Method | Parameters | Return | Purpose |
|--------|------------|--------|---------|
| `onFocusChange()` | `AudioFocusChange focus` | `void` | Notify listener of focus state change |
| `onFocusChangeWithMetaData()` | `AudioFocusChange focus, FocusMetadata metadata` | `void` | Notify with metadata (newer) |

**Listener Implementation**:
- Framework or other HAL components implement this interface
- AudioControl calls these methods to push focus-state updates
- Must handle both deprecated and new method (backward compatibility)

---

### 4. IModuleChangeCallback (Consumed)

**AIDL Path**: `android/hardware/automotive/audiocontrol/IModuleChangeCallback.aidl`

**Methods Called by AudioControl** (when module reconfiguration detected):

| Method | Parameters | Return | Purpose |
|--------|------------|--------|---------|
| `onModuleConfigurationChange()` | `int reason, byte[] configData` | `void` | Notify of module reconfiguration |

**Listener Implementation**:
- Registered via `setModuleChangeCallback()`
- Cleared via `clearModuleChangeCallback()`
- HAL invokes when module-level events occur (e.g., audio routing changed)

---

## Exposed Interface

### IAudioControl (Implemented by This Feature)

**Service Name**: `audiocontrol-bosch` (entry in VINTF manifest)

**VINTF Declaration**: `audiocontrol-bosch.xml` (v5 pinned)

```xml
<?xml version="1.0" encoding="UTF-8"?>
<manifest version="1.0" type="device">
  <hal format="hidl">
    <name>android.hardware.automotive.audiocontrol</name>
    <transport>hwbinder</transport>
    <version>5.0</version>
    <interface>
      <name>IAudioControl</name>
      <instance>default</instance>
    </interface>
  </hal>
</manifest>
```

**Binding**:
- Registered with hwservicemanager at boot (via init script `audiocontrol-bosch.rc`)
- Audio framework (AudioManager) retrieves service via hwservicemanager
- Framework calls HAL methods; HAL responds with callbacks

---

## Data Structure Contracts

### AudioGainConfigInfo

```c++
// AIDL data type
parcelable AudioGainConfigInfo {
    String device;                              // BUS<NN>_<USAGE> format
    float gain;                                 // Gain level (dB)
    Optional<Integer> masterGainIndexForSpeaker; // Speaker-specific index
}
```

**Validation at HAL Boundary**:
- `device`: Must match regex `BUS\d{2}_[A-Z_]+`; invalid → log warning, skip entry
- `gain`: No HAL-level range check (deferred to vendor module)
- `masterGainIndexForSpeaker`: Nullable; OK if absent

---

### DuckingInfo

```c++
parcelable DuckingInfo {
    int zoneId;                          // Always 0 (single-zone)
    List<String> deviceAddressesToDuck;   // BUS<NN>_<USAGE> format
    List<String> deviceAddressesToUnduck; // BUS<NN>_<USAGE> format
}
```

**Validation at HAL Boundary**:
- `zoneId`: If != 0, log warning and skip entry
- Device addresses: If not matching `BUS\d{2}_[A-Z_]+`, log warning and skip entry

---

### MutingInfo

```c++
parcelable MutingInfo {
    List<String> deviceAddressesToMute;   // BUS<NN>_<USAGE> format
    List<String> deviceAddressesToUnmute; // BUS<NN>_<USAGE> format
}
```

**Validation**: Same as DuckingInfo device addresses.

---

### AudioFocusChange

```c++
parcelable AudioFocusChange {
    int focusChange;      // AUDIOFOCUS_LOSS, AUDIOFOCUS_GAIN, etc.
    int streamType;       // STREAM_MUSIC, STREAM_VOICE_CALL, etc.
    bool externalFocusChange;
}
```

**No validation** (passed through from framework).

---

### FocusMetadata (Research Addition)

```c++
parcelable FocusMetadata {
    String packageName;         // App requesting/losing focus
    int uid;                    // App UID
    int focusEntryIndex;        // Position in focus queue
    // Vendor-specific fields may follow
}
```

**Optional** (may be null in `onAudioFocusChange()` calls).

---

## Error Handling Contract

| Condition | Return Code | Behavior |
|-----------|-------------|----------|
| Balance/Fade out of range | `ILLEGAL_ARGUMENT` | Method returns error; no vendor call |
| Invalid device address in gains/ducking/muting | Not returned; logged as warning | Entry skipped; other entries processed |
| zoneId != 0 in DuckingInfo | Not returned; logged as warning | Entry skipped; other entries processed |
| Service unavailable (vendor module unreachable) | `SERVICE_UNAVAILABLE` | Logged; may retry or gracefully degrade |
| Listener invocation fails | Logged; not propagated | HAL continues to process other listeners |

---

## Versioning & Backward Compatibility

**Current Version**: 3.0 (pinned)

**Backward Compatibility**:
- `onAudioFocusChange()` (deprecated) MUST be accepted and processed identically to `onAudioFocusChangeWithMetaData()` with null metadata
- No other legacy API variants expected

**Forward Compatibility**:
- If interface version advances to 4.0 or later, this implementation is NOT required to support it
- VINTF pinning ensures only v3 is loaded on this device

---

## Testing Contract

**Mock Interfaces Required for Unit Tests**:
- `MockIFocusListener` — Test fixture for focus listener interface
- `MockIAudioGainCallback` — Test fixture for gain callback interface
- `MockIModuleChangeCallback` — Test fixture for module callback interface
- `MockAudioModuleHalClient` — Stub vendor module for testing ducking/muting forwarding

**Test Data Contract**:
- All test fixtures use real `BUS<NN>_<USAGE>` device addresses (no generic "speaker" or "microphone")
- Test cases validate both valid and invalid inputs (out-of-range, invalid addresses, zoneId != 0)

---

## Reference

- AIDL Interface Spec: [configured aidl_interface_path]/android/hardware/automotive/audiocontrol/
- Implementation Classes: [../../data-model.md](../../data-model.md) (AudioControl, AudioModuleHalClient, AudioGainCallbackHandler)
- Quickstart Tests: [../../quickstart.md](../../quickstart.md) (end-to-end validation scenarios)
