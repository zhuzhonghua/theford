;; rumor.scm — who retells whose cached lines, and the prompt wording used to
;; rephrase them. Pure data; the lookup lives in talk.scm.
;;
;; An edge says: a line this NPC has already spoken (it is in the learned
;; cache) may be retold by another NPC on the same topic. The retelling is a
;; normal LLM turn for the listener (its own persona, its own learned key), so
;; the model decides the wording while Scheme decides who may hear it.
;;
;; Edges are (source target topic):
;;   source  npc id whose learned line is quoted
;;   target  npc id who may retell it
;;   topic   conversation topic the retelling belongs to
;;
;; The first matching edge wins, so the order in this list is the tie-break.
;; A target that is not listed here never receives the rumor — that keeps a
;; villager from quoting a line that does not fit their persona.
;;
;; The quote placeholder is filled by talk.scm with the source's learned line
;; for the same situation bucket (npc, topic, quest-state, daypart, weather).

(define *rumor-edges*
  '((smith innkeeper village)
    (smith innkeeper work)
    (apothecary innkeeper village)
    (apothecary innkeeper work)
    (innkeeper apothecary village)
    (ferryman forester village)
    (forester ferryman village)))

;; {source} is the source NPC's display name, {quote} the learned line.
(define *rumor-template*
  "村里最近的传闻：{source}前些时候说过「{quote}」。如果这话头应景，就用你自己的口气顺一句，别替别人下结论，也别报数据。")
