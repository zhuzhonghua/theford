;;; 规则补丁能力批 A：学到的规则把宿主 transform 成另一种东西。
;;; GM 中输入：load mod-transform
;;;
;;; 试炼石由 GM 临时生成。装上 transform 补丁后按 E，石头裂成树桩、
;;; 规则因为宿主类型变了不再匹配（一次性效果）；clear 后移除。

(define (acceptance:steps)
  (list
    (list "note" "批 A：学一条能改变世界状态的规则——石头裂成树桩" "2.4")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod transform")
    (list "assert-mod-rules" "1")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "1.0")
    (list "assert-log" "[STUB] 试炼石裂开了")
    (list "assert-last-entity-type" "fixture/stump")
    (list "note" "宿主类型变了，规则不再命中：再按 E 不会有第二次变化" "2.0")
    (list "press" "E")
    (list "wait" "0.6")
    (list "assert-last-entity-type" "fixture/stump")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "验收完成：规则补丁第一次真正改变了世界状态" "2.0")))
