;;; 对话框排版验收：只测正常流程——短句不空、模型长段被收成一句。
;;; GM 中输入：load dialog-fit
;;;
;;; 这里不再用 GM 塞超长调试台词，也不测翻页（正常游戏遇不到）：
;;;   1. assert-tidy 断言模型写的一大段在 Scheme 里只留第一句；
;;;   2. 用短问候 + 短村庄回答走真实对话流程，断言纸框收到最小高度、
;;;      文本不压来源栏、只有一页。
;;; 断言读的是 dialog.gd::layout_metrics()（与真实显示同一个 _fit_box 结果）。
;;; 无头运行：THEFORD_ACCEPTANCE=dialog-fit THEFORD_ACCEPTANCE_QUIT=1

(define (acceptance:steps)
  (list
    (list "note" "排版验收：正常对话短句紧凑、文本不压来源栏" "2.8")
    (list "gm" "reload")
    (list "note" "先清掉别的脚本留下的 learned，免得传闻串进这个验收" "2.4")
    (list "gm" "speed 0")
    (list "gm" "weather sun")
    (list "gm" "time 11:00")

    (list "note" "模型爱写长段：Scheme 只留第一句，正常对话不该堆一整屏字" "2.6")
    (list "assert-tidy" "哼这事我可得说说。其实还有好多细节呢。明天再讲。" "哼这事我可得说说。")
    (list "note" "小模型偶尔夹英文：中文台词里不该出现 smells 这类单词" "2.4")
    (list "assert-tidy" "这味道 smells 怪。后面还有。" "这味道 怪。")

    (list "note" "打开对话：问候语是作者写的那一句（可能两行），先确认它真的到了。" "2.4")
    (list "gm" "learn innkeeper greet 来了啊，坐。")
    (list "gm" "talk innkeeper")
    (list "assert-dialog" "open")
    (list "wait" "1.2")
    ;; 有任务的住民，问候语来自任务阶段的作者文本（张掌柜那句就是两行），
    ;; 所以「收到最小高度」不拿问候语断言——它要的是模型写的短句，
    ;; 用下一段的村庄话题（缓存里已播种的一句短台词）来验。
    (list "assert-dialog-text" "张掌柜")

    (list "note" "再走一次正常话题：短回答仍是单页、不空也不挤" "2.8")
    (list "gm" "learn innkeeper village 炉火今天烧得正旺，去问问老王吧。")
    (list "topic" "village")
    (list "wait" "0.6")
    (list "assert-dialog-fit" "short")

    (list "note" "关掉对话并恢复世界速度；learned 只在本次运行里" "2.4")
    (list "close-dialog")
    (list "gm" "speed 1")
    (list "gm" "weather auto")
    (list "note" "验收完成：正常对话短句紧凑、长段在入缓存前已收成一句" "2.4")))
