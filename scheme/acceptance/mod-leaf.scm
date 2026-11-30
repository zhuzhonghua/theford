;;; 开放叶校验验收：补丁不能占据作者规则已精确定义的 (事件, 宿主类型) 叶。
;;; GM 中输入：load mod-leaf

(define (acceptance:steps)
  (list
    (list "note" "开放叶校验：作者规则已覆盖的叶，learned 补丁不能抢占" "2.4")
    (list "gm" "speed 0")
    (list "assert-mod-leaf")
    (list "note" "合法补丁（试炼石，无作者规则）仍可通过校验并安装" "2.0")
    (list "gm" "mod clear")
    (list "gm" "mod demo")
    (list "assert-mod-rules" "1")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "验收完成：学到的规则只会落在作者规则没覆盖的空白处" "2.0")))
