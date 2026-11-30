;;; 沙箱重放验收：坏补丁在隔离世界里被无间隔重放 8 次，
;;; 持续产出（spawn/hit）的规则被拒绝，合法规则通过。
;;; GM 中输入：load mod-sandbox

(define (acceptance:steps)
  (list
    (list "note" "沙箱验证：无限产出补丁应在隔离重放中被拒" "2.4")
    (list "gm" "speed 0")
    (list "assert-mod-sandbox" "reject")
    (list "assert-mod-sandbox-demo")
    (list "note" "合法补丁（石头裂开带 transform）仍能通过沙箱" "2.0")
    (list "gm" "mod clear")
    (list "gm" "mod transform")
    (list "assert-mod-rules" "1")
    (list "gm" "mod clear")
    (list "gm" "speed 1")
    (list "note" "验收完成：补丁在进入真实世界前先过了沙箱重放" "2.0")))
