stack=$1
compose=$stack/$2

project=$(compose_project "$compose")
running=$(docker ps -q --filter "label=com.docker.compose.project=$project")
if [ -n "$running" ]; then
    docker stop $running >/dev/null
fi

still=$(docker ps -q --filter "label=com.docker.compose.project=$project")
[ -z "$still" ] || fail "멈추지 않은 컨테이너가 있다: $still"

for c in $(project_containers "$project"); do
    policy=$(docker inspect --format '{{.HostConfig.RestartPolicy.Name}}' "$c")
    if [ "$policy" = always ]; then
        docker update --restart=no "$c" >/dev/null
        echo "RESTART_CHANGED=$(docker inspect --format '{{.Name}}' "$c") always->no"
    fi
done

docker ps -a --filter "label=com.docker.compose.project=$project" --format 'CONTAINER={{.Names}} {{.State}} {{.Status}}'
find "$stack" -name watch_last_rev.txt -type f 2>/dev/null | while read -r f; do
    echo "CURSOR=$f $(head -c 100 "$f" | tr -d '\r\n')"
done
echo "STATUS=old_stopped"
