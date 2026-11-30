;;; 数据驱动化验收：mod 词表、语法、提示词都由 data/mod.scm 生成。
;;; GM 中输入：load mod-data-driven
;;;
;;; 不靠模型：先断言现有数据确实出现在语法/提示词里，再往数据表临时加一个
;;; 新 host，断言语法和提示词立刻跟着变——证明加新物件只需改数据，不需改源码。

(define (acceptance:steps)
  (list
    (list "note" "数据驱动化：词表/语法/提示词由 data/mod.scm 生成" "2.4")
    (list "gm" "speed 0")
    (list "assert-mod-vocab" "hosts" "fixture/stele")
    (list "assert-mod-vocab" "events" "impulse/handle")
    (list "assert-mod-vocab" "fx" "sparkle")
    (list "assert-mod-vocab" "events" "act/hands")
    (list "assert-mod-vocab" "grammar" "cond-not")
    (list "assert-mod-vocab" "grammar" "cond-fact")
    (list "assert-mod-vocab" "grammar" "target")
    (list "assert-mod-vocab" "grammar" "item/material/herb")
    (list "assert-mod-vocab" "grammar" "item/material/stone")
    (list "assert-mod-vocab" "grammar" "elemente")
    (list "assert-mod-vocab" "grammar" "fixture/furniture/bed")
    (list "assert-mod-vocab" "grammar" "fixture/ancient-tree")
    (list "assert-mod-vocab" "prompt" "渡口石碑")
    (list "note" "往数据表临时加一个 host，语法与提示词应当同步出现它" "2.2")
    (list "mod-add-host" "fixture/bridge-post" "渡口村口的系船柱")
    (list "assert-mod-vocab" "hosts" "fixture/bridge-post")
    (list "assert-mod-vocab" "grammar" "fixture/bridge-post")
    (list "assert-mod-vocab" "prompt" "系船柱")
    (list "note" "热重载会把数据表还原成磁盘内容（临时 host 消失）" "2.2")
    (list "gm" "reload")
    (list "wait" "1.0")
    (list "assert-mod-vocab" "grammar" "fixture/stele")
    (list "gm" "speed 1")
    (list "note" "验收完成：新物件类型只需改数据即可接入" "2.0")))
