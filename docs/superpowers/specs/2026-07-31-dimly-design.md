# Dimly 설계 문서

작성일: 2026-07-31

## 1. 배경

DDC/CI를 지원하지 않는 외장 모니터는 하드웨어 밝기 제어가 불가능하다. `m1ddc`·Lunar 등 DDC 기반 도구는 VCP 읽기가 고정값을 반환하고 쓰기가 무시된다. 남은 수단은 감마 커브를 낮추는 소프트웨어 디밍뿐이다.

기존에 BetterDisplay로 해결했으나 CPU 점유가 높아, 감마만 조절하는 최소 데몬 `dimctld`를 자작해 대체했다. 이 데몬은 검증을 마쳤고 정상 동작하지만 Karabiner 의존, 메뉴바 UI 부재, 밝기 표시 없음이라는 한계가 있다.

Dimly는 이 데몬을 배포 가능한 메뉴바 앱으로 확장한 것이다.

## 2. 검증된 전제

실기기에서 확인한 사실이다. 재검증 불필요.

- 감마 API(`CGSetDisplayTransferByFormula`)는 macOS 26에서 외장 디스플레이에 정상 동작한다
- 감마 설정은 **설정한 프로세스가 종료되면 OS가 자동 원복**한다. 따라서 상주 프로세스가 필수다
- 슬립 복귀·디스플레이 재연결 시 감마가 초기화되므로 재적용이 필요하다
- 감마 변경은 스크린샷에 반영되지 않는다. 시각적 검증은 육안으로만 가능하다
- 소프트웨어 디밍은 100%보다 밝게 만들 수 없다. 어둡게만 가능하다

## 3. 목표

- 백그라운드 상주하며 외장 모니터 연결을 자동 감지
- 메뉴바 아이콘 제공
- Karabiner 없이 앱 자체 전역 단축키로 밝기 조절
- 조절 시 macOS 기본 밝기 HUD와 유사한 표시
- GitHub Release로 다른 Mac에 배포 가능

## 4. 확정 결정

- 앱 이름: `Dimly`
- 최소 지원: macOS 14 Sonoma
- UI 프레임워크: AppKit 중심
- 감마 제어: `CGSetDisplayTransferByFormula` 유지
- 조절 대상: **마우스 커서가 있는 화면**
- HUD: 공개 API로 직접 구현. `OSDUIHelper` 비공개 API는 OS 업데이트 시 파손 위험으로 배제
- 배포 1단계: 서명·공증 없음. 공개 배포 전환 시 공증 파이프라인 추가
- 저장소: `~/Developer/Dimly`

### 기본값

- 밝기 상태 영속성: 켬. 디스플레이별 저장 후 재시작·재부팅 시 복원
- 로그인 시 자동 실행: 끔. `SMAppService`로 구현하고 메뉴에 토글 제공
- 내장 디스플레이: 조절 대상에서 제외. 옵션으로 포함 가능
- 조절 단위: 10%. 설정에서 5/10/25% 선택
- 밝기 하한: 15%. 완전 암전 방지

## 5. 디자인 원칙

**커스텀 스타일을 쓰지 않는다.** macOS가 제공하는 표준 요소만 사용하면 다크·라이트 모드, 사용자 강조색, 접근성 설정, OS 업데이트에 따른 디자인 변경이 모두 자동 반영된다.

- 색상: 시맨틱 컬러만 사용(`labelColor`, `secondaryLabelColor`, `controlAccentColor`, `separatorColor`). 하드코딩 금지
- 아이콘: SF Symbols(`sun.max`, `sun.min`). 메뉴바는 템플릿 이미지로 설정해 색상 자동 반전
- 재질: `NSVisualEffectView`의 `.hudWindow` 머티리얼. "투명도 감소" 설정 자동 처리
- 컨트롤: `NSSlider`, `NSPopUpButton`, `NSSwitch`를 기본 스타일로 사용. 커스텀 드로잉 금지
- 폰트: `NSFont.preferredFont(forTextStyle:)`
- 설정 창: `NSTabViewController`의 `.toolbar` 스타일

직접 제작이 필요한 것은 앱 아이콘뿐이다. SF Symbol 기반으로 Icon Composer에서 만든다.

## 6. 아키텍처

도메인 로직과 시스템 연동을 분리한다. 감마 적용과 HUD는 자동 테스트가 불가능하지만 밝기 계산과 상태 관리는 순수 로직이므로 테스트 가능하다. 이 경계가 설계의 중심이다.

### 도메인 계층 (시스템 API 의존 없음, 유닛 테스트 대상)

- `BrightnessCoordinator` — 앱의 두뇌. 대상 화면 판별, 하한 클램프, 저장·복원 오케스트레이션
- `BrightnessStore` — 디스플레이별 레벨 영속화. `UserDefaults` 기반
- `DisplayKey` — 벤더·모델·시리얼 번호로 안정 식별자 생성. `CGDirectDisplayID`가 재연결 시 변하는 문제를 흡수

### 시스템 계층 (얇은 래퍼, 수동 검증 대상)

- `GammaController` — `CGSetDisplayTransferByFormula` 래핑
- `DisplayRegistry` — 디스플레이 목록, 재구성 이벤트, 커서 위치 기반 화면 조회
- `HotkeyBackend` (프로토콜) — `CarbonBackend`(기본), `EventTapBackend`(옵트인) 두 구현
- `LoginItemService` — `SMAppService` 래핑

### UI 계층

- `MenuBarController` — `NSStatusItem`, 메뉴, 슬라이더
- `HUDController` — `NSPanel` 오버레이
- `PreferencesWindowController` + `ShortcutRecorderView`

### HUD 사양

- 위치: 조절 대상 화면의 중앙 하단
- 구성: `.hudWindow` 머티리얼 배경, SF Symbol 아이콘, 세그먼트 게이지
- 표시 시간: 1.2초 후 페이드아웃. 표시 중 추가 입력이 오면 타이머 재시작
- 마우스 이벤트는 통과시킨다(`ignoresMouseEvents`)
- 윈도우 레벨은 전체화면 앱 위에도 보이도록 설정

## 7. 단축키 설계

두 백엔드를 공통 프로토콜 뒤에 둔다. 옵션을 껐다 켜도 나머지 코드는 영향받지 않는다.

- **기본 — `RegisterEventHotKey`**: 조합키 전용. 접근성 권한 불필요. 설치 즉시 동작
- **옵션 — `CGEventTap`**: 맥북 밝기 키(F1/F2) 지원. 켤 때 접근성 권한 요청

밝기 키를 가로채면 내장 화면 밝기 조절이 막히는 부작용이 있다. 이를 "커서가 있는 화면" 규칙으로 해결한다. 커서가 외장에 있으면 가로채 감마를 조절하고, 내장에 있으면 이벤트를 통과시켜 시스템 기본 동작에 맡긴다. 옵션을 켜도 내장 밝기 조절을 잃지 않는다.

## 8. 데이터 흐름

**밝기 조절**: 단축키 입력 → `HotkeyBackend` → `Coordinator.adjust(by:)` → `DisplayRegistry`에 커서 화면 조회 → 하한 적용 후 새 레벨 계산 → `GammaController` 적용 → `BrightnessStore` 저장 → `HUDController` 표시

**디스플레이 변화**: 연결·해제·슬립 복귀 → `DisplayRegistry` 감지 → `Coordinator` 통보 → 저장된 레벨을 디스플레이별로 재적용

## 9. 에러 처리와 엣지 케이스

안전장치가 구조적으로 존재한다. 감마는 프로세스 종료 시 OS가 자동 원복하므로, 화면이 과도하게 어두워져도 앱을 강제 종료하면 즉시 복구된다. README에 이 탈출 경로를 명시한다.

- **접근성 권한 거부** — 밝기 키 옵션 자동 해제. 설정 창에 안내와 "시스템 설정 열기" 버튼 표시
- **단축키 충돌** — `RegisterEventHotKey` 실패 시 레코더에 "다른 앱이 사용 중" 즉시 표시. 조용한 실패 금지
- **커서가 내장 화면** — 조합키는 무동작. 밝기 키는 이벤트 통과
- **디스플레이 해제** — 저장 레벨 유지. 재연결 시 안정 키로 매칭해 복원
- **슬립 복귀·해상도 변경** — 재구성 이벤트 수신 후 약 1초 지연을 두고 재적용. 즉시 적용하면 OS가 다시 초기화한다(`dimctld`에서 확인된 동작)
- **감마 적용 실패** — 로그만 남기고 조용히 통과. 반복 알림 금지
- **중복 실행** — 두 인스턴스가 같은 화면에 다른 감마를 쓰면 충돌하므로 실행 차단

## 10. 테스트 전략

시스템 계층을 프로토콜로 추상화해 `BrightnessCoordinator`에 목을 주입한다. 실제 디스플레이 없이 다음을 검증한다.

- 레벨 계산과 하한 클램프
- 대상 화면 선택 규칙
- `DisplayKey` 안정성 — 동일 모니터가 재연결돼도 같은 키 생성
- 저장·복원 왕복

자동화 불가 항목은 수동 검증 체크리스트로 관리한다: 감마 실제 적용, HUD 외형과 페이드아웃, 단축키 등록, 권한 요청 흐름, 재연결 복원.

## 11. 빌드와 배포

- Xcode 프로젝트(`.xcodeproj`) 기반
- GitHub Actions: 태그 푸시 시 `xcodebuild`로 빌드 → `.app`을 zip으로 묶어 Release 첨부
- 1단계는 서명 없음. README에 첫 실행 방법 안내(우클릭 열기 또는 `xattr -dr com.apple.quarantine`)
- 공증 단계를 삽입할 지점을 워크플로에 주석으로 표시

## 12. 비목표

현 범위에서 제외한다. 나중에 필요하면 별도로 다룬다.

- 자동 업데이트(Sparkle)
- Homebrew tap 배포
- 다국어 지원
- DDC 지원 모니터의 하드웨어 밝기 제어
- 색온도·대비 조절
