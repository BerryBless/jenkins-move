# jenkins-move

Docker Compose로 돌고 있는 Jenkins(Rocky Linux 9)를 새 Rocky 9 장비로 옮기는 도구다. 내 PC(Git Bash)에서 SSH로 두 장비에 명령을 보낸다. 장비에는 아무것도 미리 설치하지 않는다.

## 한 번에

```bash
./jenkins-move --window all
```

새 창 하나에서 `check` → `docker` → `jenkins` → `migrate`를 차례로 실행한다. 설정 값이 비었으면 먼저 묻는다. 사람이 입력하는 것은 설정 값, 암호(SSH·sudo·gpg), 기존 Jenkins를 멈추기 전 `stop` 확인뿐이다. 한 단계가 실패하면 거기서 멈추고, 기존 Jenkins를 멈추기 전이면 기존 장비는 그대로다. 에이전트에게 "Jenkins 새 장비로 옮겨 줘"라고 하면 이 명령을 실행한다.

## 준비

```bash
./jenkins-move --window config
```

`all`을 쓰면 따로 하지 않아도 된다. 새 창에서 두 장비의 IP·SSH 포트·계정과 스택 폴더, Jenkins 버전을 차례로 묻고 `jenkins-move.conf`에 저장한다. 엔터만 누르면 `[ ]` 안의 값을 쓴다. 다른 명령도 빈 값이 있으면 실행할 때 먼저 묻는다. `기존 장비 IP`는 IP로 적는다. 복원한 설정 파일에 이 값이 남아 있으면 새 장비에서 켜기 전에 멈춘다.

SSH, sudo, gpg 암호는 물을 때 직접 입력한다. 출력은 `logs/`에 남는다.

`--window`를 붙이면 새 터미널 창(mintty)에서 실행한다. 암호와 설정 값은 그 창에 입력한다. 부른 쪽은 창이 끝날 때까지 기다렸다가 같은 종료 코드로 끝난다. 에이전트가 대신 실행할 때 쓴다.

## 순서

`all` 대신 단계마다 따로 실행할 수도 있다.

```bash
./jenkins-move config         # 장비 주소·계정 입력(처음 한 번)
./jenkins-move check          # 두 장비 접속, OS, sudo 확인
./jenkins-move docker         # 1단계: 새 장비에 Docker 설치
./jenkins-move jenkins        # 2단계: Jenkins 이미지를 받고 시험 기동, 버전 확인 뒤 자동 정리
./jenkins-move inspect-old    # 3단계 준비: 기존 장비 구성 읽기
./jenkins-move preflight      # 멈추기 전 점검(바꾸는 것 없음)
./jenkins-move migrate        # 3단계: 점검 → 기존 정지 → 백업 → 복사 → 복원 → 새 장비 기동
```

- 명령마다 `--dry-run`을 붙이면 무엇을 실행할지만 보여 준다.
- `migrate` 안의 각 단계는 `stop-old`, `backup-old`, `transfer`, `restore-new`, `start-new`로 하나씩 실행할 수도 있다.
- 재부팅 뒤 상태는 `status-new`로 본다.

## 각 단계가 하는 일

| 명령 | 장비 | 하는 일 | 멈추는 조건 |
|---|---|---|---|
| `docker` | 새 | Docker 서명 키 지문을 확인하고 docker-ce와 compose 플러그인을 설치한다. 부팅 때 켜지게 한다 | Rocky 9가 아님, 충돌 패키지(podman-docker, runc 등) 있음, 키 지문 다름 |
| `jenkins` | 새 | `JENKINS_IMAGE`를 받아 127.0.0.1:18080에 잠깐 띄우고 `X-Jenkins` 버전을 확인한 뒤 멈춘다(`--rm`) | 180초 안에 응답 없음, 버전 다름 |
| `inspect-old` | 기존 | 프로젝트 이름, profile, 컨테이너, 마운트, 이미지, Jenkins URL, SVN 주소, Watch 기준점을 출력한다 | 읽기만 한다 |
| `preflight` | 둘 다 | 기존 장비 구성을 읽고, 새 장비의 Docker, 빈 `STACK_DIR`, 빈 공간(데이터 크기의 3배), SVN 포트 접속을 확인한다. digest로 고정된 이미지는 새 장비에서 미리 받는다 | 바인드 마운트만이 아님, SVN 주소가 localhost, SVN 포트 닫힘, 새 장비에 Docker 없음 |
| `stop-old` | 기존 | `preflight` 통과와 확인 입력 뒤 프로젝트의 모든 컨테이너를 `docker stop`. 재시작 정책 `always`는 `no`로 바꾼다 | 확인 입력이 `stop`이 아님 |
| `backup-old` | 기존 | `STACK_DIR` 전체와 사용 중인 이미지를 묶고 gpg로 암호화한다. 복호화 시험 뒤 암호문을 SSH 계정 홈에 둔다 | 컨테이너가 돌고 있음, `STACK_DIR` 밖 마운트나 명명된 볼륨이 있음 |
| `transfer` | 둘 다 | `scp -3`으로 기존 장비에서 새 장비로 바로 복사한다. 내 PC에는 저장하지 않는다 | |
| `restore-new` | 새 | 해시를 대조하고 복호화, 이미지 적재, `STACK_DIR` 복원 | 해시 다름, `STACK_DIR`가 이미 있음, 설정에 기존 IP가 남아 있음(종료 코드 3) |
| `start-new` | 새 | 모든 profile로 `up -d --no-build --pull never`, Jenkins 응답과 버전 확인 | |

## 사람이 하는 일

- `stop-old` 전: Jenkins 화면에서 Watch 비활성화, 실행 중 빌드와 대기열 0, Prepare for Shutdown.
- `restore-new`가 종료 코드 3으로 멈추면, 출력된 파일의 기존 IP를 새 IP로 고친 뒤 `start-new`를 실행한다.
- `start-new` 뒤: Jenkins URL을 새 주소로 바꾸기, 기준점 값 대조, Dashboard 수동 실행, Verify → Publish → Dashboard → Watch 순으로 잡 활성화, 재부팅 확인.

## 되돌리기

1. 새 장비에서 Watch를 끄고 컨테이너를 멈춘다.
2. 새 장비가 SVN에 쓴 리비전을 확인한다.
3. 기존 장비에서 `sudo docker start <컨테이너>`로 다시 켠다. `stop-old`가 재시작 정책을 바꿨다면(`RESTART_CHANGED`) 원래대로 돌려놓는다.

기존 장비의 데이터와 백업은 지우지 않는다.

## 시험 기록 (2026-12-02, WSL)

Rocky 9.9 WSL 배포판 두 개(기존 2201, 새 2202)로 `check` → `docker` → `jenkins` → `migrate` → 재시작 뒤 `status-new`까지 실행했다. 기존 쪽에는 컨트롤러와 profile `builder` 에이전트를 바인드 마운트로 띄웠다.
- 1단계: Docker 29.10.1, Compose 5.8.1 설치, 다시 실행하면 `already_installed`
- 2단계: Jenkins 2.580.1 응답 뒤 시험 컨테이너 정리
- 3단계: 정지 → 백업 → 복사 → 복원 → 기동. 새 쪽에서 에이전트가 기존 secret으로 온라인, 잡 4개와 기준점 382 유지
- 재시작 뒤 Docker와 두 컨테이너가 저절로 기동

같은 날 배포판을 지우고 새로 만들어 `config` → `check` → `docker` → `jenkins` → `preflight` → `migrate` → 재시작 뒤 `status-new`를 다시 실행했다. 모두 rc=0이었고 결과는 위와 같았다. 설정 값이 빈 채로 터미널 없이 실행하면 안내만 띄우고 멈추는 것도 확인했다.

다시 배포판을 지우고 새로 만들어, 설정 파일 없이 `all` 한 번으로 실행했다. 설정 값 10개를 묻고 저장한 뒤 설치부터 새 장비 기동까지 rc=0으로 끝났다(약 3분). 결과와 재시작 뒤 상태는 위와 같았다.

이 시험에서는 키 인증과 암호 없는 sudo를 썼고, gpg 암호와 `stop` 입력은 가상 터미널로 넣었다. SELinux, SVN 접속, digest 고정 이미지, 기존 IP가 남은 경우는 시험하지 않았다.

## 한계

- 데이터가 모두 `STACK_DIR` 아래 바인드 마운트인 구성만 옮긴다. 명명된 볼륨이 있으면 `backup-old`가 멈춘다.
- 원격 셸은 bash라고 가정한다.
