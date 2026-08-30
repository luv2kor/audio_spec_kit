
# Coverity Priority 3 Checks Documentation

## Revision History
- **CR-COVP3-V0.1 - 24.06.2024**: Initial version.
- **CR-COVP3-V0.1 - 01.07.2024**: Duplicates removed.

## Coverity Priority 3 Checks

- **COVP301**: Identify issues where an assignment operation does not return `*this`, potentially affecting chainability.
- **COVP302**: Highlight instances where large exception objects are caught by value, which can lead to performance degradation.
- **COVP303**:Detect functions that pass large objects by value, recommending pass-by-reference to avoid unnecessary copies.
- **COVP304**: Warn about calls to functions that are considered risky or unsafe, suggesting safer alternatives.
- **COVP305**: Find instances of sensitive data written in cleartext to files, posing a security risk.
- **COVP306**: Identify dead code guarded by variables that are declared as 'constant' but may not be truly constant.
- **COVP307**:Detect attempts to copy data into a fixed-size buffer, which could lead to buffer overflows.
- **COVP308**: Highlight classes that implement a copy constructor without a corresponding assignment operator, potentially causing unexpected behavior.
- **COVP309**: Identify unnecessary copy operations that could be replaced with moves to improve performance.
- **COVP310**: Find switch statements with dead default branches, indicating potential logic errors.
- **COVP311**:Detect extra arguments provided to printf-like functions that do not correspond to any format specifier.
- **COVP312**: Warn about the creation or use of insecure temporary files that could be exploited.
- **COVP313**: Identify missing assignment operators, which can lead to shallow copies or other issues.
- **COVP314**:Detect missing copy constructors, which can prevent objects from being copied correctly.
- **COVP315**: Highlight missing move assignment operators, potentially affecting performance or causing incorrect behavior during object moves.
- **COVP316**: Find resource leaks that occur along paths that throw exceptions, suggesting proper resource management.
- **COVP317**: Indicate violations of the Rule of Five, suggesting that if a class defines one of the special member functions, it should define all.
- **COVP318**: Indicate violations of the Rule of Three, suggesting that if a class requires a custom destructor, copy constructor, or copy assignment operator, it likely requires all three.
- **COVP319**: Warn about non-portable uses of the `sizeof` operator, which may lead to incorrect memory allocations or buffer sizes.
- **COVP320**:Detect time-of-check to time-of-use (TOCTOU) race conditions, which can lead to security vulnerabilities.
- **COVP321**: Identify unsafe uses of the assignment operator, which can lead to shallow copies, memory leaks, or other issues.
- **COVP322**: Find values that are computed but never used, indicating potential inefficiencies or logic errors.
- **COVP323**: Warn about the use of `auto` in a way that causes unnecessary copies, suggesting references or other alternatives.