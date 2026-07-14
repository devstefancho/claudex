# AGENTS.md — 에이전트용 세팅 지침

이 문서는 코딩 에이전트(Claude Code 등)가 사용자의 macOS에 `claudex`를 세팅할 때 그대로 따라가는 절차다. 사람이 읽을 설명은 [README.md](README.md)에 있다.

**목표**: CLIProxyAPI를 통해 Claude Code가 GPT-5.6 Sol을 쓰게 만들되, 평소 `claude`는 손대지 않는다.

**전제**: macOS + Homebrew + zsh. 사용자에게 **ChatGPT Plus/Pro 구독이 있어야 한다** — 없으면 무의미하니 시작 전에 확인하고, 없다면 여기서 멈춰라.

---

## 절차

각 단계는 검증 게이트를 통과해야 다음으로 넘어간다. 게이트가 실패하면 다음 단계로 진행하지 말고 원인을 보고하라.

### 1. 설치

```bash
brew install cliproxyapi
```

### 2. 설정 잠그기

`$(brew --prefix)/etc/cliproxyapi.conf`를 편집한다.

- `host: ""` → `host: "127.0.0.1"`
- `api-keys:` 아래 플레이스홀더 3줄(`your-api-key-1~3`)을 지우고, `openssl rand -hex 24`로 새로 생성한 값 한 줄만 남긴다

**이 단계를 건너뛰지 마라.** 기본값은 모든 네트워크 인터페이스에 열려 있고 키가 플레이스홀더라, 같은 네트워크의 누구나 사용자의 ChatGPT 구독으로 GPT를 호출할 수 있다.

**키는 반드시 새로 생성하라.** 문서에 적힌 고정값을 재사용하면 안 된다 — 브라우저로 방문한 웹페이지도 `127.0.0.1`로 요청을 보낼 수 있어서, 키가 공개된 값이면 임의의 사이트가 사용자 구독을 태울 수 있다. `claudex.zsh`가 이 파일에서 키를 읽으므로 다른 곳에 같은 값을 또 적을 필요는 없다.

**게이트**: 아래 두 검사가 각각 통과해야 한다. 키 값 자체는 출력하지 마라.

```bash
conf=$(brew --prefix)/etc/cliproxyapi.conf
grep -qE '^host:[[:space:]]*"127\.0\.0\.1"' $conf && echo "host OK"      # 로컬로 묶임
grep -q 'your-api-key' $conf && echo "FAIL: 플레이스홀더 잔존" || echo "keys OK"
```

검사가 실패하면 `claudex`가 프록시 기동을 거부하므로 다음 단계로 넘어가도 소용없다.

### 3. OAuth 로그인 — **사람 게이트**

```bash
$(brew --prefix)/opt/cliproxyapi/bin/cliproxyapi -codex-login
```

브라우저가 열린다. **로그인은 사용자만 할 수 있다.** 백그라운드로 실행하고, 사용자에게 "브라우저에서 구독한 계정으로 로그인해달라"고 요청한 뒤 콜백을 기다려라. 브라우저가 안 열릴 경우를 대비해 출력에 찍힌 OAuth URL을 사용자에게 그대로 전달하라.

**게이트**: 저장 경로가 `~/.cli-proxy-api/codex-<이메일>-plus.json`처럼 `-plus` 또는 `-pro`로 끝나야 한다.

`-free`로 끝나면 무료 계정이다. 그 파일을 지우고(`rm ~/.cli-proxy-api/codex-*-free.json`) 유료 계정으로 다시 로그인시켜라. 무료 자격증명을 남겨두면 프록시가 라운드로빈으로 그쪽에 요청을 흘려 `usage_limit_reached`가 간헐적으로 튄다.

### 4. claudex 설치

이 repo의 [`claudex.zsh`](claudex.zsh)를 `~/.config/zsh/cli/claudex.zsh`로 복사한다.

그 디렉토리를 자동 로드하지 않는 환경이면 `~/.zshrc` 끝에 추가한다:

```zsh
for _f in ${ZDOTDIR:-$HOME/.config/zsh}/cli/*.zsh(N); do source "$_f"; done; unset _f
```

**게이트**: `zsh -n ~/.config/zsh/cli/claudex.zsh`가 통과하고, `claudex -h`가 사용법을 출력한다.

### 5. 검증

세 가지를 각각 확인하고 결과를 사용자에게 보고하라. 추측하지 말고 실제로 실행하라.

```bash
# (a) 모델 목록에 gpt-5.6-sol 이 있는가 (키는 설정 파일에서 읽는다 — 값을 출력하지 마라)
KEY=$(awk '/^api-keys:/{f=1;next} f&&/^[[:space:]]*-/{sub(/^[[:space:]]*-[[:space:]]*/,""); gsub(/^"|"$/,""); print; exit}' $(brew --prefix)/etc/cliproxyapi.conf)
curl -s http://127.0.0.1:8317/v1/models -H "Authorization: Bearer $KEY" | jq -r '.data[].id'

# (b) 실제로 GPT로 응답하는가
claudex -p "State your exact model name."

# (c) 평소 claude 가 오염되지 않았는가
claude -p "State your model name."
grep '"model"' ~/.claude/settings.json || echo CLEAN
```

기대값: (a) 목록에 `gpt-5.6-sol` 포함 — 없고 `terra`/`luna`만 보이면 무료 계정이다. (b) `gpt-5.6-sol`. (c) Claude 모델로 응답하고 `CLEAN`.

---

## 함정

**`--model` 플래그를 절대 쓰지 마라.** `claude --model gpt-5.6-sol`을 실행하면 그 모델이 `~/.claude/settings.json`에 `"model": "gpt-5.6-sol"`로 **영구 저장**되고, 이후 사용자가 평소 `claude`를 실행하면 GPT를 쓰려다 실패한다. 원 트윗의 alias가 이 방식이라 그대로 따라 하면 사용자 환경이 깨진다.

대신 환경변수로 모델을 지정한다 (`claudex.zsh`가 이미 이렇게 돼 있다):

```zsh
ANTHROPIC_DEFAULT_OPUS_MODEL=gpt-5.6-sol
ANTHROPIC_DEFAULT_SONNET_MODEL=gpt-5.6-sol
ANTHROPIC_DEFAULT_HAIKU_MODEL=gpt-5.4-mini
CLAUDE_CODE_SUBAGENT_MODEL=gpt-5.6-sol
```

이미 오염됐다면 복구:

```bash
sed -i '' '/"model": "gpt-5.6-sol",/d' ~/.claude/settings.json
```

`~/.claude/`가 권한으로 막혀 편집이 안 되면 사용자에게 이 명령을 직접 실행해달라고 요청하라.

**`ANTHROPIC_BASE_URL`을 전역에 export 하지 마라.** 평소 `claude`까지 전부 프록시를 타게 된다. 반드시 `claudex` 함수 안에서만 설정한다.

**생성한 API 키를 출력하거나 커밋하지 마라.** 로컬 전용 값이지만 대화 로그나 커밋에 남으면 공개된 값이 되어 2단계의 보호가 무의미해진다. 검증할 때도 위처럼 파일에서 읽어 변수로 넘겨라.

**`brew services start cliproxyapi`는 사용자 승인 없이 실행하지 마라.** launchd에 상시 데몬을 심는 행위다. `claudex.zsh`는 프록시가 없으면 알아서 백그라운드로 띄우므로 보통 필요 없다.

---

## 세팅 후 사용자에게 알릴 것

세팅이 끝나면 아래 제약을 사용자에게 알려라. 상세는 [README.md](README.md)의 "장단점" 절에 있다.

- **claude.ai 커넥터**(Canva·Gmail·Slack·Drive)는 `claudex` 세션에서 비활성이다.
- **툴 검색이 꺼지고 병렬 툴 호출이 3개로 제한**된다 (GPT가 이 둘을 안정적으로 못 다뤄 끈 설정).
- **사용량이 ChatGPT 구독 쿼터**에서 나간다. `/cost` 표시 금액은 Anthropic 요금표 기준 추정치라 실제 청구와 무관하다.
- **ToS 회색지대**라 차단될 수 있다. 메인 계정 대신 보조 계정 사용을 권한다.
- 스킬·훅·`CLAUDE.md`·서브에이전트·이미지 입력·웹 검색은 평소대로 동작한다.
