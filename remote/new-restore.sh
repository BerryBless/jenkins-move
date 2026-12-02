stack=$1
expected_sha=$2
old_addr=$3
owner=${SUDO_USER:?sudo로 실행해야 한다}

src=$(getent passwd "$owner" | cut -d: -f6)/jenkins-move.tar.gpg
[ -f "$src" ] || fail "옮겨 온 파일이 없다: $src. transfer를 먼저 실행한다."
[ "$(sha256sum "$src" | cut -d' ' -f1)" = "$expected_sha" ] || fail "파일 해시가 기존 장비에서 만든 값과 다르다."
[ ! -e "$stack" ] || fail "$stack 이 이미 있다. 덮어쓰지 않는다."

in=/var/backups/jenkins-stack/move-in-$(date +%Y%m%d-%H%M%S)
install -d -m 0700 "$in"
cd "$in"

echo "기존 장비에서 정한 gpg 암호를 입력한다."
gpg --pinentry-mode loopback -d "$src" | tar -xf -
sha256sum -c SHA256SUMS
mv "$src" "$in/"
chown root:root "$in/jenkins-move.tar.gpg"

gunzip -c images.tar.gz | docker load
while read -r ref; do
    id=$(docker image inspect --format '{{.Id}}' "$ref") || fail "이미지 참조를 찾지 못했다: $ref"
    echo "IMAGE=$ref $id"
done < images.list

tar --numeric-owner --selinux --xattrs -C "$(dirname "$stack")" -xzf jenkins-stack.tar.gz
ls -dnZ "$stack" "$stack"/* | sed 's/^/RESTORED=/'
echo "RESTORE_DIR=$in"
print_cursors "$stack"

refs=$(grep -rIn -F -- "$old_addr" "$stack/deploy" 2>/dev/null || true)
if [ -n "$refs" ]; then
    echo "$refs" | sed 's/^/OLD_ADDRESS_REF=/'
    echo "STATUS=needs_address_change"
    exit 3
fi
echo "STATUS=restored"
