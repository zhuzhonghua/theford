;;; 开发用：真实模型走一遍运行时 Mod 链路（需 THEFORD_MODEL 指向 1.7B）。
;;; GM 中输入：load mod-runtime-model

(define (acceptance:steps)
  (list
    (list "note" "真实模型：临时放一块没有规则的试炼石，按 E 看它现场学一条规则" "2.4")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod mode model")
    (list "gm" "mod target")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "6.0")
    (list "assert-mod-rules" "1")
    (list "note" "学到的规则已装进规则库，同一事件被重放" "2.0")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "端到端实测完成" "1.5")))
