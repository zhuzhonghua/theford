;;; 方向 2 正式玩法批 1：真实游戏物件「渡口石碑」上学会规则。
;;; GM 中输入：load mod-real
;;;
;;; 石碑是场景里 authored 的正式物件，没有任何作者规则。按 E 触发未定义
;;; 事件 → 桩模式给出一条合法补丁 → Scheme 校验安装 → 事件重放 → HUD 顶部
;;; 出现「学会新规则」横幅（不再只有消息栈文字）。重复按 E 不再提问。

(define (acceptance:steps)
  (list
    (list "note" "正式玩法：村口那块渡口石碑没有作者规则，按 E 看世界学一条" "2.6")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod mode stub-good")
    (list "place" "village" "village:riverbank")
    (list "note" "走到广场东侧的渡口石碑前按 E" "2.0")
    (list "walk" "ferry-stele")
    (list "press" "E")
    (list "wait" "2.0")
    (list "assert-mod-rules" "1")
    (list "assert-learned-banner" "学会新规则")
    (list "assert-log" "[STUB] 石碑上的字迹微微发亮")
    (list "note" "规则已经生效：同一块石碑再按 E，直接给答案而不再提问" "2.0")
    (list "press" "E")
    (list "wait" "0.8")
    (list "assert-mod-rules" "1")
    (list "gm" "mod clear")
    (list "gm" "mod mode model")
    (list "gm" "speed 1")
    (list "note" "验收完成：真实物件上的未定义事件能学规则，并有可见反馈" "2.0")))
