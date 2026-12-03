;;; 规则补丁能力统一验收：三批 effect 白名单一条流程走完。
;;; GM 中输入：load mod-effects
;;;
;;; 同一块由 GM 临时生成的试炼石，依次装三种 learned 规则：
;;;   1. log/vfx   —— 只改台词与特效
;;;   2. transform —— 把石头变成树桩（真正改变世界状态）
;;;   3. spawn     —— 裂开时掉 2 块矿石，磁吸进包
;;;   4. emit      —— 水刃擦过玩家，掉 1 点血
;;; 每换一种规则先 mod clear 清掉上一条并重新放石头；spawn/emit 必须与
;;; transform 同写，所以每种变化都只发生一次。

(define (acceptance:steps)
  (list
    ;; ---- 基础：校验器 -------------------------------------------------------
    (list "note" "统一验收：先看校验器——合法补丁通过，非法补丁被拒" "2.4")
    (list "gm" "speed 0")
    (list "place" "village" "village:riverbank")
    (list "assert-mod-check" "good" "ok")
    (list "assert-mod-check" "bad" "reject")
    (list "assert-mod-check" "stele-transform" "reject")

    ;; ---- 1. log/vfx ---------------------------------------------------------
    (list "note" "第一段：台词与特效。装补丁后同一块石头按 E 会回话" "2.0")
    (list "gm" "mod demo")
    (list "assert-mod-rules" "1")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "0.8")
    (list "assert-log" "[STUB] 试炼石泛起水光")
    (list "gm" "mod clear")

    ;; ---- 2. transform -------------------------------------------------------
    (list "note" "第二段：transform。石头真的裂成树桩，再按 E 不再变化" "2.2")
    (list "gm" "mod transform")
    (list "assert-mod-rules" "1")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "0.8")
    (list "assert-log" "[STUB] 试炼石裂开了")
    (list "assert-last-entity-type" "fixture/stump")
    (list "gm" "mod clear")

    ;; ---- 3. spawn -----------------------------------------------------------
    (list "note" "第三段：spawn。石头掉 2 块矿石，磁吸进背包" "2.2")
    (list "gm" "mod spawn")
    (list "assert-mod-rules" "1")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "1.2")
    (list "assert-log" "[STUB] 试炼石裂开，掉出两块铁矿石")
    (list "assert-bag" "item/material/ore" "2")
    (list "press" "E")
    (list "wait" "0.6")
    (list "assert-bag" "item/material/ore" "2")
    (list "gm" "mod clear")

    ;; ---- 4. emit ------------------------------------------------------------
    (list "note" "第四段：emit。水刃擦过玩家，掉 1 点血后不再发生" "2.2")
    (list "gm" "heal")
    (list "assert-hp" "10")
    (list "gm" "mod emit")
    (list "assert-mod-rules" "1")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "1.0")
    (list "assert-hp" "9")
    (list "assert-log" "水刃")
    (list "press" "E")
    (list "wait" "0.6")
    (list "assert-hp" "9")
    (list "gm" "mod clear")

    (list "gm" "speed 1")
    (list "note" "统一验收完成：补丁从台词到改变世界状态的四种效果都通过" "2.0")))
