#!/usr/bin/env bash

_http_expand_vars() {
    local text="$1"
    local result="$text"
    local var_pattern='\$\{?([a-zA-Z_][a-zA-Z0-9_]*)\}?'

    while [[ "$result" =~ $var_pattern ]]; do
        local match="${BASH_REMATCH[0]}"
        local varname="${BASH_REMATCH[1]}"
        local value="${!varname:-}"
        result="${result//$match/$value}"
    done
    echo "$result"
}

_http_parse_block() {
    local raw_block="$1"
    local curl_args="$2"

    local block
    block=$(_http_expand_vars "$raw_block")

    local method="" url="" headers=() body=""
    local in_body=false
    local first_line=true

    while IFS= read -r line; do
        [[ -z "$line" && "$first_line" == "true" ]] && continue
        first_line=false

        if [[ "$in_body" == "true" ]]; then
            body+="$line"$'\n'
        elif [[ -z "$line" ]]; then
            in_body=true
        elif [[ -z "$method" ]]; then
            method=$(echo "$line" | awk '{print $1}')
            url=$(echo "$line" | awk '{print $2}')
        else
            headers+=("-H" "$line")
        fi
    done <<< "$block"

    body="${body%$'\n'}"
    HTTP_REQ_BODY="$body"

    local tmp_body=$(mktemp)
    local tmp_stderr=$(mktemp)
    trap 'rm -f "$tmp_body" "$tmp_stderr"' RETURN

    local curl_cmd=(curl -s -S -v -o "$tmp_body" -X "$method")
    [[ -n "$curl_args" ]] && read -ra _extra <<< "$curl_args" && curl_cmd+=("${_extra[@]}")
    curl_cmd+=("${headers[@]}")
    [[ -n "$body" ]] && curl_cmd+=(-d "$body")
    curl_cmd+=("$url")

    "${curl_cmd[@]}" 2>"$tmp_stderr" || true

    DUMP_REQ=$(grep '^> ' "$tmp_stderr" | sed 's/^> //')
    DUMP_RES=$(grep '^< ' "$tmp_stderr" | sed 's/^< //')
    DUMP="${DUMP_REQ}"$'\n'"${DUMP_RES}"

    if [[ "$curl_args" == *"-v"* ]]; then
        echo "$DUMP" >&2
    fi

    HTTP_STATUS=$(echo "$DUMP_RES" | head -1 | grep -oE '[0-9]{3}' | head -1 || echo "000")
    HTTP_BODY=$(cat "$tmp_body" 2>/dev/null || echo "")

    for var in $(compgen -v | grep "^HEADER_"); do
        unset "$var"
    done 2>/dev/null || true

    HEADERS=""
    while IFS= read -r header_line; do
        [[ "$header_line" =~ ^HTTP ]] && continue
        [[ -z "$header_line" || "$header_line" == $'\r' ]] && continue
        local key="${header_line%%:*}"
        local value="${header_line#*: }"
        [[ -z "$key" || "$key" == "$header_line" ]] && continue
        HEADERS+="$header_line"$'\n'
        key=$(echo "$key" | tr '[:lower:]-' '[:upper:]_')
        value=$(echo "$value" | tr -d '\r')
        printf -v "HEADER_$key" "%s" "$value"
    done <<< "$DUMP_RES"
    HEADERS="${HEADERS%$'\n'}"
}

_http_dump() {
    echo ">>>"
    echo "$DUMP_REQ"
    [[ -n "$HTTP_REQ_BODY" ]] && echo "" && echo "$HTTP_REQ_BODY"
    echo ""
    echo "<<<"
    echo "$DUMP_RES"
    echo ""
    if command -v jq &>/dev/null && echo "$HTTP_BODY" | jq . &>/dev/null; then
        echo "$HTTP_BODY" | jq .
    else
        echo "$HTTP_BODY"
    fi
}

_http_preprocess() {
    local input="$1"
    local output=""
    local in_block=false
    local block_content=""
    local curl_args=""

    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^@curl(.*)$ ]]; then
            in_block=true
            curl_args="${BASH_REMATCH[1]}"
            curl_args="${curl_args# }"
            block_content=""
        elif [[ "$line" == "@end" ]]; then
            in_block=false
            output+="_http_parse_block \"\$(cat <<'_HTTPSH_'
${block_content}_HTTPSH_
)\" \"$curl_args\""$'\n'
        elif [[ "$in_block" == "true" ]]; then
            block_content+="$line"$'\n'
        elif [[ "$line" == "---" ]]; then
            :
        else
            output+="$line"$'\n'
        fi
    done <<< "$input"

    echo "$output"
}

_http_run() {
    local script="$1"
    local preprocessed=$(_http_preprocess "$script")
    eval "$preprocessed"
}

if [[ "${1:-}" == "--preprocess" ]]; then
    input=$(cat "${2:-/dev/stdin}")
    _http_preprocess "$input"
elif [[ "${1:-}" == "--exec-block" ]]; then
    block=$(cat "${2:-/dev/stdin}")
    _http_parse_block "$block" ""
    _http_dump
elif [[ -n "${1:-}" ]]; then
    script=$(cat "$1")
    _http_run "$script"
else
    script=$(cat /dev/stdin)
    _http_run "$script"
fi
