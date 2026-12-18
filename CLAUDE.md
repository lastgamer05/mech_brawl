# Mech Brawl (고도 4.5, GDScript)

3D 로봇 1:1 실시간 격투 프로토타입. 대화와 주석은 한국어로 한다.

## 게임 방향
- 핵심 재미: 상대 팔을 **뜯어서 무기로 쓰는 것**. 새 기능은 이걸 살리는 쪽이어야 한다.
- 포아너식 방향 전투지만 방향은 360도이고, 맞은 각도에 따라 머리/양팔/양다리가 망가진다.
- 로봇은 멋있고 타격감이 강해야 한다. 기존 로봇 캐릭터와 닮은 디자인은 피한다.

### 이미 검토하고 버린 것 (다시 제안하지 말 것)
- 동시에 고르고 결과를 구경하는 턴제: 참여도가 낮다
- 타이밍 맞춰 버튼 누르기: 재미없다
- 명령 예약/훔쳐보기, 휘두르는 도중 열을 써서 동작 바꾸기

### 검토 중: 로그라이크
- 이기면 상대 부품 하나를 골라 달고 다음 상대를 만난다. 성장은 부품 하나로만. 카드, 상점, 레벨업은 넣지 않는다.
- 갖고 싶은 부품은 망가뜨리지 않고 이겨야 한다. 손상은 다음 판으로 이어진다.
- 첫 버전 범위: 팔 4종, 적 3명 연속, 중간에 부품 고르기 한 번
- **전투 한 판이 재밌는지 먼저 확인한 다음** 시작한다.

## 파일
- `scripts/game.gd` 입력, 판정(`land`, `_harm`, `_tear`), 카메라
- `scripts/fighter.gd` 로봇의 상태와 동작. **밸런스 값은 맨 위 상수에 모여 있다**
- `scripts/mech.gd` 로봇 조립, 재질, 2관절 IK, 자세 재생. 안의 `MOVES`는 예전 턴제용이라 지금은 쓰지 않는다
- `scripts/mech_mesh.gd` 모서리 깎인 장갑판 메시
- `scripts/brain.gd` AI. `reaction` 반응 시간, `read` 막을 확률
- `scripts/torn_part.gd` 떨어진 부품, `scripts/fx.gd` 히트스톱/흔들림/불꽃/소리, `scripts/hud.gd` UI, `scripts/arena.gd` 배경
- 외부 에셋은 한글 글꼴(`fonts/`, Noto Sans KR 부분 글꼴, OFL) 하나뿐. 모델은 코드로, 소리는 합성한 WAV

## 알아둘 것
- 로봇 정면은 **+Z**, 로봇의 왼쪽이 **+X**
- 각도는 "내가 본 화면" 기준(오른쪽 0, 위 90). 내 공격 각도 A는 상대에게 `mirror(A)` = 180-A로 들어온다
- `Engine.time_scale`로 히트스톱을 건다. 카메라와 UI는 `delta / time_scale`로 움직인다
- `state`: free attack grab wrench held stun dash ko
- GDScript 딕셔너리에서 `a = 1`과 `"a": 1` 표기를 한 중괄호 안에 섞으면 파싱 오류가 난다

## 배포
- `main`에 푸시하면 `.github/workflows/build.yml`이 웹 빌드를 https://lastgamer05.github.io/mech_brawl/ 에, 윈도우 빌드를 Releases의 `latest`에 올린다
- 웹은 Compatibility 렌더러라 그림이 조금 다르다(SSR 없음). 시스템 글꼴도 못 읽어서 `fonts/`의 글꼴을 쓴다

## 확인 방법 (`godot`은 설치된 실행 파일 경로로 바꾼다)
- 오류 검사: `godot --headless --import --path .`
- AI끼리 자동 시연: `godot --path . -- --demo`
- 고친 뒤에는 오류 검사를 하고, 손맛은 사용자가 직접 해보고 판단한다

## 남은 문제
- 바짝 붙으면 내 로봇이 상대를 조금 가린다
- 난이도와 공격 속도는 사람이 해보고 맞춰야 한다
