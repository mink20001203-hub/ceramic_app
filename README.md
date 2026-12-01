# OUD - Role-Based Ceramic Commerce App

상품을 찜하고 주문한 뒤, 담당 판매자가 취소와 배송 상태를 처리하는 역할 기반 Flutter/Firebase 커머스 데모입니다.

| 공개 데모 | 체험 순서 | 최신 로컬 시연 |
| --- | --- | --- |
| [GitHub Pages 열기](https://mink20001203-hub.github.io/ceramic_app/) | 검색에서 머그 선택 → 상품 상세 → 장바구니 담기 → 하단 **SHOP** | [구매자·판매자 시연 (71초, MP4)](https://raw.githubusercontent.com/mink20001203-hub/ceramic_app/main/docs/screenshots/oud-local-demo.mp4) |

공개 데모는 **상품 상세와 장바구니까지** 로그인 없이 확인했습니다. 최신 주문 서버는 아직 공개 배포되지 않았습니다. 영상은 로컬 테스트 계정으로 촬영했으며, **구매자 취소 요청 → 담당 판매자 처리 → 구매자 새로고침**을 같은 주문번호로 확인할 수 있습니다. 실제 결제·배송·환불은 진행되지 않습니다.

[중복 주문과 마지막 재고 검증 사례](docs/ORDER_CASE_STUDY.md) · [최신 주문 흐름 로컬 실행](docs/COMMERCE_RELEASE.md#로컬-검증) · [QA 기록](docs/QA_CHECKLIST.md)

## 빠른 문서 링크

| 문서 | 내용 |
| --- | --- |
| [PROJECT_OVERVIEW.md](docs/PROJECT_OVERVIEW.md) | 프로젝트 목적, 핵심 사용자, 현재 상태, 개선 계획 |
| [FEATURES.md](docs/FEATURES.md) | 구매자, 판매자, 관리자 역할별 기능 |
| [FIRESTORE_SCHEMA.md](docs/FIRESTORE_SCHEMA.md) | Firestore 컬렉션 구조와 접근 권한 |
| [AI_WORKFLOW.md](docs/AI_WORKFLOW.md) | Codex/Gemini 활용 방식과 검증 원칙 |
| [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | 문제 해결 사례와 남은 리스크 |
| [QA_CHECKLIST.md](docs/QA_CHECKLIST.md) | 기능별 수동 QA 체크리스트 |

## 1. 프로젝트 소개

OUD는 도자기 상품 커머스를 가정하고 만든 Flutter 기반 포트폴리오 프로젝트입니다.

단순 상품 목록 앱이 아니라, 구매자, 판매자, 관리자 역할을 나누고 각 역할에 맞는 화면과 권한 흐름을 구현하는 데 초점을 두었습니다. Firebase Authentication과 Cloud Firestore를 사용해 로그인, 상품, 주문, 쿠폰, 마일리지, 알림, 운영 콘텐츠 데이터를 관리합니다.

## 2. 핵심 기능

### 구매자

- 상품 목록, 카테고리, 검색, 상품 상세
- 장바구니, 주문 생성, 주문 완료
- 주문 목록과 주문 상세 확인
- 주문 상태에 따른 취소 요청
- 쿠폰, 마일리지, 프로필 관리
- 주문/정책/쿠폰 관련 알림 확인

### 판매자

- 판매자 전용 상품/주문 관리
- 본인 판매 범위의 주문만 조회
- 배송 상태 변경 및 운송장 입력
- 취소 요청 주문 처리

### 관리자

- 사용자 역할 관리
- 정책/FAQ 관리자 편집은 현재 브랜치에서 확인되지 않음
- Firestore rules 기준 관리자 권한 분리

## 3. 기술 스택

| 구분 | 기술 |
| --- | --- |
| App | Flutter, Dart |
| State | Provider |
| Backend | Firebase Authentication, Cloud Firestore, Cloud Functions (주문 개선 버전) |
| Hosting | GitHub Pages |
| Local Data | SharedPreferences, Hive |
| QA/Test | Flutter analyze, Firestore rules test, Node.js audit scripts |

## 4. 프로젝트 구조

```text
lib/
  main.dart
  data/
  models/
  repositories/
  screens/
  theme/
  widgets/
functions/
  orders.js   # 서버의 주문 금액, 재고, 상태 처리
docs/
  PROJECT_OVERVIEW.md
  FEATURES.md
  FIRESTORE_SCHEMA.md
  AI_WORKFLOW.md
  TROUBLESHOOTING.md
  QA_CHECKLIST.md
scripts/
  firestore rules test, seed, audit scripts
```

## 5. 사용자 역할별 흐름

```text
구매자: 홈/검색 -> 상세 -> 장바구니 -> 주문 -> 주문 목록/상세
판매자: 판매자 화면 -> 본인 주문 확인 -> 배송/취소 처리
관리자: 관리자 화면 -> 사용자 역할 관리
```

## 6. Firestore 데이터 구조

주요 컬렉션은 다음과 같습니다.

```text
users/{uid}
users/{uid}/reviews/{reviewId}
users/{uid}/coupons/{couponId}
users/{uid}/mileageLogs/{logId}
products/{productId}
orders/{orderId}
coupons/{couponId}
policies/{policyId}
supportFaqs/{faqId}
```

권한 구조는 `users/{uid}.role` 값을 기준으로 `user`, `seller`, `admin`을 구분합니다. 자세한 내용은 [FIRESTORE_SCHEMA.md](docs/FIRESTORE_SCHEMA.md)에 정리했습니다.

## 7. AI 활용 방식

AI는 코드 자동 생성 도구가 아니라 요구사항 분해, 구현 보조, 오류 해결, 문서 검토를 위한 보조 도구로 사용했습니다.

- 역할별 요구사항 분해
- 주문 상태 흐름과 QA 체크리스트 초안 정리
- Firestore rules 테스트와 감사 스크립트 방향 검토
- Flutter UI 오류, 권한 오류, 인코딩 문제 해결 과정 정리
- README와 docs 구조 검토

AI 제안은 그대로 사용하지 않고 실제 코드 확인, 정적 분석, rules 테스트, 수동 QA 기준으로 검증했습니다.

## 8. 문제 해결 경험

- 화면에서만 role을 구분하지 않고 Firestore rules까지 함께 설계했습니다.
- 판매자 주문이 다른 판매자에게 노출되지 않도록 sellerId 기준 필터링과 감사 스크립트를 사용했습니다.
- **마지막 재고에 두 주문이 동시에 들어오는 문제:** 서버가 가격과 재고를 다시 읽고, 주문과 재고·마일리지·쿠폰을 한 트랜잭션에 저장합니다. 재고 1개에 동시에 주문하는 테스트에서 한 건만 성공하고 재고가 0이 되는지 확인했습니다. 응답이 끊겼을 때는 같은 요청 ID로 결과를 확인합니다. [테스트 코드](scripts/commerce_orders.test.mjs)
- **주문 버튼을 연속으로 누르는 문제:** 화면이 다시 그려지기 전에도 두 번째 입력을 막습니다. 서버에는 같은 요청 ID를 동시에 두 번 보내도 같은 주문 영수증이 반환되고, 주문 한 건과 재고 한 번만 변경되는지 확인했습니다. [연속 입력 검증 기록](docs/QA_CHECKLIST.md#주문-연속-클릭과-중복-요청)
- Flutter UI overflow, 텍스트 잘림, 한글 인코딩 문제를 QA 항목으로 분리했습니다.
- Windows 환경의 Flutter analyze 권한 문제를 트러블슈팅 문서로 정리했습니다.

## 9. 실행 방법

최신 주문 기능은 **로컬 Firebase 에뮬레이터**로 실행합니다. Flutter SDK, Node.js 22, Java 21이 필요합니다.

```powershell
flutter pub get
npm ci --prefix functions
npm install --prefix scripts
./scripts/node_modules/.bin/firebase.cmd emulators:start --project demo-ceramic-app --only auth,firestore,functions
```

다른 터미널에서:

```powershell
flutter run -d chrome --dart-define=OUD_USE_EMULATORS=true
```

구매자·판매자 테스트 계정 설정과 운영 배포 순서는 [실행 및 배포 가이드](docs/COMMERCE_RELEASE.md)를 참고합니다.

테스트:

```powershell
flutter test
npm --prefix scripts run test:rules
npm --prefix scripts run test:callable
```

## 10. 보안 주의사항

- Firebase Admin SDK 서비스 계정 키, `.env`, 개인 비밀번호는 커밋하지 않습니다.
- 로컬 Admin SDK 스크립트는 `GOOGLE_APPLICATION_CREDENTIALS` 환경변수로 서비스 계정 키를 주입합니다.
- 공개 배포 전 Firebase Console에서 API key 제한과 Firestore rules 배포 상태를 확인합니다.
- `keys/` 폴더와 로컬 캡처/빌드 산출물은 `.gitignore`로 제외합니다.

## 11. 스크린샷

로컬 웹 빌드의 테스트 화면입니다.

| 비로그인 찜 목록 | 구매자 취소 처리 이력 |
| --- | --- |
| <img src="docs/screenshots/local-wishlist.png" alt="로그인 없이 저장한 찜 목록" width="245"> | <img src="docs/screenshots/local-order-canceled.png" alt="구매자 취소 요청과 판매자 취소 완료 이력" width="245"> |

[판매자 화면: 송장 등록 후 배송완료](docs/screenshots/local-seller-delivered.png)

## 12. 한계 및 개선 계획

- 일부 코드/문서의 한글 인코딩 깨짐 정리 필요
- 최신 서버 함수·웹·Firestore 규칙을 운영 환경에 반영하고 공개 데모 재검증 필요
- 실제 결제 PG 연동은 개선 예정
- 리뷰 작성·수정·적립은 개선 예정입니다. 알림과 운영 콘텐츠는 추가 검증이 필요합니다.

## 13. 포트폴리오 포인트

- 구매자, 판매자, 관리자 역할을 분리한 커머스 구조
- Firestore rules와 화면 로직을 함께 고려한 권한 설계
- 주문 상태 변경, 취소 요청, 판매자 처리 흐름 구현
- QA 체크리스트, 감사 스크립트, 문제 해결 문서 작성
