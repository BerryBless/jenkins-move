stack=$1
need_bytes=$2
shift 2
failed=0

bad() {
    echo "PREFLIGHT_FAIL=$*"
    failed=1
}

if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    echo "DOCKER_VERSION=$(docker version --format '{{.Server.Version}}')"
else
    bad "docker_missing (1단계 docker 를 먼저 실행한다)"
fi
[ ! -e "$stack" ] || bad "stack_exists $stack"

free=$(df -B1 --output=avail "$(dirname "$stack")" | tail -n1 | tr -d ' ')
echo "FREE_BYTES=$free"
[ "$free" -ge $((need_bytes * 3)) ] || bad "disk 빈 공간 $free < 필요 $((need_bytes * 3))"

for a; do
    case "$a" in
        svn=*)
            hp=${a#svn=}
            h=${hp%:*}
            p=${hp##*:}
            case "$h" in
                localhost|127.*|::1) bad "svn_localhost $hp (SVN 주소가 기존 장비 자신을 가리킨다)"; continue ;;
            esac
            if timeout 5 bash -c "</dev/tcp/$h/$p" 2>/dev/null; then
                echo "SVN_OK=$hp"
            else
                bad "svn_unreachable $hp"
            fi
            ;;
        image=*@sha256:*)
            ref=${a#image=}
            if docker pull "$ref" >/dev/null; then echo "IMAGE_PULLED=$ref"; else bad "image_pull $ref"; fi
            ;;
    esac
done

if [ "$failed" = 0 ]; then
    echo "PREFLIGHT=ok"
else
    echo "PREFLIGHT=fail"
    exit 1
fi
