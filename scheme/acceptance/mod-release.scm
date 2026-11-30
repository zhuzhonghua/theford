;;; 发布版干净度验收：正式数据与提示词里不应出现测试用的试炼石。
;;; GM 中输入：load mod-release
;;;
;;; 调试模块（mod_debug.scm / scripts/gm/）仍临时加载试炼石来跑开发验收，
;;; 但正式数据（data/types.scm / data/mod.scm）与自动生成的提示词必须只含
;;; 真实物件。发布版删除两个可选调试文件后，游戏只剩这些真实内容。

(define (acceptance:steps)
  (list
    (list "note" "发布版干净度：正式词表/提示词不应提到测试用的试炼石" "2.4")
    (list "gm" "speed 0")
    (list "assert-mod-vocab" "grammar" "fixture/stele")
    (list "assert-mod-vocab" "grammar" "fixture/ancient-tree")
    (list "assert-mod-vocab" "prompt" "渡口石碑")
    (list "assert-mod-vocab" "prompt" "雾林古树")
    ;; 用 assert-not-mod-vocab 反向断言：这些字符串不该出现
    (list "assert-not-mod-vocab" "grammar" "fixture/demo-stone")
    (list "assert-not-mod-vocab" "prompt" "试炼石")
    (list "assert-not-mod-vocab" "prompt" "[STUB]")
    (list "gm" "speed 1")
    (list "note" "验收完成：正式包只剩真实物件，试炼石只在可选调试区" "2.0")))
