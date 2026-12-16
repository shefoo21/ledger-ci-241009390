#!/usr/bin/env bash

failures=0

check_structure() {
  local directory

  printf '%s\n' 'Phase 1 - Structure validation'
  for directory in batches scripts tests/sample_batches; do
    if [[ ! -d "$directory" ]]; then
      printf 'Error: missing directory %s\n' "$directory" >&2
      (( failures += 1 ))
    fi
  done

  if [[ ! -f tests/expected_output.txt || ! -s tests/expected_output.txt ]]; then
    printf '%s\n' 'Error: missing or empty file tests/expected_output.txt' >&2
    (( failures += 1 ))
  fi
}

check_scripts() {
  local script first_line

  printf '%s\n' 'Phase 2 - Script hygiene and syntax'
  if [[ ! -f scripts/generate_ledger.sh ]]; then
    printf '%s\n' 'Error: missing file scripts/generate_ledger.sh' >&2
    (( failures += 1 ))
  fi

  for script in scripts/*.sh; do
    [[ -f "$script" ]] || continue
    first_line=''
    IFS= read -r first_line < "$script"

    if [[ "$first_line" != '#!/usr/bin/env bash' && "$first_line" != '#!/bin/bash' ]]; then
      printf 'Error: invalid shebang in %s\n' "$script" >&2
      (( failures += 1 ))
    fi

    if [[ ! -x "$script" ]]; then
      printf 'Error: script is not executable: %s\n' "$script" >&2
      (( failures += 1 ))
    fi

    if ! bash -n "$script"; then
      printf 'Error: Bash syntax check failed for %s\n' "$script" >&2
      (( failures += 1 ))
    fi
  done
}

check_secrets() {
  local grep_status

  printf '%s\n' 'Phase 3 - Secret scanning'
  if grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER|CVV|SECRET_KEY=' batches/ scripts/; then
    printf '%s\n' 'Error: prohibited secret pattern found' >&2
    (( failures += 1 ))
  else
    grep_status=$?
    if (( grep_status != 1 )); then
      printf 'Error: secret scan could not complete (grep exit %s)\n' "$grep_status" >&2
      (( failures += 1 ))
    fi
  fi
}

check_batches() {
  local file row row_number tx_id category status amount extra reason

  printf '%s\n' 'Phase 4 - CSV schema validation'
  for file in batches/*.csv; do
    if [[ ! -f "$file" || ! -s "$file" || ! -r "$file" ]]; then
      printf 'Error: CSV file is missing, empty, or unreadable: %s\n' "$file" >&2
      (( failures += 1 ))
      continue
    fi

    row_number=0
    # Keep the original row so a trailing empty fifth column is detectable.
    while IFS= read -r row || [[ -n "$row" ]]; do
      (( row_number += 1 ))
      row=${row%$'\r'}
      IFS=, read -r tx_id category status amount extra <<< "$row"

      reason=''
      if [[ ${row//[^,]/} != ',,,' || -n "$extra" ]]; then
        reason='expected exactly four comma-separated columns'
      elif [[ -z "$tx_id" || -z "$category" ]]; then
        reason='transaction ID and category must be non-empty'
      elif [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        reason='status must be APPROVED, DECLINED, or FLAGGED'
      elif [[ ! "$amount" =~ ^[0-9]+$ || ! "$amount" =~ [1-9] ]]; then
        reason='amount must be a positive integer'
      fi

      if [[ -n "$reason" ]]; then
        printf 'Error: %s:%s: %s\n' "$file" "$row_number" "$reason" >&2
        (( failures += 1 ))
      fi
    done < "$file"
  done
}

check_functional_test() {
  printf '%s\n' 'Phase 5 - Automated functional test'
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    printf '%s\n' 'Functional test passed.'
  else
    printf '%s\n' 'Error: generated sample report differs from expected output' >&2
    (( failures += 1 ))
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  printf '%s\n' 'RESULT: ALL CHECKS PASSED!'
  exit 0
fi

printf 'RESULT: %s CHECK(S) FAILED!\n' "$failures" >&2
exit 1
