stack=$1
compose=$stack/$2
owner=${SUDO_USER:?sudo로 실행해야 한다}

project=$(compose_project "$compose")
[ -z "$(docker ps -q --filter "label=com.docker.compose.project=$project")" ] \
    || fail "기존 Jenkins 컨테이너가 아직 돌고 있다. stop-old를 먼저 실행한다."
check_bind_layout "$stack" "$project" \
    || fail "데이터가 $stack 아래 바인드 마운트만이 아니다. 이 도구로 옮기지 않는다."

bk=/var/backups/jenkins-stack/move-$(date +%Y%m%d-%H%M%S)
install -d -m 0700 "$bk"
cd "$bk"

tar --numeric-owner --selinux --xattrs -C "$(dirname "$stack")" -czf jenkins-stack.tar.gz "$(basename "$stack")"
images=$(for c in $(project_containers "$project"); do docker inspect --format '{{.Config.Image}}' "$c"; done | sort -u)
printf '%s\n' $images > images.list
docker save $images | gzip > images.tar.gz
sha256sum jenkins-stack.tar.gz images.tar.gz images.list > SHA256SUMS

echo "gpg 암호를 정한다. 새 장비에서 같은 암호를 다시 입력한다."
tar -cf - jenkins-stack.tar.gz images.tar.gz images.list SHA256SUMS \
    | gpg --pinentry-mode loopback --symmetric --cipher-algo AES256 -o jenkins-move.tar.gpg
gpgconf --kill gpg-agent
echo "복호화 시험: 같은 암호를 다시 입력한다."
gpg --pinentry-mode loopback -d jenkins-move.tar.gpg | tar -tf - >/dev/null

out=$(getent passwd "$owner" | cut -d: -f6)/jenkins-move.tar.gpg
install -o "$owner" -m 0600 jenkins-move.tar.gpg "$out"

echo "BACKUP_DIR=$bk"
echo "TRANSFER_FILE=$out"
echo "BACKUP_SHA256=$(sha256sum "$out" | cut -d' ' -f1)"
echo "STATUS=backup_ok"
