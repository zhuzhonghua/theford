;;; 模型模式下按 E 读石碑：阅读不走动态规则，不会发起补丁提案。
;;; GM 中输入：load mod-real-model
;;;
;;; 旧路线会在石碑前等模型写结构化补丁；新路线 `game:handle` 直接返回
;;; read-request，叙述框先出作者原文，learned 规则库保持为空。

(define (acceptance:steps)
  (list
    (list "note" "模型模式：石碑按 E 直接开叙述框，不发起补丁提案" "2.6")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod mode model")
    (list "place" "village" "village:riverbank")
    (list "walk" "ferry-stele")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "assert-dialog-text" "字迹被雨水洗得看不清")
    (list "assert-mod-rules" "0")
    (list "close-dialog")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "验收完成：阅读绕过模型提案，原文立即显示" "2.0")))
