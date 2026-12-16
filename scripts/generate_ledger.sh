#!/usr/bin/env bash
CARD_NUMBER=TEST-SECRET-123

MAINTAINER_ID="241009230"
HIGH_VALUE_LIMIT=500

TARGET_DIR="${1:-batches}"

if [[ ! -d "$TARGET_DIR" ]]; then
    echo "Error: Directory not found"
    exit 1
fi

shopt -s nullglob
files=("$TARGET_DIR"/*.csv)

if [[ ${#files[@]} -eq 0 ]]; then
    echo "Error: No CSV files found"
    exit 1
fi

total_transactions=0
approved_volume=0
issues=0
high_value_count=0

declare -A cat_count
declare -A cat_approved
declare -A cat_issues

for file in "${files[@]}"; do

    while IFS=, read -r tx_id category status amount; do

        [[ "$tx_id" == "TX_ID" ]] && continue
        [[ -z "$tx_id" ]] && continue

        ((total_transactions++))

        cat_count["$category"]=$(( ${cat_count["$category"]:-0} + 1 ))

        if [[ "$status" == "APPROVED" ]]; then
            approved_volume=$((approved_volume + amount))
            cat_approved["$category"]=$(( ${cat_approved["$category"]:-0} + amount ))

        elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
            ((issues++))
            cat_issues["$category"]=$(( ${cat_issues["$category"]:-0} + 1 ))
        fi

        if (( amount > HIGH_VALUE_LIMIT )); then
            ((high_value_count++))
        fi

    done < "$file"

done

{
    echo "# Payment Ledger Audit Report"
    echo "-Maintainer ID: $MAINTAINER_ID"
    echo "-Total Transactions: $total_transactions"
    echo "-Approved Volume: \$$approved_volume"
    echo "-Flagged or Declined: $issues"
    echo "-High Value Transactions (>$HIGH_VALUE_LIMIT): $high_value_count"
    echo
    echo "## Breakdown by Category"

    for category in $(printf '%s\n' "${!cat_count[@]}" | sort); do

        count=${cat_count["$category"]}
        approved=${cat_approved["$category"]:-0}
        cat_issue=${cat_issues["$category"]:-0}

        if (( cat_issue > 0 )); then
            result="REVIEW"
        else
            result="CLEAR"
        fi

        echo "-$category: $count transactions (\$$approved approved, $cat_issue issues) [$result]"

    done

} > REPORT.md

echo "Report generated successfully: REPORT.md"
