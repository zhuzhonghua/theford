;;; 失败重试验收：校验失败后把错误回灌模型再试，最多 3 次。
;;; GM 中输入：load mod-retry
;;;
;;; 用 stub-retry 模拟：第一次给非法补丁（被拒），第二次给合法补丁。
;;; 断言最终学会规则、且恰好用了 2 次尝试；HUD 横幅显示重试次数。

(define (acceptance:steps)
  (list
    (list "note" "失败重试：第一次提案非法，错误回灌后第二次修正" "2.4")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod mode stub-retry")
    (list "place" "village" "village:riverbank")
    (list "walk" "ferry-stele")
    (list "press" "E")
    (list "wait" "2.0")
    (list "assert-mod-rules" "1")
    (list "assert-mod-attempts" "2")
    (list "assert-learned-banner" "重试 1 次")
    (list "note" "规则最终生效，说明错误回灌真的让第二次生成变好了" "2.0")
    (list "gm" "mod clear")
    (list "gm" "mod mode model")
    (list "gm" "speed 1")
    (list "note" "验收完成：提案失败会自动重试，不再一拒了之" "2.0")))
