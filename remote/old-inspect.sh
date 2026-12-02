stack=$1
compose=$stack/$2

project=$(compose_project "$compose")
echo "PROJECT=$project"
echo "PROFILES=$(docker compose -f "$compose" config --profiles | tr '\n' ' ')"
echo "DOCKER_VERSION=$(docker version --format '{{.Server.Version}}')"

containers=$(project_containers "$project")
[ -n "$containers" ] || fail "프로젝트 $project 의 컨테이너가 없다."

home=
for c in $containers; do
    docker inspect --format 'CONTAINER={{.Name}} image={{.Config.Image}} state={{.State.Status}} restart={{.HostConfig.RestartPolicy.Name}}' "$c"
    docker inspect --format '{{range .Mounts}}MOUNT={{.Type}} {{.Source}} -> {{.Destination}}{{"\n"}}{{end}}' "$c" | sed '/^$/d'
    docker port "$c" | sed 's/^/PORT=/'
    h=$(docker inspect --format '{{range .Mounts}}{{if eq .Destination "/var/jenkins_home"}}{{.Source}}{{end}}{{end}}' "$c")
    [ -n "$h" ] && home=$h
done

for c in $containers; do
    ref=$(docker inspect --format '{{.Config.Image}}' "$c")
    echo "IMAGE=$ref $(docker image inspect --format '{{.Id}}' "$ref")"
done | sort -u

if check_bind_layout "$stack" "$project"; then
    echo "LAYOUT=bind"
else
    echo "LAYOUT=unsupported"
fi

if [ -n "$home" ]; then
    echo "JENKINS_HOME=$home"
    sed -n 's:.*<jenkinsUrl>\(.*\)</jenkinsUrl>.*:JENKINS_URL=\1:p' "$home/jenkins.model.JenkinsLocationConfiguration.xml" 2>/dev/null || true
    grep -h -o '<remote>[^<]*</remote>' "$home"/jobs/*/config.xml 2>/dev/null | sed 's:</\?remote>::g' | sort -u | sed 's/^/SVN_REMOTE=/'
else
    echo "JENKINS_HOME=not_found"
fi

find "$stack" -name watch_last_rev.txt -type f 2>/dev/null | while read -r f; do
    echo "CURSOR=$f $(head -c 100 "$f" | tr -d '\r\n')"
done

echo "STACK_SIZE=$(du -sh "$stack" | cut -f1)"
ls -dZ "$stack" "$stack"/* | sed 's/^/SELINUX=/'
