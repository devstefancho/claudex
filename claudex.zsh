# claudex — 로컬 CLIProxyAPI 경유로 Claude Code를 GPT-5.6 Sol 로 실행.  작성 규칙: cli-authoring 스킬.
# 프록시(127.0.0.1:8317)가 꺼져 있으면 먼저 백그라운드로 기동한 뒤 claude 를 띄운다.
# 규약: 진단·에러 stderr, -h 사용법 stdout, exit 0=성공/1=실패/2=사용법오류.
claudex() {
  emulate -L zsh
  setopt local_options

  local port=8317
  local model=gpt-5.6-sol
  local fast_model=gpt-5.4-mini    # haiku 슬롯(요약·소소한 호출)용 저가 모델
  local logfile=$HOME/.cli-proxy-api/logs/claudex-proxy.log

  local bin conf p
  for p in /opt/homebrew /usr/local; do
    [[ -x $p/opt/cliproxyapi/bin/cliproxyapi ]] && {
      bin=$p/opt/cliproxyapi/bin/cliproxyapi; conf=$p/etc/cliproxyapi.conf; break }
  done

  if [[ "$1" == -h || "$1" == --help ]]; then
    print -r -- 'claudex [claude 인자...]  — 로컬 CLIProxyAPI 경유로 Claude Code를 GPT-5.6 Sol 로 실행
  claudex                대화형 세션 시작
  claudex -p "..."       단발 프롬프트 (인자는 claude 로 그대로 전달)
프록시(127.0.0.1:8317)가 꺼져 있으면 자동으로 기동한다. 평소 claude 는 영향 없음.
프록시 설정(cliproxyapi.conf)이 로컬로 잠겨 있지 않으면 기동을 거부한다.
주의: --model 플래그는 쓰지 말 것 — 전역 settings.json 에 저장돼 평소 claude 까지 오염된다.
모델을 바꾸려면 이 파일의 model= 값을 고친다 (목록: curl :8317/v1/models).'
    return 0
  fi

  [[ -n $bin ]] || {
    print -u2 "claudex: CLIProxyAPI 없음 — brew install cliproxyapi"; return 1 }

  # 설정 검증 — 프록시는 당신의 ChatGPT 구독을 그대로 노출하므로 잠기지 않았으면 띄우지 않는다.
  # 이미 떠 있는 프록시가 전체 인터페이스에 열려 있을 수도 있어, 포트 확인보다 먼저 본다.
  [[ -f $conf ]] || {
    print -u2 "claudex: 설정 파일 없음 — $conf"; return 1 }
  grep -qE '^host:[[:space:]]*"(127\.0\.0\.1|localhost)"' $conf || {
    print -u2 "claudex: 프록시가 로컬로 묶여 있지 않다 — 기본값은 모든 네트워크 인터페이스에 열린다.
  $conf 에서  host: \"127.0.0.1\"  로 고쳐라."; return 1 }
  if grep -q 'your-api-key' $conf; then
    print -u2 "claudex: 플레이스홀더 API 키가 남아 있다 — 같은 네트워크의 누구나 당신의 ChatGPT 구독을 쓸 수 있다.
  $conf 의 api-keys 를 고유한 값 하나로 바꿔라:  openssl rand -hex 24"
    return 1
  fi

  # 키는 설정 파일에서 읽는다 — 같은 값을 두 곳에 적어둘 필요가 없고, 공개된 기본값도 생기지 않는다.
  local token=$(awk '/^api-keys:/{f=1;next}
                     f&&/^[[:space:]]*-/{sub(/^[[:space:]]*-[[:space:]]*/,""); gsub(/^"|"$/,""); print; exit}
                     f&&/^[^[:space:]]/{exit}' $conf)
  [[ -n $token ]] || {
    print -u2 "claudex: $conf 의 api-keys 에서 키를 읽지 못했다"; return 1 }

  # 프록시 준비 — 이미 떠 있으면 재사용(멱등)
  if ! nc -z 127.0.0.1 $port 2>/dev/null; then
    print -u2 "claudex: 프록시 기동 중 (127.0.0.1:$port)..."
    mkdir -p ${logfile:h}
    nohup $bin >>$logfile 2>&1 &
    disown
    local i
    for i in {1..40}; do
      nc -z 127.0.0.1 $port 2>/dev/null && break
      sleep 0.25
    done
    nc -z 127.0.0.1 $port 2>/dev/null || {
      print -u2 "claudex: 프록시 기동 실패 — 로그: $logfile"; return 1 }
  fi

  # 모델은 --model 플래그가 아니라 환경변수로 지정한다.
  # --model 은 ~/.claude/settings.json 에 눌러앉아 평소 claude 까지 GPT 로 바꿔버린다(검증됨).
  ANTHROPIC_BASE_URL=http://127.0.0.1:$port \
  ANTHROPIC_AUTH_TOKEN=$token \
  ANTHROPIC_DEFAULT_OPUS_MODEL=$model \
  ANTHROPIC_DEFAULT_SONNET_MODEL=$model \
  ANTHROPIC_DEFAULT_HAIKU_MODEL=$fast_model \
  CLAUDE_CODE_SUBAGENT_MODEL=$model \
  CLAUDE_CODE_ALWAYS_ENABLE_EFFORT=1 \
  CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY=3 \
  ENABLE_TOOL_SEARCH=false \
  claude "$@"
}
