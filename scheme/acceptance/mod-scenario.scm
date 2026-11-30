;;; 场景注入验收：Mod 提议的 prompt 带真实现场（地图/时钟/天气/附近实体）
;;; 与已有规则，而不是只有一行手写情境。
;;; GM 中输入：load mod-scenario

(define (acceptance:steps)
  (list
    (list "note" "场景注入：检查 prompt 里是否带真实现场与已有规则" "2.4")
    (list "gm" "speed 0")
    (list "place" "village" "village:riverbank")
    (list "assert-mod-prompt" "fixture/stele" "ferry-stele" "impulse/handle" "现场：")
    (list "assert-mod-prompt" "fixture/stele" "ferry-stele" "impulse/handle" "map=village")
    (list "assert-mod-prompt" "fixture/stele" "ferry-stele" "impulse/handle" "clock=")
    (list "assert-mod-prompt" "fixture/stele" "ferry-stele" "impulse/handle" "weather=")
    (list "assert-mod-prompt" "fixture/stele" "ferry-stele" "impulse/handle" "nearby=")
    (list "assert-mod-prompt" "fixture/stele" "ferry-stele" "impulse/handle" "known-rules=")
    (list "gm" "speed 1")
    (list "note" "验收完成：LLM 提议时能看到真实现场，不再盲写" "2.0")))
