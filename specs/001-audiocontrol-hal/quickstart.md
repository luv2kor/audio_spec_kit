# Quickstart & Validation Guide: AudioControl HAL Implementation (Phase 1)

**Date**: 2026-08-14 | **Feature**: [spec.md](./spec.md) | **Plan**: [plan.md](./plan.md)

**Purpose**: Provide runnable end-to-end validation scenarios that prove the AudioControl HAL feature works correctly. Each scenario includes setup, execution, and expected outcomes.

---

## Scenario 1: Focus Registration & Notification

**Priority**: P1 (foundational — all other scenarios depend on focus working)

**Feature**: User Story 1 — Audio Focus Registration & Notification

**Prerequisites**:
- AudioControl HAL service built and deployed to test device
- GTest framework linked; test harness executable available
- Mock `IFocusListener` implementation available in test fixtures

**Setup**:
```bash
# Build AudioControl HAL with test support
cd vendor/bosch/hardware/audio/audiocontrol/
mm -j4  # or mma for tests

# Push test binaries to device (if cross-compiled)
adb push out/target/product/[device]/system/lib/libbosch_audiocontrol_hal.so /system/lib/
adb push out/target/product/[device]/data/nativetest/audiocontrol_test /data/local/tmp/

# Optionally, start HAL service in background
adb shell /system/bin/audiocontrol-bosch &
```

**Execution**:
```bash
# Run focus registration test suite
adb shell /data/local/tmp/audiocontrol_test \
  --gtest_filter='AudioControl.RegisterFocusListener_*' \
  --gtest_output=xml:/data/local/tmp/test_results.xml

# Retrieve results
adb pull /data/local/tmp/test_results.xml ./
```

**Test Cases**:
1. **RegisterFocusListener_SingleListener_Success**
   - Action: Create mock `IFocusListener`, call `registerFocusListener(listener)`
   - Assertion: Listener stored successfully; no error returned
   - Expected Outcome: PASS — listener is ready to receive notifications

2. **RegisterFocusListener_MultipleListeners_AllStored**
   - Action: Register 3 distinct listeners sequentially
   - Assertion: All 3 stored; iteration over listener map returns 3 entries
   - Expected Outcome: PASS — multiple listeners coexist without conflict

3. **OnAudioFocusChange_SingleListener_NotificationReceived**
   - Action: Register listener; call `onAudioFocusChange(focusChange)` with AUDIOFOCUS_GAIN
   - Assertion: Mock listener's callback invoked with correct focusChange state
   - Expected Outcome: PASS — listener notified immediately

4. **OnAudioFocusChangeWithMetaData_MetadataForwarded**
   - Action: Register listener; call `onAudioFocusChangeWithMetaData(focusChange, metadata)` with app package metadata
   - Assertion: Mock listener callback receives both focusChange and metadata
   - Expected Outcome: PASS — metadata preserved and forwarded

5. **OnAudioFocusChange_Deprecated_BackwardCompatibility**
   - Action: Register listener; call deprecated `onAudioFocusChange()` (not `WithMetaData`)
   - Assertion: Listener still invoked (no crash); metadata field is null/default
   - Expected Outcome: PASS — deprecated method accepted and processed

**Acceptance Criteria**:
- ✅ All 5 test cases pass
- ✅ No segfaults or memory leaks (run under ASAN if available)
- ✅ Execution time <1 second per test case
- ✅ Test output contains no ERROR or FATAL log lines (WARN/INFO OK)

**Validation Output**:
```
[==========] 5 tests from AudioControl
[----------] 5 tests from AudioControl
[ RUN      ] AudioControl.RegisterFocusListener_SingleListener_Success
[       OK ] AudioControl.RegisterFocusListener_SingleListener_Success (25 ms)
[ RUN      ] AudioControl.RegisterFocusListener_MultipleListeners_AllStored
[       OK ] AudioControl.RegisterFocusListener_MultipleListeners_AllStored (35 ms)
[ RUN      ] AudioControl.OnAudioFocusChange_SingleListener_NotificationReceived
[       OK ] AudioControl.OnAudioFocusChange_SingleListener_NotificationReceived (15 ms)
[ RUN      ] AudioControl.OnAudioFocusChangeWithMetaData_MetadataForwarded
[       OK ] AudioControl.OnAudioFocusChangeWithMetaData_MetadataForwarded (20 ms)
[ RUN      ] AudioControl.OnAudioFocusChange_Deprecated_BackwardCompatibility
[       OK ] AudioControl.OnAudioFocusChange_Deprecated_BackwardCompatibility (18 ms)
[----------] 5 tests from AudioControl (113 ms total)
[==========] 5 tests passed, 0 failed
```

---

## Scenario 2: Bidirectional Gain Synchronization

**Priority**: P1 (essential for audio volume correctness)

**Feature**: User Story 2 — Bidirectional Gain Synchronization

**Prerequisites**:
- AudioControl + AudioGainCallbackHandler built
- Mock `IAudioGainCallback` implementations in test fixtures
- Test device with audio routing table (audio_policy_configuration.xml) present

**Setup**:
```bash
# Same as Scenario 1; tests are in the same binary

# Verify device addresses are available (from audio_policy_configuration.xml)
adb shell grep -i "BUS0" /etc/audio_policy_configuration.xml
```

**Execution**:
```bash
adb shell /data/local/tmp/audiocontrol_test \
  --gtest_filter='AudioGainCallbackHandler.*' \
  --gtest_output=xml:/data/local/tmp/gain_test_results.xml
```

**Test Cases**:
1. **RegisterListener_CallbackStored**
   - Action: Create mock `IAudioGainCallback`; call `registerListener(id, callback)`
   - Assertion: Callback stored in handler's listener map
   - Expected Outcome: PASS

2. **SetAudioDeviceGainsChanged_ValidDevices_AllListenersNotified**
   - Action: Register 2 callbacks; call `setAudioDeviceGainsChanged([BUS00_MEDIA, BUS01_SYS_NOTIFICATION])` with gain values
   - Assertion: Both callbacks invoked with correct AudioGainConfigInfo values; device addresses match input
   - Expected Outcome: PASS — all listeners notified

3. **SetAudioDeviceGainsChanged_InvalidDeviceAddress_SkippedWithWarning**
   - Action: Call `setAudioDeviceGainsChanged([BUS00_MEDIA, INVALID_ADDRESS, BUS01_SYS_NOTIFICATION])`
   - Assertion: Valid devices forwarded to listeners; INVALID_ADDRESS logged as warning and skipped; no callback receives INVALID_ADDRESS
   - Expected Outcome: PASS — invalid entries filtered; valid entries still processed

4. **SetAudioDeviceGainsChanged_NoListeners_NoError**
   - Action: Call `setAudioDeviceGainsChanged([...])` with no registered listeners
   - Assertion: No crash; method returns successfully
   - Expected Outcome: PASS

5. **UnregisterListener_NoLongerNotified**
   - Action: Register callback, call `setAudioDeviceGainsChanged(gains)` (assert notified), then `unregisterListener(id)`, call `setAudioDeviceGainsChanged(gains)` again
   - Assertion: Callback invoked only once (first call); second call does not trigger callback
   - Expected Outcome: PASS

**Acceptance Criteria**:
- ✅ All 5 test cases pass
- ✅ Gain values accurately preserved and forwarded (no truncation/overflow)
- ✅ Device address validation working: invalid addresses logged, not propagated
- ✅ Performance: <50ms for 10 listeners + 10 devices update

**Validation Output**:
```
[==========] 5 tests from AudioGainCallbackHandler
[ RUN      ] AudioGainCallbackHandler.RegisterListener_CallbackStored
[       OK ] AudioGainCallbackHandler.RegisterListener_CallbackStored (10 ms)
...
[==========] 5 tests passed, 0 failed
```

---

## Scenario 3: Ducking & Muting Orchestration

**Priority**: P2 (builds on focus + gain; critical for relative volume control)

**Feature**: User Story 3 — Ducking & Muting Orchestration

**Prerequisites**:
- Scenarios 1 & 2 passing
- AudioModuleHalClient mock/stub available for testing
- Test fixtures include DuckingInfo/MutingInfo with real BUS addresses

**Setup**:
```bash
# Same test binary; filter on ducking tests
# Ensure audio_policy_configuration.xml on device has BUS addresses

# Optionally inspect device state before test
adb shell dumpsys audio_policy | grep -i "bus\|device"
```

**Execution**:
```bash
adb shell /data/local/tmp/audiocontrol_test \
  --gtest_filter='AudioControl.*Duck*' \
  --gtest_output=xml:/data/local/tmp/duck_test_results.xml

adb shell /data/local/tmp/audiocontrol_test \
  --gtest_filter='AudioControl.*Mute*' \
  --gtest_output=xml:/data/local/tmp/mute_test_results.xml
```

**Test Cases**:

### Ducking Tests
1. **OnDevicesToDuckChange_ValidDuckingInfo_DeviceStateMapped**
   - Action: Call `onDevicesToDuckChange([DuckingInfo{zoneId=0, deviceAddressesToDuck=[BUS00_MEDIA], deviceAddressesToUnduck=[]}])`
   - Assertion: `currentDeviceState[BUS00_MEDIA].isDucked == true`; HAL bridge method invoked with serialized parameter
   - Expected Outcome: PASS

2. **OnDevicesToDuckChange_MultipleDevices_AllDucked**
   - Action: Call with `deviceAddressesToDuck=[BUS00_MEDIA, BUS01_SYS_NOTIFICATION]`
   - Assertion: Both devices marked as ducked; vendor module receives both in ducking vector
   - Expected Outcome: PASS

3. **OnDevicesToDuckChange_Unduck_StateClearedAndForwarded**
   - Action: (1) Duck BUS00_MEDIA, (2) call `onDevicesToDuckChange({..., deviceAddressesToUnduck=[BUS00_MEDIA]})`
   - Assertion: `currentDeviceState[BUS00_MEDIA].isDucked == false`; vendor module receives unduck directive
   - Expected Outcome: PASS

4. **OnDevicesToDuckChange_ZoneIdNot0_SkippedWithWarning**
   - Action: Call `onDevicesToDuckChange([DuckingInfo{zoneId=1, deviceAddressesToDuck=[BUS00_MEDIA]}])`
   - Assertion: Entry with zoneId=1 skipped (no device state updated); warning logged
   - Expected Outcome: PASS

5. **OnDevicesToDuckChange_InvalidDeviceAddress_SkippedWithWarning**
   - Action: Call with `deviceAddressesToDuck=[BUS00_MEDIA, INVALID_ADDR]`
   - Assertion: BUS00_MEDIA ducked; INVALID_ADDR skipped and logged as warning
   - Expected Outcome: PASS

### Muting Tests (similar structure)
6. **OnDevicesToMuteChange_ValidMutingInfo_DeviceStateMapped**
   - Action: Call `onDevicesToMuteChange([MutingInfo{deviceAddressesToMute=[BUS00_MEDIA]}])`
   - Assertion: `currentDeviceState[BUS00_MEDIA].isMuted == true`
   - Expected Outcome: PASS

7. **OnDevicesToMuteChange_Unmute_StateCleared**
   - Action: Mute BUS00_MEDIA, then unmute via `deviceAddressesToUnmute`
   - Assertion: `currentDeviceState[BUS00_MEDIA].isMuted == false`
   - Expected Outcome: PASS

**Acceptance Criteria**:
- ✅ All 7 test cases pass
- ✅ Device state map correctly reflects duck/mute status
- ✅ Vendor module communication (mocked) receives correct parameter payloads
- ✅ Invalid addresses logged but not propagated
- ✅ zoneId != 0 handled gracefully (skipped, not fatal)

---

## Scenario 4: Balance, Fade & Module Change Control

**Priority**: P3 (non-critical; lower frequency)

**Feature**: User Story 4 — Balance, Fade & Module Change Control

**Setup**: Same as previous scenarios

**Execution**:
```bash
adb shell /data/local/tmp/audiocontrol_test \
  --gtest_filter='AudioControl.SetBalance*' \
  --gtest_filter='AudioControl.SetFade*' \
  --gtest_filter='AudioControl.ModuleChangeCallback*'
```

**Test Cases**:
1. **SetBalanceTowardRight_ValidValue_Forwarded**
   - Action: Call `setBalanceTowardRight(0.5)` (center-right)
   - Assertion: Returns OK; vendor module receives "balance" parameter with value 0.5
   - Expected Outcome: PASS

2. **SetBalanceTowardRight_EdgeCases_AllValid**
   - Action: Call with values `-1.0, -0.5, 0.0, 0.5, 1.0`
   - Assertion: All return OK; all forwarded correctly
   - Expected Outcome: PASS

3. **SetBalanceTowardRight_OutOfRange_Rejected**
   - Action: Call with `-1.1, 1.1, -100.0, 100.0`
   - Assertion: All return `ILLEGAL_ARGUMENT`; nothing forwarded to vendor
   - Expected Outcome: PASS

4. **SetFadeTowardFront_ValidValue_Forwarded** (similar to #1)
   - Expected Outcome: PASS

5. **SetFadeTowardFront_OutOfRange_Rejected** (similar to #3)
   - Expected Outcome: PASS

6. **SetModuleChangeCallback_Registered**
   - Action: Create mock `IModuleChangeCallback`; call `setModuleChangeCallback(callback)`
   - Assertion: Callback stored; can be retrieved
   - Expected Outcome: PASS

7. **ClearModuleChangeCallback_Cleared**
   - Action: Set callback, call `clearModuleChangeCallback()`
   - Assertion: Callback removed; no further invocations occur on module changes
   - Expected Outcome: PASS

**Acceptance Criteria**:
- ✅ All 7 test cases pass
- ✅ Balance/fade range validation enforced: `[-1.0, 1.0]` only
- ✅ Out-of-range calls return `ILLEGAL_ARGUMENT` and do NOT forward to vendor
- ✅ Module callback lifecycle managed correctly (set/clear without leaks)

---

## Integration Validation (End-to-End)

**Scenario**: Full audio focus → gain → ducking → balance chain

**Setup**:
```bash
# All previous scenarios must pass first
# Start HAL service on device (not in test mode)
adb shell /system/bin/audiocontrol-bosch &

# Create a test app that:
# 1. Requests audio focus (simulates framework calling AudioControl)
# 2. Updates gain levels
# 3. Triggers ducking
# 4. Changes balance
```

**Execution**:
```bash
# Run high-level integration test
adb shell /data/local/tmp/audiocontrol_integration_test

# Capture HAL logs
adb logcat | grep audiocontrol-bosch
```

**Expected Flow**:
1. App requests focus → HAL notifies listeners → "FOCUS_GAINED" logged
2. Framework updates gain → HAL broadcasts to gain callbacks → "GAIN_UPDATED" logged
3. New app starts (competing focus) → HAL ducks media → "DEVICES_DUCKED" logged
4. App calls setBalance → HAL forwards to vendor → "BALANCE_SET" logged
5. App releases focus → HAL unducts → "DEVICES_UNDUCKED" logged

**Success Criteria**:
- ✅ No crashes or deadlocks
- ✅ All expected log messages appear in order
- ✅ Audio playback exhibits correct ducking/balance behavior (subjective listening test)
- ✅ Total latency (focus → notification → ducking) < 10ms (measured if timing instrumentation added)

---

## Quick Reference: Test Execution Commands

```bash
# Run all AudioControl tests
adb shell /data/local/tmp/audiocontrol_test --gtest_filter='AudioControl.*'

# Run specific test class
adb shell /data/local/tmp/audiocontrol_test --gtest_filter='AudioGainCallbackHandler.*'

# Run with verbose output and XML report
adb shell /data/local/tmp/audiocontrol_test \
  --gtest_filter='*' \
  --gtest_output=xml:/data/local/tmp/results.xml \
  --gtest_print_time=1

# Retrieve and view results
adb pull /data/local/tmp/results.xml ./
cat results.xml | grep -E '<testcase|<failure'
```

---

## Next Steps

- Complete Scenario 1–4 validations: confirm all test cases pass
- Integration validation: run end-to-end flow on device
- Proceed to `/speckit.tasks` for task decomposition
