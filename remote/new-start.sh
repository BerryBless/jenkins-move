stack=$1
compose=$stack/$2

project=$(compose_project "$compose")
flags=$(profile_flags "$compose")
docker compose -f "$compose" $flags up -d --no-build --pull never
jenkins_status "$project"
print_cursors "$stack"
echo "STATUS=started"
