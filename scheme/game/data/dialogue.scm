;; dialogue.scm — shared conversation text: topic menu labels, player
;; utterances, the system instruction and the LLM prompt template.
;;
;; Pure data. The topic menu is an ordered alist ((id . label) ...) because the
;; dialogue HUD renders entries in data order and hash tables have no order.
;; Quest stages start from *default-topics* and append their own entries.
;;
;; Prompt template placeholders are filled by talk.scm once per turn:
;;   {persona} {sys} {quest} {item} {carried} {status} {reason} {hint}
;;   {day} {hour} {minute} {weather} {who} {activity}   <- current situation
;;   {story}      notable story facts, so replies follow the narrative
;;   {life}       today's village event (data/life-events.scm), or a canned one
;;   {relation}   how well the player knows this villager (data/relations.scm)
;;   {rumor}      a line another villager already said (data/rumor.scm), or ""
;;   {history} {player}
;;
;; Weather/activity symbols are turned into player-facing Chinese through the
;; two label tables below; talk.scm falls back to the raw symbol for new values.
;;
;; Data DSL: `table` (util.scm).

(require "game.util")

(define *default-topics*
  '((greet . "打个招呼")
    (village . "聊聊村子")
    (work . "问问活计")))

;; Speaker label for the player inside dialogue history / prompt text.
(define *player-speaker* "玩家")

(define *topic-utterances*
  (table
    (greet = "我路过村子，跟你打个招呼吧。")
    (village = "给我讲讲渡口村的事吧。")
    (work = "你最近手头的活计还顺利么？")))

(define *sys-instruction*
  "你就是这个 NPC。只输出对玩家说的一句台词，不要加引号，不要加名字前缀，只用简短的日常中文，不要思考，不要替玩家说话。只写中文，不要夹杂英文单词、拼音或代码。整句不超过 50 个字，不要写成好几段或好几句。可以顺着当前情境自然地提到时辰、天气或手头的活计，一句带过即可，不要生硬报数据。")

;; When a rumor is already in the prompt, the listener just nods at it; Scheme
;; appends this so the model does not turn a hearsay aside into a monologue.
(define *rumor-sys*
  "另外，别人传的话只用一句轻轻接上，不要展开复述，不要再讲一遍传闻的内容。")

;; When today's village event is already in the prompt, the NPC may lean on it
;; once. Without this the model tends to ignore the line entirely and the
;; player never hears about the day's news; with it too strong every greeting
;; becomes the same story, so it is explicitly capped at one aside.
(define *life-sys*
  "另外，今天村里那件小事（「村里今天」那一行）只在接得上时用一句轻轻带过，不要复述原句，也不要每句都提。")

;; Situation labels. Keys are the weather/activity symbols used by time.scm and
;; people.scm; values are what the villager would actually say out loud.
(define *weather-labels*
  (table
    (sun = "晴")
    (cloud = "多云")
    (rain = "下雨")
    (storm = "暴雨")
    (fog = "起雾")))

(define *activity-labels*
  (table
    (smithing = "打铁")
    (herbs = "晒药")
    (innkeeping = "看店")
    (lunch = "吃饭")
    (drinking = "歇脚")
    (strolling = "闲逛")
    (loitering = "晃悠")
    (grinding = "磨面")
    (firing = "烧窑")
    (tending = "看园")
    (sleep = "睡觉")
    (idle = "发呆")))

;; Readable fixtures take the same LLM plumbing as NPC chat, but the speaker
;; is the narrator: one concrete detail appended to the authored inscription.
;; No schema, no world mutation, no sandbox.
(define *read-sys*
  "你是《渡口》的叙述者。玩家正在阅读一件旧物。只输出一句补充描写，不要加引号、名字前缀或系统口吻，不要复述原文，不要写好几段。只写中文，不要夹杂英文单词。整句不超过 30 个字。")

(define *read-prompt-template*
  "<|im_start|>system\n{readsys}<|im_end|>\n<|im_start|>user\n物件：{name}\n原文：{text}\n当前情境：第{day}天 {hour}:{minute}，天气：{weather}。\n{story}\n请补一句玩家此刻读到的细节。<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>")

(define *prompt-template*
  "<|im_start|>system\n{persona}{sys}<|im_end|>\n<|im_start|>user\n当前任务状态：{quest}\n玩家背包：{item} x{carried}\n刚刚的判定：Scheme 结果={status}，原因={reason}\n{hint}\n当前情境：第{day}天 {hour}:{minute}，天气：{weather}，{who}正在{activity}。\n{relation}\n{story}\n{life}\n{rumor}\n对话记录：\n{history}\n玩家：{player}<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>")

;; Story scenes are authored script; the model may only add one closing
;; narration line. Key lines (character speech, quest accept/reject) never go
;; through here, so the deterministic script stays assertable verbatim.
(define *narrate-sys*
  "你是《渡口》的叙述者。场景台词已经写好，你只补最后一句收束旁白：一句、具体、有画面感，不要重复已有台词，不要加引号、名字前缀或系统口吻，不要写好几段。只写中文，不要夹杂英文单词。整句不超过 40 个字。")

(define *narrate-prompt-template*
  "<|im_start|>system\n{narratesys}<|im_end|>\n<|im_start|>user\n场景：{title}\n已有台词：\n{lines}\n当前情境：第{day}天 {hour}:{minute}，天气：{weather}。\n{story}\n请补一句收束旁白。<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>")

