<p align="center"><img src="docs/images/icon.png" width="88" alt=""></p>
<h1 align="center">FnSwitch</h1>
<p align="center"><kbd>fn</kbd>과 숫자 <kbd>1</kbd>-<kbd>6</kbd>을 함께 눌러 원하는 브라우저 탭, Codex 대화, Mac 앱, 데스크탑으로 바로 이동합니다.</p>
<p align="center"><a href="README.md">English</a> · <a href="#설치">설치</a> · <a href="#chrome-탭-두-개로-시작하기">첫 단축키 연결</a> · <a href="#권한과-저장-정보">권한과 저장 정보</a></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/ko/shortcuts-dark.png">
    <img src="docs/images/ko/shortcuts.png" width="676" alt="Codex 대화, Meridian 탭, Finder, Chrome 탭, Swift 문서를 연결하고 6번은 비워 둔 FnSwitch 설정 화면">
  </picture>
</p>

Chrome에서 팀 회의록을 열고 그 탭을 <kbd>fn</kbd> + <kbd>4</kbd>에 연결해 보세요. 순서를 바꾸거나 다른 창으로 옮겨도 같은 키로 돌아옵니다. 회의록을 읽다가 <kbd>fn</kbd> + <kbd>1</kbd>을 누르면 미리 연결한 Codex 대화에서 작업을 이어갈 수 있습니다.

FnSwitch는 메뉴 막대에서 실행됩니다. 전환할 때 별도 화면이나 애니메이션을 띄우지 않습니다. 다른 데스크탑에 있는 앱이나 탭을 열 때는 macOS 전환 효과가 보일 수 있습니다. 종료한 앱은 다시 열릴 때까지 시간이 걸립니다.

## 설치

macOS 14 이상과 macOS SDK를 포함한 Swift 6 개발 환경이 필요합니다. 아래 명령을 실행하면 Mac에서 앱을 빌드하고 서명합니다. 외부 Swift 패키지는 사용하지 않습니다.

```sh
git clone https://github.com/geonha-gorgeous/FnSwitch.git
cd FnSwitch
bash Tools/install.sh
```

설치가 끝나면 `~/Applications/FnSwitch.app`이 백그라운드에서 실행됩니다. 메뉴 막대에서 `fn`을 찾아보세요. 처음에는 단축키 여섯 개가 모두 비어 있습니다. 위 화면의 이름과 탭은 예시입니다.

업데이트할 때는 메뉴 막대에서 FnSwitch를 종료한 뒤 프로젝트 폴더에서 `git pull --ff-only`와 `bash Tools/install.sh`를 차례로 실행합니다. 기존 연결은 앱과 별도로 저장합니다.

## Chrome 탭 두 개로 시작하기

1. Chrome 일반 창에서 탭 두 개를 엽니다.
2. 메뉴 막대에서 `fn` → `단축키 설정…` → `Fn + 4` → `Chrome 탭`을 선택합니다. macOS에서 Google Chrome 제어를 요청하면 `허용`을 누릅니다.
3. 첫 번째 탭을 선택하면 바로 저장됩니다.
4. 두 번째 탭으로 이동한 뒤 <kbd>fn</kbd>을 누른 채 키보드 윗줄의 <kbd>4</kbd>를 누릅니다. 첫 번째 탭으로 돌아옵니다.

| Chrome 창별로 탭 찾기 | Meridian 고정 탭과 즐겨찾기 찾기 |
| --- | --- |
| [![Chrome 창 두 개에서 팀 회의록을 선택한 화면](docs/images/ko/chrome.png)](docs/images/ko/chrome.png) | [![Meridian 탭 목록에서 고정한 프로젝트 일정과 즐겨찾기를 구분하는 화면](docs/images/ko/meridian.png)](docs/images/ko/meridian.png) |

## 데스크탑 1과 2 오가기

`단축키 설정…`에서 `Fn + 5` → `데스크탑` → `데스크탑 1`을 선택합니다. 같은 방법으로 `Fn + 6`에 `데스크탑 2`를 연결하면 두 키로 바로 오갈 수 있습니다. 목록에서 체크 표시는 단축키에 연결한 대상이고, `현재 데스크탑`은 지금 보고 있는 화면입니다.

<p align="center"><img src="docs/images/ko/desktops.png" width="568" alt="현재 화면은 데스크탑 1이고 Fn + 6에 연결한 데스크탑 2 옆에는 체크 표시가 있습니다."></p>

FnSwitch는 데스크탑 번호를 저장합니다. 단축키를 누를 때마다 [Mission Control](https://support.apple.com/ko-kr/guide/mac-help/mh14112/mac)에서 전체 화면 앱을 뺀 순서로 번호를 찾습니다. 데스크탑 순서를 바꾸면 같은 번호에 있는 화면으로 이동합니다. 해당 번호가 사라졌다면 다른 데스크탑을 선택하거나 Mission Control에서 데스크탑을 추가하세요.

## 단축키에 연결할 수 있는 대상

| 종류 | 연결 방법 |
| --- | --- |
| 앱 | 설치한 앱을 선택하거나 원하는 번호로 끌어다 놓습니다. |
| Codex 세션 | 대화 제목을 검색하거나 세션 ID 또는 `codex://threads/…` 링크를 붙여넣습니다. |
| Meridian 탭 | 제목, 사이트, 스페이스, 폴더로 웹 탭을 검색합니다. 사이드바에 저장한 고정 탭이나 즐겨찾기도 선택할 수 있습니다. |
| Chrome 탭 | 제목, 사이트, 창 이름으로 검색합니다. 다른 창으로 옮겨도 같은 탭을 찾아갑니다. |
| 파일·폴더 | 선택 창에서 고르거나 원하는 번호로 끌어다 놓습니다. |
| 링크 | 웹 주소나 앱 링크를 저장합니다. 탭을 닫은 뒤에도 같은 페이지를 열고 싶을 때 사용합니다. |
| 데스크탑 | macOS 데스크탑을 번호로 선택합니다. 단축키 번호와 데스크탑 번호가 달라도 됩니다. |

단축키를 시험하려면 행 오른쪽 화살표를 누르세요. `…`에서 이름과 번호를 바꾸거나 연결을 해제할 수 있습니다. 이미 쓰고 있는 번호로 옮기면 두 대상이 자리를 맞바꿉니다. 이름은 FnSwitch 안에서만 바뀝니다.

편집을 취소하려면 `Esc`를 누르세요. 메뉴 막대에서 `단축키 일시 정지`를 선택하면 연결을 지우지 않고 단축키만 끌 수 있습니다.

<details>
<summary>탭을 닫거나 브라우저를 다시 실행하면 어떻게 되나요?</summary>

일반 탭을 닫았다면 새로 연 탭을 설정에서 다시 선택하세요. 브라우저를 재실행하면 주소로 탭을 찾습니다. 처음 연결할 때와 복원할 때 모두 같은 주소의 탭이 하나뿐이어야 합니다. Meridian에서는 같은 스페이스 안에서 찾습니다. 일치하는 탭이 여러 개라면 원하는 탭을 다시 지정하세요.

</details>

<details>
<summary>언어, 로그인할 때 자동 실행, 글자 크기</summary>

Mac의 선호 언어 목록에서 한국어와 영어 중 순서가 앞선 언어를 사용합니다. 둘 다 없으면 영어로 표시합니다. [FnSwitch에서만 쓸 언어를 지정](https://support.apple.com/ko-kr/guide/mac-help/mh26684/mac)할 수도 있습니다. 언어를 바꾼 뒤에는 앱을 다시 실행합니다. 단축키와 직접 지정한 이름은 유지됩니다.

`로그인할 때 자동 실행`을 켜 두면 Mac에 로그인할 때 FnSwitch가 실행됩니다. 설정 창에서 `⌘ +`와 `⌘ -`로 글자 크기를 바꾸고 `⌘ 0`으로 원래 크기를 복원합니다. 창이 좁으면 `종류` 메뉴에서 대상을 고릅니다.

</details>

## 권한과 저장 정보

- [키보드](Sources/FnSwitch/HotKeys.swift) · 연결한 조합만 macOS에 등록합니다. 일반 키 입력을 감시하지 않으며 손쉬운 사용 권한이 필요하지 않습니다.
- [Chrome](Sources/FnSwitch/ChromeEvents.swift) · 탭을 선택할 때 macOS 자동화 권한을 사용합니다. 시크릿 창은 목록에서 제외합니다. 확장 프로그램은 필요하지 않습니다. 제어 요청을 거절했다면 [자동화 설정](https://support.apple.com/ko-kr/guide/mac-help/mchl108e1718/mac)을 확인한 뒤 다시 시도합니다.
- [Meridian](Sources/FnSwitch/MeridianConnection.swift) · Meridian의 로컬 에이전트 연결을 사용합니다. 접근 권한이 읽기 전용이면 탭을 바꿀 수 없습니다.
- [Codex](Sources/FnSwitch/SessionCatalog.swift) · 검색에 필요한 세션 정보를 이 Mac에서 읽습니다. 대화 본문은 읽지 않고 메시지도 보내지 않습니다. 데스크톱 앱의 로컬 색인이나 링크 형식이 바뀌면 연동에 영향을 줄 수 있습니다.
- [데스크탑](Sources/DesktopBridge/DesktopBridge.m) · 데스크탑 전환에는 macOS 비공개 창 관리 API를 사용합니다. 추가 권한이나 시스템 단축키 설정 변경은 필요하지 않습니다. macOS 26.4에서 디스플레이 한 대로 확인했습니다. 다른 버전에서 이 API를 사용할 수 없어도 나머지 대상에는 영향을 주지 않습니다.
- [설정 파일](Sources/FnSwitch/Settings.swift) · `~/Library/Application Support/FnSwitch/shortcuts.json`에는 이름, 경로, 세션 ID와 링크가 들어갈 수 있으니 공개하지 마세요. 브라우저 탭은 제목과 식별자를 저장하고 복원에 쓸 수 있으면 주소의 해시값도 보관합니다. `링크`로 연결하면 주소 전체를 저장합니다.

## 빌드와 테스트

```sh
bash Tools/build.sh               # 설치하지 않고 dist/FnSwitch.app 빌드
bash Tools/test.sh                # 백그라운드 링크 수신 앱과 함께 XCTest 실행
bash Tools/test-languages.sh      # 앱 번들의 한국어, 영어, 기본 언어 검사
bash Tools/test-chrome-events.sh  # 테스트 앱으로 Apple Events 동작 확인
```

브라우저별 검사와 화면 촬영 방법은 [테스트 안내](docs/Testing.md)에서 확인하세요.
