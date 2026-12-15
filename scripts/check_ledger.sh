#!/usr/bin/env bash

failures=0

check_structure() {
    echo "[PHASE 1] Structure Check"

    for dir in batches scripts tests/sample_batches; do
        if [[ -d "$dir" ]]; then
            echo "PASS: $dir"
        else
            echo "FAIL: $dir"
            ((failures++))
        fi
    done

    if [[ -f tests/expected_output.txt ]]; then
        echo "PASS: expected_output.txt"
    else
        echo "FAIL: expected_output.txt"
        ((failures++))
    fi
}

check_scripts() {
    echo "[PHASE 2] Script Hygiene & Syntax"

    for script in scripts/*.sh; do
        [[ -f "$script" ]] || continue

        first_line=$(head -n 1 "$script")

        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            echo "PASS: Shebang $script"
        else
            echo "FAIL: Shebang $script"
            ((failures++))
        fi

        if [[ -x "$script" ]]; then
            echo "PASS: Executable $script"
        else
            echo "FAIL: Executable $script"
            ((failures++))
        fi

        if bash -n "$script"; then
            echo "PASS: Syntax $script"
        else
            echo "FAIL: Syntax $script"
            ((failures++))
        fi
    done
}

check_secrets() {
    echo "[PHASE 3] Secret Scan"

    if grep -RniE 'CARD_NUMBER|CVV|SECRET_KEY' batches scripts/ \
        --exclude=check_ledger.sh; then
        echo "FAIL: Secret detected"
        ((failures++))
    else
        echo "PASS: No secrets detected"
    fi
}

check_batches() {
    echo "[PHASE 4] CSV Schema Validation"

    shopt -s nullglob
    files=(batches/*.csv)

    if [[ ${#files[@]} -eq 0 ]]; then
        echo "FAIL: No batch CSV files"
        ((failures++))
        return
    fi

    for file in "${files[@]}"; do
        if [[ ! -s "$file" ]]; then
            echo "FAIL: Empty file $file"
            ((failures++))
            continue
        fi

        line_number=0

        while IFS= read -r line || [[ -n "$line" ]]; do
            ((line_number++))

            if [[ "$line_number" -eq 1 ]]; then
                if [[ "$line" != "TX_ID,CATEGORY,STATUS,AMOUNT" ]]; then
                    echo "FAIL: Invalid header $file"
                    ((failures++))
                fi
                continue
            fi

            IFS=, read -r id category status amount extra <<< "$line"

            if [[ -z "$id" || -z "$category" || -z "$status" ||
                  -z "$amount" || -n "${extra:-}" ]]; then
                echo "FAIL: Invalid columns $file line $line_number"
                ((failures++))
                continue
            fi

            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                echo "FAIL: Invalid status $file line $line_number"
                ((failures++))
            fi

            if [[ ! "$amount" =~ ^[0-9]+$ ]] || (( 10#$amount <= 0 )); then
                echo "FAIL: Invalid amount $file line $line_number"
                ((failures++))
            fi

        done < "$file"
    done
}

check_functional_test() {
    echo "[PHASE 5] Automated Functional Test"

    if ./scripts/generate_ledger.sh tests/sample_batches &&
       diff -u tests/expected_output.txt REPORT.md; then
        echo "PASS: Functional Test"
    else
        echo "FAIL: Functional Test"
        ((failures++))
    fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

echo "=================================="

if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED"
    exit 1
fi
