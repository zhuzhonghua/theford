;;; 方向 2 批 2 验收：未定义事件 → LLM 提议 → Scheme 校验 → 安装 → 重放。
;;; GM 中输入：load mod-runtime
;;;
;;; 模型输出是随机的，验收用桩模式（stub-good / stub-bad）跑同一条运行时链路：
;;; 合法提议被装进规则库、事件重放后石头给出新台词；非法提议被拒，消息栈
;;; 显示"提案被拒"，规则库保持为空。真实模型另用 mod gen 实测。

(define (acceptance:steps)
  (list
    (list "note" "批 2：先临时放一块没有规则的试炼石，按 E 看规则现场生成" "2.6")
    (list "gm" "speed 0")
    (list "gm" "mod mode stub-good")
    (list "gm" "mod target")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "2.0")
    (list "assert-mod-rules" "1")
    (list "assert-log" "[STUB] 试炼石泛起水光")
    (list "note" "合法提议被接受：规则引擎现在有了答案，同一事件被重放" "2.2")
    (list "gm" "mod clear")
    (list "gm" "mod mode stub-bad")
    (list "gm" "mod target")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "2.0")
    (list "assert-mod-rules" "0")
    (list "assert-hud-message" "提案被拒")
    (list "note" "非法提议被拒：世界保持作者规则的样子，不会装上坏规则" "2.2")
    (list "gm" "mod mode model")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "验收完成：提议、校验、安装、重放与拒绝路径都通过" "2.0")))
