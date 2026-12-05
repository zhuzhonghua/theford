;; data/rules.scm — rule declarations for Phase 5.
;;
;; Rules are plain data consumed by rules.scm. Each row is keyed by rule id and
;; holds:
;;   on     event kind the rule answers (a deeper kind also answers its
;;          children: a rule on "act" answers "act/use")
;;   host   selector table: type / id / tags / notTags
;;   tree   condition tree ending in `inherit` or (do effect ...)
;;
;; The engine picks the most specific matching rule. See rules.scm for the
;; condition and effect vocabulary.
;;
;; Phase 5 exercises one complete chain (axe → strike → threshold → felled
;; tree) plus the two E-verb fixtures (sign, chest). Adding a rule is a data
;; edit only.
;;
;; Data DSL: `table` (util.scm).

(require "game.util")

(define *rule-data*
  (table
    ;; ---- axe: using it emits a strike on the target ------------------------
    ;; `power` is an event param (the axe's 3 damage). Hitting yourself is a
    ;; no-op; otherwise the strike lands on the target and may cross its hp
    ;; threshold, which is where the fell rule below takes over.
    (glade/axe
      (on = "act/use")
      (host = (table (tags = '("tool:axe"))))
      (tree = '(if (same actor target)
                   inherit
                   (do (emit (impulse strike)
                             (to target)
                             (params (power power)))))))

    ;; ---- fell: a broken tree becomes a stump, two logs, leaves ------------
    ;; threshold/cross is fired by the strike effect with name=broken. The
    ;; transform is stage-aware: a stump declares what it regrows into and
    ;; after how many ticks, so rules.scm records the deadline automatically.
    (glade/fell
      (on = "threshold/cross")
      (host = (table (type = 'fixture/tree)))
      (tree = '(if (param name "broken")
                   (do (transform (into fixture/stump))
                       (spawn (type item/material/log) (at host) (count 2))
                       (vfx (fx "leaves"))
                       (log (text "Timber!")))
                   inherit)))

    ;; ---- weapon: F swings a weapon at a living thing -----------------------
    ;; The axe rule above still owns tool:axe (chop a tree, bite a slime).
    ;; A weapon only hits creatures: swinging it at a tree inherits, so a sword
    ;; is not a faster axe by accident. Power comes from the type's prop, so a
    ;; better weapon is a data edit.
    (item/weapon-swing
      (on = "act/use")
      (host = (table (type = 'item/weapon)))
      (tree = '(if (any (same actor target)
                       (not (type target actor/creature)))
                   inherit
                   (do (emit (impulse strike)
                             (to target)
                             (params (power power)))))))

    ;; ---- anvil: E opens the crafting station --------------------------------
    ;; The station name is the same symbol the type rows carry as `station`;
    ;; craft.scm turns it into recipes and the shell draws the panel.
    (fixture/anvil-craft
      (on = "impulse/handle")
      (host = (table (type = 'fixture/anvil)))
      (tree = '(do (craft (station anvil)))))
    (fixture/mortar-craft
      (on = "impulse/handle")
      (host = (table (type = 'fixture/mortar)))
      (tree = '(do (craft (station mortar)))))

    ;; ---- notice board: E opens the commission board ------------------------
    ;; Like a station: Scheme owns the day's offers and the player's accepted
    ;; jobs, the panel only paints rows and sends accept/claim back.
    (fixture/board-commissions
      (on = "impulse/handle")
      (host = (table (type = 'fixture/board)))
      (tree = '(do (board))))

    ;; ---- sign: E reads the board -----------------------------------------
    ;; The text is per-instance data (props/text) supplied by the map, so the
    ;; same rule works for any number of signs.
    (fixture/sign-read
      (on = "impulse/handle")
      (host = (table (type = 'fixture/sign)))
      (tree = '(do (log (text (prop host text))))))

    ;; ---- chest: E empties the contents into the actor's bag ---------------
    ;; `contents` is per-instance data: a list of (type-string count) pairs.
    ;; Opening once clears it; the rule then reports an empty chest.
    (fixture/chest-open
      (on = "impulse/handle")
      (host = (table (type = 'fixture/container/chest)))
      (tree = '(do (open))))

    ;; ---- creature bites: one rule for every species -----------------------
    ;; Godot decides adjacency and calls game:creature-bite; the power comes
    ;; from the creature's type `atk`, so a stronger species needs no rule edit.
    ;; The line read out is the type's `bite-line`, which keeps species flavour
    ;; in data instead of branching here.
    (creature/bite
      (on = "impulse/bite")
      (host = (table (type = 'actor/creature)))
      (tree = '(do (emit (impulse strike)
                         (to target)
                         (params (power power)))
                   (log (text (prop host bite-line))))))

    ;; ---- creature death: loot, xp, poof, then leave the world -------------
    ;; `killed` reads the rest from the same type row: drop-type/count, xp and
    ;; death-line. The loot spawns before despawn frees the node, so the magnet
    ;; still has a spot to pick it up from.
    (creature/death
      (on = "threshold/cross")
      (host = (table (type = 'actor/creature)))
      (tree = '(if (param name "broken")
                   (do (killed))
                   inherit)))

    ;; ---- story clues: E on a clue reports its authored text ----------------
    ;; The quest advance is handled by game:quest-target on the same E press;
    ;; this rule only supplies the readable line, like the village sign.
    (fixture/clue-read
      (on = "impulse/handle")
      (host = (table (type = 'fixture/clue)))
      (tree = '(do (log (text (prop host text))))))

    ;; One rule per state, not one static prop: after the ferry reopens the
    ;; winch reads differently. Falls through to the generic clue text before
    ;; that, so this is the same rules/facts channel the story uses.
    (fixture/clue/winch-done
      (on = "impulse/handle")
      (host = (table (type = 'fixture/clue/winch)))
      (tree = '(if (fact ford.ferry-open 1)
                   (do (log (text "渡船已经重开，缆绳接得牢牢的。")))
                   inherit)))))
