;;; 规则补丁能力批 B：学到的规则在世界里生成物品。
;;; GM 中输入：load mod-spawn
;;;
;;; 石头裂开时掉出两块矿石，磁吸把它们收进背包；spawn 必须和 transform
;;; 同写，所以同一按 E 只产出一次。背包里多的矿石是真能拿去交任务的。

(define (acceptance:steps)
  (list
    (list "note" "批 B：学一条会掉矿石的规则，看物品真能进背包" "2.4")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod spawn")
    (list "assert-mod-rules" "1")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "1.2")
    (list "assert-log" "[STUB] 试炼石裂开，掉出两块铁矿石")
    (list "assert-bag" "item/material/ore" "2")
    (list "assert-last-entity-type" "fixture/stump")
    (list "note" "产物有代价：石头已经变成树桩，再按 E 不会无限刷矿" "2.0")
    (list "press" "E")
    (list "wait" "0.6")
    (list "assert-bag" "item/material/ore" "2")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "验收完成：学到的规则真的改变了背包和世界" "2.0")))
