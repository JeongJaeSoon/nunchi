<p align="center">
  <img src="docs/icon.png" width="128" alt="Nunchi 아이콘">
</p>

<h1 align="center">Nunchi</h1>

<p align="center">
  바라보는 화면에서 Mac이 움직입니다.<br>
  웹캠으로 동작하는, 위아래로 놓인 듀얼 모니터용 작은 메뉴바 앱.
</p>

<p align="center">
  <sub>말하지 않아도 어느 화면을 원하는지 <b>눈치</b>껏 알아챕니다.</sub>
</p>

<p align="center">
  <a href="README.md">English</a> · <b>한국어</b> · <a href="README.ja.md">日本語</a>
</p>

---

모니터가 두 대일 때 macOS는 내가 보고 있는 화면이 아니라 **마우스 포인터가 있는 화면**을 기준으로 동작합니다.
Nunchi는 웹캠으로 어느 화면을 보고 있는지 판단해서, 다음 두 가지를 보고 있는 화면 기준으로 바꿉니다.

| | 동작 |
|---|---|
| **보고 있는 화면의 Space 전환** | `⌃←` / `⌃→`와 트랙패드 스와이프가 보고 있는 화면의 Space를 넘깁니다. |
| **시선으로 창 옮기기** | 창이 있는 화면을 보면서 `⌥F`를 누른 채 다른 화면을 보면 창이 따라갑니다. 누르고 있는 동안 계속 따라옵니다. 전체화면 창은 키를 떼면 다시 전체화면이 됩니다. |

Nunchi가 판단한 화면 위쪽에 작은 반투명 눈 아이콘이 표시됩니다.

## 요구 사항

- macOS 14 Sonoma 이상 (Apple silicon, Intel)
- 웹캠 (내장 카메라나 모니터 카메라)
- 모니터 두 대 이상 — **위아래 배치**를 기준으로 만들고 조정했습니다

## 설치

```bash
brew trust --cask jeongjaesoon/tap/nunchi   # 최근 Homebrew는 신뢰한 서드파티 cask만 불러옵니다
brew install --cask jeongjaesoon/tap/nunchi
```

소스에서 빌드할 수도 있습니다 (Xcode Command Line Tools 필요).

```bash
git clone https://github.com/JeongJaeSoon/nunchi.git
cd nunchi
sh scripts/make-signing-cert.sh   # 선택: 다시 빌드해도 권한이 유지됩니다
sh build.sh                       # ~/Applications 에 설치
open ~/Applications/Nunchi.app
```

## 처음 실행

1. **카메라** 권한을 허용합니다.
2. **시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용**에서 Nunchi를 켭니다. 2초 안에 자동으로 인식합니다.
3. 메뉴바의 👁 → **Calibrate…**를 누르고 빨간 점을 눈으로 따라갑니다 (화면당 약 10초).
4. 자세가 자주 바뀐다면(기대 앉기, 스탠딩 데스크 등) 그 자세에서 **Add Another Posture…**를 합니다.
   Face ID나 지문을 여러 개 등록하듯 자세마다 따로 저장됩니다.

> Bartender 같은 메뉴바 관리 앱을 쓰면 Nunchi 아이콘이 처음에 숨겨져 있을 수 있습니다.

## 메뉴

| 항목 | |
|---|---|
| Looking at / Calibration | 현재 판정, 등록된 자세 수와 정확도 |
| Calibrate from Scratch… / Add Another Posture… | 캘리브레이션을 모두 새로 하거나, 지금 자세를 추가 |
| Record New Shortcut… | 수정 키가 포함된 조합을 눌러 `⌥F`를 바꿉니다 (Esc로 취소) |
| Camera | 사용할 카메라 |
| Pause Tracking | 카메라를 끕니다 |
| Pause on Battery | 배터리로 쓸 때 카메라를 끕니다 (기본값 켜짐) |
| Show Eye on the Screen I'm Looking At | 반투명 눈 아이콘 표시 |

## 개인정보

- 카메라 영상은 Apple Vision 프레임워크가 메모리에서 처리하고 바로 버립니다. 아무것도 녹화하지 않습니다.
- 저장되는 건 캘리브레이션뿐입니다. 얼굴 비율을 나타내는 숫자 6개짜리 샘플이 앱 설정에 저장됩니다.
- Nunchi는 네트워크에 연결하지 않습니다.

## 알아둘 점

- **공증(notarize)되지 않았습니다.** 릴리스는 ad-hoc 서명이라, Homebrew cask가 다운로드 격리 속성을 지워서 macOS가 열 수 있게 합니다.
  릴리스마다 서명이 바뀌므로 업데이트 후에는 손쉬운 사용에서 Nunchi를 다시 켜주세요.
- Nunchi가 실행 중이면 `⌥F`를 가로채므로 터미널의 "단어 단위 앞으로 이동"(Meta-F)이 동작하지 않습니다. 필요하면 다른 단축키를 녹화하세요.
- 트랙패드 스와이프는 문서화되지 않은 이벤트 타입을 이용하므로 macOS 업데이트 후 시선을 따르지 않게 될 수 있습니다. `⌃←` / `⌃→`는 공개 API만 사용합니다.

## 동작 원리

- **시선:** Vision 얼굴 랜드마크에서 비율 6가지(눈–코, 코–입, 눈–턱 거리, 눈 뜬 정도, 동공 높이, 고개 각도)를 구합니다.
  화면 속 얼굴 위치와 무관한 값입니다. 캘리브레이션 샘플을 모두 보관하고, 가장 가까운 샘플 5개 중 다수가 속한 화면으로 판정합니다.
  각 값은 노이즈 크기로 나눠 가중치를 둡니다. 경계는 화면 가장자리 샘플이 정하므로 위 화면 아래쪽 끝도 위 화면으로 판정됩니다.
- **Space:** macOS는 포인터가 있는 화면의 Space를 전환하므로 Nunchi가 먼저 포인터를 옮깁니다. `⌃←` / `⌃→`는
  새 카메라 프레임 2장(약 70ms)을 기다린 뒤 보내서, 고개를 돌리면서 동시에 눌러도 맞는 화면이 전환됩니다.
- **창:** Accessibility API를 씁니다. 창은 화면 크기 비율대로 조정되고, 전체화면 창은 이동하는 동안 전체화면을 풀었다가 키를 떼면 다시 들어갑니다.

## 라이선스

[MIT](LICENSE)
