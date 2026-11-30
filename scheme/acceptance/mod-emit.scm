;;; 规则补丁能力批 C：学到的规则 emit 一次冲击到别的实体。
;;; GM 中输入：load mod-emit
;;;
;;; 试炼石里冒出的水刃擦过玩家，掉 1 点血、有命中反馈；emit 和 transform
;;; 同写所以只发生一次。这证明学到的规则能影响战斗/伤害这条既有通路。

(define (acceptance:steps)
  (list
    (list "note" "批 C：学一条会打人的规则，看伤害与反馈走既有通路" "2.4")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "heal")
    (list "assert-hp" "10")
    (list "gm" "mod emit")
    (list "assert-mod-rules" "1")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "1.0")
    (list "assert-hp" "9")
    (list "assert-log" "水刃")
    (list "assert-last-entity-type" "fixture/stump")
    (list "note" "代价已付：石头变成树桩，再按 E 不会继续掉血" "2.0")
    (list "press" "E")
    (list "wait" "0.6")
    (list "assert-hp" "9")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "验收完成：规则补丁能改变玩家状态" "2.0")))
