;;; 阅读类正式物件不再学规则：雾林古树的 E 打开叙述框。
;;; GM 中输入：load mod-real-ancient
;;;
;;; 古树是生成图上的正式 readable 物件。旧路线会在这里装动态规则；现在
;;; E 直接出作者原文，模型最多补一句，learned 规则库保持为空。

(define (acceptance:steps)
  (list
    (list "note" "生成图古树：E 打开叙述框，不生成规则" "2.6")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod mode stub-good")
    (list "place" "village" "village:riverbank")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "walk" "ancient-tree")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "assert-dialog-text" "雾林古树：树身上刻着旧渡口的记号。")
    (list "assert-mod-rules" "0")
    (list "close-dialog")
    (list "gm" "mod mode model")
    (list "gm" "speed 1")
    (list "note" "验收完成：readable 不进入动态规则，世界状态不变" "2.0")))
