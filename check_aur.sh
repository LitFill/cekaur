#!/bin/bash

verbose=false
json_output=false

# Argument parsing
while [[ "$#" -gt 0 ]]; do
    case $1 in
        -v|--verbose) verbose=true; shift ;;
        --json) json_output=true; shift ;;
        *) echo "Unknown parameter passed: $1"; exit 1 ;;
    esac
done

# Function to check AUR status
check_aur_status() {
    local url="https://aur.archlinux.org"
    local http_code
    http_code=$(curl -s -o /dev/null -w "%{http_code}" "$url")

    local status_text
    if [[ "$http_code" -ge 200 && "$http_code" -lt 400 ]]; then
        status_text="up"
    else
        status_text="down"
    fi

    if [ "$json_output" = true ]; then
        printf '{"status":"%s","http_code":%d}\n' "$status_text" "$http_code"
        return
    fi

    if [ "$verbose" = true ]; then
        echo "Verbose mode enabled."
        echo "Checking status of: $url"
        echo "---"
        curl -is "$url"
        echo "---"
    fi

    if [[ "$status_text" == "up" ]]; then
        echo "AUR is up and running (HTTP status: $http_code)."
    else
        echo "AUR is down or unreachable (HTTP status: $http_code)."
    fi
}

# Call the function
check_aur_status
