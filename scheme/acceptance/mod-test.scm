;;; 补丁自带测试验收：补丁可附 (test (expect 效果名 数量))，
;;; 安装时在沙箱里执行并比对期望；不符则拒绝。
;;; GM 中输入：load mod-test

(define (acceptance:steps)
  (list
    (list "note" "规则自带测试：补丁附期望，安装时由沙箱验证" "2.4")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "assert-mod-test" "good")
    (list "assert-mod-rules" "1")
    (list "gm" "mod clear")
    (list "assert-mod-test" "bad")
    (list "assert-mod-rules" "0")
    (list "note" "期望不符的补丁被拒，规则库保持为空" "2.0")
    (list "gm" "speed 1")
    (list "note" "验收完成：自带测试成为验证链的最后一道关" "2.0")))
