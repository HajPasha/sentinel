# Only the selected, compiled messages travel with an administrative helper.
# Arguments remain literal data. No catalog paths or input text are sourced.
worker_say() {
    "worker_text_${language:-en}" "$@"
}

worker_bundle() {
    local code=${language:-en}
    [[ $code =~ ^[a-z][a-z]$ ]] || return 1
    printf 'language=%q\n' "$code"
    declare -f worker_say worker_bundle "worker_text_$code"
}
