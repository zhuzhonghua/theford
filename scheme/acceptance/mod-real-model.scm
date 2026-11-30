;;; 方向 2 正式玩法批 2：真实 1.7B 模型在渡口石碑上学规则。
;;; GM 中输入：load mod-real-model
;;;
;;; 与 mod-real 的唯一区别是不用桩：真实模型生成 Scheme 补丁，Scheme 校验、
;;; 安装、重放、HUD 横幅。生成的台词/特效每次不同，但只要合法就通过。

(define (acceptance:steps)
  (list
    (list "note" "真实模型：在渡口石碑前按 E，看 1.7B 现场写一条规则" "2.6")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod mode model")
    (list "place" "village" "village:riverbank")
    (list "walk" "ferry-stele")
    (list "press" "E")
    (list "wait" "7.0")
    (list "assert-mod-rules" "1")
    (list "assert-learned-banner" "学会新规则")
    (list "note" "模型写的规则已经装进规则库，石碑那次 E 被重放" "2.0")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "验收完成：正式物件上的真实 LLM 学规则链路可用" "2.0")))
