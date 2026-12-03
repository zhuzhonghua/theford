;;; 动态规则仍能装在非阅读宿主上：试炼石安装固定补丁后按 E 重放。
;;; GM 中输入：load mod-real
;;;
;;; 阅读物件（石碑/木牌/古树）已改走叙述管线，不再出现在动态规则里。
;;; 试炼石由调试模块临时生成，用来守住“非阅读未知动作仍可学规则”的能力。

(define (acceptance:steps)
  (list
    (list "note" "非阅读宿主：试炼石装一条固定补丁，按 E 重放" "2.6")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod mode stub-good")
    (list "place" "village" "village:riverbank")
    (list "gm" "mod demo")
    (list "assert-mod-rules" "1")
    (list "walk" "demo-stone")
    (list "press" "E")
    (list "wait" "1.2")
    (list "assert-log" "[STUB] 试炼石泛起水光")
    (list "gm" "mod clear")
    (list "gm" "mod mode model")
    (list "gm" "speed 1")
    (list "note" "验收完成：动态规则仍能处理非阅读的未知动作" "2.0")))
