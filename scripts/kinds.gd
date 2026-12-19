class_name Kinds
extends RefCounted
## 로봇 유형. 능력치는 전부 표준형을 1로 본 배율이고, 밸런스는 여기 숫자만 고치면 된다.
##
## power  때리는 피해      tough  버티는 정도(받는 피해를 나눈다)
## speed  걷기와 대시      tempo  동작에 걸리는 시간(클수록 느리다)
## regen  기력 회복        weight 무게(맞았을 때 덜 밀린다)
## grip   뜯는 힘
##
## ai_rush  AI가 얼마나 자주 덤비나      ai_heavy  AI가 강공격을 섞는 비율
## view     카메라를 옮기는 양(오른쪽, 위, 뒤). 덩치가 상대를 가리지 않게
## knuckle  주먹이 큰 만큼 표적에서 덜 들어가는 거리

const ORDER: Array[String] = ["std", "swift", "heavy"]
const LIST := {
	std = {name = "표준형", line = "모난 데 없이 고르다",
		power = 1.0, tough = 1.0, speed = 1.0, tempo = 1.0, regen = 1.0, weight = 1.0, grip = 1.0, ai_rush = 1.0, ai_heavy = 0.35,
		view = Vector3.ZERO, knuckle = 0.0},
	swift = {name = "속도형", line = "빠르게 파고들지만 잘 부서진다",
		power = 0.82, tough = 0.85, speed = 1.30, tempo = 0.84, regen = 1.20, weight = 0.75, grip = 0.85, ai_rush = 1.25, ai_heavy = 0.22,
		view = Vector3.ZERO, knuckle = 0.0},
	heavy = {name = "중장형", line = "느리지만 한 방이 무겁다",
		power = 1.35, tough = 1.30, speed = 0.76, tempo = 1.20, regen = 0.88, weight = 1.50, grip = 1.20, ai_rush = 0.90, ai_heavy = 0.50,
		view = Vector3(0.6, 0, 0), knuckle = 0.12},
}

static func of(k: String) -> Dictionary: return LIST.get(k, LIST.std)
