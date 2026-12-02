#!/bin/bash
set -euo pipefail

image=$1
expected_version=$2
readonly name=jenkins-install-check
readonly port=18080

if docker container inspect "$name" >/dev/null 2>&1; then
    echo "ERROR: 컨테이너 $name 이 이미 있다. 이전 시험이 남은 것이다. 'sudo docker stop $name' 뒤 다시 실행한다." >&2
    exit 1
fi
if ss -ltn "sport = :$port" | grep -q LISTEN; then
    echo "ERROR: 시험용 포트 $port 를 이미 누가 쓰고 있다." >&2
    exit 1
fi

docker pull "$image"
docker run --rm -d --name "$name" -p "127.0.0.1:$port:8080" "$image" >/dev/null
trap 'docker stop "$name" >/dev/null' EXIT

version=
for _ in $(seq 1 90); do
    version=$(curl -s -o /dev/null -D - "http://127.0.0.1:$port/login" | tr -d '\r' | awk -F': ' 'tolower($1)=="x-jenkins"{print $2}' || true)
    [ -n "$version" ] && break
    sleep 2
done

if [ -z "$version" ]; then
    echo "ERROR: 180초 안에 Jenkins가 응답하지 않았다. 로그:" >&2
    docker logs --tail 50 "$name" >&2
    exit 1
fi
if [ "$version" != "$expected_version" ]; then
    echo "ERROR: Jenkins 버전이 $version 이다. 기대 값은 $expected_version 이다." >&2
    exit 1
fi

echo "STATUS=jenkins_ok"
echo "JENKINS_VERSION=$version"
echo "IMAGE_ID=$(docker image inspect --format '{{.Id}}' "$image")"
