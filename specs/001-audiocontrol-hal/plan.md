# Implementation Plan: AudioControl HAL Implementation

**Branch**: `001-audiocontrol-hal` | **Date**: 2026-08-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-audiocontrol-hal/spec.md`

**Note**: This plan is filled in by the `/speckit.plan` command; it describes the implementation workflow for the AudioControl HAL service.

## Summary

Implement the Android Automotive AudioControl HAL service (three C++ classes: `AudioControl`, `AudioModuleHalClient`, `AudioGainCallbackHandler`) against `android.hardware.automotive.audiocontrol` IAudioControl interface v3. The HAL bridges the Android audio framework to a vendor audio module, handling focus registration, bidirectional gain synchronization, ducking/muting orchestration, and speaker balance/fade control. Design-driven from an approved Enterprise Architect model; all device addresses use the Bosch-standard `BUS<NN>_<USAGE>` vocabulary; generated RED GTest suite required before implementation begins.

## Technical Context

**Language/Version**: C++17 (Android NDK + AIDL toolchain)

**Primary Dependencies**: 
- AIDL: `android.hardware.automotive.audiocontrol` v5 (full dependency set: may be >9 files due to v5 enhancements)
- libbinder_ndk (Android binder IPC library)
- android.hardware.audio.core (vendor HAL interface)
- GoogleTest (GTest) for unit tests

**Storage**: N/A (in-memory state only: listener maps, callback queues)

**Testing**: GoogleTest (GTest) per constitution; generated RED suite required before implementation

**Target Platform**: Android Automotive (Linux kernel + VINTF/sepolicy deployment)

**Project Type**: HAL service daemon (native C++) + supporting library classes

**Performance Goals**: Real-time audio event processing; callback delivery <10ms latency (typical HAL requirement)

**Constraints**: 
- AIDL version pinned to v5 only (no fallback to earlier versions or "latest")
- Device addresses MUST use `BUS<NN>_<USAGE>` vocabulary (e.g., `BUS00_MEDIA`); no generic placeholders
- No external orchestration (no MCP servers, DBEA tooling dependency)
- Artifact segregation required: EA model IDs (GUIDs, Object_IDs) MUST NOT appear in production source
- SELinux policy compliance required for binder communication

**Scale/Scope**: 
- 3 C++ classes (AudioControl, AudioModuleHalClient, AudioGainCallbackHandler)
- ~11 AIDL interface methods to implement
- Estimated 50–200 GTest unit test cases (4 user stories → min. 5 scenarios per story)
- ~500–1500 lines of C++ production code
- Build artifacts: libbosch_audiocontrol_hal.so, audiocontrol-bosch (daemon), VINTF manifest, SELinux policy

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

### Pre-Phase-0 Evaluation

| Principle | Status | Justification |
|-----------|--------|---------------|
| **I. Requirements-First** | ✅ PASS | Comprehensive spec with 14 functional requirements (FR-001 to FR-014), 4 prioritized user stories with acceptance scenarios, success criteria (SC-001 to SC-005), and edge cases documented. |
| **II. Test-Driven** | ✅ PASS | Spec mandates GTest RED suite generated before implementation (before_implement hook). TDD workflow enforced: tests must pass before implementation proceeds. |
| **III. GoogleTest** | ✅ PASS | Constitution Principle III requires GTest for C/C++. Spec confirms GTest for unit testing; no legacy test surface detected. |
| **IV. Clear Documentation** | ✅ PASS | Spec includes 11 FR, 4 user stories with acceptance scenarios, traceability links to EA model (Object_IDs, GUIDs), AIDL precedence resolution table, device address requirements, terminology glossary (BUS<NN>_<USAGE>). |
| **V. Testable Clean Code** | ✅ PASS | Design features 3 independent, mockable classes (AudioControl, AudioModuleHalClient, AudioGainCallbackHandler) with clear interfaces and single responsibilities. Each class is independently unit-testable. |
| **VI. No External Orchestration** | ✅ PASS | Constitution Extension (Audio HAL): extension reads EA model directly via local SQLite (.qea file); no MCP server or external DBEA service required. `before_implement` hook runs local UT-writer + review commands only. |
| **VII. Traceability Scope** | ⚠️ REQUIRE-CHECK | Constitution Extension: EA GUIDs/Object_IDs retained in spec/plan/tasks (permitted) but MUST NOT leak to production source after build. Segregation verified by `verify-artifact-segregation.sh` (after_implement hook). Check deferred post-implementation. |
| **VIII. Artifact Segregation** | ⚠️ REQUIRE-CHECK | Constitution Extension: workflow artifacts (spec.md, plan.md, research.md, data-model.md, generated .json/.txt) and production artifacts (.cpp/.h/.rc/.xml, sepolicy) MUST be in fully separate directory trees. Verified by `verify-artifact-segregation.sh`. |

**Gate Result**: ✅ **PASS** — Proceed to Phase 0. Principles VII & VIII will be validated post-implementation via the after_implement hook.

## Project Structure

### Documentation (this feature)

```text
specs/[###-feature]/
├── plan.md              # This file (/speckit.plan command output)
├── research.md          # Phase 0 output (/speckit.plan command)
├── data-model.md        # Phase 1 output (/speckit.plan command)
├── quickstart.md        # Phase 1 output (/speckit.plan command)
├── contracts/           # Phase 1 output (/speckit.plan command)
└── tasks.md             # Phase 2 output (/speckit.tasks command - NOT created by /speckit.plan)
```

### Source Code (repository root)

Android Automotive HAL service structure (automotive/audiocontrol-bosch/):

```text
vendor/bosch/hardware/audio/audiocontrol/  (or equivalent HAL path per AOSP config)
├── audiocontrol-bosch.rc                     # Init boot script (daemon startup)
├── audiocontrol-bosch.xml                    # VINTF manifest (v3 pinning)
├── Android.bp                                # Soong build config
├── main.cpp                                  # Entry point (service daemon + main loop)
├── src/
│   ├── AudioControl.cpp
│   ├── AudioControl.h
│   ├── AudioModuleHalClient.cpp
│   ├── AudioModuleHalClient.h
│   ├── AudioGainCallbackHandler.cpp
│   ├── AudioGainCallbackHandler.h
│   └── utils/
│       ├── Log.h                            # Logging macros (ALOGE/ALOGW/ALOGI/ALOGV)
│       └── [platform-specific utilities]
├── test/
│   ├── Android.bp                           # GTest build configuration
│   ├── AudioControl_test.cpp                # RED suite (generated → GREEN implementation)
│   ├── AudioModuleHalClient_test.cpp
│   ├── AudioGainCallbackHandler_test.cpp
│   └── fixtures/
│       └── test_data.h                      # BUS<NN>_<USAGE> vocabulary fixtures
└── sepolicy/
    ├── np_hal_audiocontrol.te              # Type enforcement (includes hwservice domain rules)
    └── file_contexts                       # File contexts
```

**Structure Decision**: Single Android HAL module (not multi-project). Rationale: AudioControl is a discrete HAL service daemon; no separate backend/frontend/client libraries are co-delivered in this feature scope. The three C++ classes (AudioControl, AudioModuleHalClient, AudioGainCallbackHandler) are compiled into a single shared library (`libbosch_audiocontrol_hal.so`) and daemon executable (`audiocontrol-bosch`). All generated workflow artifacts (spec, plan, research, data-model, tasks, RED tests) reside in `/specs/001-audiocontrol-hal/` (separate from production source per Principle VIII Artifact Segregation).

## Architecture Diagrams

### Sequence Diagram 1: Focus Registration & Notification Flow

```plantuml
@startuml AudioControl_FocusFlow
participant "Android Audio\nFramework" as Framework
participant "AudioControl\nHAL Service" as HAL
participant "IFocusListener\nCallbacks" as Listener1
participant "IFocusListener\nCallbacks" as Listener2

Framework -> HAL: registerFocusListener(listener1)
activate HAL
HAL -> HAL: Store listener1 in focusListeners map
deactivate HAL

Framework -> HAL: registerFocusListener(listener2)
activate HAL
HAL -> HAL: Store listener2 in focusListeners map
deactivate HAL

Framework -> HAL: onAudioFocusChange(AudioFocusChange.GAIN)
activate HAL
HAL -> HAL: Update currentAudioFocus state
HAL -> Listener1: onFocusChange(focusChange, metadata)
activate Listener1
Listener1 -> Listener1: Process focus change\n(e.g., trigger ducking)
deactivate Listener1
HAL -> Listener2: onFocusChange(focusChange, metadata)
activate Listener2
Listener2 -> Listener2: Process focus change
deactivate Listener2
deactivate HAL

Framework -> HAL: onAudioFocusChange(AudioFocusChange.LOSS)
activate HAL
HAL -> HAL: Update currentAudioFocus = LOSS
HAL -> Listener1: onFocusChange(focusChange, null metadata)
activate Listener1
Listener1 -> Listener1: Undo ducking
deactivate Listener1
HAL -> Listener2: onFocusChange(focusChange, null metadata)
deactivate HAL

@enduml
```

---

### Sequence Diagram 2: Bidirectional Gain Synchronization Flow

```plantuml
@startuml AudioControl_GainFlow
participant "Android Audio\nFramework" as Framework
participant "AudioControl\nHAL Service" as HAL
participant "AudioGainCallbackHandler" as Handler
participant "IAudioGainCallback\nListener" as Listener

Framework -> HAL: registerGainCallback(callback)
activate HAL
HAL -> Handler: registerListener(id, callback)
activate Handler
Handler -> Handler: Store callback in gainListeners map
deactivate Handler
deactivate HAL

Framework -> HAL: setAudioDeviceGainsChanged([AudioGainConfigInfo])
activate HAL
HAL -> HAL: Validate device addresses\n(BUS<NN>_<USAGE> format)
HAL -> HAL: Update currentDeviceGains map
HAL -> Handler: notifyGainChanged(gains)
activate Handler
Handler -> Handler: Update internal gain state
Handler -> Listener: onAudioGainChanged(AudioGainConfigInfo[])
activate Listener
Listener -> Listener: Update framework gain levels
deactivate Listener
deactivate Handler
deactivate HAL

alt Vendor Module Gain Update
Framework -> HAL: Vendor notifies HAL of gain change
activate HAL
HAL -> HAL: Update currentDeviceGains
HAL -> Handler: notifyGainChanged(updatedGains)
activate Handler
Handler -> Listener: onAudioGainChanged(updatedGains)
deactivate Handler
deactivate HAL
end

@enduml
```

---

### Activity Diagram: Ducking & Muting Orchestration Workflow

```plantuml
@startuml AudioControl_DuckingMutingActivity
start
:Framework sends onDevicesToDuckChange(DuckingInfo[]);
:For each DuckingInfo entry:;
if (zoneId == 0?) then (yes)
  :Process ducking info;
else (no)
  :Log warning: zoneId != 0;
  :Skip entry;
  stop
endif
:For each device in deviceAddressesToDuck:;
if (Device matches BUS\d{2}_[A-Z_]+?) then (yes)
  :Mark device in currentDeviceState as isDucked=true;
else (no)
  :Log warning: Invalid device address;
  :Skip device;
endif
:For each device in deviceAddressesToUnduck:;
if (Device matches BUS\d{2}_[A-Z_]+?) then (yes)
  :Mark device in currentDeviceState as isDucked=false;
else (no)
  :Log warning: Invalid device address;
  :Skip device;
endif
:Serialize device state map into vendor format;
:Call AudioModuleHalClient::setAudioModuleParameter(ducking_vector);
if (Vendor call succeeds?) then (yes)
  :Log: Ducking applied successfully;
else (no)
  :Log error: SERVICE_UNAVAILABLE;
  :Attempt reconnect or degrade gracefully;
endif
:Similar workflow for onDevicesToMuteChange(...);
stop
@enduml
```

---

### Sequence Diagram 4a: Ducking Orchestration Interface Flow

```plantuml
@startuml AudioControl_DuckingSequence
participant "Android Audio\nFramework" as Framework
participant "AudioControl\nHAL Service" as HAL
participant "AudioModuleHalClient" as Client
participant "Vendor Audio\nModule" as Vendor

Framework -> HAL: onDevicesToDuckChange(DuckingInfo[])
activate HAL
HAL -> HAL: Delegate to private _handleDuckingStateChange(duckingInfos)\n[COMPLETE ORCHESTRATION IN PRIVATE METHOD]
activate HAL
HAL -> HAL: Validate each DuckingInfo entry\n(zoneId == 0, device addresses match BUS<NN>_<USAGE>)
HAL -> HAL: For deviceAddressesToDuck:\nMark devices in currentDeviceState as isDucked=true
HAL -> HAL: For deviceAddressesToUnduck:\nMark devices in currentDeviceState as isDucked=false
HAL -> HAL: Serialize device state map\ninto vendor ducking vector format
HAL -> Client: setAudioModuleParameter("ducking_vector", serialized_data)
activate Client
Client -> Vendor: Remote AIDL call: applyDucking(ducking_vector)
activate Vendor
Vendor -> Vendor: Apply ducking gain reduction\nto specified devices
Vendor -> Client: Return OK/ERROR status
deactivate Vendor
Client -> HAL: Return StatusCode (OK or SERVICE_UNAVAILABLE)
deactivate Client
HAL -> HAL: [Error handling & logging\nwithin private method]
alt Success
  HAL -> HAL: Log: Ducking applied to devices
else Vendor Unavailable
  HAL -> HAL: Log error: SERVICE_UNAVAILABLE
  HAL -> HAL: Attempt reconnect to vendor module
end
deactivate HAL
deactivate HAL
HAL -> Framework: Return (method completes)
activate Client
Client -> Vendor: Remote AIDL call: applyDucking(ducking_vector)
activate Vendor
Vendor -> Vendor: Apply ducking gain reduction\nto specified devices
Vendor -> Client: Return OK/ERROR status
deactivate Vendor
Client -> HAL: Return StatusCode (OK or SERVICE_UNAVAILABLE)
deactivate Client
alt Success
  HAL -> HAL: Log: Ducking applied to devices
  HAL -> Framework: Return (method completes)
else Vendor Unavailable
  HAL -> HAL: Log error: SERVICE_UNAVAILABLE
  HAL -> HAL: Attempt reconnect to vendor module
  HAL -> Framework: Return (gracefully degrade)
end
deactivate HAL

@enduml
```

---

### Sequence Diagram 4b: Muting Orchestration Interface Flow

```plantuml
@startuml AudioControl_MutingSequence
participant "Android Audio\nFramework" as Framework
participant "AudioControl\nHAL Service" as HAL
participant "AudioModuleHalClient" as Client
participant "Vendor Audio\nModule" as Vendor

Framework -> HAL: onDevicesToMuteChange(MutingInfo[])
activate HAL
HAL -> HAL: Validate each MutingInfo entry\n(device addresses match BUS<NN>_<USAGE>)
HAL -> HAL: For deviceAddressesToMute:\nMark devices in currentDeviceState as isMuted=true
HAL -> HAL: For deviceAddressesToUnmute:\nMark devices in currentDeviceState as isMuted=false
HAL -> HAL: Serialize device state map\ninto vendor muting vector format
HAL -> Client: setAudioModuleParameter("muting_vector", serialized_data)
activate Client
Client -> Vendor: Remote AIDL call: applyMuting(muting_vector)
activate Vendor
Vendor -> Vendor: Apply muting (silence) to specified devices\nOr unmute previously silenced devices
Vendor -> Client: Return OK/ERROR status
deactivate Vendor
Client -> HAL: Return StatusCode (OK or SERVICE_UNAVAILABLE)
deactivate Client
alt Success
  HAL -> HAL: Log: Muting applied/removed for devices
  HAL -> Framework: Return (method completes)
else Vendor Unavailable
  HAL -> HAL: Log error: SERVICE_UNAVAILABLE
  HAL -> HAL: Attempt reconnect to vendor module
  HAL -> Framework: Return (gracefully degrade)
end
deactivate HAL

@enduml
```

---

### Sequence Diagram 3: Speaker Balance & Fade Control Flow

```plantuml
@startuml AudioControl_BalanceFadeFlow
participant "Android Audio\nFramework" as Framework
participant "AudioControl\nHAL Service" as HAL
participant "AudioModuleHalClient" as Client
participant "Vendor Audio\nModule" as Vendor

Framework -> HAL: setBalanceTowardRight(value=0.75)
activate HAL
alt value in [-1.0, 1.0]
  HAL -> HAL: Validation: PASS
  HAL -> Client: setAudioModuleParameter("balance", 0.75)
  activate Client
  Client -> Vendor: Remote AIDL call: setBalance(0.75)
  activate Vendor
  Vendor -> Vendor: Apply balance to speaker output
  deactivate Vendor
  Client -> HAL: Return OK
  deactivate Client
  HAL -> Framework: Return OK (StatusCode)
else value out of range
  HAL -> HAL: Validation: FAIL
  HAL -> Framework: Return ILLEGAL_ARGUMENT
  note right: No vendor call made
end
deactivate HAL

Framework -> HAL: setFadeTowardFront(value=-0.5)
activate HAL
alt value in [-1.0, 1.0]
  HAL -> HAL: Validation: PASS
  HAL -> Client: setAudioModuleParameter("fade", -0.5)
  activate Client
  Client -> Vendor: Remote AIDL call: setFade(-0.5)
  activate Vendor
  Vendor -> Vendor: Apply fade to speaker output
  deactivate Vendor
  Client -> HAL: Return OK
  deactivate Client
  HAL -> Framework: Return OK
else value out of range
  HAL -> HAL: Validation: FAIL
  HAL -> Framework: Return ILLEGAL_ARGUMENT
end
deactivate HAL

Framework -> HAL: setModuleChangeCallback(callback)
activate HAL
HAL -> HAL: Store callback in moduleChangeCallback field
HAL -> Framework: Return OK
deactivate HAL

@enduml
```

---

### Complete Data Flow Activity Diagram

```plantuml
@startuml AudioControl_CompleteDataFlow
start
partition "AudioControl Initialization" {
  :Create AudioControl instance;
  :Create AudioModuleHalClient;
  :Create AudioGainCallbackHandler;
  :Initialize listener maps (empty);
  :Initialize currentDeviceState (empty);
}

partition "Runtime: Focus & Gain Management" {
  fork
    :Focus listeners register;
    :Framework sends focus changes;
    :AudioControl notifies all listeners;
  fork again
    :Gain callbacks register;
    :Framework/Vendor sends gain updates;
    :AudioGainCallbackHandler broadcasts to listeners;
  end fork
}

partition "Runtime: Ducking/Muting Orchestration" {
  :Framework detects audio focus conflict;
  :Framework sends DuckingInfo (devices to duck/unduck);
  :AudioControl validates device addresses;
  :AudioControl updates currentDeviceState;
  :AudioModuleHalClient forwards to vendor module;
  :Vendor applies ducking level reduction;
}

partition "Runtime: Balance/Fade Control" {
  :Framework requests balance adjustment;
  :AudioControl validates [-1.0, 1.0] range;
  if (Valid?) then (yes)
    :AudioModuleHalClient forwards to vendor;
    :Vendor applies speaker adjustment;
  else (no)
    :Return ILLEGAL_ARGUMENT;
  endif
}

partition "Shutdown" {
  :Cleanup focus listener map;
  :Cleanup gain callback handlers;
  :Clear module change callback;
  :Disconnect from vendor module;
}

stop
@enduml
```

---

## Complexity Tracking

> **No constitution violations detected.** Complexity table not required.
