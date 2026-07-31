# 상인 시뮬레이션 — 핵심 루프 프로토타입

`프로토타입_구현_문서.md` 기술 문서를 그대로 구현한 Godot 4.x 프로젝트입니다.

## 실행 방법

1. Godot 4.x 엔진 실행 → "가져오기" → 이 폴더의 `project.godot` 선택
2. F5(또는 실행 버튼)로 실행
3. 하단 입력창에 명령어 입력 후 Enter

## 명령어

- `buy <아이템id> <수량>` — 예: `buy salt 10`
- `sell <아이템id> <수량>` — 예: `sell silk 3`
- `next` — 다음 턴으로 진행 (가격/재고 갱신)
- `help` — 명령어 안내

아이템 id: `salt`, `wheat`, `silk`, `spice`, `iron`, `gem`, `porcelain`, `tea`

## 로그 확인

매턴 `turn,item_id,price,stock,gold` 형식으로 CSV에 기록됩니다.
실행하면 콘솔(Godot 하단 Output 패널)에 실제 저장 경로가 출력되니 그 경로를 열어서
스프레드시트로 옮기면 성장 곡선(일평균 6%) 검증이 가능합니다.

## 파일 구조

```
project.godot
autoload/
  PlayerState.gd    # 골드, 인벤토리
  MarketSystem.gd    # 가격/재고 계산, 매수/매도
  GameClock.gd        # 턴 카운터
  MarketLogger.gd      # CSV 로깅
data/
  items_seed.gd         # 초기 아이템 8종
scenes/
  Main.tscn               # RichTextLabel + LineEdit 최소 UI
scripts/
  Main.gd                  # 명령어 파싱, 화면 출력
```

## 기술 문서 대비 구현 시 확정/변경된 부분

- 가격 공식의 `±` 부호: **재고 감소 시 +, 증가 시 -**로 해석해 구현 (문서 3절 확인사항 — 실제 플레이해보고 이상하면 `MarketSystem.calculate_price()`의 `sign` 한 줄만 수정하면 됩니다)
- `min_price` / `max_price`: 문서에 수치가 없어 `base_price`의 0.3배~3.0배로 임의 설정 (밸런싱 단계에서 조정 필요)
- 재고 자연 변동폭: `±3%`로 시작 (문서에서 임의값으로 명시된 부분, 튜닝 대상)
- 승패 판정(목표달성/120턴초과)은 이번 프로토타입 범위에서 **제외** — 계속 진행만 됨
- CSV 로그 포함
- **가격은 정수로만 다룸** — 매턴 계산 후 반올림해서 저장 (`MarketSystem.calculate_price()`가 int 반환)
- **재고 표시 단순화** — `850/1000`처럼 시작재고 대비 비율을 보여주던 걸 `850`처럼 현재 수량만 표시하도록 변경
- **평단가(avg) 표시 추가** — 보유 중인 아이템은 가중평균 매수단가를 `avg=12`처럼 같이 보여줌. 전량 매도하면 평단가는 초기화됨
