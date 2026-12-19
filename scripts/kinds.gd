class_name Kinds
extends RefCounted
## 로봇 유형. 능력치는 전부 표준형을 1로 본 배율이고, 밸런스는 여기 숫자만 고치면 된다.
##
## power  때리는 피해      tough  버티는 정도(받는 피해를 나눈다)
## speed  걷기와 대시      tempo  동작에 걸리는 시간(클수록 느리다)
## regen  기력 회복        weight 무게(맞았을 때 덜 밀린다)
## grip   뜯는 힘

const ORDER: Array[String] = ["std", "swift", "heavy"]
const LIST := {
	std = {name = "표준형", line = "모난 데 없이 고르다",
		power = 1.0, tough = 1.0, speed = 1.0, tempo = 1.0, regen = 1.0, weight = 1.0, grip = 1.0},
	swift = {name = "속도형", line = "빠르게 파고들지만 잘 부서진다",
		power = 0.78, tough = 0.80, speed = 1.30, tempo = 0.84, regen = 1.20, weight = 0.75, grip = 0.85},
	heavy = {name = "중장형", line = "느리지만 한 방이 무겁다",
		power = 1.35, tough = 1.30, speed = 0.76, tempo = 1.20, regen = 0.88, weight = 1.50, grip = 1.20},
}

static func of(k: String) -> Dictionary: return LIST.get(k, LIST.std)
