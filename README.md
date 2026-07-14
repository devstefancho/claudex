# claudex

Claude Code 하네스는 그대로 두고, 두뇌만 **GPT-5.6 Sol**로 바꿔 쓰는 세팅.

[CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI)가 ChatGPT 구독을 감싸서 로컬에 Anthropic 호환 엔드포인트로 노출하고, Claude Code를 그 프록시로 향하게 한다. 스킬·훅·`CLAUDE.md`·서브에이전트는 전부 평소대로 동작하고 모델만 GPT가 된다.

macOS(Apple Silicon / Intel) + zsh 기준. **ChatGPT Plus 또는 Pro 구독이 필요하다** — 무료 계정에서는 `gpt-5.6-sol`이 모델 목록에 아예 나타나지 않는다.

---

## LLM에게 시키기

세팅을 직접 하지 말고 에이전트에게 맡기려면, Claude Code(또는 다른 코딩 에이전트)에 이렇게 말하면 된다.

```
https://github.com/devstefancho/claudex 의 AGENTS.md 를 읽고 내 맥에 claudex를 세팅해줘
```

`AGENTS.md`에 실행 절차와 함정, 검증 방법이 에이전트가 그대로 따라갈 수 있는 형태로 적혀 있다. OAuth 로그인(브라우저)만 사람이 하면 나머지는 에이전트가 처리한다.

사람이 손으로 따라갈 체크리스트 버전은 [`docs/index.html`](docs/index.html)을 브라우저로 열면 된다.

---

## 수동 설치

### 1. 프록시 설치

```bash
brew install cliproxyapi
```

### 2. 설정 잠그기 (중요)

기본 설정은 **모든 네트워크 인터페이스에 열려 있고 API 키가 플레이스홀더**다. 그대로 두면 같은 네트워크의 누구나 당신의 ChatGPT 구독으로 GPT를 호출할 수 있다.

`$(brew --prefix)/etc/cliproxyapi.conf`를 열어 두 곳을 고친다.

```yaml
host: "127.0.0.1"        # 기본값 "" → 전체 인터페이스 개방

api-keys:
  - "…"                  # openssl rand -hex 24 로 직접 생성한 값 하나만
```

키는 로컬 전용이지만 **남들이 아는 고정값을 쓰지 마라.** 브라우저로 방문한 웹페이지도 `127.0.0.1`로 요청을 보낼 수 있어서, 키가 공개된 값이면 아무 사이트나 당신 구독을 태울 수 있다. `claudex.zsh`가 이 파일에서 키를 읽어 쓰므로 같은 값을 다른 곳에 또 적을 필요는 없다.

이 단계를 빠뜨려도 사고로 이어지지는 않는다. `claudex`는 실행할 때마다 이 파일을 검사해서, 로컬로 묶여 있지 않거나 플레이스홀더 키가 남아 있으면 **프록시를 띄우지 않고** 무엇을 고쳐야 하는지 알려준다.

### 3. ChatGPT 계정 연결

```bash
$(brew --prefix)/opt/cliproxyapi/bin/cliproxyapi -codex-login
```

브라우저가 열리면 **구독한 계정**으로 로그인한다. 저장 경로가 `~/.cli-proxy-api/codex-<이메일>-plus.json`처럼 `-plus`/`-pro`로 끝나야 한다.

`-free`로 끝나면 무료 계정으로 붙은 것이다. 지우고 다시 로그인한다. 남겨두면 프록시가 라운드로빈으로 그쪽에 요청을 흘려 `usage_limit_reached`가 간헐적으로 튄다.

```bash
rm ~/.cli-proxy-api/codex-*-free.json
```

### 4. claudex 명령 설치

[`claudex.zsh`](claudex.zsh)를 `~/.config/zsh/cli/claudex.zsh`에 두고 셸에서 source 한다. 그 디렉토리를 자동 로드하지 않는다면 `~/.zshrc`에 아래 한 줄을 넣는다.

```zsh
for _f in ${ZDOTDIR:-$HOME/.config/zsh}/cli/*.zsh(N); do source "$_f"; done; unset _f
```

`source ~/.zshrc` 후 `claudex -h`가 사용법을 뱉으면 된다.

### 5. 검증

```bash
# 모델 목록에 gpt-5.6-sol 이 있어야 한다 (없고 terra·luna만 보이면 무료 계정이다)
KEY=$(awk '/^api-keys:/{f=1;next} f&&/^[[:space:]]*-/{sub(/^[[:space:]]*-[[:space:]]*/,""); gsub(/^"|"$/,""); print; exit}' $(brew --prefix)/etc/cliproxyapi.conf)
curl -s http://127.0.0.1:8317/v1/models -H "Authorization: Bearer $KEY" | jq -r '.data[].id'

# 실제 동작
claudex -p "State your exact model name."     # → gpt-5.6-sol

# 평소 claude 가 오염되지 않았는지
claude -p "State your model name."            # → Claude 모델이어야 한다
```

---

## 왜 alias가 아니라 함수인가

원 트윗([@thsottiaux](https://x.com/thsottiaux/status/2076119366647894371))이 공유한 alias를 그대로 쓰면 두 군데서 깨진다.

**`ANTHROPIC_BASE_URL`이 빠져 있다.** 그 alias는 프록시 연결이 이미 돼 있다고 가정한다. 그렇다고 전역에 `export`하면 평소 쓰는 `claude`까지 전부 프록시를 타게 된다. `claudex.zsh`는 이 변수를 함수 안에 넣어 그 명령에서만 적용되게 한다.

**`--model` 플래그가 전역 설정을 오염시킨다.** `claude --model gpt-5.6-sol`을 실행하면 그 모델이 `~/.claude/settings.json`에 `"model": "gpt-5.6-sol"`로 저장되고, 이후 평소 `claude`를 그냥 실행해도 GPT를 쓰려다 *"선택된 모델에 접근할 수 없다"*며 실패한다. 실제로 당했다. 그래서 `claudex.zsh`는 플래그 대신 `ANTHROPIC_DEFAULT_OPUS_MODEL` / `ANTHROPIC_DEFAULT_SONNET_MODEL` 환경변수로 모델을 물린다. 환경변수는 그 프로세스에서만 살고 파일에 저장되지 않는다.

이미 오염됐다면 이 한 줄로 복구한다.

```bash
sed -i '' '/"model": "gpt-5.6-sol",/d' ~/.claude/settings.json
```

덤으로, 프록시가 꺼져 있으면 `claudex`가 알아서 백그라운드로 띄운다.

---

## 장단점 (실측)

### 잘 되는 것

배관 자체는 놀라울 만큼 온전하다.

- **스킬·훅·`CLAUDE.md`·권한·서브에이전트** 전부 평소대로 동작. 대화 기록도 똑같이 Claude Code 세션으로 저장된다.
- **이미지 입력** 정상 (테스트 이미지를 정확히 인식).
- **웹 검색·페치** 정상. 다만 출처 URL에 `utm_source=openai`가 붙는다 — OpenAI 검색 인프라를 탄다.
- **프롬프트 캐시** 정상 작동. 측정값: 입력 28,470 토큰 중 27,136이 캐시 히트(95%).
- **레이턴시** 손해 사실상 없음. 프록시 경유 3.8초 vs Opus 직결 4.2초.

### 안 되는 것

- **claude.ai 커넥터**(Canva·Gmail·Slack·Drive)가 전부 비활성. 인증 토큰이 프록시 것으로 바뀌면서 claude.ai 로그인보다 우선하기 때문. 실행할 때마다 경고가 뜬다.

### 깎이는 것

Claude Code의 시스템 프롬프트와 툴 설계는 Claude 모델에 맞춰 튜닝돼 있다. 거기 GPT를 꽂는 것이라 일부 기능을 **일부러 꺼야** 한다.

- **툴 검색(ToolSearch) 비활성** — `ENABLE_TOOL_SEARCH=false`. MCP 툴이 많을 때 필요한 것만 골라 부르는 최적화가 사라진다.
- **병렬 툴 호출 3개 제한** — `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY=3`. 파일 여러 개를 한꺼번에 읽는 작업이 평소보다 느리다.

둘 다 원 트윗 설정을 따른 것으로, GPT가 이 기능들을 안정적으로 다루지 못해서 껐다고 보는 게 자연스럽다. `claudex.zsh`에서 빼고 실험해볼 수는 있다.

### 리스크

- **쿼터**: 사용량이 Claude 구독이 아니라 ChatGPT 쿼터에서 나간다. 에이전트 작업은 토큰을 아주 빨리 태운다.
- **ToS 회색지대**: OAuth 자체는 공식 경로지만 비-OpenAI 프론트엔드로 요청을 흘리는 건 명시적으로 허용된 게 아니다. 원 트윗 작성자도 *"차단되면 리셋해주겠다"*고 할 만큼 막힐 여지를 인정한다.
- **변환 계층 취약성**: 프록시가 Anthropic Messages API를 OpenAI Responses API로 번역한다. Claude Code나 OpenAI API가 바뀌면 중간에서 깨질 수 있다.
- **`/cost` 부정확**: Anthropic 요금표로 계산한 추정치라 실제 청구(구독 정액)와 무관하다.

### 총평

모델 품질 자체(Opus 4.8 대 GPT-5.6 Sol)는 비교하지 않았다. 다만 "Claude Code의 완전한 경험을 GPT로 그대로 받는다"고 기대하면 어긋난다. **툴 검색과 병렬성을 깎은 채로 쓰는, 손발이 조금 묶인 Claude Code**에 가깝다. 실험용으로는 충분히 값어치가 있고, 주력 환경으로 삼기에는 기능 축소·변환 취약성·쿼터/차단 세 가지가 걸린다.

---

## 참고

- [CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI) · [공식 문서](https://help.router-for.me/)
- [원 트윗 (@thsottiaux)](https://x.com/thsottiaux/status/2076119366647894371)

검증 환경: macOS 26.5 (Apple Silicon), Claude Code 2.1.207, CLIProxyAPI 7.2.70, 2026-07-13.
