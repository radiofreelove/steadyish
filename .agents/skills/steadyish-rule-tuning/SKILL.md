---
name: steadyish-rule-tuning
description: Changes one of the 56 editorial rules of Steadyish. Use when a sentence got through that should not have, when a rule stops a sentence that is fine, or for issues labeled rules or tone.
---

# Rule tuning

A rule is a pattern, a list of phrases or a small function, with one test that passes and one that fails. Every change starts with the sentence that proved the rule wrong.

## 1. See what the rules say today

```bash
dart run steadyish_engine check-sentence "The sentence from the issue."
```

If it is already stopped, look for a surface that does not use the rule. Texts in Shield leave out rules 23 to 30, 32 to 34 and 40 on purpose.

## 2. Pick the rule

[Editorial rules](../../../docs/editorial-rules.md) lists all 56. Most complaints about tone belong to one of these:

| The sentence sounds like | Rule |
| --- | --- |
| `A miracle`, `a detox`, `an energy field` | 23 and 24 |
| `It happened for a reason`, `stay positive` | 25 |
| `A hero`, `a warrior`, `a battle` | 26 |
| `A bubble bath`, `an oxygen mask`, `a journey` | 27 |
| A pamphlet for people over 65 | 28 |
| Medical advice, a cure, therapy | 29 and 30 |
| An advertisement | 32 to 34 |
| A streak or a scolding | 40 |

If none fits, widen the closest one. A 57th rule is a question for the owner, because the number 56 stands on the website, in the wiki and in the tests.

## 3. Write the test first

Both lists are in `packages/steadyish_core/test/rules/rule_edges_test.dart`. Add the sentence to "tone rules catch the sneaky versions" with the rule that should stop it. Then add a sentence that uses the same words innocently to "tone rules leave honest sentences alone". The second list is the more valuable one: "Battery at four percent, parking stub in your teeth" is there because of rule 26.

`rule_fixtures.dart` holds one passing and one failing case for every rule, and a test counts them. Leave those alone unless the meaning of a rule changes.

```bash
dart test packages/steadyish_core/test/rules
```

The new sentence has to be red before you go on.

## 4. Change the pattern

The patterns are in `packages/steadyish_core/lib/src/rules/patterns.dart`.

- Use word boundaries, so that a rule about "cure" leaves "secure" alone.
- Allow for a line break or two spaces between words.
- Match straight and curly apostrophes.
- Keep it short. If a pattern needs an explanation, write a small function with a comment.

## 5. Look for damage

```bash
dart test
dart run steadyish_engine check
```

The seeds, the interface texts, the website and every page of documentation go through the same rules. A red page usually needs a better sentence and sometimes a narrower rule.

## 6. Say so

- Add the sentence to the table in `wiki/Rules-explained.md`. A check runs every example in it.
- If the summary of the rule changed, change it in `RuleId`, in `docs/editorial-rules.md` and in the wiki. A check compares them.
- Put a line in `CHANGELOG.md` when readers will notice.
- Answer the issue with the rule's number and thank the person once.
