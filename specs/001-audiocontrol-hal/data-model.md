# Data Model & Entities: AudioControl HAL Implementation (Phase 1)

**Date**: 2026-08-14 | **Feature**: [spec.md](./spec.md) | **Plan**: [plan.md](./plan.md) | **Research**: [research.md](./research.md)

**Purpose**: Define the data structures, entity relationships, state machines, and validation rules that the implementation must handle.

---

## Core Domain Entities

### 1. AudioControl (Service Class)

**Role**: Main HAL service entry point; coordinates focus management, gain callbacks, ducking/muting orchestration, and balance/fade control.

**State**:
- `focusListeners: Map<ClientId, IFocusListener>` — registered focus notification handlers
- `currentAudioFocus: AudioFocusChange` — current focus state (includes reason, stream type)
- `audioModuleClient: AudioModuleHalClient` — bridge to vendor audio module
- `gainCallbackHandler: AudioGainCallbackHandler` — gain-change broadcast manager
- `moduleChangeCallback: Optional<IModuleChangeCallback>` — module reconfiguration notifications
- `currentDeviceState: Map<DeviceAddress, DeviceState>` — current ducking/muting/gain state per device

**Public Methods** (from AIDL spec FR-001 to FR-007):
- `registerFocusListener(listener: IFocusListener): void`
  - *Precondition*: `listener` is non-null, client not already registered
  - *Effect*: Store listener in `focusListeners` map
  - *Postcondition*: Listener is ready to receive focus-change notifications
- `registerGainCallback(callback: IAudioGainCallback): void`
  - *Effect*: Delegate to `gainCallbackHandler.registerCallback(callback)`
- `setAudioDeviceGainsChanged(gains: AudioGainConfigInfo[]): void`
  - *Precondition*: Each `gains[i].device` matches `BUS<NN>_<USAGE>` pattern
  - *Effect*: Update internal gain state; notify all registered gain listeners
  - *Validation*: Reject out-of-pattern device addresses with log warning
- `setBalanceTowardRight(value: float): StatusCode`
  - *Precondition*: None
  - *Validation*: `value` in `[-1.0, 1.0]`; if out-of-range, return `ILLEGAL_ARGUMENT`
  - *Effect*: Forward to `audioModuleClient.setAudioModuleParameter("balance", value)`
  - *Return*: `OK` on success; `ILLEGAL_ARGUMENT` if validation fails
- `setFadeTowardFront(value: float): StatusCode`
  - *Validation*: `value` in `[-1.0, 1.0]`; if out-of-range, return `ILLEGAL_ARGUMENT`
  - *Effect*: Forward to `audioModuleClient.setAudioModuleParameter("fade", value)`
  - *Return*: `OK` on success; `ILLEGAL_ARGUMENT` if validation fails
- `onAudioFocusChange(focus: AudioFocusChange): void`
  - *Effect*: Treat as `onAudioFocusChangeWithMetaData(focus, metadata=null)`
- `onAudioFocusChangeWithMetaData(focus: AudioFocusChange, metadata: FocusMetadata): void`
  - *Precondition*: `focus` is valid (contains reason, stream type, etc.)
  - *Effect*: Update `currentAudioFocus`; invoke all listeners via `listener.onFocusChange(focus, metadata)`
  - *Postcondition*: All registered listeners have been notified (async OK if using thread pool)
- `onDevicesToDuckChange(duckingInfos: DuckingInfo[]): void`
  - *Precondition*: `duckingInfos` is non-null (may be empty)
  - *Effect*: Delegates to private `_handleDuckingStateChange(duckingInfos)`
  - *Postcondition*: Device state updated and vendor module notified (or error logged)
- `onDevicesToMuteChange(mutingInfos: MutingInfo[]): void`
  - *Effect*: For each `MutingInfo`, mark devices in `deviceAddressesToMute` as muted; mark devices in `deviceAddressesToUnmute` as unmuted
  - *Effect*: Generate serialized parameters; forward to `audioModuleClient`
- `setModuleChangeCallback(callback: IModuleChangeCallback): void`
  - *Effect*: Store `callback` in `moduleChangeCallback`
- `clearModuleChangeCallback(): void`
  - *Effect*: Clear `moduleChangeCallback` (set to null/empty)

**Internal Methods**:
- `_handleFocusChangeInternal(focus: AudioFocusChange, metadata: Optional<FocusMetadata>): void` [private]
  - *Effect*: Unified handler for both `onAudioFocusChange()` and `onAudioFocusChangeWithMetaData()`; updates state and notifies listeners
- `_notifyFocusListeners(focus: AudioFocusChange, metadata: FocusMetadata): void` [private]
  - *Effect*: Iterate `focusListeners`; invoke each listener's callback
- `_handleDuckingStateChange(duckingInfos: DuckingInfo[]): void` [private]
  - *Precondition*: `duckingInfos` is non-null
  - *Complete Orchestration*: ALL business logic, error handling, and logging encapsulated in this private method
  - *Effect*:
    1. Validate each `DuckingInfo` entry:
       - Check `zoneId==0` (log warning if != 0, skip entry)
       - Check each device address matches `BUS\d{2}_[A-Z_]+` pattern (log warning if invalid, skip device)
    2. For each device in `deviceAddressesToDuck`: mark in `currentDeviceState` as `isDucked=true`
    3. For each device in `deviceAddressesToUnduck`: mark in `currentDeviceState` as `isDucked=false`
    4. Serialize updated `currentDeviceState` into vendor ducking vector format
    5. Call `audioModuleClient.setAudioModuleParameter("ducking_vector", serialized_data)`
    6. Error handling & logging:
       - On success: log "Ducking applied to devices"
       - On `SERVICE_UNAVAILABLE`: log error, attempt reconnect to vendor module
       - Gracefully degrade if vendor unavailable (no exceptions thrown)
  - *Return*: void (all results logged internally; no error propagation to public method)

### 2. AudioModuleHalClient (HAL Bridge Class)

**Role**: Abstract AIDL communication with the vendor audio module; manages binder connection and method dispatch.

**State**:
- `vendorServiceConnection: android::hardware::Return<void>` — active binder connection to vendor service
- `isConnected: bool` — connection health status
- `vendorService: std::shared_ptr<IAudioControl>` — shared pointer to remote service proxy

**Public Methods**:
- `setAudioModuleParameter(parameterName: string, parameterValue: float): StatusCode`
  - *Precondition*: `isConnected == true`; `parameterName` is known (e.g., "balance", "fade", "ducking_level")
  - *Effect*: Serialize parameter; make remote call to vendor service's implementation method
  - *Return*: `OK` on success; `SERVICE_UNAVAILABLE` if not connected; `INVALID_ARGUMENT` if parameter unknown
  - *Error Handling*: If connection lost, attempt reconnect; if reconnect fails, return `SERVICE_UNAVAILABLE` and log error
- `isServiceAvailable(): bool`
  - *Return*: `true` if vendor service connection is alive and responsive; `false` if connection failed or timed out
- `waitForService(timeoutMs: int): bool` [async]
  - *Effect*: Block until vendor service is available (or timeout)
  - *Return*: `true` if service became available; `false` on timeout

**Internal Methods**:
- `_reconnectToService(): StatusCode` [private]
  - *Effect*: Attempt to re-establish connection to vendor service
  - *Return*: `OK` on success; `SERVICE_UNAVAILABLE` if vendor service not found

**Lifecycle**:
- Constructor: Initialize connection state (not connected until first method call or explicit `waitForService`)
- Destructor: Clean up binder connection, release service proxy

---

### 3. AudioGainCallbackHandler (Callback Manager Class)

**Role**: Manage gain-change listener registration and broadcast notifications.

**State**:
- `gainListeners: Map<ListenerId, IAudioGainCallback>` — registered gain-change notification handlers
- `currentDeviceGains: Map<DeviceAddress, AudioGainConfigInfo>` — current gain state per device

**Public Methods**:
- `registerListener(id: ListenerId, callback: IAudioGainCallback): void`
  - *Precondition*: `callback` is non-null; `id` is unique (or overwrites previous)
  - *Effect*: Store callback in `gainListeners` map
  - *Postcondition*: Listener will receive future `onGainChanged()` notifications
- `unregisterListener(id: ListenerId): void`
  - *Effect*: Remove listener from `gainListeners` map
- `notifyGainChanged(gains: AudioGainConfigInfo[]): void`
  - *Precondition*: Each `gains[i].device` matches `BUS<NN>_<USAGE>` pattern
  - *Effect*: Update `currentDeviceGains` map; invoke all listeners via `callback.onGainChanged(gains)`
  - *Validation*: Log warning for unrecognized device addresses; skip invalid entries (do not propagate to listeners)
  - *Postcondition*: All valid listeners have been notified (async OK)

**Lifecycle**:
- Constructor: Initialize empty listener map and gain state
- Destructor: Clear all listeners (no special cleanup if listeners are already destroyed)

---

## Data Structures (from AIDL spec)

### AudioGainConfigInfo

**Origin**: AIDL data type (consumed from `android.hardware.automotive.audiocontrol`)

**Fields**:
- `device: String` — Device address (e.g., `BUS00_MEDIA`)
  - *Validation Rule*: MUST match regex `BUS\d{2}_[A-Z_]+` (e.g., `BUS00_MEDIA`, `BUS02_NAV_GUIDANCE`)
  - *Rejection Behavior*: Out-of-pattern values → log warning, skip that entry
  - *Authorized Values*: See research.md confirmed vocabulary
- `gain: float` — Gain/volume level
  - *Range*: Typically `[-96.0, 0.0]` dB (vendor-specific); no range validation in HAL (deferred to vendor module)
- `masterGainIndexForSpeaker: Optional<int>` — Optional speaker-specific gain index
  - *Default*: null/unset

**State Transition**: AudioControl receives updated gains → updates internal `currentDeviceGains` → notifies all registered `AudioGainCallbackHandler` listeners → listeners may trigger audio framework policy updates.

---

### DuckingInfo

**Origin**: AIDL data type

**Fields**:
- `zoneId: int` — Audio zone ID
  - *Validation Rule*: MUST be 0 (per spec assumption: single-zone system)
  - *Out-of-Spec Behavior*: If `zoneId` != 0, log warning and skip that entry (per spec edge case)
- `deviceAddressesToDuck: List<String>` — Devices to apply ducking to
  - *Validation Rule*: Each address MUST match `BUS\d{2}_[A-Z_]+` pattern
  - *Rejection*: Out-of-pattern → log warning, skip entry
- `deviceAddressesToUnduck: List<String>` — Devices to remove ducking from
  - *Validation Rule*: Same as above
  - *Rejection*: Out-of-pattern → log warning, skip entry

**Effect on AudioControl State**:
1. AudioControl receives `onDevicesToDuckChange(duckingInfos[])` call
2. For each valid entry in `duckingInfos`:
   - For each device in `deviceAddressesToDuck`: update `currentDeviceState[device].isDucked = true`
   - For each device in `deviceAddressesToUnduck`: update `currentDeviceState[device].isDucked = false`
3. Serialize updated state into vendor-format parameters
4. Forward to `AudioModuleHalClient.setAudioModuleParameter(...)` with ducking vector

---

### MutingInfo

**Origin**: AIDL data type

**Fields**:
- `deviceAddressesToMute: List<String>` — Devices to mute
  - *Validation Rule*: Each address MUST match `BUS\d{2}_[A-Z_]+` pattern
  - *Rejection*: Out-of-pattern → log warning, skip entry
- `deviceAddressesToUnmute: List<String>` — Devices to unmute
  - *Validation Rule*: Same as above

**Effect on AudioControl State**: Similar to DuckingInfo; update `currentDeviceState[device].isMuted` map.

---

### AudioFocusChange

**Origin**: AIDL enum/structure (consumed from `android.hardware.automotive.audiocontrol`)

**Fields** (representative; consult AIDL spec for authoritative list):
- `focusChange: int` — Focus state change reason (e.g., AUDIOFOCUS_LOSS, AUDIOFOCUS_GAIN)
- `streamType: int` — Audio stream (e.g., STREAM_MUSIC, STREAM_VOICE_CALL)
- `externalFocusChange: bool` — Whether change was triggered externally

**Effect on AudioControl State**: 
- Update `currentAudioFocus`
- Notify all registered focus listeners with new state
- (May trigger ducking/muting orchestration if focus loss detected, handled by AudioControl business logic)

---

### FocusMetadata (Research Phase Addition)

**Origin**: Optional metadata accompaniment to `onAudioFocusChangeWithMetaData()`

**Fields** (typical; vendor-specific):
- `packageName: String` — App package requesting/losing focus
- `uid: int` — App UID
- `focusEntryIndex: int` — Order in focus queue
- Additional vendor-specific fields (e.g., priority, duration hint)

**Effect**: Logged for debugging; optionally forwarded to registered focus listeners for policy decisions.

---

## State Machines

### AudioControl Focus State Machine

```
Initial: No focus registered (or AUDIOFOCUS_LOSS)
         ↓
         on onAudioFocusChange/WithMetaData(AUDIOFOCUS_GAIN)
         ↓
Focused: APP_A has audio focus
         ↓ (on focus loss or competing app gains)
         on onAudioFocusChange(AUDIOFOCUS_LOSS)
         ↓
No Focus: Revert to initial state
```

**Transitions**:
- **GAIN** (entry): Notify listeners with new focus state; trigger optional ducking of lower-priority devices
- **LOSS** (exit): Notify listeners; undo ducking; restore normal audio levels
- **DUCK** (intermediate): Applied when competing focus detected; reduce gain on secondary devices

---

### AudioGainCallbackHandler Listener Lifecycle

```
Unregistered
    ↓ registerListener(id, callback)
Registered
    ↓ (on each notifyGainChanged call)
    ├→ Invoke callback.onGainChanged(gains)
    ↓
    ↓ unregisterListener(id)
Unregistered
    ↓
Destroyed
```

---

## Validation Rules Summary

| Entity | Field | Rule | Failure Action |
|--------|-------|------|-----------------|
| AudioGainConfigInfo | device | Match `BUS\d{2}_[A-Z_]+` | Log warning, skip entry |
| AudioGainConfigInfo | gain | No range check (vendor-deferred) | Accept all floats |
| AudioGainConfigInfo | masterGainIndex | Optional (nullable) | Allow null |
| DuckingInfo | zoneId | MUST be 0 | Log warning if != 0, skip entry |
| DuckingInfo | deviceAddresses* | Match `BUS\d{2}_[A-Z_]+` | Log warning, skip entry |
| MutingInfo | deviceAddresses* | Match `BUS\d{2}_[A-Z_]+` | Log warning, skip entry |
| AudioControl.setBalance | value | MUST be in `[-1.0, 1.0]` | Return `ILLEGAL_ARGUMENT` |
| AudioControl.setFade | value | MUST be in `[-1.0, 1.0]` | Return `ILLEGAL_ARGUMENT` |

---

## Key Dependencies & Relationships

```
AudioControl
├── owns: AudioModuleHalClient (HAL bridge)
├── owns: AudioGainCallbackHandler (gain listener manager)
├── contains: Map<ClientId, IFocusListener> (focus listeners)
├── contains: Map<DeviceAddress, DeviceState> (current device state)
└── uses: currentAudioFocus (AudioFocusChange state)

AudioModuleHalClient
└── communicates-with: Vendor audio module via AIDL (android.hardware.automotive.audiocontrol.IAudioControl)

AudioGainCallbackHandler
└── manages: Map<ListenerId, IAudioGainCallback> (gain listeners)
    └── notifies: Listeners on setAudioDeviceGainsChanged calls

(Consumed, not implemented by this feature)
├── IFocusListener — implemented by audio framework
├── IAudioGainCallback — implemented by audio framework
├── IAudioControl — AIDL interface definition
└── IModuleChangeCallback — implemented by audio framework (optional)
```

---

## Reference: Device Address Vocabulary (from research.md)

**Confirmed BUS<NN>_<USAGE> Addresses**:
- `BUS00_MEDIA` — Primary media playback
- `BUS01_SYS_NOTIFICATION` — System notifications
- `BUS02_NAV_GUIDANCE` — Navigation voice
- `BUS10_RADIO` — Radio/tuner
- `BUS11_ULTRASONIC` — Ultrasonic (e.g., parking sensors)
- `BUS12_COMMUNICATION` — Phone/calls
- [Extend per vendor audio_policy_configuration.xml]

**Validation Pattern**: All addresses must follow `BUS\d{2}_[A-Z_]+` (two digits + underscore + uppercase letters/underscores).

---

## Next Steps

- Phase 1 complete: data-model.md defined
- Proceed to quickstart.md (validation guide) and `/speckit.tasks` phase
