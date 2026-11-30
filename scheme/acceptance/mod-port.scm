;;; 方向 2 批 1 验收：Scheme 规则补丁的格式、校验、安装与现场差异。
;;; GM 中输入：load mod-port
;;;
;;; 这一批还没有接模型：补丁是 Scheme 数据（不是 JSON），由手写的合法/非法
;;; 样例走完整条"校验 → 拒绝/安装 → 影响规则引擎"的路。试炼石只由 GM 临时
;;; 生成，不在场景里静态摆放；装了补丁才有新台词与水花，clear 后一并移除。

(define (acceptance:steps)
  (list
    (list "note" "批 1：先看校验器：合法补丁通过，带未授权 op 的补丁被拒绝" "2.6")
    (list "gm" "speed 0")
    (list "place" "village" "village:riverbank")
    (list "assert-mod-check" "good" "ok")
    (list "assert-mod-check" "bad" "reject")
    (list "assert-fire" "impulse/handle" "demo-stone" "log" "0")
    (list "note" "平时场景里没有试炼石；执行 mod demo 才会临时生成它" "2.2")
    (list "note" "执行 mod demo：把一条校验过的 learned 规则装进规则引擎" "2.0")
    (list "gm" "mod demo")
    (list "assert-mod-rules" "1")
    (list "assert-fire" "impulse/handle" "demo-stone" "log" "1")
    (list "assert-fire" "impulse/handle" "demo-stone" "vfx" "1")
    (list "note" "同一块石头再按 E：规则引擎现在有了新答案" "2.2")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "assert-log" "[STUB] 试炼石泛起水光")
    (list "note" "mod clear 把 learned 规则撤掉，世界恢复作者规则的样子" "2.0")
    (list "gm" "mod clear")
    (list "assert-mod-rules" "0")
    (list "assert-fire" "impulse/handle" "demo-stone" "log" "0")
    (list "gm" "speed 1")
    (list "note" "验收完成：补丁校验、安装、生效与撤销都通过" "2.0")))
