;;; 方向 2 批 3 验收：learned 规则进存档，读档逐条重新校验。
;;; GM 中输入：load mod-save
;;;
;;; F5 存下的规则在 F9 读档后回到规则库；存档里若混进非法补丁，
;;; 读档时会被静默丢弃（这里用 dev 接口直接验证重校验逻辑）。

(define (acceptance:steps)
  (list
    (list "note" "批 3：把学到的规则存进存档，再读回来" "2.4")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod demo")
    (list "assert-mod-rules" "1")
    (list "press" "F5")
    (list "assert-save-exists")
    (list "assert-save-text" "mod-rules")
    (list "note" "清空规则库，再 F9 读档看它是否回来" "2.0")
    (list "gm" "mod clear")
    (list "assert-mod-rules" "0")
    (list "press" "F9")
    (list "wait" "1.2")
    (list "assert-mod-rules" "1")
    (list "note" "读档重校验：一条合法 + 一条非法补丁，只保留合法的" "2.2")
    (list "assert-mod-restore" "1" "1")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "验收完成：存档往返与非法补丁丢弃都通过" "2.0")))
