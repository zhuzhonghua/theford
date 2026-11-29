;;; 开发用能力实测：固定提示词 + GBNF 语法，生成 N 条 Scheme 补丁，
;;; 统计"可解析 / 通过校验"的比例。用 THEFORD_MODEL 切换模型即可对比。

(define (acceptance:steps)
  (list
    (list "note" "能力实测：5 次受约束补丁生成，看小模型能不能写出合法 Scheme 补丁" "1.5")
    (list "gm" "mod mode model")
    (list "mod-eval" "10")
    (list "note" "实测结束，终端日志里有 [mod-eval] 统计" "1.0")))
