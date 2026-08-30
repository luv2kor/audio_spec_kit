#!/bin/bash
################################################################################
# AudioControl HAL Unit Test - g++ Direct Compilation (Host-Based, Non-Aborting)
# 
# Purpose: Compile and execute unit tests using g++ directly
#          (standalone, no AOSP/Soong dependency)
#
# Compiler Flags:
#  g++ -std=c++17 -Wall -Wextra -Werror -pthread
#
# Features:
#  - Direct g++ compilation (no mm/Soong build system)
#  - Fast local build (~1-2 seconds per test)
#  - Non-aborting execution (continue on test failures)
#  - Ideal for rapid development iteration
#  - Color-coded console output
#  - Detailed test reports
#
# Usage:
#  $ chmod +x AudioControl_unit-test_g++_host_non-aborting.sh
#  $ ./AudioControl_unit-test_g++_host_non-aborting.sh
#  $ ./AudioControl_unit-test_g++_host_non-aborting.sh --filter "*Focus*"
#  $ ./AudioControl_unit-test_g++_host_non-aborting.sh --filter "*Ducking*" --verbose
#
# Exit Code:
#  0 = All tests passed
#  1 = Some tests failed
#
# Prerequisites:
#  - g++ compiler installed
#  - GTest library (libgtest-dev)
#  - GMock library (libgmock-dev)
#  
#  Ubuntu installation:
#    sudo apt-get install build-essential libgtest-dev libgmock-dev
#
################################################################################

set -o pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# ============================================================================
# Configuration
# ============================================================================

COMPILER="g++"
CXXFLAGS="-std=c++17 -Wall -Wextra -Werror -pthread -g"
INCLUDES="-I. -I/usr/include/gtest -I/usr/include/gmock"
LIBS="-L/usr/lib/x86_64-linux-gnu -lgtest -lgtest_main -lgmock"

BUILD_DIR="build_g++"
TEST_REPORT="/tmp/audiocontrol_g++_test_report.txt"
FAILED_TESTS_LOG="/tmp/audiocontrol_g++_failed_tests.txt"

# Test suites to compile and run
declare -A TEST_SOURCES=(
  [AudioControl_test]="src/AudioControl.cpp:test/AudioControl_test.cpp"
  [AudioModuleHalClient_test]="src/AudioModuleHalClient.cpp:test/AudioModuleHalClient_test.cpp"
  [AudioGainCallbackHandler_test]="src/AudioGainCallbackHandler.cpp:test/AudioGainCallbackHandler_test.cpp"
)

# Counters
TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0
COMPILE_FAILURES=0
TEST_SUITES_RUN=0

# ============================================================================
# Helper Functions
# ============================================================================

log_info() {
  echo -e "${BLUE}[INFO]${NC} $1"
}

log_pass() {
  echo -e "${GREEN}[PASS]${NC} $1"
}

log_fail() {
  echo -e "${RED}[FAIL]${NC} $1"
}

log_warn() {
  echo -e "${YELLOW}[WARN]${NC} $1"
}

print_header() {
  echo ""
  echo "================================================================================"
  echo "  $1"
  echo "================================================================================"
  echo ""
}

print_summary() {
  echo ""
  echo "================================================================================"
  echo "  TEST SUMMARY"
  echo "================================================================================"
  echo "Test Suites Compiled: $((${#TEST_SOURCES[@]} - COMPILE_FAILURES))"
  echo "Test Suites Run:      $TEST_SUITES_RUN"
  echo "Total Tests:          $TOTAL_TESTS"
  echo "Passed:               ${GREEN}$PASSED_TESTS${NC}"
  echo "Failed:               ${RED}$FAILED_TESTS${NC}"
  if [ $TOTAL_TESTS -gt 0 ]; then
    PASS_RATE=$(awk "BEGIN {printf \"%.1f\", ($PASSED_TESTS/$TOTAL_TESTS)*100}")
    echo "Pass Rate:            $PASS_RATE%"
  fi
  echo "================================================================================"
  echo ""
}

# ============================================================================
# Phase 1: Dependency Check
# ============================================================================

check_dependencies() {
  print_header "PHASE 0: Checking Dependencies"
  
  local all_ok=true
  
  # Check g++ compiler
  if command -v $COMPILER &> /dev/null; then
    VERSION=$($COMPILER --version | head -1)
    log_pass "Compiler found: $VERSION"
  else
    log_fail "g++ compiler not found. Install with: sudo apt-get install build-essential"
    all_ok=false
  fi
  
  # Check GTest
  if pkg-config --exists gtest 2>/dev/null; then
    log_pass "GTest library found"
  else
    log_warn "GTest not found. Install with: sudo apt-get install libgtest-dev"
    all_ok=false
  fi
  
  # Check GMock
  if pkg-config --exists gmock 2>/dev/null; then
    log_pass "GMock library found"
  else
    log_warn "GMock not found. Install with: sudo apt-get install libgmock-dev"
    all_ok=false
  fi
  
  if [ "$all_ok" = false ]; then
    log_fail "Some dependencies are missing"
    return 1
  fi
  
  return 0
}

# ============================================================================
# Phase 2: Compilation
# ============================================================================

compile_test_suite() {
  local test_name=$1
  local source_pairs=$2
  
  log_info "Compiling $test_name..."
  
  # Parse source pairs (format: file1.cpp:file2.cpp)
  local IFS=':' read -ra FILES <<< "$source_pairs"
  
  # Check if all source files exist
  for file in "${FILES[@]}"; do
    if [ ! -f "$file" ]; then
      log_fail "Source file not found: $file"
      return 1
    fi
  done
  
  # Compile
  local compile_cmd="$COMPILER $CXXFLAGS $INCLUDES ${FILES[@]} $LIBS -o $BUILD_DIR/$test_name"
  
  if eval "$compile_cmd" 2>&1 | tee -a "$TEST_REPORT"; then
    log_pass "$test_name compiled successfully"
    return 0
  else
    log_fail "$test_name compilation failed"
    COMPILE_FAILURES=$((COMPILE_FAILURES + 1))
    return 1
  fi
}

compile_all_tests() {
  print_header "PHASE 1: Compiling Tests (g++ -std=c++17 -Wall -Wextra -Werror -pthread)"
  
  echo "Compiler: $COMPILER" >> "$TEST_REPORT"
  echo "Flags: $CXXFLAGS" >> "$TEST_REPORT"
  echo "Includes: $INCLUDES" >> "$TEST_REPORT"
  echo "Libraries: $LIBS" >> "$TEST_REPORT"
  echo "Date: $(date)" >> "$TEST_REPORT"
  echo "" >> "$TEST_REPORT"
  
  log_info "Compiler: $COMPILER"
  log_info "Flags: $CXXFLAGS"
  log_info "Build Directory: $BUILD_DIR"
  echo ""
  
  mkdir -p "$BUILD_DIR"
  
  # Compile each test
  local compile_success=true
  for test_name in "${!TEST_SOURCES[@]}"; do
    if ! compile_test_suite "$test_name" "${TEST_SOURCES[$test_name]}"; then
      compile_success=false
    fi
  done
  
  if [ "$compile_success" = false ] && [ $COMPILE_FAILURES -eq ${#TEST_SOURCES[@]} ]; then
    log_fail "All compilations failed"
    return 1
  fi
  
  return 0
}

# ============================================================================
# Phase 3: Test Execution
# ============================================================================

run_test_suite() {
  local test_name=$1
  local test_binary=$2
  local filter=$3
  
  log_info "Running $test_name..."
  
  # Check if binary exists
  if [ ! -f "$test_binary" ]; then
    log_fail "$test_binary not found"
    return 1
  fi
  
  # Run test with optional filter
  local test_output
  local test_exit_code
  
  if [ -z "$filter" ]; then
    test_output=$("$test_binary" 2>&1)
    test_exit_code=$?
  else
    test_output=$("$test_binary" --gtest_filter="$filter" 2>&1)
    test_exit_code=$?
  fi
  
  # Log output to report
  echo "" >> "$TEST_REPORT"
  echo "==================== $test_name ====================" >> "$TEST_REPORT"
  echo "$test_output" >> "$TEST_REPORT"
  echo "" >> "$TEST_REPORT"
  
  # Parse results (GTest output format)
  local passed=$(echo "$test_output" | grep -oP '\[       OK \]' | wc -l)
  local failed=$(echo "$test_output" | grep -oP '\[  FAILED  \]' | wc -l)
  
  # Update global counters
  PASSED_TESTS=$((PASSED_TESTS + passed))
  FAILED_TESTS=$((FAILED_TESTS + failed))
  TOTAL_TESTS=$((TOTAL_TESTS + passed + failed))
  TEST_SUITES_RUN=$((TEST_SUITES_RUN + 1))
  
  # Display results
  if [ $test_exit_code -eq 0 ]; then
    log_pass "$test_name: $passed/$((passed + failed)) tests passed"
    return 0
  else
    log_fail "$test_name: $failed tests failed (Exit code: $test_exit_code)"
    # Log failed test names
    echo "$test_name:" >> "$FAILED_TESTS_LOG"
    echo "$test_output" | grep "FAILED" >> "$FAILED_TESTS_LOG"
    return 1
  fi
}

run_all_tests() {
  print_header "PHASE 2: Running Test Suites (Non-Aborting)"
  
  local overall_status=0
  
  # Run each test suite (continue on failure)
  for test_name in "${!TEST_SOURCES[@]}"; do
    if [ -f "$BUILD_DIR/$test_name" ]; then
      if ! run_test_suite "$test_name" "$BUILD_DIR/$test_name" "${TEST_FILTER:-}"; then
        overall_status=1
      fi
      # Continue even if failed (non-aborting)
    else
      log_warn "Skipping $test_name (binary not found)"
    fi
  done
  
  return $overall_status
}

# ============================================================================
# Phase 4: Reporting
# ============================================================================

generate_report() {
  print_header "PHASE 3: Test Report"
  
  print_summary
  
  # Show failed tests if any
  if [ $FAILED_TESTS -gt 0 ] && [ -f "$FAILED_TESTS_LOG" ] && [ -s "$FAILED_TESTS_LOG" ]; then
    print_header "Failed Test Details"
    cat "$FAILED_TESTS_LOG"
  fi
  
  # Write end time
  echo "" >> "$TEST_REPORT"
  echo "End Time: $(date)" >> "$TEST_REPORT"
  
  log_info "Full test report: $TEST_REPORT"
}

# ============================================================================
# Main Orchestration
# ============================================================================

main() {
  print_header "AudioControl HAL - g++ Direct Compilation (Non-Aborting)"
  
  # Initialize logs
  > "$TEST_REPORT"
  > "$FAILED_TESTS_LOG"
  
  # Phase 0: Check dependencies
  if ! check_dependencies; then
    log_fail "Dependency check failed"
    return 1
  fi
  
  # Phase 1: Compile all tests
  if ! compile_all_tests; then
    if [ $COMPILE_FAILURES -eq ${#TEST_SOURCES[@]} ]; then
      log_fail "Compilation phase failed (all tests failed)"
      return 1
    else
      log_warn "Some tests failed to compile (will run successful ones)"
    fi
  fi
  
  # Phase 2: Run all tests (non-aborting)
  local test_status=0
  if ! run_all_tests; then
    test_status=1
  fi
  
  # Phase 3: Generate report
  generate_report
  
  # Phase 4: Return status
  if [ $test_status -eq 0 ] && [ $FAILED_TESTS -eq 0 ]; then
    log_pass "All tests passed! ✅"
    return 0
  else
    log_fail "Some tests failed! ❌"
    return 1
  fi
}

# ============================================================================
# Argument Parsing
# ============================================================================

VERBOSE=false
TEST_FILTER=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --verbose)
      VERBOSE=true
      shift
      ;;
    --filter)
      TEST_FILTER="$2"
      shift 2
      ;;
    --help)
      cat << EOF
Usage: $0 [OPTIONS]

AudioControl HAL Unit Test - g++ Direct Compilation

Options:
  --filter PATTERN   Run only tests matching PATTERN (e.g., '*FocusListener*')
  --verbose          Show verbose output
  --help             Display this help message

Examples:
  $0                                    # Run all tests
  $0 --filter '*Focus*'                 # Run focus-related tests
  $0 --filter '*Ducking*' --verbose     # Verbose ducking tests

Prerequisites:
  sudo apt-get install build-essential libgtest-dev libgmock-dev

EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $1"
      echo "Use --help for usage information"
      exit 1
      ;;
  esac
done

# ============================================================================
# Script Entry Point
# ============================================================================

main
exit $?
