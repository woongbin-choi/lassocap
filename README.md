<h1 align="center">LassoCap</h1>

<p align="center">단축키를 누르고 원하는 모양으로 화면을 잘라, 같은 화면에서 강조한 뒤 바로 클립보드에 복사하는 macOS 메뉴바 앱입니다.<br>⌘⇧4 로 네모 캡처 → 마크업으로 빨간 네모 그리기, 이 두 단계를 한 번에 끝냅니다.</p>

<p align="center">
  <a href="https://github.com/woongbin-choi/lassocap/releases/latest/download/LassoCap.dmg"><img src="assets/download-button.png" width="280" alt="macOS용 다운로드"></a>
</p>

<p align="center">
  <img src="assets/shapes.png" width="720" alt="모양별 캡처 결과">
</p>

<p align="center">
  <img src="assets/toast.png" width="240" alt="복사되었습니다 알림">
</p>

## 설치

macOS 14(Sonoma) 이상, Apple Silicon·인텔 맥 모두 됩니다.

1. 위의 **macOS용 다운로드** 버튼으로 LassoCap.dmg 를 받습니다.
2. DMG를 열고 LassoCap 을 Applications 폴더로 끌어다 놓습니다.
3. 처음 열 때 막히면 시스템 설정 → 개인정보 보호 및 보안 → 아래쪽 **그래도 열기**를 누릅니다. (Apple 공증을 받지 않은 앱이라 한 번은 막힙니다.)
4. **화면 기록 권한**을 물어보면 허용합니다. 시스템 설정 → 개인정보 보호 및 보안 → 화면 및 시스템 오디오 기록에서 LassoCap 을 켠 뒤 **앱을 다시 실행**하세요.

메뉴바에 올가미 아이콘이 보이면 준비 끝입니다.

### 메뉴바에 아이콘이 안 보이면

단축키는 되는데 아이콘이 안 보이면 앱은 실행 중이고 아이콘만 가려진 것입니다.

- **Applications 에서 LassoCap 을 한 번 더 열면** 단축키 설정 창이 뜹니다. 여기서 단축키를 바꾸거나 앱을 종료할 수 있습니다.
- 노치가 있는 맥북은 메뉴바 아이콘이 많으면 넘친 아이콘이 노치 뒤로 숨습니다. ⌘ 를 누른 채 다른 아이콘을 끌어 정리하거나 몇 개를 끄세요.
- macOS 26 은 시스템 설정 → 메뉴 막대 → **메뉴 막대에 허용**에서 LassoCap 을 켜야 보입니다.
- Bartender·Ice 같은 정리 앱을 쓰면 숨김 영역에 들어가 있을 수 있습니다.

### 직접 빌드

Xcode(또는 Command Line Tools)가 필요합니다.

```sh
git clone https://github.com/woongbin-choi/lassocap && cd lassocap
scripts/make-app.sh          # dist/LassoCap.app
open dist/LassoCap.app
scripts/make-dmg.sh          # 배포용 dist/LassoCap.dmg
```


## 사용

| 단축키 (기본값) | 동작 |
| --- | --- |
| ⇧1 | 전체 화면 캡처 — 마우스가 있는 화면을 바로 복사 (아무것도 안 해도 됨) |
| ⇧2 / ⇧3 / ⇧4 | 사각형 / 원 / 자유형 캡처 시작 |
| 드래그 | 영역 지정 (⇧ 누르면 정사각·정원) |
| 1 / 2~4 | 영역 지정 전: 화면 전체 바로 복사 / 모양 바꾸기 |
| Space 누른 채 놓기 | 강조 없이 바로 복사 |
| 영역 지정 후 드래그 | 강조선 그리기 |
| 영역 지정 후 숫자 1~8 / 색 동그라미 클릭 | 강조 색 바꾸기 (1 빨강 · 2 주황 · 3 노랑 · 4 초록 · 5 파랑 · 6 보라 · 7 검정 · 8 흰색) |
| ⌘Z / Delete | 마지막 강조선 지우기 → 다 지우면 영역 선택 취소 |
| Enter / 더블클릭 | 복사하고 닫기 |
| ESC | 취소 |

- 복사가 끝나면 화면 아래에서 **복사되었습니다** 알림이 통 튀어 올라왔다 사라집니다(모양과 크기 표시).
- 자유형은 시작점 근처로 돌아오면 초록 점이 뜨고, 거기서 놓으면 매끈하게 닫힙니다.
- 한글 입력 상태에서도 모든 키가 그대로 동작합니다.
- 메뉴바 아이콘 → **단축키 설정…** 에서 모양마다 원하는 조합(⇧⌘ 등)을 직접 눌러 바꿉니다.
- ⇧+숫자를 쓰는 동안에는 다른 앱에서 `! @ # $` 를 입력할 수 없습니다. 메뉴의 **단축키 일시정지**로 잠깐 끄거나 조합을 바꾸세요.
- 메뉴의 **강조 브러시 색**에서 기본 색을 고르거나 "직접 고르기…"로 아무 색이나 지정합니다. 마지막에 쓴 색이 다음 캡처에도 유지됩니다.
- **모양 바깥을 흰색으로 채우기**를 끄면 바깥이 투명한 PNG 로 복사됩니다.

## 자체 테스트

화면 기록 권한 없이 자르기·합성·클립보드·마우스/키보드 조작을 확인합니다(일반 클립보드는 건드리지 않음).

```sh
swift build && .build/debug/LassoCap --selftest /tmp/lassocap-selftest
```
