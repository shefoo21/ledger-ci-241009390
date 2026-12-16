#!/usr/bin/env bash

target_dir="${1:-batches}"
maintainer_id="241009390"
high_value_limit=500

if [[ ! -d "$target_dir" ]]; then
  printf 'Error: directory does not exist: %s\n' "$target_dir" >&2
  exit 1
fi

shopt -s nullglob
csv_files=("$target_dir"/*.csv)
has_csv_file=false

total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0
declare -A cat_tx cat_approved cat_issues

for file in "${csv_files[@]}"; do
  [[ -f "$file" ]] || continue
  has_csv_file=true

  if [[ ! -r "$file" ]]; then
    printf 'Error: cannot read CSV file: %s\n' "$file" >&2
    exit 1
  fi

  while IFS=, read -r tx_id category status amount || [[ -n "$tx_id$category$status$amount" ]]; do
    amount=${amount%$'\r'}
    if [[ -z "$category" || ! "$amount" =~ ^[0-9]+$ || ! "$amount" =~ [1-9] ]]; then
      printf 'Error: invalid category or amount in %s for transaction %s\n' "$file" "$tx_id" >&2
      exit 1
    fi

    # Treat amounts with leading zeros as decimal USD values.
    amount=$((10#$amount))
    (( total_tx += 1 ))
    cat_tx["$category"]=$(( ${cat_tx[$category]:-0} + 1 ))

    case "$status" in
      APPROVED)
        (( approved_volume += amount ))
        cat_approved["$category"]=$(( ${cat_approved[$category]:-0} + amount ))
        ;;
      FLAGGED|DECLINED)
        (( total_issues += 1 ))
        cat_issues["$category"]=$(( ${cat_issues[$category]:-0} + 1 ))
        ;;
    esac

    if (( amount > high_value_limit )); then
      (( high_value_tx += 1 ))
    fi
  done < "$file"
done

if [[ "$has_csv_file" == false ]]; then
  printf 'Error: no .csv files found in %s\n' "$target_dir" >&2
  exit 1
fi

printf '# Payment Ledger Audit Report\n'
printf -- '-Maintainer ID: %s\n' "$maintainer_id"
printf -- '-Total Transactions: %s\n' "$total_tx"
printf -- '-Approved Volume: $%s\n' "$approved_volume"
printf -- '-Flagged or Declined: %s\n' "$total_issues"
printf -- '-High-Value Transactions (>%s): %s\n' "$high_value_limit" "$high_value_tx"
printf '\n## Breakdown by Category\n'

if (( total_tx > 0 )); then
  printf '%s\n' "${!cat_tx[@]}" | LC_ALL=C sort | while IFS= read -r category; do
    issues=${cat_issues[$category]:-0}
    label='[CLEAR]'
    if (( issues > 0 )); then
      label='[REVIEW]'
    fi

    printf -- '-%s: %s transactions ($%s approved, %s issues) %s\n' \
      "$category" "${cat_tx[$category]}" "${cat_approved[$category]:-0}" "$issues" "$label"
  done
fi
CARD_NUMBER=4111-2222-3333-4444
