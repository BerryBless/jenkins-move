#!/bin/bash
set -euo pipefail

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

compose_project() {
    local compose=$1 name
    [ -f "$compose" ] || fail "Compose 파일이 없다: $compose"
    name=$(docker compose -f "$compose" config 2>/dev/null | sed -n 's/^name: *//p' | head -n1)
    [ -n "$name" ] || fail "프로젝트 이름을 읽지 못했다: docker compose -f $compose config 를 직접 실행해 오류를 본다."
    echo "$name"
}

project_containers() {
    docker ps -aq --filter "label=com.docker.compose.project=$1"
}

profile_flags() {
    local p
    for p in $(docker compose -f "$1" config --profiles); do
        printf -- '--profile %s ' "$p"
    done
}

check_bind_layout() {
    local stack=$1 project=$2 c line bad=0
    for c in $(project_containers "$project"); do
        while read -r line; do
            [ -n "$line" ] || continue
            set -- $line
            case "$1:$2/" in
                bind:"$stack"/*) ;;
                *) echo "UNSUPPORTED_MOUNT=$(docker inspect --format '{{.Name}}' "$c") $line"; bad=1 ;;
            esac
        done < <(docker inspect --format '{{range .Mounts}}{{.Type}} {{.Source}} {{.Destination}}{{"\n"}}{{end}}' "$c")
    done
    return "$bad"
}

print_cursors() {
    find "$1" -name watch_last_rev.txt -type f 2>/dev/null | while read -r f; do
        echo "CURSOR=$f $(head -c 100 "$f" | tr -d '\r\n')"
    done
}

jenkins_status() {
    local project=$1 c hp host port version
    docker ps -a --filter "label=com.docker.compose.project=$project" --format 'CONTAINER={{.Names}} {{.State}} {{.Status}}'
    for c in $(docker ps -q --filter "label=com.docker.compose.project=$project"); do
        hp=$(docker port "$c" 8080/tcp 2>/dev/null | head -n1) || true
        [ -n "$hp" ] || continue
        host=${hp%:*}
        port=${hp##*:}
        case "$host" in 0.0.0.0|'[::]') host=127.0.0.1 ;; esac
        for _ in $(seq 1 90); do
            version=$(curl -s -o /dev/null -D - "http://$host:$port/login" | tr -d '\r' | awk -F': ' 'tolower($1)=="x-jenkins"{print $2}' || true)
            [ -n "$version" ] && break
            sleep 2
        done
        echo "PUBLISHED=$hp"
        echo "JENKINS_VERSION=${version:-no_response}"
    done
}
